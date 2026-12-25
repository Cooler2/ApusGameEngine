// Shared resources and procedural sine stream for both SoundDemo entry points.
//
// Copyright (C) 2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit SoundDemoCommon;
interface
 uses Apus.Core;

 type
  TTone=record
   freq,duration:single; // Hz, seconds
   phase:double;         // 0..1
   total,left:integer;   // values per channel; -1 = not started
   procedure Init(frequency,seconds:single);
  end;
  PTone=^TTone;

 procedure SetSoundResources;
 function ToneProc(data:PSingle;count,channels,sampleRate:integer;userData:pointer):boolean;

implementation
 uses Apus.Files,Apus.Engine.Sound;

 const TONE_EDGE=0.005; // short attack/release to avoid clicks, in seconds

 procedure SetSoundResources;
 begin
  // Runs from bin64 or the demo directory (also from a packaged resource folder).
  soundFolderPath:='Res/';
  if not Files.Exists(soundFolderPath+'sounds.ctl') then soundFolderPath:=BaseDir+'Res/';
  if not Files.Exists(soundFolderPath+'sounds.ctl') then
   soundFolderPath:=BaseDir+'../demo/2-features/SoundDemo/Res/';
  soundConfigFile:=soundFolderPath+'sounds.ctl';
 end;

 procedure TTone.Init(frequency,seconds:single);
 begin
  freq:=frequency;
  duration:=seconds;
  phase:=0;
  total:=0;
  left:=-1;
 end;

// Stream procedure (audio thread): it touches only the fields of its own tone
function ToneProc(data:PSingle;count,channels,sampleRate:integer;userData:pointer):boolean;
 var
  tone:PTone;
  i,c,edge:integer;
  v,env:single;
 begin
  tone:=userData;
  if tone.left<0 then begin
   tone.total:=round(tone.duration*sampleRate);
   tone.left:=tone.total;
  end;
  edge:=round(TONE_EDGE*sampleRate);
  for i:=1 to count do begin
   v:=0;
   if tone.left>0 then begin
    env:=1;
    if tone.total-tone.left<edge then env:=(tone.total-tone.left)/edge;
    if tone.left<edge then env:=tone.left/edge;
    v:=0.5*env*sin(2*Pi*tone.phase);
    tone.phase:=frac(tone.phase+tone.freq/sampleRate);
    dec(tone.left);
   end;
   for c:=1 to channels do begin
    data^:=v;
    inc(data);
   end;
  end;
  result:=tone.left>0;
 end;

end.
