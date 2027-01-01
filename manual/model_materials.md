# Stock materials for 3D meshes

[Apus Engine manual](README.md) · Part IV · [Previous](aem_static_assets.md) · [Next](Sky.md)

Select `shader.UsePBR` before drawing GPU meshes with linear materials. Procedural
meshes and AEM parts use the same material and light settings. `UseSimple` selects the
texture-stage shader for subsequent mesh draws. Painter calls such as `draw.Line`
continue to select their own stock program.

## Sharing material data with a server or tool

Use `Apus.Engine.Types` in shared units that only compute material values.
It depends on Base and the Pascal runtime. It does not load the model
decoder, game, UI or font renderer.

```pascal
uses Apus.Engine.Types;

function MattePaint:TModelMaterial;
begin
  result:=TModelMaterial.Default;
  result.roughness:=0.8;
  result.alphaMode:=TModelAlphaMode.Opaque;
end;
```

The client can pass the result straight to `shader.Material`. The names in
`Apus.Engine.AEMLoader`, `Apus.Engine.Model` and `Apus.Engine.API` alias
the same types. Keep `Apus.Engine.API` in the rendering code. Even an
implementation-only import pulls in the game runtime and can require
the FreeType DLL at process startup.

## Procedural meshes

```pascal
shader.UsePBR;
shader.AmbientLight(Vec3(0.17,0.19,0.22));
shader.DirectLight(Vec3(0.5,-0.65,1),0.7,Vec3(1,0.96,0.89));

paint:=TModelMaterial.Default;
paint.baseColor:=Color.ToLinear($FF547FA2);
paint.roughness:=0.3;
shader.Material(paint,colorMap,normalMap);
body.Draw;

shader.Material(paint);
untexturedPart.Draw;

shader.UseSimple;
shader.Material($FF808080);
simpleMesh.Draw;
```

The cardinal tint overloads also work with custom programs that expose a
`vec3 materialColor` uniform. The legacy `shininess` argument is ignored.

Pass scene-linear RGB to the vector light overloads. The cardinal overloads take
sRGB and preserve the visual behavior of existing Simple scenes. AEM and
`TModelMaterial.Default` supply linear material colors. `Color.ToLinear` from
`Apus.Colors` converts an authored ARGB value and preserves its alpha. `LightOff`
disables the lights while retaining the selected family and material. Emission
remains visible with the lights off.

Load color maps with `liffTexture or liffSRGB`, adding `liffMipMaps` for minification.
For procedurally generated color maps, use `AllocImage` with `ipfARGB` and
`aiTexture or aiSRGB`. Normal maps use the ordinary linear texture format.
Color maps need UV0. Normal maps additionally need normals and tangents. When
`vertexColor` is enabled, mesh vertex RGB is interpreted as sRGB and its alpha is
linear.

`Material` borrows both maps. The caller keeps them alive for as long as the
draws that use them. A nil map clears that role, so the second call in the example
draws without either map. Each family retains its material across `UsePBR` and
`UseSimple`. `Reset` selects Simple and restores the PBR defaults. The arguments
to `mesh.Draw` are omitted in the PBR path because the maps come from `Material`.
When drawing both sides of a procedural surface, set `paint.doubleSided` and
`gfx.SetCullMode(TCullMode.DrawAll)`.

## Static AEM models

Stock materials load in the same two steps as the asset. In the scene `Load`, with no
graphics needed:

```pascal
asset:=TModelAsset.LoadAEM('models/crate.aem');
materials:=TModelStockMaterials.Create(asset); // one material per asset binding
materials.Prepare; // reads and decodes the texture files through the VFS
```

In the scene `InitGfx`, on the graphics thread:

```pascal
materials.Upload; // creates the textures and makes them resident
asset.Upload;
```

Texture paths are relative to the AEM file. A color map is loaded as sRGB, a normal
map as linear, both with mipmaps. A file that fails to load is logged, and the part is
drawn without that map. `Upload` without `Prepare` loads the files itself, on the
graphics thread. Repeated `Upload` calls are cheap. All instances of the same asset
can share the materials object. Free it and the instances before freeing the asset,
with graphics resources still available.

To use the game's own material or textures for a binding, call
`materials.SetMaterial(binding,material)` or `materials.SetTextures(binding,colorMap,normalMap)`.
`SetTextures` retains the textures and replaces the texture hints of that binding.

Set the render target, projection and light camera before the depth pass. Use the
same binder in the main pass after restoring the main camera and setting the
scene lights. The binder sets the culling mode per part in both passes.

```pascal
// In the shadow-map target, with the light camera active.
shader.Shadow(shadowDepthPass);
shader.UsePBR;
instance.Draw(materials.BindPart);

// In the main target, with the scene camera active.
shader.Shadow(shadowMainPass,shadowMap);
shader.UsePBR;
shader.AmbientLight(worldColor);
shader.DirectLight(sunDirection,sunPower,sunColor);
instance.Draw(materials.BindPart);
shader.Shadow(shadowDisabled);
gfx.SetCullMode(TCullMode.DrawAll); // choose the culling mode for the next batch
```

Cutout uses the product of material, color map and enabled vertex alpha, compared
with `alphaCutoff` in both passes. `Create` warns when it encounters a
separate opacity hint. Pack that mask into the color map's alpha channel for
stock materials, or sample it in a custom shader.
AEM 0.0 materials get the defaults in the [format description](../aem_format.md).
Stock materials draw Blend as Cutout. `Create` warns about an imported Blend part.
For a transparent pass, draw such parts through your own binder.
The shader outputs coverage as alpha. The caller controls the pass order, depth
writes and blend mode. RGB is sRGB-encoded for the existing framebuffer, where
blending takes place in gamma space.

## Directional light cascades

Stock PBR accepts one to three nested orthographic shadow maps for the sun.
The game chooses the light cameras, depth targets, casters, LODs and update times.
For each cascade, allocate an `ipfDepth32f` target with
`aiRenderTarget or aiDepthBuffer or aiClampUV`. Set the light camera in that
target, save `transform.ViewMatrix*transform.ProjMatrix` in
`lightViewProjection` and draw the casters with `Shadow(shadowDepthPass)`.
Use the same vertex and cutout hooks as in the main pass.

After restoring the main camera, bind the completed maps from inner to outer.
The engine copies the parameters and borrows the textures for this pass.
This example assumes two `TShadowCascade` records with textures and matrices already set.

```pascal
inner.depthBias:=0.002;
inner.filterRadius:=2;
outer.depthBias:=0.001;
outer.filterRadius:=1;
shader.UseShadowCascades([inner,outer]);
try
 shader.UsePBR;
 DrawWorld;
finally
 shader.Shadow(shadowDisabled);
end;
```

A single record in brackets, three records in brackets or an existing array
work the same way. The binding survives changes of PBR material and `Surface`.
Each map uses its own normalized comparison bias and weighted 3 by 3 PCF
kernel. The radius is the offset of the outer taps in texels. Zero selects
one bilinear depth comparison.

Selection uses the final world position in each light projection. Each outer
map should cover the preceding map's transition band. The optional
`blendWidth` and `fadeWidth` arguments are fractions of the map half-size
in [0,1]. By default the last 20% blends into the next map and the last
10% of the outermost map fades to full sun. Zero gives a hard edge.
Outside all maps the sun is fully visible. Shadows attenuate only direct
sunlight. Ambient lighting and emission are unchanged.

`UseShadowMap` and `Shadow(shadowMainPass,...)` retain the original single-map
sampling, including the texture wrap mode outside the projection. Use
`UseShadowCascades([singleMap])` for adjustable PCF and edge fading.

## Customizing the surface

A game can change how the stock PBR computes a surface and keep the engine's lighting,
shadows and output. The code is a GLSL function `Surface` in a `TShaderCustomization`:

```glsl
// ground.glsl
#pragma inputs(uv0, color)
uniform sampler2D groundDetail;
uniform float groundTileMetres;

void Surface(in SurfaceInput i, inout SurfaceData s) {
  float grain = texture(groundDetail, i.uv0 * groundTileMetres).r;
  s.baseColor *= mix(0.7, 1.15, grain);
  s.roughness = 0.95;
}
```

```pascal
// scene Load: once
ground:=TShaderCustomization.Load('shaders\ground.glsl');

// Render
shader.UsePBR(ground);
shader.Material(groundMaterial);
shader.UseTexture(groundDetail,'groundDetail',1);
shader.SetUniform('groundTileMetres',4.0);
groundMesh.Draw;
shader.UsePBR; // the next draws are stock again
```

`Surface` receives the stock values in `s`: the material, its color map, the vertex
color and the normal map are already applied. It may change any field; the engine then
normalizes `s.normal`, applies the alpha cutoff and lights the result.

| `SurfaceInput` | |
|---|---|
| `worldPos`, `viewDir` | world position, direction to the camera |
| `geomNormal` | interpolated normal, flipped on back faces of double-sided parts |
| `uv0`, `uv1`, `color` | with `#pragma inputs(uv0, uv1, color)`; `color` is linear |
| `tangentFrame` | with `#pragma inputs(tangent)`: tangent, bitangent, normal |
| `objectOrigin`, `objectSeed` | origin of the object in the world, a stable 0..1 value from it |
| `alpha` | the stock coverage |

| `SurfaceData` | |
|---|---|
| `baseColor` | linear RGB |
| `normal` | world space |
| `roughness`, `metallic`, `specular` | as in `TModelMaterial` |
| `occlusion` | scales the ambient light, 1 - none |
| `emission` | linear RGB, added after lighting |

Fields of undeclared inputs are zero. A mesh without a declared input is drawn with the
stock shader, and the log reports it once.

### Coverage

A second function, `Coverage`, changes the alpha: cut-outs (wheel spokes, leaves, a fence)
that the shadow must follow too. A customization may have `Surface`, `Coverage` or both.

```glsl
#pragma inputs(uv0)
uniform sampler2D spokeMask;

void Coverage(in CoverageInput i, inout float alpha) {
  alpha *= texture(spokeMask, i.uv0).r;
}
```

| `CoverageInput` | |
|---|---|
| `worldPos` | world position |
| `uv0`, `uv1`, `color` | declared inputs, as in `SurfaceInput` |
| `objectOrigin`, `objectSeed` | as in `SurfaceInput` |

`alpha` comes in as the stock coverage (material alpha, color map, vertex color). The
result is `SurfaceInput.alpha`, the cutoff test and the output alpha of a Blend material.
For a Cutout material the shadow depth pass runs the same `Coverage`, so the shadow has
the same holes: draw the shadow pass with the same `UsePBR(custom)` and values. Normals,
the view direction and tangents are not available in `Coverage`: the depth pass has none.
An opaque material ignores `Coverage`.

The shadow map has a different resolution and projection, so a coverage texture is read
from a different mip level there: thin details may get thicker or vanish in the shadow.

### Vertex functions

`ObjectVertex` and `WorldVertex` move vertices: wind, waves, a waving flag. A
customization may define either or both.

```glsl
// grass.glsl: wind in world space
#pragma inputs(color)
uniform float time;
uniform vec2 wind; // direction * strength, metres

void WorldVertex(in VertexInput i, inout VertexData v) {
  float bend = v.color.a; // painted: 0 at the root, 1 at the tip
  float phase = time*2.1 + dot(v.position.xy, vec2(0.37,0.21)) + 6.283*i.objectSeed;
  v.position.xy += wind*bend*(0.7 + 0.3*sin(phase));
}
```

- `ObjectVertex` runs before `ModelMatrix`, in object space: the deformation turns and
  scales with the object (a flag waving along its own axis).
- `WorldVertex` runs after it, in world space: one wind direction for the whole scene,
  waves that match between neighbouring objects.

| `VertexInput` | |
|---|---|
| `objectOrigin`, `objectSeed` | as in `SurfaceInput` |
| `instanceId` | 0: the stock PBR draws one object at a time |

| `VertexData` | |
|---|---|
| `position`, `normal` | object space in `ObjectVertex`, world space in `WorldVertex` |
| `tangent` | the same space, `w` - handedness |
| `uv0`, `uv1`, `color` | `color` is linear |

Declare the inputs the function reads (`#pragma inputs(...)`); fields of undeclared
inputs may be zero. The changed values go to the fragment stage: the position, the
normal, the UV and the color that `Surface` and the stock shading see.

The shadow depth pass runs the same functions, so the shadow moves with the mesh: draw
it with the same `UsePBR(custom)` and values. The shadow map lookup uses the moved
position too.

Each stage compiles the whole customization except the bodies of the other stage's
functions: `Surface` may use `fwidth` next to a `WorldVertex`. Helper functions are
compiled in both stages, so fragment-only built-ins (`dFdx`, `fwidth`, `gl_FragCoord`)
belong inside `Surface` or `Coverage`.

The engine does not cull meshes by their bounds yet. A game that culls by
`TModelAsset.Bounds` itself has to widen them by the largest displacement.

Rules:

- `UsePBR(custom)` starts a binding. Values from `SetUniform` and samplers from
  `UseTexture(tex,name,stage)` apply to every draw until the next `UsePBR`, `UseSimple`
  or `Reset`. Set them after `UsePBR(custom)`: a uniform of the customization that is not
  set in the binding keeps the previous value in the program, and the log reports it.
- Changing a value does not build a program; the program depends on the mesh layout, the
  material features (maps, cutout, shadows) and the customization.
- Names starting with `eng` followed by a capital letter are reserved for the engine.
  `Create` raises an exception for them, for an unknown input, for a function defined
  twice and for a source without any of the functions. A GLSL error names the customization, the pass and its lines.
- Stages 0..15 of `UseTexture` are free: the PBR samples its own maps from engine units.
- The shadow depth pass ignores `Surface`; it runs the vertex functions, and `Coverage`
  for Cutout materials.
- Create a customization once (it is a `TNamedObject`, the name is unique) and free it
  when no longer drawn.

## Demo

Build with `build.cmd ModelMaterials` and run from `bin64` (or `bin` for
Win32). On Windows, the GLES build uses `build.cmd ModelMaterials -B -dGLES -dSDL`.

Drag with the left mouse button to orbit the scene and use the wheel to zoom.
The main keyboard's `=` and `-` keys and the keypad's `+` and `-` keys work
on both adjustable scenes.

- **1** compares matte, glossy, metallic and emissive materials. **A** toggles
  ambient, **S** toggles the sun, and **+/-** change its power.
- **2** shows the cutout grilles and their shadows. **B** reverses the view.
  **+/-** changes the cutoff of the procedural grille on the right.
- **3** shows imported vertex colors, mapped spheres and one sphere without maps.
  **D** toggles painter and DebugDraw calls between the two mapped spheres.
