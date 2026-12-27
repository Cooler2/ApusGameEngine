# Workers, signals and diagnostics

[Base manual](../README.md) · [API reference](../foundation_api_ref.md#multithreading-and-events) · [CPU images](images.md) · [Networking](networking.md)

A batch tool can wait for every job before writing a report. A preview
window needs to stay responsive and can discard work when a newer edit
arrives. Choose a mechanism based on who owns the result and how long
the operation will live.

| Task | Start with | What the caller controls |
|---|---|---|
| One service loop with progress and a stop request | [Thread.Start](../Apus.Threads.pas) | Lifetime, cancellation points and result collection |
| Many independent items | [TWorkPool](../Apus.WorkPool.pas) | Parallelism, queue capacity, priorities and merging |
| Notify several listeners | [Apus.EventMan](../Apus.EventMan.pas) | Registration, delivery mode and dispatch |
| Apply a result to an engine window | [TWindow.QueueCall](../../manual/jobs.md#hand-off-a-result) | Whether the destination still exists and expects this result |

## Run a batch

```pascal
program CountJobs;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.WorkPool;

var
  completed:longint;
  pool:TWorkPool;
  i,accepted:integer;

procedure CountOne(const item:TWorkItem);
begin
  Atomic.Inc(completed);
end;

begin
  pool:=TWorkPool.Create('Batch',CountOne,2,8);
  try
    accepted:=0;
    for i:=1 to 8 do
      if pool.Add(0) then Inc(accepted);
    if pool.WaitIdle then
      WriteLn(completed,' of ',accepted);
  finally
    pool.Free;
  end;
end.
```

With two workers and room for eight pending items this prints `8 of 8`
on a normal run. `Add` can fail, so count accepted work. A handler
exception is logged and the pool continues. An idle pool can include
jobs that failed. Track results explicitly when success matters.

- Use key zero for independent items. A nonzero key identifies work
  that can be replaced. If a thumbnail is already running, one pending
  replacement waits for it. `Cancel` only removes pending work.
- Higher priority runs first, with FIFO order for ties. `Reprioritize`
  calls your function under the pool lock. Keep it short and avoid
  calling pool methods there.
- `data` is a pointer. On rejection it stays with the caller. Arrange
  for a handler to release accepted data and set `OnDrop` for work that
  never reaches a handler. Replacing an item with the same pointer
  preserves that pointer. The pool calls `OnDrop` outside its lock. If the
  callback raises, the pool logs the error. It keeps the replacement or
  cancellation in effect and does not retry cleanup.
- To drain, finish submissions and call `WaitIdle`. To discard pending
  work, call `Close`. It waits for running jobs and wakes blocked
  producers. Join producers before freeing the pool. Calling `WaitIdle`,
  `Close` or `Free` from the pool's own handler can deadlock.

## Own a long-lived thread

Keep the `IThread` returned by `Thread.Start`. For a worker with parameters,
pass a function taking `ctx:TThreadContext` and returning `UIntPtr`.
Keep `ctx.Parameter` valid until the worker finishes. Check
`ctx.Terminating` in the loop. `Terminate` requests a stop, so provide a
way to wake a worker blocked on input. Call `Wait` before destroying
shared state. After a timed wait check `IsRunning`.

Use `ctx.SetError` for a failure and read `Status` and `StatusText` from
the creator. A worker can report an error and still be running cleanup.
Use `Wait` or `IsRunning` to check for completion. Read `ResultData` after `TThreadStatus.Finished`. Calling
`TakeObject` transfers ownership of a published object to the caller.

For one counter, use `Atomic` on naturally aligned storage. For several
fields that must change together, initialize a `TLock` with `Init(name)`,
call `Enter` and always `Leave` in `finally`. To wait for data, hold the
lock once and loop while the protected condition is false, calling
`cond.Wait(lock)` inside the loop. The wait releases and reacquires the
lock. Change the data under the same lock and `Signal` a waiter or
`Broadcast` to all. Initialize the `TCondVar` before use and call
`Cleanup` on both objects after the last user has left.

## Deliver notifications

`SetEventHandler` with `emInstant` runs the handler in the sender's call.
Use `emQueued` to deliver on the registering thread when it next calls
`HandleSignals`. `emMixed` can call directly on that thread and queues
cross-thread notifications. Register before starting the producer.
A console application must pump its own queues. An event tag can carry
an ID. A pointer in the same slot adds no ownership.

With `DelayedSignal(name, delay, tag)`, each registration still chooses its
own delivery mode. The delay in milliseconds applies to `emQueued` and
`emMixed`, including on the sending thread. After the delay, the registering
thread must call `HandleSignals`. An `emInstant` handler runs inside
`DelayedSignal`, even when registered on a parent of the event.

The [runnable delivery example](../../manual/jobs.md#choose-signal-delivery)
shows registration and cleanup. `RemoveEventHandler` stops new deliveries.
It leaves queued calls intact. Stop producers and account for outstanding
calls before freeing the receiver.

## Find a slow or failed job

Use [Apus.Log](../Apus.Log.pas) to record a job ID at submission and
completion. `Logger.UseLogFile` selects the file. `Logger.SetVerbosity`
sets a minimum severity. Use `Log.Info` for progress, `Log.Warn` for a
recoverable anomaly and `Log.Error` for failed work. Flush with
`Logger.Flush` before inspecting a cached log. The [engine logging
guide](../../manual/ch18_application_lifecycle.md#logging) covers startup.

Measure queue delay separately from execution time with
[monotonic timestamps](foundation.md#choose-a-clock). For example, a
short decoder with a long queue delay suggests checking the number and
priority of outstanding requests before optimizing the decoder.
