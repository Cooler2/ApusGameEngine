# Inspecting a running application and measuring frames

[Manual](README.md) · [API by task](using_the_engine.md) · [Robot protocol](../robot_api_protocol.md)

Start with an observable question. Did a click reach the right control?
Did the camera change but the frame stay the same? Did a slow frame
coincide with scene processing, drawing or presentation? Each question
has a different useful measurement.

## Inspect the application

Read the first error in the [application log](ch18_application_lifecycle.md#logging).
An exception in `InitGfx` can leave a missing resource and cause a long
series of failures in `Render`. Use `-LOGDEBUG` to include diagnostic
messages. The previous run's log is rotated on startup.

In a debug build, `Ctrl+Shift+I` opens the UI inspector. For repeatable
checks launch a separate instance with `-ROBOT=VIRTUAL`. It still creates
a real window and graphics context. Use an isolated working directory
with any required relative assets. The application and controller exchange
`robot_in.txt` and `robot_out.txt` in the application's **current**
working directory. Check for `SetCurrentDir` at startup.
[HelloEngine](../demo/1-start/HelloEngine/HelloEngineApp.pas), for
example, changes into the directory containing its assets. In a desktop
source checkout look under `demo/1-start/HelloEngine/` even if you
launched the executable from the repository root.

1. Query `windows` and `scenes`. The `windows` command reports the main window.
   Check the actual size and wait for the intended scene to be active.
   To send input to an extra window,
   use its registered name in `WINDOW` on commands that accept it.
2. Use `ui.tree` and `ui.element` to locate a control and read its
   `globalRect`. Check effective visibility, enabled state and focus.
   Query `ui.hittest` at a point inside it. A popup may cover the control.
3. Send input in canvas coordinates. `key.tap` exercises a physical or
   logical key. `key.type` delivers text. After a resize or scroll,
   read the rectangle again. Prefer a state check over a fixed delay.
4. Check the resulting value, selection or scene. Use `pixel` or
   `screenshot` when the expected change is visual. The readback waits
   for the new surface after a resize. For real client pixels request
   `SPACE: client`. Finish by requesting a normal exit and checking the log.

The [protocol](../robot_api_protocol.md) describes request IDs, batches,
response framing and input ordering. Use one controller per process.
Wait for a complete response with the matching ID before the next request.
A batch with a pending command waits for it to finish.

## Measure a stutter

For a quick check, toggle the FPS overlay with the default `Alt+F1`.
For individual samples, send this complete request as UTF-8 through the
Robot API. Give each new request a distinct ID.

```text
ID: timings-1
CMD: fps
N: 120
METRICS: yes
===
```

Without `METRICS`, the response contains the available recent history,
oldest first. With `METRICS: yes`, the engine starts collecting phase
times and delays the reply. Allow enough time for the requested frames
to run, especially if the application redraws only when something changes.
Check `historyCount`. The ring holds up to 512 samples.

[TFrameTiming](../Apus.Engine.Window.pas) stores microseconds per window.
The Robot response reports milliseconds for the main window. The
[frame loop](../Apus.Engine.Game.pas) accumulates elapsed intervals
until presentation. A sample can span several update iterations. Extra
windows keep their own history with no detailed phase breakdown.

| Field | What the timer covers | What to investigate |
|---|---|---|
| `MSG` | OS messages and queued signal handling | An expensive handler, a burst of input or a native resize loop |
| `ONFRAME` | Window updates including scene processing | Repeated simulation steps, layout or a synchronous operation |
| `RENDER` | Rendering and the before-render hook | First-use uploads or shader compilation, draw work, driver waits |
| `PRESENT` | Presentation | Swap interval, synchronization or compositor delays |
| `SLEEP` | Explicit frame delay | Check intentional throttling before treating it as a stall |
| `Total` | Elapsed frame timing recorded for a presentation | Compare consecutive intervals, spikes and repeated patterns |

**The phase values need not add up to Total.** The interval timer and
the individual scopes have different boundaries. Queued window calls,
some surface work and idle iterations can fall outside those scopes.
These are elapsed CPU-side times. GPU work can finish later and cause
a wait in a different call.

## GPU capture groups

Use `gfx.PushDebugGroup` and `gfx.PopDebugGroup` on the render thread to
label submitted commands in a frame capture (for example, in Nsight Graphics).
No vendor SDK is needed. Both calls do nothing on unsupported backends.
Use short UTF-8 names. Empty or oversized names appear as `Unnamed`.

`gfx.BeginPaint` opens `Frame` for the backbuffer or `RenderTarget:<name>`
for a texture. All groups share one stack. Close the most recent group
first, on the same thread, even when drawing raises an exception.

```pascal
gfx.BeginPaint(mirrorTexture);
try
  gfx.PushDebugGroup('Cars');
  try
    DrawCars;
  finally
    gfx.PopDebugGroup;
  end;
finally
  gfx.EndPaint;
end;
```

In a scene already painting to the backbuffer, use just the inner block.
Groups can nest up to the driver limit. Deeper labels are skipped.
Markers never flush a batch or add draw calls. A deferred draw belongs to
the group active when it is submitted. Keep a complete `draw.BeginLines` /
`draw.EndLines` pair inside the group, or place the markers around an
existing `DebugDraw.Flush`. Splitting a batch can change the draw count.

## Isolate the cost

Use [MeshStress](../demo/3-advanced/MeshStress) to vary geometry density
and draw count independently. For a product scene record the same camera,
target size, VSync setting and input sequence. Capture a warm run and
a first-use run separately. At 60 Hz one interval is about 16.7 ms.
A single 50 ms interval is visible even if the average looks fine.

- Compare `-VSYNC` and `-NOVSYNC` with the same scene. A wait can shift
  between rendering and presentation. Check the change in total time.
- Try `window.SetRenderScale(0.75)` on the target window and wait for
  the [surface change](ch18_application_lifecycle.md#7-surface-changes).
  That requests about 56% of the original pixel count while retaining
  the display rectangle. It can also introduce a blit. Inspect text
  quality and any full-resolution offscreen targets. Restore 1.0 after
  the comparison.
- If only the first encounter stalls, separate file reading and decoding
  from GPU upload. [RequestImage](drawing.md#keep-the-frame-responsive)
  handles the former. A shader variant may still compile on first draw.
- If an idle editor redraws continuously, check which `Process` reports
  changes and whether an animation is still active. Compare against a
  stationary scene with the same canvas policy.

**Related** · [Frame order](ch18_application_lifecycle.md#5-the-frame) · [Troubleshooting](using_the_engine.md#4-when-something-goes-wrong)
