# Application, runtime and windows

[Manual](README.md) · Part I · [Next — Scenes and updates](scenes.md)

An Apus Engine program can use the library at three levels. A background
service can use individual Pascal units. A converter can work with CPU-side
assets such as triangle meshes. An interactive application can hand control
of the windows and frame loop to the engine. The dependencies follow the
operations your program performs.

## Using selected units

For a standalone program using strings, collections, math, files,
configuration, background jobs, networking or image processing, follow the
[Base library manual](../Base/README.md#choose-a-unit). Its
[first program](../Base/README.md#build-a-first-program) needs only Base.
Add `Base` and `Base/extra` to the compiler's unit search path. Keep the corresponding
include files and dependencies available to the compiler. Some optional
features, such as FreeType font rendering, also use external libraries.

Look up the unit's `interface` for public types, then check both `uses`
sections when deciding what ships with a tool. A unit's prefix alone
does not tell you whether it opens a window. For instance,
[Apus.Engine.OBJLoader](../Apus.Engine.OBJLoader.pas) reads triangle
geometry using Base and [Apus.Engine.Mesh](../Apus.Engine.Mesh.pas).
The following console program needs those units and the engine root on
the search path. It runs without a display.

```pascal
program MeshInfo;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Engine.Mesh,Apus.Engine.OBJLoader;

const
  source='v 0 0 0'#10'v 1 0 0'#10'v 0 1 0'#10'f 1 2 3'#10;
var
  mesh:TMesh;
begin
  mesh:=ParseMeshOBJ(source);
  try
    WriteLn(mesh.VertexCount,' vertices, ',mesh.TriangleCount,' triangle');
  finally
    mesh.Free;
  end;
end.
```

Save it as `MeshInfo.dpr` in a new `MeshInfo` directory in the checkout.
From the repository root, use `.\build.cmd MeshInfo` and run
`.\bin64\MeshInfo.exe` on Windows x64, or use `./build.sh MeshInfo` and
run `./MeshInfo/MeshInfo` on Linux. Expect `3 vertices, 1 triangle`.

Use `LoadMeshOBJ` to read a file through [Apus.Files](../Base/Apus.Files.pas).
Both functions return a new mesh owned by the caller. The loader converts
coordinates and triangulates faces. It preserves material and group names
as section labels. Your code decides how to map them to materials.
Only a renderer needs to upload the data to a [GPU mesh](../Apus.Engine.GpuMesh.pas).

For a separate project, follow the [external build instructions](../demo/1-start/ProjectTemplate/README.md#start-a-new-project).
The root `build.cfg` contains the engine's Free Pascal options. Its paths
are relative to the engine directory. Point the compiler's unit and
executable output paths at your own project.

## The application model

The engine provides the outer loop. Your application supplies a subclass
of `TGameApplication` and one or more scene classes. The name `game`
also appears in non-game applications. It denotes the running engine
instance, distinct from the application object you create in the program.

| Object | Responsibility | Lifetime |
|---|---|---|
| [`TGameApplication`](../Apus.Engine.GameApp.pas) | Startup policy, options, backend selection, fonts, styles, initial scenes | Created by the program before any window exists |
| [`game: TGameBase`](../Apus.Engine.API.pas) | Runtime services, window management and scene switching | Created during `Run` |
| [`TWindow`](../Apus.Engine.Window.pas) | Surface, graphics context, input state, scene list and frame timing | One per OS window |
| [`TGameScene`](../Apus.Engine.Scene.pas) | A layer that can update, draw and receive input | Attached to one window, can survive repeated screen changes |
| [`TUIScene`](../Apus.Engine.UIScene.pas) | A scene with a root element called `UI` and widget input handling | Owns the root and its descendants |

A scene is a useful home for the state of one view, such as scroll position
or camera zoom. Data shared by several views belongs to a longer-lived
object. A simulation, for example, can expose a snapshot to both a map
and a statistics panel. Switching views then leaves the simulation intact.

## Starting an interactive application

For toolchain setup and a standalone application tree see [Starting a project](projects.md).
Start with [ProjectTemplate](../demo/1-start/ProjectTemplate/README.md).
Its [entry point](../demo/1-start/ProjectTemplate/ProjectTemplate.dpr)
creates the application, calls `Prepare` and `Run`, then frees it.
The [application unit](../demo/1-start/ProjectTemplate/ProjectTemplateApp.pas)
shows the overrides. Choose the hook by the information available at that point.

| Hook | What belongs here |
|---|---|
| `SetupApplication` | Set `appSetup`, `requestBackend` and `windowSetup`. Select a canvas policy. Use `requestBackend.graphicsAPI:=gaOpenGL2` for the desktop OpenGL renderer. |
| `LoadOptions`, `HandleParam` | Read persisted settings, then apply command-line overrides. The window does not yet exist. |
| `SetupGameSettings` | Call `inherited` to translate startup settings, then adjust the final display settings if needed. |
| `LoadFonts`, `SelectFonts`, `InitStyles` | Register faces, select handles and set UI defaults. `SelectFonts` can run again after a resize. |
| `CreateScenes` | Construct the initial scenes and request the first screen with `game.SwitchToScene`. |
| `LoadScenes` | The inherited implementation loads the queued scenes. Put each scene's setup in its own `Load` method. |

`Prepare` runs before `game` exists. By the time the control thread calls
`CreateScenes`, the main window can already be drawing. A valid `window`
reference by itself says nothing about whether the calling thread can draw.

## Which window am I working with?

`mainWindow` identifies the primary window. `window` is thread-local and
identifies the current window context. In a scene's `Render`, use `window`
for the canvas size and input of that scene. A worker thread normally has
no current window. Pass the intended window explicitly when handing off work.

- **CPU work** such as parsing, geometry generation or decoding can run on a
  worker. [Apus.WorkPool](../Base/Apus.WorkPool.pas) schedules independent
  jobs and can merge repeated requests with the same nonzero key.
- **Window state** requires a live window. Acquire a reference with
  `wnd.Acquire` before passing it across threads and pair each success
  with `Release`. A closing window refuses new requests. Finish promptly
  and release the reference so shutdown can proceed.
  `wnd.Lock` gives a worker protected access to state and
  sets its window context. Call `Unlock` only after a successful lock.
- **Graphics work** needs the owning render thread. Prefer `InitGfx` or
  `Render`. `wnd.QueueCall` schedules a short callback at a frame boundary.
  If it returns false the caller retains the payload. An accepted callback
  can also run during shutdown, even after the render thread has stopped.
  If `wnd.closing` is true, release the payload and skip all drawing.

[WindowLab](../demo/2-features/WindowLab/WindowLabApp.pas) illustrates
independent OS windows. For a tool palette drawn inside an existing window,
a panel or windowed scene usually suffices. See [Application lifecycle](ch18_application_lifecycle.md)
for thread ownership, startup order and shutdown.

**Next** · [Scenes and updates](scenes.md)
