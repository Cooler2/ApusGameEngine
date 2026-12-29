// Class hierarchy for image objects
//
// Copyright (C) 2003 Apus Software
// Author: Ivan Polyacov (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)

{$I defines.inc}
unit Apus.Images;

interface
 uses Apus.FastGFX;

type
 // Image representation formats
 TImagePixelFormat=(ipfNone,    // Default format or no image data
                   ipf1Bit,     // 1bpp (2 colors) - monochrome
                   ipf4Bit,     // 4bpp (16 colors, indexed)
                   ipf8Bit,     // 8bpp (256 colors, indexed)
                   ipf555,      // 16bpp (5-5-5 format)
                   ipf1555,     // 16bpp (5-5-5 format with 1-bit alpha)
                   ipf565,      // 16bpp (5-6-5 format)
                   ipf4444,     // 16bpp (4-4-4 format with 4-bit alpha)
                   ipfRGB,      // 24bpp
                   ipfBGR,      // 24bpp
                   ipfXRGB,     // 32bpp (last byte is not used)
                   ipfARGB,     // 32bpp (last byte is alpha channel)
                   ipfDXT1,     // DXT1
                   ipfDXT2,     // DXT2 (premultiplied colors, explicit alpha)
                   ipfDXT3,     // DXT3 (explicit alpha)
                   ipfDXT5,     // DXT5 (interpolated alpha)
                   ipfPVRTC,    // PVR TC (compressed 4bpp texture)
                   ipfA4,       // 4bpp (alpha)
                   ipfA8,       // 8bpp (alpha channel)
                   ipfL4A4,     // 8bpp (luminance+alpha)
                   ipf4444r,    // 16bpp 4-4-4-4 format with $BGRA structure
                   ipfABGR,     // 32bpp
                   ipfXBGR,     // 32bpp
                   ipfMono8,    // 1-channel 8 bit image (grayscale or red) - unsigned normalized
                   ipfMono8u,   // 1-channel 8 bit image - unsigned non-normalized integer
                   ipfDuo8,     // 2-channels 8 bit image (for example, red-green)
                   ipfMono16,   // 1-channel 16 bit image (grayscale or red) - unsigned normalized
                   ipfMono16s,  // 1-channel 16 bit image (grayscale or red) - signed normalized
                   ipfMono16i,  // 1-channel 16 bit image (grayscale or red) - signed non-normalized integer
                   ipfMono32f,  // 1-channel 32 bit floating point image
                   ipfDuo32f,   // 2-channel 32 bit floating point image
                   ipfQuad32f,  // 4-channel 32 bit floating point vectors
                   ipfDepth32f, // 32bit float depth
                   ipf32bpp,    // generic 32bpp: XRGB or ARGB
                   ipfQuad16f); // RGBA, four native-endian IEEE binary16 words

 // Palette representation formats
 ImagePaletteFormat=(palNone,   // no palette
                     palRGB,    // palette of triads
                     palXRGB,   // palette with 4-byte entries, the last byte is unused
                     palARGB);  // palette with 4-byte entries, the 4th byte contains alpha

type
 TPaletteEntry=record
 case boolean of
  true:(color:cardinal);
  false:(b,g,r,a:byte);
 end;
 TPalette=array[0..255] of TPaletteEntry;

 TRawImage=class; // forward declaration


 // Base class for describing images of different types
 // Images can have different representations, be packed and
 // so on
 // Common properties of all images: size and default drawing method
 TBaseImage=class
  width,height:integer;
  tag:UIntPtr;
 end;

 // Abstract class that defines an animated image
 // The main methods are NextFrame/ChangePos and Draw; specific
 // formats may have their own, more optimal ways of drawing
 TAnimatedImage=class(TBaseImage)
  // true if the format supports random access to frames
  class function RandomAccess:boolean; virtual; abstract;
  // true if frames can be navigated both forward and backward
  class function RevDirection:boolean; virtual; abstract;

  // Go to the given position relative to the start of the animation
  procedure SetPos(time:single); virtual; abstract;
  // Move the position relative to the current moment
  procedure ChangePos(delta:single); virtual; abstract;
  // Go to the next/previous frame
  procedure NextFrame; virtual; abstract;
  procedure PrevFrame; virtual; abstract;

  // Nonlinear animation control (depends on the format):
  // --------------------------------
  // set the state of the given branch point: a branch point is a trigger on a frame
  // that points to the next frame
  // There are two default branch points:
  // 0 - on the 1st frame (points to the 2nd frame by default)
  // 1 - on the last one (points to the 1st frame by default)
  // Branch point values are not frame numbers but numbers of possible variants:
  // 0 - stay in place, -1 - move backward, 1..n - branches
  procedure SetFork(fork,value:byte); virtual; abstract;
 end;

 // RawImage is a static image with a linear unpacked structure
 // The main feature of such images is that they can be drawn on (including via
 // direct memory access and the pixel format)
 // This class does not define a specific way to create or resize storage;
 // owning descendants implement resizing
 // This object doesn't own data
 TRawImage=class(TBaseImage)
  pixelFormat:TImagePixelFormat;
  paletteFormat:ImagePaletteFormat;

  // The following data is not necessarily always available, it depends on the image type
  data:pointer;  // pointer to the data (pixel 0,0)
  pitch:integer; // offset to the next row
  dataSize:integer; // size of data (in bytes)
  palette:pointer; // pointer to the palette, nil if there is none
  palSize:integer; // palette size (number of entries)

  constructor Copy(src:TRawImage);
  class function NeedLock:boolean; virtual;  // true if locking is required to access the data
  procedure Lock; virtual;  // fills the fields with actual values
  procedure Unlock; virtual;
  // Clear, GetPixel and SetPixel use raw values for byte-aligned pixels up to 32 bits.
  // For wider pixels use GetPixelAddress. Block compression needs a format-specific decoder.
  procedure Clear(color:cardinal); virtual;
  procedure Expand(paddingLeft,paddingTop,paddingRight,paddingBottom:integer;color:cardinal=0); virtual;
  function GetPixel(x,y:integer):cardinal; virtual; // get raw value of pixel
  function GetPixelARGB(x,y:integer):cardinal; virtual; // get ARGB value of pixel
  procedure SetPixel(x,y:integer;value:cardinal); virtual;
  function GetPixelAddress(x,y:integer):pointer;
  function ScanLine(y:integer):pointer;
  procedure FlipVertical; // flip by adjusting data pointer and negating pitch
  procedure CopyPixelDataFrom(src:TRawImage); // copy from another image with pixel format conversion (if needed)
  procedure SetAsRenderTarget;
 end;

 // TBitmapImage - bitmap image stored in memory (owns data)
 // TODO: image "views" (flipped, cropped windows into another image's data) need proper
 // ownership tracking — either refcounted data blocks or an interface-based approach,
 // so the owner stays alive while views exist. Currently dataOrigin is a minimal workaround.
 TBitmapImage=class(TRawImage)
  dataOrigin:pointer; // original allocation pointer (data may be shifted by FlipVertical etc.)

  constructor Create(w,h:integer;pf:TImagePixelFormat=ipfARGB;
                     pal:ImagePaletteFormat=palNone;pSize:integer=256);
  constructor Assign(w,h:integer;_data:pointer;_pitch:integer;_pf:TImagePixelFormat);
  destructor Destroy; override;

  class function NeedLock:boolean; override; // true if locking is required to access the data
  procedure Expand(paddingLeft,paddingTop,paddingRight,paddingBottom:integer;color:cardinal); override;
 end;

 var
  // Convert a color from RGBA to the given format
  colorTo:array[TImagePixelFormat] of TColorConv;
  colorFrom:array[TImagePixelFormat] of TColorConv;

 const
  // Pixel size in bits
  pixelSize:array[TImagePixelFormat] of byte=(0,1,4,8,16,16,16,16,24,24,32,32,64,128,128,128,4,4,8,8,16,32,32,8,8,16,16,16,16,32,64,128,32,32,64);
  palEntrySize:array[ImagePaletteFormat] of byte=(0,24,32,32);

 procedure ConvertLine(var sour,dest;sourformat,destformat:TImagePixelFormat;count:integer;
                 palette:pointer=nil;palformat:ImagePaletteFormat=palNone);

 // Swap red<->blue channels for xRGB<->xBGR conversion
 procedure SwapRB(var data;count:integer);

 // Round to nearest, ties to even. Finite overflow saturates at +/-65504.
 function FloatToHalf(value:single):word;
 function PixFmt2Str(ipf:TImagePixelFormat):string;

implementation
uses SysUtils, Apus.Core, Apus.Conv, Apus.Colors;

function FloatToHalf(value:single):word;
 var
  bits,mantissa,rounded,shift:cardinal;
  exponent:integer;
 begin
  Move(value,bits,4);
  result:=(bits shr 16) and $8000;
  exponent:=integer((bits shr 23) and $FF)-127;
  mantissa:=bits and $7FFFFF;
  if exponent=128 then begin
   result:=result or $7C00;
   if mantissa<>0 then result:=result or $0200; // quiet NaN
   exit;
  end;
  if exponent>15 then exit(result or $7BFF);
  if exponent< -25 then exit;
  if exponent< -14 then begin
   // Subnormal: include the implicit leading bit before shifting.
   mantissa:=mantissa or $800000;
   shift:=-1-exponent;
  end else begin
   mantissa:=mantissa or (cardinal(exponent+15) shl 23);
   shift:=13;
  end;
  rounded:=(mantissa+(cardinal(1) shl (shift-1))-1+((mantissa shr shift) and 1)) shr shift;
  if rounded>$7BFF then rounded:=$7BFF;
  result:=result or word(rounded);
 end;

function PixFmt2Str(ipf:TImagePixelFormat):string;
begin
  result:='unknown';
  case ipf of
   ipfARGB:result:='ARGB';
   ipfXRGB:result:='XRGB';
   ipfRGB:result:='RGB';
   ipf1555:result:='1555';
   ipf4444:result:='4444';
   ipf565:result:='565';
   ipf555:result:='555';
   ipf1bit:result:='1bit';
   ipf4bit:result:='4bit';
   ipf8bit:result:='8bit';
   ipfBGR:result:='BGR';
   ipfDXT1:result:='DXT1';
   ipfDXT2:result:='DXT2';
   ipfDXT3:result:='DXT3';
   ipfDXT5:result:='DXT5';
   ipfPVRTC:result:='PVRTC';
   ipfABGR:result:='ABGR';
   ipfXBGR:result:='xBGR';
   ipf4444r:result:='4444r';
   ipf32bpp:result:='32bpp';
   ipfA4:result:='A4';
   ipfA8:result:='A8';
   ipfMono8:result:='Mono8';
   ipfMono8u:result:='Mono8u';
   ipfMono16:result:='Mono16';
   ipfMono16i:result:='Mono16i';
   ipfMono16s:result:='Mono16s';
   ipfMono32f:result:='Mono32f';
   ipfDuo8:result:='Duo8';
   ipfDuo32f:result:='Duo32f';
   ipfQuad16f:result:='Quad16f';
   ipfQuad32f:result:='Quad32f';
   ipfDepth32f:result:='Depth32f';
   ipfL4A4:result:='L4A4';
  else
   result:='other('+Conv.ToStr(ord(ipf))+')';
end;
 end;

procedure SwapRB(var data;count:integer);
 var
  pc:PCardinal;
begin
  pc:=@data;
  while count>0 do begin
   pc^:=Color.Swap(pc^);
   inc(pc);
   dec(count);
end;
 end;

// Only the two-step conversion uses this scratch space. The pixel
// converters are synchronous and never call back into ConvertLine.
threadvar
  conversionPixels:array[0..2047] of cardinal;

procedure ConvertLine(var sour,dest;sourformat,destformat:TImagePixelFormat;count:integer;
                palette:pointer=nil;palformat:ImagePaletteFormat=palNone);
 var
  sp,dp:PByte;
  n:integer;
begin
  if (sourformat=ipfQuad32f) and (destformat=ipfQuad16f) then begin
   sp:=@sour;
   dp:=@dest;
   for n:=1 to count*4 do begin
    PWord(dp)^:=FloatToHalf(PSingle(sp)^);
    inc(sp,4);
    inc(dp,2);
   end;
   exit;
  end;
  // Is conversion needed at all?
  if (sourformat=destformat) or
     (pixelSize[sourFormat]=32) and (pixelSize[destFormat]=32) then begin
   move(sour,dest,count*PixelSize[sourformat] div 8);

   if sourFormat<>destFormat then begin
    // Add constant alpha?
    if (destFormat in [ipfARGB,ipfABGR]) and (sourformat in [ipfXRGB,ipfXBGR]) then begin
     dp:=@dest;
     for n:=0 to count-1 do begin
      PCardinal(dp)^:=PCardinal(dp)^ or $FF000000;
      inc(dp,4);
end;
    end;
    // RGB<->BGR?
    if (sourFormat in [ipfARGB,ipfXRGB]) and (destFormat in [ipfABGR,ipfXBGR]) or
       (destFormat in [ipfARGB,ipfXRGB]) and (sourFormat in [ipfABGR,ipfXBGR]) then
      SwapRB(dest,count);
   end;
   exit;
  end;

  // Use optimized blitting routines whenever possible
  if sourformat in [ipfARGB,ipfXRGB] then begin
   if destFormat=ipfRGB then begin
    PixelsTo24(sour,dest,count); exit;
   end;
   if destformat=ipf565 then begin
    PixelsTo16(sour,dest,count); exit;
   end;
   if destformat=ipf555 then begin
    PixelsTo15(sour,dest,count); exit;
   end;
  end;
  // If nothing fits, convert via an intermediate 32-bit format
  sp:=@sour; dp:=@dest;
  while count>0 do begin
   n:=count;
   if n>2048 then n:=2048;
   if destformat in [ipfARGB,ipfXRGB,ipfABGR,ipfXBGR] then begin
    // Can convert directly into the destination
    case sourformat of
     ipf555:PixelsFrom15(sp^,dp^,n);
     ipf1555:PixelsFrom15A(sp^,dp^,n);
     ipf565:PixelsFrom16(sp^,dp^,n);
     ipf4444:PixelsFrom12(sp^,dp^,n);
     ipfRGB:PixelsFrom24(sp^,dp^,n);
     ipfBGR:PixelsFrom24R(sp^,dp^,n);
     ipf8Bit:if PalFormat=palRGB then
       PixelsFrom8P24(sp^,dp^,palette^,n) else
       PixelsFrom8P(sp^,dp^,palette^,n);
    end;
    if destFormat in [ipfABGR,ipfXBGR] then SwapRB(dp^,n);
   end else
   if sourformat in [ipfARGB,ipfXRGB] then begin
    // Can convert directly from the source
    case destformat of
     ipf555:PixelsTo15(sp^,dp^,n);
     ipf1555:PixelsTo15A(sp^,dp^,n);
     ipf565:PixelsTo16(sp^,dp^,n);
     ipf4444:PixelsTo12(sp^,dp^,n);
     ipfRGB:PixelsTo24(sp^,dp^,n);
     ipfBGR:PixelsTo24R(sp^,dp^,n);
    end;
   end else begin
    case sourformat of
     ipf555:PixelsFrom15(sp^,conversionPixels,n);
     ipf1555:PixelsFrom15A(sp^,conversionPixels,n);
     ipf565:PixelsFrom16(sp^,conversionPixels,n);
     ipf4444:PixelsFrom12(sp^,conversionPixels,n);
     ipfRGB:PixelsFrom24(sp^,conversionPixels,n);
     ipf8Bit:if PalFormat=palRGB then
       PixelsFrom8P24(sp^,conversionPixels,palette^,n) else
       PixelsFrom8P(sp^,conversionPixels,palette^,n);
    end;
    case destformat of
     ipf555:PixelsTo15(conversionPixels,dp^,n);
     ipf1555:PixelsTo15A(conversionPixels,dp^,n);
     ipf565:PixelsTo16(conversionPixels,dp^,n);
     ipf4444:PixelsTo12(conversionPixels,dp^,n);
     ipfRGB:PixelsTo24(conversionPixels,dp^,n);
    end;
   end;
   if count<=2048 then exit;
   dec(count,2048);
   inc(sp,2048*PixelSize[sourformat] div 8);
   inc(dp,2048*PixelSize[destformat] div 8);
  end;
 end;

{ TBitmapImage }

constructor TBitmapImage.Assign(w,h:integer;_data:pointer;_pitch:integer;_pf:TImagePixelFormat);
begin
 width:=w; height:=h;
 data:=_data;
 dataOrigin:=_data;
 pitch:=_pitch;
 PixelFormat:=_pf;
end;

constructor TBitmapImage.Create(w,h:integer;pf:TImagePixelFormat;pal:ImagePaletteFormat;pSize:integer);
var
 palElSize:integer;
begin
 if (w<=0) or (h<=0) or (psize<0) then
  raise EError.Create('Images: Invalid parameters in TBMI.Create');
 case pf of
  ipf1bit: pitch:=(1+(w-1) div 32)*4;  // 32-bit alignment
  ipf4bit: pitch:=(1+(w-1) div 8)*4;
  ipf8bit,ipfA8,ipfMono8: pitch:=(1+(w-1) div 8)*8;   // 64-bit alignment
  ipf555,ipf1555,ipf565,ipf4444: pitch:=(1+(w-1) div 4)*8;
  ipfRGB: pitch:=(1+(w-1) div 4)*12;
  ipfXRGB,ipfARGB,ipfXBGR,ipfABGR: pitch:=(1+(w-1) div 2)*8;
  ipfDXT1: pitch:=w*8;
  ipfDXT2,ipfDXT3,ipfDXT5: pitch:=w*16;
  else
   raise EError.Create('TBitmapImage.Create: unsupported pixel format '+PixFmt2Str(pf));
end;
 PixelFormat:=pf;
 PaletteFormat:=pal;
 dataSize:=pitch*h;
 data:=AllocMem(dataSize);
 dataOrigin:=data;

 if pal<>palNone then begin
  case pal of
   palRGB: palElSize:=3;
   palARGB,palxRGB: palElSize:=4;
  end;
  palSize:=psize;
  GetMem(palette,psize*PalElSize);
 end else palette:=nil;

 width:=w;
 height:=h;
end;

destructor TBitmapImage.Destroy;
begin
  FreeMem(dataOrigin);
  if palette<>nil then FreeMem(palette);
  inherited;
end;

// DXT entries in pixelSize describe a block, not one addressable pixel.
function PixelBytes(format:TImagePixelFormat; maxBytes:integer):integer; inline;
begin
 result:=pixelSize[format] shr 3;
 if (result=0) or (result>maxBytes) or (format in [ipfDXT1,ipfDXT2,ipfDXT3,ipfDXT5]) then
  raise EError.Create('Unsupported pixel access for '+PixFmt2Str(format));
end;

procedure TBitmapImage.Expand(paddingLeft,paddingTop,paddingRight,paddingBottom:integer;color:cardinal);
var
 x,y,ps:integer;
 newData:pointer;
 newWidth,newHeight:integer;
 pb:PByte;
 c:cardinal;
begin
 newWidth:=width+paddingLeft+paddingRight;
 newHeight:=height+paddingTop+paddingBottom;
 ps:=PixelBytes(pixelFormat,16);
 GetMem(newData,newWidth*newHeight*ps);
 pb:=newData;
 // Top part
 if ps=4 then
  Mem.FillD(pb^,paddingTop*newWidth,color)
 else
  FillChar(pb^,paddingTop*newWidth*ps,color);
 inc(pb,paddingTop*newWidth*ps);
 // Main part
 for y:=0 to height-1 do begin
  if ps=4 then Mem.FillD(pb^,paddingLeft,color)
   else FillChar(pb^,paddingLeft*ps,color);
  inc(pb,paddingLeft*ps);
  move(ScanLine(y)^,pb^,width*ps);
  inc(pb,width*ps);
  if ps=4 then Mem.FillD(pb^,paddingRight,color)
   else FillChar(pb^,paddingRight*ps,color);
  inc(pb,paddingRight*ps);
end;
 // Bottom part
 if ps=4 then
   Mem.FillD(pb^,paddingBottom*newWidth,color)
 else
   Mem.Fill(pb^,paddingBottom*newWidth*ps,color);

 // Assign new bitmap
 Freemem(dataOrigin);
 data:=newData;
 dataOrigin:=newData;
 width:=newWidth;
 height:=newHeight;
 pitch:=newWidth*ps;

 // Defringe transparent border pixels
 if (pixelFormat=ipfARGB) and (color shr 24=0) then begin
  for x:=0 to width-1 do begin
   if paddingTop>0 then begin
    c:=GetPixel(x,paddingTop);
    SetPixel(x,paddingTop-1,c and $FFFFFF);
   end;
   if paddingBottom>0 then begin
    c:=GetPixel(x,height-paddingBottom-1);
    SetPixel(x,height-paddingBottom,c and $FFFFFF);
   end;
  end;
  for y:=0 to height-1 do begin
   if paddingLeft>0 then begin
    c:=GetPixel(paddingLeft,y);
    SetPixel(paddingLeft-1,y,c and $FFFFFF);
   end;
   if paddingRight>0 then begin
    c:=GetPixel(width-paddingRight-1,y);
    SetPixel(width-paddingRight,y,c and $FFFFFF);
   end;
  end;
  if (paddingLeft>0) and (paddingTop>0) then
   SetPixel(paddingLeft-1,paddingTop-1,GetPixel(paddingLeft,paddingTop) and $FFFFFF);
  if (paddingTop>0) and (paddingRight>0) then
   SetPixel(width-paddingRight,paddingTop-1,GetPixel(width-paddingRight-1,paddingTop) and $FFFFFF);
  if (paddingLeft>0) and (paddingBottom>0) then
   SetPixel(paddingLeft-1,height-paddingBottom,GetPixel(paddingLeft,height-paddingBottom-1) and $FFFFFF);
  if (paddingRight>0) and (paddingBottom>0) then
   SetPixel(width-paddingRight,height-paddingBottom,GetPixel(width-paddingRight-1,height-paddingBottom-1) and $FFFFFF);
 end;
end;

class function TBitmapImage.NeedLock: boolean;
begin
 result:=false;
end;

{ TRawImage }
procedure TRawImage.Clear(color:cardinal);
var
 x,y,bytes:integer;
 row:PByte;
begin
 bytes:=PixelBytes(pixelFormat,sizeof(color));
 for y:=0 to height-1 do begin
  row:=ScanLine(y);
  case bytes of
   1:FillChar(row^,width,byte(color));
   4:Mem.FillD(row^,width,color);
   else
    for x:=0 to width-1 do begin
     Move(color,row^,bytes);
     inc(row,bytes);
    end;
  end;
 end;
end;

constructor TRawImage.Copy(src: TRawImage);
begin
 width:=src.width;
 height:=src.height;
 tag:=src.tag;
 pixelFormat:=src.PixelFormat;
 paletteFormat:=src.paletteFormat;
 data:=src.data;
 pitch:=src.pitch;
 palette:=src.palette;
 palSize:=src.palSize;
end;

procedure TRawImage.CopyPixelDataFrom(src: TRawImage);
var
 sp,dp:PByte;
 i:integer;
begin
 ASSERT((src.width>=width) and (src.height>=height));
 src.Lock;
 Lock;
 try
  sp:=src.data;
  dp:=data;
  for i:=0 to height-1 do begin
   ConvertLine(sp^,dp^,src.PixelFormat,pixelFormat,width,src.palette,src.paletteFormat);
   inc(sp,src.pitch);
   inc(dp,pitch);
end;
 finally
  Unlock;
  src.Unlock;
 end;
end;

procedure TRawImage.Expand(paddingLeft,paddingTop,paddingRight,paddingBottom:integer;color:cardinal);
begin
 NotSupported('Cannot resize a non-owning raw image');
end;

function TRawImage.GetPixel(x,y:integer):cardinal;
var
 pb:PByte;
 size:integer;
begin
 result:=0;
 if (x<0) or (y<0) or (x>=width) or (y>=height) then exit;
 pb:=data;
 size:=PixelBytes(pixelFormat,sizeof(cardinal));
 inc(pb,y*pitch+x*size);
 move(pb^,result,size);
end;

function TRawImage.GetPixelAddress(x,y:integer):pointer;
var
 pb:PByte;
begin
 ASSERT((x>=0) and (y>=0) and (x<width) and (y<height));
 pb:=data;
 inc(pb,y*pitch+x*PixelBytes(pixelFormat,16));
 result:=pb;
end;

function TRawImage.GetPixelARGB(x,y:integer):cardinal;
begin
 if not Assigned(colorFrom[pixelFormat]) then
  raise EError.Create('Unsupported ARGB conversion for '+PixFmt2Str(pixelFormat));
 result:=colorFrom[pixelFormat](GetPixel(x,y));
end;

procedure TRawImage.SetAsRenderTarget;
begin
 SetRenderTarget(data,pitch,width,height);
end;

procedure TRawImage.SetPixel(x,y:integer;value:cardinal);
var
 pb:PByte;
 size:integer;
begin
 if (x<0) or (y<0) or (x>=width) or (y>=height) then exit;
 pb:=data;
 size:=PixelBytes(pixelFormat,sizeof(cardinal));
 inc(pb,y*pitch+x*size);
 move(value,pb^,size);
end;

procedure TRawImage.Lock;
begin
end;

class function TRawImage.NeedLock: boolean;
begin
 result:=false;
end;

function TRawImage.ScanLine(y: integer): pointer;
begin
 result:=pointer(PtrUInt(data)+y*pitch);
end;

procedure TRawImage.FlipVertical;
begin
 data:=ScanLine(height-1);
 pitch:=-pitch;
end;

procedure TRawImage.Unlock;
begin
end;

initialization
 ColorTo[ipfARGB]:=ColorTo32;
 ColorTo[ipfXRGB]:=ColorTo32;
 ColorTo[ipfRGB]:=ColorTo24;
 ColorTo[ipf4444]:=ColorTo12;
 ColorTo[ipf565]:=ColorTo16;
 ColorTo[ipf1555]:=ColorTo15A;
 ColorTo[ipf555]:=ColorTo15;

 colorFrom[ipfARGB]:=ColorFrom32;
 colorFrom[ipfXRGB]:=ColorFrom24;
 colorFrom[ipfRGB]:=ColorFrom24;
end.
