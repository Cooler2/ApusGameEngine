// Main runtime unit of the engine
//
// IMPORTANT: Nevertheless BasicGame is implemented as class, it is
//            NOT thread-safe itself i.e. does not allow multiple instances!
//            (at least between Run/Stop calls)
//            If you want to access private data (buffers, images) from other
//            threads, use your own synchronization methods
//
// Copyright (C) 2003-2013 Apus Software (https://github.com/Cooler2/ApusGameEngine)
// Author: Ivan Polyacov (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

{$IFDEF IOS}{$S-}{$ENDIF}
{$R-}
unit Apus.Engine.Game;
interface
uses Classes, Apus.Core, Apus.Threads, Apus.Engine.Types, Apus.Engine.Window, Apus.Engine.API,
  Apus.Engine.DebugOverlays;

var
 onFrameDelay:integer=0; // Sleep this time every frame
 disableDRT:boolean=false; // render straight to the backbuffer: no default RT, no surface scaling/present blit
 useDepthTexture:boolean=false; // when default RT is used, allocate a depth buffer texture instead of regular depth buffer
 minRedrawIntervalMs:integer=100; // force frame redraw at least once per interval (0=disabled)

type
 { TGame }
 TGame=class(TGameBase)
  constructor Create(systemPlatform:ISystemPlatform;gfxSystem:IGraphicsSystem);
  procedure Run; override; // start the engine (create the window, switch the display mode etc.)
  {$IFDEF DARWIN}
  procedure RunCurrentThread; // run window/event/render lifecycle on the calling OS thread
  procedure AllowMainThreadExit; // control lifecycle finished; graphics may be finalized
  {$ENDIF}
  procedure Stop; override; // stop and release all resources (Run is required to start again)
  destructor Destroy; override; // stops automatically if it was not done

  procedure SwitchToAltSettings; override; // Alt+Enter

  // Events
  // This method is called from the main loop before every attempt to render a frame, even if the program is inactive or the device is lost
  function OnFrame:boolean; override; // true means something on the screen has to change, so the screen must be redrawn. Otherwise no redraw is done (mouse movement is tracked separately)
  procedure RenderFrame; override; // this method must render a frame into the backbuffer

  // Scenes
  procedure SwitchToScene(name:string); override;
  procedure ShowWindowScene(name:string;modal:boolean=true); override;
  procedure HideWindowScene(name:string); override;

  // Cursors
  procedure RegisterCursor(CursorID,priority:integer;cursorHandle:TCursorHandle); override;
  function GetCursorForID(cursorID:integer):TCursorHandle; override;
  procedure ToggleCursor(CursorID:integer;state:boolean=true); override;
  procedure HideAllCursors; override;

  procedure FLog(st:string); override;
  function GetStatus(n:integer):string; override;
  procedure FireMessage(st:string8;severity:integer=msgInfo); override;
  procedure DebugFeature(feature:TDebugFeature;enable:boolean); override;
  procedure ToggleDebugFeature(feature:TDebugFeature);

  procedure Lock; override;
  procedure Unlock; override;

  // Set the flags requesting a screenshot (JPEG or PNG)
  procedure RequestScreenshot(saveAsJpeg:boolean=true); override;
  procedure RequestFrameCapture(obj:TObject=nil); override;

  // Utility functions
  procedure WaitFor(pb:PBoolean;msg:string=''); override;

  // Keyboard events utility functions
  procedure SuppressKbdEvent; override;



  // Multi-window
  function AddWindow(settings:TGameSettings;const name:String8=''):TWindow; override;
  procedure RemoveWindow(wnd:TWindow); override;
  procedure RenderScenesForWindow(wnd:TWindow);
  procedure StopExtraWindows;

  procedure SetSettings(s:TGameSettings); override; // this method changes the display mode or its parameters
  function GetSettings:TGameSettings; override; // returns the current display mode and its parameters

  procedure DPadCustomPoint(x,y:single); override;

 protected
  useMainThread:boolean; // true - launch "main" thread with main loop,
                         // false - no main thread, catch frame events
  canExitNow:boolean; // flag that deinitialization can start now
  mainLoopExitRequested:boolean;
  params,newParams:TGameSettings;
  altWidth,altHeight:integer; // saved window size for Alt+Enter
  mainThread:IThread;
  mainThreadErrorMsg:string8;
  controlThreadId:TThreadIdent;
  cursors:array of TObject;
  crSect:TLock;

  curPrior:integer; // priority of the currently displayed cursor
  wndCursor:TCursorHandle; // current system cursor
  suppressCharEvent:boolean; // suppress next keyboard event (to avoid duplicated handle of both CHAR and KEY events)
  hotkeyDown:array[0..Scan.Count-1] of boolean; // keys taken by an internal hotkey: their repeats and release are dropped too

  avgTime,avgTime2:double;
  timerFrame:cardinal;

  customPoints,activeCustomPoints:array of TPoint; // custom navigation points
  gamepadMousePressed:boolean; // A/B share one emulated left mouse button

  defaultFontsDPI:single; // canvas DPI the built-in font handles were built for

  // Debug utilities
  debug:TDebugState; // one debug layer for all windows
  debugWindow:TWindow; // the debug layer is drawn here: the last activated window (nil - the main one)

  procedure ApplyNewSettings; virtual; // apply newParams to params - must be called from main thread!
  procedure SetVSync(divider:integer);

  // call only from the main thread
  procedure InitGraph; virtual; // initialize graphics (switch the display mode and so on)
  procedure InitDefaultResources; virtual;
  // (Re)build the built-in font handles for the current canvas DPI. Called on
  // startup and whenever the surface changes the size of a canvas unit.
  procedure UpdateDefaultFonts; virtual;
  procedure AfterInitGraph; virtual; // called after graphics initialization
  // Set window size/style/position
  //procedure ConfigureMainWindow; virtual;
  // Set up rendering
  // Configure the subordinate objects/interfaces (Painter, UI etc.)
  // Called after initialization and when the window size, rendering area or mode changes
  procedure InitMainLoop; virtual;

  procedure FrameLoop; virtual; // One iteration of the frame loop
  procedure RenderAndPresentFrame; virtual; // May be called from the message handlers
  procedure PresentFrame; virtual;  // Displays back buffer
  procedure DoneGraph; virtual; // finalize graphics
  procedure DrawCursor; virtual;
  procedure DrawOverlays; virtual;

  // find the scene that should receive keyboard input signals
  function TopmostSceneForKbd:TGameScene; virtual;

  // Events
  // Called when ENGINE\* event is fired
  procedure onEngineEvent(event:String8;tag:NativeInt); virtual;
  // Called when ENGINE\CMD\* event is fired
  procedure onCmdEvent(event:String8;tag:NativeInt); virtual;
  // Called when KBD\* event is fired
  procedure onKbdEvent(event:String8;tag:NativeInt); virtual;
  // Called when JOYSTICK\* event is fired
  procedure onJoystickEvent(event:String8;tag:NativeInt); virtual;
  // Called when GAMEPAD\* event is fired
  procedure onGamepadEvent(event:String8;tag:NativeInt); virtual;

  // Event processors
  procedure CharEntered(charCode,scanCode:integer); virtual;
  procedure KeyPressed(keyCode,scanCode:integer;pressed:boolean=true); virtual;
  procedure Activate(activeState:boolean); virtual;

  // Utils
  procedure CreateDebugLogs; virtual;
  // Draw magnified part of the screen under mouse
  procedure DrawMagnifier; virtual;
  // Internal hotkeys such as PrintScreen, Alt+F1 etc. True if a hotkey fired: the key
  // then doesn't reach the scenes
  function HandleInternalHotkeys(keyCode:integer;pressed:boolean):boolean; virtual;

  procedure HandleGamepadNavigation;
  procedure PrepareRun;
  procedure MainThreadLoop;
 end;

 // For use from the main thread
 procedure Delay(time:integer);

implementation
 uses Types, SysUtils, TypInfo, Apus.Engine.CmdProc, Apus.Images, Apus.FastGFX, Apus.Engine.ImageTools,
      Apus.Engine.Resources,
      Apus.EventMan, Apus.Engine.Scene, Apus.Engine.UI, Apus.Engine.UITypes, Apus.Engine.UIScene,
      Apus.Publics, Apus.GfxFormats, Apus.Engine.TextDraw,
      Apus.Engine.Controller,
  Apus.Colors,
  Apus.Engine.RobotAPI,
  Apus.Engine.Notifications,
  Apus.Files,
  Apus.Lib,
  Apus.Utils,
  Apus.Strings
  {$IFDEF DEBUG},Apus.Engine.UIInspector{$ENDIF}
  {$IFDEF MSWINDOWS},Windows{$ENDIF};

type

 TGameCursor=class
  ID:integer;
  priority:integer;
  handle:TCursorHandle;
  visible:boolean;
 end;

 TVarTypeGameClass=class(TVarTypeStruct)
  class function GetField(variable:pointer;fieldName:string8;out varClass:TVarClass):pointer; override;
  class function ListFields:string8; override;
 end;

 // Startup context for extra window render thread.
 // Ownership: lives in AddWindow stack frame while AddWindow synchronously waits for startup result.
 PExtraWindowContext=^TExtraWindowContext;
TExtraWindowContext=record
  settings:TGameSettings;
  name:String8; // TWindow.name of the new window
  callerReleasedMainContext:boolean; // true when AddWindow was called from main render thread
  resultWnd:TWindow; // set by thread when window is created
  startDone:boolean; // set by thread when startup is finished (success or failure)
  startFailed:boolean;
  errorMsg:string;
 end;

var
 gameEx:TGame;
 perfValues:array[1..16] of int64;
 perfMeasures:array[1..16] of double;
 extraWindowCount:integer=0; // number of active extra windows (secondary render threads)
 extraWindowCounter:integer=0; // for automatic extra window names
 addWindowBusy:integer=0; // serialize AddWindow startup to avoid concurrent shared-context handshakes

{$IFDEF FREETYPE}
 // Default vector font is Open Sans
 {$I defaultFont.inc}
{$ELSE}
 // Default raster fonts (exact sizes are 6.0, 7.0 and 9.0)
 {$I defaultFont8.inc}
 {$I defaultFont10.inc}
 {$I defaultFont12.inc}
{$ENDIF}


// TODO: move to Apus.Profiling when profiling API migration is complete.
procedure StartMeasure(id:integer); inline;
begin
 if (id<low(perfValues)) or (id>high(perfValues)) then exit;
 perfValues[id]:=CoreTime.Ticks;
end;

// TODO: move to Apus.Profiling when profiling API migration is complete.
function EndMeasure(id:integer):double; inline;
var
 d:int64;
begin
 if (id<low(perfValues)) or (id>high(perfValues)) then exit(0);
 d:=CoreTime.Ticks-perfValues[id];
 result:=d;
 perfMeasures[id]:=result;
end;

// TODO: move to Apus.Profiling when profiling API migration is complete.
function EndMeasure2(id:integer):double; inline;
var
 d:double;
begin
 if (id<low(perfValues)) or (id>high(perfValues)) then exit(0);
 d:=CoreTime.Ticks-perfValues[id];
 result:=d;
 perfMeasures[id]:=perfMeasures[id]*0.9+d*0.1;
end;

{ TGame }

procedure TGame.HandleGamepadNavigation;
var
 scene:TUIScene;
 procedure Traverse(e:TUIElement);
  var
   child:TUIElement;
   pnt:TPoint;
  begin
   if e=nil then exit;
   with e do begin
    if not (flags.enabled and flags.visible) then exit;
    pnt:=GetPosOnScreen.CenterPoint;
    if e is TUIButton then activeCustomPoints:=activeCustomPoints+[pnt];
    for child in children do Traverse(child);
   end;
  end;
begin
 if gamepadNavigationMode=gnmDisabled then begin
  if gamepadMousePressed then begin
   window.PlatformCancelGesture;
   gamepadMousePressed:=false;
  end;
  if (length(customPoints)>0) or (length(activeCustomPoints)>0) then begin
   Lock;
   try
    customPoints:=nil;
    activeCustomPoints:=nil;
   finally
    Unlock;
   end;
  end;
  exit;
 end;
 window.LockState; // walks the UI tree (called after Present, which is outside the lock)
 Lock;
 try
  activeCustomPoints:=customPoints;
  SetLength(customPoints,0);
  if gamepadNavigationMode=gnmAuto then begin
   // Add clickable UI objects
   if window.topmostScene is TUIScene then scene:=TUIScene(window.topmostScene)
    else exit;
   Traverse(scene.UI);
  end;
 finally
  Unlock;
  window.UnlockState;
 end;
end;

function TGame.HandleInternalHotkeys(keyCode:integer; pressed:boolean):boolean;
 procedure ToggleDebugOverlay(n:integer);
  begin
   if debug.overlay=n then debug.overlay:=0
    else debug.overlay:=n;
  end;
 function DebugOverlayHotkeyActive:boolean;
  begin
   result:=(debugHotkey<>0) and Bits.HasAll(window.shiftState,debugHotkey);
  end;
begin
  result:=false;
  if pressed then begin
   // Alt+Enter - switch display settings
   if (TKey(keyCode and $FF)=TKey.Enter) and (window.shiftstate and sscAlt>0) and params.altEnter then
      if (params.mode<>params.altMode) and
         (params.altMode<>dmNone) then begin
       SwitchToAltSettings;
       result:=true;
      end;

   // Alt+F11
   if (TKey(keyCode and $FF)=TKey.F11) and Bits.HasAll(window.shiftState,sscAlt) then begin
     SetVSync(params.VSync xor 1); // toggle vsync
     if params.VSync>0 then ShowToast('VSync: ON',TToastKind.Success)
      else ShowToast('VSync: OFF',TToastKind.Warning);
     result:=true;
   end;

   // F12 or PrintScreen - screenshot (JPEG), Alt+F12 - (loseless)
   if (TKey(keyCode and $FF)=TKey.PrintScreen) or (TKey(keyCode and $FF)=TKey.F12) then begin
     RequestScreenshot(not Bits.HasAll(window.shiftState,sscAlt));
     result:=true;
   end;

   if DebugOverlayHotkeyActive then begin
     if TKey(keyCode and $FF)=TKey.F1 then begin
       if debug.overlay=0 then begin
        debug.overlay:=1;
        DebugFeature(dfShowFPS,true);
       end else begin
        debug.overlay:=0;
        debug.features:=[];
       end;
       result:=true;
     end else
     if TKey(keyCode and $FF)=TKey.F3 then begin
       ToggleDebugFeature(dfShowMagnifier);
       result:=true;
     end;
   end;

   // [Alt]+[1] .. [Alt]+[9] - switch debug overlay when enabled
   if (debug.overlay>0) and (TKey(keyCode and $FF) in [TKey.D1..TKey.D9]) and Bits.HasAll(window.shiftState,sscAlt) then begin
    debug.overlay:=1+keyCode-byte(TKey.D1);
    result:=true;
   end;

   // Shift+Alt+F1 - Create debug logs
   if (TKey(keyCode and $FF)=TKey.F1) and
      (window.shiftState and sscAlt>0) and
      (window.shiftState and sscShift>0) then begin
     CreateDebugLogs;
     result:=true;
   end;
  end;
end;

procedure TGame.RequestScreenshot(saveAsJpeg:boolean=true);
begin
 window.LockState;
 try
  window.capture.RequestScreenshot(saveAsJpeg);
 finally
  window.UnlockState;
 end;
end;

procedure TGame.RequestFrameCapture(obj:TObject=nil);
begin
 window.LockState;
 try
  window.capture.RequestFrame(obj);
 finally
  window.UnlockState;
 end;
end;

procedure TGame.ApplyNewSettings;
begin
 params:=newParams;
 if (params.mode=dmFullScreen) and ((altWidth=0) or (altHeight=0)) then begin
  // save size for windowed mode
  altWidth:=params.width;
  altHeight:=params.height;
 end;

 if running then begin // parameters changed while running
  Log.Msg('Change mode to: %s, %d x %d',[params.mode.ToString,params.width,params.height]);
  window.SetSurfaceConfig(params.surface);
  window.Configure(params);
  window.ProcessMessages;
  if gfx.target<>nil then gfx.target.Backbuffer;
  window.ApplyPendingSurface; // the scenes get onResize if the surface changed
 end;
end;

procedure TGame.SetVSync(divider: integer);
begin
 if (mainThread<>nil) and not mainThread.IsCurrent then begin
  Signal('ENGINE\Cmd\SetSwapInterval',divider);
  exit;
 end;
 params.VSync:=divider;
 if gfx.config.SetVSyncDivider(divider) then exit;
 if window.SetVSync(divider) then exit;
 Log.Warn('Failed to set VSync: no method available');
end;

procedure TGame.SetSettings(s: TGameSettings);
begin
 if not systemPlatform.canChangeSettings then exit;
 newParams:=s;
 if useMainThread and (mainThread=nil) then begin
  ApplyNewSettings; exit;
 end;
 if (mainThread=nil) or not mainThread.IsCurrent then
  Signal('Engine\CMD\ChangeSettings')
 else
  ApplyNewSettings;
end;

procedure TGame.CharEntered(charCode,scanCode:integer);
var
 scene:TGameScene;
 key:cardinal;
 wst:WideString;
 ast:AnsiString;
begin
  if window.ConsumeHotkeyText(scanCode) then exit;
  if suppressCharEvent then begin
   suppressCharEvent:=false; exit;
  end;
  if window.shiftstate and sscBaseMask=sscCtrl then exit; // Ignore Ctrl+*

  // Send to active scene
  scene:=TopmostSceneForKbd;
  if scene<>nil then begin
   // TODO: lossy Unicode→ANSI conversion — non-ASCII chars may produce empty ast,
   // causing ast[1] access to read garbage. Rework to use charcode directly.
   wst:=WideChar(charcode);
   ast:=AnsiString(wst);
   if length(ast)=0 then exit;
   key:=byte(ast[1])+(scancode and $FF) shl 8+(charcode and $FFFF) shl 16;
   scene.WriteChar(key);
  end;
end;

procedure TGame.KeyPressed(keyCode,scanCode:integer;pressed:boolean=true);
var
 scene:TGameScene;
begin
  ASSERT((scanCode>=0) and (scanCode<Scan.Count));
  // a release of a key that is not down is dropped
  if not window.KeyTransition(scanCode,TKey(keyCode and $FF),pressed) then exit;
  // A key taken by an internal hotkey doesn't reach the scenes: neither the press
  // nor its auto-repeats (they don't fire the hotkey again) nor the release
  if (scanCode>0) and hotkeyDown[scanCode] then begin
   if not pressed then hotkeyDown[scanCode]:=false;
   exit;
  end;
  if HandleInternalHotkeys(keyCode,pressed) then begin
   if scanCode>0 then hotkeyDown[scanCode]:=true;
   exit;
  end;
  // Buffer the key event (down or up) into the kbd-topmost scene.
  // The engine drains it before Process via TGameScene.PumpInput → DispatchKey.
  scene:=TopmostSceneForKbd;
  if scene<>nil then
   scene.WriteKey(cardinal(keyCode and $FF) or (cardinal(scanCode and $FFFF) shl 8) or (cardinal(ord(pressed)) shl 24));
end;

procedure TGame.Activate(activeState:boolean);
begin
 window.active:=activeState;
 if not window.active and (params.mode=dmFullScreen) then window.Minimize;
 Log.Msg('ACTIVATE: %d',[byte(window.active)]);
 Signal('Engine\ActivateWnd',byte(window.active));
 if params.showSystemCursor then wndCursor:=0;
end;

constructor TGame.Create(systemPlatform:ISystemPlatform;
  gfxSystem: IGraphicsSystem);
begin
 inherited Create(systemPlatform,gfxSystem);
 Log.Force('Creating '+self.ClassName);
 game:=self;

 running:=false;
 terminated:=false;
 canExitNow:=false;
 mainLoopExitRequested:=false;
 useMainThread:=true;
 {$IFDEF IOS}
 // UIKit owns the main run loop, so we can't spin our own blocking loop.
 // Run() sets everything up and returns; frames are driven externally by the
 // display-link callback signalling 'Engine\RunFrame'.
 useMainThread:=false;
 {$ENDIF}
 controlThreadId:=GetCurrentThreadId;
 // TODO: window fields initialized here before window is created - move to post-CreateWindow init
 mainThread:=nil;
 params.VSync:=1;
 crSect.Init('MainGameObj',30); // inside the window lock (20), see TWindow.Create
 // Primary display
 systemPlatform.GetScreenSize(screenWidth,screenHeight);
 Log.Msg('Screen: %dx%d DPI=%d',[screenWidth,screenHeight,systemPlatform.GetScreenDPI]);

 // TODO: PublishVar for surface sizes (canvas/client)
 // needs window to exist - move to post-CreateWindow init
 PublishVar(@game,'game',TVarTypeGameClass);
end;

function TGame.GetSettings:TGameSettings;
 begin
  result:=params;
 end;

function TGame.GetStatus(n:integer):string;
 begin
  result:='';
 end;

destructor TGame.Destroy;
 begin
  if running then Stop;
  crSect.Cleanup;
  inherited;
 end;

procedure TGame.DoneGraph;
 begin
  Log.Msg('DoneGraph Start');
  // Also drain accepted graphics calls in the single-threaded main loop.
  if not window.closing then begin
   window.BeginClose;
   window.RunQueuedCalls;
  end;
  DoneRobotAPI;
  window.ReleaseRenderTargets;
  Signal('Engine\BeforeDoneGraph');
  ReleaseAtlases;
  FreeImage(defaultTexture);
  gfx.Done;
  window.DoneGraph;

  window.Show(false);
  Signal('Engine\AfterDoneGraph');
  Log.Msg('DoneGraph End');
 end;

procedure TGame.DPadCustomPoint(x, y: single);
 begin
  Lock;
   try
    SetLength(customPoints,length(customPoints)+1);
    customPoints[high(customPoints)].x:=round(x);
    customPoints[high(customPoints)].y:=round(y);
   finally
    Unlock;
   end;
 end;

procedure TGame.DrawMagnifier;
begin
 DrawDebugMagnifier(debug);
end;

procedure TGame.FLog(st:string);
begin
 window.frameLog.Add(st);
end;

procedure TGame.Lock;
 var
  caller:pointer;
 begin
  caller:={$IFDEF FPC}get_caller_addr(get_frame){$ELSE}System.ReturnAddress{$ENDIF};
  crSect.Enter(caller);
 end;

procedure TGame.Unlock;
 begin
  crSect.Leave;
 end;

procedure TGame.InitDefaultResources;
var
 x,y:integer;
begin
 // Built-in fonts
 {$IFDEF FREETYPE}
 txt.LoadVectorFont(TBuffer.CreateFrom(@OpenSans_Regular,OpenSans_Regular_Size),'Default');
 {$ELSE}
 txt.LoadRasterFont(TBuffer.CreateFrom(@defaultFont8,length(defaultFont8)));
 txt.LoadRasterFont(TBuffer.CreateFrom(@defaultFont10,length(defaultFont10)));
 txt.LoadRasterFont(TBuffer.CreateFrom(@defaultFont12,length(defaultFont12)));
 {$ENDIF}
 UpdateDefaultFonts;

 // Default checker texture
 defaultTexture:=AllocImage(32,32,ipfARGB,aiTexture+aiAutoMipMap,'defaultTex');
 DrawToTexture(defaultTexture);
 for y:=0 to defaultTexture.height-1 do
   for x:=0 to defaultTexture.width-1 do
    PutPixel(x,y,$FF606060+$404040*(((x div 8) xor (y div 8)) and 1));
  defaultTexture.Unlock;
 //defaultTexture.SetFilter(TTexFilter.fltNearest);

 // Mouse cursors
 if params.showSystemCursor then begin
  RegisterCursor(CursorID.Default,1,systemPlatform.GetSystemCursor(CursorID.Default));
  RegisterCursor(CursorID.Link,2,systemPlatform.GetSystemCursor(CursorID.Link));
  RegisterCursor(CursorID.Wait,9,systemPlatform.GetSystemCursor(CursorID.Wait));
  RegisterCursor(CursorID.Input,3,systemPlatform.GetSystemCursor(CursorID.Input));
  RegisterCursor(CursorID.Help,3,systemPlatform.GetSystemCursor(CursorID.Help));
  RegisterCursor(CursorID.ResizeH,5,systemPlatform.GetSystemCursor(CursorID.ResizeH));
  RegisterCursor(CursorID.ResizeW,5,systemPlatform.GetSystemCursor(CursorID.ResizeW));
  RegisterCursor(CursorID.ResizeHW,6,systemPlatform.GetSystemCursor(CursorID.ResizeHW));
  RegisterCursor(CursorID.ResizeNWSE,5,systemPlatform.GetSystemCursor(CursorID.ResizeNWSE));
  RegisterCursor(CursorID.ResizeNESW,5,systemPlatform.GetSystemCursor(CursorID.ResizeNESW));
  RegisterCursor(CursorID.Cross,6,systemPlatform.GetSystemCursor(CursorID.Cross));
  RegisterCursor(CursorID.None,99,0);
 end;
end;

// Sizes are canvas units, so they follow the canvas DPI and not the physical one
// (see TWindow.canvasDPI). They grow in proportion to the DPI, like Dp() and a logical
// canvas, so layouts built with those fit the text at any DPI. fsIgnoreScale: the DPI
// growth is already in `size`, the global text scale would apply it a second time.
procedure TGame.UpdateDefaultFonts;
var
 wnd:TWindow;
 size:single;
begin
 wnd:=mainWindow;
 if wnd=nil then wnd:=window;
 if wnd=nil then exit;
 if abs(wnd.canvasDPI-defaultFontsDPI)<0.5 then exit; // same size, keep the handles
 defaultFontsDPI:=wnd.canvasDPI;
 size:=7.376*defaultFontsDPI/96; // 7.376 at 96 DPI
 defaultFont:=txt.GetFont('Default',size,fsIgnoreScale);
 smallFont:=txt.GetFont('Default',size*0.8,fsIgnoreScale);
 largerFont:=txt.GetFont('Default',size*1.25,fsIgnoreScale);
end;

procedure InitDefaultRT(wnd:TWindow);
begin
 if HasParam('-nodrt') then begin
  Log.Msg('Default RT disabled by -noDRT switch');
  exit;
 end;
 if disableDRT then begin
  Log.Msg('Default RT disabled');
  exit;
 end;
 // The RT itself is created only when the resolved surface needs one.
 wnd.EnableDefaultRT(game.GetSettings.zbuffer,useDepthTexture);
end;

procedure TGame.InitGraph;
var
 w,h:integer;
begin
 Log.Msg('InitGraph');
 Signal('Engine\BeforeInitGraph');

 window.SetSurfaceConfig(params.surface);
 window.Configure(params);
 // Some platforms report client size only after first message pump.
 window.ProcessMessages;
 window.GetSize(w,h);
 if w<=0 then w:=params.width;
 if h<=0 then h:=params.height;
 window.RequestResize(w,h);
 window.ApplyPendingSurface; // resolve the surface: the default RT is sized from it
 gfx.Init(window);
 // Choose pixel formats
 gfx.config.ChoosePixelFormats(pfTrueColor,pfTrueColorAlpha,pfRenderTarget,pfRenderTargetAlpha);
 Log.Msg('Selected pixel formats:');
 Log.Msg('      TrueColor: %s',[PixFmt2Str(pfTrueColor)]);
 Log.Msg(' TrueColorAlpha: %s',[PixFmt2Str(pfTrueColorAlpha)]);
 Log.Msg(' as render target:');
 Log.Msg('    Opaque: %s',[PixFmt2Str(pfRenderTarget)]);
 Log.Msg('     Alpha: %s',[PixFmt2Str(pfRenderTargetAlpha)]);

 SetVSync(params.VSync);

 //
 InitDefaultRT(window);
 window.InvalidateSurface;
 window.ApplyPendingSurface; // re-apply: the viewport now goes through the default RT

 InitDefaultResources;

 globalTintColor:=$FF808080;
 window.ProcessMessages;
 allowCriticalPopup:=params.mode<>dmSwitchResolution;

 AfterInitGraph;
end;


procedure TGame.AfterInitGraph;
begin
 Signal('Engine\AfterInitGraph');
end;

// --- Robot API command handlers ---
const
 statusNames:array[TSceneStatus] of String8 = ('frozen','background','active');

var
  fpsMetricsPending:boolean=false;
  fpsMetricsReqId:String8='';
  fpsMetricsStartFrame:int64=0;
  fpsMetricsTargetFrames:integer=0;

// RobotAPI is polled from the main-loop thread, so `window` threadvar points to mainWindow here.
// For now window control commands intentionally support only the main window.
function ValidateMainWindowParam(const req:TRobotRequest; out error:String8):boolean;
 var wnd:String8;
 begin
  wnd:=req.Param('WINDOW').ToLower;
  if (wnd='') or (wnd='0') or (wnd='main') or (wnd='mainwnd') then begin
   result:=true;
   exit;
  end;
  error:='only main window is supported (WINDOW=0/main)';
  result:=false;
 end;

function IsFullscreenMode(mode:TDisplayMode):boolean;
 begin
  result:=mode in [dmFullScreen,dmSwitchResolution];
 end;

// fullscreen, or the state of the window mode: normal, maximized, minimized
function WindowStateName:String8;
 begin
  if IsFullscreenMode(TGame(game).params.mode) then exit('fullscreen');
  case window.state of
   TWindowState.Maximized:result:='maximized';
   TWindowState.Minimized:result:='minimized';
   else result:='normal';
  end;
 end;

function RobotCmdWindows(const req:TRobotRequest; out body:String8):boolean;
begin
  if game=nil then begin body:='game not initialized'; exit(false) end;
  body:='WINDOW: 0'+LineBreak+
    '  name: '+window.name+LineBreak+ // the WINDOW parameter of mouse.* accepts it
    '  clientWidth: '+Conv.ToStr(window.clientWidth)+LineBreak+
    '  clientHeight: '+Conv.ToStr(window.clientHeight)+LineBreak+
    '  canvasWidth: '+Conv.ToStr(window.canvasWidth)+LineBreak+
    '  canvasHeight: '+Conv.ToStr(window.canvasHeight)+LineBreak+
    '  screenDPI: '+Conv.ToStr(window.surface.dpi)+LineBreak+
    '  screenScale: '+Conv.ToStr(game.screenScale,2)+LineBreak+
    '  displayRect: '+Conv.ToStr(window.displayRect.Left)+','+Conv.ToStr(window.displayRect.Top)+','+
      Conv.ToStr(window.displayRect.Right)+','+Conv.ToStr(window.displayRect.Bottom)+LineBreak+
    '  state: '+WindowStateName+LineBreak;
  result:=true;
end;

// Common reply for window.move / window.resize: position plus the resolved surface sizes
function WindowGeometryReport(const clientOrigin:TPoint):String8;
 begin
  result:='x: '+Conv.ToStr(clientOrigin.x)+LineBreak+
    'y: '+Conv.ToStr(clientOrigin.y)+LineBreak+
    'clientWidth: '+Conv.ToStr(window.clientWidth)+LineBreak+
    'clientHeight: '+Conv.ToStr(window.clientHeight)+LineBreak+
    'canvasWidth: '+Conv.ToStr(window.canvasWidth)+LineBreak+
    'canvasHeight: '+Conv.ToStr(window.canvasHeight)+LineBreak;
 end;

function RobotCmdWindowMove(const req:TRobotRequest; out body:String8):boolean;
 var
  g:TGame;
  x,y,w,h:integer;
  sx,sy:String8;
  p:TPoint;
 begin
  g:=game as TGame;
  if g=nil then begin body:='game not initialized'; exit(false) end;
  if not ValidateMainWindowParam(req,body) then exit(false);
  sx:=req.Param('X');
  sy:=req.Param('Y');
  if (sx='') or (sy='') then begin
   body:='X and Y parameters required';
   exit(false);
  end;
  x:=Conv.ToInt(sx);
  y:=Conv.ToInt(sy);
  w:=Conv.ToInt(req.Param('W'));
  h:=Conv.ToInt(req.Param('H'));
  if ((w>0) xor (h>0)) then begin
   body:='W and H should be both specified or both omitted';
   exit(false);
  end;
  window.MoveTo(x,y,w,h);
  window.ProcessMessages;
  window.ApplyPendingSurface;
  p:=Types.Point(0,0);
  window.ClientToScreen(p);
  body:=WindowGeometryReport(p);
  result:=true;
 end;

function RobotCmdWindowResize(const req:TRobotRequest; out body:String8):boolean;
 var
  g:TGame;
  x,y,w,h:integer;
  sx,sy:String8;
  p:TPoint;
 begin
  g:=game as TGame;
  if g=nil then begin body:='game not initialized'; exit(false) end;
  if not ValidateMainWindowParam(req,body) then exit(false);
  w:=Conv.ToInt(req.Param('W'));
  h:=Conv.ToInt(req.Param('H'));
  if (w<=0) or (h<=0) then begin
   body:='W and H parameters should be >0';
   exit(false);
  end;
  sx:=req.Param('X');
  sy:=req.Param('Y');
  if (sx='') and (sy='') then begin
   p:=Types.Point(0,0);
   window.ClientToScreen(p);
   x:=p.x;
   y:=p.y;
  end else begin
   if (sx='') or (sy='') then begin
    body:='X and Y should be both specified or both omitted';
    exit(false);
   end;
   x:=Conv.ToInt(sx);
   y:=Conv.ToInt(sy);
  end;
  window.MoveTo(x,y,w,h);
  window.ProcessMessages;
  window.ApplyPendingSurface;
  p:=Types.Point(0,0);
  window.ClientToScreen(p);
  body:=WindowGeometryReport(p);
  result:=true;
 end;

var
  windowStateReqId:String8=''; // window.state request waiting for the state
  windowStateStart:int64=0;    // when it was applied, ms

const
  WINDOW_STATE_TIMEOUT=5000; // ms to wait for the requested window state

// Switch the main window to the state, false with the error if it can't be done from the current one
function ApplyWindowState(g:TGame;const target:String8;out error:String8):boolean;
 var
  fullscreen:boolean;
 begin
  result:=false;
  fullscreen:=IsFullscreenMode(g.params.mode);
  if target='fullscreen' then begin
   if fullscreen then exit(true);
   if not IsFullscreenMode(g.params.altMode) then begin
    error:='no fullscreen mode to switch to (altMode)'; exit;
   end;
   g.SwitchToAltSettings;
  end else
  if target='windowed' then begin // leave fullscreen for the window state it had
   if not fullscreen then exit(true);
   if not (g.params.altMode in [dmWindow,dmFixedWindow]) then begin
    error:='no window mode to switch to (altMode)'; exit;
   end;
   g.SwitchToAltSettings;
  end else
  if (target='normal') or (target='maximized') or (target='minimized') then begin
   if fullscreen then begin
    error:='the window is fullscreen: STATE=windowed first'; exit;
   end;
   if (target='maximized') and (g.params.mode<>dmWindow) then begin
    error:='only a resizable window can be maximized'; exit;
   end;
   if target='normal' then window.Restore
    else if target='maximized' then window.Maximize
     else window.Minimize;
  end else begin
   error:='unknown STATE: '+target+' (normal, maximized, minimized, fullscreen, windowed)'; exit;
  end;
  result:=true;
 end;

function RobotCmdWindowState(const req:TRobotRequest; out body:String8):boolean;
 var
  g:TGame;
  target:String8;
  reached:boolean;
  p:TPoint;
 begin
  g:=game as TGame;
  if g=nil then begin body:='game not initialized'; exit(false) end;
  if not ValidateMainWindowParam(req,body) then exit(false);
  target:=req.Param('STATE').ToLower;
  if windowStateReqId<>req.id then begin // a new request
   if (target<>'') and not ApplyWindowState(g,target,body) then exit(false);
   windowStateReqId:=req.id;
   windowStateStart:=CoreTime.Ticks;
  end;
  // the state changes asynchronously: answer when the platform reports it
  window.ProcessMessages;
  if target='windowed' then reached:=not IsFullscreenMode(g.params.mode)
   else reached:=(target='') or (WindowStateName=target);
  if not reached and (CoreTime.Ticks-windowStateStart<WINDOW_STATE_TIMEOUT) then begin
   body:=PENDING_TOKEN;
   exit(true);
  end;
  windowStateReqId:='';
  if not reached then begin
   body:='state not reached in '+Conv.ToStr(WINDOW_STATE_TIMEOUT)+' ms: '+WindowStateName;
   exit(false);
  end;
  window.ApplyPendingSurface;
  p:=Types.Point(0,0);
  window.ClientToScreen(p);
  body:='state: '+WindowStateName+LineBreak+WindowGeometryReport(p);
  result:=true;
 end;

function RobotCmdFps(const req:TRobotRequest; out body:String8):boolean;
var
  g:TGame;
  n,i,idx,startFrameNum:integer;
  collectMetrics:boolean;
begin
  g:=game as TGame;
  if g=nil then begin body:='game not initialized'; exit(false) end;
  collectMetrics:=Conv.ToBool(req.Param('METRICS'));
  n:=Conv.ToInt(req.Param('N'));
  if collectMetrics and (n<=0) then n:=50;

  if collectMetrics then begin
    if (not fpsMetricsPending) or (fpsMetricsReqId<>req.id) then begin
      fpsMetricsPending:=true;
      fpsMetricsReqId:=req.id;
      fpsMetricsStartFrame:=window.frameNum;
      fpsMetricsTargetFrames:=n;
      window.timings.phaseMetrics:=true;
      body:=PENDING_TOKEN;
      exit(true);
    end;
    if window.frameNum-fpsMetricsStartFrame<fpsMetricsTargetFrames then begin
      body:=PENDING_TOKEN;
      exit(true);
    end;
    fpsMetricsPending:=false;
    fpsMetricsReqId:='';
    window.timings.phaseMetrics:=false;
    n:=fpsMetricsTargetFrames;
    if n<=0 then n:=50;
  end else
  if req.Param('METRICS')<>'' then
    window.timings.phaseMetrics:=false;

  body:='fps: '+Conv.ToStr(window.timings.fps,2)+LineBreak+
    'smoothFPS: '+Conv.ToStr(window.timings.smoothFps,2)+LineBreak+
    'frameNum: '+Conv.ToStr(window.frameNum)+LineBreak+
    'frameTimeMs: '+Conv.ToStr(window.timings.lastFrameTimeUs*0.001,2)+LineBreak;
  if collectMetrics then begin
    body:=body+
      'msgMs: '+Conv.ToStr(window.timings.lastMsgUs*0.001,2)+LineBreak+
      'onFrameMs: '+Conv.ToStr(window.timings.lastOnFrameUs*0.001,2)+LineBreak+
      'renderMs: '+Conv.ToStr(window.timings.lastRenderUs*0.001,2)+LineBreak+
      'presentMs: '+Conv.ToStr(window.timings.lastPresentUs*0.001,2)+LineBreak+
      'sleepMs: '+Conv.ToStr(window.timings.lastSleepUs*0.001,2)+LineBreak;
  end;
  if n>0 then begin
    if n>window.timings.frameTimeRingCount then n:=window.timings.frameTimeRingCount;
    if n>FRAME_TIME_RING_SIZE then n:=FRAME_TIME_RING_SIZE;
    body:=body+'historyCount: '+Conv.ToStr(n)+LineBreak;
    if n>0 then begin
      idx:=window.timings.frameTimeRingPos-n;
      if idx<0 then inc(idx,FRAME_TIME_RING_SIZE);
      startFrameNum:=integer(window.frameNum)-n+1;
      if startFrameNum<0 then startFrameNum:=0;
      for i:=0 to n-1 do begin
        if collectMetrics then begin
          body:=body+
            'Frame: '+Conv.ToStr(startFrameNum+i)+LineBreak+
            '  MSG: '+Conv.ToStr(window.timings.phaseMsgRing[(idx+i) mod FRAME_TIME_RING_SIZE]*0.001,2)+LineBreak+
            '  ONFRAME: '+Conv.ToStr(window.timings.phaseOnFrameRing[(idx+i) mod FRAME_TIME_RING_SIZE]*0.001,2)+LineBreak+
            '  RENDER: '+Conv.ToStr(window.timings.phaseRenderRing[(idx+i) mod FRAME_TIME_RING_SIZE]*0.001,2)+LineBreak+
            '  PRESENT: '+Conv.ToStr(window.timings.phasePresentRing[(idx+i) mod FRAME_TIME_RING_SIZE]*0.001,2)+LineBreak+
            '  SLEEP: '+Conv.ToStr(window.timings.phaseSleepRing[(idx+i) mod FRAME_TIME_RING_SIZE]*0.001,2)+LineBreak+
            '  Total: '+Conv.ToStr(window.timings.frameTimeRing[(idx+i) mod FRAME_TIME_RING_SIZE]*0.001,2)+LineBreak;
        end else
          body:=body+'FRAME_MS: '+Conv.ToStr(window.timings.frameTimeRing[(idx+i) mod FRAME_TIME_RING_SIZE]*0.001,2)+LineBreak;
        if collectMetrics then begin
          body:=body+LineBreak;
        end;
      end;
    end;
  end;
  result:=true;
end;

function RobotCmdScenes(const req:TRobotRequest; out body:String8):boolean;
var
  s:TGameScene;
  activeOnly:boolean;
begin
  if game=nil then begin body:='game not initialized'; exit(false) end;
  activeOnly:=req.Param('ACTIVE_ONLY')<>'';
  body:='';
  window.LockState;
  try
    for s in window.scenes do begin
      if activeOnly and (s.status<>ssActive) then continue;
      body:=body+'SCENE: '+s.name+LineBreak+
        '  status: '+statusNames[s.status]+LineBreak+
        '  zOrder: '+Conv.ToStr(s.zOrder)+LineBreak+
        '  frequency: '+Conv.ToStr(s.frequency)+LineBreak+
        '  fullscreen: '+Conv.ToStr(s.fullscreen)+LineBreak+
        '  class: '+String8(s.ClassName)+LineBreak;
    end;
  finally
    window.UnlockState;
  end;
  if body='' then begin body:='no scenes available'; exit(false) end;
  result:=true;
end;

// Rect formatting for robot responses: "x,y,w,h"
function RobotRectStr(const r:TRect):String8;
begin
  result:=Conv.ToStr(r.Left)+','+Conv.ToStr(r.Top)+','+
          Conv.ToStr(r.Width)+','+Conv.ToStr(r.Height);
end;

function RobotSpaceName(canvasSpace:boolean):String8;
begin
  if canvasSpace then result:='canvas' else result:='client';
end;

// Coordinate space of the X/Y/W/H parameters of the readback commands.
// CANVAS (default) is the draw/input space shared with ui.tree / ui.element / mouse
// input; CLIENT is real pixels of the window client area.
function RobotParseSpace(const req:TRobotRequest; out canvasSpace:boolean; out err:String8):boolean;
var
  space:String8;
begin
  space:=req.Param('SPACE').ToLower;
  canvasSpace:=(space='') or (space='canvas');
  result:=canvasSpace or (space='client');
  if not result then err:='unknown SPACE: '+space+' (expected canvas or client)';
end;

// Resolve the requested region into real pixels of the presented frame.
// The region itself is validated in the space it was given in, so an out-of-range
// request is reported instead of being silently cropped.
function RobotReadbackRect(const req:TRobotRequest; out pixRect:TRect;
  out canvasSpace:boolean; out err:String8):boolean;
var
  x,y,w,h:integer;
  r,bounds:TRect;
begin
  result:=false;
  if not RobotParseSpace(req,canvasSpace,err) then exit;
  if canvasSpace then bounds:=Types.Rect(0,0,window.canvasWidth,window.canvasHeight)
   else bounds:=window.FrameRect;
  x:=Conv.ToInt(req.Param('X'),bounds.Left);
  y:=Conv.ToInt(req.Param('Y'),bounds.Top);
  w:=Conv.ToInt(req.Param('W'),0);
  h:=Conv.ToInt(req.Param('H'),0);
  if w<=0 then w:=bounds.Right-x;
  if h<=0 then h:=bounds.Bottom-y;
  r:=Types.Rect(x,y,x+w,y+h);
  if (w<=0) or (h<=0) or (r.Left<bounds.Left) or (r.Top<bounds.Top) or
     (r.Right>bounds.Right) or (r.Bottom>bounds.Bottom) then begin
    err:='region '+RobotRectStr(r)+' is outside the picture '+RobotRectStr(bounds);
    exit;
  end;
  if canvasSpace then pixRect:=window.CanvasToPixels(r)
   else pixRect:=r;
  // absorb rounding: the mapped rect must not leave the picture
  bounds:=window.FrameRect;
  pixRect.Left:=Clamp(pixRect.Left,bounds.Left,bounds.Right);
  pixRect.Right:=Clamp(pixRect.Right,pixRect.Left,bounds.Right);
  pixRect.Top:=Clamp(pixRect.Top,bounds.Top,bounds.Bottom);
  pixRect.Bottom:=Clamp(pixRect.Bottom,pixRect.Top,bounds.Bottom);
  if (pixRect.Width<=0) or (pixRect.Height<=0) then begin
    err:='region maps to an empty pixel rect';
    exit;
  end;
  result:=true;
end;

function RobotCmdScreenshot(const req:TRobotRequest; out body:String8):boolean;
var
  fname:String8;
  img:TBitmapImage;
  res:ByteArray;
  pixRect:TRect;
  canvasSpace:boolean;
begin
  if game=nil then begin body:='game not initialized'; exit(false) end;
  // A surface change requested earlier in this batch (window.resize) isn't visible
  // yet: the presented frame still has the old size. Retry on the next frame.
  if not window.SurfaceSettled then begin
    body:=PENDING_TOKEN;
    exit(true);
  end;
  fname:=req.Param('FILE');
  if fname='' then fname:='screenshot.png';
  if not RobotReadbackRect(req,pixRect,canvasSpace,body) then exit(false);
  img:=TBitmapImage.Create(pixRect.Width,pixRect.Height,ipfXRGB);
  try
    window.ReadFrameRect(pixRect,img);
    res:=SavePNG(img);
    Files.Save(fname,res);
    body:='file: '+fname+LineBreak+
      'width: '+Conv.ToStr(img.width)+LineBreak+
      'height: '+Conv.ToStr(img.height)+LineBreak+
      'space: '+RobotSpaceName(canvasSpace)+LineBreak+
      'pixelRect: '+RobotRectStr(pixRect)+LineBreak;
    result:=true;
  except
    on e:Exception do begin
      body:=String8(e.Message);
      result:=false;
    end;
  end;
  img.Free;
end;

function RobotCmdPixel(const req:TRobotRequest; out body:String8):boolean;
var
  x,y:integer;
  p:TPoint;
  color:cardinal;
  canvasSpace:boolean;
begin
  if game=nil then begin body:='game not initialized'; exit(false) end;
  if not window.SurfaceSettled then begin // see RobotCmdScreenshot
    body:=PENDING_TOKEN;
    exit(true);
  end;
  if not RobotParseSpace(req,canvasSpace,body) then exit(false);
  x:=Conv.ToInt(req.Param('X'));
  y:=Conv.ToInt(req.Param('Y'));
  if canvasSpace then begin
    if not PtInRect(Types.Rect(0,0,window.canvasWidth,window.canvasHeight),Types.Point(x,y)) then begin
      body:='point is outside the canvas';
      exit(false);
    end;
    p:=window.CanvasToPixels(Types.Point(x,y));
  end else
    p:=Types.Point(x,y);
  if not PtInRect(window.FrameRect,p) then begin
    body:='point is outside the picture';
    exit(false);
  end;
  color:=gfx.GetPixelValue(p.x,p.y);
  body:='x: '+Conv.ToStr(x)+LineBreak+
    'y: '+Conv.ToStr(y)+LineBreak+
    'space: '+RobotSpaceName(canvasSpace)+LineBreak+
    'pixel: '+Conv.ToStr(p.x)+','+Conv.ToStr(p.y)+LineBreak+
    'color: '+Conv.ToHex(color)+LineBreak;
  result:=true;
end;

procedure RegisterGameRobotCommands;
begin
  RegisterRobotCommand('windows',@RobotCmdWindows);
  RegisterRobotCommand('window.move',@RobotCmdWindowMove);
  RegisterRobotCommand('window.resize',@RobotCmdWindowResize);
  RegisterRobotCommand('window.state',@RobotCmdWindowState);
  RegisterRobotCommand('fps',@RobotCmdFps);
  RegisterRobotCommand('scenes',@RobotCmdScenes);
  RegisterRobotCommand('screenshot',@RobotCmdScreenshot);
  RegisterRobotCommand('pixel',@RobotCmdPixel);
end;

procedure TGame.InitMainLoop;
begin
 try
  Log.Msg('Init main loop');
  // In the useMainThread=false path (iOS/mobile) there is no MainThreadLoop to
  // create the window first, so create it here on the calling thread. When a
  // MainThreadLoop already ran (desktop), window is set and this is skipped.
  if window=nil then begin
   window:=systemPlatform.CreateWindow('Main',gameEx.params.title);
   mainWindow:=window;
   window.RequestDPI(systemPlatform.GetScreenDPI);
   window.frameNum:=0;
   window.ResetFrameTiming;
   PublishVar(@window.surface.dpi,'ScreenDPI',TVarTypeInteger);
  end;
  InitGraph;

  window.timings.Reset;
  window.capture.Reset;

  RegisterGameRobotCommands;
  InitRobotAPI;
  Signal('Engine\BeforeMainLoop');
  Log.Msg('Game is running...');
  running:=true;
  {$IF DEFINED(ANDROID) OR DEFINED(IOS)}
  window.active:=true; // window is initially active (no focus events on mobile)
  {$ENDIF}
  except
   on e:Exception do begin
    Log.Force('Error in InitMainLoop: %s',[ExceptionMsg(e)]);
    SystemMessage(ExceptionMsg(e));
    running:=false;
    Halt(254);
  end;
 end;
end;

procedure TGame.SuppressKbdEvent;
begin
 suppressCharEvent:=true;
end;

procedure TGame.CreateDebugLogs;
var
 i:integer;
 f:text;
 function SceneInfo(s:TGameScene):string;
  begin
   if s=nil then exit;
   result:=Format('  %-20s Z=%-10d  status=%-2d type=%-2d eff=%s',
     [s.name,s.zorder,ord(s.status),byte(s.fullscreen),Conv.ToStr(s.effect)]);
   if s is TUIScene then
    result:=result+Format(' UI=%s (%s)',[TUIScene(s).UI.name, Conv.ToStr(TUIScene(s).UI)]);
  end;
begin
  with game do begin
   window.LockState; // scene list and UI tree belong to the window
   try
     // Frame log
     assign(f,'framelog.log');
     SetTextCodePage(f,CP_UTF8);
     rewrite(f);
     writeln(f,'Previous:');
     write(f,window.frameLog.previous);
     writeln(f,'Current:');
     write(f,window.frameLog.current);
     close(f);
     // Scenes & UI log
     assign(f,'UIdata.log');
     SetTextCodePage(f,CP_UTF8);
     rewrite(f);
     writeln(f,'Scenes:');
     for i:=0 to high(window.scenes) do writeln(f,i:3,SceneInfo(window.scenes[i]));
     writeln(f,'Topmost scene = ',game.TopmostVisibleScene(false).name);
     writeln(f,'Topmost fullscreen scene = ',game.TopmostVisibleScene(true).name);
     writeln(f);
     writeln(f,DumpUI);
     close(f);

     gfx.resman.Dump('User request');
   finally
    window.UnlockState;
   end;
 end;
end;

procedure EngineEvent(event:TEventStr;tag:TTag);
begin
 if game=nil then exit;
 TGame(game).onEngineEvent(event,tag);
end;

procedure EngineCmdEvent(event:TEventStr;tag:TTag);
begin
 if game=nil then exit;
 TGame(game).onCmdEvent(event,tag);
end;

procedure GameKbdEvent(event:TEventStr;tag:TTag);
begin
 if game=nil then exit;
 TGame(game).onKbdEvent(event,tag);
end;

procedure GameJoystickEvent(event:TEventStr;tag:TTag);
begin
 if game=nil then exit;
 TGame(game).onJoystickEvent(event,tag);
end;

procedure GameGamepadEvent(event:TEventStr;tag:TTag);
begin
 if game=nil then exit;
 TGame(game).onGamepadEvent(event,tag);
end;

// Mirror generic debug/error signals to the log (was Apus.Engine.Console)
procedure DebugSignalEvent(event:TEventStr;tag:TTag);
begin
 Log.Debug('Evt: %s - %d',[event,tag]);
end;

procedure ErrorSignalEvent(event:TEventStr;tag:TTag);
begin
 Log.Error('Evt: %s - %d',[event,tag]);
end;


procedure TGame.PrepareRun;
begin
 game:=self;
 gameEx:=self;
 mainThreadErrorMsg:='';
 SetEventHandler('KBD\',GameKbdEvent,emInstant);
 SetEventHandler('JOYSTICK\',GameJoystickEvent,emInstant);
 SetEventHandler('GAMEPAD\',GameGamepadEvent,emInstant);
 SetEventHandler('DEBUG',DebugSignalEvent,emInstant);
 SetEventHandler('ERROR',ErrorSignalEvent,emInstant);
end;

procedure TGame.Run;
var
 i:integer;
begin
 if running then exit;
 PrepareRun;

 if useMainThread then
  mainThread:=Thread.Start('MainThread',MainThreadLoop)
 else begin
  mainThread:=nil;
  SetEventHandler('Engine\Cmd',EngineCmdEvent,emQueued);
  SetEventHandler('Engine\',EngineEvent,emInstant);
  Signal('Engine\MainLoopInit');
 end;

 for i:=1 to 400 do
  if not running then CoreTime.Sleep(50) else break;

  if not running then begin
   Log.Force('Main thread timeout');
  {$IFDEF MSWINDOWS}
   if mainThreadErrorMsg<>'' then SystemMessage(mainThreadErrorMsg);
  {$ENDIF}
   raise EFatalError.Create('Can''t run: see log for details.');
 end;
end;

{$IFDEF DARWIN}
procedure TGame.RunCurrentThread;
begin
 if running then exit;
 PrepareRun;
 mainThread:=nil;
 MainThreadLoop;
end;

procedure TGame.AllowMainThreadExit;
begin
 canExitNow:=true;
end;
{$ENDIF}

procedure TGame.Stop;
var
 i:integer;
begin
 Log.Force('GameStop');
 if not running then exit;
 if window<>nil then window.active:=false;

 if mainThread=nil then
  Signal('Engine\MainLoopDone')
 else begin
  mainThread.Terminate; // to save time
  canExitNow:=true;

  // Kill the main thread (only when called from another thread)
  if not mainThread.IsCurrent then begin
   // Wait 2 seconds for the thread to finish gracefully
   for i:=1 to 40 do
    if running then CoreTime.Sleep(50) else break;
   // Otherwise kill it by force
   if running then begin
    Signal('Error\MainThreadHangs');
    Log.Force('Killing main thread');
    mainThread.Kill;
   end;
  end;
 end;

 if window<>nil then window.active:=false;
 Log.Force('Can exit now');
end;

// ENGINE\*
procedure TGame.onEngineEvent(event:String8;tag:NativeInt);
var
  t,fr:int64;
  p:TPoint;
procedure Timing;
 var
  t2:int64;
 begin
  t2:=CoreTime.Ticks;
  fr:=t2 div 1000;
  if timerFrame<>fr then begin
   avgTime2:=0;
   timerFrame:=fr;
  end;
  avgTime2:=avgTime2+(t2-t);
 end;
begin
 event:=Copy(event,8,200);
 if event.Same('RUNFRAME') then begin
  try
   FrameLoop;
  except
   on e:Exception do CriticalError(Format('Error in main loop: %s',[ExceptionMsg(e)]));
  end;
  end else
 if event.Same('SETGLOBALTINTCOLOR') then globalTintColor:=tag
  else
 if event.Same('SURFACECHANGED') then begin
   // a canvas unit may have changed its size: the built-in fonts are measured in those.
   // The first surface is published before there are any fonts to update (defaultFontsDPI=0).
   if (defaultFontsDPI>0) and (TWindow(UIntPtr(tag))=mainWindow) then UpdateDefaultFonts;
  end else
 if event.Same('MAINLOOPINIT') then begin
   InitMainLoop;
  end else
 if event.Same('MAINLOOPDONE') then begin
   DoneGraph;
  end else
 if event.StartsWith('SINGLETOUCH',true) and window.virtualInput.IsActive then begin
   // touch drives the pointer too: not while the virtual mouse owns it
 end else
 if event.Same('SINGLETOUCHSTART') then begin
    t:=CoreTime.Ticks;
   p.x:=tag and $FFFF;
   p.y:=tag shr 16;
   window.SetPointer(p);
   window.FlushMouseInput; // emits MOUSE\MOVE if position changed
   window.PlatformMouseButton(1,true,false); // the pointer is the touch point, not the OS one
   CoreTime.Sleep(0);
   Timing;
 end else
 if event.Same('SINGLETOUCHMOVE') then begin
   t:=CoreTime.Ticks;
   p.x:=tag and $FFFF;
   p.y:=tag shr 16;
   window.SetPointer(p);
   window.FlushMouseInput;
   Timing;
 end else
 if event.Same('SINGLETOUCHRELEASE') then begin
   t:=CoreTime.Ticks;
   window.PlatformMouseButton(1,false,false);
   window.SetPointerOutside; // the finger is lifted: no pointer
   window.FlushMouseInput;
   Timing;
 end else
 if event.Same('REDRAW') then begin
  // the platform signals in the thread of the window: an extra window draws in its own
  // loop, the main frame path is not for it
  if window<>mainWindow then begin
   if window<>nil then window.screenChanged:=true;
  end else
  if game.running then
   RenderAndPresentFrame;
  end else
 if event.Same('SETACTIVE') then begin
  if tag<>0 then debugWindow:=window; // when no window is active, the layer stays in the last one
  if window=mainWindow then Activate(tag<>0)
   else window.active:=tag<>0; // an extra window: its own flag only
 end;
end;

// Handling of events that are engine commands
procedure TGame.onCmdEvent(event:String8;tag:NativeInt);
var
 rawEvent:String8;
 arg:String8;
begin
 rawEvent:=Copy(event,12,200);
 if rawEvent.Same('CHANGESETTINGS') then ApplyNewSettings
 else
 if rawEvent.Same('EXIT') then begin
  if mainThread<>nil then
   mainThread.Terminate
  else
   mainLoopExitRequested:=true;
 end
   else
 if EventOfClass(rawEvent,'SWITCHTOSCENE\',arg) then begin
   SwitchToScene(arg);
  end else
 if EventOfClass(rawEvent,'SHOWWINDOW\',arg) then begin
   ShowWindowScene(arg);
  end else
 if EventOfClass(rawEvent,'HIDEWINDOW\',arg) then begin
   HideWindowScene(arg);
  end else
 if rawEvent.Same('SETSWAPINTERVAL') then begin
  SetVSync(tag);
 end else
  // Update mouse position when it is obsolete
 if rawEvent.Same('UPDATEMOUSEPOS') then begin
   window.SamplePointer; // poll OS, set window.mousePos in game coords
   window.FlushMouseInput;
  end
  else
  // Make window flash to draw attention
 if rawEvent.Same('FLASH') then
  window.FlashWindow(tag);
end;

// Handle KBD\* event
procedure TGame.onKbdEvent(event:String8;tag:NativeInt);
begin
 event:=Copy(event,5,200);
 if event.Same('KEYDOWN') then begin
   KeyPressed(tag and $FFFF,tag shr 16,true);
  end else
 if event.Same('KEYUP') then begin
   KeyPressed(tag and $FFFF,tag shr 16,false);
  end else
 if event.Same('UNICHAR') then begin
   CharEntered(tag and $FFFF,tag shr 16);
  end;
end;

// Handle JOYSTICK\* event
procedure TGame.onJoystickEvent(event:String8;tag:NativeInt);
begin
end;

// Handle GAMEPAD\* event
procedure TGame.onGamepadEvent(event:String8;tag:NativeInt);
var
 evt:TEventStr;
 btn:TConButtonType;
 conID,buttonID,i:integer;
 down,pressed:boolean;
 procedure Navigate(dragMode:boolean;nx,ny:integer);
  var
   i,dx,dy,d,best:integer;
   bestPnt:TPoint;
  begin
   if dragMode then begin
    bestPnt.x:=window.mousePos.x+nx*20;
    bestPnt.y:=window.mousePos.y+ny*20;
   end else begin
    Lock;
    try
     if length(activeCustomPoints)=0 then exit;
     best:=100000;
     // A controller-only user can start with the mouse outside the window.
     if not PtInRect(Types.Rect(0,0,window.canvasWidth,window.canvasHeight),window.mousePos) then begin
      bestPnt:=activeCustomPoints[0];
      best:=0;
     end else
      for i:=0 to high(activeCustomPoints) do
       with activeCustomPoints[i] do begin
        dx:=x-window.mousePos.x; dy:=y-window.mousePos.y;
        d:=dx*nx+dy*ny; // distance along the vector (dot product)
        if d<=1 then continue;
        if d<abs(dx*ny+dy*nx) then
         d:=5000+round(sqrt(dx*dx+dy*dy)) // nearest point, with a penalty
        else
         d:=d+abs(dx*ny+dy*nx);
        if d<best then begin
         best:=d; bestPnt:=activeCustomPoints[i];
        end;
       end;
     if best=100000 then exit;
    finally
     Unlock;
    end;
   end;
   window.WarpPointer(bestPnt);
  end;
begin
 if (window=nil) or (gamepadNavigationMode=gnmDisabled) then exit;
 if window.virtualInput.IsActive then begin
  gamepadMousePressed:=false; // physical input cannot disturb Robot API virtual input
  exit;
 end;
 down:=EventOfClass(event,'GAMEPAD\BTNDOWN',evt);
 if not down and not EventOfClass(event,'GAMEPAD\BTNUP',evt) then exit;
 buttonID:=ByteFromTag(tag,0);
 conID:=ByteFromTag(tag,1);
 if (buttonID>ord(high(TConButtonType))) or (conID>high(controllers)) then exit;
 btn:=TConButtonType(buttonID);
 if btn in [btButtonA,btButtonB] then begin
  pressed:=false;
  for i:=0 to high(controllers) do
   if controllers[i].GetButton(btButtonA) or controllers[i].GetButton(btButtonB) then begin
    pressed:=true;
    break;
   end;
  if pressed<>gamepadMousePressed then begin
   gamepadMousePressed:=pressed;
   // Use the ordinary pointer pipeline (state, polling edges, UI dispatch
   // and notifications), just like mouse and touch input.
   window.PlatformMouseButton(1,pressed);
  end;
 end else if down then
  case btn of
   btButtonDPadUp:Navigate(gamepadMousePressed,0,-1);
   btButtonDPadDown:Navigate(gamepadMousePressed,0,1);
   btButtonDPadLeft:Navigate(gamepadMousePressed,-1,0);
   btButtonDPadRight:Navigate(gamepadMousePressed,1,0);
  end;
end;


procedure Delay(time:integer);
var
 t:int64;
begin
 t:=CoreTime.Ticks+time;
 repeat
  HandleSignals;
  if (game<>nil) and (TGame(game).mainThread<>nil) and TGame(game).mainThread.IsCurrent then
   window.ProcessMessages;
  CoreTime.Sleep(Clamp(t-CoreTime.Ticks,0,20));
 until CoreTime.Ticks>=t;
end;


function TGame.OnFrame:boolean;
begin
 result:=window.OnFrame;
end;

procedure TGame.PresentFrame;
begin
 window.PresentRenderedFrame(globalTintColor);
 HandleGamepadNavigation;
end;

procedure TGame.DrawCursor;
var
 n,i,j:integer;
 c:TCursorHandle;
begin
 Lock;
 try
  FLog('RCursor');
  n:=-1; j:=-10000;
  for i:=0 to high(cursors) do
   with cursors[i] as TGameCursor do
    if visible and (priority>j) then begin
     j:=priority; n:=i;
    end;

  if not params.showSystemCursor and (n>=0) then begin
   // check if cursor is visible
    /// TODO: draw custom cursor here
  end;

  if params.showSystemCursor then begin
   c:=wndCursor;
   if n<0 then wndCursor:=0
    else wndCursor:=TGameCursor(cursors[n]).handle;
   if wndCursor<>c then
    systemPlatform.SetCursor(wndCursor);
  end;
 curPrior:=j;
 finally
  Unlock;
 end;
end;

procedure TGame.DrawOverlays;
var
 i:integer;
 debugLayer:boolean;
begin
 FLog('RDebug');
 debugLayer:=(window=debugWindow) or ((debugWindow=nil) and (window=mainWindow));
 if debugLayer then DrawDebugOverlays(debug);
 DrawNotifications; // product-facing toasts, share the same draw-last overlay slot
 // Navigation points (needs protected field)
 if debugLayer and (dfShowNavigationPoints in debug.features) then begin
  for i:=0 to high(activeCustomPoints) do
   with activeCustomPoints[i] do
    draw.FillRect(x-10,y-10,x+10,y+10,$70E00000);
 end;
 {$IFDEF DEBUG}
 DrawInspectorHighlight(window);
 {$ENDIF}
end;


procedure TGame.RenderFrame;
begin
 window.RenderFrame(params,DrawCursor,DrawOverlays);
end;

procedure TGame.WaitFor(pb:PBoolean; msg:string);
var
 i:integer;
begin
 i:=0;
 if msg='' then msg:=Conv.ToStr(Stack.Caller);
 while not pb^ do begin
  if i mod 10=0 then Log.Msg('WaitFor %s',[msg]);
  ToggleCursor(CursorID.Wait,true);
  CoreTime.Sleep(30);
  ToggleCursor(CursorID.Wait,false);
  inc(i);
 end;
end;

procedure TGame.FireMessage(st: string8;severity:integer);
 var
  kind:TToastKind;
 begin
  case severity of
   msgSuccess:kind:=TToastKind.Success;
   msgWarning:kind:=TToastKind.Warning;
   msgError:kind:=TToastKind.Error;
   else kind:=TToastKind.Info;
  end;
  ShowToast(st,kind); // engine-driven non-modal toast (auto duration)
 end;

procedure TGame.SwitchToAltSettings; // Alt+Enter
 begin
  Log.Msg('Alt+Enter: switch to alt settings');
  Swap(params.width,altWidth);
  Swap(params.height,altHeight);
  Swap(params.mode,params.altMode,sizeof(params.mode));
  SetSettings(params);
 end;

function WaitAndSwitch(ctx:TThreadContext):UIntPtr;
 var
  scene:TGameScene;
 begin
  scene:=TGameScene(ctx.Parameter);
  // TODO: add timeout-aware wait helper when shared WaitFor(var,maxTime) replacement is available.
  if scene<>nil then
   while not scene.loaded do
    CoreTime.Sleep(10);
  if scene<>nil then
   TSceneSwitcher.defaultSwitcher.SwitchToScene(scene.name);
  result:=0;
 end;

procedure TGame.SwitchToScene(name:string);
 var
  scene:TGameScene;
 begin
  scene:=TGameScene.FindByName(name) as TGameScene;
   if scene.loaded then
   TSceneSwitcher.defaultSwitcher.SwitchToScene(name)
  else
   Thread.Start('SwitchToScene',@WaitAndSwitch,pointer(scene));
 end;

procedure TGame.ShowWindowScene(name:string;modal:boolean);
 begin
  TSceneSwitcher.defaultSwitcher.ShowWindowScene(name,modal);
 end;

procedure TGame.HideWindowScene(name:string);
 begin
  TSceneSwitcher.defaultSwitcher.HideWindowScene(name);
 end;


procedure TGame.DebugFeature(feature: TDebugFeature; enable: boolean);
 begin
  if enable then Include(debug.features,feature)
   else Exclude(debug.features,feature);
 end;

procedure TGame.ToggleDebugFeature(feature:TDebugFeature);
 begin
  if feature in debug.features then Exclude(debug.features,feature)
   else Include(debug.features,feature);
 end;

// Showing or hiding a window can send synchronous Win32 messages to the
// caller's window (e.g. activation when SDL shows a shared window). Let the
// native window procedure answer them while the caller waits, without
// consuming queued input or running a nested engine frame.
procedure WaitWindowThreadStep;
 {$IFDEF MSWINDOWS}
 var msg:TagMSG;
 {$ENDIF}
 begin
  {$IFDEF MSWINDOWS}
  PeekMessageW(msg,0,0,0,PM_NOREMOVE or (QS_SENDMESSAGE shl 16));
  {$ENDIF}
  CoreTime.Sleep(1);
 end;

procedure TGame.StopExtraWindows;
var
 i,j:integer;
 list:TWindowArray;
 threads:array of IThread;
 names:Strings8;
begin
 // the threads free their windows: only the thread objects are touched after the stop request
 list:=ListWindows;
 for i:=0 to high(list) do
  if (list[i]<>nil) and (list[i]<>mainWindow) and (list[i].renderThread<>nil) then begin
   j:=length(threads);
   SetLength(threads,j+1);
   threads[j]:=list[i].renderThread;
   names.Add(list[i].name);
   list[i].Terminate;
   threads[j].Terminate;
  end;

 for i:=0 to high(threads) do begin
  j:=0;
  while threads[i].IsRunning and (j<4000) do begin
   WaitWindowThreadStep;
   inc(j);
  end;
  if threads[i].IsRunning then
   Log.Warn('Warning: extra window thread did not stop in time: %s',[names[i]]);
 end;
end;

function TGame.GetCursorForID(cursorID:integer):TCursorHandle;
var
 i:integer;
begin
 result:=0;
 Lock;
 try
  for i:=0 to high(cursors) do
   with TGameCursor(cursors[i]) do
   if ID=cursorID then begin
    result:=handle; exit;
   end;
 finally
  Unlock;
 end;
end;

procedure TGame.RegisterCursor(CursorID, priority: integer;
  cursorHandle: TCursorHandle);
var
 i,n:integer;
 cursor:TGameCursor;
begin
 crSect.Enter;
 try
 n:=-1;
 for i:=0 to high(cursors) do
  if TGameCursor(cursors[i]).ID=cursorID then begin
    n:=i; break;
  end;
 if n<0 then begin
  n:=length(cursors);
  SetLength(cursors,n+1);
  cursor:=TGameCursor.Create;
  cursors[n]:=cursor;
 end else
  cursor:=TGameCursor(cursors[n]);

 cursor.ID:=CursorID;
 cursor.priority:=priority;
 cursor.handle:=cursorHandle;
 if cursorID<>Apus.Engine.API.CursorID.Default then
  cursor.visible:=false;
 finally
  crSect.Leave;
 end;
end;

procedure TGame.HideAllCursors;
var
 i:integer;
begin
 crSect.Enter;
 try
 for i:=0 to high(cursors) do
  with cursors[i] as TGameCursor do
   visible:=false;
 finally
  crSect.Leave;
 end;
end;

procedure TGame.ToggleCursor(CursorID: integer; state: boolean);
var
 i:integer;
begin
 crSect.Enter;
 try
 for i:=0 to high(cursors) do
  with cursors[i] as TGameCursor do
   if ID=CursorID then visible:=state;
 if not params.showSystemCursor then window.screenChanged:=true;
 finally
  crSect.Leave;
 end;
end;

function TGame.TopmostSceneForKbd: TGameScene;
var
 i:integer;
 maxZ:integer;
 sc:TUIScene;
 modal:TUIElement;
begin
 window.LockState;
 try
  result:=nil;
  maxZ:=-10000000;
  modal:=window.modal.Root; // active modal in this window (blocks kbd in other scenes)
  for i:=low(window.scenes) to high(window.scenes) do
   if window.scenes[i].AcceptsKeyboardInput then begin
    // UI Scene?
    if window.scenes[i] is TUIScene then begin
     sc:=TUIScene(window.scenes[i]);
     if not sc.UI.flags.enabled then continue;
     // a modal scene pushes its own root, a strict HasParent misses it
     if (modal<>nil) and (modal<>sc.UI) and not modal.HasParent(sc.UI) then continue;
    end;
    // Topmost?
    if window.scenes[i].zorder>maxZ then begin
     result:=window.scenes[i];
     maxZ:=window.scenes[i].zorder;
    end;
   end;
 finally
  window.UnlockState;
 end;
end;

procedure TGame.FrameLoop;
 var
  t:int64;
  phaseTimer:int64;
 begin
  t:=CoreTime.Ticks;
  Thread.Ping;
  gfx.ResetPaintState; // a failed frame must not break the next ones
  window.RunQueuedCalls; // TWindow.QueueCall from other threads: before input and Process
  // the mouse buttons and the keys come with the events, published by OnFrame
  window.UpdateShiftState; // the OS keys, or the virtual ones
  window.timings.phaseMetrics:=fpsMetricsPending or
    ((dfShowFPS in debug.features) and Bits.HasAll(window.shiftState,sscShift));

  StartMeasure(14);
  if window.timings.phaseMetrics then Timer.Start(phaseTimer);
  // This stalls if the window is moved/resized: the OS runs its own modal loop inside,
  // for as long as the user holds the mouse down, so the watchdog must not watch us.
  Thread.SuspendWatchdog;
  try
    window.ProcessMessages;
  finally
    Thread.ResumeWatchdog;
  end;
  window.LockState; // queued signal handlers may touch the UI
  try
    try
      HandleSignals;
    except
      on e:exception do Log.Force('Error in FrameLoop 1: %s',[ExceptionMsg(e)]);
    end;
  finally
    window.UnlockState;
  end;
  if window.timings.phaseMetrics then
    window.timings.pendingMsgUs:=round(Timer.Get(phaseTimer)*1000000)
  else
    window.timings.pendingMsgUs:=0;
  if not window.active then
    Delay(5); // limit speed in inactive state
  EndMeasure2(14);

  if useMainThread and CurrentThread.Terminating then exit;
  // surface-change handlers lay the UI out, mouse input and frame subscribers touch it too
  window.LockState;
  try
    window.ApplyPendingSurface; // rebuild the surface (if requested) before anything reads it
    // poll cursor once per frame (frame-synced mouse input) or apply the next virtual
    // mouse operation, then aggregate the move and notify scenes once per frame
    window.FrameInput(true);
    Signal('Engine\Frame\Begin',window.frameNum); // input is in, scenes not processed yet
  finally
    window.UnlockState;
  end;
  RenderAndPresentFrame;
  Signal('Engine\Frame\End',window.frameNum);

  t:=CoreTime.Ticks-t;
  if t<500 then avgTime:=avgTime*0.9+t*0.1;
 end;

procedure TGame.RenderAndPresentFrame;
 var
  startUs:int64;
  deltaUs:int64;
  sampleUs:integer;
  presented,canDraw:boolean;
  phaseTimer:int64;
  onFrameUs,renderUs,presentUs,sleepUs:integer;
 begin
   // Never nest a frame: WM_PAINT renders synchronously to keep the window live during
   // the OS modal move/resize loop, and that loop may pump messages re-entrantly.
   if renderingFrame then exit;
   renderingFrame:=true;
  try
   // Also covers the WM_PAINT path: the OS modal move/resize loop renders through
   // here without running FrameLoop, and the surface must follow the live size.
   window.LockState; // surface-change handlers lay the UI out
   try
    window.ApplyPendingSurface;
   finally
    window.UnlockState;
   end;
   onFrameUs:=0;
   renderUs:=0;
   presentUs:=0;
   sleepUs:=0;
   presented:=false;
   if window.timings.frameTimerReady then
    deltaUs:=round(Timer.Get(window.timings.frameTimer)*1000000)
   else
    deltaUs:=20000; // initial value
   sampleUs:=integer(Clamp(deltaUs,0,high(integer)));
   if window.timings.presentSampleAccUs<=high(integer)-sampleUs then
    inc(window.timings.presentSampleAccUs,sampleUs)
   else
    window.timings.presentSampleAccUs:=high(integer);
   if window.frameNum>0 then
    startUs:=window.frameStartUs+deltaUs
   else
    startUs:=0;
   window.SetFrameTiming(startUs,deltaUs);
   Timer.Start(window.timings.frameTimer);
   window.timings.frameTimerReady:=true;

   if window.frameDeltaUs>500000 then
    Log.Warn('Warning: main loop stall for %d ms',[window.frameDeltaMs]);

   // Frame logic: scenes and the UI change here - under the window lock
   window.LockState;
   try
    if window.timings.phaseMetrics then Timer.Start(phaseTimer);
    StartMeasure(3);
    if OnFrame then window.screenChanged:=true; // so that other places can set the flag too
    EndMeasure(3);
    if window.timings.phaseMetrics then onFrameUs:=round(Timer.Get(phaseTimer)*1000000);
    try
     HandleSignals;
    except
     on e:exception do Log.Force('Error in FrameLoop 2: %s',[ExceptionMsg(e)]);
    end;
   finally
    window.UnlockState;
   end;
   if window.IsTerminated then exit;

   if not window.screenChanged then begin
    if minRedrawIntervalMs>0 then begin
     inc(window.timings.idleRedrawAccUs,integer(Clamp(deltaUs,0,high(integer))));
     if window.timings.idleRedrawAccUs>=minRedrawIntervalMs*1000 then
      window.screenChanged:=true;
    end else
     window.timings.idleRedrawAccUs:=0;
   end else
    window.timings.idleRedrawAccUs:=0;

   // a minimized window is not drawn; an inactive one only in the resolution-switching mode
   canDraw:=(window.active or (params.mode<>dmSwitchResolution)) and
     (window.state<>TWindowState.Minimized);
   if canDraw then begin
    if window.screenChanged then begin
     if window.timings.phaseMetrics then Timer.Start(phaseTimer);
     try
      window.frameLog.NextFrame;
      window.LockState; // subscribers may touch the UI
      try
       Signal('Engine\Frame\BeforeRender',window.frameNum); // scenes processed, no draw call issued yet
      finally
       window.UnlockState;
      end;
      StartMeasure(2);
      RenderFrame; // takes the window lock itself, see TWindow.RenderFrame
      EndMeasure2(2);
     except
      on E:Exception do CriticalError(Format('Error in renderframe: %s framelog: %s',[ExceptionMsg(e),window.frameLog.current]));
     end;
     if window.timings.phaseMetrics then renderUs:=round(Timer.Get(phaseTimer)*1000000);
    end;
   end else
    window.ProcessEffects(0,true); // nobody sees the effects: a show or hide must not wait for a frame

   // Something can be done here
   if window.timings.phaseMetrics then Timer.Start(phaseTimer);
   CoreTime.Sleep(onFrameDelay);
   if window.timings.phaseMetrics then sleepUs:=round(Timer.Get(phaseTimer)*1000000);
   // Now the frame must be presented
   if canDraw and window.screenChanged then begin
    if window.timings.phaseMetrics then Timer.Start(phaseTimer);
    PresentFrame;
    presented:=true;
    if window.timings.phaseMetrics then presentUs:=round(Timer.Get(phaseTimer)*1000000);
    if window.capture.singleFrame then window.capture.Capture(window);
    PollRobotAPI; // after present: pixel/screenshot read valid backbuffer
   end else begin
    if not canDraw then PollRobotAPI; // not drawn for a while: the robot is answered anyway
    CoreTime.Sleep(5);
   end;

  if presented then begin
    window.timings.PushSample(window.timings.presentSampleAccUs,
      window.timings.pendingMsgUs,onFrameUs,renderUs,presentUs,sleepUs);
    window.timings.presentSampleAccUs:=0;
    // FPS / SmoothFPS based on presented frames.
    window.timings.UpdateFps;
   end;

   game.Flog('LEnd');
  finally
   renderingFrame:=false;
  end;
 end;

procedure TGame.MainThreadLoop;
 var
  wnd:TWindow;
 begin
  // Initialization
  mainThreadErrorMsg:='';
  mainLoopExitRequested:=false;
  try
   Log.Msg('%s Main thread started - %d',[CoreTime.Stamp,GetCurrentThreadID]);
   // TODO: restore detailed system info logging after GetSystemInfo replacement is finalized.
   Log.Msg('System info: TODO');
   SetEventHandler('Engine\',EngineEvent,emInstant);
   SetEventHandler('Engine\Cmd',EngineCmdEvent,emQueued);

   window:=systemPlatform.CreateWindow('Main',gameEx.params.title);
   mainWindow:=window;
   window.RequestDPI(systemPlatform.GetScreenDPI);
   window.frameNum:=0;
   window.ResetFrameTiming;
   PublishVar(@window.surface.dpi,'ScreenDPI',TVarTypeInteger);
   gameEx.InitMainLoop; // calls InitGraph

   game.running:=true; // acts as a semaphore for Run to finish
   Log.Msg('MainLoop started');
   // Main loop
   repeat
    try
     gameEx.FrameLoop;
    except
     on e:Exception do CriticalError(Format('Error in main loop: %s',[ExceptionMsg(e)]));
    end;
    if (window<>nil) and window.IsTerminated then
     break;
   until CurrentThread.Terminating or gameEx.mainLoopExitRequested;
   Log.Force('Main loop exit');
   gameEx.terminated:=true;
   Signal('Engine\AfterMainLoop');

   // No more frames. Complete accepted calls before waiting for a control
   // thread that may itself be waiting for a synchronous texture upload.
   if window<>nil then begin
    window.BeginClose;
    window.RunQueuedCalls;
   end;
   while not gameEx.canExitNow do CoreTime.Sleep(20);
   Log.Force('Finalization');
   gameEx.StopExtraWindows;
   gameEx.DoneGraph;
   wnd:=window;
   if wnd<>nil then begin
    wnd.Close;
    if wnd.WaitReleased(2000) then
     FreeAndNil(window)
    else begin
     Log.Error('Main window is still acquired by another thread: not freed');
     window:=nil;
    end;
    if mainWindow=wnd then mainWindow:=nil;
   end;
  except
   on e:Exception do begin
     mainThreadErrorMsg:=ExceptionMsg(e);
     CriticalError(Format('Global error: %s',[ExceptionMsg(e)]));
    end;
  end;

  Log.Force('Main thread done');
  game.running:=false; // this line must be the LAST one!
 end;

// --- Extra window render thread ---

const
 FRAME_ERROR_LIMIT=5; // an extra window whose frames fail so many times in a row shows the error state
 FRAME_ERROR_RETRY_MS=2000; // in the error state a normal frame is tried again this often

function ExtraWindowLoop(ctx:TThreadContext):UIntPtr;
 var
  closeStart:int64;
  ewCtx:PExtraWindowContext;
  settings:TGameSettings;
  callerReleasedMainContext:boolean;
  wnd:TWindow;
  registered:boolean;
  startUs:int64;
  deltaUs:int64;
  sampleUs:integer;
  presented:boolean;
  w,h:integer;
  frameErrors:integer; // frames failed in a row
  errorState:boolean; // this frame draws the error state only
  retryTime:int64;
  lastError:string; // the last logged frame error: its repeats are only counted
  repeats:integer;
 procedure LogRepeats;
  begin
   if repeats>0 then
    Log.Error('Extra window %s: the frame error repeated %d times',[wnd.name,repeats]);
   repeats:=0;
  end;
 begin
  result:=0;
  ewCtx:=PExtraWindowContext(ctx.Parameter);
  settings:=ewCtx^.settings;
  callerReleasedMainContext:=ewCtx^.callerReleasedMainContext;
  registered:=false;
  wnd:=nil;
  Log.Msg('Extra window thread started: %s',[ewCtx^.name]);
  try
   // startup phase: must report success/failure back to AddWindow
   try
    wnd:=systemPlatform.CreateWindow(ewCtx^.name,settings.title);
    window:=wnd; // set threadvar
    wnd.RequestDPI(systemPlatform.GetScreenDPI);
    wnd.SetSurfaceConfig(settings.surface);
    // Shared context creation + handoff is coordinated inside platform backend.
    wnd.InitGraphShared(mainWindow,callerReleasedMainContext);
    wnd.Configure(settings);
    wnd.GetSize(w,h);
    if w<=0 then w:=settings.width;
    if h<=0 then h:=settings.height;
    wnd.RequestResize(w,h);
    wnd.ApplyPendingSurface;
    // Explicit per-thread graphics bootstrap for this shared context.
    // Must run before startup "ready" signal, so first frame is deterministic.
    gfx.InitThreadContext(wnd);
    wnd.Show(true);
    wnd.ProcessMessages;
    wnd.active:=true;
    wnd.timings.Reset;
    wnd.capture.Reset;
    // signal caller that window is ready
    ewCtx^.resultWnd:=wnd;
    ewCtx^.startDone:=true;
    registered:=true;
    Log.Msg('Extra window ready: %s',[wnd.name]);
   except
    on e:Exception do begin
     ewCtx^.startFailed:=true;
     ewCtx^.errorMsg:=ExceptionMsg(e);
     ewCtx^.startDone:=true;
     ewCtx:=nil; // startup context is no longer valid after reporting result
      CriticalError(Format('Extra window startup error: %s',[ExceptionMsg(e)]));
     if wnd<>nil then begin
      try
       wnd.ReleaseRenderTargets;
       wnd.DoneGraph;
      except end;
      try
       wnd.Close;
      except end;
     end;
     exit;
    end;
   end;
   ewCtx:=nil; // startup context belongs to AddWindow stack and must not be used below

   // frame loop: an error fails the frame, not the window; when the frames keep failing,
   // the window shows the error state and tries a normal frame from time to time
   frameErrors:=0;
   retryTime:=0;
   lastError:='';
   repeats:=0;
   repeat
    errorState:=frameErrors>=FRAME_ERROR_LIMIT;
    if errorState and (CoreTime.Ticks>=retryTime) then begin
     errorState:=false;
     wnd.screenChanged:=true;
    end;
    try
     Thread.Ping;
     gfx.ResetPaintState; // a failed frame must not break the next ones
     wnd.RunQueuedCalls; // TWindow.QueueCall from other threads: before input and Process
     presented:=false;
     if wnd.timings.frameTimerReady then
      deltaUs:=round(Timer.Get(wnd.timings.frameTimer)*1000000)
     else
      deltaUs:=20000;
     sampleUs:=integer(Clamp(deltaUs,0,high(integer)));
     if wnd.timings.presentSampleAccUs<=high(integer)-sampleUs then
      inc(wnd.timings.presentSampleAccUs,sampleUs)
     else
      wnd.timings.presentSampleAccUs:=high(integer);
     if wnd.frameNum>0 then
      startUs:=wnd.frameStartUs+deltaUs
     else
      startUs:=0;
     wnd.SetFrameTiming(startUs,deltaUs);
     Timer.Start(wnd.timings.frameTimer);
     wnd.timings.frameTimerReady:=true;

     Thread.SuspendWatchdog; // the OS modal move/resize loop runs inside, see TGame.FrameLoop
     try
      wnd.ProcessMessages;
     finally
      Thread.ResumeWatchdog;
     end;
     if wnd.IsTerminated then break;
     wnd.LockState; // surface-change handlers and scene processing touch window state
     try
      wnd.ApplyPendingSurface; // rebuild the surface in this window's own thread
      // the pointer is sampled once per frame, as in the main window: hover follows it
      wnd.UpdateShiftState;
      wnd.FrameInput(true);
      if not errorState and wnd.OnFrame then
       wnd.screenChanged:=true;
     finally
      wnd.UnlockState;
     end;

     if not wnd.screenChanged then begin
      if minRedrawIntervalMs>0 then begin
       inc(wnd.timings.idleRedrawAccUs,integer(Clamp(deltaUs,0,high(integer))));
       if wnd.timings.idleRedrawAccUs>=minRedrawIntervalMs*1000 then
        wnd.screenChanged:=true;
      end else
       wnd.timings.idleRedrawAccUs:=0;
     end else
      wnd.timings.idleRedrawAccUs:=0;

     // render
     // drawn when not focused too, like the main window: a tool window shows live data
     if wnd.screenChanged and (wnd.state<>TWindowState.Minimized) then begin
      gfx.BeginPaint(nil);
      try
       if errorState then
        wnd.RenderErrorState
       else begin
        wnd.LockState;
        try
         wnd.ProcessEffects(integer(wnd.frameDeltaMs));
         gameEx.RenderScenesForWindow(wnd);
        finally
         wnd.UnlockState;
        end;
       end;
      finally
       gfx.EndPaint;
      end;
      wnd.PresentFrame;
      inc(wnd.frameNum);
      wnd.presentedGeneration:=wnd.surface.generation; // see TWindow.PresentRenderedFrame
      wnd.screenChanged:=false;
      wnd.timings.idleRedrawAccUs:=0;
      presented:=true;
     end else begin
      if wnd.state=TWindowState.Minimized then wnd.ProcessEffects(0,true);
      CoreTime.Sleep(5);
     end;

     if presented then begin
      wnd.timings.PushSample(wnd.timings.presentSampleAccUs,0,0,0,0,0);
      wnd.timings.presentSampleAccUs:=0;
      wnd.timings.UpdateFps;
     end;
     if not errorState and (frameErrors>0) then begin
      if frameErrors>=FRAME_ERROR_LIMIT then begin
       LogRepeats;
       Log.Msg('Extra window %s: frames work again',[wnd.name]);
      end;
      frameErrors:=0;
     end;
    except
     on e:Exception do begin
      inc(frameErrors);
      if ExceptionMsg(e)<>lastError then begin
       LogRepeats;
       lastError:=ExceptionMsg(e);
       CriticalError(Format('Extra window %s frame error: %s',[wnd.name,lastError]));
      end else
       inc(repeats);
      if frameErrors=FRAME_ERROR_LIMIT then
       Log.Error('Extra window %s: frames keep failing, showing the error state',[wnd.name]);
      if frameErrors>=FRAME_ERROR_LIMIT then begin
       retryTime:=CoreTime.Ticks+FRAME_ERROR_RETRY_MS;
       wnd.screenChanged:=true; // draw the error state
      end;
     end;
    end;
   until CurrentThread.Terminating;
   LogRepeats;

   // cleanup: the window's thread destroys it, the others got WINDOW_CLOSE_GRACE_MS to let go
   Log.Msg('Extra window closing: %s',[wnd.name]);
   closeStart:=CoreTime.Ticks;
   wnd.BeginClose; // also when the user closed it: no new calls, run the accepted ones
   wnd.Show(false);
   if gameEx.debugWindow=wnd then gameEx.debugWindow:=nil; // the debug layer goes to the main window
   // the handlers and the scene destructors are not engine code: their errors must not
   // leave the window and its graphics alive
   try
    Signal('ENGINE\WINDOW\CLOSED',TTag(wnd));
    wnd.RunQueuedCalls;
   except
    on e:Exception do
     CriticalError(Format('Extra window %s closing error: %s',[wnd.name,ExceptionMsg(e)]));
   end;
   while CoreTime.Ticks<closeStart+WINDOW_CLOSE_GRACE_MS do
    CoreTime.Sleep(5);
   try
    wnd.ReleaseRenderTargets;
    wnd.DestroyScenes;
   except
    on e:Exception do
     CriticalError(Format('Extra window %s: scenes destroy error: %s',[wnd.name,ExceptionMsg(e)]));
   end;
   wnd.DoneGraph;
   wnd.Close;
   if wnd.WaitReleased(2000) then begin
    window:=nil;
    FreeAndNil(wnd);
   end else
    Log.Error('Window %s is still acquired by another thread: not freed',[wnd.name]);
  except
   on e:Exception do
    CriticalError(Format('Extra window closing error: %s',[ExceptionMsg(e)]));
  end;
  if registered and (extraWindowCount>0) then Atomic.Dec(extraWindowCount);
  multiWindowMode:=(extraWindowCount>0);
  Log.Force('Extra window thread done');
 end;

procedure TGame.RenderScenesForWindow(wnd:TWindow);
begin
 wnd.RenderScenes(DrawOverlays);
end;

function TGame.AddWindow(settings:TGameSettings;const name:String8=''):TWindow;
 var
  ewCtx:TExtraWindowContext;
  th:IThread;
  callerIsMainThread:boolean;
  mainContextReleased:boolean;
 begin
  // Serialize only AddWindow startup path; do not block the whole game state lock.
  // Serialize extra-window startup across all callers/threads.
  mainContextReleased:=false;
  while Atomic.CmpExchange(addWindowBusy,1,0)<>0 do
   CoreTime.Sleep(1);
  try
   // Blocking call: returns only after extra-window thread reports startup success or failure.
   ASSERT(mainWindow<>nil,'Main window must exist before AddWindow');
   callerIsMainThread:=(mainThread<>nil) and mainThread.IsCurrent;
   if callerIsMainThread then begin
    mainWindow.ReleaseGraphContext;
    mainContextReleased:=true;
   end;
   ewCtx.settings:=settings;
   ewCtx.name:=name;
   if name='' then ewCtx.name:='Window'+Conv.ToStr(Atomic.Inc(extraWindowCounter));
   ewCtx.callerReleasedMainContext:=callerIsMainThread;
   ewCtx.resultWnd:=nil;
   ewCtx.startDone:=false;
   ewCtx.startFailed:=false;
   ewCtx.errorMsg:='';
   th:=Thread.Start('WndThread',ExtraWindowLoop,@ewCtx);
   // wait until startup result is reported (or thread dies unexpectedly)
   while (not ewCtx.startDone) and th.IsRunning do
    WaitWindowThreadStep;
   if ewCtx.startFailed then begin
    if ewCtx.errorMsg<>'' then
     raise EError.Create('Failed to create extra window: '+ewCtx.errorMsg)
    else
     raise EError.Create('Failed to create extra window');
   end;
   result:=ewCtx.resultWnd;
   if result=nil then
    raise EError.Create('Failed to create extra window: startup thread terminated before ready');
   result.renderThread:=th;
   Atomic.Inc(extraWindowCount);
   multiWindowMode:=(extraWindowCount>0); // enable texture RW-sync for shared mutable resources
  finally
   try
    if mainContextReleased then
     mainWindow.ActivateGraphContext;
   finally
    Atomic.Exchange(addWindowBusy,0);
   end;
  end;
 end;

// Close protocol: refuse new Acquire/Lock/QueueCall -> stop the window's thread (it runs
// the accepted calls on its way out) -> wait for Acquire references -> free
// The window's thread destroys the window: here it is only told to stop. The wait is on
// the thread object, the window may be freed meanwhile
procedure TGame.RemoveWindow(wnd:TWindow);
 var
  th:IThread;
 begin
  if wnd=nil then exit;
  ASSERT(wnd<>mainWindow,'RemoveWindow is for extra windows');
  th:=wnd.renderThread;
  wnd.Terminate;
  if th=nil then exit;
  th.Terminate;
  if th.IsCurrent then exit; // called in the window itself: it closes after this frame
  while th.IsRunning do
   WaitWindowThreadStep;
 end;

{ TVarTypeGameClass }

class function TVarTypeGameClass.GetField(variable:pointer;fieldName:string8;
  out varClass:TVarClass):pointer;
 begin
  // Use the base unknown-field contract until game reflection is implemented.
  result:=inherited GetField(variable,fieldName,varClass);
 end;

class function TVarTypeGameClass.ListFields:string8;
 var
  i:integer;
  sa:Strings8;
 begin
  with TGame(game) do begin
    for i:=0 to high(window.scenes) do
     sa.Add(String8('scene-'+window.scenes[i].name));
  end;
  result:=String8.Join(sa,',');
 end;

initialization
  PublishVar(@onFrameDelay,'onFrameDelay',TVarTypeInteger);
end.




