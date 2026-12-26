# Base library manual

Base is the Object Pascal foundation of [Apus Engine](../manual/README.md).
It provides the types and operations the engine uses to read data, work
with text and images, calculate geometry and schedule work. You can use
the same units in a Delphi or Free Pascal project with its own entry
point, UI and event loop.

A level editor and a game can share one file reader and the same
intersection tests. A build server can use them to check every level
without a display. Only the interactive programs need to decide how to
draw the level and respond to input.

**For coding agents** — read the opening pages of both this manual and the
[Apus Engine manual](../manual/README.md) before choosing an API. Use
Base for the data and algorithms. Check the engine chapters for the
lifetime of a window, texture or scene that uses the result. Follow
the linked units and tests for the exact contract in your checkout.

[Build a first program](#build-a-first-program) · [API quick reference](foundation_api_ref.md) · [All units](#module-overview) · [Tests](tests/README.md)

## Choose a unit

| I want to… | Read | Start with |
|---|---|---|
| Run a simulation at a fixed rate or replay a test | [Values and time](manual/foundation.md#choose-a-clock) | `TStepClock`, `TRandom`, `CoreTime` |
| Parse UTF-8 input or a list of options | [Text and conversion](manual/foundation.md#read-a-text-field) | `String8`, `UTF8`, `Conv`, `TNameValueList` |
| Collect samples, look up IDs or bound a queue | [Collections and ownership](manual/collections.md) | `TGrowArray<T>`, `THashMap<T>`, `TGenQueue<T>` |
| Write a binary format or parse a packet | [Buffers and compression](manual/storage.md) | `TWriteBuffer`, `TBuffer`, `RLE` |
| Load assets from disk or an archive | [File operations and providers](manual/storage.md#choose-the-file-operation) | `Files`, `Folder`, `IFileProvider` |
| Persist settings or expose a live parameter | [Settings and live values](manual/storage.md#settings-and-live-values) | `TConfig`, `PublishVar` |
| Select a line or an object under the cursor | [Geometry and picking](manual/geometry.md) | `TSegment2`, `TRay`, `TBBox3` |
| Animate a changing target | [Interpolation](manual/geometry.md#choose-how-a-value-moves) | `Lerp`, `TQuat.Slerp`, `TTweening` |
| Inspect, convert or filter images offline | [Images in CPU memory](manual/images.md) | `TBitmapImage`, `CheckImageFormat`, `HeightToNormalMap` |
| Process a batch, notify listeners or trace a delay | [Workers, signals and diagnostics](manual/runtime.md) | `TWorkPool`, `Thread.Start`, `Signal`, `Log` |
| Send requests, run a service or parse messages | [Networking](manual/networking.md) | `HTTPRequest`, `THttpServer`, `TWsClient`, `TWsParser` |

## Build a first program

Save this as `TextSize.dpr` beside the `Base` directory. The example
converts a wide string to UTF-8. It spells the final letter of “café”
as `#$00E9` to keep the Pascal source in ASCII.

```pascal
program TextSize;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.Strings;

var
  text:String8;
begin
  text:=UTF8.FromWide('caf'#$00E9);
  WriteLn(Length(text),' bytes, ',UTF8.CharCount(text),' code points');
end.
```

With Free Pascal, run these commands from the directory containing
`TextSize.dpr`. Use an empty output directory for each target.

```text
mkdir out
fpc -Mdelphi -Sa -FuBase -FuBase/extra -FUout -FEout TextSize.dpr
```

Run `.\out\TextSize.exe` in Windows PowerShell or `./out/TextSize` on
Linux. Expect `5 bytes, 4 code points`. The other complete programs in
this manual use the same search paths. Save each under the name following
`program` and substitute that filename in the command. On Unix with FPC,
put `cthreads` first for applications that use threads.

In Delphi, open the `.dpr` as a console project. Add `Base` and `Base\extra`
to the project's unit search path and build for your target. Preserve
the include files alongside the units. The example uses no engine
project, graphics context or runtime assets.

## Which units should I import?

- Import [Apus.Core](Apus.Core.pas) explicitly for shared types and
  primitives. Import the unit declaring each operation you use. This
  keeps a small tool's dependencies easy to inspect.
- [Apus.Lib](Apus.Lib.pas) groups commonly used aliases such as `TBuffer`,
  `Files`, `Log`, `TVec2` and `TVec3`. It brings in a wider set of units.
  Use `Apus.Core,Apus.Lib` when that set suits your application.
- Import [Apus.Strings](Apus.Strings.pas) directly in every unit that
  calls its record helpers. A type alias cannot bring a helper into scope.
- For an engine application keep its normal [project setup](../manual/projects.md).
  The same Base units are already on its search path.

### Primary string type

Use `String8` for UTF-8 text, `ByteArray` for binary payloads and an
explicit conversion at an API boundary that expects a wide string.
[Text examples](manual/foundation.md#read-a-text-field) explain indexing,
splitting, conversions and validation.

## Module overview

Each name opens the corresponding `Apus.*` source file. Start with the
`interface` for public types and overloads. Check the `implementation`
and the matching [test program](tests) for behavior at the boundaries.

| Area | Units | Purpose |
|---|---|---|
| Foundation | [Core](Apus.Core.pas), [Lib](Apus.Lib.pas), [Utils](Apus.Utils.pas) | Primitive types, clocks, random streams, low-level operations and common aliases |
| Data structures | [Types](Apus.Types.pas), [Containers](Apus.Containers.pas), [HashMaps](Apus.HashMaps.pas), [Classes](Apus.Classes.pas) | Buffers, name-value pairs, queues, growing arrays, indexes and named objects |
| Text | [Strings](Apus.Strings.pas), [Conv](Apus.Conv.pas), [TextUtils](Apus.TextUtils.pas), [RegExpr](Apus.RegExpr.pas), [HtmlTree](Apus.HtmlTree.pas), [Translation](Apus.Translation.pas) | UTF-8, numeric conversion, word processing, patterns, HTML and localization |
| Storage | [Files](Apus.Files.pas), [Config](Apus.Config.pas), [ControlFiles](Apus.ControlFiles.pas), [Publics](Apus.Publics.pas) | File providers, CTL3 documents, older CTL2 files and published variables |
| Binary data | [Compress](Apus.Compress.pas), [Huffman](Apus.Huffman.pas), [ADPCM](Apus.ADPCM.pas) | Run-length and dictionary compression, patches, Huffman coding and audio data |
| Geometry | [Geom2D](Apus.Geom2D.pas), [Geom3D](Apus.Geom3D.pas), [Spatial](Apus.Spatial.pas), [VertexLayout](Apus.VertexLayout.pas) | Coordinates, transforms, intersection tests, bounds and vertex attributes |
| Motion | [Tweenings](Apus.Tweenings.pas), [AnimatedValues](Apus.AnimatedValues.pas) | Time-dependent values and easing |
| Images | [Colors](Apus.Colors.pas), [Images](Apus.Images.pas), [GfxFormats](Apus.GfxFormats.pas), [FastGFX](Apus.FastGFX.pas), [GfxFilters](Apus.GfxFilters.pas), [Regions](Apus.Regions.pas) | Color arithmetic, pixel storage, codecs, software drawing, filters and shape tests |
| Fonts | [UnicodeFont](Apus.UnicodeFont.pas), [FreeTypeFont](Apus.FreeTypeFont.pas), [GlyphCache](Apus.GlyphCache.pas) | Font access, glyph rendering and atlas allocation |
| Concurrency | [Threads](Apus.Threads.pas), [WorkPool](Apus.WorkPool.pas), [EventMan](Apus.EventMan.pas) | Worker lifetimes, synchronization, task scheduling and signal delivery |
| Networking | [Socket](Apus.Socket.pas), [TCP](Apus.TCP.pas), [HttpRequests](Apus.HttpRequests.pas), [HttpServer](Apus.HttpServer.pas), [WebSocket](Apus.WebSocket.pas), [WSClient](Apus.WSClient.pas) | Datagrams, streams, HTTP and WebSocket sessions |
| Server utilities | [SCGI](Apus.SCGI.pas), [GeoIP](Apus.GeoIP.pas), [Database](Apus.Database.pas), [Logging](Apus.Logging.pas) | Gateway protocol, IP lookup, MySQL and rotating logs |
| Diagnostics | [Log](Apus.Log.pas), [Profiling](Apus.Profiling.pas), [StackTrace](Apus.StackTrace.pas), [MemoryLeakUtils](Apus.MemoryLeakUtils.pas) | Application logs, sampling, stack traces and allocation diagnostics |
| Platform | [CPU](Apus.CPU.pas), [Android](Apus.Android.pas) | Processor features and Android integration |
| Specialized calculations | [LongMath](Apus.LongMath.pas), [Crypto](Apus.Crypto.pas), [RSA](Apus.RSA.pas) | Large integers and cryptographic routines |

For raw UDP use `Apus.Socket`. The older `UDPSocket2` belongs to the
legacy network code. The [engine networking chapter](../manual/networking.md)
covers the higher-level connection and message API.

## Compatibility

The library targets Delphi and Free Pascal. Check the platform and
compiler conditionals of the selected units. For example, the sampling
profiler uses Windows APIs, the MySQL interface needs a database client
and some [image codecs](manual/images.md#decode-an-existing-image) depend
on build flags and native libraries. Look at both `uses` clauses before
deciding which files a standalone program needs to ship.

## Directory structure

| Location | Use |
|---|---|
| `Apus.*.pas` and `*.inc` | Library sources and shared compiler settings |
| [manual](manual) | Task guides and standalone programs |
| [tests](tests/README.md) | Tests and benchmarks. From that directory run `test.bat Types` on Windows or `./test.sh Types` on Linux to check the buffer examples. |
| [extra](extra) | Third-party units and link-time dependencies |
| [bin](bin) | Runtime libraries for tools and tests |
| [tools](tools) | Small HTML tools for generating Pascal data |
