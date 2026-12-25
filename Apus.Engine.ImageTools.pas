// Image loading functions implementation (extracted from EngineTools)
//
// Copyright (C) 2020 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.Engine.ImageTools;
interface
 uses Apus.Core, Apus.Images, Apus.GfxFormats, Apus.Engine.API, Apus.Engine.Resources,
  Apus.Threads;

 type
  // An image file read through the VFS (and optionally decoded), not yet an engine
  // resource. Every file image load goes through it: read (Prepare), then a texture
  // (CreateTexture / CreateFileTexture) or a plain image (TakePixels). Prepare needs no
  // graphics and runs on any thread; one thread uses an object at a time.
  TPreparedFileImage=class
  private
   fReference,fPath:String8;
   fFormat:TImageFileType;
   fInfo:TImageFileInfo;
   fData:ByteArray;     // encoded file, nil once decoded
   fRawAlpha:ByteArray; // legacy JPEG alpha sidecar (name.raw), unpacked
   fPixels:TRawImage;   // decoded pixels, nil until decoded
   fEpoch:integer;      // reloadEpoch when the file was chosen
   procedure Decode;
  public
   // Read the file: a reference without extension selects its file (see LoadImageFromFile).
   // decode=true also decodes the pixels now (DDS/PVR stay encoded: their data is copied
   // as is). Raises on a missing, unsupported or corrupt file.
   class function Prepare(const fname:String8;decode:boolean=true):TPreparedFileImage; static;
   destructor Destroy; override;
   // New private texture: not shared, not registered as a file image, not resident
   // until MakeOnline or first use. The data stays here, so it can be called again.
   function CreateTexture(flags:cardinal;forceFormat:TImagePixelFormat=ipfNone):TTexture;
   // Take the decoded image (the caller frees it), decoding now if needed: the file's
   // pixel format (DDS/PVR: top level, may be compressed), the JPEG alpha sidecar applied.
   // The data is gone afterwards: nil on a second call, CreateTexture raises.
   function TakePixels:TRawImage;
   property Reference:String8 read fReference; // as requested, normalized
   property Path:String8 read fPath;           // the file actually read
   property Info:TImageFileInfo read fInfo;    // size, pixel format and mip levels of the file
   // A ReloadFileImages call started after the file was chosen: the data may come from
   // a replaced data layer. CreateFileTexture reads such a file again.
   function Outdated:boolean;
  end;

 // Load an image from a file into a texture (in the optimal format, if not specified explicitly).
 // An already loaded image is shared (see ShareableImage rules in ch21) or taken from an atlas;
 // otherwise the file is read and a new texture is registered as a file image.
 function LoadImageFromFile(fname:String8;flags:cardinal=0;ForceFormat:TImagePixelFormat=ipfNone):TTexture;

 // The same for an image prepared in advance (e.g. by ImgLoadQueue): an already loaded image of
 // its reference or file is shared, otherwise a texture is created from the prepared data
 // and registered. The caller keeps the prepared object. Data prepared before a
 // ReloadFileImages call (prepared.Outdated) is not used: the file is read again.
 function CreateFileTexture(prepared:TPreparedFileImage;flags:cardinal=0;
   ForceFormat:TImagePixelFormat=ipfNone):TTexture;

 // Read the live file images again through the current Files providers (e.g. after
 // switching a data layer such as a graphics theme). Texture objects stay: their
 // holders, names and views see the new pixels, size and format. A reference without
 // extension selects its file again (Files.SelectFile), so the extension may change.
 // Only images whose source key starts with prefix (see TTexture.SourceKey), all if ''.
 // All or nothing: every replacement is decoded and uploaded before any image changes;
 // on failure (missing/corrupt file, a cropped view outside the new size) it raises and
 // the images keep their content. Returns the number of images reloaded.
 // Render thread, between frames, single render window; the caller suspends image
 // creation/destruction for the time of the call. Background preparation may go on:
 // images prepared before the call are marked outdated (TPreparedFileImage.Outdated),
 // and CreateFileTexture reads them again.
 // Not reloaded: images taken from atlases, textures that were not loaded from a file.
 function ReloadFileImages(const prefix:String8=''):integer;

 // (Re)load img from a file; the old texture is freed. A relative path is prefixed with
 // defaultImagesDir. flags=liffDefault resolves to the engine default flags.
 procedure LoadImage(var img:TTexture;fName:String8;flags:cardinal=liffDefault);

 // Save image to file (mostly for debug purposes)
 procedure SaveImage(img:TTexture;fName:String8);

 // Create image from STR format
 function CreateImageFromString(st:string8;padding:integer=0;flags:cardinal=0):TTexture;

 // Create a new texture from a part of the given one (copy pixel data). The new texture is placed in
 // renderable memory, while the source can be anywhere
 function CreateSubImage(source:TTexture;x,y,width,height:integer;flags:integer=0):TTexture;

 // Special case - a copy of the whole image (the data is copied)
 function CreateImageCopy(source:TTexture):TTexture;

 // Wrapper for CopyRect
 procedure CopyImageRect(source,dest:TTexture;sx,sy,width,height,targetX,targetY:integer);

 // Load a texture atlas
 // After that, loading an image that is already in the atlas creates a texture object referencing
 // the atlas instead of loading it from a file
 // Not thread-safe! Don't load atlases in one thread and create images in other thread
 procedure LoadAtlas(fname:string8;scale:single=1.0);
 // Drop the atlas index and its references before shutting down graphics.
 procedure ReleaseAtlases;

 // Set image as render target for FastGFX drawing operations (lock if not locked) Don't forget to unlock!
 procedure EditImage(tex:TTexture);

 // Change image size while keeping its texture space (resolution change)
// procedure ScaleImage(image:TTexture;scaleX,scaleY:single);

 // View on the given area (x2,y2 inclusive) of an image: a clone sharing the
 // storage; the source handle is not modified. Free the result like any texture.
 function CropImage(image:TTexture;x1,y1,x2,y2:integer):TTexture;

 // Shrink an xRGB image by cutting out:
 //   vertical stripes x1..x2-1, x3..x4-1
 //   horizontal stripes y1..y2-1, y3..y4-1
 // The parts are blended (dissolve) over a depth of overlap pixels
 // Stripes may have zero width (x1=x2), but all coordinates must be ordered (0 < x1 <= x2 < x3 <= x4 < width)
 function ShrinkImage(image:TTexture;x1,x2,x3,x4,y1,y2,y3,y4:integer;overlap:integer):TTexture;

 // Expands image this way: where y1..y2 = 456 band, and x1..x2 is 258 band (can also be used for shrinking)
 //  123      1223
 //  456  =>  4556
 //  789      4556
 //           7889
 function ExpandImage(image:TTexture;x1,x2,y1,y2:integer;overlap:integer):TTexture; overload;

 // Create a stretched/shrunk copy of an image (everything in ARGB)
 function ResampleImage(image:TTexture;newWidth,newHeight:integer;sysMem:boolean=false):TTexture;

 // strength: 0..256 (ARGB and xRGB only!)
 procedure SharpenImage(image:TTexture;strength:integer);

 // brightness: -1..1 (0 - no change), contrast: 0..1.., saturation 0..1.. (1 - no change)
 procedure AdjustImage(image:TTexture;brightness,contrast,saturation:single);

 procedure ImageHueSaturation(image:TTexture;hue,saturation:single);

 // Build a tangent-space normal map texture from a height-map texture (ARGB/xRGB, height = pixel luminance).
 // Returns a new ARGB texture of the same size. See Apus.GfxFilters.HeightToNormalMap for strength/wrap semantics.
 function NormalMapFromHeight(heightMap:TTexture;strength:single=2.0;wrap:boolean=true):TTexture;

 function MTFlags(mtWidth,mtHeight:integer):cardinal; // build liffMxxx flags for given width/height values


implementation
uses SysUtils, Apus.Lib, Apus.Strings, Apus.Geom3D, Types,
   Apus.FastGFX, Apus.Colors,
   Apus.GfxFilters, Apus.Compress;

const
  max_subimages = 5000;

var
  atlases:array[1..50] of TTexture;
  aCount:integer;
  // Atlas subimages
  aImages:array[1..max_subimages] of TTexture;
  aFiles:array[1..max_subimages] of String8; // uppercase, no extension
  aHash:array[1..max_subimages] of cardinal;
  aSubCount:integer;

  reloadEpoch:integer; // ReloadFileImages calls so far (see TPreparedFileImage.Outdated)

  // "file name" -> cardinal(TJpegImage) - for jpeg preloading
  jpegImageHash:THash;

var
 defaultLoadImageFlags:cardinal=0;

(*
procedure AddJPEGImage(filename:string;obj:TObject);
begin
 cSect.Enter;
 try
  jpegImageHash.Put(filename,cardinal(obj),true);
  Log.Msg('JPEG image added for '+filename);
 finally
  cSect.Leave;
 end;
end;

function GetJPEGImage(filename:string):TObject;
var
 c:cardinal;
begin
 result:=nil;
 EnterCriticalSection {TODO: use TLock.Enter}(cSect);
 try
  c:=jpegImageHash.Get(filename);
  if c>0 then begin
   result:=TObject(c);
   Log.Msg('Preloaded JPEG image found in hash');
  end;
 finally
  LeaveCriticalSection {TODO: use TLock.Leave}(cSect);
 end;
end; *)


// adjust the pixel format to one supported by the system
procedure AdjustFormat(var ForceFormat:TImagePixelFormat);
begin
 {$IFDEF OPENGL}
  case ForceFormat of
   ipfXRGB,ipfRGB:forceFormat:=ipfARGB;
   ipfARGB,ipf4444,ipf4444r,ipf565,ipf1555,ipf555,ipfDXT1,ipfDXT3,ipfDXT5,ipfPVRTC:exit;
   ipf8bit:forceFormat:=ipfARGB;
   ipfA8,ipfMono8:; // keep as-is
   else
    raise EError.Create('Failed to choose valid pixel format for '+PixFmt2Str(ForceFormat));
  end;
 {$ENDIF}
end;

function ExtractFileExt8(const fname:String8):String8;
var
  i:integer;
begin
  for i:=System.Length(fname) downto 1 do begin
    if (fname[i]='\') or (fname[i]='/') then break;
    if fname[i]='.' then begin
      result:=System.Copy(fname,i,System.Length(fname)-i+1);
      exit;
    end;
  end;
  result:='';
end;

function ExtractFilePath8(const fname:String8):String8;
var
  i:integer;
begin
  for i:=System.Length(fname) downto 1 do
    if (fname[i]='\') or (fname[i]='/') then begin
      result:=System.Copy(fname,1,i);
      exit;
    end;
  result:='';
end;


procedure NormalizeFName(var fname:string8);
var
  ext:string8;
begin
  fname:=fname.ToUpper;
  ext:=ExtractFileExt8(fname);
  if ext<>'' then fname:=fname.Replace(ext,'');
  {$IFDEF IOS}
  fname:=fname.ReplaceAll('\','/');
  {$ENDIF}
end;

procedure ReleaseAtlases;
 begin
  // Each subimage holds a reference to its root. External clones retain
  // their own reference independently of this lookup table.
  while aSubCount>0 do begin
   FreeImage(aImages[aSubCount]);
   aFiles[aSubCount]:='';
   aHash[aSubCount]:=0;
   dec(aSubCount);
  end;
  while aCount>0 do begin
   FreeImage(atlases[aCount]);
   dec(aCount);
  end;
 end;

procedure LoadAtlas(fname:string8;scale:single=1.0);
var
  lines:Strings8;
  i,x,y,w,h,aw,ah:integer;
  img,atlas:TTexture;
  st,path:String8;

 // Take the next whitespace-separated integer from the line
 function NextInt(var line:String8):integer;
  var
   p:integer;
  begin
   line:=line.TrimLeft;
   p:=pos(' ',line);
   if p=0 then p:=length(line)+1;
   result:=Conv.ToInt(copy(line,1,p-1));
   delete(line,1,p-1);
  end;

begin
 try
  path:=ExtractFilePath8(fname);
  lines:=Files.LoadAsString(Files.FixName(fname+'.atl')).ReplaceAll(#9,' ').SplitLines;
  st:=lines[0];
  aw:=NextInt(st); ah:=NextInt(st);
  if aCount>=high(atlases) then
   raise EError.Create('Too many atlases loaded: '+fname);
  atlas:=LoadImageFromFile(fname);
  inc(aCount);
  atlases[aCount]:=atlas;
  for i:=1 to high(lines) do begin
   st:=lines[i];
   x:=NextInt(st); y:=NextInt(st); w:=NextInt(st); h:=NextInt(st);
   st:=st.Trim;
   if (st='') or (w=0) or (h=0) then continue;
   if aSubCount>=high(aImages) then
    raise EError.Create('Too many atlas subimages in '+fname);
   inc(aSubCount);
   img:=atlas.ClonePart(Rect(x,y,x+w,y+h));
   aImages[aSubCount]:=img;
   st:=path+st;
   NormalizeFName(st);
   aFiles[aSubCount]:=st;
   aHash[aSubCount]:=strHash(st);
   if length(st)>15 then st:=copy(st,length(st)-14,15);
   img.name:='_'+Str8(st); // non-unique label (clones never enter the name registry)
//   if scale<>1.0 then ScaleImage(img,scale,scale);
  end;
 except
  on e:Exception do raise EError.Create('Failed to load atlas '+fname+': '+ExceptionMsg(e));
 end;
end;

function NormalMapFromHeight(heightMap:TTexture;strength:single;wrap:boolean):TTexture;
begin
 ASSERT(heightMap.PixelFormat in [ipfARGB,ipfxRGB]);
 result:=AllocImage(heightMap.width,heightMap.height,ipfARGB,aiTexture,heightMap.name+'_nm') as TTexture;
 heightMap.Lock(0,lmReadOnly);
 result.Lock;
 try
  HeightToNormalMap(heightMap.data,heightMap.pitch, result.data,result.pitch,
    heightMap.width,heightMap.height, strength,wrap);
 finally
  result.Unlock;
  heightMap.Unlock;
 end;
end;

function MTFlags(mtWidth,mtHeight:integer):cardinal;
begin
 if mtWidth<128 then mtWidth:=128;
 if mtHeight<128 then mtHeight:=128;
 result:=(NextPow2(mtWidth)-7) shl 16+(NextPow2(mtHeight)-7) shl 20;
end;

function FindFileInAtlas(fname:String8):integer;
var
  i:integer;
  h:cardinal;
begin
  result:=0;
  NormalizeFName(fname);
  h:=strHash(fname);
  for i:=1 to aSubCount do
   if aHash[i]=h then
    if fname=aFiles[i] then begin
     result:=i; exit;
    end;
end;

// Find the image file for a name without extension. The provider chooses (Files.SelectFile):
// by default the newest candidate wins, on equal timestamps the earlier extension in the list
function FindProperFile(fname:String8;dontFail:boolean=false):String8;
 const
  EXTENSIONS:array[0..6] of String8=('.dds','.tga','.png','.webp','.jpg','.pvr','.txt');
 var
  i:integer;
  names:Strings8;
 begin
  names:=nil;
  for i:=0 to high(EXTENSIONS) do begin
   {$IFNDEF WEBP}if EXTENSIONS[i]='.webp' then continue;{$ENDIF}
   {$IFNDEF IOS}if EXTENSIONS[i]='.pvr' then continue;{$ENDIF}
   names.Add(fname+EXTENSIONS[i]);
  end;
  i:=Files.SelectFile(names); // a layered provider may prefer its top layer
  if i>=0 then result:=names[i]
   else result:='';
  if (result='') and not dontFail then
   raise EWarning.Create(fname+' not found');
 end;

// Legacy JPEG alpha sidecar (name.raw, optionally RLE-packed), nil if none
function ReadRawAlpha(const fname:String8):ByteArray;
 var
  alphaPath:String8;
 begin
  result:=nil;
  alphaPath:=Files.ChangeExt(fname,'.raw');
  if not Files.Exists(alphaPath) then exit;
  result:=Files.LoadAsBytes(alphaPath);
  if (length(result)>0) and (RLE.CheckHeader(@result[0],length(result))>0) then
   result:=RLE.Unpack(@result[0],length(result));
 end;

// Put the sidecar alpha into an ARGB image (other formats have no alpha to take it).
// Sidecars store 5-bit alpha (0..31), not 8-bit samples.
procedure ApplyRawAlpha(image:TRawImage;const alpha:ByteArray;const fname:String8);
 var
  x,y,k:integer;
  dp:PByte;
 begin
  if (length(alpha)=0) or (image.PixelFormat<>ipfARGB) then exit;
  if length(alpha)<image.width*image.height then
   raise EError.Create('RAW alpha size mismatch for '+fname);
  k:=0;
  for y:=0 to image.height-1 do begin
   dp:=image.data; inc(dp,y*image.pitch+3);
   for x:=0 to image.width-1 do begin
    dp^:=Min(255,round(8.22*alpha[k]));
    inc(dp,4);
    inc(k);
   end;
  end;
 end;

// Decode into image: allocate=true creates it in the file's pixel format,
// otherwise the existing image is filled with format conversion
procedure DecodeImageSource(format:TImageFileType;const data:ByteArray;var image:TRawImage;
  allocate:boolean);
 begin
  ASSERT(allocate=(image=nil));
  case format of
   ifTGA:LoadTGA(data,image,allocate);
   ifJPEG:LoadJPEG(data,image);
   ifPNG:LoadPNG(data,image);
   ifWebP:LoadWebP(data,image);
   ifPVR:LoadPVR(data,image,allocate);
   ifDDS:LoadDDS(data,image,allocate);
  end;
 end;

// Read a file chosen for ref (path has an extension)
function ReadPreparedImage(const ref,path:String8;decode:boolean):TPreparedFileImage;
 begin
  Log.Msg('Loading '+path);
  result:=TPreparedFileImage.Create;
  try
   result.fReference:=ref;
   result.fPath:=path;
   result.fData:=Files.LoadAsBytes(path);
   if length(result.fData)<30 then raise EError.Create('Bad image file: '+path);
   result.fFormat:=CheckImageFormat(result.fData,result.fInfo);
   if not (result.fFormat in [ifTGA,ifJPEG,ifPNG,ifWebP,ifDDS,ifPVR]) then
    raise EError.Create('Image format not supported: '+path);
   if result.fFormat in [ifDDS,ifPVR] then // kept encoded: check now that the data is all there
    try
     ValidateImageData(result.fData);
    except
     on e:Exception do raise EError.Create(ExceptionMsg(e)+': '+path);
    end;
   if result.fFormat=ifJPEG then result.fRawAlpha:=ReadRawAlpha(path);
   if decode and not (result.fFormat in [ifDDS,ifPVR]) then result.Decode;
  except
   result.Free;
   raise;
  end;
 end;

class function TPreparedFileImage.Prepare(const fname:String8;decode:boolean):TPreparedFileImage;
 var
  ref,path:String8;
  epoch:integer;
 begin
  epoch:=reloadEpoch; // before the file is chosen: the extension may change with the layer
  ref:=Files.FixName(fname);
  path:=ref;
  if ExtractFileExt8(path)='' then path:=FindProperFile(path);
  result:=ReadPreparedImage(ref,path,decode);
  result.fEpoch:=epoch;
 end;

function TPreparedFileImage.Outdated:boolean;
 begin
  result:=fEpoch<>reloadEpoch;
 end;

destructor TPreparedFileImage.Destroy;
 begin
  fPixels.Free;
  inherited;
 end;

procedure TPreparedFileImage.Decode;
 begin
  if fData=nil then exit; // decoded or taken
  if length(fRawAlpha)>0 then begin // the sidecar needs an ARGB image to go into
   fPixels:=TBitmapImage.Create(fInfo.width,fInfo.height,ipfARGB);
   DecodeImageSource(fFormat,fData,fPixels,false);
   ApplyRawAlpha(fPixels,fRawAlpha,fPath);
  end else
   DecodeImageSource(fFormat,fData,fPixels,true);
  if fPixels=nil then raise EError.Create('Image decoder returned no pixels: '+fPath);
  fData:=nil;
 end;

function TPreparedFileImage.TakePixels:TRawImage;
 begin
  Decode;
  result:=fPixels;
  fPixels:=nil;
 end;

// Copy the mip chain of a DDS file into the texture levels as is (DXT blocks can't be
// converted). The levels follow each other after the header, each half the previous size.
procedure CopyDDSLevels(tex:TTexture;const data:ByteArray;levels:integer;const fname:String8);
 var
  level,offset,size:integer;
 begin
  offset:=4+124; // 'DDS ' and the fixed-size header
  for level:=0 to levels-1 do begin
   tex.Lock(level); // allocates the level storage and its pitch
   try
    size:=tex.pitch*((Max(tex.height shr level,1)+3) div 4); // rows of 4x4 blocks
    if offset+size>length(data) then
     raise EError.Create('DDS mip chain is truncated: '+fname);
    move(data[offset],tex.data^,size);
   finally
    tex.Unlock;
   end;
   inc(offset,size);
  end;
 end;

function TPreparedFileImage.CreateTexture(flags:cardinal;forceFormat:TImagePixelFormat):TTexture;
 var
  aFlags:cardinal;
  levels:integer;
  img:TRawImage;
 begin
  if (fData=nil) and (fPixels=nil) then
   raise EError.Create('Prepared image data already taken: '+fPath);
  // 1. PIXEL FORMAT
  if length(fRawAlpha)>0 then forceFormat:=ipfARGB;
  if Bits.HasAll(flags,liffSRGB) then begin
   if fInfo.format in [ipfDXT1,ipfDXT3,ipfDXT5,ipfPVRTC] then
    raise EError.Create('Compressed sRGB color maps are not supported: '+fPath);
   forceFormat:=ipfARGB;
  end;
  if forceFormat=ipfNone then forceFormat:=fInfo.format;
  if forceFormat=ipf32bpp then
   if fInfo.format in [ipfXRGB,ipfRGB,ipf555,ipf565] then forceFormat:=ipfXRGB
    else forceFormat:=ipfARGB;
  AdjustFormat(forceFormat);
  // DDS holds DXT blocks only (see CheckImageFormat): they are copied, never converted
  if (fFormat=ifDDS) and (forceFormat<>fInfo.format) then
   raise EError.Create('Can''t convert compressed image '+fPath+' to '+PixFmt2Str(forceFormat));

  // 2. STORAGE
  if Bits.HasAll(flags,liffSysMem) then aFlags:=aiSysMem else aFlags:=0;
  if Bits.HasAll(flags,liffClampV) then aFlags:=aFlags or aiTexture or aiClampV
  else if Bits.HasAll(flags,liffTexture) then aFlags:=aFlags or aiTexture
   else aFlags:=aFlags or aiClampUV;
  if Bits.HasAll(flags,liffSRGB) then aFlags:=aFlags or aiTexture or aiSRGB;
  if Bits.HasAll(flags,liffPow2) then aFlags:=aFlags or aiTexture or aiPow2;
  if Bits.HasAll(flags,liffMipMaps) then aFlags:=aFlags or aiTexture or aiAutoMipmap; // NPOT mip chains are baseline: no padding
  levels:=1;
  if fFormat=ifDDS then begin
   // the file's own mip chain; compressed textures can't generate one anyway
   levels:=Clamp(integer(fInfo.miplevels),1,Log2i(Max(fInfo.width,fInfo.height)+1)); // a full chain ends at 1 pixel
   aFlags:=aFlags and not aiAutoMipmap;
  end else
  if fInfo.miplevels>1 then // PVR: only level 0 is read, the rest is generated
   aFlags:=aFlags or aiAutoMipmap;
  aFlags:=aFlags or (flags and $FF0000); // keep some flags
  // Non-unique label: file identity lives in the source registry (src), not in the
  // name registry, so a private copy of the same file never collides
  result:=AllocImage(fInfo.width,fInfo.height,levels-1,forceFormat,aFlags,
    '_'+TTexture.SourceKey(fPath)) as TTexture;

  // 3. PIXELS
  try
   if fFormat=ifDDS then
    CopyDDSLevels(result,fData,levels,fPath)
   else begin
    result.Lock(0);
    try
     img:=result.GetRawImage;
     try
      if fPixels<>nil then
       img.CopyPixelDataFrom(fPixels)
      else begin
       DecodeImageSource(fFormat,fData,img,false);
       ApplyRawAlpha(img,fRawAlpha,fPath);
      end;
     finally
      img.Free;
     end;
    finally
     result.Unlock;
    end;
   end;
   // Frozen content is the default: only immutable textures can be shared
   if not Bits.HasAll(flags,liffAllowChange) then result.MakeImmutable;
  except
   FreeImage(result); // a half-loaded texture is released, not leaked
   raise;
  end;
 end;

// Can an already loaded texture serve this request? Only frozen content is shared,
// thread-local textures never are, and the storage settings must match the ones the
// first loader chose (format, clamp mode, power-of-two storage). Mipmaps that were not
// asked for do no harm (a file with a mip chain brings its own).
function ShareableImage(tex:TTexture;flags:cardinal;forceFormat:TImagePixelFormat):boolean;
 var
  wantClamp,wantMips:boolean;
 begin
  if tex.HasFlag(tfThreadLocal) or not tex.HasFlag(tfImmutable) then exit(false);
  if Bits.HasAll(flags,liffAllowChange) then exit(false);
  if (forceFormat<>ipfNone) and (tex.loadRequest.format<>forceFormat) and
    (tex.pixelFormat<>forceFormat) then exit(false);
  wantClamp:=not Bits.HasAny(flags,liffTexture or liffClampV); // as CreateTexture chooses aiClampUV
  wantMips:=Bits.HasAll(flags,liffMipMaps);
  result:=(wantClamp=tex.HasFlag(tfClamped)) and
    (Bits.HasAll(flags,liffClampV)=tex.HasFlag(tfClampV)) and ((tex.mipmaps>0) or not wantMips) and
    (Bits.HasAll(flags,liffSRGB)=tex.HasFlag(tfSRGB)) and
    ((flags and (liffPow2 or liffSysMem))=(tex.loadRequest.flags and (liffPow2 or liffSysMem)));
 end;

// An already loaded image that serves a request for ref: a shareable texture of this
// file (with extension) or of this image, any of its files (without), or an atlas entry.
// Returns a new reference (release with FreeImage), nil if none.
function FindLoadedImage(const ref:String8;flags:cardinal;forceFormat:TImagePixelFormat):TTexture;
 var
  tex:TTexture;
  i:integer;
 begin
  tex:=TTexture.FindByFile(ref);
  if (tex<>nil) and ShareableImage(tex,flags,forceFormat) then exit(tex.AddRef);
  if not Bits.HasAny(flags,liffSRGB or liffClampV or liffNoAtlas) then begin
   i:=FindFileInAtlas(ref);
   if i>0 then exit(aImages[i].Clone);
  end;
  result:=nil;
 end;

// Share a loaded image of the prepared reference or file, otherwise create a texture
// from the prepared data and register it as a file image. Raises on failure.
function FileTexture(prepared:TPreparedFileImage;flags:cardinal;forceFormat:TImagePixelFormat):TTexture;
 var
  request:TImageLoadRequest;
  loaded:TTexture;
 begin
  result:=FindLoadedImage(prepared.fReference,flags,forceFormat);
  if (result=nil) and (prepared.fPath<>prepared.fReference) then
   result:=FindLoadedImage(prepared.fPath,flags,forceFormat);
  if result<>nil then exit;
  loaded:=TTexture.FindByFile(prepared.fReference);
  if loaded=nil then loaded:=TTexture.FindByFile(prepared.fPath);
  if loaded<>nil then
   Log.Warn('Image %s is already loaded with different settings - loading a private copy',[loaded.src]);
  result:=prepared.CreateTexture(flags,forceFormat);
  result.src:=TTexture.SourceKey(prepared.fPath);
  request.ref:=prepared.fReference;
  request.flags:=flags;
  request.format:=forceFormat;
  result.SetLoadRequest(request);
 end;

// Failure policy of the file image loaders: nil with liffNoFail, a warning otherwise
function LoadFailed(const fname:String8;flags:cardinal;e:Exception):TTexture;
 begin
  if Bits.HasAll(flags,liffNoFail) then exit(nil);
  raise EWarning.Create(fname+' - Loading failed: '+ExceptionMsg(e));
 end;

function CreateFileTexture(prepared:TPreparedFileImage;flags:cardinal;ForceFormat:TImagePixelFormat):TTexture;
 begin
  if prepared.Outdated then begin
   Log.Msg(prepared.Reference+' was prepared before a reload: loading it again');
   exit(LoadImageFromFile(prepared.Reference,flags,ForceFormat));
  end;
  try
   result:=FileTexture(prepared,flags,ForceFormat);
  except
   on e:Exception do result:=LoadFailed(prepared.fPath,flags,e);
  end;
 end;

function LoadImageFromFile(fname:String8;flags:cardinal;ForceFormat:TImagePixelFormat):TTexture;
 var
  prepared:TPreparedFileImage;
  path:String8;
  time:int64;
 begin
  prepared:=nil;
  try
   try
    // 1. FIND: an already loaded image or an atlas entry
    fname:=Files.FixName(fname);
    result:=FindLoadedImage(fname,flags,ForceFormat);
    if result<>nil then exit;
    // 2. PREPARE: read the file, decoding is left to the texture (no intermediate copy)
    time:=CoreTime.Ticks;
    path:=fname;
    if ExtractFileExt8(path)='' then begin
     path:=FindProperFile(path,Bits.HasAll(flags,liffNoFail));
     if path='' then exit(nil);
    end;
    prepared:=ReadPreparedImage(fname,path,false);
    // 3. CREATE: the chosen file may already be loaded by its own name
    result:=FileTexture(prepared,flags,ForceFormat);
    time:=CoreTime.Ticks-time;
    if time>30 then Log.Msg('Slow image loading: '+IntToStr(time)+' - '+path);
   except
    on e:Exception do result:=LoadFailed(fname,flags,e);
   end;
  finally
   prepared.Free;
  end;
 end;

function ReloadFileImages(const prefix:String8=''):integer;
var
 all,images,donors:TTextures;
 keys:Strings8;
 request:TImageLoadRequest;
 prepared:TPreparedFileImage;
 key:String8;
 i,n:integer;
begin
 if multiWindowMode then raise EWarning.Create('File image reload requires a single render window');
 Atomic.Inc(reloadEpoch); // images prepared so far may hold the old layer's data
 all:=TTexture.FileImages;
 // the images to reload
 key:=TTexture.SourceKey(prefix);
 SetLength(images,length(all)); n:=0;
 for i:=0 to high(all) do
  if (prefix='') or TTexture.SourceKey(all[i].loadRequest.ref).StartsWith(key,true) then begin
   images[n]:=all[i]; inc(n);
  end;
 SetLength(images,n);
 SetLength(donors,n); SetLength(keys,n);
 try
  // 1. PREPARE: decode every replacement into a private donor and make it GPU-ready,
  // nothing visible changes
  for i:=0 to n-1 do begin
   request:=images[i].loadRequest;
   prepared:=nil;
   try
    try
     prepared:=TPreparedFileImage.Prepare(request.ref,false);
     donors[i]:=prepared.CreateTexture(request.flags,request.format);
     keys[i]:=TTexture.SourceKey(prepared.Path);
    except
     on e:Exception do raise EWarning.Create(request.ref+' - Loading failed: '+ExceptionMsg(e));
    end;
   finally
    prepared.Free;
   end;
   images[i].PrepareContentExchange(donors[i]);
  end;
  // 2. COMMIT: exchanges don't fail once prepared
  for i:=0 to n-1 do images[i].ExchangeContent(donors[i]);
  TTexture.ChangeSources(images,keys);
  result:=n;
 finally
  // donors hold the old storage now (or the unused replacements after a failure)
  for i:=0 to n-1 do FreeImage(donors[i]);
 end;
end;

function CreateSubImage(source:TTexture;x,y,width,height,flags:integer):TTexture;
var
 tex:TTexture;
 i,PixSize:integer;
 sp,dp:PByte;
begin
 ASSERT((x>=0) and (y>=0) and (x+width<=source.width) and (y+height<=source.height));
 tex:=AllocImage(width,height,source.PixelFormat,flags,'p_'+source.name) as TTexture;
 tex.Lock;
 source.Lock(0,lmReadOnly);
 sp:=source.data;
 dp:=tex.data;
 PixSize:=PixelSize[source.pixelFormat] div 8;
 inc(sp,source.pitch*y+x*PixSize);
 for i:=1 to height do begin
  move(sp^,dp^,width*PixSize);
  inc(sp,source.pitch);
  inc(dp,tex.pitch);
 end;
 source.Unlock;
 tex.unlock;
 result:=tex;
end;

function CreateImageCopy(source:TTexture):TTexture;
begin
 result:=CreateSubImage(source,0,0,source.width,source.height,aiMW1024+aiMH1024);
end;

procedure CopyImageRect(source,dest:TTexture;sx,sy,width,height,targetX,targetY:integer);
begin
 source.Lock(0,lmReadOnly);
 dest.Lock(0);
 try
  CopyRect(source.data,source.pitch,dest.data,dest.pitch,
   sx,sy,width,height,targetX,targetY);
 finally
  dest.Unlock;
  source.Unlock;
 end;
end;

function CreateImageFromString(st:string8;padding:integer;flags:cardinal):TTexture;
 var
  image:TRawImage;
 begin
  image:=nil;
  Apus.GfxFormats.LoadSTR(st,image);
  image.Expand(padding,padding,padding,padding);
  result:=AllocImage(image.width,image.height,ipfARGB,flags,'STR');
  result.Upload(image.data,image.pitch,image.pixelFormat);
  image.Free;
 end;

procedure LoadImage(var img:TTexture;fName:String8;flags:cardinal=liffDefault);
 begin
   if flags=liffDefault then flags:=defaultLoadImageFlags;
   if img<>nil then FreeImage(TTexture(img));

   if Files.IsPathRelative(fName) and
     not fName.StartsWith('..') then fName:=defaultImagesDir+fName;
   img:=LoadImageFromFile(fName,flags,ipf32bpp);
 end;

procedure SaveImage(img:TTexture;fName:String8);
 var
   buf:ByteArray;
 begin
   fname:=Files.FixName(fname);
   img.Lock(0,lmReadOnly);
   try
    buf:=SaveTGA(img.GetRawImage);
    Files.Save(fname,buf);
   finally
    img.Unlock;
   end;
 end;

procedure EditImage(tex:TTexture);
 begin
  if not tex.IsLocked then tex.lock(0);
  SetRenderTarget(tex.data,tex.pitch,tex.width,tex.height);
 end;

function CropImage(image:TTexture;x1,y1,x2,y2:integer):TTexture;
 begin
  result:=image.ClonePart(Rect(x1,y1,x2+1,y2+1));
 end;

{procedure ScaleImage(image:TTexture;scaleX,scaleY:single);
 begin
  image.width:=round(image.width/scaleX);
  image.height:=round(image.height/scaleY);
  image.scaleX:=scaleX;
  image.scaleY:=scaleY;
  image.stepU:=image.stepU*scaleX;
  image.stepV:=image.stepV*scaleY;
  image.caps:=image.caps or tfScaled;
 end;}

 function ShrinkImage(image:TTexture;x1,x2,x3,x4,y1,y2,y3,y4:integer;overlap:integer):TTexture;
  var
   w,h,imgW,imgH:integer;
  begin
   w:=image.width-(x2-x1)-(x4-x3);
   h:=image.height-(y2-y1)-(y4-y3);
   result:=AllocImage(w,h,image.PixelFormat,0,image.name+'_shr') as TTexture;
   imgW:=image.width;
   imgH:=image.height;
   image.Lock(0,lmReadOnly);
   result.Lock;
   try
    // Top band
    CopyRect(image.data,image.pitch,result.data,result.pitch, 0,0, x1,     y1,   0,  0);
    CopyRect(image.data,image.pitch,result.data,result.pitch,x2,0, x3-x2,  y1,   x1, 0);
    CopyRect(image.data,image.pitch,result.data,result.pitch,x4,0, imgW-x4,y1,   x1+(x3-x2),0);
    // Middle band
    CopyRect(image.data,image.pitch,result.data,result.pitch, 0,y2, x1,     y3-y2,  0, y1);
    CopyRect(image.data,image.pitch,result.data,result.pitch,x2,y2, x3-x2,  y3-y2,  x1,y1);
    CopyRect(image.data,image.pitch,result.data,result.pitch,x4,y2, imgW-x4,y3-y2,  x1+(x3-x2),y1);
    // Bottom band
    CopyRect(image.data,image.pitch,result.data,result.pitch, 0,y4, x1,     imgH-y4,  0, y1+(y3-y2));
    CopyRect(image.data,image.pitch,result.data,result.pitch,x2,y4, x3-x2,  imgH-y4,  x1,y1+(y3-y2));
    CopyRect(image.data,image.pitch,result.data,result.pitch,x4,y4, imgW-x4,imgH-y4,  x1+(x3-x2),y1+(y3-y2));
   finally
    image.unlock;
    result.unlock;
   end;
  end;

 function ExpandImage(image:TTexture;x1,x2,y1,y2:integer;overlap:integer):TTexture;
  var
   w,h,dw,dh,i,j,sx,sy,dx,dy,bw,bh:integer;
  begin
   dw:=x2-x1;
   dh:=y2-y1;
   w:=image.width+dw;
   h:=image.height+dh;
   result:=AllocImage(w,h,image.PixelFormat,0,image.name+'_expd') as TTexture;
   image.Lock(0,lmReadOnly);
   result.Lock;
   try
    for i:=0 to 3 do
     for j:=0 to 3 do begin
      case j of
       0:begin sx:=0; dx:=0; bw:=x1+1; end;
       1,2:begin sx:=x1+1; dx:=sx+(j-1)*dw; bw:=dw; end;
       3:begin sx:=x2+1; dx:=sx+dw; bw:=image.width-x2; end;
      end;
      case i of
       0:begin sy:=0; dy:=0; bh:=y1+1; end;
       1,2:begin sy:=y1+1; dy:=sy+(i-1)*dh; bh:=dh; end;
       3:begin sy:=y2+1; dy:=sy+dh; bh:=image.height-y2; end;
      end;
      if (bw>0) and (bh>0) then
        CopyRect(image.data,image.pitch,result.data,result.pitch,
          sx,sy,bw,bh,dx,dy);
     end;
   finally
    image.unlock;
    result.unlock;
   end;
  end;

 function ResampleImage(image:TTexture;newWidth,newHeight:integer;sysMem:boolean=false):TTexture;
  var
   tmp:array of cardinal;
   w,h:integer;
   flipX,flipY:boolean;
   u1,v1,u2,v2:single;
  begin
   ASSERT(image.PixelFormat in [ipfARGB,ipfxRGB]);
   ASSERT((newWidth<>0) and (newHeight<>0));
   if (newWidth=image.width) and (newHeight=image.height) then begin
    result:=CreateImageCopy(image); exit;
   end;
   if newWidth<0 then begin
    flipX:=true; newWidth:=-newWidth;
   end else
    flipX:=false;
   if newHeight<0 then begin
    flipY:=true; newHeight:=-newHeight;
   end else
    flipY:=false;

   result:=AllocImage(newWidth,newHeight,ipfARGB,
       aiSysMem*byte(sysMem),'_'+image.name) as TTexture;
   result.Lock;
   if (newWidth>image.width) or (newHeight>image.height) then begin
    // When stretching images, artifacts are likely on the top and bottom lines,
    // so create a temporary image by extending the source with a 1px border
    w:=image.width+2; h:=image.height+2;
    SetLength(tmp,w*h);
//   Mem.Fill(tmp[0],w*h*4,0);
    image.Lock(0,lmReadOnly);
    CopyRect(image.data,image.pitch,@tmp[0],w*4,0,0,w-2,h-2,1,1); // main part
    image.Unlock;
    CopyRect(@tmp[0],w*4,@tmp[0],w*4, 1,1,   w-2,1,  1,0); // top line
    CopyRect(@tmp[0],w*4,@tmp[0],w*4, 1,h-2, w-2,1,  1,h-1); // bottom line
    CopyRect(@tmp[0],w*4,@tmp[0],w*4, 1,0,   1,h,    0,0); // left line
    CopyRect(@tmp[0],w*4,@tmp[0],w*4, w-2,0, 1,h,    w-1,0); // right line

    FillRect(result.data,result.pitch,0,0,newWidth-1,newHeight-1,$0);
    StretchDraw(@tmp[w+1],w*4,result.data,result.pitch,
      0,0,newWidth-1,newHeight-1,
      0,0,w-2,h-2,blCopy);
   end else begin
    // Downscaling is much simpler
    image.Lock(0,lmReadOnly);
    u1:=0; u2:=image.width;
    v1:=0; v2:=image.height;
    if flipX then Swap(u1,u2);
    if flipY then Swap(v1,v2);
    StretchDraw(image.data,image.pitch,result.data,result.pitch,
      0,0,newWidth-1,newHeight-1,
      u1,v1,u2,v2,blCopy);
    image.Unlock;
   end;
   result.Unlock;
  end;

 procedure SharpenImage(image:TTexture;strength:integer);
  begin
   ASSERT(image.PixelFormat in [ipfARGB,ipfxRGB]);
   image.lock;
   try
    Sharpen(image.data,image.pitch,image.width,image.height,strength);
   finally
    image.unlock;
   end;
  end;

 procedure AdjustImage(image:TTexture;brightness,contrast,saturation:single);
  var
   mat:TMat34;
  begin
   ASSERT(image.PixelFormat in [ipfARGB,ipfxRGB]);
   image.lock;
   try
    mat:=Apus.GfxFilters.Saturation(saturation) * BrightnessContrast(brightness,contrast);
    //MultMat(,mat);
    MixRGB(image.data,image.pitch,image.width,image.height,mat);
   finally
    image.unlock;
   end;
  end;

 procedure ImageHueSaturation(image:TTexture;hue,saturation:single);
  var
   mat:TMat34;
  begin
   ASSERT(image.PixelFormat in [ipfARGB,ipfxRGB]);
   image.lock;
   try
    mat:=Apus.GfxFilters.Saturation(saturation) * Apus.GfxFilters.Hue(hue);
    //MultMat(Apus.GfxFilters.Saturation(saturation),Apus.GfxFilters.Hue(hue),mat);
    MixRGB(image.data,image.pitch,image.width,image.height,mat);
   finally
    image.unlock;
   end;
  end;


initialization
 jpegImageHash.Init(false);
end.
