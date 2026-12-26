# 2D drawing

[Manual](README.md) · Part I · [Previous](scenes.md) · [Next](ui.md)

The window prepares a render target before calling a scene's `Render`.
A scene issues drawing commands in the order it wants the layers to
appear. Widgets stay in their parent's tree between frames.
Create controls once in `Load` and draw the changing picture in `Render`.

## Choose a canvas

A window has a client area, a canvas for drawing and an image that the GPU
renders. The three sizes can differ. The canvas determines positions.
The render size determines how many pixels are available for detail.
The display rectangle tells you where the result appears in the window.

Choose a policy in `TGameApplication.SetupApplication`. The initial
`windowSetup.size` is independent of the canvas policy.

| Policy | On resize | A typical use |
|---|---|---|
| `SetupFullWindow` (default) | Canvas follows the client area | Editors where more space should reveal more content |
| `SetupLogicalCanvas(96)` | Canvas units follow the display DPI | Tools with dimensions expressed in logical pixels |
| `SetupFixedCanvas(1280,720)` | Keeps the design coordinates and fits the aspect ratio, leaving margins when necessary | Board games and authored scenes |
| `SetupPixelArt(320,180)` | Renders at the design resolution and requests integer scaling | Pixel art |

For a mobile screen where one dimension should follow the available
space, use `SetupMobilePortrait(width)` or `SetupMobileLandscape(height)`.
The first fixes the canvas width and derives its height. The second
fixes the height. Check `window.surface.safeAreaRect` in canvas units after [surface changes](ch18_application_lifecycle.md#7-surface-changes)
before placing controls near edges.

A fixed canvas normally renders at the resolution of the fitted display
area. A 1280 × 720 canvas on a 2560 × 1440 surface can therefore use all
the available pixels. `TFixedCanvasRender.cheap` instead requests a
1280 × 720 render target and scales its result. That lowers the pixel
workload at the expense of fine detail.

Read `window.canvasWidth` and `window.canvasHeight` for the current
drawing area. X increases to the right and Y downward. For positions
inside a widget, use the [parent's client coordinates](ui.md#layout).
The [surface change sequence](ch18_application_lifecycle.md#7-surface-changes)
explains when these values become valid after a resize.

## Issue drawing commands

The public interfaces are in [Apus.Engine.API](../Apus.Engine.API.pas).
`gfx.target` controls the destination, `draw` draws primitives and images,
and `txt` measures and draws text. Here is a typical fullscreen UI scene
with a background, a translucent strip and a label.

```pascal
procedure TMainScene.Render;
begin
  gfx.target.Clear($FF203040);
  draw.FillRect(0,0,window.canvasWidth-1,47,$90000000);
  txt.Write(0,16,30,$FFFFFFFF,'Overview');
  inherited;
end;
```

The integer `FillRect` includes the last pixel on both axes, so the strip
is 48 units high. Colors use `$AARRGGBB`. With ordinary alpha blending,
the first pair determines opacity. Font handle zero uses `game.defaultFont`.
The text y coordinate denotes the baseline by default. `inherited` in a
`TUIScene` draws the controls over the strip. Put a diagnostic overlay
after that call if it must cover the controls too.

For additional shapes and gradients see [Draw2D](../demo/2-features/Draw2D/Draw2DApp.pas)
and [Gradient fills](gradient_fills.md).

## Draw an image

Use a `TTexture` for drawing. Acquire it outside the frame loop, reuse the
handle and match each acquired reference with `FreeImage`. The same
texture can be drawn repeatedly at different positions and scales.
[HelloEngine](../demo/1-start/HelloEngine/HelloEngineApp.pas) does this
with one sprite. [Images and textures](ch21_resource_system.md) explains
sharing, private copies, views and lifetime.

| Operation | Call on `draw` |
|---|---|
| Place the top left at a position | `Image(x,y,tex)` |
| Center a uniformly scaled sprite | `Centered(x,y,scale,tex)` |
| Rotate around a pivot | `RotScaled(x,y,scaleX,scaleY,angle,tex)` |
| Draw a source rectangle from an atlas | `ImagePart(x,y,tex,clNeutral,sourceRect)` |
| Fit the whole image inside a box | `Inside(left,top,right,bottom,tex)` |
| Fill the box and crop the excess | `Cover(left,top,right,bottom,tex)` |

`Inside` and `Cover` take box edges. A box from (0,0) to (320,180)
has width 320 and height 180. For untinted sprites, omit the color or
pass `clNeutral` (`$FF808080`). White and neutral have different meanings
in the stock texture modulation path.

For animated sheets, frame rectangles and named assets packed into a single
image, see [Sprites and atlases](sprites.md).

## Keep the frame responsive

- If file reads or decoding stall a frame, queue `RequestImage` in
  [Apus.Engine.ImgLoadQueue](../Apus.Engine.ImgLoadQueue.pas). Keep the
  request, poll its `Status` and call `TakeTexture` once when ready.
  On failure read `ErrorMessage`. If the scene no longer needs the
  image, call `Cancel`. The first draw can still incur an upload.
- When a layer can be drawn directly, draw it in place. For a cached layer
  or a postprocessing pass, size a full-resolution target from
  `window.surface.renderSize`. Pair `gfx.BeginPaint` with `gfx.EndPaint`
  in a `finally` block. Restore the canvas mapping inside the pass if its
  drawing code expects canvas units. See the [offscreen example](using_the_engine.md#offscreen-rendering-on-a-scaled-canvas).
- A cached caption depends on the font handle and scale as well as the
  string. Measure and draw with the same handle. Reconsider cached sizes
  when DPI or UI scale changes. See [Text and DPI](text_and_dpi.md).

**Next** · [UI and input](ui.md)
