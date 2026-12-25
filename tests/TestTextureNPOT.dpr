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

procedure TestClear;
 const
  formats:array[0..8] of TImagePixelFormat=(ipfMono8,ipfA8,ipf565,ipfMono16,ipfRGB,
    ipfARGB,ipfDuo32f,ipfQuad16f,ipfQuad32f);
 var
  tex:TTexture;
  fmt:TImagePixelFormat;
  features:TGLFeatures;
  r:TRect;
  i,n,pass:integer;
  bad,ok:boolean;
  pixel:PByte;
 begin
  StartTest('Clear uses the actual pixel size and inclusive lock bounds');
  features:=glFeatures;
  glFeatures.clearTexture:=false;
  try
   for fmt in formats do begin
    tex:=AllocImage(5,3,1,fmt,aiTexture,'ClearTest');
    try
     tex.Clear(0);
     tex.ClearPart(0,3,1,2,2,$FFFFFFFF);
     tex.Lock(0,lmReadOnly);
     try
      n:=pixelSize[fmt] div 8;
      pixel:=tex.data;
      ok:=tex.pitch=5*n;
      for i:=0 to 15*n-1 do begin
       if (i div n in [8,9,13,14]) then begin
        if n<=4 then ok:=ok and (pixel^=$FF)
        else if fmt=ipfQuad16f then ok:=ok and (PWord(tex.PixelPtr(4,2))^=$3C00)
        else ok:=ok and (PSingle(tex.PixelPtr(4,2))^=1);
       end else ok:=ok and (pixel^=0);
       inc(pixel);
      end;
      Check(ok,'right and bottom edge, '+PixFmt2Str(fmt));
     finally
      tex.Unlock;
     end;
    finally
     FreeImage(tex);
    end;
   end;
   bad:=false;
   try
    tex:=AllocImage(16384,16384,ipfQuad16f,aiSysMem,'TooLarge');
    FreeImage(tex);
   except on e:Exception do bad:=true;end;
   Check(bad,'reject 2 GiB before allocating');
   for pass:=0 to 1 do begin
    glFeatures.clearTexture:=(pass=1) and features.clearTexture;
    tex:=AllocImage(5,3,1,ipfARGB,aiTexture,'ClearMip');
    try
     tex.Clear(RED);
     gfx.resman.MakeOnline(tex);
     for i:=0 to 6 do begin
      bad:=false;
      try
       case i of
        0:tex.ClearPart(0,-1,0,1,1,BLUE);
        1:tex.ClearPart(1,1,0,2,1,BLUE);
        2:tex.ClearPart(0,1,1,High(integer),1,BLUE);
        3:tex.ClearPart(2,0,0,1,1,BLUE);
        4:begin
         r:=Rect(0,0,5,2);
         tex.Lock(0,lmReadWrite,@r);
         tex.Unlock;
        end;
        5:tex.Upload(@r,4,ipfARGB);
        6:tex.UploadPart(0,4,2,2,1,@r,8,ipfARGB);
       end;
      except on e:Exception do bad:=true;end;
      Check(bad and not tex.IsLocked,'invalid region or pitch '+IntToStr(i));
     end;
     tex.Lock(0,lmCustomUpdate);
     try
      bad:=false;
      try tex.AddDirtyRect(Rect(4,2,5,2));except on e:Exception do bad:=true;end;
      Check(bad,'invalid dirty rectangle');
     finally
      tex.Unlock;
     end;
     r:=Rect(1,0,1,0);
     tex.Lock(1,lmReadOnly,@r);
     try
      bad:=false;
      try tex.GetRawImage.Free;except on e:Exception do bad:=true;end;
      Check(bad,'partial mip is not a full raw image');
     finally
      tex.Unlock;
     end;
     tex.ClearPart(1,1,0,1,1,BLUE);
     tex.Lock(1,lmReadOnly);
     try
      Check((PCardinal(tex.data)^=RED) and (PCardinal(UIntPtr(tex.data)+4)^=BLUE),
       'full clear includes level 1, partial clear preserves neighbor');
     finally
      tex.Unlock;
     end;
    finally
     FreeImage(tex);
    end;
   end;
  finally
   glFeatures:=features;
  end;
  EndTest;
 end;

procedure TestArrays;
 var
  before,counts:TGLResourceCounts;
  tex,copyTex:TTexture;
  i,z:integer;
  bad:boolean;
 begin
  StartTest('Array adapters and GL storage have one owner');
  before:=GLResourceCounts;
  for i:=1 to 5 do begin
   tex:=resourceManagerGL.AllocArray(5,3,ipfARGB,4,aiTexture or aiPow2,'ArrayTest');
   try
    bad:=false;
    try tex.LockLayer(4);except on e:Exception do bad:=true;end;
    Check(bad and not tex.IsLocked,'invalid layer');
    for z:=0 to 3 do begin
     tex.LockLayer(z);
     try
      PCardinal(tex.data)^:=RED;
     finally
      tex.Unlock;
     end;
    end;
    gfx.resman.MakeOnline(tex);
    counts:=GLResourceCounts;
    Check((counts[grLayer]=before[grLayer]+4) and (counts[grTexture]=before[grTexture]+1),'one GL texture');
    if i=1 then begin
     tex.GetLayer(3).Clear(BLUE);
     gfx.resman.MakeOnline(tex);
     tex.Dump(dir+'slice');
     copyTex:=LoadImageFromFile(dir+'slice3.png');
     try
      Check((copyTex.width=5) and (copyTex.height=3) and (Drawn(copyTex)=BLUE),
       'read back a padded array layer after editing its borrowed adapter');
     finally
      FreeImage(copyTex);
     end;
    end;
   finally
    FreeImage(tex);
   end;
   counts:=GLResourceCounts;
   Check((counts[grLayer]=before[grLayer]) and (counts[grTexture]=before[grTexture]),'all layers released');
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
   TestClear;
   TestArrays;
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
