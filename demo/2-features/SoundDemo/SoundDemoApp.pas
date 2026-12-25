// Interactive sound subsystem showcase.
//
// Copyright (C) 2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit SoundDemoApp;
interface
 procedure RunSoundDemo;

implementation
 uses {$IFDEF SDLMIX}SDL2,{$ENDIF}
  SysUtils,Apus.Core,Apus.Conv,Apus.Files,Apus.Log,Apus.EventMan,
  Apus.Engine.GameApp,Apus.Engine.API,Apus.Engine.Types,Apus.Engine.UI,
  Apus.Engine.Style,Apus.Engine.Sound,Apus.Engine.UIWidgets,SoundDemoCommon;

 const
  musicNames:array[0..4] of String8=('TestOGG','TestMP3','TestMOD','TestLoop','TestLoopBad');
  musicCaptions:array[0..4] of String8=('OGG','MP3','MOD','Seamless loop','Clicking loop');
  musicHints:array[0..4] of String8=(
   'Play an OGG track on repeat.',
   'Play the MP3 track once.',
   'Play a tracker module (MOD).',
   'Play the intro once, then loop from 0.5 seconds.',
   'The loop starts 2 ms late. Listen for a click each second.');
  sampleNames:array[0..3] of String8=('Sample','Stereo','Low','Wav');
  sampleCaptions:array[0..3] of String8=('Mono OGG','Stereo OGG','Low rate','WAV');
  sampleHints:array[0..3] of String8=(
   'Play a mono sample. Move Pan to place it left or right.',
   'Play a stereo sample with separate left and right channels.',
   'Compare this low sample rate recording with the other samples.',
   'Play a WAV sample using the settings below.');
  fileNames:array[0..1] of String8=('sampleStereo.ogg','sample.ogg');

 type
  TSoundDemoApp=class(TGameApplication)
   procedure SetupApplication; override;
   procedure InitSound; override;
   procedure CreateScenes; override;
  end;

  TSoundScene=class(TUIScene)
   musicButtons:array[0..4] of TUIButton;
   sampleButtons:array[0..3] of TUIButton;
   fileButtons:array[0..1] of TUIButton;
   musicVolume,soundsVolume,level,pan,speed,duck,frequency:TUISlider;
   musicState,sampleState,fileState,fileCount,duckInfo,toneState:TUILabel;
   musicValue,soundsValue,levelValue,panValue,speedValue,duckValue,freqValue:TUILabel;
   transition,exclusive:TUICheckBox;
   pauseButton:TUIToggleButton;
   lastSample,toneChannel:TChannel;
   fileChannels:array[0..1] of TChannel;
   selectedMusic,selectedSample:String8;
   musicSwitchUntil:int64;
   procedure Load; override;
   procedure Render; override;
   procedure PlayMusic;
   procedure StopMusic;
   procedure PlaySample;
   procedure StopSample;
   procedure SweepSample;
   procedure PlayFile;
   procedure StopGroup;
   procedure UpdateGroup;
   procedure PlayTone;
   procedure StopTone;
   procedure PauseAll;
   procedure ResumeForPlayback;
   procedure SliderChanging(sender:TUISlider);
  end;

 var
  audioReady:boolean=false;
  audioStatus:String8;
  filesPlayed:integer;
  // The audio thread owns access while the stream plays. Storage outlives
  // the scene and is reused only after IsPlaying reports completion.
  tone:TTone;

 procedure OnFilePlayed(event:TEventStr;tag:TTag);
 begin
  Atomic.Inc(filesPlayed);
 end;

 procedure TSoundDemoApp.SetupApplication;
 begin
  inherited;
  {$IFDEF SDL}
  requestBackend.platform:=spSDL;
  {$ENDIF}
  appSetup.title:='SoundDemo';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(1120,720);
  windowSetup.resizable:=true;
  SetupFixedCanvas(1120,720);
 end;

 procedure TSoundDemoApp.InitSound;
 begin
  SetSoundResources;
  {$IFDEF SDLMIX}
  try
   if not Files.Exists(soundConfigFile) then
    raise EError.Create('Sound configuration not found: '+soundConfigFile);
   sound.Init(slDefault,mainWindow.GetHandle);
   audioReady:=true;
   audioStatus:='Audio backend: SDL2_mixer    Output driver: '+String8(SDL_GetCurrentAudioDriver);
   SetEventHandler('SOUND\FILEPLAYED',OnFilePlayed,emInstant);
  except
   on e:Exception do begin
    audioStatus:='Audio backend: SDL2_mixer unavailable - see log';
    Log.Force('[SoundDemo] '+ExceptionMsg(e));
   end;
  end;
  {$ELSE}
  audioStatus:='Audio backend: disabled - build with -dSDLMIX';
  {$ENDIF}
 end;

 procedure TSoundDemoApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  TSoundScene.Create;
  game.SwitchToScene('TSoundScene');
 end;

 function LabelAt(parent:TUIElement;const title,name:String8;x,y,w:single;
   fontSize:integer=10;const color:String8='#DCE7F4'):TUILabel;
 begin
  result:=TUILabel.Create(w,Max(24,fontSize*2),parent,name).Setup(title);
  result.SetPos(x,y);
  result.style.SetAttr('font-size',Conv.ToStr(fontSize));
  result.style.SetAttr('color',color);
 end;

 function Panel(parent:TUIElement;const title,name:String8;x,y,w,h:single):TUIElement;
 begin
  result:=TUIElement.Create(w,h,parent,name);
  result.SetPos(x,y);
  result.style.Assign('fill:#182738; border-color:#354A62; border-width:1; radius:8;');
  LabelAt(result,title,'',16,14,w-32,14,'#FFFFFF');
 end;

 function ButtonAt(parent:TUIElement;const title,name:String8;x,y,w:single;
   handler:TObjProcedure):TUIButton;
 begin
  result:=TUIButton.Create(w,34,parent,name).Setup(title);
  result.SetPos(x,y);
  result.onClickMethod:=handler;
  result.flags.enabled:=audioReady;
 end;

 function CheckAt(parent:TUIElement;const title,name:String8;x,y,w:single;
   checked:boolean;handler:TObjProcedure):TUICheckBox;
 begin
  result:=TUICheckBox.Create(w,28,parent,name).Setup(title,checked);
  result.SetPos(x,y);
  result.onClickMethod:=handler;
  result.flags.enabled:=audioReady;
 end;

 function SliderAt(parent:TUIElement;const title,name:String8;x,y,w,minValue,maxValue,
   step,initial:single;handler:TUISliderEvent;out valueLabel:TUILabel;const hint:String8):TUISlider;
 var
  titleLabel:TUILabel;
 begin
  titleLabel:=LabelAt(parent,title,'',x,y,146);
  titleLabel.hint:=hint;
  result:=TUISlider.Create(w-226,24,parent,name).Setup(minValue,maxValue,step);
  result.SetPos(x+146,y);
  result.value:=initial;
  result.onChanging:=handler;
  result.hint:=hint;
  result.flags.enabled:=audioReady;
  valueLabel:=LabelAt(parent,'',name+'Value',x+w-70,y,70,10,'#9ADCF4');
  valueLabel.hint:=hint;
 end;

 procedure TSoundScene.Load;
 var
  p:TUIElement;
  i:integer;
 begin
  LabelAt(UI,'SoundDemo','Title',20,8,490,22,'#FFFFFF');
  LabelAt(UI,'Playback, mixing and procedural audio','',22,52,640,11,'#B3C9DB');
  LabelAt(UI,audioStatus,'AudioStatus',530,20,570,11,'#9ADCF4');
  pauseButton:=TUIToggleButton.Create(176,30,UI,'PauseAll').Setup('Pause playback');
  pauseButton.SetPos(920,51);
  pauseButton.hint:='Pause or resume all audio.~Starting a new sound also resumes playback.';
  pauseButton.onClickMethod:=PauseAll;
  pauseButton.flags.enabled:=audioReady;

  p:=Panel(UI,'Music','Music',20,94,534,340);
  LabelAt(p,'Configured tracks and music transitions','',16,48,500,10,'#A9BED2');
  for i:=0 to 2 do
   musicButtons[i]:=ButtonAt(p,musicCaptions[i],musicNames[i],16+i*126,80,116,PlayMusic);
  ButtonAt(p,'Stop','StopMusic',394,80,124,StopMusic).hint:=
   'Fade out the music over a quarter of a second.';
  for i:=3 to 4 do
   musicButtons[i]:=ButtonAt(p,musicCaptions[i],musicNames[i],16+(i-3)*252,122,244,PlayMusic);
  for i:=0 to high(musicButtons) do musicButtons[i].hint:=musicHints[i];
  transition:=CheckAt(p,'Fade between tracks','Transition',16,164,470,true,nil);
  transition.hint:='Fade out the current track, then fade in the next.~Each fade takes half a second.';
  musicState:=LabelAt(p,'Stopped','MusicState',16,202,502,11,'#9ADCF4');
  musicVolume:=SliderAt(p,'Music volume','MusicVolume',16,246,502,0,100,1,70,
   SliderChanging,musicValue,
   'Set the normal music volume.~File playback can temporarily lower it.');
  LabelAt(p,'Loop WAV: compare exact and deliberately offset loop points.','',16,294,502,9,'#A9BED2');

  p:=Panel(UI,'Sound effects','Samples',566,94,534,340);
  LabelAt(p,'Play sound events and adjust the latest instance live.','',16,48,502,10,'#A9BED2');
  for i:=0 to 3 do
   sampleButtons[i]:=ButtonAt(p,sampleCaptions[i],sampleNames[i],16+i*126,80,118,PlaySample);
  for i:=0 to high(sampleButtons) do sampleButtons[i].hint:=sampleHints[i];
  soundsVolume:=SliderAt(p,'SFX volume','SoundsVolume',16,126,502,0,100,1,80,
   SliderChanging,soundsValue,
   'Set the overall volume of samples, files and the sine wave.');
  level:=SliderAt(p,'Sample level','SampleLevel',16,160,502,0,100,1,100,
   SliderChanging,levelValue,
   'Adjust the latest sample relative to SFX volume.~New samples start at this level too.');
  pan:=SliderAt(p,'Pan','Pan',16,194,502,-100,100,1,0,SliderChanging,panValue,
   'Move the latest sample left (-100) or right (+100).~Zero centers the sound.');
  speed:=SliderAt(p,'Speed / pitch','Speed',16,228,502,50,200,5,100,SliderChanging,speedValue,
   '100% plays at the original speed and pitch.~200% doubles the speed and raises pitch by one octave.');
  sampleState:=LabelAt(p,'No sample selected','SampleState',16,265,502,10,'#9ADCF4');
  ButtonAt(p,'Pitch sweep','Sweep',16,296,244,SweepSample).hint:=
   'Play the stereo sample at normal speed,~then double its speed over one second.';
  ButtonAt(p,'Stop latest','StopSample',268,296,250,StopSample).hint:=
   'Stop only the most recent sample. Earlier samples keep playing.';

  p:=Panel(UI,'File playback and groups','Files',20,448,534,252);
  duckInfo:=LabelAt(p,'','DuckInfo',16,48,502,10,'#A9BED2');
  fileButtons[0]:=ButtonAt(p,'Stereo file','StereoFile',16,80,158,PlayFile);
  fileButtons[1]:=ButtonAt(p,'Mono file','MonoFile',182,80,158,PlayFile);
  fileButtons[0].hint:='Play or restart the stereo file.~Listen for the change in music volume.';
  fileButtons[1].hint:='Play or restart the mono file.~Listen for the change in music volume.';
  ButtonAt(p,'Stop group','StopGroup',348,80,170,StopGroup).hint:=
   'Stop both files and restore the usual music level.';
  duck:=SliderAt(p,'Keep music at','Duck',16,122,502,0,100,1,20,SliderChanging,duckValue,
   'Start music, then play a file here to hear ducking.~0% mutes music. 100% keeps it unchanged.~Music returns to normal after the last file ends.');
  exclusive:=CheckAt(p,'Exclusive (one file at a time)','Exclusive',16,150,500,true,UpdateGroup);
  exclusive.hint:='On: starting one file stops the other.~Off: stereo and mono files can play together.';
  fileState:=LabelAt(p,'No active files','FileState',16,184,502,10,'#9ADCF4');
  fileCount:=LabelAt(p,'Files completed: 0','FileCount',16,214,502,10,'#A9BED2');
  fileCount.hint:='Counts files that reached the end.~Stopping or restarting a file skips the count.';

  p:=Panel(UI,'Procedural sound','Procedural',566,448,534,252);
  LabelAt(p,'A sine wave generated in the audio callback.','',16,48,502,10,'#A9BED2');
  frequency:=SliderAt(p,'Frequency','Frequency',16,80,502,110,880,10,440,
   SliderChanging,freqValue,
   'Set the pitch of the next tone in hertz.~A tone already playing keeps its pitch.');
  ButtonAt(p,'Play 3 s tone','Tone',16,122,244,PlayTone).hint:=
   'Generate a three-second sine wave at the selected frequency.';
  ButtonAt(p,'Stop tone','StopTone',268,122,250,StopTone).hint:=
   'Fade out the current tone to prevent a click.';
  toneState:=LabelAt(p,'Idle','ToneState',16,170,502,11,'#9ADCF4');
  LabelAt(p,'Stop ramps the stream down to avoid a click.','',16,214,502,10,'#A9BED2');

  SliderChanging(musicVolume);
  SliderChanging(soundsVolume);
  SliderChanging(level);
  SliderChanging(pan);
  SliderChanging(speed);
  SliderChanging(duck);
  SliderChanging(frequency);
 end;

 procedure TSoundScene.PlayMusic;
 var
  i:integer;
 begin
  for i:=0 to high(musicButtons) do
   if TUIButton.Sender=musicButtons[i] then begin
    ResumeForPlayback;
    selectedMusic:=musicCaptions[i];
    if transition.checked then begin
     sound.PlayMusic(musicNames[i],0.5,0.5,0.5,0,true);
     // A delayed track start is not yet a playing channel that Pause can affect.
     musicSwitchUntil:=CoreTime.Ticks+600;
    end else begin
     sound.PlayMusic(musicNames[i],0,0,0,0,true);
     musicSwitchUntil:=0;
    end;
    exit;
   end;
 end;

 procedure TSoundScene.StopMusic;
 begin
  sound.StopMusic(0.25);
 end;

 procedure TSoundScene.PlaySample;
 var
  i:integer;
 begin
  for i:=0 to high(sampleButtons) do
   if TUIButton.Sender=sampleButtons[i] then begin
    ResumeForPlayback;
    selectedSample:=sampleCaptions[i];
    // Set attributes on the returned handle, which may still be pending.
    lastSample:=sound.Play(sampleNames[i],1,pan.value/100,speed.value/100);
    sound.SetChannelVolume(lastSample,level.value/100);
    exit;
   end;
 end;

 procedure TSoundScene.StopSample;
 begin
  sound.StopChannel(lastSample);
 end;

 procedure TSoundScene.SweepSample;
 begin
  ResumeForPlayback;
  selectedSample:='Pitch sweep (1x to 2x)';
  lastSample:=sound.Play('Stereo',1,pan.value/100);
  sound.SetChannelVolume(lastSample,level.value/100);
  sound.SetChannelSpeed(lastSample,2,1);
  speed.value:=200;
  speedValue.caption:='200%';
 end;

 procedure TSoundScene.PlayFile;
 var
  i:integer;
 begin
  for i:=0 to high(fileButtons) do
   if TUIButton.Sender=fileButtons[i] then begin
    ResumeForPlayback;
    // Each button restarts its own file, with group policy shared by both.
    sound.StopFile(soundFolderPath+fileNames[i]);
    fileChannels[i]:=sound.PlayFile(soundFolderPath+fileNames[i],1,'file');
    exit;
   end;
 end;

 procedure TSoundScene.StopGroup;
 begin
  sound.StopGroup('file');
 end;

 procedure TSoundScene.UpdateGroup;
 begin
  sound.SetGroup('file',duck.value/100,exclusive.checked);
 end;

 procedure TSoundScene.PlayTone;
 begin
  ResumeForPlayback;
  if sound.IsPlaying(toneChannel) then exit;
  tone.Init(frequency.value,3);
  toneChannel:=sound.PlayStream(ToneProc,@tone,1);
 end;

 procedure TSoundScene.StopTone;
 var
  ch:TChannel;
 begin
  // Keep the original handle so PlayTone waits for the fade-out to finish.
  ch:=toneChannel;
  sound.StopChannel(ch);
 end;

 procedure TSoundScene.PauseAll;
 begin
  sound.Pause(pauseButton.toggled);
  if pauseButton.toggled then pauseButton.caption:='Resume playback'
   else pauseButton.caption:='Pause playback';
 end;

 // Starting a new playback resumes the paused channels as well.
 procedure TSoundScene.ResumeForPlayback;
 begin
  if not pauseButton.toggled then exit;
  pauseButton.SetToggled(false);
  PauseAll;
 end;

 procedure TSoundScene.SliderChanging(sender:TUISlider);
 var
  valueText:String8;
 begin
  valueText:=Conv.ToStr(round(sender.value));
  if sender=musicVolume then begin
   musicValue.caption:=valueText+'%';
   sound.SetVolume(vtMusic,sender.value/100);
  end else if sender=soundsVolume then begin
   soundsValue.caption:=valueText+'%';
   sound.SetVolume(vtSounds,sender.value/100);
  end else if sender=level then begin
   levelValue.caption:=valueText+'%';
   sound.SetChannelVolume(lastSample,sender.value/100,0.05);
  end else if sender=pan then begin
   panValue.caption:=valueText;
   sound.SetChannelPan(lastSample,sender.value/100,0.05);
  end else if sender=speed then begin
   speedValue.caption:=valueText+'%';
   sound.SetChannelSpeed(lastSample,sender.value/100,0.05);
  end else if sender=duck then begin
   duckValue.caption:=valueText+'%';
   if sender.value=0 then duckInfo.caption:='Music fades to silence while a file plays.'
   else if sender.value=100 then duckInfo.caption:='Music stays at its usual volume while a file plays.'
   else duckInfo.caption:='While a file plays, music fades to '+valueText+'% of its usual volume.';
   UpdateGroup;
  end else if sender=frequency then
   freqValue.caption:=valueText+' Hz';
 end;

 procedure TSoundScene.Render;
 var
  st:String8;
 begin
  gfx.target.Clear($FF101B2A);
  pauseButton.flags.enabled:=audioReady and (CoreTime.Ticks>=musicSwitchUntil);
  if sound.IsMusicPlaying then musicState.caption:='Music active - requested: '+selectedMusic
   else musicState.caption:='Music stopped';
  if selectedSample<>'' then begin
   if sound.IsPlaying(lastSample) then sampleState.caption:='Latest sample: '+selectedSample+' (active)'
    else sampleState.caption:='Latest sample: '+selectedSample+' (ended)';
  end;
  st:='';
  if sound.IsPlaying(fileChannels[0]) then st:='Stereo';
  if sound.IsPlaying(fileChannels[1]) then begin
   if st<>'' then st:=st+' + ';
   st:=st+'Mono';
  end;
  if st='' then fileState.caption:='No active files'
   else fileState.caption:='Playing: '+st;
  fileCount.caption:='Files completed: '+Conv.ToStr(Atomic.Add(filesPlayed,0));
  if sound.IsPlaying(toneChannel) then toneState.caption:='Stream active - '+Conv.ToStr(round(tone.freq))+' Hz'
   else toneState.caption:='Idle';
  inherited;
 end;

 procedure RunSoundDemo;
 var
  application:TSoundDemoApp;
 begin
  SetCurrentDir(BaseDir);
  if Folder.Exists('../demo/2-features/SoundDemo') then SetCurrentDir('../demo/2-features/SoundDemo');
  application:=TSoundDemoApp.Create;
  try
   application.Prepare;
   application.Run;
  finally
   application.Free;
  end;
 end;

end.
