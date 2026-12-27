{$APPTYPE CONSOLE}
program TestWorkPool;
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes,
  Apus.Core,
  Apus.Threads,
  Apus.WorkPool;

{$INCLUDE Test.inc}

const
  GATE_KEY=1000000; // its handler blocks until the gate opens: keeps the queue still
  BAD_KEY=13;       // its handler raises

type
  // Records what the pool does: handled items in order, drops, per-key concurrency
  TRecorder=class
    lock:TLock;
    gate:TLightweightEvent;
    gateEntered:TLightweightEvent; // the gate item has started
    order:array of TWorkItem;      // handled items, in order
    dropped:array of TWorkItem;
    failedDrops:integer;
    handled:integer;               // atomic
    running:integer;               // handlers running now (atomic)
    maxRunning:integer;            // peak of running
    keyRunning:array[0..63] of integer; // handlers running per key (keys 1..63)
    keyRuns:array[0..63] of integer;    // runs per key
    keyOverlap:integer;            // a key ran in two threads at once
    workMs:integer;                // each handler sleeps that long
    constructor Create;
    destructor Destroy; override;
    procedure Handle(const item:TWorkItem);
    procedure Drop(const item:TWorkItem);
    function ReversePriority(const item:TWorkItem):single;
    function RaisingPriority(const item:TWorkItem):single; // -key, raises on BAD_KEY
    procedure RaisingDrop(const item:TWorkItem); // Drop, but raises on BAD_KEY
    function OrderKeys:string; // '3,2,1'
    function DroppedKeys:string;
  end;

var
  rec:TRecorder;
  procHandled:integer;

function NowMs:int64;
begin
  result:=TThread.GetTickCount64;
end;

constructor TRecorder.Create;
begin
  lock.Init('Recorder',200);
  gate.Init;
  gateEntered.Init;
end;

destructor TRecorder.Destroy;
begin
  lock.Cleanup;
  inherited;
end;

procedure TRecorder.Handle(const item:TWorkItem);
var
  n,k:integer;
begin
  n:=Atomic.Inc(running);
  lock.Enter;
  if n>maxRunning then maxRunning:=n;
  lock.Leave;
  k:=-1;
  if (item.key>0) and (item.key<length(keyRunning)) then begin
    k:=item.key;
    if Atomic.Inc(keyRunning[k])>1 then Atomic.Inc(keyOverlap);
  end;
  try
    if item.key=GATE_KEY then begin
      gateEntered.SetEvent;
      gate.WaitFor(5000);
    end;
    if workMs>0 then Sleep(workMs);
    lock.Enter;
    SetLength(order,length(order)+1);
    order[high(order)]:=item;
    if k>=0 then inc(keyRuns[k]);
    lock.Leave;
    Atomic.Inc(handled);
    if item.key=BAD_KEY then raise Exception.Create('deliberate handler failure');
  finally
    if k>=0 then Atomic.Dec(keyRunning[k]);
    Atomic.Dec(running);
  end;
end;

procedure TRecorder.Drop(const item:TWorkItem);
begin
  lock.Enter;
  SetLength(dropped,length(dropped)+1);
  dropped[high(dropped)]:=item;
  lock.Leave;
end;

function TRecorder.ReversePriority(const item:TWorkItem):single;
begin
  result:=-item.key;
end;

function TRecorder.RaisingPriority(const item:TWorkItem):single;
begin
  if item.key=BAD_KEY then raise Exception.Create('deliberate priority failure');
  result:=-item.key;
end;

procedure TRecorder.RaisingDrop(const item:TWorkItem);
begin
  if item.key=BAD_KEY then begin
    inc(failedDrops);
    raise Exception.Create('deliberate OnDrop failure');
  end;
  Drop(item);
end;

function KeyList(const items:array of TWorkItem):string;
var
  i:integer;
begin
  result:='';
  for i:=0 to high(items) do begin
    if items[i].key=GATE_KEY then continue;
    if result<>'' then result:=result+',';
    result:=result+IntToStr(items[i].key);
  end;
end;

function TRecorder.OrderKeys:string;
begin
  lock.Enter;
  result:=KeyList(order);
  lock.Leave;
end;

function TRecorder.DroppedKeys:string;
begin
  lock.Enter;
  result:=KeyList(dropped);
  lock.Leave;
end;

procedure CountingProc(const item:TWorkItem);
begin
  Atomic.Inc(procHandled);
end;

function KeyPriority(const item:TWorkItem):single;
begin
  result:=item.key;
end;

// A pool with one thread whose worker is held by the gate item: whatever is added next waits
function GatedPool(capacity:integer=0):TWorkPool;
begin
  rec:=TRecorder.Create;
  result:=TWorkPool.Create('Gated',rec.Handle,1,capacity);
  result.OnDrop:=rec.Drop;
  result.Add(GATE_KEY,1000);
  rec.gateEntered.WaitFor(5000);
end;

procedure FreeRec;
begin
  FreeAndNil(rec);
end;

// ============================================================================

procedure TestBasic;
var
  pool:TWorkPool;
  i:integer;
begin
  StartTest('Basic processing');
  rec:=TRecorder.Create;
  pool:=TWorkPool.Create('Basic',rec.Handle,4);
  for i:=1 to 1000 do
    Check(pool.Add(0,0,pointer(UIntPtr(i))),'Add must succeed');
  Check(pool.WaitIdle(10000),'WaitIdle must succeed');
  Check(rec.handled=1000,'all items must be handled: '+IntToStr(rec.handled));
  Check((pool.Pending=0) and (pool.Running=0),'nothing pending or running after WaitIdle');
  Check(length(rec.dropped)=0,'nothing dropped');
  pool.Free;
  FreeRec;
  // plain procedure handler
  procHandled:=0;
  pool:=TWorkPool.Create('Proc',CountingProc,2);
  for i:=1 to 100 do pool.Add(i);
  Check(pool.WaitIdle(10000),'WaitIdle must succeed (proc handler)');
  Check(procHandled=100,'procedure handler: all items handled, got '+IntToStr(procHandled));
  pool.Free;
  EndTest;
end;

procedure TestPriorityOrder;
var
  pool:TWorkPool;
begin
  StartTest('Priority order, FIFO among equals');
  pool:=GatedPool;
  pool.Add(1,1);
  pool.Add(2,5);
  pool.Add(3,3);
  pool.Add(4,5); // same priority as 2: after it
  pool.Add(5,3); // same as 3: after it
  pool.Add(0,-1); // anonymous, lowest
  Check(pool.Pending=6,'six items pending, got '+IntToStr(pool.Pending));
  rec.gate.SetEvent;
  pool.WaitIdle(5000);
  Check(rec.OrderKeys='2,4,3,5,1,0','order must be 2,4,3,5,1,0, got '+rec.OrderKeys);
  pool.Free;
  FreeRec;
  EndTest;
end;

procedure TestMerge;
var
  pool:TWorkPool;
  a,b:integer;
begin
  StartTest('Merging items with the same key');
  pool:=GatedPool;
  pool.Add(1,1,@a);
  pool.Add(2,2);
  Check(pool.State(1)=TWorkState.Pending,'key 1 must be Pending');
  Check(pool.Add(1,3,@b),'merging Add must succeed');
  Check(pool.Pending=2,'merging must not add an item, pending='+IntToStr(pool.Pending));
  Check(rec.DroppedKeys='1','the replaced item must go to OnDrop');
  Check((length(rec.dropped)=1) and (rec.dropped[0].data=@a),'OnDrop must get the old data');
  pool.Add(1,3,@b); // same data: nothing to drop
  Check(length(rec.dropped)=1,'same data must not be dropped');
  rec.gate.SetEvent;
  pool.WaitIdle(5000);
  Check(rec.OrderKeys='1,2','key 1 runs once and first (priority 3), got '+rec.OrderKeys);
  Check(rec.order[1].data=@b,'key 1 must run with the new data');
  Check(pool.State(1)=TWorkState.None,'key 1 must be None after processing');
  pool.Free;
  FreeRec;
  EndTest;
end;

// An item added while its key runs waits for it, even with idle workers around
procedure TestRunningKey;
var
  pool:TWorkPool;
begin
  StartTest('One key never runs in two threads');
  rec:=TRecorder.Create;
  pool:=TWorkPool.Create('RunKey',rec.Handle,4);
  pool.OnDrop:=rec.Drop;
  pool.Add(GATE_KEY);
  rec.gateEntered.WaitFor(5000);
  Check(pool.State(GATE_KEY)=TWorkState.Running,'gate key must be Running');
  pool.Add(GATE_KEY,0,pointer(1));
  Check(pool.State(GATE_KEY)=TWorkState.RunningAndPending,'gate key must be RunningAndPending');
  pool.Add(GATE_KEY,0,pointer(2)); // merges into the held-back item
  Check(pool.Pending=1,'one item held back, pending='+IntToStr(pool.Pending));
  pool.Add(5);
  Sleep(100); // idle workers exist, key 5 runs; the held-back item must not
  Check(rec.OrderKeys='5','only key 5 may run while the gate key runs, got '+rec.OrderKeys);
  rec.gate.SetEvent;
  Check(pool.WaitIdle(5000),'WaitIdle must succeed');
  Check(length(rec.order)=3,'gate key must run twice: '+IntToStr(length(rec.order)));
  Check(rec.order[2].data=pointer(2),'the second run must get the merged data');
  Check(rec.maxRunning<=2,'gate key ran in parallel with itself');
  Check(length(rec.dropped)=1,'the merged item must be dropped once');
  pool.Free;
  FreeRec;
  EndTest;
end;

procedure TestCancel;
var
  pool:TWorkPool;
begin
  StartTest('Cancel and CancelAll');
  pool:=GatedPool;
  pool.Add(1);
  pool.Add(2);
  pool.Add(3);
  Check(pool.Cancel(2),'Cancel of a pending key must succeed');
  Check(not pool.Cancel(2),'second Cancel must fail');
  Check(not pool.Cancel(0),'Cancel(0) must fail');
  Check(not pool.Cancel(GATE_KEY),'Cancel of a running key must fail');
  Check(pool.State(2)=TWorkState.None,'cancelled key must be None');
  Check(rec.DroppedKeys='2','the cancelled item must go to OnDrop');
  pool.Add(4);
  pool.Add(0);
  pool.CancelAll;
  Check(pool.Pending=0,'nothing pending after CancelAll');
  Check(length(rec.dropped)=5,'CancelAll must drop 4 items, total '+IntToStr(length(rec.dropped)));
  Check(pool.State(GATE_KEY)=TWorkState.Running,'CancelAll must not touch the running item');
  rec.gate.SetEvent;
  Check(pool.WaitIdle(5000),'WaitIdle must succeed');
  Check(rec.OrderKeys='','no cancelled item may run, got '+rec.OrderKeys);
  pool.Free;
  FreeRec;
  EndTest;
end;

function OpenGateLater(ctx:TThreadContext):UIntPtr;
begin
  Sleep(100);
  rec.gate.SetEvent;
  result:=0;
end;

procedure TestCapacity;
var
  pool:TWorkPool;
  t,elapsed:int64;
  th:IThread;
begin
  StartTest('Capacity and waiting Add');
  pool:=GatedPool(2);
  Check(pool.Add(1) and pool.Add(2),'two items fit');
  Check(not pool.Add(3),'a full queue must refuse at once');
  t:=NowMs;
  Check(not pool.Add(3,0,nil,60),'a full queue must refuse after waitMs');
  elapsed:=NowMs-t;
  Check(elapsed>=45,'waiting Add returned too early: '+IntToStr(elapsed));
  Check(pool.Add(1,5),'merging into a pending key needs no room');
  th:=Thread.Start('OpenGate',TThreadFunc(@OpenGateLater));
  t:=NowMs;
  Check(pool.Add(3,0,nil,5000),'Add must succeed once room appears');
  Check(NowMs-t<3000,'waiting Add must wake when room appears');
  th.Wait(5000);
  Check(pool.WaitIdle(5000),'WaitIdle must succeed');
  Check(rec.OrderKeys='1,2,3','order must be 1,2,3, got '+rec.OrderKeys);
  pool.Free;
  FreeRec;
  EndTest;
end;

procedure TestReprioritize;
var
  pool:TWorkPool;
  i:integer;
begin
  StartTest('Reprioritize');
  pool:=GatedPool;
  for i:=1 to 5 do pool.Add(i,i);
  pool.Reprioritize(rec.ReversePriority); // method: 1 first
  rec.gate.SetEvent;
  pool.WaitIdle(5000);
  Check(rec.OrderKeys='1,2,3,4,5','method: order must be 1..5, got '+rec.OrderKeys);
  pool.Free;
  FreeRec;

  pool:=GatedPool;
  for i:=1 to 5 do pool.Add(i,-i);
  pool.Reprioritize(KeyPriority); // function: 5 first
  rec.gate.SetEvent;
  pool.WaitIdle(5000);
  Check(rec.OrderKeys='5,4,3,2,1','function: order must be 5..1, got '+rec.OrderKeys);
  pool.Free;
  FreeRec;
  EndTest;
end;

procedure TestHandlerException;
var
  pool:TWorkPool;
  i:integer;
begin
  StartTest('Exception in a handler');
  rec:=TRecorder.Create;
  pool:=TWorkPool.Create('Raise',rec.Handle,2);
  for i:=1 to 20 do pool.Add(i);
  Check(pool.WaitIdle(5000),'WaitIdle must succeed');
  Check(rec.handled=20,'all items must be handled despite the exception: '+IntToStr(rec.handled));
  pool.Add(BAD_KEY);
  pool.Add(1);
  Check(pool.WaitIdle(5000),'the pool must keep working after an exception');
  Check(rec.handled=22,'items after the exception must be handled');
  pool.Free;
  FreeRec;
  EndTest;
end;

procedure TestWaitIdleTimeout;
var
  pool:TWorkPool;
  t,elapsed:int64;
begin
  StartTest('WaitIdle timeout');
  pool:=GatedPool;
  t:=NowMs;
  Check(not pool.WaitIdle(60),'WaitIdle must time out while an item runs');
  elapsed:=NowMs-t;
  Check(elapsed>=45,'WaitIdle returned too early: '+IntToStr(elapsed));
  rec.gate.SetEvent;
  Check(pool.WaitIdle(5000),'WaitIdle must succeed after the gate opens');
  pool.Free;
  FreeRec;
  EndTest;
end;

procedure TestDestroyNonEmpty;
var
  pool:TWorkPool;
  i:integer;
  th:IThread;
begin
  StartTest('Destroy with pending items');
  pool:=GatedPool;
  for i:=1 to 10 do pool.Add(i);
  th:=Thread.Start('OpenGate',TThreadFunc(@OpenGateLater));
  pool.Free; // drops the 10 pending items, waits for the gate item
  th.Wait(5000);
  Check(length(rec.dropped)=10,'Destroy must drop pending items: '+IntToStr(length(rec.dropped)));
  Check(rec.OrderKeys='','no pending item may run during Destroy, got '+rec.OrderKeys);
  Check(length(rec.order)=1,'the running item must finish');
  FreeRec;
  EndTest;
end;

var
  closePool:TWorkPool;
  closeAddResult:integer; // -1 = not returned yet, 0 = false, 1 = true
  closeIdleResult:integer;

function CloseAdder(ctx:TThreadContext):UIntPtr;
begin
  closeAddResult:=ord(closePool.Add(2,0,nil,10000));
  result:=0;
end;

function CloseIdleWaiter(ctx:TThreadContext):UIntPtr;
begin
  closeIdleResult:=ord(closePool.WaitIdle(10000));
  result:=0;
end;

// Close releases a waiting Add and a waiting WaitIdle; the pool stays usable for queries
procedure TestClose;
var
  adder,waiter,opener:IThread;
  t:int64;
begin
  StartTest('Close with waiting Add and WaitIdle');
  closePool:=GatedPool(1);
  Check(closePool.Add(1),'one item fits');
  closeAddResult:=-1;
  closeIdleResult:=-1;
  adder:=Thread.Start('CloseAdder',TThreadFunc(@CloseAdder));
  waiter:=Thread.Start('CloseIdle',TThreadFunc(@CloseIdleWaiter));
  Sleep(50); // both are waiting now (if not, they see the closed pool: the same result)
  opener:=Thread.Start('OpenGate',TThreadFunc(@OpenGateLater));
  t:=NowMs;
  closePool.Close; // returns after the gate item finishes
  Check(NowMs-t<3000,'Close must return once the running item finishes');
  adder.Wait(5000);
  waiter.Wait(5000);
  opener.Wait(5000);
  Check(closeAddResult=0,'a waiting Add must return false on Close, got '+IntToStr(closeAddResult));
  Check(closeIdleResult=1,'WaitIdle must return true on Close, got '+IntToStr(closeIdleResult));
  Check(rec.DroppedKeys='1','Close must drop the pending item, got '+rec.DroppedKeys);
  Check(length(rec.order)=1,'only the gate item may run');
  Check(not closePool.Add(3),'Add after Close must fail');
  Check(closePool.State(1)=TWorkState.None,'State must work after Close');
  Check(closePool.WaitIdle(0),'a closed pool is idle');
  closePool.Close; // repeated: harmless
  FreeAndNil(closePool);
  Check(length(rec.dropped)=1,'Free after Close must drop nothing more');
  FreeRec;
  EndTest;
end;

// Exceptions from Reprioritize and OnDrop callbacks leave the pool consistent
procedure TestCallbackExceptions;
var
  pool:TWorkPool;
  i:integer;
  raised:boolean;
  th:IThread;
begin
  StartTest('Exceptions in priority and OnDrop callbacks');
  pool:=GatedPool;
  for i:=1 to 5 do pool.Add(i,i);
  pool.Add(BAD_KEY,0);
  for i:=6 to 7 do pool.Add(i,i);
  // walked from the latest: 7 -> -7, 6 -> -6, then BAD_KEY raises; 1..5 keep their priorities
  raised:=false;
  try
    pool.Reprioritize(rec.RaisingPriority);
  except
    raised:=true;
  end;
  Check(raised,'an exception in the priority function must reach the caller');
  rec.gate.SetEvent;
  Check(pool.WaitIdle(5000),'WaitIdle must succeed');
  Check(rec.OrderKeys='5,4,3,2,1,13,6,7','the queue must follow the changed priorities, got '+rec.OrderKeys);
  pool.Free;
  FreeRec;

  // Replacement and cancellation are committed before their callbacks run.
  pool:=GatedPool;
  try
    pool.OnDrop:=rec.RaisingDrop;
    pool.Add(BAD_KEY,0,@i);
    try
      Check(pool.Add(BAD_KEY,1,@raised),'replacement accepted despite OnDrop failure');
    except
      on e:Exception do Check(false,'OnDrop escaped Add: '+e.Message);
    end;
    Check((rec.failedDrops=1) and (pool.State(BAD_KEY)=TWorkState.Pending),'replacement still queued');
    try
      Check(pool.Cancel(BAD_KEY),'cancellation succeeded despite OnDrop failure');
    except
      on e:Exception do Check(false,'OnDrop escaped Cancel: '+e.Message);
    end;
    Check((rec.failedDrops=2) and (pool.State(BAD_KEY)=TWorkState.None),'cancellation still effective');
    pool.Add(1);
    rec.gate.SetEvent;
    Check(pool.WaitIdle(5000) and (rec.OrderKeys='1'),'pool continues after OnDrop failures');
  finally
    rec.gate.SetEvent;
    pool.Free;
    FreeRec;
  end;

  // OnDrop raises for one item on Free: the others are still dropped, workers still awaited
  pool:=GatedPool;
  pool.OnDrop:=rec.RaisingDrop;
  pool.Add(1);
  pool.Add(BAD_KEY);
  pool.Add(2);
  th:=Thread.Start('OpenGate',TThreadFunc(@OpenGateLater));
  raised:=false;
  try
    pool.Free;
  except
    raised:=true;
  end;
  th.Wait(5000);
  Check(not raised,'an OnDrop exception must not escape Free');
  Check(rec.DroppedKeys='2,1','the other items must still be dropped, got '+rec.DroppedKeys);
  Check(length(rec.order)=1,'the running item must finish before Free returns');
  FreeRec;
  EndTest;
end;

procedure TestThreadLimitAndIdleExit;
var
  pool:TWorkPool;
  i:integer;
begin
  StartTest('Thread limit, idle workers exit and restart');
  rec:=TRecorder.Create;
  rec.workMs:=20;
  pool:=TWorkPool.Create('Limit',rec.Handle,2);
  pool.IdleTimeout:=30;
  for i:=1 to 8 do pool.Add(0);
  Check(pool.WaitIdle(5000),'WaitIdle must succeed');
  Check(rec.maxRunning=2,'two threads must run in parallel, peak '+IntToStr(rec.maxRunning));
  Sleep(200); // the workers exit
  for i:=1 to 4 do pool.Add(0);
  Check(pool.WaitIdle(5000),'new workers must start after the old ones exited');
  Check(rec.handled=12,'all items must be handled: '+IntToStr(rec.handled));
  pool.Free;
  FreeRec;
  EndTest;
end;

// ============================================================================
// Stress: producers add keyed and anonymous items while workers run
// ============================================================================

const
  STRESS_PRODUCERS=3;
  STRESS_ITEMS=20000;
var
  stressPool:TWorkPool;
  stressAdded:integer; // successful Add calls

function StressProducer(ctx:TThreadContext):UIntPtr;
var
  i:integer;
  seed:cardinal;
begin
  seed:=UIntPtr(ctx.Parameter)*7919+1;
  for i:=1 to STRESS_ITEMS do begin
    seed:=cardinal((uint64(seed)*1103515245+12345) and $FFFFFFFF); // LCG, no range-check trip
    // unique data: a merge always drops the old item, so handled + dropped = added
    if stressPool.Add((seed shr 8) mod 64,(seed shr 16) mod 100,
      pointer(UIntPtr(UIntPtr(ctx.Parameter)*STRESS_ITEMS+UIntPtr(i)))) then Atomic.Inc(stressAdded);
    if i mod 5000=0 then stressPool.Reprioritize(KeyPriority);
  end;
  result:=0;
end;

procedure TestStress;
var
  th:array[0..STRESS_PRODUCERS-1] of IThread;
  i:integer;
begin
  StartTest('Stress: 3 producers, 4 workers, 64 keys');
  rec:=TRecorder.Create;
  stressPool:=TWorkPool.Create('Stress',rec.Handle,4);
  stressPool.OnDrop:=rec.Drop;
  stressAdded:=0;
  for i:=0 to high(th) do
    th[i]:=Thread.Start('StressProducer%',TThreadFunc(@StressProducer),pointer(UIntPtr(i)));
  for i:=0 to high(th) do begin
    th[i].Wait(60000);
    Check(th[i].Status=TThreadStatus.Finished,'producer failed: '+string(th[i].StatusText));
  end;
  Check(stressPool.WaitIdle(60000),'WaitIdle must succeed');
  Check(stressAdded=STRESS_PRODUCERS*STRESS_ITEMS,'every Add must succeed: '+IntToStr(stressAdded));
  // key 0 is anonymous: never merged, so handled + merged = added
  Check(rec.handled+length(rec.dropped)=stressAdded,
    Format('handled %d + merged %d must equal added %d',[rec.handled,length(rec.dropped),stressAdded]));
  Check(rec.keyOverlap=0,'a key ran in two threads at once: '+IntToStr(rec.keyOverlap));
  Check(rec.maxRunning<=4,'more handlers than threads: '+IntToStr(rec.maxRunning));
  for i:=1 to 63 do
    if stressPool.State(i)<>TWorkState.None then begin
      Check(false,'key '+IntToStr(i)+' must be None after WaitIdle');
      break;
    end;
  FreeAndNil(stressPool);
  FreeRec;
  EndTest;
end;

begin
  try
    writeln('=== Testing Apus.WorkPool ===');
    writeln;
    TestBasic;
    TestPriorityOrder;
    TestMerge;
    TestRunningKey;
    TestCancel;
    TestCapacity;
    TestReprioritize;
    TestHandlerException;
    TestWaitIdleTimeout;
    TestDestroyNonEmpty;
    TestClose;
    TestCallbackExceptions;
    TestThreadLimitAndIdleExit;
    TestStress;

    writeln;
    if testsFailed=0 then
      writeln('All ',testsTotal,' tests passed!')
    else begin
      writeln(testsFailed,' of ',testsTotal,' tests FAILED');
      ExitCode:=1;
    end;
  except
    on e:Exception do begin
      writeln('Error: ',ExceptionMsg(e));
      ExitCode:=255;
    end;
  end;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
