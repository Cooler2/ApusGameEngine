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

unit Simple3DApp;
interface
 uses Apus.Engine.GameApp, Apus.Engine.API;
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
 uses SysUtils,Apus.Core,Apus.Files,Apus.Geom3D,Apus.AnimatedValues,
   Apus.Engine.UI,Apus.Engine.UIScene,
   Apus.Engine.Mesh,Apus.Engine.GpuMesh,Apus.Engine.MeshShapes,Apus.Engine.OBJLoader;

 type
  // This will be our single scene
  TMainScene=class(TUIScene)
   cameraAngle:single;
   cameraZoom:TAnimatedValue;
   texCube,objCube,objGear:TGpuMesh;
   generatedMesh:TGpuMesh;
   texture:TTexture;
   constructor Create;
   destructor Destroy; override;
   procedure InitGfx; override;
   procedure Render; override;
   procedure onMouseMove(x,y:integer); override;
   procedure onMouseWheel(delta:integer); override;
  end;

 var
  sceneMain:TMainScene;
  resourceDir:String8;

{ TSimpleDemoApp }

constructor TMainApp.Create;
 begin
  inherited;
  if not Files.Exists('res/cube.obj') then resourceDir:=BaseDir;
  if not Files.Exists(resourceDir+'res/cube.obj') then
   resourceDir:=BaseDir+'../demo/1-start/Simple3D/';
 end;

procedure TMainApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Simple 3D Demo'; // app window title
  requestBackend.graphicsAPI:=gaOpenGL2; // use OpenGL 2.0+ with shaders
  //requestBackend.platform:=spSDL;
  //windowSetup.fullscreen:=true;
 end;

// Most app initialization is here. Default spinner is running
procedure TMainApp.CreateScenes;
 begin
  inherited;
  // initialize our main scene
  sceneMain:=TMainScene.Create;
  sceneMain.SetStatus(TSceneStatus.ssActive);
 end;

constructor TMainScene.Create;
 begin
  inherited Create;
  cameraZoom.Init(1);
  // Load resources
  {$IFDEF WEBP}
  texture:=LoadImageFromFile(resourceDir+'res/cubetex.webp');
  {$ELSE}
  texture:=LoadImageFromFile(resourceDir+'res/cubetex.png');
  {$ENDIF}
 end;

destructor TMainScene.Destroy;
 begin
  generatedMesh.Free;
  texCube.Free;
  objCube.Free;
  objGear.Free;
  texture.Free;
  inherited;
 end;

procedure TMainScene.InitGfx;
 var
  mesh,part:Apus.Engine.Mesh.TMesh;
 begin
  inherited;
  // R-20 procedural generators build the new SoA mesh; TGpuMesh owns the
  // retained GPU upload and uses the R-19 layout/binding path.
  mesh:=MeshShapes.Box(Vec3(1,2,3));
  part:=MeshShapes.Cylinder(0.5,0.2,3,16,true);
  mesh.Append(part,TMat4.Translation(0,0.5,4.5));
  part.Free;
  generatedMesh:=TGpuMesh.Create(mesh);
  generatedMesh.Upload([muDiscardCPUCopy]);

  texCube:=TGpuMesh.Create(LoadMeshOBJ(resourceDir+'res/cubetex.obj'));
  texCube.Upload([muDiscardCPUCopy]);
  objCube:=TGpuMesh.Create(LoadMeshOBJ(resourceDir+'res/cube.obj'));
  objCube.Upload([muDiscardCPUCopy]);
  objGear:=TGpuMesh.Create(LoadMeshOBJ(resourceDir+'res/gear.obj'));
  objGear.Upload([muDiscardCPUCopy]);
 end;

procedure TMainScene.onMouseMove(x, y: integer);
 begin
  inherited;
  if window.moveKind<>mkMove then exit; // only react to in-world movement (UI consumes the rest)
  // Turn camera around
  if window.mouseButtons and mbLeft>0 then
   cameraAngle:=cameraAngle-0.5*(x-window.oldMousePos.x)/window.surface.dpi;
 end;

procedure TMainScene.onMouseWheel(delta: integer);
 begin
  inherited;
  // Camera zoom
  if (delta<0) and (cameraZoom.FinalValue>0.7) then
   cameraZoom.Animate(cameraZoom.FinalValue/1.3,250,sfEaseInOut);
  if (delta>0) and (cameraZoom.FinalValue<2) then
   cameraZoom.Animate(cameraZoom.FinalValue*1.3,250,sfEaseInOut);
 end;

procedure TMainScene.Render;
 var
  distance,time:single;
 begin
  time:=CoreTime.Ticks/1000;
  gfx.target.Clear(0,1);
  // Set 3D view
  transform.Perspective(1/cameraZoom.Value,1,1000);
  distance:=30;
  transform.SetCamera(
    Vec3(distance*cos(cameraAngle),distance*sin(cameraAngle),distance*0.4),
    Vec3(0,0,3),Vec3(0,0,1000));

  gfx.target.SetDepthMode(TDepthTest.Pass);

  gfx.SetCullMode(TCullMode.DrawAll);
  transform.Transform(Vec3(0,0,0));
  gfx.clip.Nothing;
  // 2D primitives are drawn on XY plane (z=0) so it's OK to draw floor like this :)
  draw.TexturedRect(-20,-20,20,20,game.defaultTexture,-0.125,-0.125,10.125,-0.125,10.125,10.125,$FFFFFFFF);
  // X axis
  draw.Line(0,0,10,0,$FF000090);
  draw.Line(10,0,9,1,$FF000090);
  draw.Line(10,0,9,-1,$FF000090);
  // Y axis
  draw.Line(0,0,0,10,$FF007000);
  draw.Line(0,10,1,9,$FF007000);
  draw.Line(0,10,-1,9,$FF007000);

  gfx.clip.Restore;

  gfx.target.SetDepthMode(TDepthTest.Less); // clip anything below the floor plane
  gfx.SetCullMode(TCullMode.DrawCCW);

  // Setup light and material
  shader.AmbientLight($303030);
  shader.DirectLight(Vec3(1,0.5,1),1.0,$FFFFFF);
  shader.Material($FF408090,0); // material tint applied by the mesh shader

  // Draw objects
  transform.SetObj(5,5,2); // Set object position and scale
  shader.TexMode(0,tblDisable,tblDisable);
  generatedMesh.Draw;

  transform.SetObj(0,0,1.5+1.3*sin(time), 2); // Set object position and scale
  shader.TexMode(0,tblModulate,tblModulate);
  shader.Material($FFFFFFFF,0); // keep the axis labels readable on every face
  texCube.Draw(texture);
  shader.Material($FF408090,0);
  transform.SetObj(0,-5,1.5+1.3*sin(time), 2); // Set object position and scale
  shader.TexMode(0,tblDisable,tblDisable);
  objGear.Draw;
  //objCube.Draw;

  transform.SetObj(-5,5,2); // Set object position and scale
  generatedMesh.Draw;

  // Turn back to 2D view
  transform.DefaultView;
  shader.LightOff;
  shader.DefaultTexMode;
  gfx.target.SetDepthMode(TDepthTest.Disabled); // Disable depth buffer
  gfx.SetCullMode(TCullMode.DrawAll);

  txt.Write(0,Dp(10),Dp(20),$FFD0D0D0,'Mouse - rotate/zoom.');
  {$IFDEF WEBP}
  txt.Write(0,Dp(10),Dp(40),$FFD0D0D0,'Texture: res/cubetex.webp (WebP)');
  {$ELSE}
  txt.Write(0,Dp(10),Dp(40),$FFD0D0D0,'Texture: res/cubetex.png (PNG)');
  {$ENDIF}
  inherited;
 end;

end.
