// Draw-call and triangle throughput example using retained GPU meshes.
// Copyright (C) 2021 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit MeshStressApp;
interface
 uses Apus.Engine.GameApp,Apus.Engine.API;
 type
  TMainApp=class(TGameApplication)
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;
 var
  application:TMainApp;

implementation
 uses SysUtils,Apus.Core,Apus.Conv,Apus.EventMan,Apus.Geom3D,Apus.Engine.Types,Apus.Engine.UI,
  Apus.Engine.Style,Apus.Engine.Mesh,Apus.Engine.GpuMesh;

 const
  CANVAS_W=1120;
  CANVAS_H=720;
  SEGMENTS:array[0..2] of integer=(50,100,200);
  SECTIONS:array[0..2] of integer=(120,240,480);

 type
  TMainScene=class(TUIScene)
   cpu:array[0..2] of TMesh;
   gpu:array[0..2] of TGpuMesh;
   detailButtons:array[0..2] of TUIToggleButton;
   detail,count:integer;
   countSlider:TUISlider;
   countLabel,geometryLabel,workLabel,timingLabel:TUILabel;
   nextTiming:int64;
   destructor Destroy; override;
   procedure ReleaseGraphics;
   procedure Load; override;
   procedure InitGfx; override;
   procedure Render; override;
   procedure SetDetail;
   procedure SetCount(sender:TUISlider);
   procedure UpdateWorkload;
  end;

var
 mainScene:TMainScene;

procedure ReleaseSceneGraphics(event:TEventStr;tag:TTag);
 begin
  if mainScene<>nil then mainScene.ReleaseGraphics;
 end;

procedure TMainApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='MeshStress';
  requestBackend.graphicsAPI:=gaOpenGL2;
  {$IFDEF SDL}
  requestBackend.platform:=spSDL;
  {$ENDIF}
  windowSetup.size:=MakeSize(CANVAS_W,CANVAS_H);
  windowSetup.resizable:=true;
  SetupFixedCanvas(CANVAS_W,CANVAS_H);
 end;

procedure TMainApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  mainScene:=TMainScene.Create;
  SetEventHandler('Engine\BeforeDoneGraph',ReleaseSceneGraphics);
  game.SwitchToScene('TMainScene');
 end;

function BuildMesh(segments,sections:integer):TMesh;
 // Calculate surface point
 function CalcSurface(u,v:single):TVec3;
  var
   angle,r,h:single;
  begin
   h:=2*v-1;
   angle:=2*Pi*u;
   r:=cos(h*1.2)+0.05*sin(7*angle+30*h);
   result.x:=r*cos(angle);
   result.y:=r*sin(angle);
   result.z:=h*2;
  end;
 // Calculate surface normal
 function CalcNormal(u,v:single):TVec3;
  var
   v1,v2:TVec3;
  begin
   v1:=CalcSurface(u+0.001,v)-CalcSurface(u-0.001,v);
   v2:=CalcSurface(u,v+0.001)-CalcSurface(u,v-0.001);
   result:=v1.Cross(v2);
   result.Normalize;
  end;
 function GetVertex(u,v:integer):integer;
  begin
   result:=(u mod segments)+v*segments;
  end;
 var
  i,j:integer;
  u,v:single;
 begin
  // Create mesh
  result:=TMesh.Create('stress surface');
  // Add vertices
  for i:=0 to sections do
   for j:=0 to segments-1 do begin
    u:=j/segments;
    v:=i/sections;
    result.AddVertex(CalcSurface(u,v),CalcNormal(u,v),$FFA0BCCC);
   end;
  // Add triangles
  for i:=0 to sections-1 do
   for j:=0 to segments-1 do
    if i mod 2=0 then begin
     result.AddTriangle(GetVertex(j,i),GetVertex(j+1,i),GetVertex(j,i+1));
     result.AddTriangle(GetVertex(j,i+1),GetVertex(j+1,i),GetVertex(j+1,i+1));
    end else begin
     result.AddTriangle(GetVertex(j,i),GetVertex(j+1,i+1),GetVertex(j,i+1));
     result.AddTriangle(GetVertex(j,i),GetVertex(j+1,i),GetVertex(j+1,i+1));
    end;
  result.Finish;
 end;

function LabelAt(parent:TUIElement;const title,name:String8;x,y,w,h:integer;
  fontSize:integer=10):TUILabel;
 begin
  result:=TUILabel.Create(w,h,parent,name).Setup(title);
  result.SetPos(x,y);
  result.style.SetAttr('font-size',Conv.ToStr(fontSize));
 end;

procedure TMainScene.Load;
 var
  i:integer;
  panel:TUIElement;
 begin
  detail:=1;
  count:=21;
  panel:=TUIElement.Create(CANVAS_W-32,146,UI,'Controls');
  panel.SetPos(16,16);
  panel.style.Assign('fill:#182738; border-color:#354A62; border-width:1; radius:8;');
  LabelAt(panel,'MeshStress','Title',16,8,400,40,22);
  geometryLabel:=LabelAt(panel,'','Geometry',16,55,520,24);
  workLabel:=LabelAt(panel,'','Workload',16,81,520,24,12);
  timingLabel:=LabelAt(panel,'','Timing',16,111,520,24,11);
  LabelAt(panel,'Mesh detail','',580,12,120,26);
  for i:=0 to high(cpu) do begin
   cpu[i]:=BuildMesh(SEGMENTS[i],SECTIONS[i]);
   detailButtons[i]:=TUIToggleButton.Create(104,30,panel,'Detail'+Conv.ToStr(i)).
    Setup(Conv.ToStr(SEGMENTS[i]*SECTIONS[i]*2 div 1000)+'K',i=detail);
   detailButtons[i].SetPos(728+i*110,10);
   detailButtons[i].onClickMethod:=SetDetail;
  end;
  LabelAt(panel,'Mesh draws','',580,61,148,26);
  countSlider:=TUISlider.Create(270,24,panel,'DrawCount').Setup(1,64,1);
  countSlider.SetPos(728,61);
  countSlider.value:=count;
  countSlider.onChanging:=SetCount;
  countLabel:=LabelAt(panel,'','DrawCountValue',1008,61,60,26);
  LabelAt(panel,'Alt+F11: VSync    Alt+Enter: fullscreen','',580,111,500,24,10);
  UpdateWorkload;
 end;

procedure TMainScene.InitGfx;
 var
  i:integer;
 begin
  for i:=0 to high(gpu) do begin
   gpu[i]:=TGpuMesh.Create(cpu[i]);
   gpu[i].Upload([muDiscardCPUCopy]);
   cpu[i]:=nil;
  end;
 end;

destructor TMainScene.Destroy;
 begin
  ReleaseGraphics;
  if mainScene=self then mainScene:=nil;
  inherited;
 end;

procedure TMainScene.ReleaseGraphics;
 var
  i:integer;
 begin
  for i:=0 to high(gpu) do begin
   FreeAndNil(gpu[i]);
   FreeAndNil(cpu[i]);
  end;
 end;

procedure TMainScene.SetDetail;
 var
  i:integer;
 begin
  for i:=0 to high(detailButtons) do
   if detailButtons[i]=TUIButton.Sender then detail:=i;
  for i:=0 to high(detailButtons) do detailButtons[i].SetToggled(i=detail);
  UpdateWorkload;
 end;

procedure TMainScene.SetCount(sender:TUISlider);
 begin
  count:=round(sender.value);
  UpdateWorkload;
 end;

procedure TMainScene.UpdateWorkload;
 var
  triangles:integer;
 begin
  triangles:=SEGMENTS[detail]*SECTIONS[detail]*2;
  countLabel.caption:=Conv.ToStr(count);
  geometryLabel.caption:=Conv.ToStr(triangles)+' triangles / '+
    Conv.ToStr(SEGMENTS[detail]*(SECTIONS[detail]+1))+' vertices per mesh';
  workLabel.caption:=Conv.ToStr(triangles*count)+' triangles per frame';
 end;

procedure TMainScene.Render;
 var
  i,row,col,cols,rows,itemsInRow:integer;
  x,y,scale,shiftZ,angle:single;
  target,eye:TVec3;
  syncText:String8;
 begin
  gfx.target.Clear($FF101B2A,1);
  // Fit a centered array of copies into the area below the controls.
  cols:=Trunc(Sqrt(count*1.7))+1;
  cols:=Min(cols,count);
  rows:=(count+cols-1) div cols;
  scale:=Min((CANVAS_W-80)/(cols*3.5),(CANVAS_H-210)/(rows*4.5+2));
  shiftZ:=80/(scale*0.8);
  target:=Vec3(0,0,shiftZ);
  eye:=target+Vec3(0,-48,36);
  transform.Orthographic(scale,1,120);
  transform.SetCamera(eye,target,Vec3(0,0,1000));
  gfx.SetCullMode(TCullMode.DrawCCW);
  gfx.target.SetDepthMode(TDepthTest.Less);
  shader.AmbientLight($606870);
  shader.DirectLight(Vec3(-0.4,-1.0,1.6),1.2,$FFE8F4FF);
  shader.TexMode(0,tblDisable,tblDisable);
  angle:=Frac(CoreTime.Ticks/12000.0)*2*Pi;
  for i:=0 to count-1 do begin
   row:=i div cols;
   col:=i mod cols;
   itemsInRow:=Min(cols,count-row*cols);
   x:=(col-(itemsInRow-1)/2)*3.5;
   y:=(row-(rows-1)/2)*7.0;
   transform.SetObj(x,y,0,1,angle+i*0.15,0,0);
   gpu[detail].Draw;
  end;

  shader.LightOff;
  shader.DefaultTexMode;
  transform.DefaultView;
  gfx.target.SetDepthMode(TDepthTest.Disabled);
  gfx.SetCullMode(TCullMode.DrawAll);
  if CoreTime.Ticks>=nextTiming then begin
   nextTiming:=CoreTime.Ticks+200;
   if game.GetSettings.vSync>0 then syncText:='on' else syncText:='off';
   timingLabel.caption:=Conv.ToStr(window.timings.smoothFps,1)+' FPS    '+
    Conv.ToStr(window.timings.lastFrameTimeUs*0.001,2)+' ms/frame    VSync '+syncText;
  end;
  inherited;
 end;

end.
