# Sprites, sheets and texture atlases

[Manual](README.md) · Part II · [Previous](ch21_resource_system.md) · [Next](text_and_dpi.md)

A sprite can be as small as a texture reference and a position. A hundred
units on a map can share one image. Their positions, orientations and
animation times belong to the units. Keep the texture in an object that
lives at least as long as all of them.

| What changes between draws? | Representation | Cost to plan for |
|---|---|---|
| Position, angle or scale | Reuse the same `TTexture` with [draw](drawing.md#draw-an-image) | One draw request per sprite |
| Frame of a regular sheet, drawn at its own size | Pass a rectangle to `draw.ImagePart` | Compute the rectangle, no new texture handle |
| Part of a sheet that you also scale or rotate | Make a `ClonePart` view per frame and draw it like any other image | One handle per view, shared pixel storage |
| Packing of many separately named assets | Load an atlas and keep requesting images by name | One shared sheet stays resident while any view needs it |

## Select a frame

A horizontal strip with eight 32 × 32 cells occupies 256 × 32 pixels.
For zero-based frame 3 the source rectangle is `(96,0,128,32)`.
The right and bottom edges are exclusive. Rectangles are relative to the
view, so the same calculation works on a strip inside a larger sheet.

```pascal
procedure DrawFrame(sheet:TTexture;x,y,frame:integer);
var
  left:integer;
begin
  left:=(frame mod 8)*32;
  draw.ImagePart(x,y,sheet,clNeutral,Types.Rect(left,0,left+32,32));
end;
```

Use `Types` and `Apus.Engine.API`. Pass a nonnegative frame number.
At ten frames per second, `elapsedMs div 100` selects the frame.
Use elapsed simulation time if an animation should pause with the game.
Multiple draws of the same state then agree on the pose.

For a grid, the column is `frame mod columns` and the row is
`frame div columns`. Multiply each by the corresponding cell stride,
including any padding. Add the inset to reach the first visible texel.
The width and height of the rectangle should exclude that padding.

## Reuse a view

For the same strip, store `pose:TTexture` in the asset owner. Create the
view once after loading the sheet, for example in `InitGfx`.

```pascal
pose:=sheet.ClonePart(Types.Rect(96,0,128,32));
```

Now `draw.Centered(x,y,scale,pose)` places the center of the selected
cell at `(x,y)`. Keep the same origin across frames. If a packer trims
transparent margins differently in each frame, store a pivot offset
with each rectangle or the sprite will jump during playback.

Each clone retains a reference to its backing storage. Release `pose` and
the original sheet with separate `FreeImage` calls. A plain assignment
of a handle to another field creates no extra reference. See
[views](ch21_resource_system.md#6-views-clones-and-parts) and
[ClonePart](../Apus.Engine.Resources.pas).

## Load an atlas by name

Use an atlas when callers know logical image names and should be
independent of how the pixels are packed. For a minimal test put a
64 × 32 image called `icons.png` beside a text file `icons.atl` in the
working directory. Put a different icon in each half of the image.

```text
64 32
0 0 32 32 open.png
32 0 32 32 save.png
```

The header gives sheet dimensions. Each row gives x, y, **width, height**
and a name relative to the atlas directory. Register the sheet before
starting concurrent image loads. With `saveIcon:TTexture` initially nil
and `Apus.Engine.API` in scope, use these calls once at startup.

```pascal
LoadAtlas('icons');
saveIcon:=LoadImageFromFile('save.png');
```

`LoadImageFromFile` uses the supplied path directly. `LoadImage` prepends
`defaultImagesDir` to ordinary relative names. If you use that wrapper,
register the atlas under the same directory and use matching path separators.

A successful lookup gives a 32 × 32 view of the right half even if
`save.png` is absent. With `LoadAtlas('toolbar/icons')`, request
`toolbar/save.png`. Use consistent separators and distinct base names.
The atlas lookup ignores case and the file extension.

[FindLoadedImage](../Apus.Engine.ImageTools.pas) checks the file registry
first. A shareable loose image already in memory can win. `liffNoAtlas`
bypasses atlas lookup, as do `liffSRGB` and `liffClampV`. Use a fresh
process and omit the loose icon when testing the packed path. Release
the icon with `FreeImage`. `ReleaseAtlases` in `Apus.Engine.ImageTools`
drops the lookup table and its references. Existing views remain valid.

## Diagnose seams and unexpected memory use

- At fractional scales, linear filtering can sample neighboring cells.
  Extrude edge texels into a gutter and keep the source rectangle inside
  it. Mipmaps combine larger areas at lower levels. Inspect the smallest
  scale the application actually uses.
- Group assets by lifetime and sampling needs. Keeping a single small
  icon from a level atlas can keep that entire level's sheet alive.
- Reusing a sheet reduces texture changes. Draw order, shader changes,
  clipping and render targets still matter. Preserve painter's order for
  translucent sprites. Compare [frame timings](timing.md) before and after
  changing the packing strategy.

**Next** · [Text and DPI](text_and_dpi.md)
