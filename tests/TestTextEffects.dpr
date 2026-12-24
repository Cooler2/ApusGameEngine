// GPU test for text effect layers (R-33).
// Needs a real GL context (a window is shown), so CI only compiles it.
// Each case draws text with DrawTextFX over an opaque background in a render
// target and compares the result with a CPU reference of the Engine 2 layer
// semantics built from the text mask (the same glyphs drawn by txt.Write):
// shift (bilinear) -> round dilation (spread) -> gaussian X -> gaussian Y -> layer color,
// layers stacked in order, text on top, the whole composite modulated by alpha.
{$APPTYPE CONSOLE}
program TestTextEffects;
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  SysUtils,
  Types,
  Math,
  Apus.Core,
  Apus.Images,
  Apus.EventMan,
  Apus.Engine.Types,
  Apus.Engine.API,
  Apus.Engine.GameApp,
  Apus.Engine.Scene,
  Apus.Strings,
  Apus.Engine.TextDraw,
  Apus.Engine.TextEffects;

{$I ..\Base\tests\Test.inc}

const
  W=512;
  H=128;
  TOLERANCE=2; // max per-channel difference, 0..255
  TEXT_X=60;
  TEXT_Y=80; // baseline

type
  TPlane=array of single; // W*H values

  TTestApp=class(TGameApplication)
    procedure SetupApplication; override;
    procedure CreateScenes; override;
  end;

  TTestScene=class(TGameScene)
    frame:integer;
    procedure Render; override;
    function GetArea:TRect; override;
  end;

var
  rt:TTexture;
  img:TBitmapImage;
  font:TFontHandle;

// Read the whole render target into img (the same image is refilled every time)
procedure ReadTarget;
begin
  if img=nil then img:=TBitmapImage.Create(W,H,ipfARGB);
  gfx.CopyFromBackbuffer(0,0,img);
end;

// Pixel (x,y) of the render target, y from the top
function Pixel(x,y:integer):cardinal;
begin
  result:=PCardinal(UIntPtr(img.ScanLine(y))+UIntPtr(x*4))^;
end;

// Text mask: glyph coverage of txt.Write at the test anchor
function ReadMask(const st:String8;align:TTextAlignment;anchor:integer=TEXT_X):TPlane;
var
  x,y:integer;
begin
  gfx.BeginPaint(rt);
  try
    gfx.target.Clear(0,-1,-1);
    gfx.target.BlendMode(blAlpha);
    txt.Write(font,anchor,TEXT_Y,$FFFFFFFF,st,align);
    ReadTarget;
  finally
    gfx.EndPaint;
  end;
  result:=nil;
  SetLength(result,W*H);
  for y:=0 to H-1 do
    for x:=0 to W-1 do
      result[x+y*W]:=(Pixel(x,y) shr 24)/255;
end;

// Actual result: DrawTextFX over an opaque background
procedure DrawFX(bg,color:cardinal;const st:String8;align:TTextAlignment;
  const layers:array of TTextEffectLayer;layersOnly:boolean=false);
begin
  gfx.BeginPaint(rt);
  try
    gfx.target.Clear(bg,-1,-1);
    gfx.target.BlendMode(blAlpha);
    if layersOnly then
      DrawTextFXLayers(font,TEXT_X,TEXT_Y,color shr 24,st,align,layers)
    else DrawTextFX(font,TEXT_X,TEXT_Y,color,st,align,layers);
    ReadTarget;
  finally
    gfx.EndPaint;
  end;
end;

function Sample(const p:TPlane;x,y:integer):single; inline;
begin
  if (x<0) or (y<0) or (x>=W) or (y>=H) then result:=0
    else result:=p[x+y*W];
end;

// Bilinear sample at a fractional pixel position (pixel centers at integers)
function SampleBilinear(const p:TPlane;fx,fy:single):single;
var
  x0,y0:integer;
  ax,ay:single;
begin
  x0:=Floor(fx); y0:=Floor(fy);
  ax:=fx-x0; ay:=fy-y0;
  result:=(Sample(p,x0,y0)*(1-ax)+Sample(p,x0+1,y0)*ax)*(1-ay)+
          (Sample(p,x0,y0+1)*(1-ax)+Sample(p,x0+1,y0+1)*ax)*ay;
end;

// Gaussian blur along one axis (sigma = blur/3, kernel radius = ceil(3*sigma))
function Gauss(const src:TPlane;blur:single;dirX,dirY:integer):TPlane;
var
  x,y,i,r:integer;
  sigma,sum,s:single;
  weights:array of single;
begin
  sigma:=blur/3;
  r:=Ceil(3*sigma);
  weights:=nil;
  SetLength(weights,2*r+1);
  sum:=0;
  for i:=-r to r do begin
    weights[i+r]:=Exp(-i*i/(2*sigma*sigma+1e-6));
    sum:=sum+weights[i+r];
  end;
  result:=nil;
  SetLength(result,W*H);
  for y:=0 to H-1 do
    for x:=0 to W-1 do begin
      s:=0;
      for i:=-r to r do s:=s+weights[i+r]*Sample(src,x+i*dirX,y+i*dirY);
      result[x+y*W]:=s/sum;
    end;
end;

// Layer alpha (before the layer color) from the text mask
function LayerAlpha(const mask:TPlane;const l:TTextEffectLayer):TPlane;
var
  shifted,grown:TPlane;
  x,y,i,j,r:integer;
  wt,s:single;
begin
  shifted:=nil;
  SetLength(shifted,W*H);
  for y:=0 to H-1 do
    for x:=0 to W-1 do
      shifted[x+y*W]:=SampleBilinear(mask,x-l.dx,y-l.dy);
  // round dilation with an antialiased edge: max of w*a, w = clamp(spread+0.5-dist)
  r:=Ceil(l.spread);
  grown:=nil;
  SetLength(grown,W*H);
  for y:=0 to H-1 do
    for x:=0 to W-1 do begin
      s:=shifted[x+y*W];
      for j:=-r to r do
        for i:=-r to r do begin
          wt:=EnsureRange(l.spread+0.5-Sqrt(i*i+j*j),0,1);
          if wt>0 then s:=Apus.Core.Max(s,wt*Sample(shifted,x+i,y+j));
        end;
      grown[x+y*W]:=s;
    end;
  result:=Gauss(Gauss(grown,l.blur,1,0),l.blur,0,1);
end;

function Channel(c:cardinal;shift:integer):single; inline;
begin
  result:=((c shr shift) and $FF)/255;
end;

// Compare img with the CPU reference; returns the max channel difference
function CompareWithReference(const mask:TPlane;bg,color:cardinal;
  const layers:array of TTextEffectLayer;layersOnly:boolean=false):integer;
var
  alphas:array of TPlane;
  i,x,y,ch,d,idx:integer;
  pr,pa,la,k:single;
  p:array[0..2] of single;
  actual:cardinal;
begin
  SetLength(alphas,length(layers));
  for i:=0 to high(layers) do
    alphas[i]:=LayerAlpha(mask,layers[i]);
  k:=Channel(color,24);
  result:=0;
  for y:=0 to H-1 do
    for x:=0 to W-1 do begin
      idx:=x+y*W;
      // premultiplied accumulator
      pa:=0;
      for ch:=0 to 2 do p[ch]:=0;
      for i:=0 to high(layers) do begin
        la:=Channel(layers[i].color,24)*alphas[i][idx];
        for ch:=0 to 2 do p[ch]:=Channel(layers[i].color,ch*8)*la+p[ch]*(1-la);
        pa:=la+pa*(1-la);
      end;
      if not layersOnly then begin
        la:=mask[idx];
        for ch:=0 to 2 do p[ch]:=Channel(color,ch*8)*la+p[ch]*(1-la);
        pa:=la+pa*(1-la);
      end;
      // over the opaque background with the draw-time alpha
      actual:=Pixel(x,y);
      for ch:=0 to 2 do begin
        pr:=Channel(bg,ch*8)*(1-pa*k)+p[ch]*k;
        d:=abs(round(pr*255)-integer((actual shr (ch*8)) and $FF));
        if d>result then result:=d;
      end;
    end;
end;

function RunCase(const st:String8;align:TTextAlignment;bg,color:cardinal;
  const layers:array of TTextEffectLayer;layersOnly:boolean=false):integer;
var
  mask:TPlane;
begin
  mask:=ReadMask(st,align);
  DrawFX(bg,color,st,align,layers,layersOnly);
  result:=CompareWithReference(mask,bg,color,layers,layersOnly);
end;

procedure CheckCase(const name:String8;const st:String8;align:TTextAlignment;bg,color:cardinal;
  const layers:array of TTextEffectLayer;layersOnly:boolean=false);
var
  diff:integer;
begin
  diff:=RunCase(st,align,bg,color,layers,layersOnly);
  Check(diff<=TOLERANCE,Format('%s: max difference %d > %d',[name,diff,TOLERANCE]));
end;

procedure TestSemantics;
var
  glow,outline,shadow,invisible:TTextEffectLayer;
begin
  StartTest('Layer semantics vs CPU reference');
  glow:=TTextEffectLayer.Glow($BBFFFFFF,10,1);
  outline:=TTextEffectLayer.Outline($FF000000,2);
  shadow:=TTextEffectLayer.Shadow($C0000000,4,3,3);
  CheckCase('glow','Version 1.2.3',taLeft,$FF303840,$FF000000,[glow]);
  CheckCase('outline','12345',taLeft,$FF808080,$FFFFE080,[outline]);
  CheckCase('shadow','Shadow',taLeft,$FFC8BCA4,$FF402010,[shadow]);
  CheckCase('fractional spread','Spread',taLeft,$FF808080,$FFFFFFFF,[TTextEffectLayer.Outline($FF000000,1.6,0)]);
  CheckCase('large blur','Blur',taLeft,$FF101010,$FFFFFFFF,[TTextEffectLayer.Glow($FF40A0FF,24,2)]);
  CheckCase('two layers','Glow + outline',taLeft,$FF203040,$FFFFFFFF,[glow,outline]);
  CheckCase('fractional shift','Offset',taLeft,$FFE0E0E0,$FF000000,[TTextEffectLayer.Shadow($FF2040C0,1.5,-2.5,1.5)]);
  EndTest;

  StartTest('Anchor matches txt.Write');
  invisible:=TTextEffectLayer.Glow($00000000,0); // bakes a sprite with the text only
  CheckCase('left','Anchor',taLeft,$FF303030,$FFFFFFFF,[invisible]);
  CheckCase('center','Anchor',taCenter,$FF303030,$FFFFFFFF,[invisible]);
  CheckCase('right','Anchor',taRight,$FF303030,$FFFFFFFF,[invisible]);
  EndTest;
end;

procedure TestCache;
var
  glow:TTextEffectLayer;
  i:integer;
begin
  glow:=TTextEffectLayer.Glow($FFFFFF00,6,1);
  StartTest('Cache: alpha outside the key');
  CheckCase('opaque','Fade',taLeft,$FF404040,$FF80C0FF,[glow]);
  CheckCase('alpha 0.5','Fade',taLeft,$FF404040,$8080C0FF,[glow]); // same sprite, modulated
  CheckCase('alpha 0.2','Fade',taLeft,$FF404040,$3380C0FF,[glow]);
  EndTest;

  StartTest('Cache: eviction and re-bake');
  gfx.BeginPaint(rt);
  try
    for i:=1 to 80 do // more than the cache holds
      DrawTextFX(font,TEXT_X,TEXT_Y,$FFFFFFFF,'Item '+IntToStr(i),taLeft,[glow]);
  finally
    gfx.EndPaint;
  end;
  CheckCase('evicted entry','Item 1',taLeft,$FF404040,$FFFFFFFF,[glow]);
  CheckCase('recent entry','Item 80',taLeft,$FF404040,$FFFFFFFF,[glow]);
  FlushTextFXCache;
  CheckCase('after flush','Item 80',taLeft,$FF404040,$FFFFFFFF,[glow]);
  EndTest;
end;

procedure TestLayerSprites;
var
  glow:TTextEffectLayer;
begin
  StartTest('Effect-only sprites vs CPU reference and composite cache');
  glow:=TTextEffectLayer.Glow($C0FF8040,4,1);
  // Both modes have rgb=0: they must not share the same cached texture.
  CheckCase('composite first','Layers',taLeft,$FF304050,$FF000000,[glow]);
  CheckCase('layers without glyphs','Layers',taLeft,$FF304050,$FF000000,[glow],true);
  CheckCase('cached layers at half opacity','Layers',taLeft,$FF304050,$80000000,[glow],true);
  CheckCase('cached layers transparent','Layers',taLeft,$FF304050,$00000000,[glow],true);
  CheckCase('composite after layers','Layers',taLeft,$FF304050,$FF000000,[glow]);
  CheckCase('invisible effect has no foreground','Only effect',taCenter,$FF304050,$FFFFFFFF,
    [TTextEffectLayer.Glow(0,0)],true);
  CheckCase('empty layers draw nothing','Empty',taLeft,$FF304050,$FFFFFFFF,[],true);
  FlushTextFXCache;
  CheckCase('layers after flush','FX',taRight,$FF304050,$FF000000,[glow],true);
  CheckCase('two layers only','Layers',taLeft,$FF304050,$FF000000,
    [glow,TTextEffectLayer.Shadow($A0102040,2,3,1)],true);
  EndTest;
end;

// Number of pixels where two masks differ
function MaskDiff(const a,b:TPlane):integer;
var
  i:integer;
begin
  result:=0;
  for i:=0 to high(a) do
    if abs(a[i]-b[i])>0.5/255 then inc(result);
end;

// Faux bold widens the glyph cell by a column: it must be cleared, uploaded and drawn
// with the same width whether the glyph is just rendered, cached or put into a reused atlas area
// Horizontal ink centroid of a mask
function InkCenterX(const p:TPlane):single;
var
  x,y:integer;
  sum,sx:double;
begin
  sum:=0; sx:=0;
  for y:=0 to H-1 do
    for x:=0 to W-1 do begin
      sum:=sum+p[x+y*W];
      sx:=sx+p[x+y*W]*x;
    end;
  if sum>0 then result:=sx/sum else result:=-1;
end;

// The output follows the metrics: the pen positions of Write are PenPositions, tabular
// digits are centered in equal cells
procedure TestOutputMetrics;
const
  TEXTS:array[0..1] of String8=('Hello, World 42','-12:34.5');
var
  saved,tab,big,fnt:TFontHandle;
  pos:SingleArray;
  i,t,f:integer;
  okPos,okMeasure:boolean;
  m1,m8,mOpt:TPlane;
  c1,c8,p1:single;
  st:String8;
begin
  StartTest('Output follows the text metrics');
  okPos:=true; okMeasure:=true;
  for f:=0 to 1 do
    for t:=0 to high(TEXTS) do begin
      if f=0 then fnt:=font else fnt:=font or fsTabularDigits;
      st:=TEXTS[t];
      gfx.BeginPaint(rt);
      try
        txt.Write(fnt,TEXT_X,TEXT_Y,$FFFFFFFF,st,taLeft,toMeasure);
      finally
        gfx.EndPaint;
      end;
      txt.PenPositions(fnt,UTF8.Decode(st),pos);
      for i:=1 to length(st)-1 do // [0] is the anchor, the last one the ink edge
        if txt.MeasuredRect(i).Left-TEXT_X<>round(pos[i]) then okPos:=false;
      gfx.BeginPaint(rt);
      try
        txt.Write(fnt,TEXT_X,TEXT_Y,$FFFFFFFF,st,taLeft,toMeasure or toDontDraw);
      finally
        gfx.EndPaint;
      end;
      for i:=1 to length(st)-1 do
        if txt.MeasuredRect(i).Left-TEXT_X<>round(pos[i]) then okMeasure:=false;
    end;
  Check(okPos,'Write moves the pen as PenPositions');
  Check(okMeasure,'measuring without drawing gives the same positions');

  saved:=font;
  big:=txt.GetFont('Default',30,fsIgnoreScale);
  tab:=big or fsTabularDigits;
  try
    font:=tab;
    m1:=ReadMask('1',taLeft);
    m8:=ReadMask('8',taLeft);
    font:=big;
    p1:=InkCenterX(ReadMask('1',taLeft));
    mOpt:=nil;
    gfx.BeginPaint(rt);
    try
      gfx.target.Clear(0,-1,-1);
      gfx.target.BlendMode(blAlpha);
      txt.Write(big,TEXT_X,TEXT_Y,$FFFFFFFF,'1',taLeft,toTabularDigits);
      ReadTarget;
    finally
      gfx.EndPaint;
    end;
    SetLength(mOpt,W*H);
    for i:=0 to W*H-1 do mOpt[i]:=(Pixel(i mod W,i div W) shr 24)/255;
  finally
    font:=saved;
  end;
  c1:=InkCenterX(m1); c8:=InkCenterX(m8);
  Check(abs(c1-c8)<=1.5,Format('digits centered in the cell (1: %.1f, 8: %.1f)',[c1,c8]));
  Check(c1-p1>3,Format('a narrow digit moves to the cell center (%.1f -> %.1f)',[p1,c1]));
  Check(abs(InkCenterX(mOpt)-c1)<0.01,'toTabularDigits = fsTabularDigits');
  EndTest;
end;

{$IFDEF FREETYPE}
// The dynamic partition is small enough to wrap repeatedly within a single block.
// Its first label and the prefix of a long line must both survive reuse of their UVs.
procedure TestAtlasPressure;
const
  alphabet='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
var
  saved:TFontHandle;
  expected,suffix:TPlane;
  size,initialWidth,diff:integer;
  function InkDiff(const reference:TPlane):integer;
  var
    x,y:integer;
  begin
    ReadTarget;
    result:=0;
    for y:=0 to H-1 do
      for x:=0 to W-16 do
        if abs(reference[x+y*W]*255-(Pixel(x,y) shr 24))>0.5 then inc(result);
  end;
begin
  StartTest('Text atlas pressure inside BeginBlock');
  saved:=font;
  font:=txt.GetFont('Default',44,fsIgnoreScale+fsBold);
  try
    expected:=ReadMask('Soft top',taLeft);
    suffix:=ReadMask(alphabet+' Soft top',taRight,W-20);
    initialWidth:=TTextDrawer.textCache.width;
    gfx.BeginPaint(rt);
    try
      gfx.target.Clear(0,-1,-1);
      gfx.target.BlendMode(blAlpha);
      txt.BeginBlock(toDontCache);
      try
        txt.Write(font,TEXT_X,TEXT_Y,$FFFFFFFF,'Soft top');
        for size:=50 to 60 do
          txt.Write(txt.GetFont('Default',size,fsIgnoreScale),W-2,TEXT_Y,$FFFFFFFF,alphabet);
      finally
        txt.EndBlock;
      end;
      diff:=InkDiff(expected);
      Check(diff=0,Format('pending text changed in %d pixels',[diff]));
      Check(TTextDrawer.textCache.width=initialWidth,'dynamic glyphs grew the atlas');
      gfx.target.Clear(0,-1,-1);
      txt.Write(font,TEXT_X,TEXT_Y,$FFFFFFFF,'Soft top             '+alphabet,taLeft,toDontCache);
      diff:=InkDiff(expected);
      Check(diff=0,Format('line prefix changed in %d pixels',[diff]));
      // Right alignment puts the end of the string in view after several wraps.
      gfx.target.Clear(0,-1,-1);
      txt.Write(font,W-20,TEXT_Y,$FFFFFFFF,alphabet+' Soft top',taRight,toDontCache);
      diff:=InkDiff(suffix);
      Check(diff=0,Format('line suffix changed in %d pixels',[diff]));
    finally
      gfx.EndPaint;
    end;
  finally
    font:=saved;
  end;
  EndTest;
end;
{$ENDIF}

procedure TestBoldGlyphs;
var
  oldFont:TFontHandle;
  fresh,mask:TPlane;
  size:integer;
begin
  StartTest('Bold glyphs: cache miss, cache hit, reused atlas');
  oldFont:=font;
  try
    font:=txt.GetFont('Default',66,fsIgnoreScale+fsBold);
    mask:=ReadMask('PAUSE',taLeft); // cache miss
    fresh:=ReadMask('PAUSE',taLeft); // cache hit
    Check(MaskDiff(mask,fresh)=0,Format('cache miss vs hit: %d pixels differ',[MaskDiff(mask,fresh)]));
    // many glyphs of many sizes: the atlas evicts bands and reuses their area
    gfx.BeginPaint(rt);
    try
      for size:=10 to 110 do
        txt.Write(txt.GetFont('Default',size,fsIgnoreScale+fsBold),0,H-10,$FFFFFFFF,
          '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz');
    finally
      gfx.EndPaint;
    end;
    mask:=ReadMask('PAUSE',taLeft);
    Check(MaskDiff(mask,fresh)=0,Format('reused atlas, miss: %d pixels differ',[MaskDiff(mask,fresh)]));
    mask:=ReadMask('PAUSE',taLeft);
    Check(MaskDiff(mask,fresh)=0,Format('reused atlas, hit: %d pixels differ',[MaskDiff(mask,fresh)]));
  finally
    font:=oldFont;
  end;
  EndTest;
end;

{ TTestApp }

procedure TTestApp.SetupApplication;
begin
  inherited;
  appSetup.title:='TestTextEffects';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(320,200);
end;

procedure TTestApp.CreateScenes;
begin
  inherited;
  TTestScene.Create('Test',true,window);
  game.SwitchToScene('Test');
end;

{ TTestScene }

function TTestScene.GetArea:TRect;
begin
  result:=Rect(0,0,window.canvasWidth,window.canvasHeight);
end;

procedure TTestScene.Render;
begin
  gfx.target.Clear($FF202020,-1,-1);
  inc(frame);
  if frame<>3 then exit; // let the engine settle first
  try
    // a fixed size, so the result doesn't depend on the DPI of the machine
    font:=txt.GetFont('Default',10,fsIgnoreScale);
    rt:=AllocImage(W,H,pfRenderTargetAlpha,aiTexture+aiRenderTarget+aiClampUV,'TestTextFX');
    try
      TestSemantics;
      TestCache;
      TestLayerSprites;
      {$IFDEF FREETYPE}TestAtlasPressure;{$ENDIF}
      TestBoldGlyphs;
      TestOutputMetrics;
    finally
      FreeAndNil(img);
      FreeImage(rt);
    end;
  except
    on e:Exception do begin
      writeln('EXCEPTION: ',e.Message);
      inc(testsFailed);
    end;
  end;
  Signal('Engine\Cmd\Exit');
end;

var
  app:TTestApp;
begin
  app:=TTestApp.Create;
  app.Prepare;
  app.Run;
  app.Free;
  writeln;
  if testsFailed=0 then
    writeln('All tests passed ('+IntToStr(testsTotal)+')')
  else begin
    writeln('FAILED: '+IntToStr(testsFailed)+' of '+IntToStr(testsTotal));
    ExitCode:=1;
  end;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
