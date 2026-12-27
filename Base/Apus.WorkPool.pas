// Worker pool: a priority queue of keyed work items processed by on-demand worker threads
//
// SCOPE: Background processing of many small independent jobs (tile/light baking, image
// decoding, mesh building) by a few threads. The client names each job with a key; the pool
// merges repeated requests for the same key, never runs one key in two threads at once and
// lets the client reorder the queue (e.g. by distance to the camera).
//
// ADD HERE: work queue policies, pool statistics, pool-level lifecycle (pause, drain).
// DON'T ADD: low-level synchronization primitives (> Apus.Threads), job-specific logic,
// thread priorities (wait for IThread support, see Work/engine_work_ahead.md).
//
// Contains: TWorkPool, TWorkItem, TWorkState.
//
// Copyright (C) 2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.WorkPool;
interface
uses Apus.Core, Apus.Threads, Apus.HashMaps;

type
  // A unit of work. key identifies the work (0 = anonymous: never merged, State knows nothing
  // about it); data is the client payload: the pool never dereferences or frees it
  TWorkItem=record
    key:int64;
    priority:single; // higher runs first; equal priorities run in the order they were added
    data:pointer;
  end;

  TWorkMethod=procedure(const item:TWorkItem) of object;
  TWorkProc=procedure(const item:TWorkItem);
  TPriorityMethod=function(const item:TWorkItem):single of object;
  TPriorityFunc=function(const item:TWorkItem):single;

  {$SCOPEDENUMS ON}
  // What the pool currently holds for a key (see TWorkPool.State)
  TWorkState=(
    None,              // the pool knows nothing about the key: never added, already processed or cancelled
    Pending,           // waiting in the queue, the handler has not started yet
    Running,           // the handler is processing it right now, nothing more is queued for this key
    RunningAndPending  // running, and Add was called again meanwhile: the new item waits
                       // until the running one finishes (one key never runs in two threads)
  );
  {$SCOPEDENUMS OFF}

  // Internal records (declared here only because the class keeps pointers to them)
  PWorkEntry=^TWorkEntry;
  TWorkEntry=record
    item:TWorkItem;
    seq:int64;        // order of addition: FIFO among equal priorities
    heapIdx:integer;  // position in the queue, -1 = held back until its key stops running
    prev,next:PWorkEntry; // list of all pending entries
  end;
  PWorkKeyState=^TWorkKeyState;
  TWorkKeyState=record
    pending:PWorkEntry; // the item waiting for this key (nil if none)
    running:boolean;    // a handler is processing this key
  end;
  TWorkPool=class;
  PWorkerSlot=^TWorkerSlot;
  TWorkerSlot=record
    pool:TWorkPool;
    thread:IThread;
    busy:boolean; // a worker runs in this slot
  end;

  // Pool of on-demand worker threads over a priority queue of keyed items.
  // All methods are thread-safe. Handlers run in worker threads, outside the pool lock:
  // they may call Add, Cancel, State etc. of their own pool (but not WaitIdle, Close, Free or
  // a waiting Add). An exception in a handler or in OnDrop is logged; the pool keeps working.
  // Lifetime: Close stops the pool and releases threads waiting in it; Free only when no other
  // thread is inside a pool method any more (e.g. Close, then join the producers, then Free).
  TWorkPool=class
  private
    fName:String8;
    handlerM:TWorkMethod;
    handlerP:TWorkProc;
    fOnDrop:TWorkMethod;
    fIdleTimeout:cardinal;
    capacity:integer;
    lock:TLock;
    hasWork:TCondVar; // the queue got a runnable item, or the pool is closing
    hasRoom:TCondVar; // pendingCount decreased, or the pool is closing
    idle:TCondVar;    // nothing pending and nothing running
    heap:array of PWorkEntry; // runnable items: max-heap by (priority, -seq)
    heapCount:integer;
    first:PWorkEntry; // all pending entries (runnable and held back)
    pendingCount,runningCount:integer;
    keys:THashMapNum<PWorkKeyState>;
    nextSeq:int64;
    slots:array of TWorkerSlot; // fixed length = thread limit (slot pointers stay valid)
    threadCount,idleWorkers:integer;
    closing:boolean;
    procedure Init(const name:String8; maxThreads,capacity:integer);
    function GetPending:integer;
    function GetRunning:integer;
    // queue (caller holds the lock)
    function Before(a,b:PWorkEntry):boolean; inline;
    procedure HeapSet(idx:integer; e:PWorkEntry); inline;
    procedure SiftUp(idx:integer);
    procedure SiftDown(idx:integer);
    procedure HeapPush(e:PWorkEntry);
    procedure HeapRemove(idx:integer);
    procedure HeapRebuild;
    procedure Unlink(e:PWorkEntry);
    procedure RemovePending(e:PWorkEntry); // unqueue, unlink, update its key state; e is freed
    procedure TakePending(var dropped:array of TWorkItem; var count:integer);
    procedure CheckIdle;
    function StartWorker:boolean;
    // workers
    procedure WorkerLoop(slot:PWorkerSlot);
    procedure RunHandler(const item:TWorkItem);
    procedure DropItems(const items:array of TWorkItem; count:integer); // OnDrop for each, exceptions logged
  public
    // name: thread names ('name1', 'name2'...)
    // maxThreads>0: exact limit; <=0: CPU count + maxThreads (0 = all cores, -1 = all but one), at least 1
    // capacity: max pending items, 0 = unbounded
    constructor Create(const name:String8; handler:TWorkMethod; maxThreads:integer=-1; capacity:integer=0); overload;
    constructor Create(const name:String8; handler:TWorkProc; maxThreads:integer=-1; capacity:integer=0); overload;
    // Closes the pool (see Close) and frees it. No other thread may be inside a pool method:
    // a waiting Add or WaitIdle would touch freed memory. Not from a handler of this pool (ASSERT)
    destructor Destroy; override;
    // Stop the pool: later Add calls fail, waiting Add calls return false, pending items are
    // dropped (OnDrop), running ones finish; returns when all workers have exited. WaitIdle
    // returns once the running items finish. Cancel, State etc. still work. Repeated calls
    // just wait for the workers again. Not from a handler of this pool (ASSERT)
    procedure Close;

    // Queue work. Rules for a nonzero key:
    //  - pending with the same key: the item is replaced (new priority and data; the old item
    //    goes to OnDrop unless its data is the same pointer), no extra queue slot is used;
    //  - running with the same key: queued again, but it does not start until the running one
    //    finishes - one key never runs in two threads at once.
    // Returns false (the item is not taken, data stays with the caller) if the pool is closed,
    // the queue is full and no room appeared within waitMs, or no worker thread could be
    // started (logged). waitMs>0 from a handler of this pool is not allowed (ASSERT): it could
    // wait for itself
    function Add(key:int64; priority:single=0; data:pointer=nil; waitMs:cardinal=0):boolean;
    function Cancel(key:int64):boolean; // drop the pending item (OnDrop), a running one is not touched
    procedure CancelAll; // drop all pending items (OnDrop), running ones finish
    // Recompute priorities of all pending items. func is called under the pool lock:
    // keep it short and don't call the pool from it. If func raises, the priorities computed
    // so far stay and the queue order still follows them
    procedure Reprioritize(func:TPriorityMethod); overload;
    procedure Reprioritize(func:TPriorityFunc); overload;
    // Wait until nothing is pending or running. False on timeout.
    // Not from a handler of this pool (ASSERT): its own item counts as running
    function WaitIdle(timeoutMs:cardinal=$FFFFFFFF):boolean;
    function State(key:int64):TWorkState;

    property Pending:integer read GetPending; // items waiting to run (including held-back ones)
    property Running:integer read GetRunning; // handlers running right now
    // Called (outside the lock) for each item that leaves the pool unprocessed: cancelled,
    // replaced by Add with the same key, or dropped on Close/Destroy. Lets the client free data.
    // Set it before adding work. Callback exceptions are logged and the drop is final.
    property OnDrop:TWorkMethod read fOnDrop write fOnDrop;
    // An idle worker exits after this time (ms); default 5000. Workers start on demand
    property IdleTimeout:cardinal read fIdleTimeout write fIdleTimeout;
  end;

implementation
uses SysUtils, Classes, Apus.Log;

const
  INFINITE=$FFFFFFFF;

// Monotonic milliseconds (TThread.GetTickCount64: the same in Delphi and FPC)
function NowMs:int64; inline;
begin
  result:=TThread.GetTickCount64;
end;

threadvar
  workerOf:TWorkPool; // the pool whose handler runs in this thread (nil outside handlers)

function WorkerFunc(ctx:TThreadContext):UIntPtr;
var
  slot:PWorkerSlot;
begin
  slot:=ctx.Parameter;
  slot.pool.WorkerLoop(slot);
  result:=0;
end;

{ TWorkPool }

constructor TWorkPool.Create(const name:String8; handler:TWorkMethod; maxThreads:integer=-1; capacity:integer=0);
begin
  ASSERT(Assigned(handler));
  handlerM:=handler;
  Init(name,maxThreads,capacity);
end;

constructor TWorkPool.Create(const name:String8; handler:TWorkProc; maxThreads:integer=-1; capacity:integer=0);
begin
  ASSERT(Assigned(handler));
  handlerP:=handler;
  Init(name,maxThreads,capacity);
end;

procedure TWorkPool.Init(const name:String8; maxThreads,capacity:integer);
var
  i:integer;
begin
  fName:=name;
  if maxThreads<=0 then maxThreads:=TThread.ProcessorCount+maxThreads;
  if maxThreads<1 then maxThreads:=1;
  self.capacity:=Max(capacity,0);
  fIdleTimeout:=5000;
  // near-leaf level: clients call the pool under their own locks; under this one only
  // priority functions, Thread.Start and Log (1000) run
  lock.Init('WorkPool:'+name,800);
  hasWork.Init;
  hasRoom.Init;
  idle.Init;
  keys.Init(64);
  SetLength(slots,maxThreads);
  for i:=0 to high(slots) do
    slots[i].pool:=self;
end;

destructor TWorkPool.Destroy;
var
  i:integer;
begin
  ASSERT(workerOf<>self,'TWorkPool: Free from a handler of this pool');
  if slots=nil then begin // constructor failed before Init
    inherited;
    exit;
  end;
  Close;
  for i:=0 to high(slots) do
    slots[i].thread:=nil;
  ASSERT((runningCount=0) and (pendingCount=0) and (keys.count=0));
  idle.Cleanup;
  hasRoom.Cleanup;
  hasWork.Cleanup;
  lock.Cleanup;
  inherited;
end;

procedure TWorkPool.Close;
var
  dropped:array of TWorkItem;
  threads:array of IThread;
  count,i:integer;
begin
  ASSERT(workerOf<>self,'TWorkPool.Close from a handler of this pool');
  count:=0;
  lock.Enter;
  try
    if not closing then begin
      closing:=true;
      SetLength(dropped,pendingCount);
      TakePending(dropped,count);
      CheckIdle;         // WaitIdle callers: nothing is pending now
      hasWork.Broadcast; // idle workers exit
      hasRoom.Broadcast; // waiting Add calls give up
    end;
    // no new workers start once closing is set: the slots don't change anymore
    SetLength(threads,length(slots));
    for i:=0 to high(slots) do
      threads[i]:=slots[i].thread;
  finally
    lock.Leave;
  end;
  for i:=0 to high(threads) do
    if threads[i]<>nil then threads[i].Wait;
  DropItems(dropped,count);
end;

function TWorkPool.GetPending:integer;
begin
  lock.Enter;
  result:=pendingCount;
  lock.Leave;
end;

function TWorkPool.GetRunning:integer;
begin
  lock.Enter;
  result:=runningCount;
  lock.Leave;
end;

// --- queue -------------------------------------------------------------------

// a runs before b: higher priority, then earlier addition
function TWorkPool.Before(a,b:PWorkEntry):boolean;
begin
  if a.item.priority<>b.item.priority then
    result:=a.item.priority>b.item.priority
  else
    result:=a.seq<b.seq;
end;

procedure TWorkPool.HeapSet(idx:integer; e:PWorkEntry);
begin
  heap[idx]:=e;
  e.heapIdx:=idx;
end;

procedure TWorkPool.SiftUp(idx:integer);
var
  e:PWorkEntry;
  parent:integer;
begin
  e:=heap[idx];
  while idx>0 do begin
    parent:=(idx-1) div 2;
    if not Before(e,heap[parent]) then break;
    HeapSet(idx,heap[parent]);
    idx:=parent;
  end;
  HeapSet(idx,e);
end;

procedure TWorkPool.SiftDown(idx:integer);
var
  e:PWorkEntry;
  child:integer;
begin
  e:=heap[idx];
  repeat
    child:=idx*2+1;
    if child>=heapCount then break;
    if (child+1<heapCount) and Before(heap[child+1],heap[child]) then inc(child);
    if not Before(heap[child],e) then break;
    HeapSet(idx,heap[child]);
    idx:=child;
  until false;
  HeapSet(idx,e);
end;

procedure TWorkPool.HeapPush(e:PWorkEntry);
begin
  if heapCount>=length(heap) then
    SetLength(heap,Max(16,length(heap)*2));
  HeapSet(heapCount,e);
  inc(heapCount);
  SiftUp(heapCount-1);
end;

procedure TWorkPool.HeapRemove(idx:integer);
begin
  heap[idx].heapIdx:=-1;
  dec(heapCount);
  if idx<heapCount then begin
    HeapSet(idx,heap[heapCount]);
    SiftUp(idx);
    SiftDown(heap[idx].heapIdx);
  end;
  heap[heapCount]:=nil;
end;

procedure TWorkPool.HeapRebuild;
var
  i:integer;
begin
  for i:=heapCount div 2-1 downto 0 do
    SiftDown(i);
end;

procedure TWorkPool.Unlink(e:PWorkEntry);
begin
  if e.prev<>nil then e.prev.next:=e.next
    else first:=e.next;
  if e.next<>nil then e.next.prev:=e.prev;
  e.prev:=nil;
  e.next:=nil;
end;

procedure TWorkPool.RemovePending(e:PWorkEntry);
var
  st:PWorkKeyState;
begin
  if e.heapIdx>=0 then HeapRemove(e.heapIdx);
  Unlink(e);
  dec(pendingCount);
  if e.item.key<>0 then begin
    st:=keys.GetDef(e.item.key,nil);
    ASSERT((st<>nil) and (st.pending=e));
    st.pending:=nil;
    if not st.running then begin
      keys.Remove(e.item.key);
      Dispose(st);
    end;
  end;
  Dispose(e);
  if capacity>0 then hasRoom.Broadcast;
end;

// Remove every pending item, appending them to dropped
procedure TWorkPool.TakePending(var dropped:array of TWorkItem; var count:integer);
begin
  while first<>nil do begin
    dropped[count]:=first.item;
    inc(count);
    RemovePending(first);
  end;
end;

procedure TWorkPool.CheckIdle;
begin
  if (pendingCount=0) and (runningCount=0) then idle.Broadcast;
end;

// Start one more worker in a free slot (caller holds the lock and checked the limit).
// False (logged) if the thread could not be created: the slot stays free
function TWorkPool.StartWorker:boolean;
var
  i:integer;
begin
  result:=false;
  for i:=0 to high(slots) do
    if not slots[i].busy then begin
      // the slot's previous worker has left the loop and is exiting: let it finish
      // before its handle is dropped, so Close never misses a thread that touches the pool
      if slots[i].thread<>nil then begin
        slots[i].thread.Wait;
        slots[i].thread:=nil;
      end;
      slots[i].busy:=true;
      inc(threadCount);
      try
        slots[i].thread:=Thread.Start(fName+'%',TThreadFunc(@WorkerFunc),@slots[i]);
      except
        on e:Exception do begin
          slots[i].busy:=false;
          dec(threadCount);
          Log.Error('WorkPool %s: can''t start a worker: %s',[fName,ExceptionMsg(e)]);
          exit;
        end;
      end;
      exit(true);
    end;
end;

// --- public API --------------------------------------------------------------

function TWorkPool.Add(key:int64; priority:single=0; data:pointer=nil; waitMs:cardinal=0):boolean;
var
  st:PWorkKeyState;
  e:PWorkEntry;
  old:TWorkItem;
  dropOld:boolean;
  deadline,left:int64;
begin
  ASSERT(priority=priority,'TWorkPool.Add: NaN priority');
  ASSERT((waitMs=0) or (workerOf<>self),'TWorkPool.Add: waiting Add from a handler of this pool');
  result:=false;
  dropOld:=false;
  deadline:=0;
  if waitMs>0 then deadline:=NowMs+waitMs;
  lock.Enter;
  try
    repeat
      if closing then exit;
      st:=nil;
      if key<>0 then st:=keys.GetDef(key,nil);
      if (st<>nil) and (st.pending<>nil) then begin
        // merge into the pending item of this key
        e:=st.pending;
        old:=e.item;
        e.item.priority:=priority;
        e.item.data:=data;
        if e.heapIdx>=0 then begin
          SiftUp(e.heapIdx);
          SiftDown(e.heapIdx);
        end;
        dropOld:=old.data<>data;
        exit(true);
      end;
      if (capacity=0) or (pendingCount<capacity) then break;
      // the queue is full
      if waitMs=0 then exit;
      left:=deadline-NowMs;
      if left<=0 then exit;
      hasRoom.Wait(lock,left); // then look again: the key state may have changed meanwhile
    until false;

    New(e);
    e.item.key:=key;
    e.item.priority:=priority;
    e.item.data:=data;
    e.seq:=nextSeq;
    inc(nextSeq);
    e.heapIdx:=-1;
    e.prev:=nil;
    e.next:=first;
    if first<>nil then first.prev:=e;
    first:=e;
    inc(pendingCount);
    if key<>0 then begin
      if st=nil then begin
        New(st);
        st.running:=false;
        keys.Put(key,st);
      end;
      st.pending:=e;
    end;
    if (st=nil) or not st.running then begin
      HeapPush(e);
      hasWork.Signal;
      if (heapCount>idleWorkers) and (threadCount<length(slots)) and not StartWorker
        and (threadCount=0) then begin
        // no thread will ever take it: don't accept the item, data stays with the caller
        RemovePending(e);
        CheckIdle;
        exit;
      end;
    end; // else held back: the worker that finishes this key queues it
    result:=true;
  finally
    lock.Leave;
    if dropOld then DropItems([old],1);
  end;
end;

function TWorkPool.Cancel(key:int64):boolean;
var
  st:PWorkKeyState;
  item:TWorkItem;
begin
  result:=false;
  if key=0 then exit;
  lock.Enter;
  try
    st:=keys.GetDef(key,nil);
    if (st=nil) or (st.pending=nil) then exit;
    item:=st.pending.item;
    RemovePending(st.pending);
    CheckIdle;
    result:=true;
  finally
    lock.Leave;
  end;
  DropItems([item],1);
end;

procedure TWorkPool.CancelAll;
var
  dropped:array of TWorkItem;
  count:integer;
begin
  lock.Enter;
  try
    SetLength(dropped,pendingCount);
    count:=0;
    TakePending(dropped,count);
    CheckIdle;
  finally
    lock.Leave;
  end;
  DropItems(dropped,count);
end;

procedure TWorkPool.Reprioritize(func:TPriorityMethod);
var
  e:PWorkEntry;
begin
  lock.Enter;
  try
    try
      e:=first;
      while e<>nil do begin
        e.item.priority:=func(e.item);
        ASSERT(e.item.priority=e.item.priority,'TWorkPool.Reprioritize: NaN priority');
        e:=e.next;
      end;
    finally
      HeapRebuild; // even if func raised: the heap must match the priorities changed so far
    end;
  finally
    lock.Leave;
  end;
end;

procedure TWorkPool.Reprioritize(func:TPriorityFunc);
var
  e:PWorkEntry;
begin
  lock.Enter;
  try
    try
      e:=first;
      while e<>nil do begin
        e.item.priority:=func(e.item);
        ASSERT(e.item.priority=e.item.priority,'TWorkPool.Reprioritize: NaN priority');
        e:=e.next;
      end;
    finally
      HeapRebuild; // even if func raised: the heap must match the priorities changed so far
    end;
  finally
    lock.Leave;
  end;
end;

function TWorkPool.WaitIdle(timeoutMs:cardinal=INFINITE):boolean;
var
  deadline,left:int64;
begin
  ASSERT(workerOf<>self,'TWorkPool.WaitIdle from a handler of this pool');
  deadline:=NowMs+timeoutMs;
  lock.Enter;
  try
    while (pendingCount>0) or (runningCount>0) do begin
      if timeoutMs=INFINITE then
        idle.Wait(lock)
      else begin
        left:=deadline-NowMs;
        if left<=0 then break;
        idle.Wait(lock,left);
      end;
    end;
    result:=(pendingCount=0) and (runningCount=0);
  finally
    lock.Leave;
  end;
end;

function TWorkPool.State(key:int64):TWorkState;
var
  st:PWorkKeyState;
begin
  result:=TWorkState.None;
  if key=0 then exit;
  lock.Enter;
  try
    st:=keys.GetDef(key,nil);
    if st=nil then exit;
    if st.running then begin
      if st.pending<>nil then result:=TWorkState.RunningAndPending
        else result:=TWorkState.Running;
    end else
      result:=TWorkState.Pending;
  finally
    lock.Leave;
  end;
end;

// --- workers -----------------------------------------------------------------

procedure TWorkPool.RunHandler(const item:TWorkItem);
begin
  try
    if Assigned(handlerM) then handlerM(item)
      else handlerP(item);
  except
    on e:Exception do
      Log.Error('WorkPool %s: handler failed on key %d: %s',[fName,item.key,ExceptionMsg(e)]);
  end;
end;

procedure TWorkPool.WorkerLoop(slot:PWorkerSlot);
var
  e:PWorkEntry;
  st:PWorkKeyState;
  item:TWorkItem;
  idleSince,left:int64;
begin
  workerOf:=self;
  lock.Enter;
  try
    repeat
      // wait for a runnable item; exit after IdleTimeout without work
      if heapCount=0 then begin
        idleSince:=NowMs;
        inc(idleWorkers);
        while (heapCount=0) and not closing do begin
          left:=int64(fIdleTimeout)-(NowMs-idleSince);
          if left<=0 then break;
          hasWork.Wait(lock,left);
        end;
        dec(idleWorkers);
      end;
      if closing or (heapCount=0) then break;
      // take the top item
      e:=heap[0];
      item:=e.item;
      HeapRemove(0);
      Unlink(e);
      Dispose(e);
      dec(pendingCount);
      inc(runningCount);
      if item.key<>0 then begin
        st:=keys.GetDef(item.key,nil);
        ASSERT((st<>nil) and not st.running);
        st.pending:=nil;
        st.running:=true;
      end;
      if capacity>0 then hasRoom.Broadcast;

      lock.Leave;
      try
        RunHandler(item);
      finally
        lock.Enter;
      end;

      dec(runningCount);
      if item.key<>0 then begin
        st:=keys.GetDef(item.key,nil);
        st.running:=false;
        if st.pending<>nil then begin
          // added again while running: now it may run (this worker or another one)
          HeapPush(st.pending);
          hasWork.Signal;
        end else begin
          keys.Remove(item.key);
          Dispose(st);
        end;
      end;
      CheckIdle;
    until false;
    slot.busy:=false;
    dec(threadCount);
  finally
    lock.Leave;
  end;
  workerOf:=nil;
end;

procedure TWorkPool.DropItems(const items:array of TWorkItem; count:integer);
var
  i:integer;
begin
  if not Assigned(fOnDrop) then exit;
  for i:=0 to count-1 do
    try
      fOnDrop(items[i]);
    except
      on e:Exception do // the rest must still be dropped
        Log.Error('WorkPool %s: OnDrop failed on key %d: %s',[fName,items[i].key,ExceptionMsg(e)]);
    end;
end;

end.
