# Signals, worker jobs and window lifetime

[Manual](README.md) · Part II · [Previous](ch18_application_lifecycle.md) · [Next](ch21_resource_system.md)

A document preview may take a second to compute. In that time a user
can edit the document, switch views or close the window. There are three
separate decisions. Who computes the result? Who may apply it? Who
releases it when the intended recipient has gone away?

| Need | Mechanism | Execution context |
|---|---|---|
| A button calls a known receiver | [Widget callback](ui.md#callbacks-commands-and-signals) | During input handling for a synchronous callback |
| A command can have several listeners | [Apus.EventMan](../Base/Apus.EventMan.pas) | Selected by the handler's registration mode |
| Many independent CPU jobs | [TWorkPool](../Base/Apus.WorkPool.pas) | Worker threads, with priority and optional merging |
| Publish a result to a window | [TWindow.QueueCall](../Apus.Engine.Window.pas) | Normally at the start of a frame under the window lock. Also drained on close. |

Both Base units work in a console application. An application using
the engine can combine all four mechanisms. For ordinary file textures
first consider [RequestImage](drawing.md#keep-the-frame-responsive).
It already handles background preparation and cancellation.

## Choose signal delivery

`SetEventHandler` takes a name, a procedure and a delivery mode.
`Signal` takes an event name and an optional `TTag`. The tag is a
`NativeInt`. Sending a pointer in it does not extend an object's lifetime.
See [Engine signals](engine_signal_inventory.md) for what each sender
puts there.

| Mode | When the handler runs | Consequence |
|---|---|---|
| `emInstant` (default) | Inside the sender's call on the sending thread | Can re-enter the caller. A worker can invoke this handler. |
| `emQueued` | When the registering thread pumps signals | Register on a thread that can service the queue and owns the target state. |
| `emMixed` | Immediate for a direct signal on the registering thread, otherwise queued | A caller on the same thread may see effects before `Signal` returns. |

Use `DelayedSignal(name, delayMs, tag)` with `emQueued` or `emMixed` for
a timer. Both wait for the registering thread to call `HandleSignals`
after the delay. The default `emInstant` handler runs immediately, even
if another handler for the same signal is waiting for the timer.

For a fixed mapping between names use `Link`. For instance, the
[project template](../demo/1-start/ProjectTemplate/ProjectTemplateApp.pas)
maps a button click to the exit command. A link can preserve the original
tag or supply another. Keep dynamic registrations paired with
`RemoveEventHandler` or `Unlink`.

A small service can test delivery directly with this program.
Use the same [build procedure](application.md#using-selected-units) as
for MeshInfo, substituting `Delivery` for the directory and project name.

```pascal
program Delivery;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.EventMan;

procedure Report(event:TEventStr;tag:TTag);
begin
  WriteLn('received ',tag);
end;

begin
  SetEventHandler('Document\Changed',Report,emQueued);
  try
    Signal('Document\Changed',42);
    WriteLn('sent');
    HandleSignals;
  finally
    RemoveEventHandler(Report);
  end;
end.
```

Expect `sent` followed by `received 42`. Switch to `emInstant` to reverse
the order. In a long-running service call `HandleSignals` regularly on
each thread that registered queued handlers. In a scene, the distinction
between startup `Load` and window `Process` matters. The
[network client](networking.md#follow-one-game-message) uses the latter.

## Bound the cost of background work

Create a `TWorkPool` with a procedure or object method taking
`const item:TWorkItem`. Choose a worker limit and a capacity. Capacity
counts pending items, with zero meaning unbounded. Higher priorities run
first. Equal priorities preserve insertion order.

For a preview, use a stable nonzero key per document and include a
revision number in an immutable input snapshot. Repeated `Add` calls
for that key replace the pending job. If it is running, one pending
successor can wait behind it. The two never run concurrently. Key zero
means independent anonymous jobs. Use it when every item must run.

| Outcome | What happens to `data` |
|---|---|
| `Add` returns false | The caller still owns it. Release it or arrange a retry. |
| A worker starts the item | The handler disposes of the input in `finally` or explicitly hands it on. |
| The pool cancels, replaces or drops an item | Set `OnDrop` before the first submission to reclaim unused payloads. Replacement with the same pointer keeps that pointer. |
| `Cancel(key)` during execution | Only a pending successor is dropped. The running job still owns its input. |

The pool never frees the pointer itself. Avoid blocking a window on a
full queue. From the pool's own handlers, use nonblocking submissions
only and never wait for the pool to become idle. At shutdown stop new
submissions, call `Close`, join producers and then free the pool.
`Close` drops pending items and waits for running ones. To finish every
accepted job first, stop producers and call `WaitIdle` before `Close`.
See the [standalone batch example](../Base/manual/runtime.md#run-a-batch).

## Hand off a result

1. While the target is live, obtain a window reference with
   `wnd.Acquire`. Continue only on success. A stale pointer cannot be
   made safe by acquiring it later. For a long computation, another
   option is a shared results queue drained by `Process` in a live scene.
2. Compute from the snapshot. Keep the worker independent of live widgets.
   Never hold a window lock during the calculation or while waiting for
   another thread.
3. For a short handoff call `wnd.QueueCall`. A false result means the
   window is closing and the caller must dispose of the result. On success
   the callback owns it. Pair the acquisition with `Release` on every path.
4. In the callback check `wnd.closing` before doing any graphics work.
   Check the current document ID and revision before publishing. Release
   obsolete results too. Acquiring a window does not pin an individual
   scene, document or widget.

A worker that needs protected access to window state can use `wnd.Lock`.
On success it also sets the thread's current `window` until `Unlock`.
It provides no GL context. See [window lifetime](application.md#which-window-am-i-working-with)
and [signal delivery](#choose-signal-delivery).

**Next** · [Images and textures](ch21_resource_system.md)
