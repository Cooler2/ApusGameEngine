# Foundation API quick reference

[Base manual](README.md) · [Task index](README.md#choose-a-unit) · [All units](README.md#module-overview) · [Engine manual](../manual/README.md)

Use the left column to choose an operation. Each heading links to its
declaring unit. Import `Apus.Core` explicitly for shared types and
`Apus.Strings` for string helpers, even when using `Apus.Lib`.

## [Apus.Core](Apus.Core.pas)

| Task | API and conventions |
|---|---|
| Choose storage | `String8` for UTF-8, `String16` for wide text, `String32` for a zero-based UCS-4 array, `ByteArray` for bytes |
| Bound a value | `Clamp(v,lo,hi)`, `Sat(v)` for 0 to 1, `Lerp` for interpolation |
| Size a block | `NextPow2(v)` rounds up to a power of two, `Pow2(e)` computes two to the power `e`. `AlignUp` and `AlignDown` take a power-of-two alignment. |
| Copy plain data | `Mem.Copy(src,dst,bytes)`, `Mem.Clear(data,bytes)`, `Mem.Equal(a,b,bytes)`. Use Pascal assignment for records with managed fields. |
| Fill repeated values | `Mem.Fill` counts bytes. `FillW`, `FillD`, `FillQ` and `FillF` count elements of the respective types. |
| Change flags | `Bits.SetFlag`, `Clear` and `Modify` take masks. `SetBit` takes an index. `HasAll` and `HasAny` test masks. |
| Extract a packed field | `Bits.GetBits(data,index,size)` starts at bit zero for the least significant bit. Check field bounds before calling it. |
| Measure time | `CoreTime.UTC` for dates, `Ticks` for elapsed milliseconds, `TicksUs` for microseconds, `Timer.Get(t)` for seconds since `Timer.Start(t)` |
| Step a simulation | `TStepClock.Init(rate)`, `Tick` or `Advance(elapsedUs)`, `StepTime`, `Alpha`. `TRandom.Init(seed,stream)` produces repeatable inputs. |
| Share one flag or counter | `Atomic.Load`, `Store`, `Inc`, `Exchange`, `CmpExchange` on naturally aligned storage. `Inc` returns the new value and `Exchange` returns the old one. |

[Timing examples](manual/foundation.md#choose-a-clock) · [Core tests](tests/TestCore.dpr)

## [Apus.Strings](Apus.Strings.pas) and [Apus.Conv](Apus.Conv.pas)

| Task | API and conventions |
|---|---|
| Search a `String8` | `IndexOf` and `Substr` use one-based byte positions. A failed search returns zero. `IndexOf` with `ignoreCase` folds ASCII. |
| Split and join | `Trim`, `Split`, `SplitLines`, `SplitOutsideQuotes`, `SplitEscaped`, `Strings8Helper.Join` |
| Inspect UTF-8 | `UTF8.IsValid`, `UTF8.HasBOM`, `UTF8.CharCount` |
| Change representation | `UTF8.Decode` to `String32`, `UTF8.Encode` back, `UTF8.ToWide` and `FromWide` for wide strings |
| Parse and format | `Conv.ToInt(text,fallback)`, `HexToInt`, `ToFloat`, `ToBool`, `ToStr`, `ToHex`, `FormatSize` |
| Represent bytes | `Conv.EncodeHex`, `DecodeHex`, `HexDump`, `ToBase64`, `FromBase64`. Standard Base64 output uses `+`, `/` and padding. Allow `Length(text)*3 div 4` bytes for decoding. |

[Parsing and validation](manual/foundation.md#parse-and-format-deliberately) · [String tests](tests/TestStrings.dpr) · [Conversion tests](tests/TestConv.dpr)

## [Apus.Types](Apus.Types.pas) and collections

| Task | API and conventions |
|---|---|
| Store a range | `TIntRange` and `TFloatRange` expose `min`, `max` and `Width` (maximum minus minimum). |
| Parse key-value pairs | `TNameValueList.Init`, `HasName`, `Item[name]`, `Save`. `Find` returns -1 on a miss. |
| Read binary data | `TBuffer.CreateFrom(bytes)`, `ReadUInt`, `ReadFlex`, `ReadString`, `Slice`, `BytesLeft`. Retain the source. `Need` raises `EBufferOverrun` on a short buffer. |
| Write binary data | `TWriteBuffer.Init(capacity)`, `WriteUInt`, `WriteFlex`, `WriteStr`, `AsBuffer`. Use the view before modifying the writer. |
| Append and reuse | [TGrowArray<T>](Apus.Containers.pas) · `Reserve`, `Add`, `Count`, `Clear`. Assignment shares backing storage. |
| Find by name or number | [THashMap<T> and THashMapNum<T>](Apus.HashMaps.pas) · `Init`, `Put`, `Get`, `GetDef`, `Remove` |
| Read a file | [Files](Apus.Files.pas) · `LoadAsBytes`, `LoadAsString`, `OpenRead`, `ReadBytes`, `Close` |

[Collection choices](manual/collections.md) · [Binary round trip](manual/storage.md#write-and-read-a-small-file) · [Type tests](tests/TestTypes.dpr)

## [Apus.Threads](Apus.Threads.pas) and dispatch

| Task | API and conventions |
|---|---|
| Protect one invariant | `TLock.Init`, `Enter`, `Leave` in `finally`, `Cleanup` after the last user |
| Separate readers and writers | `TRWLock.EnterRead` / `LeaveRead`, `EnterWrite` / `LeaveWrite`. `TRWLockD` adds diagnostics. |
| Publish completion | `TLightweightEvent.Init`, `SetEvent`, `WaitFor`, `ResetEvent`. All waiters can proceed while set. |
| Wait for a condition | `TCondVar.Wait(lock)` inside a loop, `Signal` for one waiter or `Broadcast` for all. The protected data records the condition. |
| Start one worker | `Thread.Start` returns `IThread`. Poll `Status`, `Progress` and `StatusText`. `Terminate` requests cancellation. `Wait` joins or times out. |
| Report from a worker | `TThreadContext.SetError`, `SetResult` or `SetObject`. Use `IThread.TakeObject` to take ownership. |
| Schedule many jobs | [TWorkPool](Apus.WorkPool.pas) · `Add`, `Cancel`, `WaitIdle`, `Close`. Use key zero for independent items. |
| Deliver a signal | [Apus.EventMan](Apus.EventMan.pas) · `SetEventHandler`, `Signal`, `HandleSignals`, `RemoveEventHandler` |
| Diagnose a stall | `Thread.DumpRegistered`, `Thread.DumpLocks`, `Thread.CheckTimeouts`. [Logger.GetTail](Apus.Log.pas) returns raw bytes and can start inside a UTF-8 sequence. |

[Worker example](manual/runtime.md#run-a-batch) · [Thread tests](tests/TestThreads.dpr) · [Dispatch in an engine application](../manual/jobs.md)
