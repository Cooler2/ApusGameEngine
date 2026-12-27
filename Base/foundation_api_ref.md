# Base API reference

[Base manual](README.md) · [Examples by task](README.md#choose-a-unit) · [Engine API by task](../manual/using_the_engine.md#2-units-and-examples)

## Systems

Choose a system or jump straight to a unit. If you know a name such as
`TBuffer`, `UTF8` or `HeightToNormalMap`, search this page for it.
Each entry links to the Pascal unit. Its `interface` section gives the
exact signatures, overloads, default values and compiler conditions.

| System | Units in this reference |
|---|---|
| [Core types, memory and time](#core-types-memory-and-time) | [Core](#apuscore) · [Lib](#apuslib) · [Utils](#apusutils) |
| [Strings and conversion](#strings-and-conversion) | [Strings](#apusstrings) · [Conv](#apusconv) · [TextUtils](#apustextutils) · [RegExpr](#apusregexpr) · [HtmlTree](#apushtmltree) · [Translation](#apustranslation) |
| [Data structures and binary buffers](#data-structures-and-binary-buffers) | [Types](#apustypes) · [Containers](#apuscontainers) · [HashMaps](#apushashmaps) · [Classes](#apusclasses) |
| [Files and configuration](#files-and-configuration) | [Files](#apusfiles) · [Config](#apusconfig) · [ControlFiles](#apuscontrolfiles) · [Publics](#apuspublics) |
| [Compression and audio data](#compression-and-audio-data) | [Compress](#apuscompress) · [Huffman](#apushuffman) · [ADPCM](#apusadpcm) |
| [Geometry and motion](#geometry-and-motion) | [Geom2D](#apusgeom2d) · [Geom3D](#apusgeom3d) · [Spatial](#apusspatial) · [VertexLayout](#apusvertexlayout) · [Tweenings](#apustweenings) · [AnimatedValues](#apusanimatedvalues) |
| [Images and software drawing](#images-and-software-drawing) | [Colors](#apuscolors) · [Images](#apusimages) · [GfxFormats](#apusgfxformats) · [FastGFX](#apusfastgfx) · [GfxFilters](#apusgfxfilters) · [Regions](#apusregions) |
| [Fonts and glyphs](#fonts-and-glyphs) | [UnicodeFont](#apusunicodefont) · [FreeTypeFont](#apusfreetypefont) · [GlyphCache](#apusglyphcache) |
| [Multithreading and events](#multithreading-and-events) | [Threads](#apusthreads) · [WorkPool](#apusworkpool) · [EventMan](#apuseventman) |
| [Networking](#networking) | [Socket](#apussocket) · [TCP](#apustcp) · [HttpRequests](#apushttprequests) · [HttpServer](#apushttpserver) · [WebSocket](#apuswebsocket) · [WSClient](#apuswsclient) · [GeoIP](#apusgeoip) |
| [Server applications](#server-applications) | [Database](#apusdatabase) · [SCGI](#apusscgi) |
| [Logging and diagnostics](#logging-and-diagnostics) | [Log](#apuslog) · [Logging](#apuslogging) · [Profiling](#apusprofiling) · [StackTrace](#apusstacktrace) · [MemoryLeakUtils](#apusmemoryleakutils) |
| [Platform integration](#platform-integration) | [CPU](#apuscpu) · [Android](#apusandroid) |
| [Specialized arithmetic and cryptography](#specialized-arithmetic-and-cryptography) | [LongMath](#apuslongmath) · [Crypto](#apuscrypto) · [RSA](#apusrsa) |

## Core types, memory and time

### Apus.Core

[Apus.Core.pas](Apus.Core.pas) · [Time and simulation](manual/foundation.md#choose-a-clock) · [Systems](#systems)

| Scope | Operations | Usage |
|---|---|---|
| Text and arrays | `String8`, `String16`, `String32`, `Char8`, `Char16`, `Char32`, `Strings8`, `Strings16`, `Strings32`, `Strings`, `ShortStr` | UTF-8 is the engine's default. Import [Apus.Strings](#apusstrings) for helpers. |
| Numeric arrays | `ByteArray`, `WordArray`, `IntArray`, `UIntArray`, `SingleArray`, `FloatArray`, `PointerArray`, `VariantArray`, `TObjectArray` | `IntArrayHelper` adds `IndexOf`, `Contains`, `Add`, `Remove`. `FloatArray` contains doubles. |
| Memory views | `PByteRow`, `PWordRow`, `PIntRow`, `PCardinalRow`, `PSingleRow`, `m128`, `half` | Row pointers use zero-based indices. `half` converts to and from `single`. |
| Scalars | `Min`, `Max`, `Ratio`, `Clamp`, `Sat`, `Lerp`, `LerpC`, `Wrap`, `WrapSigned`, `Approach`, `FRound`, `PRound`, `SRound`, `DivFloor` | `Sat` clamps to 0…1. `LerpC` clamps the interpolation factor. `WrapSigned` gives a shortest signed difference for periodic values. |
| Sizing and alignment | `Pow2`, `NextPow2`, `Log2i`, `AlignUp`, `AlignDown`, `IsAligned`, `PtrInside` | `Pow2(e)` computes two to the power `e`. `NextPow2(v)` rounds up. Use a power of two for alignment. |
| Other helpers | `Swap`, `IfThen`, `Toggle`, `IsNaN`, `HasValue`, `TPoint`, `TRect`, `TSize`, `TProcedure`, `TObjProcedure` | Qualify common names with `Apus.Core` when another unit defines them too. |
| `Mem` | `Clear`, `IsZero`, `Copy`, `Equal`, `Shift`, `Fill`, `FillW`, `FillD`, `FillQ`, `FillF` | `Copy(src,dst,bytes)` handles plain data. Use assignment for managed records. Typed fills count elements. |
| `Bits` | `HasAll`, `HasAny`, `SetFlag`, `Clear`, `Modify`, `Get`, `SetBit`, `GetBits`, `SetBits`, `Pack`, `PackW`, `GetByte`, `GetWord`, `SwapWords` | Flag routines take masks. Bit indices start at the least significant bit. |
| `Sort` | `ByInt`, `ByFloat`, `ByDouble`, `ByStr` | Specify the record size, count and byte offset of the key. `ByStr` expects a `String8` field. |
| `Time` or `CoreTime` | `Now`, `UTC`, `Stamp`, `Ticks`, `TicksUs`, `TicksSec`, `Sleep` | Use wall time for dates and monotonic ticks for intervals. `Ticks` and `Sleep` use milliseconds. |
| `Timer` | `Start(t)`, `Get(t)` | Use an `int64` per measurement. The result is in seconds. |
| `TStepClock` | `Init`, `Tick`, `Advance`, `Reset`, `StepTime`, `Alpha` | `Advance` takes elapsed microseconds. `Tick` measures them. `StepTime` is in seconds. |
| `TRandom` | `Init`, `InitUnique`, `Next`, `Int`, `Range`, `Float`, `Chance`, `Round`, `Sum`, `Normal`, `Exp` | Keep state per worker. `Int(n)` excludes `n`, `Range(lo,hi)` includes `hi`. |
| `Env` | `ExeName`, `ParamCount`, `ParamStr`, `GetVar` | UTF-8 process arguments start at 1. Index 0 gives the executable path. |
| Storage roots | `SetupStorageDirs`, `BaseDir`, `AppDataDir`, `LogDir`, `TempDir`, `bundleMode` | The paths include trailing separators. `SetupStorageDirs` computes names. Use [Folder.Create](#apusfiles) to create directories. |
| `Atomic` | `Inc`, `Dec`, `Add`, `Sub`, `Exchange`, `CmpExchange`, `Load`, `Store`, `Fence` | Use naturally aligned targets. Arithmetic returns the new value, exchanges the previous value. |
| Thread primitives | `TThreadIdent`, `GetCurrentThreadID`, `SpinLock`, `SpinUnlock`, `MemoryBarrier` | For shared structures and blocking waits see [Apus.Threads](#apusthreads). |
| Errors | `EBaseException.Address`, `EWarning`, `EError`, `EFatalError`, `ExceptionMsg`, `GetLastErrorCode`, `GetLastErrorDesc`, `NotImplemented`, `NotSupported` | Preserve the OS error code before doing more work. |
| Diagnostics | `Stack.Caller`, `Stack.Trace`, `IsDebuggerPresent`, `SystemMessage`, `DebugMsg`, `systemMessageFlags`, `onSystemMessage` | For ongoing application logging see [Apus.Log](#apuslog). |

### Apus.Lib

[Apus.Lib.pas](Apus.Lib.pas) · [Time and simulation](manual/foundation.md#choose-a-clock) · [Systems](#systems)

Convenience aliases for common names from several units. Use `Apus.Core,Apus.Lib` in a project that needs the group. Import `Apus.Strings` separately for record helpers.

- Data and objects — `TIntRange`, `TFloatRange`, `TNameValue`, `TNameValueList`, `TBuffer`, `TWriteBuffer`, `TObjectEx`, `TNamedObject`, `TNamedObjectClass`, `TNamedObjects`, `TObjectList`, `TObjectQueue`, `TObjectMap`, `TObjectHash`, `PObjectHash`, `THash`, `TSimpleHash`, `TVarHash`.
- Services — `Conv`, `UTF8`, `Files`, `Folder`, `TFileInfo`, `Log`, `Exception`, `Thread`, `TLock`, `TRWLock`, `TRWLockD`, `TLightweightEvent`, `TScopedLock` (Delphi).
- Graphics and motion — `TVec2`, `TRect2`, `TMat2`, `TMat32`, `TVec3`, `TVec4`, `TQuat`, `TMat3`, `TMat4`, `Color`, `TARGBColor`, `PARGBColor`, `InvalidColor`, `TSplineFunc`, `TAnimatedValue`, `PAnimatedValue`.

### Apus.Utils

[Apus.Utils.pas](Apus.Utils.pas) · [Time and simulation](manual/foundation.md#choose-a-clock) · [Systems](#systems)

- Options and dates — `HasParam(name)` checks a whole argument. `GetParam(name)` reads `name=value`. `ParseDate`, `GetDateFromStr` and `ParseTime` accept a fallback.
- Encoding and types — `UnicodeTo`, `UnicodeFrom`, `TTextEncoding` and `GetEnumNameSafe`. Use [UTF8](#apusstrings) when both sides agree on Unicode.
- Curves — `Spline`, `Spline0`, `Spline1`, `Spline2`, `Spline2rev`, `TSplineFunc`. The `splines` record (`TSplines`) provides `linear`, `easeIn`, `easeOut`, `easeInOut`, `easierIn`, `easierOut`, `easierInOut` and `bounce` for [tweening](#apustweenings).

## Strings and conversion

### Apus.Strings

[Apus.Strings.pas](Apus.Strings.pas) · [Text and conversion](manual/foundation.md#read-a-text-field) · [Systems](#systems)

Import this unit at the call site for the helpers. `String8` uses one-based byte positions. `String32` is a zero-based array of code points.

| Scope | Operations | Usage |
|---|---|---|
| `UTF8` | `IsValid`, `HasBOM`, `CharCount`, `Decode`, `Encode`, `ToWide`, `FromWide`, `ToUpper`, `ToLower`, `Format` | `Decode` yields `String32`. `CharCount` counts code points, which can differ from both bytes and displayed glyphs. |
| `String8Helper` search | `Length`, `IsEmpty`, `AnsiCharAt`, `LastAnsiChar`, `Substr`, `Left`, `Right`, `IndexOf`, `LastIndexOf`, `Contains`, `StartsWith`, `EndsWith`, `Compare`, `Same`, `CountChar` | `IndexOf` returns zero on a miss or an empty pattern. Its case-insensitive search folds ASCII. |
| Editing | `ToUpper`, `ToLower`, `Trim`, `TrimLeft`, `TrimRight`, `PadLeft`, `PadRight`, `Insert`, `Remove`, `Replace`, `ReplaceAll`, `Append`, `Reverse`, `Duplicate`, `Printable`, `Extract` | For arbitrary Unicode boundaries decode first. |
| Fields and escapes | `Split`, `SplitLines`, `SplitOutsideQuotes`, `SplitEscaped`, `Join`, `Quote`, `Unquote`, `Escape`, `Unescape`, `UrlEncode`, `UrlDecode`, `HtmlEscape`, `HtmlUnescape` | `SplitOutsideQuotes` keeps the quotes and spaces. `SplitEscaped` consumes escape characters. |
| Numeric helpers | `ToInteger`, `ToInt64`, `ToDouble`, `ToBoolean` | See [Conv](#apusconv) for defaults, formatting and wire encodings. |
| `String32Helper` | `CharAt`, `TryAnsiChar`, `AnsiChar`, `FirstChar`, `LastChar`, `Substring`, `Equals` and search, trim, split and case operations | `IndexOf` returns -1 on a miss or an empty pattern. Zero is a valid match here. |
| `Strings8Helper`, `Strings32Helper` | `Length`, `IsEmpty`, `IndexOf`, `Contains`, `Add`, `Insert`, `Delete`, `Remove`, `Clear`, `Join` | `Strings8Helper` also has `JoinEscaped` and `Sort`. |
| `TStringsReader` | `NextInt`, `NextStr`, `Empty`, `Int` | Assign `values` and start `index` at zero. `Int(idx)` leaves the cursor in place. |
| Free functions | `Str8`, `Str16`, `Str32`, `FastHash`, `StrHash`, `VarRecToStr` | Convert at API boundaries. Keep equality rules consistent with hashing. |

### Apus.Conv

[Apus.Conv.pas](Apus.Conv.pas) · [Text and conversion](manual/foundation.md#read-a-text-field) · [Systems](#systems)

All functions below belong to `Conv`.

- Parse with `ToInt`, `HexToInt`, `ToFloat`, `ToBool` and `ToIp`. `ToInt(text,fallback)` can collect digits across separators. Validate strict fields separately.
- Format with `ToStr`, `ToHex`, `BoolToStr`, `FormatInt`, `FormatMoney`, `FormatSize`, `TimeToStr` and `FormatIp`. For file formats, `ToStr(value,maxDec,minDec,'.')` fixes the decimal point.
- Encode or inspect bytes with `EncodeHex`, `DecodeHex`, `HexDump`, `DecDump`, `ToBase64` and `FromBase64`. Standard Base64 output uses `+`, `/` and padding. Allow `Length(text)*3 div 4` bytes for decoding. The decoder accepts missing padding and treats unknown characters as zero.

### Apus.TextUtils

[Apus.TextUtils.pas](Apus.TextUtils.pas) · [Text and conversion](manual/foundation.md#read-a-text-field) · [Systems](#systems)

`ExtractPlainText` strips HTML tags. `SplitToWords` collects unique words and `IsWordChar` classifies a wide character. `GetWordsDistance` and `GetMaxSubsequence` compare short words (up to 63 characters). The latter returns indices in the first word. `ParseJSON` handles simple pairs as a [THash](#apushashmaps). See [Config](#apusconfig) for hierarchical data.

### Apus.RegExpr

[Apus.RegExpr.pas](Apus.RegExpr.pas) · [Text and conversion](manual/foundation.md#read-a-text-field) · [Systems](#systems)

`REMatch(input,re,flags)` and `REReplace(input,re,replacement,flags)` wrap `RegExpr` from `extra`. After a successful capture, read `reMatches`, `reMatchPos` and `reMatchLen` at indices 1…9 on the same thread before the next match.

### Apus.HtmlTree

[Apus.HtmlTree.pas](Apus.HtmlTree.pas) · [Text and conversion](manual/foundation.md#read-a-text-field) · [Systems](#systems)

`ParseHTML` returns a `THtmlElement`. Free the root to release its children. The node family includes `THtmlNode`, `THtmlText`, `THtmlComment` and `THtmlForeignContent`.

- Navigate with `Depth`, `GetElement`, `ChildElementCount`, `GetChildElement`, `ChildElements`, `ParentalIndex`, `Visit` and `VisitElements`. Edit with `AddChild` and `RemoveChild`.
- Inspect with `GetAttribute`, `HasAttribute`, `AttributeContains`, `InnerText`, `InnerHtml`, `OuterHtml` and `PrintTree`. `DecodeHTMLString` resolves entities.
- Element rules use `IsVoid`, `IsBlock`, `IsRawtext`, `IsForeign`, `CanContain`, `AddCustomRule` and `ClearCustomRules`.

### Apus.Translation

[Apus.Translation.pas](Apus.Translation.pas) · [Text and conversion](manual/foundation.md#read-a-text-field) · [Systems](#systems)

Load a UTF-8 dictionary with `LoadDictionary` or register pairs with `AddTranslationRule(source,destination,ruleset)`. Rules run in order. Select a rule set in `Translate` or `Translate8`. The latter uses `defaultEncoding` when the encoding is unknown. `languageID` identifies the loaded language.

## Data structures and binary buffers

### Apus.Types

[Apus.Types.pas](Apus.Types.pas) · [Binary records](manual/storage.md#write-and-read-a-small-file) · [Systems](#systems)

| Type | Operations | Usage |
|---|---|---|
| `TIntRange`, `TFloatRange` | `Init`, `Width`, `Rand` | Width is the difference of the bounds. Integer random selection includes both ends. |
| `TArray<T>` | `Add`, `Insert`, `Remove`, `Find`, `Contains`, `Last`, `IsEmpty`, `Count`, `Pop` | Qualify with `Apus.Types` to distinguish it from the RTL array. `Remove` preserves order by default. |
| `TNameValue` | `Init`, `InitFrom`, `Named`, `GetInt`, `GetFloat`, `GetDate`, `GetBool`, `Join` | `InitFrom` splits and trims a pair. |
| `TNameValueList` | `Init`, `Load`, `Item`, `HasName`, `Find`, `Count`, `Add`, `Save` | Assign the constructor result or call `Load` in place. A missing name returns an empty value. Use `HasName` to tell it apart from a present empty value. |
| `TBuffer` | `Create`, `CreateFrom`, `Read`, `ReadByte`, `ReadBool`, `ReadWord`, `ReadInt`, `ReadUInt`, `ReadFloat`, `ReadDouble`, `ReadString`, `ReadFlex` | A borrowed view. Keep the source alive and stable. Fixed-width numeric values are little-endian. |
| Reader position | `Slice`, `Skip`, `Seek`, `Need`, `BytesLeft`, `CurrentPos` | `Slice(n,true)` advances the parent cursor. Use `Need` before allocating from a count. Short reads raise `EBufferOverrun`. |
| `TWriteBuffer` | `Init`, `Reset`, `Seek`, `Skip`, `Write`, `WriteByte`, `WriteBool`, `WriteWord`, `WriteInt`, `WriteUInt`, `WriteFloat`, `WriteDouble`, `WriteFlex`, `WriteStr`, `AsBuffer` | `WriteStr` writes a flex length and UTF-8 bytes for `ReadString`. `AsBuffer` exposes the prefix ending at `position`. Take the view after the last write. |
| `TBitStream` | `Init`, `Put`, `Get`, `SetBit`, `GetBit`, `SizeInBytes` | Counts are in bits. `Put` takes up to 32 bits from a cardinal or a block from caller storage. `Get` raises `EBufferOverrun` if the request exceeds the remaining bits. |

### Apus.Containers

[Apus.Containers.pas](Apus.Containers.pas) · [Choosing a collection](manual/collections.md) · [Systems](#systems)

| Type | Operations | Usage |
|---|---|---|
| `TGrowArray<T>` | `Reserve`, `SetCount`, `Add`, `Get`, `ItemPtr`, `Last`, `Pop`, `Count`, `Capacity`, `IsEmpty`, `Clear` | Use for repeated appends. Growth invalidates pointers. `Clear` retains storage. Copying the record shares storage but copies the counters. |
| `TGenQueue<T>`, `TQueue` | `Init`, `Add`, `Get`, `Empty`, `Count`, `Clear` | The ring reserves one slot. Pass 65 for 64 items. Check the result of `Get(item)` directly. `TGenQueue<T>` drops managed references on dequeue and clear. `TQueue` carries `TDataItem`. |
| `TPriorityQueue` | `Init`, `Add`, `Get`, `WaitFor`, `IsEmpty`, `UpdatePriorities` | Priorities are in `TDataItem.value`. Recompute with `TPriorityFunc`. For automatic execution see [WorkPool](#apusworkpool). |
| `TObjectList` | `Add`, `Remove`, `RemoveFirst`, `Get`, `GetAll`, `Clear`, `FreeAll` | `Get` returns nil outside the live range. `Remove(obj)` can reorder the list. `FreeAll` and `Clear(true)` destroy the objects. Avoid duplicate owning references. |
| `THeap` | `Create`, `Put`, `Get`, `ClearAndDestroy` | Compare `TBaseItem` descendants (`TIntItem`, `TFloatItem`, `TStrItem`) via `Compare`. When full, `Put` sets `lastError=esOverflow` and leaves the rejected item with the caller. Ordinary destruction leaves elements to the caller. |
| `TGenericTree` | `Create`, `AddChild`, `InsertChild`, `GetParent`, `GetIndex`, `GetChildrenCount`, `GetChild`, `Traverse` | Choose ownership and ordering at creation. `TTreeIterator` receives a node. Read its `data` for the payload. `TTree` and `TTreeItem` are unfinished alternatives. |

### Apus.HashMaps

[Apus.HashMaps.pas](Apus.HashMaps.pas) · [Choosing a collection](manual/collections.md) · [Systems](#systems)

- `THashMap<T>` indexes by nonempty `String8` with ASCII case folding. `THashMapNum<T>` uses `int64` keys. Both provide `Init`, `Put`, `Get`, `GetDef`, `HasKey`, `Remove`, `Clear`. Call `Init` before sharing a map between threads. Use the Boolean from `Get` when a stored zero is meaningful. Synchronize compound updates yourself.
- `THash` stores variants. `Init(true)` allows multiple values. Use `Put`, `Get`, `GetAll`, `GetNext`, `AllKeys`, `SortKeys`, `HasKey`, `Remove`. Each instance has one cursor. A new `Get` replaces it even on a miss. Keep other readers out during a `Get` / `GetNext` sequence or `GetAll`. [Database](#apusdatabase) uses this type for query results.
- `TSimpleHash` stores integer pairs. Start with `Init`. `Increment` is atomic even on first insertion. `count` is the upper bound for scanning `keys[0..count-1]`, including holes. `LiveCount` subtracts the holes by walking the free list. `Clear`, `Put`, `Get`, `HasValue`, `Remove`, `RemoveValue` cover ordinary operations.
- `TObjectHash` looks inside [named objects](#apusclasses) for their keys. `Init`, `Put`, `Get`, `Remove`, `ListKeys`, `ListObjects`, `Clear` manage the index. Keep the objects alive while registered.
- Older code can use `TStrHash` (`CreateSize`, `FirstKey`, `NextKey`, `GetKeys`, `GetValues`), `TSimpleHashS` or `TVarHash`. These are deprecated. `TStrHash` retains addresses of external string variables.

### Apus.Classes

[Apus.Classes.pas](Apus.Classes.pas) · [Choosing a collection](manual/collections.md) · [Systems](#systems)

`TObjectEx` adds `Hash`, `SetClassAttribute` and `GetClassAttribute`. Class attributes can be inherited. `TNamedObject` adds `name`, `FindByName` and `ObjInfo`. A class that supports lookup supplies its own [TObjectHash](#apushashmaps) by overriding `ClassHash`. Calling `FindByName` on an untracked class raises `EWarning`. Use `TNamedObjectClass` for a class reference and `TNamedObjects` for an array of instances.

## Files and configuration

### Apus.Files

[Apus.Files.pas](Apus.Files.pas) · [File operations](manual/storage.md#choose-the-file-operation) · [Systems](#systems)

| Scope | Operations | Usage |
|---|---|---|
| `Files` metadata and paths | `Exists`, `GetFileInfo`, `SafeName`, `FixName`, `AddFixNameRule`, `IsPathRelative`, `GetFullName`, `GetPath`, `GetDir`, `GetName`, `GetExt`, `ChangeExt`, `MatchMask`, `WaitFor` | `GetPath` includes the trailing separator. `GetDir` normally omits it. Extensions include the dot. Use [storage roots](#apuscore) for packaged apps. |
| Whole files and ranges | `LoadAsBytes`, `LoadAsString`, `Save`, `ReadBlock`, `WriteBlock`, `CopyFile`, `MakeBakFile`, `Rename`, `Delete` | Text saves add a BOM by default. `Save` writes a whole [TBuffer](#apustypes) regardless of its cursor. Pass a slice for a subrange. |
| Streaming | `OpenRead`, `Open`, `OpenNew`, `OpenAppend`, `Read`, `ReadBytes`, `Write`, `Seek`, `Position`, `FileSize`, `SetSize`, `Close` | `OpenNew` truncates. `Read` returns the count, `ReadBytes` requires an exact count. Close in `finally`. |
| `TFileHandle` | `Init`, `Raw`, `Read`, `Write`, `ReadMem`, `WriteMem`, `Seek`, `Close` | `ReadMem` and `WriteMem` take pointers. Copying the handle does not open a second file. |
| `Folder` | `Exists`, `Create`, `Writable`, `Delete`, `Copy`, `Move`, `Find`, `ListFiles`, `ListItems`, `ListFolders`, `Roots` | `Delete` is recursive. `ListFiles` gives names. `ListItems` returns `TFolderItems` with `TFolderItem.name`, `hidden` and `TFileInfo`. |
| `IFileProvider` | `Files.GetProvider`, `Files.SetProvider`, provider methods for `FileExists`, metadata, listing, handles, `Map` and `UnMap` | Installation replaces the process-wide provider. Retain the previous one for fallback. The OS provider leaves mapping unimplemented. |
| `IFileSelector` | `Files.SelectFile`, `Files.SelectNewest` | Return a candidate index or -1. A provider can give an archive priority over a newer loose file. The default chooses the newest, breaking ties by input order. |

### Apus.Config

[Apus.Config.pas](Apus.Config.pas) · [Configuration guide](../manual/config_files.md) · [Systems](#systems)

| Scope | Operations | Usage |
|---|---|---|
| `TConfig` | `Create`, `Root`, `Node`, `LoadError`, `Changed`, `Modified`, `Reload`, `ReloadIfChanged`, `Save` | `Changed` concerns the source files. `Modified` concerns edits in memory. An invalid reload keeps the last good data and blocks saving over the broken file. |
| `TCfgNode` navigation | `Exists`, `Kind`, `Name`, `Path`, `Location`, `Node`, `Child`, `Count`, `Item`, `GetEnumerator` | The handle keeps a path into a living document. It sees reloaded data. `Child` treats a key containing dots literally. `TCfgEnumerator` supplies `MoveNext` and `Current` for `for…in`. |
| Values | `Int`, `Float`, `Bool`, `Str`, `Enum`, `Strs`, `AsInt`, `AsFloat`, `AsBool`, `AsStr`, `ReqInt`, `ReqFloat`, `ReqBool`, `ReqStr` | `As…` reads the node itself. Use defaults for optional settings and `Req…` for required data. Strict reads raise `EConfigError`. |
| Edits | `SetInt`, `SetFloat`, `SetBool`, `SetStr`, `SetStrs`, `AddSection`, `Delete` | `SetFloat` uses five significant digits by default. Use zero for a round trip at full precision. |
| Integration | `IConfigProtector.Protect`, `Unprotect`, `TConfigProblemProc`, `onConfigProblem`, `ReportConfigProblem` | The application supplies the document protector and decides how to present errors. |

### Apus.ControlFiles

[Apus.ControlFiles.pas](Apus.ControlFiles.pas) · [Configuration guide](../manual/config_files.md) · [Systems](#systems)

CTL2 compatibility. `TControlFile` provides `Create`, `Save`, `KeyExists`, `GetKeyType`, `GetKeys`, `GetBool`, `GetInt`, `GetReal`, `GetStr`, `GetStrInd`, `GetStrCnt`, `CreateSection`, `SetBool`, `SetInt`, `SetReal`, `SetStr`, `SetStrInd`, `SetStrCnt`, `AddStr` and `DeleteKey`. `GetInt` accepts quoted integers and `GetStr` accepts integers, including when you supply a default.

The shared file API uses `UseControlFile`, `IsKeyExists`, the corresponding `ctlGet…`, `ctlSet…`, `ctlAddStr`, `ctlCreateSection`, `ctlDeleteKey`, `SaveControlFile`, `SaveAllControlFiles` and `FreeControlFile`. [Apus.Config](#apusconfig) reads CTL2 text and saves edits in CTL3 syntax.

### Apus.Publics

[Apus.Publics.pas](Apus.Publics.pas) · [Live settings](manual/storage.md#settings-and-live-values) · [Systems](#systems)

- Publish named values with `PublishVar`, `PublishConst` and `PublishFunction`. Look them up with `FindVar`, `FindConst`, `FindConstValue`. `UnpublishVar` and `UnpublishConst` remove bindings. Keep the variable at a stable address until unpublication.
- `TVarInfo` (`HasRange`) and `TVarRef` describe a control for the runtime tuner. `DescribeVar`, `GetVarInfo` and `ListDescribedVars` work with descriptions, which can survive a binding. Set `Group`, `Caption`, `Hint`, `Units`, `Range`, `LogRange`, `CubicRange`, `ReadOnly`, `ApplyOnRelease` or `Changed`. A write through `SetPublicValue` sets the registered change flag.
- `EvalFloat`, `EvalStr` and `IsStringExpression` use published names. `EvalStr` returns diagnostic text on failure. Use `TryEvalStr` to distinguish a diagnostic from a valid string result. `TVarFunc` and `TFunction` let an application resolve names and supply functions.
- Type adapters derive from `TVarType`. Scalar variants include `TVarTypeInteger`, `TVarTypeCardinal`, `TVarTypeNativeInt`, `TVarTypeSingle`, `TVarTypeBool`, `TVarTypeARGB`, `TVarTypeString`, `TVarTypeString8`, `TVarTypeWideString` and `TVarTypeString32`. For custom types see `TVarTypeEnum`, `TVarTypeStruct`, `TVarTypeList`, `TVarTypeRect` and `TVarTypeRect2s`. They expose values and fields through `GetValue`, `SetValue`, `ListValues`, `GetField`, `ListFields`, `ListFieldsOf` and `ListIndices`.

## Compression and audio data

### Apus.Compress

[Apus.Compress.pas](Apus.Compress.pas) · [Binary formats](manual/storage.md#design-a-reader) · [Systems](#systems)

`RLE.Pack`, `CheckHeader` and `Unpack` handle repeated byte values. `LZ.Compress` and `Decompress` handle repeating sequences. Treat the compressed string as binary when using [Files](#apusfiles). `Patch.Create` compares blocks of the same size. `Patch.Apply` modifies an original block in place, so retain the matching base version.

### Apus.Huffman

[Apus.Huffman.pas](Apus.Huffman.pas) · [Systems](#systems)

Unfinished codec. `CreateAlphabetB` and `CreateAlphabetForBytes` deal with byte frequencies. `CreateAlphabetForWords`, `PrepareAlphabet`, `THuffmanAlphabet`, `CompressBytes`, `CompressWords`, `DecompressBytes` and `DecompressWords` do not provide a working round trip. Use [Apus.Compress](#apuscompress) for storage.

### Apus.ADPCM

[Apus.ADPCM.pas](Apus.ADPCM.pas) · [Sound](../manual/audio.md) · [Systems](#systems)

`Compress_ADPCM4` and `Decompress_ADPCM4` process interleaved signed 16-bit samples in caller-provided buffers. The caller supplies sample and channel counts. These routines operate on raw blocks. For playback, streams and volume groups use the [engine sound system](../manual/audio.md).

## Geometry and motion

### Apus.Geom2D

[Apus.Geom2D.pas](Apus.Geom2D.pas) · [Picking a line](manual/geometry.md#pick-a-line-on-a-map) · [Systems](#systems)

| Type or family | Operations | Usage |
|---|---|---|
| `TVec2`, `TVec2d` | `Vec2`, `Vec2d`, `Init`, `GetRound`, `IsValid`, `Length`, `Length2`, `Distance2`, `Sub`, `Dot`, `Cross`, `Normalize`, `TryNormalize`, `Direction`, `AngleTo`, `Turn`, `Turn90R`, `Turn90L`, `Lerp` | `d` denotes double precision. Compare `Distance2` with a **squared** threshold. Check `TryNormalize` when two points can coincide. |
| Vector variants | `TVec2.RandomInCircle`, `DivBy`, `Invert`, `Add`, `Multiply`, `TVec2d.AngleDiff`, `IsEqual`, `LexCompare`, `Between`, `FromAngle`, `Wrap`, `ClockwiseAngleTo` | `AngleDiff` takes the short turn across the angle wrap. |
| Cubic curves on `TVec2d` | `Bezier`, `BezierDerivative`, `BezierDerivative2`, `TryBezierCurvature` | Use the first derivative for the tangent. Check for a degenerate tangent before using curvature. |
| `TLine2`, `TSegment2` | `Segment2`, `Init`, `Intersect`, `Deviation`, `ProjectPoint`, `ClosestPoint`, `Distance2`, `PointInTriangle`, `IsDegenerate` | `ProjectPoint` extends beyond the endpoints. `ClosestPoint` clamps to the segment. Inspect `TStatus` before using intersection coordinates. |
| `TRect2` | `Rect2`, `Init`, `InitWH`, `Width`, `Height`, `Contains`, `ContainsInclusive`, `IntersectRect`, `OrderRect`, `MoveBy`, `Include`, `Round`, `Rounded`, `Transform`, `IsEmpty`, `Center`, `GetIntRect` | `Contains` excludes the right and bottom edges. `ContainsInclusive` includes all points accumulated with `Include`. |
| Matrices | `TMat2d`, `TMat32d`, `Rotation`, `Translation`, `Scale`, `Transpose`, `Transposed`, `Inverted`, `Determinant`, `Items` | `TMat2` and `TMat32` are single-precision arrays. `ToSingle32` converts an affine transform for `MultPnts`. |
| Polygons | `Triangulate`, `trgIndices` | Output is thread-local and reused. Copy the indices before triangulating another polygon. Input winding is retained. Self-intersections have unspecified coverage. |

### Apus.Geom3D

[Apus.Geom3D.pas](Apus.Geom3D.pas) · [Picking in 3D](manual/geometry.md#pick-a-surface-in-3d) · [Systems](#systems)

- Vectors — `TVec3`, `TVec3d`, `TVec4`, `TVec4d`, `TVec3Array`, `TVec4Array`. Construct or convert with `Vec3`, `Vec3Unit`, `Vec3d`, `Vec4`, `Vec4d`, `Init`, `ToVec3`, `ToVec3d`. Use `Length`, `Length2`, `Distance2`, `MaxDelta`, `Dot`, `Cross`, `Sub`, `Mul`, `Normalize`, `TryNormalize`, `NormalizeFast`, `IsValid`, `IsZero`, `IsEqual`. `CompareSingle` and `CompareDouble` compare arrays.
- Rotations — `TQuat`, `TQuatd`, `Quat`, `Quatd`, `Assign`, `IsIdentity`, `Normalize`, `Invert`, `Inverted`, `Middle`, `ToQuatd`, `TQuat.Slerp`. Keep unit quaternions for rotation interpolation.
- Matrices — `TMat3`, `TMat34`, `TMat4` and their `d` variants. The families expose `Row`, `Col`, `Items`, `Determinant`, `Translation`, `Scale`, `RotationX`, `RotationY`, `RotationZ`, `RotationAroundAxis`, `FromYRP`, `ToYRP`, `FromQuaternion`, `ToQuaternion`, `Decompose`, `Transpose`, `Transposed`, `Invert`, `Inverted`, `ToMat3`, `ToMat3d`, `ToMat4`, `ToMat4d`.
- Transforms — `Transform`, `TransformPoint`, `TransformPoints`, `TransformNormals`. Compose in application order, `model*view*projection`. The engine's GLSL path reads the same bytes as column-vector matrices. An extra transpose changes the result.
- Distances and bounds — `TPlane.DistanceTo` gives signed distance. `TBox3` has `Reset`, `Include`, `IsEmpty`, `Center`, `Size`. For ray and frustum queries use [Spatial](#apusspatial).

### Apus.Spatial

[Apus.Spatial.pas](Apus.Spatial.pas) · [Picking in 3D](manual/geometry.md#pick-a-surface-in-3d) · [Systems](#systems)

- `TBBox3` — `Init`, `Clear`, `IncludePoint`, `IncludeBox`, `IsEmpty`, `Center`, `Extents`, `ContainsPoint`, `IntersectsBox`, `IntersectsSphere`. Extents are **half** the box dimensions. `TSphere` provides the corresponding containment and overlap queries.
- `TRay` — `Init`, `IntersectsBox`, `IntersectsSphere`, `IntersectsTriangle`, `IntersectsPlane`. Supply a unit direction. A box entry can be negative for a ray starting inside. Triangle weights in vertex order are `1-u-v`, `u`, `v`.
- `TFrustum` — `InitFromMVP`, `IntersectsBox`, `IntersectsSphere`. With `view*projection` pass world bounds. With the model transform included pass local bounds.

### Apus.VertexLayout

[Apus.VertexLayout.pas](Apus.VertexLayout.pas) · [Meshes](../manual/meshes.md) · [Systems](#systems)

`TVertexLayout.Create` or `Init` takes a sequence of `TVertexComponent` values. Check `stride` against the actual record size. `Equals` compares layouts. `DumpVertex` describes one vertex. Use `GetPos`, `GetColor`, `GetNormal`, `GetUV`, `GetTangent`, `GetExtra`, `SetPos`, `SetColor`, `SetNormal`, `SetUV`, `SetTangent` and `SetExtra` to access fields.

`TVertex` has `layoutTex` and `layoutNoTex`. `TVertexDT` adds a second UV pair. `TVertex3D` carries a normal. Match the layout to the shader before uploading a mesh.

### Apus.Tweenings

[Apus.Tweenings.pas](Apus.Tweenings.pas) · [Animating a value](../manual/scenes.md#animate-a-value-between-updates) · [Systems](#systems)

`TTweening.Assign` initializes or snaps a value. Call `Animate` when the target changes. `Value`, `IntValue`, `FinalValue` and `IsAnimating` query motion. `AnimateVec` and `GetValue` work on two to four packed singles. Keep the component count and layout fixed. Duration and delay use milliseconds. `Free` releases the active effect early. Curves come from [Utils](#apusutils).

### Apus.AnimatedValues

[Apus.AnimatedValues.pas](Apus.AnimatedValues.pas) · [Animating a value](../manual/scenes.md#animate-a-value-between-updates) · [Systems](#systems)

`TAnimatedValue` exposes scalar motion including velocity. `Init` starts fresh, `Clone` copies a value and `Assign` cancels pending motion. Use `Animate`, `AnimateIf`, `Value`, `ValueAt`, `IntValue`, `FinalValue`, `IsAnimating`, `Derivative` and `DerivativeAt`. `Free` releases animations. `TSingleAnimation` describes an interval. Choose [TTweening](#apustweenings) for synchronized vector components.

## Images and software drawing

### Apus.Colors

[Apus.Colors.pas](Apus.Colors.pas) · [Material colors](../manual/model_materials.md) · [Systems](#systems)

The `Color` namespace operates on packed ARGB. `TARGBColor` exposes the channels. On little-endian systems the bytes are B, G, R, A.

- Construct and inspect — `RGB`, `ARGB`, `ARGBf`, `FromHSV`, `ToHSV`, `Gray`, `GrayAlpha`, `Alpha`, `HasAlpha`, `Swap`, `Lightness`, `Diff`, `SimpleDiff`. Hue is in turns. `HasAlpha` is true only for partial transparency (alpha 1…254).
- Adjust — `Add`, `Sub`, `Mult`, `Brighten`, `ScaleRGB`, `Contrast`, `Scale`, `SetAlpha`. `Scale` changes alpha. `ScaleRGB` keeps alpha.
- Interpolate — `Mix` and three-argument `Blend` go from the first color to the second. Zero selects the first. The second is at **256** for an integer weight or **1.0** for a floating weight. The literal `1` advances only 1/256 of the way. Weights outside the range select the nearest endpoint.
- Transparency — `Mix` interpolates ARGB channels independently. Weighted `Blend` accounts for alpha, so a fade to transparent black retains the visible hue. Two-argument `Blend(background,foreground)` composites the foreground over the background.
- Four samples — `BilinearMix` interpolates four independent channels. `BilinearBlend` weights RGB by alpha. Supply the top row first, then the bottom row, each from left to right. The free `BilinearMix` takes a pointer to four colors. `BilinearMixF` interpolates scalar values.
- Color space — `SRGBToLinear`, `LinearToSRGB`, `ToLinear`, `FromLinear`. Convert authored sRGB colors before passing them to a linear material. Alpha stays linear.

### Apus.Images

[Apus.Images.pas](Apus.Images.pas) · [Pixel access](manual/images.md#access-pixels-safely) · [Systems](#systems)

- `TBitmapImage.Create` owns a new allocation. `Assign` adopts memory and eventually calls `FreeMem`. Keep dynamic array storage out of this constructor. `Expand` can relocate pixels.
- `TRawImage` — `Copy`, `NeedLock`, `Lock`, `Unlock`, `Clear`, `Expand`, `GetPixel`, `GetPixelARGB`, `SetPixel`, `GetPixelAddress`, `ScanLine`, `FlipVertical`, `CopyPixelDataFrom`, `SetAsRenderTarget`. Use `pitch` in bytes. Row padding is possible and a flip can make pitch negative.
- Layout — `TImagePixelFormat`, `ImagePaletteFormat`, `TPalette`, `TPaletteEntry`, `pixelSize`, `palEntrySize`, `colorTo`, `colorFrom`, `ConvertLine`, `SwapRB`, `FloatToHalf`, `PixFmt2Str`. `pixelSize` is in bits. A declared format may have no allocator or converter for a particular operation.
- `TBaseImage` supplies dimensions. `TAnimatedImage` defines `RandomAccess`, `RevDirection`, `SetPos`, `ChangePos`, `NextFrame`, `PrevFrame`, `SetFork` for format-specific implementations.

### Apus.GfxFormats

[Apus.GfxFormats.pas](Apus.GfxFormats.pas) · [Decoding images](manual/images.md#decode-an-existing-image) · [Systems](#systems)

`CheckFileFormat` and `CheckImageFormat` return a `TImageFileType` and optionally fill `TImageFileInfo`. `ValidateImageData` checks payload sizes for DDS and PVR. Recognizing a header alone does not ensure the pixels are present.

| Format | Operations | Usage |
|---|---|---|
| TGA | `LoadTGA`, `SaveTGA` | Pass `true` for allocation when starting with a nil destination. |
| PNG | `LoadPNG`, `SavePNG` | FPC supports FPImage. Delphi needs `LODEPNG`. The LodePNG path reduces 16-bit samples to eight bits. |
| JPEG, WebP | `LoadJPEG`, `SaveJPEG`, `LoadWebP` | Supply JPEG quality at save time. WebP decoding requires `WEBP` and a decoder library. |
| Surfaces and cursors | `LoadDDS`, `LoadPVR`, `LoadCUR` | Compressed surfaces need a compatible consumer. Cursor loading also returns a hotspot. |
| Text representation | `LoadSTR`, `SaveSTR` | For images represented as strings. |

### Apus.FastGFX

[Apus.FastGFX.pas](Apus.FastGFX.pas) · [Pixel access](manual/images.md#access-pixels-safely) · [Systems](#systems)

- Set the software destination with `SetRenderTarget` and `ClearRenderTarget`. `GetPixel` clamps coordinates, `PutPixel` overwrites and `DrawPixel` blends. `DrawPixelAA`, `SmoothLine`, `Arc`, `Circle`, `FillCircle`, `PieSlice` and `DrawPolyline` use the active destination. `FillPolygon` raises an unsupported-operation error.
- Explicit buffers — `HLine32`, `HLine16`, `VLine32`, `VLine16`, `SimpleLine32`, `SimpleLine16`, `SimpleLine32A`, `SimpleLine16A`, `GetPixelAddr`, `GetPixelAddr8`, `CropImage`, `CopyRect`, `CopyRectEx`, `CopyRect8`, `CopyRect8Ex`, `FillRect`, `DrawRect`, `FillUsingAlpha`, `BlendUsingAlpha`. `TransitionRect` raises an unsupported-operation error.
- Resampling — `SimpleDraw`, `SimpleDrawEx`, `StretchDraw`, `StretchDraw1`, `StretchDraw2`, `DownSample2X`, `DownSample2X8`. The last two take source dimensions. `StretchDraw1` aligns the first and last samples.
- Format conversion — `TARGBPixel`, `TColorConv` and `TBlenderFunc` define callbacks. For conversion by format enum see [Images](#apusimages).

| Conversion | Into packed storage | Back to ARGB |
|---|---|---|
| One color | `ColorTo32`, `ColorTo24`, `ColorTo16`, `ColorTo15A`, `ColorTo15`, `ColorTo12` | `ColorFrom32`, `ColorFrom24`, `ColorFrom16`, `ColorFrom15A`, `ColorFrom15`, `ColorFrom12` |
| A run of pixels | `PixelsTo24`, `PixelsTo24R`, `PixelsTo16`, `PixelsTo15A`, `PixelsTo15`, `PixelsTo12` | `PixelsFrom24`, `PixelsFrom24R`, `PixelsFrom16`, `PixelsFrom15A`, `PixelsFrom15`, `PixelsFrom12` |
| Indexed input | Palette entries determine channel width | `PixelsFrom8P` for a 32-bit palette, `PixelsFrom8P24` for a 24-bit palette |

### Apus.GfxFilters

[Apus.GfxFilters.pas](Apus.GfxFilters.pas) · [Normal maps](manual/images.md#make-a-normal-map) · [Systems](#systems)

- Blur and sharpen — `LightBlur32`, `Blur32`, `DraftBlur32X`, `DraftBlur32Y`, `Sharpen`, `LightBlur8`, `Blur8`, `DraftBlur8X`, `DraftBlur8Y`, `Sharpen8`. Pass the actual row pitch. Check whether the selected operation writes in place or allocates output.
- Masks and edges — `Minimum8`, `Maximum8`, `ExtractAlpha`, `Emboss32`, `BlurType`. `ExtractAlpha` allocates a padded byte buffer. Release it with `FreeMem`. An outer bevel needs space around the image and mask.
- Color and lighting — `MixRGB`, `Saturate`, `Saturation`, `BrightnessContrast`, `Hue`, `paddsb`, `HeightToNormalMap`. For normal mapping supply separate ARGB input and output buffers and choose wrapping only for tileable data.

### Apus.Regions

[Apus.Regions.pas](Apus.Regions.pas) · [Pixel access](manual/images.md#access-pixels-safely) · [Systems](#systems)

`TRegion.TestPoint` is the common hit query. `TBitmapRegion.CreateFromImage` takes ARGB or ABGR pixels. An alpha value must **exceed** the threshold. Pass normalized coordinates in [0, 1) to `TestPoint`. `LoadFromBMP` is the file constructor. `TBasicRegion.Create` builds a filled rectangle. Both basic and bitmap regions support `Invert`. `TBasicRegion.CreateFrom` and `TRectRegion` (`IncludeRect`, `ExcludeRect`) raise `EError`.

## Fonts and glyphs

### Apus.UnicodeFont

[Apus.UnicodeFont.pas](Apus.UnicodeFont.pas) · [Text and DPI](../manual/text_and_dpi.md) · [Systems](#systems)

Use `LoadFontFromFile` or `LoadFontFromMemory` for bitmap fonts. `TUnicodeFont` has `Create`, `LoadFromFile`, `LoadFromMemory`, `InitDefaults`, `IndexOfChar`, `HasGlyph`, `Interval`, `Advance`, `InkRight`, `CalculateAdvKerning`, `GetTextWidth` and `GetHeight`. `Advance` moves the pen without kerning. `Interval` accounts for the next glyph. `InkRight` measures the visible edge.

`TFontHeader`, `TCharDesc.GetPixel` and `TKernPair` describe the stored font. `RenderText`, `DrawGlyph` and `DrawGlyphScaled` require the caller to provide sufficient space. Convert UTF-8 input to `String32` with [UTF8.Decode](#apusstrings).

### Apus.FreeTypeFont

[Apus.FreeTypeFont.pas](Apus.FreeTypeFont.pas) · [Text and DPI](../manual/text_and_dpi.md) · [Systems](#systems)

`TFreeTypeFont.LoadFromFile` and `LoadFromMemory` select a scalable face. Measure with `HasGlyph`, `Interval`, `Advance`, `InkRight`, `GetTextWidth`, `GetHeight`, `CharPadding` and `MaxSizeForBox`. Use `RenderText` for a string or `RenderGlyph` for an 8-bit bitmap.

The glyph pointer is valid until the next `RenderGlyph` **on the same thread**. Copy the bitmap into your atlas before asking for the next glyph. `ReleaseThreadPixels` frees the calling thread's scratch storage after its last use.

### Apus.GlyphCache

[Apus.GlyphCache.pas](Apus.GlyphCache.pas) · [Text and DPI](../manual/text_and_dpi.md) · [Systems](#systems)

`TGlyphCache` defines `Find`, `Alloc`, `Keep` and `Release`. `TDynamicGlyphCache.Create` sets atlas dimensions. The cache tracks positions and metrics (`TGlyphInfoRec`, `TGlyphRec`). The caller stores the pixels.

`TryAlloc` returns false for lack of space. Invalid cells can still raise. `MakeRoom` evicts whole bands. `Keep` protects subsequent lookups until `Release`. Use `Usage` and `BandCount` to inspect occupancy.

## Multithreading and events

### Apus.Threads

[Apus.Threads.pas](Apus.Threads.pas) · [Thread lifetime](manual/runtime.md#own-a-long-lived-thread) · [Systems](#systems)

| Scope | Operations | Usage |
|---|---|---|
| `Thread` | `Start`, `Register`, `Unregister`, `GetName`, `WaitUntilNotNil`, `TerminateAll` | `Start` accepts `TThreadFunc`, `TThreadProc`, `TThreadMethod` or a Delphi `TProc`. Keep the receiver and parameter storage alive until completion. |
| `TThreadContext`, `CurrentThread` | `Name`, `ID`, `Parameter`, `Tag`, `Terminating`, `Paused`, `SetProgress`, `SetStatusText`, `SetResult`, `SetObject`, `SetError` | The worker checks stop requests and publishes status. Write result data once. |
| `IThread` | `Wait`, `Terminate`, `Pause`, `Kill`, `IsRunning`, `IsCurrent`, `Name`, `ID`, `Status`, `StatusText`, `Progress`, `ResultData`, `TakeObject` | The creator keeps this interface. Properties wrap `GetName`, `GetID`, `GetStatus`, `GetStatusText`, `GetProgress` and `GetResultData`. `Terminate` requests a stop. Check `IsRunning` after a timed `Wait`. `SetError` can publish a failure before completion. `TakeObject` transfers ownership. Forced termination can strand locks. |
| `TLock` | `Init`, `Enter`, `Leave`, `IsLocked`, `GetOwner`, `Cleanup` | Pair `Enter` and `Leave` with `finally`. Delphi also offers `TScopedLock.Create`. For single counters see [Atomic](#apuscore). |
| `TRWLock`, `TRWLockD` | `Init`, `EnterRead`, `LeaveRead`, `EnterWrite`, `LeaveWrite`, `Cleanup` | Choose the D variant to track owners and callers. |
| `TLightweightEvent` | `Init`, `SetEvent`, `WaitFor`, `ResetEvent` | Wakes all waiters and stays set. Useful for completion. |
| `TCondVar` | `Init`, `Wait`, `Signal`, `Broadcast`, `Cleanup` | Hold the lock exactly once. Wait in a loop that rechecks the protected condition. A signal sent with no waiters is lost. |
| Thread diagnostics | `Thread.Ping`, `SuspendWatchdog`, `ResumeWatchdog`, `DumpRegistered`, `DumpLocks`, `CheckTimeouts`, `debugCriticalSections` | Pair suspension and resumption around OS-controlled waits. Diagnostics go to [Log](#apuslog). |

`TThreadStatus` distinguishes `Running`, `Finished` and `Error`. On Unix with FPC, include `cthreads` first in the program's uses list.

### Apus.WorkPool

[Apus.WorkPool.pas](Apus.WorkPool.pas) · [Running a batch](manual/runtime.md#run-a-batch) · [Systems](#systems)

`TWorkPool.Create` accepts a `TWorkProc` or `TWorkMethod` processing a `TWorkItem`. `Add`, `Cancel`, `CancelAll`, `Reprioritize`, `State` (`TWorkState`), `Pending`, `Running` and `IdleTimeout` control scheduling.

- Key zero schedules independent jobs. A nonzero key replaces pending work. A running job can have one successor. Higher priorities run first. A `TPriorityFunc` or `TPriorityMethod` runs under the pool lock.
- The caller retains rejected data. A worker owns data it starts processing. Register `OnDrop` before the first submission for accepted items discarded before execution. Callback exceptions are logged. The pool never retries a drop.
- Stop submissions and call `WaitIdle` to drain. `Close` discards pending items and waits for running jobs. Join producers before freeing the pool. Never wait for the pool from one of its workers.

### Apus.EventMan

[Apus.EventMan.pas](Apus.EventMan.pas) · [Signal delivery](../manual/jobs.md#choose-signal-delivery) · [Systems](#systems)

- `SetEventHandler` and `RemoveEventHandler` manage a `TEventHandler` for a `TEventStr`. Both ignore case and a trailing backslash. Removal leaves queued calls intact. `Signal` and `DelayedSignal` carry a `TTag`. A pointer in a tag carries no ownership. `PackTag`, `ByteFromTag` and `WordFromTag` pack small numeric payloads.
- `TEventMode` controls delivery. `emInstant` can re-enter the sender. `emQueued` requires `HandleSignals` on the registering thread. `emMixed` can run immediately on that thread and queues cross-thread calls. `DelayedSignal` delays only `emQueued` and `emMixed` (milliseconds).
- `EventOfClass` splits hierarchical names. `Link`, `Unlink` and `UnlinkAll` redirect events. `UnlinkAll(name)` removes outgoing links from that name and its descendants. Omit the argument to remove all links. A link tag of -1 preserves the original tag. See [engine signal names and payloads](../manual/engine_signal_inventory.md).

## Networking

### Apus.Socket

[Apus.Socket.pas](Apus.Socket.pas) · [Streams and datagrams](manual/networking.md#frame-a-tcp-stream-or-read-a-datagram) · [Systems](#systems)

`TSocket.Create` takes `TSocketProto.TCP` or `TSocketProto.UDP`. Use `Bind`, `Listen`, `Accept`, `SendTo`, `ReceiveFrom` and `Close`. `Bind` takes a host-order IP and defaults to loopback. For datagrams, peer IP is in **network** order and port in host order. Reset receive capacity on every call. Inspect `lastError` for `WSAEWOULDBLOCK`.

The low-level interface exposes `TNativeSocket`, `TSockAddr`, `SOCKADDR_IN`, `TFDSet`, `TTimeVal`, `socket`, `bind`, `listen`, `accept`, `recv`, `send`, `recvfrom`, `sendto`, `ioctlsocket`, `select`, `WSAGetLastError`, `WSAAccept`, `SocketConnect`, `CloseSocket`, `htons`, `ntohs`, `htonl`, `ResolveIPv4Address`, `SetTcpNoDelay`, `SetReuseAddr` and `SetBroadcast`. For game messages see the [engine UDP transport](../manual/networking.md#receive-a-data-block-over-udp).

### Apus.TCP

[Apus.TCP.pas](Apus.TCP.pas) · [Streams and datagrams](manual/networking.md#frame-a-tcp-stream-or-read-a-datagram) · [Systems](#systems)

- `TTCPClient` — `Create`, `Connect`, `Poll`, `Disconnect`, `onConnect`, `onDataReceived`, `onDisconnect`. A negative wait allows `Connect` to return while `connecting` is true.
- `TTCPServer` — `Create`, `Poll`, `users`. Listens on loopback by default. Supply a `TTCPServerUserClass`. Override `TTCPServerUser.onConnected`, `onDataReceived`, `onDisconnected` and `GetUserName` for per-peer behavior.
- Both ends expose `SendData`, `SendQueueSize` and `SetNoDelay`. On receive, only advance the supplied [TBuffer](#apustypes) past complete messages. The transport retains the unread suffix. A send and a receive can have different boundaries.

### Apus.HttpRequests

[Apus.HttpRequests.pas](Apus.HttpRequests.pas) · [Request lifetime](manual/networking.md#request-and-response-lifetime) · [Systems](#systems)

`HTTPRequest` returns an ID. Empty post data selects GET. Build POST data with `FormatPostBody` and `TContentType`. Register a completion [signal](#apuseventman) before submitting. Read `GetRequestState` or `GetRequestError` as needed. `GetRequestResult` consumes a completed result. Capture the HTTP status separately. `CancelRequest` releases the ID. Ignore already queued signals for that ID.

`HTTPSyncRequestGet` blocks its caller. Keep it off an interactive thread. `InitHTTPrequests` and `DoneHTTPrequests` provide optional process-wide lifecycle control. Shutdown waits for workers. `httpUseCookies` applies across requests.

### Apus.HttpServer

[Apus.HttpServer.pas](Apus.HttpServer.pas) · [Request lifetime](manual/networking.md#request-and-response-lifetime) · [Systems](#systems)

| Scope | Operations | Usage |
|---|---|---|
| `THttpServer` | `Create`, `Poll`, `onRequest`, `ConnectionCount`, `IsAlive`, `RemoteIP`, `Close` | Defaults to loopback. `Poll` drives I/O and callbacks. |
| `THttpContext` | `Param`, `HasParam`, `Cookie`, `Header`, `HeaderCount`, `Handle`, `Respond`, `RespondError`, `Defer` | Valid only in the callback. For a deferred response, store the `THttpReqHandle` and call the server's `Respond` or `RespondError` later. `csNone` sends plain bytes. With deflate accepted, `csAuto` compresses only when smaller and `csForce` compresses any nonempty body. |
| Upgrade | `IsWebSocket`, `AcceptWebSocket`, `onWsMessage`, `onWsClose`, `WebSocket` | Without a message callback, drain the session with `Receive`. |
| WebSocket output | `WsSend`, `WsSendText`, `WsPendingBytes`, `WsSetDeadline`, `WsClose` | `WsClose` starts a handshake. `Close` drops the connection. Watch the queue size for slow readers. |
| Limits | `onDeferExpired`, `defaultDeferTimeout`, `keepAliveTimeout`, `maxRequestSize`, `maxConnections`, `wsMaxMessageSize`, `wsMaxSendQueue`, `wsPingInterval` | Keep limits appropriate for the expected payload. Timeouts use milliseconds. |
| Peer data | `EnableGeoIP`, `realIPHeader`, `PenalizeIP`, `IPPenalty`, `banThreshold`, `requestPenalty`, `penaltyDecayPerSec` | Country lookup uses [GeoIP](#apusgeoip). The proxy header applies to loopback peers. |

### Apus.WebSocket

[Apus.WebSocket.pas](Apus.WebSocket.pas) · [Parsing a frame](manual/networking.md#parse-a-frame-without-a-socket) · [Systems](#systems)

- Handshake — `WsAcceptKey`, `WsNewClientKey`, `WsClientRequest`, `WsCheckRequest`, `WsServerResponse`, `WsCheckResponse`, `TWsHandshakeResult`. This unit is independent of sockets.
- Frames — `WsEncodeFrame`, `WsEncodeClose`, `TWsOpcode`, `TWsRole`, `TWsParser.Init`, `Next`, `TWsParseResult`. Preserve the unread tail on `NeedMore`. `TWsMessage.Text` copies the payload. `AsBuffer` borrows it.
- Session — `TWsSession.Create`, `Feed`, `Receive`, `Send`, `SendText`, `TakeOutput`, `Tick`, `Ping`, `Close`, `ConnectionLost`. Drive `Tick` with `CoreTime.Ticks`. Drain output even when processing received control frames.
- State and limits — `state` (`TWsState`), `closeCode`, `closeReason`, `queuedBytes`, `outputBytes`, `maxMessageSize`, `maxQueuedBytes`, `pingInterval`, `pongTimeout`, `closeTimeout`. Changing `maxMessageSize` resets the queue limit. Set a custom `maxQueuedBytes` last.

### Apus.WSClient

[Apus.WSClient.pas](Apus.WSClient.pas) · [Client example](../manual/websocket_server.md#client-side) · [Systems](#systems)

`TWsClient` wraps [TCP](#apustcp) and [WebSocket](#apuswebsocket) for `ws://`. There is no `wss://` transport. Use `Create`, `Connect`, `Poll`, `Send`, `SendText`, `Receive`, `PendingBytes`, `Session` and `Close` on one thread. Inspect `state` (`TWsClientState`), `url`, `protocol`, `httpStatus`, `closeCode` and `closeReason`.

`onOpen`, `onMessage` and `onClose` run inside `Poll`. You can reconnect from `onClose`. Wait until `Poll` returns to free the client.

### Apus.GeoIP

[Apus.GeoIP.pas](Apus.GeoIP.pas) · [Systems](#systems)

`InitGeoIP` loads GeoLite2 country CSV data. `GetCountryByIP` resolves an IPv4 address. Serialize access or use one thread. The [HTTP server](#apushttpserver) can populate the request's `country` field automatically.

## Server applications

### Apus.Database

[Apus.Database.pas](Apus.Database.pas) · [Systems](#systems)

`TDatabase` defines the database interface. `TMySQLDatabase` uses a MySQL client library. `TMySQLDatabaseWithLogging` adds logging. Pair `Connect` with `Disconnect`.

- `Query` returns a flat `Strings8` with `rowCount` and `colCount`. An empty result and an error can both report zero rows. Inspect `lastError` and `lastErrorCode`. `insertID` holds the generated ID.
- Read a result with `Next`, `NextInt`, `NextDate` and `NextRow`. `FreeData` releases it. `QueryHash` rebuilds a [THash](#apushashmaps). `QueryValues` populates existing keys.
- `SQLString`, `SQLSafe`, `SQLdate` and `FormatQuery` are formatting helpers. The parameter overload formats query text locally.

### Apus.SCGI

[Apus.SCGI.pas](Apus.SCGI.pas) · [Systems](#systems)

A gateway application runs behind an SCGI front end. Use `Initialize`, `AddHandler` and `RunServer` with `TRequestHandler` callbacks. For an embedded HTTP listener see [HttpServer](#apushttpserver).

- Input — `Param`, `IntParam`, `Cookie`, `GetHeader`, `ListHeaders`. The worker's `db`, `templates` and per-request `temp` are thread-local. Protect shared state with `GlobalLock` and `GlobalUnLock`.
- Output — `SetCookie`, `DeleteCookie`, `BuildTemplate`, `FormatHeaders`, `FormatError`, `FormatRedirect`. The handler can also use `E200`, `E403`, `E404`, `E405`, `E429` and `E500`.
- Helpers — `MakeNumber`, `CurrentTimeStamp`, `ParseTimeStamp`, `AddTask` and `PostQuery`.

## Logging and diagnostics

### Apus.Log

[Apus.Log.pas](Apus.Log.pas) · [Logging in a job](manual/runtime.md#find-a-slow-or-failed-job) · [Systems](#systems)

`Log` emits messages through `Msg`, `Debug`, `Info`, `Force`, `Warn`, `Error` and `Fatal`. `TSeverity` sets the level. Categories are bytes.

`Logger` configures `UseLogFile`, `SetVerbosity`, `SetDebugMirror`, `LogCacheMode`, `SetCustomHandler` (`TLogProc`), `Flush` and `StopLogThread`. `GetErrorCount` counts errors and fatal messages. `GetTail` includes cached bytes and can start inside a line or UTF-8 character.

### Apus.Logging

[Apus.Logging.pas](Apus.Logging.pas) · [Logging in a job](manual/runtime.md#find-a-slow-or-failed-job) · [Systems](#systems)

For long-running services, `InitLogging` installs a handler on [Log](#apuslog) with a memory buffer and daily files. Query a time range with `FetchLog`. Use `FlushLogs`, `SaveLogMessages`, `AlarmLog` and `LogMemUsage` for persistence and monitoring. The memory budget is in MB, the emergency dump limit in KB and reported usage in bytes.

### Apus.Profiling

[Apus.Profiling.pas](Apus.Profiling.pas) · [Systems](#systems)

Windows sampling profiler. `AddThreadForProfiling` takes a thread handle and name. Use `StartProfiling`, `PauseProfiling`, `ResumeProfiling`, `StopProfiling` and `SaveProfilingResults`. For a single elapsed interval the portable [Timer](#apuscore) is simpler.

### Apus.StackTrace

[Apus.StackTrace.pas](Apus.StackTrace.pas) · [Systems](#systems)

`EnableStackTrace`, `GetStackTrace` and `DisableStackTrace` provide platform-specific exception tracing. For a caller address or a short stack at the current call site see [Stack](#apuscore).

### Apus.MemoryLeakUtils

[Apus.MemoryLeakUtils.pas](Apus.MemoryLeakUtils.pas) · [Systems](#systems)

Delphi 32-bit diagnostics. Pair `BeginMemoryCheck` with `EndMemoryCheck` for a named scope. `StartMemoryLeaksTracking` and `StopMemoryLeaksTracking` control tracking. These declarations are conditional on `DELPHI` and `CPU386`.

## Platform integration

### Apus.CPU

[Apus.CPU.pas](Apus.CPU.pas) · [Systems](#systems)

`cpu` is a `TCPU` feature record populated during unit initialization on x86 targets. [Apus.Core](#apuscore) also exposes `cpuFeatures` of type `TCPUFeatures`. Use the record expected by the code you are calling.

### Apus.Android

[Apus.Android.pas](Apus.Android.pas) · [Platform builds](../platform/README.md) · [Systems](#systems)

Android-only JNI and asset access. Call `InitAndroid` first. `appEnv` is thread-local. Pair `AndroidInitThread` with `AndroidDoneThread` on native worker threads.

- Assets — `AndroidListDir`, `AndroidFileExists`, `AndroidLoadFile`, `AndroidLoadFile2`, `AndroidOpenFile`, `AndroidReadFile`, `AndroidCloseFile`, `CopyAssetFile`.
- JNI — `StringFromJavaString`, `JavaString`, `GetMethodID`, `CallMethod`, `NewGlobalRef`, `FreeGlobalRef`, `HandleException`.
- Input and logging — `TKeyboardType`, `ShowVirtualKeyboard`, `HideVirtualKeyboard`, `UpdateVirtualKeyboard`, `LogD`, `LogI`.

## Specialized arithmetic and cryptography

### Apus.LongMath

[Apus.LongMath.pas](Apus.LongMath.pas) · [Systems](#systems)

Fixed-width integer types `TBigInt` and `TBigInt2`. Arithmetic includes `bInc`, `bDec`, `bAdd`, `bSub`, `bNeg`, `bSqr`, `bMult`, `bShr`, `bShl`, `bDiv`, `bMod`, `bPowMod`, `bLastBit`, `IsZero` and `bCmp`. The wider variants use a trailing `2` where available. [Apus.RSA](#apusrsa) uses these types.

### Apus.Crypto

[Apus.Crypto.pas](Apus.Crypto.pas) · [Systems](#systems)

Compatibility routines for existing data formats. `TProtContainer` provides `Create`, `SetSize`, `WriteTo` and `ReadFrom` for obfuscated storage. Other entry points include `MyRand`, `EncryptFast`, `GenMatrix32`, `InvertMatrix32`, `Mult32`, `MultMat32`, `Encrypt32`, `Encrypt32A`, `Decrypt32`, `Decrypt32A`, `CheckSumSlow`, `GenerateKeyPair` and `SHA1`. Qualify `GenerateKeyPair` with the unit name when importing both crypto units.

### Apus.RSA

[Apus.RSA.pas](Apus.RSA.pas) · [Systems](#systems)

Legacy fixed-width routines using [LongMath](#apuslongmath). The unit exposes `GenerateKeyPair`, `GenerateKeyPair2`, `IsPrime`, `IsPrime2`, `GetPrime`, `GetPrime2` and `FillRand`. These entries identify dependencies in existing code. For new security-sensitive features use a maintained cryptographic library.
