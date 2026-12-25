# Demo Inventory

Build from the repository root using a project name, a directory or a .dpr path.
For example, run `build.cmd HelloEngine` on Windows and start `bin64\HelloEngine.exe`.
On Linux and macOS, run `./build.sh HelloEngine` and start `./demo/1-start/HelloEngine/HelloEngine`.

The [demo plan](demo_plan.md) describes the suite and future examples.

## [Getting started](1-start/)

| Demo | What it demonstrates |
|---|---|
| [ProjectTemplate](1-start/ProjectTemplate) | Minimal application skeleton with an Exit button; starting point for a new project. |
| [HelloEngine](1-start/HelloEngine) | First interactive example: scene setup, sprite, drawing, text, buttons and optional audio. |
| [Simple3D](1-start/Simple3D) | Camera, transforming meshes, OBJ, procedural geometry and PNG/WebP textures. |

Add `-dSDLMIX` to enable audio in HelloEngine. This requires SDL2_mixer.

## [Engine features](2-features/)

| Demo | What it demonstrates |
|---|---|
| [Scenes](2-features/Scenes) | Interactive gallery of fullscreen transitions and reversible modal effects, with shadow, blur and slow playback. |
| [Tweenings](2-features/Tweenings) | Easing curve comparison, scalar and vector tweens, smooth retargeting. |
| [Draw2D](2-features/Draw2D) | Drawing primitives, fills and gradients, texture blending, mesh deformation, image helpers, particles, procedural and PNG nine-patches, clipping and blending. |
| [TextDemo](2-features/TextDemo) | Text rendering and layout, bitmap/vector fonts, Unicode, SML, metrics, links, cache, effects and fit/wrap. |
| [UILab](2-features/UILab) | Eleven pages of layouts, widget states, input, scrollbars/sliders, clipping and hit testing, hints, table, files, labels and UI windows, color picker and menus/actions, in two themes. |
| [StyleDemo](2-features/StyleDemo) | Named styles and palette tokens, runtime editor, disabled effects and live versus custom-drawn button sketches. |
| [MeshLab](2-features/MeshLab) | Procedural shape gallery, bounds-based focus camera, mesh statistics, sections, 32-bit indices and debug geometry. |
| [ModelMaterials](2-features/ModelMaterials) | Static AEM, PBR materials, cutout shadows and CPU/GPU resource preparation. |
| [InputDemo](2-features/InputDemo) | Eight screens for keyboard/mouse events and polling, high-rate trace, controller state, and automatic/custom D-pad navigation. |
| [TouchDemo](2-features/TouchDemo) | Drag a sprite with a finger or mouse; minimal mobile application and bundled resource example. |
| [WindowLab](2-features/WindowLab) | Independent tool windows, system/custom frame policies, fullscreen and close confirmation, DPI-aware layouts, zoom and font-scale diagnostics. |
| [SoundDemo](2-features/SoundDemo) | Music formats and loop points, sample volume/pan/pitch, grouped file playback with ducking, procedural sound and console scripts. |
| [Networking](2-features/Networking) | Multi-process HTTP game server/client with login and a local chat. |

On Windows, build InputDemo with `build.cmd InputDemo -dSDL` to exercise controllers and gamepad navigation. SoundDemo enables SDL2_mixer through its project build.cfg. Launch without arguments for the GUI, add `-console` for interactive commands, or pass a sequence of commands and delays for scripted audio checks.

## [Advanced examples](3-advanced/)

| Demo | What it demonstrates |
|---|---|
| [NormalMap](3-advanced/NormalMap) | Tangent-space normal mapping, generated materials, camera and light controls. |
| [ShadowMap](3-advanced/ShadowMap) | Single-map rendering passes, 1–3 PBR shadow cascades, PCF and edge blending, Runtime Tuner. |
| [AdvTex](3-advanced/AdvTex) | Mipmaps, texture filtering, texture arrays, DDS/S3TC, partial updates, nested render targets and viewport restoration. |
| [MeshStress](3-advanced/MeshStress) | Three tessellation presets, 1–64 repeated mesh draws, triangle counts, FPS/frame time and VSync. |

## Legacy projects

These are historical projects awaiting migration or removal. They depend on retired APIs and are excluded from the active demo builds.

| Demo | Topic |
|---|---|
| [Billboards](legacy/Billboards) | Camera-oriented sprites in 3D. |
| [CharAnimation](legacy/CharAnimation) | Skeletal IQM animation; awaits the native animated model pipeline. |
| [Particles](legacy/Particles) | 3D, galaxy and soft particles. |
| [Shaders](legacy/Shaders) | Custom shader and shape drawing experiments. |
