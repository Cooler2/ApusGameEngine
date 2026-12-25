// Input diagnostics demo for Apus Engine
//
// Screen scaling (HiDPI) shown here: LOGICAL CANVAS.
// SetupLogicalCanvas makes one canvas unit 1/96 inch on any display, so the layout is
// written in plain numbers and the projection scales the whole picture. Text and
// hairlines are still drawn in real pixels, so they stay sharp.
// Good for: layouts drawn by hand (menus, HUD, tools) that should keep their physical
// size everywhere. Not for: output that must stay 1:1 with screen pixels (pixel art,
// images at native size, pixel-exact alignment): at 125%/150% the picture is resampled.
// Other demos show other ways: check which one fits your case before copying.
//
// Copyright (C) 2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit InputDemoApp;
interface
uses Apus.Engine.GameApp,Apus.Engine.API;

type
  TMainApp=class(TGameApplication)
    constructor Create;
    procedure SetupApplication; override;
    procedure SetupGameSettings(var settings:TGameSettings); override;
    procedure CreateScenes; override;
  end;

var
  application:TMainApp;

implementation
uses
  SysUtils,
  Types,
  Apus.Core,
  Apus.Conv,
  Apus.Strings,
  Apus.EventMan,
  Apus.Log,
  Apus.Engine.Keys,
  Apus.Engine.Controller,
  Apus.Engine.Types,
  Apus.Engine.UI,
  Apus.Engine.UITypes,
  Apus.Engine.Style;

type
  TInputLogEntry=record
    t:double;
    kind:string;
    info:string;
  end;

  TMouseSample=record
    t:double;
    x,y:integer;
    buttons:byte;
  end;

  TMainScene=class(TUIScene)
    titleFont,menuFont,hintFont,bodyFont:TFontHandle;
    currentScreen:integer;
    textTopOpt,textBlockOpt:cardinal;

    menuWidth:integer;

    logHead,logCount:integer;
    logs:array[0..255] of TInputLogEntry;

    rawHead,rawCount:integer;
    rawSamples:array[0..11999] of TMouseSample;

    frameHead,frameCount:integer;
    frameSamples:array[0..2047] of TMouseSample;

    moveEventsTotal:integer;
    btnDownEvents,btnUpEvents:integer;
    wheelEventsTotal:integer;
    wheelDeltaTotal:integer;
    lastWheelDelta:integer;
    keyDownEvents,keyUpEvents:integer;
    charEvents:integer;

    secWindowStart:double;
    secMoveEvents,secKeyEvents,secCharEvents,secWheelEvents:integer;
    rateMove,rateKey,rateChar,rateWheel:single;

    lastFrameRawHead:integer;
    rawPerFrame:integer;
    maxRawPerFrame:integer;

    pollingKeyPressCnt:array[0..7] of integer;
    eventKeyDownCnt:array[0..7] of integer;
    traceMode:integer;

    gamepadImage,joystickImage:TTexture;
    controllerEvents:array[low(controllers)..high(controllers)] of integer;
    controllerLastEvent:array[low(controllers)..high(controllers)] of String8;
    navPanel:TUIElement;
    navEnabled,navCustom:TUIToggleButton;
    navValue,navCustomClicks:integer;
    navResult,navTargetResult:TUILabel;
    lastTarget:integer;


    procedure Load; override;
    procedure InitGfx; override;
    destructor Destroy; override;
    procedure SelectScreen(index:integer);
    procedure BuildNavigation;
    procedure UpdateNavigation;
    procedure AddOne;
    procedure AddTen;
    procedure SubtractOne;
    procedure ResetValue;
    function CustomTargetRect(index:integer):TRect;
    function Process:boolean; override;
    procedure ProcessInputBuffers;
    procedure Render; override;
    function onKeyDown(key:TKey;scancode:integer;shift:byte):boolean; override;
    function onKeyUp(key:TKey;scancode:integer;shift:byte):boolean; override;

    procedure UpdateMetrics;
    procedure RebuildFonts;
    procedure HandleInput;
    procedure UpdateStats;

    procedure PushLog(const kind,info:string);
    procedure PushRawSample(x,y:integer;buttons:byte;t:double);
    procedure PushFrameSample(x,y:integer;buttons:byte;t:double);

    procedure DrawMenu(const menuRect:TRect);
    procedure DrawScreenTitle(const contentRect:TRect; const title,subtitle:string);
    procedure DrawTag(x,y:integer;const st:string;color:cardinal=$FFE6EEF8);

    procedure DrawOverview(const contentRect:TRect);
    procedure DrawKeyboardDeep(const contentRect:TRect);
    procedure DrawMouseDeep(const contentRect:TRect);
    procedure DrawHighRateTrace(const contentRect:TRect);
    procedure DrawPollingVsEvents(const contentRect:TRect);
    procedure DrawStress(const contentRect:TRect);
    procedure DrawControllers(const contentRect:TRect);
    procedure DrawControllerCard(const r:TRect;slot:integer);
    procedure DrawNavigation(const contentRect:TRect);
    function GetArea:TRect; override;
  end;

const
  SCREEN_COUNT=8;
  SCREEN_CONTROLLERS=6;
  SCREEN_NAVIGATION=7;
  MENU_WIDTH=360;
  MENU_TOP=76;
  MENU_ITEM_HEIGHT=58;
  CONTENT_PADDING=18;
  SCREEN_TOP_OFFSET=84;

  TRACKED_SCANS:array[0..7] of integer=(Scan.W,Scan.A,Scan.S,Scan.D,Scan.Space,
    Scan.LShift,Scan.LCtrl,Scan.Tab);
  TRACKED_NAMES:array[0..7] of string=('W','A','S','D','Space','LShift','LCtrl','Tab');

  SCREEN_TITLES:array[0..SCREEN_COUNT-1] of string=(
    'Overview',
    'Keyboard Deep',
    'Mouse Deep',
    'High-Rate Trace',
    'Polling vs Events',
    'Stress',
    'Controllers',
    'Gamepad Navigation'
  );

  SCREEN_HINTS:array[0..SCREEN_COUNT-1] of string=(
    'Main state summary (keyboard + mouse + rates)',
    'Buffered key stream from scene.ReadKey()',
    'Mouse buttons/wheel/hover zones',
    'Raw mouse samples vs frame-latched path',
    'Compare polling edges with event counts',
    'Rapid input diagnostics counters',
    'Four controller slots, raw axes and buttons, mapped gamepad state',
    'D-pad navigation across UI widgets and custom points'
  );

var
  sceneMain:TMainScene;

function LMBClicked:boolean;
begin
  result:=Mouse.WasPressed;
end;

// raw KBD\ signals of the platform, to game.log only: what came before the scene callbacks
procedure KbdSignalLogger(event:TEventStr;tag:TTag);
begin
  Log.Msg('signal %s key=%d scan=%d',[event,tag and $FFFF,(tag shr 16) and $FFFF]);
end;

procedure InputEventHandler(event:TEventStr;tag:TTag);
var
  x,y:integer;
  sub:TEventStr;
  t:double;
  slot,button:integer;
  info:String8;
begin
  if sceneMain=nil then exit;
  t:=CoreTime.Ticks*0.001;

  if EventOfClass(event,'MOUSE',sub) then begin
    if sub='MOVE' then begin
      x:=SmallInt(Bits.GetWord(cardinal(tag),0));
      y:=SmallInt(Bits.GetWord(cardinal(tag),1));
      sceneMain.PushRawSample(x,y,window.mouseButtons,t);
      inc(sceneMain.moveEventsTotal);
      inc(sceneMain.secMoveEvents);
      exit;
    end;
    if sub.IndexOf('BTNDOWN')=1 then begin
      inc(sceneMain.btnDownEvents);
      sceneMain.PushLog('MB_DOWN','btn='+Conv.ToStr(tag));
      exit;
    end;
    if sub.IndexOf('BTNUP')=1 then begin
      inc(sceneMain.btnUpEvents);
      sceneMain.PushLog('MB_UP','btn='+Conv.ToStr(tag));
      exit;
    end;
    if sub='SCROLL' then begin
      sceneMain.lastWheelDelta:=integer(tag);
      sceneMain.wheelDeltaTotal:=sceneMain.wheelDeltaTotal+integer(tag);
      inc(sceneMain.wheelEventsTotal);
      inc(sceneMain.secWheelEvents);
      sceneMain.PushLog('WHEEL',Format('delta=%d',[integer(tag)]));
      exit;
    end;
  end;

  if EventOfClass(event,'JOY',sub) or EventOfClass(event,'GAMEPAD',sub) then begin
    slot:=ByteFromTag(tag,1);
    button:=ByteFromTag(tag,0);
    if not (slot in [low(controllers)..high(controllers)]) then exit;
    if not (button in [ord(low(TConButtonType))..ord(high(TConButtonType))]) then exit;
    info:=String8(event);
    if EventOfClass(event,'JOY',sub) then info:=info+' '+GetButtonName(TConButtonType(button));
    inc(sceneMain.controllerEvents[slot]);
    sceneMain.controllerLastEvent[slot]:=info;
    sceneMain.PushLog('PAD',Format('slot=%d %s',[slot+1,info]));
  end;
end;

// Key events now arrive through the synchronous callback pipeline (R-23) instead of
// the removed SCENE\Main\KeyDown/KeyUp signal — see onKeyDown/onKeyUp below.
function TMainScene.onKeyDown(key:TKey;scancode:integer;shift:byte):boolean;
var
  i,keyCode:integer;
begin
  keyCode:=ord(key);
  inc(keyDownEvents);
  inc(secKeyEvents);
  PushLog('KD',Format('key=%d scan=%d (%s)',[keyCode,scancode,Scan.Name(scancode)]));
  if (window.shiftState=0) and (keyCode>=ord(TKey.F1)) and (keyCode<=ord(TKey.F8)) then
    SelectScreen(keyCode-ord(TKey.F1));
  for i:=0 to high(TRACKED_SCANS) do
    if scancode=TRACKED_SCANS[i] then inc(eventKeyDownCnt[i]);
  result:=false; // diagnostic scene: observe but don't consume
end;

function TMainScene.onKeyUp(key:TKey;scancode:integer;shift:byte):boolean;
begin
  inc(keyUpEvents);
  PushLog('KU',Format('key=%d scan=%d (%s)',[ord(key),scancode,Scan.Name(scancode)]));
  result:=false;
end;

constructor TMainApp.Create;
begin
  inherited;
  SetCurrentDir(BaseDir);
  if DirectoryExists('../demo/2-features/InputDemo') then SetCurrentDir('../demo/2-features/InputDemo');
end;

procedure TMainApp.SetupApplication;
begin
  inherited;
  {$IFDEF SDL}
  requestBackend.platform:=spSDL;
  {$ENDIF}
  appSetup.title:='Apus Engine: InputDemo';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(1520,860);
  // all coordinates and sizes are in logical pixels (1/96 inch) on any display
  SetupLogicalCanvas;
end;

procedure TMainApp.SetupGameSettings(var settings:TGameSettings);
begin
  inherited;
  settings.mode:=dmFixedWindow;
end;

procedure TMainApp.CreateScenes;
begin
  inherited;
  ApplyTheme('dark');
  sceneMain:=TMainScene.Create('Main',true,window);
  game.SwitchToScene('Main');
end;

procedure TMainScene.Load;
begin
  secWindowStart:=0;
  currentScreen:=0;
  traceMode:=3;
  textTopOpt:=toAddBaseline;
  textBlockOpt:=toDontTranslate or toWithShadow;
  UpdateMetrics;
  RebuildFonts;
  SetEventHandler('MOUSE\',InputEventHandler,emInstant);
  SetEventHandler('KBD\',KbdSignalLogger,emInstant);
  SetEventHandler('JOY\',InputEventHandler,emInstant);
  SetEventHandler('GAMEPAD\',InputEventHandler,emInstant);
  UI.shape:=TUIShape.shapeEmpty;
  BuildNavigation;
  loaded:=true;
end;

procedure TMainScene.InitGfx;
begin
  gamepadImage:=LoadImageFromFile('res/gamepad.png');
  joystickImage:=LoadImageFromFile('res/joystick.png');
end;

destructor TMainScene.Destroy;
begin
  FreeImage(gamepadImage);
  FreeImage(joystickImage);
  inherited;
end;

procedure TMainScene.SelectScreen(index:integer);
begin
  if currentScreen=index then exit;
  currentScreen:=index;
  navPanel.flags.visible:=index=SCREEN_NAVIGATION;
  if index<>SCREEN_NAVIGATION then begin
    navEnabled.toggled:=false;
    navCustom.toggled:=false;
    UpdateNavigation;
  end;
end;

procedure TMainScene.BuildNavigation;
var
  btn:TUIButton;
begin
  navPanel:=TUIElement.Create(-1,-1,UI,'Navigation');
  navPanel.shape:=TUIShape.shapeEmpty;
  navPanel.SetPos(menuWidth+CONTENT_PADDING+20,CONTENT_PADDING+SCREEN_TOP_OFFSET+10);
  navPanel.flags.visible:=false;

  navEnabled:=TUIToggleButton.Create(210,38,navPanel,'Nav\Enabled').Setup('Enable D-pad navigation',false);
  navEnabled.SetPos(0,0);
  navEnabled.onClickMethod:=UpdateNavigation;
  navCustom:=TUIToggleButton.Create(170,38,navPanel,'Nav\Custom').Setup('Custom points only',false);
  navCustom.SetPos(222,0);
  navCustom.onClickMethod:=UpdateNavigation;
  navResult:=TUILabel.Create(470,36,navPanel,'Nav\Result').Setup('Value: 0');
  navResult.SetPos(0,92);
  navResult.style.SetAttr('font-size','16');

  btn:=TUIButton.Create(180,52,navPanel,'Nav\AddOne').Setup('Add 1');
  btn.SetPos(0,146);
  btn.onClickMethod:=AddOne;
  btn:=TUIButton.Create(180,52,navPanel,'Nav\AddTen').Setup('Add 10');
  btn.SetPos(192,146);
  btn.onClickMethod:=AddTen;
  btn:=TUIButton.Create(180,52,navPanel,'Nav\Subtract').Setup('Subtract 1');
  btn.SetPos(0,212);
  btn.onClickMethod:=SubtractOne;
  btn:=TUIButton.Create(180,52,navPanel,'Nav\Reset').Setup('Reset');
  btn.SetPos(192,212);
  btn.onClickMethod:=ResetValue;

  navTargetResult:=TUILabel.Create(480,36,navPanel,'Nav\TargetResult').Setup('Custom activations: 0');
  navTargetResult.SetPos(520,92);
  navTargetResult.style.SetAttr('font-size','16');
  lastTarget:=-1;
end;

procedure TMainScene.UpdateNavigation;
begin
  if not navEnabled.toggled then game.gamepadNavigationMode:=gnmDisabled
  else if navCustom.toggled then game.gamepadNavigationMode:=gnmCustom
  else game.gamepadNavigationMode:=gnmAuto;
  game.DebugFeature(dfShowNavigationPoints,navEnabled.toggled);
end;

procedure TMainScene.AddOne;
begin
  inc(navValue);
  navResult.caption:='Value: '+Conv.ToStr(navValue);
end;

procedure TMainScene.AddTen;
begin
  inc(navValue,10);
  navResult.caption:='Value: '+Conv.ToStr(navValue);
end;

procedure TMainScene.SubtractOne;
begin
  dec(navValue);
  navResult.caption:='Value: '+Conv.ToStr(navValue);
end;

procedure TMainScene.ResetValue;
begin
  navValue:=0;
  navResult.caption:='Value: 0';
end;

function TMainScene.CustomTargetRect(index:integer):TRect;
var
  x,y,w:integer;
begin
  x:=menuWidth+CONTENT_PADDING+540;
  w:=(window.canvasWidth-CONTENT_PADDING-x-30) div 2;
  x:=x+(index mod 2)*(w+10);
  y:=CONTENT_PADDING+SCREEN_TOP_OFFSET+156+(index div 2)*66;
  result:=Rect(x,y,x+w,y+52);
end;

procedure TMainScene.UpdateMetrics;
begin
  menuWidth:=MENU_WIDTH;
  if menuWidth>window.canvasWidth div 2 then menuWidth:=window.canvasWidth div 2;
  if navPanel<>nil then navPanel.SetPos(menuWidth+CONTENT_PADDING+20,CONTENT_PADDING+SCREEN_TOP_OFFSET+10);
end;

procedure TMainScene.RebuildFonts;
begin
  titleFont:=txt.GetFont('Default',12);
  menuFont:=txt.GetFont('Default',10);
  hintFont:=txt.GetFont('Default',8);
  bodyFont:=txt.GetFont('Default',8);
end;

procedure TMainScene.PushLog(const kind,info:string);
var
  idx:integer;
begin
  idx:=logHead;
  logs[idx].t:=CoreTime.Ticks*0.001;
  logs[idx].kind:=kind;
  logs[idx].info:=info;
  Log.Msg('%-6s %s',[kind,info]); // the same line in game.log
  logHead:=(logHead+1) mod Length(logs);
  if logCount<Length(logs) then inc(logCount);
end;

procedure TMainScene.PushRawSample(x,y:integer;buttons:byte;t:double);
var
  idx:integer;
begin
  idx:=rawHead;
  rawSamples[idx].t:=t;
  rawSamples[idx].x:=x;
  rawSamples[idx].y:=y;
  rawSamples[idx].buttons:=buttons;
  rawHead:=(rawHead+1) mod Length(rawSamples);
  if rawCount<Length(rawSamples) then inc(rawCount);
end;

procedure TMainScene.PushFrameSample(x,y:integer;buttons:byte;t:double);
var
  idx:integer;
begin
  idx:=frameHead;
  frameSamples[idx].t:=t;
  frameSamples[idx].x:=x;
  frameSamples[idx].y:=y;
  frameSamples[idx].buttons:=buttons;
  frameHead:=(frameHead+1) mod Length(frameSamples);
  if frameCount<Length(frameSamples) then inc(frameCount);
end;

function TMainScene.Process:boolean;
begin
  result:=inherited;
  if not loaded then exit; // the menu metrics come from Load
  // input reactions belong here: Render may be skipped, Process runs every frame
  HandleInput;
  ProcessInputBuffers;
end;

procedure TMainScene.HandleInput;
var
  item:integer;
begin
  if IsKeyPressed(Scan.D1) then traceMode:=1;
  if IsKeyPressed(Scan.D2) then traceMode:=2;
  if IsKeyPressed(Scan.D3) then traceMode:=3;

  if LMBClicked and (window.mousePos.x>=0) and (window.mousePos.x<menuWidth) and
     (window.mousePos.y>=MENU_TOP) then begin
    item:=(window.mousePos.y-MENU_TOP) div MENU_ITEM_HEIGHT;
    if (item>=0) and (item<SCREEN_COUNT) then
      SelectScreen(item);
  end;
  if LMBClicked and (currentScreen=SCREEN_NAVIGATION) then
    for item:=0 to 3 do
      if PtInRect(CustomTargetRect(item),Point(window.mousePos.x,window.mousePos.y)) then begin
        lastTarget:=item;
        inc(navCustomClicks);
        navTargetResult.caption:='Custom activations: '+Conv.ToStr(navCustomClicks);
        break;
      end;
end;

procedure TMainScene.UpdateStats;
var
  nowT:double;
begin
  rawPerFrame:=rawHead-lastFrameRawHead;
  if rawPerFrame<0 then rawPerFrame:=rawPerFrame+Length(rawSamples);
  lastFrameRawHead:=rawHead;
  if rawPerFrame>maxRawPerFrame then maxRawPerFrame:=rawPerFrame;

  nowT:=CoreTime.Ticks*0.001;
  if nowT-secWindowStart>=1.0 then begin
    rateMove:=secMoveEvents/(nowT-secWindowStart);
    rateKey:=secKeyEvents/(nowT-secWindowStart);
    rateChar:=secCharEvents/(nowT-secWindowStart);
    rateWheel:=secWheelEvents/(nowT-secWindowStart);
    secWindowStart:=nowT;
    secMoveEvents:=0;
    secKeyEvents:=0;
    secCharEvents:=0;
    secWheelEvents:=0;
  end;
end;

procedure TMainScene.ProcessInputBuffers;
var
  key:cardinal;
  scan,ansi,uCode:integer;
  i:integer;
begin
  repeat
    key:=ReadKey;
    if key=0 then break;
    ansi:=Bits.GetByte(key,0);
    scan:=Bits.GetByte(key,1);
    uCode:=Bits.GetWord(key,1);
    inc(charEvents);
    inc(secCharEvents);
    PushLog('CHAR',Format('ansi=%d scan=%d uni=%d',[ansi,scan,uCode]));
  until false;

  for i:=0 to high(TRACKED_SCANS) do
    if IsKeyPressed(TRACKED_SCANS[i]) then
      inc(pollingKeyPressCnt[i]);
end;

function TMainScene.GetArea:TRect;
begin
  result:=Rect(0,0,window.canvasWidth,window.canvasHeight);
end;

procedure TMainScene.DrawMenu(const menuRect:TRect);
var
  i,top,bottom:integer;
  r:TRect;
  isActive,isHovered:boolean;
  bg,border,txtCol:cardinal;
begin
  draw.FillRect(menuRect.Left,menuRect.Top,menuRect.Right,menuRect.Bottom,$FF1A2230);
  draw.Rect(menuRect.Left,menuRect.Top,menuRect.Right,menuRect.Bottom,$FF3B4B60);

  txt.Write(titleFont,20,25,$FFE8F0FA,'InputDemo Screens',taLeft,toAddBaseline);
  txt.Write(hintFont,20,52,$FFA4B7CE,'Mouse click or keys [F1..F8]',taLeft,toAddBaseline);

  for i:=0 to SCREEN_COUNT-1 do begin
    top:=MENU_TOP+i*MENU_ITEM_HEIGHT;
    bottom:=top+MENU_ITEM_HEIGHT-6;
    r:=Rect(menuRect.Left+12,top,menuRect.Right-12,bottom);
    isActive:=i=currentScreen;
    isHovered:=PtInRect(r,Point(window.mousePos.x,window.mousePos.y));

    if isActive then begin
      bg:=$FF34506D;
      border:=$FF8CB8E8;
      txtCol:=$FFFFFFFF;
    end else
    if isHovered then begin
      bg:=$FF27384D;
      border:=$FF5F7FA5;
      txtCol:=$FFE8EEF8;
    end else begin
      bg:=$FF202C3B;
      border:=$FF3F5168;
      txtCol:=$FFC9D7E8;
    end;

    draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,bg,8);
    draw.RRect(r.Left,r.Top,r.Right,r.Bottom,1,8,border);
    txt.Write(menuFont,r.Left+12,r.Top+18,txtCol,Conv.ToStr(i+1)+'. '+SCREEN_TITLES[i],taLeft,integer(textTopOpt));
  end;
end;

procedure TMainScene.DrawScreenTitle(const contentRect:TRect; const title,subtitle:string);
begin
  draw.FillRect(contentRect.Left,contentRect.Top,contentRect.Right,contentRect.Top+SCREEN_TOP_OFFSET-10,$FF1F2A3A);
  draw.Rect(contentRect.Left,contentRect.Top,contentRect.Right,contentRect.Top+SCREEN_TOP_OFFSET-10,$FF3D5067);
  txt.Write(titleFont,contentRect.Left+14,contentRect.Top+16,$FFEAF2FC,title,taLeft,toAddBaseline);
  txt.Write(hintFont,contentRect.Left+14,contentRect.Top+44,$FFA8BDD5,subtitle,taLeft,toAddBaseline);
end;

procedure TMainScene.DrawTag(x,y:integer;const st:string;color:cardinal=$FFE6EEF8);
var
  h:integer;
begin
  h:=txt.Height(bodyFont);
  draw.FillRect(x-4,y-3,x+txt.Width(bodyFont,st)+4,y+h+3,$50202A38);
  txt.Write(bodyFont,x,y,color,st,taLeft,toAddBaseline);
end;

procedure TMainScene.DrawOverview(const contentRect:TRect);
var
  a,b,c:TRect;
  st:string;
  i,y,maxLines:integer;
  pClient,pScreen:TPoint;
begin
  a:=Rect(contentRect.Left+10,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Left+620,contentRect.Bottom-20);
  b:=Rect(contentRect.Left+640,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Right-10,contentRect.Top+350);
  c:=Rect(contentRect.Left+640,contentRect.Top+370,contentRect.Right-10,contentRect.Bottom-20);
  draw.FillRRect(a.Left,a.Top,a.Right,a.Bottom,$FF202D3D,10);
  draw.FillRRect(b.Left,b.Top,b.Right,b.Bottom,$FF202D3D,10);
  draw.FillRRect(c.Left,c.Top,c.Right,c.Bottom,$FF202D3D,10);

  DrawTag(a.Left+20,a.Top+24,'Keyboard State');
  y:=a.Top+52;
  for i:=0 to high(TRACKED_SCANS) do begin
    st:=Format('%-6s down=%d pressed=%d released=%d  pollCnt=%d evtCnt=%d',
      [TRACKED_NAMES[i],byte(IsKeyDown(TRACKED_SCANS[i])),byte(IsKeyPressed(TRACKED_SCANS[i])),
       byte(IsKeyReleased(TRACKED_SCANS[i])),pollingKeyPressCnt[i],eventKeyDownCnt[i]]);
    txt.Write(bodyFont,a.Left+20,y,$FFE5EDF7,st,taLeft,toAddBaseline);
    inc(y,20);
  end;

  st:=Format('ShiftState=%d  LMB=%d RMB=%d MMB=%d',[window.shiftState,
    byte(Bits.HasAll(window.mouseButtons,mbLeft)),byte(Bits.HasAll(window.mouseButtons,mbRight)),
    byte(Bits.HasAll(window.mouseButtons,mbMiddle))]);
  txt.Write(bodyFont,a.Left+20,y+8,$FFF3D39C,st,taLeft,toAddBaseline);
  st:=Format('Mods: LS=%d RS=%d LC=%d RC=%d LA=%d RA=%d LW=%d RW=%d',
    [byte(Bits.HasAll(window.shiftState,sscShift) and not Bits.HasAll(window.shiftState,sscRShift)),
     byte(Bits.HasAll(window.shiftState,sscRShift)),
     byte(Bits.HasAll(window.shiftState,sscCtrl) and not Bits.HasAll(window.shiftState,sscRCtrl)),
     byte(Bits.HasAll(window.shiftState,sscRCtrl)),
     byte(Bits.HasAll(window.shiftState,sscAlt) and not Bits.HasAll(window.shiftState,sscRAlt)),
     byte(Bits.HasAll(window.shiftState,sscRAlt)),
     byte(Bits.HasAll(window.shiftState,sscWin) and not Bits.HasAll(window.shiftState,sscRWin)),
     byte(Bits.HasAll(window.shiftState,sscRWin))]);
  txt.Write(bodyFont,a.Left+20,y+28,$FFF3D39C,st,taLeft,toAddBaseline);

  DrawTag(b.Left+20,b.Top+24,'Input Summary');
  pClient:=Point(window.mousePos.x,window.mousePos.y);
  pClient:=window.CanvasToClient(pClient);
  pScreen:=pClient;
  window.ClientToScreen(pScreen);
  txt.Write(bodyFont,b.Left+20,b.Top+52,$FFE5EDF7,
    Format('Mouse game: (%d,%d) old=(%d,%d)',[window.mousePos.x,window.mousePos.y,window.oldMousePos.x,window.oldMousePos.y]),taLeft,toAddBaseline);
  txt.Write(bodyFont,b.Left+20,b.Top+72,$FFE5EDF7,
    Format('Mouse window(client): (%d,%d)',[pClient.X,pClient.Y]),taLeft,toAddBaseline);
  txt.Write(bodyFont,b.Left+20,b.Top+92,$FFE5EDF7,
    Format('Mouse screen: (%d,%d)',[pScreen.X,pScreen.Y]),taLeft,toAddBaseline);
  txt.Write(bodyFont,b.Left+20,b.Top+122,$FFE5EDF7,
    Format('Window: %dx%d render=%dx%d',[window.clientWidth,window.clientHeight,window.canvasWidth,window.canvasHeight]),taLeft,toAddBaseline);
  txt.Write(bodyFont,b.Left+20,b.Top+152,$FFE5EDF7,
    Format('Events total: move=%d wheel=%d keyDown=%d keyUp=%d char=%d',
      [moveEventsTotal,wheelEventsTotal,keyDownEvents,keyUpEvents,charEvents]),taLeft,toAddBaseline);
  txt.Write(bodyFont,b.Left+20,b.Top+172,$FFE5EDF7,
    Format('Rates (/sec): move=%.1f wheel=%.1f key=%.1f char=%.1f',
      [rateMove,rateWheel,rateKey,rateChar]),taLeft,toAddBaseline);
  txt.Write(bodyFont,b.Left+20,b.Top+192,$FFE5EDF7,
    Format('Samples/frame: now=%d max=%d',[rawPerFrame,maxRawPerFrame]),taLeft,toAddBaseline);
  txt.Write(bodyFont,b.Left+20,b.Top+222,$FFF3D39C,
    Format('FPS: %.1f  SmoothFPS: %.1f',[window.timings.fps,window.timings.smoothFps]),taLeft,toAddBaseline);

  draw.FillRect(c.Left+20,c.Top+44,c.Right-20,c.Bottom-20,$30233A53);
  DrawTag(c.Left+24,c.Top+20,'Last Events');
  y:=c.Top+54;
  maxLines:=(c.Bottom-26-y) div 20;
  if maxLines<0 then maxLines:=0;
  for i:=0 to maxLines-1 do begin
    if i>=logCount then break;
    st:=logs[(logHead-1-i+Length(logs)) mod Length(logs)].kind+'  '+
      Format('%.3f',[logs[(logHead-1-i+Length(logs)) mod Length(logs)].t])+'  '+
      logs[(logHead-1-i+Length(logs)) mod Length(logs)].info;
    txt.Write(bodyFont,c.Left+24,y,$FFD8E7F8,st,taLeft,toAddBaseline);
    inc(y,20);
  end;
end;

procedure TMainScene.DrawKeyboardDeep(const contentRect:TRect);
var
  r:TRect;
  i,y,idx,maxLines:integer;
  st:string;
begin
  r:=Rect(contentRect.Left+10,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Right-10,contentRect.Bottom-20);
  draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,$FF202D3D,10);
  DrawTag(r.Left+20,r.Top+24,'Buffered Char Stream (scene.ReadKey) + onKeyDown/onKeyUp callbacks');

  txt.Write(bodyFont,r.Left+20,r.Top+52,$FFE5EDF7,
    Format('Totals: keyDown=%d keyUp=%d char=%d',[keyDownEvents,keyUpEvents,charEvents]),taLeft,toAddBaseline);
  txt.Write(bodyFont,r.Left+20,r.Top+72,$FFE5EDF7,
    'Fields: [kind] [time] [payload]',taLeft,toAddBaseline);

  y:=r.Top+102;
  maxLines:=(r.Bottom-24-y) div 20;
  if maxLines<0 then maxLines:=0;
  for i:=0 to maxLines-1 do begin
    if i>=logCount then break;
    idx:=(logHead-1-i+Length(logs)) mod Length(logs);
    st:=Format('%-6s %8.3f  %s',[logs[idx].kind,logs[idx].t,logs[idx].info]);
    txt.Write(bodyFont,r.Left+20,y,$FFD8E7F8,st,taLeft,toAddBaseline);
    inc(y,20);
  end;
end;

procedure TMainScene.DrawMouseDeep(const contentRect:TRect);
var
  a,b:TRect;
  zone1,zone2:TRect;
  c1,c2:cardinal;
  st:string;
  pClient,pScreen:TPoint;
begin
  a:=Rect(contentRect.Left+10,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Left+720,contentRect.Bottom-20);
  b:=Rect(contentRect.Left+740,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Right-10,contentRect.Bottom-20);
  draw.FillRRect(a.Left,a.Top,a.Right,a.Bottom,$FF202D3D,10);
  draw.FillRRect(b.Left,b.Top,b.Right,b.Bottom,$FF202D3D,10);

  DrawTag(a.Left+20,a.Top+24,'Mouse Zones / Buttons');
  txt.Write(bodyFont,a.Left+20,a.Top+48,$FFE5EDF7,'Move cursor through zones, click buttons 1..5, use wheel.',taLeft,toAddBaseline);
  zone1:=Rect(a.Left+50,a.Top+120,a.Left+330,a.Top+330);
  zone2:=Rect(a.Left+380,a.Top+120,a.Right-50,a.Top+330);
  c1:=$404890C0;
  c2:=$4060A060;
  if PtInRect(zone1,Point(window.mousePos.x,window.mousePos.y)) then c1:=$70A0D8FF;
  if PtInRect(zone2,Point(window.mousePos.x,window.mousePos.y)) then c2:=$70A8F0A8;
  draw.FillRRect(zone1.Left,zone1.Top,zone1.Right,zone1.Bottom,c1,12);
  draw.FillRRect(zone2.Left,zone2.Top,zone2.Right,zone2.Bottom,c2,12);
  draw.RRect(zone1.Left,zone1.Top,zone1.Right,zone1.Bottom,2,12,$FFE8F4FF);
  draw.RRect(zone2.Left,zone2.Top,zone2.Right,zone2.Bottom,2,12,$FFE8F4FF);
  DrawTag(zone1.Left+16,zone1.Top+18,'Hover Zone A (enter/leave test)');
  DrawTag(zone2.Left+16,zone2.Top+18,'Hover Zone B (independent area)');

  st:=Format('Btn events: down=%d up=%d',[btnDownEvents,btnUpEvents]);
  txt.Write(bodyFont,a.Left+20,a.Top+360,$FFE5EDF7,st,taLeft,toAddBaseline);
  txt.Write(bodyFont,a.Left+20,a.Top+380,$FFE5EDF7,
    Format('Wheel: lastDelta=%d events=%d totalDelta=%d rate=%.1f/s',
      [lastWheelDelta,wheelEventsTotal,wheelDeltaTotal,rateWheel]),taLeft,integer(textTopOpt));
  txt.Write(bodyFont,a.Left+20,a.Top+400,$FFE5EDF7,
    Format('Mouse buttons mask: %d',[window.mouseButtons]),taLeft,integer(textTopOpt));
  txt.Write(bodyFont,a.Left+20,a.Top+420,$FFE5EDF7,
    Format('L=%d R=%d M=%d X1=%d X2=%d',
      [byte(Bits.HasAll(window.mouseButtons,1)),byte(Bits.HasAll(window.mouseButtons,2)),
       byte(Bits.HasAll(window.mouseButtons,4)),byte(Bits.HasAll(window.mouseButtons,8)),
       byte(Bits.HasAll(window.mouseButtons,16))]),taLeft,integer(textTopOpt));
  pClient:=Point(window.mousePos.x,window.mousePos.y);
  pClient:=window.CanvasToClient(pClient);
  pScreen:=pClient;
  window.ClientToScreen(pScreen);
  txt.Write(bodyFont,a.Left+20,a.Top+448,$FFF3D39C,
    Format('Pos game=(%d,%d) client=(%d,%d) screen=(%d,%d)',
      [window.mousePos.x,window.mousePos.y,pClient.X,pClient.Y,pScreen.X,pScreen.Y]),taLeft,integer(textTopOpt));

  DrawTag(b.Left+20,b.Top+24,'Recent Raw Mouse Samples');
  txt.Write(bodyFont,b.Left+20,b.Top+52,$FFE5EDF7,
    Format('Raw samples: %d  move events total: %d',[rawCount,moveEventsTotal]),taLeft,integer(textTopOpt));
  txt.Write(bodyFont,b.Left+20,b.Top+72,$FFE5EDF7,
    'Fields: [time] [x,y] [buttons]',taLeft,integer(textTopOpt));

  st:='';
  if rawCount>0 then begin
    st:=Format('Last sample: t=%.3f x=%d y=%d b=%d',[
      rawSamples[(rawHead-1+Length(rawSamples)) mod Length(rawSamples)].t,
      rawSamples[(rawHead-1+Length(rawSamples)) mod Length(rawSamples)].x,
      rawSamples[(rawHead-1+Length(rawSamples)) mod Length(rawSamples)].y,
      rawSamples[(rawHead-1+Length(rawSamples)) mod Length(rawSamples)].buttons]);
  end;
  txt.Write(bodyFont,b.Left+20,b.Top+92,$FFF3D39C,st,taLeft,integer(textTopOpt));

  st:=Format('rates: move=%.1f/s, samples/frame=%d (max=%d)',[rateMove,rawPerFrame,maxRawPerFrame]);
  txt.Write(bodyFont,b.Left+20,b.Top+112,$FFD8E7F8,st,taLeft,integer(textTopOpt));
  txt.Write(bodyFont,b.Left+20,b.Top+140,$FF9BB0C8,
    'Note: X1/X2 require platform support for'#13#10' WM_XBUTTON* (Windows) or SDL buttons 4/5.',taLeft,integer(textTopOpt));
end;

procedure TMainScene.DrawHighRateTrace(const contentRect:TRect);
var
  area,plotRect:TRect;
  nowT,fromT,traceWindow:double;
  i,idx:integer;
  x1,y1,x2,y2:single;
  hasPrev:boolean;
  sx,sy:single;
  sampleCnt,frameCnt:integer;
  st:string;
  smp:TMouseSample;
  prevX,prevY:single;
  modeName:string;
begin
  area:=Rect(contentRect.Left+10,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Right-10,contentRect.Bottom-20);
  draw.FillRRect(area.Left,area.Top,area.Right,area.Bottom,$FF202D3D,10);

  plotRect:=Rect(area.Left+20,area.Top+96,area.Right-20,area.Bottom-24);
  draw.FillRect(plotRect.Left,plotRect.Top,plotRect.Right,plotRect.Bottom,$FF1B2636);
  draw.RRect(plotRect.Left,plotRect.Top,plotRect.Right,plotRect.Bottom,1,8,$FF516883);
  DrawTag(area.Left+24,area.Top+14,'High-Rate Mouse Trace');
  case traceMode of
    1:modeName:='raw only (1)';
    2:modeName:='frame only (2)';
  else
    modeName:='raw + frame (3)';
  end;
  txt.Write(bodyFont,area.Left+24,area.Top+46,$FFE5EDF7,'Mode '+modeName+'; press [1..3] to switch.');
  txt.Write(bodyFont,area.Left+24,area.Top+68,$FFE5EDF7,'Traces are drawn in absolute game coords; clipped by plot area.');

  nowT:=CoreTime.Ticks*0.001;
  traceWindow:=2.5;
  fromT:=nowT-traceWindow;
  prevX:=0;
  prevY:=0;

  hasPrev:=false;
  sampleCnt:=0;
  for i:=0 to rawCount-1 do begin
    idx:=(rawHead-rawCount+i+Length(rawSamples)) mod Length(rawSamples);
    smp:=rawSamples[idx];
    if smp.t<fromT then continue;
    sx:=smp.x;
    sy:=smp.y;
    if (sx<plotRect.Left) or (sx>plotRect.Right) or (sy<plotRect.Top) or (sy>plotRect.Bottom) then begin
      hasPrev:=false;
      continue;
    end;
    if hasPrev and (traceMode<>2) then
      draw.Line(prevX,prevY,sx,sy,$FF60E4FF);
    prevX:=sx;
    prevY:=sy;
    hasPrev:=true;
    inc(sampleCnt);
  end;

  hasPrev:=false;
  frameCnt:=0;
  for i:=0 to frameCount-1 do begin
    idx:=(frameHead-frameCount+i+Length(frameSamples)) mod Length(frameSamples);
    smp:=frameSamples[idx];
    if smp.t<fromT then continue;
    sx:=smp.x;
    sy:=smp.y;
    if (sx<plotRect.Left) or (sx>plotRect.Right) or (sy<plotRect.Top) or (sy>plotRect.Bottom) then begin
      hasPrev:=false;
      continue;
    end;
    if hasPrev and (traceMode<>1) then
      draw.Line(prevX,prevY,sx,sy,$FFFFD070);
    prevX:=sx;
    prevY:=sy;
    hasPrev:=true;
    inc(frameCnt);
  end;

  x1:=area.Left+24; y1:=area.Bottom-10;
  x2:=x1+70; y2:=y1;
  draw.Line(x1,y1,x2,y2,$FF60E4FF);
  txt.Write(bodyFont,round(x2+8),round(y1+4),$FFDCEEFE,'raw event samples');
  draw.Line(x1+230,y1,x1+280,y1,$FFFFD070);
  txt.Write(bodyFont,round(x1+288),round(y1+4),$FFEFE4C0,'frame-latched path');

  st:=Format('window=%.1fs rawSamples=%d frameSamples=%d rawRate=%.1f/s maxRawPerFrame=%d mode=%s',
    [traceWindow,sampleCnt,frameCnt,rateMove,maxRawPerFrame,modeName]);
  txt.Write(bodyFont,area.Left+24,area.Top+86,$FFE5EDF7,st);
end;

procedure TMainScene.DrawPollingVsEvents(const contentRect:TRect);
var
  r:TRect;
  i,y:integer;
  st:string;
  col:cardinal;
begin
  r:=Rect(contentRect.Left+10,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Right-10,contentRect.Bottom-20);
  draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,$FF202D3D,10);
  DrawTag(r.Left+20,r.Top+24,'Polling(IsKeyPressed) vs Callback(onKeyDown)');

  y:=r.Top+56;
  for i:=0 to high(TRACKED_SCANS) do begin
    if Abs(pollingKeyPressCnt[i]-eventKeyDownCnt[i])<=1 then
      col:=$FFB4E5B4
    else
    if Abs(pollingKeyPressCnt[i]-eventKeyDownCnt[i])<=4 then
      col:=$FFF3D39C
    else
      col:=$FFFFB0A0;

    st:=Format('%-6s poll=%d  event=%d  delta=%d',
      [TRACKED_NAMES[i],pollingKeyPressCnt[i],eventKeyDownCnt[i],pollingKeyPressCnt[i]-eventKeyDownCnt[i]]);
    txt.Write(bodyFont,r.Left+20,y,col,st,taLeft,integer(textTopOpt));
    inc(y,20);
  end;

  txt.Write(bodyFont,r.Left+20,r.Bottom-26,$FF9BB0C8,
    'green=close, yellow=moderate mismatch, red=large mismatch',taLeft,integer(textTopOpt));
end;

procedure TMainScene.DrawStress(const contentRect:TRect);
var
  r:TRect;
  st:string;
begin
  r:=Rect(contentRect.Left+10,contentRect.Top+SCREEN_TOP_OFFSET,contentRect.Right-10,contentRect.Bottom-20);
  draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,$FF202D3D,10);
  DrawTag(r.Left+20,r.Top+24,'Stress Snapshot');

  st:=Format('moveEvents=%d keyDown=%d keyUp=%d char=%d rawSamples=%d logs=%d',
    [moveEventsTotal,keyDownEvents,keyUpEvents,charEvents,rawCount,logCount]);
  txt.Write(bodyFont,r.Left+20,r.Top+56,$FFE5EDF7,st,taLeft,integer(textTopOpt));
  txt.Write(bodyFont,r.Left+20,r.Top+76,$FFE5EDF7,
    Format('wheelEvents=%d lastWheel=%d wheelTotal=%d rateWheel=%.1f/s',
      [wheelEventsTotal,lastWheelDelta,wheelDeltaTotal,rateWheel]),taLeft,integer(textTopOpt));
  txt.Write(bodyFont,r.Left+20,r.Top+96,$FFE5EDF7,
    Format('rateMove=%.1f rateKey=%.1f rateChar=%.1f raw/frame now=%d max=%d',
      [rateMove,rateKey,rateChar,rawPerFrame,maxRawPerFrame]),taLeft,integer(textTopOpt));

  draw.FillRect(r.Left+20,r.Top+132,r.Right-20,r.Bottom-24,$30233A53);
  DrawTag(r.Left+24,r.Top+148,'Usage');
  txt.Write(bodyFont,r.Left+24,r.Top+174,$FFD8E7F8,'1) Move mouse in circles: check High-Rate Trace raw continuity',taLeft,toAddBaseline);
  txt.Write(bodyFont,r.Left+24,r.Top+194,$FFD8E7F8,'2) Scroll wheel up/down: verify WHEEL events and deltas',taLeft,toAddBaseline);
  txt.Write(bodyFont,r.Left+24,r.Top+214,$FFD8E7F8,'3) Hold/release keys rapidly: compare Polling vs Events',taLeft,toAddBaseline);
  txt.Write(bodyFont,r.Left+24,r.Top+234,$FFD8E7F8,'4) Click/drag in Mouse Deep zones: verify button transitions',taLeft,toAddBaseline);
  txt.Write(bodyFont,r.Left+24,r.Top+254,$FFD8E7F8,'5) Keyboard Deep logs buffered ReadKey stream',taLeft,toAddBaseline);
end;

procedure TMainScene.DrawControllerCard(const r:TRect;slot:integer);
const
  typeNames:array[TGameControllerType] of String8=('Available','Unknown','Joystick','Gamepad','Wheel');
  mappedButtons:array[0..12] of TConButtonType=(
    btButtonA,btButtonB,btButtonX,btButtonY,btButtonLeftShoulder,btButtonRightShoulder,
    btButtonBack,btButtonGuide,btButtonStart,btButtonDPadUp,btButtonDPadDown,btButtonDPadLeft,btButtonDPadRight);
  mappedLabels:array[0..12] of String8=('A','B','X','Y','LB','RB','Back','Guide','Start','Up','Down','Left','Right');
var
  con:TGameController;
  x,y,i,rightX,boxW,barX:integer;
  value:single;
  icon:TTexture;
  col:cardinal;

  procedure KeyBox(ax,ay,w:integer;const caption:String8;pressed:boolean);
  var
    color:cardinal;
  begin
    color:=$FF344659;
    if pressed then color:=$FF297B68;
    draw.FillRRect(ax,ay,ax+w,ay+22,color,4);
    txt.WriteC(hintFont,ax+w*0.5,ay+4,$FFE8F0FA,caption,toAddBaseline);
  end;

  procedure Stick(cx,cy:integer;const caption:String8;ax,ay:single);
  begin
    draw.FillRRect(cx-26,cy-26,cx+26,cy+26,$FF182432,6);
    draw.Line(cx-24,cy,cx+24,cy,$FF516883);
    draw.Line(cx,cy-24,cx,cy+24,$FF516883);
    draw.FillRRect(cx+ax*21-5,cy+ay*21-5,cx+ax*21+5,cy+ay*21+5,$FF78C5F2,5);
    txt.WriteC(hintFont,cx,cy+30,$FFA8BDD5,caption,toAddBaseline);
    txt.Write(bodyFont,cx+35,cy-15,$FFE5EDF7,UTF8.Format('X %+.2f',[ax]),taLeft,toAddBaseline);
    txt.Write(bodyFont,cx+35,cy+5,$FFE5EDF7,UTF8.Format('Y %+.2f',[ay]),taLeft,toAddBaseline);
  end;

begin
  con:=controllers[slot]; // snapshot of the state latched by the platform
  draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,$FF202D3D,10);
  x:=r.Left+16;
  y:=r.Top+16;
  col:=$FF9BB0C8;
  if con.controllerType<>gcUnplugged then col:=$FF8FE4B8;
  txt.Write(titleFont,x,y,col,UTF8.Format('Slot %d  |  %s',[slot+1,typeNames[con.controllerType]]),taLeft,toAddBaseline);
  icon:=joystickImage;
  if con.controllerType in [gcUnplugged,gcGamepad] then icon:=gamepadImage;
  if icon<>nil then draw.Inside(r.Right-64,r.Top+8,r.Right-12,r.Top+56,icon);
  if con.controllerType=gcUnplugged then begin
    txt.Write(bodyFont,x,y+36,$FF9BB0C8,'Waiting for a controller.',taLeft,toAddBaseline);
    exit;
  end;

  txt.Write(bodyFont,x,y+30,$FFE5EDF7,txt.FitText(bodyFont,con.name,r.Width-86),taLeft,toAddBaseline);
  txt.Write(hintFont,x,y+52,$FFA8BDD5,UTF8.Format('Axes: %d (8 raw slots)   Buttons: %d (16 raw bits)',
    [con.numAxes,con.numButtons]),taLeft,toAddBaseline);
  txt.Write(bodyFont,x,y+76,$FFEAF2FC,'Raw axes',taLeft,toAddBaseline);
  barX:=x+100;
  for i:=0 to Min(con.numAxes-1,ord(atAxis7)) do begin
    value:=con.axes[TConAxisType(i)];
    txt.Write(bodyFont,x,y+98+i*21,$FFE5EDF7,UTF8.Format('%d  %+.3f',[i,value]),taLeft,toAddBaseline);
    draw.FillRect(barX,y+101+i*21,barX+98,y+112+i*21,$FF17212B);
    draw.Line(barX+49,y+100+i*21,barX+49,y+113+i*21,$FF64798F);
    draw.FillRect(Min(barX+49,barX+49+value*49),y+102+i*21,
      Max(barX+49,barX+49+value*49),y+111+i*21,$FF78C5F2);
  end;

  rightX:=x+218;
  txt.Write(bodyFont,rightX,y+76,$FFEAF2FC,'Raw buttons',taLeft,toAddBaseline);
  boxW:=(r.Right-rightX-16-7*4) div 8;
  for i:=0 to Min(con.numButtons-1,ord(btButton15)) do
    KeyBox(rightX+(i mod 8)*(boxW+4),y+98+(i div 8)*26,boxW,Conv.ToStr(i),con.GetButton(TConButtonType(i)));

  if con.controllerType=gcGamepad then begin
    txt.Write(bodyFont,rightX,y+154,$FFEAF2FC,'Mapped gamepad buttons',taLeft,toAddBaseline);
    boxW:=(r.Right-rightX-16-4*4) div 5;
    for i:=0 to high(mappedButtons) do
      KeyBox(rightX+(i mod 5)*(boxW+4),y+176+(i div 5)*25,boxW,mappedLabels[i],con.GetButton(mappedButtons[i]));
    // Stick axes are mapped by the SDL game controller API, separately from raw device axes.
    Stick(rightX+26,y+275,'Left',con.axes[atLeftX],con.axes[atLeftY]);
    Stick(rightX+170,y+275,'Right',con.axes[atRightX],con.axes[atRightY]);
  end;
  txt.Write(hintFont,x,r.Bottom-24,$FFA8BDD5,txt.FitText(hintFont,
    'Events '+Conv.ToStr(controllerEvents[slot])+'  '+controllerLastEvent[slot],r.Width-32),taLeft,toAddBaseline);
end;

procedure TMainScene.DrawControllers(const contentRect:TRect);
var
  x,y,w,h,slot:integer;
  status:String8;
begin
  if systemPlatform.GetPlatformName='spSDL' then
    status:='SDL backend  |  Connect or unplug a device to inspect its state and button events.'
  else
    status:='Controllers use SDL. Rebuild with build.cmd InputDemo -dSDL to enable device input.';
  txt.Write(bodyFont,contentRect.Left+12,contentRect.Top+SCREEN_TOP_OFFSET-4,$FFB5CADF,status,taLeft,toAddBaseline);
  w:=(contentRect.Width-30) div 2;
  h:=(contentRect.Height-SCREEN_TOP_OFFSET-44) div 2;
  for slot:=low(controllers) to high(controllers) do begin
    x:=contentRect.Left+10+(slot mod 2)*(w+10);
    y:=contentRect.Top+SCREEN_TOP_OFFSET+22+(slot div 2)*(h+10);
    DrawControllerCard(Rect(x,y,x+w,y+h),slot);
  end;
end;

procedure TMainScene.DrawNavigation(const contentRect:TRect);
const
  targetNames:array[0..3] of String8=('Blue','Green','Orange','Purple');
  targetColors:array[0..3] of cardinal=($FF365E8E,$FF287B61,$FF995A30,$FF71528A);
var
  r:TRect;
  i,x,y:integer;
  modeText:String8;
begin
  x:=contentRect.Left+20;
  y:=contentRect.Top+SCREEN_TOP_OFFSET+10;
  modeText:='Navigation disabled';
  if game.gamepadNavigationMode=gnmAuto then modeText:='Navigation: automatic UI points + custom points';
  if game.gamepadNavigationMode=gnmCustom then modeText:='Navigation: custom points only';
  if systemPlatform.GetPlatformName<>'spSDL' then
    modeText:=modeText+'  |  Device input requires SDL (-dSDL)';
  txt.Write(bodyFont,x,y+52,$FFB5CADF,modeText,taLeft,toAddBaseline);
  txt.Write(bodyFont,x,y+78,$FFA8BDD5,'UI widgets (automatic points)',taLeft,toAddBaseline);
  txt.Write(bodyFont,x+520,y+78,$FFA8BDD5,'Drawn targets (manual points)',taLeft,toAddBaseline);

  for i:=0 to high(targetNames) do begin
    r:=CustomTargetRect(i);
    draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,targetColors[i],8);
    if (i=lastTarget) or PtInRect(r,Point(window.mousePos.x,window.mousePos.y)) then
      draw.RRect(r.Left,r.Top,r.Right,r.Bottom,2,8,$FFE8F0FA);
    txt.WriteC(menuFont,(r.Left+r.Right)*0.5,r.Top+15,$FFFFFFFF,targetNames[i],toAddBaseline);
    if navEnabled.toggled then
      game.DPadCustomPoint((r.Left+r.Right)*0.5,(r.Top+r.Bottom)*0.5);
  end;
  txt.Write(bodyFont,x,y+310,$FFE5EDF7,'D-pad moves between points. A or B activates a target.',taLeft,toAddBaseline);
  txt.Write(bodyFont,x,y+336,$FFA8BDD5,'Try automatic mode, then custom-only mode. Mouse clicks work on both groups.',taLeft,toAddBaseline);
  txt.Write(bodyFont,x,y+362,$FFA8BDD5,'Red markers show the navigation points collected by the engine.',taLeft,toAddBaseline);
end;

procedure TMainScene.Render;
var
  menuRect,contentRect:TRect;
  t:double;
begin
  UpdateMetrics;

  UpdateStats;

  t:=CoreTime.Ticks*0.001;
  PushFrameSample(window.mousePos.x,window.mousePos.y,window.mouseButtons,t);

  gfx.target.Clear($FF151C27);

  menuRect:=Rect(0,0,menuWidth-1,window.canvasHeight-1);
  contentRect:=Rect(menuWidth+CONTENT_PADDING,CONTENT_PADDING,
    window.canvasWidth-CONTENT_PADDING-1,window.canvasHeight-CONTENT_PADDING-1);

  txt.BeginBlock(textBlockOpt);
  try
    DrawMenu(menuRect);
    DrawScreenTitle(contentRect,SCREEN_TITLES[currentScreen],SCREEN_HINTS[currentScreen]);

    case currentScreen of
      0:DrawOverview(contentRect);
      1:DrawKeyboardDeep(contentRect);
      2:DrawMouseDeep(contentRect);
      3:DrawHighRateTrace(contentRect);
      4:DrawPollingVsEvents(contentRect);
      5:DrawStress(contentRect);
      SCREEN_CONTROLLERS:DrawControllers(contentRect);
      SCREEN_NAVIGATION:DrawNavigation(contentRect);
    end;

    if currentScreen<SCREEN_CONTROLLERS then
      txt.Write(hintFont,contentRect.Left+12,contentRect.Bottom-10,$FF9BB0C8,
        'Tip: switch screens with mouse or [F1..F8], trace mode [1..3] on High-Rate screen',taLeft,toAddBaseline);
  finally
    txt.EndBlock;
  end;
  inherited;
end;

end.
