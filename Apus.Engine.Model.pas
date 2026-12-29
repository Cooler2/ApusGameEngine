// Shared assets and placements for experimental AEM models.
// Copyright (C) 2026 Apus Software. Distributed under the BSD-3 license.
unit Apus.Engine.Model;
interface
uses Apus.Core, Apus.Geom3D, Apus.Engine.AEMLoader, Apus.Engine.GpuMesh, Apus.Engine.Mesh,
  Apus.Engine.Resources;

type
  // Material colors and parameters of a binding, declared in Apus.Engine.AEMLoader.
  TModelAlphaMode=Apus.Engine.AEMLoader.TModelAlphaMode;
  TModelMaterial=Apus.Engine.AEMLoader.TModelMaterial;

  // Indices identify a part, its texture hints and its logical material slot.
  TModelDrawPart=record
    nodeIndex:integer;
    meshIndex:integer;
    partIndex:integer; // index among the mesh's parts (stored as TMesh.sections)
    bindingIndex:integer; // asset-local key for prepared material resources
    slotIndex:integer; // logical slot used to choose material settings
  end;

  // Set the shader, textures and render state for this part. Return false to skip it.
  TModelMaterialBinder=function(const part:TModelDrawPart):boolean of object;

  // Owns the immutable model data and the GPU meshes shared by its placements.
  TModelAsset=class
  private
    fSourcePath:String8;
    fData:TAemStaticData;
    fGpuMeshes:array of TGpuMesh;
    constructor Create(const fileName:String8);
    procedure FreeGpuMeshes;
  public
    destructor Destroy; override;

    // Loads through the VFS and returns a new caller-owned asset. No GL context is needed.
    class function LoadAEM(const fileName:String8):TModelAsset; overload; static;
    {$IFDEF UNICODE}
    {$DEFINE APUS_MODEL_UNICODE_OVERLOAD}
    class function LoadAEM(const fileName:UnicodeString):TModelAsset; overload; static;
    {$ENDIF}

    function SourcePath:String8;
    function Bounds:TBox3; // asset-space bounds for all levels
    function LODCount:integer;
    function SelectLOD(screenHeightFraction:single):integer;
    // Game-facing name used to choose material behavior, such as alpha testing.
    function MaterialSlotName(slotIndex:integer):String8;

    // Number of material bindings in the asset across all LODs. Enumerate
    // 0..MaterialBindingCount-1 after LoadAEM. This needs no graphics context.
    // Prepare materials before Upload and cache by binding index for TModelMaterialBinder.
    function MaterialBindingCount:integer;
    // Returns the index for MaterialSlotName, also reported as TModelDrawPart.slotIndex.
    // Several bindings can share one slot while using different textures.
    function MaterialBindingSlotIndex(bindingIndex:integer):integer;
    // Uses the same binding index as TModelDrawPart.bindingIndex. Returns the path
    // for a role such as 'color', 'normal' or 'opacity', relative to the logical
    // directory of SourcePath. An empty string means the binding has no hint for that role.
    function TextureHint(bindingIndex:integer;const role:String8):String8;
    // Colors and parameters of a binding, indexed as TextureHint. AEM 0.0 assets
    // return the defaults listed in aem_format.md. This needs no graphics context.
    function Material(bindingIndex:integer):TModelMaterial;

    // Make the geometry resident on the GPU. Graphics thread, with an active
    // context; repeated calls do nothing. Free the asset on that thread before
    // the graphics resources are torn down.
    procedure Upload;
    function MeshCount:integer;
    function BoneCount:integer;
    function FindBone(const boneName:String8):integer; // case-sensitive, -1 if absent
  end;

  // One placement of a borrowed asset. Free instances before freeing their asset.
  TModelInstance=class
  private
    fAsset:TModelAsset;
    fTransform:TMat4;
    fLOD:integer;
    fDelta,fPose,fSkin:array of TMat4;
    fDeformed:array of TMesh;
    fGpu:array of TGpuMesh;
    fDirty,fUploadPending:boolean;
    procedure Deform(index:integer);
    procedure UploadPose;
  public
    constructor Create(aAsset:TModelAsset);
    destructor Destroy; override;
    // Rigid bone-local offsets from rest, as in Blender matrix_basis.
    // Batch changes, then update once before all passes. Keep on the
    // rendering thread after first draw. PosedMesh is borrowed, read-only.
    procedure SetBoneDelta(bone:integer;const delta:TMat4);
    procedure ResetPose;
    procedure UpdatePose;
    function PosedMesh(index:integer):TMesh;
    procedure SetTransform(const value:TMat4);
    procedure SetLOD(value:integer);

    property Transform:TMat4 read fTransform write SetTransform;
    property LOD:integer read fLOD write SetLOD;

    // Draw with the current view and base. A nil binder uses the caller's material.
    procedure Draw(const bindPart:TModelMaterialBinder);
  end;

  // Material table of one asset for the stock PBR shader (shader.UsePBR).
  // Loading follows the asset: Create and Prepare need no graphics and can run in
  // the scene Load, Upload runs on the graphics thread (scene InitGfx).
  // Share the object between the asset's instances. Free it on the graphics
  // thread before the graphics system is released, and before its asset.
  TModelStockMaterials=class
  private type
    TMap=record
      path:String8; // hinted file, cleared once handled
      prepared:TObject; // TPreparedFileImage (Apus.Engine.ImageTools uses the API)
      texture:TTexture;
    end;
    TStockBinding=record
      material:TModelMaterial;
      colorMap,normalMap:TMap;
    end;
  private
    fAsset:TModelAsset;
    fBindings:array of TStockBinding;
  public
    // One material per asset binding, with the parameters and texture hints of
    // the asset. Blend is drawn as Cutout. No file I/O, no graphics calls.
    constructor Create(asset:TModelAsset);
    destructor Destroy; override;
    // Read and decode the hinted texture files through the VFS, relative to the
    // asset file. Any thread, no graphics needed. A file that fails to load is
    // logged and leaves its map empty. Do not call it concurrently with Upload.
    procedure Prepare;
    // Create the textures and make them resident. Graphics thread. Maps not
    // prepared yet are loaded here synchronously. Repeated calls are cheap.
    procedure Upload;
    // Replace a binding's material with the game's own. Blend is drawn as Cutout.
    procedure SetMaterial(binding:integer;const material:TModelMaterial);
    // Use the game's own textures for a binding instead of its texture hints.
    // The textures are retained, nil leaves the map empty.
    procedure SetTextures(binding:integer;colorMap,normalMap:TTexture);
    function Material(binding:integer):TModelMaterial;
    // Select the binding's material and maps for the current shader (UsePBR) and
    // set DrawAll for two-sided parts, DrawCCW otherwise. The caller selects its
    // culling mode after the batch. Returns true for every part.
    function BindPart(const part:TModelDrawPart):boolean;
    property Asset:TModelAsset read fAsset;
  end;

implementation
uses SysUtils, Math, Apus.Strings, Apus.Files, Apus.Log, Apus.Engine.API,
  Apus.Engine.Graphics, Apus.Engine.ImageTools;

constructor TModelAsset.Create(const fileName:String8);
begin
  inherited Create;
  fSourcePath:=fileName;
  fData:=LoadStaticAEM(fileName);
end;

destructor TModelAsset.Destroy;
begin
  FreeGpuMeshes;
  fData.Free;
  inherited;
end;

class function TModelAsset.LoadAEM(const fileName:String8):TModelAsset;
begin
  result:=TModelAsset.Create(fileName);
end;

// FPC can clear UNICODE in the implementation uses clause (including -MDelphiUnicode).
// Match the overload declared in the interface to avoid an unsolved forward declaration.
{$IFDEF APUS_MODEL_UNICODE_OVERLOAD}
class function TModelAsset.LoadAEM(const fileName:UnicodeString):TModelAsset;
begin
  result:=LoadAEM(UTF8.FromWide(fileName));
end;
{$ENDIF}

function TModelAsset.SourcePath:String8;
begin
  result:=fSourcePath;
end;

function TModelAsset.Bounds:TBox3;
begin
  result:=fData.bounds;
end;

function TModelAsset.LODCount:integer;
begin
  result:=length(fData.levels);
end;

function TModelAsset.SelectLOD(screenHeightFraction:single):integer;
var
  i:integer;
begin
  Assert(not (Math.IsNan(screenHeightFraction) or Math.IsInfinite(screenHeightFraction)),
    'Model LOD screen height must be finite');
  // The thresholds already cover the clamped range, including a final zero.
  for i:=0 to high(fData.levels)-1 do
    if screenHeightFraction>=fData.levels[i].minScreenHeight then exit(i);
  result:=high(fData.levels);
end;

function TModelAsset.MaterialSlotName(slotIndex:integer):String8;
begin
  Assert((slotIndex>=0) and (slotIndex<length(fData.slots)),'Invalid model material slot index');
  result:=fData.slots[slotIndex];
end;

function TModelAsset.MaterialBindingCount:integer;
begin
  result:=length(fData.bindings);
end;

function TModelAsset.MaterialBindingSlotIndex(bindingIndex:integer):integer;
begin
  result:=fData.bindings[bindingIndex].slotIndex;
end;

function TModelAsset.TextureHint(bindingIndex:integer;const role:String8):String8;
var
  i:integer;
begin
  with fData.bindings[bindingIndex] do
    for i:=0 to high(hints) do
      if hints[i].role=role then exit(hints[i].path);
  result:='';
end;

function TModelAsset.Material(bindingIndex:integer):TModelMaterial;
begin
  Assert((bindingIndex>=0) and (bindingIndex<length(fData.bindings)),'Invalid model material binding index');
  result:=fData.bindings[bindingIndex].material;
end;

const
  COLOR_MAP_FLAGS=liffTexture or liffMipMaps or liffSRGB;
  NORMAL_MAP_FLAGS=liffTexture or liffMipMaps or liffNoAtlas; // linear

function StockMaterial(asset:TModelAsset;binding:integer;const material:TModelMaterial):TModelMaterial;
begin
  result:=material;
  if result.alphaMode=TModelAlphaMode.Blend then begin
    Log.Warn('AEM %s binding %d uses Blend. Stock materials draw it as Cutout.',
      [asset.SourcePath,binding]);
    result.alphaMode:=TModelAlphaMode.Cutout;
  end;
end;

procedure ClearMap(var map:TModelStockMaterials.TMap);
begin
  map.path:='';
  FreeAndNil(map.prepared);
  FreeImage(map.texture);
end;

procedure PrepareMap(var map:TModelStockMaterials.TMap);
begin
  if (map.path='') or (map.prepared<>nil) or (map.texture<>nil) then exit;
  try
    map.prepared:=TPreparedFileImage.Prepare(map.path);
  except
    on e:Exception do begin
      Log.Warn('Model texture %s - loading failed: %s',[map.path,ExceptionMsg(e)]);
      map.path:='';
    end;
  end;
end;

procedure UploadMap(var map:TModelStockMaterials.TMap;flags:cardinal);
begin
  if map.prepared<>nil then begin
    try
      map.texture:=CreateFileTexture(TPreparedFileImage(map.prepared),flags or liffNoFail);
    finally
      FreeAndNil(map.prepared);
    end;
  end else
  if (map.path<>'') and (map.texture=nil) then
    map.texture:=LoadImageFromFile(map.path,flags or liffNoFail);
  map.path:='';
  gfx.resMan.MakeOnline(map.texture);
end;

constructor TModelStockMaterials.Create(asset:TModelAsset);
var
  i:integer;
  folder,path:String8;
begin
  inherited Create;
  Assert(asset<>nil,'Stock materials require an asset');
  fAsset:=asset;
  folder:=Files.GetPath(asset.SourcePath);
  SetLength(fBindings,asset.MaterialBindingCount);
  for i:=0 to high(fBindings) do
    with fBindings[i] do begin
      material:=StockMaterial(asset,i,asset.Material(i));
      if asset.TextureHint(i,'opacity')<>'' then
        Log.Warn('AEM %s binding %d has a separate opacity map. Pack it into the color map alpha for stock materials.',
          [asset.SourcePath,i]);
      path:=asset.TextureHint(i,'color');
      if path<>'' then colorMap.path:=folder+path;
      path:=asset.TextureHint(i,'normal');
      if path<>'' then normalMap.path:=folder+path;
    end;
end;

destructor TModelStockMaterials.Destroy;
var
  i:integer;
begin
  for i:=0 to high(fBindings) do begin
    ClearMap(fBindings[i].colorMap);
    ClearMap(fBindings[i].normalMap);
  end;
  inherited;
end;

procedure TModelStockMaterials.Prepare;
var
  i:integer;
begin
  for i:=0 to high(fBindings) do begin
    PrepareMap(fBindings[i].colorMap);
    PrepareMap(fBindings[i].normalMap);
  end;
end;

procedure TModelStockMaterials.Upload;
var
  i:integer;
begin
  Assert(gfx<>nil,'Model texture upload requires initialized graphics');
  for i:=0 to high(fBindings) do begin
    UploadMap(fBindings[i].colorMap,COLOR_MAP_FLAGS);
    UploadMap(fBindings[i].normalMap,NORMAL_MAP_FLAGS);
  end;
end;

procedure TModelStockMaterials.SetMaterial(binding:integer;const material:TModelMaterial);
begin
  Assert((binding>=0) and (binding<length(fBindings)),'Invalid model material binding index');
  fBindings[binding].material:=StockMaterial(fAsset,binding,material);
end;

procedure TModelStockMaterials.SetTextures(binding:integer;colorMap,normalMap:TTexture);
begin
  Assert((binding>=0) and (binding<length(fBindings)),'Invalid model material binding index');
  // retain first: a new texture can be the current one
  colorMap:=colorMap.AddRef;
  normalMap:=normalMap.AddRef;
  ClearMap(fBindings[binding].colorMap);
  ClearMap(fBindings[binding].normalMap);
  fBindings[binding].colorMap.texture:=colorMap;
  fBindings[binding].normalMap.texture:=normalMap;
end;

function TModelStockMaterials.Material(binding:integer):TModelMaterial;
begin
  Assert((binding>=0) and (binding<length(fBindings)),'Invalid model material binding index');
  result:=fBindings[binding].material;
end;

function TModelStockMaterials.BindPart(const part:TModelDrawPart):boolean;
begin
  Assert((part.bindingIndex>=0) and (part.bindingIndex<Length(fBindings)),
    'Binding index does not belong to this stock material set');
  with fBindings[part.bindingIndex] do begin
    shader.Material(material,colorMap.texture,normalMap.texture);
    if material.doubleSided then gfx.SetCullMode(TCullMode.DrawAll)
      else gfx.SetCullMode(TCullMode.DrawCCW);
  end;
  result:=true;
end;

procedure TModelAsset.FreeGpuMeshes;
var
  i:integer;
begin
  for i:=0 to high(fGpuMeshes) do
    fGpuMeshes[i].Free;
  fGpuMeshes:=nil;
end;

procedure TModelAsset.Upload;
var
  i:integer;
begin
  if length(fGpuMeshes)>0 then exit;
  Assert((gfx<>nil) and (renderDevice<>nil),'Model upload requires initialized graphics');
  SetLength(fGpuMeshes,length(fData.meshes));
  try
    for i:=0 to high(fGpuMeshes) do begin
      fGpuMeshes[i]:=TGpuMesh.Create(fData.meshes[i].geometry);
      fGpuMeshes[i].Upload;
    end;
  except
    FreeGpuMeshes;
    raise;
  end;
end;

function TModelAsset.MeshCount:integer;
begin
  result:=length(fData.meshes);
end;

function TModelAsset.BoneCount:integer;
begin
  result:=length(fData.bones);
end;

function TModelAsset.FindBone(const boneName:String8):integer;
var i:integer;
begin
  for i:=0 to high(fData.bones) do
    if fData.bones[i].name=boneName then exit(i);
  result:=-1;
end;

constructor TModelInstance.Create(aAsset:TModelAsset);
begin
  inherited Create;
  Assert(aAsset<>nil,'Model instance requires an asset');
  fAsset:=aAsset;
  fTransform:=identMat4;
  if fAsset.BoneCount=0 then exit;
  SetLength(fDelta,fAsset.BoneCount);
  SetLength(fPose,fAsset.BoneCount);
  SetLength(fSkin,fAsset.BoneCount);
  SetLength(fDeformed,length(fAsset.fData.meshes));
  SetLength(fGpu,length(fDeformed));
  ResetPose;
end;

destructor TModelInstance.Destroy;
var i:integer;
begin
  for i:=0 to high(fGpu) do fGpu[i].Free;
  for i:=0 to high(fDeformed) do fDeformed[i].Free;
  inherited;
end;

procedure TModelInstance.ResetPose;
var i:integer;
begin
  for i:=0 to high(fDelta) do fDelta[i]:=identMat4;
  fDirty:=length(fDelta)>0;
end;

procedure TModelInstance.SetBoneDelta(bone:integer;const delta:TMat4);
begin
  if (bone<0) or (bone>=length(fDelta)) then raise EError.Create('Invalid bone index');
  if not RigidTransform(delta) then raise EError.Create('Expected rigid bone delta');
  fDelta[bone]:=delta;
  fDirty:=true;
end;

function RotateDirection(const m:TMat4;const v:TVec3):TVec3; inline;
begin
  result:=m.Row(0).xyz*v.x+m.Row(1).xyz*v.y+m.Row(2).xyz*v.z;
end;

// Linear blend skinning. The asset owns immutable bind coordinates and topology.
// Positions and basis vectors are private to each placement.
procedure TModelInstance.Deform(index:integer);
var
  src,dst:TMesh;
  i,j,b:integer;
  p,n,t:TVec3;
  weight:single;
begin
  with fAsset.fData.meshes[index] do begin
    if length(weights)=0 then exit;
    src:=geometry;
    dst:=fDeformed[index];
    if dst=nil then begin
      dst:=TMesh.Create(src.name);
      fDeformed[index]:=dst;
      dst.indices:=src.indices;
      dst.sections:=src.sections;
      dst.uv0:=src.uv0;
      dst.uv1:=src.uv1;
      dst.colors:=src.colors;
      SetLength(dst.positions,src.VertexCount);
      SetLength(dst.normals,length(src.normals));
      dst.tangents:=Copy(src.tangents);
    end;
    for i:=0 to high(src.positions) do begin
      p:=default(TVec3);
      n:=p;
      t:=p;
      for j:=0 to 3 do begin
        weight:=weights[i,j];
        if weight=0 then continue;
        b:=joints[i,j];
        p:=p+fSkin[b].TransformPoint(src.positions[i])*weight;
        if length(src.normals)>0 then n:=n+RotateDirection(fSkin[b],src.normals[i])*weight;
        if length(src.tangents)>0 then t:=t+RotateDirection(fSkin[b],src.tangents[i].xyz)*weight;
      end;
      dst.positions[i]:=p;
      if length(src.normals)>0 then begin
        if not n.TryNormalize then n:=src.normals[i];
        dst.normals[i]:=n;
      end;
      if length(src.tangents)>0 then begin
        t:=t-n*n.Dot(t);
        if not t.TryNormalize then t:=src.tangents[i].xyz;
        dst.tangents[i].xyz:=t;
      end;
    end;
    dst.Finish;
  end;
end;

procedure TModelInstance.UpdatePose;
var i:integer;
begin
  if not fDirty then exit;
  // Row vectors: apply the local delta before the bind transform and parent.
  for i:=0 to high(fDelta) do with fAsset.fData.bones[i] do begin
    fPose[i]:=fDelta[i]*restLocal;
    if parent>=0 then fPose[i]:=fPose[i]*fPose[parent];
    fSkin[i]:=inverseBind*fPose[i];
  end;
  for i:=0 to high(fDeformed) do Deform(i);
  fDirty:=false;
  fUploadPending:=true;
end;

function TModelInstance.PosedMesh(index:integer):TMesh;
begin
  if (index<0) or (index>=length(fAsset.fData.meshes)) then raise EError.Create('Invalid mesh index');
  UpdatePose;
  if (length(fDeformed)>0) and (fDeformed[index]<>nil) then exit(fDeformed[index]);
  result:=fAsset.fData.meshes[index].geometry;
end;

procedure TModelInstance.UploadPose;
var i:integer;
begin
  UpdatePose;
  if not fUploadPending then exit;
  for i:=0 to high(fDeformed) do
    if fDeformed[i]<>nil then begin
      if fGpu[i]=nil then fGpu[i]:=TGpuMesh.Create(fDeformed[i]);
      fGpu[i].Upload;
    end;
  fUploadPending:=false;
end;

function IsValidModelTransform(const value:TMat4):boolean;
var
  row,col:integer;
begin
  if (value.v[0,3]<>0) or (value.v[1,3]<>0) or (value.v[2,3]<>0) or (value.v[3,3]<>1) then
    exit(false);
  for row:=0 to 3 do
    for col:=0 to 3 do
      if Math.IsNan(value.v[row,col]) or Math.IsInfinite(value.v[row,col]) then exit(false);
  result:=value.ToMat4d.ToMat3.Determinant>0;
end;

procedure TModelInstance.SetTransform(const value:TMat4);
begin
  Assert(IsValidModelTransform(value),'Model transform must be finite, affine and orientation-preserving');
  fTransform:=value;
end;

procedure TModelInstance.SetLOD(value:integer);
begin
  Assert((value>=0) and (value<fAsset.LODCount),'Invalid model LOD index');
  fLOD:=value;
end;

procedure TModelInstance.Draw(const bindPart:TModelMaterialBinder);
var
  part:TModelDrawPart;
  state:TTransformState;
  placement:TMat4d;
  nodeIndex,partIndex:integer;
  data:TAemStaticData;
  gpuMesh:TGpuMesh;
begin
  Assert(length(fAsset.fGpuMeshes)>0,'Upload the model asset before drawing');
  Assert((gfx<>nil) and (renderDevice<>nil) and (transformationAPI<>nil),
    'Model draw requires initialized graphics');

  UploadPose;
  data:=fAsset.fData;
  placement:=fTransform.ToMat4d;
  state:=transformationAPI.SaveState;
  try
    for nodeIndex in data.levels[fLOD].nodes do begin
      part.nodeIndex:=nodeIndex;
      part.meshIndex:=data.nodes[nodeIndex].meshIndex;
      gpuMesh:=fAsset.fGpuMeshes[part.meshIndex];
      if (length(fGpu)>0) and (fGpu[part.meshIndex]<>nil) then gpuMesh:=fGpu[part.meshIndex];
      transformationAPI.SetObj(data.nodes[nodeIndex].meshToAsset*placement);
      for partIndex:=0 to high(data.meshes[part.meshIndex].bindings) do begin
        part.partIndex:=partIndex;
        part.bindingIndex:=data.meshes[part.meshIndex].bindings[partIndex];
        part.slotIndex:=data.bindings[part.bindingIndex].slotIndex;
        if not Assigned(bindPart) or bindPart(part) then
          gpuMesh.DrawSection(partIndex); // an AEM part is a TMesh section
      end;
    end;
  finally
    transformationAPI.RestoreState(state);
  end;
end;

end.
