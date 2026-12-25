# Apus Engine 5 manual

Start with [Your first scene](using_the_engine.md#your-first-scene).
You will add a button to [ProjectTemplate](../demo/1-start/ProjectTemplate/README.md),
handle a click, and keep the controls in place when the window changes size.
If you already have a project, use the [guide to units and examples](using_the_engine.md#2-units-and-examples)
or browse the [demo inventory](../demo/demo_inventory.md).

## Application structure

- [Application lifecycle](ch18_application_lifecycle.md) explains what runs during
  startup, which thread owns a window, and where to load and draw resources.
  [Scenes](../demo/2-features/Scenes/Scenes.dpr) shows screen transitions and modal dialogs.
- [Configuration files](config_files.md) covers CTL3 syntax, typed values, layers
  and the `Apus.Config` interface.
- [Engine signals](engine_signal_inventory.md) lists the events and commands used
  by the engine and its widgets.

## Drawing and text

- [Images and textures](ch21_resource_system.md) covers loading, sharing and releasing
  images. See [Draw2D](../demo/2-features/Draw2D) for drawing examples.
- [Gradient fills](gradient_fills.md) explains how to pass `TFill` to drawing calls
  and set fills in widget styles.
- [Text size, DPI and font lifetime](text_and_dpi.md) explains how to select a font,
  measure a caption and keep it readable when the window moves between monitors.
- [TextFX captions](ui_textfx_style.md) shows how to add effects to button captions
  and cache the result.

## User interface

Explore widgets and layout in [UILab](../demo/2-features/UILab). Use
[StyleDemo](../demo/2-features/StyleDemo) to try styles on a running interface.

- [Standard widget themes](using_the_engine.md#standard-widget-themes) lists the
  style keys for buttons, edit boxes, lists, hints and dialogs.
- [UI actions](ui_actions.md) shows how to share a command and its state between
  a menu item, a button and a keyboard shortcut.
- [Color picker](ui_color_picker.md) covers live previews, accepting or cancelling
  changes, and sharing recent colors.

## 3D graphics

Start with [Simple3D](../demo/1-start/Simple3D), then use
[MeshLab](../demo/2-features/MeshLab) to explore meshes and vertex data.

- [Static AEM assets](aem_static_assets.md) takes a model from Blender through
  export, texture maps and levels of detail to loading and drawing.
- [Stock materials](model_materials.md) covers PBR materials for procedural meshes
  and static models, including the shadow pass.
- [Clear daylight sky](Sky.md) describes the sky gradient, sun and camera setup.

## Networking, testing and migration

- [WebSocket server](websocket_server.md) covers connections in `THttpServer`,
  authorization, throttling, keepalive and deployment behind a reverse proxy.
- [Robot API](../robot_api_protocol.md) describes how to simulate input,
  inspect the UI and capture frames in a running application.
- For projects using Engine 4, see the migration guides for the
  [engine](../engine_changes.md) and [Base library](../Base/engine5_changes.md).
- See the [roadmap](../engine5_feature_roadmap.md) for development plans.
