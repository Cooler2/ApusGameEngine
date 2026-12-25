// Advanced texturing demo - how the engine handles texture assets:
//  * manual mip-map levels, compared under the three filtering modes
//  * texture array (4 layers) sampled by a custom shader
//  * compressed texture loaded from a DDS file (S3TC/DXT5)
//  * direct texture access: whole/partial upload and partial clear
//  * render-to-texture, nested passes and viewport restoration
//
// Screen scaling (HiDPI) shown here: FIXED CANVAS.
// SetupFixedCanvas declares one design space (CANVAS_W x CANVAS_H); the engine fits it
// into the window, with bars when the aspects differ, and the projection scales it.
// The layout never changes, whatever the display.
// Good for: a design made for one resolution (ports, simple 2D games). Not for: output
// that must stay 1:1 with screen pixels - in a window of another size the texture
// panels here are resampled too; and the picture keeps the canvas aspect.
// Other demos show other ways: check which one fits your case before copying.
//
// Copyright (C) 2017 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit AdvTexApp;
interface
 uses Apus.Engine.GameApp, Apus.Engine.API;
 type
  TMainApp=class(TGameApplication)
   constructor Create;
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;

 var
  application:TMainApp;

implementation
 uses SysUtils, Types, Apus.Core, Apus.Conv, Apus.EventMan, Apus.Colors, Apus.Images, Apus.FastGFX, Apus.Log,
   Apus.Engine.Types, Apus.Engine.UIScene, Apus.Engine.UI, Apus.Engine.UIShapes,
   Apus.Engine.Style, Apus.Engine.Keys, Apus.Engine.ImageTools,
   Apus.Engine.ResManGL;

 const
  CANVAS_W = 1280;   // the demo declares a fixed canvas: the layout below is hand-made
  CANVAS_H = 780;
  MIP_SIZE = 128;    // size of the manually built mip-mapped texture
  DIR_SIZE = 64;     // size of the directly accessed textures
  // right-hand panels
  ARR_X = 700;
  DDS_X = 1000;
  PANEL_Y = 60;
  DIRTEX_X = 700;
  DIRFILL_X = 1000;
  DIR_Y = 560;
  OUTER_W=320;
  OUTER_H=200;
  INNER_W=128;
  INNER_H=96;
  OUTER_X=32;
  OUTER_Y=146;
  INNER_X=768;
  INNER_Y=146;
  VIEW_X=20;
  VIEW_Y=16;
  VIEW_W=280;
  VIEW_H=164;
  OUTER_COLOR=$FF243A51;
  VIEW_COLOR=$FF32637A;
  INNER_COLOR=$FF174F60;
  INNER_MARK=$FF89E6D7;
  RESTORE_MARK=$FFF6C762;
  SCREEN_MARK=$FFB19CF4;

 type
  TMainScene=class(TUIScene)
   mipTex:TTexture;
   arrTex:TGLTextureArray;
   arrShader:TShader;
   dirTex,dirFill:TTexture;
   ddsTex,outerRT,innerRT:TTexture;
   tabs:array[1..2] of TUIToggleButton;
   page:integer;
   rtTestDone:boolean;
   checkW,checkH:integer;
   textureLabels,targetLabels:TUIElement;
   ddsTitle,ddsInfo,rtStatus:TUILabel;
   ddsError:String8;
   selfTestDone:boolean;
   constructor Create;
   destructor Destroy; override;
   procedure ReleaseGraphics;
   procedure Load; override;
   procedure InitGfx; override;
   procedure Render; override;
   function onKeyDown(key:TKey;scancode:integer;shift:byte):boolean; override;
  private
   procedure BuildMipTexture;
   procedure BuildTextureArray;
   procedure LoadCompressedTexture;
   procedure BuildDirectTextures;
   procedure DrawMipColumn(x:integer;filter:TTexFilter);
   procedure DrawTextureArray;
   procedure DrawCompressed;
   procedure DrawDirectAccess;
   procedure SelfTest;
   procedure SelectPage(value:integer);
   procedure TabClick;
   procedure DrawRenderTargets;
   procedure CheckRenderTargets;
  end;


 var
  mainScene:TMainScene;

 procedure ReleaseSceneGraphics(event:TEventStr;tag:TTag);
 begin
  if mainScene<>nil then mainScene.ReleaseGraphics;
 end;

{ TMainApp }

constructor TMainApp.Create;
 begin
  inherited;
  SetCurrentDir(BaseDir);
  // when running straight from the repo, assets live in the source tree
  if DirectoryExists('../demo/3-advanced/AdvTex') then
   SetCurrentDir('../demo/3-advanced/AdvTex');
 end;

procedure TMainApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Apus Engine: Advanced Texturing';
  appSetup.storageName:='AdvTex'; // window caption is for the user, this one names the storage folders
  requestBackend.graphicsAPI:=gaOpenGL2;
  {$IFDEF SDL}
  requestBackend.platform:=spSDL;
  {$ENDIF}
  windowSetup.size:=MakeSize(CANVAS_W,CANVAS_H);
  windowSetup.resizable:=true;
  // the panels are laid out by hand, so the demo declares its own canvas space
  // instead of following the client area (which is DPI-dependent)
  SetupFixedCanvas(CANVAS_W,CANVAS_H);
 end;

procedure TMainApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  mainScene:=TMainScene.Create;
  SetEventHandler('Engine\BeforeDoneGraph',ReleaseSceneGraphics);
  game.SwitchToScene('MainScene');
 end;

{ TMainScene }

constructor TMainScene.Create;
 begin
  inherited Create('MainScene');
  page:=1;
 end;

destructor TMainScene.Destroy;
 begin
  ReleaseGraphics;
  if mainScene=self then mainScene:=nil;
  inherited;
 end;

procedure TMainScene.ReleaseGraphics;
 var
  tex:TTexture;
 begin
  FreeImage(mipTex);
  FreeImage(dirTex);
  FreeImage(dirFill);
  FreeImage(ddsTex);
  tex:=arrTex;
  FreeImage(tex);
  arrTex:=nil;
  FreeAndNil(arrShader);
  FreeImage(outerRT);
  FreeImage(innerRT);
 end;

function MakeLabel(parent:TUIElement;const title:String8;x,y,w,h:integer;
  fontSize:integer=10;centered:boolean=false;const color:String8='#DCE7F4'):TUILabel;
 begin
  result:=TUILabel.Create(w,h,parent).Setup(title);
  result.SetPos(x,y);
  result.style.SetAttr('font-size',Conv.ToStr(fontSize));
  result.style.SetAttr('color',color);
  if centered then result.Centered(title);
 end;

procedure TMainScene.Load;
 begin
  tabs[1]:=TUIToggleButton.Create(144,30,UI,'TexturesTab').Setup('Textures',true);
  tabs[1].SetPos(964,10);
  tabs[1].onClickMethod:=TabClick;
  tabs[2]:=TUIToggleButton.Create(150,30,UI,'TargetsTab').Setup('Render targets');
  tabs[2].SetPos(1114,10);
  tabs[2].onClickMethod:=TabClick;

  textureLabels:=TUIElement.Create(CANVAS_W,CANVAS_H,UI,'TextureLabels');
  textureLabels.shape:=shapeEmpty;
  MakeLabel(textureLabels,'Mip levels, filtering, arrays, compressed textures and updates',18,8,900,32,12);
  MakeLabel(textureLabels,'Nearest',20,682,200,30,11,true);
  MakeLabel(textureLabels,'Bilinear',240,682,200,30,11,true);
  MakeLabel(textureLabels,'Trilinear',460,682,200,30,11,true);
  MakeLabel(textureLabels,'Texture array (4 layers)',ARR_X-60,PANEL_Y+388,248,30,10,true);
  ddsTitle:=MakeLabel(textureLabels,'Compressed (DDS)',DDS_X-60,PANEL_Y+388,248,30,10,true);
  ddsInfo:=MakeLabel(textureLabels,'',DDS_X-60,PANEL_Y+419,248,26,10,true,'#A8B4C4');
  MakeLabel(textureLabels,'Partial upload',DIRTEX_X-76,DIR_Y+86,216,30,10,true);
  MakeLabel(textureLabels,'Direct fill + lock',DIRFILL_X-76,DIR_Y+86,216,30,10,true);

  targetLabels:=TUIElement.Create(CANVAS_W,CANVAS_H,UI,'TargetLabels');
  targetLabels.shape:=shapeEmpty;
  MakeLabel(targetLabels,'Nested render targets',32,48,900,44,18);
  MakeLabel(targetLabels,'BeginPaint / EndPaint with a custom outer viewport and an animated inner texture.',32,88,1200,28,11,false,'#A8B4C4');
  MakeLabel(targetLabels,'Outer target (320 x 200, displayed at 2x)',OUTER_X,116,680,28,11);
  MakeLabel(targetLabels,'Inner target (128 x 96, displayed at 2x)',INNER_X,116,490,28,11);
  MakeLabel(targetLabels,'Viewport restored on the outer target',INNER_X,370,490,28,11);
  MakeLabel(targetLabels,'Drawn after the inner EndPaint',INNER_X+36,406,470,30,10,false,'#A8B4C4');
  MakeLabel(targetLabels,'Drawn after the outer EndPaint',INNER_X+36,466,470,30,10,false,'#A8B4C4');
  MakeLabel(targetLabels,'Render to a texture, then sample it in the parent and the final pass.',OUTER_X,574,1200,30,11);
  MakeLabel(targetLabels,'The outline marks the offset viewport; the yellow patch uses the restored viewport.',OUTER_X,612,1200,30,10,false,'#A8B4C4');
  MakeLabel(targetLabels,'F1: texture panels    F2: render targets',OUTER_X,646,1200,28,10,false,'#A8B4C4');
  rtStatus:=TUILabel.Create(710,30,targetLabels,'TargetCheck').Setup('Viewport verification pending');
  rtStatus.SetPos(32,700);
  rtStatus.style.SetAttr('font-size','12');
  targetLabels.flags.visible:=false;
 end;

procedure TMainScene.SelectPage(value:integer);
 begin
  page:=value;
  tabs[1].SetToggled(page=1);
  tabs[2].SetToggled(page=2);
  textureLabels.flags.visible:=page=1;
  targetLabels.flags.visible:=page=2;
  rtTestDone:=false;
 end;

procedure TMainScene.TabClick;
 begin
  if TUIButton.Sender=tabs[1] then SelectPage(1)
   else SelectPage(2);
 end;

function TMainScene.onKeyDown(key:TKey;scancode:integer;shift:byte):boolean;
 begin
  result:=true;
  case key of
   TKey.F1:SelectPage(1);
   TKey.F2:SelectPage(2);
  else
   result:=inherited;
  end;
 end;

procedure TMainScene.InitGfx;
 begin
  inherited;
  BuildMipTexture;
  BuildTextureArray;
  LoadCompressedTexture;
  if ddsTex<>nil then
   ddsInfo.caption:=Format('%s  %dx%d',[PixFmt2Str(ddsTex.PixelFormat),ddsTex.width,ddsTex.height])
  else begin
   ddsTitle.caption:='DDS unavailable';
   ddsInfo.caption:='See log for details';
   Log.Warn('AdvTex: '+ddsError);
  end;
  BuildDirectTextures;
  outerRT:=AllocImage(OUTER_W,OUTER_H,ipfARGB,aiRenderTarget or aiClampUV,'OuterTarget');
  innerRT:=AllocImage(INNER_W,INNER_H,ipfARGB,aiRenderTarget or aiClampUV,'InnerTarget');
  outerRT.SetFilter(TTexFilter.fltNearest);
  innerRT.SetFilter(TTexFilter.fltNearest);
 end;

// Every mip level gets its own pattern, so the level actually used for sampling
// is directly visible (the engine never generates these - they are drawn by hand)
procedure TMainScene.BuildMipTexture;
 var
  x,y:integer;
 begin
  mipTex:=AllocImage(MIP_SIZE,MIP_SIZE,TImagePixelFormat.ipfARGB,0,'mipTex');
  DrawToTexture(mipTex,0);
  for y:=0 to MIP_SIZE-1 do
   for x:=0 to MIP_SIZE-1 do
    PutPixel(x,y,Color.RGB($C0*byte(y and 15<2),$A0*byte(x and 15<2),x*2));
  mipTex.Unlock;

  DrawToTexture(mipTex,1);
  for y:=0 to MIP_SIZE div 2-1 do
   for x:=0 to MIP_SIZE div 2-1 do
    PutPixel(x,y,Color.RGB($C0*byte(y and 7<1),$A0*byte(x and 7<1),0));
  mipTex.Unlock;

  DrawToTexture(mipTex,2);
  for y:=0 to MIP_SIZE div 4-1 do
   for x:=0 to MIP_SIZE div 4-1 do
    PutPixel(x,y,$FFC000C0);
  mipTex.Unlock;
 end;

// 4 layers of the same pattern with a different red level; the custom shader
// picks the layer from the texture coordinates
procedure TMainScene.BuildTextureArray;
 var
  x,y,z:integer;
 begin
  arrTex:=resourceManagerGL.AllocArray(MIP_SIZE,MIP_SIZE,TImagePixelFormat.ipfARGB,4,
    aiAutoMipMap,'arrTex');
  for z:=0 to 3 do begin
   arrTex.LockLayer(z);
   DrawToTexture(arrTex);
   for y:=0 to arrTex.height-1 do
    for x:=0 to arrTex.width-1 do
     PutPixel(x,y,Color.RGB(z*70,(x xor y)*2,(x xor y)));
   arrTex.Unlock;
  end;
  arrShader:=shader.Load('res/arrShader');
 end;

// Block-compressed data goes to the GPU as is - the engine never decompresses it,
// so the texture keeps its DXT pixel format all the way through
procedure TMainScene.LoadCompressedTexture;
 begin
  try
   ddsTex:=LoadImageFromFile('res/logo.dds');
  except
   on e:Exception do begin
    ddsTex:=nil;
    ddsError:=ExceptionMsg(e); // S3TC is an extension: report instead of dying
   end;
  end;
 end;

// dirTex is filled with a whole-surface upload (this is also what creates its GPU
// storage - a partial upload needs an initialized texture), dirFill is left empty:
// its content is produced every frame in DrawDirectAccess
procedure TMainScene.BuildDirectTextures;
 var
  x,y:integer;
  data:array[0..DIR_SIZE-1,0..DIR_SIZE-1] of cardinal;
 begin
  dirTex:=AllocImage(DIR_SIZE,DIR_SIZE);
  for y:=0 to DIR_SIZE-1 do
   for x:=0 to DIR_SIZE-1 do
    data[y,x]:=Color.ARGB($FF,y*16 and $FF,x*16 and $FF,0);
  dirTex.Upload(@data,DIR_SIZE*4,TImagePixelFormat.ipfARGB);
  dirFill:=AllocImage(DIR_SIZE,DIR_SIZE);
 end;

procedure TMainScene.DrawMipColumn(x:integer;filter:TTexFilter);
 var
  scale:single;
 begin
  scale:=0.9+0.6*sin(CoreTime.Ticks/1000);
  mipTex.SetFilter(filter);
  draw.Scaled(x,65,0.25,mipTex);
  draw.Scaled(x,150,1,mipTex);
  draw.Scaled(x,320,1.6,mipTex);
  draw.Scaled(x,550,scale,mipTex);
 end;

procedure TMainScene.DrawTextureArray;
 begin
  shader.UseCustom(arrShader);
  draw.Image(ARR_X,PANEL_Y,arrTex);
  draw.Scaled(ARR_X+64,PANEL_Y+240,0.6,arrTex);
  draw.Scaled(ARR_X+64,PANEL_Y+330,0.3,arrTex);
  shader.Reset;
 end;

procedure TMainScene.DrawCompressed;
 begin
  if ddsTex=nil then exit;
  draw.Image(DDS_X,PANEL_Y,ddsTex);
  draw.Scaled(DDS_X+64,PANEL_Y+300,1.5,ddsTex);
 end;

procedure TMainScene.DrawDirectAccess;
 var
  data:array[0..31,0..15] of cardinal;
 begin
  // partial upload of externally prepared pixels
  Mem.FillD(data,16*32,Color.ARGB(255,255,0,window.frameNum*3 and $FF));
  dirTex.UploadPart(0,16,16,32,16,@data,32*4,TImagePixelFormat.ipfARGB);
  draw.Image(DIRTEX_X,DIR_Y,dirTex);

  // mixing direct GPU-side fills with locked CPU-side drawing - the worst case
  dirFill.Clear($FFC0A000);
  DrawToTexture(dirFill);
  FillRect(40,10,45,60,$FF00A080);
  dirFill.Unlock;
  dirFill.ClearPart(0,16,14,32,8,$FF4040FF);
  DrawToTexture(dirFill);
  FillRect(20,10,25,60,$FF00A000);
  dirFill.Unlock;
  draw.Image(DIRFILL_X,DIR_Y,dirFill);
 end;

// Read back the direct-fill panel: every operation above must be visible in the
// final frame, in the right order
procedure TMainScene.SelfTest;
 var
  failed:integer;
  procedure Check(x,y:integer;col:cardinal);
   var
    p:TPoint;
   begin
    p:=window.CanvasToPixels(Point(DIRFILL_X+x,DIR_Y+y)); // readback works in real pixels
    if Color.Diff(gfx.GetPixelValue(p.x,p.y),col)>0.1 then inc(failed);
   end;
 begin
  selfTestDone:=true;
  failed:=0;
  Check(7,7,$FFC0A000);   // Clear
  Check(33,17,$FF4040FF); // ClearPart
  Check(22,41,$FF00A000); // FillRect after ClearPart
  Check(42,43,$FF00A080); // FillRect before ClearPart
  if failed>0 then
   Log.Warn(Format('AdvTex self-test: %d of 4 checks failed',[failed]))
  else
   Log.Info('AdvTex self-test: OK');
 end;

// The outer pass uses a deliberately offset viewport. BeginPaint saves it
// before the inner pass; EndPaint restores it along with the render target.
procedure TMainScene.DrawRenderTargets;
 var
  x,y:integer;
 begin
  gfx.BeginPaint(outerRT);
  try
   gfx.target.Clear(OUTER_COLOR);
   gfx.target.Viewport(VIEW_X,VIEW_Y,VIEW_W,VIEW_H);
   transform.DefaultView;
   draw.FillRect(0,0,VIEW_W,VIEW_H,VIEW_COLOR);
   // A texture is rendered inside another render target.
   gfx.BeginPaint(innerRT);
   try
    gfx.target.Clear(INNER_COLOR);
    for x:=0 to 7 do
     for y:=0 to 5 do
      if odd(x+y) then draw.FillRect(x*16,y*16,x*16+16,y*16+16,$FF286D7B);
    draw.FillRect(6,6,26,26,INNER_MARK);
    x:=64+round(28*sin(CoreTime.Ticks/700));
    draw.FillRect(x-9,43,x+9,61,$FFEBD995);
   finally
    gfx.EndPaint;
   end;
   // These canvas coordinates are relative to the restored outer viewport.
   draw.Image(20,24,innerRT);
   draw.FillRect(200,24,256,80,RESTORE_MARK);
   gfx.target.Viewport(0,0,OUTER_W,OUTER_H);
   transform.DefaultView;
   draw.Rect(VIEW_X-1,VIEW_Y-1,VIEW_X+VIEW_W+1,VIEW_Y+VIEW_H+1,$FF9BBACB);
  finally
   gfx.EndPaint;
  end;

  // The screen viewport is now restored as well.
  gfx.target.Clear($FF101B2A);
  draw.Scaled(OUTER_X,OUTER_Y,OUTER_X+OUTER_W*2,OUTER_Y+OUTER_H*2,outerRT);
  draw.Scaled(INNER_X,INNER_Y,INNER_X+INNER_W*2,INNER_Y+INNER_H*2,innerRT);
  draw.FillRect(INNER_X,410,INNER_X+22,432,RESTORE_MARK);
  draw.FillRect(INNER_X,470,INNER_X+22,492,SCREEN_MARK);
 end;

// Read pixels from the displayed composite and the screen-space marker.
// The samples are well inside colored regions, independent of the animation.
procedure TMainScene.CheckRenderTargets;
 var
  failed:integer;
  procedure Check(x,y:integer;col:cardinal);
   var p:TPoint;
   begin
    p:=window.CanvasToPixels(Point(x,y));
    if Color.Diff(gfx.GetPixelValue(p.x,p.y),col)>0.1 then inc(failed);
   end;
 begin
  rtTestDone:=true;
  failed:=0;
  Check(OUTER_X+10,OUTER_Y+10,OUTER_COLOR);
  Check(OUTER_X+2*(VIEW_X+10),OUTER_Y+2*(VIEW_Y+10),VIEW_COLOR);
  Check(OUTER_X+2*(VIEW_X+20+12),OUTER_Y+2*(VIEW_Y+24+12),INNER_MARK);
  Check(OUTER_X+2*(VIEW_X+226),OUTER_Y+2*(VIEW_Y+50),RESTORE_MARK);
  Check(INNER_X+12,482,SCREEN_MARK);
  if failed=0 then begin
   rtStatus.caption:='Viewport verification: 5 / 5 passed';
   Log.Info('AdvTex nested targets: 5/5 checks passed');
  end else begin
   rtStatus.caption:='Viewport verification: '+IntToStr(failed)+' failed';
   Log.Warn('AdvTex nested targets: '+IntToStr(failed)+' of 5 checks failed');
  end;
 end;

procedure TMainScene.Render;
 begin
  if page=1 then begin
   gfx.target.Clear($FF303840);
   DrawMipColumn(120,TTexFilter.fltNearest);
   DrawMipColumn(340,TTexFilter.fltBilinear);
   DrawMipColumn(560,TTexFilter.fltTrilinear);
   DrawTextureArray;
   DrawCompressed;
   DrawDirectAccess;
   if not selfTestDone and (window.frameNum>30) then SelfTest;
  end else begin
   DrawRenderTargets;
   if (checkW<>window.clientWidth) or (checkH<>window.clientHeight) then begin
    checkW:=window.clientWidth;
    checkH:=window.clientHeight;
    rtTestDone:=false;
   end;
   if not rtTestDone and (window.frameNum>30) then CheckRenderTargets;
  end;
  inherited;
 end;

end.
