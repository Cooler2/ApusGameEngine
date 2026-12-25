# Using Apus Engine

Start with [HelloEngine](../demo/1-start/HelloEngine/HelloEngineApp.pas) to see a
running scene. [Build and run it](../README.md) and click **Change color**.
Follow the click from `TMainScene.Load`, where the button is created, to
`ChangeColor`, which updates `palette`. On the next frame, `Render` uses the
new palette to draw the orbit and sprites. The same texture is drawn many times.
`InitGfx` loads it once and `Destroy` releases it.

## Your first scene

Copy [ProjectTemplate](../demo/1-start/ProjectTemplate/README.md) and run it
unchanged first. You should see a blue window with an **Exit** button.
Keep the entry point and application class. In `ProjectTemplateApp.pas`,
`SetupApplication` sets window and renderer options. `CreateScenes` creates
the scene named `Main` and asks the engine to show it.

Add a button that changes the background. The scene needs one bit of state
and a method to toggle it. Replace the `TMainScene` declaration with this one.

```pascal
TMainScene=class(TUIScene)
 dark:boolean;
 procedure ToggleBackground;
 procedure Load; override;
 procedure Render; override;
end;
```

Keep the `sceneMain` variable and the application methods. Replace the scene
methods at the end of the unit with the following code.

```pascal
procedure TMainScene.Load;
var
 btn:TUIButton;
begin
 btn:=TUIButton.Create(180,36,UI,'Main\Background').Setup('Change background');
 btn.Center;
 btn.onClickMethod:=ToggleBackground;

 btn:=TUIButton.Create(80,30,UI,'Main\Close').Setup('Exit');
 btn.SetPos(UI.clientWidth-16,16,pivotTopRight).SetAnchors(1,0,1,0);
 Link('UI\Main\Close\OnClick','Engine\Cmd\Exit');
end;

procedure TMainScene.ToggleBackground;
begin
 dark:=not dark;
end;

procedure TMainScene.Render;
begin
 if dark then gfx.target.Clear($FF16212D)
  else gfx.target.Clear($FF406080);
 inherited;
end;
```

Rebuild and click **Change background** twice. The window should turn dark,
then blue again. Resize it. `Center` keeps the first button centered.
The second button uses its top-right corner as the pivot. Its anchors
keep it 16 logical units from the top and right edges of the parent.

The two buttons illustrate different ways to handle a click. A method can
change the state of this particular scene. `Link` connects the other button's
signal to a command the engine already understands. Click **Exit** to close
the application.

Keep drawing in `Render`. `Load` builds the controls before the scene is shown
and can run without a graphics context. In `Render`, `inherited` draws the
controls over the background. If you clear the screen after that call, you
paint over the buttons.

For a second screen, see [Scenes](../demo/2-features/Scenes/Scenes.dpr).
`SceneA` and `SceneB` are instances of the same class. `TTransitionEffect`
switches between them. `SceneW` is a dialog drawn over the current scene in
the same OS window. For a separate OS window, see
[WindowLab](../demo/2-features/WindowLab/WindowLabApp.pas).

## 1. Where the documentation is

| What | Where |
|---|---|
| Published manual chapters | [`manual/README.md`](README.md) |
| Threads, phases, where state lives, `Create` → `Prepare` → `Run` | [`ch18_application_lifecycle.md`](ch18_application_lifecycle.md) |
| Images and textures: loading, sharing, `liffAllowChange`, freeing at run time, render-thread rules | [`ch21_resource_system.md`](ch21_resource_system.md) |
| Config files (CTL3, `Apus.Config`) | [`config_files.md`](config_files.md) |
| Fonts, text size, DPI, custom drawers | [`text_and_dpi.md`](text_and_dpi.md) |
| Which signals the engine sends (UI, combo, window...) | [`engine_signal_inventory.md`](engine_signal_inventory.md) |
| Robot API: automating and testing a running application | [`robot_api_protocol.md`](../robot_api_protocol.md) |
| Working demos with a one-line description each | [`demo/demo_inventory.md`](../demo/demo_inventory.md) |
| What changed since engine4 | [`engine_changes.md`](../engine_changes.md), [`Base/engine5_changes.md`](../Base/engine5_changes.md) |
| What is done, in progress, planned | [`engine5_feature_roadmap.md`](../engine5_feature_roadmap.md) |

Below that level, the documentation is the comment next to the declaration in the unit's
interface section. If a comment and the code disagree, or a contract you need is not
written anywhere, that is a defect of the engine: report it, do not just work around it.

## 2. Units and examples

| Task | Units | Look at |
|---|---|---|
| Application skeleton, scenes | `Apus.Engine.GameApp` (`TGameApplication`), `Apus.Engine.Scene`, `Apus.Engine.UIScene` | `demo/1-start/ProjectTemplate`, `demo/1-start/HelloEngine`, `demo/2-features/Scenes` |
| Global drawing objects | `Apus.Engine.API`: `game`, `gfx`, `draw`, `txt`, `shader`, `transform` | ch18 |
| UI elements and widgets | `Apus.Engine.UITypes` (`TUIElement`), `Apus.Engine.UIWidgets` (button, combo, scrollbar, edit box...), `Apus.Engine.UILayout` | `demo/2-features/UILab`, `demo/2-features/WindowLab`, `demo/2-features/StyleDemo` |
| A custom-drawn UI element in the stock look | `Apus.Engine.DefaultStyle`: `DrawElementBox`, `ResolveUITextStyle`, `WriteUIText`; text alignment `TTextAlignment` is in `Apus.Engine.Types` | `text_and_dpi.md` (custom drawers) |
| Commands shared by menus, toolbar buttons and shortcuts (Undo, Save...) | `Apus.Engine.Actions` (`TUIAction`), `TGameScene.AddAction`/`UpdateActions`, `TUIPopupMenu.Add(action)`, `TUIButton.action` | `manual/ui_actions.md`, `demo/2-features/UILab` (Menus / actions) |
| Keyboard, mouse, controllers and gamepad navigation | `Apus.Engine.Keys`, `Apus.Engine.Window`, `Apus.Engine.Controller`, `TGameBase.DPadCustomPoint` | `demo/2-features/InputDemo` (SDL backend for controllers) |
| Messages to the user (result, refusal, error) | `Apus.Engine.Notifications`: `ShowToast(text, kind)` | |
| Text and fonts | `Apus.Engine.TextDraw` (`txt`) | `demo/2-features/TextDemo`, `text_and_dpi.md` |
| 2D primitives, gradients | `Apus.Engine.Draw` (`draw`) | `demo/2-features/Draw2D`, `gradient_fills.md` |
| Images, textures, sampling | `Apus.Engine.Resources` (`TTexture`, `LoadImage` flags) | `demo/3-advanced/AdvTex`, ch21 |
| Custom shaders | `shader` (`IShader.Build`, `UseCustom`), `Apus.Engine.ShadersGL` | `demo/3-advanced/NormalMap`, `demo/3-advanced/ShadowMap` |
| Meshes, procedural shapes, OBJ | `Apus.Engine.Mesh`, `Apus.Engine.GpuMesh`, `Apus.Engine.MeshShapes`, `Apus.Engine.OBJLoader` | `demo/2-features/MeshLab`, `demo/1-start/Simple3D` |
| Debug lines and gizmos in 3D | `Apus.Engine.DebugDraw` | `demo/2-features/MeshLab` |
| Sound (opt-in, `-dSDLMIX`) | `Apus.Engine.Sound`, `Apus.Engine.SoundSDL` | `demo/2-features/SoundDemo` |
| Config / experiment description | `Apus.Config` | `config_files.md` |
| Any file access | `Apus.Files`: `Files.Exists`, `Files.LoadAsBytes`, `Files.Save`... | |
| Application folders | `Apus.Core`: `BaseDir` (read-only resources; the `.app` Resources on macOS), `AppDataDir`, `LogDir`, `TempDir` | |
| Numbers in files, independent of the locale | `Apus.Conv`: `Conv.ToStr(v, maxDec, minDec, '.')`, `Conv.ToFloat` | |
| Command-line `name=value` parameters | `Apus.Utils`: `GetParam` | |
| Automated GUI tests | `Apus.Engine.RobotAPI` | `robot_api_protocol.md` |

### Standard widget themes

Call `ApplyTheme('dark')` or `ApplyTheme('light')` from `Apus.Engine.Style` to select the
palette. Standard widgets resolve their style tokens when drawing. The theme switch in
`demo/2-features/UILab` applies both palettes to the same controls.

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

## 3. Conventions you cannot guess

- **UI element names are identifiers.** Letters, digits, `_` and `\`; no spaces, no
  leading digit. Names live in a per-class registry: a second live element with the same
  name raises `Duplicate object name`. A name starting with `_` is neither registered nor
  published, so it need not be unique - use it for elements you create dynamically.
  Do not build names from captions ("View & Light" is not a valid name).
- **Who owns a UI subtree.** Freeing an element frees its children; free it in the
  window's thread, from other threads call `Remove`. If you keep a plain
  object that wraps a panel, its destructor must free the panel's root element, otherwise
  rebuilding the panel fails on the old names that are still in the tree.
- **Two opposite key-handler conventions.** `TUIElement.onKey` returns **false** when it
  consumed the key; `TGameScene.onKeyDown/onKeyUp` return **true** when they consumed it.
  Routing order: the focused element (after its ancestors' `onDescendantKey` filters) →
  UI hotkeys → scene hotkeys (`RegisterHotKey`) → `onKeyDown`. A key the focused element
  consumes never reaches the scene.
- **Widget events.** Use `onClickMethod` for a button handler on an object.
  A slider calls `onChanging` as the value moves and `onChange` when the user
  finishes a change. For named signals, see the [signal inventory](engine_signal_inventory.md).
  Setting `curItem` or `curTag` on a combo box in code does not send `ONSELECT`.
- **Threads.** GPU work only in the render thread of the window it belongs to. From a UI
  handler or another thread, post the work with `window.QueueCall`. The `window` variable
  is `nil` by default in a worker. `onClickAsync` supplies the clicked element's
  window, but the worker still has no graphics context. See [thread roles](ch18_application_lifecycle.md#1-threads-and-their-roles).
- **Files go through `Files`**, so packs and extra data roots see them. Third-party
  loaders get data as a memory buffer, not a path.
- **Resources are reference counted**: free what you loaded (`FreeImage`, `Free`).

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

- The log is `game.log` in `LogDir`. **Read it from the first error, not the last.**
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

## 6. Connecting this page to a consumer project

In the project's `CLAUDE.md` (agents that support includes):

```
@<engine checkout>/manual/using_the_engine.md
```

In `AGENTS.md` and for humans, a plain sentence: "Before using an engine API, read
`<engine checkout>/manual/using_the_engine.md`; the engine documentation it links to is
the reference, report contracts it does not cover."
