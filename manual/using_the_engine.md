# Using Apus Engine

[Project fit and reuse](README.md) · [API by task](#2-units-and-examples) · [Ownership and input](#3-names-ownership-and-input) · [Troubleshooting](#4-when-something-goes-wrong)

## 1. Finding your way around the code

Agents working with Apus Engine need to know **both manuals**. Use
the [Base API reference](../Base/foundation_api_ref.md) for Pascal units
and the [engine manual](README.md) for the application around it.
For example, to load a custom image format, check pixel storage in Base
and texture lifetime in the engine before choosing the return type.

For a new interactive application, start with [project setup](projects.md)
and [Application, runtime and windows](application.md). To add a feature
to an existing project, find the relevant call below in the checkout
your project builds against. Each unit link opens its Pascal source.

For example, [HelloEngine](../demo/1-start/HelloEngine/HelloEngineApp.pas)
calls `draw.Centered`. [Apus.Engine.API](../Apus.Engine.API.pas) declares
`draw` and its interface. Check the overloads there for argument order
and defaults. [Apus.Engine.Draw](../Apus.Engine.Draw.pas) implements the
operation. Check the calling scene to see when it acquires the texture,
where it draws and when it releases the reference.

For a program with its own event loop, start with [standalone units](README.md#what-can-i-use-separately).
The [console example](application.md#using-selected-units) shows how to
identify dependencies and test a small subset independently.

## 2. Units and examples

### Application and input

| Task | Entry point | Source | Example or guide |
|---|---|---|---|
| Set up the application and canvas | `TGameApplication.SetupApplication`, `CreateScenes` | [Apus.Engine.GameApp](../Apus.Engine.GameApp.pas) | [ProjectTemplate](../demo/1-start/ProjectTemplate/ProjectTemplateApp.pas) |
| Find the runtime and drawing interfaces | `game`, `gfx`, `draw`, `txt`, `shader`, `transform` | [Apus.Engine.API](../Apus.Engine.API.pas) | [Application lifecycle](ch18_application_lifecycle.md) |
| Add a window or dispatch work to it | `game.AddWindow`, `TWindow.Lock`, `QueueCall` | [Apus.Engine.API](../Apus.Engine.API.pas), [Apus.Engine.Window](../Apus.Engine.Window.pas) | [WindowLab](../demo/2-features/WindowLab/WindowLabApp.pas), [window lifetime](ch18_application_lifecycle.md#attach-a-view-to-an-extra-window) |
| Schedule updates, switch screens or open a dialog | `TGameScene.Process`, `game.SwitchToScene`, `ShowWindowScene` | [Apus.Engine.Scene](../Apus.Engine.Scene.pas), [Apus.Engine.UIScene](../Apus.Engine.UIScene.pas), [Apus.Engine.SceneEffects](../Apus.Engine.SceneEffects.pas) | [Scenes](../demo/2-features/Scenes/Scenes.dpr), [layer selection](scenes.md#choosing-a-layer) |
| Notify a thread or schedule background work | `SetEventHandler`, `Signal`, `TWorkPool.Add` | [Apus.EventMan](../Base/Apus.EventMan.pas), [Apus.WorkPool](../Base/Apus.WorkPool.pas) | [Delivery and lifetime](jobs.md) |
| Interpolate a value over time | `TTweening` | [Apus.Tweenings](../Base/Apus.Tweenings.pas) | [Tweenings](../demo/2-features/Tweenings/TweeningsApp.pas), [retargeting](scenes.md#animate-a-value-between-updates) |
| Read keys, pointers and gamepads | `onKeyDown`, `controllers`, `TGameBase.DPadCustomPoint` | [Apus.Engine.Keys](../Apus.Engine.Keys.pas), [Apus.Engine.Window](../Apus.Engine.Window.pas), [Apus.Engine.Controller](../Apus.Engine.Controller.pas) | [InputDemo](../demo/2-features/InputDemo/InputDemoApp.pas), [controller setup](ui.md#controllers-and-directional-navigation), [TouchDemo](../demo/2-features/TouchDemo/TouchDemoApp.pas) |
| Play samples or stream audio | `sound.Play`, `PlayMusic`, `PlayFile`, `PlayStream` | [Apus.Engine.Sound](../Apus.Engine.Sound.pas), [Apus.Engine.SoundSDL](../Apus.Engine.SoundSDL.pas) | [SoundDemo](../demo/2-features/SoundDemo/SoundDemoApp.pas) (`-dSDLMIX`), [audio](audio.md) |
| Serve requests or handle WebSockets | `THttpServer`, `TWsClient` | [Apus.HttpServer](../Base/Apus.HttpServer.pas), [Apus.WSClient](../Base/Apus.WSClient.pas) | [WebSockets](websocket_server.md) |
| Send data blocks over UDP | `NetInit`, `TConnection.SendData`, `GetMsg`, `NetDone` | [Apus.Engine.UdpTransport](../Apus.Engine.UdpTransport.pas) | [UDP](networking.md#receive-a-data-block-over-udp) |
| Exchange game messages over HTTP | `TGameServer`, `Connect`, `SendData` | [Apus.Engine.HttpGameServer](../Apus.Engine.HttpGameServer.pas), [Apus.Engine.HttpGameClient](../Apus.Engine.HttpGameClient.pas) | [Session flow](networking.md), [server](../demo/2-features/Networking/NetServerScene.pas), [client](../demo/2-features/Networking/NetClientScene.pas) |

### Widgets and debugging

| Task | Entry point | Source | Example or guide |
|---|---|---|---|
| Create and arrange controls | `TUIElement`, `TUIButton`, `TRowLayout`, `TGridLayout` | [Apus.Engine.UI](../Apus.Engine.UI.pas), [Apus.Engine.UITypes](../Apus.Engine.UITypes.pas), [Apus.Engine.UIWidgets](../Apus.Engine.UIWidgets.pas), [Apus.Engine.UILayout](../Apus.Engine.UILayout.pas) | [UILab](../demo/2-features/UILab/UILabApp.pas), [layout](ui.md#layout), [table and focus](panels.md) |
| Share a command across menus, buttons and shortcuts | `TUIAction`, `TGameScene.AddAction`, `UpdateActions` | [Apus.Engine.Actions](../Apus.Engine.Actions.pas), [Apus.Engine.Scene](../Apus.Engine.Scene.pas) | [UI actions](ui_actions.md) |
| Choose a palette or style an element | `ApplyTheme`, `element.style.SetAttr` | [Apus.Engine.Style](../Apus.Engine.Style.pas) | [StyleDemo](../demo/2-features/StyleDemo/StyleDemoApp.pas), [theme keys](#standard-widget-themes) |
| Draw a custom control in the stock style | `DrawElementBox`, `ResolveUITextStyle`, `WriteUIText`, `TTextAlignment` | [Apus.Engine.DefaultStyle](../Apus.Engine.DefaultStyle.pas), [Apus.Engine.Types](../Apus.Engine.Types.pas) | [Text and DPI](text_and_dpi.md) |
| Display a temporary message | `ShowToast(text,kind)` | [Apus.Engine.Notifications](../Apus.Engine.Notifications.pas) | [Startup warnings](../Apus.Engine.GameApp.pas) |
| Inspect controls and tune values at runtime | `Ctrl+Shift+I`, `TTunerWindow` | [Apus.Engine.UIInspector](../Apus.Engine.UIInspector.pas), [Apus.Engine.Tuner](../Apus.Engine.Tuner.pas) | [Runtime inspection](timing.md), [ShadowMap](../demo/3-advanced/ShadowMap) |
| Measure frame stutter | `window.timings`, Robot `fps` | [Apus.Engine.Window](../Apus.Engine.Window.pas), [Apus.Engine.Game](../Apus.Engine.Game.pas) | [Timing](timing.md), [MeshStress](../demo/3-advanced/MeshStress) |
| Drive a running UI from a test | `ui.tree`, `ui.element` | [Apus.Engine.RobotAPI](../Apus.Engine.RobotAPI.pas) | [Robot API](../robot_api_protocol.md) |

### Graphics and assets

| Task | Entry point | Source | Example or guide |
|---|---|---|---|
| Draw sprites, primitives and gradients | `draw.Centered`, `draw.FillRect` | [Apus.Engine.API](../Apus.Engine.API.pas), [Apus.Engine.Draw](../Apus.Engine.Draw.pas) | [Draw2D](../demo/2-features/Draw2D/Draw2DApp.pas), [gradients](gradient_fills.md) |
| Measure and draw text | `txt.Width`, `txt.Write` | [Apus.Engine.TextDraw](../Apus.Engine.TextDraw.pas) | [TextDemo](../demo/2-features/TextDemo/TextDemoApp.pas), [text and DPI](text_and_dpi.md) |
| Load, share and sample images | `LoadImage`, `TTexture`, `FreeImage` | [Apus.Engine.API](../Apus.Engine.API.pas), [Apus.Engine.ImageTools](../Apus.Engine.ImageTools.pas), [Apus.Engine.Resources](../Apus.Engine.Resources.pas) | [AdvTex](../demo/3-advanced/AdvTex/AdvTexApp.pas), [texture lifetime](ch21_resource_system.md), [atlases](sprites.md) |
| Load an image in the background | `RequestImage`, `IImageRequest.TakeTexture` | [Apus.Engine.ImgLoadQueue](../Apus.Engine.ImgLoadQueue.pas) | [Frame responsiveness](drawing.md#keep-the-frame-responsive) |
| Draw into a texture | `gfx.BeginPaint`, `gfx.EndPaint` | [Apus.Engine.API](../Apus.Engine.API.pas) | [Scaled canvas](#offscreen-rendering-on-a-scaled-canvas) |
| Build, import and display geometry | `TMesh`, `ParseMeshOBJ`, `TGpuMesh` | [Apus.Engine.Mesh](../Apus.Engine.Mesh.pas), [Apus.Engine.MeshShapes](../Apus.Engine.MeshShapes.pas), [Apus.Engine.OBJLoader](../Apus.Engine.OBJLoader.pas), [Apus.Engine.GpuMesh](../Apus.Engine.GpuMesh.pas) | [GPU uploads](meshes.md#upload-a-shape), [Simple3D](../demo/1-start/Simple3D/Simple3DApp.pas), [MeshLab](../demo/2-features/MeshLab/MeshLabApp.pas) |
| Load an AEM model with materials | `TModelAsset.LoadAEM`, `TModelStockMaterials` | [Apus.Engine.Model](../Apus.Engine.Model.pas) | [ModelMaterials](../demo/2-features/ModelMaterials/ModelMaterialsApp.pas), [materials](model_materials.md) |
| Draw debug shapes in 3D | `SetupRender`, `Axes`, `Flush` | [Apus.Engine.DebugDraw](../Apus.Engine.DebugDraw.pas) | [MeshLab](../demo/2-features/MeshLab/MeshLabApp.pas) |
| Use a custom shader | `IShader.Build`, `shader.UseCustom` | [Apus.Engine.API](../Apus.Engine.API.pas), [Apus.Engine.ShadersGL](../Apus.Engine.ShadersGL.pas) | [Custom programs](shaders.md), [AdvTex](../demo/3-advanced/AdvTex/AdvTexApp.pas) |
| Light a surface and cast shadows | `shader.NormalMap`, `shader.Shadow`, `UseShadowCascades` | [Apus.Engine.API](../Apus.Engine.API.pas) | [NormalMap](../demo/3-advanced/NormalMap/NormalMapApp.pas), [ShadowMap](../demo/3-advanced/ShadowMap/ShadowMapApp.pas) |

### Files and settings

| Task | Entry point | Source | Example or guide |
|---|---|---|---|
| Read and write typed settings | `TConfig` | [Apus.Config](../Base/Apus.Config.pas) | [Configuration](config_files.md), [saving settings](../Base/manual/storage.md#settings-and-live-values) |
| Read assets through file providers | `Files.Exists`, `Files.LoadAsBytes`, `Files.Save` | [Apus.Files](../Base/Apus.Files.pas) | [Archive providers](../Base/manual/storage.md#add-an-archive-or-overlay) |
| Locate bundled resources and writable folders | `BaseDir`, `AppDataDir`, `LogDir`, `TempDir` | [Apus.Core](../Base/Apus.Core.pas) | [Application bundles](../platform/BUILDING_BUNDLES.md) |
| Store numbers independently of locale | `Conv.ToStr(v,maxDec,minDec,'.')`, `Conv.ToFloat` | [Apus.Conv](../Base/Apus.Conv.pas) | [Conversion rules](../Base/manual/foundation.md#parse-and-format-deliberately) |
| Read a `name=value` command-line option | `GetParam` | [Apus.Utils](../Base/Apus.Utils.pas) | [Application startup](../Apus.Engine.GameApp.pas) |

### Standard widget themes

Call `ApplyTheme('dark')` or `ApplyTheme('light')` from `Apus.Engine.Style` to select the
palette. Standard widgets resolve their style tokens when drawing. The theme switch in
[UILab](../demo/2-features/UILab) applies both palettes to the same controls.

| Widget | Style keys |
| --- | --- |
| Label and button | `color`. Buttons also use `fill`, `fill-shade`, `border-color`, `box-shadow` and `text-shadow`. `focus-color` recolors the stock button border. `:pressed` removes the stock drop shadow, and `content-press-offset` controls how far the caption and children move down. |
| Checkbox and radio button | `color` for the caption, `border-color` for the indicator, `tick-color` for the mark, `focus-color` for the focused indicator border. |
| Edit box | `fill` and `border-color` come from `&input` and `&control-border`. Use `placeholder-color` for placeholder and completion text, `selection-fill` and `selection-color` for selected text, and `caret-color` and `caret-width` for the caret. The caret width is in logical units. |
| Combo box | Same default box as the edit box. `arrow-color` defaults to the caption color. Use `frame.style` for the popup box and `popup.style` for the rows. |
| List box | `fill` for the background, `color` for the rows, `row-hover-fill` and `row-hover-color` for the hovered row, `selection-fill` and `selection-color` for the selected row. Explicit color fields override the row styles or paint `bgColor` over the box. Set a field to `clDefault` to use the style. |
| Scrollbar | `color` for the thumb, `track-color` for the track, `:hover { color: ... }` for a hovered thumb, and `active-color` while dragging. |
| Simple hint | Both themes use a pale yellow background with dark text, a thin dark border and a 1 px corner radius. Override the background with `hint-fill`, the border with `border-color` and the text with `color`. |
| `MessageScene` | The `message-dialog` named style supplies the box and `color`. `title-color` can override the title separately. |

Use `element.style.SetAttr` to change individual keys on a stock widget. Assigning
`styleInfo` replaces its current style block. `DefineTheme` accepts semantic tokens for an
application palette. `input` defaults to `&surface-alt` and `control-border` to `&border-light`
when omitted from an application theme.

## 3. Names, ownership and input

- **Names.** Use letters, digits, `_` and `\`. Avoid spaces and leading
  digits. A duplicate live name in the same class registry raises
  `Duplicate object name`. A leading `_` skips registration and publication.
  Keep captions separate from identifiers.
- **UI lifetime.** Freeing a parent frees its descendants. Free a panel's
  root in its window thread before rebuilding it with the same names.
  Use `Remove` from another thread. See [ownership](ui.md#ownership-and-identity).
- **Keyboard.** Return **false** from `TUIElement.onKey` to consume a key,
  **true** from `TGameScene.onKeyDown` or `onKeyUp`. Check [routing order](ui.md#keyboard-routing)
  if a shortcut fails while an editor has focus.
- **Widget events.** Use `onClickMethod` for a button handler on an object.
  A slider calls `onChanging` as the value moves and `onChange` when the user
  finishes a change. Setting `curItem` or `curTag` on a combo box in code
  does not send `ONSELECT`. See the [signal inventory](engine_signal_inventory.md).
- **Threads.** GPU work belongs on the owning window's render thread.
  A worker's thread-local `window` normally starts as `nil`. `onClickAsync`
  supplies the clicked element's window but no graphics context. Use a
  live window reference and check the result of `wnd.QueueCall`.
  See [cross-thread access](application.md#which-window-am-i-working-with).
- **Files.** Read resources through `Files` so packs and additional roots
  participate in lookup. Pass a buffer to third-party decoders. Treat
  `BaseDir` as read-only and use `AppDataDir` for writable settings.
- **Assets.** Pair each acquired texture reference with `FreeImage`.
  An alias to an existing reference adds no ownership. A `TMesh` returned
  by `ParseMeshOBJ` belongs to the caller. Release it with `mesh.Free`.
  See [images and textures](ch21_resource_system.md).

### Offscreen rendering on a scaled canvas

**Allocate render textures in physical pixels.** A 1120×720 canvas displayed at
2240×1440 needs a 2240×1440 texture for a full-resolution copy. A 1120×720
texture loses detail when stretched back onto the screen. Text and thin borders
make the loss especially visible. For a simple overlay such as a tooltip, draw
directly on the canvas when possible.

For a full-canvas effect, allocate `buffer` at `wnd.surface.renderSize` and
recheck its dimensions after a resize or DPI change. `gfx.BeginPaint(buffer)`
starts with one canvas unit per texel, so `gfx.target.pixelRatio` inside the
block initially reports 1. Restore the original canvas mapping before measuring
or drawing text.

```pascal
gfx.BeginPaint(buffer);
try
  gfx.target.Viewport(0,0,buffer.width,buffer.height,wnd.canvasWidth,wnd.canvasHeight);
  // Draw in the same canvas coordinates as on screen.
finally
  gfx.EndPaint;
end;
```

For a **cropped region** at fractional scale, map both edges of each axis to
physical pixels. Round the left and top down and the right and bottom up.
Keep the full viewport shifted by the negative crop origin, then sample the
exact, unrounded bounds when drawing the texture back. Stretching the rounded
crop over the original rectangle can blur even a stationary window. See
`TShowWindowEffect.UpdateBuffer` and `DrawScene` in
[`Apus.Engine.SceneEffects.pas`](../Apus.Engine.SceneEffects.pas).

## 4. When something goes wrong

- Look for `Logs/game.log` beside the executable. Bundles and read-only installs
  use `LogDir`. Check `appSetup.logFile` for a custom name. **Start at the first error.**
  An exception inside an event handler is caught and logged (`Error in event handler`,
  `Error in handling event`) and execution continues; the visible failure (often an access
  violation in the frame, `Error in main loop`, repeated every frame) can come much later.
  Typical case: an invalid UI element name. The element is created and attached, but its
  name is rejected in the `UI\ItemCreated` handler (only in builds with assertions on), so
  code that looks the element up by name gets `nil` and crashes frames later.
- **Compiler errors:** a missing unit in `uses` makes FPC report a cascade of
  `Identifier not found`; fix the first one. Find the unit through the table in section 2;
  the less guessable homes are `Apus.Engine.DefaultStyle` (drawer helpers),
  `Apus.Engine.Types` (shared enums like `TTextAlignment`) and `Apus.Utils`.
- `IShader.Build` raises an exception whose message already lists the shader source lines
  around the error, with line numbers. Pass the shader file text as is, so the numbers
  match the file.
- Debug builds: `Ctrl+Shift+I` opens the UI inspector (element tree and live fields) for
  the window.
- The Robot API lets a test drive the running application and query UI elements; when the
  application stops answering robot requests, look at `game.log` first.

## 5. Common API choices

- Call `slider.Setup(0,1,0)` on a `TUISlider` for a continuous value such as volume. The third
  argument is the step. Use `TUIScrollBar` for a scroll position and a visible
  range. Its drag position rounds to an integer.
- After `shader.UseCustom`, call `TGpuMesh.Draw` as usual. The mesh supplies
  its vertex layout and buffers while the custom program stays selected.
  Its inputs must match the mesh layout.
- On a texture with mipmaps, `fltBilinear` selects the nearest mip level and
  interpolates texels within it. Use `fltTrilinear` to blend adjacent levels.

## 6. Linking this guide from your project

In the project's `CLAUDE.md` (agents that support includes):

```
@<engine checkout>/manual/using_the_engine.md
```

For other tools, link to `manual/using_the_engine.md` in your project
instructions. Point to the copy in the engine checkout your project builds
against, so the guide and the code stay together.
