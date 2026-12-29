# Application lifecycle

[Apus Engine manual](README.md) · Part II · [Next](jobs.md)

This chapter follows an Apus Engine application from startup through the
frame loop to shutdown.

- Which **thread** should load a scene, update its UI or draw a frame?
- Which **state** belongs to the application, a window or a thread?
- Which **methods** does the engine call again when a window changes size or DPI?

Compare the single window in [HelloEngine](../demo/1-start/HelloEngine/HelloEngineApp.pas)
with the independent windows in
[WindowLab](../demo/2-features/WindowLab/WindowLabApp.pas). For a quick account
of the responsibilities of each object, see the [application model](application.md#the-application-model).

**Why this matters.** With one window on one monitor, a derived value such as "the
current font scale" works wherever you put it — there is only one answer. With a
second window on a second monitor there are two answers, and code that stored the
value in the wrong place does not fail on the developer's machine. It fails on a user
configuration nobody tested. The ownership table in section 2 is the part of this
chapter to read first.

## 1) Threads and their roles

An Apus Engine application runs three kinds of thread. They differ in what they own, not in
priority.

| Thread | Name | Created by | Owns / drives |
|---|---|---|---|
| Control thread | `ControlThread` | `TGameApplication.Run` (see the platform note) | Application-level setup, scene creation and loading, the idle loop |
| Window render thread | `MainThread` (main window), `WndThread` (every other window) | `TGame.Run` / `TGame.AddWindow` | One window: its message pump, its surface, its GL context, its scenes' `Process`/`Render` |
| Worker thread | task-specific (`UIClick:<name>`, image loader/unpacker, your own) | `Thread.Start` | Nothing of the engine's; borrowed CPU time |

**Control thread.** Runs `TGameApplication.ControlLoop`. It performs the application
setup phases (`InitSound`, `LoadFonts`, `InitStyles`, `CreateScenes`, `LoadScenes`),
then loops: pings the thread watchdog, pumps queued signals through `Delay(5)`, and
fires `GAMEAPP\onIdle`. It is the thread for logic that must not stall a frame, and
the thread from which a settings screen applies a setting.

The control thread must not issue drawing calls: it holds no GL context. It may build
UI elements, because UI construction touches no GPU resource — see the note on
`window` below.

**Window render thread.** Exactly one per window, for the whole life of that window.
It creates the window, owns its graphics context, pumps its OS messages, applies its
surface changes, and renders its scenes. Everything that touches the GPU happens here.
A window's thread never renders another window.

**Worker threads.** Anything else: the image preparation workers
(`RequestImage` in `Apus.Engine.ImgLoadQueue`, they run while there is work), asynchronous UI click handlers
(`onClickAsync` runs in a `UIClick:<element>` thread), your own background tasks. A
worker has no GL context and, by default, no window context. It may read shared
immutable data and send signals; it may not draw, and it may not write per-thread
engine state expecting a render thread to see it (section 2.3 explains why).

A worker gets a window context in two ways. An `onClickAsync` thread starts with
`window` set to the window of the clicked element (not of the thread that dispatched
the click) and with that element as `TUIElement.sender`; the window is kept alive until
the handler returns, but its lock is not held. Any worker enters a window with
`wnd.Lock` … `wnd.Unlock`: the window lock plus `window` set to `wnd`, the previous
context restored on `Unlock`. `Lock` returns false if the window is closing.

### 1.1 The platform note about "main"

Which OS thread ends up being which engine thread depends on the platform, and the
names are unfortunately overloaded:

- **Windows, Linux.** The thread that calls `Run` starts the main window thread
  (named `MainThread`) and then becomes the control thread by entering `ControlLoop`
  itself.
- **macOS.** AppKit requires the OS main thread to own the window and its event loop,
  so it is inverted: `Run` spawns a separate `ControlThread` and drives the main
  window loop on the calling thread. For that reason `Prepare` registers the calling
  thread under the name `MainThread` on Darwin and `ControlThread` everywhere else.
- **iOS.** UIKit owns the run loop, so `game.Run` sets everything up and returns
  without blocking; frames are driven from the display-link callback, and the control
  loop gets its own thread as on macOS. `TGame.FrameLoop` is a single-frame step for
  exactly this reason — it is the pump inversion these platforms need, and it already
  exists.

When checking thread ownership, keep these distinctions in mind.

- "main thread" is ambiguous in this engine. `TGame.mainThread` is the **main
  window's render thread**, not the OS main thread and not the control thread. When a
  name has to distinguish them, spell it out: `mainWndThread` for the main window's
  render thread, `controlThread` for the control thread.
- `TGame.mainThread` is `nil` whenever the main window's loop runs on a thread the
  engine did not start — on macOS and on iOS, always. It is a handle for terminating
  and signalling that thread, not a way to identify it. Code asking "am I the main
  window's render thread?" asks `mainWindow.IsOwnerThread` instead. `window=mainWindow`
  is not that test: the control thread and workers inside `mainWindow` (`Lock`,
  `onClickAsync`) have the same context.
- To identify a thread, ask the thread: `CurrentThread.Name`, or `th.IsCurrent` for an
  `IThread` you hold. Never compare against the OS main thread.

## 2) State ownership

Every piece of runtime state has exactly one correct home. Choose it by asking **who
can legitimately have a different answer**, not by asking where it is convenient to
read.

| Can differ per... | Home | Declared as |
|---|---|---|
| nothing — one answer for the process | Application-global | ordinary global `var`, or a field of `game`/`app` |
| window | Window state | a field of `TWindow` |
| render thread | Thread-local | `threadvar` (or `class threadvar`) |

### 2.1 Application-global state

One value, valid everywhere, written rarely and usually by the control thread.

| Example | Where |
|---|---|
| `game`, `app`, `gfx`, `draw`, `txt` — subsystem singletons | `Apus.Engine.API` |
| `mainWindow` — the primary window | `Apus.Engine.API` |
| game settings, language code, debug feature flags | `game`, `Apus.Engine.API` |
| loaded font *faces* (the files, not the handles) | `TTextDrawer` |
| texture and resource registries | [Images and textures](ch21_resource_system.md) |
| the user's UI scale preference ("large fonts") | application settings |

Note the last row: the *preference* is global — it is a property of the program, not
of the window whose settings button the user clicked. What it resolves to in a given
window is not global (section 2.2).

### 2.2 Window state — fields of `TWindow`

Everything that describes one window or the surface it draws into.

| Example | Field |
|---|---|
| resolved surface: client size, render size, canvas size, DPI, safe insets, generation | `surface` |
| DPI of one canvas unit — the value engine-side sizing must use | `canvasDPI` (derived) |
| surface configuration request and pending changes | `config`, pending mask |
| the window's scenes, and which one is topmost | `scenes`, `topmostScene` |
| modal state | `modal` |
| input snapshot: key state, mouse buttons, shift state | `keyState`, `mouseButtons`, `shiftState` |
| frame timing, FPS, frame counter, `screenChanged` | `timings`, `frameNum` |
| the thread that renders it | `renderThread` |

`canvasDPI` deserves a line of its own. It is `surface.dpi` scaled by
`canvasSize.cx / renderSize.cx`: the number of dots per inch of **one canvas unit**.
When the canvas and render widths match it equals `surface.dpi`. Over a fixed canvas the canvas is
already stretched into the surface, so it already carries the DPI scaling — sizing
from `surface.dpi` there scales twice. Anything the engine measures in canvas units —
built-in fonts, debug overlays, the magnifier, `Dp()` — takes `window.canvasDPI`.

Window state may be written from any thread (the platform layer posts resize and DPI
requests from the OS message thread), but it is **applied** by the owning render
thread, at one defined point in the frame. See section 7.

### 2.3 Thread-local state — `threadvar`

A `threadvar` is per-render-thread context. Because a window has exactly one render
thread for its whole life, per-render-thread is *also* per-window — but only for state
that is **written by the same thread that renders that window**.

| Example | Where |
|---|---|
| `window` — the window this thread renders | `Apus.Engine.API` |
| clip stack, render target stack, viewport, blend/depth state | `Apus.Engine.Graphics` |
| transformation matrices (view, projection, object, MVP) | `TTransformationAPI` |
| glyph caches, text measurement results, text vertex buffers | `Apus.Engine.TextDraw` |
| mouse dispatch state: `underMouse`, `hooked`, `clipMouse`, cursor coordinates | `Apus.Engine.UITypes` |

The automatic `GetFont` scale is shared across threads. See [Text and DPI](text_and_dpi.md).

**The trap.** A `threadvar` works as window state only under the "written by the
rendering thread" condition. State that application code sets from an arbitrary thread
breaks silently: the writer updates its own copy, the renderer keeps reading its own.
This is not hypothetical — `modalElement` was a `threadvar` written from
`onClickAsync` worker threads, so the render thread's copy stayed `nil`, modal
hit-test gating never engaged, and clicks passed through modal dialogs to the widgets
underneath. The fix was to move it to genuine window state (`TWindow.modal`). Keyboard
focus moved for the same reason (`TWindow.focus`): startup scenes set it from the control
thread, workers set it after loading.

The mouse dispatch state stays a `threadvar`: only the window's thread writes it, while
dispatching input and in the handlers it calls, and only that thread reads it. Another
thread sees its own empty copy. When another thread removes an element that holds the
mouse capture (`TUIElement.Remove`), the window's dispatch drops the capture itself.

So, before declaring a `threadvar`, answer: *is every writer the thread that renders
this window?* If not, it is window state, and it is resolved through an explicit
window reference rather than through the ambient one.

### 2.4 The scales, as an ownership example

Scale factors are where wrong homes concentrate, so they are worth listing explicitly.

| Value | What it means | Scope |
|---|---|---|
| `window.surface.dpi` | physical DPI of the surface this window is on | window |
| `window.canvasDPI` | DPI of one canvas unit | window (derived) |
| `game.screenScale` | the UI-scale ladder step (1.0 / 1.2 / 1.5 / 2.0 / 2.5), forced to 1.0 over a fixed canvas | application-wide, derived from the main window |
| the "large fonts" preference | a program-wide user setting | application-global |
| `element.globalScale` | product of the ancestor `scale` factors | UI element |

When drawing into an extra window, inspect its own `canvasDPI` and the scale
of its UI elements. [Text size, DPI, and font lifetime](text_and_dpi.md)
explains how to choose sizes and when to replace a stored handle.

### 2.5 The ambient `window` and the control thread

Scene and UI construction reads the ambient `window` threadvar to decide which window
a new scene belongs to. During startup the control thread therefore has `window` set to
`mainWindow` — a deliberate transitional arrangement, because scene setup still runs
there. Do not rely on it: a scene or widget that can belong to a non-main window takes
its window explicitly (`TUIScene.Create(name, fullscreen, wnd)`), and code that runs
from a worker thread must assume `window` is `nil`.

## 3) The phase model

A **phase** is a method the engine calls on your code at a defined point, in a defined
thread. The table lists the main hooks.

| Phase | Override in | Thread | When |
|---|---|---|---|
| `SetupApplication` | `TGameApplication` | control | once, from `Prepare`, before anything exists |
| `LoadOptions` / `SaveOptions` | `TGameApplication` | control | during `Prepare` / on request |
| `HandleParam` | `TGameApplication` | control | once per command-line option, during `Prepare`, after `LoadOptions` |
| `SetupGameSettings` | `TGameApplication` | control | once, from `Run`, before the window exists |
| `ConfigureSurface` | `TGameApplication` | the window's render thread | on **every** surface rebuild, for every window |
| `InitSound`, `InitCursors`, `LoadFonts`, `InitStyles` | `TGameApplication` | control | once, during startup |
| `SelectFonts` | `TGameApplication` | control at startup, owning window's render thread on reconfiguration | after `LoadFonts` and on surface changes (section 8) |
| `CreateScenes` | `TGameApplication` | control | once, after the subsystems are up |
| `LoadScenes` | `TGameApplication` | control | once, after `CreateScenes` |
| `onResize` | `TGameApplication` | the window's render thread | after a surface rebuild |
| `TGameScene.Load` | scene | control (not a render thread) | once per scene, heavy resource loading |
| `TGameScene.InitGfx` | scene | the owning window's render thread | before the first `Render`, automatically; never call it manually |
| `TGameScene.Process` | scene | the owning window's render thread | at the scene's frequency |
| `TGameScene.Render` | scene | the owning window's render thread | every frame while active |
| `TGameScene.ModeChanged`, `onResize` | scene | the owning window's render thread | after a surface rebuild of its window |

Three rules follow from the table, and they are the whole point of it:

1. **A phase that touches the GPU runs in a render thread.** There is no exception;
   the control thread holds no context.
2. **A phase that runs in a render thread runs once per window.** If it produces a
   value, that value belongs to the window or to the thread — not to a global.
3. **A phase may run more than once.** `ConfigureSurface` and `SelectFonts`
   can run repeatedly. Recompute from the inputs on each call.

## 4) Startup

### 4.1 `Create` → `Prepare` → `Run`

```pascal
var app:TMyApplication;
begin
 app:=TMyApplication.Create; // fills engine defaults
 app.Prepare;                // non-visual init: config, logs, settings
 app.Run;                    // window, render, scenes, main loop
 app.Free;
end;
```

`Create` fills the engine defaults into the configuration records
(`appSetup`, `requestBackend`, `windowSetup`, `requestGL`, `renderSetup`, `startupScenes`). The project
overrides `SetupApplication` and sets its values there.

`Prepare` is non-visual and can be called only once. It makes the process DPI-aware
(per-monitor v2 on Windows — a precondition of the whole surface model), registers the
calling thread's name, calls `SetupApplication`, resolves the writable storage
directories, opens the log, opens `appSetup.configFile` as `appConfig` (see
[Configuration files](config_files.md)) and loads the options from it, and then applies the command line
through `HandleParam` — in that order, so a switch overrides the config file. No
window, no graphics, no `game` object yet.

`Run` creates the `TGame` object with the requested platform and graphics backends,
asks the project for the settings (`SetupGameSettings`), installs the `ENGINE\` and
`MOUSE\` event handlers, installs the surface configuration hook, and starts the
threads. On desktop platforms it returns when the application is finished.
See the [platform note](#11-the-platform-note-about-main) for host-driven loops.

#### Logging

The application writes `appSetup.logFile` (`game.log` by default) under `Logs/`
next to the executable, falling back to the platform's writable log directory
when necessary. The previous log is renamed to `.old` at startup.

Messages in `Apus.Log` have increasing severity: `Debug`, `Info`, `Normal`,
`Forced`, `Warn`, `Error`, `Fatal`. A threshold includes all levels at or
above it. `Log.Msg` without an explicit severity uses `Normal`.

| Output | Default threshold |
| --- | --- |
| Application log file | `Info` |
| In-game console (capture and display) | `Normal` |
| Platform debug output | `Error` |
| Android logcat | `Forced` |
| Daily log files via `Apus.Logging.InitLogging` (when used) | `Normal` |

Start an application with `-LOGDEBUG` (case-insensitive) to include `Debug`
messages in its file log from startup:

```text
MyGame.exe -LOGDEBUG
```

This switch is independent of `-DEBUG`, which requests an OpenGL debug context
and enables critical-section checks. The console's `loglevel debug` command
changes its capture and display thresholds independently of the file log.
Lowering the console threshold captures future messages at the new level.

File logging is buffered with a background flush thread. Messages at `Forced`
and above flush the buffer and are written immediately. Numeric categories are
included in log lines. Filtering is by severity. After `Prepare`, applications
can call `Logger.SetVerbosity` to change the file threshold and
`Logger.SetDebugMirror` to configure the platform debug output.

### 4.2 Main window bring-up (main window render thread)

`MainThreadLoop` performs, in order:

1. install the `Engine\` handlers (`emInstant`) and `Engine\Cmd` (`emQueued`);
2. create the OS window, publish it as `window` (threadvar) and `mainWindow` (global);
3. request the screen DPI;
4. `InitMainLoop` → `InitGraph`: create the graphics context, configure the window,
   resolve the first surface, create the default render target, initialise the default
   resources (built-in fonts, default texture, cursors), start the Robot API;
5. set `running` — the signal `Run` is waiting for;
6. enter the frame loop.

### 4.3 Application bring-up (control thread)

`ControlLoop` waits for `running`, then:

1. `SetupHighDPI` — apply the UI scale;
2. create the loader scene, if requested;
3. `InitSound`, `InitCursors`, `LoadFonts`, `SelectFonts`, `InitStyles`;
4. create the message scene, the notification layer, and the debug scene (console and tuner) if requested;
5. `CreateScenes` — the project builds its scenes;
6. `LoadScenes` — `TGameScene.LoadAllScenes` runs each scene's `Load` in turn;
7. signal `GAMEAPP\Initialized`;
8. enter the idle loop.

Scenes therefore become visible while their window is already rendering: the render
thread starts drawing as soon as a scene is active, and calls its `InitGfx` on the way
to the first `Render`.

## 5) The frame

The main window runs `TGame.FrameLoop` in this order.

1. Reset paint state, run accepted `QueueCall` callbacks and update the shift state.
2. Process OS messages. A native move or resize loop can block `window.ProcessMessages`.
3. Call `HandleSignals` to dispatch queued signals for this thread.
4. Apply pending surface changes with `window.ApplyPendingSurface`.
5. Sample or inject pointer input and dispatch the aggregated move.
6. Signal `Engine\Frame\Begin`.
7. Call `OnFrame`. If the window needs to draw, signal `Engine\Frame\BeforeRender`
   and call `RenderFrame`. Each visible scene gets `InitGfx` on first use
   and then `Render` in Z order. Draw the cursor and overlays and present.
8. Poll the Robot API after presentation or when drawing is unavailable.
9. Signal `Engine\Frame\End`.

Within `TWindow.OnFrame`, `PublishInputFrame` publishes transitions for
this iteration. Active scenes drain keyboard input before `Process`.
An update may run zero or several fixed steps. Scene actions refresh
after processing. See [Scenes and updates](scenes.md#updating-independently-of-drawing)
for the scheduling rules.

The frame signals carry `window.frameNum` in the tag and are sent from the main
window's thread only. A subsystem that needs a per-frame step without owning a scene
subscribes to them instead of being called from the engine.

**Extra windows** run `ExtraWindowLoop`. Each window runs its queued
calls, processes OS messages, applies surface changes, handles input
and calls `OnFrame`. When it draws, `RenderScenesForWindow` selects
the scenes of that window. Use `wnd.QueueCall` for work targeted at
a specific window. The application-wide frame signals come from the
main window only.

A window that has nothing to redraw sleeps instead of spinning; `minRedrawIntervalMs`
forces an occasional refresh.

## 6) Adding a window

`TGame.AddWindow(settings)` is a blocking, serialized call: it starts a `WndThread`,
waits for that thread to report success or failure, and returns the `TWindow`. It may
be called from any thread; when the caller is the main window's render thread, the
main GL context is released for the duration of the shared-context handoff and
re-activated afterwards.

The new thread's startup sequence is the per-window subset of section 4.2: create the
OS window, publish it in its own `window` threadvar, request the DPI, apply the
surface configuration, create the shared graphics context, resolve the surface,
bootstrap the per-thread graphics state (`gfx.InitThreadContext`), show the window,
and only then report "ready" — so the first frame is deterministic.

The new thread skips the application startup hooks in `ControlLoop`.
For scene-specific GPU objects, use the scene's `InitGfx`. Keep values
that depend on this window's size or DPI with its scene or window.

### Attach a view to an extra window

Choose a separate OS window for a view the user can move onto a second
monitor. A floating tool inside a single canvas usually needs only a
[windowed scene](scenes.md#choosing-a-layer). The latter shares the
parent window's frame schedule, input and graphics context.

Follow `OnNewWindow` and `TToolScene.Create` in
[WindowLab](../demo/2-features/WindowLab/WindowLabApp.pas).

1. Send an application command to a handler registered with `emQueued`
   on the control thread. The handler calls `game.AddWindow(title,w,h,name)`.
   This overload uses the full client area and a system cursor.
   Give each live window a distinct ASCII identifier. The visible title
   can be translated separately.
2. The new window can process a close request before the caller finishes
   installing its view. Check `wnd.Lock` and proceed only on success.
   Inside `try` create the scene with that explicit window as its target,
   load it and call `SetStatus(TSceneStatus.ssActive)`. Always call
   `wnd.Unlock` in `finally`. The extra window does not repeat the main
   application's `LoadScenes` pass.
3. Build GPU resources in the scene's `InitGfx`. A shared GL context
   group allows sharing resources, while each window still has its own
   current context and render state. Pass immutable snapshots of shared
   application data to the views. Keep layout, focus, camera and render
   targets local to the view that uses them.

### Close one window

`wnd.RequestClose` sends `ENGINE\WINDOW\CLOSEREQUEST`. To ask about
unsaved changes, an **instant** handler calls `window.ClosePending`
during that signal. A queued handler would arrive too late. On acceptance
call `Terminate` on the intended window. On cancellation leave it open.
Guard against opening a second confirmation while the first is visible.

Use `game.RemoveWindow(wnd)` only for an extra window. The owning thread
performs teardown. A call from another thread waits for that thread to
finish. A call from the window itself returns so the frame can finish.
Release locks and borrowed references before waiting for shutdown.

The extra window sends `ENGINE\WINDOW\CLOSED` as it starts teardown.
Drop references to the window and its scenes in an instant handler.
A queued notification may safely update a count without dereferencing
the tag. The scene can already be gone when that notification arrives.
See [handing off results](jobs.md#hand-off-a-result) for outstanding work.

## 7) Surface changes

A "surface change" is any of: the window was resized, the DPI changed (the user
dragged the window to another monitor, or changed the system scale), the safe-area
insets changed, the render scale changed, or the surface configuration was replaced.

The rule is **request from anywhere, apply in the owning thread**:

1. Any thread — usually the platform layer handling an OS message — posts a request:
   `RequestResize`, `RequestDPI`, `SetNativeSafeArea`, `SetRenderScale`,
   `SetSurfaceConfig`, `InvalidateSurface`. These only record the request.
2. The owning render thread calls `ApplyPendingSurface` at a defined point in its
   frame. It resolves the request through `ConfigureSurface` (the project's hook, one
   call per rebuild per window), computes the new surface state and its diff against
   the previous one, bumps the surface generation, rebuilds the default render target
   and the viewport.
3. If something actually changed, it notifies: `UpdateScreenScale`,
   `NotifyScenesResize` (with `window` pointing at this window, so scene callbacks see
   their own), and finally `Signal('ENGINE\SURFACECHANGED', wnd)`.

`ENGINE\SURFACECHANGED` carries the window as its tag, and its handler is `emInstant`
— it runs **in that window's render thread**. Any handler must therefore be written as
per-window code: the tag says which window, and anything it computes belongs to that
window or to that thread.

On Windows the chain from the OS looks like this: the process is per-monitor-v2 aware,
so dragging a window between monitors produces `WM_DPICHANGED`; the platform layer
turns it into `RequestDPI`; the window thread applies it on the next frame and emits
one `ENGINE\SURFACECHANGED` with `TSurfaceChange.dpi` in the diff. This is the
cheapest way to test multi-DPI behaviour: two monitors at different scales and a
window dragged across — see the Font probe page of `demo/2-features/WindowLab`.

## 8) Settings changes and derived render resources

### 8.1 Selecting fonts

At startup the control thread calls `SetupHighDPI`, loads the font faces
and calls `SelectFonts`. When a running window reports a DPI change,
`TGameApplication` runs `SetupHighDPI`, `ApplyDefaultUIScale(wnd)` and
`SelectFonts` in that window's render thread. A surface change also calls
`onResize`. Its default implementation calls `SelectFonts` while the game
is running, so one change can select fonts more than once.

For a single window, override `SelectFonts` and calculate each size from
`game.screenScale` on every call. Use `fsIgnoreScale` when supplying the
full size. This avoids applying the calling thread's automatic factor twice.
See the [complete example](text_and_dpi.md#2-where-and-how-to-obtain-font-handles).

In a multi-window application, a field on the application object is shared
by all windows. Keep a window-specific handle with the scene that uses it,
or select it at draw time. For a standard widget, let its style select the
font at the widget's scale.

### 8.2 Updating scene resources

`InitGfx` runs before the first render of a scene. A resize or theme change
does not rerun it. When a scene caches a render texture, compare its size
with the window's `surface.renderSize` before use and recreate it when the
dimensions change. See [offscreen rendering on a scaled canvas](using_the_engine.md#offscreen-rendering-on-a-scaled-canvas).

## 9) Shutdown

1. Something requests termination (the window is closed, `game.Stop`, a fatal error).
2. The main window thread leaves its frame loop, sets `terminated`, and signals
   `Engine\AfterMainLoop`.
3. It then waits for permission to finish the teardown, so that the control thread is
   not cut off in the middle of its work.
4. Teardown, in the main window thread: stop the extra windows (each `WndThread`
   releases its own graphics resources and closes its own window), release the
   graphics system, close and free the main window.
5. The control thread leaves its idle loop on `terminated` and signals
   `GAMEAPP\Terminated`.
6. `TGameApplication.Destroy` stops the game and shuts the sound system down.

A scene must be frozen before it is destroyed; destroying an active scene raises.

## 10) Rules of thumb

- **Pick a home by asking who can differ, not by what is convenient to read.** One
  answer per process → global. One per window → `TWindow`. One per render thread →
  `threadvar`, and only if every writer is that render thread.
- **Do not compute a global from one window.** If the value depends on DPI, canvas or
  surface, it is per-window even when today's application has one window.
- **GPU work only in a render thread**, and only in the thread that owns that window.
- **Take the window explicitly** when the code can run outside a render thread. The
  ambient `window` is `nil` in worker threads and points at the main window in the
  control thread.
- **Assume repetition.** `ConfigureSurface`, `onResize` and `SelectFonts`
  run many times; make them idempotent.
- **Never call `InitGfx` yourself.** The render loop owns it.
- **Test the multi-DPI path.** Two monitors at different scales, one window dragged
  between them, is a two-second test that covers most of what this chapter is about.
