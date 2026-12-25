# Demo Plan (Target State)

Revised 2026-12-19 for the Engine 5 preview release.
The target suite has 20 active projects. See [Demo Inventory](demo_inventory.md)
for the projects currently available in the repository.

## Goals

- Provide a short path from a minimal application to working 2D and 3D examples.
- Give developers focused, readable source examples of the engine APIs.
- Make each demo buildable through the normal scripts and testable through Robot API.

## Target layout

| Directory | Projects |
|---|---|
| `1-start/` | ProjectTemplate, HelloEngine, Simple3D |
| `2-features/` | Scenes, Tweenings, Draw2D, TextDemo, UILab, StyleDemo, MeshLab, ModelMaterials, InputDemo, TouchDemo, WindowLab, SoundDemo, Networking |
| `3-advanced/` | NormalMap, ShadowMap, AdvTex, MeshStress |
| `legacy/` | Archived projects awaiting replacement or future development |

## Migration plan

| Current project | Target project | Work |
|---|---|---|
| ProjectTemplate | ProjectTemplate | Minimal copy-and-go skeleton, one scene and an Exit button. |
| HelloEngine (replaced SimpleDemo) | HelloEngine | First example with sprite, text, drawing, simple interaction and optional sound. Implemented. |
| Simple3D | Simple3D | Camera, transforms, OBJ mesh, texture loading. |
| Scenes (formerly 01-Scenes) | Scenes | Transitions, modal scenes with shadow and blur, and signals. Presentation updated. |
| Tweenings | Tweenings | Easing curves and smooth interruptions using scalar and vector TTweening. Implemented. |
| Draw2D | Draw2D | Ten screens including a deformable textured mesh, two-stage blending and PNG nine-patches at two scales. |
| TextDemo | TextDemo | Retain the ten screens and give the vector font a self-contained resource path. |
| UILab (absorbed UI) | UILab | Eleven pages including labels, sliders, UI windows, deep hit testing, color picker, menus and actions. Implemented. |
| StyleDemo (absorbed UI disabled effects) | StyleDemo | Styles, themes, transitions, runtime editor, disabled-control styling and paired live/reference sketches on separate pages. Implemented. |
| MeshLab | MeshLab | Procedural shapes, layout and section binding, large index buffers and debug geometry. Bounds-based focus camera and mesh statistics. Implemented. |
| ModelMaterials | ModelMaterials | Static AEM, prepared materials and stock PBR with cutout shadows. |
| InputDemo (absorbed ControllerDemo) | InputDemo | Eight screens covering keyboard/mouse diagnostics, raw and mapped controller input across four slots, and D-pad navigation over UI widgets and custom points. Implemented. |
| TouchDemo | TouchDemo | Standalone mobile sample; retain Android and iOS packaging support. |
| WindowLab (absorbed MultiWindow, UIScaleDPI, WindowFrame and legacy/Borderless) | WindowLab | Four pages for tool windows, frame policies and close confirmation, DPI/zoom and font probes. Implemented. |
| SoundDemo | SoundDemo | Interactive music, sample and procedural playback, file groups and live channel controls. Console scripts retained. Implemented. |
| Networking | Networking | Local HTTP game client/server chat with several client processes. |
| NormalMap | NormalMap | Normal mapping, tangent calculation and material comparison. |
| ShadowMap | ShadowMap | Single-map pass, 1–3 PBR cascades with PCF and edge blending, and runtime light tuning. Implemented. |
| AdvTex | AdvTex | Texture filtering, mip levels, arrays, compressed textures and updates; nested render targets with viewport verification. Implemented. |
| MeshStress (formerly VertexBuffer) | MeshStress | 12K/48K/192K triangles per mesh, 1–64 repeated draws, FPS/frame-time and VSync display. Implemented. |

## Legacy projects

- Borderless was replaced by the custom-frame scenario in WindowLab. ControllerDemo was absorbed into InputDemo. Draw2D now includes the file-loaded NinePatch example.
- EngineTest was retired. Draw2D covers its 2D examples, AdvTex shows nested targets and custom shaders, and TextDemo owns the font used by TestTextFXStyle. TestTextureNPOT covers texture formats and dirty regions. TestImageReload covers file loading, resampling and reflection.
- Keep Billboards, Particles, Shaders and CharAnimation as archived references until the corresponding modern examples are developed.
- The retired video placeholder had no working playback code.

## Implementation order

1. Fix defects identified in the December demo review and verify the affected examples.
2. Prepare the introductory examples, consolidate UI and window examples, extend InputDemo and SoundDemo.
3. Complete the selected graphics improvements and transfer remaining useful legacy cases.
4. Move the projects into the target layout. Preserve short-name and explicit-path builds, update CI discovery, project and asset paths, platform packaging, manual links and README.
5. Validate from a clean checkout on the supported desktop targets with FPC and Delphi, and update the inventory.

## Future advanced examples

- **Panorama sky** — compare ClearDay, sRGB and RGBA16F panoramas. Adjust exposure, yaw and sun visibility. Switch between infinite and finite skies, cross the sphere boundary and inspect the seam and poles from front and rear cameras. See [Sky](../manual/Sky.md).
- **Particles and billboards** — 3D world-space and screen-space sprites, soft particles, and adjustable particle workload.
- **CharAnimation** — skeletal AEM, animation playback and blending, once R-03 includes the runtime.
- **Shaders** — small fragment customization examples, full custom shaders and stock PBR hooks; demonstrate uniforms and shader state restoration.
- **ResLab** — image loading and background preparation, ownership and reference counting, update/fill/lock, reload and resource diagnostics. Texture-specific rendering cases belong in AdvTex.
