# AEM models from Blender to the game

[Apus Engine manual](README.md) · Part IV · [Previous](meshes.md) · [Next](model_materials.md)

AEM is the engine's model format. This chapter covers the experimental format
AEM 0.1 for static models and [0.2 for skinned models](#setting-a-pose). The
models are exported from Blender with the add-on in this repository and drawn with
`TModelAsset` and `TModelInstance`. The format is a prototype, so existing files may need
to be exported again when it changes. The binary layout is described in
[AEM format](../aem_format.md); you do not need it to use the format.

The chapter is written for two readers: the artist who prepares the model in Blender, and
the programmer who loads and draws it. Both should read the first section, because it
defines the terms that the rest of the chapter relies on.

## 1. How an AEM model is organized

### Reading a model without a renderer

[ModelData](../Apus.Engine.ModelData.pas) defines the CPU representation
independently of the file format. It uses [Mesh](../Apus.Engine.Mesh.pas)
and [Materials](../Apus.Engine.Materials.pas). A converter or server that
reads AEM files can use the decoder directly.

```pascal
program InspectAEM;
uses Apus.Engine.ModelData, Apus.Engine.AEMLoader;

var data:TModelData;
begin
  data:=LoadStaticAEM('models/grandstand.aem');
  try
    writeln(length(data.meshes));
  finally
    data.Free;
  end;
end.
```

The returned object owns the mesh geometry. For drawing, use
`TModelAsset.LoadAEM` as shown below. This convenience method calls the
same decoder and keeps the data alive for the lifetime of the asset.

### What the file contains and what it leaves to the game

An AEM file describes *what* to draw: the geometry, its levels of detail, and for each
surface a material name, material parameters and the paths of its textures. The game
chooses the shader and loads the textures.

Two rendering terms appear throughout the chapter:

- The **stock shader** is the shader that the engine's `shader` API builds automatically
  from the current settings (`TexMode`, `Material`, lighting, `NormalMap`) when the game
  does not supply its own. Where the chapter says what is enough "for the stock shader", a
  game with a custom shader can do it differently.
- A **cutout** surface is drawn either fully or not at all, pixel by pixel, depending on
  the alpha of its texture: pixels with alpha below a threshold, the **alpha cutoff**, are
  discarded. It is the usual way to draw foliage, fences, or seats with gaps between them
  on simple geometry.

This separation means that the artist and the programmer must agree on two things: the
**slot names** (the material names the game recognizes) and the texture files that ship
with the model.

### Terms

The terms below are listed in the order in which they build on each other. The rest of
the chapter uses them only in these meanings.

- **Asset** (`TModelAsset`) is one loaded AEM file. It owns the geometry and, after upload,
  the GPU buffers. One asset is shared by all its instances.
- **Instance** (`TModelInstance`) is one placement of an asset in the world. It has its own
  transform and its own current LOD level. A grandstand repeated ten times along a track is
  one asset and ten instances.
- **LOD level** is a complete version of the model at one level of detail. Level 0 is the
  finest. Each instance draws exactly one level at a time.
- **Screen height fraction** is the share of the viewport height that the model covers on
  screen: 1.0 means the full viewport height, 0.1 means one tenth of it. The game computes
  this value for each instance.
- **Threshold** is a number stored with each LOD level: the smallest screen height fraction
  at which that level is still used. Thresholds decrease from level to level, and the last
  one is always 0, so some level always matches. For example, with thresholds `0.25`,
  `0.08` and `0`, a model that covers 30% of the screen height uses level 0, at 10% it
  uses level 1, and at 5% it uses level 2.
- **Mesh** is a block of triangles with its vertex data. The exporter writes one mesh per
  Blender object.
- **Node** places a mesh inside the asset. A LOD level is a list of nodes, so one mesh can
  belong to several levels. The current exporter writes one node per mesh and puts the
  object's position directly into the vertex coordinates.
- **Slot** is a game-facing material name, such as `Seat_atlas`. The game uses it to choose
  *rendering behavior*: which shader to use, whether to take transparency from the texture,
  and so on. An AEM slot is not the same thing as a Blender material slot; [Assign slots and texture
  hints](#5-assign-slots-and-texture-hints) shows how one is derived from the other.
- **Texture hint** is the path of one texture, relative to the AEM file. Each hint has a
  **role** that says what the texture is for: `color`, `normal` or `opacity`. The
  file only names the textures; the game loads them, or decides not to.
- **Binding** is a unique combination of one slot, material parameters and a set of texture hints. The game uses
  it to choose *resources*: which textures to bind.
- **Part** is all the triangles of one mesh that use the same binding. A part is the unit
  of drawing: the game is asked to set up the material once for each part. The part being
  drawn is described by `TModelDrawPart`.

```mermaid
flowchart LR
    instance["Instance"] --> asset["Asset"]
    asset --> level["LOD level"]
    level --> node["Node"]
    node --> mesh["Mesh"]
    mesh --> part["Part"]
    part --> binding["Binding"]
    binding --> slot["Slot (rendering behavior)"]
    binding --> hints["Texture hints (resources)"]
```

### Why slots and bindings are separate

Usually a slot has exactly one binding, and the difference does not matter. It matters
when two pieces of a model should be drawn the same way but with different textures. The
typical case is LOD levels: simplified geometry in two levels can each have their own
baked texture, while the game treats both the same way, for example as a cutout surface.
Such pieces get one slot (one set of rendering rules) and two bindings (two sets of
textures). [Example: grandstand seats](#7-example-grandstand-seats) walks through a real
case.

### Indices and names

The API identifies slots, bindings, meshes and nodes by index. The exporter assigns the
indices, and they can change every time the model is exported again. Never store an index
in game code or data. Write the game's rules in terms of slot names, and read the indices
from the asset at run time. Each kind of index has its own numbering: binding 3 and slot 3
are unrelated.

### Where each term comes from

| Term | Set in Blender | Read in the game |
| --- | --- | --- |
| LOD level, threshold | `LOD0`, `LOD1`... collections, `aem_min_screen_height` | `LODCount`, `SelectLOD`, `TModelInstance.LOD` |
| Mesh, node | a mesh object | `part.meshIndex`, `part.nodeIndex` |
| Slot | the material name, or the material's `aem_slot` | `MaterialSlotName`, `part.slotIndex` |
| Texture hint | the material's `aem_color_map`, `aem_normal_map`, `aem_opacity_map` | `TextureHint` |
| Binding | formed by the exporter from the slot, parameters and hints | `MaterialBindingCount`, `MaterialBindingSlotIndex`, `part.bindingIndex` |
| Part | formed by the exporter: faces of one object with one binding | `TModelDrawPart` |

## 2. Install the exporter

The add-on sources are in [tools/blender/io_export_aem](../tools/blender/io_export_aem).
Installation and export were checked with Blender 4.5.4 LTS. To build an installable ZIP,
run these commands from the engine root:

```sh
cd tools/blender
python -m zipfile -c io_export_aem.zip io_export_aem
```

In Blender, open **Edit → Preferences → Add-ons**, choose **Install from Disk** and select
the ZIP. Enable **Apus Engine Mesh (.aem)**. The exporter is then available as
**File → Export → Apus Engine Mesh (.aem)**. Export from Object Mode.

The export dialog includes these options:

- **Coordinates** chooses the origin and axes as described below.
- **Game Units per Metre**: the scale of the exported coordinates ([Prepare the geometry](#3-prepare-the-geometry)).
- **LOD Collections**: when off, selected meshes (or all mesh descendants of a single selected Empty) form one LOD
  level. When on, the selection is ignored and the levels are taken from the `LOD`
  collections ([Set up LOD levels](#4-set-up-lod-levels)).

## 3. Prepare the geometry

### Origin, axes and units

Model in right-handed Z-up coordinates. The exported origin is the pivot placed by
the game. All modes preserve physical dimensions, including unapplied scale.

- **Auto** (dialog default) uses the origin and orientation of a single selected Mesh
  or Empty. For multiple selected meshes sharing a direct parent it uses that parent.
  Otherwise it uses World, including for LOD Collections.
- **Local** uses the active object's origin and orientation for the whole export,
  including all LOD levels. The active object may be an Empty.
- **World** keeps scene coordinates. The Python helper `export_aem` defaults to
  `space="WORLD"` for existing scripts. Pass `"AUTO"` or `"LOCAL"` explicitly.

For example, parent a tyre and rim to an Empty at the hub. Select just the Empty
and export with Auto. The two meshes keep their relative placement. Selecting a
Mesh alone exports just that mesh. With multiple objects selected only meshes
in the selection are exported.

### Batch export

Add a string custom property `aem_export` to each Mesh or Empty that should
produce a file, for example `wheel_front` or `wheel_rear`. Choose **File ? Export ?
Apus Engine Batch (.aem)** and an existing directory. Each marked object in the
scene exports itself and all descendant meshes in its own frame as a single
level, regardless of selection. Include them in the active View Layer. Nested
marks also produce their own files. Use unique file names without directories.
The extension is optional. Enable **Overwrite Existing Files** to replace files.
All assets are prepared before any files are published. Replacement is atomic
per file, so an I/O failure during publication may leave a partially updated set.

### Geometry and scale

The exporter uses the evaluated objects, so modifiers are applied, including Mirror.
Objects with a negative scale (mirrored) are exported correctly: the exporter fixes the
triangle winding and the tangents.

Coordinates are converted from metres to game units. The scale is the scene's unit scale
multiplied by **Game Units per Metre**. With a Blender unit scale of 1 and one game unit
per metre, leave the option at 1.

### UV layers and vertex colors

- **UV0** is the active UV layer. All textures named by hints (color, normal and opacity
  maps) are sampled with UV0, and tangents for normal mapping are computed from it.
- **UV1** is the first UV layer other than the active one, if there is one. The stock
  shader can combine up to three textures, called texture stages 0–2 (`shader.TexMode`).
  Stage 0 is the main color texture; stage 1 is sampled with UV1, so it can hold, for
  example, a light map.
- **Vertex colors** come from the active color attribute, in the Point or Face Corner
  domain. AEM stores 8-bit sRGB for RGB and linear alpha. `UsePBR` converts the RGB
  values to linear before interpolation when the material enables vertex colors.
  A 50% sRGB grey becomes about 21% in linear light. `UseSimple` uses the encoded
  values directly, so lighting and color modulation can look different.

UV V is flipped during export, because in the engine V points down. This does not change
how textures are mapped, but it matters for normal maps ([Prepare the textures](#6-prepare-the-textures)).

### Triangles and tangents

The exporter triangulates all geometry itself. Tangents for normal mapping are computed
by Blender, and Blender cannot compute them for n-gons (faces with more than four
vertices). Therefore a normal-mapped object with n-gons is rejected at export. Add a
Triangulate modifier to such an object *before baking*, so that the normal map is baked
for the same triangles that the game will draw.

## 4. Set up LOD levels

A model with a single LOD level needs no setup: turn **LOD Collections** off and export the
selected objects. Otherwise:

1. Create collections named `LOD0`, `LOD1` and so on, directly under the Scene Collection.
   The numbers must be consecutive, starting from 0. Put the finest geometry into `LOD0`.
   Mesh objects in child collections of a `LOD` collection belong to that level too.
2. Keep all levels aligned to the same origin: an instance draws whichever level is
   current in the same place.
3. To reuse an object in several levels, link the same object into several collections
   (**Object Properties → Collections → Add to Collection**). The exporter writes such an
   object once. Two separate objects that share mesh data (linked duplicates) are written
   as two meshes.
4. Keep the `LOD` collections in the active View Layer. An excluded collection cannot be
   exported.
5. Optionally set the thresholds. Add a numeric custom property `aem_min_screen_height` to
   a collection (**Collection Properties → Custom Properties**). Values must be in the
   range 0–1 and strictly decrease from level to level, and the last level must have 0.
   Without the property, level *i* gets 0.5<sup>*i*+1</sup> (0.5, 0.25, 0.125...), and
   the last level gets 0.

The thresholds are only a recommendation from the artist. The game may use them through
`SelectLOD` or choose the level by its own rules ([Choosing the LOD level](#choosing-the-lod-level)).

## 5. Assign slots and texture hints

### Which material a face uses

For each face, the exporter takes the material that Blender actually renders it with,
including a material linked to the object rather than the mesh. Faces without any
material get the slot `Default` and no texture hints.

### The slot name

By default, the slot name is the name of the Blender material. To give several Blender
materials the same slot name, set the string custom property `aem_slot` on each of them
(**Material Properties → Custom Properties**). The usual reason is the one described in
[Why slots and bindings are separate](#why-slots-and-bindings-are-separate): the same rendering rules with different textures. Slot names are
case-sensitive. Agree on them with the programmer, because the game recognizes slots by
name.

### Texture hints

Add string custom properties to the material for the textures that the game should load:

| Property | Role | Contents |
| --- | --- | --- |
| `aem_color_map` | `color` | color map, sRGB; for example `textures/seats.png` |
| `aem_normal_map` | `normal` | tangent-space normal map, linear data |
| `aem_opacity_map` | `opacity` | cutout mask, linear data, read from the red channel |

The paths are relative to the folder of the exported AEM file. Use forward slashes; `.`
and `..` components, backslashes, drive letters and absolute paths are rejected. Ship the
textures with the AEM file and keep the same folder layout in the game's resources.

### How bindings are formed

Each distinct combination of a slot name, material parameters and a set of hint paths
becomes one binding. Two Blender materials with the same slot name can produce separate
bindings for that slot if their parameters or paths differ.

### Material parameters

The exporter uses the effective material assigned to each face, including object-level overrides. The Blender material name becomes the slot name. Set `aem_slot` to give several Blender materials the same game-facing name while retaining separate maps and parameters.

The exporter reads the material's colors and parameters, not its shading. The game draws with its own shaders. Set the material up as below, and the model in Blender looks close to the model in the game.

Connect a **Principled BSDF** to the Material Output. The exporter reads these settings.

| Blender | Exported as |
| --- | --- |
| Base Color value | Base color |
| Image Texture → Base Color | Color map path. The texture alpha is coverage when its Alpha output feeds Alpha |
| Color Attribute → Base Color | Vertex colors tint the part |
| Mix (Multiply, factor 1) of the above → Base Color | Product of a color, a color map and vertex colors |
| Alpha | Base color alpha |
| Roughness, Metallic, Specular IOR Level | Same-named parameters |
| Emission Color × Emission Strength | Emitted light |
| Normal Map (Tangent Space) ← Image Texture | Normal map path |
| Render Method Dithered, with alpha below 1 or from a texture | Cutout at 0.5. A Math node set to Greater Than before Alpha gives the threshold |
| Render Method Blended, with alpha below 1 or from a texture | Blending |
| Backface Culling off, with **Respect Double-Sided Surfaces** | Double-sided hint |

Values connected to other nodes, other shaders, and the Principled inputs not listed here (coat, sheen, subsurface, transmission and so on) export with a warning. The exporter then uses the value typed into the socket. Bake such effects into the color map. A material without nodes exports its Viewport Display color, roughness and metallic. An object without a material exports a light grey default.

The **Vertex Colors** export option writes the mesh color attribute. It is on by default when a selected mesh has one. Only parts whose Base Color uses the attribute are tinted by it. For the other parts the colors are data for custom game shaders.

Surfaces are exported as single-sided unless **Respect Double-Sided Surfaces** is enabled in the export settings. Then every material with Backface Culling off is marked double-sided. In a model that mixes both, such as a tree, enable the option and turn on Backface Culling for the trunk material, leaving it off for the leaves. The mark is a hint: the game decides whether to draw the part from both sides.

To see colors in Blender as the game shows them, set **Render → Color Management → View Transform** to **Standard**. The default AgX shifts and compresses colors.

## 6. Prepare the textures

- **Color maps** are sRGB images. **Normal and opacity maps** are linear data: do not
  apply color management to them.
- **Normal maps.** Because V is flipped on export, the green channel of the normal map
  must point along the engine's V, which points down. Blender bakes normal maps with green
  pointing up (the OpenGL convention), so invert the green channel in the copy that ships
  with the game. Keep the original bake for use in Blender.
- **Opacity.** The stock shader does not read a separate opacity texture: it takes alpha
  from the color texture. For the stock shader, copy the red channel of the opacity mask
  into the alpha channel of the color texture. The stock shader discards pixels with alpha
  below 0.01, so use a mask with hard edges. A game with its own shader can read the
  separate opacity texture and use its own cutoff.

## 7. Example: grandstand seats

This example comes from the grandstand model of Racing, the game for which the exporter
was first developed. In LOD0 the seats are fully modeled. In LOD1 and LOD2 they are
replaced by simple geometry with a baked texture. Each of these two levels has its own UV
layout and therefore its own baked atlas. The game should draw both the same way: as a
cutout surface, where transparent pixels are gaps between the seats.

In the terms of the first section, this means one slot and two bindings. In Blender,
the seats of each level get their own material. Both materials have the same `aem_slot`
and different `aem_color_map` paths:

| Seats in | Blender material | `aem_slot` | `aem_color_map` |
| --- | --- | --- | --- |
| LOD1 | `Seats_LOD1` | `Seat_atlas` | `textures/grandstand_basecolor.png` |
| LOD2 | `Seats_LOD2` | `Seat_atlas` | `textures/grandstand_lod2_basecolor.png` |

The exporter writes one slot `Seat_atlas` and two bindings that refer to it. The seat
part of each level refers to its own binding:

```mermaid
flowchart LR
    lod1["LOD1 seat part"] --> bindA["Binding A"]
    lod2["LOD2 seat part"] --> bindB["Binding B"]
    bindA --> slot["Slot Seat_atlas"]
    bindB --> slot
    bindA --> atlas1["grandstand_basecolor.png"]
    bindB --> atlas2["grandstand_lod2_basecolor.png"]
```

When the game draws a seat part, it chooses the rendering rules by the slot name
(`Seat_atlas` → cutout) and the texture by the binding (A or B). The next section shows
the code.

## 8. Use the model in a game

Use `TModelStockMaterials` with `shader.UsePBR` to apply the exported parameters in
the main and shadow passes. [Stock materials for 3D meshes](model_materials.md)
describes the workflow. The following sections also cover the model API for games
that bind their own materials.

### Lifecycle

| Step | Call | Where |
| --- | --- | --- |
| Load the model | `TModelAsset.LoadAEM(path)` | scene `Load`; no graphics context is needed |
| Read material data | read slots, parameters and texture hints | scene `Load`, after `LoadAEM` |
| Prepare render materials | `TModelStockMaterials.Create(asset)` and `materials.Prepare`, or prepare textures in game code | scene `Load`; no graphics context is needed |
| Create instances | `TModelInstance.Create(asset)`, set `Transform` | anywhere after loading |
| Upload textures and geometry | `materials.Upload` and `asset.Upload` | scene `InitGfx` (render thread) |
| Draw | `instance.Draw(binder)` | scene `Render` |
| Release | free the textures, the instances, then the asset | render thread, before the graphics system is released |

`LoadAEM` reads the file through `Files`, so the path is a logical VFS path. Several
instances can share one asset. An instance only borrows its asset, so free all instances
before the asset. The instance transform must be affine and must not mirror (its
determinant must be positive); mirror the model in Blender instead. See
[Application lifecycle](ch18_application_lifecycle.md) for the threads behind `Load`,
`InitGfx` and `Render`.

### The material binder

`TModelInstance.Draw` does not know how the game draws materials. Instead, before drawing
each part it calls a game function, the **material binder**:

```pascal
TModelMaterialBinder=function(const part:TModelDrawPart):boolean of object;
```

`part` describes the part about to be drawn:

| Field | Meaning |
| --- | --- |
| `bindingIndex` | the part's binding: use it to find the prepared textures |
| `slotIndex` | the slot of that binding: `asset.MaterialSlotName(part.slotIndex)` gives the name |
| `meshIndex`, `nodeIndex`, `partIndex` | where the part is in the asset (`partIndex` counts the parts of its mesh); normally not needed |

The binder sets up the shader and textures for the part and returns `true`. It can
return `false` to skip the part in the current pass, for example in a shadow pass.
The binder must set or clear every piece of state it uses, because the previous part
may have left different state. `Draw(nil)` draws all parts with whatever material the
caller has set.

`Draw` uses the camera and projection that the caller has set up. It places the model with
the instance transform while drawing and restores the caller's transform afterwards.

### Preparing materials

The binder runs during drawing and should not look anything up. Prepare everything in
advance, in an array indexed by binding:

1. For each binding from 0 to `asset.MaterialBindingCount-1`, find its slot name:
   `asset.MaterialSlotName(asset.MaterialBindingSlotIndex(binding))`. From the name, derive
   the rendering settings by the game's own rules.
2. Read its texture hints with `asset.TextureHint(binding,role)`. An empty string means the
   binding has no texture for that role. A path is relative to the folder of the AEM file:
   prepend `Files.GetPath(asset.SourcePath)`.
3. Read the linear material parameters with `asset.Material(binding)`. AEM 0.0 files
   return the defaults in the [format description](../aem_format.md). Convert linear
   colors with `Color.FromLinear` for APIs that take an sRGB cardinal.
4. Load the textures you need ([Images and textures](ch21_resource_system.md)).

Reading slots, texture hints and material parameters needs no graphics context. The
example below loads textures in `InitGfx`, which is the simplest way. To read and decode
the files in `Load` instead, use `TPreparedFileImage.Prepare` there and
`CreateFileTexture` in `InitGfx`, as `TModelStockMaterials` does. Prepare the bindings
of all LOD levels before the first draw.

### Complete example

The scene below draws one grandstand. The game's rule is that slot `Seat_atlas` takes
transparency from its texture and all other slots are opaque. The application is assumed
to have created the scene and set up its camera and projection. The types come from
`Apus.Engine.API`, `TGameScene` from `Apus.Engine.Scene`, `Files` from `Apus.Files`, and
`TMat4` from `Apus.Geom3D`.

```pascal
type
  // Prepared for one binding: rendering settings from the slot, textures from the hints
  TPreparedMaterial=record
    cutout:boolean;               // take alpha from the color texture
    baseColor,normalMap:TTexture; // nil when the binding has no such hint
  end;

  TPropScene=class(TGameScene)
  private
    fAsset:TModelAsset;
    fInstance:TModelInstance;
    fMaterials:array of TPreparedMaterial; // indexed by binding
    procedure PrepareMaterials;
    function BindPart(const part:TModelDrawPart):boolean;
  public
    procedure Load; override;
    procedure InitGfx; override;
    procedure Render; override;
    procedure ReleaseModel;
  end;

function LoadHintTexture(asset:TModelAsset;binding:integer;const role:String8):TTexture;
var
  path:String8;
begin
  path:=asset.TextureHint(binding,role);
  if path='' then exit(nil);
  result:=LoadImageFromFile(Files.GetPath(asset.SourcePath)+path,liffTexture or liffMipMaps);
end;

procedure TPropScene.PrepareMaterials;
var
  binding:integer;
  slotName:String8;
begin
  SetLength(fMaterials,fAsset.MaterialBindingCount);
  for binding:=0 to high(fMaterials) do begin
    slotName:=fAsset.MaterialSlotName(fAsset.MaterialBindingSlotIndex(binding));
    fMaterials[binding].cutout:=slotName='Seat_atlas'; // the game's rule, keyed by slot name
    fMaterials[binding].baseColor:=LoadHintTexture(fAsset,binding,'color');
    fMaterials[binding].normalMap:=LoadHintTexture(fAsset,binding,'normal');
  end;
end;

procedure TPropScene.Load;
begin
  fAsset:=TModelAsset.LoadAEM(String8('models/grandstand.aem'));
  fInstance:=TModelInstance.Create(fAsset);
  fInstance.Transform:=TMat4.Translation(5,0,0);
  inherited;
end;

procedure TPropScene.InitGfx;
begin
  inherited;
  PrepareMaterials;
  fAsset.Upload;
end;

function TPropScene.BindPart(const part:TModelDrawPart):boolean;
var
  mat:TPreparedMaterial;
begin
  mat:=fMaterials[part.bindingIndex];
  shader.Material($FFFFFFFF,0);
  if mat.baseColor<>nil then begin
    if mat.cutout then shader.TexMode(0,tblModulate,tblModulate)
      else shader.TexMode(0,tblModulate,tblKeep);
    shader.UseTexture(mat.baseColor);
  end else
    shader.TexMode(0,tblDisable,tblDisable);
  if mat.normalMap<>nil then shader.NormalMap(mat.normalMap)
    else shader.NormalMapOff;
  result:=true;
end;

procedure TPropScene.Render;
begin
  shader.DirectLight(Vec3(0,0,1),1.0);
  shader.AmbientLight($404040);
  fInstance.Draw(BindPart);
  // restore the state the rest of the frame expects
  shader.NormalMapOff;
  shader.DefaultTexMode;
  shader.LightOff;
end;

procedure TPropScene.ReleaseModel;
var
  i:integer;
begin
  for i:=0 to high(fMaterials) do begin
    FreeImage(fMaterials[i].baseColor);
    FreeImage(fMaterials[i].normalMap);
  end;
  fMaterials:=nil;
  fInstance.Free;
  fInstance:=nil;
  fAsset.Free;
  fAsset:=nil;
end;
```

The normal map only has an effect when lighting is on, as in `Render` above.

`ReleaseModel` must run on the render thread while the graphics system is still alive.
For a model drawn in the main window, a handler of the `Engine\BeforeDoneGraph` signal
fits: the engine sends it on the main window's thread right before it releases graphics.
The handler is a plain procedure (`SetEventHandler` in `Apus.EventMan`), not a method, so
it reaches the scene through a variable of the game.

### Choosing the LOD level

A new instance draws level 0. To use the artist's thresholds, compute the screen height
fraction of the instance and pass it to `SelectLOD`:

```pascal
fInstance.LOD:=fAsset.SelectLOD(fraction);
```

`SelectLOD` returns the first level whose threshold is not greater than `fraction`. The
engine does not compute the fraction: it depends on the game's camera. For a perspective
camera a simple estimate is

```
fraction ≈ modelHeight / (2 · distance · tan(fovY / 2))
```

where `modelHeight` is the height of `asset.Bounds` (times the instance scale), `distance`
is the distance from the camera to the model, and `fovY` is the vertical field of view.
A game can also ignore the thresholds and set `LOD` by its own rules, for example by
distance or with hysteresis against flicker at the boundary.

## Setting a pose

In Blender, select meshes bound to one armature and enable **Skeleton and
weights (AEM 0.2)** in the single-file exporter. Apply armature scale first.
Each skinned mesh needs a final linear Armature modifier with vertex groups
and one to four positive deform weights per vertex. The exporter temporarily
selects Rest Position, restores the previous mode even on failure, and writes
the evaluated rest geometry. Meshes without the modifier remain static.
Object constraints, object animation, clip playback, bone scaling and
dual-quaternion deformation are outside this prototype. Batch export stays static.

Resolve names once on the shared asset. Store each pose on its instance.
Use a rigid local offset from the rest pose, in game units and radians.
The engine uses row vectors. Transpose Blender's local basis matrix to
convert it directly, scaling its translation into game units. For a Blender
positive rotation around local Y, the equivalent helper is
`TMat4.RotationY(-angle)`. The sign is specific to the Y helper.

```pascal
travel:=asset.FindBone('Travel');
steer:=asset.FindBone('Steer');
if (travel<0) or (steer<0) then raise EError.Create('Missing rig bones');
instance.SetBoneDelta(travel,TMat4.Translation(0,0,height));
instance.SetBoneDelta(steer,TMat4.RotationY(-angle));
instance.UpdatePose;
```

The child inherits parent motion. Unchanged offsets persist until
`ResetPose`. Apply all offsets before the first pass of a frame, then draw
the same instance in depth and color passes. `UpdatePose` evaluates all
skinned meshes on the CPU. The first draw uploads the changed geometry,
and later passes reuse it. Draw also evaluates pending changes automatically.
Call `asset.Upload` as usual. Once drawn, update and free the instance on
the graphics thread before freeing its asset.

`PosedMesh(i)` returns a borrowed, read-only view for indices from zero
through `asset.MeshCount-1`. Its bounds reflect the current pose.
`asset.Bounds` describes the rest pose only. Allow for motion when culling.
