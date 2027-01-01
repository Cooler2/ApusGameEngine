// CPU-side material parameters shared by procedural geometry, assets and renderers.
// Copyright (C) 2027 Apus Software. Distributed under the BSD-3 license.
unit Apus.Engine.Materials;
interface
uses Apus.Geom3D;

type
  {$SCOPEDENUMS ON}
  // How the stock shader treats coverage: base color alpha x color map alpha x vertex alpha.
  TModelAlphaMode=(
    Opaque, // coverage is ignored
    Cutout, // fragments with coverage below alphaCutoff are discarded
    Blend); // the part is blended by coverage
  {$SCOPEDENUMS OFF}

  // Material colors and parameters as authored. Colors are scene-linear, not sRGB-encoded.
  TModelMaterial=record
    baseColor:TVec4; // linear RGB and alpha
    emissionColor:TVec3; // linear RGB
    emissionStrength:single;
    specular:single; // specular level, 0.5 for common dielectrics
    roughness:single;
    metallic:single;
    alphaCutoff:single; // stored for every alpha mode
    alphaMode:TModelAlphaMode;
    vertexColor:boolean; // mesh colors tint this part
    doubleSided:boolean; // hint: the part is meant to be seen from both sides
    class function Default:TModelMaterial; static;
    function Emission:TVec3; // emissionColor*emissionStrength
  end;

implementation

function TModelMaterial.Emission:TVec3;
begin
  result:=emissionColor*emissionStrength;
end;

class function TModelMaterial.Default:TModelMaterial;
begin
  result.baseColor:=Vec4(1,1,1,1);
  result.emissionColor:=Vec3(0,0,0);
  result.emissionStrength:=0;
  result.specular:=0.5;
  result.roughness:=0.5;
  result.metallic:=0;
  result.alphaCutoff:=0.5;
  result.alphaMode:=TModelAlphaMode.Opaque;
  result.vertexColor:=true;
  result.doubleSided:=false;
end;

end.
