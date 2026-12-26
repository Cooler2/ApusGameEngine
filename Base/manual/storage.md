# Buffers, files and settings

[Base manual](../README.md) · [Collections](collections.md) · [Geometry](geometry.md)

A format reader can take a `TBuffer` and know nothing about the origin
of its bytes. Feed it a file in a converter, a block in an asset pack or
a few deliberately truncated bytes in a test. Keep the owner of the
bytes alive for the entire read.

## Write and read a small file

Run this program in a writable scratch directory. It creates or replaces
`sample.bin` in the working directory and prints `7 north`.

```pascal
program BinaryRecord;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.Types,Apus.Files;

var
  writer:TWriteBuffer;
  view,reader:TBuffer;
  bytes:ByteArray;
  id:cardinal;
  labelText:String8;
begin
  writer:=TWriteBuffer.Init(64);
  writer.WriteUInt(7);
  writer.WriteStr('north');
  view:=writer.AsBuffer;
  Files.Save('sample.bin',view.data,view.size);

  bytes:=Files.LoadAsBytes('sample.bin');
  reader:=TBuffer.CreateFrom(bytes);
  id:=reader.ReadUInt;
  labelText:=reader.ReadString;
  WriteLn(id,' ',labelText);
end.
```

[Apus.Types](../Apus.Types.pas) gives the writer a growable byte array.
The initial 64 bytes are a capacity estimate. `AsBuffer` exposes the
prefix ending at `position`. Take the view after the last write and use
the pointer and size overload of `Files.Save`. The overload accepting a
`TBuffer` alone has an empty implementation.

A `TBuffer` is a borrowed view with its own cursor. Neither a copy nor a
slice keeps the bytes alive. In particular, assigning a view of the
temporary result of `LoadAsBytes` would leave the reader without an owner.
Retain `bytes` as above. Treat a resize, reset or release of the source as
the end of the view's lifetime.

## Design a reader

- Pair `WriteUInt` with `ReadUInt` for a little-endian 32-bit unsigned
  value. `WriteFlex` and `ReadFlex` encode an unsigned integer in one to
  five bytes. `WriteStr` prefixes the UTF-8 bytes with their flex length.
- For a nested block, check the declared length and pass
  `reader.Slice(blockSize,true)` to the block parser. It gets its own
  bounds. The parent moves past the block. The one-argument form leaves
  the parent in place.
- Check counts against your format limits and call
  `reader.Need(int64(count)*itemSize)` before allocating an array. A
  successful bounds check says nothing about supported versions or valid
  identifiers. Check `BytesLeft` if trailing data would be an error.
- Catch `EBufferOverrun` at the record or file boundary. Truncated reads,
  invalid seeks and overflowing flex integers can raise it even in a
  release build. Discard a partially decoded record. See
  [buffer tests](../tests/TestTypes.dpr).

For repeated bytes such as masks, try `RLE.Pack` and `RLE.Unpack` from
[Apus.Compress](../Apus.Compress.pas). `LZ.Compress` handles repeated
sequences in text-like data. Its `String8` result contains binary data.
Store it byte for byte. `Patch.Create` compares two equal-sized blocks
and `Patch.Apply` updates a copy of the original in place. Keep the base
version with the patch and measure on real data before choosing a codec.
See [round trips](../tests/TestCompress.dpr).

## Choose the file operation

| Task | [Apus.Files](../Apus.Files.pas) |
|---|---|
| Read a small UTF-8 file | `Files.LoadAsString` strips a leading UTF-8 BOM when reading from offset zero. `Files.Save(name,text,false)` omits the automatic BOM. |
| Read a prefix or range | `Files.LoadAsBytes(name,numBytes,startFrom)` can return fewer bytes at EOF. A zero count requests the remainder. |
| Stream large data | Use `Files.OpenRead` and `Files.Read` in a loop. Check the returned count. `Files.ReadBytes` requires an exact count. Close the handle with `Files.Close` in `finally`. |
| Update, replace or append | `Open` starts at offset zero and preserves existing contents, `OpenNew` truncates and `OpenAppend` starts at the end. |
| Find and name assets | `Folder.ListFiles(path,mask,recursive)`, `Files.GetDir`, `GetName`, `GetExt` and `ChangeExt` operate on UTF-8 names. Include the dot in a new extension. |

The default OS provider supports ordinary reads and writes. It leaves
`Map` and `UnMap` unimplemented. Use block reads for large files.

### Add an archive or overlay

Keep the previous `IFileProvider` from `Files.GetProvider`. Give it to
your provider as a fallback and install yours with `Files.SetProvider`.
This replaces a process-wide reference. A read-only archive can implement
`OpenRead` for its own names and delegate writes to the previous provider.
Forward handle operations to the provider that opened the handle. Install
the chain before starting workers and restore it after closing the handles.

When `tile.png` and `tile.jpg` represent the same asset, `Files.SelectFile`
returns the winning index or -1. By default the newest file wins, with
earlier entries winning ties. Implement `IFileSelector` on the outermost
provider to give layer priority precedence over timestamps. Delegate a
miss with `Files.SelectFile(names,next)`. See [file tests](../tests/TestFiles.dpr).

## Settings and live values

Use [Apus.Config](../Apus.Config.pas) when the application owns a
settings document. This example remembers a launch count in
`launches.ctl` in the working directory. Run it twice in a scratch
directory to see 1 and then 2.

```pascal
program LaunchCount;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.Config;

var
  cfg:TConfig;
  launches:int64;
begin
  cfg:=TConfig.Create('launches.ctl',true);
  try
    if cfg.LoadError<>'' then
      WriteLn(cfg.LoadError)
    else begin
      launches:=cfg.Root.Int('usage.launches',0)+1;
      cfg.Root.SetInt('usage.launches',launches);
      if cfg.Save then WriteLn(launches)
        else WriteLn('Could not save settings');
    end;
  finally
    cfg.Free;
  end;
end.
```

The second constructor argument makes a missing file optional. A syntax
error still sets `LoadError`. On an initial load failure,
reads give defaults and `Save` leaves the broken file untouched. For a live editor,
`ReloadIfChanged` keeps the previous valid content after a failed reload.
Obtain fresh node handles after a successful reload. The
[CTL3 guide](../../manual/config_files.md) covers includes, defaults,
format compatibility and preservation of comments.

Use [Apus.Publics](../Apus.Publics.pas) for live inspection or expressions.
`PublishVar(@radius,'Radius',TVarTypeSingle).Changed(@dirty)` connects a
`single` and a Boolean flag. `SetPublicValue` marks the flag so the owner
can rebuild dependent data and clear it. `EvalFloat('Radius*2')` reads
the current value. Keep both addresses stable, call `UnpublishVar(@radius)`
before releasing the storage and account for descriptions surviving
unpublication when reusing names. See [public variable tests](../tests/TestPublics.dpr)
and [configuration tests](../tests/TestConfig.dpr).
