// Keep this consumer independent of the renderer, even with FREETYPE defined.
{$APPTYPE CONSOLE}
program TestEngineTypes;
{$IFDEF HEADLESS}
  {$I ..\defines.inc}
  {$IF Defined(OPENGL) or Defined(GLDESKTOP) or Defined(FREETYPE)}
    {$ERROR Unexpected graphics defines in the headless build}
  {$ENDIF}
{$ENDIF}
uses
  SysUtils, Apus.Core, Apus.Geom3D, Apus.Engine.Materials;

{$I ..\Base\tests\Test.inc}

var
  material:TModelMaterial;
  light:TVec3;
begin
  StartTest('Material data without the game runtime');
  material:=TModelMaterial.Default;
  Check(material.alphaMode=TModelAlphaMode.Opaque,'default coverage');
  material.emissionColor.x:=0.25;
  material.emissionStrength:=2;
  light:=material.Emission;
  Check((light.x=0.5) and (light.y=0) and (light.z=0),'linear emission');
  EndTest;
  if testsFailed>0 then ExitCode:=1;
  if IsDebuggerPresent then readln;
end.
