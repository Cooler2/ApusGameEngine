// Stock mesh materials, AEM bindings and cutout shadow mapping.
// Copyright (C) 2026 Apus Software. Distributed under the BSD-3 license.
unit ModelMaterialsApp;
interface

procedure RunModelMaterials;

implementation
uses SysUtils, Math, Apus.Core, Apus.Conv, Apus.Colors, Apus.EventMan, Apus.Files, Apus.Geom3D, Apus.Images,
  Apus.Engine.API, Apus.Engine.DebugDraw, Apus.Engine.Game, Apus.Engine.GameApp,
  Apus.Engine.GpuMesh, Apus.Engine.ImageTools, Apus.Engine.Keys, Apus.Engine.Mesh, Apus.Engine.MeshShapes,
  Apus.Engine.Scene, Apus.Engine.Types, Apus.Engine.UIScene;

const
  MODEL_DIR='res/models/';
  SUN:TVec3=(x:0.5;y:-0.65;z:1);
  SAMPLE_NAMES:array[0..7] of String8=('MatteGreen','GlossyGreen','Gold','Emissive',
    'Checker','TintedVertexColors','UnusedVertexColors','Cutout');

type
  TSample=record
    asset:TModelAsset;
    model:TModelInstance;
    materials:TModelStockMaterials;
  end;

  TMaterialScene=class(TUIScene)
  private
    samples:array[0..high(SAMPLE_NAMES)] of TSample;
    floorMesh,sphere,grid:TGpuMesh;
    shadowMap,gridMap,normalMap:TTexture;
    page:integer;
    power,cutoff:single;
    cameraYaw,cameraPitch,cameraDistance:single;
    ambient,sunlight,backView,debugVisible:boolean;
    procedure DrawSample(index:integer;x,y,z:single);
    procedure DrawWorld(mainPass:boolean);
  public
    procedure Load; override;
    procedure InitGfx; override;
    procedure ReleaseGraphics;
    procedure Render; override;
    procedure onMouseMove(x,y:integer); override;
    procedure onMouseWheel(delta:integer); override;
    function onKeyDown(key:TKey;scancode:integer;shift:byte):boolean; override;
  end;

  TMaterialApp=class(TGameApplication)
    procedure SetupApplication; override;
    procedure CreateScenes; override;
  end;

var
  materialScene:TMaterialScene;

procedure ReleaseSceneGraphics(event:TEventStr;tag:TTag);
begin
  materialScene.ReleaseGraphics;
end;

procedure TMaterialApp.SetupApplication;
begin
  inherited;
  appSetup.title:='Model Materials';
  requestBackend.graphicsAPI:=gaOpenGL2;
  {$IFDEF GLES}
  requestBackend.platform:=spSDL;
  {$ENDIF}
end;

procedure TMaterialApp.CreateScenes;
begin
  inherited;
  materialScene:=TMaterialScene.Create('Materials');
  SetEventHandler('Engine\BeforeDoneGraph',ReleaseSceneGraphics);
  // Show the scene once its Load has finished (waits in a separate thread)
  game.SwitchToScene('Materials');
end;

function UploadMesh(mesh:TMesh):TGpuMesh;
begin
  result:=TGpuMesh.Create(mesh);
  try
    result.Upload([muDiscardCPUCopy]);
  except
    result.Free;
    raise;
  end;
end;

function ModelFolder:String8;
begin
  result:=MODEL_DIR;
  if not Files.Exists(result+'Checker.aem') then result:=BaseDir+MODEL_DIR;
  if not Files.Exists(result+'Checker.aem') then result:=BaseDir+'../demo/2-features/ModelMaterials/'+MODEL_DIR;
end;

// Runs outside the render thread, before the scene is shown: read and decode
// everything that needs no graphics.
procedure TMaterialScene.Load;
var
  i:integer;
begin
  for i:=0 to high(samples) do begin
    // The CPU mesh and the material descriptions from AEM
    samples[i].asset:=TModelAsset.LoadAEM(ModelFolder+SAMPLE_NAMES[i]+'.aem');
    // A material table for this asset; Prepare reads and decodes its texture files
    samples[i].materials:=TModelStockMaterials.Create(samples[i].asset);
    samples[i].materials.Prepare;
    // A placement borrows the asset. Several placements can share the same materials.
    samples[i].model:=TModelInstance.Create(samples[i].asset);
  end;
  inherited;
end;

procedure TMaterialScene.InitGfx;
var
  i,x,y:integer;
  gridGeometry:TMesh;
begin
  inherited;
  // Only the GPU work is left here: create the textures from the prepared
  // images and upload them and the geometry before the first frame.
  for i:=0 to high(samples) do begin
    samples[i].materials.Upload;
    samples[i].asset.Upload;
  end;
  // The floor, spheres and right-hand grid also use PBR, with materials set in code.
  floorMesh:=UploadMesh(MeshShapes.Plane(14,10,1,1));
  sphere:=UploadMesh(MeshShapes.UVSphere(48,32,1));
  gridGeometry:=MeshShapes.Plane(2,2,1,1);
  SetLength(gridGeometry.colors,Length(gridGeometry.positions));
  for i:=0 to High(gridGeometry.colors) do
    if gridGeometry.positions[i].y>0 then gridGeometry.colors[i]:=$FFFFFFFF
      else gridGeometry.colors[i]:=$8CFFFFFF;
  grid:=UploadMesh(gridGeometry);
  gridMap:=Apus.Engine.ImageTools.LoadImageFromFile(ModelFolder+'textures/grid.png',
    liffTexture or liffMipMaps or liffSRGB);
  // Generate a linear tangent-space normal map with a repeating tilt along X.
  normalMap:=AllocImage(16,16,ipfARGB,aiTexture or aiAutoMipmap,'DemoNormal');
  normalMap.Lock;
  try
    for y:=0 to 15 do
      for x:=0 to 15 do
        PCardinal(PByte(normalMap.data)+y*normalMap.pitch+x*4)^:=
          $FF8000EE or (cardinal(round(128+55*sin(x*Pi/8))) shl 8);
  finally
    normalMap.Unlock;
  end;
  shadowMap:=AllocImage(1024,1024,ipfDepth32f,aiRenderTarget or aiDepthBuffer or aiClampUV,'ModelShadow');
  page:=1;
  power:=0.7;
  cutoff:=0.5;
  cameraYaw:=ArcTan2(-12,5);
  cameraPitch:=ArcTan2(4.65,13);
  cameraDistance:=Sqrt(Sqr(13)+Sqr(4.65));
  ambient:=true;
  sunlight:=true;
  debugVisible:=true;
end;

procedure TMaterialScene.ReleaseGraphics;
var
  i:integer;
begin
  // The shutdown event runs while the graphics system can still release textures
  // and meshes. Free each placement before the asset it borrows.
  for i:=0 to high(samples) do begin
    FreeAndNil(samples[i].model);
    FreeAndNil(samples[i].materials);
    FreeAndNil(samples[i].asset);
  end;
  FreeAndNil(floorMesh);
  FreeAndNil(sphere);
  FreeAndNil(grid);
  FreeImage(gridMap);
  FreeImage(normalMap);
  FreeImage(shadowMap);
end;

procedure TMaterialScene.DrawSample(index:integer;x,y,z:single);
begin
  samples[index].model.Transform:=TMat4.Translation(x,y,z);
  // Draw invokes BindPart for each mesh section, selecting its prepared material
  // and face culling for the current pass.
  samples[index].model.Draw(samples[index].materials.BindPart);
end;

procedure TMaterialScene.DrawWorld(mainPass:boolean);
var
  paint:TModelMaterial;
begin
  shader.UsePBR;
  gfx.SetCullMode(TCullMode.DrawAll);
  // The floor receives shadows. Only the sample objects are drawn into the depth RT.
  if mainPass then begin
    transform.ResetObj;
    paint:=TModelMaterial.Default;
    paint.baseColor:=Color.ToLinear($FF97A9B8);
    shader.Material(paint);
    floorMesh.Draw;
  end;
  case page of
    1:begin
      DrawSample(0,-3.3,0,0);
      DrawSample(1,-1.1,0,0);
      DrawSample(2,1.1,0,0);
      DrawSample(3,3.3,0,0);
    end;
    2:begin
      // Compare an AEM cutout with a procedural mesh whose cutoff can be adjusted.
      DrawSample(7,-1.6,0,0);
      // BindPart sets culling per section. The procedural grid needs both faces.
      gfx.SetCullMode(TCullMode.DrawAll);
      transform.SetObj(TMat4.RotationX(Pi/2)*TMat4.Translation(1.6,0,1.05));
      paint:=TModelMaterial.Default;
      paint.alphaMode:=TModelAlphaMode.Cutout;
      paint.alphaCutoff:=cutoff;
      paint.baseColor.w:=0.9;
      paint.doubleSided:=true;
      shader.Material(paint,gridMap,normalMap);
      grid.Draw;
    end;
    3:begin
      // Compare active and ignored vertex colors, then draw procedural spheres.
      DrawSample(5,-3.5,1,0);
      DrawSample(6,0,1,0);
      DrawSample(4,3.5,1,0);
      gfx.SetCullMode(TCullMode.DrawCCW);
      paint:=TModelMaterial.Default;
      paint.baseColor:=Color.ToLinear($FFB0C1DE);
      shader.Material(paint,gridMap,normalMap);
      transform.SetObj(TMat4.Translation(-2.3,-1.5,1));
      sphere.Draw;
      if mainPass and debugVisible then begin
        transform.ResetObj;
        draw.SetZ(0.03);
        draw.Line(-3,-3,3,-3,$FF6699DD);
        draw.SetZ(0);
        DebugDraw.SetupRender;
        try
          DebugDraw.Axes(Vec3(0,-2.7,0.05),0.8);
          DebugDraw.Sphere(Vec3(0,-2.7,0.2),0.18,$FFFFA44E);
        finally
          DebugDraw.Flush;
        end;
      end;
      transform.SetObj(TMat4.Translation(0,-1.5,1));
      sphere.Draw; // previous PBR material must survive the painter and debug calls
      // Set the right sphere's material with no textures, clearing both maps.
      shader.Material(paint);
      transform.SetObj(TMat4.Translation(2.3,-1.5,1));
      sphere.Draw;
    end;
  end;
end;

procedure TMaterialScene.Render;
var
  eye,target:TVec3;
  yaw,horizontalDistance:single;
  hintFont:TFontHandle;
  inset,lineStep:single;
  labelText:String8;
begin
  // Draw from the sun into a depth RT. Use the same materials here and in the
  // main pass so cutout geometry casts shadows that match its visible silhouette.
  gfx.BeginPaint(shadowMap);
  try
    gfx.target.Clear(0,1);
    gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
    shader.Shadow(shadowDepthPass);
    transform.SetCamera(SUN*single(14.0),Vec3(0,0,0),Vec3(0,0,1));
    transform.Orthographic(13,1,60);
    DrawWorld(false);
  finally
    gfx.EndPaint;
  end;

  // Return to the main RT and configure shadow sampling and the viewer camera.
  gfx.target.Clear($FF25303C,1);
  gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
  shader.Shadow(shadowMainPass,shadowMap,0.0035);
  shader.LightOff;
  if ambient then shader.AmbientLight(Vec3(0.17,0.19,0.22));
  if sunlight then shader.DirectLight(SUN,power,Vec3(1,0.96,0.89));
  yaw:=cameraYaw;
  if (page=2) and backView then yaw:=yaw+Pi;
  target:=Vec3(0,0,0.85);
  horizontalDistance:=cameraDistance*cos(cameraPitch);
  eye:=target+Vec3(horizontalDistance*cos(yaw),horizontalDistance*sin(yaw),
    cameraDistance*sin(cameraPitch));
  transform.SetCamera(eye,target,Vec3(0,0,1));
  transform.Perspective(0.8,0.5,60);
  DrawWorld(true);

  // Set up the 2D drawing state for the overlay after rendering the 3D scene.
  shader.Shadow(shadowDisabled);
  shader.UseSimple;
  shader.LightOff;
  shader.DefaultTexMode;
  gfx.SetCullMode(TCullMode.DrawAll);
  gfx.target.SetDepthMode(TDepthTest.Disabled);
  transform.DefaultView;
  draw.SetZ(0);
  hintFont:=txt.ScaleFont(game.defaultFont,1.15);
  inset:=Dp(10);
  lineStep:=txt.Height(hintFont)+Dp(8);
  txt.Write(hintFont,inset,inset,$FFEEF3F7,
    '1 Lighting   2 Cutout shadows   3 Material and debug state',taLeft,toAddBaseline);
  case page of
    1:labelText:='A Ambient   S Sun   +/- Sun power: '+Conv.ToStr(power,2);
    2:labelText:='B Reverse view   +/- Right grid cutoff: '+Conv.ToStr(cutoff,2);
    3:labelText:='D Toggle painter and DebugDraw   Right sphere uses no maps';
  end;
  txt.Write(hintFont,inset,inset+lineStep,$FFCAD8E5,labelText,taLeft,toAddBaseline);
  txt.Write(hintFont,inset,inset+2*lineStep,$FFCAD8E5,
    'Left drag: orbit   Mouse wheel: zoom',taLeft,toAddBaseline);
end;

procedure TMaterialScene.onMouseMove(x,y:integer);
begin
  inherited;
  if (window.moveKind<>mkMove) or ((window.mouseButtons and mbLeft)=0) then exit;
  cameraYaw:=cameraYaw-(x-window.oldMousePos.x)*0.01;
  cameraPitch:=Clamp(cameraPitch+(y-window.oldMousePos.y)*0.005,0.08,1.35);
end;

procedure TMaterialScene.onMouseWheel(delta:integer);
begin
  inherited;
  if delta>0 then cameraDistance:=cameraDistance/1.12;
  if delta<0 then cameraDistance:=cameraDistance*1.12;
  cameraDistance:=Clamp(cameraDistance,6.0,32.0);
end;

function TMaterialScene.onKeyDown(key:TKey;scancode:integer;shift:byte):boolean;
var
  step:single;
begin
  // Accept the main keyboard and keypad regardless of the active layout.
  if not (key in [TKey.Equal,TKey.Minus,TKey.NumAdd,TKey.NumSub]) then
    case scancode of
      Scan.Equal,Scan.NumAdd:key:=TKey.Equal;
      Scan.Minus,Scan.NumSub:key:=TKey.Minus;
    end;
  result:=true;
  case key of
    TKey.D1,TKey.D2,TKey.D3:page:=ord(key)-ord(TKey.D0);
    TKey.A:ambient:=not ambient;
    TKey.S:sunlight:=not sunlight;
    TKey.B:backView:=not backView;
    TKey.D:debugVisible:=not debugVisible;
    TKey.Equal,TKey.Minus,TKey.NumAdd,TKey.NumSub:begin
      step:=0.1;
      if key in [TKey.Minus,TKey.NumSub] then step:=-step;
      if page=2 then cutoff:=Clamp(cutoff+step,0.0,1.0)
        else power:=Clamp(power+step,0.0,2.0);
    end;
    TKey.Escape:game.Stop;
  else
    result:=inherited onKeyDown(key,scancode,shift);
  end;
end;

procedure RunModelMaterials;
var
  app:TMaterialApp;
begin
  app:=TMaterialApp.Create;
  try
    app.Prepare;
    app.Run;
  finally
    app.Free;
  end;
end;

end.
