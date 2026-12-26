# Drawing the lake

[Postcard workshop](README.md) · Step 2 of 4 · [Previous](first_scene.md)

The editor already knows whether it is day or night. To give that choice a
more interesting effect, we can change just one method, `TMainApp.DrawCard`.
The buttons and their handlers can stay as they are.

## Pick a coordinate system

In `SetupApplication` we asked for a 960 × 540 window and called
`SetupFixedCanvas(960,540)`. The two pairs of numbers have different jobs.
The first sets the initial size of the client area, which the platform can
scale for DPI. The second sets the coordinates in which we draw.

The canvas starts at the top left. X increases to the right and Y increases
downward. The center is near (480,270). We will put the shore at y = 338
and the controls at y = 470. When you resize the window, the engine fits
that rectangle into the available space and centers it. A tall window
leaves room above and below the picture.

If you were building a text editor, you would probably want a wider window
to show more text. Leave out `SetupFixedCanvas` in that case, read
`window.canvasWidth` and `window.canvasHeight` in the scene, and position
widgets relative to their parent. [HelloEngine](../../demo/1-start/HelloEngine/HelloEngineApp.pas)
uses that approach to keep the orbit centered.

## Paint from back to front

Imagine cutting this landscape out of colored paper. Start with a rectangle
of sky. Lay a disk on it, then overlap the disk with mountains. Cover the
lower edges of the mountains with water. Drawing in this order saves us
from calculating any of the intersections.

Replace the entire `TMainApp.DrawCard` method in `PostcardApp.pas`.

```pascal
procedure TMainApp.DrawCard;
var
  sky,horizon,ridge,water:cardinal;
  i,x,y,w:integer;

  procedure Peak(left,topX,topY,right:integer;color:cardinal);
  begin
    draw.FillTriangle(left,338,topX,topY,right,338,color,color,color);
  end;

begin
  if night then begin
    sky:=$FF141833;
    horizon:=$FFB47A98;
    ridge:=$FF514975;
    water:=$FF817899;
  end else begin
    sky:=$FF1D647E;
    horizon:=$FFFFCF8B;
    ridge:=$FF447E87;
    water:=$FF4DA6A5;
  end;
  draw.FillGradRect(0,0,959,337,sky,horizon,true);
  if night then
    for i:=1 to 60 do begin
      x:=(i*173) mod 960;
      y:=(i*i*31) mod 195;
      draw.FillRect(x,y,x+1,y+1,$90FFFFFF);
    end;

  draw.FillRRect(656,174,768,286,$FFFFEDC1,56,32);
  Peak(55,302,191,632,ridge);
  Peak(354,574,244,850,ridge);
  Peak(696,864,178,1120,ridge);
  Peak(-320,96,164,470,$FF234960);
  Peak(574,993,211,1290,$FF234960);
  Peak(-240,28,257,365,$FF112F41);
  Peak(738,985,254,1350,$FF112F41);

  draw.FillGradRect(0,338,959,539,water,$FF091D32,true);
  for i:=0 to 17 do begin
    y:=341+i*6;
    x:=712+(i*47 mod 31)-15;
    w:=46-2*i+(i*7 mod 13);
    draw.FillRect(x-w,y,x+w,y+1,$80FFE7AD);
  end;
  txt.Write(txt.GetFont('Default',10),480,72,$FFFEEFD7,'G R E E T I N G S   F R O M',taCenter);
  txt.Write(txt.GetFont('Default',36,fsBold),480,139,$FFFFFFFF,place,taCenter);
end;
```

Rebuild and try **Day / night**. The disk stays in the same place. Against
the blue and gold sky it reads as the sun. Against the stars it becomes
the moon. To see the effect of drawing order, move the `FillRRect` call
below the seven calls to `Peak`. Watch where the bottom of the disk lands.

## How the drawing calls fit together

`FillGradRect` takes two corners and two colors. The final `true` runs the
gradient vertically. The sky ends on row 337 and the water starts on row
338. These integer rectangle calls include both end coordinates. Together
the two opaque fills cover the canvas, so we no longer need to clear it first.

`FillRRect` rounds the corners of a rectangle. Here the radius is half the
side of a square, which gives us a disk. `Peak` wraps `FillTriangle`.
All three vertices get the same color. Give the summit a lighter color
to see how the engine interpolates between vertices.

Read `$80FFE7AD` as four hexadecimal pairs. The first is alpha, followed by
red, green and blue. Alpha `$80` lets about half the water color show
through each reflection. The short lines drift left and right because their
centers depend on `i`. The same calculation gives the same answer every
frame. Calling a random generator here would make the lake flicker.

Finally, `txt.GetFont` selects a size from the built-in face. `taCenter`
centers the text horizontally at x = 480. The y coordinate is the baseline.
Change `place` in `CreateScenes` to a short name of your own. A longer name
grows to both sides of that center line. For variable-length text, measure
it with `txt.Width` using the same font handle you draw with.

The engine now draws a complete postcard in a single method. That makes
it easy to show the same card with the controls removed.

**Next** · [A second scene for preview](scenes.md)

**Further reading** · [Gradient fills](../gradient_fills.md) · [Text and DPI](../text_and_dpi.md) · [Images and textures](../ch21_resource_system.md)
