// Format-independent CPU data for meshes, materials, transforms and skinning.
// Copyright (C) 2027 Apus Software. Distributed under the BSD-3 license.
unit Apus.Engine.ModelData;
interface
uses Apus.Core, Apus.Geom3D, Apus.Engine.Mesh, Apus.Engine.Materials;

const
  MAX_MODEL_POSITION:single=1e30; // TBox3 uses this magnitude for empty bounds

type
  TModelTextureHint=record
    role,path:String8;
  end;

  TModelBinding=record
    slotIndex:integer;
    hints:array of TModelTextureHint;
    material:TModelMaterial;
  end;

  TModelBone=record
    name:String8;
    parent:integer;
    restLocal,inverseBind:TMat4;
  end;

  TModelMesh=record
    joints:array of TJoints4;
    weights:array of TWeights4;
    geometry:TMesh;
    bindings:IntArray; // one binding index per part; parts are stored as TMesh sections
  end;

  TModelNode=record
    name:String8;
    meshIndex:integer; // -1 for a transform-only node
    meshToAsset:TMat4d;
  end;

  TModelLOD=record
    minScreenHeight:single;
    nodes:IntArray;
  end;

  // Owns each mesh geometry once. Nodes and levels refer to array indices.
  // A negative mesh index denotes a transform node, a negative parent a root bone.
  TModelData=class
    slots:Strings8;
    bindings:array of TModelBinding;
    meshes:array of TModelMesh;
    bones:array of TModelBone;
    nodes:array of TModelNode;
    levels:array of TModelLOD;
    bounds:TBox3;
    destructor Destroy; override;
  end;

  // Bind transforms and pose deltas must preserve lengths and handedness.
  function IsRigidTransform(const m:TMat4):boolean;

implementation

function IsRigidTransform(const m:TMat4):boolean;
var i,j:integer;
begin
  result:=false;
  for i:=0 to 3 do
    for j:=0 to 3 do
      if not (abs(m.v[i,j])<=MAX_MODEL_POSITION) then exit;
  if (m.v[0,3]<>0) or (m.v[1,3]<>0) or (m.v[2,3]<>0) or (m.v[3,3]<>1) then exit;
  for i:=0 to 2 do begin
    if abs(m.Row(i).xyz.Length2-1)>0.0001 then exit;
    for j:=0 to i-1 do
      if abs(m.Row(i).xyz.Dot(m.Row(j).xyz))>0.0001 then exit;
  end;
  result:=m.ToMat4d.ToMat3.Determinant>0;
end;

destructor TModelData.Destroy;
var i:integer;
begin
  for i:=0 to high(meshes) do meshes[i].geometry.Free;
  inherited;
end;

end.
