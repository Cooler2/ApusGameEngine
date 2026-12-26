# Choosing and using a shader

[Manual](README.md) · Part IV · [Previous](Sky.md)

The public interface is [IShader](../Apus.Engine.API.pas). The `shader`
variable refers to the current graphics system's shader interface. Pick
the smallest change that gives you control over the part of the image
you need.

| Goal | API | What the engine still supplies |
|---|---|---|
| Tint a sprite, light a mesh, use a normal map | `DefaultTexMode`, `UseSimple`, `NormalMap` | Stock programs selected for the draw state and vertex layout |
| Change pixel color on a painter primitive | `UseCustomized` | Vertex processing and fragment inputs derived from the layout |
| Change a material while keeping stock PBR lighting and shadows | `UsePBR(custom)` | [Surface and vertex hooks](model_materials.md#customizing-the-surface), lighting and pass variants |
| Control both stages or sample a texture array | `Build` or `Load`, then `UseCustom` | Geometry submission, buffer binding and the engine's recognized uniforms |

## Inspect texture coordinates

In `Render`, with a loaded `TTexture` named `sheet`, this draw displays
U as red and V as green. A view inside an atlas shows a subrange of
the gradient. An inverted gradient reveals a flipped coordinate.

```pascal
shader.UseCustomized('fragColor = vec4(vTexCoord,0.0,1.0);',0);
try
  draw.Image(16,16,sheet);
finally
  shader.Reset;
end;
```

The second argument counts texture samplers. The fragment above uses
coordinates and samples no texture. For a textured effect request one
sampler and read `texture(tex0,vTexCoord)`. Inputs depend on the vertex
format. A primitive with no UVs cannot supply `vTexCoord`.

[ShadersGL](../Apus.Engine.ShadersGL.pas) selects the variant when the
draw reveals the vertex layout. Set uniforms after `UseCustomized` and
before the draw. Keep the source constant. Put changing values such as
time in uniforms. The implementation indexes a limited set of distinct
source strings and compiles variants on demand.

## Supply both stages

[AdvTex](../demo/3-advanced/AdvTex/AdvTexApp.pas) draws a texture array
with [arrShader.glsl](../demo/3-advanced/AdvTex/res/arrShader.glsl).
Inspect `DrawTextureArray` together with that file. Its vertex stage
applies `MVP` to the position and passes coordinates and color to the
fragment stage. The latter addresses a layer of the array.

1. In `InitGfx`, call `shader.Load` with the asset path **without** an
   extension. It tries a combined `.glsl`, then `.shader`, then separate
   `.vsh` and `.fsh` sources. For source strings use `shader.Build(vSrc,fSrc)`.
   Keep the returned `TShader` for subsequent frames.
2. In a combined file use section markers `[VERTEX]` and `[FRAGMENT]`
   on their own lines. The initial text and `[COMMON]` sections go to
   both stages. Match the GLSL version and precision declarations to
   the target renderer.
3. Select the program, bind samplers, set uniforms and draw. A custom
   program remains selected across `TGpuMesh.Draw` calls. End the block
   with `shader.Reset` in `finally`. Explicitly restore any viewport,
   transform, depth, culling or blending state you also changed.
4. Build a separate program in each window context using it. Uniform
   values belong to the program and can change between draws. Free the
   program on its render thread while that context is still available.

For a named secondary sampler, `shader.UseTexture(mask,'maskTex',1)`
binds the texture to stage 1 and assigns that index to `maskTex`.
An inactive or misspelled uniform can have no visible effect. Check
the linked name, the selected program and the Pascal overload. For a
GLSL `float` use `Single`. An integer literal can select the integer
overload. Vector and matrix overloads include `TVec2`, `TVec3`, `TQuat`,
`TMat4` and `TMat4d`.

## Match the input layout

The attribute locations in the AdvTex painter example differ from those
for a GPU mesh. For a `TGpuMesh` use [MeshSemanticLocation](../Apus.Engine.GpuLayout.pas).
The automatic layout includes an attribute only if the corresponding CPU
array was present when the GPU mesh was constructed.

| Input | AdvTex painter shader | GPU mesh |
|---|---|---|
| Position | 0 | 0 |
| Normal | unused | 1 |
| Color | 1 | 2 |
| First UV | 2 | 3 |
| Second UV | unused | 4 |
| Tangent | unused | 5 |

For a blank object, first draw with a stock program and the same camera.
Then try a constant fragment color in the custom program. If geometry
appears, visualize each input separately before adding textures. If the
next UI layer changes color too, check where the custom block ends.
For compilation errors, keep the line numbers and source excerpt from
the exception raised by `Build`.

**Related** · [Normal mapping and shadows](meshes.md#add-detail-in-stages) · [Stock materials](model_materials.md)
