# Apus Engine 5 manual

Apus Engine is an Object Pascal library for games and graphical tools,
built for Delphi and Free Pascal. It works particularly well when a
project combines custom graphics with a complex interface. A strategy
game can overlay a map with unit orders, menus and tooltips. A drawing
tool can surround a zoomable canvas with palettes and property editors.

The engine shares its foundation with standalone Pascal programs.
The **[Base library manual](../Base/README.md)** covers UTF-8, collections,
files, geometry, image processing, background jobs and networking.
Use the **[Base API reference](../Base/foundation_api_ref.md)** to find
a type or function by system and jump to its declaring unit.

**For coding agents** — read the opening pages of both manuals. Look up
data structures and operations in Base. Use this manual to find out when
the engine runs the code and who owns the result.

**How much of the engine do you need?**

- **A complete application.** You define screens, controls and behavior
  in Pascal. The engine runs the windows and frame loop, routes input
  and draws your scenes. Start with the [project comparison](#is-it-a-fit-for-my-project).
- **One capability in an existing program.** Keep your own loop and UI.
  You can parse models, process pixels or run a WebSocket server without
  opening an engine window. See [what works separately](#what-can-i-use-separately).

[API by task](using_the_engine.md#2-units-and-examples) · [Architecture](application.md) · [Contents](#contents) · [Start a project](projects.md) · [Build and run](../README.md#download-and-try-it)

## Is it a fit for my project?

| Project | What the engine provides | What to decide or supply yourself |
|---|---|---|
| A strategy game, board game or 2D game | Sprites, text, drawing primitives, transitions, layered dialogs and input. Try [Draw2D](../demo/2-features/Draw2D) and [Scenes](../demo/2-features/Scenes). | Keep game rules and saved state in your own model. Choose a fixed design resolution or a layout that uses extra space. |
| An editor, simulator or visualization tool | A custom drawing surface with widgets, menus, actions, keyboard focus, themes and multiple windows. Try [UILab](../demo/2-features/UILab) and [WindowLab](../demo/2-features/WindowLab). | Widgets are drawn by the engine. If native VCL or LCL controls are essential, keep that UI and consider the data and geometry units below. |
| A 3D viewer or a game with static environments | Procedural meshes, OBJ geometry, a Blender export path, materials, lighting, shadows and custom shaders. Inspect [MeshLab](../demo/2-features/MeshLab) and [ModelMaterials](../demo/2-features/ModelMaterials). | Check the asset pipeline with one of your models. The [static AEM workflow](aem_static_assets.md) covers geometry and materials. A rigged character also needs a skeleton and animation system. |
| A port of an existing Pascal game | Keep your simulation in Pascal and draw sprites and text from its state. Start with [HelloEngine](../demo/1-start/HelloEngine). | Inventory asset formats, coordinate conventions and timing assumptions. Decide which parts of the old loop will become input handlers, simulation updates and drawing. |
| A game with music, voice lines or online play | [SoundDemo](../demo/2-features/SoundDemo) covers music, voice groups and streamed samples. [Networking](networking.md) demonstrates a game session over HTTP. | Check device support, audio formats and response times with your own data. Define game messages, server rules and recovery after a disconnect. |
| A command-line tool, asset converter or network service | File access, configuration, geometry, image processing, worker pools, HTTP and WebSocket support. | Keep your own entry point, scheduling and shutdown. Choose units by dependency and the data they consume. |

The standard widgets and scene transitions depend on the engine's window,
input and rendering services. A `TUIButton` needs an engine UI tree.
It cannot be dropped onto a Delphi or Lazarus form. A native application
can still use the same file readers and geometry routines as a game.

The desktop renderer requires OpenGL 3.3 core. Mobile rendering uses
OpenGL ES 3.0. Check the [platform build notes](../platform/README.md) and
the [release notes](https://github.com/Cooler2/ApusGameEngine/releases)
for the targets you intend to ship. For automated testing, the
[Robot API](../robot_api_protocol.md) can drive a running application,
inspect widgets and capture frames.

## What can I use separately?

The [Base library manual](../Base/README.md#choose-a-unit) explains how
to use the shared Pascal units in isolation. For example, a converter
can [generate a normal map](../Base/manual/images.md#make-a-normal-map)
from a height field and write it to disk. A game can run the same code
before [creating a texture](ch21_resource_system.md).

| Need | Reusable units | Working code |
|---|---|---|
| [UTF-8 text and conversion](../Base/manual/foundation.md#read-a-text-field) | [Apus.Strings](../Base/Apus.Strings.pas), [Apus.Conv](../Base/Apus.Conv.pas) | [Byte and character counts](../Base/README.md#build-a-first-program) |
| [Collections and indexes](../Base/manual/collections.md) | [Apus.Containers](../Base/Apus.Containers.pas), [Apus.HashMaps](../Base/Apus.HashMaps.pas) | [Indexing by name](../Base/manual/collections.md#keep-an-index-into-a-growing-array) |
| [Vectors, intersections and transforms](../Base/manual/geometry.md) | [Apus.Geom2D](../Base/Apus.Geom2D.pas), [Apus.Geom3D](../Base/Apus.Geom3D.pas) | [Picking a line](../Base/manual/geometry.md#pick-a-line-on-a-map), [ray intersection](../Base/manual/geometry.md#pick-a-surface-in-3d) |
| [Files, buffers and typed settings](../Base/manual/storage.md) | [Apus.Types](../Base/Apus.Types.pas), [Apus.Files](../Base/Apus.Files.pas), [Apus.Config](../Base/Apus.Config.pas) | [Binary file](../Base/manual/storage.md#write-and-read-a-small-file), [configuration](config_files.md) |
| [Pixels, image formats and filters](../Base/manual/images.md) | [Apus.Images](../Base/Apus.Images.pas), [Apus.GfxFormats](../Base/Apus.GfxFormats.pas), [Apus.GfxFilters](../Base/Apus.GfxFilters.pas) | [Generating a normal map](../Base/manual/images.md#make-a-normal-map) |
| [Events and background jobs](../Base/manual/runtime.md), [interpolation](../Base/manual/geometry.md#choose-how-a-value-moves) | [Apus.EventMan](../Base/Apus.EventMan.pas), [Apus.Tweenings](../Base/Apus.Tweenings.pas), [Apus.WorkPool](../Base/Apus.WorkPool.pas) | [Signals](jobs.md#choose-signal-delivery), [tweening](scenes.md#animate-a-value-between-updates), [worker pool](../Base/manual/runtime.md#run-a-batch) |
| [HTTP or WebSocket connections](../Base/manual/networking.md) | [Apus.HttpServer](../Base/Apus.HttpServer.pas), [Apus.WebSocket](../Base/Apus.WebSocket.pas), [Apus.WSClient](../Base/Apus.WSClient.pas) | [Server and client](websocket_server.md) |
| Read or generate a triangle mesh without a display | [Apus.Engine.OBJLoader](../Apus.Engine.OBJLoader.pas), [Apus.Engine.Mesh](../Apus.Engine.Mesh.pas), [Apus.Engine.MeshShapes](../Apus.Engine.MeshShapes.pas) | [OBJ reader](application.md#using-selected-units), [MeshLab](../demo/2-features/MeshLab) |

`ParseMeshOBJ` returns a `TMesh` containing
arrays of vertices and indices. A converter can inspect them, write its
own format and free the mesh. It never needs a window. Displaying that
mesh with `TGpuMesh` requires a graphics context.

See [Using selected units](application.md#using-selected-units) for search
paths, dependencies and a small console program. For the full framework,
run the [demo](../demo/demo_inventory.md) closest to your hardest
requirement and try it with your own data before committing to a port.

## Contents

### Shared foundation

The [Base library manual](../Base/README.md) has its own task index,
standalone programs and [API reference by system](../Base/foundation_api_ref.md#systems).
Start there for code that can run outside the application framework.

### Part I · Engine fundamentals

1. [Application, runtime and windows](application.md) — who owns what, how to start a project and how to use selected units.
2. [Scenes and updates](scenes.md) — how a window combines layers, dispatches updates and changes screens.
3. [2D drawing](drawing.md) — canvases, coordinates, images, text and render targets.
4. [UI and input](ui.md) — widget ownership, layout, focus, callbacks and commands.

### Part II · Application and resource lifetime

- [Application lifecycle](ch18_application_lifecycle.md) — startup, frame order, threads, [extra windows](ch18_application_lifecycle.md#6-adding-a-window), surface changes and shutdown.
- [Signals and worker jobs](jobs.md) — delivery threads, cancellation and safe handoff to a window.
- [Images and textures](ch21_resource_system.md) — sharing, ownership, loading and reloading.
- [Sprites and atlases](sprites.md) — frame selection, shared views, packing and filtering.
- [Text and DPI](text_and_dpi.md) — font selection, measurement and scale changes.
- [Configuration files](config_files.md) — types, defaults and persistence.

### Part III · Interface design

- [Resizable panels](panels.md) — combine anchors, flex layout, keyboard focus and themes.
- [UI actions](ui_actions.md) — a command shared by menus, buttons and shortcuts.
- [Color picker](ui_color_picker.md) — live previews, accepting a change and cancelling it.
- [Widget themes](using_the_engine.md#standard-widget-themes), [gradient fills](gradient_fills.md) and [TextFX captions](ui_textfx_style.md) — appearance and drawing.

### Part IV · 3D graphics

- [From a mesh to a 3D view](meshes.md) — geometry, uploads, cameras, object transforms and shadow passes.
- [Static AEM models](aem_static_assets.md) — Blender export, textures and levels of detail.
- [Stock materials](model_materials.md) — procedural meshes, imported models and shadows.
- [Sky and panoramas](Sky.md) — environment rendering and camera setup.
- [Shaders](shaders.md) — stock programs, fragment effects, PBR hooks and custom GLSL.

### Part V · Sound and networking

- [Sound, music and streams](audio.md) — enable the mixer, play effects, reduce music under speech and stop streams.
- [Networking](networking.md) — choose a transport, serve requests and manage a game session.
- [WebSocket server and client](websocket_server.md) — message flow, limits, backpressure and closing.

### Part VI · Building and testing an application

- [Starting and shipping a project](projects.md) — toolchains, repository layout, platform services, data paths and distribution.
- [Inspecting a running application](timing.md) — UI automation, frame timing and diagnosing slow frames.

### Reference and examples

- [API by task](using_the_engine.md) · [Engine signals](engine_signal_inventory.md) · [Robot API](../robot_api_protocol.md)
- [Demo inventory](../demo/demo_inventory.md)
- Migrating from Engine 4 — [engine changes](../engine_changes.md) and [Base changes](../Base/engine5_changes.md)
- Optional [Postcard workshop](postcard/README.md) — build a small application in four steps.
