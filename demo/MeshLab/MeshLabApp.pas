// MeshLab — procedural shapes, custom mesh layouts, sections and debug geometry.
//
// All shapes are laid out on a grid on the XY plane (Z-up):
// the R-20 generator gallery (Box/Cylinder/Cone/Tube/Plane/Octasphere/UVSphere
// + an Append-built Arrow) plus the original R-19 regression set (lit cube,
// textured quad, multi-section row), all drawn through TGpuMesh via the
// table-driven binding path (ApplyMeshLayout + renderDevice.DrawMesh). A big
// rippled grid (90k verts, uint32 IBO) underlays everything as a floor.
//
// Navigation: LMB drag rotates, wheel zooms. Tab/Escape toggles between an
// overview of the whole grid and a focused view of one cell; arrow keys move
// the selection between cells while focused.
//
// Screen scaling (HiDPI) shown here: LAYOUT FROM FONT METRICS.
// The canvas is in screen pixels. The info panel takes every size from the fonts it
// shows (txt.Height/Width); the fonts already follow the DPI, so the code has no scale
// factor at all.
// Good for: panels and lists built around text. Not for: layouts tied to images or
// fixed geometry.
// Other demos show other ways: check which one fits your case before copying.
//
// Copyright (C) 2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
unit MeshLabApp;
interface
uses Apus.Engine.GameApp, Apus.Engine.API;

type
  TMainApp=class(TGameApplication)
    procedure SetupApplication; override;
    procedure CreateScenes; override;
  end;

var
  application:TMainApp;

implementation
uses
  Apus.Core, Apus.Conv, Apus.Geom2D, Apus.Geom3D,
  Apus.EventMan, Apus.Engine.Keys,
  Apus.Engine.Resources, // TTexFilter
  Apus.Engine.Types,
  Apus.Engine.UI, Apus.Engine.UIScene,
  Apus.Engine.Mesh, Apus.Engine.GpuMesh, Apus.Engine.MeshShapes,
  Apus.Engine.DebugDraw;

const
  GRID_COLS=4;
  GRID_ROWS=3;
  CELL=6.4;

type
  TItemKind=(gikLit,gikLitTextured,gikUnlitTextured,gikMultiSection);

  TGalleryItem=record
    name:String8;
    mesh:TMesh;
    gpu:TGpuMesh;
    col,row:integer;
    kind:TItemKind;
  end;

  TMainScene=class(TUIScene)
    items:array of TGalleryItem;
    floorMesh:TMesh;
    floorGpu:TGpuMesh;
    spin:single;
    cameraYaw,cameraPitch:single;
    overviewDist,focusZoom:single;
    overview:boolean;
    selCol,selRow:integer;
    camTargetCur,camTargetGoal:TVec3;
    camDistCur,camDistGoal:single;
    showDebug:boolean;
    debugLightYaw:single;
    constructor Create;
    destructor Destroy; override;
    procedure InitGfx; override;
    procedure Render; override;
    procedure DrawDebugShowcase;
    procedure onMouseMove(x,y:integer); override;
    procedure onMouseWheel(delta:integer); override;
    function onKeyDown(key:TKey;scancode:integer;shift:byte):boolean; override;
    function GridPos(c,r:integer):TVec3;
    function FindItem(c,r:integer):integer;
    procedure AddItem(const name:String8;m:TMesh;kind:TItemKind;c,r:integer);
  end;

var
  sceneMain:TMainScene;

// Constant-curvature ripple for the Plane gallery item: amplitude 0.3,
// period ~pi -> visibly bumpy within a 2x2 patch.
function RippleFn(x,y:single):single;
 begin
  result:=0.3*sin(x*2)*cos(y*2);
 end;

// A flat-shaded, vertex-coloured cube: 24 verts (4 per face, per-face normal),
// 36 indices. No texture coords -> auto-layout omits TexCoord.
function BuildLitCube:TMesh;
 var
  m:TMesh;
  procedure Face(const p0,p1,p2,p3,n:TVec3;color:cardinal);
   var
    b:integer;
   begin
    b:=m.AddVertex(p0,n,color);
    m.AddVertex(p1,n,color);
    m.AddVertex(p2,n,color);
    m.AddVertex(p3,n,color);
    // p0..p3 go clockwise seen from outside: reversed into the CCW-outward front faces
    m.AddTriangle(b,b+2,b+1);
    m.AddTriangle(b,b+3,b+2);
   end;
 begin
  m:=TMesh.Create('cube');
  Face(Vec3(-1,-1,-1),Vec3( 1,-1,-1),Vec3( 1, 1,-1),Vec3(-1, 1,-1),Vec3(0,0,-1),$FFE05545); // -Z red
  Face(Vec3(-1,-1, 1),Vec3(-1, 1, 1),Vec3( 1, 1, 1),Vec3( 1,-1, 1),Vec3(0,0, 1),$FF45E055); // +Z green
  Face(Vec3(-1,-1,-1),Vec3(-1,-1, 1),Vec3( 1,-1, 1),Vec3( 1,-1,-1),Vec3(0,-1,0),$FF4555E0); // -Y blue
  Face(Vec3(-1, 1,-1),Vec3( 1, 1,-1),Vec3( 1, 1, 1),Vec3(-1, 1, 1),Vec3(0, 1,0),$FFE0C040); // +Y yellow
  Face(Vec3( 1,-1,-1),Vec3( 1,-1, 1),Vec3( 1, 1, 1),Vec3( 1, 1,-1),Vec3( 1,0,0),$FFE040C0); // +X magenta
  Face(Vec3(-1,-1,-1),Vec3(-1, 1,-1),Vec3(-1, 1, 1),Vec3(-1,-1, 1),Vec3(-1,0,0),$FF40C0E0); // -X cyan
  m.Finish;
  result:=m;
 end;

// A small textured quad on the z=0 plane (UV present -> auto-layout adds TexCoord).
function BuildTexQuad:TMesh;
 var
  m:TMesh;
 begin
  m:=TMesh.Create('quad');
  m.AddVertex(Vec3(-1,-1,0),Vec3(0,0,1),Vec2(0,0),$FFFFFFFF);
  m.AddVertex(Vec3( 1,-1,0),Vec3(0,0,1),Vec2(2,0),$FFFFFFFF);
  m.AddVertex(Vec3( 1, 1,0),Vec3(0,0,1),Vec2(2,2),$FFFFFFFF);
  m.AddVertex(Vec3(-1, 1,0),Vec3(0,0,1),Vec2(0,2),$FFFFFFFF);
  m.AddTriangle(0,1,2);
  m.AddTriangle(0,2,3);
  m.Finish;
  result:=m;
 end;

// A row of 4 small colored boxes, each in its own section -> proves
// TMesh.sections carries correct index ranges and TGpuMesh.DrawSection works.
function BuildMultiSectionRow:TMesh;
 var
  m:TMesh;
  procedure Face(const p0,p1,p2,p3,n:TVec3;color:cardinal);
   var
    b:integer;
   begin
    b:=m.AddVertex(p0,n,color);
    m.AddVertex(p1,n,color);
    m.AddVertex(p2,n,color);
    m.AddVertex(p3,n,color);
    // p0..p3 go clockwise seen from outside: reversed into the CCW-outward front faces
    m.AddTriangle(b,b+2,b+1);
    m.AddTriangle(b,b+3,b+2);
   end;
  procedure Box(cx,cy,cz,sz:single;color:cardinal;sectionName:String8);
   var
    x0,x1,y0,y1,z0,z1:single;
   begin
    x0:=cx-sz; x1:=cx+sz;
    y0:=cy-sz; y1:=cy+sz;
    z0:=cz-sz; z1:=cz+sz;
    m.BeginSection(sectionName);
    Face(Vec3(x0,y0,z0),Vec3(x1,y0,z0),Vec3(x1,y1,z0),Vec3(x0,y1,z0),Vec3(0,0,-1),color); // -Z
    Face(Vec3(x0,y0,z1),Vec3(x0,y1,z1),Vec3(x1,y1,z1),Vec3(x1,y0,z1),Vec3(0,0, 1),color); // +Z
    Face(Vec3(x0,y0,z0),Vec3(x0,y0,z1),Vec3(x1,y0,z1),Vec3(x1,y0,z0),Vec3(0,-1,0),color); // -Y
    Face(Vec3(x0,y1,z0),Vec3(x1,y1,z0),Vec3(x1,y1,z1),Vec3(x0,y1,z1),Vec3(0, 1,0),color); // +Y
    Face(Vec3(x1,y0,z0),Vec3(x1,y0,z1),Vec3(x1,y1,z1),Vec3(x1,y1,z0),Vec3( 1,0,0),color); // +X
    Face(Vec3(x0,y0,z0),Vec3(x0,y1,z0),Vec3(x0,y1,z1),Vec3(x0,y0,z1),Vec3(-1,0,0),color); // -X
    m.EndSection;
   end;
 begin
  m:=TMesh.Create('multiSection');
  Box(-1.2,0,0,0.35,$FFE05545,'part0'); // red
  Box(-0.4,0,0,0.35,$FF45E055,'part1'); // green
  Box( 0.4,0,0,0.35,$FF4555E0,'part2'); // blue
  Box( 1.2,0,0,0.35,$FFE0C040,'part3'); // yellow
  m.Finish;
  result:=m;
 end;

// A large rippled grid plane with >65535 vertices -> TGpuMesh.Upload picks a
// 32-bit index buffer. Filled directly via SetVertexCount for efficiency.
function BuildBigGrid:TMesh;
 const
  N=300; // 300x300 = 90000 verts > 65535 -> forces uint32 IBO
  step=0.12;
 var
  m:TMesh;
  x,y,i,idx,b:integer;
  px,py,pz:single;
  col:cardinal;
 begin
  m:=TMesh.Create('bigGrid');
  m.SetVertexCount(N*N,[TMeshAttribute.Normal,TMeshAttribute.Color]);
  for y:=0 to N-1 do
   for x:=0 to N-1 do begin
    i:=y*N+x;
    px:=(x-N/2)*step;
    py:=(y-N/2)*step;
    pz:=0.25*sin(px*1.3)*cos(py*1.3);
    m.positions[i]:=Vec3(px,py,pz);
    m.normals[i]:=Vec3(0,0,1); // flat approximation, good enough for a wireframe-ish ripple
    col:=$FF208060+(x*97+y*53) and $1F1F1F; // subtle per-cell color variation
    m.colors[i]:=col;
   end;
  SetLength(m.indices,(N-1)*(N-1)*6);
  idx:=0;
  for y:=0 to N-2 do
   for x:=0 to N-2 do begin
    b:=y*N+x;
    m.indices[idx]:=b;         m.indices[idx+1]:=b+1;     m.indices[idx+2]:=b+N+1;
    m.indices[idx+3]:=b;       m.indices[idx+4]:=b+N+1;   m.indices[idx+5]:=b+N;
    inc(idx,6);
   end;
  m.Finish;
  result:=m;
 end;

{ TMainApp }

procedure TMainApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Apus Engine: MeshLab (shapes gallery)';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(1280,800);
  windowSetup.resizable:=true;
 end;

procedure TMainApp.CreateScenes;
 begin
  inherited;
  sceneMain:=TMainScene.Create;
  sceneMain.SetStatus(TSceneStatus.ssActive);
 end;

{ TMainScene }

constructor TMainScene.Create;
 begin
  inherited Create('Main');
  // axis-aligned: camera looks straight along -Y (cols/X = screen-right,
  // rows/Y = depth) so the grid reads as a straight array, and arrow
  // navigation tracks the on-screen movement
  cameraYaw:=-Pi/2;
  cameraPitch:=0.5;
  overviewDist:=30;
  focusZoom:=1;
  camTargetCur:=Vec3(0,2.4,0.3);
  camDistCur:=overviewDist;
  overview:=true;
  showDebug:=true;
  debugLightYaw:=0;
 end;

destructor TMainScene.Destroy;
 var
  i:integer;
 begin
  floorGpu.Free;
  floorMesh.Free;
  for i:=0 to high(items) do begin
   items[i].gpu.Free;
   items[i].mesh.Free;
  end;
  inherited;
 end;

// World-space (X,Y) center of a grid cell, Z=0 (ground plane).
function TMainScene.GridPos(c,r:integer):TVec3;
 begin
  result:=Vec3((c-(GRID_COLS-1)/2)*CELL,(r-(GRID_ROWS-1)/2)*CELL,0);
 end;

function TMainScene.FindItem(c,r:integer):integer;
 var
  i:integer;
 begin
  result:=-1;
  for i:=0 to high(items) do
   if (items[i].col=c) and (items[i].row=r) then exit(i);
 end;

procedure TMainScene.AddItem(const name:String8;m:TMesh;kind:TItemKind;c,r:integer);
 var
  it:TGalleryItem;
 begin
  it.name:=name;
  it.mesh:=m;
  it.gpu:=TGpuMesh.Create(m);
  it.gpu.Upload;
  it.col:=c;
  it.row:=r;
  it.kind:=kind;
  SetLength(items,length(items)+1);
  items[high(items)]:=it;
 end;

procedure TMainScene.InitGfx;
 var
  shaft,head:TMesh;
 begin
  // R-20 generator gallery
  AddItem('Box',MeshShapes.Box(2),gikLit,0,0);
  AddItem('Cylinder',MeshShapes.Cylinder(1,1,2,16,true),gikLit,1,0);
  AddItem('Cone',MeshShapes.Cylinder(1,0,2,16,true),gikLit,2,0);
  AddItem('Tube (open)',MeshShapes.Cylinder(1,1,2,16,false),gikLit,3,0);
  AddItem('Plane (ripple)',MeshShapes.Plane(2,2,8,8,@RippleFn),gikLit,0,1);
  AddItem('Octasphere',MeshShapes.Octasphere(2),gikLit,1,1);
  AddItem('UVSphere',MeshShapes.UVSphere(16,8),gikLitTextured,2,1);
  AddItem('UVSphere (hemisphere)',MeshShapes.UVSphere(16,8,0,2*Pi,0,Pi/2,1,true),gikLitTextured,3,1);

  // R-19 regression set
  AddItem('Colored cube',BuildLitCube,gikLit,0,2);
  AddItem('Textured quad',BuildTexQuad,gikUnlitTextured,1,2);
  AddItem('Multi-section mesh',BuildMultiSectionRow,gikMultiSection,2,2);

  // Arrow built via TMesh.Append (shaft + cone head) - preview of R-18 Arrow3D
  shaft:=MeshShapes.Cylinder(0.25,0.25,1.4,12,true);
  head:=MeshShapes.Cylinder(0.5,0,0.7,12,true);
  shaft.Append(head,TMat4.Translation(0,0,1.05));
  head.Free;
  AddItem('Arrow (Append)',shaft,gikLit,3,2);

  floorMesh:=BuildBigGrid;
  floorGpu:=TGpuMesh.Create(floorMesh);
  floorGpu.Upload;
  game.defaultTexture.SetFilter(TTexFilter.fltNearest); // crisp checker (no bilinear blur)
 end;

procedure TMainScene.onMouseMove(x,y:integer);
 var
  dx,dy:single;
 begin
  inherited;
  if window.moveKind<>mkMove then exit; // only react to in-world movement (UI consumes the rest)
  if (window.mouseButtons and mbLeft)>0 then begin
   dx:=x-window.oldMousePos.x;
   dy:=y-window.oldMousePos.y;
   cameraYaw:=cameraYaw-dx*0.008;
   cameraPitch:=Clamp(cameraPitch+dy*0.01,-1.2,1.2);
  end;
 end;

procedure TMainScene.onMouseWheel(delta:integer);
 begin
  inherited;
  if overview then begin
   if delta>0 then overviewDist:=overviewDist/1.12;
   if delta<0 then overviewDist:=overviewDist*1.12;
   overviewDist:=Clamp(overviewDist,20,50);
  end else begin
   if delta>0 then focusZoom:=focusZoom/1.12;
   if delta<0 then focusZoom:=focusZoom*1.12;
   focusZoom:=Clamp(focusZoom,0.85,2.5);
  end;
 end;

function TMainScene.onKeyDown(key:TKey;scancode:integer;shift:byte):boolean;
 begin
  result:=true;
  case key of
   TKey.Tab,TKey.Escape:overview:=not overview;
   TKey.Left:if not overview then selCol:=(selCol-1+GRID_COLS) mod GRID_COLS;
   TKey.Right:if not overview then selCol:=(selCol+1) mod GRID_COLS;
   // camera looks along -Y (north): +Y is farther away -> appears higher on
   // screen, so Up = row+1 (away), Down = row-1 (closer)
   TKey.Up:if not overview then selRow:=(selRow+1) mod GRID_ROWS;
   TKey.Down:if not overview then selRow:=(selRow-1+GRID_ROWS) mod GRID_ROWS;
   TKey.B:showDebug:=not showDebug;
   TKey.L:begin // rotate the DebugDraw light around Z to read the shading on solids
     debugLightYaw:=debugLightYaw+0.4;
     DebugDraw.SetLight($303838,Vec3(cos(0.6)*cos(debugLightYaw),cos(0.6)*sin(debugLightYaw),sin(0.6)),1.0,$FFFFFF);
    end;
  else
   result:=false; // key not handled by this scene
  end;
 end;

procedure TMainScene.Render;
 var
  eye,target,pos,extent:TVec3;
  bounds:TBox3;
  fovAxis:TFovAxis;
  i,s,selIdx:integer;
  statusText,hintText,meshText:String8;
  titleH,lineH,gap,y1,y2,y3,y4,panelW:integer;
 begin
  spin:=Frac(CoreTime.Ticks/10000.0)*2*Pi; // independent of frame rate

  // camera target/distance fly smoothly toward the overview or the focused cell
  if overview then begin
   if showDebug then camTargetGoal:=Vec3(0,2.4,0.3)
    else camTargetGoal:=Vec3(0,0,0.3);
   camDistGoal:=overviewDist;
  end else begin
   selIdx:=FindItem(selCol,selRow);
   camTargetGoal:=GridPos(selCol,selRow);
   if selIdx>=0 then begin
    bounds:=items[selIdx].mesh.bounds;
    camTargetGoal:=camTargetGoal+Vec3(0,0,bounds.Center.z);
    // A conservative sphere encloses the rotating mesh around its local Z axis.
    extent:=Vec3(Max(abs(bounds.min.x),abs(bounds.max.x)),
      Max(abs(bounds.min.y),abs(bounds.max.y)),(bounds.max.z-bounds.min.z)/2);
    camDistGoal:=extent.Length/sin(0.35)*focusZoom;
   end else camDistGoal:=6*focusZoom;
  end;
  camTargetCur:=camTargetCur+(camTargetGoal-camTargetCur)*0.15;
  camDistCur:=camDistCur+(camDistGoal-camDistCur)*0.15;

  gfx.target.Clear($14181F,1);

  target:=camTargetCur;
  eye:=target+Vec3(camDistCur*cos(cameraPitch)*cos(cameraYaw),
                   camDistCur*cos(cameraPitch)*sin(cameraYaw),
                   camDistCur*sin(cameraPitch));
  // Keep the smaller dimension's FOV constant as the window aspect changes.
  if window.canvasWidth>=window.canvasHeight then fovAxis:=TFovAxis.vertical
   else fovAxis:=TFovAxis.horizontal;
  transform.Perspective(0.95,fovAxis,0.2,100);
  transform.SetCamera(eye,target,Vec3(0,0,1000));
  gfx.SetCullMode(TCullMode.DrawCCW);
  gfx.target.SetDepthMode(TDepthTest.Less);

  shader.AmbientLight($303838);
  shader.DirectLight(Vec3(0.4,0.6,1.0),1.0,$FFFFFF);

  // floor - underlays the whole grid (no UV -> texturing disabled)
  shader.TexMode(0,tblDisable,tblDisable);
  transform.SetObj(0,0,-1.5,1.0,0,0,0);
  floorGpu.Draw;

  // gallery items, one per grid cell
  for i:=0 to high(items) do begin
   pos:=GridPos(items[i].col,items[i].row);
   transform.SetObj(pos.x,pos.y,0,1.0,spin,0,0);
   case items[i].kind of
    gikLit:begin
     // most generators carry UV+tangent but no texture is meant to be shown
     // here -> disable texturing, else a stale bound texture (e.g. the glyph
     // cache from the overlay text) would get sampled and modulated in.
     shader.TexMode(0,tblDisable,tblDisable);
     items[i].gpu.Draw;
    end;
    gikLitTextured:begin
     shader.TexMode(0,tblModulate,tblModulate);
     items[i].gpu.Draw(game.defaultTexture);
    end;
    gikUnlitTextured:begin
     shader.LightOff;
     shader.TexMode(0,tblModulate,tblModulate);
     items[i].gpu.Draw(game.defaultTexture);
     shader.AmbientLight($303838);
     shader.DirectLight(Vec3(0.4,0.6,1.0),1.0,$FFFFFF);
    end;
    gikMultiSection:begin
     shader.TexMode(0,tblDisable,tblDisable);
     for s:=0 to high(items[i].mesh.sections) do items[i].gpu.DrawSection(s);
    end;
   end;
  end;

  // R-18 DebugDraw showcase: lit/tinted solids + wire/line gizmos in the same
  // frame as the gallery - also the runtime check that Flush restores state
  // (next-frame gallery must stay correctly per-vertex colored, not tinted).
  if showDebug then DrawDebugShowcase;

  // overlay - title + status + hint, on a translucent panel for contrast
  transform.DefaultView;
  shader.LightOff;
  shader.DefaultTexMode;
  gfx.target.SetDepthMode(TDepthTest.Disabled);
  gfx.SetCullMode(TCullMode.DrawAll);
  if overview then begin
   statusText:='Overview: '+Conv.ToStr(length(items))+' shapes - Tab to focus';
   meshText:='Floor: '+Conv.ToStr(floorGpu.vertexCount)+' vertices / 32-bit indices';
  end else begin
   selIdx:=FindItem(selCol,selRow);
   if selIdx>=0 then begin
    statusText:=items[selIdx].name+' - arrows to select, Tab for overview';
    meshText:=Conv.ToStr(items[selIdx].gpu.vertexCount)+' vertices / '+
     Conv.ToStr(items[selIdx].gpu.indexCount div 3)+' triangles / '+
     Conv.ToStr(length(items[selIdx].mesh.sections))+' sections';
   end else begin
    statusText:='Empty cell - arrows to select, Tab for overview';
    meshText:='';
   end;
  end;
  hintText:='LMB: rotate    Wheel: zoom    B: debug shapes    L: rotate light';

  titleH:=txt.Height(game.largerFont);
  lineH:=txt.Height(game.defaultFont);
  gap:=lineH div 2; // every margin follows the font size
  y1:=gap*3;
  y2:=y1+titleH+gap;
  y3:=y2+titleH+gap;
  y4:=y3+lineH+gap;
  panelW:=txt.Width(game.largerFont,'MeshLab gallery');
  if txt.Width(game.largerFont,statusText)>panelW then panelW:=txt.Width(game.largerFont,statusText);
  if txt.Width(game.defaultFont,meshText)>panelW then panelW:=txt.Width(game.defaultFont,meshText);
  if txt.Width(game.defaultFont,hintText)>panelW then panelW:=txt.Width(game.defaultFont,hintText);
  draw.FillRect(gap,gap,gap*3+panelW,y4+lineH+gap,$C8141A24);
  txt.Write(game.largerFont,gap*2,y1,$FFFFFFFF,'MeshLab gallery');
  txt.Write(game.largerFont,gap*2,y2,$FFE8C25A,statusText);
  txt.Write(game.defaultFont,gap*2,y3,$FFDDE7F4,meshText);
  txt.Write(game.defaultFont,gap*2,y4,$FFA8B4C4,hintText);
  inherited;
 end;

// R-18 DebugDraw gallery: every solid/line helper drawn in one bracketed group.
// Laid out as a dedicated row behind the gallery (y=ROWY), on the same ground
// plane (centers at z~0, like the gallery cells), so it reads coplanar and gets
// proper depth occlusion (SetupRender uses TDepthTest.Less).
procedure TMainScene.DrawDebugShowcase;
 const
  ROWY=12.8; // one CELL beyond the last gallery row (rows are at -6.4, 0, 6.4)
 begin
  DebugDraw.SetupRender(true);
  DebugDraw.Axes(Vec3(-7.5,ROWY,-1),2.5); // X/Y/Z arrows (lit cylinder+cone solids)
  DebugDraw.Box(Vec3(-4.5,ROWY,0),Vec3(1,1,1),$FF4060FF);
  DebugDraw.BoxWire(Vec3(-1.5,ROWY,0),Vec3(1,1,1),$FFFFFFFF); // standalone wire box
  DebugDraw.Sphere(Vec3(1.5,ROWY,0),1.2,$FF40C060);
  DebugDraw.Capsule(Vec3(4.5,ROWY,-1),Vec3(4.5,ROWY,1),0.7,$FFE08040);
  DebugDraw.Arrow3D(Vec3(7.5,ROWY,-1),Vec3(7.5,ROWY,2),$FFE040C0);
  DebugDraw.Flush;
 end;

end.
