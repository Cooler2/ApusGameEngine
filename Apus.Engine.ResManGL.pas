// OpenGL-based texture classes and texture manager
//
// Copyright (C) 2011 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

{$I defines.inc}
unit Apus.Engine.ResManGL;
interface
 uses Apus.Engine.API, Apus.Images, Apus.Core, Types, Apus.Engine.Resources, Apus.Threads, SyncObjs;
const
 // Texture unit layout. Every GL target has 32 units at least (GLES 3.0: 32, GL 3.3: 48).
 // Units below the scratch one are bound only by BindToUnit (from the shaders API), so the
 // bound-texture cache and the shaders API always agree on what a unit holds
 TEX_USER_UNITS     = 16; // stages 0..15 of IShader.UseTexture
 TEX_UNIT_SHADOWMAP = 16; // 16..19 - shadow maps
 TEX_UNIT_NORMALMAP = 20;
 TEX_UNIT_MODEL_COLOR = 21;
 TEX_UNIT_SCRATCH   = 31; // uploads, texture parameters, readback: never sampled
type
 // Live engine-owned GL names, plus the borrowed layer adapters owned by arrays.
 TGLResourceKind=(grTexture,grLayer,grFramebuffer,grRenderbuffer,grVB,grIB,grShader,grProgram,grVAO);
 TGLResourceCounts=array[TGLResourceKind] of integer;
 TDirtyRects=array of TRect;
 // OpenGL texture object with CPU-side storage and upload/sync helpers.
 // Managed by TGLResourceManager, can also represent RT/depth/array layers.
 // OpenGL texture
 TGLTexture=class(TTexture)
 const
  MAX_LEVEL = 15;  // maximal number of supported mip level [0..MAX_LEVEL]
 var
  texname:cardinal;
  realWidth,realHeight:integer; // real dimensions of underlying texture object (can be larger than requested)
  filter:TTexFilter;
  constructor Create;
  procedure Clear(color:cardinal=$808080); override;
  destructor Destroy; override;
  procedure ClearPart(mipLevel:byte;x,y,width,height:integer;color:cardinal); override;
  procedure CloneFrom(src:TTexture); override;
  procedure MakeImmutable; override;
  procedure PrepareContentExchange(donor:TTexture); override;
  procedure ExchangeContent(donor:TTexture); override;
  procedure CheckTargetOwner;
  procedure SetAsRenderTarget; virtual;
  procedure Lock(miplevel:byte=0;mode:TlockMode=lmReadWrite;r:PRect=nil); override; // level 0 is the top one
  procedure AddDirtyRect(rect:TRect;level:integer); override;
  procedure GenerateMipMaps(count:byte); override;
  procedure Unlock; override;
  function GetRawImage:TRawImage; override; // create a RAW image and assign it to the top texture level (only while the texture is locked!!!)
  function Describe:string;
  procedure SetFilter(filter:TTexFilter); override;
  procedure Dump(filename:string8=''); override;
  function GetLayer(layer:integer):TTexture; override;
  procedure LockLayer(index:integer;miplevel:byte=0;mode:TLockMode=lmReadWrite;r:PRect=nil); override;
  // Direct upload - destroys internal storage
  procedure Upload(pixelData:pointer;pitch:integer;pixelFormat:TImagePixelFormat); override;
  procedure Upload(mipLevel:byte;pixelData:pointer;pitch:integer;pixelFormat:TImagePixelFormat); override;
  procedure UploadPart(mipLevel:byte;x,y,width,height:integer;pixelData:pointer;pitch:integer;pixelFormat:TImagePixelFormat); override;

 protected
  // Storage fields (GL object, CPU copy, upload state) are swapped by ExchangeContent:
  // a new one must be added there too
  cs:TCriticalSection;
  // RW-lock for multi-window access to shared mutable textures.
  // OS-assisted (SRWLock on Windows, pthread_rwlock_t on Linux) — no busy-wait.
  // Only used when NeedSyncForRead/Write returns true (multiWindowMode=true).
  rwLock:TRWLock;
  writeSync:boolean; // paired even if multiWindowMode changes during a lock
  ownerThread:TThreadIdent; // for tfThreadLocal: thread that owns this texture (debug checks)
  online:boolean; // true when image data is uploaded and ready to use (uv's are valid), false when local image data was modified and should be uploaded
  realData:array[0..MAX_LEVEL] of ByteArray; // internal storage of texture data
  layerOwner:TGLTexture; // borrowed back pointer on CPU-only array adapters
  fboOwner:TThreadIdent;
  fbo:cardinal; // framebuffer object (for a render target texture)
  rbo:cardinal; // renderbuffer object - for a render target texture with a depth buffer attached (but not for depth buffer textures)
  // Define area of the internal storage which is recently updated and need to be uploaded
  dirty:array[0..MAX_LEVEL] of TDirtyRects; // allocated only for CPU edits
  dCount:array[0..MAX_LEVEL] of integer; // per each mip level
  // Which levels of internal storage are obsolete
  realDataObsolete:array[0..MAX_LEVEL] of boolean;
  pendingUploads:integer;
  // RW-lock protocol: acquire before modifying texture data, release after
  procedure BeginRead; // shared read lock (many concurrent readers allowed)
  procedure EndRead;
  procedure BeginWrite; // exclusive write lock (blocks until all readers done)
  procedure EndWrite;
  procedure ForgetBindings; override;
  procedure SetLabel; // submit name as label for OpenGL
  procedure UpdateFilter;
  procedure ReleaseTextureName;
  procedure InitStorage; virtual; // allocate GL texture object (if needed)
  procedure UploadInternalData; virtual; // upload modified internal storage data (using dirty rects)
  procedure FreeData; virtual;
  procedure Bind; virtual; // to the active unit
  procedure BindScratch; // to the scratch unit: for work on the texture, not for sampling
  function IsBound(stage:integer):boolean; virtual;
  function GetTextureTarget:integer; virtual;
  procedure InvalidateInternalLevel(mipLevel:integer); virtual;
  procedure InvalidateGeneratedLevels;
  // Download texture data into the internal storage
  procedure DownloadLevel(mipLevel:integer); virtual;
  procedure EnsureWritable(opName:string8); inline;
  procedure EnsureNotCompressed(opName:string8);
 end;

 // OpenGL-backed vertex buffer wrapper.
 // Created/freed by TGLResourceManager and used by renderDevice.
 TVertexBufferGL=class(TVertexBuffer)
  procedure Upload(fromVertex,numVertices:integer;vertexData:pointer); override;
  destructor Destroy; override;
  procedure Resize(newCount:integer); override;
  procedure PublishUpdate; override;
  procedure WaitForPublish; override;
  procedure ResetPublishState; override;
 protected
  buffer:cardinal;
  usage:cardinal;
  publishedSync:pointer;
 end;

 // OpenGL-backed index buffer wrapper.
 // Created/freed by TGLResourceManager and used by renderDevice.
 TIndexBufferGL=class(TIndexBuffer)
  procedure Upload(fromIndex,numIndices:integer;indexData:pointer); override;
  destructor Destroy; override;
  procedure Resize(newCount:integer); override;
  procedure PublishUpdate; override;
  procedure WaitForPublish; override;
  procedure ResetPublishState; override;
 protected
  buffer:cardinal;
  usage:cardinal;
  publishedSync:pointer;
 end;

 // Texture array/3D-texture adapter over TGLTexture.
 // Exposes per-layer lock/upload while sharing one GL object.
 // Used for both 2D texture arrays and 3D textures
 TGLTextureArray=class(TGLTexture)
  constructor Create(numLayers:integer);
  destructor Destroy; override;
  procedure MakeImmutable; override;
  function GetLayer(layer:integer):TTexture; override;
  procedure LockLayer(index:integer;miplevel:byte=0;mode:TLockMode=lmReadWrite;r:PRect=nil); override;
  procedure Lock(miplevel:byte=0;mode:TLockMode=lmReadWrite;r:PRect=nil); overload; override; // use LockLayer
  procedure AddDirtyRect(index:integer;rect:TRect); overload; virtual;
  procedure AddDirtyRect(rect:TRect;level:integer); overload; override;
  procedure Unlock; override;
  procedure Dump(filename:string8=''); override;
 protected
  layers:array of TGLTexture; // per-layer adapters sharing this GL object
  lockedLayer:integer;
  procedure FreeData; override;
  procedure UploadInternalData; override;
  function GetTextureTarget:integer; override;
 end;

 // Central OpenGL resource owner: textures, buffers, RT attachments.
 // Implements IResourceManager and owns most GL objects (textures, FBO/RBO, VBO/IBO).
 // Must be shut down while GL context is still current.
 TGLResourceManager=class(TInterfacedObject,IResourceManager)
  maxTextureSize,maxRTsize,maxRBsize,maxLayers,max3D:integer;

  constructor Create;
  destructor Destroy; override;

  function AllocImage(width,height:integer;PixFmt:TImagePixelFormat;
                flags:cardinal;name:String8):TTexture; overload;
  function AllocImage(width,height,mipLevels:integer;PixFmt:TImagePixelFormat;
     flags:cardinal;name:String8):TTexture; overload;
  procedure ResizeImage(var img:TTexture;newWidth,newHeight:integer);
  procedure AttachDepthBuffer(tex:TTexture;dBuf:TTexture);
  procedure FreeImage(var image:TTexture);


  // Allocate texture array
  function AllocArray(width,height:integer;PixFmt:TImagePixelFormat;
                arraySize:integer;flags:cardinal;name:String8):TGLTextureArray;

  procedure MakeOnline(img:TTexture);
  // Upload and bind for sampling: only the shaders API binds units below TEX_UNIT_SCRATCH
  procedure BindToUnit(img:TTexture;texUnit:integer);
  procedure SetTexFilter(img:TTexture;filter:TTexFilter);

  function QueryParams(width,height:integer;format:TImagePixelFormat;usage:integer):boolean;

  // Helper functions (for debugging/getting info)
  function GetStatus(line:byte):string;

  // Create a dump of video memory usage and allocation
  procedure Dump(st:string='');

  // Data buffers
  function AllocVertexBuffer(layout:TVertexLayout;numVertices:integer;
    usage:TBufferUsage=buStatic;flags:cardinal=0):TVertexBuffer;
  function AllocRawVertexBuffer(strideBytes,numVertices:integer;
    usage:TBufferUsage=buStatic;flags:cardinal=0):TVertexBuffer;
  procedure UseVertexBuffer(vb:TVertexBuffer);
  function AllocIndexBuffer(indCount:integer;elementSize:integer=2;
    usage:TBufferUsage=buStatic;flags:cardinal=0):TIndexBuffer;
  procedure UseIndexBuffer(ib:TIndexBuffer);
  procedure FreeBuffer(buf:TEngineBuffer);

 protected
  //CurTag:integer;
  //data:TObject;
  //texFilters:array[0..15] of TTexFilter;
  procedure FreeVidMem; // TODO: implement GPU memory eviction; empty stub
  procedure FreeMetaTexSpace(n:integer); // obsolete: was meant to free space in a metatexture (removed); empty and unused - remove
  procedure ValidateImageSize(w,h:integer;fmt:TImagePixelFormat;flags:cardinal);
  procedure AllocRenderTarget(tex:TGLTexture;flags:cardinal);
 end;

 var
  resourceManagerGL:TGLResourceManager;
  // Max anisotropy for textures with the fltAnisotropic filter, clamped to the GPU limit.
  // Takes effect when a texture filter is set. Without anisotropic filtering support
  // (GL 4.6, ARB/EXT_texture_filter_anisotropic) fltAnisotropic works as fltTrilinear.
  anisotropyLevel:single=8;

 type
  // Optional features above the GL 3.3 / ES 3.0 baseline, each with a baseline fallback.
  // Detected by the context version first, by the extension second
  TGLFeatures=record
   rgba16fTarget:boolean; // also required for automatic mip generation on ES
   dsa:boolean;          // direct state access (GL 4.5, ARB_direct_state_access)
   clearTexture:boolean; // glClearTexImage/glClearTexSubImage (GL 4.4, ARB_clear_texture)
  end;
 var
  // May be changed at run time (tests check both paths in one process)
  glFeatures:TGLFeatures;
  // Grows on GL texture deletion, replacement or cross-context publication. Texture
  // caches are per thread (per GL context) and compare objects: a cache made at another
  // value may hold a freed object or a stale name, so it is dropped
  textureEpoch:integer;

 function GLResourceCounts:TGLResourceCounts;
 function GLResourceStatus:string;
 procedure TrackGLResource(kind:TGLResourceKind;delta:integer);
 procedure EnterGLThread;
 // Exclusive handoff of a standalone 2D texture. Finish readers first,
 // call on the writer context, then signal readers to bind it again.
 procedure PublishGLTexture(img:TTexture);
 procedure DrainGLReleases(closing:boolean=false);

 // baseline=true turns all features off (TGLContextRequest.baseline, -GLBASELINE)
 procedure DetectGLFeatures(baseline:boolean);

 // Load image from file (TGA or JPG), result is expected in given pixel format or source pixel format
// function LoadFromFile(filename:string;format:TImagePixelFormat=ipfNone):TDxManagedTexture;

 {$IFDEF GLES}
 // GLES has no reliable BGRA texture/readback format: swap R/B on CPU instead.
 // Shared with Apus.Engine.OpenGL (backbuffer readback).
 procedure SwapRedBlue8888(data:pointer;pixelCount:integer);
 {$ENDIF}

implementation
 uses Apus.Lib, SysUtils, TypInfo, Apus.GfxFormats, Apus.Engine.ShadersGL,
   {$IFDEF GLDESKTOP}dglOpenGL{$ENDIF}
   {$IFDEF GLES}dglOpenGLES{$ENDIF}
   ,
  Apus.Classes,
  Apus.Conv,
  Apus.Engine.RobotAPI,
  Apus.Files,
  Apus.Engine.Graphics,
  Apus.Log;

{ How it works: whenever possible, textures are created as plain
  memory data buffers. On MakeOnline the data is transferred
  into GL textures. This usually happens right before drawing
  (and in the render thread), thus avoiding multithreading issues.
}

const
 // depth renderbuffers of render targets: sized format, same before and after a resize (ES 3.0 requires a sized one)
 DEPTH_RB_FORMAT = GL_DEPTH_COMPONENT24;

type
 // Framebuffer names belong to a single context. The texture and renderbuffer
 // are shared and may outlive that context, or be released on a different one.
 TFramebufferEntry=record
  owner:TThreadIdent;
  tex:TGLTexture; // nil after a foreign release, until the owner drains it
  handle:cardinal;
 end;

var
 live:TGLResourceCounts;
 framebuffers:array of TFramebufferEntry;
 deferredImages:TTextures;
 pendingImages,pendingFBO:integer;
 mainThreadId:TThreadIdent;
 cSect:TLock; // allocation, last release and context-local framebuffer registry
 lastErrorTime:int64;
 errorTr:integer;

 maxAnisotropy:single=-1; // GPU limit for GL_TEXTURE_MAX_ANISOTROPY: 0 - not supported, -1 - not queried yet

threadvar
 glThread:boolean;
 // Mirror of the texture state of the calling thread's GL context: each window thread
 // has its own context, a shared cache made one thread skip binds the other one did
 activeTex:integer; // currently active texture unit
 boundTex2D:array[0..TEX_UNIT_SCRATCH] of TTexture; // current texture bound
 boundTex3D:array[0..TEX_UNIT_SCRATCH] of TTexture;
 boundTex2D_Arr:array[0..TEX_UNIT_SCRATCH] of TTexture;
 boundEpoch:integer; // textureEpoch the bound textures above are valid for

{$REGION UTILS}
function InMainThread:boolean; inline;
begin
 result:=GetCurrentThreadID=mainThreadID;
end;

procedure CheckForGLError(msg:string); forward;

procedure TrackGLResource(kind:TGLResourceKind;delta:integer);
 begin
  Atomic.Add(live[kind],delta);
 end;

function GLResourceCounts:TGLResourceCounts;
 var k:TGLResourceKind;
 begin
  for k:=low(k) to high(k) do result[k]:=Atomic.Load(live[k]);
 end;

function GLResourceStatus:string;
 var counts:TGLResourceCounts;
 begin
  counts:=GLResourceCounts;
  result:=Format('textures=%d layers=%d FBO=%d RBO=%d VB=%d IB=%d shaders=%d programs=%d VAO=%d',
    [counts[grTexture],counts[grLayer],counts[grFramebuffer],counts[grRenderbuffer],
     counts[grVB],counts[grIB],counts[grShader],counts[grProgram],counts[grVAO]]);
 end;

procedure EnterGLThread;
 begin
  glThread:=true;
  glPixelStorei(GL_UNPACK_ALIGNMENT,1);
  glPixelStorei(GL_PACK_ALIGNMENT,1);
 end;

procedure CreateFramebuffer(tex:TGLTexture);
 var i:integer;
 begin
  // AllocRenderTarget holds cSect. Reserve the entry before acquiring a GL name.
  i:=length(framebuffers);
  SetLength(framebuffers,i+1);
  glGenFramebuffers(1,@tex.fbo);
  if tex.fbo=0 then begin
   SetLength(framebuffers,i);
   CheckForGLError('GenFramebuffer');
   raise EError.Create('Cannot create framebuffer');
  end;
  tex.fboOwner:=GetCurrentThreadID;
  framebuffers[i].owner:=tex.fboOwner;
  framebuffers[i].handle:=tex.fbo;
  framebuffers[i].tex:=tex;
  TrackGLResource(grFramebuffer,1);
 end;

procedure DeleteFramebuffer(i:integer);
 begin
  ASSERT(framebuffers[i].owner=GetCurrentThreadID);
  glDeleteFramebuffers(1,@framebuffers[i].handle);
  TrackGLResource(grFramebuffer,-1);
  if framebuffers[i].tex<>nil then begin
   framebuffers[i].tex.fbo:=0;
   framebuffers[i].tex.fboOwner:=0;
  end else Atomic.Dec(pendingFBO);
  framebuffers[i]:=framebuffers[high(framebuffers)];
  SetLength(framebuffers,high(framebuffers));
 end;

procedure ReleaseFramebuffer(tex:TGLTexture);
 var i:integer;
 begin
  cSect.Enter;
  try
   for i:=high(framebuffers) downto 0 do
    if framebuffers[i].tex=tex then begin
     if framebuffers[i].owner=GetCurrentThreadID then DeleteFramebuffer(i)
     else begin
      framebuffers[i].tex:=nil;
      Atomic.Inc(pendingFBO);
     end;
     exit;
    end;
  finally
   cSect.Leave;
  end;
 end;

procedure DrainGLReleases(closing:boolean);
 var
  i:integer;
  images:TTextures;
 begin
  if not closing and (Atomic.Load(pendingFBO)=0) and
     (not InMainThread or (Atomic.Load(pendingImages)=0)) then exit;
  cSect.Enter;
  try
   if InMainThread then begin
    images:=deferredImages;
    deferredImages:=nil;
    Atomic.Exchange(pendingImages,0);
   end;
   for i:=high(framebuffers) downto 0 do
    if (framebuffers[i].owner=GetCurrentThreadID) and
       (closing or (framebuffers[i].tex=nil)) then DeleteFramebuffer(i);
  finally
   cSect.Leave;
  end;
  for i:=0 to high(images) do resourceManagerGL.FreeImage(images[i]);
  if closing then begin
   glThread:=false;
   activeTex:=0;
   Mem.Clear(boundTex2D,sizeof(boundTex2D));
   Mem.Clear(boundTex3D,sizeof(boundTex3D));
   Mem.Clear(boundTex2D_Arr,sizeof(boundTex2D_Arr));
  end;
 end;

procedure TrackArrayBufferBinding(buffer:cardinal); inline;
 var
  tracker:IRenderDeviceBindTracking;
 begin
  if (renderDevice<>nil) and Supports(renderDevice,IRenderDeviceBindTracking,tracker) then
   tracker.TrackArrayBufferBinding(buffer);
 end;

procedure TrackElementBufferBinding(buffer:cardinal); inline;
 var
  tracker:IRenderDeviceBindTracking;
 begin
  if (renderDevice<>nil) and Supports(renderDevice,IRenderDeviceBindTracking,tracker) then
   tracker.TrackElementBufferBinding(buffer);
 end;

procedure SetGLObjectLabel(identifier,name:cardinal;const labelText:String8); inline;
begin
 // Stage 7: labeling is best-effort, never required for rendering correctness.
 {$IFDEF GLES}
 // Core glObjectLabel doesn't exist in ES 3.0; only the GL_KHR_debug extension form does.
 if (name<>0) and (labelText<>'') and (@glObjectLabelKHR<>nil) then
  glObjectLabelKHR(identifier,name,length(labelText),@labelText[1]);
 {$ELSE}
 if (name<>0) and (labelText<>'') and (@glObjectLabel<>nil) then
  glObjectLabel(identifier,name,length(labelText),@labelText[1]);
 {$ENDIF}
end;

function ShortGLLabel(const preferred,prefix:String8;id:cardinal;maxLen:integer=12):String8; inline;
 begin
  if preferred<>'' then
   result:=preferred
  else
   result:=prefix+IntToStr(id);
  if length(result)>maxLen then
   result:=copy(result,1,maxLen);
 end;

function BuildVBLabel(vb:TVertexBufferGL):String8; inline;
 begin
  result:=ShortGLLabel(vb.debugName,'vb',vb.buffer,12);
 end;

function BuildIBLabel(ib:TIndexBufferGL):String8; inline;
 begin
  result:=ShortGLLabel(ib.debugName,'ib',ib.buffer,12);
 end;


procedure ActiveTextureUnit(u:integer);
 begin
  ASSERT((u>=0) and (u<=TEX_UNIT_SCRATCH));
  glActiveTexture(GL_TEXTURE0+u);
  activeTex:=u;
 end;

// Force every context to rebind after deletion, replacement or publication.
procedure InvalidateTextureCaches;
 begin
  Atomic.Inc(textureEpoch);
 end;

procedure DetectGLFeatures(baseline:boolean);
 {$IFDEF GLES}
 var i,count:GLint;
     ext:AnsiString;
 {$ENDIF}
 begin
  Mem.Clear(glFeatures,sizeof(glFeatures));
  {$IFDEF GLES}
  glGetIntegerv(GL_NUM_EXTENSIONS,@count);
  for i:=0 to count-1 do begin
   ext:=PAnsiChar(glGetStringi(GL_EXTENSIONS,i));
   if (ext='GL_EXT_color_buffer_float') or (ext='GL_EXT_color_buffer_half_float') then
    glFeatures.rgba16fTarget:=true;
  end;
  {$ELSE}
  glFeatures.rgba16fTarget:=true;
  {$ENDIF}
  {$IFDEF GLDESKTOP}
  if not baseline then begin
   glFeatures.dsa:=(GL_VERSION_4_5 or GL_ARB_direct_state_access) and (@glTextureSubImage2D<>nil);
   glFeatures.clearTexture:=(GL_VERSION_4_4 or GL_ARB_clear_texture) and (@glClearTexSubImage<>nil);
  end;
  {$ENDIF}
  Log.Force('GL features: DSA=%s, clear texture=%s%s',[BoolToStr(glFeatures.dsa,true),
   BoolToStr(glFeatures.clearTexture,true),IfThen(baseline,' (baseline only)','')]);
 end;

procedure CheckForGLError(msg:string); //inline;
var
 error:cardinal;
 t:int64;
begin
 error:=glGetError;
 if error<>GL_NO_ERROR then {try
  t:=CoreTime.Ticks;
  if t<lastErrorTime+1000 then inc(errorTr)
   else errorTr:=0;
  if errorTr<5 then begin
   lastErrorTime:=t;
   Log.Force('GLI Error ('+msg+') '+inttostr(error)+' '+GetCallStack);
  end else}
   raise EError.Create('GLI Error ('+msg+') '+inttostr(error));
{ except
 end;}
end;

{$IFDEF GLES}
// glGetTexImage doesn't exist in GLES: read back through a scratch FBO instead.
// Unoptimized (allocates/frees an FBO per call) - only used by Dump/DownloadLevel debug paths.
procedure GLESReadTexImage(target:cardinal;texName:cardinal;level:integer;width,height:integer;
   format,dataType:cardinal;dest:pointer;layer:integer=0);
 var
  fbo:cardinal;
  prevFBO,y:integer;
  row:array of single;
 begin
  glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING,@prevFBO);
  glGenFramebuffers(1,@fbo);
  if fbo<>0 then TrackGLResource(grFramebuffer,1);
  try
   glBindFramebuffer(GL_READ_FRAMEBUFFER,fbo);
   if (target=GL_TEXTURE_2D_ARRAY) or (target=GL_TEXTURE_3D) then
    glFramebufferTextureLayer(GL_READ_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,texName,level,layer)
   else
    glFramebufferTexture2D(GL_READ_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,target,texName,level);
   if glCheckFramebufferStatus(GL_READ_FRAMEBUFFER)<>GL_FRAMEBUFFER_COMPLETE then
    raise EWarning.Create('Texture format unavailable for GLES readback');
   if dataType=GL_HALF_FLOAT then begin
    // ES floating point attachments allow RGBA/FLOAT readback. Convert one row at a time.
    SetLength(row,width*4);
    for y:=0 to height-1 do begin
     glReadPixels(0,y,width,1,GL_RGBA,GL_FLOAT,@row[0]);
     ConvertLine(row[0],PByte(dest)^,ipfQuad32f,ipfQuad16f,width);
     dest:=pointer(UIntPtr(dest)+UIntPtr(width*8));
    end;
   end else
    glReadPixels(0,0,width,height,format,dataType,dest);
   CheckForGLError('texture readback');
  finally
   glBindFramebuffer(GL_READ_FRAMEBUFFER,cardinal(prevFBO));
   glDeleteFramebuffers(1,@fbo);
   if fbo<>0 then TrackGLResource(grFramebuffer,-1);
  end;
 end;

// GLES has no reliable BGRA readback format: read as RGBA then swap R/B on CPU.
procedure SwapRedBlue8888(data:pointer;pixelCount:integer);
 var
  p:PByteArray;
  i:integer;
  b:byte;
 begin
  p:=data;
  for i:=0 to pixelCount-1 do begin
   b:=p[i*4];
   p[i*4]:=p[i*4+2];
   p[i*4+2]:=b;
  end;
 end;

// ipfARGB/ipfXRGB source data is B,G,R,A in memory but uploaded as GL_RGBA under
// GLES (no BGRA texture format there): swap into a scratch copy before upload.
// TODO: swizzle - use GL_TEXTURE_SWIZZLE_* instead of a per-upload CPU copy where supported.
function BGRAToRGBACopy(src:pointer;pixelCount:integer):pointer;
 begin
  GetMem(result,pixelCount*4);
  Move(src^,result^,pixelCount*4);
  SwapRedBlue8888(result,pixelCount);
 end;
{$ENDIF}

const
 // Block-compressed formats: pixelSize[] holds the size of a 4x4 block, and the data
 // can only be uploaded a whole level at a time (glCompressedTexImage2D)
 DXTformats = [ipfDXT1,ipfDXT2,ipfDXT3,ipfDXT5];
 compressedFormats = DXTformats+[ipfPVRTC];

// Pitch and size of the internal storage for one mip level of the given dimensions
procedure GetLevelSize(ipf:TImagePixelFormat;width,height:integer;out pitch,size:integer);
 begin
  if (width<=0) or (height<=0) or (pixelSize[ipf]=0) then
   raise EWarning.Create('Invalid texture size or format');
  if ipf in DXTformats then begin
   width:=(width-1) div 4+1;
   height:=(height-1) div 4+1;
  end;
  // Check before multiplying: even a valid GL size can exceed the signed
  // byte offsets used by Lock, dirty rectangles and the image API.
  if (int64(width)*pixelSize[ipf]+7) div 8>High(integer) div height then
   raise EWarning.Create('Texture level exceeds the image size limit');
  pitch:=(int64(width)*pixelSize[ipf]+7) div 8;
  size:=pitch*height;
 end;

procedure CheckRegion(tex:TGLTexture;level,x,y,w,h:integer);
 begin
  if (level<0) or (level>tex.mipmaps) or (x<0) or (y<0) or (w<=0) or (h<=0) or
     (x>Max(tex.width shr level,1)-w) or (y>Max(tex.height shr level,1)-h) then
   raise EWarning.Create('Invalid texture region: '+tex.name);
 end;

procedure CheckRect(tex:TGLTexture;level:integer;const r:TRect);
 begin
  // Both ends are inclusive. Check coordinates before doing any arithmetic.
  if (r.left<0) or (r.top<0) or (r.left>r.right) or (r.top>r.bottom) or
     (r.right>=Max(tex.width shr level,1)) or (r.bottom>=Max(tex.height shr level,1)) then
   raise EWarning.Create('Invalid texture rectangle: '+tex.name);
 end;

// S3TC is an extension even on desktop GL: without it the driver rejects the internal format
function CompressedFormatSupported(ipf:TImagePixelFormat):boolean;
 begin
  {$IFDEF GLDESKTOP}
  result:=(ipf in DXTformats) and GL_EXT_texture_compression_s3tc;
  {$ELSE}
  // GetGLFormat has no ES mapping for S3TC. Reject at allocation so a
  // failed load can be retried before it reaches the next drawing pass.
  result:=ipf=ipfPVRTC;
  {$ENDIF}
 end;

procedure GetGLformat(ipf:TImagePixelFormat;out format,dataType,internalFormat:cardinal);
begin
 case ipf of
  ipfQuad16f:begin
   internalFormat:=GL_RGBA16F;
   format:=GL_RGBA;
   dataType:=GL_HALF_FLOAT;
  end;
  {$IFNDEF GLES}
  ipf8Bit:begin
   internalFormat:=4;
   format:=GL_COLOR_INDEX;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfRGB:begin
   internalFormat:=GL_RGB8;
   format:=GL_BGR;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfARGB:begin
   internalFormat:=GL_RGBA8;
   format:=GL_BGRA;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfXRGB:begin
   internalFormat:=GL_RGB8;
   format:=GL_BGRA;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfMono8:begin
   internalFormat:=GL_R8;
   format:=GL_RED;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfMono8u:begin
   internalFormat:=GL_R8UI;
   format:=GL_RED_INTEGER;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfMono16:begin
   internalFormat:=GL_R16;
   format:=GL_RED;
   dataType:=GL_UNSIGNED_SHORT;
  end;
  ipfMono16s:begin
   internalFormat:=GL_R16_SNORM;
   format:=GL_RED;
   dataType:=GL_SHORT;
  end;
  ipfMono16i:begin
   internalFormat:=GL_R16I;
   format:=GL_RED_INTEGER;
   dataType:=GL_SHORT;
  end;
  ipfMono32f:begin
   internalFormat:=GL_R32F;
   format:=GL_RED;
   dataType:=GL_FLOAT;
  end;
  ipfDuo32f:begin
   internalFormat:=GL_RG32F;
   format:=GL_RG;
   dataType:=GL_FLOAT;
  end;
  ipfQuad32f:begin
   internalFormat:=GL_RGBA32F;
   format:=GL_RGBA;
   dataType:=GL_FLOAT;
  end;
  ipfDuo8:begin
   internalFormat:=GL_RG8;
   format:=GL_RG;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipf565:begin
   internalFormat:=GL_RGB5;
   format:=GL_RGB;
   dataType:=GL_UNSIGNED_SHORT_5_6_5;
  end;
  ipf1555:begin
   internalFormat:=GL_RGB5_A1;
   format:=GL_RGBA;
   dataType:=GL_UNSIGNED_SHORT_5_5_5_1;
  end;
  ipf4444:begin
   internalFormat:=GL_RGBA4;
   format:=GL_RGBA;
   dataType:=GL_UNSIGNED_SHORT_4_4_4_4_REV;
  end;
  ipf4444r:begin
   internalFormat:=GL_RGBA4;
   format:=GL_RGBA;
   dataType:=GL_UNSIGNED_SHORT_4_4_4_4;
  end;
  ipfDXT1:begin
   internalFormat:=GL_COMPRESSED_RGBA_S3TC_DXT1_EXT;
   format:=internalFormat;  // not used: compressed data is uploaded with glCompressedTexImage2D
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfDXT3:begin
   internalFormat:=GL_COMPRESSED_RGBA_S3TC_DXT3_EXT;
   format:=internalFormat;  // not used: compressed data is uploaded with glCompressedTexImage2D
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfDXT5:begin
   internalFormat:=GL_COMPRESSED_RGBA_S3TC_DXT5_EXT;
   format:=internalFormat;  // not used: compressed data is uploaded with glCompressedTexImage2D
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfA4:begin
   internalFormat:=GL_ALPHA4;
   format:=GL_ALPHA;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfL4A4:begin
   internalFormat:=GL_LUMINANCE4_ALPHA4;
   format:=GL_LUMINANCE_ALPHA;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfA8:begin
   internalFormat:=GL_ALPHA8;
   format:=GL_ALPHA;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfDepth32f:begin
   internalFormat:=GL_DEPTH_COMPONENT;
   format:=GL_DEPTH_COMPONENT;
   dataType:=GL_FLOAT;
  end;
  {$ENDIF}
  {$IFDEF GLES}
  // BGRA/ARGB pixel data is converted to RGBA on the CPU at upload/readback
  // (see UploadPixelData/ReadPixelData) - GLES has no reliable BGRA texture
  // format, so internalFormat/format here are always plain sized RGBA.
  // TODO: swizzle - use a texture swizzle mask instead of a CPU copy where the driver supports it.
  ipfARGB,ipfXRGB:begin
   internalFormat:=GL_RGBA8;
   format:=GL_RGBA;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfRGB:begin
   internalFormat:=GL_RGB8;
   format:=GL_RGB;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipf565:begin
   internalFormat:=GL_RGB565;
   format:=GL_RGB;
   dataType:=GL_UNSIGNED_SHORT_5_6_5;
  end;
  ipf1555:begin
   internalFormat:=GL_RGB5_A1;
   format:=GL_RGBA;
   dataType:=GL_UNSIGNED_SHORT_5_5_5_1;
  end;
  ipf4444,ipf4444r:begin
   internalFormat:=GL_RGBA4;
   format:=GL_RGBA;
   dataType:=GL_UNSIGNED_SHORT_4_4_4_4;
  end;
  ipfPVRTC:begin
   internalFormat:=GL_COMPRESSED_RGBA_PVRTC_4BPPV1_IMG;
   format:=internalFormat;  // not used: compressed data is uploaded with glCompressedTexImage2D
   dataType:=GL_UNSIGNED_BYTE;
  end;
  ipfA8:begin
   internalFormat:=GL_R8;
   format:=GL_RED;
   dataType:=GL_UNSIGNED_BYTE;
  end;
  {$ENDIF}
  else
   raise EError.Create('Unsupported pixel format: '+PixFmt2Str(ipf));
 end;
end;
{$ENDREGION}

{ TGLTextureArray }
{$REGION TextureArray}
procedure TGLTextureArray.AddDirtyRect(index:integer;rect:TRect);
begin
 GetLayer(index).AddDirtyRect(rect,0);
end;

procedure TGLTextureArray.AddDirtyRect(rect:TRect;level:integer);
begin
 if not IsLocked or (level<>0) then raise EWarning.Create('Lock the array layer first');
 layers[lockedLayer].AddDirtyRect(rect,0);
end;

constructor TGLTextureArray.Create(numLayers:integer);
begin
 inherited Create;
 SetLength(layers,numLayers);
end;

destructor TGLTextureArray.Destroy;
var i:integer;
begin
 for i:=0 to high(layers) do
  if layers[i]<>nil then begin
   layers[i].Free;
   TrackGLResource(grLayer,-1);
  end;
 inherited;
end;

procedure TGLTextureArray.MakeImmutable;
var
 i:integer;
begin
 for i:=0 to high(layers) do
  if layers[i]<>nil then
   layers[i].MakeImmutable;
 inherited;
end;


// Desktop readback includes POT padding and every slice. Allocate for the
// physical extent and expose just the logical rectangle of each slice to PNG.
procedure DumpPixels(tex:TGLTexture;count:integer;const filename:String8);
 var
  layer,stride,bytes:integer;
  pixels:ByteArray;
  image:TRawImage;
  path:String8;
 begin
  if tex.texName=0 then begin
   Files.Save(filename+'.tex','Not allocated');
   exit;
  end;
  GetLevelSize(ipfARGB,tex.realWidth,tex.realHeight,stride,bytes);
  if (count<=0) or (bytes>High(integer) div count) then raise EWarning.Create('Texture dump too large');
  SetLength(pixels,bytes*count);
  {$IFDEF GLES}
  for layer:=0 to count-1 do
   GLESReadTexImage(tex.GetTextureTarget,tex.texname,0,tex.realWidth,tex.realHeight,
     GL_RGBA,GL_UNSIGNED_BYTE,@pixels[bytes*layer],layer);
  SwapRedBlue8888(@pixels[0],length(pixels) div 4);
  {$ELSE}
  if glFeatures.dsa then
   glGetTextureImage(tex.texname,0,GL_BGRA,GL_UNSIGNED_BYTE,length(pixels),@pixels[0])
  else begin
   tex.BindScratch;
   glGetTexImage(tex.GetTextureTarget,0,GL_BGRA,GL_UNSIGNED_BYTE,@pixels[0]);
  end;
  CheckForGLError('Texture dump');
  {$ENDIF}
  image:=TRawImage.Create;
  try
   image.width:=tex.width;
   image.height:=tex.height;
   image.pitch:=stride;
   image.pixelFormat:=ipfARGB;
   image.dataSize:=bytes;
   for layer:=0 to count-1 do begin
    image.data:=@pixels[bytes*layer];
    path:=filename;
    if tex is TGLTextureArray then path:=path+IntToStr(layer)+'.png';
    Files.Save(path,SavePNG(image));
   end;
  finally
   image.Free;
  end;
 end;

procedure TGLTextureArray.Dump(filename:string8);
 begin
  if filename='' then filename:='tex_'+name+'_';
  DumpPixels(self,length(layers),filename);
 end;

procedure TGLTextureArray.FreeData;
begin
 inherited;
end;

function TGLTextureArray.GetLayer(layer:integer):TTexture;
begin
 if (layer<0) or (layer>high(layers)) then raise EWarning.Create('Invalid texture layer');
 result:=layers[layer];
end;

function TGLTextureArray.GetTextureTarget:integer;
begin
 if HasFlag(tfTexture) then
  result:=GL_TEXTURE_3D
 else
  result:=GL_TEXTURE_2D_ARRAY;
end;

procedure TGLTextureArray.LockLayer(index:integer; miplevel:byte; mode:TlockMode; r:PRect);
begin
 if locked<>0 then raise EWarning.Create('Texture array already locked');
 if mipLevel<>0 then raise EWarning.Create('Texture arrays only accept base level edits');
 GetLayer(index).Lock(mipLevel,mode,r);
 fullImageLock:=r=nil;
 lockOwner:=GetCurrentThreadID;
 locked:=1;
 data:=layers[index].data;
 pitch:=layers[index].pitch;
 lockedLayer:=index;
end;

procedure TGLTextureArray.Lock(miplevel:byte=0;mode:TlockMode=lmReadWrite;r:PRect=nil);
begin
 raise EError.Create('Use LockLayer instead');
end;

procedure TGLTextureArray.Unlock;
begin
 if not IsLocked then raise EWarning.Create('Texture array is not locked');
 layers[lockedLayer].Unlock;
 locked:=0;
 lockOwner:=0;
 data:=nil;
 pitch:=0;
end;

procedure TGLTextureArray.UploadInternalData;
var
 format,subFormat,internalFormat:cardinal;
 i,bpp,z,target:integer;
 layer:TGLTexture;
begin
 if locked>0 then raise EWarning.Create('Cannot upload a locked array: '+name);
 GetGLFormat(pixelFormat,format,subFormat,internalFormat);
 target:=GetTextureTarget;
 if texName=0 then begin
  glGenTextures(1,@texName);
  if texName<>0 then TrackGLResource(grTexture,1);
  try
   CheckForGLError('Array name');
   BindScratch;
   SetLabel;
   glTexImage3D(target,0,internalFormat,realWidth,realHeight,length(layers),0,format,subFormat,nil);
   CheckForGLError('Array storage');
   UpdateFilter;
   if HasFlag(tfClamped) then begin
    glTexParameteri(target,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
    glTexParameteri(target,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
   end;
  except
   ReleaseTextureName;
   raise;
  end;
 end else BindScratch;
 glPixelStorei(GL_UNPACK_ROW_LENGTH,realWidth);
 bpp:=pixelSize[pixelFormat] div 8;
 for z:=0 to high(layers) do begin
  layer:=layers[z];
  if layer.dCount[0]=0 then continue;
  if layer.locked>0 then raise EWarning.Create('Cannot upload a locked layer');
  if layer.dCount[0]<0 then layer.dCount[0]:=1;
  {$IFDEF GLES}
  if pixelFormat in [ipfARGB,ipfXRGB] then
   SwapRedBlue8888(@layer.realData[0,0],length(layer.realData[0]) div 4);
  try
  {$ENDIF}
   for i:=0 to layer.dCount[0]-1 do
    with layer.dirty[0,i] do
     glTexSubImage3D(target,0,left,top,z,right-left+1,bottom-top+1,1,
       format,subFormat,@layer.realData[0,(left+top*realWidth)*bpp]);
   CheckForGLError('Array upload');
   layer.dCount[0]:=0;
  {$IFDEF GLES}
  finally
   if pixelFormat in [ipfARGB,ipfXRGB] then
    SwapRedBlue8888(@layer.realData[0,0],length(layer.realData[0]) div 4);
  end;
  {$ENDIF}
 end;
 if HasFlag(tfAutoMipMap) then glGenerateMipmap(target);
 CheckForGLError('Array mipmaps');
 online:=true;
 Bits.Clear(caps,tfDirty);
end;
{$ENDREGION}

{ TGLTexture }
{$REGION Texture}
procedure TGLTexture.Bind;
var
 target:integer;
begin
 target:=GetTextureTarget;
 glBindTexture(target,texname);
 CheckForGLError('211');
 case target of
  GL_TEXTURE_2D:boundTex2D[activeTex]:=self;
  GL_TEXTURE_3D:boundTex3D[activeTex]:=self;
  GL_TEXTURE_2D_ARRAY:boundTex2D_Arr[activeTex]:=self;
 end;
end;

procedure TGLTexture.BindScratch;
begin
 if activeTex<>TEX_UNIT_SCRATCH then ActiveTextureUnit(TEX_UNIT_SCRATCH);
 Bind;
end;

// Match the normalized byte clear used by glClearTexImage on the CPU path.
// Encode once per rectangle. Formats without an ARGB interpretation (e.g.
// palette indices, integer data and depth) must be written explicitly via Lock.
procedure FillRegion(tex:TGLTexture;level:byte;const r:TRect;color:cardinal);
 var
  pixel:array[0..3] of single;
  row,dest:PByte;
  i,n,bpp:integer;
  area:TRect;
  mode:TLockMode;
 begin
  case tex.pixelFormat of
   ipfARGB,ipfXRGB,ipfRGB:Move(color,pixel,4);
   ipf565,ipf555,ipf1555,ipf4444:ConvertLine(color,pixel,ipfARGB,tex.pixelFormat,1);
   ipfA8:PByte(@pixel)^:=color shr 24;
   ipfMono8:PByte(@pixel)^:=(color shr 16) and 255;
   ipfMono16:PWord(@pixel)^:=((color shr 16) and 255)*257;
   ipfDuo8:begin
    PByte(@pixel)^:=(color shr 16) and 255;
    PByte(UIntPtr(@pixel)+1)^:=(color shr 8) and 255;
   end;
   ipfMono32f,ipfDuo32f,ipfQuad32f,ipfQuad16f:begin
    pixel[0]:=((color shr 16) and 255)/255;
    pixel[1]:=((color shr 8) and 255)/255;
    pixel[2]:=(color and 255)/255;
    pixel[3]:=(color shr 24)/255;
    if tex.pixelFormat=ipfQuad16f then
     for i:=0 to 3 do PWord(UIntPtr(@pixel)+UIntPtr(i*2))^:=FloatToHalf(pixel[i]);
   end;
   else raise EWarning.Create('Clear unsupported for '+PixFmt2Str(tex.pixelFormat));
  end;
  bpp:=pixelSize[tex.pixelFormat] div 8;
  n:=r.right-r.left+1;
  mode:=lmReadWrite;
  if (r.left=0) and (r.top=0) and (n=Max(tex.width shr level,1)) and
     (r.bottom=Max(tex.height shr level,1)-1) then mode:=lmWriteOnly;
  area:=r;
  tex.Lock(level,mode,@area);
  try
   row:=tex.data;
   if tex.pixelFormat in [ipfARGB,ipfXRGB] then Mem.FillD(row^,n,color)
   else begin
    dest:=row;
    for i:=1 to n do begin
     Move(pixel,dest^,bpp);
     inc(dest,bpp);
    end;
   end;
   dest:=row;
   for i:=r.top+1 to r.bottom do begin
    inc(dest,tex.pitch);
    Move(row^,dest^,n*bpp);
   end;
  finally
   tex.Unlock;
  end;
 end;

procedure TGLTexture.Clear(color:cardinal);
 var
  level:integer;
 begin
  EnsureWritable('Clear');
  EnsureNotCompressed('Clear');
  if (self is TGLTextureArray) or (parent<>nil) or IsLocked then
   raise EWarning.Create('Clear requires an unlocked 2D texture');
  // glClearTexImage is GL 4.4+, not available under GLES - CPU fill fallback below.
  {$IFNDEF GLES}
  if (layerOwner=nil) and InMainThread and glFeatures.clearTexture and (pixelFormat in [ipfARGB,ipfXRGB,ipfQuad16f]) then begin
   cs.Enter;
   try
    InitStorage;
    // Clear directly
    for level:=0 to mipmaps do begin
     glClearTexImage(texName,level,GL_BGRA,GL_UNSIGNED_BYTE,@color);
     InvalidateInternalLevel(level);
    end;
    CheckForGLError('191');
   finally
     cs.Leave;
   end;
  end else
  {$ENDIF}
  begin
   for level:=0 to mipmaps do
    FillRegion(self,level,Rect(0,0,Max(width shr level,1)-1,Max(height shr level,1)-1),color);
  end;
 end;

procedure TGLTexture.ClearPart(mipLevel:byte;x,y,width,height:integer;color:cardinal);
 begin
  EnsureWritable('ClearPart');
  EnsureNotCompressed('ClearPart');
  if (self is TGLTextureArray) or (parent<>nil) or IsLocked then
   raise EWarning.Create('ClearPart requires an unlocked 2D texture');
  CheckRegion(self,mipLevel,x,y,width,height);
  {$IFNDEF GLES}
  if (layerOwner=nil) and (texName<>0) and InMainThread and glFeatures.clearTexture and
     (pixelFormat in [ipfARGB,ipfXRGB,ipfQuad16f]) then begin
   cs.Enter;
   try
    if not online then UploadInternalData;
    glClearTexSubImage(texName,mipLevel,x,y,0,width,height,1,GL_BGRA,GL_UNSIGNED_BYTE,@color);
    CheckForGLError('221');
    InvalidateInternalLevel(mipLevel);
   finally
    cs.Leave;
   end;
  end else
  {$ENDIF}
   FillRegion(self,mipLevel,Rect(x,y,x+width-1,y+height-1),color);
 end;

procedure TGLTexture.CloneFrom(src:TTexture);
begin
 inherited;
end;

procedure TGLTexture.PrepareContentExchange(donor:TTexture);
var
 d:TGLTexture;
begin
 if not InMainThread then raise EWarning.Create('Content exchange requires the render thread');
 if (ClassType<>TGLTexture) or (donor=nil) or (donor.ClassType<>TGLTexture) then
  raise EWarning.Create('Content exchange supports ordinary 2D textures only: '+name);
 inherited;
 d:=TGLTexture(donor);
 if (Atomic.Load(pendingUploads)<>0) or (Atomic.Load(d.pendingUploads)<>0) then
  raise EWarning.Create('Content exchange with a pending upload: '+name);
 // Everything in GL that can fail happens now, before the live texture changes: the
 // donor gets this texture's sampler mode and goes to the GPU (binding only the scratch unit)
 d.filter:=filter;
 d.UploadInternalData;
 d.UpdateFilter;
 CheckForGLError('PrepareContentExchange');
end;

procedure TGLTexture.ExchangeContent(donor:TTexture);
var
 d:TGLTexture;
 level,w,h:integer;
 oldData:ByteArray;
 oldDirty:TDirtyRects;
 pf:TImagePixelFormat;
 m:byte;
 c:cardinal;
 procedure SwapInt(var a,b:integer);
  var v:integer;
  begin v:=a; a:=b; b:=v; end;
 procedure SwapCard(var a,b:cardinal);
  var v:cardinal;
  begin v:=a; a:=b; b:=v; end;
 procedure SwapSingle(var a,b:single);
  var v:single;
  begin v:=a; a:=b; b:=v; end;
 procedure SwapBool(var a,b:boolean);
  var v:boolean;
  begin v:=a; a:=b; b:=v; end;
begin
 // validated by PrepareContentExchange: nothing here may fail
 ASSERT(InMainThread and (donor is TGLTexture) and (donor.parent=nil) and (parent=nil));
 d:=TGLTexture(donor);
 w:=width; h:=height;
 ForgetBindings;
 if shadersAPI<>nil then shadersAPI.ForgetTexture(d);
 SwapCard(texname,d.texname);
 SwapInt(width,d.width); SwapInt(height,d.height);
 SwapInt(realWidth,d.realWidth); SwapInt(realHeight,d.realHeight);
 SwapInt(pitch,d.pitch);
 pf:=pixelFormat; pixelFormat:=d.pixelFormat; d.pixelFormat:=pf;
 m:=mipmaps; mipmaps:=d.mipmaps; d.mipmaps:=m;
 // storage flags (mip-maps, clamping...) come with the storage, object flags stay
 c:=caps;
 caps:=(caps and HANDLE_CAPS) or (d.caps and not HANDLE_CAPS);
 d.caps:=(d.caps and HANDLE_CAPS) or (c and not HANDLE_CAPS);
 SwapBool(online,d.online);
 SwapSingle(u1,d.u1); SwapSingle(v1,d.v1);
 SwapSingle(u2,d.u2); SwapSingle(v2,d.v2);
 SwapSingle(stepU,d.stepU); SwapSingle(stepV,d.stepV);
 for level:=0 to MAX_LEVEL do begin
  oldData:=realData[level]; realData[level]:=d.realData[level]; d.realData[level]:=oldData;
  SwapBool(realDataObsolete[level],d.realDataObsolete[level]);
  SwapInt(dCount[level],d.dCount[level]);
  oldDirty:=dirty[level]; dirty[level]:=d.dirty[level]; d.dirty[level]:=oldDirty;
 end;
 RefreshViews(w,h);
end;

// The bound-texture cache and the shaders API compare objects, not GL names: after the
// storage of a root changes, neither it nor any of its views may count as bound
procedure TGLTexture.ForgetBindings;
var
 i:integer;
begin
 InvalidateTextureCaches;
 if shadersAPI<>nil then shadersAPI.ForgetTexture(self);
 for i:=0 to high(views) do
  if shadersAPI<>nil then shadersAPI.ForgetTexture(views[i]);
end;

constructor TGLTexture.Create;
begin
 inherited;
 cs:=TCriticalSection.Create;
 rwLock.Init;
end;

procedure TGLTexture.ReleaseTextureName;
 begin
  if texName=0 then exit;
  glDeleteTextures(1,@texName);
  texName:=0;
  TrackGLResource(grTexture,-1);
  InvalidateTextureCaches;
 end;

destructor TGLTexture.Destroy;
begin
 // Also handles partially constructed targets. Never re-enter FreeImage from
 // a destructor: the last-reference decision has already been made.
 if fbo<>0 then ReleaseFramebuffer(self);
 if rbo<>0 then begin
  glDeleteRenderbuffers(1,@rbo);
  TrackGLResource(grRenderbuffer,-1);
 end;
 if texName<>0 then ReleaseTextureName
 else if layerOwner=nil then InvalidateTextureCaches;
 if shadersAPI<>nil then shadersAPI.ForgetTexture(self);
 if cs<>nil then rwLock.Cleanup;
 FreeAndNil(cs);
 inherited;
end;

function TGLTexture.Describe: string;
begin
 if self is TGLTexture then
  result:=Format('GLTexture(%8x):%s w=%d h=%d m=%d c=%x l=%d o=%d tn=%d fbo=%d dC=%d',
    [cardinal(self),name,width,height,mipmaps,caps,byte(locked),byte(online),texname,fbo,dCount[0]])
 else
  result:='Not a GL Texture at: '+inttohex(cardinal(self),8);
end;

procedure TGLTexture.DownloadLevel(mipLevel:integer);
var
 format,dataType,internal:cardinal;
 {$IFNDEF GLES}
 buf:ByteArray;
 y,h,linePitch,realPitch,size:integer;
 procedure GetLevel(var dest:ByteArray);
  begin
   if glFeatures.dsa then
    glGetTextureImage(texname,mipLevel,format,dataType,length(dest),dest)
   else begin
    BindScratch;
    glGetTexImage(GetTextureTarget,mipLevel,format,dataType,dest);
   end;
  end;
 {$ENDIF}
begin
  if pixelFormat in compressedFormats then
   raise EWarning.Create('Reading back a compressed texture is not supported: '+name);
  GetGLformat(pixelFormat,format,dataType,internal);
  {$IFDEF GLES}
  GLESReadTexImage(GetTextureTarget,texname,mipLevel,Max(width shr mipLevel,1),Max(height shr mipLevel,1),
    format,dataType,realData[mipLevel]);
  if pixelFormat in [ipfARGB,ipfXRGB] then
   SwapRedBlue8888(realData[mipLevel],length(realData[mipLevel]) div 4);
  {$ELSE}
  if (realWidth=width) and (realHeight=height) then
   GetLevel(realData[mipLevel])
  else begin
   // POT-padded storage: GL returns the whole level, keep the image part only
   GetLevelSize(pixelFormat,Max(realWidth shr mipLevel,1),Max(realHeight shr mipLevel,1),realPitch,size);
   SetLength(buf,size);
   GetLevel(buf);
   GetLevelSize(pixelFormat,Max(width shr mipLevel,1),Max(height shr mipLevel,1),linePitch,size);
   h:=Max(height shr mipLevel,1);
   for y:=0 to h-1 do
    move(buf[y*realPitch],realData[mipLevel,y*linePitch],linePitch);
  end;
  {$ENDIF}
  CheckForGLError('DownL');
  realDataObsolete[mipLevel]:=false;
  dCount[mipLevel]:=0;
end;

procedure TGLTexture.Dump(filename:string8);
 begin
  if filename='' then filename:='tex'+name+'.png';
  DumpPixels(self,1,filename);
 end;

procedure TGLTexture.FreeData;
begin

end;

function TGLTexture.GetLayer(layer:integer):TTexture;
begin
 result:=self;
end;

function TGLTexture.GetRawImage: TRawImage;
var
 levelPitch:integer;
begin
 if not IsLocked or not fullImageLock then
  raise EWarning.Create('GetRawImage requires a full top-level lock');
 result:=TRawImage.Create;
 result.width:=width;
 result.height:=height;
 result.PixelFormat:=PixelFormat;
 result.data:=data;
 result.pitch:=pitch;
 GetLevelSize(PixelFormat,width,height,levelPitch,result.dataSize); // top level: matches the reported dimensions
 result.paletteFormat:=palNone;
 result.palette:=nil;
 result.palSize:=0;
end;

function TGLTexture.GetTextureTarget: integer;
begin
 result:=GL_TEXTURE_2D;
end;

procedure TGLTexture.BeginRead;
begin
 if NeedSyncForRead(self) then rwLock.EnterRead;
end;

procedure TGLTexture.EndRead;
begin
 if NeedSyncForRead(self) then rwLock.LeaveRead;
end;

procedure TGLTexture.BeginWrite;
begin
 writeSync:=NeedSyncForWrite(self);
 if writeSync then rwLock.EnterWrite;
end;

procedure TGLTexture.EndWrite;
begin
 if writeSync then rwLock.LeaveWrite;
 writeSync:=false;
end;

procedure TGLTexture.EnsureWritable(opName:string8);
begin
 if HasFlag(tfImmutable) then
  raise EWarning.Create(opName+' not allowed for immutable texture: '+name);
end;

// Pixel-oriented operations make no sense for block-compressed data
procedure TGLTexture.EnsureNotCompressed(opName:string8);
begin
 if pixelFormat in compressedFormats then
  raise EWarning.Create(opName+' is not supported for a compressed texture: '+name);
end;

procedure PublishGLTexture(img:TTexture);
var tex:TGLTexture;
begin
 if not InMainThread and not glThread then raise EWarning.Create('Texture publication requires a graphics thread');
 if not (img is TGLTexture) or (img is TGLTextureArray) then
  raise EWarning.Create('Expected a standalone 2D texture');
 tex:=TGLTexture(img);
 tex.cs.Enter;
 try
  if (tex.parent<>nil) or (tex.layerOwner<>nil) or tex.HasFlag(tfThreadLocal) or tex.HasFlag(tfRenderTarget) then
   raise EWarning.Create('Expected a shared standalone 2D texture');
  if tex.IsLocked or (Atomic.Load(tex.pendingUploads)<>0) then
   raise EWarning.Create('Texture update still in progress');
  if not tex.online then tex.UploadInternalData;
 finally
  tex.cs.Leave;
 end;
 // Caller excludes new users until publication completes. Do not hold a
 // CPU lock while waiting for the GPU or put this wait on the draw path.
 glFinish;
 InvalidateTextureCaches;
end;

procedure TGLTexture.MakeImmutable;
begin
 if locked>0 then
  raise EWarning.Create('Can''t make immutable while texture is locked: '+name);
 cs.Enter;
 try
  if Atomic.Load(pendingUploads)<>0 then
   raise EWarning.Create('Can''t make immutable while upload request is pending: '+name);
  inherited MakeImmutable;
 finally
  cs.Leave;
 end;
end;

procedure TGLTexture.Lock(miplevel:byte=0;mode:TlockMode=lmReadWrite;r:PRect=nil);
var
 size,levelPitch:integer;
 lockRect:TRect;
 writeMode:boolean;
begin
  if parent<>nil then raise EWarning.Create('Cannot lock a texture view');
  if (layerOwner<>nil) and (mipLevel<>0) then raise EWarning.Create('Array layers only accept level zero');
  if (mipLevel>MAX_LEVEL) or ((mipLevel>mipmaps) and
     ((texName<>0) or (mipLevel>=Log2i(Max(realWidth,realHeight)+1)))) then
   raise EWarning.Create('Invalid mip level: '+name);
  if HasFlag(tfNoRead) then
    raise EWarning.Create('Can''t lock texture '+name+' for reading');
  writeMode:=mode<>lmReadOnly;
  if HasFlag(tfNoWrite) and writeMode then
    raise EWarning.Create('Can''t lock texture '+name+' for writing');
  if writeMode then
   EnsureWritable('Lock');
  {$IFDEF DEBUG}
  if HasFlag(tfThreadLocal) and (ownerThread<>0) then
   ASSERT(ownerThread=GetCurrentThreadID,
    'Thread-local texture locked from wrong thread: '+name);
  {$ENDIF}
  cs.Enter;
  try
   if locked=0 then BeginWrite;
   if writeMode then EnsureWritable('Lock');
   if r=nil then lockRect:=Rect(0,0,Max(width shr mipLevel,1)-1,Max(height shr mipLevel,1)-1) // full rect
    else lockRect:=r^;
   CheckRect(self,mipLevel,lockRect);
   if IsLocked and (not fullImageLock or (r<>nil) or (mipLevel<>0)) then
    raise EWarning.Create('Nested locks require the full top level');
   if (mode=lmCustomUpdate) and (r<>nil) then
    raise EWarning.Create('GLTex: for custom update must lock full surface');

   if (r<>nil) and (pixelFormat in compressedFormats) then
    raise EWarning.Create('Partial lock is not supported for a compressed texture: '+name);
   mipmaps:=Max(mipmaps,mipLevel);
   GetLevelSize(pixelFormat,Max(width shr mipLevel,1),Max(height shr mipLevel,1),levelPitch,size);
   if length(realdata[mipLevel])=0 then begin // alloc internal storage
    SetLength(realdata[mipLevel],size);
    if realDataObsolete[mipLevel] and ((mode<>lmWriteOnly) or (lockRect.left<>0) or
       (lockRect.top<>0) or (lockRect.right<>Max(width shr mipLevel,1)-1) or
       (lockRect.bottom<>Max(height shr mipLevel,1)-1)) then begin
     try
      if not InMainThread and not glThread then raise EWarning.Create('Texture readback requires the render thread');
      DownloadLevel(mipLevel);
     except
      realData[mipLevel]:=nil;
      raise;
     end;
    end;
   end;
   pitch:=levelPitch;
   if r=nil then data:=@realData[mipLevel,0]
    else data:=@realData[mipLevel,lockRect.left*(PixelSize[pixelFormat] shr 3)+lockRect.Top*pitch];
   if mode in [lmReadWrite,lmWriteOnly] then begin
    online:=false;
    Bits.SetFlag(caps,tfDirty);
    AddDirtyRect(lockRect,mipLevel);
   end;
   fullImageLock:=(mipLevel=0) and (r=nil);
   if locked=0 then lockOwner:=GetCurrentThreadID;
   inc(locked);
  except
   if locked=0 then EndWrite;
   cs.Leave;
   raise;
  end;
end;

procedure TGLTexture.Unlock;
begin
 ASSERT((locked>0) and (lockOwner=GetCurrentThreadID),'Texture not locked by this thread: '+name);
 dec(locked);
 if locked=0 then begin
  lockOwner:=0;
  EndWrite;
 end;
 cs.Leave;
end;

procedure TGLTexture.LockLayer(index:integer;miplevel:byte;mode:TLockMode;r:PRect);
begin
 Lock(mipLevel,mode,r);
end;

procedure TGLTexture.AddDirtyRect(rect:TRect;level:integer);
var
 n:integer;
begin
 if (level<0) or (level>mipmaps) then raise EWarning.Create('Invalid dirty mip level');
 CheckRect(self,level,rect);
 if length(realData[level])=0 then raise EWarning.Create('No CPU data for dirty rectangle');
 if HasFlag(tfImmutable) then
  raise EWarning.Create('AddDirtyRect not allowed for immutable texture: '+name);
 online:=false; Bits.SetFlag(caps,tfDirty);
 if layerOwner<>nil then begin
  layerOwner.online:=false;
  Bits.SetFlag(layerOwner.caps,tfDirty);
 end;
 n:=dCount[level];
 if n<0 then exit;
 if length(dirty[level])=0 then SetLength(dirty[level],16);
 if n<length(dirty[level]) then begin
  dirty[level,n]:=rect;
  inc(dCount[level]);
 end else begin
  // Too many rects - invalidate all
  dCount[level]:=-1; // forbid any more rects
  dirty[level,0]:=Types.Rect(0,0,Max(width shr level,1)-1,Max(height shr level,1)-1);
 end;
end;


procedure TGLTexture.GenerateMipMaps(count:byte);
begin
 NotSupported('Manual mip-map generation: allocate with aiAutoMipMap instead');
end;

procedure TGLTexture.CheckTargetOwner;
begin
 if (fbo=0) or (fboOwner<>GetCurrentThreadID) then
  raise EWarning.Create('Render target requires its owning GL context: '+name);
end;

procedure TGLTexture.SetAsRenderTarget;
begin
 CheckTargetOwner;
 glBindFramebuffer(GL_FRAMEBUFFER,fbo);
 CheckForGLError('SART:'+Describe);
end;

procedure TGLTexture.SetFilter(filter:TTexFilter);
 begin
  self.filter:=filter;
  if texname<>0 then UpdateFilter;
 end;

procedure TGLTexture.SetLabel;
begin
 if name<>'' then begin
  SetGLObjectLabel(GL_TEXTURE,texname,name);
  CheckForGLError('L01');
 end;
end;

// Max anisotropy supported by the GPU, 0 if anisotropic filtering is not available
function GetMaxAnisotropy:single;
begin
 if maxAnisotropy<0 then begin
  maxAnisotropy:=0;
  {$IFDEF GLDESKTOP}
  if GL_VERSION_4_6 or GL_ARB_texture_filter_anisotropic or GL_EXT_texture_filter_anisotropic then
  {$ELSE}
  if GL_EXT_texture_filter_anisotropic then
  {$ENDIF}
   glGetFloatv(GL_MAX_TEXTURE_MAX_ANISOTROPY_EXT,@maxAnisotropy);
  CheckForGLError('AN1');
  Log.Msg('Max texture anisotropy: %.1f',[maxAnisotropy]);
 end;
 result:=maxAnisotropy;
end;

procedure TGLTexture.UpdateFilter;
var
 fMin,fMax:integer;
 target:GLInt;
 aniso,maxAniso:single;
begin
 if texname=0 then exit;
 case filter of
  fltUndefined:exit;
  fltNearest:begin
   fMin:=GL_NEAREST;
   fMax:=GL_NEAREST;
  end;
  fltBilinear:begin
   if mipmaps>0 then begin
    fMin:=GL_LINEAR_MIPMAP_NEAREST;
    //fMin:=GL_LINEAR;
    fMax:=GL_LINEAR;
   end else begin
    fMin:=GL_LINEAR;
    fMax:=GL_LINEAR;
   end;
  end;
  fltTrilinear,fltAnisotropic:begin
   if mipmaps>0 then begin
    fMin:=GL_LINEAR_MIPMAP_LINEAR;
    fMax:=GL_LINEAR;
   end else begin
    fMin:=GL_LINEAR;
    fMax:=GL_LINEAR;
   end;
  end;
 end;
 // anisotropy is a texture parameter too: reset it to 1 for other filters
 maxAniso:=GetMaxAnisotropy;
 aniso:=1;
 if (filter=fltAnisotropic) and (mipmaps>0) and (maxAniso>1) then
  aniso:=Clamp(anisotropyLevel,1,maxAniso);
 {$IFNDEF GLES}
 if glFeatures.dsa then begin
  glTextureParameteri(texname,GL_TEXTURE_MIN_FILTER,fMin);
  glTextureParameteri(texname,GL_TEXTURE_MAG_FILTER,fMax);
  if maxAniso>0 then
   glTextureParameterf(texname,GL_TEXTURE_MAX_ANISOTROPY_EXT,aniso);
 end else
 {$ENDIF}
 begin
  target:=GetTextureTarget;
  BindScratch;
  glTexParameteri(target,GL_TEXTURE_MIN_FILTER,fMin);
  glTexParameteri(target,GL_TEXTURE_MAG_FILTER,fMax);
  if maxAniso>0 then
   glTexParameterf(target,GL_TEXTURE_MAX_ANISOTROPY_EXT,aniso);
 end;
 CheckForGLError('16');
end;

type
 PUploadRequest=^TUploadRequest;
 TUploadRequest=record
  tex:TGLTexture;
  data:pointer;
  pitch:integer;
  level:byte;
  format:TImagePixelFormat;
  error:string;
  done:TLightweightEvent;
 end;

// QueueCall runs each accepted request exactly once, including during shutdown.
// The waiting caller owns the request and its source pixels until completion.
procedure RunUpload(param:pointer);
 var
  req:PUploadRequest;
  held:TTexture;
 begin
  req:=param;
  held:=req.tex;
  try
   try
    try
     if mainWindow.closing then raise EWarning.Create('Upload cancelled on shutdown');
     req.tex.Upload(req.level,req.data,req.pitch,req.format);
    finally
     Atomic.Dec(req.tex.pendingUploads);
     resourceManagerGL.FreeImage(held);
    end;
   except
    on e:Exception do req.error:=e.ClassName+': '+e.Message;
   end;
  finally
   req.done.SetEvent;
  end;
 end;

procedure QueueUpload(tex:TGLTexture;level:byte;data:pointer;pitch:integer;fmt:TImagePixelFormat);
 var
  req:TUploadRequest;
  wnd:TWindow;
 begin
  wnd:=mainWindow;
  if (wnd=nil) or not wnd.Acquire then raise EWarning.Create('Upload requires an open window');
  try
   req.tex:=tex;
   req.level:=level;
   req.data:=data;
   req.pitch:=pitch;
   req.format:=fmt;
   req.done.Init;
   tex.cs.Enter;
   try
    tex.EnsureWritable('Upload');
    tex.AddRef;
    Atomic.Inc(tex.pendingUploads);
    try
     if not wnd.QueueCall(@RunUpload,@req) then raise EWarning.Create('Upload rejected on shutdown');
    except
     Atomic.Dec(tex.pendingUploads);
     Atomic.Dec(tex.refCounter); // caller still owns its reference
     raise;
    end;
   finally
    tex.cs.Leave;
   end;
  finally
   wnd.Release;
  end;
  req.done.WaitFor;
  if req.error<>'' then raise EError.Create('Texture upload failed: '+req.error);
 end;

procedure CheckUpload(tex:TGLTexture;data:pointer;w,h,pitch:integer;fmt:TImagePixelFormat);
 var
  bpp:integer;
 begin
  bpp:=pixelSize[fmt] div 8;
  if (tex is TGLTextureArray) or (tex.layerOwner<>nil) or (tex.parent<>nil) then
   raise EWarning.Create('Direct upload requires a standalone 2D texture');
  if (data=nil) or (bpp=0) or (fmt in compressedFormats) or (fmt=ipfL4A4) or
     ((tex.pixelFormat=ipfQuad16f) and (fmt<>ipfQuad16f)) or
     (pitch mod bpp<>0) or (pitch<int64(w)*bpp) or
     (int64(h-1)*pitch+int64(w)*bpp>High(integer)) then
   raise EWarning.Create('Invalid upload data, format or pitch: '+tex.name);
 end;

procedure TGLTexture.Upload(pixelData:pointer;pitch:integer;pixelFormat:TImagePixelFormat);
 begin
  Upload(0,pixelData,pitch,pixelFormat);
 end;

procedure TGLTexture.Upload(mipLevel:byte;pixelData:pointer;pitch:integer;pixelFormat:TImagePixelFormat);
 var
  format,subformat,internalFormat:cardinal;
  bpp:integer;
  {$IFDEF GLES}
  uploadBuf:pointer;
  {$ENDIF}
 begin
  EnsureWritable('Upload');
  if IsLocked then raise EWarning.Create('Cannot upload a locked texture');
  if (mipLevel>MAX_LEVEL) or (mipLevel>=Log2i(Max(realWidth,realHeight)+1)) then
   raise EWarning.Create('Invalid mip level: '+name);
  EnsureNotCompressed('Upload');
  CheckUpload(self,pixelData,Max(realWidth shr mipLevel,1),Max(realHeight shr mipLevel,1),pitch,pixelFormat);
  if not InMainThread and not glThread then begin
   QueueUpload(self,mipLevel,pixelData,pitch,pixelFormat);
   exit;
  end;
  // Direct upload
  cs.Enter;
  try
   EnsureWritable('Upload');
   GetGLFormat(pixelFormat,format,subFormat,internalFormat);
   if mipLevel>mipmaps then begin
    mipmaps:=mipLevel;
    if texName<>0 then UpdateFilter;
   end;
   if texName=0 then InitStorage;
   BindScratch; // the level is (re)allocated: no DSA call for that
   if HasFlag(tfSRGB) then internalFormat:=GL_SRGB8_ALPHA8;
   bpp:=pixelSize[pixelFormat] div 8;
   glPixelStorei(GL_UNPACK_ROW_LENGTH,pitch div bpp);
   {$IFDEF GLES}
   if pixelFormat in [ipfARGB,ipfXRGB] then begin
    uploadBuf:=BGRAToRGBACopy(pixelData,(pitch div bpp)*(Max(realHeight shr mipLevel,1)-1)+Max(realWidth shr mipLevel,1));
    glTexImage2D(GL_TEXTURE_2D,mipLevel,internalFormat,
      Max(realwidth shr mipLevel,1),Max(realheight shr mipLevel,1),0,format,subFormat,uploadBuf);
    FreeMem(uploadBuf);
   end else
   {$ENDIF}
   glTexImage2D(GL_TEXTURE_2D,mipLevel,internalFormat,
     Max(realwidth shr mipLevel,1),Max(realheight shr mipLevel,1),0,format,subFormat,pixelData);
   glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,mipmaps);
   if (mipLevel=0) and HasFlag(tfAutoMipMap) then begin
    glGenerateMipmap(GL_TEXTURE_2D);
    InvalidateGeneratedLevels;
   end;
   CheckForGLError('231');
   online:=true; Bits.Clear(caps,tfDirty);
   InvalidateInternalLevel(mipLevel);
  finally
   cs.Leave;
  end;
 end;

procedure TGLTexture.UploadPart(mipLevel:byte;x,y,width,height:integer;pixelData:pointer;pitch:integer;pixelFormat:TImagePixelFormat);
 var
  format,subformat,internalFormat:cardinal;
  bpp:integer;
  {$IFDEF GLES}
  uploadBuf:pointer;
  {$ENDIF}
 begin
  EnsureWritable('UploadPart');
  if IsLocked then raise EWarning.Create('Cannot upload a locked texture');
  CheckRegion(self,mipLevel,x,y,width,height);
  CheckUpload(self,pixelData,width,height,pitch,pixelFormat);
  EnsureNotCompressed('UploadPart');
  if not InMainThread and not glThread then raise EWarning.Create('Partial upload requires a graphics thread');
  cs.Enter;
  try
   EnsureWritable('UploadPart');
   if texName=0 then raise EWarning.Create('Texture must be initialized before partial update: '+name);
   // InvalidateInternalLevel drops the CPU copy, including any earlier edits.
   if not online then UploadInternalData;
   GetGLFormat(PixelFormat,format,subFormat,internalFormat);
   bpp:=pixelSize[pixelFormat] div 8;
   glPixelStorei(GL_UNPACK_ROW_LENGTH,pitch div bpp);
   {$IFDEF GLES}
   BindScratch;
   if pixelFormat in [ipfARGB,ipfXRGB] then begin
    uploadBuf:=BGRAToRGBACopy(pixelData,(pitch div bpp)*(height-1)+width);
    glTexSubImage2D(GL_TEXTURE_2D,mipLevel,x,y,width,height,format,subFormat,uploadBuf);
    FreeMem(uploadBuf);
   end else
    glTexSubImage2D(GL_TEXTURE_2D,mipLevel,x,y,width,height,format,subFormat,pixelData);
   {$ELSE}
   if glFeatures.dsa then
    glTextureSubImage2D(texname,mipLevel,x,y,width,height,format,subFormat,pixelData)
   else begin
    BindScratch;
    glTexSubImage2D(GL_TEXTURE_2D,mipLevel,x,y,width,height,format,subFormat,pixelData);
   end;
   {$ENDIF}
   CheckForGLError('241');
   InvalidateInternalLevel(mipLevel);
  finally
   cs.Leave;
  end;
 end;

procedure TGLTexture.InitStorage;
 var
  format,subformat,internalFormat:cardinal;
  mipLevel:integer;
 begin
  if (layerOwner<>nil) or (parent<>nil) then
   raise EWarning.Create('Cannot allocate standalone storage for a texture view');
  if texName<>0 then exit;
  glGenTextures(1,@texname);
  if texName<>0 then TrackGLResource(grTexture,1);
  try
   CheckForGLError('S11');
   BindScratch; // storage is allocated through the binding in any mode
   if HasFlag(tfClamped) then begin
     glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
     glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
   end else begin
     glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_REPEAT);
     glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_REPEAT);
   end;
   if HasFlag(tfClampV) then glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
   CheckForGLError('S13');
   glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,mipmaps);
   CheckForGLError('S14');
   // Allocate texture storage
   GetGLFormat(PixelFormat,format,subFormat,internalFormat);
   if HasFlag(tfSRGB) then internalFormat:=GL_SRGB8_ALPHA8;
   CheckForGLError('S15');
   // Compressed levels can't be preallocated this way: their storage is created by
   // glCompressedTexImage2D at upload time (see UploadInternalData)
   if not (pixelFormat in compressedFormats) then
    for mipLevel:=0 to mipMaps do begin
     glTexImage2D(GetTextureTarget,mipLevel,internalFormat,
       Max(realwidth shr mipLevel,1),Max(realheight shr mipLevel,1),0,format,subFormat,nil);
     CheckForGLError('S17');
    end;
   SetLabel;
   UpdateFilter;
  except
   ReleaseTextureName;
   raise;
  end;
 end;

procedure TGLTexture.InvalidateGeneratedLevels;
 var level:integer;
 begin
  for level:=1 to mipmaps do InvalidateInternalLevel(level);
 end;

procedure TGLTexture.InvalidateInternalLevel(mipLevel: integer);
 begin
  SetLength(realData[mipLevel],0);
  realDataObsolete[mipLevel]:=true;
  dCount[mipLevel]:=0;
 end;

function TGLTexture.IsBound(stage:integer):boolean;
 var
  target:integer;
 begin
  if boundEpoch<>textureEpoch then begin // a texture went away: forget all
   boundEpoch:=textureEpoch;
   Mem.Clear(boundTex2D,sizeof(boundTex2D));
   Mem.Clear(boundTex3D,sizeof(boundTex3D));
   Mem.Clear(boundTex2D_Arr,sizeof(boundTex2D_Arr));
  end;
  target:=GetTextureTarget;
  result:=false;
  case target of
   GL_TEXTURE_2D:result:=boundTex2D[stage]=self;
   GL_TEXTURE_3D:result:=boundTex3D[stage]=self;
   GL_TEXTURE_2D_ARRAY:result:=boundTex2D_Arr[stage]=self;
  end;
 end;

procedure TGLTexture.UploadInternalData;
 var
  dsa:boolean;
  format,subformat,internalFormat:cardinal;
  i,bpp,level,stride:integer;
 begin
  cs.Enter;
  try
  InitStorage;
  // compressed levels are (re)allocated by glCompressedTexImage2D: no DSA call for that
  {$IFDEF GLES}
  dsa:=false;
  {$ELSE}
  dsa:=glFeatures.dsa and not (pixelFormat in compressedFormats);
  {$ENDIF}
  if not dsa then BindScratch;
  GetGLFormat(PixelFormat,format,subFormat,internalFormat);
  // ES 3.0 supports GL_UNPACK_ROW_LENGTH same as desktop GL, so the dirty-rect
  // upload path is shared; only the BGRA->RGBA byte swap below is GLES-specific.
  {$IFDEF GLES}
  if pixelFormat in [ipfARGB,ipfXRGB] then
   for level:=0 to mipmaps do
    if length(realData[level])>0 then
     SwapRedBlue8888(@realData[level,0],length(realData[level]) div 4); // buffer size, not shr dims: `w shr level` hits 0 on tail mips
  try
  {$ENDIF}
  if pixelFormat in compressedFormats then begin
   // Compressed data can only be uploaded a whole level at a time, so dirty rects are ignored
   for level:=0 to mipmaps do
    if (dCount[level]<>0) and (length(realData[level])>0) then begin
     glCompressedTexImage2D(GetTextureTarget,level,internalFormat,
       Max(realWidth shr level,1),Max(realHeight shr level,1),0,
       length(realData[level]),@realData[level,0]);
     CheckForGLError('16');
     dCount[level]:=0;
    end;
  end else
  for level:=0 to mipmaps do
    if dCount[level]<>0 then begin
     // Upload texture data. The CPU copy of a level is packed by the image size (see Lock),
     // not by the storage size: a POT-padded storage is wider
     stride:=Max(width shr level,1);
     glPixelStorei(GL_UNPACK_ROW_LENGTH,stride);
     CheckForGLError('14');
     bpp:=pixelSize[pixelFormat] div 8;
     if dCount[level]<0 then dCount[level]:=1;
     for i:=0 to dCount[level]-1 do
      with dirty[level,i] do
       {$IFNDEF GLES}
       if dsa then
        glTextureSubImage2D(texname,level,Left,Top,right-left+1,bottom-top+1,
           format,subFormat,@realData[level,(left+top*stride)*bpp])
       else
       {$ENDIF}
        glTexSubImage2D(GL_TEXTURE_2D,level,Left,Top,right-left+1,bottom-top+1,
           format,subFormat,@realData[level,(left+top*stride)*bpp]);
     CheckForGLError('15');
     dCount[level]:=0;
    end;
  {$IFDEF GLES}
  finally
  // swap back: realData keeps its original BGRA-family in-memory layout for other consumers
  if pixelFormat in [ipfARGB,ipfXRGB] then
   for level:=0 to mipmaps do
    if length(realData[level])>0 then
     SwapRedBlue8888(@realData[level,0],length(realData[level]) div 4); // buffer size, not shr dims: `w shr level` hits 0 on tail mips
  end;
  {$ENDIF}
  // Set level limit - otherwise texture sampler will produce black
  {$IFDEF GLES}
  glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,mipmaps);
  if HasFlag(tfAutoMipMap) then // core in ES 3.0
   glGenerateMipmap(GL_TEXTURE_2D);
  {$ELSE}
  if dsa then begin
   glTextureParameteri(texname,GL_TEXTURE_MAX_LEVEL,mipmaps);
   if HasFlag(tfAutoMipMap) then glGenerateTextureMipmap(texname);
  end else begin
   glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAX_LEVEL,mipmaps);
   if HasFlag(tfAutoMipMap) and (GL_VERSION_3_0 or GL_ARB_framebuffer_object) then
    glGenerateMipmap(GL_TEXTURE_2D);
  end;
  {$ENDIF}
  if HasFlag(tfAutoMipMap) then InvalidateGeneratedLevels;
  online:=true; Bits.Clear(caps,tfDirty);
  finally
   cs.Leave;
  end;
 end;

{$ENDREGION}

{ TGLResourceManager }
{$REGION ResourceManager}
procedure TGLResourceManager.AllocRenderTarget(tex:TGLTexture;flags:cardinal);
var
 format,SubFormat,internalFormat:cardinal;
 status:cardinal;
 previousDraw,previousRead:GLint;
 drawBuffer:GLenum;
 lab:String8;
begin
 begin
   if tex.name='UI_HintImage' then
    Log.Debug(sysUtils.Format('AllocImage RT %dx%d %d (%s)',[tex.width,tex.height,flags,tex.name]))
   else
    Log.Msg(sysUtils.Format('AllocImage RT %dx%d %d (%s)',[tex.width,tex.height,flags,tex.name]));
  if not InMainThread and not glThread then raise EWarning.Create('Render target requires a graphics thread');
  if Max(tex.width,tex.height)>maxRTsize then raise EWarning.Create('AI: RT texture too large');
  // Standard way: use FBO
  CreateFramebuffer(tex);
  CheckForGLError('1'); // validate FBO creation itself
  glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING,@previousDraw);
  glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING,@previousRead);
  glBindFramebuffer(GL_FRAMEBUFFER,tex.fbo);
  try
  lab:='FBO:'+tex.name;
  // Keep useful label even for unnamed temporary render targets.
  if lab='FBO:' then lab:='FBO#'+IntToStr(tex.fbo);
  SetGLObjectLabel(GL_FRAMEBUFFER,tex.fbo,lab);
  CheckForGLError('2');
  glGenTextures(1,@tex.texname);
  if tex.texName<>0 then TrackGLResource(grTexture,1);
  tex.BindScratch;
  CheckForGLError('3');
  glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
  tex.filter:=fltBilinear;
  if Bits.HasAll(flags,aiClampUV) then begin
   glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
   glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
   Bits.SetFlag(tex.caps,tfClamped);
  end;
  if (tex.pixelFormat in [ipfNone,ipfDepth32f]) and Bits.HasAll(flags,aiDepthBuffer) then begin
   // No pixel format, but need depth buffer: allocate depth buffer only
   if tex.pixelFormat=ipfNone then begin
    // No need to access depth values - allocate renderbuffer storage
    glGenRenderbuffers(1,@tex.rbo);
    if tex.rbo<>0 then TrackGLResource(grRenderbuffer,1);
    glBindRenderbuffer(GL_RENDERBUFFER,tex.rbo);
    glRenderbufferStorage(GL_RENDERBUFFER, DEPTH_RB_FORMAT, tex.width, tex.height);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER,tex.rbo);
   end else begin
    // Allocate texture storage
    glTexImage2D(GL_TEXTURE_2D,0,GL_DEPTH_COMPONENT32F,tex.width,tex.height,0,GL_DEPTH_COMPONENT,GL_FLOAT,nil);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_COMPARE_MODE,GL_COMPARE_REF_TO_TEXTURE); // enable comparison mode
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_COMPARE_FUNC,GL_LESS); // enable comparison mode

    glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,tex.texname,0);
   end;
   drawBuffer:=GL_NONE;
  end else begin
   GetGLFormat(tex.pixelFormat,format,subFormat,internalFormat);
   glTexImage2D(GL_TEXTURE_2D,0,internalFormat,tex.width,tex.height,0,format,subFormat,nil);
   CheckForGLError('4');
   glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,tex.texname,0);

   if Bits.HasAll(flags,aiDepthBuffer) then begin
    glGenRenderbuffers(1,@tex.rbo);
    if tex.rbo<>0 then TrackGLResource(grRenderbuffer,1);
    glBindRenderbuffer(GL_RENDERBUFFER,tex.rbo);
    glRenderbufferStorage(GL_RENDERBUFFER, DEPTH_RB_FORMAT, tex.width, tex.height);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER,tex.rbo);
   end;
   drawBuffer:=GL_COLOR_ATTACHMENT0;
  end;

  glDrawBuffers(1,@drawBuffer);
  glReadBuffer(drawBuffer);
  CheckForGLError('Render target attachments');
  status:=glCheckFramebufferStatus(GL_FRAMEBUFFER);
  if status<>GL_FRAMEBUFFER_COMPLETE then
   raise EError.Create('FBO status: '+inttostr(status));
  finally
   glBindFramebuffer(GL_DRAW_FRAMEBUFFER,previousDraw);
   glBindFramebuffer(GL_READ_FRAMEBUFFER,previousRead);
  end;
  Bits.SetFlag(tex.caps,tfRenderTarget+tfNoRead+tfNoWrite);
  tex.online:=true; Bits.Clear(tex.caps,tfDirty);
 end;
end;

procedure TGLResourceManager.ValidateImageSize(w,h:integer;fmt:TImagePixelFormat;flags:cardinal);
 var
  stride,bytes:integer;
 begin
  if (w<=0) or (h<=0) or (w>(1 shl 30)) or (h>(1 shl 30)) then
   raise EWarning.Create('Invalid texture dimensions');
  if Bits.HasAll(flags,aiPow2) then begin
   w:=NextPow2(w);
   h:=NextPow2(h);
  end;
  if not Bits.HasAll(flags,aiSysMem) and (Max(w,h)>maxTextureSize) then
   raise EWarning.Create('AI: Texture too large');
  if (fmt=ipfNone) and Bits.HasAll(flags,aiDepthBuffer or aiRenderTarget) then exit;
  if ((pixelSize[fmt]<8) and not (fmt in compressedFormats)) or (fmt=ipfL4A4) then
   raise EWarning.Create('Unsupported texture format: '+PixFmt2Str(fmt));
  GetLevelSize(fmt,w,h,stride,bytes);
 end;

function TGLResourceManager.AllocImage(width,height:integer; PixFmt:TImagePixelFormat; flags:cardinal;
  name:String8):TTexture;
begin
 result:=AllocImage(width,height,0,pixFmt,flags,name);
end;

function TGLResourceManager.AllocImage(width,height,mipLevels:integer; PixFmt:TImagePixelFormat; flags:cardinal;
  name:String8):TTexture;
var
 tex:TGlTexture;
begin
 ValidateImageSize(width,height,pixFmt,flags);
 if (mipLevels<0) or (mipLevels>TGLTexture.MAX_LEVEL) or
    (mipLevels>=Log2i(Max(width,height)+1)) then
  raise EWarning.Create('Invalid mip count: '+name);
 if (pixFmt=ipfQuad16f) and Bits.HasAny(flags,aiRenderTarget or aiAutoMipmap) and
    not glFeatures.rgba16fTarget then
  raise EWarning.Create('RGBA16F requires explicit mip data on this GPU and cannot be a render target');
 if Bits.HasAll(flags,aiClampV) and Bits.HasAny(flags,aiClampUV or aiRenderTarget) then
  raise EWarning.Create('aiClampV requires a wrapping 2D texture: '+name);
 if Bits.HasAll(flags,aiSRGB) and ((pixFmt<>ipfARGB) or
     not Bits.HasAll(flags,aiTexture) or Bits.HasAny(flags,aiRenderTarget or aiSysMem)) then
  raise EWarning.Create('sRGB requires a standalone ipfARGB texture: '+name);
 if (pixFmt in compressedFormats) and not CompressedFormatSupported(pixFmt) then
  raise EWarning.Create('Compressed texture format is not supported by the GPU: '+PixFmt2Str(pixFmt));
 tex:=nil;
 try
 cSect.Enter;
 try
 tex:=TGLTexture.Create;
 result:=tex;
 tex.width:=width;
 tex.height:=height;
 // NPOT textures (incl. render targets) are a hard requirement of the engine
 // baseline (GL 3.3 core / GLES 3.0), so dimensions are never rounded up
 // automatically — only when aiPow2 is explicitly requested (mip-mapped or tiled
 // textures). The old auto-fallback keyed off GL_ARB_texture_non_power_of_two,
 // which core profiles don't advertise (macOS = GL 4.1 core via Metal), so it
 // silently pow2-rounded every RT and corrupted its UVs.
 if Bits.HasAll(flags,aiPow2) then begin
  width:=NextPow2(width);
  height:=NextPow2(height);
 end;
 tex.realwidth:=width;
 tex.realHeight:=height;
 // Compressed data is uploaded as whole levels, so the internal storage must match
 // the texture exactly - there is no room for POT padding
 if (pixFmt in compressedFormats) and ((width<>tex.width) or (height<>tex.height)) then
  raise EWarning.Create('Compressed texture can''t be padded to POT: '+name);
 if Bits.HasAll(flags,aiThreadLocal) then begin
  Bits.SetFlag(tex.caps,tfThreadLocal);
  tex.ownerThread:=GetCurrentThreadID; // caller's thread owns this texture
  if (name<>'') and (name[1]<>'_') then
   tex.name:='_'+name // non-unique prefix: skips global name registry
  else
   tex.name:=name;
 end else
  tex.name:=name;
 tex.PixelFormat:=PixFmt;
 if Bits.HasAll(flags,aiClampV) then Bits.SetFlag(tex.caps,tfClampV);
 if Bits.HasAll(flags,aiSRGB) then Bits.SetFlag(tex.caps,tfSRGB);
 tex.online:=false;
 Bits.SetFlag(tex.caps,tfDirty);
 if Bits.HasAll(flags,aiPixelated) then
  tex.filter:=fltNearest
 else
  tex.filter:=fltTrilinear;

 if flags and aiRenderTarget>0 then begin
  AllocRenderTarget(tex,flags);
 end else begin
  // Keep CPU allocation independent of any current GL context.
  Bits.SetFlag(tex.caps,tfDirectAccess); // Can be locked
  if Bits.HasAll(flags,aiClampUV) then
   Bits.SetFlag(tex.caps,tfClamped);
  // DDS supplies its own compressed levels. CopyDDSLevels fills them via Lock.
  if Bits.HasAll(flags,aiAutoMipmap) and not (pixFmt in compressedFormats) then begin
   Bits.SetFlag(tex.caps,tfAutoMipMap);
   tex.mipmaps:=Clamp(Log2i(Max(width,height)+1)-1,0,tex.MAX_LEVEL); // floor(log2): an NPOT chain ends at 1 pixel
  end else
  if pixFmt in compressedFormats then
   tex.mipmaps:=0
  else
   tex.mipmaps:=mipLevels;
 end;

 // Image can use the texture partialy
 tex.u1:=0; tex.u2:=tex.width/width;
 tex.v1:=0; tex.v2:=tex.height/height;
 tex.stepU:=0.5*(tex.u2-tex.u1)/tex.width;
 tex.stepV:=0.5*(tex.v2-tex.v1)/tex.height;
 finally cSect.Leave;
 end;
 except
  on e:Exception do begin
   if tex<>nil then tex.Free;
   result:=nil;
   Log.Error('AllocImage error: '+ExceptionMsg(e));
   raise;
  end;
 end;
end;

function TGLResourceManager.AllocArray(width,height:integer;PixFmt:TImagePixelFormat;
                arraySize:integer;flags:cardinal;name:String8):TGLTextureArray;
var
 tex:TGlTextureArray;
 z:integer;
begin
 ValidateImageSize(width,height,pixFmt,flags);
 if (arraySize<=0) or (pixFmt in compressedFormats) or (pixFmt=ipfNone) then
  raise EWarning.Create('Invalid texture array size or format');
 if Bits.HasAll(flags,aiTexture3D) then begin
  if (arraySize>max3D) or (Max(width,height)>max3D) then raise EWarning.Create('3D texture too large');
 end else if arraySize>maxLayers then raise EWarning.Create('Too many texture layers');
 tex:=nil;
 try
 cSect.Enter;
 try
 tex:=TGLTextureArray.Create(arraySize);
 result:=tex;
 tex.width:=width;
 tex.height:=height;
 if (flags and aiPow2>0) then begin // explicit opt-in only; NPOT is baseline (see AllocImage above)
  width:=NextPow2(width);
  height:=NextPow2(height);
 end;
 tex.realwidth:=width;
 tex.realHeight:=height;
 tex.name:=name;
 tex.pixelFormat:=pixFmt;
 tex.online:=false;
 Bits.SetFlag(tex.caps,tfDirty);
 if Bits.HasAll(flags,aiPixelated) then
  tex.filter:=fltNearest
 else
  tex.filter:=fltTrilinear;

 if Bits.HasAll(flags,aiTexture3D) then Bits.SetFlag(tex.caps,tfTexture);

 // Layer adapters are private CPU storage. Keep them out of the texture
 // registry so shutdown cannot release both the array and its children.
 for z:=0 to high(tex.layers) do begin
  tex.layers[z]:=AllocImage(width,height,pixFmt,0,'_'+name+'_lay'+IntToStr(z)) as TGLTexture;
  tex.layers[z].layerOwner:=tex;
  TrackGLResource(grLayer,1);
 end;

 Bits.SetFlag(tex.caps,tfDirectAccess); // Can be locked
 if Bits.HasAll(flags,aiClampUV) then
  Bits.SetFlag(tex.caps,tfClamped);
  // Mip-maps
 if Bits.HasAll(flags,aiAutoMipmap) then begin
  Bits.SetFlag(tex.caps,tfAutoMipMap);
  tex.mipmaps:=Min(Log2i(Max(width,height)+1)-1,tex.MAX_LEVEL); // floor(log2): an NPOT chain ends at 1 pixel
 end;

 tex.u1:=0; tex.u2:=tex.width/width;
 tex.v1:=0; tex.v2:=tex.height/height;
 tex.stepU:=0.5*(tex.u2-tex.u1)/tex.width;
 tex.stepV:=0.5*(tex.v2-tex.v1)/tex.height;
 finally cSect.Leave;
 end;
 except
  on e:Exception do begin
   if tex<>nil then tex.Free;
   result:=nil;
   Log.Error('AllocImage error: '+ExceptionMsg(e));
   raise;
  end;
 end;
end;

constructor TGLResourceManager.Create;
var
 texUnits:GLint;
begin
 try
  resourceManagerGL:=self;

  mainThreadID:=GetCurrentThreadId;
  glGetIntegerv(GL_MAX_ARRAY_TEXTURE_LAYERS,@maxLayers);
  glGetIntegerv(GL_MAX_3D_TEXTURE_SIZE,@max3D);
  {$IFDEF GLES}
  glGetIntegerv(GL_MAX_TEXTURE_SIZE, @maxTextureSize);
  maxRBsize:=maxTextureSize;
  {$ELSE}
  glGetIntegerv(GL_MAX_TEXTURE_SIZE, @maxTextureSize);
  glGetIntegerv(GL_MAX_RENDERBUFFER_SIZE, @maxRBsize);
  {$ENDIF}
  maxRTsize:=Min(maxTextureSize,maxRBsize);
  Log.Msg(Format('Maximal sizes: TEX: %d / RT: %d / RB: %d',[maxTextureSize,maxRTsize,maxRBsize]));
  glGetIntegerv(GL_MAX_COMBINED_TEXTURE_IMAGE_UNITS,@texUnits);
  if texUnits<=TEX_UNIT_SCRATCH then // below the minimum of GL 3.3 and ES 3.0
   raise EError.Create(Format('%d texture units, %d required',[texUnits,TEX_UNIT_SCRATCH+1]));
 except
  on e:Exception do begin
   Log.Force('Error in GLTexMan constructor: '+ExceptionMsg(e));
   raise EFatalError.Create('GLTextMan: '+ExceptionMsg(e));
  end;
 end;
 CheckForGLError('ResMan.Create');
end;

destructor TGLResourceManager.Destroy;
var
 hash:PObjectHash;
 list:TNamedObjects;
 i,leftoverCnt:integer;
begin
 // Requires a valid GL context because FreeImage deletes GL objects.
 // If some textures are still alive here, we log and force cleanup.
 DebugMsg('[LIFECYCLE] Destroy %s',[ClassName]);
 Log.Msg('[LIFECYCLE] Destroy '+ClassName);
 DrainGLReleases;
 // Free all remaining textures
 hash:=TGLTexture.ClassHash;
 if hash<>nil then begin
  list:=hash.ListObjects;
  leftoverCnt:=length(list);
  if leftoverCnt>0 then begin
   Log.Warn('GLResourceManager.Destroy: %d textures are still alive, forcing cleanup',[leftoverCnt]);
  end;
  for i:=0 to high(list) do
   FreeImage(TTexture(list[i]));
 end;
 resourceManagerGL:=nil;
 inherited;
end;

procedure TGLResourceManager.Dump(st:string);
begin

end;

procedure TGLResourceManager.FreeImage(var image:TTexture);
var
 tex:TGLTexture;
begin
 if image=nil then exit;
 if not (image is TGLTexture) then raise EWarning.Create('FI: not a GL texture');
 tex:=TGLTexture(image);
 if tex.layerOwner<>nil then raise EWarning.Create('Array layers are borrowed');
 cSect.Enter;
 try
  // Secondary windows release their own local objects directly. Worker calls
  // transfer their reference to the next main frame or the final drain.
  if not InMainThread and not (glThread and ((tex.ownerThread=GetCurrentThreadID) or
     (tex.fboOwner=GetCurrentThreadID))) then begin
   SetLength(deferredImages,length(deferredImages)+1);
   deferredImages[high(deferredImages)]:=image;
   Atomic.Inc(pendingImages);
   image:=nil;
   exit;
  end;
  image:=nil;
  if Atomic.Dec(tex.refCounter)>=0 then exit;
  if tex.parent<>nil then begin
   tex.DetachView;
   FreeImage(tex.parent);
  end;
  tex.Free;
 finally
  cSect.Leave;
 end;
end;

procedure TGLResourceManager.FreeMetaTexSpace(n: integer);
begin

end;

procedure TGLResourceManager.FreeVidMem;
begin

end;

function TGLResourceManager.GetStatus(line:byte):string;
begin
 result:=GLResourceStatus;
end;

procedure TGLResourceManager.SetTexFilter(img:TTexture;filter:TTexFilter);
begin
 TGLTexture(img).filter:=filter;
 TGLTexture(img).UpdateFilter;
end;

procedure TGLResourceManager.MakeOnline(img:TTexture);
var
 tex:TGLTexture;
begin
 if img=nil then begin
  //curTextures[stage]:=nil;
  exit;
 end;
 ASSERT(img is TGLTexture);
 tex:=TGLTexture(img);
 if not tex.online then tex.UploadInternalData;
end;

procedure TGLResourceManager.BindToUnit(img:TTexture;texUnit:integer);
var
 tex:TGLTexture;
begin
 ASSERT((img is TGLTexture) and (texUnit>=0) and (texUnit<TEX_UNIT_SCRATCH));
 tex:=TGLTexture(img);
 if not tex.online then tex.UploadInternalData; // allocates the GL name on the first upload
 if tex.IsBound(texUnit) then exit;
 ActiveTextureUnit(texUnit);
 tex.Bind;
end;

function TGLResourceManager.QueryParams(width, height: integer;
  format: TImagePixelFormat; usage: integer): boolean;
var
 res,maxSize:integer;
 glFormat,subFormat,InternalFormat:cardinal;
begin
 result:=true;
 if not (format in [ipfARGB,ipfRGB,ipf1555,ipf4444,ipf565]) then begin
  result:=false;
  exit;
 end;
 if usage and aiRenderTarget<>0 then maxSize:=maxRTsize
  else maxSize:=maxTextureSize;
 if (width>maxSize) or (height>maxSize) then begin
  result:=false;
  exit;
 end;
 // GL_PROXY_TEXTURE_2D doesn't exist in GLES: the size limit comparison above
 // is the whole check there, no format-capability probe.
 {$IFNDEF GLES}
 GetGLFormat(format,glFormat,subFormat,internalFormat);
 glTexImage2D(GL_PROXY_TEXTURE_2D,0,internalFormat,width,height,0,glFormat,subFormat,nil);
 glGetTexLevelParameteriv(GL_PROXY_TEXTURE_2D,0,GL_TEXTURE_INTERNAL_FORMAT,@res);
 CheckForGLError('18');
 if res=0 then result:=false;
 {$ENDIF}
end;

procedure TGLResourceManager.ResizeImage(var img:TTexture;newWidth,newHeight:integer);
var
 glFormat,subFormat,internalFormat:cardinal;
 old:TTexture;
begin
 if img.HasFlag(tfRenderTarget) then begin
  ValidateImageSize(newWidth,newHeight,img.pixelFormat,aiRenderTarget or aiDepthBuffer);
  if Max(newWidth,newHeight)>maxRTsize then raise EWarning.Create('RT texture too large');
 end;
 // Render target -> resize
 // TODO: consider size quantization (over-allocate storage, render via viewport) to avoid
 // driver-side realloc on every tick of interactive window resize (resize storm)
 if img.HasFlag(tfRenderTarget) then
  with img as TGLTexture do begin
   width:=newWidth;
   height:=newHeight;
   if texName<>0 then begin /// TODO: check carefuly
    BindScratch;
    GetGLFormat(img.PixelFormat,glFormat,subFormat,internalFormat);
    glTexImage2D(GL_TEXTURE_2D,0,internalFormat,width,height,0,glFormat,subFormat,nil);
   end;
   CheckForGLError('19');
   if rbo<>0 then begin
    glBindRenderbuffer(GL_RENDERBUFFER, rbo);
    glRenderbufferStorage(GL_RENDERBUFFER, DEPTH_RB_FORMAT, width, height);
   end;
   exit;
  end;
 // Regular texture -> re-allocate
 old:=img;
 img:=AllocImage(newWidth,newHeight,img.PixelFormat,img.caps,img.name);
 FreeImage(old);
end;

procedure TGLResourceManager.AttachDepthBuffer(tex,dBuf:TTexture);
var
 target,depth:TGLTexture;
 prevFrameBuffer:glint;
begin
 ASSERT(tex.HasFlag(tfRenderTarget));
 ASSERT(dBuf.HasFlag(tfRenderTarget));
 target:=tex as TGLTexture;
 depth:=dBuf as TGLTexture;
 target.CheckTargetOwner;
 // Save framebuffer binding
 glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING,@prevFramebuffer);
 glBindFramebuffer(GL_FRAMEBUFFER,target.fbo);
 if depth.rbo<>0 then
  glFramebufferRenderBuffer(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_RENDERBUFFER,depth.rbo)
 else
  {$IFDEF GLES}
  // glFramebufferTexture (no target dimension) is GL 3.2+/ES 3.2, not core in ES 3.0.
  glFramebufferTexture2D(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,GL_TEXTURE_2D,depth.texname,0);
  {$ELSE}
  glFramebufferTexture(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,depth.texname,0);
  {$ENDIF}

 // Restore framebuffer binding
 glBindFramebuffer(GL_FRAMEBUFFER,prevFrameBuffer);
end;
{$ENDREGION}

// ---- Data buffers ----
{$REGION BUFFERS}
function BufferBytes(stride,count:integer):integer;
 begin
  if (stride<=0) or (count<0) or (int64(stride)*count>High(integer)) then
   raise EWarning.Create('Invalid buffer size');
  result:=stride*count;
 end;

function GLUsage(usage:TBufferUsage):cardinal;
 begin
  case usage of
   buStatic:result:=GL_STATIC_DRAW;
   buDynamic:result:=GL_DYNAMIC_DRAW;
   buTemporary:result:=GL_STREAM_DRAW;
   else raise EWarning.Create('Invalid buffer usage');
  end;
 end;

function AllocateVB(vb:TVertexBufferGL;usage:TBufferUsage):TVertexBuffer;
 begin
  try
   vb.usage:=GLUsage(usage);
   glGenBuffers(1,@vb.buffer);
   if vb.buffer<>0 then TrackGLResource(grVB,1);
   if vb.buffer=0 then begin
    CheckForGLError('GenVB');
    raise EError.Create('Cannot allocate VB');
   end;
   glBindBuffer(GL_ARRAY_BUFFER,vb.buffer);
   TrackArrayBufferBinding(vb.buffer);
   glBufferData(GL_ARRAY_BUFFER,vb.sizeInBytes,nil,vb.usage);
   CheckForGLError('AllocVB');
   SetGLObjectLabel(GL_BUFFER,vb.buffer,BuildVBLabel(vb));
   result:=vb;
  except
   if vb.buffer<>0 then begin
    glBindBuffer(GL_ARRAY_BUFFER,0);
    TrackArrayBufferBinding(0);
   end;
   vb.Free;
   raise;
  end;
 end;

function TGLResourceManager.AllocVertexBuffer(layout:TVertexLayout;numVertices:integer;
  usage:TBufferUsage;flags:cardinal):TVertexBuffer;
 begin
  BufferBytes(layout.stride,numVertices);
  result:=AllocateVB(TVertexBufferGL.Create(layout,numVertices,flags),usage);
 end;

function TGLResourceManager.AllocRawVertexBuffer(strideBytes,numVertices:integer;
  usage:TBufferUsage;flags:cardinal):TVertexBuffer;
 begin
  BufferBytes(strideBytes,numVertices);
  result:=AllocateVB(TVertexBufferGL.Create(strideBytes,numVertices,flags),usage);
 end;

function TGLResourceManager.AllocIndexBuffer(indCount:integer;elementSize:integer;
  usage:TBufferUsage;flags:cardinal):TIndexBuffer;
 var
  ib:TIndexBufferGL;
 begin
  if not (elementSize in [2,4]) then raise EWarning.Create('Invalid index size');
  BufferBytes(elementSize,indCount);
  ib:=TIndexBufferGL.Create(indCount,elementSize,flags);
  try
   ib.usage:=GLUsage(usage);
   glGenBuffers(1,@ib.buffer);
   if ib.buffer<>0 then TrackGLResource(grIB,1);
   if ib.buffer=0 then begin
    CheckForGLError('GenIB');
    raise EError.Create('Cannot allocate IB');
   end;
   glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,ib.buffer);
   TrackElementBufferBinding(ib.buffer);
   glBufferData(GL_ELEMENT_ARRAY_BUFFER,ib.sizeInBytes,nil,ib.usage);
   CheckForGLError('AllocIB');
   SetGLObjectLabel(GL_BUFFER,ib.buffer,BuildIBLabel(ib));
   result:=ib;
  except
   if ib.buffer<>0 then begin
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,0);
    TrackElementBufferBinding(0);
   end;
   ib.Free;
   raise;
  end;
 end;

procedure TGLResourceManager.UseVertexBuffer(vb:TVertexBuffer);
begin
 if vb<>nil then vb.BeginRead;
 if vb<>nil then
  glBindBuffer(GL_ARRAY_BUFFER,TVertexBufferGL(vb).buffer)
 else
  glBindBuffer(GL_ARRAY_BUFFER,0);
 if vb<>nil then
  TrackArrayBufferBinding(TVertexBufferGL(vb).buffer)
 else
  TrackArrayBufferBinding(0);
 if vb<>nil then vb.EndRead;
end;

procedure TGLResourceManager.UseIndexBuffer(ib:TIndexBuffer);
begin
 if ib<>nil then ib.BeginRead;
 if ib<>nil then
  glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,TIndexBufferGL(ib).buffer)
 else
  glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,0);
 if ib<>nil then
  TrackElementBufferBinding(TIndexBufferGL(ib).buffer)
 else
  TrackElementBufferBinding(0);
 if ib<>nil then ib.EndRead;
end;

procedure TGLResourceManager.FreeBuffer(buf:TEngineBuffer);
begin
 if buf<>nil then buf.Free;
end;

{ TVertexBufferGL }

destructor TVertexBufferGL.Destroy;
begin
 ResetPublishState;
 if buffer<>0 then begin
  glDeleteBuffers(1,@buffer);
  TrackGLResource(grVB,-1);
 end;
 inherited;
end;

destructor TIndexBufferGL.Destroy;
begin
 ResetPublishState;
 if buffer<>0 then begin
  glDeleteBuffers(1,@buffer);
  TrackGLResource(grIB,-1);
 end;
 inherited;
end;

procedure TVertexBufferGL.Resize(newCount:integer);
begin
 EnsureWritable('Resize');
 BufferBytes(strideBytes,newCount);
 BeginWrite;
 try
  glBindBuffer(GL_ARRAY_BUFFER,buffer);
  TrackArrayBufferBinding(buffer);
  glBufferData(GL_ARRAY_BUFFER,newCount*strideBytes,nil,usage);
  CheckForGLError('ResizeVB');
  count:=newCount;
  sizeInBytes:=newCount*strideBytes;
 finally
  glBindBuffer(GL_ARRAY_BUFFER,0);
  TrackArrayBufferBinding(0);
  EndWrite;
 end;
end;

procedure TVertexBufferGL.Upload(fromVertex,numVertices:integer;vertexData:pointer);
begin
 EnsureWritable('Upload');
 if (fromVertex<0) or (numVertices<0) or (fromVertex>count-numVertices) or
    ((numVertices>0) and (vertexData=nil)) then raise EWarning.Create('Invalid VB upload range');
 BeginWrite;
 try
  glBindBuffer(GL_ARRAY_BUFFER,buffer);
  TrackArrayBufferBinding(buffer);
  glBufferSubData(GL_ARRAY_BUFFER,fromVertex*strideBytes,numVertices*strideBytes,vertexData);
  CheckForGLError('UploadVB');
 finally
  glBindBuffer(GL_ARRAY_BUFFER,0);
  TrackArrayBufferBinding(0);
  EndWrite;
 end;
end;

procedure TIndexBufferGL.Resize(newCount:integer);
begin
 EnsureWritable('Resize');
 BufferBytes(bytesPerIndex,newCount);
 BeginWrite;
 try
  glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,buffer);
  TrackElementBufferBinding(buffer);
  glBufferData(GL_ELEMENT_ARRAY_BUFFER,newCount*bytesPerIndex,nil,usage);
  CheckForGLError('ResizeIB');
  count:=newCount;
  sizeInBytes:=newCount*bytesPerIndex;
 finally
  glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,0);
  TrackElementBufferBinding(0);
  EndWrite;
 end;
end;

procedure TIndexBufferGL.Upload(fromIndex,numIndices:integer;indexData:pointer);
begin
 EnsureWritable('Upload');
 if (fromIndex<0) or (numIndices<0) or (fromIndex>count-numIndices) or
    ((numIndices>0) and (indexData=nil)) then raise EWarning.Create('Invalid IB upload range');
 BeginWrite;
 try
  glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,buffer);
  TrackElementBufferBinding(buffer);
  glBufferSubData(GL_ELEMENT_ARRAY_BUFFER,fromIndex*bytesPerIndex,numIndices*bytesPerIndex,indexData);
  CheckForGLError('UploadIB');
 finally
  glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,0);
  TrackElementBufferBinding(0);
  EndWrite;
 end;
end;

procedure TVertexBufferGL.PublishUpdate;
begin
 if IsThreadLocal then exit;
 if @glFenceSync=nil then exit;
 ResetPublishState;
 publishedSync:=pointer(glFenceSync(GL_SYNC_GPU_COMMANDS_COMPLETE,0));
 if @glFlush<>nil then glFlush;
end;

procedure TVertexBufferGL.WaitForPublish;
begin
 if publishedSync=nil then exit;
 if @glWaitSync<>nil then
  glWaitSync(GLsync(publishedSync),0,high(uint64))
 else
 if @glClientWaitSync<>nil then
  glClientWaitSync(GLsync(publishedSync),GL_SYNC_FLUSH_COMMANDS_BIT,high(uint64));
 ResetPublishState;
end;

procedure TVertexBufferGL.ResetPublishState;
begin
 if publishedSync=nil then exit;
 if @glDeleteSync<>nil then
  glDeleteSync(GLsync(publishedSync));
 publishedSync:=nil;
end;

procedure TIndexBufferGL.PublishUpdate;
begin
 if IsThreadLocal then exit;
 if @glFenceSync=nil then exit;
 ResetPublishState;
 publishedSync:=pointer(glFenceSync(GL_SYNC_GPU_COMMANDS_COMPLETE,0));
 if @glFlush<>nil then glFlush;
end;

procedure TIndexBufferGL.WaitForPublish;
begin
 if publishedSync=nil then exit;
 if @glWaitSync<>nil then
  glWaitSync(GLsync(publishedSync),0,high(uint64))
 else
 if @glClientWaitSync<>nil then
  glClientWaitSync(GLsync(publishedSync),GL_SYNC_FLUSH_COMMANDS_BIT,high(uint64));
 ResetPublishState;
end;

procedure TIndexBufferGL.ResetPublishState;
begin
 if publishedSync=nil then exit;
 if @glDeleteSync<>nil then
  glDeleteSync(GLsync(publishedSync));
 publishedSync:=nil;
end;
{$ENDREGION}

// --- Robot API command handler ---

type
  TTextureAccess=class(TTexture)
    class function ListAll:TNamedObjects;
  end;

class function TTextureAccess.ListAll:TNamedObjects;
var
  hash:PObjectHash;
begin
  hash:=ClassHash;
  if hash<>nil then result:=hash^.ListObjects
  else SetLength(result,0);
end;

function RobotCmdResources(const req:TRobotRequest; out body:String8):boolean;
var
  objects:TNamedObjects;
  i:integer;
  t:TGLTexture;
begin
  body:='GL: '+GLResourceStatus+LineBreak;
  objects:=TTextureAccess.ListAll;
  for i:=0 to high(objects) do begin
    if not (objects[i] is TGLTexture) then continue;
    t:=TGLTexture(objects[i]);
    body:=body+'TEX: '+t.name+LineBreak+
      '  glName: '+Conv.ToStr(integer(t.texname))+LineBreak+
      '  width: '+Conv.ToStr(t.width)+LineBreak+
      '  height: '+Conv.ToStr(t.height)+LineBreak+
      '  realWidth: '+Conv.ToStr(t.realWidth)+LineBreak+
      '  realHeight: '+Conv.ToStr(t.realHeight)+LineBreak+
      '  format: '+GetEnumName(TypeInfo(TImagePixelFormat),ord(t.pixelFormat))+LineBreak+
      '  hasFBO: '+Conv.ToStr(t.fbo<>0)+LineBreak;
  end;
  result:=true;
end;

initialization
  RegisterRobotCommand('resources',@RobotCmdResources);
  cSect.Init('GLTexMan',160);
finalization
  cSect.Cleanup;
end.
