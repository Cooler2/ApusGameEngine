// Single-map and cascaded directional shadow mapping.

// Copyright (C) 2021 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit ShadowMapApp;
interface
 uses Apus.Engine.GameApp,Apus.Engine.API;
 type
  // Let's override to have a custom app class
  TMainApp=class(TGameApplication)
   constructor Create;
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;

 var
  application:TMainApp;

implementation
 uses SysUtils,Apus.Core,Apus.Geom3D,Apus.AnimatedValues,
   Apus.Engine.Types,Apus.Engine.UI,Apus.Engine.UIScene,Apus.Engine.Style,Apus.Engine.Keys,Apus.Publics,
   Apus.Conv,Apus.EventMan,Apus.Colors,Apus.Engine.Model,Apus.Engine.MeshShapes,
   Apus.Engine.Mesh,Apus.Engine.GpuMesh,Apus.Engine.OBJLoader;

 type
  // This will be our single scene
  TMainScene=class(TUIScene)
   cameraAngleX,cameraAngleY:single;
   cameraZoom:TAnimatedValue;
   objHoney,floorGpu,postGpu:TGpuMesh;
   cascade:array[0..2] of TShadowCascade;
   page,mapCount:integer;
   tabs:array[1..2] of TUIToggleButton;
   countButtons:array[1..3] of TUIToggleButton;
   controls:TUIElement;
   enabledBox,blendBox:TUICheckBox;
   pcfSlider:TUISlider;
   stateLabel,pcfValue:TUILabel;
   cascadeControls:TUIElement;
   time:single;
   shadowMap:TTexture;
   lightDir:TVec3;
   constructor Create;
   destructor Destroy; override;
   procedure ReleaseGraphics;
   procedure Load; override;
   procedure InitGfx; override;
   procedure Render; override;
   procedure onMouseMove(x,y:integer); override;
   procedure onMouseWheel(delta:integer); override;

   function onKeyDown(key:TKey;scancode:integer;shift:byte):boolean; override;
   procedure DrawScene(mainPass:boolean);
   procedure DrawCascadedWorld(mainPass:boolean);
   procedure RenderSingle;
   procedure RenderCascades;
   procedure SelectPage(value:integer);
   procedure TabClick;
   procedure CountClick;
  end;

 const
  CASCADE_SIZE=512;
  halfWidth:array[0..2] of single=(6.5,14.5,35);
  ringRadius:array[0..2] of single=(4.5,10.2,20.0);
  ringColor:array[0..2] of cardinal=($FF72C6D9,$FFF3B56A,$FF8BA9DA);

 var
  sceneMain:TMainScene;
  // Light parameters: published for the console and the debug tuner
  lightX:single=1;
  lightY:single=0.5;
  lightZ:single=1;
  lightPower:single=0.7;
  ambientColor:cardinal=$FF505050; // the alpha is ignored by the light

 procedure ReleaseSceneGraphics(event:TEventStr;tag:TTag);
 begin
  if sceneMain<>nil then sceneMain.ReleaseGraphics;
 end;

 procedure PublishLight;
  begin
   PublishVar(@lightX,'LightDirX',TVarTypeSingle).Group('Light').Caption('Direction X').Range(-2,2,0.05);
   PublishVar(@lightY,'LightDirY',TVarTypeSingle).Group('Light').Caption('Direction Y').Range(-2,2,0.05);
   PublishVar(@lightZ,'LightDirZ',TVarTypeSingle).Group('Light').Caption('Direction Z').Range(0.1,2,0.05)
     .Hint('Height of the light: lower values give longer shadows');
   PublishVar(@lightPower,'LightPower',TVarTypeSingle).Group('Light').Caption('Direct light').Range(0,2,0.05);
   PublishVar(@ambientColor,'AmbientColor',TVarTypeARGB).Group('Light').Caption('Ambient light');
  end;

{ TSimpleDemoApp }

constructor TMainApp.Create;
 begin
  inherited;
  SetCurrentDir(BaseDir);
  if DirectoryExists('../demo/3-advanced/ShadowMap') then
   SetCurrentDir('../demo/3-advanced/ShadowMap');
 end;

procedure TMainApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Shadow Map Demo'; // app window title
  requestBackend.graphicsAPI:=gaOpenGL2; // use OpenGL 2.0+ with shaders
  {$IFDEF SDL}
  requestBackend.platform:=spSDL;
  {$ENDIF}
  windowSetup.size:=MakeSize(1200,780);
  windowSetup.resizable:=true;
  SetupFixedCanvas(1200,780);
 end;

// Most app initialization is here. Default spinner is running
procedure TMainApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  PublishLight;
  // initialize our main scene
  sceneMain:=TMainScene.Create;
  SetEventHandler('Engine\BeforeDoneGraph',ReleaseSceneGraphics);
  game.SwitchToScene('TMainScene');
 end;

constructor TMainScene.Create;
 begin
  inherited Create;
  cameraZoom.Init(1);
  cameraAngleY:=0.55;
  page:=1;
  mapCount:=3;
 end;

destructor TMainScene.Destroy;
 begin
  ReleaseGraphics;
  if sceneMain=self then sceneMain:=nil;
  inherited;
 end;

procedure TMainScene.ReleaseGraphics;
 var
  i:integer;
 begin
  FreeAndNil(objHoney);
  FreeAndNil(floorGpu);
  FreeAndNil(postGpu);
  FreeImage(shadowMap);
  for i:=0 to high(cascade) do FreeImage(cascade[i].texture);
 end;

procedure TMainScene.Load;
 var
  i:integer;
 begin
  controls:=TUIElement.Create(1168,104,UI,'Controls');
  controls.SetPos(16,16);
  controls.style.Assign('fill:#E51A293B; border-color:#52657A; border-width:1; radius:8;');
  tabs[1]:=TUIToggleButton.Create(160,34,controls,'SingleTab').Setup('Single map',true);
  tabs[2]:=TUIToggleButton.Create(160,34,controls,'CascadeTab').Setup('Cascades');
  for i:=1 to 2 do begin
   tabs[i].SetPos(12+(i-1)*168,12);
   tabs[i].onClickMethod:=TabClick;
  end;
  enabledBox:=TUICheckBox.Create(178,34,controls,'Shadows').Setup('Shadows enabled',true);
  enabledBox.SetPos(356,12);
  stateLabel:=TUILabel.Create(520,25,controls,'ShadowState').Setup('');
  stateLabel.SetPos(12,58);
  cascadeControls:=TUIElement.Create(620,90,controls,'CascadeControls');
  cascadeControls.SetPos(536,8);
  TUILabel.Create(90,30,cascadeControls).Setup('Maps').SetPos(0,6);
  for i:=1 to 3 do begin
   countButtons[i]:=TUIToggleButton.Create(62,34,cascadeControls,'Maps'+Conv.ToStr(i)).
    Setup(Conv.ToStr(i),i=mapCount);
   countButtons[i].SetPos(90+(i-1)*68,4);
   countButtons[i].onClickMethod:=CountClick;
  end;
  blendBox:=TUICheckBox.Create(300,30,cascadeControls,'Blend').Setup('Blend map edges',true);
  blendBox.SetPos(310,6);
  TUILabel.Create(112,25,cascadeControls).Setup('PCF radius').SetPos(0,47);
  pcfSlider:=TUISlider.Create(280,24,cascadeControls,'PCF').Setup(0,3,0.25);
  pcfSlider.SetPos(112,47);
  pcfSlider.value:=1.5;
  pcfValue:=TUILabel.Create(180,25,cascadeControls,'PCFValue').Setup('');
  pcfValue.SetPos(402,47);
  TUILabel.Create(1160,28,UI,'Hint').Setup('F1/F2: shadow mode   LMB: orbit   Wheel: zoom   Win+~: light parameters').SetPos(16,744);
  cascadeControls.flags.visible:=false;
 end;

procedure TMainScene.SelectPage(value:integer);
 begin
  if page=value then exit;
  page:=value;
  tabs[1].SetToggled(page=1);
  tabs[2].SetToggled(page=2);
  cascadeControls.flags.visible:=page=2;
  cameraZoom.Init(1);
  if page=1 then begin
   cameraAngleX:=0;
   cameraAngleY:=0.55;
  end else begin
   cameraAngleX:=-Pi/2-0.3;
   cameraAngleY:=0.82;
  end;
 end;

procedure TMainScene.TabClick;
 begin
  if TUIButton.Sender=tabs[1] then SelectPage(1)
   else SelectPage(2);
  tabs[1].SetToggled(page=1);
  tabs[2].SetToggled(page=2);
 end;

procedure TMainScene.CountClick;
 var
  i:integer;
 begin
  for i:=1 to 3 do
   if TUIButton.Sender=countButtons[i] then mapCount:=i;
  for i:=1 to 3 do countButtons[i].SetToggled(mapCount=i);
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

// A subtle tiled receiver makes world distances and shadow resolution easier to read.
function BuildFloor:TMesh;
 const
  tileSize=5;
 var
  x,y,b:integer;
  x0,y0:single;
  col:cardinal;
 begin
  result:=TMesh.Create('Tiled receiver');
  for y:=-8 to 7 do
   for x:=-8 to 7 do begin
    x0:=x*tileSize;
    y0:=y*tileSize;
    if odd(x+y) then col:=$FFE8E8E8 else col:=$FFFFFFFF;
    b:=result.AddVertex(Vec3(x0,y0,0),Vec3(0,0,1),col);
    result.AddVertex(Vec3(x0+tileSize,y0,0),Vec3(0,0,1),col);
    result.AddVertex(Vec3(x0+tileSize,y0+tileSize,0),Vec3(0,0,1),col);
    result.AddVertex(Vec3(x0,y0+tileSize,0),Vec3(0,0,1),col);
    result.AddTriangle(b,b+1,b+2);
    result.AddTriangle(b,b+2,b+3);
   end;
  result.Finish;
 end;

procedure TMainScene.InitGfx;
 var
  mesh,bar:Apus.Engine.Mesh.TMesh;
  i:integer;
 begin
  inherited;
  mesh:=LoadMeshOBJ('res/honey.obj');
  objHoney:=TGpuMesh.Create(mesh);
  objHoney.Upload([muDiscardCPUCopy]);
  // No pixel format for the image buffer means that only depth buffer should be allocated
  shadowMap:=gfx.resman.AllocImage(1024,1024,TImagePixelFormat.ipfDepth32f,
   aiRenderTarget+aiDepthBuffer+aiClampUV,'ShadowMap');
  mesh:=BuildFloor;
  floorGpu:=TGpuMesh.Create(mesh);
  floorGpu.Upload([muDiscardCPUCopy]);
  mesh:=MeshShapes.Box(Vec3(0.28,0.28,2.8));
  bar:=MeshShapes.Box(Vec3(1.6,0.18,0.18));
  mesh.Append(bar,TMat4.Translation(0,0,1.3));
  bar.Free;
  postGpu:=TGpuMesh.Create(mesh);
  postGpu.Upload([muDiscardCPUCopy]);
  for i:=0 to high(cascade) do begin
   cascade[i].texture:=AllocImage(CASCADE_SIZE,CASCADE_SIZE,TImagePixelFormat.ipfDepth32f,
    aiRenderTarget or aiDepthBuffer or aiClampUV,'Cascade'+Conv.ToStr(i));
   cascade[i].depthBias:=0.0007+i*0.0004;
  end;
 end;

procedure TMainScene.onMouseMove(x, y: integer);
 begin
  inherited;
  // Only react to real in-world movement (UI consumes the rest)
  if window.moveKind<>mkMove then exit;
  // Turn camera around
  if window.mouseButtons and mbLeft>0 then begin
   cameraAngleX:=cameraAngleX-(x-window.oldMousePos.x)*0.01;
   cameraAngleY:=Clamp(cameraAngleY+(y-window.oldMousePos.y)*0.005,0.1,1.2);
  end;
 end;

procedure TMainScene.onMouseWheel(delta: integer);
 begin
  inherited;
  // Camera zoom
  if (delta<0) and (cameraZoom.FinalValue>0.7) then
   cameraZoom.Animate(cameraZoom.FinalValue/1.2,250,sfEaseInOut);
  if (delta>0) and (cameraZoom.FinalValue<1.5) then
   cameraZoom.Animate(cameraZoom.FinalValue*1.2,250,sfEaseInOut);
 end;

procedure TMainScene.DrawScene(mainPass: boolean);
 begin
  gfx.target.SetDepthMode(TDepthTest.Pass);
  // 2D primitives are drawn on XY plane (z=0) so it's OK to draw floor like this :)
  draw.FillRect(-20,-20,20,20,$FF80A0B0);
  if mainPass then begin
   // X axis
   draw.Line(0,0,10,0,$FF000090);
   draw.Line(10,0,9,1,$FF000090);
   draw.Line(10,0,9,-1,$FF000090);
   // Y axis
   draw.Line(0,0,0,10,$FF007000);
   draw.Line(0,10,1,9,$FF007000);
   draw.Line(0,10,-1,9,$FF007000);
  end;

  gfx.target.SetDepthMode(TDepthTest.Less); // clip anything below the floor plane

  if mainPass then begin
   // Setup light and material
   shader.AmbientLight(ambientColor);
   shader.DirectLight(lightDir,lightPower,$FFFFFF);
   shader.Material($FF408090,0);
  end;

  // Draw objects
  transform.SetObj(0,0,3, 2, 0,time/2,time); // Set object position, scale and rotation
  shader.TexMode(0,tblDisable,tblDisable);
  objHoney.Draw;
 end;


// The original Simple shader path: one light camera and a two-pass render.
procedure TMainScene.RenderSingle;
 var
  distance:single;
 begin
  shader.UseSimple;
  if enabledBox.checked then begin
   gfx.BeginPaint(shadowMap);
   try
    gfx.SetCullMode(TCullMode.DrawCCW);
    gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
    gfx.target.Clear(0,1);
    shader.Shadow(shadowDepthPass);
    transform.SetCamera(lightDir*single(25.0),Vec3(0,0,0),Vec3(0,1,0));
    transform.Orthographic(25,1,100);
    DrawScene(false);
   finally
    gfx.EndPaint;
   end;
   shader.Shadow(shadowMainPass,shadowMap);
  end else shader.Shadow(shadowDisabled);

  gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
  gfx.target.Clear($FF16212D,1);
  gfx.SetCullMode(TCullMode.DrawCCW);
  distance:=30/cameraZoom.value;
  transform.Perspective(1,1,1000);
  transform.SetCamera(
    Vec3(distance*cos(cameraAngleX)*cos(cameraAngleY),
         distance*sin(cameraAngleX)*cos(cameraAngleY),
         distance*sin(cameraAngleY)+3),
    Vec3(0,0,3),Vec3(0,0,1000));
  DrawScene(true);
  stateLabel.caption:='Simple shader / 1024 x 1024 depth map';
 end;

// Three rings of thin casters make the difference in texel size visible.
procedure TMainScene.DrawCascadedWorld(mainPass:boolean);
 var
  ring,i:integer;
  angle,r:single;
  paint:TModelMaterial;
 begin
  shader.UsePBR;
  gfx.SetCullMode(TCullMode.DrawCCW);
  paint:=TModelMaterial.Default;
  if mainPass then begin
   paint.baseColor:=Color.ToLinear($FFB4BDC4);
   shader.Material(paint);
   transform.ResetObj;
   floorGpu.Draw;
  end;
  for ring:=0 to 2 do begin
   paint.baseColor:=Color.ToLinear(ringColor[ring]);
   shader.Material(paint);
   r:=ringRadius[ring];
   for i:=0 to 7 do begin
    angle:=i*Pi/4+ring*0.12;
    transform.SetObj(r*cos(angle),r*sin(angle),1.4,1,angle,0,0);
    postGpu.Draw;
   end;
  end;
  paint.baseColor:=Color.ToLinear($FF629DB6);
  paint.roughness:=0.4;
  shader.Material(paint);
  transform.SetObj(0,0,3,2,0,time/3,time/4);
  objHoney.Draw;
 end;

procedure TMainScene.RenderCascades;
 var
  i:integer;
  selected:array of TShadowCascade;
  distance,blend:single;
  target,eye:TVec3;
 begin
  if enabledBox.checked then begin
   SetLength(selected,0);
   // All light cameras have the same orientation and center. One map selects
   // the outer coverage; two select inner + outer; three include the middle.
   for i:=0 to high(cascade) do begin
    if (mapCount=1) and (i<>2) then continue;
    if (mapCount=2) and (i=1) then continue;
    gfx.BeginPaint(cascade[i].texture);
    try
     gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
     gfx.target.Clear(0,1);
     shader.Shadow(shadowDepthPass);
     transform.SetCamera(lightDir*single(75.0),Vec3(0,0,0),Vec3(0,1,0));
     transform.Orthographic(CASCADE_SIZE/(2*halfWidth[i]),1,150);
     cascade[i].lightViewProjection:=transform.ViewMatrix*transform.ProjMatrix;
     cascade[i].filterRadius:=pcfSlider.value;
     DrawCascadedWorld(false);
    finally
     gfx.EndPaint;
    end;
    SetLength(selected,length(selected)+1);
    selected[high(selected)]:=cascade[i];
   end;
   if blendBox.checked then blend:=0.2 else blend:=0;
   shader.UseShadowCascades(selected,blend,0.1);
  end else shader.Shadow(shadowDisabled);

  gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
  gfx.target.Clear($FF16212D,1);
  shader.LightOff;
  shader.AmbientLight(ambientColor);
  shader.DirectLight(lightDir,lightPower,Vec3(1,0.96,0.88));
  distance:=44/cameraZoom.value;
  target:=Vec3(0,0,1.0);
  eye:=target+Vec3(distance*cos(cameraAngleX)*cos(cameraAngleY),
                   distance*sin(cameraAngleX)*cos(cameraAngleY),
                   distance*sin(cameraAngleY));
  transform.SetCamera(eye,target,Vec3(0,0,1000));
  transform.Perspective(0.95,TFovAxis.vertical,0.5,120);
  DrawCascadedWorld(true);
  case mapCount of
   1:stateLabel.caption:='PBR / 1 x 512 depth map / width 70';
   2:stateLabel.caption:='PBR / 2 x 512 depth maps / widths 13, 70';
   3:stateLabel.caption:='PBR / 3 x 512 depth maps / widths 13, 29, 70';
  end;
  pcfValue.caption:=Conv.ToStr(pcfSlider.value,2)+' texels';
 end;

procedure TMainScene.Render;
 begin
  time:=Frac(CoreTime.Ticks/120000.0)*24*Pi;
  lightDir:=Vec3(lightX,lightY,lightZ);
  if not lightDir.TryNormalize then lightDir:=Vec3(0.408248,0.408248,0.816497);
  if page=1 then RenderSingle else RenderCascades;

  shader.Shadow(shadowDisabled);
  shader.UseSimple;
  shader.LightOff;
  shader.DefaultTexMode;
  transform.DefaultView;
  gfx.target.SetDepthMode(TDepthTest.Disabled);
  gfx.SetCullMode(TCullMode.DrawAll);
  inherited;
 end;

end.
