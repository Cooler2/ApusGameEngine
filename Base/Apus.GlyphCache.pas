// Copyright (C) Apus Software, 2012-2014. Ivan Polyacov (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
// -----------------------------------------
// 2D-cache methods for font glyph caching
// (realtime 2D-rect packing algorithms)

{$WRITEABLECONST ON}
unit Apus.GlyphCache;
interface
 uses types,Apus.HashMaps,Apus.Conv,Apus.Log;

const
 // Free rows reserved by explicit Keep calls (if the atlas allows): room for a band of the largest
 // expected glyph - its top up to 127 px above the cursor point, plus the
 // descent and padding. Fonts are expected to be limited accordingly (see TextDraw.GetFont).
 GLYPH_KEEP_MIN_ROWS = 168;
 // Widest item (glyph cell incl. padding) Alloc accepts: users unpack a cell row into a buffer of this size
 GLYPH_MAX_CELL_WIDTH = 127;

type
 TGlyphInfoRec=record
  x,y:integer;  // glyph position
  width,height:integer; // glyph dimension
  dx,dy:integer; // glyph position relative to output (cursor) point
 end;

 // Compact (8-byte) cache record: one entry per glyph in the index
 TGlyphRec=record
  x,y:smallint;   // position in the atlas (local, relX/relY added on Find)
  w,h:byte;       // glyph size (Alloc permits width up to GLYPH_MAX_CELL_WIDTH, height up to 255)
  dx,dy:shortint; // offset relative to the cursor point (-128..127)
 end;

 // Abstract interface for caching glyphs or other small images inside one large texture
 TGlyphCache=class
  lastTimeStamp:cardinal;
  relX,relY:integer; // origin the returned positions are relative to
  // returns the texture position for the given char, or -1,-1 if absent
  function Find(chardata:cardinal):TGlyphInfoRec; virtual; abstract;
  // allocates a block of the given size for the char and returns its position
  function Alloc(width,height,dx,dy:integer;chardata:cardinal):TPoint; virtual; abstract;
  // Keep all blocks found from this moment from deletion
  procedure Keep; virtual; abstract;
  // Allow further deletion of any blocks
  procedure Release; virtual; abstract;
 end;

 TBandData=record
  y,height:integer; // band position (height=0 - free)
  next:integer; // index of the next band
  freeSpace:integer; // remaining free space
  keys:array of cardinal; // chardata of glyphs placed in this band (for eviction)
  keyCount:integer;
 end;

 // HOW IT WORKS: the whole space (512x512 to 2048x2048) is a cache of caches, i.e. a set of bands, where each band
 // works as a separate cache. Key property: items are only appended to the end of a band; if there is not enough room
 // a new band is allocated, and deletion happens only by whole bands.
 // TryAlloc never evicts. The renderer submits outstanding draws before calling MakeRoom,
 // so glyphs referenced by queued vertices stay valid across strings and within a line.
 TDynamicGlyphCache=class(TGlyphCache)
  constructor Create(width,height:integer);
  destructor Destroy; override;
  // returns the texture position for the given char, or -1,-1 if absent
  function Find(chardata:cardinal):TGlyphInfoRec; override;
  // allocates a block of the given size for the char and returns its position
  function Alloc(width,height,dx,dy:integer;chardata:cardinal):TPoint; override;
  // False only for lack of space. Invalid cells still raise an exception.
  function TryAlloc(width,height,dx,dy:integer;chardata:cardinal;out pos:TPoint):boolean;
  // Evicts whole bands until a contiguous band of the given height fits.
  procedure MakeRoom(height:integer);
  // Keep all blocks found from this moment from deletion
  procedure Keep; override;
  // Allow further deletion of any blocks
  procedure Release; override;
  // How efficient space is used (0..1)
  function Usage:single;
 private
  aWidth,aHeight:integer; // total cache space size
  freeMin,freeMax:integer; // free interval [freeMin,freeMax), possibly wrapping around aHeight
  // Bands (list)
  bands:array[0..99] of TBandData;
  bCount,activeBands:integer;
  evictedBands:int64;
  firstBand,lastBand:integer;
  // Glyph index: chardata -> compact record
  index:THashMapNum<TGlyphRec>;
  function CanCreateBand(height:integer):boolean;
  function KeepRows:integer;
  function CreateNewBand(height:integer):integer;
  procedure FreeOldBand;
  function GetState:string;
 public
  property BandCount:integer read activeBands;
 end;

implementation
 uses SysUtils, Apus.Core;

{ TDynamicGlyphCache }

function TDynamicGlyphCache.Alloc(width, height,dx,dy: integer;
  chardata: cardinal): TPoint;
begin
 if not TryAlloc(width,height,dx,dy,chardata,result) then
  raise EWarning.CreateFmt('GlyphCache atlas exhausted: cannot place %dx%d in %dx%d. State: %s',
    [width,height,aWidth,aHeight,GetState]);
end;

function TDynamicGlyphCache.TryAlloc(width,height,dx,dy:integer;chardata:cardinal;out pos:TPoint):boolean;
var
 i,best,bandHeight,spareHeight:integer;
 rec:TGlyphRec;
begin
 try
 if (width<0) or (width>GLYPH_MAX_CELL_WIDTH) then
   raise EWarning.Create('GlyphCache item width %d exceeds the limit %d',[width,GLYPH_MAX_CELL_WIDTH]);
 if (height<0) or (height>255) then
   raise EWarning.Create('GlyphCache metadata overflow: %dx%d is out of packed range',[width,height]);
  if (width>aWidth) or (height>aHeight) then
   raise EWarning.Create('GlyphCache item %dx%d does not fit the %dx%d atlas region',
     [width,height,aWidth,aHeight]);
 if (dx<-128) or (dx>127) or (dy<-128) or (dy>127) then
  raise EWarning.Create('GlyphCache offset overflow: dx=%d dy=%d is out of packed range',[dx,dy]);
 // 1. Find the most suitable band
 i:=firstBand; best:=-1; spareHeight:=100000; bandHeight:=0;
 while i>=0 do begin
  // Look for a band with minimal spare height
  if (bands[i].height>=height) and
     (bands[i].freeSpace>=width) and
     (bands[i].height-height<spareHeight) then begin
   best:=i; spareHeight:=bands[i].height-height;
  end;
  // Get max height of smaller but usable bands
  if (bands[i].freeSpace>32+width*2) and
     (bands[i].height<height) and
     (bands[i].height>bandHeight) then bandHeight:=bands[i].height;
  i:=bands[i].next;
 end;
 // Prefer a tighter band only when there is plenty of space for one.
 if (best>=0) and (activeBands<length(bands)) and
    (spareHeight>1+(bands[best].height shr 2)) and CanCreateBand(height*3) then
  best:=-1;
 if best<0 then begin
  if (activeBands=length(bands)) or not CanCreateBand(height) then exit(false);
  // Extra height reduces fragmentation, but must never reject a cell that fits.
  bandHeight:=Max(height,Min(bandHeight+1+bandHeight div 4,KeepRows));
  if not CanCreateBand(bandHeight) then bandHeight:=height;
  best:=CreateNewBand(bandHeight);
 end;
 // Add item
 pos.y:=bands[best].y;
 pos.x:=aWidth-bands[best].freeSpace;
 dec(bands[best].freeSpace,width);
 rec.x:=pos.x; rec.y:=pos.y;
 rec.w:=width; rec.h:=height;
 rec.dx:=dx; rec.dy:=dy;
 index.Put(chardata,rec);
 // remember the key so the whole band can be evicted at once
 if bands[best].keyCount>=length(bands[best].keys) then
  SetLength(bands[best].keys,Max(16,length(bands[best].keys)*2));
 bands[best].keys[bands[best].keyCount]:=chardata;
 inc(bands[best].keyCount);
 inc(pos.x,relX);
 inc(pos.y,relY);
 result:=true;
 except
   on e:Exception do
    raise EWarning.Create('GlyphCache.Alloc(%d,%d) failed: %s',
      [width,height,ExceptionMsg(e)]);
 end;
end;

constructor TDynamicGlyphCache.Create(width, height: integer);
begin
 aWidth:=width;
 aHeight:=height;
 freeMin:=0;
 freeMax:=height;
 index.Init(512); // seed only; the map auto-resizes as more glyphs are cached
 bCount:=0;
 firstBand:=-1; lastBand:=-1;
 relX:=0; relY:=0;
 Log.Msg('GlyphCache created %d,%d',[width,height]);
end;

destructor TDynamicGlyphCache.Destroy;
begin
 if evictedBands>0 then
  Log.Msg('GlyphCache %dx%d: %d bands evicted',[aWidth,aHeight,evictedBands]);
 inherited;
end;

function TDynamicGlyphCache.Find(chardata: cardinal): TGlyphInfoRec;
var
 rec:TGlyphRec;
begin
 if index.Get(charData,rec) then begin
  result.width:=rec.w;
  result.height:=rec.h;
  result.dx:=rec.dx;
  result.dy:=rec.dy;
  result.x:=relX+rec.x;
  result.y:=relY+rec.y;
 end else begin
  result.x:=-1;
  result.y:=-1;
 end;
end;

// Free rows guaranteed after Keep: 25% of the atlas, but enough for the largest glyph band
// (and never more than 75%). New bands do not grow past it, so such a glyph always fits.
function TDynamicGlyphCache.KeepRows:integer;
begin
 result:=Min(aHeight*3 div 4,Max(aHeight div 4,GLYPH_KEEP_MIN_ROWS));
end;

procedure TDynamicGlyphCache.Keep;
begin
 MakeRoom(KeepRows);
end;

procedure TDynamicGlyphCache.MakeRoom(height:integer);
begin
 if (height<=0) or (height>aHeight) then raise EWarning.Create('Invalid glyph band height');
 while (activeBands=length(bands)) or not CanCreateBand(height) do FreeOldBand;
end;

procedure TDynamicGlyphCache.Release;
begin
 // Do nothing
end;

procedure TDynamicGlyphCache.FreeOldBand;
var
 i:integer;
begin
 ASSERT(firstBand>=0);
 dec(activeBands);
 inc(evictedBands);
 // Remove all glyphs that belong to this band
 for i:=0 to bands[firstBand].keyCount-1 do
  index.Remove(bands[firstBand].keys[i]);
 bands[firstBand].keyCount:=0;
 // Delete band
 bands[firstBand].height:=0;
 firstBand:=bands[firstBand].next;
 // Update free space range
 if firstBand=-1 then begin
  // everything is deleted
  lastBand:=-1; // otherwise the next band would be linked after the deleted one
  freeMin:=0; freeMax:=aHeight;
 end else begin
  freeMax:=bands[firstband].y;
  if freeMax<freeMin then inc(freeMax,aHeight);
 end;
end;

function TDynamicGlyphCache.GetState: string;
var
 i:integer;
begin
 result:=Format('[%d] %d-%d;',[index.count,freeMin,freeMax]);
 for i:=0 to bCount-1 do
  result:=result+Format('%d_%d %d;',[bands[i].y,bands[i].height,bands[i].freeSpace]);
end;

function TDynamicGlyphCache.CreateNewBand(height:integer):integer;
var
 i,y,b:integer;
begin
 ASSERT(CanCreateBand(height));
 y:=freeMin;
 if y+height>aHeight then y:=aHeight;
 // Find free band record
 b:=-1;
 for i:=0 to bCount-1 do
  if bands[i].height=0 then begin
   b:=i; break;
  end;
 // Add band record if needed
 if b=-1 then begin
  if bCount>=length(bands) then
   raise EWarning.CreateFmt(
     'GlyphCache band table exhausted (%d descriptors). State: %s',
     [length(bands),GetState]);
  b:=bCount;
  inc(bCount);
 end;
 inc(activeBands);
 result:=b;
 // Adjust free space range
 freeMin:=y+height;
 if freeMin>=aHeight then begin
  dec(freeMin,aHeight);
  dec(freeMax,aHeight);
  if y>=aHeight then dec(y,aHeight);
 end;
 // Fill band data
 bands[b].y:=y;
 bands[b].height:=height;
 bands[b].next:=-1;
 bands[b].freeSpace:=aWidth;
 bands[b].keyCount:=0; // band record may be reused after eviction
 // Links
 if lastBand=-1 then begin
  firstBand:=b; lastBand:=b;
 end else begin
  bands[lastBand].next:=b;
  lastBand:=b;
 end;
end;

function TDynamicGlyphCache.CanCreateBand(height:integer):boolean;
begin
 result:=(freeMin+height<=Min(freeMax,aHeight)) or (aHeight+height<=freeMax);
end;

function TDynamicGlyphCache.Usage:single;
var
 b,s,h:integer;
begin
{ b:=0;
 for s:=0 to hash.count-1 do
  if hash.keys[s]<>-1 then inc(b);
 result:=round(b);
 exit;}
 b:=firstBand; s:=0; h:=0;
 while b<>-1 do begin
  inc(s,bands[b].height*(aWidth-bands[b].freeSpace));
  inc(h,bands[b].height);
  b:=bands[b].next;
 end;
 if h>0 then result:=s/(h*aWidth)
  else result:=1;
end;

end.
