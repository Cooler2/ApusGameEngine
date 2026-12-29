// Texture unit layout checks: work on a texture (uploads, readback, parameters) never
// changes what a sampling unit holds, engine units above the user stages are sampled.
// Every check runs with the detected GL features and in the baseline mode.
// Requires a GL window: the smoke suites only compile it, run it locally.
{$APPTYPE CONSOLE}
program TestTextureUnits;
{$I ..\defines.inc}
uses
 {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
 SysUtils,Types,Apus.Core,Apus.Images,Apus.EventMan,Apus.Threads,
 {$IFDEF GLDESKTOP}dglOpenGL,{$ENDIF}
 {$IFDEF GLES}dglOpenGLES,{$ENDIF}
 Apus.Engine.API,Apus.Engine.Types,Apus.Engine.Resources,Apus.Engine.GameApp,
 Apus.Engine.Scene,Apus.Engine.ResManGL,Apus.Engine.ShadersGL;
{$I ..\Base\tests\Test.inc}
type
 TTestApp=class(TGameApplication)
  procedure SetupApplication;override;
  procedure CreateScenes;override;
 end;
 TTestScene=class(TGameScene)
  frame:integer;
  sharedTestDone:boolean;
  function Process:boolean;override;
  procedure Render;override;
  function GetArea:TRect;override;
 end;

const
 {$I ..\glsl_preamble.inc}
 RT_SIZE=16;
 RED=$FFC81E0A;
 GREEN=$FF0AB432;
 BLUE=$FF1E3CC8;
 GRAY=$FF808080;
 YELLOW=$FFC8B40A;
 // which texture the custom shader shows
 SHOW_STAGE3=0;
 SHOW_NORMALMAP=1;
 SHOW_SHADOWMAP=2;
 SHOW_MATERIAL=3;
 VERTEX_SRC=GLSL_VERTEX_HEADER+
  'uniform mat4 MVP;'#10+
  'layout (location=0) in vec3 position;'#10+
  'layout (location=1) in vec4 color;'#10+
  'layout (location=2) in vec2 texCoord;'#10+
  'out vec2 vTexCoord;'#10+
  'void main(void) { gl_Position = MVP*vec4(position,1.0); vTexCoord = texCoord; }'#10;
 // the samplers carry the names the shaders API binds: user stage 3 and the engine units
 FRAGMENT_SRC=GLSL_FRAGMENT_HEADER+
  'uniform sampler2D tex3;'#10+
  'uniform sampler2D normalMap;'#10+
  'uniform sampler2D texShadowMap;'#10+
  'uniform int show;'#10+
  'uniform vec3 materialColor;'#10+
  'in vec2 vTexCoord;'#10+
  'out vec4 fragColor;'#10+
  'void main(void) {'#10+
  '  if (show==0) fragColor = texture(tex3,vTexCoord);'#10+
  '  else if (show==1) fragColor = texture(normalMap,vTexCoord);'#10+
  '  else if (show==2) fragColor = texture(texShadowMap,vTexCoord);'#10+
  '  else fragColor = vec4(materialColor,1.0);'#10+
  '}'#10;
var
 rt:TTexture;
 img:TBitmapImage;
 unitShader:TShader;

function SolidTexture(color:cardinal;const name:String8):TTexture;
var data:array[0..15] of cardinal;i:integer;
begin
 for i:=0 to high(data) do data[i]:=color;
 result:=AllocImage(4,4,ipfARGB,0,name);
 result.Upload(@data,16,ipfARGB);
end;
function Sample:cardinal;
begin
 gfx.CopyFromBackbuffer(0,0,img);
 result:=PCardinal(img.ScanLine(RT_SIZE div 2))^;
end;
function DrawnNow(tex:TTexture):cardinal;
begin
 draw.Scaled(0,0,RT_SIZE,RT_SIZE,tex);
 result:=Sample;
end;
function DrawnByShader(show:integer;tex:TTexture):cardinal;
begin
 shader.UseCustom(unitShader);
 shader.SetUniform('show',show);
 try
  result:=DrawnNow(tex);
 finally
  shader.Reset;
 end;
end;

// The same texture is drawn before and after each operation in one paint pass, so the
// shaders API has it cached for stage 0 and does not bind it again
procedure TestWorkOnTextures(const mode:String8);
var a,b,c:TTexture;data:array[0..15] of cardinal;i:integer;
 drawn,afterUpload,afterNew,afterRead,afterFilter,readBack:cardinal;
begin
 StartTest('Work on other textures keeps sampling units ('+mode+')');
 a:=SolidTexture(RED,'unitsA');b:=SolidTexture(GREEN,'unitsB');c:=nil;
 try
  gfx.BeginPaint(rt);
  try
   gfx.target.Clear($FF000000,-1,-1);
   drawn:=DrawnNow(a);
   for i:=0 to high(data) do data[i]:=BLUE;
   b.UploadPart(0,0,0,4,4,@data,16,ipfARGB);
   afterUpload:=DrawnNow(a);
   c:=AllocImage(4,4,ipfARGB,0,'unitsC');
   c.Lock;
   try for i:=0 to 15 do PCardinal(UIntPtr(c.data)+UIntPtr(i*4))^:=GRAY;finally c.Unlock;end;
   gfx.resman.MakeOnline(c); // the first upload creates the GL texture
   afterNew:=DrawnNow(a);
   b.Lock(0,lmReadOnly); // the partial upload made the CPU copy obsolete: read back from GL
   try readBack:=PCardinal(b.data)^;finally b.Unlock;end;
   afterRead:=DrawnNow(a);
   b.SetFilter(fltNearest);
   afterFilter:=DrawnNow(a);
  finally
   gfx.EndPaint;
  end;
  Check(drawn=RED,'texture drawn');
  Check(afterUpload=RED,'partial upload of another texture');
  Check(afterNew=RED,'first upload of a new texture');
  Check(readBack=BLUE,'readback returns the uploaded pixels');
  Check(afterRead=RED,'readback of another texture');
  Check(afterFilter=RED,'filter change of another texture');
 finally
  FreeImage(c);FreeImage(b);FreeImage(a);
 end;
 EndTest;
end;

procedure TestInterpolation(const mode:String8);
const
 first=$C0C02040;
 second=$4040A0C0;
var
 a,b:TTexture;
 function Blend(factor:single):cardinal;
 begin
  shader.TexMode(1,tblInterpolate,tblInterpolate,fltUndefined,factor);
  draw.DoubleTex(0,RT_SIZE div 2-2,a,b,$80808080);
  result:=Sample;
 end;
begin
 StartTest('Texture interpolation weights the previous RGBA per stage ('+mode+')');
 a:=SolidTexture(first,'blendFirst');
 b:=SolidTexture(second,'blendSecond');
 try
  gfx.BeginPaint(rt);
  try
   gfx.target.BlendMode(blMove);
   shader.TexMode(0,tblReplace,tblReplace);
   Check(Blend(0)=second,'zero selects the new texture');
   Check(Blend(0.5)=$80806080,'half mixes both colors and alpha');
   Check(Blend(1)=first,'one preserves the previous result');
   // The first stage keeps the vertex color, the second averages it with b.
   shader.TexMode(0,tblInterpolate,tblInterpolate,fltUndefined,1);
   Check(Blend(0.5)=$606090A0,'independent factors for stages zero and one');
   shader.TexMode(0,tblInterpolate,tblInterpolate,fltUndefined,0);
   Check(Blend(0.5)=$80806080,'changing only the first factor');
   shader.UseTexture(a,2);
   shader.TexMode(2,tblInterpolate,tblKeep,fltUndefined,0.5);
   Check(Blend(0)=$40806080,'third stage blends RGB and keeps alpha');
  finally
   shader.DefaultTexMode;
   shader.UseTexture(nil,2);
   gfx.EndPaint;
  end;
 finally
  FreeImage(b);
  FreeImage(a);
 end;
 EndTest;
end;

procedure TestEngineUnits(const mode:String8);
var user,normal,shadowTex,dummy:TTexture;stage3,normalDrawn,shadowDrawn:cardinal;
begin
 StartTest('Engine units above the user stages ('+mode+')');
 user:=SolidTexture(YELLOW,'unitsUser');normal:=SolidTexture(BLUE,'unitsNormal');
 shadowTex:=SolidTexture(GREEN,'unitsShadow');dummy:=SolidTexture(RED,'unitsDummy');
 try
  gfx.BeginPaint(rt);
  try
   gfx.target.Clear($FF000000,-1,-1);
   shader.UseTexture(user,3);
   shader.NormalMap(normal);
   shader.Shadow(shadowMainPass,shadowTex);
   stage3:=DrawnByShader(SHOW_STAGE3,dummy);
   normalDrawn:=DrawnByShader(SHOW_NORMALMAP,dummy);
   shadowDrawn:=DrawnByShader(SHOW_SHADOWMAP,dummy);
  finally
   shader.Shadow(shadowDisabled);
   shader.NormalMapOff;
   shader.UseTexture(nil,3);
   gfx.EndPaint;
  end;
  Check(stage3=YELLOW,'user stage 3 keeps its texture with a normal map set');
  Check(normalDrawn=BLUE,'normal map sampled from its unit');
  Check(shadowDrawn=GREEN,'shadow map sampled from its unit');
 finally
  FreeImage(dummy);FreeImage(shadowTex);FreeImage(normal);FreeImage(user);
 end;
 EndTest;
end;

// Stand in for a cached texture that may already be gone in another window.
// Keep it alive so the test can count stale accesses without reading freed memory.
type
 TBindingProbe=class(TGLTexture)
  checks:integer;
  function IsBound(stage:integer):boolean;override;
  procedure UploadInternalData;override;
 end;

function TBindingProbe.IsBound(stage:integer):boolean;
begin
 inc(checks);
 result:=true; // the test shader never samples this unit
end;

procedure TBindingProbe.UploadInternalData;
begin
 online:=true;
end;

procedure TestShaderSwitchAfterRelease;
var cached:TBindingProbe;pending,dummy,other:TTexture;
begin
 StartTest('Shader switch after texture cache invalidation');
 cached:=TBindingProbe.Create;
 pending:=SolidTexture(GREEN,'unitsPending');
 dummy:=SolidTexture(BLUE,'unitsDummy');
 other:=SolidTexture(RED,'unitsOther');
 try
  gfx.BeginPaint(rt);
  try
   shader.UseTexture(cached,2);
   DrawnNow(dummy);
   Check(cached.checks=1,'initial binding applied');
   shader.UseTexture(pending,3);
   // Advance the shared epoch without clearing the probe in this window.
   FreeImage(other);
   Check(DrawnByShader(SHOW_STAGE3,dummy)=GREEN,'pending request survives invalidation');
   Check(cached.checks=1,'switch never reuses a binding from the previous epoch');

   other:=SolidTexture(RED,'unitsLate');
   shader.UseTexture(cached,2);
   DrawnNow(dummy);
   Check(cached.checks=2,'probe bound again');
   shader.UseTexture(nil,3);
   shader.UseTexture(pending,3);
   shader.UseCustom(unitShader);
   try
    shader.SetUniform('show',SHOW_STAGE3);
    FreeImage(other);
    Check(DrawnNow(dummy)=GREEN,'pending request survives release after activation');
    Check(cached.checks=2,'activation never turns a cache entry into a request');
   finally
    shader.Reset;
   end;

   shader.UseTexture(cached,2);
   DrawnNow(dummy);
   Check(cached.checks=3,'probe bound before debug draw');
   shader.UseTexture(nil,3);
   shader.UseTexture(pending,3);
   shadersAPI.BeginDebugDraw;
   try
    DrawnNow(dummy);
   finally
    shadersAPI.EndDebugDraw;
   end;
   Check(DrawnByShader(SHOW_STAGE3,dummy)=GREEN,'debug draw preserves pending binding');
   Check(cached.checks=3,'debug draw never replays cached pointers');
  finally
   shader.UseTexture(nil,2);
   shader.UseTexture(nil,3);
   gfx.EndPaint;
  end;
 finally
  cached.Free;
  FreeImage(other);FreeImage(dummy);FreeImage(pending);
 end;
 EndTest;
end;

procedure TestCustomMaterial;
var
 tex:TTexture;
begin
 StartTest('Legacy Material tint reaches custom programs');
 tex:=SolidTexture(GRAY,'unitsTint');
 try
  gfx.BeginPaint(rt);
  try
   shader.UseCustom(unitShader);
   shader.SetUniform('show',SHOW_MATERIAL);
   shader.Material(RED,0);
   Check(DrawnNow(tex)=RED,'UseCustom preserves materialColor');
   shader.UseCustomized('uniform vec3 materialColor;'#0'fragColor = vec4(materialColor,1.0);',0);
   shader.Material(GREEN,0);
   Check(DrawnNow(tex)=GREEN,'UseCustomized preserves materialColor');
  finally
   shader.Reset;
   gfx.EndPaint;
  end;
 finally
  FreeImage(tex);
 end;
 EndTest;
end;

procedure TestRollback;
 var
  before,counts:TGLResourceCounts;
  tex:TTexture;
  buf:TEngineBuffer;
  prog:TShader;
  failed:boolean;
  i,oldSize:integer;
  values:array[0..3] of cardinal;
 begin
  StartTest('Allocation and shader failures release GL objects before retry');
  before:=GLResourceCounts;
  for i:=0 to 7 do begin
   failed:=false;
   buf:=nil;
   tex:=nil;
   prog:=nil;
   try
    // A pending GL error exercises the rollback after acquiring a name.
    if i in [0,2,3,4] then glEnable(0);
    case i of
     0:tex:=AllocImage(4,4,ipfARGB,aiRenderTarget,'FailedTarget');
     1:tex:=AllocImage(4,4,ipfABGR,aiRenderTarget,'FailedTarget'); // fails after texture creation
     2:buf:=gfx.resman.AllocRawVertexBuffer(4,4);
     3:buf:=gfx.resman.AllocVertexBuffer(TVertex.layoutTex,4);
     4:buf:=gfx.resman.AllocIndexBuffer(4);
     5:prog:=shader.Build(GLSL_VERTEX_HEADER+'bad',FRAGMENT_SRC);
     6:prog:=shader.Build(VERTEX_SRC,GLSL_FRAGMENT_HEADER+'bad');
     7:prog:=shader.Build(VERTEX_SRC,GLSL_FRAGMENT_HEADER+
       'in vec3 vTexCoord; out vec4 resultColor; void main(){resultColor=vec4(vTexCoord,1.0);}');
    end;
   except on e:Exception do failed:=true;end;
   FreeImage(tex);
   buf.Free;
   prog.Free;
   counts:=GLResourceCounts;
   Check(failed and CompareMem(@counts,@before,SizeOf(counts)),'rollback '+IntToStr(i)+' '+GLResourceStatus);
   case i of
    0,1:begin
     tex:=AllocImage(4,4,ipfARGB,aiRenderTarget or aiDepthBuffer,'FailedTarget');
     FreeImage(tex);
    end;
    2:gfx.resman.AllocRawVertexBuffer(4,4).Free;
    3:gfx.resman.AllocVertexBuffer(TVertex.layoutTex,4).Free;
    4:gfx.resman.AllocIndexBuffer(4).Free;
    else shader.Build(VERTEX_SRC,FRAGMENT_SRC).Free;
   end;
   counts:=GLResourceCounts;
   Check(CompareMem(@counts,@before,SizeOf(counts)) and (glGetError=GL_NO_ERROR),'retry '+IntToStr(i));
  end;
  Mem.Clear(values,sizeof(values));
  for i:=0 to 1 do begin
   if i=0 then buf:=gfx.resman.AllocRawVertexBuffer(4,4)
   else buf:=gfx.resman.AllocIndexBuffer(4);
   try
    failed:=false;
    try
     if i=0 then TVertexBuffer(buf).Upload(1,4,@values)
     else TIndexBuffer(buf).Upload(1,4,@values);
    except on e:Exception do failed:=true;end;
    Check(failed,'oversized buffer write');
    oldSize:=buf.sizeInBytes;
    failed:=false;
    try
     glEnable(0);
     if i=0 then TVertexBuffer(buf).Resize(8)
     else TIndexBuffer(buf).Resize(8);
    except on e:Exception do failed:=true;end;
    Check(failed and (buf.sizeInBytes=oldSize),'failed resize did not commit new metadata');
    if i=0 then TVertexBuffer(buf).Resize(4)
    else TIndexBuffer(buf).Resize(4);
    if i=0 then TVertexBuffer(buf).Upload(0,4,@values)
    else TIndexBuffer(buf).Upload(0,4,@values);
   finally
    buf.Free;
   end;
  end;
  EndTest;
 end;

var
 workerTex:TTexture;
 workerResult:integer;

procedure UploadWorker;
 var data:cardinal;
 begin
  data:=GREEN;
  try
   try
    // A valid 4-byte row but no GL mapping: only the render thread can reject it.
    workerTex.Upload(@data,4,ipfABGR);
    exit;
   except
    on e:Exception do
     if Pos('Unsupported pixel format',e.Message)=0 then exit;
   end;
   workerTex.Upload(@data,4,ipfARGB);
   Atomic.Exchange(workerResult,1);
  except
   Atomic.Exchange(workerResult,-1);
  end;
 end;

procedure TestWorker;
 var
  th:IThread;
  deadline:int64;
 begin
  StartTest('Worker upload reports render-thread failure and can retry');
  workerTex:=AllocImage(1,1,ipfARGB,aiTexture,'WorkerTexture');
  try
   th:=Thread.Start('TextureUploadTest',TThreadProc(@UploadWorker));
   deadline:=CoreTime.Ticks+3000;
   while th.IsRunning and (CoreTime.Ticks<deadline) do begin
    mainWindow.RunQueuedCalls;
    th.Wait(1);
   end;
   Check(not th.IsRunning and (Atomic.Load(workerResult)=1),'worker completed both requests');
   if Atomic.Load(workerResult)=1 then begin
    workerTex.Lock(0,lmReadOnly);
    try
     Check(PCardinal(workerTex.data)^=GREEN,'retry uploaded borrowed pixels');
    finally
     workerTex.Unlock;
    end;
   end;
  finally
   FreeImage(workerTex);
  end;
  EndTest;
 end;

type
 TUploadProbe=class(TGLTexture)
  function Queued:boolean;
 end;

function TUploadProbe.Queued:boolean;
 begin
  cs.Enter;
  try
   result:=Atomic.Load(pendingUploads)>0;
  finally
   cs.Leave;
  end;
 end;

procedure ClosingWorker;
 var data:cardinal;
 begin
  data:=GREEN;
  try
   workerTex.Upload(@data,4,ipfARGB);
   exit;
  except
   on e:Exception do
    if Pos('cancelled on shutdown',e.Message)=0 then exit;
  end;
  try
   workerTex.Upload(@data,4,ipfARGB);
  except
   on e:Exception do
    if Pos('open window',e.Message)>0 then Atomic.Exchange(workerResult,1);
  end;
 end;

// Last test: close the queue with one request already accepted and one to follow.
procedure TestClosing;
 var
  th:IThread;
  deadline:int64;
 begin
  StartTest('Closing cancels accepted uploads and refuses new ones');
  workerTex:=AllocImage(1,1,ipfARGB,aiTexture,'ClosingTexture');
  try
   workerResult:=0;
   th:=Thread.Start('ClosingUpload',TThreadProc(@ClosingWorker));
   deadline:=CoreTime.Ticks+3000;
   while not TUploadProbe(workerTex).Queued and (CoreTime.Ticks<deadline) do CoreTime.Sleep(1);
   Check(TUploadProbe(workerTex).Queued,'upload accepted before close');
   mainWindow.BeginClose;
   mainWindow.RunQueuedCalls;
   th.Wait(3000);
   Check(not th.IsRunning and (Atomic.Load(workerResult)=1),'cancel and refusal delivered');
   Check(not TUploadProbe(workerTex).Queued and (workerTex.refCounter=0),'request reference released');
  finally
   FreeImage(workerTex);
  end;
  EndTest;
 end;

var
 sharedTex:TTexture;
 published,consumed:array[0..3] of TLightweightEvent;
 colors:array[0..3] of cardinal;
 rightPixel:cardinal;
 activated,released,finished:TLightweightEvent;
 readerError:string;
 sampled:cardinal;

procedure ReadSharedTexture(param:pointer);
var
 target,dummy,pending:TTexture;
 program3:TShader;
 i:integer;
begin
 try
  try
   target:=nil;dummy:=nil;pending:=nil;program3:=nil;
   try
    target:=AllocImage(RT_SIZE,RT_SIZE,pfRenderTargetAlpha,aiTexture+aiRenderTarget+aiClampUV,'ReaderTarget');
    dummy:=SolidTexture(BLUE,'ReaderDummy');
    pending:=SolidTexture(GREEN,'ReaderPending');
    program3:=shader.Build(VERTEX_SRC,FRAGMENT_SRC);
    gfx.BeginPaint(target);
    try
     for i:=0 to high(colors) do begin
      if not published[i].WaitFor(5000) then raise Exception.Create('publication timeout');
      // Synchronous readback completes the draw before the next write.
      colors[i]:=DrawnNow(sharedTex);
      if i=high(colors) then rightPixel:=PCardinal(UIntPtr(img.ScanLine(RT_SIZE div 2))+(RT_SIZE-2)*4)^;
      consumed[i].SetEvent;
     end;
     shader.UseTexture(sharedTex,2);
     DrawnNow(dummy);
     shader.UseTexture(pending,3);
     shader.UseCustom(program3);
     shader.SetUniform('show',SHOW_STAGE3);
     // No more uses of sharedTex. Release it between activation and draw.
     activated.SetEvent;
     if not released.WaitFor(5000) then raise Exception.Create('release timeout');
     sampled:=DrawnNow(dummy);
    finally
     shader.Reset;
     shader.UseTexture(nil,2);
     shader.UseTexture(nil,3);
     gfx.EndPaint;
    end;
   finally
    program3.Free;
    FreeImage(pending);FreeImage(dummy);FreeImage(target);
   end;
  except on e:Exception do readerError:=e.Message;end;
 finally
  finished.SetEvent;
 end;
end;

procedure TestSharedTexture;
var wnd:TWindow;
 data:array[0..15] of cardinal;
 i:integer;
 rejected:boolean;
 procedure Publish(index:integer);
 begin
  PublishGLTexture(sharedTex);
  published[index].SetEvent;
  if not consumed[index].WaitFor(5000) then raise Exception.Create('readback timeout');
 end;
 procedure FillLocked(color:cardinal);
 var j:integer;
 begin
  sharedTex.Lock(0,lmWriteOnly);
  try
   for j:=0 to 15 do PCardinal(UIntPtr(sharedTex.data)+UIntPtr(j*4))^:=color;
   rejected:=false;
   try PublishGLTexture(sharedTex);except on e:EWarning do rejected:=true;end;
   Check(rejected,'publication during Lock rejected');
  finally
   sharedTex.Unlock;
  end;
 end;
begin
 StartTest('Another window samples updates and releases a cached texture after shader activation');
 for i:=0 to high(colors) do begin
  published[i].Init;
  consumed[i].Init;
 end;
 activated.Init;released.Init;finished.Init;
 wnd:=game.AddWindow('Reader',240,160,'TextureReader');
 try
  img:=TBitmapImage.Create(RT_SIZE,RT_SIZE,ipfARGB);
  sharedTex:=SolidTexture(RED,'SharedTexture');
  if not wnd.QueueCall(@ReadSharedTexture,nil) then raise Exception.Create('reader queue closed');
  Publish(0);
  for i:=0 to high(data) do data[i]:=BLUE;
  sharedTex.Upload(@data,16,ipfARGB);
  Publish(1);
  FillLocked(YELLOW);
  Publish(2);
  FillLocked(GREEN);
  sharedTex.UploadPart(0,0,0,2,4,@data,16,ipfARGB);
  Publish(3);
  Check(colors[0]=RED,'initial upload');
  Check(colors[1]=BLUE,'replacement on same binding');
  Check(colors[2]=YELLOW,'dirty CPU copy');
  Check((colors[3]=BLUE) and (rightPixel=GREEN),'partial upload preserves earlier edits');
  if not activated.WaitFor(5000) then raise Exception.Create('activation timeout');
  FreeImage(sharedTex);
  released.SetEvent;
  if not finished.WaitFor(5000) then raise Exception.Create('reader timeout');
  Check(readerError='','reader completed '+readerError);
  Check(sampled=GREEN,'pending texture sampled after foreign release');
 finally
  for i:=0 to high(colors) do published[i].SetEvent;
  released.SetEvent;
  game.RemoveWindow(wnd);
  FreeImage(sharedTex);
  img.Free;
 end;
 EndTest;
end;

function TTestScene.Process:boolean;
begin
 result:=inherited;
 if sharedTestDone or (frame<1) then exit;
 sharedTestDone:=true;
 try
  TestSharedTexture;
 except on e:Exception do begin writeln('EXCEPTION: ',e.Message,' ',readerError);inc(testsFailed);end;end;
end;

procedure TTestApp.SetupApplication;
begin
 inherited;appSetup.title:='TestTextureUnits';requestBackend.graphicsAPI:=gaOpenGL2;
 windowSetup.size:=MakeSize(320,200);
end;
procedure TTestApp.CreateScenes;
begin
 inherited;TTestScene.Create('Test',true,window);game.SwitchToScene('Test');
end;
function TTestScene.GetArea:TRect;
begin result:=Rect(0,0,window.canvasWidth,window.canvasHeight);end;
procedure TTestScene.Render;
var detected,baseline:TGLFeatures;features:String8;
begin
 gfx.target.Clear($FF202020,-1,-1);inc(frame);if frame<>3 then exit;
 rt:=AllocImage(RT_SIZE,RT_SIZE,pfRenderTargetAlpha,aiTexture+aiRenderTarget+aiClampUV,'TestTextureUnitsRT');
 img:=TBitmapImage.Create(RT_SIZE,RT_SIZE,ipfARGB);
 detected:=glFeatures;
 Mem.Clear(baseline,sizeof(baseline));
 if detected.dsa then features:='DSA' else features:='no DSA: baseline only';
 try
  try
   TestRollback;
   TestWorker;
   unitShader:=shader.Build(VERTEX_SRC,FRAGMENT_SRC);
   TestWorkOnTextures(features);
   TestEngineUnits(features);
   TestShaderSwitchAfterRelease;
   TestInterpolation(features);
   glFeatures:=baseline;
   TestWorkOnTextures('baseline');
   TestEngineUnits('baseline');
   TestInterpolation('baseline');
   TestCustomMaterial;
   TestClosing;
  finally
   unitShader.Free;
   glFeatures:=detected;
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
