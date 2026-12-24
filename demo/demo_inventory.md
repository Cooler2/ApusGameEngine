# Demo Inventory

Last reviewed 2026-12-20. The [Demo Plan](demo_plan.md) describes the agreed target layout and project consolidation.

## Active projects

The 23 projects active at the start of the review were rebuilt from source at `4636e6ef` with FPC 3.2.2 (Win64). The 22 graphical demos produced a frame through Robot API and exited with code 0. SoundDemo passed its scripted SDL_mixer check with the dummy audio driver. Selected interaction scenarios were exercised during the review. The first revision package replaced SimpleDemo with HelloEngine and reworked Scenes and Tweenings; all three were rebuilt and exercised on Win64 FPC. The UI consolidation brought the active suite to 22 projects: UILab and StyleDemo were rebuilt and exercised on Win64 FPC. WindowLab replaced MultiWindow, UIScaleDPI and WindowFrame, bringing the active suite to 20 projects. Its native Windows and SDL configurations were rebuilt and exercised with FPC Win64. InputDemo absorbed ControllerDemo and was tested with native input, SDL and virtual SDL controllers. SoundDemo now has a graphical showcase and retains its console scripts. Both paths were exercised on Win64 with the SDL dummy audio driver. MeshLab focus framing, MeshStress (formerly VertexBuffer), PBR shadow cascades and nested render targets were rebuilt and exercised on Win64. Delphi, the other desktop platforms, mobile devices and exhaustive interaction coverage remain part of release acceptance.

Build from the repository root with `build.cmd <Name>` on Windows or `./build.sh <Name>` on Linux and macOS. CI builds the active projects through these same scripts. To enable audio in HelloEngine, add `-dSDLMIX` to the build command (requires SDL2_mixer). On Windows, build InputDemo with `build.cmd InputDemo -dSDL` to exercise controllers and gamepad navigation. SoundDemo enables SDL2_mixer through its project build.cfg. Launch without arguments for the GUI, add `-console` for interactive commands, or pass a sequence of commands and delays for scripted audio checks.

| Demo | What it demonstrates |
|---|---|
| [ProjectTemplate](ProjectTemplate) | Minimal application skeleton with an Exit button; starting point for a new project. |
| [HelloEngine](HelloEngine) | First interactive example: scene setup, sprite, drawing, text, buttons and optional audio. |
| [Scenes](Scenes) | Interactive gallery of fullscreen transitions and reversible modal effects, with shadow, blur and slow playback. |
| [Tweenings](Tweenings) | Easing curve comparison, scalar and vector tweens, smooth retargeting. |
| [Draw2D](Draw2D) | Drawing primitives, fills and gradients, textures and image helpers, particles, nine-patch, clipping and blending. |
| [TextDemo](TextDemo) | Text rendering and layout, bitmap/vector fonts, Unicode, SML, metrics, links, cache, effects and fit/wrap. |
| [UILab](UILab) | Eleven pages of layouts, widget states, input, scrollbars/sliders, clipping and hit testing, hints, table, files, labels and UI windows, color picker and menus/actions, in two themes. |
| [StyleDemo](StyleDemo) | Named styles and palette tokens, runtime editor, disabled effects and live versus custom-drawn button sketches. |
| [WindowLab](WindowLab) | Independent tool windows, system/custom frame policies, fullscreen and close confirmation, DPI-aware layouts, zoom and font-scale diagnostics. |
| [InputDemo](InputDemo) | Eight screens for keyboard/mouse events and polling, high-rate trace, controller state, and automatic/custom D-pad navigation. |
| [TouchDemo](TouchDemo) | Drag a sprite with a finger or mouse; minimal mobile application and bundled resource example. |
| [Simple3D](Simple3D) | Camera, transforming meshes, OBJ, procedural geometry and PNG/WebP textures. |
| [MeshLab](MeshLab) | Procedural shape gallery, bounds-based focus camera, mesh statistics, sections, 32-bit indices and debug geometry. |
| [ModelMaterials](ModelMaterials) | Static AEM, PBR materials, cutout shadows and CPU/GPU resource preparation. |
| [NormalMap](NormalMap) | Tangent-space normal mapping, generated materials, camera and light controls. |
| [ShadowMap](ShadowMap) | Single-map rendering passes, 1–3 PBR shadow cascades, PCF and edge blending, Runtime Tuner. |
| [MeshStress](MeshStress) | Three tessellation presets, 1–64 repeated mesh draws, triangle counts, FPS/frame time and VSync. |
| [AdvTex](AdvTex) | Mipmaps, texture filtering, texture arrays, DDS/S3TC, partial updates, nested render targets and viewport restoration. |
| [Networking](Networking) | Multi-process HTTP game server/client with login and a local chat. |
| [SoundDemo](SoundDemo) | Music formats and loop points, sample volume/pan/pitch, grouped file playback with ducking, procedural sound and console scripts. |

## Legacy projects

These are historical projects awaiting migration or removal. They depend on retired APIs and are excluded from the active demo builds.

| Demo | Topic |
|---|---|
| [Billboards](legacy/Billboards) | Camera-oriented sprites in 3D. |
| [CharAnimation](legacy/CharAnimation) | Skeletal IQM animation; awaits the native animated model pipeline. |
| [EngineTest](legacy/EngineTest) | Monolithic historical rendering and resource checks. |
| [NinePatch](legacy/NinePatch) | Nine-patch drawing and stress cases. |
| [Particles](legacy/Particles) | 3D, galaxy and soft particles. |
| [Shaders](legacy/Shaders) | Custom shader and shape drawing experiments. |
