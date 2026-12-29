// ShadersAPI implementation for OpenGL
//
// Copyright (C) 2021 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

{$I defines.inc}
unit Apus.Engine.ShadersGL;
interface
uses Apus.Core, Apus.Engine.Types, Apus.Engine.GpuLayout,
  {$IFDEF GLDESKTOP}dglOpenGL,{$ENDIF}
  {$IFDEF GLES}dglOpenGLES,{$ENDIF}
  // dglOpenGL pulls X11's Window/window symbols on Linux. Keep it before
  // Apus.Engine.API so the engine threadvar window remains the short name.
  Apus.Engine.API,
  Apus.Engine.Graphics,
  Apus.Engine.ResManGL,
  Apus.Lib,
  Apus.Strings;

type
 TGLShaderHandle=integer;

 TTexFactors=array[0..2] of single;
 TTexMode=packed record
  case integer of
  0:( mode:cardinal; );
  1:(
    stage:array[0..2] of byte;
    lighting:byte;
    factor:TTexFactors; // uniform values, outside the mode word used as a shader key
    );
 end;

 // One binding for all PBR materials in a pass. Arrays upload as contiguous uniforms.
 TGLShadowState=record
  count:integer;
  textures:array[0..MAX_SHADOW_CASCADES-1] of TTexture;
  matrices:array[0..MAX_SHADOW_CASCADES-1] of TMat4;
  params:array[0..MAX_SHADOW_CASCADES-1] of TVec3; // PCF radius, transition width, comparison bias
 end;

 // Compiled OpenGL shader program instance.
 // Stores uniform locations and per-program state caches.
 TGLShader=class(TShader)
  handle:TGLShaderHandle;
  texMode:cardinal; // the whole encoded mode word (TTexMode.mode)
  uMVP:integer;   // MVP matrix (named "MVP")
  uModelMat:integer; // model matrix as-is (named "ModelMatrix")
  uNormalMat:integer; // normal matrix = inverse-transpose of model 3x3, for transforming normals (named "NormalMatrix")
  uShadowMapMat,uShadowParams:integer;
  uTexShadowMap:array[0..MAX_SHADOW_CASCADES-1] of integer;
  shadowRevision:integer;
  uTex:array[0..15] of integer; // texture samplers (named "tex0".."texN")
  uLightDir,uLightColor,uAmbientColor:integer;
  uMaterialColor:integer; // material tint (named "materialColor", mesh shaders only)
  uModelColorMap,uBaseColor,uPBRParams,uEmission,uCameraPos,uUseCoverage:integer;
  pbr:boolean;
  uNormalMap:integer;      // normalMap sampler (TEX_UNIT_NORMALMAP, mesh shaders with LIGHT_NORMALMAP)
  uNormalStrength:integer; // normalStrength float (scales XY of the sampled tangent-space normal)
  uTexFactors:integer;
  texFactors:TTexFactors; // last values uploaded to this program
  uAlphaCut:integer; // discard threshold (named "alphaCut"): fragments with lower alpha are dropped
  alphaCut:single;   // value last uploaded to uAlphaCut
  vSrc,fSrc:String8; // shader source code
  isCustom:boolean;
  matrixRevision:integer; // used to determine if matrix uniforms should be updated
  uObject:integer; // object origin (xyz) and seed (w) for customized PBR programs (named "engObject")
  uViewProj:integer; // world to clip space for programs with WorldVertex (named "engViewProj")
  customId:integer; // TShaderCustomization.id of a customized PBR program, 0 - stock
  customUniforms:Strings8; // active uniforms declared by the customization
  constructor Create(h:TGLShaderHandle);
  destructor Destroy; override;
  procedure LocatePBRUniforms(shadowCount:integer); // PBR programs name the stock uniforms with the "eng" prefix
  procedure CollectCustomUniforms;
  procedure SetUniform(name:String8;value:integer); overload; override;
  procedure SetUniform(name:String8;value:single); overload; override;
  procedure SetUniform(name:String8;const value:TVec2); overload; override;
  procedure SetUniform(name:String8;const value:TVec3); overload; override;
  procedure SetUniform(name:String8;const value:TMat4d); overload; override;
  procedure SetUniform(name:String8;const value:TMat4); overload; override;
  procedure SetUniform(name:String8;const value:TQuat); overload; override;
  procedure SetUniform(uniLoc:integer;const value:TVec3); overload;
  function UniformLocation(const name:String8):integer; override;
  procedure SetUniformVec4Array(location:integer;values:PSingle;count:integer); override;
  procedure UpdateMatrices(revision:integer);
  procedure UpdateShadows(revision:integer;const shadows:TGLShadowState);
 end;

 // Shader subsystem singleton for the engine.
 // Selects/builds programs, tracks active textures/lights, and applies uniforms.
 TGLShadersAPI=class(TInterfacedObject,IShader)
  constructor Create;
  destructor Destroy; override;
  procedure ReleaseThreadShaders; // while this thread's GL context is current
  function Build(vSrc,fSrc:String8;extra:string8=''):TShader; overload;
  function Load(filename:String8;extra:String8=''):TShader;

  // Use custom shader
  procedure UseCustom(shader:TShader);
  procedure UseCustomized(colorCalc:String8;numTextures:integer=1);
  // Switch back to a built-in shader
  procedure Reset;
  // Set uniform value
  procedure SetUniform(name:String8;value:integer); overload;
  procedure SetUniform(name:String8;value:single); overload;
  procedure SetUniform(name:String8;const value:TVec2); overload;
  procedure SetUniform(name:String8;const value:TVec3); overload;
  procedure SetUniform(name:String8;const value:TQuat); overload;
  procedure SetUniform(name:String8;const value:TMat4d); overload;
  procedure SetUniform(name:String8;const value:TMat4); overload;

  // Default shader settings
  // ----
  // Set texture stage mode (for default shader)
  procedure TexMode(stage:byte;colorMode:TTexBlendingMode=tblModulate2X;alphaMode:TTexBlendingMode=tblModulate;
     filter:TTexFilter=TTexFilter.fltUndefined;intFactor:single=0.0);
  // Restore default texturing mode: one stage with Modulate2X mode for color and Modulate mode for alpha
  procedure DefaultTexMode;
  // Upload texture to the Video RAM and make it active for the specified stage
  // (usually you don't need to call this manually unless you're using a custom shader)
  procedure UseTexture(tex:TTexture;stage:integer=0); overload;
  procedure UseTexture(tex:TTexture;uniformName:string8;stage:integer=0); overload; // use custom sampler name
  // Drop the calling thread's references to a texture that is being freed
  procedure ForgetTexture(tex:TTexture);

  // Set ambient light
  procedure AmbientLight(color:cardinal); overload;
  procedure AmbientLight(const color:TVec3); overload;
  // Set directional light (set power<=0 to disable)
  procedure DirectLight(direction:TVec3;power:single;color:cardinal); overload;
  procedure DirectLight(direction:TVec3;power:single;const color:TVec3); overload;
  // Set point light source (set power<=0 to disable)
  procedure PointLight(position:TVec3d;power:single;color:cardinal);
  // Disable lighting
  procedure LightOff;
  // Bind a tangent-space normal map for subsequent GPU-mesh draw calls.
  procedure NormalMap(tex:TTexture;strength:single=1.0);
  procedure NormalMapOff;

  // Define material properties
  procedure UsePBR; overload;
  procedure UsePBR(custom:TShaderCustomization); overload;
  procedure UseSimple;
  function IsPBR:boolean;
  procedure Material(color:cardinal); overload;
  procedure Material(color:cardinal;shininess:single); overload;
  procedure Material(const material:TModelMaterial; colorMap:TTexture=nil;
    normalMap:TTexture=nil;normalStrength:single=1.0); overload;

  procedure Shadow(mode:TShadowMapMode;shadowMap:TTexture=nil;depthBias:single=0.002);
  procedure UseShadowMap(shadowMap:TTexture;const lightViewProjection:TMat4d;
    depthBias:single=0.002);
  procedure UseShadowCascades(const cascades:array of TShadowCascade;
    blendWidth:single=0.2;fadeWidth:single=0.1);

 procedure Apply(vertexLayout:TVertexLayout);
  procedure ApplyMeshLayout(layout:TGpuLayout);
  procedure BeginDebugDraw;
  procedure EndDebugDraw;
  // Diagnostics reported by this thread (missing inputs or uniforms of customizations), each once
  function ReportedIssues:Strings8;
 private
  class threadvar
   curTextures:array[0..TEX_UNIT_SCRATCH-1] of TTexture; // user stages, then engine units (see ResManGL)
   curTexChanged:cardinal; // bitmask of changed textures
   texEpoch:integer; // textureEpoch the bound part of curTextures is valid for

   curTexMode:TTexMode; // encoded shader mode requested by the client code
   stockTexMode:TTexMode; // saved while a customized program owns the mode word
   actualTexMode:TTexMode; // actual shader mode
   actualVertexLayout:cardinal; // vertex layout for the current shader

   // Ambient light
   ambientLightColor:cardinal;
   ambientLightModified:boolean;
   pbrAmbientColor:TVec3;

   // Current direct light
   directLightDir:TVec3; //< direction * power
   directLightColor:cardinal;
   directLightModified:boolean;
   pbrLightDir,pbrLightColor:TVec3;

   // Current point light
   pointLightPos:TVec3;
   pointLightColor:TVec3; // light color multiplied by power
   pointLightModified:boolean;

   // Current material tint (mesh shaders only)
   materialColor:cardinal;
   materialModified:boolean;
   meshPBR:boolean;
   pbrMaterial:TModelMaterial;
   pbrMaterialModified:boolean;
   pbrColorMap,pbrNormalMap:TTexture;
   pbrNormalStrength:single;

   // Normal map state (mesh shaders with LIGHT_NORMALMAP)
   normalMapTex:TTexture;
   normalStrength:single;
   normalMapModified:boolean;

   activeShader:TGLShader; // current OpenGL shader
   isCustom:boolean;

   matrixRevision:integer; // increments when shader matrices change
   capturedLightViewProjection:TMat4d;
   shadows:TGLShadowState;
   shadowRevision:integer; // independent of object and camera transforms

   // Pending uniforms (for customized shader)
   custUniforms:Strings8;
   pbrCustom:TShaderCustomization; // customization of the stock PBR (UsePBR(custom)), nil - stock
   custDirty:boolean; // custUniforms changed since they were uploaded
   issueLog:Strings8; // see ReportedIssues
   customized:Strings8; // source IDs are local to the thread's shader caches
   threadStateReady:boolean;
   shaderCache:TSimpleHash;
   shaderCacheReady:boolean;
   meshShaderCache:TSimpleHash; // R-19: stock mesh shaders keyed by (layout.id,texMode)
   meshShaderCacheReady:boolean;
   debugState:record
    active:boolean;
    mode:TTexMode;
    textures:array[0..TEX_UNIT_SCRATCH-1] of TTexture;
    pending:cardinal;
    epoch:integer;
    customShader:TGLShader;
    uniforms:Strings8;
    meshPBR:boolean;
    pbrCustom:TShaderCustomization;
    ambientColor,directColor,tint:cardinal;
    directDir,linearAmbient,linearDir,linearDirect:TVec3;
   end;


  // Switch to the specified shader and upload matrices (if applicable)
  procedure ActivateShader(shader:TShader);
  // Get/create shader for current render settings
  function GetShaderFor:TGLShader;
  function CreateShaderFor:TGLShader;
  function GetMeshShaderFor(layout:TGpuLayout):TGLShader;
  function CreateMeshShaderFor(layout:TGpuLayout):TGLShader;
  function PBRVariant(layout:TGpuLayout):cardinal;
  function PBRCustomization(layout:TGpuLayout;depth:boolean):TShaderCustomization;
  function IsPBRCustomized:boolean;
  procedure ReportIssue(const msg:String8);
  procedure CheckCustomUniforms;
  function CreatePBRShader(layout:TGpuLayout;variant:cardinal):TGLShader;
  // Upload matrices/textures/lights to the active shader (shared Apply tail)
  procedure ApplyShaderState(shaderChanged:boolean);
  procedure CheckTextureEpoch; inline;
  // Request a texture for a unit (user stage or engine unit); bound by ApplyShaderState
  procedure UseUnit(tex:TTexture;texUnit:integer);
  // Sampler uniform of the active shader that reads the unit, -1 if none
  function SamplerLocation(texUnit:integer):integer;
  function IsCustomized:boolean;
  procedure SetLightFlags(flags:byte;enabled:boolean);
  procedure EnsureThreadState;
  procedure CustomizedUniform(name:string8;valueType:AnsiChar;const value);
  procedure ApplyCustomizedUniforms;
 end;

var
 shadersAPI:TGLShadersAPI;

implementation
uses
  SysUtils,
  StrUtils,
  Apus.Colors,
  Apus.Images,
  Apus.Geom3D,
  Apus.Engine.OpenGL,
  Apus.Engine.Resources,
  Apus.Engine.Window
  {$IFDEF MSWINDOWS},Windows{$ENDIF};

const
 {$I glsl_preamble.inc}
 // Flags for the lighting mode
 LIGHT_AMBIENT_ON = 1;
 LIGHT_DIRECT_ON  = 2;
 LIGHT_POINT_ON   = 4;
 LIGHT_NORMALMAP  = 8;  // normal-map branch enabled (mesh shaders, requires Tangent layout slot)
 LIGHT_SPECULAR   = 16; // add specular calculation
 LIGHT_SHADOWMAP  = 32; // use shadowmap for light calculations (use ambient light only for pixels in shadow)
 LIGHT_DEPTHPASS  = 64; // use empty shader for rendering into a depth texture
 LIGHT_CUSTOMIZED = 128; // customized color calculation (low 4 bits contain index of customized shader code)
 PBR_COLOR_MAP = 1;
 PBR_VERTEX_COLOR = 2;
 PBR_NORMAL_MAP = 4;
 PBR_CUTOUT = 8;
 PBR_DOUBLE_SIDED = 16;
 PBR_DIRECT = 32;
 PBR_DEPTH = 128;
 PBR_SHADOW_SHIFT = 8; // bits 8..9: number of shadow maps (0..3)
 PBR_CUSTOM_SHIFT = 16; // bits 16..30 of a PBR variant: TShaderCustomization.id
 VERTEX_HOOKS:TShaderHooks = [shObjectVertex,shWorldVertex];
 FRAGMENT_HOOKS:TShaderHooks = [shSurface,shCoverage];
 SHADER_KEY_PBR = Low(Int64); // bit 63 separates PBR variants from Simple modes for nonnegative layout IDs

 // Values of the stock shader "alphaCut" uniform
 ALPHA_CUT_DEFAULT = 0.01; // drop transparent fragments: they must not dirty the depth buffer
 ALPHA_CUT_NONE = -1.0;    // write every fragment (blMove replaces the target, transparent pixels included)
 ALPHA_CUT_UNSET = -2.0;   // nothing uploaded yet

procedure SetGLProgramLabel(handle:GLuint;const labelText:String8); inline;
 begin
  {$IFDEF GLES}
  // Core glObjectLabel doesn't exist in ES 3.0; only the GL_KHR_debug extension form does.
  if (handle<>0) and (@glObjectLabelKHR<>nil) and (labelText<>'') then
   glObjectLabelKHR(GL_PROGRAM,handle,length(labelText),@labelText[1]);
  {$ELSE}
  if (handle<>0) and (@glObjectLabel<>nil) and (labelText<>'') then
   glObjectLabel(GL_PROGRAM,handle,length(labelText),@labelText[1]);
  {$ENDIF}
 end;

function ShortProgramLabel(const labelText:String8;handle:GLuint):String8; inline;
 begin
  if labelText<>'' then
   result:=labelText
  else
   result:='sh'+IntToHex(handle and $FFFF,4);
  if length(result)>12 then
   result:=copy(result,1,12);
 end;

procedure UpdateShaderProgramLabel(shader:TGLShader); inline;
 var
  st:String8;
 begin
  if shader=nil then exit;
  st:=ShortProgramLabel(shader.name,shader.handle);
  SetGLProgramLabel(shader.handle,st);
 end;

{ TGLShader }

procedure SetUniformInternal(shader:TGLShader;name:string8;mode:integer;const value); // inline;
 var
  loc:GLint;
 begin
  loc:=glGetUniformLocation(shader.handle,PAnsiChar(name));
  if (loc<0) then exit;
{  if (loc<0) then begin
   if not shader.isCustom then exit;
   raise EWarning.Create('Uniform "%s" not found in shader %s',[name,shader.Name]);
  end;}
  case mode of
   1:glUniform1i(loc,integer(value));
   2:{if @glProgramUniform1f<>nil then
      glProgramUniform1f(shader.handle,loc,single(value))   /// WHAT FOR?
     else}
      glUniform1f(loc,single(value));
   22:glUniform2fv(loc,1,@value);
   23:glUniform3fv(loc,1,@value);
   24:glUniform4fv(loc,1,@value);
   30:glUniformMatrix4fv(loc,1,GLboolean(GL_FALSE),@value);
   {$IFNDEF GLES}
   31:glUniformMatrix4dv(loc,1,GLboolean(GL_FALSE),@value); // no double-precision uniforms in GLES
   {$ENDIF}
  end;
  CheckForGLError(401);
 end;

procedure TGLShader.SetUniform(name:String8;value:integer);
 begin
  SetUniformInternal(self,name,1,value);
 end;

procedure TGLShader.SetUniform(name:String8;value:single);
 begin
  SetUniformInternal(self,name,2,value);
 end;

procedure TGLShader.SetUniform(name:String8;const value:TVec2);
 begin
  SetUniformInternal(self,name,22,value);
 end;

procedure TGLShader.SetUniform(name:String8;const value:TVec3);
 begin
  SetUniformInternal(self,name,23,value);
 end;

procedure TGLShader.SetUniform(name:String8;const value:TQuat);
 begin
  SetUniformInternal(self,name,24,value);
 end;

procedure TGLShader.SetUniform(uniLoc:integer;const value:TVec3);
 begin
  if uniLoc>=0 then
   glUniform3fv(uniLoc,1,@value);
 end;

function TGLShader.UniformLocation(const name:String8):integer;
 begin
  result:=glGetUniformLocation(handle,PAnsiChar(name));
 end;

// System.PSingle: Winapi.Windows declares its own PSingle, Delphi treats it as another type
procedure TGLShader.SetUniformVec4Array(location:integer;values:System.PSingle;count:integer);
 begin
  if location<0 then exit;
  glUniform4fv(location,count,PGLfloat(values));
  CheckForGLError(402);
 end;

// Stable 0..1 value for an object position (millimetre grid)
function ObjectSeed(x,y,z:double):single;
 var
  ix,iy,iz,h:int64;
 begin
  ix:=Round(x*1000) and $FFFFFFFF;
  iy:=Round(y*1000) and $FFFFFFFF;
  iz:=Round(z*1000) and $FFFFFFFF;
  h:=((ix*73856093) xor (iy*19349663) xor (iz*83492791)) and $FFFFFFFF;
  h:=h xor (h shr 15);
  h:=(h*$2C1B3C6D) and $FFFFFFFF;
  h:=h xor (h shr 12);
  result:=(h and $FFFFFF)/16777216;
 end;

procedure TGLShader.UpdateShadows(revision:integer;const shadows:TGLShadowState);
 begin
  shadowRevision:=revision;
  if (uShadowMapMat>=0) and (shadows.count>0) then begin
   if pbr then begin
    glUniformMatrix4fv(uShadowMapMat,shadows.count,GLboolean(GL_FALSE),@shadows.matrices[0]);
    glUniform3fv(uShadowParams,shadows.count,@shadows.params[0]);
   end else
    glUniformMatrix4fv(uShadowMapMat,1,GLboolean(GL_FALSE),@shadows.matrices[0]);
  end;
 end;

procedure TGLShader.UpdateMatrices(revision:integer);
 var
  mat:TMat4;
  nrm:TMat3;
  m3:TMat3d;
  m4:TMat4d;
 begin
  matrixRevision:=revision;
  if uMVP>=0 then begin
   mat.Init(transformationAPI.MVP);
   glUniformMatrix4fv(uMVP,1,GLboolean(GL_FALSE),@mat);
  end;
  if uModelMat>=0 then begin
   mat.Init(transformationAPI.objMatrix);
   glUniformMatrix4fv(uModelMat,1,GLboolean(GL_FALSE),@mat);
  end;
  if uNormalMat>=0 then begin
   // Normal matrix = inverse-transpose of the model 3x3.
   // A normal is a covector: it must transform by (M^-1)^T, not by M, to stay
   // perpendicular to the transformed surface. For pure rotation (M^-1)^T=M, and for
   // uniform scale they differ only by a scalar that normalize() in the shader cancels -
   // so mat3(ModelMatrix) is fine in those cases. They diverge only under non-uniform
   // scale or shear, where the error is directional and normalize() can't fix it.
   // NB: tangents/bitangents are real directions - transform those by mat3(ModelMatrix).
   m3:=transformationAPI.objMatrix.ToMat3;
   m3.Invert;
   m3.Transpose;
   nrm.Init(m3);
   glUniformMatrix3fv(uNormalMat,1,GLboolean(GL_FALSE),@nrm);
  end;
  if uObject>=0 then begin
   m4:=transformationAPI.objMatrix;
   glUniform4f(uObject,m4[3,0],m4[3,1],m4[3,2],ObjectSeed(m4[3,0],m4[3,1],m4[3,2]));
  end;
  if uViewProj>=0 then begin
   m4:=transformationAPI.viewMatrix*transformationAPI.projMatrix;
   mat.Init(m4);
   glUniformMatrix4fv(uViewProj,1,GLboolean(GL_FALSE),@mat);
  end;
 end;

procedure TGLShader.SetUniform(name:String8;const value:TMat4);
 begin
  SetUniformInternal(self,name,30,value);
 end;

procedure TGLShader.SetUniform(name:String8;const value:TMat4d);
 var
  m:TMat4;
 begin
  m.Init(value); // convert double to float
  SetUniformInternal(self,name,30,m);
 end;

constructor TGLShader.Create(h:TGLShaderHandle);
 var
  i:integer;
  st:string8;
 begin
  inherited Create;
  isCustom:=true;
  // predefined uniforms
  uMVP:=glGetUniformLocation(h,'MVP');
  uModelMat:=glGetUniformLocation(h,'ModelMatrix');
  uNormalMat:=glGetUniformLocation(h,'NormalMatrix');
  uShadowMapMat:=glGetUniformLocation(h,'ShadowMapMatrix');
  for i:=0 to high(uTex) do
   uTex[i]:=-1;
  for i:=0 to 7 do begin
   st:='tex'+inttostr(i);
   uTex[i]:=glGetUniformLocation(h,PAnsiChar(st));
  end;
  uTexShadowMap[0]:=glGetUniformLocation(h,'texShadowMap');
  for i:=1 to high(uTexShadowMap) do uTexShadowMap[i]:=-1;
  uShadowParams:=-1;
  uLightDir:=glGetUniformLocation(h,'lightDir');
  uModelColorMap:=glGetUniformLocation(h,'modelColorMap');
  uBaseColor:=glGetUniformLocation(h,'baseColor');
  uPBRParams:=glGetUniformLocation(h,'pbrParams');
  uEmission:=glGetUniformLocation(h,'emission');
  uCameraPos:=glGetUniformLocation(h,'cameraPos');
  uUseCoverage:=glGetUniformLocation(h,'useCoverage');
  uLightColor:=glGetUniformLocation(h,'lightColor');
  uAmbientColor:=glGetUniformLocation(h,'ambientColor');
  uMaterialColor:=glGetUniformLocation(h,'materialColor');
  uNormalMap:=glGetUniformLocation(h,'normalMap');
  uNormalStrength:=glGetUniformLocation(h,'normalStrength');
  uTexFactors:=-1;
  uAlphaCut:=glGetUniformLocation(h,'alphaCut');
  alphaCut:=ALPHA_CUT_UNSET;
  uObject:=-1;
  uViewProj:=-1;
  handle:=h; // accept ownership only after initialization succeeds
 end;

procedure TGLShader.LocatePBRUniforms(shadowCount:integer);
 var
  i:integer;
  samplerName:String8;
 begin
  for i:=0 to shadowCount-1 do begin
   samplerName:='engShadowMap['+Conv.ToStr(i)+']';
   uTexShadowMap[i]:=glGetUniformLocation(handle,PAnsiChar(samplerName));
  end;
  uShadowMapMat:=glGetUniformLocation(handle,'engShadowMatrix[0]');
  uShadowParams:=glGetUniformLocation(handle,'engShadowParams[0]');
  uLightDir:=glGetUniformLocation(handle,'engLightDir');
  uLightColor:=glGetUniformLocation(handle,'engLightColor');
  uAmbientColor:=glGetUniformLocation(handle,'engAmbientColor');
  uModelColorMap:=glGetUniformLocation(handle,'engColorMap');
  uBaseColor:=glGetUniformLocation(handle,'engBaseColor');
  uPBRParams:=glGetUniformLocation(handle,'engPbrParams');
  uEmission:=glGetUniformLocation(handle,'engEmission');
  uCameraPos:=glGetUniformLocation(handle,'engCameraPos');
  uUseCoverage:=glGetUniformLocation(handle,'engUseCoverage');
  uNormalMap:=glGetUniformLocation(handle,'engNormalMap');
  uNormalStrength:=glGetUniformLocation(handle,'engNormalStrength');
  uObject:=glGetUniformLocation(handle,'engObject');
  uViewProj:=glGetUniformLocation(handle,'engViewProj');
  uMaterialColor:=-1;
  uAlphaCut:=-1;
 end;

// Active uniforms that are not the engine's: declared by the customization
procedure TGLShader.CollectCustomUniforms;
 const
  STOCK_NAMES:array[0..3] of String8=('MVP','ModelMatrix','NormalMatrix','ShadowMapMatrix');
 var
  count,i,k:integer;
  len:GLsizei;
  size:GLint;
  uType:GLenum;
  buf:array[0..255] of AnsiChar;
  st:String8;
  stock:boolean;
 begin
  customUniforms:=nil;
  count:=0;
  glGetProgramiv(handle,GL_ACTIVE_UNIFORMS,@count);
  for i:=0 to count-1 do begin
   len:=0;
   glGetActiveUniform(handle,i,length(buf),{$IFDEF GLES}@{$ENDIF}len,{$IFDEF GLES}@{$ENDIF}size,
     {$IFDEF GLES}@{$ENDIF}uType,@buf[0]);
   SetString(st,PAnsiChar(@buf[0]),len);
   k:=pos('[',st);
   if k>0 then SetLength(st,k-1); // arrays are reported as "name[0]"
   if (st='') or st.StartsWith('eng') or st.StartsWith('gl_') then continue;
   stock:=false;
   for k:=0 to high(STOCK_NAMES) do
    if st=STOCK_NAMES[k] then stock:=true;
   for k:=0 to 7 do // "texN" is bound by UseTexture(tex,N), like in other programs
    if st='tex'+Conv.ToStr(k) then stock:=true;
   if not stock then customUniforms.Add(st);
  end;
 end;

destructor TGLShader.Destroy;
 begin
  if TGLShadersAPI.activeShader=self then begin
   TGLShadersAPI.activeShader:=nil;
   glUseProgram(0);
  end;
  if handle<>0 then begin
   glDeleteProgram(handle);
   TrackGLResource(grProgram,-1);
  end;
  inherited;
 end;

{ TGLShadersAPI }

procedure AddLine(var st:String8;const line:String8='';condition:boolean=true);
 begin
  if condition then st:=st+line+#13#10;
 end;

procedure AddShaderPreamble(var st:String8;fragment:boolean);
 begin
  if fragment then st:=st+GLSL_FRAGMENT_HEADER
   else st:=st+GLSL_VERTEX_HEADER;
 end;

// useTable=false (2D painter / legacy mesh): attribute locations are assigned
// sequentially (position=0, then each present attribute +1) and the binder
// (SetupAttributes) must enable the same contiguous prefix.
// useTable=true (R-19 TGpuMesh): locations come from the stable semantic table
// (MeshSemanticLocation), so they are SPARSE and stable regardless of which
// attributes are present; the binder (BindMeshLayout) enables exactly those.
function BuildVertexShader(notes:String8;hasColor,hasNormal,hasUV:boolean;lighting:cardinal;
   useTable:boolean=false;hasTangent:boolean=false;hasUV2:boolean=false;
   pbr:boolean=false;worldPosition:boolean=false):String8;
 var
  ch:AnsiChar;
  depthPass,shadowMap:boolean;
  function Loc(seq:AnsiChar;tableLoc:integer):String8;
   begin
    if useTable then result:=Conv.ToStr(tableLoc)
     else result:=seq;
   end;
 begin
  depthPass:=Bits.HasAll(lighting,LIGHT_DEPTHPASS);
  if depthPass then begin
   hasNormal:=false; hasColor:=false; hasUV:=false; hasUV2:=false;
  end;
  shadowMap:=Bits.HasAll(lighting,LIGHT_SHADOWMAP);
  // Now build shader source
  AddShaderPreamble(result,false);
  AddLine(result,'// '+notes);
  AddLine(result,'uniform mat4 MVP;');
  AddLine(result,'uniform mat4 ModelMatrix;',shadowMap or hasTangent or worldPosition);
  AddLine(result,'uniform mat3 NormalMatrix;',hasNormal);
  AddLine(result,'uniform mat4 ShadowMapMatrix;',shadowMap);
  AddLine(result,'layout (location='+Loc('0',LOC_POSITION)+') in vec3 position;');
  ch:='0';
  if hasNormal then begin
   inc(ch);
   AddLine(result,'layout (location='+Loc(ch,LOC_NORMAL)+') in vec3 normal;');
   AddLine(result,'out vec3 vNormal;');
  end;
  if hasColor then begin
   inc(ch);
   AddLine(result,'layout (location='+Loc(ch,LOC_COLOR0)+') in vec4 color;');
   AddLine(result,'out vec4 vColor;');
  end;
  if hasUV then begin
   inc(ch);
   AddLine(result,'layout (location='+Loc(ch,LOC_TEXCOORD0)+') in vec2 texCoord;');
   AddLine(result,'out vec2 vTexCoord;');
  end;
  if hasUV2 then begin
   inc(ch);
   AddLine(result,'layout (location='+Loc(ch,LOC_TEXCOORD1)+') in vec2 texCoord2;');
   AddLine(result,'out vec2 vTexCoord2;');
  end;
  if hasTangent then begin // only emitted for mesh shaders (useTable=true)
   AddLine(result,'layout (location='+Conv.ToStr(LOC_TANGENT)+') in vec4 tangent;');
   AddLine(result,'out vec4 vTangent;');
  end;
  AddLine(result,'out vec3 vLightPos;',shadowMap);
  AddLine(result,'out vec3 vWorldPos;',worldPosition);
  if pbr and hasColor then begin
   AddLine(result,'vec3 DecodeSRGB(vec3 c) {');
   AddLine(result,'  return mix(pow((c+0.055)/1.055,vec3(2.4)),c/12.92,step(c,vec3(0.04045)));');
   AddLine(result,'}');
  end;

  AddLine(result);
  AddLine(result,'void main(void)');
  AddLine(result,' {');
  AddLine(result,'   gl_Position = MVP*vec4(position,1.0);');
  AddLine(result,'   vNormal = NormalMatrix*normal;',hasNormal); // inverse-transpose model 3x3 (not mat3(ModelMatrix)) - correct under non-uniform scale; see UpdateMatrices
  AddLine(result,'   vColor = color;',hasColor and not pbr);
  AddLine(result,'   vColor = vec4(DecodeSRGB(color.bgr),color.a);',hasColor and pbr);
  AddLine(result,'   vTexCoord = texCoord;',hasUV);
  AddLine(result,'   vTexCoord2 = texCoord2;',hasUV2);
  AddLine(result,'   vTangent = vec4(mat3(ModelMatrix)*tangent.xyz,tangent.w);',hasTangent); // tangents are real directions: transform by M, not M^-T
  AddLine(result,'   vLightPos = vec3(ShadowMapMatrix * ModelMatrix * vec4(position,1.0));',shadowMap);
  AddLine(result,'   vWorldPos = vec3(ModelMatrix*vec4(position,1.0));',worldPosition);
  AddLine(result,'}');
 end;

procedure AddNormalMapping(var source:String8;const mapName:String8='normalMap';
  const strengthName:String8='normalStrength');
 begin
  // T follows +U, B=cross(T,N)*handedness follows +V.
  AddLine(source,'   vec3 nmT = normalize(vTangent.xyz-normal*dot(normal,vTangent.xyz));');
  AddLine(source,'   vec3 nmB = cross(nmT,normal)*vTangent.w;');
  AddLine(source,'   vec3 nmS = texture('+mapName+',vTexCoord).rgb*2.0-1.0;');
  AddLine(source,'   nmS.xy *= '+strengthName+';');
  AddLine(source,'   normal = normalize(nmT*nmS.x+nmB*nmS.y+normal*nmS.z);');
 end;

function BuildFragmentShader(notes:String8;hasColor,hasNormal,hasUV,hasMaterial:boolean;texMode:TTexMode;hasNormalMap:boolean=false;hasUV2:boolean=false):String8;
 var
  i:integer;
  m,colorMode,alphaMode:byte;
  shadowMap,lighting,customized:boolean;
  custUniforms,custCode:string8;
 begin
  customized:=Bits.HasAll(texMode.lighting,LIGHT_CUSTOMIZED);
  if customized then begin
   custCode:=shadersAPI.customized[texMode.lighting and $F];
   i:=pos(#0,custCode);
   if i>0 then begin
    custUniforms:=copy(custCode,1,i-1);
    custCode:=copy(custCode,i+1,length(custCode));
   end;
  end;
  lighting:=Bits.HasAll(texMode.lighting,LIGHT_AMBIENT_ON+LIGHT_DIRECT_ON) and not customized;
  shadowMap:=Bits.HasAll(texMode.lighting,LIGHT_SHADOWMAP) and not customized;

  AddShaderPreamble(result,true);
  if customized then notes:='[Customized] '+notes;
  AddLine(result,'// '+notes);
  if Bits.HasAll(texMode.lighting,LIGHT_DEPTHPASS) then begin
   AddLine(result,'void main(void) {} ');
   exit;
  end;
  AddLine(result,'uniform sampler2D tex0;');
  if not customized then begin
   AddLine(result,'uniform sampler2D tex1;',texMode.stage[1]>0);
   AddLine(result,'uniform sampler2D tex2;',texMode.stage[2]>0);
  end else
   for i:=1 to texMode.stage[2]-1 do
    AddLine(result,'uniform sampler2D tex'+inttostr(i)+';');
  AddLine(result,'uniform sampler2DShadow texShadowMap;',shadowMap);
  AddLine(result,'uniform vec3 texFactors;',not customized);
  AddLine(result,'uniform float alphaCut;');
  AddLine(result,'uniform vec3 ambientColor;',Bits.HasAll(texMode.lighting,LIGHT_AMBIENT_ON));
  if Bits.HasAll(texMode.lighting,LIGHT_DIRECT_ON) then begin
   AddLine(result,'uniform vec3 lightDir;');
   AddLine(result,'uniform vec3 lightColor;');
  end;
  AddLine(result,'uniform vec3 materialColor;',hasMaterial);
  AddLine(result,'uniform sampler2D normalMap;',hasNormalMap);
  AddLine(result,'uniform float normalStrength;',hasNormalMap);
  if customized then
   AddLine(result,custUniforms);
  AddLine(result,'in vec3 vNormal;',hasNormal);
  AddLine(result,'in vec4 vColor;',hasColor);
  AddLine(result,'in vec2 vTexCoord;',hasUV);
  AddLine(result,'in vec2 vTexCoord2;',hasUV2);
  AddLine(result,'in vec4 vTangent;',hasNormalMap);
  AddLine(result,'in vec3 vLightPos;',shadowMap);
  AddLine(result,'out vec4 fragColor;');
  AddLine(result);
  AddLine(result,'void main(void)');
  AddLine(result,'{');
  if customized then begin
   AddLine(result,' '+custCode);
   AddLine(result,'}');
   exit;
  end;
  AddLine(result,'  vec3 c = vColor.bgr;',hasColor);
  AddLine(result,'  float a = vColor.a;',hasColor);
  AddLine(result,'  vec3 c = vec3(1.0,1.0,1.0); float a = 1.0;',not hasColor);
  AddLine(result,'  c = c*materialColor;',hasMaterial);
  AddLine(result,'  float shadow = texture(texShadowMap, vLightPos);',shadowMap);
  AddLine(result,'  vec4 t;');
  if lighting then begin
   AddLine(result,'  float diff = 0.0;');
   AddLine(result,'  if (shadow>0.0) {',shadowMap);
   AddLine(result,'   vec3 normal = normalize(vNormal);',hasNormal); // use attribute normal if present
   AddLine(result,'   vec3 normal = vec3(0.0,0.0,-1.0);',not hasNormal); // default normal in 2D mode (if no attribute)
   if hasNormalMap then AddNormalMapping(result);
   AddLine(result,'   diff = '+IfThen(shadowMap,'shadow*','')+'max(dot(normal,lightDir),0.0);');
   AddLine(result,'   vec3 ambientColor = vec3(0,0,0);',not Bits.HasAll(texMode.lighting,LIGHT_AMBIENT_ON));
   AddLine(result,'  }',shadowMap);
  end else begin
   AddLine(result,'  c = c*(0.7+0.3*shadow); ',shadowMap); // 30% shadow if no lighting enabled
  end;
  // Texture blending stages
  if hasUV then
   for i:=0 to 2 do begin
    m:=texMode.stage[i];
    if m<>0 then begin
     colorMode:=m and $0F; // blending function for color component
     alphaMode:=m shr 4; // blending function for alpha component
     if (colorMode>=ord(tblReplace)) or (alphaMode>=ord(tblReplace)) then begin // texture is used in blending stage
      if (i=1) and hasUV2 then // only stage 1 has its own UV set (TVertexDT); stage 2 reuses the first one
       AddLine(result,'  t = texture(tex'+intToStr(i)+',vTexCoord2);')
      else
       AddLine(result,'  t = texture(tex'+intToStr(i)+',vTexCoord);');
     end;
     case colorMode of
      ord(tblReplace)    : AddLine(result,'   c = vec3(t.r, t.g, t.b);');
      ord(tblModulate)   : AddLine(result,'   c = c*vec3(t.r, t.g, t.b);');
      ord(tblModulate2x) : AddLine(result,'   c = (255.0/128.0)*c*vec3(t.r, t.g, t.b);'); // 255/128 makes the neutral 128 level an exact 1.0 gain
      ord(tblAdd)        : AddLine(result,'   c = c+vec3(t.r, t.g, t.b);');
      ord(tblSub)        : AddLine(result,'   c = c-vec3(t.r, t.g, t.b);');
      ord(tblInterpolate): AddLine(result,'   c = mix(t.rgb, c, texFactors['+IntToStr(i)+']);');
     end;
     case alphaMode of
      ord(tblReplace)    : AddLine(result,'   a = t.a; ');
      ord(tblModulate)   : AddLine(result,'   a = a*t.a; ');
      ord(tblModulate2x) : AddLine(result,'   a = (255.0/128.0)*a*t.a; ');
      ord(tblAdd)        : AddLine(result,'   a = a+t.a; ');
      ord(tblSub)        : AddLine(result,'   a = a-t.a; ');
      ord(tblInterpolate): AddLine(result,'   a = mix(t.a, a, texFactors['+IntToStr(i)+']);');
     end;
    end;
   end;
  // Lighting
  AddLine(result,'  c = c*(lightColor*diff+ambientColor);',lighting);
  AddLine(result,'  if (a<alphaCut) discard;'); // see ALPHA_CUT_xxx
  AddLine(result,'  fragColor = vec4(c.r, c.g, c.b, a);');
//  AddLine(result,'  fragColor = vec4(vLightPos.xyz, vColor.a);',shadowMap); // for debug output
  AddLine(result,'}');
 end;

function TGLShadersAPI.PBRVariant(layout:TGpuLayout):cardinal;
 var
  depth,cutout,hasUV,direct:boolean;
  custom:TShaderCustomization;
 begin
  // Key only the inputs that change GLSL. Numeric material properties are uniforms.
  depth:=Bits.HasAll(curTexMode.lighting,LIGHT_DEPTHPASS);
  cutout:=pbrMaterial.alphaMode=TModelAlphaMode.Cutout;
  hasUV:=layout.Find(TMeshSemantic.TexCoord)>=0;
  direct:=not depth and Bits.HasAll(curTexMode.lighting,LIGHT_DIRECT_ON);
  result:=0;
  Bits.Modify(result,PBR_DEPTH,depth);
  Bits.Modify(result,PBR_CUTOUT,cutout);
  Bits.Modify(result,PBR_COLOR_MAP,(not depth or cutout) and hasUV and (pbrColorMap<>nil));
  Bits.Modify(result,PBR_VERTEX_COLOR,(not depth or cutout) and pbrMaterial.vertexColor and
    (layout.Find(TMeshSemantic.Color)>=0));
  Bits.Modify(result,PBR_NORMAL_MAP,not depth and hasUV and (pbrNormalMap<>nil) and
    (layout.Find(TMeshSemantic.Normal)>=0) and (layout.Find(TMeshSemantic.Tangent)>=0));
  Bits.Modify(result,PBR_DOUBLE_SIDED,not depth and pbrMaterial.doubleSided);
  Bits.Modify(result,PBR_DIRECT,direct);
  if direct then result:=result or (cardinal(shadows.count) shl PBR_SHADOW_SHIFT);
  custom:=PBRCustomization(layout,depth);
  if custom<>nil then
   result:=result or (cardinal(custom.id) shl PBR_CUSTOM_SHIFT);
 end;

// The customization to build into the PBR program for this layout, nil - stock.
function TGLShadersAPI.PBRCustomization(layout:TGpuLayout;depth:boolean):TShaderCustomization;
 var
  missing:String8;
 begin
  result:=nil;
  if pbrCustom=nil then exit;
  // The depth pass needs the vertex hooks and the coverage of a cutout material
  if depth and (pbrCustom.hooks*VERTEX_HOOKS=[]) and not ((shCoverage in pbrCustom.hooks) and
     (pbrMaterial.alphaMode=TModelAlphaMode.Cutout)) then exit;
  missing:='';
  if (siUV0 in pbrCustom.inputs) and (layout.Find(TMeshSemantic.TexCoord)<0) then
   missing:=missing+' uv0';
  if (siUV1 in pbrCustom.inputs) and (layout.Find(TMeshSemantic.TexCoord,1)<0) then
   missing:=missing+' uv1';
  if (siColor in pbrCustom.inputs) and (layout.Find(TMeshSemantic.Color)<0) then
   missing:=missing+' color';
  if (siTangent in pbrCustom.inputs) and ((layout.Find(TMeshSemantic.Tangent)<0) or
     (layout.Find(TMeshSemantic.Normal)<0)) then
   missing:=missing+' tangent';
  if missing='' then exit(pbrCustom);
  ReportIssue('Customization "'+pbrCustom.name+'" needs'+missing+', mesh layout '+
    layout.Describe+' lacks it: drawn with the stock shader');
 end;

function TGLShadersAPI.IsPBRCustomized:boolean;
 begin
  result:=meshPBR and (pbrCustom<>nil) and not isCustom and not IsCustomized;
 end;

procedure TGLShadersAPI.ReportIssue(const msg:String8);
 begin
  if issueLog.IndexOf(msg)>=0 then exit;
  issueLog.Add(msg);
  Log.Warn(msg);
 end;

function TGLShadersAPI.ReportedIssues:Strings8;
 begin
  result:=issueLog;
 end;

// Every uniform the customization declares must be set in the current binding
procedure TGLShadersAPI.CheckCustomUniforms;
 var
  i,j,l:integer;
  found:boolean;
 begin
  for i:=0 to high(activeShader.customUniforms) do begin
   found:=false;
   l:=length(activeShader.customUniforms[i]);
   for j:=0 to high(custUniforms) do
    if (length(custUniforms[j])>l) and (custUniforms[j][l+1]=#0) and
       (copy(custUniforms[j],1,l)=activeShader.customUniforms[i]) then begin
     found:=true;
     break;
    end;
   if not found and (pbrCustom<>nil) then
    ReportIssue('Customization "'+pbrCustom.name+'": uniform "'+activeShader.customUniforms[i]+
      '" is not set since UsePBR');
  end;
 end;

const
 // Declared before the code of a PBR customization (manual: model_materials.md)
 SURFACE_CONTRACT=
  'struct SurfaceInput {'#13#10+
  '  vec3 worldPos;'#13#10+
  '  vec3 viewDir;'#13#10+
  '  vec3 geomNormal;'#13#10+
  '  vec2 uv0;'#13#10+
  '  vec2 uv1;'#13#10+
  '  vec4 color;'#13#10+
  '  mat3 tangentFrame;'#13#10+
  '  vec3 objectOrigin;'#13#10+
  '  float objectSeed;'#13#10+
  '  float alpha;'#13#10+
  '};'#13#10+
  'struct SurfaceData {'#13#10+
  '  vec3 baseColor;'#13#10+
  '  vec3 normal;'#13#10+
  '  float roughness;'#13#10+
  '  float metallic;'#13#10+
  '  float specular;'#13#10+
  '  float occlusion;'#13#10+
  '  vec3 emission;'#13#10+
  '};'#13#10+
  'void Surface(in SurfaceInput i, inout SurfaceData s);'#13#10+
  'struct CoverageInput {'#13#10+
  '  vec3 worldPos;'#13#10+
  '  vec2 uv0;'#13#10+
  '  vec2 uv1;'#13#10+
  '  vec4 color;'#13#10+
  '  vec3 objectOrigin;'#13#10+
  '  float objectSeed;'#13#10+
  '};'#13#10+
  'void Coverage(in CoverageInput i, inout float alpha);'#13#10+
  'struct VertexInput {'#13#10+
  '  vec3 objectOrigin;'#13#10+
  '  float objectSeed;'#13#10+
  '  int instanceId;'#13#10+
  '};'#13#10+
  'struct VertexData {'#13#10+
  '  vec3 position;'#13#10+
  '  vec3 normal;'#13#10+
  '  vec4 tangent;'#13#10+
  '  vec2 uv0;'#13#10+
  '  vec2 uv1;'#13#10+
  '  vec4 color;'#13#10+
  '};'#13#10+
  'void ObjectVertex(in VertexInput i, inout VertexData v);'#13#10+
  'void WorldVertex(in VertexInput i, inout VertexData v);'#13#10;

function LineCount(const st:String8):integer;
 var
  i:integer;
 begin
  result:=0;
  for i:=1 to length(st) do
   if st[i]=#10 then inc(result);
 end;

// Customization code numbered as source string 1, then the generated text resumes its numbering
procedure AddCustomizationCode(var src:String8;custom:TShaderCustomization;stage:TShaderHooks);
 begin
  src:=src+SURFACE_CONTRACT;
  AddLine(src,'#line 1 1');
  src:=src+custom.StageCode(stage);
  if (src<>'') and (src[length(src)]<>#10) then src:=src+#13#10;
  AddLine(src,'#line '+Conv.ToStr(LineCount(src)+2)+' 0');
 end;

// Error context for a failed customized program: the lines of the customization
// when the compiler reports source string 1 ("1(12)" or "1:12:")
function CustomizationErrorContext(const msg:String8;custom:TShaderCustomization):String8;
 var
  i,j,line,first:integer;
  lines:Strings8;
 begin
  result:='';
  line:=0;
  for i:=1 to length(msg)-2 do
   if (msg[i]='1') and ((i=1) or not (msg[i-1] in ['0'..'9'])) and (msg[i+1] in ['(',':']) then begin
    j:=i+2;
    while (j<=length(msg)) and (msg[j] in ['0'..'9']) do inc(j);
    if (j>i+2) and (j<=length(msg)) and (msg[j] in [')',':']) then begin
     line:=Conv.ToInt(copy(msg,i+2,j-i-2));
     break;
    end;
   end;
  if line<=0 then exit;
  lines:=custom.source.SplitLines;
  first:=Max(line-4,1);
  result:=#13#10'Customization "'+custom.name+'":';
  for i:=first to Min(line+3,length(lines)) do
   result:=result+#13#10+Conv.ToStr(i)+': '+lines[i-1];
 end;

// Vertex shader of a PBR program with vertex hooks: a* - attributes to read, o* - outputs.
// ObjectVertex runs in object space, WorldVertex after ModelMatrix; the outputs and the
// shadow map position come from the final values.
function BuildHookVertexShader(const notes:String8;custom:TShaderCustomization;
   aNormal,aColor,aUV,aUV1,aTangent,oNormal,oColor,oUV,oUV1,oTangent:boolean):String8;
 var
  world:boolean;
 procedure Attribute(const decl:String8;loc:integer;present:boolean);
  begin
   AddLine(result,'layout (location='+Conv.ToStr(loc)+') in '+decl+';',present);
  end;
 procedure Field(const field,value,zero:String8;present:boolean);
  begin
   if present then AddLine(result,'  engV.'+field+' = '+value+';')
    else AddLine(result,'  engV.'+field+' = '+zero+';');
  end;
 begin
  world:=shWorldVertex in custom.hooks;
  AddShaderPreamble(result,false);
  AddLine(result,'// '+notes);
  AddLine(result,'uniform mat4 MVP;',not world);
  AddLine(result,'uniform mat4 engViewProj;',world);
  AddLine(result,'uniform mat4 ModelMatrix;');
  AddLine(result,'uniform mat3 NormalMatrix;',aNormal);
  AddLine(result,'uniform vec4 engObject;');
  Attribute('vec3 engPosition',LOC_POSITION,true);
  Attribute('vec3 engNormal',LOC_NORMAL,aNormal);
  Attribute('vec4 engColor',LOC_COLOR0,aColor);
  Attribute('vec2 engUV0',LOC_TEXCOORD0,aUV);
  Attribute('vec2 engUV1',LOC_TEXCOORD1,aUV1);
  Attribute('vec4 engTangent',LOC_TANGENT,aTangent);
  AddLine(result,'out vec3 vNormal;',oNormal);
  AddLine(result,'out vec4 vColor;',oColor);
  AddLine(result,'out vec2 vTexCoord;',oUV);
  AddLine(result,'out vec2 vTexCoord2;',oUV1);
  AddLine(result,'out vec4 vTangent;',oTangent);
  AddLine(result,'out vec3 vWorldPos;');
  if aColor then begin
   AddLine(result,'vec3 engDecodeSRGB(vec3 c) {');
   AddLine(result,'  return mix(pow((c+0.055)/1.055,vec3(2.4)),c/12.92,step(c,vec3(0.04045)));');
   AddLine(result,'}');
  end;
  AddCustomizationCode(result,custom,VERTEX_HOOKS);
  AddLine(result,'void main() {');
  AddLine(result,'  VertexInput engI;');
  AddLine(result,'  engI.objectOrigin = engObject.xyz;');
  AddLine(result,'  engI.objectSeed = engObject.w;');
  AddLine(result,'  engI.instanceId = 0;');
  AddLine(result,'  VertexData engV;');
  AddLine(result,'  engV.position = engPosition;');
  Field('normal','engNormal','vec3(0.0)',aNormal);
  Field('tangent','engTangent','vec4(0.0)',aTangent);
  Field('uv0','engUV0','vec2(0.0)',aUV);
  Field('uv1','engUV1','vec2(0.0)',aUV1);
  Field('color','vec4(engDecodeSRGB(engColor.bgr),engColor.a)','vec4(0.0)',aColor);
  AddLine(result,'  ObjectVertex(engI,engV);',shObjectVertex in custom.hooks);
  if world then begin
   AddLine(result,'  engV.position = vec3(ModelMatrix*vec4(engV.position,1.0));');
   AddLine(result,'  engV.normal = NormalMatrix*engV.normal;',aNormal);
   // tangents are real directions: transform by M, not M^-T
   AddLine(result,'  engV.tangent.xyz = mat3(ModelMatrix)*engV.tangent.xyz;',aTangent);
   AddLine(result,'  WorldVertex(engI,engV);');
   AddLine(result,'  gl_Position = engViewProj*vec4(engV.position,1.0);');
   AddLine(result,'  vec3 engWorld = engV.position;');
   AddLine(result,'  vNormal = engV.normal;',oNormal);
   AddLine(result,'  vTangent = engV.tangent;',oTangent);
  end else begin
   AddLine(result,'  gl_Position = MVP*vec4(engV.position,1.0);');
   AddLine(result,'  vec3 engWorld = vec3(ModelMatrix*vec4(engV.position,1.0));');
   AddLine(result,'  vNormal = NormalMatrix*engV.normal;',oNormal);
   AddLine(result,'  vTangent = vec4(mat3(ModelMatrix)*engV.tangent.xyz,engV.tangent.w);',oTangent);
  end;
  AddLine(result,'  vColor = engV.color;',oColor);
  AddLine(result,'  vTexCoord = engV.uv0;',oUV);
  AddLine(result,'  vTexCoord2 = engV.uv1;',oUV1);
  AddLine(result,'  vWorldPos = engWorld;');
  AddLine(result,'}');
 end;

// Emit constant sampler indices for both GL 3.3 and GLES 3.0.
procedure AddSunVisibility(var fSrc:String8;count:integer);
 var
  i:integer;
  idx:String8;
 begin
  idx:='['+Conv.ToStr(count)+'];';
  AddLine(fSrc,'uniform sampler2DShadow engShadowMap'+idx);
  AddLine(fSrc,'uniform mat4 engShadowMatrix'+idx);
  AddLine(fSrc,'uniform vec3 engShadowParams'+idx);
  AddLine(fSrc,'float engSampleShadow(sampler2DShadow depthMap, vec3 p, float radius) {');
  AddLine(fSrc,'  if (radius <= 0.0) return texture(depthMap,p);');
  AddLine(fSrc,'  vec2 stepUV = radius / vec2(textureSize(depthMap,0));');
  AddLine(fSrc,'  float visibility = 0.0;');
  AddLine(fSrc,'  for (int y = -1; y <= 1; ++y) {');
  AddLine(fSrc,'    for (int x = -1; x <= 1; ++x) {');
  AddLine(fSrc,'      float weight = float((2-abs(x))*(2-abs(y)))*0.0625;');
  AddLine(fSrc,'      visibility += weight * texture(depthMap,vec3(p.xy+vec2(x,y)*stepUV,p.z));');
  AddLine(fSrc,'    }');
  AddLine(fSrc,'  }');
  AddLine(fSrc,'  return visibility;');
  AddLine(fSrc,'}');
  AddLine(fSrc,'float engShadowWeight(vec3 p, float width) {');
  // UseShadowMap preserves sampling outside the projection, including the texture wrap mode.
  AddLine(fSrc,'  if (width < 0.0) return 1.0;',count=1);
  AddLine(fSrc,'  vec2 edge = abs(p.xy*2.0-1.0);');
  AddLine(fSrc,'  float d = max(edge.x,edge.y);');
  AddLine(fSrc,'  if (p.z < 0.0 || p.z > 1.0 || d >= 1.0) return 0.0;');
  AddLine(fSrc,'  if (width == 0.0) return 1.0;');
  AddLine(fSrc,'  return smoothstep(0.0,width,1.0-d);');
  AddLine(fSrc,'}');
  AddLine(fSrc,'float engSunVisibility(vec3 worldPos) {');
  AddLine(fSrc,'  float sun = 0.0, remaining = 1.0;');
  AddLine(fSrc,'  vec3 p, params; float weight;');
  // Each cascade covers a fraction of what the inner maps left uncovered.
  for i:=0 to count-1 do begin
   idx:='['+Conv.ToStr(i)+']';
   AddLine(fSrc,'  p = vec3(engShadowMatrix'+idx+'*vec4(worldPos,1.0));');
   AddLine(fSrc,'  params = engShadowParams'+idx+';');
   AddLine(fSrc,'  weight = engShadowWeight(p,params.y);');
   AddLine(fSrc,'  if (weight > 0.0) {');
   AddLine(fSrc,'    p.z -= params.z;'); // bias the comparison only, never the coverage test
   AddLine(fSrc,'    sun += remaining*weight*engSampleShadow(engShadowMap'+idx+',p,params.x);');
   AddLine(fSrc,'    if (weight == 1.0) return sun;',i<count-1);
   AddLine(fSrc,'    remaining *= 1.0-weight;');
   AddLine(fSrc,'  }');
  end;
  AddLine(fSrc,'  return sun+remaining;');
  AddLine(fSrc,'}');
 end;

function TGLShadersAPI.CreatePBRShader(layout:TGpuLayout;variant:cardinal):TGLShader;
 var
  vSrc,fSrc,notes:String8;
  depth,cutout,vertexColor,colorMap,normalMap,hasNormal,direct:boolean;
  cUV0,cUV1,cColor,cTangent,hasSurface,hasCoverage:boolean;
  custom:TShaderCustomization;
  customId:integer;
  shadowCount:integer;
 procedure AddInputValue(const field,value,zero:String8;present:boolean);
  begin
   if present then AddLine(fSrc,'  '+field+' = '+value+';')
    else AddLine(fSrc,'  '+field+' = '+zero+';');
  end;
 begin
  depth:=Bits.HasAll(variant,PBR_DEPTH);
  cutout:=Bits.HasAll(variant,PBR_CUTOUT);
  vertexColor:=Bits.HasAll(variant,PBR_VERTEX_COLOR);
  colorMap:=Bits.HasAll(variant,PBR_COLOR_MAP);
  normalMap:=Bits.HasAll(variant,PBR_NORMAL_MAP);
  hasNormal:=not depth and (layout.Find(TMeshSemantic.Normal)>=0);
  direct:=Bits.HasAll(variant,PBR_DIRECT);
  shadowCount:=(variant shr PBR_SHADOW_SHIFT) and 3;
  customId:=variant shr PBR_CUSTOM_SHIFT;
  custom:=nil;
  if customId<>0 then begin
   custom:=pbrCustom;
   ASSERT((custom<>nil) and (custom.id=customId));
  end;
  hasSurface:=(custom<>nil) and not depth and (shSurface in custom.hooks);
  hasCoverage:=(custom<>nil) and (shCoverage in custom.hooks);
  cUV0:=(custom<>nil) and (siUV0 in custom.inputs);
  cUV1:=(custom<>nil) and (siUV1 in custom.inputs);
  cColor:=(custom<>nil) and (siColor in custom.inputs);
  cTangent:=(custom<>nil) and not depth and (siTangent in custom.inputs);
  notes:='PBR mesh shader '+Conv.ToHex(variant)+' '+layout.Describe;
  if custom<>nil then notes:=notes+' customization "'+custom.name+'"';
  if (custom<>nil) and (custom.hooks*VERTEX_HOOKS<>[]) then
   // Both passes read the same attributes: a displacement may depend on any of them
   vSrc:=BuildHookVertexShader(notes,custom,layout.Find(TMeshSemantic.Normal)>=0,vertexColor or cColor,
     colorMap or normalMap or cUV0,cUV1,normalMap or (siTangent in custom.inputs),
     hasNormal,vertexColor or cColor,colorMap or normalMap or cUV0,cUV1,normalMap or cTangent)
  else
   vSrc:=BuildVertexShader(notes,vertexColor or cColor,hasNormal,colorMap or normalMap or cUV0,
     0,true,normalMap or cTangent,cUV1,not depth or (custom<>nil),not depth or (custom<>nil));
  AddShaderPreamble(fSrc,true);
  AddLine(fSrc,'// '+notes);
  if not depth or cutout then begin
   AddLine(fSrc,'uniform vec4 engBaseColor;');
   AddLine(fSrc,'uniform vec4 engPbrParams;'); // roughness, metallic, specular, alpha cutoff
   AddLine(fSrc,'uniform sampler2D engColorMap;',colorMap);
   AddLine(fSrc,'in vec2 vTexCoord;',colorMap or normalMap or cUV0);
   AddLine(fSrc,'in vec4 vColor;',vertexColor or cColor);
  end;
  AddLine(fSrc,'uniform vec4 engObject;',custom<>nil); // origin, seed
  AddLine(fSrc,'in vec3 vWorldPos;',not depth or (custom<>nil));
  AddLine(fSrc,'in vec2 vTexCoord2;',cUV1);
  if not depth then begin
   AddLine(fSrc,'uniform vec3 engAmbientColor, engEmission, engCameraPos;');
   AddLine(fSrc,'uniform vec3 engLightDir, engLightColor;',direct);
   if shadowCount>0 then AddSunVisibility(fSrc,shadowCount);
   AddLine(fSrc,'uniform sampler2D engNormalMap;',normalMap);
   AddLine(fSrc,'uniform float engNormalStrength;',normalMap);
   AddLine(fSrc,'uniform bool engUseCoverage;');
   AddLine(fSrc,'in vec3 vNormal;',hasNormal);
   AddLine(fSrc,'in vec4 vTangent;',normalMap or cTangent);
   AddLine(fSrc,'out vec4 fragColor;');
   AddLine(fSrc,'vec3 engEncodeSRGB(vec3 c) {');
   AddLine(fSrc,'  c = clamp(c,0.0,1.0);');
   AddLine(fSrc,'  return mix(1.055*pow(c,vec3(1.0/2.4))-0.055,c*12.92,step(c,vec3(0.0031308)));');
   AddLine(fSrc,'}');
   AddLine(fSrc,'vec3 engEnvBRDF(vec3 f0, float roughness, float nv) {');
   AddLine(fSrc,'  vec4 r = roughness*vec4(-1.0,-0.0275,-0.572,0.022)+vec4(1.0,0.0425,1.04,-0.04);');
   AddLine(fSrc,'  vec2 ab = vec2(-1.04,1.04)*(min(r.x*r.x,exp2(-9.28*nv))*r.x+r.y)+r.zw;');
   AddLine(fSrc,'  return max(f0*ab.x+ab.y,vec3(0.0));');
   AddLine(fSrc,'}');
  end;
  if custom<>nil then AddCustomizationCode(fSrc,custom,FRAGMENT_HOOKS);
  AddLine(fSrc,'void main() {');
  if not depth or cutout then begin
   AddLine(fSrc,'  vec4 base = engBaseColor;');
   AddLine(fSrc,'  base *= texture(engColorMap,vTexCoord);',colorMap);
   AddLine(fSrc,'  base *= vColor;',vertexColor);
   if hasCoverage then begin
    // The same inputs in the color and the depth pass: the shadow follows the silhouette
    AddLine(fSrc,'  CoverageInput ci;');
    AddLine(fSrc,'  ci.worldPos = vWorldPos;');
    AddInputValue('ci.uv0','vTexCoord','vec2(0.0)',cUV0);
    AddInputValue('ci.uv1','vTexCoord2','vec2(0.0)',cUV1);
    AddInputValue('ci.color','vColor','vec4(0.0)',cColor);
    AddLine(fSrc,'  ci.objectOrigin = engObject.xyz;');
    AddLine(fSrc,'  ci.objectSeed = engObject.w;');
    AddLine(fSrc,'  Coverage(ci,base.a);');
   end;
   // A customization may need derivatives: it runs before the discard
   AddLine(fSrc,'  if (base.a < engPbrParams.w) discard;',cutout and (depth or not hasSurface));
  end;
  if not depth then begin
   AddLine(fSrc,'  vec3 normal = normalize(vNormal);',hasNormal);
   AddLine(fSrc,'  vec3 normal = vec3(0.0,0.0,1.0);',not hasNormal);
   AddLine(fSrc,'  if (!gl_FrontFacing) normal = -normal;',Bits.HasAll(variant,PBR_DOUBLE_SIDED));
   if cTangent then begin
    AddLine(fSrc,'  vec3 engT = normalize(vTangent.xyz-normal*dot(normal,vTangent.xyz));');
    AddLine(fSrc,'  vec3 engB = cross(engT,normal)*vTangent.w;');
   end;
   AddLine(fSrc,'  vec3 geomNormal = normal;',hasSurface);
   if normalMap then AddNormalMapping(fSrc,'engNormalMap','engNormalStrength');
   AddLine(fSrc,'  vec3 V = normalize(engCameraPos-vWorldPos);');
   AddLine(fSrc,'  vec3 albedo = base.rgb;');
   AddLine(fSrc,'  float r = engPbrParams.x, m = engPbrParams.y, spec = engPbrParams.z, ao = 1.0;');
   AddLine(fSrc,'  vec3 emission = engEmission;');
   if hasSurface then begin
    AddLine(fSrc,'  SurfaceInput i;');
    AddLine(fSrc,'  i.worldPos = vWorldPos;');
    AddLine(fSrc,'  i.viewDir = V;');
    AddLine(fSrc,'  i.geomNormal = geomNormal;');
    AddInputValue('i.uv0','vTexCoord','vec2(0.0)',cUV0);
    AddInputValue('i.uv1','vTexCoord2','vec2(0.0)',cUV1);
    AddInputValue('i.color','vColor','vec4(0.0)',cColor);
    AddInputValue('i.tangentFrame','mat3(engT,engB,geomNormal)','mat3(0.0)',cTangent);
    AddLine(fSrc,'  i.objectOrigin = engObject.xyz;');
    AddLine(fSrc,'  i.objectSeed = engObject.w;');
    AddLine(fSrc,'  i.alpha = base.a;');
    AddLine(fSrc,'  SurfaceData s = SurfaceData(albedo,normal,r,m,spec,ao,emission);');
    AddLine(fSrc,'  Surface(i,s);');
    AddLine(fSrc,'  albedo = s.baseColor;');
    AddLine(fSrc,'  normal = normalize(s.normal);');
    AddLine(fSrc,'  r = s.roughness; m = s.metallic; spec = s.specular; ao = s.occlusion;');
    AddLine(fSrc,'  emission = s.emission;');
    AddLine(fSrc,'  if (base.a < engPbrParams.w) discard;',cutout);
   end;
   AddLine(fSrc,'  float nv = max(dot(normal,V),0.0);');
   AddLine(fSrc,'  vec3 f0 = mix(vec3(0.08*spec),albedo,m);');
   AddLine(fSrc,'  vec3 diffuse = albedo*(1.0-m);');
   AddLine(fSrc,'  vec3 c = engAmbientColor*(diffuse+engEnvBRDF(f0,r,nv))*ao+emission;');
   if direct then begin
    AddLine(fSrc,'  float nl = max(dot(normal,engLightDir),0.0);');
    AddLine(fSrc,'  if (nl > 0.0) {');
    AddLine(fSrc,'    vec3 h = V+engLightDir;');
    AddLine(fSrc,'    vec3 H = h*inversesqrt(max(dot(h,h),1e-8));');
    AddLine(fSrc,'    float nh = clamp(dot(normal,H),0.0,1.0), vh = clamp(dot(V,H),0.0,1.0);');
    AddLine(fSrc,'    float a = max(r*r,0.0025), a2 = a*a;');
    AddLine(fSrc,'    float d = (1.0-nh*nh)+nh*nh*a2;');
    AddLine(fSrc,'    float vis = 0.5/max(nl*sqrt(nv*nv*(1.0-a2)+a2)+nv*sqrt(nl*nl*(1.0-a2)+a2),1e-6);');
    AddLine(fSrc,'    vec3 F = f0+(1.0-f0)*pow(1.0-vh,5.0);');
    // The pi from sun power cancels the pi in the GGX distribution.
    AddLine(fSrc,'    vec3 incoming = engLightColor*nl;');
    AddLine(fSrc,'    incoming *= engSunVisibility(vWorldPos);',shadowCount>0);
    AddLine(fSrc,'    c += incoming*(diffuse+F*(a2/(d*d))*vis);');
    AddLine(fSrc,'  }');
   end;
   AddLine(fSrc,'  fragColor = vec4(engEncodeSRGB(c),engUseCoverage ? base.a : 1.0);');
  end;
  AddLine(fSrc,'}');
  Log.Msg('Building: '+notes);
  try
   result:=Build(vSrc,fSrc) as TGLShader;
  except
   on e:Exception do
    if custom<>nil then
     raise EError.Create('Customization "'+custom.name+'", PBR '+
       IfThen(depth,'depth','color')+' pass, layout '+layout.Describe+': '+
       e.Message+CustomizationErrorContext(e.Message,custom))
    else
     raise;
  end;
  result.name:=notes+' h'+Conv.ToHex(result.handle);
  result.pbr:=true;
  result.LocatePBRUniforms(shadowCount);
  if custom<>nil then begin
   result.customId:=custom.id;
   result.CollectCustomUniforms;
  end;
  UpdateShaderProgramLabel(result);
 end;

// Build shader for the current TexMode and current vertex layout
function TGLShadersAPI.CreateShaderFor:TGLShader;
 var
  vSrc,fSrc,notes:String8;
  hasNormal,hasColor,hasUV,hasUV2:boolean;
 begin
  hasNormal:=actualVertexLayout and $F0>0;
  hasColor:=actualVertexLayout and $F00>0;
  hasUV:=actualVertexLayout and $F000>0;
  hasUV2:=actualVertexLayout and $F0000>0;
  if Bits.HasAll(curTexMode.lighting,LIGHT_CUSTOMIZED) then notes:='Cust '
   else notes:='Std ';
  notes:=notes+'shader for mode '+Conv.ToHex(curTexMode.mode)+' layout='+Conv.ToHex(actualVertexLayout);
  Log.Msg('Building: '+notes);
  vSrc:=BuildVertexShader(notes,hasColor,hasNormal,hasUV,curTexMode.lighting,false,false,hasUV2);
  fSrc:=BuildFragmentShader(notes,hasColor,hasNormal,hasUV,false,curTexMode,false,hasUV2);
  result:=Build(vSrc,fSrc) as TGLShader;
  // TNamedObject names are global; include GL handle to avoid cross-thread duplicates.
  result.name:=notes+' h'+Conv.ToHex(result.handle);
  UpdateShaderProgramLabel(result);
  if not Bits.HasAll(curTexMode.lighting,LIGHT_CUSTOMIZED) then
   result.uTexFactors:=glGetUniformLocation(result.handle,'texFactors');
  result.texMode:=curTexMode.mode;
  result.isCustom:=false;
  result.vSrc:=vSrc;
  result.fSrc:=fSrc;
 end;

// R-19: build a stock shader for a GPU mesh layout (table-based attribute locations).
function TGLShadersAPI.CreateMeshShaderFor(layout:TGpuLayout):TGLShader;
 var
  vSrc,fSrc,notes:String8;
  hasNormal,hasColor,hasUV,hasTangent,hasNormalMap:boolean;
 begin
  hasNormal:=layout.Find(TMeshSemantic.Normal)>=0;
  hasColor:=layout.Find(TMeshSemantic.Color)>=0;
  hasUV:=layout.Find(TMeshSemantic.TexCoord)>=0;
  hasTangent:=layout.Find(TMeshSemantic.Tangent)>=0;
  hasNormalMap:=hasTangent and hasUV and hasNormal and
    Bits.HasAll(curTexMode.lighting,LIGHT_NORMALMAP) and
    not Bits.HasAll(curTexMode.lighting,LIGHT_CUSTOMIZED);
  notes:='Mesh shader for mode '+Conv.ToHex(curTexMode.mode)+' '+layout.Describe;
  Log.Msg('Building: '+notes);
  vSrc:=BuildVertexShader(notes,hasColor,hasNormal,hasUV,curTexMode.lighting,true,hasNormalMap); // table locations
  fSrc:=BuildFragmentShader(notes,hasColor,hasNormal,hasUV,true,curTexMode,hasNormalMap);
  result:=Build(vSrc,fSrc) as TGLShader;
  result.name:=notes+' h'+Conv.ToHex(result.handle);
  UpdateShaderProgramLabel(result);
  if not Bits.HasAll(curTexMode.lighting,LIGHT_CUSTOMIZED) then
   result.uTexFactors:=glGetUniformLocation(result.handle,'texFactors');
  result.texMode:=curTexMode.mode;
  result.isCustom:=false;
  result.vSrc:=vSrc;
  result.fSrc:=fSrc;
 end;

// R-19: get-or-build a mesh shader, keyed by (layout.id, texMode). Separate cache
// from the painter's, so the two binding/shader-location schemes never collide.
function TGLShadersAPI.GetMeshShaderFor(layout:TGpuLayout):TGLShader;
 var
  key:int64;
  v:int64;
  variant:cardinal;
 begin
  EnsureThreadState;
  if not meshShaderCacheReady then begin
   meshShaderCache.Init(32);
   meshShaderCacheReady:=true;
  end;
  key:=(int64(layout.id) shl 32) or curTexMode.mode;
  variant:=0;
  if IsPBR then begin
   variant:=PBRVariant(layout);
   key:=(int64(layout.id) shl 32) or SHADER_KEY_PBR or variant;
  end;
  v:=meshShaderCache.Get(key);
  if v<>-1 then exit(TGLShader(v));
  if IsPBR then result:=CreatePBRShader(layout,variant)
   else result:=CreateMeshShaderFor(layout);
  meshShaderCache.Put(key,UIntPtr(result));
 end;

// Get shader for the current TexMode and current vertex layout
function TGLShadersAPI.GetShaderFor:TGLShader;
 var
  mode:int64;
  v:int64;
 begin
  EnsureThreadState;
  if Bits.HasAll(curTexMode.lighting,LIGHT_DEPTHPASS) then
   actualVertexLayout:=actualVertexLayout and $F; // use only position when rendering to the shadowmap
  mode:=curTexMode.mode+UInt64(actualVertexLayout) shl 32;
  v:=shaderCache.Get(mode);
  if v<>-1 then exit(TGLShader(v));
  result:=CreateShaderFor;
  shaderCache.Put(mode,UIntPtr(result));
 end;

function TGLShadersAPI.IsCustomized:boolean;
 begin
  result:=not isCustom and (Bits.HasAll(curTexMode.lighting,LIGHT_CUSTOMIZED));
 end;

procedure TGLShadersAPI.EnsureThreadState;
 begin
  if threadStateReady then exit;
  if not shaderCacheReady then begin
   shaderCache.Init(32);
   shaderCacheReady:=true;
  end;
  curTexChanged:=0;
  Bits.SetBit(curTexChanged,0); // invalidate primary texture binding
  materialColor:=$FFFFFF; // neutral tint by default
  pbrMaterial:=TModelMaterial.Default;
  pbrNormalStrength:=1.0;
  normalStrength:=1.0;
  threadStateReady:=true;
 end;

constructor TGLShadersAPI.Create;
 begin
 shadersAPI:=self;
 end;

destructor TGLShadersAPI.Destroy;
 begin
  DebugMsg('[LIFECYCLE] Destroy %s',[ClassName]);
  Log.Msg('[LIFECYCLE] Destroy '+ClassName);
  ReleaseThreadShaders;
  inherited;
 end;

procedure TGLShadersAPI.ReleaseThreadShaders;
 var
  i:integer;
 begin
  if activeShader<>nil then begin
   glUseProgram(0);
   activeShader:=nil;
  end;
  if shaderCacheReady then begin
   for i:=0 to shaderCache.count-1 do
    if shaderCache.values[i]<>-1 then
     TGLShader(UIntPtr(shaderCache.values[i])).Free;
   shaderCache:=Default(TSimpleHash);
   shaderCacheReady:=false;
  end;
  if meshShaderCacheReady then begin
   for i:=0 to meshShaderCache.count-1 do
    if meshShaderCache.values[i]<>-1 then
     TGLShader(UIntPtr(meshShaderCache.values[i])).Free;
   meshShaderCache:=Default(TSimpleHash);
   meshShaderCacheReady:=false;
  end;
  shadows:=Default(TGLShadowState);
  pbrMaterial:=Default(TModelMaterial);
  pbrColorMap:=nil;
  pbrNormalMap:=nil;
  normalMapTex:=nil;
  Mem.Clear(curTextures,sizeof(curTextures));
  debugState.uniforms:=nil;
  Mem.Clear(debugState,sizeof(debugState));
  issueLog:=nil;
  customized:=nil;
  custUniforms:=nil;
  pbrCustom:=nil;
  threadStateReady:=false;
 end;

procedure TGLShadersAPI.SetLightFlags(flags:byte;enabled:boolean);
 begin
  // The low bits of a customized mode identify its code, not its lights.
  if Bits.HasAll(curTexMode.lighting,LIGHT_CUSTOMIZED) then
   Bits.Modify(stockTexMode.lighting,flags,enabled)
  else
   Bits.Modify(curTexMode.lighting,flags,enabled);
 end;

procedure TGLShadersAPI.DirectLight(direction:TVec3; power:single; color:cardinal);
 begin
  EnsureThreadState;
  directLightDir:=direction;
  directLightDir.Normalize;
  pbrLightDir:=directLightDir;
  pbrLightColor:=Vec3(Apus.Colors.Color.ToLinear(color))*power;
  directLightDir.Multiply(power);
  directLightColor:=color;
  SetLightFlags(LIGHT_DIRECT_ON,power>0);
  directLightModified:=true;
 end;

procedure TGLShadersAPI.DirectLight(direction:TVec3;power:single;const color:TVec3);
 begin
  DirectLight(direction,power,Apus.Colors.Color.FromLinear(color) and $FFFFFF);
  pbrLightColor:=color*power;
 end;

procedure TGLShadersAPI.AmbientLight(color:cardinal);
 begin
  EnsureThreadState;
  ambientLightColor:=color;
  pbrAmbientColor:=Vec3(Apus.Colors.Color.ToLinear(color));
  SetLightFlags(LIGHT_AMBIENT_ON,color<>0);
  ambientLightModified:=true;
 end;

procedure TGLShadersAPI.AmbientLight(const color:TVec3);
 begin
  AmbientLight(Apus.Colors.Color.FromLinear(color) and $FFFFFF);
  pbrAmbientColor:=color;
  SetLightFlags(LIGHT_AMBIENT_ON,(color.x<>0) or (color.y<>0) or (color.z<>0));
 end;

procedure TGLShadersAPI.UseSimple;
 begin
  EnsureThreadState;
  isCustom:=false;
  meshPBR:=false;
  actualVertexLayout:=cardinal(-1);
  if IsCustomized then begin
   curTexMode:=stockTexMode;
   SetLength(custUniforms,0);
  end;
  if pbrCustom<>nil then begin
   pbrCustom:=nil;
   SetLength(custUniforms,0);
  end;
 end;

procedure TGLShadersAPI.UsePBR;
 begin
  UseSimple;
  meshPBR:=true;
 end;

procedure TGLShadersAPI.UsePBR(custom:TShaderCustomization);
 begin
  UsePBR;
  if custom=nil then exit;
  pbrCustom:=custom;
  SetLength(custUniforms,0); // a new binding
  custDirty:=true; // check the uniforms at the next draw even if none are set
 end;

function TGLShadersAPI.IsPBR:boolean;
 begin
  result:=meshPBR and not isCustom and not IsCustomized;
 end;

procedure TGLShadersAPI.Material(color:cardinal);
 begin
  EnsureThreadState;
  if IsPBR then begin
   Assert(false,'This Material overload requires Simple or a custom shader');
   exit;
  end;
  materialColor:=color;
  materialModified:=true;
 end;

procedure TGLShadersAPI.Material(color:cardinal;shininess:single);
 begin
  Material(color);
 end;

procedure TGLShadersAPI.Material(const material:TModelMaterial; colorMap:TTexture;
    normalMap:TTexture;normalStrength:single);
 begin
  if not IsPBR then begin
   Assert(false,'This Material overload requires UsePBR');
   exit;
  end;
  pbrMaterial:=material;
  pbrColorMap:=colorMap;
  pbrNormalMap:=normalMap;
  pbrNormalStrength:=normalStrength;
  pbrMaterialModified:=true;
 end;

procedure TGLShadersAPI.CustomizedUniform(name:string8;valueType:AnsiChar;const value);
 var
  i,l,size:integer;
 begin
  case valueType of
   'f','i':size:=4;
   '2':size:=8;
   '3':size:=12;
   '4':size:=16;
   'm':size:=sizeof(TMat4);
   'M':size:=sizeof(TMat4d);
   else raise EError.Create('CustomizedUniform: unknown valueType: '+valueType);
  end;
  l:=length(name);
  SetLength(name,l+2+size);
  name[l+1]:=#0;
  name[l+2]:=valueType;
  move(value,name[l+3],size);
  custDirty:=true;
  // a repeated name replaces the value: per-draw values must not grow the list
  for i:=0 to high(custUniforms) do
   if (length(custUniforms[i])>l) and (custUniforms[i][l+1]=#0) and
      CompareMem(@custUniforms[i][1],@name[1],l) then begin
    custUniforms[i]:=name;
    exit;
   end;
  custUniforms.Add(name);
 end;

procedure TGLShadersAPI.ApplyCustomizedUniforms;
 var
  i:integer;
  s:string8;
  p:integer;
  valueType:AnsiChar;
 begin
  ASSERT(activeShader<>nil);
  for i:=0 to high(custUniforms) do begin
   s:=custUniforms[i];
   p:=pos(#0,s);
   ASSERT(p>0);
   valueType:=s[p+1];
   case valueType of
    'i':SetUniformInternal(activeShader,s,1,s[p+2]);
    'f':SetUniformInternal(activeShader,s,2,s[p+2]);
    '2':SetUniformInternal(activeShader,s,22,s[p+2]);
    '3':SetUniformInternal(activeShader,s,23,s[p+2]);
    '4':SetUniformInternal(activeShader,s,24,s[p+2]);
    'm':SetUniformInternal(activeShader,s,30,s[p+2]);
    'M':SetUniformInternal(activeShader,s,31,s[p+2]);
   end;
  end;
 end;

procedure TGLShadersAPI.PointLight(position:TVec3d;power:single;color:cardinal);
 begin
  EnsureThreadState;
  // TODO: store position, power, color and upload to shader — currently only toggles the flag bit
  SetLightFlags(LIGHT_POINT_ON,power>0);
 end;

procedure TGLShadersAPI.LightOff;
 begin
  EnsureThreadState;
  SetLightFlags(LIGHT_DIRECT_ON+LIGHT_AMBIENT_ON+LIGHT_POINT_ON,false);
  pbrAmbientColor:=Vec3(0,0,0);
  ambientLightModified:=true;
 end;

// A release in another window invalidates cached bindings. Pending requests
// are still owned by the caller and must survive until the next draw.
procedure TGLShadersAPI.CheckTextureEpoch;
 var
  i:integer;
 begin
  if texEpoch=textureEpoch then exit;
  texEpoch:=textureEpoch;
  for i:=0 to high(curTextures) do
   if not Bits.Get(curTexChanged,i) then curTextures[i]:=nil;
 end;

procedure TGLShadersAPI.BeginDebugDraw;
 begin
  EnsureThreadState;
  if debugState.active then raise EError.Create('DebugDraw sessions cannot be nested');
  CheckTextureEpoch;
  debugState.pending:=curTexChanged;
  debugState.epoch:=texEpoch;
  debugState.active:=true;
  debugState.mode:=curTexMode;
  Move(curTextures,debugState.textures,SizeOf(curTextures));
  debugState.customShader:=nil;
  if isCustom then debugState.customShader:=activeShader;
  debugState.uniforms:=custUniforms;
  debugState.meshPBR:=meshPBR;
  debugState.pbrCustom:=pbrCustom;
  debugState.ambientColor:=ambientLightColor;
  debugState.directColor:=directLightColor;
  debugState.tint:=materialColor;
  debugState.directDir:=directLightDir;
  debugState.linearAmbient:=pbrAmbientColor;
  debugState.linearDir:=pbrLightDir;
  debugState.linearDirect:=pbrLightColor;
  UseSimple;
  curTexMode.lighting:=0;
  DefaultTexMode;
 end;

procedure TGLShadersAPI.EndDebugDraw;
 begin
  if not debugState.active then exit;
  debugState.active:=false;
  curTexMode:=debugState.mode;
  Move(debugState.textures,curTextures,SizeOf(curTextures));
  // Debug primitives use no textures. Only replay explicit requests.
  curTexChanged:=debugState.pending;
  texEpoch:=debugState.epoch;
  CheckTextureEpoch;
  isCustom:=debugState.customShader<>nil;
  if isCustom then ActivateShader(debugState.customShader);
  custUniforms:=debugState.uniforms;
  debugState.uniforms:=nil;
  meshPBR:=debugState.meshPBR;
  pbrCustom:=debugState.pbrCustom;
  custDirty:=true;
  ambientLightColor:=debugState.ambientColor;
  directLightColor:=debugState.directColor;
  materialColor:=debugState.tint;
  directLightDir:=debugState.directDir;
  pbrAmbientColor:=debugState.linearAmbient;
  pbrLightDir:=debugState.linearDir;
  pbrLightColor:=debugState.linearDirect;
  ambientLightModified:=true;
  directLightModified:=true;
  materialModified:=true;
  actualVertexLayout:=cardinal(-1);
 end;

procedure TGLShadersAPI.NormalMap(tex:TTexture;strength:single);
 begin
  EnsureThreadState;
  normalMapTex:=tex;
  normalStrength:=strength;
  normalMapModified:=true;
  Bits.Modify(curTexMode.lighting,LIGHT_NORMALMAP,tex<>nil);
 end;

procedure TGLShadersAPI.ForgetTexture(tex:TTexture);
 var
  i:integer;
 begin
  if not threadStateReady then exit;
  for i:=0 to high(curTextures) do
   if curTextures[i]=tex then begin
    curTextures[i]:=nil;
    Bits.SetBit(curTexChanged,i,false);
   end;
  if debugState.active then
   for i:=0 to high(debugState.textures) do
    if debugState.textures[i]=tex then debugState.textures[i]:=nil;
  for i:=0 to shadows.count-1 do
   if shadows.textures[i]=tex then begin
    Shadow(shadowDisabled);
    if debugState.active then Bits.Clear(debugState.mode.lighting,LIGHT_SHADOWMAP);
    break;
   end;
  if pbrColorMap=tex then pbrColorMap:=nil;
  if pbrNormalMap=tex then pbrNormalMap:=nil;
  if normalMapTex=tex then normalMapTex:=nil;
 end;

procedure TGLShadersAPI.NormalMapOff;
 begin
  EnsureThreadState;
  normalMapTex:=nil;
  normalMapModified:=true;
  Bits.Clear(curTexMode.lighting,LIGHT_NORMALMAP);
 end;

procedure TGLShadersAPI.DefaultTexMode;
 begin
  EnsureThreadState;
  TexMode(0,tblModulate2X,tblModulate);
  TexMode(1,tblDisable,tblDisable);
 end;

procedure TGLShadersAPI.TexMode(stage:byte; colorMode,
  alphaMode:TTexBlendingMode; filter:TTexFilter; intFactor:single);
 begin
  EnsureThreadState;
  ASSERT(stage in [0..2]);
  ASSERT(filter=TTexFilter.fltUndefined,'Texture filter per stage not supported, use per texture filter instead');
  if colorMode=tblNone then colorMode:=TTexBlendingMode(curTexMode.stage[stage] and $0F);
  if alphaMode=tblNone then alphaMode:=TTexBlendingMode(curTexMode.stage[stage] shr 4);
  curTexMode.factor[stage]:=intFactor;
  curTexMode.stage[stage]:=ord(colorMode)+ord(alphaMode) shl 4;
  if colorMode=tblDisable then
   while stage<3 do begin
    curTexMode.stage[stage]:=0;
    inc(stage);
   end;
 end;

function TGLShadersAPI.Load(filename,extra:String8):TShader;
 var
  vSrc,fSrc:String8;
  lines:Strings8;
  fname:String8;
  i,mode:integer;
 begin
  fName:=fileName+'.glsl';
  if not Files.Exists(fName) then
   fName:=fileName+'.shader';
  if not Files.Exists(fName) then begin
   // load separate shader files
   fname:=Files.ChangeExt(filename,'.vsh');
   vSrc:=Files.LoadAsString(fName);
   fname:=Files.ChangeExt(filename,'.fsh');
   fSrc:=Files.LoadAsString(fName);
  end else begin
   // Load combined shader file
   vSrc:=Files.LoadAsString(fName);
   lines:=vSrc.SplitLines;
   vSrc:=''; mode:=0;
   for i:=0 to high(lines) do begin
    if pos('[VERTEX]',lines[i])>0 then begin
     mode:=1; continue;
    end;
    if pos('[FRAGMENT]',lines[i])>0 then begin
     mode:=2; continue;
    end;
    if pos('[COMMON]',lines[i])>0 then begin
     mode:=0; continue;
    end;
    if mode in [0,1] then vSrc:=vSrc+lines[i]+#13#10;
    if mode in [0,2] then fSrc:=fSrc+lines[i]+#13#10;
   end;
  end;
  result:=Build(vSrc,fSrc,extra);
  result.name:=filename;
  UpdateShaderProgramLabel(result as TGLShader);
 end;

function TGLShadersAPI.Build(vSrc,fSrc,extra:string8): TShader;
 var
  vsh,fsh:GLuint;
  str:PAnsiChar;
  len,res:integer;
  prog:integer;
 function GetShaderError(shader:GLuint;source:string):string;
  var
   i,j,nearLine:integer;
   maxlen:integer;
   errorLog:AnsiString;
   lines:Strings8;
  begin
   glGetShaderiv(shader,GL_INFO_LOG_LENGTH,@maxlen);
   SetLength(errorLog,maxLen);
   {$IFDEF GLES}
   glGetShaderInfoLog(shader,maxLen,@maxLen,PGLChar(errorLog));
   {$ELSE}
   glGetShaderInfoLog(shader,maxLen,@maxLen,PGLChar(errorLog));
   {$ENDIF}
   result:=PAnsiChar(errorLog);
   nearLine:=0;
   for i:=1 to length(result)-6 do
    if (result[i]='(') then begin
     j:=result.IndexOf(')',i+1);
     if (j>i) and (j<i+4) then begin
      nearLine:=Conv.ToInt(copy(result,i+1,j-i-1));
      break;
     end;
    end;

   if source<>'' then
    result:=result+#13#10'Source code:';

   lines:=String8(source).SplitLines;
   if nearLine>=high(lines) then nearLine:=high(lines)-25;
   nearLine:=Max(nearLine-15,0);
   for i:=1 to 25 do begin
    if nearLine<=high(lines) then
     result:=result+Format(#13#10'%3d %s',[nearline+1,lines[nearLine]]);
    inc(nearLine);
   end;
  end;
 begin
  if not GL_VERSION_2_0 then exit(nil);

  vsh:=0;
  fsh:=0;
  prog:=0;
  try
   vsh:=glCreateShader(GL_VERTEX_SHADER);
   if vsh=0 then raise EError.Create('Cannot create vertex shader');
   TrackGLResource(grShader,1);
   str:=PAnsiChar(vSrc);
   len:=length(vSrc);
   glShaderSource(vsh,1,@str,@len);
   glCompileShader(vsh);
   glGetShaderiv(vsh,GL_COMPILE_STATUS,@res);
   if res=0 then
    raise EError.Create('VShader compilation failed: '+GetShaderError(vsh,vSrc));

   fsh:=glCreateShader(GL_FRAGMENT_SHADER);
   if fsh=0 then raise EError.Create('Cannot create fragment shader');
   TrackGLResource(grShader,1);
   str:=PAnsiChar(fSrc);
   len:=length(fSrc);
   glShaderSource(fsh,1,@str,@len);
   glCompileShader(fsh);
   glGetShaderiv(fsh,GL_COMPILE_STATUS,@res);
   if res=0 then
    raise EError.Create('FShader compilation failed: '+GetShaderError(fsh,fSrc));

   prog:=glCreateProgram;
   if prog=0 then raise EError.Create('Cannot create shader program');
   TrackGLResource(grProgram,1);
   glAttachShader(prog,vsh);
   glAttachShader(prog,fsh);
   glLinkProgram(prog);
   glGetProgramiv(prog,GL_LINK_STATUS,@res);
   if res=0 then raise EError.Create('Shader program not linked!');
   // The linked executable survives detaching both temporary stages.
   glDetachShader(prog,vsh);
   glDetachShader(prog,fsh);
   result:=TGLShader.Create(prog);
   prog:=0;
   try
    UpdateShaderProgramLabel(result as TGLShader);
   except
    result.Free;
    raise;
   end;
  finally
   if prog<>0 then begin
    glDeleteProgram(prog);
    TrackGLResource(grProgram,-1);
   end;
   if fsh<>0 then begin
    glDeleteShader(fsh);
    TrackGLResource(grShader,-1);
   end;
   if vsh<>0 then begin
    glDeleteShader(vsh);
    TrackGLResource(grShader,-1);
   end;
  end;
 end;

procedure TGLShadersAPI.UseCustom(shader:TShader);
 begin
  EnsureThreadState;
  isCustom:=true;
  actualVertexLayout:=cardinal(-1); // force painter shader selection when leaving custom mode
  ActivateShader(shader);
 end;

procedure TGLShadersAPI.UseCustomized(colorCalc:String8;numTextures:integer=1);
 var
  idx:integer;
 begin
  EnsureThreadState;
  idx:=customized.IndexOf(colorCalc);
  if idx<0 then begin
   customized.Add(colorCalc);
   idx:=high(customized);
  end;
  ASSERT((idx>=0) and (idx<16));
  pbrCustom:=nil;
  if not Bits.HasAll(curTexMode.lighting,LIGHT_CUSTOMIZED) then stockTexMode:=curTexMode;
  curTexMode.lighting:=idx+LIGHT_CUSTOMIZED;
  curTexmode.stage[2]:=numTextures; // for customized shader this is a placeholder for texture samplers number
  isCustom:=false;
  // At this stage it's not possible to activate shader because we don't know vertex format
  // (actually, customized shader is not a single shader - for each vertex format there will be a separate shader)
  // So it's not possible to set any uniforms until shader is constructed
  SetLength(custUniforms,0);
 end;

procedure TGLShadersAPI.UseTexture(tex:TTexture;uniformName:string8;stage:integer);
 begin
  EnsureThreadState;
  UseTexture(tex,stage);
  SetUniform(uniformName,stage);
  //curTexChanged[stage]:=false; // prevent further processing
 end;

procedure TGLShadersAPI.Reset;
 begin
  UseSimple;
  pbrMaterial:=TModelMaterial.Default;
  pbrColorMap:=nil;
  pbrNormalMap:=nil;
  pbrNormalStrength:=1.0;
  pbrMaterialModified:=true;
  actualTexMode.mode:=0;
  TexMode(0);
  TexMode(1,tblDisable,tblDisable);
  //Apply;
 end;

procedure TGLShadersAPI.SetUniform(name:String8;value:single);
 begin
  if IsCustomized or IsPBRCustomized then begin
   CustomizedUniform(name,'f',value); exit;
  end;
  ASSERT(activeShader<>nil);
  activeShader.SetUniform(name,value);
 end;

procedure TGLShadersAPI.SetUniform(name:String8;value:integer);
 begin
  if IsCustomized or IsPBRCustomized then begin
   CustomizedUniform(name,'i',value); exit;
  end;
  ASSERT(activeShader<>nil);
  activeShader.SetUniform(name,value);
 end;

procedure TGLShadersAPI.SetUniform(name:String8;const value:TVec2);
 begin
  if IsCustomized or IsPBRCustomized then begin
   CustomizedUniform(name,'2',value); exit;
  end;
  ASSERT(activeShader<>nil);
  activeShader.SetUniform(name,value);
 end;

procedure TGLShadersAPI.SetUniform(name:String8;const value:TVec3);
 begin
  if IsCustomized or IsPBRCustomized then begin
   CustomizedUniform(name,'3',value); exit;
  end;
  ASSERT(activeShader<>nil);
  activeShader.SetUniform(name,value);
 end;

procedure TGLShadersAPI.SetUniform(name:String8;const value:TMat4);
 begin
  if IsCustomized or IsPBRCustomized then begin
   CustomizedUniform(name,'m',value); exit;
  end;
  ASSERT(activeShader<>nil);
  activeShader.SetUniform(name,value);
 end;

procedure TGLShadersAPI.SetUniform(name:String8;const value:TMat4d);
 begin
  if IsCustomized or IsPBRCustomized then begin
   CustomizedUniform(name,'M',value); exit;
  end;
  ASSERT(activeShader<>nil);
  activeShader.SetUniform(name,value);
 end;

procedure TGLShadersAPI.SetUniform(name:String8;const value:TQuat);
 begin
  if IsCustomized or IsPBRCustomized then begin
   CustomizedUniform(name,'4',value); exit;
  end;
  ASSERT(activeShader<>nil);
  activeShader.SetUniform(name,value);
 end;

procedure TGLShadersAPI.Shadow(mode:TShadowMapMode;shadowMap:TTexture;depthBias:single);
 begin
  if mode=shadowMainPass then begin
   UseShadowMap(shadowMap,capturedLightViewProjection,depthBias);
   exit;
  end;
  EnsureThreadState;
  shadows.count:=0;
  SetLightFlags(LIGHT_SHADOWMAP,false);
  SetLightFlags(LIGHT_DEPTHPASS,mode=shadowDepthPass);
  if mode=shadowDepthPass then Mem.Clear(capturedLightViewProjection,sizeof(capturedLightViewProjection));
 end;

function ShadowTextureMatrix(const lightViewProjection:TMat4d;depthBias:single):TMat4;
 var
  clipToTexture:TMat4d;
 begin
  Mem.Clear(clipToTexture,sizeof(clipToTexture));
  clipToTexture[0,0]:=0.5; clipToTexture[3,0]:=0.5;
  clipToTexture[1,1]:=0.5; clipToTexture[3,1]:=0.5;
  clipToTexture[2,2]:=0.5; clipToTexture[3,2]:=0.5-depthBias;
  clipToTexture[3,3]:=1;
  result.Init(lightViewProjection*clipToTexture);
 end;

procedure TGLShadersAPI.UseShadowMap(shadowMap:TTexture;const lightViewProjection:TMat4d;
  depthBias:single);
 begin
  EnsureThreadState;
  SetLightFlags(LIGHT_SHADOWMAP,true); // also enable the Simple shader path
  SetLightFlags(LIGHT_DEPTHPASS,false);
  shadows.count:=1;
  shadows.textures[0]:=shadowMap;
  shadows.matrices[0]:=ShadowTextureMatrix(lightViewProjection,depthBias);
  shadows.params[0]:=Vec3(0,-1,0); // legacy map: bias in matrix, no coverage test
  inc(shadowRevision);
 end;

procedure TGLShadersAPI.UseShadowCascades(const cascades:array of TShadowCascade;
  blendWidth,fadeWidth:single);
 var
  i:integer;
 begin
  if (length(cascades)<1) or (length(cascades)>MAX_SHADOW_CASCADES) then
   raise EError.Create('PBR sun shadows require 1 to 3 cascades');
  if (blendWidth<0) or (blendWidth>1) or (fadeWidth<0) or (fadeWidth>1) then
   raise EError.Create('Shadow blend and fade widths must be in 0..1');
  for i:=0 to high(cascades) do begin
   if (cascades[i].texture=nil) or (cascades[i].texture.pixelFormat<>ipfDepth32f) then
    raise EError.Create('Each shadow cascade requires a sampleable depth texture');
   if cascades[i].filterRadius<0 then
    raise EError.Create('Shadow filter radius cannot be negative');
  end;
  EnsureThreadState;
  // The Simple path uses LIGHT_SHADOWMAP only for the legacy single binding.
  SetLightFlags(LIGHT_SHADOWMAP+LIGHT_DEPTHPASS,false);
  shadows.count:=length(cascades);
  for i:=0 to high(cascades) do begin
   shadows.textures[i]:=cascades[i].texture;
   shadows.matrices[i]:=ShadowTextureMatrix(cascades[i].lightViewProjection,0);
   shadows.params[i]:=Vec3(cascades[i].filterRadius,blendWidth,cascades[i].depthBias);
  end;
  shadows.params[high(cascades)].y:=fadeWidth;
  inc(shadowRevision);
 end;

procedure TGLShadersAPI.UseTexture(tex:TTexture;stage:integer);
 begin
  ASSERT((stage>=0) and (stage<TEX_USER_UNITS));
  EnsureThreadState;
  UseUnit(tex,stage);
 end;

procedure TGLShadersAPI.UseUnit(tex:TTexture;texUnit:integer);
 begin
  CheckTextureEpoch;
  if curTextures[texUnit]=tex then begin
   // This texture already used, but maybe it needs update?
   if (tex<>nil) and tex.HasFlag(tfDirty) then
    resourceManagerGL.MakeOnline(tex);
   exit;
  end;
  curTextures[texUnit]:=tex;
  Bits.SetBit(curTexChanged,texUnit);
  if window<>nil then inc(window.stats.texChanges);
 end;

function TGLShadersAPI.SamplerLocation(texUnit:integer):integer;
 begin
  if texUnit<TEX_USER_UNITS then exit(activeShader.uTex[texUnit]);
  case texUnit of
   TEX_UNIT_SHADOWMAP..TEX_UNIT_SHADOWMAP+MAX_SHADOW_CASCADES-1:
    result:=activeShader.uTexShadowMap[texUnit-TEX_UNIT_SHADOWMAP];
   TEX_UNIT_NORMALMAP:result:=activeShader.uNormalMap;
   TEX_UNIT_MODEL_COLOR:if activeShader.pbr then result:=activeShader.uModelColorMap
     else result:=-1;
   else result:=-1;
  end;
 end;

procedure TGLShadersAPI.Apply(vertexLayout:TVertexLayout);
 var
  shader:TGLShader;
  shaderChanged:boolean;
 begin
  EnsureThreadState;
  shaderChanged:=false;
  if not isCustom then
   if (actualTexMode.mode<>curTexMode.mode) or (actualVertexLayout<>vertexLayout.layout) then begin
    actualVertexLayout:=vertexLayout.layout;
    shader:=GetShaderFor;
    if shader<>activeShader then shaderChanged:=true;
    ActivateShader(shader);
    actualTexMode:=curtexMode;
   end;
  ApplyShaderState(shaderChanged);
 end;

// Apply the current program or select a stock program for the GPU mesh layout.
procedure TGLShadersAPI.ApplyMeshLayout(layout:TGpuLayout);
 var
  shader:TGLShader;
  shaderChanged:boolean;
 begin
  EnsureThreadState;
  shaderChanged:=false;
  if not isCustom then begin
   shader:=GetMeshShaderFor(layout);
   shaderChanged:=shader<>activeShader;
   ActivateShader(shader);
   actualTexMode:=curTexMode;
   // The next painter draw must select its own stock program.
   actualVertexLayout:=cardinal(-1);
  end;
  ApplyShaderState(shaderChanged);
 end;

// Shared Apply tail: upload matrices, textures and lights to the active shader.
procedure TGLShadersAPI.ApplyShaderState(shaderChanged:boolean);
 var
  i,loc:integer;
  tex:TTexture;
  cut:single;
 begin
  // The first apply in a depth pass captures the light camera for both draw paths.
  if Bits.HasAll(curTexMode.lighting,LIGHT_DEPTHPASS) and
    Mem.IsZero(capturedLightViewProjection,sizeof(capturedLightViewProjection)) then
   capturedLightViewProjection:=transformationAPI.GetViewMatrix*transformationAPI.GetProjMatrix;
  if transformationAPI.Update then
   inc(matrixRevision);
  ASSERT(activeShader<>nil,'Apply called before any shader was activated');
  if activeShader.matrixRevision<>matrixRevision then
   activeShader.UpdateMatrices(matrixRevision);
  if activeShader.shadowRevision<>shadowRevision then
   activeShader.UpdateShadows(shadowRevision,shadows);
  if IsCustomized then ApplyCustomizedUniforms;
  if (activeShader.customId<>0) and (shaderChanged or custDirty) then begin
   // a program keeps the values of the previous binding: report what this one lacks
   ApplyCustomizedUniforms;
   CheckCustomUniforms;
   custDirty:=false;
  end;
  // The factor can change between draws that use the same shader and textures.
  if (activeShader.uTexFactors>=0) and
     not Mem.Equal(activeShader.texFactors,curTexMode.factor,SizeOf(TTexFactors)) then begin
   glUniform3fv(activeShader.uTexFactors,1,@curTexMode.factor[0]);
   activeShader.texFactors:=curTexMode.factor;
  end;
  // Transparent fragments: dropped, except in blMove where they replace the target
  if activeShader.uAlphaCut>=0 then begin
   if renderTargetAPI.CurrentBlendMode=blMove then cut:=ALPHA_CUT_NONE
    else cut:=ALPHA_CUT_DEFAULT;
   if activeShader.alphaCut<>cut then begin
    glUniform1f(activeShader.uAlphaCut,cut);
    activeShader.alphaCut:=cut;
   end;
  end;
  // Textures: engine units go through the same cache as user stages
  for i:=0 to shadows.count-1 do
   if activeShader.uTexShadowMap[i]>=0 then
    UseUnit(shadows.textures[i],TEX_UNIT_SHADOWMAP+i);
  if activeShader.uNormalMap>=0 then begin
   if activeShader.pbr then UseUnit(pbrNormalMap,TEX_UNIT_NORMALMAP)
    else if normalMapTex<>nil then UseUnit(normalMapTex,TEX_UNIT_NORMALMAP);
  end;
  if activeShader.pbr and (activeShader.uModelColorMap>=0) then
   UseUnit(pbrColorMap,TEX_UNIT_MODEL_COLOR);
  for i:=0 to high(curTextures) do begin
   if Bits.Get(curTexChanged,i) then begin
    Bits.SetBit(curTexChanged,i,false);
    tex:=curTextures[i];
    if tex<>nil then begin
     while tex.parent<>nil do tex:=tex.parent;
     resourceManagerGL.BindToUnit(tex,i);
     loc:=SamplerLocation(i);
     if loc>=0 then begin
      glUniform1i(loc,i);
      CheckForGLError(421);
     end;
    end;
   end;
  end;

  if activeShader.pbr then begin
   if shaderChanged or directLightModified then begin
    activeShader.SetUniform(activeShader.uLightDir,pbrLightDir);
    activeShader.SetUniform(activeShader.uLightColor,pbrLightColor);
    directLightModified:=false;
   end;
   if shaderChanged or ambientLightModified then begin
    activeShader.SetUniform(activeShader.uAmbientColor,pbrAmbientColor);
    ambientLightModified:=false;
   end;
   if activeShader.uCameraPos>=0 then
    activeShader.SetUniform(activeShader.uCameraPos,transformationAPI.CameraPos);
   if shaderChanged or pbrMaterialModified then begin
    with pbrMaterial do begin
     glUniform4f(activeShader.uBaseColor,baseColor.x,baseColor.y,baseColor.z,baseColor.w);
     glUniform4f(activeShader.uPBRParams,roughness,metallic,specular,alphaCutoff);
     activeShader.SetUniform(activeShader.uEmission,Emission);
     glUniform1i(activeShader.uUseCoverage,ord(alphaMode<>TModelAlphaMode.Opaque));
    end;
    glUniform1f(activeShader.uNormalStrength,pbrNormalStrength);
    pbrMaterialModified:=false;
   end;
   exit;
  end;
  // Simple and custom programs use the legacy light and tint uniforms.
  if shaderChanged or directLightModified then begin
   activeShader.SetUniform(activeShader.uLightDir,directLightDir);
   activeShader.SetUniform(activeShader.uLightColor,TShader.VectorFromColor3(directLightColor));
   directLightModified:=false;
  end;
  if shaderChanged or ambientLightModified then begin
   activeShader.SetUniform(activeShader.uAmbientColor,TShader.VectorFromColor3(ambientLightColor));
   ambientLightModified:=false;
  end;
  if shaderChanged or materialModified then begin
   activeShader.SetUniform(activeShader.uMaterialColor,TShader.VectorFromColor3(materialColor));
   materialModified:=false;
  end;
  if (shaderChanged or normalMapModified) and (activeShader.uNormalMap>=0) then begin
   if activeShader.uNormalStrength>=0 then
    glUniform1f(activeShader.uNormalStrength,normalStrength);
   normalMapModified:=false;
  end;
 end;

procedure TGLShadersAPI.ActivateShader(shader:TShader);
 var
  stage,loc:integer;
  glShader:TGLShader;
 begin
  glShader:=shader as TGLShader;
  if glShader=activeShader then exit;
  activeShader:=glShader;
  if window<>nil then inc(window.stats.shaderChanges);
  glUseProgram(activeShader.handle);
  // GL keeps texture bindings across program changes. Only the sampler
  // belongs to the program. Never queue a cached pointer for a later draw:
  // another window may release it immediately after the epoch check.
  CheckTextureEpoch;
  for stage:=0 to high(curTextures) do
   if (curTextures[stage]<>nil) and not Bits.Get(curTexChanged,stage) then begin
    loc:=SamplerLocation(stage);
    if loc>=0 then glUniform1i(loc,stage);
   end;
 end;

end.
