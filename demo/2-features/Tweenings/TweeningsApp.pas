// Tweening demo: easing curves and smooth interruptions.
// Copyright (C) 2021 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit TweeningsApp;
interface
 uses Apus.Engine.GameApp,Apus.Engine.API;
 type
  TMainApp=class(TGameApplication)
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;

 var
  application:TMainApp;

implementation
 uses Apus.Core,Apus.Colors,Apus.Geom2D,Apus.Utils,
   Apus.Engine.UI,Apus.Engine.Types,Apus.Engine.Style,Apus.Tweenings;

 const
  CURVE_COUNT=5;
  DURATION=1500; // milliseconds
  TRACK_LEFT=244;
  TRACK_RIGHT=662;
  ROW_TOP=148;
  ROW_HEIGHT=84;
  PAD_LEFT=724;
  PAD_TOP=190;
  PAD_RIGHT=992;
  PAD_BOTTOM=544;
  CURVE_NAMES:array[0..CURVE_COUNT-1] of String8=
   ('Linear','Ease in','Ease out','Ease in/out','Bounce');
  CURVE_COLORS:array[0..CURVE_COUNT-1] of cardinal=
   ($FFB5C5D8,$FF8DD5F1,$FFF7BF78,$FF83DDBB,$FFD4AAFF);

 type
  TMainScene=class(TUIScene)
   curves:array[0..CURVE_COUNT-1] of TSplineFunc;
   positions:array[0..CURVE_COUNT-1] of TTweening;
   point:TTweening;
   target:single;
   pointTarget:TVec2;
   titleFont,bodyFont,smallFont:cardinal;
   procedure Load; override;
   procedure InitGfx; override;
   procedure MoveTo(value:single);
   procedure Reverse;
   procedure onMouseBtn(btn:byte;pressed:boolean); override;
   procedure Render; override;
  end;

procedure TMainApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Tweenings';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(1024,660);
  windowSetup.resizable:=true;
  SetupFixedCanvas(1024,660);
 end;

procedure TMainApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  TMainScene.Create;
  game.SwitchToScene('TMainScene');
 end;

// A custom spline is just a function of time and the two endpoints.
function Bounce(x,x0,x1,y0,y1:single):single;
 var
  u:single;
 begin
  u:=Clamp((x-x0)/(x1-x0),0,1);
  result:=y1-(y1-y0)*abs(cos(u*2.5*Pi))*sqr(1-u);
 end;

procedure TMainScene.Load;
 var
  i:integer;
  btn:TUIButton;
 begin
  curves[0]:=splines.linear;
  curves[1]:=splines.easeIn;
  curves[2]:=splines.easeOut;
  curves[3]:=splines.easeInOut;
  curves[4]:=Bounce;
  target:=0;
  for i:=0 to CURVE_COUNT-1 do positions[i].Assign(target);
  pointTarget.Init((PAD_LEFT+PAD_RIGHT)/2,(PAD_TOP+PAD_BOTTOM)/2);
  point.Assign(pointTarget,2);
  btn:=TUIButton.Create(150,36,UI,'Tween\Reverse').Setup('Run / reverse');
  btn.SetPos(512,86);
  btn.onClickMethod:=Reverse;
 end;

procedure TMainScene.InitGfx;
 begin
  titleFont:=txt.GetFont('Default',18,fsBold);
  bodyFont:=txt.GetFont('Default',10);
  smallFont:=txt.GetFont('Default',9);
 end;

procedure TMainScene.MoveTo(value:single);
 var
  i:integer;
 begin
  target:=value;
  // Retarget each tween even if its previous transition is still running.
  for i:=0 to CURVE_COUNT-1 do
   positions[i].Animate(target,DURATION,curves[i]);
 end;

procedure TMainScene.Reverse;
 begin
  if target<0.5 then MoveTo(1)
   else MoveTo(0);
 end;

procedure TMainScene.onMouseBtn(btn:byte;pressed:boolean);
 var
  x,y:single;
 begin
  if (btn<>1) or not pressed then exit;
  x:=window.mousePos.x;
  y:=window.mousePos.y;
  if (x>=TRACK_LEFT) and (x<=TRACK_RIGHT) and
     (y>=ROW_TOP) and (y<ROW_TOP+ROW_HEIGHT*CURVE_COUNT) then
   MoveTo((x-TRACK_LEFT)/(TRACK_RIGHT-TRACK_LEFT))
  else if (x>=PAD_LEFT) and (x<=PAD_RIGHT) and (y>=PAD_TOP) and (y<=PAD_BOTTOM) then begin
   pointTarget.Init(Clamp(x,PAD_LEFT+14,PAD_RIGHT-14),Clamp(y,PAD_TOP+14,PAD_BOTTOM-14));
   point.AnimateVec(pointTarget,DURATION,splines.easeInOut);
  end;
 end;

procedure TMainScene.Render;
 var
  i,j,y:integer;
  x,goal:single;
  p:TVec2;
  graph:array[0..32] of TVec2;
 begin
  gfx.target.Clear($FF101B2A);
  txt.Write(titleFont,24,20,$FFF3F7FC,'Tweenings',taLeft,toAddBaseline);
  txt.Write(bodyFont,24,60,$FFB7C9DA,'Five easing curves, the same duration (1.5 s).',taLeft,toAddBaseline);
  txt.Write(smallFont,24,100,$FFB7C9DA,'Click a track to set a new target.',taLeft,toAddBaseline);

  goal:=TRACK_LEFT+target*(TRACK_RIGHT-TRACK_LEFT);
  for i:=0 to CURVE_COUNT-1 do begin
   y:=ROW_TOP+i*ROW_HEIGHT;
   draw.FillRRect(24,y,684,y+ROW_HEIGHT-8,$FF1C2C3E,8);
   txt.Write(bodyFont,40,y+12,$FFF3F7FC,CURVE_NAMES[i],taLeft,toAddBaseline);
   // Plot the spline itself; the running tween can compensate for interruptions.
   draw.Rect(152,y+14,218,y+60,$FF455B70);
   for j:=0 to high(graph) do
    graph[j]:=Vec2(152+66*j/high(graph),y+60-46*curves[i](j/high(graph),0,1,0,1));
   draw.Polyline(@graph[0],length(graph),CURVE_COLORS[i]);
   draw.Line(TRACK_LEFT,y+38,TRACK_RIGHT,y+38,$FF597187);
   draw.Line(goal,y+18,goal,y+58,$FF92A5BA);
   x:=TRACK_LEFT+positions[i].Value*(TRACK_RIGHT-TRACK_LEFT);
   draw.FillRRect(x-9,y+29,x+9,y+47,CURVE_COLORS[i],9);
  end;

  draw.FillRRect(708,148,1008,568,$FF1C2C3E,8);
  txt.Write(bodyFont,724,162,$FFF3F7FC,'2D movement (AnimateVec)',taLeft,toAddBaseline);
  draw.FillRRect(PAD_LEFT,PAD_TOP,PAD_RIGHT,PAD_BOTTOM,$FF132131,6);
  for i:=1 to 5 do
   draw.Line(PAD_LEFT+i*(PAD_RIGHT-PAD_LEFT)/6,PAD_TOP,
     PAD_LEFT+i*(PAD_RIGHT-PAD_LEFT)/6,PAD_BOTTOM,$FF263E51);
  for i:=1 to 6 do
   draw.Line(PAD_LEFT,PAD_TOP+i*(PAD_BOTTOM-PAD_TOP)/7,
     PAD_RIGHT,PAD_TOP+i*(PAD_BOTTOM-PAD_TOP)/7,$FF263E51);
  draw.Rect(pointTarget.x-12,pointTarget.y-12,pointTarget.x+12,pointTarget.y+12,$FF92A5BA);
  point.GetValue(p);
  draw.FillRRect(p.x-10,p.y-10,p.x+10,p.y+10,$FF83DDBB,10);

  txt.Write(smallFont,24,588,$FFB7C9DA,
   'Retarget while moving to preserve velocity. Bounce uses a custom spline.',taLeft,toAddBaseline);
  txt.Write(smallFont,724,588,$FFB7C9DA,'Click anywhere in the grid.',taLeft,toAddBaseline);
  inherited;
 end;

end.
