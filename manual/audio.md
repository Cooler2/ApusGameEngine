# Sound, music and streams

[Manual](README.md) · Part V · [Next](networking.md)

Use the global `sound:ISoundSystem` in [Apus.Engine.Sound](../Apus.Engine.Sound.pas).
It accepts playback commands from application threads. A sound thread
handles them. The playback handle you get back can already be used to
change volume or speed while the start command is still pending.

| Need | Call | Identifier |
|---|---|---|
| A short effect used many times | `sound.Play` | Event in `SoundEvents` |
| A background track with transitions | `sound.PlayMusic` | Entry in `Music` |
| A voice line or a recording picked by the user | `sound.PlayFile` | File path and optional group |
| Samples generated as playback proceeds | `sound.PlayStream` | Callback and a pointer to its state |

## Enable output and verify the device

The desktop backend is [SDL2_mixer](../Apus.Engine.SoundSDL.pas).
The window backend is a separate choice. You can use a native Windows
window and SDL2_mixer together.

1. Enable `SDLMIX` in project defines, or add `-dSDLMIX` to the project's
   FPC options and rebuild. [SoundDemo](../demo/2-features/SoundDemo)
   enables it in both `build.cfg` and the Delphi project. Provide the SDL2
   and SDL2_mixer runtime libraries for the executable's architecture.
2. Set `soundFolderPath` to the folder containing the audio files, with
   a trailing separator. Set `soundConfigFile` to the path of a readable
   configuration file. Do this before `sound.Init`. The backend checks
   for a configuration even when you only intend to play individual files.
3. In a `TGameApplication` override `InitSound` if you need different paths.
   The inherited method calls `sound.Init(slDefault,mainWindow.GetHandle)`.
   Application destruction calls `sound.Done`. A console program performs
   both calls itself. See [RunConsole](../demo/2-features/SoundDemo/SoundDemo.dpr).
4. Look for `[SDL_MIX] Device: driver=` in the log. It identifies the SDL
   output driver, sample rate and channel count. The demo displays the
   backend and driver separately. A silent build can still have an assigned
   `sound` interface. Missing configuration and a build without a backend
   each produce a log entry and leave playback inactive.

With assets under `Res/` relative to the application's working directory,
the override can be this small. Include `Apus.Engine.Sound` in `uses`.

```pascal
procedure TMainApp.InitSound;
begin
  soundFolderPath:='Res/';
  soundConfigFile:=soundFolderPath+'sounds.ctl';
  inherited;
end;
```

[SetSoundResources](../demo/2-features/SoundDemo/SoundDemoCommon.pas)
also handles resources beside the executable and in the demo source tree.
Keep the packaged location explicit when building your own application.

## Configure and play

Open [sounds.ctl](../demo/2-features/SoundDemo/Res/sounds.ctl). An effect
can be a filename or a record with defaults for volume and pan. Two events
can use the same sample with different defaults. `Settings.PreloadSamples`
selects files to load in advance. Preload frequent short effects if their
first playback would otherwise cause a delay.

The following calls use the demo's event and music names.
Declare `effect:TChannel` for the playback you want to control.

```pascal
sound.SetVolume(vtMusic,0.6);
sound.SetVolume(vtSounds,1.0);
sound.PlayMusic('TestOGG',0,0,0);
effect:=sound.Play('Stereo',1,-0.5,1);
sound.SetChannelVolume(effect,0.5,0.2);
```

- Music and effects have separate volume controls. The API takes factors
  from 0 to 1. The configuration expresses `volume` or `vol` as percentages.
- `Play` multiplies the configured volume and speed and adds the supplied
  pan. Negative pan moves left. Doubling speed also raises pitch and
  shortens playback. The final call above fades this playback to half
  its starting level over 0.2 seconds.
- `PlayMusic` takes fade-out duration, delay before starting the next
  track and fade-in duration, all in seconds. SDL2_mixer has a single
  music stream. Starting another track replaces the old one. For a full
  fade-out, allow it to finish before starting the next track.
  For looped material, `loopTime` specifies the loop start in seconds and
  `loopPos` in samples. Compare the three loop entries in the demo.
- `StopChannel(effect)` clears that variable. If several instances overlap,
  keep separate handles to control them independently.

## Temporarily lower music during speech

A file group controls what happens to music while any member plays.
The slider **Keep music at** in [SoundDemo](../demo/2-features/SoundDemo/SoundDemoApp.pas)
sets the fraction of the normal music level to retain. This temporary
reduction is called *ducking*.

```pascal
sound.SetGroup('voice',0.2,true);
sound.PlayFile(soundFolderPath+'sampleStereo.ogg',1,'voice');
```

With the music slider at 60%, retaining 20% gives a combined factor of
0.12 before track-specific gain. The voice stays at its own level.
Use 0 for silence under speech and 1 for unchanged music. The final
`true` makes the group exclusive, so a new voice replaces the previous
one. With overlapping groups the lowest active factor wins. Music fades
back when the last affected file finishes or is stopped.

`Sound\FilePlayed\<path>` reports a natural end. `StopFile` and
`StopGroup` suppress that notification for stopped files. A queue of voice
lines therefore needs an explicit cancellation path. An `emInstant` handler
can run on the sound thread. Use a queued event for UI work.

## Stream lifetime

A `TSoundStreamProc` writes `count*channels` interleaved `Single` values
in the range −1 to 1. Use the actual `sampleRate` argument. The callback
runs on the audio thread. Avoid allocation, logging and waiting for
application locks. Returning false ends the stream after this buffer.

Stopping a stream starts a short fade. Save a copy of the channel handle
before calling `StopChannel` and keep `userData` alive until `IsPlaying`
on the copy becomes false. Alternatively keep the state until `sound.Done`
returns. [ToneProc](../demo/2-features/SoundDemo/SoundDemoCommon.pas)
shows the buffer layout and phase carried between calls.

## Reproducible check

From the repository root on Windows x64, run the following in PowerShell.

```powershell
.\build.cmd SoundDemo
.\bin64\SoundDemo.exe 11 12 w3500 check:played=1
```

This sets a group policy, plays one file, waits 3500 ms and checks for
one natural end. Expect `check:played=1 - ok` and exit code 0. This checks
the playback path. To hear the balance, launch without arguments, start
music, then play a grouped file at 0%, 20% and 100% retention.

**Next** · [Networking](networking.md)
