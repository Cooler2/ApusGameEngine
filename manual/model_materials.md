# Stock materials for 3D meshes

Select `shader.UsePBR` before drawing GPU meshes with linear materials. Procedural
meshes and AEM parts use the same material and light settings. `UseSimple` selects the
texture-stage shader for subsequent mesh draws. Painter calls such as `draw.Line`
continue to select their own stock program.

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
