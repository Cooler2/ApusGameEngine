{$APPTYPE CONSOLE}
program TestThreads;
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes,
  {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  Apus.Core,
  Apus.Threads;

{$INCLUDE Test.inc}

// ============================================================================
// Worker thread procedures for TThreadFunc overload (function(ctx):UIntPtr)
// ============================================================================

var
  sharedLock:TLock;
  sharedCounter:integer;
  errorReported,allowFinish:TLightweightEvent;
  selfThread:IThread; // handle published to the thread it describes (see IsCurrentWorker)
  dumpReturned:boolean; // set by DumpWorker once Thread.DumpRegistered came back

// Minimal worker: optionally sets a boolean flag via ctx.Parameter
function SimpleWorker(ctx:TThreadContext):UIntPtr;
begin
  if ctx.Parameter<>nil then
    PBoolean(ctx.Parameter)^:=true;
  result:=0;
end;

// Validates that CurrentThread context is properly initialized inside the thread
function ContextWorker(ctx:TThreadContext):UIntPtr;
begin
  Check(CurrentThread.Name<>'','CurrentThread.Name should work');
  Check(UIntPtr(CurrentThread.ID)<>0,'CurrentThread.ID should work');
  Check(not CurrentThread.Terminating,'CurrentThread.Terminating should be false initially');
  Check(not CurrentThread.Paused,'CurrentThread.Paused should be false initially');
  result:=0;
end;

// Validates IThread.IsCurrent from the inside: the creator publishes the handle,
// the thread asks the handle whether it describes itself
function IsCurrentWorker(ctx:TThreadContext):UIntPtr;
begin
  Thread.WaitUntilNotNil(selfThread,1000); // set by TestIsCurrent right after Start
  Check((selfThread<>nil) and selfThread.IsCurrent,'IsCurrent should be true inside the thread');
  result:=0;
end;

// Validates Parameter and Tag fields — both via ctx argument and CurrentThread
function ParamTagWorker(ctx:TThreadContext):UIntPtr;
begin
  Check(ctx.Parameter=pointer(42),'ctx.Parameter should be 42');
  Check(ctx.Tag='hello','ctx.Tag should be "hello"');
  Check(CurrentThread.Parameter=pointer(42),'CurrentThread.Parameter should match');
  Check(CurrentThread.Tag='hello','CurrentThread.Tag should match');
  result:=0;
end;

// Loops until Terminating flag is set; has safety counter to prevent hang
function LongRunningWorker(ctx:TThreadContext):UIntPtr;
var
  counter:integer;
begin
  counter:=0;
  while not CurrentThread.Terminating do begin
    Sleep(10);
    inc(counter);
    if counter>100 then break; // safety timeout
  end;
  result:=0;
end;

// Sleeps longer than short Wait timeout to validate timeout behavior.
function SlowWorker(ctx:TThreadContext):UIntPtr;
begin
  Sleep(300);
  result:=0;
end;

// Increments shared counter under lock; used to verify TLock from multiple threads
function IncrementWorker(ctx:TThreadContext):UIntPtr;
var
  i:integer;
begin
  for i:=1 to 100 do begin
    sharedLock.Enter;
    try
      inc(sharedCounter);
    finally
      sharedLock.Leave;
    end;
    if i mod 10=0 then Sleep(1); // yield occasionally
  end;
  result:=0;
end;

// ============================================================================
// Worker for TThreadProc overload (simple procedure, no params)
// ============================================================================
var
  simpleProcExecuted:boolean;

procedure SimpleProcWorker;
begin
  simpleProcExecuted:=true;
end;

// ============================================================================
// Worker for TThreadMethod overload (method of object)
// ============================================================================
type
  TTestObj=class
    executed:boolean;
    procedure Run;
  end;

procedure TTestObj.Run;
begin
  executed:=true;
end;

// ============================================================================
// Worker that reports an error — tests that SetError + finalization works.
// Calls SetError directly (no raise) so the debugger doesn't interfere.
// ============================================================================
procedure ErrorWorker;
begin
  CurrentThread.SetError('deliberate test error');
end;

procedure HeldErrorWorker;
begin
  ErrorWorker;
  errorReported.SetEvent;
  allowFinish.WaitFor(5000);
end;

// Worker with unhandled exception — tests that finally block in ThreadStartWrapper
// still runs (UnregisterThread + IntFinish) even when user code raises.
// Note: with Delphi debugger "break on exception" enabled, execution pauses here.
// If you continue slowly, th.Wait(2000) in TestThreadException may timeout while
// thread is paused, so Status can still be Running and the check may fail.
// If you continue quickly, wrapper catches exception and sets Status=Error as expected.
procedure RaisingWorker;
begin
  raise Exception.Create('deliberate unhandled exception');
end;

// ============================================================================
// Tests
// ============================================================================

// Basic Init/Enter/Leave/Cleanup cycle on a single thread.
procedure TestLockBasic;
var
  lock:TLock;
begin
  StartTest('TLock basic operations');

  // Init
  lock.Init('TestLock',100);
  Check(not lock.IsLocked,'Lock should not be locked after Init');

  // Enter/Leave
  lock.Enter;
  Check(lock.IsLocked,'Lock should be locked after Enter');
  lock.Leave;
  Check(not lock.IsLocked,'Lock should not be locked after Leave');

  // Cleanup
  lock.Cleanup;

  EndTest;
end;

// TLock supports recursive locking: must Leave the same number of times as Enter.
procedure TestLockRecursive;
var
  lock:TLock;
begin
  StartTest('TLock recursive locking');

  lock.Init('RecursiveLock',100);

  // Enter multiple times
  lock.Enter;
  Check(lock.IsLocked,'Lock should be locked (1st Enter)');
  lock.Enter;
  Check(lock.IsLocked,'Lock should be locked (2nd Enter)');
  lock.Enter;
  Check(lock.IsLocked,'Lock should be locked (3rd Enter)');

  // Leave the same number of times
  lock.Leave;
  Check(lock.IsLocked,'Lock still locked after 1st Leave');
  lock.Leave;
  Check(lock.IsLocked,'Lock still locked after 2nd Leave');
  lock.Leave;
  Check(not lock.IsLocked,'Lock unlocked after 3rd Leave');

  lock.Cleanup;

  EndTest;
end;

var
  levelLockA:TLock;        // held by LevelHolder in TestLockLevels
  levelHolderState:integer; // 1 = holds levelLockA, 2 = asked to release, 3 = released

// Holds levelLockA until asked to release it
procedure LevelHolder;
begin
  levelLockA.Enter;
  Atomic.Exchange(levelHolderState,1);
  while Atomic.CmpExchange(levelHolderState,2,2)<>2 do Sleep(1);
  levelLockA.Leave;
  Atomic.Exchange(levelHolderState,3);
end;

// Returns true if entering the lock raised (wrong level order)
function EnterRaises(var lock:TLock):boolean;
begin
  try
    lock.Enter;
    lock.Leave;
    result:=false;
  except
    result:=true;
  end;
end;

// debugCriticalSections: a lock may only be entered inside locks of a lower level
procedure TestLockLevels;
var
  a,b,c:TLock;
  th:IThread;
  raised:boolean;
begin
  StartTest('TLock level checking');
  debugCriticalSections:=true;
  a.Init('LevelA',20);
  b.Init('LevelB',30);
  c.Init('LevelC',25);

  // the main thread is not registered by Thread.Start - checking must work there too
  a.Enter;
  raised:=EnterRaises(b);
  a.Leave;
  Check(not raised,'higher level inside lower is allowed');

  b.Enter;
  raised:=EnterRaises(a);
  b.Leave;
  Check(raised,'lower level inside higher raises');

  // leaving the inner lock restores the outer one as the innermost
  a.Enter;
  b.Enter;
  b.Leave;
  raised:=EnterRaises(c);
  a.Leave;
  Check(not raised,'outer lock is innermost again after leaving the inner one');

  a.Enter;
  raised:=EnterRaises(a);
  a.Leave;
  Check(not raised,'recursive entry is not checked');

  // the wrong order must be reported even when another thread holds the lock
  // (before the fix the check was skipped then, and Enter just blocked)
  levelLockA.Init('LevelHeldA',20);
  levelHolderState:=0;
  th:=Thread.Start('LevelHolder',TThreadProc(@LevelHolder));
  while Atomic.CmpExchange(levelHolderState,1,1)<>1 do Sleep(1);
  b.Enter;
  raised:=EnterRaises(levelLockA);
  b.Leave;
  Atomic.Exchange(levelHolderState,2);
  th.Wait(1000);
  Check(raised,'wrong order raises while another thread holds the lock');

  debugCriticalSections:=false;
  levelLockA.Cleanup;
  a.Cleanup;
  b.Cleanup;
  c.Cleanup;
  EndTest;
end;

// GetOwner returns the thread ID that holds the lock.
procedure TestLockOwner;
var
  lock:TLock;
  owner:TThreadIdent;
begin
  StartTest('TLock owner tracking');

  lock.Init('OwnerLock',100);

  lock.Enter;
  owner:=lock.GetOwner;
  Check(owner=GetCurrentThreadID,'Owner should be current thread');
  lock.Leave;

  lock.Cleanup;

  EndTest;
end;

// Register/Unregister for external (non-Thread.Start) threads, e.g. main thread.
procedure TestThreadRegistration;
var
  name:string;
begin
  StartTest('Thread registration');

  // Register main thread
  Thread.Register('MainThread');
  name:=Thread.GetName;
  Check(Pos('MainThread',name)>0,'Thread name should contain "MainThread"');

  // GetName by ID
  name:=Thread.GetName(GetCurrentThreadID);
  Check(Pos('MainThread',name)>0,'GetName by ID should work');

  // Unregister
  Thread.Unregister;

  EndTest;
end;

// WaitUntilNotNil: returns immediately if pointer is set, raises on timeout.
procedure TestWaitFor;
var
  p:pointer;
  startTime:int64;
begin
  StartTest('WaitFor utility');

  // Wait for already set pointer (should not wait)
  p:=pointer(1);
  startTime:=GetTickCount64;
  Thread.WaitUntilNotNil(p,100);
  Check(GetTickCount64-startTime<50,'WaitUntilNotNil should not wait if pointer is set');

  // Wait for nil pointer with timeout (should timeout and raise exception)
  p:=nil;
  startTime:=GetTickCount64;
  try
   Thread.WaitUntilNotNil(p,50);
   Check(false,'WaitUntilNotNil should raise exception on timeout');
  except
   // expected exception
  end;
  Check(GetTickCount64-startTime>=40,'WaitUntilNotNil should wait for timeout');

  EndTest;
end;

// TRWLock basic operations: Init, read lock, write lock, multiple concurrent readers, Cleanup.
procedure TestRWLock;
var
  lock:TRWLock;
begin
  StartTest('TRWLock basic operations');

  lock.Init; // lean lock: name is optional

  // Read lock: acquire and release
  lock.EnterRead;
  lock.LeaveRead;

  // Write lock: exclusive acquire and release
  lock.EnterWrite;
  lock.LeaveWrite;

  // Multiple readers: SRWLock allows concurrent shared access
  lock.EnterRead;
  lock.EnterRead;
  lock.LeaveRead;
  lock.LeaveRead;

  lock.Cleanup;

  EndTest;
end;

// TRWLockD: same operations plus verify that debug fields are correctly updated.
procedure TestRWLockD;
var
  lock:TRWLockD;
begin
  StartTest('TRWLockD debug tracking');

  lock.Init('TestDebugRW');
  Check(lock.name='TestDebugRW','Name should be stored');

  // Read lock: readerCount must go up and back down
  Check(lock.readerCount=0,'readerCount should start at 0');
  lock.EnterRead;
  Check(lock.readerCount=1,'readerCount should be 1 after EnterRead');
  lock.EnterRead;
  Check(lock.readerCount=2,'readerCount should be 2 with two readers');
  lock.LeaveRead;
  Check(lock.readerCount=1,'readerCount should drop to 1 after first LeaveRead');
  lock.LeaveRead;
  Check(lock.readerCount=0,'readerCount should be 0 after all readers leave');

  // Write lock: writerThread must track owning thread
  Check(UIntPtr(lock.writerThread)=0,'writerThread should be 0 before write lock');
  lock.EnterWrite;
  Check(lock.writerThread=GetCurrentThreadID,'writerThread should be current thread');
  lock.LeaveWrite;
  Check(UIntPtr(lock.writerThread)=0,'writerThread should be 0 after write unlock');

  // lastReadCaller/lastWriteCaller must be non-nil after use
  Check(lock.lastReadCaller<>nil,'lastReadCaller should be set after EnterRead');
  Check(lock.lastWriteCaller<>nil,'lastWriteCaller should be set after EnterWrite');

  lock.Cleanup;

  EndTest;
end;

procedure TestLightweightEvent;
var
  event:TLightweightEvent;
  startTime:int64;
begin
  StartTest('TLightweightEvent');

  event.Init;

  // Initially reset
  event.ResetEvent;
  startTime:=GetTickCount64;
  Check(not event.WaitFor(50),'WaitFor should timeout on reset event');
  Check(GetTickCount64-startTime>=40,'WaitFor should wait for timeout');

  // Set and wait
  event.SetEvent;
  startTime:=GetTickCount64;
  Check(event.WaitFor(100),'WaitFor should succeed on set event');
  Check(GetTickCount64-startTime<50,'WaitFor should not wait if event is set');

  EndTest;
end;

// ============================================================================
// TLightweightEvent (several waiters, timing) and TCondVar
// ============================================================================

var
  evShared:TLightweightEvent;
  evReleased:integer; // waiters that saw the event set (atomic)

  cvLock:TLock;
  cvFlag:TCondVar;              // "cvFlagSet became true"
  cvHasWork,cvHasRoom:TCondVar; // bounded queue conditions
  cvFlagSet:boolean;            // under cvLock
  cvWoken:integer;              // waiters that saw cvFlagSet (under cvLock)
  // bounded queue for the producer/consumer test (under cvLock)
  cvQueue:array[0..7] of integer;
  cvQHead,cvQCount:integer;
  cvProducersLeft:integer;
  cvConsumedSum:int64;
  cvConsumedCount:integer;
  cvTimeouts:integer; // waits that timed out where a wakeup was due: lost wakeups

const
  CV_ITEMS_PER_PRODUCER=20000;
  CV_SLICE=2000; // a correct wakeup arrives long before this; a lost one shows up as a timeout

function EventWaiter(ctx:TThreadContext):UIntPtr;
begin
  if evShared.WaitFor(5000) then Atomic.Inc(evReleased);
  result:=0;
end;

function EventSetter(ctx:TThreadContext):UIntPtr;
begin
  Sleep(50);
  evShared.SetEvent;
  result:=0;
end;

// Waits for cvFlagSet in one long slice: a lost Signal/Broadcast would take CV_SLICE ms
function FlagWaiter(ctx:TThreadContext):UIntPtr;
var
  deadline:int64;
begin
  deadline:=GetTickCount64+5000;
  cvLock.Enter;
  while not cvFlagSet and (GetTickCount64<deadline) do
    cvFlag.Wait(cvLock,CV_SLICE);
  if cvFlagSet then inc(cvWoken);
  cvLock.Leave;
  result:=0;
end;

function QueueProducer(ctx:TThreadContext):UIntPtr;
var
  i:integer;
begin
  for i:=1 to CV_ITEMS_PER_PRODUCER do begin
    cvLock.Enter;
    while cvQCount=length(cvQueue) do
      if not cvHasRoom.Wait(cvLock,CV_SLICE) then inc(cvTimeouts);
    cvQueue[(cvQHead+cvQCount) mod length(cvQueue)]:=i;
    inc(cvQCount);
    cvHasWork.Signal; // one item - one consumer
    cvLock.Leave;
  end;
  cvLock.Enter;
  dec(cvProducersLeft);
  if cvProducersLeft=0 then cvHasWork.Broadcast; // idle consumers must see the end
  cvLock.Leave;
  result:=0;
end;

function QueueConsumer(ctx:TThreadContext):UIntPtr;
begin
  cvLock.Enter;
  repeat
    while (cvQCount=0) and (cvProducersLeft>0) do
      if not cvHasWork.Wait(cvLock,CV_SLICE) then inc(cvTimeouts);
    if cvQCount=0 then break; // producers finished and the queue is drained
    inc(cvConsumedSum,cvQueue[cvQHead]);
    inc(cvConsumedCount);
    cvQHead:=(cvQHead+1) mod length(cvQueue);
    dec(cvQCount);
    cvHasRoom.Signal; // one slot - one producer
  until false;
  cvLock.Leave;
  result:=0;
end;

// SetEvent must release every waiter, not just one (regression: WakeByAddressSingle)
procedure TestLightweightEventWaiters;
var
  th:array[0..3] of IThread;
  i:integer;
  t:int64;
begin
  StartTest('TLightweightEvent: SetEvent releases all waiters');
  evShared.Init;
  evReleased:=0;
  for i:=0 to high(th) do
    th[i]:=Thread.Start('EventWaiter%',TThreadFunc(@EventWaiter));
  Sleep(50); // let them block
  t:=GetTickCount64;
  evShared.SetEvent;
  for i:=0 to high(th) do th[i].Wait(3000);
  Check(evReleased=length(th),'all waiters must be released, got '+IntToStr(evReleased));
  Check(GetTickCount64-t<1000,'waiters must be released promptly');
  EndTest;
end;

procedure TestLightweightEventTiming;
var
  th:IThread;
  t,elapsed:int64;
  ok:boolean;
begin
  StartTest('TLightweightEvent: set during wait, timeouts');
  evShared.Init;
  // set in the middle of a wait: returns true early
  th:=Thread.Start('EventSetter',TThreadFunc(@EventSetter));
  t:=GetTickCount64;
  ok:=evShared.WaitFor(3000);
  elapsed:=GetTickCount64-t;
  th.Wait(3000);
  Check(ok,'WaitFor must succeed when the event is set during the wait');
  Check(elapsed<1000,'WaitFor must return soon after SetEvent, took '+IntToStr(elapsed));
  // after ResetEvent a wait times out again, not much earlier or later than asked
  evShared.ResetEvent;
  t:=GetTickCount64;
  ok:=evShared.WaitFor(100);
  elapsed:=GetTickCount64-t;
  Check(not ok,'WaitFor must time out after ResetEvent');
  Check(elapsed>=80,'WaitFor(100) returned too early: '+IntToStr(elapsed));
  Check(elapsed<600,'WaitFor(100) returned too late: '+IntToStr(elapsed));
  Check(not evShared.WaitFor(0),'WaitFor(0) on a reset event must return false at once');
  EndTest;
end;

procedure TestCondVarTimeout;
var
  t,elapsed:int64;
  ok:boolean;
begin
  StartTest('TCondVar: timeout keeps the lock');
  cvLock.Init('CondLock',100);
  cvFlag.Init;
  cvLock.Enter;
  t:=GetTickCount64;
  ok:=cvFlag.Wait(cvLock,60);
  elapsed:=GetTickCount64-t;
  Check(not ok,'Wait without Signal must time out');
  Check(elapsed>=45,'Wait(60) returned too early: '+IntToStr(elapsed));
  Check(cvLock.IsLocked and (cvLock.GetOwner=GetCurrentThreadID),'the lock must be held again after Wait');
  cvLock.Leave;
  Check(not cvLock.IsLocked,'the lock must be free after Leave');
  // a Signal with no waiters is not remembered (the protected data is the memory)
  cvFlag.Signal;
  cvLock.Enter;
  ok:=cvFlag.Wait(cvLock,30);
  cvLock.Leave;
  Check(not ok,'a Signal with no waiters must not wake a later Wait');
  cvFlag.Cleanup;
  cvLock.Cleanup;
  EndTest;
end;

// Signal wakes one waiter, Broadcast wakes all of them
procedure TestCondVarSignalBroadcast;
var
  th:array[0..3] of IThread;
  i:integer;
  t:int64;
begin
  StartTest('TCondVar: Signal and Broadcast');
  cvLock.Init('CondLock',100);
  cvFlag.Init;
  // Signal: one waiter
  cvFlagSet:=false;
  cvWoken:=0;
  th[0]:=Thread.Start('FlagWaiter%',TThreadFunc(@FlagWaiter));
  Sleep(50); // let it block
  t:=GetTickCount64;
  cvLock.Enter;
  cvFlagSet:=true;
  cvFlag.Signal;
  cvLock.Leave;
  th[0].Wait(5000);
  Check(cvWoken=1,'Signal: the waiter must see the flag');
  Check(GetTickCount64-t<1000,'Signal: the waiter must wake promptly');
  // Broadcast: all waiters
  cvFlagSet:=false;
  cvWoken:=0;
  for i:=0 to high(th) do
    th[i]:=Thread.Start('FlagWaiter%',TThreadFunc(@FlagWaiter));
  Sleep(50);
  t:=GetTickCount64;
  cvLock.Enter;
  cvFlagSet:=true;
  cvFlag.Broadcast;
  cvLock.Leave;
  for i:=0 to high(th) do th[i].Wait(5000);
  Check(cvWoken=length(th),'Broadcast: all waiters must wake, got '+IntToStr(cvWoken));
  Check(GetTickCount64-t<1000,'Broadcast: waiters must wake promptly');
  cvFlag.Cleanup;
  cvLock.Cleanup;
  EndTest;
end;

// Bounded queue with two conditions on one lock: every item arrives exactly once, no lost wakeups
procedure TestCondVarProducerConsumer;
var
  th:array[0..4] of IThread;
  i:integer;
  n:int64;
begin
  StartTest('TCondVar: bounded queue, 2 producers / 3 consumers');
  cvLock.Init('CondQueue',100);
  cvHasWork.Init;
  cvHasRoom.Init;
  cvQHead:=0;
  cvQCount:=0;
  cvProducersLeft:=2;
  cvConsumedSum:=0;
  cvConsumedCount:=0;
  cvTimeouts:=0;
  for i:=0 to 2 do th[i]:=Thread.Start('QueueConsumer%',TThreadFunc(@QueueConsumer));
  for i:=3 to 4 do th[i]:=Thread.Start('QueueProducer%',TThreadFunc(@QueueProducer));
  for i:=0 to high(th) do th[i].Wait(30000);
  n:=CV_ITEMS_PER_PRODUCER;
  Check(cvConsumedCount=2*n,'all items must be consumed: '+IntToStr(cvConsumedCount));
  Check(cvConsumedSum=n*(n+1),'each item must be consumed once (sum)');
  Check(cvTimeouts=0,'lost wakeups: '+IntToStr(cvTimeouts)+' waits timed out');
  cvHasWork.Cleanup;
  cvHasRoom.Cleanup;
  cvLock.Cleanup;
  EndTest;
end;

// Wait checks the lock state and keeps the debug lock-order tracking consistent
procedure TestCondVarLockChecks;
var
  outer,inner:TLock;
  cond:TCondVar;
  raised,saved:boolean;
  t0:int64;
begin
  StartTest('TCondVar: lock checks and debug tracking');
  cond.Init;
  outer.Init('CvOuter',10);
  inner.Init('CvInner',20);
  {$IFOPT C+}
  // recursive hold: Wait would sleep with the lock still taken
  outer.Enter;
  outer.Enter;
  raised:=false;
  try
    cond.Wait(outer,10);
  except
    raised:=true;
  end;
  Check(raised,'Wait with a recursively held lock must fail (ASSERT)');
  outer.Leave;
  outer.Leave;
  Check(not outer.IsLocked,'the lock must be free after the failed Wait');
  {$ENDIF}
  saved:=debugCriticalSections;
  debugCriticalSections:=true;
  try
    // the lock chain survives a wait: no level or order errors afterwards
    raised:=false;
    try
      outer.Enter;
      cond.Wait(outer,10);
      inner.Enter; // the level check sees outer (10) as the innermost lock: 20 is fine
      inner.Leave;
      outer.Leave; // out-of-order error here if the chain was broken
    except
      raised:=true;
    end;
    Check(not raised,'Wait must keep the debug lock chain intact');
    // waiting on the outer lock while an inner one is held is reported before sleeping
    outer.Enter;
    inner.Enter;
    raised:=false;
    t0:=GetTickCount64;
    try
      cond.Wait(outer,3000);
    except
      on EError do raised:=true;
    end;
    Check(raised,'Wait on an outer lock with an inner one held must be reported');
    Check(GetTickCount64-t0<1000,'the misuse must be reported without sleeping');
    Check(outer.IsLocked and inner.IsLocked,'the failed Wait must keep both locks held');
    // the lock chain is intact: leaving in the right order raises nothing
    raised:=false;
    try
      inner.Leave;
      outer.Leave;
    except
      raised:=true;
    end;
    Check(not raised,'the failed Wait must keep the debug lock chain intact');
  finally
    debugCriticalSections:=saved;
  end;
  outer.Cleanup;
  inner.Cleanup;
  cond.Cleanup;
  EndTest;
end;

// Same as TestLockBasic but using a differently-named lock (redundant, kept for coverage).
procedure TestCritSectFunctions;
var
  cs:TLock;
begin
  StartTest('TLock methods');

  // Init/Cleanup
  cs.Init('TestCS',100);
  Check(not cs.IsLocked,'CS should not be locked after Init');

  // Enter/Leave
  cs.Enter;
  Check(cs.IsLocked,'CS should be locked after Enter');
  cs.Leave;
  Check(not cs.IsLocked,'CS should not be locked after Leave');

  cs.Cleanup;

  EndTest;
end;

// TThreadFunc overload: pass pointer parameter, verify thread executes and Wait returns.
procedure TestThreadStart;
var
  th:IThread;
  executed:boolean;
  startTime:int64;
begin
  StartTest('Thread.Start(TThreadFunc) and IThread.Wait');

  executed:=false;
  th:=Thread.Start('TestWorker',@SimpleWorker,@executed);
  Check(th<>nil,'Thread.Start should return IThread');

  // Wait should block until thread finishes
  startTime:=GetTickCount64;
  th.Wait(1000);
  Check(executed,'Thread should execute');
  Check(GetTickCount64-startTime<500,'Wait should complete quickly for simple thread');

  EndTest;
end;

// Verify CurrentThread threadvar is properly set inside the thread procedure.
// Checks Name, ID, Terminating, Paused — all should have valid initial values.
procedure TestCurrentThreadContext;
var
  th:IThread;
begin
  StartTest('CurrentThread context');

  th:=Thread.Start('ContextTest',TThreadFunc(@ContextWorker));
  th.Wait(1000);

  EndTest;
end;

// IThread.IsCurrent must answer from both sides: true in the thread it describes,
// false in any other thread.
procedure TestIsCurrent;
var
  th:IThread;
begin
  StartTest('IThread.IsCurrent');

  selfThread:=nil;
  th:=Thread.Start('IsCurrentTest',TThreadFunc(@IsCurrentWorker));
  selfThread:=th;
  th.Wait(1000);
  Check(not th.IsCurrent,'IsCurrent should be false for another thread');
  selfThread:=nil;

  EndTest;
end;

// Walks the whole registry, so it necessarily meets its own entry
function DumpWorker(ctx:TThreadContext):UIntPtr;
begin
  Thread.DumpRegistered;
  dumpReturned:=true;
  result:=0;
end;

// Inspecting a thread means suspending it, and the dump walks every registered thread
// including the one running the dump. Suspending yourself never comes back, so the
// dump must recognise and skip its own thread. Not exercised under a debugger:
// DumpRegistered skips the inspection entirely there.
procedure TestSelfDump;
var
  th:IThread;
begin
  StartTest('Thread.DumpRegistered on self');

  // Keep another registered thread alive: a self-only dump does not exercise
  // the native cross-thread diagnostic (pthread_t must never be used as a PID).
  Thread.Register('DumpMain');
  try
    dumpReturned:=false;
    th:=Thread.Start('SelfDumpTest',TThreadFunc(@DumpWorker));
    th.Wait(3000); // bounded: if the dump hangs, fail instead of blocking the run
    Check(dumpReturned,'DumpRegistered must return after reaching its own thread');
    Check(th.Status=TThreadStatus.Finished,'Cross-thread dump must finish without an exception');
  finally
    Thread.Unregister;
  end;

  EndTest;
end;

// Verify Parameter (pointer) and Tag (string) are delivered to TThreadContext.
// Both ctx argument and CurrentThread threadvar must see the same values.
procedure TestParamAndTag;
var
  th:IThread;
begin
  StartTest('Thread.Start parameter and tag');

  th:=Thread.Start('ParamTag',@ParamTagWorker,pointer(42),'hello');
  th.Wait(1000);

  EndTest;
end;

// TThreadProc overload: simple procedure with no parameters.
// Needs explicit TThreadProc(@...) cast because FPC can't disambiguate @proc alone.
procedure TestStartProc;
var
  th:IThread;
begin
  StartTest('Thread.Start(TThreadProc)');

  simpleProcExecuted:=false;
  th:=Thread.Start('ProcWorker',TThreadProc(@SimpleProcWorker));
  th.Wait(1000);
  Check(simpleProcExecuted,'Simple procedure should execute');

  EndTest;
end;

// TThreadMethod overload: pass an object method directly (no @ needed).
// Object must outlive the thread — here we Wait before Free.
procedure TestStartMethod;
var
  th:IThread;
  obj:TTestObj;
begin
  StartTest('Thread.Start(TThreadMethod)');

  obj:=TTestObj.Create;
  try
    th:=Thread.Start('MethodWorker',obj.Run);
    th.Wait(1000);
    Check(obj.executed,'Object method should execute');
  finally
    obj.Free;
  end;

  EndTest;
end;

// Terminate sets a flag that the thread polls via CurrentThread.Terminating.
// Thread should exit promptly (within one Sleep cycle).
procedure TestThreadTermination;
var
  th:IThread;
  startTime:int64;
begin
  StartTest('IThread.Terminate');

  th:=Thread.Start('TermTest',TThreadFunc(@LongRunningWorker));
  Sleep(50); // let thread start

  startTime:=GetTickCount64;
  th.Terminate;
  th.Wait(1000);
  Check(GetTickCount64-startTime<500,'Thread should terminate quickly after Terminate call');

  EndTest;
end;

// Wait(timeout) should return on timeout without forcing completion.
// A later full wait must observe normal Finished status.
procedure TestThreadWaitTimeout;
var
  th:IThread;
  startTime,elapsed:int64;
begin
  StartTest('IThread.Wait timeout');

  th:=Thread.Start('WaitTimeout',TThreadFunc(@SlowWorker));
  startTime:=GetTickCount64;
  th.Wait(20); // intentionally short timeout
  elapsed:=GetTickCount64-startTime;
  Check(elapsed<200,'Wait(timeout) should return near timeout, not block until completion');
  Check(th.Status=TThreadStatus.Running,'Thread should still be running after short timeout');

  th.Wait(2000);
  Check(th.Status=TThreadStatus.Finished,'Thread should finish after full wait');

  EndTest;
end;

// Callbacks that finish before Thread.Start returns (RQ-23 of the Racing channel).
// The worker's exit races the tail of Thread.Start: the handle and the registry entry
// must stay valid whatever the order, and every thread must unregister.
var
  fastFinished:integer; // threads unregistered so far (counted by onThreadFinished)

procedure EmptyProc;
begin
end;

procedure CountFinished(threadID:TThreadIdent;const threadName:String8);
begin
  Atomic.Inc(fastFinished);
end;

// wait until count threads have unregistered (bounded by timeout)
procedure WaitFastFinished(count:integer;timeout:integer=5000);
var
  startTime:int64;
begin
  startTime:=GetTickCount64;
  while (Atomic.CmpExchange(fastFinished,0,0)<count) and (GetTickCount64-startTime<timeout) do
    Sleep(1);
end;

{$IF DEFINED(FPC) AND DEFINED(MSWINDOWS)}
var
  reservedStack,committedStack:UIntPtr;

procedure InspectStack;
var
  info:TMemoryBasicInformation;
  base,addr:UIntPtr;
begin
  if VirtualQuery(@info,info,sizeof(info))=0 then exit;
  base:=UIntPtr(info.AllocationBase);
  addr:=base;
  while VirtualQuery(pointer(addr),info,sizeof(info))<>0 do begin
    if UIntPtr(info.AllocationBase)<>base then break;
    if info.State=MEM_COMMIT then inc(committedStack,info.RegionSize);
    inc(addr,info.RegionSize);
  end;
  reservedStack:=addr-base;
end;

procedure TestStackReservation;
var
  th:IThread;
begin
  StartTest('Thread.Start stack reservation');
  reservedStack:=0;
  committedStack:=0;
  th:=Thread.Start('StackProbe',TThreadProc(@InspectStack));
  th.Wait(5000);
  Check(reservedStack=1024*1024,'1 MiB reserved');
  Check((committedStack>0) and (committedStack<reservedStack),'commit grows on demand');
  EndTest;
end;
{$ENDIF}

procedure TestFastThreadStart;
const
  N=300;
  BATCH=50; // bound simultaneous workers on Win32
  TOTAL=N*2+N div 10;
var
  th:IThread;
  i,badWait,badError:integer;
  oldHook:TThreadFinishedProc;
begin
  StartTest('Thread.Start with instantly finishing callbacks');

  oldHook:=onThreadFinished;
  onThreadFinished:=CountFinished;
  fastFinished:=0;

  // Wait right after Start
  badWait:=0;
  for i:=1 to N do begin
    th:=Thread.Start('FastWait',TThreadProc(@EmptyProc));
    th.Wait(2000);
    if th.Status<>TThreadStatus.Finished then inc(badWait);
  end;
  th:=nil;
  Check(badWait=0,'Every instant thread should be Finished after Wait');

  // the caller drops the handle at once; the thread still runs to the end
  for i:=1 to N do begin
    th:=Thread.Start('FastDrop',TThreadFunc(@SimpleWorker));
    th:=nil;
    if i mod BATCH=0 then WaitFastFinished(N+i);
  end;

  // callback reports an error and exits at once
  badError:=0;
  for i:=1 to N div 10 do begin
    th:=Thread.Start('FastError',TThreadProc(@ErrorWorker));
    th.Wait(2000);
    if th.Status<>TThreadStatus.Error then inc(badError);
  end;
  th:=nil;
  Check(badError=0,'Instant failing thread should report Error');

  WaitFastFinished(TOTAL);
  Check(fastFinished=TOTAL,'Every instant thread should unregister');

  onThreadFinished:=oldHook;
  EndTest;
end;

// 3 threads increment shared counter 100 times each under a TLock.
// Final counter must be exactly 300 — any miss means lock is broken.
// ============================================================================
// Atomic from several threads
// ============================================================================
const
  ATOMIC_THREADS=4;
  ATOMIC_ROUNDS=100000;
  PUSH_NODES=20000; // per thread
  MAILBOX_ROUNDS=20000;
  MAILBOX_SIZE=16;
  SPIN_LIMIT=200000000; // a wait loop that never sees the value: fail instead of hanging
type
  PStackNode=^TStackNode;
  TStackNode=record
    next:pointer;
    seen:integer;
  end;
var
  atomicCounter:longint;
  stackTop:pointer;
  stackNodes:array of TStackNode;
  mailbox:array[0..MAILBOX_SIZE-1] of longint;
  mailboxSeq,mailboxAck:longint;
  mailboxTorn,mailboxTimeout:longint;

function AddWorker(ctx:TThreadContext):UIntPtr;
var
  i:integer;
begin
  for i:=1 to ATOMIC_ROUNDS do begin
    Atomic.Add(atomicCounter,3);
    Atomic.Sub(atomicCounter,1);
  end;
  result:=0;
end;

// push-only Treiber stack: CAS of the top pointer (no pops, so no ABA)
function PushWorker(ctx:TThreadContext):UIntPtr;
var
  i,base:integer;
  node:PStackNode;
  old:pointer;
begin
  base:=integer(UIntPtr(ctx.Parameter))*PUSH_NODES;
  for i:=0 to PUSH_NODES-1 do begin
    node:=@stackNodes[base+i];
    repeat
      old:=Atomic.Load(stackTop);
      node.next:=old;
    until Atomic.CmpExchange(stackTop,node,old)=old;
  end;
  result:=0;
end;

// waits until target=value; false if it never comes
function WaitValue(var target:longint; value:longint):boolean;
var
  spins:integer;
begin
  spins:=0;
  while Atomic.Load(target)<>value do begin
    inc(spins);
    if spins>=SPIN_LIMIT then exit(false);
    if spins and 1023=0 then Sleep(0);
  end;
  result:=true;
end;

// message passing: plain writes of the data, then Store (release) of the sequence number
function MailboxProducer(ctx:TThreadContext):UIntPtr;
var
  r,k:integer;
begin
  for r:=1 to MAILBOX_ROUNDS do begin
    if not WaitValue(mailboxAck,r-1) then begin
      Atomic.Inc(mailboxTimeout); break;
    end;
    for k:=0 to MAILBOX_SIZE-1 do mailbox[k]:=r*MAILBOX_SIZE+k;
    Atomic.Store(mailboxSeq,r);
  end;
  result:=0;
end;

// Load (acquire) of the sequence number, then plain reads must see that round's data
function MailboxConsumer(ctx:TThreadContext):UIntPtr;
var
  r,k:integer;
begin
  for r:=1 to MAILBOX_ROUNDS do begin
    if not WaitValue(mailboxSeq,r) then begin
      Atomic.Inc(mailboxTimeout); break;
    end;
    for k:=0 to MAILBOX_SIZE-1 do
      if mailbox[k]<>r*MAILBOX_SIZE+k then Atomic.Inc(mailboxTorn);
    Atomic.Store(mailboxAck,r);
  end;
  result:=0;
end;

procedure TestAtomicThreads;
var
  th:array[0..ATOMIC_THREADS-1] of IThread;
  producer,consumer:IThread;
  i,count,duplicates,missing:integer;
  node:PStackNode;
begin
  StartTest('Atomic from multiple threads');

  atomicCounter:=0;
  for i:=0 to ATOMIC_THREADS-1 do th[i]:=Thread.Start('Add%',TThreadFunc(@AddWorker));
  for i:=0 to ATOMIC_THREADS-1 do th[i].Wait;
  Check(atomicCounter=ATOMIC_THREADS*ATOMIC_ROUNDS*2,'Add/Sub lose no updates');

  SetLength(stackNodes,ATOMIC_THREADS*PUSH_NODES);
  stackTop:=nil;
  for i:=0 to ATOMIC_THREADS-1 do th[i]:=Thread.Start('Push%',TThreadFunc(@PushWorker),pointer(UIntPtr(i)));
  for i:=0 to ATOMIC_THREADS-1 do th[i].Wait;
  count:=0; duplicates:=0;
  node:=stackTop;
  while (node<>nil) and (count<=length(stackNodes)) do begin
    inc(count);
    inc(node.seen);
    if node.seen>1 then inc(duplicates);
    node:=node.next;
  end;
  missing:=0;
  for i:=0 to high(stackNodes) do
    if stackNodes[i].seen=0 then inc(missing);
  Check(count=length(stackNodes),'pointer CAS stack holds every pushed node');
  Check((duplicates=0) and (missing=0),'pointer CAS stack: each node exactly once');

  mailboxSeq:=0; mailboxAck:=0; mailboxTorn:=0; mailboxTimeout:=0;
  consumer:=Thread.Start('MailboxConsumer',TThreadFunc(@MailboxConsumer));
  producer:=Thread.Start('MailboxProducer',TThreadFunc(@MailboxProducer));
  producer.Wait;
  consumer.Wait;
  Check(mailboxTimeout=0,'Load re-reads the variable in a wait loop');
  Check(mailboxTorn=0,'Store/Load pass the data written before the Store');

  EndTest;
end;

procedure TestMultithreadedLock;
var
  th1,th2,th3:IThread;
begin
  StartTest('TLock from multiple threads');

  sharedLock.Init('SharedLock',100);
  sharedCounter:=0;

  // Start 3 threads, each increments counter 100 times
  th1:=Thread.Start('Worker1',TThreadFunc(@IncrementWorker));
  th2:=Thread.Start('Worker2',TThreadFunc(@IncrementWorker));
  th3:=Thread.Start('Worker3',TThreadFunc(@IncrementWorker));

  th1.Wait;
  th2.Wait;
  th3.Wait;

  Check(sharedCounter=300,'Counter should be 300 with proper locking');

  sharedLock.Cleanup;

  EndTest;
end;

// Name patterns: plain name preserved as-is, % pattern auto-increments (Worker1, Worker2...).
procedure TestThreadNames;
var
  th1,th2,th3:IThread;
  name1,name2,name3:string;
begin
  StartTest('Thread name patterns');

  // Simple name
  th1:=Thread.Start('SimpleName',TThreadFunc(@SimpleWorker));
  Sleep(10); // wait for thread registration
  name1:=th1.Name;
  Check(name1='SimpleName','Simple name should be preserved');

  // Pattern % - auto-increment
  th2:=Thread.Start('Worker%',TThreadFunc(@SimpleWorker));
  th3:=Thread.Start('Worker%',TThreadFunc(@SimpleWorker));
  Sleep(10);
  name2:=th2.Name;
  name3:=th3.Name;
  Check(name2='Worker1','First % pattern should be Worker1');
  Check(name3='Worker2','Second % pattern should be Worker2');

  th1.Wait;
  th2.Wait;
  th3.Wait;

  EndTest;
end;

// Test # pattern: name numbers are reused after thread finishes and unregisters.
// Both th1 and th2 must be fully finished (Wait) before starting th3,
// otherwise their names are still in the registry and won't be reused.
procedure TestThreadNamesReuse;
var
  th1,th2,th3:IThread;
  name1,name2,name3:string;
  i:integer;
begin
  StartTest('Thread name # pattern (reuse)');

  // start two threads — get Task1 and Task2
  th1:=Thread.Start('Task#',TThreadFunc(@SimpleWorker));
  th2:=Thread.Start('Task#',TThreadFunc(@SimpleWorker));
  Sleep(10);
  name1:=th1.Name;
  name2:=th2.Name;
  Check(name1='Task1','First # pattern should be Task1');
  Check(name2='Task2','Second # pattern should be Task2');

  // Wait for BOTH threads to fully finish and unregister
  th1.Wait(2000);
  th2.Wait(2000);

  // start new thread — should reuse Task1 (smallest free)
  th3:=Thread.Start('Task#',TThreadFunc(@SimpleWorker));
  Sleep(10);
  name3:=th3.Name;
  Check(name3='Task1','After both finish, Task1 should be reused');

  th3.Wait;

  EndTest;
end;

// Verify that thread status transitions to Finished after Wait.
// This is a fundamental invariant: if Wait returns, the thread must be done.
// Tests all callable overloads to ensure none leaves status stuck at Running.
procedure TestThreadFinalization;
var
  th:IThread;
  executed:boolean;
  obj:TTestObj;
begin
  StartTest('Thread finalization');

  // TThreadFunc overload
  executed:=false;
  th:=Thread.Start('FinFunc',@SimpleWorker,@executed);
  th.Wait(2000);
  Check(executed,'TThreadFunc: should have executed');
  Check(th.Status=TThreadStatus.Finished,'TThreadFunc: status should be Finished');

  // TThreadProc overload
  simpleProcExecuted:=false;
  th:=Thread.Start('FinProc',TThreadProc(@SimpleProcWorker));
  th.Wait(2000);
  Check(simpleProcExecuted,'TThreadProc: should have executed');
  Check(th.Status=TThreadStatus.Finished,'TThreadProc: status should be Finished');

  // TThreadMethod overload
  obj:=TTestObj.Create;
  try
    th:=Thread.Start('FinMethod',obj.Run);
    th.Wait(2000);
    Check(obj.executed,'TThreadMethod: should have executed');
    Check(th.Status=TThreadStatus.Finished,'TThreadMethod: status should be Finished');
  finally
    obj.Free;
  end;

  EndTest;
end;

// Verify that SetError inside a thread sets Error status and thread still finalizes.
// Pattern: catch exception in worker, call CurrentThread.SetError, let thread exit.
// After Wait, creator sees Status=Error (not Running or Finished).
procedure TestThreadException;
var
  th:IThread;
  st:TThreadStatus;
  errorText:string;
begin
  StartTest('Thread exception handling');

  errorReported.Init;
  allowFinish.Init;
  th:=Thread.Start('ErrorTest',TThreadProc(@HeldErrorWorker));
  try
    Check(errorReported.WaitFor(2000),'worker reported an error');
    Check(th.Status=TThreadStatus.Error,'error is visible before completion');
    th.Wait(0);
    Check(th.IsRunning,'a worker can still be running after SetError');
  finally
    allowFinish.SetEvent;
    th.Wait(2000);
  end;
  st:=th.Status;
  Check(not th.IsRunning,'SetError: should not be running after Wait');
  Check(st=TThreadStatus.Error,'SetError: status should be Error');

  // Unhandled exception: wrapper catches it and calls SetError automatically
  // Under Delphi IDE with break-on-exception, debugger pause time affects this:
  // long pause can make Wait(5000) timeout before thread resumes and sets Error.
  th:=Thread.Start('RaiseTest',TThreadProc(@RaisingWorker));
  th.Wait(5000);
  st:=th.Status;
  Check(st=TThreadStatus.Error,'Unhandled raise: status should be Error');
  errorText:=string(th.StatusText);
  Check(Pos('Exception: [',errorText)=1,'Unhandled raise: status should include class and address');
  Check(Pos('deliberate unhandled exception',errorText)>0,
    'Unhandled raise: status should include exception message');

  EndTest;
end;

begin
  try
    writeln('=== Testing Apus.Threads ===');
    writeln;

    // Thread finalization (run first to catch fundamental issues)
    TestThreadFinalization;
    TestThreadException;

    // Lock tests
    TestLockBasic;
    TestLockRecursive;
    TestLockOwner;
    TestLockLevels;
    TestCritSectFunctions;

    // Thread management tests
    TestThreadRegistration;
    TestThreadStart;
    TestCurrentThreadContext;
    TestIsCurrent;
    TestSelfDump;
    TestParamAndTag;
    TestStartProc;
    TestStartMethod;
    TestThreadTermination;
    TestThreadWaitTimeout;
    {$IF DEFINED(FPC) AND DEFINED(MSWINDOWS)}TestStackReservation;{$ENDIF}
    TestFastThreadStart;

    // Thread naming tests
    TestThreadNames;
    TestThreadNamesReuse;

    // Multithreading tests
    TestMultithreadedLock;
    TestAtomicThreads;

    // RW-lock tests
    TestRWLock;
    TestRWLockD;
    TestLightweightEvent;
    TestLightweightEventWaiters;
    TestLightweightEventTiming;

    // Condition variable tests
    TestCondVarTimeout;
    TestCondVarSignalBroadcast;
    TestCondVarProducerConsumer;
    TestCondVarLockChecks;

    // Utility tests
    TestWaitFor;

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
