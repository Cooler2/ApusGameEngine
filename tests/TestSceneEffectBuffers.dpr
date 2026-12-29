// Two simultaneous full-screen transitions must keep independent GPU buffers (Spectro B-55:
// a transition started while another one plays). Requires a GL window: the smoke suites only
// compile it, run it locally. The window fade test compares the captured dialog
// with direct rendering on a scaled canvas.
{$APPTYPE CONSOLE}
program TestSceneEffectBuffers;
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  SysUtils,Types,Apus.Core,Apus.Images,Apus.EventMan,
  Apus.Engine.API,Apus.Engine.Types,Apus.Engine.GameApp,Apus.Engine.Scene,
  Apus.Engine.UIScene,Apus.Engine.SceneEffects;

{$I ..\Base\tests\Test.inc}

const
  FIRST_COLOR=$FFCC2244;
  SECOND_COLOR=$FF2266CC;

type
  TProbeEffect=class(TTransitionEffect)
    function Texture:TTexture;
    function Fallback:boolean;
  end;

  TTestScene=class(TGameScene)
    color:cardinal;
    driver,pattern:boolean;
    frame:integer;
    procedure Render; override;
    function GetArea:TRect; override;
  end;

  TTestDialog=class(TUIScene)
    ratio:single;
    procedure Render; override;
    function GetArea:TRect; override;
  end;

  TTestApp=class(TGameApplication)
    procedure SetupApplication; override;
    procedure CreateScenes; override;
  end;

var
  baseScene,firstScene,secondScene:TTestScene;
  dlg:TTestDialog;

function TProbeEffect.Texture:TTexture;
begin
  result:=buffer;
end;

function TProbeEffect.Fallback:boolean;
begin
  result:=dontPlay;
end;

function Pixel(texture:TTexture):cardinal;
var
  image:TBitmapImage;
begin
  image:=TBitmapImage.Create(1,1,ipfARGB);
  try
    gfx.BeginPaint(texture);
    try
      gfx.CopyFromBackbuffer(0,0,image);
      result:=PCardinal(image.ScanLine(0))^;
    finally
      gfx.EndPaint;
    end;
  finally
    image.Free;
  end;
end;

function SameColor(a,b:cardinal):boolean;
var
  i:integer;
begin
  for i:=0 to 3 do
    if abs(integer((a shr (i*8)) and $FF)-integer((b shr (i*8)) and $FF))>1 then exit(false);
  result:=true;
end;

procedure DisposeEffect(scene:TGameScene;var effect:TProbeEffect);
begin
  // Test owns these effects and disposes them outside their own Paint calls.
  scene.effect:=nil;
  FreeAndNil(effect);
end;

procedure TestOverlappingBuffers;
var
  first,second:TProbeEffect;
  survivor:TTexture;
  i:integer;
  recreatedOk,survivorOk:boolean;
begin
  first:=nil;
  second:=nil;
  StartTest('Overlapping full-screen buffers, pixels and lifetime');
  try
    first:=TProbeEffect.Create(firstScene,10000);
    first.Initialize;
    first.timer:=500;
    first.DrawScene;
    Check(not first.Fallback,'first effect fell back instead of playing');
    Check(first.Texture<>nil,'first effect has no render buffer');
    if first.Texture=nil then exit;
    Check(SameColor(Pixel(first.Texture),FIRST_COLOR),'first effect did not capture its scene');

    second:=TProbeEffect.Create(secondScene,10000);
    second.Initialize;
    Check(not second.Fallback,'second effect fell back instead of playing');
    Check(second.Texture<>nil,'second effect has no render buffer');
    if second.Texture=nil then exit;
    second.timer:=500;
    second.DrawScene;
    Check(first.Texture<>second.Texture,'two effects share one buffer object');
    Check((first.Texture.width=window.surface.renderSize.cx) and
      (first.Texture.height=window.surface.renderSize.cy),'first buffer has the wrong owner-window size');
    Check((second.Texture.width=window.surface.renderSize.cx) and
      (second.Texture.height=window.surface.renderSize.cy),'second buffer has the wrong owner-window size');
    Check(SameColor(Pixel(first.Texture),FIRST_COLOR),'second capture overwrote the first buffer');
    Check(SameColor(Pixel(second.Texture),SECOND_COLOR),'second effect did not capture its scene');
    Check((baseScene.inputLocks=1) and (firstScene.inputLocks=2) and
      (secondScene.inputLocks=1),'overlapping input locks do not belong to both effects');

    survivor:=second.Texture;
    DisposeEffect(firstScene,first);
    Check((baseScene.inputLocks=0) and (firstScene.inputLocks=1) and
      (secondScene.inputLocks=1),'freeing the first effect released another effect''s lock');
    Check(SameColor(Pixel(survivor),SECOND_COLOR),'freeing the first effect damaged the second buffer');

    // Repeated allocation also covers allocator reuse of the old effect address.
    recreatedOk:=true;
    survivorOk:=true;
    for i:=1 to 8 do begin
      firstScene.SetStatus(ssFrozen);
      firstScene.zOrder:=10;
      secondScene.zOrder:=20;
      first:=TProbeEffect.Create(firstScene,10000);
      first.Initialize;
      if first.Fallback or (first.Texture=nil) then recreatedOk:=false
      else begin
        first.DrawScene;
        if not SameColor(Pixel(first.Texture),FIRST_COLOR) then recreatedOk:=false;
      end;
      if (second.Texture<>survivor) or not SameColor(Pixel(survivor),SECOND_COLOR) then
        survivorOk:=false;
      DisposeEffect(firstScene,first);
    end;
    Check(recreatedOk,'recreated effects have no working buffer or did not capture their scene');
    Check(survivorOk,'recreating another effect replaced or overwrote the survivor');
    DisposeEffect(secondScene,second);
    Check((baseScene.inputLocks=0) and (firstScene.inputLocks=0) and
      (secondScene.inputLocks=0),'effect destruction left scene input locked');
  finally
    DisposeEffect(firstScene,first);
    DisposeEffect(secondScene,second);
    firstScene.SetStatus(ssFrozen);
    secondScene.SetStatus(ssFrozen);
    EndTest;
  end;
end;

// Odd origin and size: at 1.5x the left/top edges fall between pixels.
function TTestDialog.GetArea:TRect;
begin
  result:=Rect(37,23,178,108);
end;

procedure TTestDialog.Render;
begin
  ratio:=gfx.target.pixelRatio;
  BackgroundRenderBegin;
  draw.FillRect(37,23,177,107,$00000000);
  draw.FillRect(37,23,177,97,$FF222222);
  BackgroundRenderEnd;
  draw.FillRect(44,34,44,90,$FFFFFFFF);
  draw.FillRect(46,45,165,45,$FF00FF00);
  txt.Write(txt.GetFont('Default',7),52,61,$FFFFFFFF,'Window effect');
end;

function CountDifferentPixels(a,b:TBitmapImage):integer;
var
  x,y:integer;
  p,q:PCardinal;
begin
  result:=0;
  for y:=0 to a.height-1 do begin
    p:=a.ScanLine(y);
    q:=b.ScanLine(y);
    for x:=0 to a.width-1 do begin
      if not SameColor(p^,q^) then inc(result);
      inc(p);
      inc(q);
    end;
  end;
end;

procedure TestWindowBuffer;
var
  reference,actual:TBitmapImage;
  fx:TShowWindowEffect;
  expectedRatio:single;
  savedLimit:integer;
  procedure CompareFrame;
  var
    wrong:integer;
  begin
    gfx.target.Clear($FF202020,-1,-1);
    dlg.ratio:=0;
    fx.DrawScene;
    Check(dlg.ratio=expectedRatio,'window capture changed the pixel ratio');
    gfx.CopyFromBackbuffer(0,0,actual);
    wrong:=CountDifferentPixels(reference,actual);
    Check(wrong=0,IntToStr(wrong)+' pixels differ from the settled dialog');
  end;
begin
  StartTest('Window fade matches direct drawing at a fractional offset');
  reference:=TBitmapImage.Create(window.surface.renderSize.cx,window.surface.renderSize.cy,ipfARGB);
  actual:=nil;
  savedLimit:=windowEffectMaxPixels;
  fx:=nil;
  try
    actual:=TBitmapImage.Create(reference.width,reference.height,ipfARGB);
    expectedRatio:=gfx.target.pixelRatio;
    gfx.target.Clear($FF202020,-1,-1);
    dlg.Render;
    gfx.CopyFromBackbuffer(0,0,reference);

    fx:=TShowWindowEffect.Create(dlg,1000,sweShow,1);
    // Change the budget during the fade to exercise reallocation.
    windowEffectMaxPixels:=3000;
    fx.timer:=fx.duration div 2;
    fx.DrawScene;
    Check((dlg.ratio>0) and (dlg.ratio<expectedRatio),'window capture ignored its pixel budget');
    windowEffectMaxPixels:=0;
    fx.timer:=fx.duration;
    CompareFrame;
    dlg.effect:=nil;
    FreeAndNil(fx);
    fx:=TShowWindowEffect.Create(dlg,1000,sweHide,1);
    fx.timer:=0;
    CompareFrame;
  finally
    windowEffectMaxPixels:=savedLimit;
    dlg.effect:=nil;
    fx.Free;
    actual.Free;
    reference.Free;
    EndTest;
  end;
end;

procedure TestBlur;
var
  fx:TBlurEffect;
  image:TBitmapImage;
  x,y,spread,draws:integer;

  function Sample(px,py:integer):cardinal;
  var
    pixel:PCardinal;
  begin
    pixel:=image.ScanLine(py);
    inc(pixel,px);
    result:=pixel^;
  end;

  procedure Capture;
  begin
    fx.Paint;
    gfx.CopyFromBackbuffer(0,0,image);
  end;

begin
  StartTest('Scene blur smooths both axes and leaves flat colors intact');
  image:=TBitmapImage.Create(window.surface.renderSize.cx,window.surface.renderSize.cy,ipfARGB);
  fx:=nil;
  try
    x:=image.width div 2;
    y:=image.height div 2;
    firstScene.color:=$FF000000;
    firstScene.pattern:=true;
    fx:=TBlurEffect.Create(firstScene,1,0,0,$808080);
    Capture;
    Check(SameColor(Sample(0,0),$FFFFFFFF),'blur wrapped the edges or changed white');
    Check(SameColor(Sample(x,y+y div 2),$FF000000),'blur changed black or flipped the scene');
    spread:=Sample(x+2,y div 2) and $FF;
    Check(spread>15,'no horizontal spread');
    Check((Sample(x div 2,y+2) and $FF)>15,'no vertical spread');
    Check(abs(integer(Sample(x-1,y div 2) and $FF)-integer(Sample(x,y div 2) and $FF))<60,
      'sharp image leaked through the blur');
    fx.Remove(1000);
    fx.Apply(0);
    Capture;
    Check(not fx.done and (abs(integer(Sample(x+2,y div 2) and $FF)-spread)<=1),
      'reversing a pending removal failed');
    fx.Remove(0);
    Capture;
    Check(fx.done and SameColor(Sample(x-1,y div 2),$FFFFFFFF) and
      SameColor(Sample(x,y div 2),$FF000000),'immediate removal did not restore the sharp edge');

    firstScene.effect:=nil;
    FreeAndNil(fx);
    fx:=TBlurEffect.Create(firstScene,0.09,0,0,$808080);
    Capture;
    Check((Sample(x+2,y div 2) and $FF)<spread,'lower strength did not narrow the edge');

    // Select the same two-pixel backdrop on every monitor. The pattern
    // itself takes one draw and the filter must take exactly two more.
    firstScene.effect:=nil;
    FreeAndNil(fx);
    fx:=TBlurEffect.Create(firstScene,sqr(48/window.surface.dpi),0,0,$808080);
    draws:=window.stats.drawCalls;
    Capture;
    Check(window.stats.drawCalls-draws=3,'backdrop blur did not use two passes');
    Check(SameColor(Sample(0,0),$FFFFFFFF) and SameColor(Sample(x,y+y div 2),$FF000000),
      'backdrop changed the flat colors or flipped the scene');
    spread:=Sample(x+2,y div 2) and $FF;
    Check((spread>45) and (spread<85),'unexpected two-pixel backdrop radius');
    Check(abs(spread-integer(Sample(x div 2,y+2) and $FF))<10,
      'horizontal and vertical backdrop spread differ');
    Check(abs(integer(Sample(x-1,y div 2) and $FF)-integer(Sample(x,y div 2) and $FF))<40,
      'backdrop left a sharp contour');

    firstScene.effect:=nil;
    FreeAndNil(fx);
    fx:=TBlurEffect.Create(firstScene,0,0,$102030,$402010);
    Capture;
    Check(SameColor(Sample(x-1,y div 2),$FF906050) and
      SameColor(Sample(x,y div 2),$FF102030),'zero strength should only tint, in RGB order');
  finally
    firstScene.effect:=nil;
    fx.Free;
    firstScene.pattern:=false;
    firstScene.color:=FIRST_COLOR;
    image.Free;
    EndTest;
  end;
end;

procedure TTestApp.SetupApplication;
begin
  inherited;
  appSetup.title:='TestSceneEffectBuffers';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(480,300);
  windowSetup.scaleForDPI:=false;
  SetupFixedCanvas(320,200);
end;

procedure TTestApp.CreateScenes;
begin
  inherited;
  baseScene:=TTestScene.Create('BufferTestBase',true,window);
  baseScene.driver:=true;
  baseScene.color:=$FF202020;
  firstScene:=TTestScene.Create('BufferTestFirst',true,window);
  firstScene.color:=FIRST_COLOR;
  firstScene.zOrder:=10;
  secondScene:=TTestScene.Create('BufferTestSecond',true,window);
  secondScene.color:=SECOND_COLOR;
  secondScene.zOrder:=20;
  dlg:=TTestDialog.Create('WindowTestDialog',false,window);
  baseScene.SetStatus(ssActive);
end;

function TTestScene.GetArea:TRect;
begin
  result:=Rect(0,0,window.canvasWidth,window.canvasHeight);
end;

procedure TTestScene.Render;
begin
  gfx.target.Clear(color,-1,-1);
  if pattern then
    draw.FillRect(0,0,window.canvasWidth div 2-1,window.canvasHeight div 2-1,$FFFFFFFF);
  if not driver then exit;
  inc(frame);
  if frame<>3 then exit;
  try
    TestOverlappingBuffers;
    TestWindowBuffer;
    TestBlur;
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
  try app.Prepare;app.Run;finally app.Free;end;
  if testsFailed=0 then writeln('All tests passed ('+IntToStr(testsTotal)+')')
  else begin
    writeln('FAILED: '+IntToStr(testsFailed)+' of '+IntToStr(testsTotal));
    ExitCode:=1;
  end;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
