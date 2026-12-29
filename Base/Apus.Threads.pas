// Thread synchronization and management - locks, events, and thread utilities for concurrent code
//
// SCOPE: Building blocks for multithreaded applications - critical sections, reader-writer locks,
// events, thread registry with deadlock detection. Used by applications and libraries that need
// thread-safe operations or manage worker threads.
//
// ADD HERE: Synchronization primitives (locks, semaphores, barriers), thread management,
// deadlock detection, thread-local storage.
// DON'T ADD: High-level concurrency (thread pools, async/await), parallel algorithms,
// application-specific threading logic.
//
// Contains: TLock (critical section with debug), TRWLock (cross-platform RW-lock, lean),
// TRWLockD (RW-lock with debug: name, caller tracking, assertions), TLightweightEvent,
// TCondVar (condition variable over TLock),
// Thread scope (Register/Unregister/Ping/GetName), WaitFor utility, deadlock detection via level checking.
//
// Copyright (C) 2004-2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.Threads;
interface
uses Apus.Core, SysUtils{$IFDEF MSWINDOWS}, Windows{$ENDIF}{$IFDEF UNIX}, pthreads{$ENDIF};

{$IF Declared(SRWLOCK)}
{$DEFINE USE_SRW}  // Disable this to debug fallback RW lock
{$ENDIF}
{$IF Defined(UNIX) and Declared(pthread_rwlock_t)}
{$DEFINE USE_PTHREAD_RWLOCK}
{$ENDIF}

type
  PLock=^TLock;

  // Enhanced critical section with debug support and deadlock detection
  // Use lock.Init/Cleanup to initialize/finalize
  // Use lock.Enter/Leave for locking
  TLock=record
  private
    crs:TRTLCriticalSection;
    caller:UIntPtr;     // address where lock was attempted
    owner:UIntPtr;      // address where lock was acquired
    {$IFNDEF MSWINDOWS}
    owningThread:TThreadIdent;
    {$ENDIF}
    tryingThread:TThreadIdent;  // thread trying to acquire the lock
    timeout:int64;         // tick to terminate
    lockCount:integer;  // recursion counter
    level:integer;      // level for deadlock prevention (higher = lower-level code)
    prevSection:PLock;  // lock that was innermost in the owner thread before this one (debug)
    tracked:boolean;    // pushed to the owner thread's lock chain (debugCriticalSections)
    function GetSysLockCount:integer; inline;
    function GetSysOwner:TThreadIdent; inline;
    function GetOwningThread:TThreadIdent; inline;
    // bookkeeping right after the OS lock is taken / right before it is released
    // (shared by Enter/Leave and TCondVar.Wait, which releases and retakes the OS lock itself)
    procedure Acquired(callerAddr:pointer; threadID:TThreadIdent);
    function Releasing:PLock; // returns the innermost lock if this one is left out of order
  public
    name:String8;       // section name
    procedure Init(const aName:String8; aLevel:integer=100);
    procedure Cleanup;
    procedure Enter(callerAddr:pointer=nil);
    procedure Leave;
    function IsLocked:boolean; inline;
    function GetOwner:TThreadIdent; inline;
  end;

  // Cross-platform reader-writer lock — lean version for production use.
  // Multiple concurrent readers; exclusive writer blocks all readers and writers.
  // Not reentrant: calling EnterWrite while already holding any lock on this instance
  // will deadlock (SRWLock and pthread_rwlock_t are not reentrant by design).
  // For lock name, caller tracking and consistency assertions in development: use TRWLockD.
  // Always call Init before use and Cleanup when done.
  TRWLock=record
  private
   {$IF Defined(USE_SRW)}
   lock:SRWLock;          // OS SRW lock (Vista+) — zero overhead, no allocation
   {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
   rwl:pthread_rwlock_t;  // POSIX RW lock
   {$ELSE}
   // Software RW-lock using atomic CAS: state>0 = reader count, -1 = writer, 0 = free.
   // Writer-preference: when writers are pending, new readers are blocked.
   state:integer;
   pendingWriters:integer;
   {$ENDIF}
  public
   // name is accepted for API compatibility with TRWLockD but not stored
   procedure Init(const aName:String8='');
   procedure Cleanup;
   procedure EnterRead;
   procedure LeaveRead;
   procedure EnterWrite;
   procedure LeaveWrite;
  end;

  // Debug reader-writer lock — drop-in replacement for TRWLock with diagnostics.
  // Stores lock name, tracks caller return addresses, reader count, writer thread ID.
  // Use when debugging concurrency: replace 'var x: TRWLock' with 'var x: TRWLockD'.
  // Both types have identical method signatures — no other call-site changes needed.
  // Assertions fire on: reentrant EnterWrite (would deadlock), read->write upgrade
  // from same thread (would deadlock), LeaveWrite from wrong thread, LeaveRead with
  // no active readers, Cleanup with locks still held.
  TRWLockD=record
  private
   {$IF Defined(USE_SRW)}
   lock:SRWLock;
   {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
   rwl:pthread_rwlock_t;
   {$ELSE}
   state:integer; // same software RW-lock as TRWLock fallback
   pendingWriters:integer;
   {$ENDIF}
  public
   // debug state — public so you can inspect it in the debugger or from tests
   name:String8;
   writerThread:TThreadIdent;  // thread currently holding write lock (0 = unlocked)
   readerCount:integer;     // number of active concurrent readers
   lastWriteCaller:pointer; // return address of most recent EnterWrite call
   lastReadCaller:pointer;  // return address of most recent EnterRead call
   procedure Init(const aName:String8='');
   procedure Cleanup;
   procedure EnterRead;
   procedure LeaveRead;
   procedure EnterWrite;
   procedure LeaveWrite;
  end;

  // Lightweight manual-reset event: SetEvent releases EVERY waiter, the event stays set until
  // ResetEvent. Meant for one-shot "done" signals (thread finished, request completed).
  // Everything written before SetEvent is visible after a successful WaitFor.
  // No OS object: Init is required (a forgotten Init on heap memory usually "works" by luck).
  // Waits without polling: WaitOnAddress (Windows 8+), futex (Linux/Android), a shared table
  // of pthread condition variables (macOS, iOS, other Unix).
  // For "wake one waiter" (worker pools) use TCondVar, not this type.
  TLightweightEvent=record
  private
    state:integer; // 0=reset, 1=set
  public
    procedure Init;
    procedure SetEvent;
    procedure ResetEvent;
    // Returns true if the event is set, false on timeout (never returns early on a spurious wakeup)
    function WaitFor(timeoutMs:cardinal=$FFFFFFFF):boolean;
  end;

  // Condition variable bound to a TLock: lets a thread sleep until some condition over data
  // protected by that lock changes. Wait atomically releases the lock and sleeps, then
  // reacquires the lock before returning. Keeps no state: a Signal with no waiters is lost,
  // the "memory" is the protected data itself. Spurious wakeups are possible: always wait in
  // a loop that rechecks the condition under the lock:
  //   lock.Enter;
  //   while not Condition do cond.Wait(lock);
  //   ... lock.Leave;
  // Use one TCondVar per distinct condition ("has work", "has room"), all on the same lock.
  // Windows: CONDITION_VARIABLE; Unix: pthread_cond_t (monotonic clock on Linux/Android,
  // relative wait on macOS). Init/Cleanup are required; don't copy an initialized TCondVar.
  TCondVar=record
  private
    // Windows: the CONDITION_VARIABLE itself (pointer-sized); Unix: a heap pthread_cond_t
    // (its type lives in unixtype, which the interface does not use)
    cv:pointer;
  public
    procedure Init;
    procedure Cleanup;
    // The calling thread must hold lock exactly once (ASSERT): a recursive hold would keep the
    // lock taken while sleeping. With debugCriticalSections, waiting while a lock taken after
    // this one is still held raises EError at once (nothing is released, the lock stays held).
    // Returns false on timeout; true when woken (possibly spuriously)
    function Wait(var lock:TLock; timeoutMs:cardinal=$FFFFFFFF):boolean;
    procedure Signal;    // wake one waiter (if any)
    procedure Broadcast; // wake all waiters
  end;

  {$SCOPEDENUMS ON}
  // Thread completion status (use as TThreadStatus.Running etc.)
  TThreadStatus=(Running, Finished, Error);

  // Thread context accessible from within thread procedure (NOT interface - simple record)
  // Use CurrentThread to access the context inside a thread procedure
  // TThreadData is internal - not exposed in interface
  TThreadContext=record
  private
    data:pointer; // PThreadData - internal type kept in implementation
  public
    // User-provided launch parameters (set by Thread.Start, read-only in thread)
    function Parameter:pointer;
    function Tag:String8;
    // Thread state
    function Terminating:boolean;
    function Paused:boolean;
    function Name:String8;
    function ID:TThreadIdent;
    // Status setters - call from within thread procedure to update status
    procedure SetProgress(p:single);             // progress 0..1
    procedure SetStatusText(const txt:String8);  // spinlock-protected
    procedure SetResult(const data:TBytes);      // single write only
    procedure SetObject(obj:TObject);            // set custom result object
    procedure SetError(const msg:String8);       // set error status + message
  end;

  // Thread callable types
  //
  // IMPORTANT: signature must match exactly. Passing a mismatched function
  // (e.g. a parameterless procedure via @Foo to TThreadFunc overload) will compile
  // with a typecast but corrupt the stack at runtime — the wrapper will push
  // a TThreadContext argument that the callee doesn't expect.
  // Use the appropriate overload instead:
  //   Thread.Start(name, @MyFunc, param)    — TThreadFunc (function with ctx)
  //   Thread.Start(name, @MyProc)           — TThreadProc (procedure, no params)
  //   Thread.Start(name, obj.Method)        — TThreadMethod (method of object)
  //
  // When FPC can't disambiguate @Proc between overloads, use an explicit cast:
  //   Thread.Start(name, TThreadProc(@MyProc))
  //   Thread.Start(name, TThreadFunc(@MyFunc))
  //
  TThreadFunc=function(ctx:TThreadContext):UIntPtr; // full form: receives context, returns value
  TThreadProc=procedure;                            // simple procedure, no params
  TThreadMethod=procedure of object;                // method of object
  // Notification that a registered thread exits (see onThreadFinished)
  TThreadFinishedProc=procedure(threadID:TThreadIdent;const threadName:String8);

  // Thread control interface for thread creator
  IThread=interface ['{B8E5C8A0-1234-4567-89AB-123456789ABC}']
    procedure Wait(timeout:cardinal=$FFFFFFFF);
    procedure Terminate; // signal termination via flag
    procedure Kill; // force terminate (dangerous!)
    procedure Pause; // toggle paused flag
    function GetName:String8;
    function GetID:TThreadIdent;
    function IsRunning:boolean; // true until completion, even after SetError
    function IsCurrent:boolean; // true if the calling thread is this one
    // Status polling
    function GetStatus:TThreadStatus;
    function GetStatusText:String8;    // spinlock-protected
    function GetProgress:single;
    function GetResultData:TBytes;     // valid after status=Finished
    function TakeObject:TObject;       // take custom object (transfers ownership, clears internal ref)
    property Name:String8 read GetName;
    property ID:TThreadIdent read GetID;
    property Status:TThreadStatus read GetStatus;
    property StatusText:String8 read GetStatusText;
    property Progress:single read GetProgress;
    property ResultData:TBytes read GetResultData;
  end;

  // Thread management scope
  //
  // Thread.Start overloads — choose the simplest form that fits:
  //   @MyFunc, param, tag  — full form with context, pointer and string params
  //   @MyProc              — fire-and-forget, use CurrentThread for context
  //   obj.Method           — runs a method; object must outlive the thread
  //   anonymous proc       — Delphi only; captured vars must remain valid
  //
  Thread=record
    class function Start(const name:String8; func:TThreadFunc; parameter:pointer=nil; const tag:String8=''):IThread; overload; static;
    class function Start(const name:String8; proc:TThreadProc):IThread; overload; static;
    class function Start(const name:String8; method:TThreadMethod):IThread; overload; static;
    {$IFDEF DELPHI}
    class function Start(const name:String8; action:TProc):IThread; overload; static;
    {$ENDIF}
    class procedure Register(const name:string; handle:THandle=0); static;
    class procedure Unregister; static;
    class procedure Ping; static;
    // Bracket a call whose duration the OS owns (the modal window move/resize loop, a
    // system dialog): the watchdog stops watching this thread in between. Must be paired.
    class procedure SuspendWatchdog; static;
    class procedure ResumeWatchdog; static;
    class function GetName(threadID:TThreadIdent=0):string; static;
    class procedure DumpRegistered; static; // dump all registered threads to log
    class procedure DumpLocks; static; // dump all locks state to log
    class procedure CheckTimeouts; static; // check for lock timeouts
    class procedure WaitUntilNotNil(var p; maxTime:integer=1000000); static; // wait until p<>nil
    class procedure TerminateAll(timeout:integer=1000; forceKill:boolean=false); static; // terminate all threads
  end;

  {$IFDEF DELPHI}
  // RAII lock (Delphi 10.4+ only)
  TScopedLock = record
    lock: PLock;
    class function Create(ALock: PLock): TScopedLock; static;
    class operator Initialize(out Dest: TScopedLock);
    class operator Finalize(var Dest: TScopedLock);
    class operator Assign(var Dest: TScopedLock; const [ref] Src: TScopedLock);
  end;
  {$ENDIF}

var
  // Enable to check critical section levels to prevent potential deadlocks
  // This slows down critical sections - use carefully
  debugCriticalSections:boolean=false;

  // Called from the exiting thread when a registered thread finishes. Apus.EventMan sets it
  // to drop the thread's handlers and queued events. A unit that sets this hook must clear
  // it in its finalization: threads may still exit after that unit is finalized.
  onThreadFinished:TThreadFinishedProc;

threadvar
  // Current thread context (accessible from within thread procedure)
  CurrentThread:TThreadContext;

// Configuration
implementation
uses Classes, Apus.Strings, Apus.Conv, Apus.Log
    {$IFDEF UNIX}, unixtype, BaseUnix{$ENDIF}
    {$IFDEF LINUX}, Syscall{$ENDIF}
    {$IF DEFINED(LINUX) OR DEFINED(ANDROID)}, Linux{$IFEND}
    {$IFDEF ANDROID}, Apus.Android{$ENDIF};

const
  INFINITE = $FFFFFFFF; // timeout constant (same as Windows INFINITE)

{$IFDEF MSWINDOWS}
// WaitOnAddress API (Windows 8+)
function WaitOnAddress(Address:pointer; CompareAddress:pointer; AddressSize:NativeUInt; dwMilliseconds:DWORD):BOOL;
  stdcall; external 'API-MS-Win-Core-Synch-l1-2-0.dll' name 'WaitOnAddress';
  procedure WakeByAddressSingle(Address:pointer);
  stdcall; external 'API-MS-Win-Core-Synch-l1-2-0.dll' name 'WakeByAddressSingle';
  procedure WakeByAddressAll(Address:pointer);
  stdcall; external 'API-MS-Win-Core-Synch-l1-2-0.dll' name 'WakeByAddressAll';

// Condition variables (Vista+); own names: the Windows units declare them with differing types
procedure WinInitCondVar(cv:pointer); stdcall; external 'kernel32.dll' name 'InitializeConditionVariable';
function WinSleepCondVarCS(cv:pointer; cs:pointer; ms:DWORD):BOOL; stdcall; external 'kernel32.dll' name 'SleepConditionVariableCS';
procedure WinWakeCondVar(cv:pointer); stdcall; external 'kernel32.dll' name 'WakeConditionVariable';
procedure WinWakeAllCondVar(cv:pointer); stdcall; external 'kernel32.dll' name 'WakeAllConditionVariable';
{$ENDIF}

{$IFDEF UNIX}
  {$IF DEFINED(LINUX) OR DEFINED(ANDROID)}
// Timed waits run on CLOCK_MONOTONIC: changing the wall clock must not break timeouts
function pthread_condattr_setclock(attr:Ppthread_condattr_t; clockID:cint):cint;
  cdecl; external {$IFDEF ANDROID}'c'{$ELSE}'pthread'{$ENDIF};
  {$ELSEIF DEFINED(DARWIN)}
// macOS/iOS have no pthread_condattr_setclock: a relative wait does not depend on the wall clock
function pthread_cond_timedwait_relative_np(cond:Ppthread_cond_t; mutex:Ppthread_mutex_t; reltime:Ptimespec):cint;
  cdecl; external 'c';
function clock_gettime(clockID:longint; timeSpec:Ptimespec):longint; cdecl; external 'c';
  {$IFEND}
{$ENDIF}

{$IF DEFINED(LINUX)}
const
  FUTEX_WAIT_PRIVATE=128; // FUTEX_WAIT or FUTEX_PRIVATE_FLAG
  FUTEX_WAKE_PRIVATE=129; // FUTEX_WAKE or FUTEX_PRIVATE_FLAG
{$IFEND}

// Monotonic milliseconds from the OS clock. Not CoreTime.Ticks: tests may override that one
// (TIME_OVERRIDE), and a frozen clock would make every timed wait endless
function MonoMs:int64;
{$IFDEF MSWINDOWS}
begin
  result:=GetTickCount64;
end;
{$ELSE}
var
  ts:timespec;
begin
  clock_gettime({$IFDEF DARWIN}6{$ELSE}CLOCK_MONOTONIC{$ENDIF},@ts);
  result:=int64(ts.tv_sec)*1000+ts.tv_nsec div 1000000;
end;
{$ENDIF}

{$IFDEF UNIX}
// Creates a condvar on the clock CondTimedWait computes deadlines with
procedure InitCond(cond:Ppthread_cond_t);
{$IF DEFINED(LINUX) OR DEFINED(ANDROID)}
var
  attr:pthread_condattr_t;
begin
  pthread_condattr_init(@attr);
  pthread_condattr_setclock(@attr,CLOCK_MONOTONIC);
  pthread_cond_init(cond,@attr);
  pthread_condattr_destroy(@attr);
end;
{$ELSE}
begin
  pthread_cond_init(cond,nil);
end;
{$IFEND}

// Waits on cond with mutex held (the caller rechecks its condition). False on timeout
function CondTimedWait(cond:Ppthread_cond_t; mutex:Ppthread_mutex_t; timeoutMs:cardinal):boolean;
var
  ts:timespec;
  res:cint;
  {$IF NOT DEFINED(DARWIN) AND NOT DEFINED(LINUX) AND NOT DEFINED(ANDROID)}
  tv:timeval;
  {$IFEND}
begin
  if timeoutMs=INFINITE then begin
    pthread_cond_wait(cond,mutex);
    exit(true);
  end;
  {$IFDEF DARWIN}
  ts.tv_sec:=timeoutMs div 1000;
  ts.tv_nsec:=(timeoutMs mod 1000)*1000000;
  res:=pthread_cond_timedwait_relative_np(cond,mutex,@ts);
  {$ELSE}
  {$IF DEFINED(LINUX) OR DEFINED(ANDROID)}
  clock_gettime(CLOCK_MONOTONIC,@ts); // the condvar is created with this clock
  {$ELSE}
  fpgettimeofday(@tv,nil); // other Unix: default (realtime) clock
  ts.tv_sec:=tv.tv_sec;
  ts.tv_nsec:=tv.tv_usec*1000;
  {$IFEND}
  inc(ts.tv_sec,timeoutMs div 1000);
  inc(ts.tv_nsec,(timeoutMs mod 1000)*1000000);
  if ts.tv_nsec>=1000000000 then begin
    dec(ts.tv_nsec,1000000000);
    inc(ts.tv_sec);
  end;
  res:=pthread_cond_timedwait(cond,mutex,@ts);
  {$ENDIF}
  result:=res<>ESysETIMEDOUT;
end;
{$ENDIF}

{$IF DEFINED(UNIX) AND NOT DEFINED(LINUX)}
// TLightweightEvent without futex: a waiter sleeps on a condvar picked by the event address.
// SetEvent writes the state and then broadcasts under the same mutex, and a waiter checks the
// state under that mutex, so no wakeup is lost. Events sharing a slot just wake each other
// spuriously (WaitFor loops). No per-event OS object, so the event still needs only Init.
const
  PARK_SLOTS=16;
var
  parkMutex:array[0..PARK_SLOTS-1] of pthread_mutex_t;
  parkCond:array[0..PARK_SLOTS-1] of pthread_cond_t;

procedure InitParkingSlots;
var
  i:integer;
begin
  for i:=0 to PARK_SLOTS-1 do begin
    pthread_mutex_init(@parkMutex[i],nil);
    InitCond(@parkCond[i]);
  end;
end;

function ParkSlot(addr:pointer):integer; inline;
begin
  result:=(UIntPtr(addr) shr 4) mod PARK_SLOTS;
end;
{$IFEND}

  {$IF DEFINED(UNIX) AND NOT DEFINED(ANDROID)}
// pthread_join for POSIX thread wait (TThreadIdent carries the same bit pattern as pthread_t)
function pthread_join(thread:TThreadIdent; value_ptr:Ppointer):longint; cdecl; external 'pthread';
  {$IFEND}

type
  // Internal thread registry entry (not exposed in interface section)
  PThreadData=^TThreadData;
  TThreadData=record
    ID:TThreadIdent;
    handle:THandle;     // thread handle for waiting
    uniqueName:String8; // resolved name (pattern stored in threadNameCounters)
    userParam:pointer;  // user-provided pointer parameter
    userTag:String8;    // user-provided string tag
    startTime:int64;    // CoreTime.Ticks when thread began executing
    lastPing:int64;     // CoreTime.Ticks of last Ping call (0 = never pinged)
    lastCS:PLock;       // last critical section acquired in this thread
    terminating:LongBool; // atomic termination flag
    paused:LongBool;      // atomic pause flag
    implPtr:pointer;      // TThreadImpl pointer for status updates (raw - avoids forward declaration)
    launched:integer;     // 1 once Thread.Start stopped touching this entry (the thread may free it only then)
    {$IFDEF LINUX}
    tid:cardinal;
    {$ENDIF}
    function GetStateInfo:String8; // get thread state (call stack etc)
  end;

  // Callable kind for thread start dispatch
  TCallableKind=(ckFunc, ckProc, ckMethod {$IFDEF DELPHI}, ckAnon{$ENDIF});

  // Thread start wrapper data
  PThreadStartData=^TThreadStartData;
  TThreadStartData=record
    kind:TCallableKind;
    func:TThreadFunc;           // for ckFunc
    simpleProc:TThreadProc;     // for ckProc
    method:TThreadMethod;       // for ckMethod
    {$IFDEF DELPHI}
    action:TProc;               // for ckAnon
    {$ENDIF}
    threadData:PThreadData;     // pre-allocated, added to threads[] by Thread.Start
    impl:TObject;               // TThreadImpl (raw object ref - avoids premature free via interface)
    {$IFDEF DEBUG}
    startupTimer:int64;         // QPC value from Thread.Start, for startup latency measurement
    {$ENDIF}
  end;


  // Lightweight thread handle implementation
  TThreadImpl=class(TInterfacedObject,IThread)
  private
    threadID:TThreadIdent;
    handle:THandle;             // Windows handle or 0 for POSIX (uses threadID)
    doneEvent:TLightweightEvent; // signaled from IntFinish after status is set
    {$IFDEF UNIX}
    joined:integer;             // 0=not joined, 1=joined (pthread resources reaped)
    {$ENDIF}
    name:String8;               // cached at creation, valid after thread exits
    status:TThreadStatus;       // written atomically (thread writes, creator reads)
    statusText:String8;         // spinlock-protected (may be written/read many times)
    statusTextLock:integer;     // 0=free, 1=locked
    progress:single;            // 4-byte aligned, safe without explicit lock
    resultData:TBytes;          // single write only (written before Finished)
    resultWritten:boolean;      // guard for single-write enforcement
    customObject:TObject;       // arbitrary result object (creator takes ownership via TakeObject)
    keepAlive:IThread;          // holds self alive while thread is running
  public
    constructor Create(const aName:String8);
    destructor Destroy; override;
    // IThread: control
    procedure Wait(timeout:cardinal=$FFFFFFFF);
    procedure Terminate;
    procedure Kill;
    procedure Pause;
    function GetName:String8;
    function GetID:TThreadIdent;
    function IsRunning:boolean;
    function IsCurrent:boolean;
    // IThread: status polling
    function GetStatus:TThreadStatus;
    function GetStatusText:String8;
    function GetProgress:single;
    function GetResultData:TBytes;
    function TakeObject:TObject;
    // Internal setters (called from TThreadContext methods)
    procedure IntSetProgress(p:single);
    procedure IntSetStatusText(const txt:String8);
    procedure IntSetResult(const data:TBytes);
    procedure IntSetObject(obj:TObject);
    procedure IntSetError(const msg:String8);
    procedure IntFinish; // mark Finished, release keepAlive
  end;

var
  // Registry of all critical sections (protected by globalSpinLock from Apus.Core)
  crSections:array[1..100] of PLock;
  crSectCount:integer=0;
  // Registry of all named threads (pointers for stability)
  threads:array of PThreadData;
  lastThreadReport:int64; // time of last thread delay report
  dumping:integer=0; // 1 while a watchdog dump is running (see Thread.Ping)
  {$IFDEF DEBUG}
  // Startup latency stats: accumulated under SpinLock, for future diagnostics
  threadStartupTotalUs:int64=0; // total startup latency in microseconds
  threadStartupCount:integer=0; // number of Thread.Start threads measured
  {$ENDIF}
  // Auto-increment counters for thread name uniquification (pattern%)
  threadNameCounters:array of record
    pattern:String8;
    counter:integer;
  end;

threadvar
  // Debug-only TLS tracker for TRWLockD: locks currently held in read mode by this thread.
  // Used to detect read->write upgrade attempts on the same lock (would deadlock).
  rwReadLockCount:integer;
  rwReadLocks:array[0..63] of pointer;

// Platform-specific thread state info

{$IF Defined(MSWINDOWS)}
function OpenThread(DesiredAccess: DWORD; InheritHandle: BOOL; ThreadID: DWORD): THandle;
stdcall; external 'kernel32.dll' {$IFNDEF FPC}delayed{$ENDIF};

function GetThreadStateInfo(id:TThreadIdent):string8;
const
  THREAD_GET_CONTEXT = 08;
  THREAD_SUSPEND_RESUME = 02;
var
  handle:THandle;
  context:^TContext;
  _ip,_bp,_sp:NativeUInt;
begin
  if id=GetCurrentThreadID then exit('(calling thread)');
  handle:=OpenThread(THREAD_SUSPEND_RESUME+THREAD_GET_CONTEXT,false,id);
  if handle=0 then exit(GetLastErrorDesc);
  try
    if SuspendThread(handle)=DWORD(-1) then exit(GetLastErrorDesc);
    try
      New(context);
      try
        FillChar(context^,SizeOf(TContext),0);
        context.ContextFlags:=CONTEXT_FULL;
        if not GetThreadContext(handle,context^) then exit(GetLastErrorDesc);
        {$IFDEF CPUX64}
        _ip:=context.Rip;
        _bp:=context.Rbp;
        _sp:=context.Rsp;
        {$ENDIF}
        {$IFDEF CPU386}
        _ip:=context.Eip;
        _bp:=context.Ebp;
        _sp:=context.Esp;
        {$ENDIF}
        // Frame pointers are optional, especially inside system DLLs. Never
        // dereference guessed frames: a fault would leave this thread suspended.
        result:=UTF8.Format('ip=%x bp=%x sp=%x',[_ip,_bp,_sp]);
      finally
        Dispose(context);
      end;
    finally
      ResumeThread(handle);
    end;
  finally
    CloseHandle(handle);
  end;
end;
{$ELSE}
function GetThreadStateInfo(id:TThreadIdent):string;
begin
  if id=GetCurrentThreadID then exit('(calling thread)');
  // A pthread_t is not a process/kernel thread ID. Narrowing it for ptrace
  // raises on 64-bit POSIX, and Linux forbids attaching within a thread group
  // anyway. Do not issue attach/getregs/detach against an unrelated truncated ID.
  result:='(cross-thread register capture unavailable)';
end;
{$ENDIF}

function TThreadData.GetStateInfo: string8;
var
  st:string8;
begin
  result:=UTF8.Format('%s (%d)',[uniqueName,ID]);
  st:=GetThreadStateInfo(ID);
  if st<>'' then result:=result+' '+st;
  if lastCS<>nil then
    result:=result+UTF8.Format(' lastCS=%s (%d)',[lastCS.name,lastCS.lockCount]);
end;

threadvar
  debugTopLock:PLock; // innermost TLock held by this thread (debugCriticalSections)

{ TLock }

procedure TLock.Init(const aName:String8; aLevel:integer=100);
begin
  SpinLock;
  try
    {$IFDEF MSWINDOWS}
    InitializeCriticalSection(crs);
    {$ELSE}
    InitCriticalSection(crs);
    {$ENDIF}
    name:=aName;
    caller:=0;
    timeout:=0;
    lockCount:=0;
    level:=aLevel;
    prevSection:=nil;
    tracked:=false;
    if crSectCount<length(crSections) then begin
      crSections[crSectCount+1]:=@self;
      inc(crSectCount);
    end;
  finally
    SpinUnlock;
  end;
end;

procedure TLock.Cleanup;
var
  i:integer;
begin
  SpinLock;
  try
    for i:=1 to crSectCount do
      if crSections[i]=@self then begin
        crSections[i]:=crSections[crSectCount];
        dec(crSectCount);
      end;
    {$IFDEF MSWINDOWS}
    DeleteCriticalSection(crs);
    {$ELSE}
    DoneCriticalSection(crs);
    {$ENDIF}
  finally
    SpinUnlock;
  end;
end;

function TLock.GetOwningThread:TThreadIdent;
begin
  {$IFDEF MSWINDOWS}
  result:=crs.OwningThread;
  {$ELSE}
  result:=owningThread;
  {$ENDIF}
end;

procedure TLock.Acquired(callerAddr:pointer; threadID:TThreadIdent);
begin
  {$IFNDEF MSWINDOWS}
  owningThread:=threadID;
  {$ENDIF}
  caller:=0;
  tryingThread:=0;
  timeout:=0;
  inc(lockCount);
  owner:=UIntPtr(callerAddr);
  if debugCriticalSections and (lockCount=1) then begin
    prevSection:=debugTopLock;
    debugTopLock:=@self;
    tracked:=true;
    if CurrentThread.data<>nil then PThreadData(CurrentThread.data)^.lastCS:=@self; // for GetStateInfo
  end;
end;

function TLock.Releasing:PLock;
begin
  ASSERT(lockCount>0);
  caller:=0;
  owner:=0;
  dec(lockCount);
  result:=nil;
  if tracked and (lockCount=0) then begin
    tracked:=false;
    if debugTopLock<>@self then result:=debugTopLock;
    debugTopLock:=prevSection;
    if CurrentThread.data<>nil then PThreadData(CurrentThread.data)^.lastCS:=prevSection;
  end;
end;

procedure TLock.Enter(callerAddr:pointer=nil);
var
  threadID:TThreadIdent;
  outer:PLock;
  recursive:boolean;
begin
  if callerAddr=nil then
    {$IFDEF FPC}
    callerAddr:=get_caller_addr(get_frame);
    {$ELSE}
    callerAddr:=System.ReturnAddress;
    {$ENDIF}
  threadID:=GetCurrentThreadID;
  recursive:=(lockCount>0) and (GetOwningThread=threadID);
  if lockCount>0 then begin
    if not recursive then begin // from different thread?
      tryingThread:=threadID;
      caller:=PtrUInt(callerAddr);
    end;
    if timeout=0 then timeout:=Apus.Core.CoreTime.Ticks+5000;
  end;
  // Level check on the first entry by this thread - also (above all) when another
  // thread holds the lock: that is exactly when a wrong order deadlocks
  if debugCriticalSections and not recursive then begin
    outer:=debugTopLock;
    if (outer<>nil) and (level<=outer.level) then
      raise EError.Create('Trying to enter CS %s with level %d within section %s with level %d',
        [name,level,outer.name,outer.level]);
  end;

  {$IFDEF MSWINDOWS}
  Windows.EnterCriticalSection(crs);
  {$ELSE}
  System.EnterCriticalSection(crs);
  {$ENDIF}
  Acquired(callerAddr,threadID);
end;

procedure TLock.Leave;
var
  wrongOrder:PLock;
begin
  wrongOrder:=Releasing;
  {$IFDEF MSWINDOWS}
  Windows.LeaveCriticalSection(crs);
  {$ELSE}
  System.LeaveCriticalSection(crs);
  {$ENDIF}
  // raised after the section is released: a debug report must not leave the lock held
  if wrongOrder<>nil then
    raise EError.Create('Leaving CS %s out of order, innermost is %s',[name,wrongOrder.name]);
end;

function TLock.IsLocked:boolean;
begin
  result:=lockCount>0;
end;

function TLock.GetOwner:TThreadIdent;
begin
  {$IFDEF MSWINDOWS}
  result:=crs.OwningThread;
  {$ELSE}
  result:=owningThread;
  {$ENDIF}
end;

function TLock.GetSysLockCount:integer;
begin
  {$IFDEF MSWINDOWS}
  result:=crs.RecursionCount;
  {$ELSE}
  result:=lockCount;
  {$ENDIF}
end;

function TLock.GetSysOwner:TThreadIdent;
begin
  {$IFDEF MSWINDOWS}
  result:=crs.OwningThread;
  {$ELSE}
  result:=owningThread;
  {$ENDIF}
end;

{ TRWLock }

procedure TRWLock.Init(const aName:String8='');
begin
 // name ignored — lean mode stores nothing
 {$IF Defined(USE_SRW)}
 InitializeSRWLock(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_init(rwl,nil)<>0 then
  raise EError.Create('TRWLock.Init: pthread_rwlock_init failed');
 {$ELSE}
 state:=0; // 0=free, >0=reader count, -1=writer
 pendingWriters:=0;
 {$ENDIF}
end;

procedure TRWLock.Cleanup;
begin
 {$IF Defined(USE_SRW)}
 // SRW locks don't need explicit cleanup
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_destroy(rwl)<>0 then
  raise EError.Create('TRWLock.Cleanup: pthread_rwlock_destroy failed');
 {$ELSE}
 // nothing to clean up for software lock
 {$ENDIF}
end;

procedure TRWLock.EnterRead;
{$IFNDEF USE_SRW}
 {$IFNDEF USE_PTHREAD_RWLOCK}
var curr:integer;
 {$ENDIF}
{$ENDIF}
begin
 {$IF Defined(USE_SRW)}
 AcquireSRWLockShared(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_rdlock(rwl)<>0 then
  raise EError.Create('TRWLock.EnterRead: pthread_rwlock_rdlock failed');
 {$ELSE}
 // writer-preference fallback: do not admit new readers when writers are pending
 repeat
  curr:=state;
  if (curr>=0) and (pendingWriters=0) then
   if Atomic.CmpExchange(state,curr+1,curr)=curr then break;
  Sleep(0); // yield to other threads while spinning
 until false;
 {$ENDIF}
end;

procedure TRWLock.LeaveRead;
begin
 {$IF Defined(USE_SRW)}
 ReleaseSRWLockShared(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_unlock(rwl)<>0 then
  raise EError.Create('TRWLock.LeaveRead: pthread_rwlock_unlock failed');
 {$ELSE}
 Atomic.Sub(state,1); // decrement reader count
 {$ENDIF}
end;

procedure TRWLock.EnterWrite;
begin
 {$IF Defined(USE_SRW)}
 AcquireSRWLockExclusive(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_wrlock(rwl)<>0 then
  raise EError.Create('TRWLock.EnterWrite: pthread_rwlock_wrlock failed');
 {$ELSE}
 // writer-preference: announce waiting writer to block new readers
 Atomic.Add(pendingWriters,1);
 try
  // acquire write lock: succeed only when state=0 (no readers or writers)
  repeat
   if Atomic.CmpExchange(state,-1,0)=0 then break;
   Sleep(0); // yield to other threads while spinning
  until false;
 finally
  Atomic.Sub(pendingWriters,1);
 end;
 {$ENDIF}
end;

procedure TRWLock.LeaveWrite;
begin
 {$IF Defined(USE_SRW)}
 ReleaseSRWLockExclusive(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_unlock(rwl)<>0 then
  raise EError.Create('TRWLock.LeaveWrite: pthread_rwlock_unlock failed');
 {$ELSE}
 Atomic.Exchange(state,0); // release write lock: -1 → 0
 {$ENDIF}
end;

{ TRWLockD }

procedure TRWLockD.Init(const aName:String8='');
begin
 name:=aName;
 writerThread:=0;
 readerCount:=0;
 lastWriteCaller:=nil;
 lastReadCaller:=nil;
 {$IF Defined(USE_SRW)}
 InitializeSRWLock(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_init(rwl,nil)<>0 then
  raise EError.Create('TRWLockD.Init: pthread_rwlock_init failed');
 {$ELSE}
 state:=0;
 pendingWriters:=0;
 {$ENDIF}
end;

procedure TRWLockD.Cleanup;
begin
 ASSERT(writerThread=0,
   'TRWLockD.Cleanup: write lock still held in "'+name+'"');
 ASSERT(readerCount=0,
   'TRWLockD.Cleanup: '+Conv.ToStr(readerCount)+' read lock(s) still held in "'+name+'"');
 {$IF Defined(USE_SRW)}
 // SRW locks don't need explicit cleanup
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_destroy(rwl)<>0 then
  raise EError.Create('TRWLockD.Cleanup: pthread_rwlock_destroy failed');
 {$ELSE}
 // nothing to clean up for software lock
 {$ENDIF}
end;

procedure TRWLockD.EnterRead;
{$IFNDEF USE_SRW}
 {$IFNDEF USE_PTHREAD_RWLOCK}
var curr:integer;
 {$ENDIF}
{$ENDIF}
begin
 ASSERT(rwReadLockCount<Length(rwReadLocks),
   'TRWLockD.EnterRead: rwReadLocks overflow for "'+name+'"');
 {$IFDEF FPC}
 lastReadCaller:=get_caller_addr(get_frame);
 {$ELSE}
 lastReadCaller:=System.ReturnAddress;
 {$ENDIF}
 {$IF Defined(USE_SRW)}
 AcquireSRWLockShared(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_rdlock(rwl)<>0 then
  raise EError.Create('TRWLockD.EnterRead: pthread_rwlock_rdlock failed');
 {$ELSE}
 // writer-preference fallback: do not admit new readers when writers are pending
 repeat
  curr:=state;
  if (curr>=0) and (pendingWriters=0) then
   if Atomic.CmpExchange(state,curr+1,curr)=curr then break;
  Sleep(0);
 until false;
 {$ENDIF}
 rwReadLocks[rwReadLockCount]:=@self;
 inc(rwReadLockCount);
 Atomic.Add(readerCount,1);
end;

procedure TRWLockD.LeaveRead;
var
 i:integer;
 found:boolean;
begin
 ASSERT(readerCount>0,'TRWLockD.LeaveRead: no active readers in "'+name+'"');
 found:=false;
 for i:=rwReadLockCount-1 downto 0 do
  if rwReadLocks[i]=@self then begin
   rwReadLocks[i]:=rwReadLocks[rwReadLockCount-1];
   rwReadLocks[rwReadLockCount-1]:=nil;
   dec(rwReadLockCount);
   found:=true;
   break;
  end;
 ASSERT(found,'TRWLockD.LeaveRead: no matching EnterRead in this thread for "'+name+'"');
 Atomic.Sub(readerCount,1);
 {$IF Defined(USE_SRW)}
 ReleaseSRWLockShared(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_unlock(rwl)<>0 then
  raise EError.Create('TRWLockD.LeaveRead: pthread_rwlock_unlock failed');
 {$ELSE}
 Atomic.Sub(state,1);
 {$ENDIF}
end;

procedure TRWLockD.EnterWrite;
var
 i:integer;
begin
 // detect same-thread reentrant write: would deadlock on SRWLock/pthread
 ASSERT(writerThread<>GetCurrentThreadID,
   'TRWLockD.EnterWrite: reentrant write lock in "'+name+'"');
 // detect read->write upgrade in the same thread: also deadlocks on SRWLock/pthread
 for i:=0 to rwReadLockCount-1 do
  ASSERT(rwReadLocks[i]<>@self,
    'TRWLockD.EnterWrite: read->write upgrade deadlock in "'+name+'"');
 {$IFDEF FPC}
 lastWriteCaller:=get_caller_addr(get_frame);
 {$ELSE}
 lastWriteCaller:=System.ReturnAddress;
 {$ENDIF}
 {$IF Defined(USE_SRW)}
 AcquireSRWLockExclusive(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_wrlock(rwl)<>0 then
  raise EError.Create('TRWLockD.EnterWrite: pthread_rwlock_wrlock failed');
 {$ELSE}
 // writer-preference: announce waiting writer to block new readers
 Atomic.Add(pendingWriters,1);
 try
  repeat
   if Atomic.CmpExchange(state,-1,0)=0 then break;
   Sleep(0);
  until false;
 finally
  Atomic.Sub(pendingWriters,1);
 end;
 {$ENDIF}
 writerThread:=GetCurrentThreadID; // set after acquiring — visible to other threads
end;

procedure TRWLockD.LeaveWrite;
begin
 ASSERT(writerThread=GetCurrentThreadID,
   'TRWLockD.LeaveWrite: called from wrong thread in "'+name+'"');
 writerThread:=0; // clear before releasing — prevents false positives in assertions
 {$IF Defined(USE_SRW)}
 ReleaseSRWLockExclusive(lock);
 {$ELSEIF Defined(USE_PTHREAD_RWLOCK)}
 if pthread_rwlock_unlock(rwl)<>0 then
  raise EError.Create('TRWLockD.LeaveWrite: pthread_rwlock_unlock failed');
 {$ELSE}
 Atomic.Exchange(state,0);
 {$ENDIF}
end;

{ TLightweightEvent }

procedure TLightweightEvent.Init;
begin
  state:=0;
end;

procedure TLightweightEvent.SetEvent;
{$IF DEFINED(UNIX) AND NOT DEFINED(LINUX)}
var
  slot:integer;
{$IFEND}
begin
  Atomic.Exchange(state,1); // full barrier: earlier writes are visible to a woken waiter
  {$IF DEFINED(MSWINDOWS)}
  WakeByAddressAll(@state); // manual-reset event: release every waiter
  {$ELSEIF DEFINED(LINUX)}
  Do_SysCall(syscall_nr_futex,TSysParam(@state),FUTEX_WAKE_PRIVATE,High(integer));
  {$ELSE}
  slot:=ParkSlot(@state);
  pthread_mutex_lock(@parkMutex[slot]);
  pthread_cond_broadcast(@parkCond[slot]);
  pthread_mutex_unlock(@parkMutex[slot]);
  {$IFEND}
end;

procedure TLightweightEvent.ResetEvent;
begin
  Atomic.Exchange(state,0);
end;

// The OS wait may return early (spurious wakeup, a signal, a slot neighbour): loop until the
// state is set, waiting only for the time that is left
function TLightweightEvent.WaitFor(timeoutMs:cardinal=INFINITE):boolean;
var
  deadline,left:int64;
  {$IF DEFINED(MSWINDOWS)}
  expected:integer;
  {$ELSEIF DEFINED(LINUX)}
  ts:timespec;
  pts:Ptimespec;
  {$ELSE}
  slot:integer;
  {$IFEND}
begin
  if Atomic.Load(state)<>0 then exit(true);
  if timeoutMs=0 then exit(false);
  deadline:=0;
  if timeoutMs<>INFINITE then deadline:=MonoMs+timeoutMs;
  {$IF DEFINED(UNIX) AND NOT DEFINED(LINUX)}
  slot:=ParkSlot(@state);
  pthread_mutex_lock(@parkMutex[slot]);
  {$IFEND}
  repeat
    if Atomic.Load(state)<>0 then break;
    if timeoutMs=INFINITE then left:=INFINITE
    else begin
      left:=deadline-MonoMs;
      if left<=0 then break;
    end;
    {$IF DEFINED(MSWINDOWS)}
    expected:=0;
    WaitOnAddress(@state,@expected,sizeof(integer),cardinal(left));
    {$ELSEIF DEFINED(LINUX)}
    pts:=nil;
    if timeoutMs<>INFINITE then begin // FUTEX_WAIT takes a relative timeout
      ts.tv_sec:=left div 1000;
      ts.tv_nsec:=(left mod 1000)*1000000;
      pts:=@ts;
    end;
    // returns at once if state is no longer 0, so a SetEvent between the check and here is not lost
    Do_SysCall(syscall_nr_futex,TSysParam(@state),FUTEX_WAIT_PRIVATE,0,TSysParam(pts));
    {$ELSE}
    CondTimedWait(@parkCond[slot],@parkMutex[slot],cardinal(left));
    {$IFEND}
  until false;
  {$IF DEFINED(UNIX) AND NOT DEFINED(LINUX)}
  pthread_mutex_unlock(@parkMutex[slot]);
  {$IFEND}
  result:=Atomic.Load(state)<>0;
end;

{ TCondVar }

procedure TCondVar.Init;
begin
  {$IFDEF MSWINDOWS}
  WinInitCondVar(@cv);
  {$ELSE}
  GetMem(cv,sizeof(pthread_cond_t));
  InitCond(cv);
  {$ENDIF}
end;

procedure TCondVar.Cleanup;
begin
  {$IFNDEF MSWINDOWS}
  if cv=nil then exit;
  pthread_cond_destroy(cv);
  FreeMem(cv);
  {$ENDIF}
  cv:=nil;
end;

function TCondVar.Wait(var lock:TLock; timeoutMs:cardinal=INFINITE):boolean;
var
  threadID:TThreadIdent;
  ownerAddr:pointer;
  wrongOrder:PLock;
begin
  threadID:=GetCurrentThreadID;
  ASSERT((lock.lockCount=1) and (lock.GetOwningThread=threadID),
    'TCondVar.Wait: the lock must be held exactly once by the calling thread');
  // sleeping on an outer lock while an inner one is held: the inner one would stay taken,
  // and a thread that needs it to signal would deadlock. Report it before sleeping
  if lock.tracked and (debugTopLock<>@lock) then
    raise EError.Create('TCondVar.Wait on CS %s while inner CS %s is held',[lock.name,debugTopLock.name]);
  // the OS releases and retakes the lock itself: do the Leave/Enter bookkeeping around it
  ownerAddr:=pointer(lock.owner);
  wrongOrder:=lock.Releasing;
  ASSERT(wrongOrder=nil);
  {$IFDEF MSWINDOWS}
  result:=WinSleepCondVarCS(@cv,@lock.crs,timeoutMs); // FALSE = timeout
  {$ELSE}
  result:=CondTimedWait(cv,Ppthread_mutex_t(@lock.crs),timeoutMs);
  {$ENDIF}
  lock.Acquired(ownerAddr,threadID);
end;

procedure TCondVar.Signal;
begin
  {$IFDEF MSWINDOWS}
  WinWakeCondVar(@cv);
  {$ELSE}
  pthread_cond_signal(cv);
  {$ENDIF}
end;

procedure TCondVar.Broadcast;
begin
  {$IFDEF MSWINDOWS}
  WinWakeAllCondVar(@cv);
  {$ELSE}
  pthread_cond_broadcast(cv);
  {$ENDIF}
end;

{ Thread }

// Generate unique thread name based on pattern
// Pattern "Name%" - auto-increment (Name-1, Name-2, ...)
// Pattern "Name#" - smallest free number (Name-1, Name-3 if Name-2 freed)
// No pattern - use as is (duplicates allowed)
function MakeUniqueName(const name:String8):String8;
var
  idx,i,counter,minFree:integer;
  pattern:String8;
  used:array of boolean;
begin
  // check for % pattern (auto-increment)
  idx:=Pos('%',name);
  if idx>0 then begin
    pattern:=Copy(name,1,idx-1);
    // find counter for this pattern
    counter:=-1;
    for i:=0 to high(threadNameCounters) do
      if threadNameCounters[i].pattern=pattern then begin
        counter:=i;
        break;
      end;
    // create new counter if not found
    if counter<0 then begin
      counter:=Length(threadNameCounters);
      SetLength(threadNameCounters,counter+1);
      threadNameCounters[counter].pattern:=pattern;
      threadNameCounters[counter].counter:=0;
    end;
    inc(threadNameCounters[counter].counter);
    result:=pattern+Conv.ToStr(threadNameCounters[counter].counter);
    exit;
  end;

  // check for # pattern (smallest free)
  idx:=Pos('#',name);
  if idx>0 then begin
    pattern:=Copy(name,1,idx-1);
    // find all used numbers for this pattern
    SetLength(used,100); // reasonable limit
    for i:=0 to high(threads) do
      if Copy(threads[i]^.uniqueName,1,Length(pattern))=pattern then begin
        counter:=Conv.ToInt(Copy(threads[i]^.uniqueName,Length(pattern)+1,10),-1);
        if (counter>=1) and (counter<Length(used)) then
          used[counter]:=true;
      end;
    // find smallest free number
    minFree:=1;
    for i:=1 to high(used) do
      if not used[i] then begin
        minFree:=i;
        break;
      end;
    result:=pattern+Conv.ToStr(minFree);
    exit;
  end;

  // no pattern - use as is
  result:=name;
end;

// Internal: add current thread to registry; name may contain pattern (resolved inside lock)
procedure RegisterThread(const name:String8; handle:THandle; implObj:pointer);
var
  i:integer;
  threadID:TThreadIdent;
  extra:string;
  data:PThreadData;
  uniqueName:String8;
begin
  extra:='';
  threadID:=GetCurrentThreadId;

  // Allocate data outside lock (fast allocation without contention)
  New(data);
  data^.ID:=threadID;
  data^.lastCS:=nil;
  data^.startTime:=CoreTime.Ticks; // for Register: called from within thread
  data^.lastPing:=0;
  data^.terminating:=false;
  data^.paused:=false;
  data^.handle:=handle;
  data^.implPtr:=implObj;
  data^.launched:=1; // registered from within the thread: nobody else fills this entry
  {$IFDEF LINUX}
  data^.tid:=Do_syscall(syscall_nr_gettid); // syscall outside lock
  extra:='tid: '+Conv.ToStr(data^.tid);
  {$ENDIF}

  SpinLock;
  try
    // check if already registered
    for i:=0 to high(threads) do
      if threads[i]^.ID=threadID then begin
        Dispose(data); // cleanup allocated data
        exit;
      end;

    // resolve unique name
    uniqueName:=MakeUniqueName(name);
    data^.uniqueName:=uniqueName;

    // add to registry
    threads:=threads+[data];

    // initialize CurrentThread context
    CurrentThread.data:=data;
  finally
    SpinUnlock;
  end;

  // Log outside lock (logging can be slow)
  Log.Msg('Thread ID: %d named %s %s',[data^.ID,uniqueName,extra]);

  // set debugger name outside lock
  {$IFDEF DELPHI}
  {$IF Declared(TThread.NameThreadForDebugging)}
  TThread.NameThreadForDebugging(string(uniqueName)); // select the Unicode RTL overload
  {$ENDIF}
  {$ELSE}
  TThread.NameThreadForDebugging(uniqueName);
  {$ENDIF}

  {$IFDEF ANDROID}
  AndroidInitThread;
  {$ENDIF}
end;

// Internal: remove current thread from registry, notify impl
procedure UnregisterThread;
var
  i,n:integer;
  id:TThreadIdent;
  data:PThreadData;
  threadName:String8;
  finishedHook:TThreadFinishedProc;
  spins:integer;
begin
  id:=GetCurrentThreadID;
  // A callback may finish before Thread.Start has filled in its entry: the entry and
  // the impl must outlive that, so wait here (thread exit), not before the callback
  data:=CurrentThread.data;
  if data<>nil then begin
    spins:=0;
    while Atomic.CmpExchange(data^.launched,0,0)=0 do begin
      if spins<100 then Sleep(0)
        else Sleep(1); // creator may run at a lower priority
      inc(spins);
    end;
  end;
  data:=nil;

  SpinLock;
  try
    n:=high(threads);
    for i:=0 to n do
      if threads[i]^.ID=id then begin
        data:=threads[i];
        threadName:=data^.uniqueName;
        // remove from array
        threads[i]:=threads[n];
        SetLength(threads,n);
        break;
      end;
  finally
    SpinUnlock;
  end;

  // Cleanup outside lock (Dispose + Log can be slow)
  if data<>nil then begin
    finishedHook:=onThreadFinished;
    if Assigned(finishedHook) then finishedHook(id,threadName);
    Log.Msg('Thread %s unregistered',[threadName]);
    {$IFDEF ANDROID}
    AndroidDoneThread;
    {$ENDIF}
    // notify impl: thread finished, release self-reference
    if data^.implPtr<>nil then
      TThreadImpl(data^.implPtr).IntFinish;
    Dispose(data);
  end;

  // clear current thread context
  CurrentThread.data:=nil;
end;

// Thread wrapper: called in context of new thread, fills in ID/tid, runs user proc
function ThreadStartWrapper(param:pointer):UIntPtr;
var
  startData:PThreadStartData;
  data:PThreadData;
  exceptionText:string;
  {$IFDEF DEBUG}
  startupTimer:int64;
  startupUs:int64;
  {$ENDIF}
begin
  startData:=PThreadStartData(param);
  data:=startData^.threadData;
  {$IFDEF DEBUG}
  startupTimer:=startData^.startupTimer;
  {$ENDIF}

  // Fill in remaining fields from within thread context
  SpinLock;
  try
    if data^.ID=0 then
      data^.ID:=GetCurrentThreadID; // in case Thread.Start hasn't set it yet
    {$IFDEF LINUX}
    data^.tid:=Do_syscall(syscall_nr_gettid);
    {$ENDIF}
  finally
    SpinUnlock;
  end;

  // Set thread context (data is heap-allocated → pointer stable regardless of threads[] realloc)
  CurrentThread.data:=data;
  data^.startTime:=CoreTime.Ticks; // mark when thread actually began executing
  {$IFDEF DEBUG}
  startupUs:=round(Timer.Get(startupTimer)*1e6);
  SpinLock;
  inc(threadStartupTotalUs,startupUs);
  inc(threadStartupCount);
  SpinUnlock;
  {$ENDIF}

  // Log and set debug name
  Log.Msg('Thread ID: %d named %s',[data^.ID,data^.uniqueName]);
  {$IFDEF DELPHI}
  {$IF Declared(TThread.NameThreadForDebugging)}
  TThread.NameThreadForDebugging(string(data^.uniqueName)); // select the Unicode RTL overload
  {$ENDIF}
  {$ELSE}
  TThread.NameThreadForDebugging(data^.uniqueName);
  {$ENDIF}
  {$IFDEF ANDROID}
  AndroidInitThread;
  {$ENDIF}

  result:=0;
  try
    try
      case startData^.kind of
        TCallableKind.ckFunc: result:=startData^.func(CurrentThread);
        TCallableKind.ckProc: startData^.simpleProc;
        TCallableKind.ckMethod: startData^.method;
        {$IFDEF DELPHI}
        TCallableKind.ckAnon: startData^.action();
        {$ENDIF}
      end;
    except
      on e:Exception do begin // catch unhandled exceptions to prevent process termination
        exceptionText:=ExceptionMsg(e);
        Log.Force('Unhandled exception in thread %s: %s: %s',
          [data^.uniqueName,e.ClassName,exceptionText]);
        if data^.implPtr<>nil then
          TThreadImpl(data^.implPtr).IntSetError(e.ClassName+': '+exceptionText);
      end;
    end;
  finally
    Dispose(startData); // dispose after call (callable fields may hold managed refs)
    UnregisterThread;
  end;
end;

// Internal: common thread launch logic
function DoStartThread(const name:String8; startData:PThreadStartData;
  userParam:pointer=nil; const userTag:String8=''):IThread;
{$IFDEF FPC}
const
  STACK_BYTES=1024*1024;
  {$IFDEF MSWINDOWS}
  RESERVE_STACK=$10000; // STACK_SIZE_PARAM_IS_A_RESERVATION, passed through by FPC
  {$ENDIF}
{$ENDIF}
var
  impl:TThreadImpl;
  threadID:TThreadIdent;
  sysThreadID:System.TThreadID; // native out-param slot for BeginThread's var parameter (Windows)
  handle:THandle;
  uniqueName:String8;
  data:PThreadData;
  failed:boolean;
  i:integer;
begin
  // Allocate thread registry entry
  New(data);
  data^.lastCS:=nil;
  data^.startTime:=0; // set in ThreadStartWrapper when thread actually runs
  data^.lastPing:=0;
  data^.userParam:=userParam;
  data^.userTag:=userTag;
  data^.terminating:=false;
  data^.paused:=false;
  data^.ID:=0;     // filled after BeginThread (and by the wrapper, whichever comes first)
  data^.handle:=0; // filled after BeginThread
  data^.implPtr:=nil; // filled before BeginThread
  data^.launched:=0;  // set once this routine no longer touches data

  // Resolve name and add to registry (both under same lock to fix # pattern race)
  SpinLock;
  try
    uniqueName:=MakeUniqueName(name);
    data^.uniqueName:=uniqueName;
    threads:=threads+[data]; // visible immediately → next Thread.Start sees this name
  finally
    SpinUnlock;
  end;

  // Create impl with final resolved name (cached for IThread lifetime).
  // Take the caller's reference before the thread starts: a callback that finishes at once
  // releases keepAlive, and without this reference the impl would be destroyed under our feet
  impl:=TThreadImpl.Create(uniqueName);
  result:=impl;
  data^.implPtr:=impl; // visible to the thread: BeginThread publishes all prior writes

  // Finalize wrapper data
  startData^.threadData:=data;
  startData^.impl:=impl;
  {$IFDEF DEBUG}
  Timer.Start(startData^.startupTimer); // record QPC moment just before BeginThread
  {$ENDIF}

  // Start thread
  {$IFDEF FPC}
  // BeginThread returns a Windows handle on Windows and pthread_t on POSIX.
  // THandle is narrower than pthread_t on Linux, so don't assign through it.
  {$IFDEF MSWINDOWS}
  handle:=BeginThread(nil,STACK_BYTES,@ThreadStartWrapper,startData,RESERVE_STACK,sysThreadID);
  threadID:=TThreadIdent(sysThreadID);
  {$ELSE}
  {$IF DEFINED(LINUX) AND NOT DEFINED(ANDROID)}
  threadID:=TThreadIdent(BeginThread(nil,STACK_BYTES,@ThreadStartWrapper,startData,0,sysThreadID));
  {$ELSE}
  threadID:=TThreadIdent(BeginThread(@ThreadStartWrapper,startData));
  {$ENDIF}
  handle:=0; // POSIX: use pthread_join with threadID instead
  {$ENDIF}
  {$ELSE}
  handle:=BeginThread(nil,0,@ThreadStartWrapper,startData,0,sysThreadID);
  threadID:=TThreadIdent(sysThreadID);
  {$ENDIF}

  {$IFDEF MSWINDOWS}
  failed:=handle=0;
  {$ELSE}
  failed:=threadID=0;
  {$ENDIF}
  if failed then begin
    // the thread never ran: undo the registration and release everything ourselves
    SpinLock;
    try
      for i:=0 to high(threads) do
        if threads[i]=data then begin
          threads[i]:=threads[high(threads)];
          SetLength(threads,high(threads));
          break;
        end;
    finally
      SpinUnlock;
    end;
    Dispose(data);
    Dispose(startData);
    impl.IntSetError('failed to create native thread');
    impl.IntFinish; // drop the self-reference
    result:=nil;
    raise EError.Create('Thread.Start: failed to create thread '+string(uniqueName));
  end;

  impl.threadID:=threadID;
  impl.handle:=handle;

  // Update registry entry with actual ID (wrapper also sets this, but we set it here too).
  // After launched=1 the thread may free data at any moment - don't touch it any more
  SpinLock;
  try
    data^.ID:=threadID;
    data^.handle:=handle;
    Atomic.Exchange(data^.launched,1);
  finally
    SpinUnlock;
  end;
end;

class function Thread.Start(const name:String8; func:TThreadFunc; parameter:pointer; const tag:String8):IThread;
var
  startData:PThreadStartData;
begin
  startData:=New(PThreadStartData);
  startData^.kind:=TCallableKind.ckFunc;
  startData^.func:=func;
  result:=DoStartThread(name,startData,parameter,tag);
end;

class function Thread.Start(const name:String8; proc:TThreadProc):IThread;
var
  startData:PThreadStartData;
begin
  startData:=New(PThreadStartData);
  startData^.kind:=TCallableKind.ckProc;
  startData^.simpleProc:=proc;
  result:=DoStartThread(name,startData);
end;

class function Thread.Start(const name:String8; method:TThreadMethod):IThread;
var
  startData:PThreadStartData;
begin
  startData:=New(PThreadStartData);
  startData^.kind:=TCallableKind.ckMethod;
  startData^.method:=method;
  result:=DoStartThread(name,startData);
end;

{$IFDEF DELPHI}
class function Thread.Start(const name:String8; action:TProc):IThread;
var
  startData:PThreadStartData;
begin
  startData:=New(PThreadStartData);
  startData^.kind:=TCallableKind.ckAnon;
  startData^.action:=action;
  result:=DoStartThread(name,startData);
end;
{$ENDIF}

// Public: register current (foreign) thread in the registry for monitoring
class procedure Thread.Register(const name:string; handle:THandle=0);
begin
  RegisterThread(name,handle,nil);
end;

// Public: unregister current (foreign) thread from the registry
class procedure Thread.Unregister;
begin
  UnregisterThread;
end;

class procedure Thread.Ping;
var
  i:integer;
  t:int64;
  d:PThreadData;
  needDump:boolean;
  st:String8;
begin
  t:=CoreTime.Ticks;
  // lock-free self-update: only this thread writes its own fields
  d:=PThreadData(CurrentThread.data);
  if d<>nil then
    d^.lastPing:=t;

  // throttled watchdog: check other threads ~once per second
  if t<lastThreadReport+1000 then exit;

  needDump:=false;
  st:='';
  SpinLock;
  try
    lastThreadReport:=t; // suppress concurrent watchdog invocations
    for i:=0 to high(threads) do
      if threads[i]<>d then // skip current thread (already updated above)
        with threads[i]^ do
          if (lastPing>0) and (t-lastPing>300) then begin
            st:=st+#13#10+'  '+uniqueName+' for '+Conv.tostr(t-lastPing);
            if t-lastPing>1500 then needDump:=true;
          end;
  finally
    SpinUnlock;
  end;

  // logging and dumps outside lock (can be slow, may re-enter SpinLock)
  if st<>'' then
    Log.Force('Threads not responding: '+st);
  // A dump flushes the log per line and suspends every thread in turn, so it easily
  // outlives the watchdog period: without this guard the dumping thread misses its own
  // ping, gets reported as hung, and the others dump in response - a cascade.
  if needDump and (Atomic.CmpExchange(dumping,1,0)=0) then
    try
      Thread.DumpLocks;
      Thread.DumpRegistered;
    finally
      lastThreadReport:=CoreTime.Ticks; // the quiet period starts when the dump ends
      Atomic.Exchange(dumping,0);
    end;
end;

class procedure Thread.SuspendWatchdog;
var
  d:PThreadData;
begin
  d:=PThreadData(CurrentThread.data);
  if d<>nil then d^.lastPing:=0; // 0 = not monitored, see Thread.Ping
end;

class procedure Thread.ResumeWatchdog;
var
  d:PThreadData;
begin
  d:=PThreadData(CurrentThread.data);
  if d<>nil then d^.lastPing:=CoreTime.Ticks;
end;

class function Thread.GetName(threadID:TThreadIdent=0):string;
var
  id:TThreadIdent;
  i:integer;
begin
  if threadID=0 then
    id:=GetCurrentThreadId
  else
    id:=threadID;
  SpinLock;
  try
    for i:=0 to high(threads) do
      if threads[i]^.ID=id then begin
        result:=threads[i]^.uniqueName;
        exit;
      end;
    result:='';
  finally
    SpinUnlock;
  end;
end;

class procedure Thread.DumpRegistered;
var
  i,n:integer;
  t:int64;
  st,stateInfo:String8;
  snapshot:array of TThreadData; // copy data to avoid long lock
begin
  // Copy thread data inside lock (fast)
  SpinLock;
  try
    n:=Length(threads);
    SetLength(snapshot,n);
    for i:=0 to n-1 do
      snapshot[i]:=threads[i]^;
  finally
    SpinUnlock;
  end;

  // Dump outside lock (slow - calls GetThreadStateInfo with SuspendThread)
  t:=CoreTime.Ticks;
  for i:=0 to n-1 do begin
    st:=UTF8.Format('%d. %s ID: %d',[i,snapshot[i].uniqueName,snapshot[i].ID]);
    {$IFDEF LINUX}
    st:=st+UTF8.Format(' TID: %d',[snapshot[i].tid]);
    {$ENDIF}
    if snapshot[i].startTime>0 then
      st:=st+UTF8.Format(' running %dms',[t-snapshot[i].startTime])
    else
      st:=st+' (starting)';
    if snapshot[i].lastPing>0 then
      st:=st+UTF8.Format(' ping %dms ago',[t-snapshot[i].lastPing])
    else
      st:=st+' (no ping)';
    if not IsDebuggerPresent then begin
      stateInfo:=GetThreadStateInfo(snapshot[i].ID);
      if stateInfo<>'' then st:=st+'  State: '+stateInfo;
    end;
    Log.Force(st);
  end;
end;

class procedure Thread.DumpLocks;
type
  TLockSnap=record
    name:String8;
    lockCount:integer;
    ownerThread:TThreadIdent;
    ownerAddr:UIntPtr;
    callerAddr:UIntPtr;
    tryingThread:TThreadIdent;
    timeout:int64;
  end;
var
  i,n:integer;
  st:string8;
  snap:array of TLockSnap;
begin
  // copy data under lock to avoid calling GetName (which also uses SpinLock) inside SpinLock
  SpinLock;
  try
    n:=crSectCount;
    SetLength(snap,n);
    for i:=0 to n-1 do begin
      snap[i].name:=crSections[i+1].name;
      snap[i].lockCount:=crSections[i+1].lockCount;
      snap[i].ownerThread:=crSections[i+1].GetOwningThread;
      snap[i].ownerAddr:=crSections[i+1].owner;
      snap[i].callerAddr:=crSections[i+1].caller;
      snap[i].tryingThread:=crSections[i+1].tryingThread;
      snap[i].timeout:=crSections[i+1].timeout;
    end;
  finally
    SpinUnlock;
  end;

  for i:=0 to n-1 do begin
    st:=UTF8.Format('%d. %s',[i+1,snap[i].name]);
    if snap[i].lockCount>0 then
      st:=st+UTF8.Format(' LOCKED BY %s FROM:%s',
        [GetName(snap[i].ownerThread),Conv.ToHex(snap[i].ownerAddr,8)]);
    if snap[i].callerAddr<>0 then
      st:=st+UTF8.Format(' PENDING FROM %s AT:%s time %d',
        [GetName(snap[i].tryingThread),Conv.ToHex(snap[i].callerAddr,8),
         CoreTime.Ticks-snap[i].timeout+5000]);
    Log.Force(st);
  end;
end;

class procedure Thread.CheckTimeouts;
var
  i:integer;
  t,deadline:int64;
begin
  {$IFDEF MSWINDOWS}
  if IsDebuggerPresent then exit; // prevent termination because of timeout during debug
  {$ENDIF}
  t:=CoreTime.Ticks;
  for i:=1 to crSectCount do begin
    // Enter clears timeout as soon as the waiter acquires the lock. Read once:
    // repeated reads can combine a nonzero first value with zero later values
    // and report a false timeout during the first 1000000 ticks.
    deadline:=crSections[i].timeout;
    if (deadline>0) and (deadline<t) and (deadline>t-1000000) then begin
      Log.Force(UTF8.Format('Timeout for: %s thread: %s',[crSections[i].name,Thread.GetName]));
      Thread.DumpLocks;
      raise EWarning.Create('Critical section timeout!');
    end;
  end;
end;

class procedure Thread.WaitUntilNotNil(var p; maxTime:integer);
var
  timeWait:int64;
begin
  timeWait:=CoreTime.Ticks+maxTime;
  while (pointer(p)=nil) and (CoreTime.Ticks<timeWait) do
    CoreTime.Sleep(1);
  if pointer(p)=nil then
    raise EError.Create('WaitUntilNotNil timeout');
end;

class procedure Thread.TerminateAll(timeout:integer; forceKill:boolean);
var
  i:integer;
  startTime:int64;
  allDone:boolean;
begin
  // signal termination to all threads
  SpinLock;
  try
    for i:=0 to high(threads) do
      threads[i]^.terminating:=true;
  finally
    SpinUnlock;
  end;

  // wait for all threads with timeout
  startTime:=CoreTime.Ticks;
  repeat
    CoreTime.Sleep(10);
    SpinLock;
    try
      allDone:=Length(threads)=0;
    finally
      SpinUnlock;
    end;
    if allDone then exit;
  until CoreTime.Ticks-startTime>timeout;

  // force kill if requested and timeout expired
  if forceKill then begin
    SpinLock;
    try
      for i:=0 to high(threads) do begin
        if threads[i]^.handle<>0 then begin
          {$IFDEF MSWINDOWS}
          TerminateThread(threads[i]^.handle,0);
          {$ELSE}
          // POSIX: no safe way to force kill, just log warning
          Log.Warn('Cannot force kill thread: '+threads[i]^.uniqueName);
          {$ENDIF}
        end;
      end;
    finally
      SpinUnlock;
    end;
  end;
end;

// Internal helper functions

// Find thread data by ID, returns nil if not found
function FindThreadData(id:TThreadIdent):PThreadData;
var
  i:integer;
begin
  for i:=0 to high(threads) do
    if threads[i]^.ID=id then exit(threads[i]);
  result:=nil;
end;

{ TThreadContext }

function TThreadContext.Parameter:pointer;
var d:PThreadData;
begin
  d:=PThreadData(data);
  if d<>nil then
    result:=d^.userParam
  else
    result:=nil;
end;

function TThreadContext.Tag:String8;
var d:PThreadData;
begin
  d:=PThreadData(data);
  if d<>nil then
    result:=d^.userTag
  else
    result:='';
end;

function TThreadContext.Terminating:boolean;
var d:PThreadData;
begin
  d:=PThreadData(data);
  if d<>nil then
    result:=d^.terminating
  else
    result:=true; // thread not registered = should terminate
end;

function TThreadContext.Paused:boolean;
var d:PThreadData;
begin
  d:=PThreadData(data);
  if d<>nil then
    result:=d^.paused
  else
    result:=false;
end;

function TThreadContext.Name:String8;
var d:PThreadData;
begin
  d:=PThreadData(data);
  if d<>nil then
    result:=d^.uniqueName
  else
    result:='';
end;

function TThreadContext.ID:TThreadIdent;
var d:PThreadData;
begin
  d:=PThreadData(data);
  if d<>nil then
    result:=d^.ID
  else
    result:=0;
end;

procedure TThreadContext.SetProgress(p:single);
var d:PThreadData;
begin
  d:=PThreadData(data);
  if (d<>nil) and (d^.implPtr<>nil) then
    TThreadImpl(d^.implPtr).IntSetProgress(p);
end;

procedure TThreadContext.SetStatusText(const txt:String8);
var d:PThreadData;
begin
  d:=PThreadData(data);
  if (d<>nil) and (d^.implPtr<>nil) then
    TThreadImpl(d^.implPtr).IntSetStatusText(txt);
end;

procedure TThreadContext.SetResult(const data:TBytes);
var d:PThreadData;
begin
  d:=PThreadData(self.data);
  if (d<>nil) and (d^.implPtr<>nil) then
    TThreadImpl(d^.implPtr).IntSetResult(data);
end;

procedure TThreadContext.SetObject(obj:TObject);
var d:PThreadData;
begin
  d:=PThreadData(data);
  if (d<>nil) and (d^.implPtr<>nil) then
    TThreadImpl(d^.implPtr).IntSetObject(obj);
end;

procedure TThreadContext.SetError(const msg:String8);
var d:PThreadData;
begin
  d:=PThreadData(data);
  if (d<>nil) and (d^.implPtr<>nil) then
    TThreadImpl(d^.implPtr).IntSetError(msg);
end;

{ TThreadImpl }

constructor TThreadImpl.Create(const aName:String8);
begin
  inherited Create;
  name:=aName;
  status:=TThreadStatus.Running;
  doneEvent.Init;
  {$IFDEF UNIX}
  joined:=0;
  {$ENDIF}
  statusTextLock:=0;
  progress:=0;
  resultWritten:=false;
  customObject:=nil;
  keepAlive:=self; // hold self alive while thread is running
end;

destructor TThreadImpl.Destroy;
begin
  customObject.Free; // free unclaimed object (if creator forgot to TakeObject)
  {$IFDEF MSWINDOWS}
  if handle<>0 then
    CloseHandle(handle);
  {$ENDIF}
  inherited;
end;

{$IFDEF UNIX}
procedure TThreadImpl.Wait(timeout:cardinal);
var
  completed:boolean;
  joinRes:longint;
begin
  // Wait on doneEvent — signaled from IntFinish after status is set.
  // If timeout expires, returns and thread may still be Running.
  completed:=doneEvent.WaitFor(timeout);
  // Reap POSIX thread resources once after completion.
  if completed and (Atomic.CmpExchange(joined,1,0)=0) then begin
    {$IFDEF ANDROID}
    joinRes:=pthreads.pthread_join(threadID,nil);
    {$ELSE}
    joinRes:=pthread_join(threadID,nil);
    {$ENDIF}
    if joinRes<>0 then
      Log.Warn('WARNING: pthread_join failed for %s (%d)',[name,joinRes]);
  end;
end;
{$ELSE}
procedure TThreadImpl.Wait(timeout:cardinal);
begin
  // Wait on doneEvent — signaled from IntFinish after status is set.
  // If timeout expires, returns and thread may still be Running.
  doneEvent.WaitFor(timeout);
end;
{$ENDIF}

procedure TThreadImpl.Terminate;
var
  data:PThreadData;
begin
  SpinLock;
  try
    data:=FindThreadData(threadID);
    if data<>nil then
      data^.terminating:=true;
  finally
    SpinUnlock;
  end;
end;

procedure TThreadImpl.Kill;
begin
  {$IFDEF MSWINDOWS}
  if handle<>0 then
    TerminateThread(handle,0);
  {$ELSE}
  // POSIX: no safe way to force kill
  raise EError.Create('Kill not supported on this platform');
  {$ENDIF}
end;

procedure TThreadImpl.Pause;
var
  data:PThreadData;
begin
  SpinLock;
  try
    data:=FindThreadData(threadID);
    if data<>nil then
      data^.paused:=not data^.paused; // toggle
  finally
    SpinUnlock;
  end;
end;

function TThreadImpl.GetName:String8;
begin
  result:=name; // cached at creation, valid for entire lifetime
end;

function TThreadImpl.GetID:TThreadIdent;
begin
  result:=threadID;
end;

function TThreadImpl.IsRunning:boolean;
begin
  // SetError can publish a failure while the worker is still running.
  result:=not doneEvent.WaitFor(0);
end;

function TThreadImpl.IsCurrent:boolean;
begin
  result:=threadID=GetCurrentThreadID;
end;

function TThreadImpl.GetStatus:TThreadStatus;
begin
  result:=status;
end;

function TThreadImpl.GetStatusText:String8;
begin
  while Atomic.CmpExchange(statusTextLock,1,0)<>0 do ; // spinlock acquire
  result:=statusText;
  Atomic.Exchange(statusTextLock,0); // spinlock release
end;

function TThreadImpl.GetProgress:single;
begin
  result:=progress; // 4-byte aligned read, safe without explicit lock
end;

function TThreadImpl.GetResultData:TBytes;
begin
  result:=resultData; // read after status=Finished per convention
end;

function TThreadImpl.TakeObject:TObject;
begin
  result:=customObject;
  customObject:=nil; // clear ref - caller now owns the object
end;

procedure TThreadImpl.IntSetProgress(p:single);
begin
  progress:=p;
end;

procedure TThreadImpl.IntSetStatusText(const txt:String8);
begin
  while Atomic.CmpExchange(statusTextLock,1,0)<>0 do ; // spinlock acquire
  statusText:=txt;
  Atomic.Exchange(statusTextLock,0); // spinlock release
end;

procedure TThreadImpl.IntSetResult(const data:TBytes);
begin
  if resultWritten then begin
    Log.Warn('WARNING: thread %s tried to write result twice',[name]);
    exit;
  end;
  resultData:=data;
  resultWritten:=true;
end;

procedure TThreadImpl.IntSetObject(obj:TObject);
begin
  customObject.Free; // free previous if any (shouldn't happen, but be safe)
  customObject:=obj;
end;

procedure TThreadImpl.IntSetError(const msg:String8);
begin
  IntSetStatusText(msg);
  status:=TThreadStatus.Error; // byte write is atomic on x86/x64
  // don't release keepAlive or signal doneEvent here — thread is still running,
  // IntFinish will handle cleanup when thread actually exits
end;

procedure TThreadImpl.IntFinish;
begin
  // write status last: guarantees all prior writes (text, progress, result) are visible
  if status=TThreadStatus.Running then
    status:=TThreadStatus.Finished; // byte write is atomic on x86/x64
  doneEvent.SetEvent; // unblock Wait callers — must be before keepAlive:=nil
  keepAlive:=nil; // release self-reference (may trigger Destroy if creator dropped th1)
end;

{$IFDEF DELPHI}
{ TScopedLock }

class function TScopedLock.Create(ALock:PLock):TScopedLock;
begin
  result.lock:=ALock;
  if ALock<>nil then ALock^.Enter;
end;

class operator TScopedLock.Initialize(out Dest:TScopedLock);
begin
  Dest.lock:=nil;
end;

class operator TScopedLock.Finalize(var Dest:TScopedLock);
begin
  if Dest.lock<>nil then Dest.lock^.Leave;
end;

class operator TScopedLock.Assign(var Dest:TScopedLock; const [ref] Src:TScopedLock);
begin
  // TScopedLock should not be copied - use only as local variable
  raise EError.Create('TScopedLock cannot be assigned');
end;
{$ENDIF}

{$IF DEFINED(UNIX) AND NOT DEFINED(LINUX)}
initialization
  InitParkingSlots;
{$IFEND}

end.
