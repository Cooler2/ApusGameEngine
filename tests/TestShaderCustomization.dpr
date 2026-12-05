// Stock PBR customization (R-41): the Surface, Coverage and vertex hooks, their inputs, binding values,
// diagnostics and the return to the stock shader.
// Requires a GL window: the smoke suites only compile it, run it locally.
{$APPTYPE CONSOLE}
program TestShaderCustomization;
uses
 {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
 SysUtils,Types,Apus.Core,Apus.Images,Apus.EventMan,Apus.Geom2D,Apus.Geom3D,
 Apus.Engine.API,Apus.Engine.Types,Apus.Engine.Resources,Apus.Engine.GameApp,
 Apus.Engine.Scene,Apus.Engine.Mesh,Apus.Engine.GpuMesh,Apus.Engine.Model,
 Apus.Engine.AEMLoader,Apus.Engine.ShadersGL;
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
 TPixels=array of cardinal;

const
 RT_SIZE=32;
 SHADOW_SIZE=64;
 RED=$FFFF0000;
 SUN:TVec3=(x:0.3;y:0.2;z:0.93);
var
 rt,shadowMap,checker:TTexture;
 img:TBitmapImage;
 quadUV,quadColor,quadTangent,occluder:TGpuMesh;
 material:TModelMaterial;

// A square facing +Z: the attributes select the GPU layout
function Quad(attrs:TMeshAttributes;size,z:single):TGpuMesh;
var mesh:TMesh;i:integer;
const
 XS:array[0..3] of single=(-1,1,1,-1);
 YS:array[0..3] of single=(-1,-1,1,1);
begin
 mesh:=TMesh.Create('quad');
 mesh.SetVertexCount(4,attrs+[TMeshAttribute.Normal]);
 for i:=0 to 3 do begin
  mesh.positions[i]:=Vec3(XS[i]*size,YS[i]*size,z);
  mesh.normals[i]:=Vec3(0,0,1);
  if TMeshAttribute.UV0 in attrs then mesh.uv0[i]:=Vec2((XS[i]+1)/2,(YS[i]+1)/2);
  if TMeshAttribute.Color in attrs then mesh.colors[i]:=RED;
  if TMeshAttribute.Tangent in attrs then mesh.tangents[i]:=Vec4(1,0,0,1);
 end;
 mesh.AddTriangle(0,1,2);
 mesh.AddTriangle(0,2,3);
 mesh.Finish;
 result:=TGpuMesh.Create(mesh);
 result.Upload([muDiscardCPUCopy]); // frees the CPU mesh
end;

function CheckerTexture:TTexture;
var data:array[0..15] of cardinal;i:integer;
begin
 for i:=0 to high(data) do
  if (i+i div 4) and 1=0 then data[i]:=$FFE0C080 else data[i]:=$FF406080;
 result:=AllocImage(4,4,ipfARGB,0,'customChecker');
 result.Upload(@data,16,ipfARGB);
end;

procedure SetupLights;
begin
 shader.LightOff;
 shader.AmbientLight(Vec3(0.2,0.22,0.25));
 shader.DirectLight(SUN,2.5,Vec3(1,0.95,0.9));
end;

// Render the shadow map: the occluder floats above the quad
procedure RenderShadowMap;
begin
 gfx.BeginPaint(shadowMap);
 try
  gfx.target.Clear(0,1);
  gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
  gfx.SetCullMode(TCullMode.DrawAll);
  shader.Shadow(shadowDepthPass);
  transform.SetCamera(SUN*single(5.0),Vec3(0,0,0),Vec3(0,1,0));
  transform.Orthographic(SHADOW_SIZE/4,1,10);
  transform.ResetObj;
  shader.UsePBR;
  shader.Material(material);
  occluder.Draw;
  quadUV.Draw;
 finally
  gfx.EndPaint;
  shader.Shadow(shadowDisabled);
 end;
end;

procedure BeginScene(shadows:boolean);
begin
 gfx.BeginPaint(rt);
 gfx.target.Clear($FF000000,1);
 gfx.target.SetDepthMode(TDepthTest.Disabled);
 gfx.SetCullMode(TCullMode.DrawAll);
 if shadows then shader.Shadow(shadowMainPass,shadowMap,0.003);
 SetupLights;
 transform.SetCamera(Vec3(0,0,5),Vec3(0,0,0),Vec3(0,1,0));
 transform.Orthographic(RT_SIZE/2,1,10);
 transform.ResetObj;
end;

function Grab:TPixels;
var y:integer;
begin
 gfx.CopyFromBackbuffer(0,0,img);
 result:=nil;
 SetLength(result,RT_SIZE*RT_SIZE);
 for y:=0 to RT_SIZE-1 do
  Move(img.ScanLine(y)^,result[y*RT_SIZE],RT_SIZE*4);
end;

function EndScene:TPixels;
begin
 result:=Grab;
 shader.Shadow(shadowDisabled);
 shader.UsePBR;
 gfx.EndPaint;
end;

function MaxDiff(const a,b:TPixels):integer;
var i,k,d:integer;
begin
 result:=0;
 for i:=0 to high(a) do
  for k:=0 to 2 do begin
   d:=abs(integer((a[i] shr (k*8)) and $FF)-integer((b[i] shr (k*8)) and $FF));
   if d>result then result:=d;
  end;
end;

function Channel(c:cardinal;k:integer):integer;
begin
 result:=(c shr (k*8)) and $FF; // 0 - blue, 1 - green, 2 - red
end;

function DrawQuad(mesh:TGpuMesh;custom:TShaderCustomization;shadows:boolean;tex:TTexture=nil):TPixels;
begin
 BeginScene(shadows);
 shader.UsePBR(custom);
 shader.Material(material,tex);
 mesh.Draw;
 result:=EndScene;
end;

function HasIssue(const part:String8):boolean;
var issues:Strings8;i:integer;
begin
 result:=false;
 issues:=shadersAPI.ReportedIssues;
 for i:=0 to high(issues) do
  if pos(part,issues[i])>0 then exit(true);
end;

function Customization(const name,source:String8):TShaderCustomization;
begin
 result:=TShaderCustomization.Create(name,source);
end;

procedure TestIdentity;
var empty:TShaderCustomization;stock,custom:TPixels;
begin
 StartTest('Empty Surface matches the stock PBR');
 empty:=Customization('empty','void Surface(in SurfaceInput i, inout SurfaceData s) {}');
 try
  RenderShadowMap;
  stock:=DrawQuad(quadUV,nil,true);
  custom:=DrawQuad(quadUV,empty,true);
  Check(MaxDiff(stock,custom)<=1,'lit and shadowed: max diff '+IntToStr(MaxDiff(stock,custom)));
  Check(Channel(stock[RT_SIZE*RT_SIZE div 2+RT_SIZE div 2],2)<>Channel(stock[0],2),
    'the shadow makes the image non-uniform');
  stock:=DrawQuad(quadUV,nil,false,checker);
  custom:=DrawQuad(quadUV,empty,false,checker);
  Check(MaxDiff(stock,custom)<=1,'color map: max diff '+IntToStr(MaxDiff(stock,custom)));
  stock:=DrawQuad(quadTangent,nil,false);
  custom:=DrawQuad(quadTangent,empty,false);
  Check(MaxDiff(stock,custom)<=1,'tangent layout: max diff '+IntToStr(MaxDiff(stock,custom)));
 finally
  empty.Free;
 end;
 EndTest;
end;

procedure TestSurfaceFields;
var c:TShaderCustomization;stock,p:TPixels;centre:integer;
begin
 StartTest('Surface fields change the result');
 centre:=RT_SIZE*RT_SIZE div 2+RT_SIZE div 2;
 stock:=DrawQuad(quadUV,nil,false);
 c:=Customization('red','void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(1.0,0.0,0.0); }');
 try
  p:=DrawQuad(quadUV,c,false);
  Check((Channel(p[centre],2)>100) and (Channel(p[centre],1)*2<Channel(p[centre],2)),'baseColor red');
 finally c.Free; end;
 c:=Customization('glow','void Surface(in SurfaceInput i, inout SurfaceData s) { s.emission = vec3(0.0,1.0,0.0); }');
 try
  p:=DrawQuad(quadUV,c,false);
  Check(Channel(p[centre],1)=255,'emission adds light');
 finally c.Free; end;
 c:=Customization('metal',
  'void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0,0.0,1.0); s.metallic = 1.0; }');
 try
  p:=DrawQuad(quadUV,c,false);
  Check((Channel(p[centre],0)>Channel(p[centre],2)+40),'metallic tints the reflection');
 finally c.Free; end;
 c:=Customization('smooth','void Surface(in SurfaceInput i, inout SurfaceData s) { s.roughness = 0.05; }');
 try
  p:=DrawQuad(quadUV,c,false);
  Check(MaxDiff(stock,p)>0,'roughness changes the highlight');
 finally c.Free; end;
 c:=Customization('dark','void Surface(in SurfaceInput i, inout SurfaceData s) { s.occlusion = 0.0; }');
 try
  p:=DrawQuad(quadUV,c,false);
  Check(MaxDiff(stock,p)>0,'occlusion darkens');
 finally c.Free; end;
 EndTest;
end;

procedure TestInputs;
var c:TShaderCustomization;p,q:TPixels;row:integer;
begin
 StartTest('Surface inputs');
 row:=RT_SIZE*(RT_SIZE div 2);
 c:=Customization('uv','#pragma inputs(uv0)'#10+
  'void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0); s.emission = vec3(i.uv0.x); }');
 try
  p:=DrawQuad(quadUV,c,false);
  Check(Channel(p[row+2],1)+20<Channel(p[row+RT_SIZE-3],1),'uv0 grows along X');
 finally c.Free; end;
 c:=Customization('color','#pragma inputs(color)'#10+
  'void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0); s.emission = i.color.rgb; }');
 try
  p:=DrawQuad(quadColor,c,false);
  Check((Channel(p[row],2)=255) and (Channel(p[row],1)*2<255),'vertex color is linear red: '+IntToHex(p[row],8));
 finally c.Free; end;
 c:=Customization('tangent','#pragma inputs(tangent)'#10+
  'void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0); s.emission = abs(i.tangentFrame[0]); }');
 try
  p:=DrawQuad(quadTangent,c,false);
  Check((Channel(p[row],2)=255) and (Channel(p[row],1)*2<255),'tangent frame follows the mesh tangent: '+IntToHex(p[row],8));
 finally c.Free; end;
 c:=Customization('seed','void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0); s.emission = vec3(i.objectSeed); }');
 try
  p:=DrawQuad(quadUV,c,false);
  BeginScene(false);
  shader.UsePBR(c);
  shader.Material(material);
  transform.SetObj(TMat4.Translation(0.37,0.11,0));
  quadUV.Draw;
  q:=EndScene;
  Check(MaxDiff(p,q)>0,'objectSeed depends on the object position');
  Check(MaxDiff(p,DrawQuad(quadUV,c,false))=0,'objectSeed is stable');
 finally c.Free; end;
 EndTest;
end;

procedure TestBindingValues;
var c:TShaderCustomization;a,b,again,missing:TPixels;
 procedure DrawTint(tint:single;mesh:TGpuMesh;var res:TPixels);
 begin
  BeginScene(false);
  shader.UsePBR(c);
  shader.Material(material);
  shader.SetUniform('tint',tint);
  mesh.Draw;
  res:=EndScene;
 end;
begin
 StartTest('Binding values');
 c:=Customization('tint','uniform float tint;'#10+
  'void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0); s.emission = vec3(tint,0.0,0.0); }');
 try
  DrawTint(1.0,quadUV,a);
  DrawTint(0.3,quadUV,b);
  DrawTint(1.0,quadUV,again);
  Check(Channel(a[0],2)=255,'value applied');
  Check(Channel(b[0],2)<Channel(a[0],2),'a new value reaches the same program');
  Check(MaxDiff(a,again)=0,'the first value again');
  // two layouts in one binding: both programs receive the value
  BeginScene(false);
  shader.UsePBR(c);
  shader.Material(material);
  shader.SetUniform('tint',0.3);
  quadColor.Draw;
  quadUV.Draw;
  a:=Grab;
  Check(MaxDiff(a,b)=0,'the value reaches the program of another layout');
  shader.SetUniform('tint',1.0);
  quadColor.Draw;
  a:=EndScene;
  Check(Channel(a[0],2)=255,'value changed between draws');
  Check(not HasIssue('"tint"'),'no missing uniform reported so far');
  // a binding without the value keeps the old one in the program: reported
  BeginScene(false);
  shader.UsePBR(c);
  shader.Material(material);
  quadUV.Draw;
  missing:=EndScene;
  Check(HasIssue('uniform "tint" is not set'),'missing uniform reported');
 finally c.Free; end;
 EndTest;
end;

procedure TestDiagnostics;
var c:TShaderCustomization;stock,p:TPixels;msg:String8;
begin
 StartTest('Diagnostics');
 stock:=DrawQuad(quadUV,nil,false);
 c:=Customization('needsColor','#pragma inputs(color)'#10+
  'void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = i.color.rgb; }');
 try
  p:=DrawQuad(quadUV,c,false);
  Check(HasIssue('"needsColor" needs color'),'missing input reported');
  Check(MaxDiff(stock,p)=0,'drawn with the stock shader');
 finally c.Free; end;
 c:=Customization('broken','// line 1'#10+'void Surface(in SurfaceInput i, inout SurfaceData s) {'#10+
  '  s.baseColor = vec3(undefinedName);'#10+'}');
 msg:='';
 try
  try
   DrawQuad(quadUV,c,false);
  except
   on e:Exception do begin
    msg:=e.Message;
    shader.UsePBR;
    gfx.EndPaint;
   end;
  end;
  Check(pos('Customization "broken"',msg)>0,'compile error names the customization: '+msg);
  Check(pos('3: ',msg)>0,'compile error shows the customization line: '+msg);
 finally c.Free; end;
 c:=Customization('brokenVertex','// line 1'#10+'// line 2'#10+
  'void WorldVertex(in VertexInput i, inout VertexData v) {'#10+'  v.position += undefinedName;'#10+'}');
 msg:='';
 try
  try
   DrawQuad(quadUV,c,false);
  except
   on e:Exception do begin
    msg:=e.Message;
    shader.UsePBR;
    gfx.EndPaint;
   end;
  end;
  Check(pos('Customization "brokenVertex"',msg)>0,'vertex compile error names the customization: '+msg);
  Check(pos('4: ',msg)>0,'vertex compile error shows the customization line: '+msg);
 finally c.Free; end;
 // back to stock
 c:=Customization('back','void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(1.0,0.0,0.0); }');
 try
  DrawQuad(quadUV,c,false);
  Check(MaxDiff(stock,DrawQuad(quadUV,nil,false))=0,'UsePBR returns the stock result');
 finally c.Free; end;
 EndTest;
end;

procedure TestConstructor;
var c:TShaderCustomization;
 procedure Expect(const name,source,part:String8);
 var msg:String8;
 begin
  msg:='';
  try
   TShaderCustomization.Create(name,source).Free;
  except
   on e:Exception do msg:=e.Message;
  end;
  Check(pos(part,msg)>0,name+': "'+msg+'"');
 end;
begin
 StartTest('Customization source checks');
 c:=Customization('parsed','#pragma inputs( uv0 , color )'#10+
  '// void Coverage(in float a) is a comment'#10+
  'void helper() {}'#10+
  'void  Surface ( in SurfaceInput i, inout SurfaceData s) { helper(); }');
 try
  Check(c.inputs=[siUV0,siColor],'inputs');
  Check(c.hooks=[shSurface],'hooks');
  Check(c.id>0,'id');
  Check(pos('#pragma',c.code)=0,'directive blanked');
  Check(length(c.code)=length(c.source),'code keeps positions');
  Check(TShaderCustomization.FindByName('parsed')=c,'found by name');
  Expect('parsed','void Surface(in SurfaceInput i, inout SurfaceData s) {}','Duplicate');
 finally c.Free; end;
 Expect('badInput','#pragma inputs(uv2)'#10'void Surface(in SurfaceInput i, inout SurfaceData s) {}','unknown input "uv2"');
 Expect('noHooks','void main2() {}','no hook functions');
 Expect('composite','void CompositeColor(inout vec4 c) {}','CompositeColor is not supported yet');
 Expect('twice','void Surface(in SurfaceInput i, inout SurfaceData s) {}'#10+
  'void Surface(in SurfaceInput i, inout SurfaceData s) {}','defined twice');
 c:=Customization('stages','void Surface(in SurfaceInput i, inout SurfaceData s);'#10+
  'void WorldVertex(in VertexInput i, inout VertexData v) { v.position.z += 1.0; }'#10+
  'void Coverage(in CoverageInput i, inout float alpha) { alpha *= 0.5; }');
 try
  Check(c.hooks=[shWorldVertex,shCoverage],'a prototype is not a definition');
  Check((pos('v.position',c.StageCode([shWorldVertex]))>0) and (pos('alpha *=',c.StageCode([shWorldVertex]))=0),
    'vertex stage code');
  Check((pos('v.position',c.StageCode([shCoverage]))=0) and (pos('alpha *=',c.StageCode([shCoverage]))>0),
    'fragment stage code');
  Check(length(c.StageCode([]))=length(c.code),'stage code keeps positions');
 finally c.Free; end;
 Expect('reserved','uniform float engTint;'#10'void Surface(in SurfaceInput i, inout SurfaceData s) {}','"engTint"');
 EndTest;
end;

procedure TestCoverage;
const
 CUT_LEFT='#pragma inputs(uv0)'#10+
  'uniform float cutBelow;'#10+
  'void Coverage(in CoverageInput i, inout float alpha) { if (i.uv0.x < cutBelow) alpha = 0.0; }';
var
 c,both,ref:TShaderCustomization;
 stock,p,lit,shadowed,open:TPixels;
 x,y,wrong,centre:integer;
 cutout:TModelMaterial;
 procedure ShadowMapWith(cutBelow:single;const mat:TModelMaterial);
 begin
  gfx.BeginPaint(shadowMap);
  try
   gfx.target.Clear(0,1);
   gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
   gfx.SetCullMode(TCullMode.DrawAll);
   shader.Shadow(shadowDepthPass);
   transform.SetCamera(SUN*single(5.0),Vec3(0,0,0),Vec3(0,1,0));
   transform.Orthographic(SHADOW_SIZE/4,1,10);
   transform.ResetObj;
   shader.UsePBR(c);
   shader.Material(mat);
   shader.SetUniform('cutBelow',cutBelow);
   occluder.Draw;
  finally
   gfx.EndPaint;
   shader.Shadow(shadowDisabled);
   shader.UsePBR;
  end;
 end;
begin
 StartTest('Coverage');
 centre:=RT_SIZE*RT_SIZE div 2+RT_SIZE div 2;
 cutout:=material;
 cutout.alphaMode:=TModelAlphaMode.Cutout;
 cutout.alphaCutoff:=0.5;
 c:=Customization('cutLeft',CUT_LEFT);
 both:=nil; ref:=nil;
 try
  Check(c.hooks=[shCoverage],'a customization with Coverage only');
  // color pass: the left half of the quad is cut
  BeginScene(false);
  shader.UsePBR;
  shader.Material(cutout);
  quadUV.Draw;
  stock:=Grab;
  shader.UsePBR(c);
  shader.Material(cutout);
  shader.SetUniform('cutBelow',0.5);
  gfx.target.Clear($FF000000,1);
  quadUV.Draw;
  p:=EndScene;
  wrong:=0;
  for y:=0 to RT_SIZE-1 do
   for x:=0 to RT_SIZE-1 do
    if (x<RT_SIZE div 2-1) and (p[y*RT_SIZE+x]<>$FF000000) or
       (x>RT_SIZE div 2) and (p[y*RT_SIZE+x]<>stock[y*RT_SIZE+x]) then inc(wrong);
  Check(wrong=0,'left half discarded, right half stock: '+IntToStr(wrong)+' wrong pixels');
  // depth pass: a cut occluder casts no shadow
  lit:=DrawQuad(quadUV,nil,false);
  ShadowMapWith(-1,cutout);
  shadowed:=DrawQuad(quadUV,nil,true);
  Check(Channel(shadowed[centre],2)<Channel(lit[centre],2),'an uncut occluder casts a shadow');
  ShadowMapWith(2,cutout);
  open:=DrawQuad(quadUV,nil,true);
  Check(MaxDiff(open,lit)<=1,'a fully cut occluder casts no shadow: max diff '+IntToStr(MaxDiff(open,lit)));
  ShadowMapWith(2,material);
  p:=DrawQuad(quadUV,nil,true);
  Check(MaxDiff(p,shadowed)<=1,'an opaque material ignores Coverage in the depth pass');
  // Surface sees the coverage as i.alpha
  both:=Customization('coverageAlpha','void Coverage(in CoverageInput i, inout float alpha) { alpha = 0.25; }'#10+
   'void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0); s.occlusion = 0.0;'+
   ' s.specular = 0.0; s.emission = vec3(i.alpha); }');
  ref:=Customization('fixedEmission','void Surface(in SurfaceInput i, inout SurfaceData s) { s.baseColor = vec3(0.0);'+
   ' s.occlusion = 0.0; s.specular = 0.0; s.emission = vec3(0.25); }');
  p:=DrawQuad(quadUV,both,false);
  stock:=DrawQuad(quadUV,ref,false);
  Check(MaxDiff(p,stock)<=1,'Surface receives the coverage: max diff '+IntToStr(MaxDiff(p,stock)));
  Check(not HasIssue('cutLeft') and not HasIssue('coverageAlpha'),'nothing reported');
 finally
  c.Free; both.Free; ref.Free;
 end;
 EndTest;
end;

type
 TBlob=record count:integer; x,y:single; end;

// Non-black pixels: count and centre
function Blob(const p:TPixels):TBlob;
var x,y:integer;
begin
 result.count:=0; result.x:=0; result.y:=0;
 for y:=0 to RT_SIZE-1 do
  for x:=0 to RT_SIZE-1 do
   if p[y*RT_SIZE+x]<>$FF000000 then begin
    inc(result.count);
    result.x:=result.x+x;
    result.y:=result.y+y;
   end;
 if result.count>0 then begin
  result.x:=result.x/result.count;
  result.y:=result.y/result.count;
 end;
end;

procedure TestVertexHooks;
const
 EMPTY_VERTEX='void ObjectVertex(in VertexInput i, inout VertexData v) {}'#10+
  'void WorldVertex(in VertexInput i, inout VertexData v) {}';
 OBJECT_SHIFT='uniform float shift;'#10+
  'void ObjectVertex(in VertexInput i, inout VertexData v) { v.position.x += shift; }';
 WORLD_SHIFT='uniform float shift;'#10+
  'void WorldVertex(in VertexInput i, inout VertexData v) { v.position.x += shift; }';
var
 empty,objShift,worldShift,lift,blue,both:TShaderCustomization;
 stock,custom,lit,shadowed:TPixels;
 b0,b1:TBlob;
 centre:integer;
 rotZ:TMat4;
 function DrawOccluder(custom:TShaderCustomization;shift:single;rotated:boolean):TBlob;
 begin
  BeginScene(false);
  if rotated then transform.SetObj(rotZ);
  shader.UsePBR(custom);
  shader.Material(material);
  if custom<>nil then shader.SetUniform('shift',shift);
  occluder.Draw;
  transform.ResetObj;
  result:=Blob(EndScene);
 end;
 // Shadow map of the occluder alone, drawn with a customization
 procedure ShadowMapWith(custom:TShaderCustomization;shift:single;mesh:TGpuMesh);
 begin
  gfx.BeginPaint(shadowMap);
  try
   gfx.target.Clear(0,1);
   gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
   gfx.SetCullMode(TCullMode.DrawAll);
   shader.Shadow(shadowDepthPass);
   transform.SetCamera(SUN*single(5.0),Vec3(0,0,0),Vec3(0,1,0));
   transform.Orthographic(SHADOW_SIZE/4,1,10);
   transform.ResetObj;
   shader.UsePBR(custom);
   shader.Material(material);
   shader.SetUniform('shift',shift);
   mesh.Draw;
  finally
   gfx.EndPaint;
   shader.Shadow(shadowDisabled);
   shader.UsePBR;
  end;
 end;
begin
 StartTest('Vertex hooks');
 centre:=RT_SIZE*RT_SIZE div 2+RT_SIZE div 2;
 rotZ:=TMat4.RotationZ(Pi/2);
 empty:=nil; objShift:=nil; worldShift:=nil; lift:=nil; blue:=nil; both:=nil;
 try
  empty:=Customization('emptyVertex',EMPTY_VERTEX);
  objShift:=Customization('objectShift',OBJECT_SHIFT);
  worldShift:=Customization('worldShift',WORLD_SHIFT);
  // empty hooks: the stock result
  RenderShadowMap;
  stock:=DrawQuad(quadUV,nil,true);
  custom:=DrawQuad(quadUV,empty,true);
  Check(MaxDiff(stock,custom)<=1,'lit and shadowed: max diff '+IntToStr(MaxDiff(stock,custom)));
  stock:=DrawQuad(quadTangent,nil,false,checker);
  custom:=DrawQuad(quadTangent,empty,false,checker);
  Check(MaxDiff(stock,custom)<=1,'color map, tangents: max diff '+IntToStr(MaxDiff(stock,custom)));
  stock:=DrawQuad(quadColor,nil,false);
  custom:=DrawQuad(quadColor,empty,false);
  Check(MaxDiff(stock,custom)<=1,'vertex color: max diff '+IntToStr(MaxDiff(stock,custom)));
  // ObjectVertex moves along the object's axis, WorldVertex along the world's
  b0:=DrawOccluder(nil,0,false);
  Check((b0.count>20) and (b0.count<RT_SIZE*RT_SIZE div 2),'occluder visible: '+IntToStr(b0.count));
  b1:=DrawOccluder(objShift,0.25,false);
  Check((abs(b1.x-b0.x)>2) and (abs(b1.y-b0.y)<0.5),'ObjectVertex, not rotated: moves along X');
  b1:=DrawOccluder(objShift,0.25,true);
  Check((abs(b1.x-b0.x)<0.5) and (abs(b1.y-b0.y)>2),'ObjectVertex, rotated: moves with the object');
  b1:=DrawOccluder(worldShift,0.25,true);
  Check((abs(b1.x-b0.x)>2) and (abs(b1.y-b0.y)<0.5),'WorldVertex, rotated: moves along world X');
  Check(b1.count=b0.count,'the same size');
  // the depth pass runs the hooks: a moved occluder casts its shadow elsewhere
  lit:=DrawQuad(quadUV,nil,false);
  ShadowMapWith(worldShift,0,occluder);
  shadowed:=DrawQuad(quadUV,nil,true);
  Check(Channel(shadowed[centre],2)<Channel(lit[centre],2),'the occluder casts a shadow');
  ShadowMapWith(worldShift,5,occluder);
  custom:=DrawQuad(quadUV,nil,true);
  Check(MaxDiff(custom,lit)<=1,'a moved occluder: the shadow moves too');
  // a surface lifted towards the light does not shadow itself
  lift:=Customization('lift','uniform float shift;'#10+
   'void WorldVertex(in VertexInput i, inout VertexData v) { v.position += v.normal*shift; }');
  ShadowMapWith(lift,0.5,quadUV);
  BeginScene(true);
  shader.UsePBR(lift);
  shader.Material(material);
  shader.SetUniform('shift',0.5);
  quadUV.Draw;
  shadowed:=EndScene;
  BeginScene(false);
  shader.UsePBR(lift);
  shader.Material(material);
  shader.SetUniform('shift',0.5);
  quadUV.Draw;
  custom:=EndScene;
  Check(MaxDiff(shadowed,custom)<=1,'shadow lookup uses the moved position: max diff '+IntToStr(MaxDiff(shadowed,custom)));
  // outputs come from the final values
  blue:=Customization('blue','#pragma inputs(color)'#10+
   'void ObjectVertex(in VertexInput i, inout VertexData v) { v.color = vec4(0.0,0.0,1.0,1.0); }');
  custom:=DrawQuad(quadColor,blue,false);
  Check((Channel(custom[centre],0)>Channel(custom[centre],2)+50),'vertex color from ObjectVertex: '+
    IntToHex(custom[centre],8));
  // a Surface with derivatives next to a vertex hook: each stage gets its own bodies
  both:=Customization('bothStages','#pragma inputs(uv0)'#10+
   'void WorldVertex(in VertexInput i, inout VertexData v) {}'#10+
   'void Surface(in SurfaceInput i, inout SurfaceData s) { s.roughness += fwidth(i.uv0.x)*0.0; }');
  stock:=DrawQuad(quadUV,nil,false);
  custom:=DrawQuad(quadUV,both,false);
  Check(MaxDiff(stock,custom)<=1,'fwidth in Surface with a vertex hook');
  Check(not HasIssue('Shift"') and not HasIssue('"lift"'),'nothing reported');
 finally
  empty.Free; objShift.Free; worldShift.Free; lift.Free; blue.Free; both.Free;
 end;
 EndTest;
end;

procedure TTestApp.SetupApplication;
begin
 inherited;appSetup.title:='TestShaderCustomization';requestBackend.graphicsAPI:=gaOpenGL2;
 windowSetup.size:=MakeSize(320,200);
end;
procedure TTestApp.CreateScenes;
begin
 inherited;TTestScene.Create('Test',true,window);game.SwitchToScene('Test');
end;
function TTestScene.GetArea:TRect;
begin result:=Rect(0,0,window.canvasWidth,window.canvasHeight);end;
procedure TTestScene.Render;
begin
 gfx.target.Clear($FF202020,-1,-1);inc(frame);if frame<>3 then exit;
 rt:=AllocImage(RT_SIZE,RT_SIZE,pfRenderTargetAlpha,aiTexture+aiRenderTarget+aiClampUV,'CustomizationRT');
 shadowMap:=AllocImage(SHADOW_SIZE,SHADOW_SIZE,ipfDepth32f,aiRenderTarget or aiDepthBuffer or aiClampUV,'CustomizationShadow');
 img:=TBitmapImage.Create(RT_SIZE,RT_SIZE,ipfARGB);
 checker:=CheckerTexture;
 material:=TModelMaterial.Default;
 material.baseColor:=Vec4(0.6,0.5,0.4,1);
 try
  try
   quadUV:=Quad([TMeshAttribute.UV0],1.5,0);
   quadColor:=Quad([TMeshAttribute.Color],1.5,0);
   quadTangent:=Quad([TMeshAttribute.UV0,TMeshAttribute.Tangent],1.5,0);
   occluder:=Quad([TMeshAttribute.UV0],0.4,1);
   TestConstructor;
   TestIdentity;
   TestSurfaceFields;
   TestInputs;
   TestBindingValues;
   TestCoverage;
   TestVertexHooks;
   TestDiagnostics;
  finally
   quadUV.Free;quadColor.Free;quadTangent.Free;occluder.Free;
   FreeImage(checker);FreeImage(shadowMap);FreeImage(rt);img.Free;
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
