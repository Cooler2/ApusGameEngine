// Shared assets and placements for experimental static AEM models.
// Copyright (C) 2026 Apus Software. Distributed under the BSD-3 license.
unit Apus.Engine.Model;
interface
uses Apus.Core, Apus.Geom3D, Apus.Engine.AEMLoader, Apus.Engine.GpuMesh,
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

    // Upload once on the graphics thread with an active context. Free the asset
    // on that thread before the graphics resources are torn down.
    procedure Upload;
  end;

  // One placement of a borrowed asset. Free instances before freeing their asset.
  TModelInstance=class
  private
    fAsset:TModelAsset;
    fTransform:TMat4;
    fLOD:integer;
  public
    constructor Create(aAsset:TModelAsset);
    procedure SetTransform(const value:TMat4);
    procedure SetLOD(value:integer);

    property Transform:TMat4 read fTransform write SetTransform;
    property LOD:integer read fLOD write SetLOD;

    // Draw with the current view and base. A nil binder uses the caller's material.
    procedure Draw(const bindPart:TModelMaterialBinder);
  end;

  // Prepared resources for one AEM material binding. Either texture may be nil.
  TModelMaterialBinding=record
    material:TModelMaterial;
    colorMap,normalMap:TTexture;
  end;

  // Holds strong texture references for one asset. Share it between its instances.
  TModelStockMaterials=class
  private
    fBindings:array of TModelMaterialBinding;
  public
    // Copy bindings indexed by TModelDrawPart.bindingIndex and retain their textures.
    // Supply one entry per asset binding and use textures that support TTexture.AddRef.
    // The constructor performs no file I/O or GL calls.
    constructor Create(const bindings:array of TModelMaterialBinding);
    // Read the asset texture hints through the VFS and prepare their textures synchronously.
    // Call after graphics initialization. Use UploadTextures to upload them before drawing.
    class function LoadFromFiles(asset:TModelAsset):TModelStockMaterials; static;
    // Release the retained textures on the graphics thread before teardown.
    destructor Destroy; override;
    // Make all prepared textures resident with a current graphics context.
    procedure UploadTextures;
    // Select UsePBR and prepare the textures before drawing. Returns true for every part.
    // Sets DrawAll for two-sided parts and DrawCCW otherwise. The caller selects
    // its preferred culling mode after the batch.
    function BindPart(const part:TModelDrawPart):boolean;
  end;

implementation
uses Math, Apus.Strings, Apus.Files, Apus.Log, Apus.Engine.API,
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

procedure ReleaseBindingTextures(var bindings:array of TModelMaterialBinding);
var
  i:integer;
begin
  for i:=0 to high(bindings) do begin
    FreeImage(bindings[i].colorMap);
    FreeImage(bindings[i].normalMap);
  end;
end;

constructor TModelStockMaterials.Create(const bindings:array of TModelMaterialBinding);
var
  i:integer;
begin
  inherited Create;
  SetLength(fBindings,length(bindings));
  for i:=0 to high(bindings) do begin
    fBindings[i].material:=bindings[i].material;
    fBindings[i].colorMap:=bindings[i].colorMap.AddRef;
    fBindings[i].normalMap:=bindings[i].normalMap.AddRef;
  end;
end;

class function TModelStockMaterials.LoadFromFiles(asset:TModelAsset):TModelStockMaterials;
var
  bindings:array of TModelMaterialBinding;
  i:integer;
  folder,path:String8;
begin
  folder:=Files.GetPath(asset.SourcePath);
  SetLength(bindings,asset.MaterialBindingCount);
  try
    for i:=0 to high(bindings) do begin
      bindings[i].material:=asset.Material(i);
      if bindings[i].material.alphaMode=TModelAlphaMode.Blend then begin
        Log.Warn('AEM %s binding %d uses Blend. Stock materials draw it as Cutout.',
          [asset.SourcePath,i]);
        bindings[i].material.alphaMode:=TModelAlphaMode.Cutout;
      end;
      if asset.TextureHint(i,'opacity')<>'' then
        Log.Warn('AEM %s binding %d has a separate opacity map. Pack it into the color map alpha for stock materials.',
          [asset.SourcePath,i]);
      path:=asset.TextureHint(i,'color');
      if path='' then path:=asset.TextureHint(i,'basecolor'); // AEM 0.0
      if path<>'' then
        bindings[i].colorMap:=Apus.Engine.ImageTools.LoadImageFromFile(folder+path,
          liffTexture or liffMipMaps or liffSRGB or liffNoFail);
      path:=asset.TextureHint(i,'normal');
      if path<>'' then
        bindings[i].normalMap:=Apus.Engine.ImageTools.LoadImageFromFile(folder+path,
          liffTexture or liffMipMaps or liffNoAtlas or liffNoFail);
    end;
    result:=TModelStockMaterials.Create(bindings);
  finally
    ReleaseBindingTextures(bindings);
  end;
end;

destructor TModelStockMaterials.Destroy;
begin
  ReleaseBindingTextures(fBindings);
  inherited;
end;

procedure TModelStockMaterials.UploadTextures;
var
  i:integer;
begin
  Assert(gfx<>nil,'Model texture upload requires initialized graphics');
  for i:=0 to high(fBindings) do begin
    gfx.resMan.MakeOnline(fBindings[i].colorMap);
    gfx.resMan.MakeOnline(fBindings[i].normalMap);
  end;
end;

function TModelStockMaterials.BindPart(const part:TModelDrawPart):boolean;
var
  binding:^TModelMaterialBinding;
begin
  Assert((part.bindingIndex>=0) and (part.bindingIndex<Length(fBindings)),
    'Binding index does not belong to this stock material set');
  binding:=@fBindings[part.bindingIndex];
  shader.Material(binding^.material,binding^.colorMap,binding^.normalMap);
  if binding^.material.doubleSided then gfx.SetCullMode(TCullMode.DrawAll)
    else gfx.SetCullMode(TCullMode.DrawCCW);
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

constructor TModelInstance.Create(aAsset:TModelAsset);
begin
  inherited Create;
  Assert(aAsset<>nil,'Model instance requires an asset');
  fAsset:=aAsset;
  fTransform:=identMat4;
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

  data:=fAsset.fData;
  placement:=fTransform.ToMat4d;
  state:=transformationAPI.SaveState;
  try
    for nodeIndex in data.levels[fLOD].nodes do begin
      part.nodeIndex:=nodeIndex;
      part.meshIndex:=data.nodes[nodeIndex].meshIndex;
      gpuMesh:=fAsset.fGpuMeshes[part.meshIndex];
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
