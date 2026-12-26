# Values, time and UTF-8

[Base manual](../README.md) · [API reference](../foundation_api_ref.md#strings-and-conversion) · [Collections](collections.md)

A simulation can run in a game, a replay viewer and a batch solver. Keep
the clock, random state and inputs explicit so that all three can call
the same update routine.

## Choose a clock

| You need | Use [Apus.Core](../Apus.Core.pas) | Unit or convention |
|---|---|---|
| A timestamp for a saved document | `CoreTime.UTC` | `TDateTime` in UTC. `Now` gives local time. |
| A deadline | `CoreTime.Ticks` | Monotonic milliseconds since startup. Compare differences within one process. |
| A short interval | `CoreTime.TicksUs`, `CoreTime.TicksSec` | Microseconds as `int64` or seconds as `double`. |
| Time spent in one operation | `Timer.Start(t)`, then `Timer.Get(t)` | Keep an `int64` per measurement. The result is in seconds. |
| Simulation steps independent of frame rate | `TStepClock` | Supply elapsed microseconds to `Advance`, or call `Tick` once per update. |

```pascal
program StepCount;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core;

var
  clock:TStepClock;
  steps:integer;
begin
  clock.Init(60);
  steps:=clock.Advance(25000);
  WriteLn(steps,' ',clock.Alpha:0:1);
  steps:=clock.Advance(25000);
  WriteLn(steps,' ',clock.Alpha:0:1);
end.
```

At 60 steps per second, the first 25 ms produce one step with half a
step left over. The next 25 ms produce two. Run your simulation once per
returned step with `clock.StepTime` seconds. Use `Alpha` to interpolate
between the previous and current states when drawing.

`Tick` samples the clock itself and returns zero on its first call.
`Reset` drops the fraction and timing baseline after a pause.
`Init` caps a single elapsed interval at 100,000 µs by default so a
stalled application can recover. Pass zero as the second argument to
account for every microsecond in an offline replay.

For repeatable inputs, give each simulation its own `TRandom` and call
`Init(seed,stream)`. Keep the call order stable. `Int(n)` uses an exclusive
upper bound, `Range(lo,hi)` includes both endpoints and `Float` gives a
value in [0, 1). Use `InitUnique` for variation between runs. Keep random
state private to a worker or synchronize access.

## Read a text field

A `String8` stores UTF-8. Bytes matter when writing a length to disk.
Code points matter when traversing the text. An on-screen selection also
needs the layout of the displayed glyphs.

```pascal
program ReadOptions;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.Strings,Apus.Types,Apus.Conv;

var
  options:TNameValueList;
  title:String8;
  width:int64;
begin
  options:=TNameValueList.Init('width=640;title=Map');
  width:=Conv.ToInt(options.Item['width'],320);
  title:=options.Item['title'].Trim;
  WriteLn(width,' ',title);
end.
```

The result is `640 Map`. `TNameValueList` splits a short list into pairs,
trims each side and searches linearly. `Item` returns an empty string on
a miss. Use `HasName` to distinguish a missing key from an empty value.
Assign the result of `TNameValueList.Init` as shown above. Calling
`options.Init(...)` can discard the result in FPC. To replace the contents
in place, use `options.Load(...)` with a string or an array of pairs.
`Save` and `Load` use literal, nonempty separators. Values containing
the item separator need a different format.
For a persistent document with typed defaults and sections, use
[configuration files](storage.md#settings-and-live-values).

- Import [Apus.Strings](../Apus.Strings.pas) where you call helpers.
  `IndexOf` returns a one-based byte position or zero on a miss.
  `Substr` uses the same coordinates. Slicing at an ASCII separator is
  safe in valid UTF-8. An arbitrary byte limit can split a character.
- `Length` counts bytes. `UTF8.CharCount` counts code points in valid
  input. A combining mark can add a code point to a single displayed
  character. Use [text measurement](../../manual/text_and_dpi.md) to
  fit a label into a control.
- Use `UTF8.IsValid` when accepting bytes as text. Use `UTF8.ToWide`
  and `UTF8.FromWide` at wide-string API boundaries. Keep binary data in
  `ByteArray` or a [buffer](storage.md).
- `SplitLines` handles CR, LF and CRLF. Use `SplitOutsideQuotes` when
  quoted delimiters should stay in a field, or `SplitEscaped` for
  backslash escapes.

## Parse and format deliberately

[Apus.Conv](../Apus.Conv.pas) accepts human input quite liberally.
`Conv.ToInt` returns an `int64`. It accepts a minus sign or a `$` hex
prefix and can collect digits across other characters. For example,
`12px3` yields 123. A fallback handles missing digits. For a strict field
such as a TCP port, first check the allowed characters and length, then
check the numeric range before narrowing the result.

Use `Conv.ToStr` for numbers, `FormatSize` for a display size and
`HexDump` to inspect bytes. `Conv.ToBase64` produces standard padded
Base64. The decoder accepts unpadded data and treats unknown characters
as zero. Validate the alphabet and padding separately for a strict file
format.
