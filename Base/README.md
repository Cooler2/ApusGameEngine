# Base library manual

**[Base API reference by system](foundation_api_ref.md)** · [Examples by task](#choose-a-unit) · [First program](#build-a-first-program) · [Units A–Z](#module-overview)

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
the [system index](foundation_api_ref.md#systems) to the declaring unit
for exact types and overloads.

## Choose a unit

| I want to… | Read | Start with |
|---|---|---|
| Run a simulation at a fixed rate or replay a session | [Values and time](manual/foundation.md#choose-a-clock) | `TStepClock`, `TRandom`, `CoreTime` |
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

If you know the unit name, jump to its entry below. To compare related
units, use the [API reference by system](foundation_api_ref.md#systems).
Each entry links to the Pascal declarations.

| Units A–Z | Open in the API reference |
|---|---|
| A–B | [ADPCM](foundation_api_ref.md#apusadpcm) · [Android](foundation_api_ref.md#apusandroid) · [AnimatedValues](foundation_api_ref.md#apusanimatedvalues) |
| C–F | [Classes](foundation_api_ref.md#apusclasses) · [Colors](foundation_api_ref.md#apuscolors) · [Compress](foundation_api_ref.md#apuscompress) · [Config](foundation_api_ref.md#apusconfig) · [Containers](foundation_api_ref.md#apuscontainers) · [ControlFiles](foundation_api_ref.md#apuscontrolfiles) · [Conv](foundation_api_ref.md#apusconv) · [Core](foundation_api_ref.md#apuscore) · [CPU](foundation_api_ref.md#apuscpu) · [Crypto](foundation_api_ref.md#apuscrypto) · [Database](foundation_api_ref.md#apusdatabase) · [EventMan](foundation_api_ref.md#apuseventman) · [FastGFX](foundation_api_ref.md#apusfastgfx) · [Files](foundation_api_ref.md#apusfiles) · [FreeTypeFont](foundation_api_ref.md#apusfreetypefont) |
| G–H | [GeoIP](foundation_api_ref.md#apusgeoip) · [Geom2D](foundation_api_ref.md#apusgeom2d) · [Geom3D](foundation_api_ref.md#apusgeom3d) · [GfxFilters](foundation_api_ref.md#apusgfxfilters) · [GfxFormats](foundation_api_ref.md#apusgfxformats) · [GlyphCache](foundation_api_ref.md#apusglyphcache) · [HashMaps](foundation_api_ref.md#apushashmaps) · [HtmlTree](foundation_api_ref.md#apushtmltree) · [HttpRequests](foundation_api_ref.md#apushttprequests) · [HttpServer](foundation_api_ref.md#apushttpserver) · [Huffman](foundation_api_ref.md#apushuffman) |
| I–P | [Images](foundation_api_ref.md#apusimages) · [Lib](foundation_api_ref.md#apuslib) · [Log](foundation_api_ref.md#apuslog) · [Logging](foundation_api_ref.md#apuslogging) · [LongMath](foundation_api_ref.md#apuslongmath) · [MemoryLeakUtils](foundation_api_ref.md#apusmemoryleakutils) · [Profiling](foundation_api_ref.md#apusprofiling) · [Publics](foundation_api_ref.md#apuspublics) |
| Q–S | [RegExpr](foundation_api_ref.md#apusregexpr) · [Regions](foundation_api_ref.md#apusregions) · [RSA](foundation_api_ref.md#apusrsa) · [SCGI](foundation_api_ref.md#apusscgi) · [Socket](foundation_api_ref.md#apussocket) · [Spatial](foundation_api_ref.md#apusspatial) · [StackTrace](foundation_api_ref.md#apusstacktrace) · [Strings](foundation_api_ref.md#apusstrings) |
| T–Z | [TCP](foundation_api_ref.md#apustcp) · [TextUtils](foundation_api_ref.md#apustextutils) · [Threads](foundation_api_ref.md#apusthreads) · [Translation](foundation_api_ref.md#apustranslation) · [Tweenings](foundation_api_ref.md#apustweenings) · [Types](foundation_api_ref.md#apustypes) · [UnicodeFont](foundation_api_ref.md#apusunicodefont) · [Utils](foundation_api_ref.md#apusutils) · [VertexLayout](foundation_api_ref.md#apusvertexlayout) · [WebSocket](foundation_api_ref.md#apuswebsocket) · [WorkPool](foundation_api_ref.md#apusworkpool) · [WSClient](foundation_api_ref.md#apuswsclient) |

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
| [extra](extra) | Third-party units and link-time dependencies |
| [bin](bin) | Runtime libraries for standalone programs |
| [tools](tools) | Small HTML tools for generating Pascal data |
