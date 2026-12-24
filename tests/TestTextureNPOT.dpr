// NPOT textures: mip-mapped loading without POT padding, explicit POT padding (liffPow2),
// mip levels of odd sizes. Requires a GL window: the smoke suites only compile it, run it locally.
{$APPTYPE CONSOLE}
program TestTextureNPOT;
uses
 {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
 SysUtils,Types,Apus.Core,Apus.Types,Apus.Images,Apus.Files,Apus.GfxFormats,Apus.EventMan,
 Apus.Geom3D,Apus.Engine.Sky,Apus.Engine.API,Apus.Engine.Types,Apus.Engine.Resources,Apus.Engine.ImageTools,Apus.Engine.GameApp,
 Apus.Engine.Scene,Apus.Engine.ResManGL;
{$I ..\Base\tests\Test.inc}
type
 TTestApp=class(TGameApplication)
  procedure SetupApplication;override;
  procedure CreateScenes;override;
 end;
 TTestScene=class(TGameScene)
  frame:integer;
  procedure Render;override;
  function GetArea:TRect;override;
 end;

const
 RT_SIZE=16;
 // an icon atlas as in PaintRaw E-18: three 64x64 cells with 8 px gaps, 208x64
 RED=$FFC81E0A;
 GREEN=$FF0AB432;
 BLUE=$FF1E3CC8;
var
 rt:TTexture;
 img:TBitmapImage;
 dir:String8;

procedure WriteAtlas(const name:String8);
var
 atlas:TBitmapImage;
 x,y:integer;
 c:cardinal;
begin
 atlas:=TBitmapImage.Create(208,64,ipfARGB);
 try
  for y:=0 to 63 do
   for x:=0 to 207 do begin
    case x of
     0..63:c:=RED;
     72..135:c:=GREEN;
     144..207:c:=BLUE;
    else
     c:=0; // transparent gap
    end;
    PCardinal(UIntPtr(atlas.ScanLine(y))+UIntPtr(x*4))^:=c;
   end;
  Files.Save(name,SavePNG(atlas));
 finally
  atlas.Free;
 end;
end;

// What the GPU samples: the texture stretched over the render target, the center pixel
function Drawn(tex:TTexture):cardinal;
begin
 gfx.BeginPaint(rt);
 try
  gfx.target.Clear($FF000000,-1,-1);
  draw.Scaled(0,0,RT_SIZE,RT_SIZE,tex);
  gfx.CopyFromBackbuffer(0,0,img);
  result:=PCardinal(UIntPtr(img.ScanLine(RT_SIZE div 2))+UIntPtr((RT_SIZE div 2)*4))^;
 finally
  gfx.EndPaint;
 end;
end;

function DrawnCell(tex:TTexture;cell:integer):cardinal;
var
 part:TTexture;
begin
 part:=tex.ClonePart(Rect(cell*72,0,cell*72+64,64));
 try
  result:=Drawn(part);
 finally
  FreeImage(part);
 end;
end;

procedure TestMipMapped;
var
 tex:TTexture;
begin
 StartTest('Mip-mapped NPOT image is not padded');
 tex:=LoadImageFromFile(dir+'atlas.png',liffMipMaps);
 try
  Check((TGLTexture(tex).realWidth=208) and (TGLTexture(tex).realHeight=64),'storage keeps the image size');
  Check((tex.u2=1) and (tex.v2=1),'the image covers the whole storage');
  Check(tex.HasFlag(tfAutoMipMap) and (tex.mipmaps=7),'mip levels: '+IntToStr(tex.mipmaps));
  // 64 px cells drawn in 16 px: sampled from the mip levels
  Check(DrawnCell(tex,0)=RED,'cell 0');
  Check(DrawnCell(tex,1)=GREEN,'cell 1');
  Check(DrawnCell(tex,2)=BLUE,'cell 2');
 finally
  FreeImage(tex);
 end;
 EndTest;
end;

procedure TestPadded;
var
 tex:TTexture;
begin
 StartTest('Explicit POT padding (liffPow2)');
 tex:=LoadImageFromFile(dir+'atlas.png',liffPow2);
 try
  Check((TGLTexture(tex).realWidth=256) and (tex.width=208),'storage is padded');
  Check(DrawnCell(tex,0)=RED,'cell 0');
  Check(DrawnCell(tex,1)=GREEN,'cell 1');
  Check(DrawnCell(tex,2)=BLUE,'cell 2');
 finally
  FreeImage(tex);
 end;
 EndTest;
end;

// Reading back a padded texture: GL returns the whole storage level, the CPU copy keeps the image
procedure TestPaddedReadBack;
var
 tex:TTexture;
 buf:array of cardinal;
 x,y:integer;
 function At(x,y:integer):cardinal;
  begin
   result:=PCardinal(UIntPtr(tex.data)+UIntPtr(y*tex.pitch+x*4))^;
  end;
begin
 StartTest('Read back of a padded texture');
 tex:=AllocImage(208,64,ipfARGB,aiTexture+aiPow2,'PaddedReadBack');
 try
  gfx.resman.MakeOnline(tex);
  SetLength(buf,208*64);
  for y:=0 to 63 do
   for x:=0 to 207 do
    buf[x+y*208]:=$FF000000 or cardinal(x) or cardinal(y) shl 8;
  tex.UploadPart(0,0,0,208,64,@buf[0],208*4,ipfARGB);
  tex.Lock(0,lmReadOnly);
  try
   Check(tex.pitch=208*4,'pitch of the image');
   Check(At(0,0)=$FF000000,'first pixel');
   Check(At(5,3)=$FF000305,'row 3');
   Check(At(207,63)=$FF003FCF,'last pixel');
  finally
   tex.Unlock;
  end;
 finally
  FreeImage(tex);
 end;
 EndTest;
end;

// A mip level of an odd size: the full lock rect is the size of the level
procedure TestOddLevel;
var
 tex:TTexture;
 x,y:integer;
 ok:boolean;
begin
 StartTest('Mip levels of odd sizes');
 tex:=AllocImage(5,3,ipfARGB,aiTexture+aiAutoMipmap,'OddAuto');
 Check(tex.mipmaps=2,'5x3 has levels 0..2: '+IntToStr(tex.mipmaps));
 FreeImage(tex);
 tex:=AllocImage(101,51,1,ipfARGB,aiTexture,'OddLevel');
 try
  tex.Lock(1);
  try
   Check(tex.pitch=50*4,'level 1 is 50 wide');
   for y:=0 to 24 do
    for x:=0 to 49 do PCardinal(UIntPtr(tex.data)+UIntPtr(y*tex.pitch+x*4))^:=GREEN;
  finally
   tex.Unlock;
  end;
  ok:=true;
  try
   gfx.resman.MakeOnline(tex);
  except
   on e:Exception do begin
    ok:=false;
    writeln(e.Message);
   end;
  end;
  Check(ok,'level 1 uploaded');
 finally
  FreeImage(tex);
 end;
 EndTest;
end;

procedure TestHalf;
var
 tex:TTexture;
 values:array[0..3] of single;
 buf:array[0..255,0..3] of word;
 level:integer;
begin
 StartTest('RGBA16F conversion and authored levels');
 Mem.Clear(buf,sizeof(buf));
 values[0]:=0; values[1]:=0.5; values[2]:=1; values[3]:=1024;
 ConvertLine(values,buf,ipfQuad32f,ipfQuad16f,1);
 Check((buf[0,0]=0) and (buf[0,1]=$3800) and (buf[0,2]=$3C00) and (buf[0,3]=$6400),'RGBA words');
 Check((FloatToHalf(4)=$4400) and (FloatToHalf(-70000)=$FBFF),'HDR and saturation');
 if gfx.config.QueryMaxTextureSize>=8192 then begin
  tex:=AllocImage(8192,1,13,ipfQuad16f,aiTexture,'HalfTail');
  try
   tex.Lock(13,lmWriteOnly);
   try
    for level:=1 to 17 do tex.AddDirtyRect(Rect(0,0,0,0),13);
    Move(buf[0],tex.data^,8);
   finally
    tex.Unlock;
   end;
   gfx.resman.MakeOnline(tex);
   Check(tex.mipmaps=13,'8192 tail with repeated edits');
  finally
   FreeImage(tex);
  end;
 end;
 Check((FloatToHalf(1/16777216)=1) and (FloatToHalf(1+1/2048)=$3C00),'subnormal and ties');
 if glFeatures.rgba16fTarget then begin
  tex:=AllocImage(256,1,ipfQuad16f,aiTexture or aiAutoMipmap,'HalfAuto');
  try
   for level:=1 to 255 do buf[level]:=buf[0];
   tex.Upload(@buf,sizeof(buf),ipfQuad16f);
   tex.Lock(8,lmReadOnly);
   try
    Check((tex.pitch=8) and (PWord(UIntPtr(tex.data)+6)^=$6400),'generated HDR tail');
   finally
    tex.Unlock;
   end;
  finally
   FreeImage(tex);
  end;
  tex:=AllocImage(16,16,ipfQuad16f,aiTexture or aiRenderTarget,'HalfTarget');
  try
   gfx.BeginPaint(tex);
   try
    gfx.target.Clear(clRed,-1,-1);
   finally
    gfx.EndPaint;
   end;
   Check(Drawn(tex)=clRed,'HDR render target');
  finally
   FreeImage(tex);
  end;
 end;
 tex:=AllocImage(256,1,8,ipfQuad16f,aiTexture,'HalfLevels');
 try
  for level:=0 to 8 do begin
   buf[0,0]:=FloatToHalf(4+level);
   tex.Upload(level,@buf[0],sizeof(buf),ipfQuad16f);
  end;
  if glFeatures.rgba16fTarget then
   for level:=0 to 8 do begin
    tex.Lock(level,lmReadOnly);
    try
     Check(tex.pitch=(256 shr level)*8,'half pitch');
     Check((PWord(tex.data)^=FloatToHalf(4+level)) and
       (PWord(UIntPtr(tex.data)+6)^=$6400),'authored mip '+IntToStr(level));
    finally
     tex.Unlock;
    end;
   end;
 finally
  FreeImage(tex);
 end;
 EndTest;
end;

procedure TestPanorama;
var
 sky:TSky;
 tex:TTexture;
 x,y:integer;
 c,clearDay:cardinal;
 eye:TVec3;
 hdr:array[0..1,0..3] of word;
 function Sample(dir:TVec3):cardinal;
  var up:TVec3;
  begin
   gfx.BeginPaint(rt);
   try
    gfx.target.Clear($FF000000,-1,-1);
    up:=Vec3(0,0,1);
    if abs(dir.z)>0.9 then up:=Vec3(1,0,0);
    transform.SetCamera(eye,eye+dir,eye+up);
    transform.Perspective(0.35,0.1,100);
    sky.Draw;
    gfx.CopyFromBackbuffer(0,0,img);
    result:=PCardinal(UIntPtr(img.ScanLine(RT_SIZE div 2))+UIntPtr((RT_SIZE div 2)*4))^;
   finally
    gfx.EndPaint;
   end;
  end;
 procedure Expect(dir:TVec3;expected:cardinal;const labelText:string);
  var actual:cardinal;
  begin
   actual:=Sample(dir);
   Check(actual=expected,labelText+' got '+IntToHex(actual,8));
  end;
begin
 StartTest('Sky panorama axes, yaw, seam, sphere, HDR and fallback');
 sky:=TSky.Create;
 tex:=nil;
 try
  eye:=Vec3(0,0,0);
  clearDay:=Sample(Vec3(1,0,0));
  tex:=AllocImage(128,64,ipfARGB,aiTexture or aiClampV or aiSRGB or aiAutoMipmap,'SkyAxes');
  tex.Lock;
  try
   for y:=0 to 63 do
    for x:=0 to 127 do begin
     if y<16 then c:=clWhite
     else if y>=48 then c:=clBlack
     else if (x<16) or (x>=112) then c:=clBlue
     else if x>=80 then c:=clGreen
     else if x<48 then c:=$FFFFFF00
     else c:=clRed;
     PCardinal(UIntPtr(tex.data)+UIntPtr(y*tex.pitch+x*4))^:=c;
    end;
  finally
   tex.Unlock;
  end;
  sky.panorama:=tex;
  sky.parameters.sunDirection:=Vec3(1,0,0);
  sky.parameters.sunRadius:=0.1;
  sky.parameters.sunColor:=clWhite;
  Expect(Vec3(1,0,0),clWhite,'procedural sun');
  sky.hidePanoramaSun:=true;
  Expect(Vec3(1,0,0),clRed,'+X');
  Expect(Vec3(0,1,0),clGreen,'+Y');
  Expect(Vec3(-1,0,0),clBlue,'seam');
  Expect(Vec3(-1,0.015,0),clBlue,'seam east');
  Expect(Vec3(-1,-0.015,0),clBlue,'seam west');
  Expect(Vec3(0,-1,0),$FFFFFF00,'-Y');
  Expect(Vec3(0,0,1),clWhite,'zenith');
  Expect(Vec3(0,0,-1),clBlack,'nadir');
  sky.panoramaYaw:=pi/2;
  Expect(Vec3(0,1,0),clRed,'yaw');
  sky.panoramaYaw:=2*pi;
  eye:=Vec3(0,9,0);
  Expect(Vec3(1,0,0),clRed,'infinite');
  sky.sphereRadius:=10;
  Expect(Vec3(1,0,0),clGreen,'inside');
  sky.hidePanoramaSun:=false;
  Expect(Vec3(1,0,0),clWhite,'sun ignores sphere');
  sky.hidePanoramaSun:=true;
  eye:=Vec3(0,11,0);
  Expect(Vec3(1,0,0),clRed,'outside');
  sky.panorama:=nil;
  FreeImage(tex);
  eye:=Vec3(0,0,0);
  sky.parameters:=TSkyParameters.ClearDay;
  Expect(Vec3(1,0,0),clearDay,'ClearDay');
  tex:=LoadImageFromFile(dir+'atlas.png',liffSRGB or liffClampV or liffMipMaps);
  Check(tex.HasFlag(tfClampV) and not tex.HasFlag(tfClamped) and tex.HasFlag(tfSRGB),'panorama loader flags');
  FreeImage(tex);
  tex:=AllocImage(2,1,ipfQuad16f,aiTexture or aiClampV,'SkyHDR');
  for x:=0 to 1 do begin
   hdr[x,0]:=FloatToHalf(4); hdr[x,1]:=FloatToHalf(1024);
   hdr[x,2]:=0; hdr[x,3]:=FloatToHalf(1);
  end;
  tex.Upload(@hdr,16,ipfQuad16f);
  sky.panorama:=tex;
  sky.exposureEV:=-3;
  c:=Sample(Vec3(1,0,0));
  Check((abs(integer((c shr 16) and 255)-188)<=1) and (c and $FFFF=$FF00),'linear EV '+IntToHex(c,8));
 finally
  sky.Free;
  FreeImage(tex);
 end;
 EndTest;
end;

procedure TTestApp.SetupApplication;
begin
 inherited;appSetup.title:='TestTextureNPOT';requestBackend.graphicsAPI:=gaOpenGL2;
 windowSetup.size:=MakeSize(320,200);
end;
procedure TTestApp.CreateScenes;
begin
 inherited;TTestScene.Create('Test',true,window);game.SwitchToScene('Test');
end;
function TTestScene.GetArea:TRect;
begin result:=Rect(0,0,window.canvasWidth,window.canvasHeight);end;
procedure TTestScene.Render;
begin
 gfx.target.Clear($FF202020,-1,-1);inc(frame);if frame<>3 then exit;
 dir:=String8(ExtractFilePath(ParamStr(0)))+'../tests/_fpc/texture-npot-fixture/';
 ForceDirectories(string(dir));
 rt:=AllocImage(RT_SIZE,RT_SIZE,pfRenderTargetAlpha,aiTexture+aiRenderTarget+aiClampUV,'TestTextureNPOTRT');
 img:=TBitmapImage.Create(RT_SIZE,RT_SIZE,ipfARGB);
 try
  try
   WriteAtlas(dir+'atlas.png');
   TestMipMapped;
   TestPadded;
   TestPaddedReadBack;
   TestOddLevel;
   TestHalf;
   TestPanorama;
  finally
   FreeImage(rt);img.Free;
  end;
 except on e:Exception do begin writeln('EXCEPTION: ',e.Message);inc(testsFailed);end;end;
 Signal('Engine\Cmd\Exit');
end;

var app:TTestApp;
begin
 app:=TTestApp.Create;
 try app.Prepare;app.Run;finally app.Free;end;
 if testsFailed=0 then writeln('All tests passed ('+IntToStr(testsTotal)+')')
 else begin writeln('FAILED: '+IntToStr(testsFailed)+' of '+IntToStr(testsTotal));ExitCode:=1;end;
 if IsDebuggerPresent then readln;
end.
