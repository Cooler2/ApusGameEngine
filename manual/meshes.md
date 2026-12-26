# From a mesh to a 3D view

[Manual](README.md) · Part IV · [Next](aem_static_assets.md)

A scene can draw 3D geometry and put 2D controls over it in the same
`Render` method. The application chooses which objects to draw, their
transforms and the order of the passes. The engine provides geometry
types, buffers, camera and object matrices, lights, materials and draw calls.

| Starting point | First useful object | What to keep |
|---|---|---|
| Computed geometry or an OBJ file | [TMesh](../Apus.Engine.Mesh.pas) from [MeshShapes](../Apus.Engine.MeshShapes.pas) or [LoadMeshOBJ](../Apus.Engine.OBJLoader.pas) | Positions, optional attributes, indices and sections on the CPU |
| A shape drawn many times | [TGpuMesh](../Apus.Engine.GpuMesh.pas) | One uploaded set of buffers. Set a different object transform for each draw. |
| A Blender asset with several parts, levels of detail and materials | [TModelAsset](../Apus.Engine.Model.pas) | Shared asset and materials, one `TModelInstance` per placement |

Use [MeshLab](../demo/2-features/MeshLab/MeshLabApp.pas) to inspect
construction and sections. [Simple3D](../demo/1-start/Simple3D/Simple3DApp.pas)
combines generated and imported shapes. [ModelMaterials](../demo/2-features/ModelMaterials/ModelMaterialsApp.pas)
shows the model path, including resource preparation and teardown.

## Upload a shape

A `TMesh` keeps positions, normals, texture coordinates and other attributes
in separate arrays. An index selects the same vertex in every populated
array. Two triangles meeting at a hard edge can share a position but need
different normals. Give them separate vertices. The same applies at a UV
seam. Finish adding attributes before constructing `TGpuMesh` because the
constructor derives a layout from the arrays present at that point.

For a static shape, declare `box:TGpuMesh` on the scene. The following
fragments use `Apus.Geom3D`, `Apus.Engine.API`, `Apus.Engine.MeshShapes`
and `Apus.Engine.GpuMesh`. In `InitGfx`, after `inherited`, upload once.

```pascal
box:=TGpuMesh.Create(MeshShapes.Box(Vec3(1,1,1)));
box.Upload([muDiscardCPUCopy]);
```

Choose who releases the source **before** calling `Upload`.

- `Upload([muDiscardCPUCopy])` frees the CPU mesh and clears `source` on
  success. Do not free it again. Whole-mesh draws and known index ranges
  still work. Save the recipe or file reference if you may need to rebuild.
- `Upload` without flags leaves the source owned by the caller. Keep it
  alive for `DrawSection` or another upload. Free the GPU object and the
  CPU object separately. A section is a range in `source.sections`.
  `DrawSection` does not select the material for it.

In either case release `box` with `box.Free` when finished with the view.
An upload creates GPU buffers. Moving the object only changes its matrix.

## Set up the view

Start with a fullscreen scene and a depth buffer. This pass draws a lit
box at the origin with Z up. The last calls establish the usual state for
an overlay. In a `TUIScene.Render` override call `inherited` afterwards to
draw controls.

```pascal
gfx.target.Clear($FF18202A,1);
transform.Perspective(1.0,0.1,100);
transform.SetCamera(Vec3(4,-6,3),Vec3(0,0,0),Vec3(0,0,1));
gfx.target.SetDepthMode(TDepthTest.Less);
gfx.SetCullMode(TCullMode.DrawCCW);
try
  shader.UseSimple;
  shader.AmbientLight($303030);
  shader.DirectLight(Vec3(1,-1,1),1.0,$FFFFFF);
  shader.Material($FF6090C0,0);
  shader.TexMode(0,tblDisable,tblDisable);
  transform.SetObj(0,0,0);
  box.Draw;
finally
  transform.DefaultView;
  shader.LightOff;
  shader.DefaultTexMode;
  gfx.target.SetDepthMode(TDepthTest.Disabled);
  gfx.SetCullMode(TCullMode.DrawAll);
end;
```

1. **Projection.** The first argument to `Perspective` is in radians.
   The three-argument overload spans the larger target dimension. Use
   the `TFovAxis` overload to preserve a specific angle across aspect
   ratios. Move the near plane out as far as the scene permits. An
   unnecessarily small near distance costs depth precision far away.
2. **Camera.** `SetCamera` takes the eye, the point to look at and a
   **point** above the sight line. For a moving target and Z up, construct
   the third point by adding a positive Z offset to the target. Avoid
   placing all three points on one line.
3. **Object.** Call `SetObj` after setting the camera. To see the same
   geometry twice, add `transform.SetObj(2,0,0)` and `box.Draw` inside
   the pass. Each draw uses the current object matrix.
4. **Visibility.** Clearing depth to 1 and testing `Less` lets nearer
   opaque surfaces hide farther ones. For a missing face, try `DrawAll`.
   If that reveals it, check triangle winding, including mirrored transforms.

## Add detail in stages

For an unlit textured object start with UVs, the default texture mode and
`box.Draw(colorMap)`. Re-enable lighting with valid normals. For normal
mapping, verify UVs, normals and tangents together. In
[NormalMap](../demo/3-advanced/NormalMap/NormalMapApp.pas), compare the
stored and recomputed basis with a moving light. Recompute tangents after
editing UVs. Load a normal map as linear data.

For a PBR material use `shader.UsePBR`, set `shader.Material` with the
maps, then call `box.Draw` without a texture argument. The
[stock material guide](model_materials.md) describes the color space,
map lifetime and surface customization. An OBJ reader supplies geometry
and labels. Use [AEM](aem_static_assets.md) when the exporter should also
carry the model structure and material bindings.

### Shadow passes

[ShadowMap](../demo/3-advanced/ShadowMap/ShadowMapApp.pas) renders the
same objects from two viewpoints. Follow `shadowDepthPass` and
`shadowMainPass` through the simple path before studying cascades.

1. Select the shadow target and light projection, clear depth and enable
   depth writes. Draw the casters. Preserve any cutouts that should cast
   holes in the shadow.
2. Return to the camera target, restore its projection and view, and
   select the main pass with the shadow map. Draw the receivers. Use the
   same object poses in both passes, even if simulation time advanced.
3. Disable shadows for subsequent unrelated draws. Inspect coverage
   before adjusting bias. Too little bias causes self-shadowing and too
   much separates a shadow from the feet of the object.

If a large viewing distance costs too much near detail, compare
[directional light cascades](model_materials.md#directional-light-cascades).
Each additional depth pass also draws casters. Measure the effect with
the actual scene and camera.

**Next** · [Static AEM models](aem_static_assets.md)
