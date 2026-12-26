# Apus Engine 5 manual

A button changes the light over a lake. Another opens a dialog where you can
rename the place. Press **Preview** and the controls disappear, leaving the
picture you made.

![The Postcard editor with the lake in daylight and four controls](postcard/day.png)

The first four chapters build this little application in Object Pascal.
The engine draws everything from the mountains to the lettering. You can
start with a checkout and a compiler, without preparing any artwork.

Already working on a project? Use the [guide to units and examples](using_the_engine.md#2-units-and-examples)
or jump to the [reference section](#reference-and-other-ways-in).

## Part I · Build a postcard

1. **[Your first scene](first_scene.md)**. Bring up a window, add two buttons
   and follow a click from the input handler to the next frame.
2. **[Drawing the lake](drawing.md)**. Choose a canvas, layer shapes and
   gradients, and add text that stays centered when the window changes size.
3. **[A second scene for preview](scenes.md)**. Share the picture between
   screens and give each screen its own controls and keyboard shortcuts.
4. **[Editing the place name](dialog.md)**. Put a modal dialog over the
   editor and let the user accept or discard a change.

Each chapter ends with a working program. If you prefer to read the finished
code first, open [Postcard.dpr](postcard/Postcard.dpr) and
[PostcardApp.pas](postcard/PostcardApp.pas). With Free Pascal installed,
run the following commands from the repository root. See the
[installation instructions](../README.md) for platform dependencies.

**Windows**

```bat
.\build.cmd manual\postcard\Postcard.dpr
.\bin64\Postcard.exe
```

**Linux and macOS**

```sh
./build.sh manual/postcard/Postcard.dpr
./manual/postcard/Postcard
```

Click **Day / night**, choose **Edit name** and type a place. Enter accepts
it and Escape cancels. In **Preview**, press Escape to return to the editor.

## Part II · How an application works

A scene combines objects with different lifetimes. Its controls can survive
many visits. A texture can outlive the scene that first loaded
it. A render target may need replacing as soon as the window changes size.
The next chapters explain when to create, reuse and release each one.

- [Application lifecycle](ch18_application_lifecycle.md) follows startup,
  loading, the frame loop and shutdown across the control and render threads.
- [Images and textures](ch21_resource_system.md) covers loading a sprite,
  sharing it between scenes, and releasing or reloading it safely.
- [Text size, DPI and font lifetime](text_and_dpi.md) explains why a caption
  can look right on the canvas yet measure differently in a widget.
- [Configuration files](config_files.md) shows how to store settings between
  runs and supply defaults for a new installation.

## Part III · Building an interface

Postcard has one dialog and four editor buttons. As an application grows,
the same command may appear on a menu, a toolbar and a keyboard shortcut.
Start with [UILab](../demo/2-features/UILab) to explore the controls. Try
the same control in different states in [StyleDemo](../demo/2-features/StyleDemo).

- [UI actions](ui_actions.md) keeps a command and its enabled state together.
- [Color picker](ui_color_picker.md) adds live previews and cancellation.
- [Widget themes](using_the_engine.md#standard-widget-themes) and
  [gradient fills](gradient_fills.md) describe how controls are painted.
- [TextFX captions](ui_textfx_style.md) adds effects to labels and buttons.

## Part IV · From meshes to a 3D scene

Run [Simple3D](../demo/1-start/Simple3D) to see a camera and objects in
space. [MeshLab](../demo/2-features/MeshLab) lets you examine the vertices
and faces that make up an object. From there you can build your own mesh
or bring one in from Blender.

- [Static AEM models](aem_static_assets.md) follows a model from its Blender
  collections to a drawable instance, including textures and levels of detail.
- [Stock materials](model_materials.md) applies the same lighting and shadow
  settings to procedural meshes and imported models.
- [Sky and panoramas](Sky.md) places the scene in an environment and explains
  how to render it from the current camera.

## Reference and other ways in

For a command-line tool or server, you can use the [Base library](../Base/README.md)
without opening a window. The [WebSocket server](websocket_server.md) guide
starts with a small server and follows a connection through its lifetime.

| If you need to… | Start here |
|---|---|
| Find the Pascal unit for a task | [Using Apus Engine](using_the_engine.md) |
| Look up a command or notification | [Engine signals](engine_signal_inventory.md) |
| Try a feature in isolation | [Demo inventory](../demo/demo_inventory.md) |
| Inspect or automate a running application | [Robot API](../robot_api_protocol.md) |
| Port an Engine 4 project | [Engine changes](../engine_changes.md) and [Base changes](../Base/engine5_changes.md) |
