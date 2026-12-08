// Project template for the Apus Game Engine framework

// Screen scaling (HiDPI) shown here: Dp() FOR A FEW OVERLAY NUMBERS.
// The canvas is in screen pixels. The 3D view doesn't depend on DPI, and the few 2D
// overlay positions are converted with Dp() (1/96 inch -> canvas units).
// Good for: a small overlay over a 3D or full-screen view. Not for: a dense 2D layout,
// where wrapping every number gets noisy (see InputDemo, Draw2D).
// Other demos show other ways: check which one fits your case before copying.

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
  baseDir:string;

implementation
 uses SysUtils,Apus.Core,Apus.Geom3D,Apus.AnimatedValues,
   Apus.Engine.UI,Apus.Engine.UIScene,Apus.Publics,
   Apus.Engine.Mesh,Apus.Engine.GpuMesh,Apus.Engine.OBJLoader;

 type
  // This will be our single scene
  TMainScene=class(TUIScene)
   cameraAngleX,cameraAngleY:single;
   cameraZoom:TAnimatedValue;
   objHoney:TGpuMesh;
   time:single;
   shadowMap:TTexture;
   lightDir:TVec3;
   constructor Create;
   destructor Destroy; override;
   procedure InitGfx; override;
   procedure Render; override;
   procedure onMouseMove(x,y:integer); override;
   procedure onMouseWheel(delta:integer); override;

   procedure DrawScene(mainPass:boolean);
  end;

 var
  sceneMain:TMainScene;
  // Light parameters: published for the console and the debug tuner
  lightX:single=1;
  lightY:single=0.5;
  lightZ:single=1;
  lightPower:single=0.7;
  ambientColor:cardinal=$FF505050; // the alpha is ignored by the light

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
  if DirectoryExists('../demo/ShadowMap') then
   baseDir:='../demo/ShadowMap/';
 end;

procedure TMainApp.SetupApplication;
 begin
  inherited;
  //renderSetup.vSync:=false;
  appSetup.title:='Shadow Map Demo'; // app window title
  requestBackend.graphicsAPI:=gaOpenGL2; // use OpenGL 2.0+ with shaders
  //requestBackend.platform:=spSDL;
  //windowSetup.fullscreen:=true;
 end;

// Most app initialization is here. Default spinner is running
procedure TMainApp.CreateScenes;
 begin
  inherited;
  PublishLight;
  // initialize our main scene
  sceneMain:=TMainScene.Create;
  sceneMain.SetStatus(TSceneStatus.ssActive);
 end;

constructor TMainScene.Create;
 begin
  inherited Create;
  cameraZoom.Init(1);
  cameraAngleY:=0.5;
 end;

destructor TMainScene.Destroy;
 begin
  objHoney.Free;
  shadowMap.Free;
  inherited;
 end;

procedure TMainScene.InitGfx;
 var
  mesh:Apus.Engine.Mesh.TMesh;
 begin
  inherited;
  mesh:=LoadMeshOBJ(baseDir+'res/honey.obj');
  objHoney:=TGpuMesh.Create(mesh);
  objHoney.Upload([muDiscardCPUCopy]);
  // No pixel format for the image buffer means that only depth buffer should be allocated
  shadowMap:=gfx.resman.AllocImage(1024,1024,TImagePixelFormat.ipfDepth32f,
   aiRenderTarget+aiDepthBuffer+aiClampUV,'ShadowMap');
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
  // Benchmark
{  for i:=1 to 100 do begin
   transform.SetObj((i mod 10)*5-25+i div 10,(i div 10)*5-25-i mod 10,10, 2, 0,time/2,time); // Set object position, scale and rotation
   objHoney.Draw;
  end;}
  //if mainPass then glFlush; // This is just a breakpoint for gDebugger. It does nothing meaningful.

 end;


procedure TMainScene.Render;
 var
  distance:single;
 begin
  // setup
  time:=CoreTime.Ticks/1000;
  // the light can be changed at runtime from the console: LightDirX=0.5, LightPower=1
  lightDir:=Vec3(lightX,lightY,lightZ);

  gfx.SetCullMode(TCullMode.DrawCCW); // front faces into the shadowmap, as in the main pass (TCullMode.DrawAll works too)
  // 1-st pass: build shadowmap
  gfx.BeginPaint(shadowMap);
  gfx.target.Clear(0,1);
  shader.Shadow(shadowDepthPass);
  // Set ortho view from the light source
  transform.SetCamera(lightDir*single(20.0), Vec3(0,0,0), Vec3(0,0,1000));
  // Scale 25 should be enough to cover all scene even at minimal zoom level.
  // If scene is too large, this method won't work: you need either
  // cascaded shadow maps or (better) compressed (non-linear) shadow maps
  // It's reasonable to change scale with zoom to keep the shade fidelity, but I'm using fixed scale.
  transform.Orthographic(25, 1,100); // Z range: 0..100

  DrawScene(false);
  gfx.EndPaint;

  shader.Shadow(shadowMainPass,shadowMap);
  // 2-nd pass: render scene with shadows
  gfx.target.Clear($20,1);
  gfx.SetCullMode(TCullMode.DrawCCW); // cull back faces

  // Set 3D view
  distance:=30/cameraZoom.value;
  transform.Perspective(1/cameraZoom.Value,1,1000);
  transform.SetCamera(
    Vec3(distance*cos(cameraAngleX)*cos(cameraAngleY),
           distance*sin(cameraAngleX)*cos(cameraAngleY),
           distance*sin(cameraAngleY)),
    Vec3(0,0,3),Vec3(0,0,1000));

{ // Uncomment to view from the light position
  transform.SetCamera(lightDir*single(20.0), Vec3(0,0,0), Vec3(0,0,1000));
  transform.Orthographic(25, 1,100); // Z range: 0..100}

  //transform.Transform(Vec3(0,0,0));

  DrawScene(true);

  shader.Shadow(shadowDisabled);

  // Turn back to 2D view and everything
  shader.LightOff;
  shader.DefaultTexMode;
  transform.DefaultView;
  gfx.target.SetDepthMode(TDepthTest.Disabled); // Disable depth buffer
  gfx.SetCullMode(TCullMode.DrawAll);

  //glFlush;
  txt.Write(0,Dp(10),Dp(20),$FFD0D0D0,'[Win]+[~] - console (LightDirX/Y/Z, LightPower, AmbientColor). Mouse - rotate/zoom.');
  inherited;
 end;

end.
