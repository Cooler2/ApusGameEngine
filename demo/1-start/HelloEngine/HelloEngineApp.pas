// First interactive example of the Apus Game Engine framework.
//
// Copyright (C) 2017 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit HelloEngineApp;
interface
 uses Apus.Engine.GameApp,Apus.Engine.API;
 type
  THelloEngineApp=class(TGameApplication)
   constructor Create;
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;

 var
  application:THelloEngineApp;

implementation
 uses SysUtils,Apus.Core,Apus.Geom2D,Apus.Colors,Apus.EventMan,
   Apus.Engine.Types,Apus.Engine.UI,Apus.Engine.Style,Apus.Engine.Sound;

 type
  TMainScene=class(TUIScene)
   orb:TTexture;
   palette:integer;
   procedure Load; override;
   procedure InitGfx; override;
   destructor Destroy; override;
   procedure ChangeColor;
   procedure Render; override;
  end;

constructor THelloEngineApp.Create;
 begin
  inherited;
  SetCurrentDir(BaseDir); // executable directory or bundle Resources
  if DirectoryExists('../demo/1-start/HelloEngine') then
   SetCurrentDir('../demo/1-start/HelloEngine');
 end;

procedure THelloEngineApp.SetupApplication;
 begin
  inherited;
  {$IFDEF SDL}
  requestBackend.platform:=spSDL;
  {$ENDIF}
  appSetup.title:='Hello Engine';
  appSetup.configFile:='hello.ctl';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.resizable:=true;
 end;

procedure THelloEngineApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  TMainScene.Create;
  game.SwitchToScene('TMainScene');
 end;

// Load runs in the loading thread: create the UI here.
procedure TMainScene.Load;
 var
  btn:TUIButton;
 begin
  btn:=TUIButton.Create(180,36,UI,'Hello\Color').Setup('Change color');
  btn.SetPos(UI.clientWidth/2,UI.clientHeight*0.84,pivotCenter).
   SetAnchors(0.5,0.84,0.5,0.84);
  btn.onClickMethod:=ChangeColor;
  btn:=TUIButton.Create(80,30,UI,'Hello\Exit').Setup('Exit');
  btn.SetPos(UI.clientWidth-16,16,pivotTopRight).SetAnchors(1,0,1,0);
  Link('UI\Hello\Exit\OnClick','Engine\Cmd\Exit');
 end;

// InitGfx runs with the graphics context available.
procedure TMainScene.InitGfx;
 begin
  orb:=LoadImageFromFile('orb.png');
 end;

destructor TMainScene.Destroy;
 begin
  FreeImage(orb);
  inherited;
 end;

procedure TMainScene.ChangeColor;
 begin
  palette:=(palette+1) mod 3;
  sound.PlayFile('click.wav'); // plays when built with an audio backend (-dSDLMIX)
 end;

procedure TMainScene.Render;
 const
  colors:array[0..2] of cardinal=($FF69E9FF,$FFFFC47D,$FFD0A0FF);
 var
  i:integer;
  x,y,r,t,a:single;
  orbit:array[0..63] of TVec2;
 begin
  x:=window.canvasWidth/2;
  y:=window.canvasHeight*0.49;
  r:=window.canvasHeight*0.27;
  if r>x*0.65 then r:=x*0.65;
  t:=(CoreTime.Ticks mod 8000)*(2*Pi/8000);
  gfx.target.Clear($FF101B2A);
  for i:=0 to high(orbit) do begin
   a:=2*Pi*i/length(orbit);
   orbit[i]:=Vec2(x+r*cos(a),y+r*0.60*sin(a));
  end;
  draw.Polyline(@orbit[0],length(orbit),(colors[palette] and $FFFFFF) or $70000000,true);
  draw.Centered(x,y,r/100,orb,colors[palette]);
  // The texture is drawn again at different positions along the orbit.
  for i:=12 downto 0 do begin
   a:=t-i*0.05;
   draw.Centered(x+r*cos(a),y+r*0.60*sin(a),r/255,orb,
     (cardinal(255-i*18) shl 24) or (colors[palette] and $FFFFFF));
  end;
  txt.Write(txt.GetFont('Default',26,fsBold),x,window.canvasHeight*0.085,
   $FFF3F7FC,'Hello, Engine!',taCenter,toAddBaseline);
  txt.Write(txt.GetFont('Default',10),x,window.canvasHeight*0.17,
   $FFB8CADB,'A scene, a sprite, text, drawing and a button.',taCenter,toAddBaseline);
  inherited; // render UI above the scene
 end;

end.
