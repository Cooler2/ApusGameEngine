// Region class and it's functionality
//
// Copyright (C) Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)

unit Apus.Regions;
interface
 uses Apus.Images, Types;
type
 // region of arbitrary shape
 TRegion=class
  procedure Invert; virtual; abstract;
  // Normalized coordinates, with the right and bottom edges excluded.
  function TestPoint(x,y:single):boolean; virtual; abstract;
 end;

 // Reserved for rectangle sets. Construction currently raises EError.
 TRectRegion=class(TRegion)
  width,height:integer;
  r1,r2:array of TRect;
  constructor Create(w,h:integer);
  procedure IncludeRect(r:TRect);
  procedure ExcludeRect(r:TRect);
 end;

 { Data format:
   1. array[0..height-1] of records (offset in words,count:word)
   2. actual data (high order bit means opacity)
 }

 TBasicRegion=class(TRegion)
  width,height:integer;
  data:array of word;
  // Create rectangular region
  constructor Create(w,h:integer);
  // Reserved for color masks. Construction currently raises EError.
  constructor CreateFrom(img:TRawImage;trColor,trMask:integer);
  procedure Invert; override;
  function TestPoint(x,y:single):boolean; override;
 end;

 TBitmapRegion=class(TRegion)
  constructor LoadFromBMP(fname:string);
  constructor CreateFromImage(image:TRawImage;downscale:integer=1;threshold:byte=$80);
  function TestPoint(x,y:single):boolean; override;
  procedure Invert; override;
 private
  data:array of byte;
  linesize:integer;
  bmWidth,bmHeight:integer;
  flipY:boolean;
 end;

implementation
 uses Apus.Core, Apus.Conv, Apus.Files;

type
 TBitmapHeader=packed record
  signature:word;
  filesize:cardinal;
  reserved:cardinal;
  dataOffset:cardinal;
  hdrsize:cardinal;
  width,height:integer;
  planes,bpp:word;
  compression:word;
 end;

{ TRegion }

constructor TBasicRegion.Create(w,h:integer);
var
 i:integer;
begin
 // A run has 15 length bits and the last row starts at word 3*h-1.
 if (w<0) or (w>$7FFF) or (h<0) or (h>65536 div 3) then
  raise EError.Create('Invalid basic region dimensions');
 width:=w; height:=h;
 SetLength(data,h*3);
 for i:=0 to h-1 do begin
  data[i*2]:=h*2+i;
  data[i*2+1]:=1;
  data[h*2+i]:=$8000+w;
 end;
end;

constructor TBasicRegion.CreateFrom(img:TRawImage;trColor,trMask:integer);
begin
 NotSupported('TBasicRegion.CreateFrom');
end;

procedure TBasicRegion.Invert;
var
 i:integer;
begin
 for i:=height*2 to length(data)-1 do
  data[i]:=data[i] xor $8000;
end;

function TBasicRegion.TestPoint(x,y:single):boolean;
var
 row,col,first,i:integer;
begin
 result:=false;
 if (width=0) or (height=0) or (x<0) or (x>=1) or (y<0) or (y>=1) then exit;
 row:=2*round(y*(height-1));
 col:=round(x*(width-1));
 first:=data[row];
 for i:=first to first+data[row+1]-1 do begin
  dec(col,data[i] and $7FFF);
  if col<0 then exit((data[i] and $8000)<>0);
 end;
end;

{ TBitmapRegion }

procedure TBitmapRegion.Invert;
var
 i:integer;
begin
 for i:=0 to high(data) do data[i]:=data[i] xor $FF;
end;

constructor TBitmapRegion.LoadFromBMP(fname: string);
var
 bmp:ByteArray;
 hdr:TBitmapHeader;
 size:integer;
begin
 bmp:=Files.LoadAsBytes(Files.FixName(fname));
 if length(bmp)<sizeof(hdr) then raise EError.Create('Bad BMP file: '+fname);
 move(bmp[0],hdr,sizeof(hdr));
 linesize:=4*((hdr.width*hdr.bpp+31) div 32);
 size:=linesize*hdr.height;
 if int64(hdr.dataOffset)+size>length(bmp) then raise EError.Create('Bad BMP file: '+fname);
 setLength(data,size);
 move(bmp[hdr.dataOffset],data[0],size);
 bmWidth:=hdr.width;
 bmHeight:=hdr.height;
 flipY:=true;
end;

constructor TBitmapRegion.CreateFromImage(image:TRawImage;downscale:integer=1;threshold:byte=$80);
var
 x,y:integer;
 pc:PCardinal;
 pb:PByte;
 size:integer;
 value:byte;
begin
 flipY:=false;
 ASSERT(image.pixelFormat in [ipfARGB,ipfABGR]);
 image.Lock;
 try
  bmWidth:=image.width div downscale;
  bmHeight:=image.height div downscale;
  linesize:=4*((bmWidth+31) div 32); // line size in bytes, 32-bit aligned
  size:=lineSize*bmHeight;
  Setlength(data,size);
  for y:=0 to bmHeight-1 do begin
   pb:=@data[y*lineSize];
   pc:=image.data;
   inc(pc,y*downscale*(image.pitch div 4));
   for x:=0 to bmWidth-1 do begin
    value:=pc^ shr 24;
    if value>threshold then pb^:=pb^ or ($80 shr (x and 7));
    inc(pc,downscale);
    if x and 7=7 then inc(pb);
   end;
  end;
 finally
  image.Unlock;
 end;
end;

function TBitmapRegion.TestPoint(x, y: single): boolean;
var
 pos,bit:integer;
 ix,iy:integer;
begin
 result:=false;
 if (x<0) or (y<0) or (x>=1) or (y>=1) then exit;
 if flipY then y:=1-y;
 ix:=round(x*(bmWidth-1));
 iy:=round(y*(bmHeight-1));
 pos:=ix shr 3;
 bit:=ix and 7;
 if data[linesize*iy+pos] and ($80 shr bit)>0 then result:=true;
end;

{ TRectRegion }

constructor TRectRegion.Create(w, h: integer);
begin
 NotSupported('TRectRegion.Create');
end;

procedure TRectRegion.ExcludeRect(r: TRect);
begin
 NotSupported('TRectRegion.ExcludeRect');
end;

procedure TRectRegion.IncludeRect(r: TRect);
begin
 NotSupported('TRectRegion.IncludeRect');
end;

end.

