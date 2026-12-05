{$APPTYPE CONSOLE}
{$EXCESSPRECISION OFF}
// Transformation API contract (CPU only, no GL window): the camera pose round trip
// (SetView <-> CameraMatrix, ViewMatrix as its inverse) and SaveState/RestoreState.
program TestTransform;

uses
  SysUtils,
  Apus.Core,
  Apus.Geom3D,
  Apus.Engine.API,
  Apus.Engine.Graphics;

{$I ..\Base\tests\Test.inc}

const
  EPS=1E-9;

function MaxDiff(const a,b:TMat4d):double;
var
  i,j:integer;
begin
  result:=0;
  for i:=0 to 3 do
    for j:=0 to 3 do
      result:=Max(result,abs(a[i,j]-b[i,j]));
end;

function Same(const a,b:TMat4d):boolean;
begin
  result:=MaxDiff(a,b)<EPS;
end;

function SamePoint(const a,b:TVec3):boolean;
begin
  result:=(abs(a.x-b.x)<1E-4) and (abs(a.y-b.y)<1E-4) and (abs(a.z-b.z)<1E-4);
end;

// A camera away from the origin and turned, so that a pose and its inverse differ
procedure SetDisplacedCamera(const tr:ITransformation);
var
  origin,target,up:TVec3d;
begin
  origin:=TVec3d.Init(10,-20,5);
  target:=TVec3d.Init(0,0,1);
  up:=TVec3d.Init(10,-20,50);
  tr.SetCamera(origin,target,up,0.3);
end;

// An arbitrary perspective-like projection (SetProjection needs no render target)
function TestProjection(k:double):TMat4d;
begin
  result:=identMat4d;
  result[0,0]:=1.5*k; result[1,1]:=-2*k;
  result[2,2]:=1.01; result[3,2]:=-0.5;
  result[2,3]:=1; result[3,3]:=0;
end;

procedure TestCameraMatrix;
var
  tr:ITransformation;
  cam,view:TMat4d;
  pos:TVec3;
begin
  StartTest('CameraMatrix');
  tr:=TTransformationAPI.Create;
  SetDisplacedCamera(tr);
  cam:=tr.CameraMatrix;
  view:=tr.ViewMatrix;
  pos:=tr.CameraPos;
  Check(SamePoint(Vec3(cam[3,0],cam[3,1],cam[3,2]),Vec3(10,-20,5)),'CameraMatrix origin row is the camera position');
  Check(Same(cam*view,identMat4d),'CameraMatrix is the inverse of ViewMatrix');

  tr.SetView(cam);
  Check(Same(tr.ViewMatrix,view),'SetView(CameraMatrix) keeps ViewMatrix');
  Check(Same(tr.CameraMatrix,cam),'SetView(CameraMatrix) keeps CameraMatrix');
  Check(SamePoint(tr.CameraPos,pos),'SetView(CameraMatrix) keeps the camera position');

  // SetView contract: it takes the camera pose, not the world->camera matrix
  tr.SetView(view);
  Check(not SamePoint(tr.CameraPos,pos),'SetView(ViewMatrix) moves a displaced camera');
  EndTest;
end;

procedure TestSaveRestore;
var
  tr:ITransformation;
  st:TTransformState;
  view,cam,proj,obj,mvp,base:TMat4d;
  pos:TVec3;
begin
  StartTest('SaveState/RestoreState');
  tr:=TTransformationAPI.Create;
  SetDisplacedCamera(tr);
  tr.SetProjection(TestProjection(1));
  base:=TMat4d.Translation(3,4,5);
  tr.SetBase(base);
  tr.SetObj(TMat4.RotationX(0.7).ToMat4d);
  view:=tr.ViewMatrix;
  cam:=tr.CameraMatrix;
  proj:=tr.ProjMatrix;
  obj:=tr.ObjMatrix;
  mvp:=tr.MVPMatrix;
  pos:=tr.CameraPos;
  st:=tr.SaveState;

  // a nested pass changes everything
  tr.SetCamera(TVec3d.Init(0,0,100),TVec3d.Init(0,0,0),TVec3d.Init(0,1,100));
  tr.SetProjection(TestProjection(3));
  tr.SetBase(TMat4d.Translation(-7,0,0));
  tr.SetObj(TMat4d.Translation(1,1,1));
  Check(not Same(tr.MVPMatrix,mvp),'nested pass changes MVP');

  tr.RestoreState(st);
  Check(Same(tr.ViewMatrix,view),'ViewMatrix restored');
  Check(Same(tr.CameraMatrix,cam),'CameraMatrix restored');
  Check(Same(tr.ProjMatrix,proj),'ProjMatrix restored');
  Check(Same(tr.ObjMatrix,obj),'ObjMatrix restored');
  Check(Same(tr.MVPMatrix,mvp),'MVPMatrix recalculated from the restored state');
  Check(SamePoint(tr.CameraPos,pos),'camera position restored');
  tr.SetObj(identMat4d);
  Check(Same(tr.ObjMatrix,base),'base restored: SetObj is relative to it');
  EndTest;
end;

begin
  try
    TestCameraMatrix;
    TestSaveRestore;
    writeln;
    writeln('TOTAL: ',testsTotal,' checks, FAILED: ',testsFailed);
    if testsFailed>0 then
      ExitCode:=1
    else
      writeln('All OK');
  except
    on e:Exception do begin
      writeln;
      writeln('TEST FAILED! Error: ',ExceptionMsg(e));
      ExitCode:=255;
    end;
  end;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
