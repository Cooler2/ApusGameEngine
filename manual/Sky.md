# Apus.Engine.Sky

[Apus Engine manual](README.md) · Part IV · [Previous](model_materials.md) · [Next](shaders.md)

Optional clear-day and panorama sky renderer. Create one `TSky` per scene and call `Draw`
on the render thread, after setting a perspective projection and camera, before
drawing opaque geometry. The shader is created lazily; destroy the object while
the graphics context is still available.

```pascal
sky:=TSky.Create;
// TSkyParameters.ClearDay is assigned by the constructor.
sky.parameters.sunDirection:=Vec3(0.4,0.3,1);

// Each frame, after setting the target, viewport, projection and camera:
gfx.target.ClearDepth(1);
sky.Draw;
gfx.SetCullMode(TCullMode.DrawCCW);
// Set world lighting/materials, then draw the scene.
```

`TSkyParameters` exposes RGB zenith/horizon/sun colors, world up and direction
towards the sun, horizon gradient power, angular sun radius (radians) and halo
strength. Directions must be nonzero and are normalized for rendering. The
default world up is Z; the default solar diameter is about 0.53 degrees. Set
`sunRadius` to zero to hide the disk. This is an artistic daylight approximation,
not a physical atmosphere or a night-sky model. RGB values use the same output
color space as the rest of the scene; no separate exposure/gamma pass is applied.

The oversized screen triangle reconstructs world directions using inverse
projection/view matrices. By default camera translation does not move the sky; asymmetric
perspective frusta and rendering into a texture use the same path. Below the
horizon, the gradient continues as the horizon color. The sun disk is hidden
when its center lies below the horizon.

`Draw` keeps the target, viewport, clipping, transformations, depth contents,
depth state and blending. It selects `DrawAll` culling and resets to the stock
shader on exit. Set the culling and materials required by subsequent geometry.
It does not clear the target. Clear depth before rendering a new scene.

For future environment capture, draw the sky and the scene using each capture
camera. A sky-only image lacks the terrain and object silhouettes required for
scene reflections. This module does not create reflection maps or modify world
lighting.

## Equirectangular panoramas

```pascal
// Load once. The caller owns the texture and keeps it alive through Draw.
background:=LoadImageFromFile('clouds.jpg',liffSRGB or liffMipMaps or liffClampV);
sky.panorama:=background;
sky.panoramaYaw:=pi/2;
sky.exposureEV:=-0.5;
sky.hidePanoramaSun:=true; // the photo includes the sun
// Optional world-space parallax for both the main and rear-view cameras.
sky.sphereCenter:=Vec3(0,0,0);
sky.sphereRadius:=5000;
// Set each view and draw as above. Detach when finished.
sky.panorama:=nil;
FreeImage(background);
```

Use a standalone, unpadded 2:1 image. The top is +Z, the center is +X and
increasing U points towards +Y. Positive yaw rotates the image towards +Y
in radians. The panorama uses this fixed world basis even if the procedural
sky has a different up vector. U repeats and V clamps at both poles.
The shader wraps longitude derivatives before choosing a mip level.

Supply linear samples. For LDR use sRGB decoding as above. For linear HDR
use `ipfQuad16f` with `aiTexture or aiClampV`. The shader multiplies radiance
by 2^EV, clips to [0,1] and encodes sRGB for display. It applies the procedural
sun in output space afterwards. Set `hidePanoramaSun` to suppress both disk
and halo while a panorama is attached. Scene lighting stays independent.

A positive radius uses the ray exit point on the fixed sphere. At or outside
its surface, or with zero radius, the background uses the original ray.
The sun always uses that original ray. Set the camera again for every view.
Detaching restores the existing procedural parameters.

## Linear RGBA16F textures

```pascal
// Highest mip index 8 gives 256x128 down to 1x1.
tex:=AllocImage(256,128,8,ipfQuad16f,aiTexture or aiClampV,'SkyHDR');
for level:=0 to 8 do
  tex.Upload(level,pixels[level],pitchBytes[level],ipfQuad16f);
```

Upload native-endian IEEE binary16 words in R,G,B,A order, eight bytes per
pixel. Each row starts one pitch later, a multiple of eight bytes at least
as large as the packed row. Supply every level before drawing. Omit
`aiAutoMipmap` to preserve authored levels. Each dimension halves with
integer division down to one. The engine allows indices 0 through 15 within
the texture size. For automatic generation request `aiAutoMipmap` and supply
level zero. The hardware size limit still applies.

Use `FloatToHalf` per channel or `ConvertLine(src,dst,ipfQuad32f,ipfQuad16f,width)`
per row. Conversion rounds to nearest with ties to even, saturates finite
overflow at +/-65504, preserves infinities and produces quiet NaNs. Storage
precision is independent of shader arithmetic. Keep `ipfQuad32f` for F32 storage.

Desktop GL 3.3 supports sampling, linear filtering, authored and generated
mips, render targets and readback. ES 3.0 supports sampling, linear filtering
and authored mips. The backend requires EXT_color_buffer_half_float or
EXT_color_buffer_float for automatic generation and rendering
(`glFeatures.rgba16fTarget` in `Apus.Engine.ResManGL`). GPU readback on ES
also requires a readable framebuffer. Precomputed textures remain usable
without these extensions. Render targets use level zero. Selecting F16
storage alone does not change the output encoding of a shader.
