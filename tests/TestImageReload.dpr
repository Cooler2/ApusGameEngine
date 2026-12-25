// File image reload (ImageTools.ReloadFileImages) checks. Requires a GL window: the
// smoke suites only compile it, run it locally.
{$APPTYPE CONSOLE}
program TestImageReload;
{$I ..\defines.inc}
uses
 {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
 SysUtils,Types,Apus.Core,Apus.Colors,Apus.Types,Apus.Images,Apus.Files,Apus.GfxFormats,Apus.EventMan,
 Apus.Engine.API,Apus.Engine.Types,Apus.Engine.Resources,Apus.Engine.ImageTools,Apus.Engine.GameApp,
 Apus.Engine.Scene,Apus.Engine.ResManGL,Apus.Engine.Graphics,Apus.Engine.ImgLoadQueue;
{$I ..\Base\tests\Test.inc}
type
 TTestApp=class(TGameApplication)
  procedure SetupApplication;override;
  procedure CreateScenes;override;
 end;
 TTestScene=class(TGameScene)
  frame:integer;
  procedure Render;override;
  function GetArea:TRect;override;
 end;
 // A "layered" provider: for the image 'choice' the file named by choiceFile wins,
 // whatever its extension or age; everything else goes to the wrapped provider
 TLayerProvider=class(TInterfacedObject,IFileProvider,IFileSelector)
  next:IFileProvider;
  function SelectFile(const names:array of String8):integer;
  function FileExists(const fname:String8):boolean;
  function GetFileInfo(const fname:String8; out info:TFileInfo):boolean;
  procedure Delete(const fname:String8);
  procedure Rename(const curName,newName:String8);
  function ListFiles(const path:String8; const mask:String8='*'):Strings8;
  function Map(const fname:String8; readOnly:boolean):TBuffer;
  procedure UnMap(fileData:TBuffer);
  function OpenRead(const fname:String8):TFileHandle;
  function Open(const fname:String8):TFileHandle;
  function OpenNew(const fname:String8):TFileHandle;
  procedure Close(f:TFileHandle);
  function Read(f:TFileHandle; buf:pointer; size:integer):integer;
  function Seek(f:TFileHandle; offset:int64; origin:integer):int64;
  function Position(f:TFileHandle):int64;
  function FileSize(f:TFileHandle):int64;
  function Write(f:TFileHandle; buf:pointer; size:integer):integer;
  procedure SetSize(f:TFileHandle; newSize:int64);
 end;

const
 RT_SIZE=16;
var
 rt:TTexture;
 img:TBitmapImage;
 root,shared,privateCopy,fullView,partView,cornerView,badImage,choice,choiceView,other:TTexture;
 dir,choiceFile:String8;

function TLayerProvider.SelectFile(const names:array of String8):integer;
 var i:integer;
 begin
  for i:=0 to high(names) do
   if (choiceFile<>'') and (Files.FixName(names[i])=Files.FixName(choiceFile)) then exit(i);
  result:=Files.SelectFile(names,next);
 end;
function TLayerProvider.FileExists(const fname:String8):boolean;
 begin result:=next.FileExists(fname); end;
function TLayerProvider.GetFileInfo(const fname:String8; out info:TFileInfo):boolean;
 begin result:=next.GetFileInfo(fname,info); end;
procedure TLayerProvider.Delete(const fname:String8);
 begin next.Delete(fname); end;
procedure TLayerProvider.Rename(const curName,newName:String8);
 begin next.Rename(curName,newName); end;
function TLayerProvider.ListFiles(const path:String8; const mask:String8='*'):Strings8;
 begin result:=next.ListFiles(path,mask); end;
function TLayerProvider.Map(const fname:String8; readOnly:boolean):TBuffer;
 begin result:=next.Map(fname,readOnly); end;
procedure TLayerProvider.UnMap(fileData:TBuffer);
 begin next.UnMap(fileData); end;
function TLayerProvider.OpenRead(const fname:String8):TFileHandle;
 begin result:=next.OpenRead(fname); end;
function TLayerProvider.Open(const fname:String8):TFileHandle;
 begin result:=next.Open(fname); end;
function TLayerProvider.OpenNew(const fname:String8):TFileHandle;
 begin result:=next.OpenNew(fname); end;
procedure TLayerProvider.Close(f:TFileHandle);
 begin next.Close(f); end;
function TLayerProvider.Read(f:TFileHandle; buf:pointer; size:integer):integer;
 begin result:=next.Read(f,buf,size); end;
function TLayerProvider.Seek(f:TFileHandle; offset:int64; origin:integer):int64;
 begin result:=next.Seek(f,offset,origin); end;
function TLayerProvider.Position(f:TFileHandle):int64;
 begin result:=next.Position(f); end;
function TLayerProvider.FileSize(f:TFileHandle):int64;
 begin result:=next.FileSize(f); end;
function TLayerProvider.Write(f:TFileHandle; buf:pointer; size:integer):integer;
 begin result:=next.Write(f,buf,size); end;
procedure TLayerProvider.SetSize(f:TFileHandle; newSize:int64);
 begin next.SetSize(f,newSize); end;

procedure WriteImage(const name:String8;w,h:integer;color:cardinal);
var img:TBitmapImage;x,y:integer;bytes:ByteArray;
begin
 img:=TBitmapImage.Create(w,h,ipfARGB);
 try
  for y:=0 to h-1 do for x:=0 to w-1 do PCardinal(UIntPtr(img.ScanLine(y))+UIntPtr(x*4))^:=color;
  bytes:=SavePNG(img);Files.Save(name,bytes);
 finally img.Free;end;
end;
function Pixel(tex:TTexture):cardinal;
begin
 gfx.resman.MakeOnline(tex);tex.Lock(0,lmReadOnly);
 try result:=PCardinal(tex.data)^;finally tex.Unlock;end;
end;
// What the GPU actually samples: the texture stretched over a render target, read back
function Drawn(tex:TTexture):cardinal;
var oldBlend:TBlendingMode;
begin
 gfx.BeginPaint(rt);
 oldBlend:=renderTargetAPI.CurrentBlendMode;
 try
  gfx.target.BlendMode(blMove);
  gfx.target.Clear($FF000000,-1,-1);
  draw.Scaled(0,0,RT_SIZE,RT_SIZE,tex);
  gfx.CopyFromBackbuffer(0,0,img);
  result:=PCardinal(img.ScanLine(RT_SIZE div 2))^;
 finally
  gfx.target.BlendMode(oldBlend);
  gfx.EndPaint;
 end;
end;
function Sample:cardinal;
begin
 gfx.CopyFromBackbuffer(0,0,img);
 result:=PCardinal(img.ScanLine(RT_SIZE div 2))^;
end;
// Draw a view, reload, draw it again in the same paint pass: no shader switch in between,
// so the shaders API still has the view as the cached texture of its unit
function DrawnAcrossReload(view:TTexture;out before:cardinal):cardinal;
begin
 gfx.BeginPaint(rt);
 try
  gfx.target.Clear($FF000000,-1,-1);
  draw.Scaled(0,0,RT_SIZE,RT_SIZE,view);
  before:=Sample;
  ReloadFileImages;
  draw.Scaled(0,0,RT_SIZE,RT_SIZE,view);
  result:=Sample;
 finally
  gfx.EndPaint;
 end;
end;
function ReloadFails(const prefix:String8=''):boolean;
begin
 result:=false;
 try ReloadFileImages(prefix);except on EWarning do result:=true;end;
end;

procedure TestReload;
var original,reloaded:TTexture;count:integer;before,after:cardinal;
begin
 StartTest('Reload keeps shared/private handles, sampler settings and view geometry');
 WriteImage(dir+'main.png',4,4,$FFC81E0A);
 WriteImage(dir+'bad.png',4,4,$FF123456);
 root:=LoadImageFromFile(dir+'main.png');
 shared:=LoadImageFromFile(dir+'main.png');
 privateCopy:=LoadImageFromFile(dir+'main.png',liffAllowChange);
 root.name:='ReloadRoot';root.SetFilter(fltNearest);
 fullView:=root.Clone;partView:=root.ClonePart(Rect(1,1,3,3));
 cornerView:=root.ClonePart(Rect(0,0,4,2)); // full width: still a cropped view
 badImage:=LoadImageFromFile(dir+'bad.png');
 original:=root;
 Check(shared=root,'immutable file is shared');
 WriteImage(dir+'main.png',8,6,$FF0AB432);
 after:=DrawnAcrossReload(partView,before);
 Check(before=$FFC81E0A,'original content drawn');
 Check(after=$FF0AB432,'a view cached by the shaders API draws the new content');
 Check(Drawn(root)=$FF0AB432,'reloaded root draws the new content');
 Check((root=original) and (shared=root) and (TTexture.FindByName('ReloadRoot')=root),'references survive');
 Check(Pixel(root)=$FF0AB432,'shared GPU storage reloaded');
 Check(Pixel(privateCopy)=$FF0AB432,'private GPU storage reloaded');
 Check(root.HasFlag(tfImmutable) and not privateCopy.HasFlag(tfImmutable),'mutability preserved');
 Check(TGLTexture(root).filter=fltNearest,'requested sampler mode retained');
 Check((root.width=8) and (root.height=6) and (fullView.width=8) and (fullView.height=6),'full view follows size');
 Check((partView.width=2) and (abs(partView.u2-0.375)<0.0001),'partial view keeps pixel bounds');
 Check((cornerView.width=4) and (cornerView.height=2),'cropped view at the corner keeps its bounds');
 Check(TTexture.FindByFile(dir+'main.png')=root,'source registry keeps the original owner');
 EndTest;

 StartTest('A layered provider reselects the extension, lookup and view sources follow');
 WriteImage(dir+'choice.png',4,4,$FF112233);
 WriteImage(dir+'choice.jpg',4,4,$FF445566); // the loader detects the actual PNG format from bytes
 choiceFile:=dir+'choice.png';
 choice:=LoadImageFromFile(dir+'choice');choiceView:=choice.Clone;
 Check(Pixel(choice)=$FF112233,'initial layer file');
 choiceFile:=dir+'choice.jpg';ReloadFileImages;
 Check(Pixel(choice)=$FF445566,'new layer/extension is read');
 Check(choice.src=TTexture.SourceKey(choiceFile),'source key updates');
 Check(choiceView.src=choice.src,'view source key follows');
 reloaded:=LoadImageFromFile(dir+'choice');
 Check(reloaded=choice,'extensionless lookup shares the reloaded handle');FreeImage(reloaded);
 choiceFile:=dir+'choice.png';ReloadFileImages;
 Check(Pixel(choice)=$FF112233,'original extension restores');
 Check(TTexture.FindByFile(choiceFile)=choice,'file lookup restores');
 EndTest;

 StartTest('Prefix limits the reload');
 WriteImage(dir+'sub/other.png',2,2,$FF010101);
 other:=LoadImageFromFile(dir+'sub/other.png');
 WriteImage(dir+'sub/other.png',2,2,$FF020202);
 WriteImage(dir+'main.png',8,6,$FF030303);
 Check(ReloadFileImages(dir+'sub/')=1,'one image under the prefix');
 Check(Pixel(other)=$FF020202,'image under the prefix reloaded');
 Check(Pixel(root)=$FF0AB432,'image outside the prefix untouched');
 EndTest;

 StartTest('Decode/preflight failures keep all live images and release staged donors');
 count:=length(TTexture.FileImages);
 WriteImage(dir+'main.png',4,4,$FF010203);
 Files.Save(dir+'bad.png','not an image');
 Check(ReloadFails,'corrupt later source rejected');
 Check((root.width=8) and (Pixel(root)=$FF0AB432),'earlier decoded source was not committed');
 Check(length(TTexture.FileImages)=count,'failed staging leaves no file images');
 WriteImage(dir+'bad.png',4,4,$FF123456);
 WriteImage(dir+'main.png',1,1,$FF010203);
 Check(ReloadFails,'replacement smaller than a cropped view rejected');
 Check((root.width=8) and (Pixel(root)=$FF0AB432),'preflight preserves content');
 WriteImage(dir+'main.png',4,4,$FFC81E0A);
 ReloadFileImages;
 Check((root.width=4) and (fullView.width=4),'size restores');
 Check(abs(partView.u2-0.75)<0.0001,'UVs restore');
 Check((cornerView.width=4) and (cornerView.height=2),'cropped view stays cropped after a round trip');
 Check(Pixel(root)=$FFC81E0A,'original GPU pixels restored');
 EndTest;
end;

procedure TestSRGBLoadAndReload;
var
 colorMap,plainMap:TTexture;
 path:String8;
 i:integer;
begin
 StartTest('sRGB and ordinary loads preserve sampling and alpha after reload');
 for i:=0 to 1 do begin
  path:=dir+'color-space-'+String8(IntToStr(i))+'.png';
  WriteImage(path,4,4,$FF808080);
  colorMap:=nil;
  plainMap:=nil;
  try
   if i=0 then begin
    plainMap:=LoadImageFromFile(path,liffTexture or liffMipMaps);
    colorMap:=LoadImageFromFile(path,liffTexture or liffMipMaps or liffSRGB);
   end else begin
    colorMap:=LoadImageFromFile(path,liffTexture or liffMipMaps or liffSRGB);
    plainMap:=LoadImageFromFile(path,liffTexture or liffMipMaps);
   end;
   Check((plainMap<>colorMap) and colorMap.HasFlag(tfSRGB) and not plainMap.HasFlag(tfSRGB),
     'different storage for the same source');
   Check((Drawn(plainMap) and $FFFFFF)=$808080,'ordinary image preserves encoded RGB');
   Check(Abs(integer(Drawn(colorMap) and $FF)-55)<=1,'sRGB samples are linear');
   WriteImage(path,4,4,$C0404040);
   Check(ReloadFileImages(path)=2,'both images reloaded');
   Check(colorMap.HasFlag(tfSRGB) and not plainMap.HasFlag(tfSRGB),'color space survives reload');
   Check(Pixel(colorMap)=$C0404040,'sRGB storage preserves encoded bytes and alpha');
   Check(Abs(integer(Drawn(colorMap) and $FF)-13)<=1,'reloaded sRGB samples are linear');
   Check(Drawn(colorMap) shr 24=$C0,'GPU sampling preserves alpha');
  finally
   FreeImage(colorMap);
   FreeImage(plainMap);
  end;
 end;
 EndTest;
end;

// A DXT1 DDS whose mip levels are solid colors (RGB565), level 0 first
procedure WriteDDS(const name:String8;size:integer;const colors:array of word);
var
 data:ByteArray;
 level,blocks,b,o:integer;
 procedure Put32(ofs:integer;v:cardinal);
 begin move(v,data[ofs],4); end;
begin
 o:=128;
 for level:=0 to high(colors) do
  inc(o,8*sqr((Max(size shr level,1)+3) div 4));
 SetLength(data,o);
 FillChar(data[0],o,0);
 Put32(0,$20534444);           // 'DDS '
 Put32(4,124);                 // header size
 Put32(8,$A1007);              // caps, height, width, pixel format, mip count, linear size
 Put32(12,size); Put32(16,size);
 Put32(20,8*sqr((size+3) div 4));
 Put32(28,length(colors));     // mip count
 Put32(76,32); Put32(80,4);    // pixel format: size, FOURCC
 Put32(84,$31545844);          // 'DXT1'
 Put32(108,$401008);           // complex, texture, mipmap
 o:=128;
 for level:=0 to high(colors) do begin
  blocks:=sqr((Max(size shr level,1)+3) div 4);
  for b:=1 to blocks do begin
   move(colors[level],data[o],2); move(colors[level],data[o+2],2); // indices 0: color0
   inc(o,8);
  end;
 end;
 Files.Save(name,data);
end;

// What the GPU samples when the texture is drawn minified into a 2x2 square (the quad
// insets half a texel, so an 8x8 texture gives lod log2(3))
function DrawnSmall(tex:TTexture):cardinal;
var oldBlend:TBlendingMode;
begin
 gfx.BeginPaint(rt);
 oldBlend:=renderTargetAPI.CurrentBlendMode;
 try
  gfx.target.BlendMode(blMove);
  gfx.target.Clear($FF000000,-1,-1);
  // rows RT_SIZE/2-1..RT_SIZE/2: the probed row whichever way the copy is flipped
  draw.Scaled(0,RT_SIZE div 2-1,2,RT_SIZE div 2+1,tex);
  gfx.CopyFromBackbuffer(0,0,img);
  result:=PCardinal(img.ScanLine(RT_SIZE div 2))^;
 finally
  gfx.target.BlendMode(oldBlend);
  gfx.EndPaint;
 end;
end;

procedure TestDDSMipChain;
var
 path:String8;
 tex,again:TTexture;
 c:cardinal;
 raised:boolean;
 prepared:TPreparedFileImage;
begin
 StartTest('A DDS mip chain is loaded from the file');
 path:=dir+'mips.dds';
 // red, then green: any minified sample (lod>=1) is pure green only with the file levels
 WriteDDS(path,8,[$F800,$07E0,$07E0,$07E0]);
 tex:=nil; again:=nil;
 try
  {$IFDEF GLES}
  tex:=LoadImageFromFile(path,liffTexture or liffMipMaps or liffNoFail);
  Check(tex=nil,'unmapped DXT1 is rejected during loading');
  {$ELSE}
  tex:=LoadImageFromFile(path,liffTexture or liffMipMaps);
  Check((tex.PixelFormat=ipfDXT1) and (tex.mipmaps=3),'four levels of DXT1');
  Check(not tex.HasFlag(tfAutoMipMap),'levels come from the file, not generated');
  again:=LoadImageFromFile(path,liffTexture or liffMipMaps);
  Check(again=tex,'a mip-mapped request shares it');
  c:=DrawnSmall(tex);
  Check((c and $FFFFFF)=$00FF00,'file levels are sampled when minified: '+IntToHex(c,8));
  {$ENDIF}
 finally
  FreeImage(again);
  FreeImage(tex);
 end;
 WriteDDS(path,8,[$F800,$07E0,$07E0,$07E0]);
 Files.Save(path,Copy(Files.LoadAsBytes(path),0,128+4*8+8)); // levels 2 and 3 missing
 tex:=LoadImageFromFile(path,liffTexture or liffNoFail);
 Check(tex=nil,'a truncated chain is rejected');
 FreeImage(tex);
 // the top level itself is cut: refused already when the file is prepared (TakePixels
 // would otherwise copy past the end of the data)
 Files.Save(path,Copy(Files.LoadAsBytes(path),0,128+3*8));
 raised:=false;
 prepared:=nil;
 try
  prepared:=TPreparedFileImage.Prepare(path,false);
 except
  on EError do raised:=true;
 end;
 prepared.Free;
 Check(raised,'a truncated top level is rejected on prepare');
 EndTest;
end;

procedure TestAtlasLookup;
var
 view,standalone:TTexture;
 atlasPath,filePath:String8;
begin
 StartTest('liffTexture keeps atlas lookup and liffNoAtlas loads the original');
 atlasPath:=Files.FixName(dir+'atlas-fixture');
 filePath:=dir+'atlas-entry.png';
 WriteImage(atlasPath+'.png',4,4,$FF405060);
 WriteImage(filePath,4,4,$FFC08040);
 Files.Save(atlasPath+'.atl',String8('4 4'#10'0 0 4 4 atlas-entry.png'#10));
 LoadAtlas(atlasPath);
 view:=nil;
 standalone:=nil;
 try
  view:=LoadImageFromFile(filePath,liffTexture);
  standalone:=LoadImageFromFile(filePath,liffTexture or liffNoAtlas);
  Check(view.parent<>nil,'legacy lookup returns an atlas view');
  Check(Drawn(view)=$FF405060,'legacy lookup samples the atlas');
  Check(standalone.parent=nil,'explicit bypass returns a standalone texture');
  Check(Drawn(standalone)=$FFC08040,'explicit bypass samples the separate file');
  ReleaseAtlases;
  Check(Drawn(view)=$FF405060,'external clone retains the released atlas');
 finally
  FreeImage(standalone);
  FreeImage(view);
 end;
 EndTest;
end;

procedure TestImageQueue;
var
 path:String8;
 job,shared,cancelled,plain,missing:IImageRequest;
 tex,tex2:TTexture;
 prepared:TPreparedFileImage;
 raw:TRawImage;
begin
 StartTest('Queued images prepare through the VFS and are taken explicitly');
 path:=dir+'queued.png';
 WriteImage(path,4,4,$FE1C4480);
 job:=RequestImage(dir+'queued');
 shared:=RequestImage(path);
 cancelled:=RequestImage(path);
 plain:=RequestImage(path);
 Check(job.WaitFor(5000)=TImageRequestStatus.Ready,'image data prepared');
 Check(TTexture.FindByFile(path)=nil,'preparation creates no engine texture');
 Check(cancelled.WaitFor(5000)=TImageRequestStatus.Ready,'second request prepared');
 cancelled.Cancel;
 Check((cancelled.Status=TImageRequestStatus.Cancelled) and (cancelled.Take=nil),'cancelled result discarded');

 // a plain image, no texture
 Check(plain.WaitFor(5000)=TImageRequestStatus.Ready,'plain request prepared');
 prepared:=plain.Take;
 try
  Check((prepared<>nil) and (plain.Status=TImageRequestStatus.Taken),'prepared image taken');
  if prepared<>nil then begin
   raw:=prepared.TakePixels;
   try
    Check((raw<>nil) and (raw.width=4) and (raw.height=4),'decoded image handed over');
    if raw<>nil then Check(PCardinal(raw.data)^=$FE1C4480,'decoded pixels match the file');
   finally
    raw.Free;
   end;
   Check(prepared.TakePixels=nil,'pixels are handed over once');
  end;
 finally
  prepared.Free;
 end;

 Files.Delete(path);
 tex:=job.TakeTexture(liffSRGB or liffMipMaps);
 tex2:=nil;
 try
  Check((tex<>nil) and (job.Status=TImageRequestStatus.Taken),'texture made from prepared bytes after file removal');
  if tex<>nil then begin
   Check(tex.HasFlag(tfSRGB) and tex.HasFlag(tfAutoMipMap),'texture options applied');
   Check(TTexture.FindByFile(path)=tex,'texture registered as a file image');
   gfx.resMan.MakeOnline(tex);
   Check(not tex.HasFlag(tfDirty),'MakeOnline made the texture resident');
   Check(Pixel(tex)=$FE1C4480,'color and alpha preserved');
  end;
  Check(job.TakeTexture=nil,'the result is taken once');
  Check(shared.WaitFor(5000)=TImageRequestStatus.Ready,'parallel request prepared');
  tex2:=shared.TakeTexture(liffSRGB or liffMipMaps);
  Check((tex2<>nil) and (tex2=tex),'a loaded image is shared, as by LoadImageFromFile');
 finally
  FreeImage(tex2);
  FreeImage(tex);
 end;

 missing:=RequestImage(path);
 Check(missing.WaitFor(5000)=TImageRequestStatus.Failed,'missing file fails in preparation');
 Check(missing.ErrorMessage<>'','failure includes a diagnostic');
 EndTest;
end;

// Data prepared before a data layer switch must not become a texture: the reload
// marks it outdated, and the texture is read from the file again
procedure TestOutdatedPrepared;
var
 path:String8;
 prepared:TPreparedFileImage;
 tex:TTexture;
begin
 StartTest('An image prepared before a reload is read again');
 path:=dir+'stale.png';
 WriteImage(path,4,4,$FF101010);
 prepared:=TPreparedFileImage.Prepare(path);
 tex:=nil;
 try
  Check(not prepared.Outdated,'fresh after preparation');
  WriteImage(path,4,4,$FF202020); // the new data layer
  ReloadFileImages(dir+'nothing/'); // any reload, even one that reloads no image
  Check(prepared.Outdated,'outdated after a reload');
  tex:=CreateFileTexture(prepared);
  Check((tex<>nil) and (Pixel(tex)=$FF202020),'the texture has the new pixels');
  Check(TTexture.FindByFile(path)=tex,'registered as a file image');
 finally
  FreeImage(tex);
  prepared.Free;
 end;
 EndTest;
end;

// Keep the old image tools demo's resize and flip cases pixel-verifiable.
procedure TestResample;
var
 source:TTexture;
 x,y:integer;
 procedure CheckCopy(w,h:integer;expected:cardinal);
 var scaled:TTexture;actual:cardinal;
 begin
  scaled:=ResampleImage(source,w,h);
  try
   Check((scaled.width=abs(w)) and (scaled.height=abs(h)),'resampled dimensions');
   actual:=Pixel(scaled);
   Check(Color.SimpleDiff(actual,expected)<=1,Format('%dx%d top left: %.8x',[w,h,actual]));
  finally
   FreeImage(scaled);
  end;
 end;
begin
 StartTest('Image resampling and reversal');
 source:=AllocImage(40,40,ipfARGB,aiTexture,'ResampleSource');
 try
  source.Lock;
  try
   for y:=0 to 39 do
    for x:=0 to 39 do
     PCardinalRow(source.ScanLine(y))^[x]:=$FF202020+cardinal(x div 20)*$400000+cardinal(y div 20)*$004000;
  finally
   source.Unlock;
  end;
  CheckCopy(80,80,$FF202020);
  CheckCopy(39,39,$FF202020);
  CheckCopy(-80,80,$FF602020);
  CheckCopy(80,-80,$FF206020);
  CheckCopy(-40,-40,$FF606020);
  Check(Pixel(source)=$FF202020,'source remains intact');
 finally
  FreeImage(source);
 end;
 EndTest;
end;

procedure TTestApp.SetupApplication;
begin
 inherited;appSetup.title:='TestImageReload';requestBackend.graphicsAPI:=gaOpenGL2;
 windowSetup.size:=MakeSize(320,200);
end;
procedure TTestApp.CreateScenes;
begin
 inherited;TTestScene.Create('Test',true,window);game.SwitchToScene('Test');
end;
function TTestScene.GetArea:TRect;
begin result:=Rect(0,0,window.canvasWidth,window.canvasHeight);end;
procedure TTestScene.Render;
var provider:TLayerProvider;
begin
 gfx.target.Clear($FF202020,-1,-1);inc(frame);if frame<>3 then exit;
 dir:=String8(ExtractFilePath(ParamStr(0)))+'../tests/_fpc/image-reload-fixture/';
 ForceDirectories(string(dir+'sub'));
 rt:=AllocImage(RT_SIZE,RT_SIZE,pfRenderTargetAlpha,aiTexture+aiRenderTarget+aiClampUV,'TestImageReloadRT');
 img:=TBitmapImage.Create(RT_SIZE,RT_SIZE,ipfARGB);
 provider:=TLayerProvider.Create;provider.next:=Files.GetProvider;
 Files.SetProvider(provider);
 try
  try
   TestResample;
   TestReload;
   TestSRGBLoadAndReload;
   TestAtlasLookup;
   TestImageQueue;
   TestOutdatedPrepared;
   TestDDSMipChain;
  finally
   FreeImage(cornerView);FreeImage(partView);FreeImage(fullView);FreeImage(shared);FreeImage(root);
   FreeImage(privateCopy);FreeImage(badImage);FreeImage(other);
   FreeImage(choiceView);FreeImage(choice);
   Files.SetProvider(provider.next);
   FreeImage(rt);img.Free;
  end;
 except on e:Exception do begin writeln('EXCEPTION: ',e.Message);inc(testsFailed);end;end;
 Signal('Engine\Cmd\Exit');
end;

var app:TTestApp;
begin
 app:=TTestApp.Create;
 try app.Prepare;app.Run;finally app.Free;end;
 if testsFailed=0 then writeln('All tests passed ('+IntToStr(testsTotal)+')')
 else begin writeln('FAILED: '+IntToStr(testsFailed)+' of '+IntToStr(testsTotal));ExitCode:=1;end;
 if IsDebuggerPresent then readln;
end.
