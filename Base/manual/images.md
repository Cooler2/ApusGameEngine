# Images in CPU memory

[Base manual](../README.md) · [API reference](../foundation_api_ref.md#images-and-software-drawing) · [Geometry](geometry.md) · [Workers and events](runtime.md)

An asset compiler can decode a bitmap, build a normal map and write a
new file without opening a window. An editor can do the same work and
upload the result to a texture for display. Keep the CPU operation
independent of how the result will be displayed.

## Make a normal map

[Apus.GfxFilters](../Apus.GfxFilters.pas) reads luminance as height.
Give `HeightToNormalMap` a separate destination of the same dimensions.
The last argument chooses how neighbors beyond an edge are sampled.
Use wrapping for a repeating tile and clamping for a standalone image.

```pascal
program NormalTile;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.Images,Apus.Colors,Apus.GfxFilters,Apus.GfxFormats;

var
  src,dst:TBitmapImage;
  encoded:ByteArray;
  info:TImageFileInfo;
begin
  src:=TBitmapImage.Create(16,16,ipfARGB);
  try
    src.Clear(Color.RGB(32,32,32));
    src.SetPixel(8,8,Color.RGB(240,240,240));
    dst:=TBitmapImage.Create(src.width,src.height,ipfARGB);
    try
      HeightToNormalMap(src.data,src.pitch,dst.data,dst.pitch,
        src.width,src.height,2.0,false);
      encoded:=SaveTGA(dst);
      if CheckImageFormat(encoded,info)=ifTGA then
        WriteLn(info.width,'x',info.height);
    finally
      dst.Free;
    end;
  finally
    src.Free;
  end;
end.
```

The program prints `16x16`. `SaveTGA` returns a byte array. To write it
to disk, import [Apus.Files](../Apus.Files.pas) and call
`Files.Save('normal.tga',encoded)`. The normal's X, Y and Z components
are encoded in red, green and blue. The alpha channel is opaque.
[NormalMap](../../demo/3-advanced/NormalMap) shows the lighting result.

## Access pixels safely

[TRawImage](../Apus.Images.pas) describes a raster. `TBitmapImage.Create`
allocates and owns the pixels. Free it in `finally`. The `Assign`
constructor adopts the supplied allocation and the destructor calls
`FreeMem` on it. Passing the address of an element in a dynamic array
would give two owners responsibility for the same memory.

- Check `pixelFormat` before choosing an operation. In `ipfARGB` a
  [packed color](../Apus.Colors.pas) such as `$FF804020` is stored as
  bytes `$20,$40,$80,$FF` on little-endian machines. `Color.ARGB` takes
  alpha first. `GetPixel`, `SetPixel` and `Clear` use the low 8, 16, 24 or 32
  bits of a raw pixel value. `GetPixelARGB` requires a registered `colorFrom`
  converter. Unsupported formats raise `EError`.
- For a 64-bit or 128-bit pixel, use `GetPixelAddress` and the format's
  component type. Packed sub-byte pixels and compressed blocks need a
  format-specific reader.
- Use `ScanLine(y)` or advance by `pitch` bytes. Padding can extend a
  row beyond its last pixel. `FlipVertical` moves the starting pointer
  and reverses the sign of the pitch. Pass the actual pitch for each
  image to a filter.
- A `TRawImage` subclass can require `Lock` before exposing its data.
  Check `NeedLock`, pair the lock with `Unlock` in `finally` and keep
  pointers within that scope.
- For compatible formats use `CopyPixelDataFrom` for a whole image or
  `ConvertLine` per row. A palette index, an alpha mask and a grayscale
  sample can all occupy one byte and require different treatment.

[Apus.FastGFX](../Apus.FastGFX.pas) provides software drawing and
resampling. For a half-size thumbnail of an even-sized ARGB image,
allocate a half-size destination and pass the **source** dimensions to
`DownSample2X`. Use `DownSample2X8` for a single 8-bit channel.

## Decode an existing image

1. Read a `ByteArray` and call `CheckImageFormat(bytes,info)` from
   [Apus.GfxFormats](../Apus.GfxFormats.pas). Reject `ifUnknown` and
   check dimension and memory limits before allocating. Header recognition
   alone cannot establish that the pixels are present.
2. Select a decoder. For TGA, start with a nil `TRawImage` and call
   `LoadTGA(bytes,image,true)` to allocate. The default `false` expects
   a destination. For PNG use `LoadPNG(bytes,image)`. Check the actual
   format of the result. Free the allocated image after processing.
3. For block-compressed DDS or PVR data use `ValidateImageData` to check
   the payload size. A compressed surface needs a suitable decoder or a
   compatible GPU before you can use it like a bitmap.

Codec support depends on the build. FPC has a PNG path through FPImage.
Delphi needs `LODEPNG` for PNG. The LodePNG path reduces 16-bit samples to
eight bits and can load grayscale as `ipfMono8`. WebP decoding requires
`WEBP` and its decoder library.

## Display and reuse

For a screen image, follow [images and textures](../../manual/ch21_resource_system.md)
for upload and resource lifetime. For text drawn repeatedly, the
[dynamic glyph cache](../Apus.GlyphCache.pas) allocates rectangles in
an atlas. `Find` looks up a glyph, `TryAlloc` can fail when space runs
out and `Keep` protects subsequent lookups from eviction until `Release`.
The caller supplies the pixel storage. See [text and DPI](../../manual/text_and_dpi.md) for engine font selection.
