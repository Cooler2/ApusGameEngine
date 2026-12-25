// SDL2 platform backend: window class (TSDLGLWindow) and system services (TSDLPlatform)
//
// Copyright (C) 2020 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.Engine.SDLplatform;
interface
uses Types, sdl2, Apus.Core, Apus.Engine.API, Apus.Engine.OpenGL
 {$IFDEF GLES},dglOpenGLES{$ENDIF};

type
 
 TSDLEvents=array of TSDL_Event;

 { TSDLGLWindow }

 TSDLGLWindow=class(TWindow)
  constructor Create(aWnd:PSDL_Window;const windowName:String8);
  procedure Close; override;
  procedure Terminate; override;
  procedure Configure(params:TGameSettings); override;
  procedure Show(show:boolean); override;
  function GetHandle:THandle; override;
  procedure GetSize(out width,height:integer); override;
  procedure MoveTo(x,y:integer;width:integer=0;height:integer=0); override;
  procedure SetCaption(text:string); override;
  procedure Minimize; override;
  procedure Maximize; override;
  procedure Restore; override;
  procedure FlashWindow(count:integer); override;
  procedure ProcessMessages; override;
  function IsTerminated:boolean; override;
  procedure ScreenToClient(var p:TPoint); override;
  procedure ClientToScreen(var p:TPoint); override;
  procedure SampleOSPointer; override;
  procedure WarpPointer(const canvasPos:TPoint); override;
  procedure InitGraph; override;
  procedure InitGraphShared(primary:TWindow;mainContextReleased:boolean=false); override;
  procedure DoneGraph; override;
  procedure ReleaseGraphContext; override;
  procedure ActivateGraphContext; override;
  procedure PresentFrame; override;
  function SetVSync(divider:integer):boolean; override;
 private
  wnd:PSDL_Window;
  ctx:TSDL_GLContext;
  contextVAO:cardinal; // per-context VAO for shared secondary window
  terminated:boolean;
  reportedDPI:integer; // last DPI posted by CheckDPI, 0 until the first one
  graphInfo:TOpenGLContextDesc;
  sdlID:cardinal;              // SDL window ID: events carry it
  events:TSDLEvents;           // events routed to this window, guarded by sdlEvents
  eventCount:integer;
  mouseFocus:boolean;
  mousePoint:TPoint; // SDL logical coordinates from the last event pump
  dropList:Strings8;           // files of the drop in progress (SDL_DROPBEGIN..SDL_DROPCOMPLETE)
  customFrame:boolean;         // the window is borderless: the app draws the frame
  configured:boolean;          // Configure was called: the startup state is applied
  maximizePending:boolean;     // startup maximized state: applied on the first switch to dmWindow
  wasWindowed:boolean;         // the window mode has been configured: fullscreen leaves a geometry to return to
  restoreWindowed:boolean;     // fullscreen left the window mode: SDL returns the window to its rect and state
  limitMin,limitMax:TSize;     // size limits passed to SDL, window coordinates, 0 - not set
  procedure UpdateFrame;       // border on/off for the frame policy and the window state
  procedure UpdateSizeLimits;  // pass TWindow.sizeLimits to SDL when they change
  function FrameHitTestAt(const p:TSDL_Point):TSDL_HitTestResult;
  procedure AddEvent(const event:TSDL_Event);
  procedure HandleEvent(const event:TSDL_Event);
  function GetDPI:integer; // DPI of the display this window is currently on
  procedure CheckDPI;      // re-query it and post a change
  function CreateOpenGLContext(var graph:TOpenGLContextDesc;shareWithCurrent:boolean=false):UIntPtr;
 end;

 { TSDLPlatform }

 TSDLPlatform=class(TInterfacedObject,ISystemPlatform)
  constructor Create;
  function GetPlatformName:string;
  function CanChangeSettings:boolean;
  procedure GetScreenSize(out width,height:integer);
  procedure GetRealScreenSize(out width,height:integer);
  function GetScreenDPI:integer;

  function GetMousePos:TPoint; // Get mouse position on screen
  procedure SetMousePos(scrX,scrY:integer); // Move mouse cursor (screen coordinates)
  function GetSystemCursor(cursorId:integer):TCursorHandle;
  function LoadCursor(fname:string):TCursorHandle;
  procedure SetCursor(cur:TCursorHandle);
  procedure FreeCursor(cur:TCursorHandle);

  function GetShiftKeysState:cardinal;
  function CreateWindow(const name:String8;title:string):TWindow;
 end;

implementation
uses Apus.Engine.ResManGL, {$IFDEF MSWINDOWS}Windows, MultiMon,{$ENDIF}
  SysUtils, Apus.Log, Apus.Threads, Apus.Files, Apus.Strings, Apus.EventMan, Apus.Engine.Game, Apus.Images,
  Apus.GfxFormats, Apus.Engine.Controller, Apus.Engine.Types, Apus.Engine.Window
  {$IFDEF GLDESKTOP},dglOpenGL{$ENDIF}; // GLDESKTOP, not OPENGL: under GLES the desktop unit would shadow dglOpenGLES' loader procs

type
 TSDLController=record
  joystick:PSDL_Joystick;
  controller:PSDL_GameController;
  instanceID:TSDL_JoystickID;
end;
const
 glcsReady=0;
 glcsReleaseRequested=1;
 glcsReleased=2;
var
 savedLogHandler:TSDL_LogOutputFunction;
 glShareState:integer=glcsReady;
 SDLcontrollers:array[0..high(controllers)] of TSDLController;
 // SDL has one event queue for all windows, and every window's thread polls it. Polled
 // events are routed to their window's queue under this lock, so each window sees its
 // events in SDL order whichever thread polled them. A leaf lock: nothing is entered inside.
 sdlEvents:TLock;
 sdlWindows:array of TSDLGLWindow; // live windows, guarded by sdlEvents

// SDL device indices change when a device is unplugged. Events other than
// DEVICEADDED carry an instance ID, so keep our four public slots stable.
function ControllerSlot(instanceID:TSDL_JoystickID):integer;
 var
  i:integer;
 begin
  for i:=0 to high(SDLcontrollers) do
   if (SDLcontrollers[i].joystick<>nil) and
      (SDLcontrollers[i].instanceID=instanceID) then exit(i);
  result:=-1;
 end;

function GamepadButton(button:integer):TConButtonType;
 begin
  case button of
   SDL_CONTROLLER_BUTTON_A:result:=btButtonA;
   SDL_CONTROLLER_BUTTON_B:result:=btButtonB;
   SDL_CONTROLLER_BUTTON_X:result:=btButtonX;
   SDL_CONTROLLER_BUTTON_Y:result:=btButtonY;
   SDL_CONTROLLER_BUTTON_BACK:result:=btButtonBack;
   SDL_CONTROLLER_BUTTON_GUIDE:result:=btButtonGuide;
   SDL_CONTROLLER_BUTTON_START:result:=btButtonStart;
   SDL_CONTROLLER_BUTTON_DPAD_UP:result:=btButtonDPadUp;
   SDL_CONTROLLER_BUTTON_DPAD_DOWN:result:=btButtonDPadDown;
   SDL_CONTROLLER_BUTTON_DPAD_LEFT:result:=btButtonDPadLeft;
   SDL_CONTROLLER_BUTTON_DPAD_RIGHT:result:=btButtonDPadRight;
   SDL_CONTROLLER_BUTTON_LEFTSHOULDER:result:=btButtonLeftShoulder;
   SDL_CONTROLLER_BUTTON_RIGHTSHOULDER:result:=btButtonRightShoulder;
   else result:=btButton0;
  end;
 end;

procedure InitJoystick(idx:integer);
 var
  slot,i:integer;
  deviceID:TSDL_JoystickID;
  btn:TConButtonType;
 begin
  deviceID:=SDL_JoystickGetDeviceInstanceID(idx);
  if (deviceID<0) or (ControllerSlot(deviceID)>=0) then exit;
  slot:=0;
  while (slot<=high(SDLcontrollers)) and (SDLcontrollers[slot].joystick<>nil) do inc(slot);
  if slot>high(SDLcontrollers) then begin
   Log.Msg('SDL joystick %d: all controller slots in use',[idx]);
   exit;
  end;
  with SDLcontrollers[slot] do begin
   joystick:=SDL_JoystickOpen(idx);
   if joystick=nil then exit;
   instanceID:=SDL_JoystickInstanceID(joystick);
   controllers[slot]:=Default(TGameController);
   with controllers[slot] do begin
    index:=slot;
    controllerType:=gcJoystick;
    if SDL_JoystickGetType(joystick)=SDL_JOYSTICK_TYPE_WHEEL then controllerType:=gcWheel;
    numAxes:=SDL_JoystickNumAxes(joystick);
    numButtons:=SDL_JoystickNumButtons(joystick);
    name:=String8(SDL_JoystickName(joystick));
    for i:=0 to Min(numAxes-1,ord(atAxis7)) do
     axes[TConAxisType(i)]:=Clamp(SDL_JoystickGetAxis(joystick,i)/32767,-1,1);
    for i:=0 to Min(numButtons-1,ord(btButton15)) do
     Bits.SetBit(buttons,i,SDL_JoystickGetButton(joystick,i)<>0);
    if SDL_IsGameController(idx)=SDL_TRUE then begin
     controller:=SDL_GameControllerOpen(idx);
     if controller<>nil then begin
      controllerType:=gcGamepad;
      for i:=SDL_CONTROLLER_AXIS_LEFTX to SDL_CONTROLLER_AXIS_RIGHTY do
       axes[TConAxisType(ord(atLeftX)+i)]:=Clamp(SDL_GameControllerGetAxis(controller,TSDL_GameControllerAxis(i))/32767,-1,1);
      for i:=0 to SDL_CONTROLLER_BUTTON_MAX-1 do begin
       btn:=GamepadButton(i);
       if btn>=btButtonA then
        Bits.SetBit(buttons,ord(btn),SDL_GameControllerGetButton(controller,TSDL_GameControllerButton(i))<>0);
      end;
     end;
    end;
    Log.Msg('SDL controller slot %d, instance %d: "%s" axes:%d, buttons:%d',
      [index,SDLcontrollers[slot].instanceID,name,numAxes,numButtons]);
   end;
  end;
 end;

procedure InitControllers;
 var
  i:integer;
 begin
  for i:=0 to SDL_NumJoysticks-1 do InitJoystick(i);
 end;

{ TSDLGLWindow }

constructor TSDLGLWindow.Create(aWnd:PSDL_Window;const windowName:String8);
 begin
  inherited Create(windowName);
  wnd:=aWnd;
  ctx:=nil;
  contextVAO:=0;
  terminated:=false;
  sdlID:=SDL_GetWindowID(wnd);
  sdlEvents.Enter;
  try
   SetLength(sdlWindows,length(sdlWindows)+1);
   sdlWindows[high(sdlWindows)]:=self;
  finally
   sdlEvents.Leave;
  end;
 end;

{ TSDLPlatform }

function TSDLPlatform.CanChangeSettings:boolean;
 begin
  result:=true;
 end;

procedure TSDLGLWindow.ClientToScreen(var p:TPoint);
 var
  x,y:integer;
 begin
  SDL_GetWindowPosition(wnd,@x,@y);
  inc(p.x,x);
  inc(p.y,y);
 end;

procedure TSDLGLWindow.ScreenToClient(var p:TPoint);
 var
  x,y:integer;
 begin
  SDL_GetWindowPosition(wnd,@x,@y);
  dec(p.x,x);
  dec(p.y,y);
 end;

procedure TSDLGLWindow.WarpPointer(const canvasPos:TPoint);
 var
  p:TPoint;
  logicalWidth,logicalHeight:integer;
 begin
  if (clientWidth<=0) or (clientHeight<=0) then exit;
  p:=CanvasToClient(canvasPos);
  SDL_GetWindowSize(wnd,@logicalWidth,@logicalHeight);
  // SDL expects window coordinates in logical points. Warping within this
  // window also updates SDL's mouse state, unlike a global warp on some backends.
  mousePoint.x:=round(p.x*logicalWidth/clientWidth);
  mousePoint.y:=round(p.y*logicalHeight/clientHeight);
  SDL_WarpMouseInWindow(wnd,mousePoint.x,mousePoint.y);
  mouseFocus:=SDL_GetMouseFocus=wnd;
 end;

procedure TSDLGLWindow.SampleOSPointer;
 var
  pnt:TPoint;
  logicalWidth,logicalHeight:integer;
 begin
  if not mouseFocus then begin
   SetPointerOutside;
   exit;
  end;
  pnt:=mousePoint;
  SDL_GetWindowSize(wnd,@logicalWidth,@logicalHeight);
  if (logicalWidth<=0) or (logicalHeight<=0) then begin
   SetPointerOutside;
   exit;
  end;
  // SDL auto-capture can report negative coordinates. SetPointer clamps a
  // drag to the canvas edge and clears hover outside it when no button is held.
  pnt.x:=round(pnt.x*clientWidth/logicalWidth);
  pnt.y:=round(pnt.y*clientHeight/logicalHeight);
  SetPointer(pnt);
 end;

procedure TSDLGLWindow.Close;
 var
  i:integer;
 begin
  sdlEvents.Enter; // stop routing events here
  try
   for i:=high(sdlWindows) downto 0 do
    if sdlWindows[i]=self then begin
     sdlWindows[i]:=sdlWindows[high(sdlWindows)];
     SetLength(sdlWindows,high(sdlWindows));
    end;
   events:=nil;
   eventCount:=0;
  finally
   sdlEvents.Leave;
  end;
  SDL_DestroyWindow(wnd);
  wnd:=nil;
 end;

procedure TSDLGLWindow.Terminate;
 begin
  terminated:=true;
  if self=mainWindow then Signal('Engine\Cmd\Exit',0);
 end;

procedure TSDLGLWindow.FlashWindow(count:integer);
 begin
 end;

function TSDLPlatform.GetMousePos:TPoint;
 begin
  SDL_GetGlobalMouseState(@result.X,@result.Y);
 end;

procedure TSDLPlatform.SetMousePos(scrX,scrY:integer);
 begin
  SDL_WarpMouseGlobal(scrX,scrY);
 end;

function TSDLPlatform.GetPlatformName:string;
 begin
  result:='spSDL';
 end;

// Physical DPI of a display. Some backends (a few X11/Wayland setups) never know it -
// 96 keeps the surface model on the unscaled ladder instead of guessing.
function DisplayDPI(displayIndex:integer):integer;
 var
  ddpi:single;
 begin
  if SDL_GetDisplayDPI(displayIndex,@ddpi,nil,nil)<>0 then begin
   Log.Force('SDL: DPI query failed for display %d: %s. Assume 96 DPI',[displayIndex,SDL_GetError]);
   exit(96);
  end;
  result:=round(ddpi);
 end;

// The DPI of the primary display: asked before any window exists, to size the first one.
// Once a window is up, its own display is what matters - see TSDLGLWindow.GetDPI.
function TSDLPlatform.GetScreenDPI:integer;
 begin
  result:=DisplayDPI(0);
 end;

procedure TSDLPlatform.GetScreenSize(out width, height: integer);
 var
  mode:TSDL_DisplayMode;
 begin
  SDL_GetDesktopDisplayMode(0,@mode);
  width:=mode.w;
  height:=mode.h;
 end;

procedure TSDLPlatform.GetRealScreenSize(out width,height:integer);
 begin
  // not possible to query before window creation
  width:=0;
  height:=0;
 end;

function ModShiftState(keys:TSDL_KeyMod):cardinal;
 begin
  result:=0;
  if keys and KMOD_SHIFT>0 then result:=result or sscShift;
  if keys and KMOD_CTRL>0 then result:=result or sscCtrl;
  if keys and KMOD_ALT>0 then result:=result or sscAlt;
  if keys and KMOD_GUI>0 then result:=result or sscWin;

  if keys and KMOD_RSHIFT>0 then result:=result or sscRShift;
  if keys and KMOD_RCTRL>0 then result:=result or sscRCtrl;
  if keys and KMOD_RALT>0 then result:=result or sscRAlt;
  if keys and KMOD_RGUI>0 then result:=result or sscRWin;
 end;

function TSDLPlatform.GetShiftKeysState: cardinal;
 begin
  result:=ModShiftState(SDL_GetModState);
 end;

function TSDLPlatform.GetSystemCursor(cursorId: integer): TCursorHandle;
 var
  cur:integer;  // not WORD because of Delphi calling convention issue
 begin
  case cursorID of
   Apus.Engine.API.CursorID.Default:cur:=SDL_SYSTEM_CURSOR_ARROW;
   Apus.Engine.API.CursorID.Link:cur:=SDL_SYSTEM_CURSOR_HAND;
   Apus.Engine.API.CursorID.Wait:cur:=SDL_SYSTEM_CURSOR_WAIT;
   Apus.Engine.API.CursorID.Input:cur:=SDL_SYSTEM_CURSOR_IBEAM;
   Apus.Engine.API.CursorID.Help:cur:=SDL_SYSTEM_CURSOR_WAITARROW;
   Apus.Engine.API.CursorID.ResizeH:cur:=SDL_SYSTEM_CURSOR_SIZENS;
   Apus.Engine.API.CursorID.ResizeW:cur:=SDL_SYSTEM_CURSOR_SIZEWE;
   Apus.Engine.API.CursorID.ResizeHW:cur:=SDL_SYSTEM_CURSOR_SIZEALL;
   Apus.Engine.API.CursorID.ResizeNWSE:cur:=SDL_SYSTEM_CURSOR_SIZENWSE;
   Apus.Engine.API.CursorID.ResizeNESW:cur:=SDL_SYSTEM_CURSOR_SIZENESW;
   Apus.Engine.API.CursorID.Cross:cur:=SDL_SYSTEM_CURSOR_CROSSHAIR;
  end;
  result:=TCursorHandle(SDL_CreateSystemCursor(cur));
  if result=0 then
   Log.Error('Error - SDL_CSC failed: '+SDL_GetError);
 end;

function TSDLPlatform.LoadCursor(fname:string):TCursorHandle;
 var
  surface:PSDL_Surface;
  data:ByteArray;
  image:TRawImage;
  hotX,hotY:integer;
  cursor:PSDL_Cursor;
 begin
  try
   data:=Files.LoadAsBytes(Files.FixName(fname));
   image:=nil;
   LoadCUR(data,image,hotX,hotY);
   image.Lock;
   surface:=SDL_CreateRGBSurfaceFrom(image.data,image.width,image.height,32,image.pitch,
     $FF0000,$FF00,$FF,$FF000000);
   if surface=nil then raise EWarning.Create('Surface creation failed: '+SDL_GetError);
   cursor:=SDL_CreateColorCursor(surface,hotX,hotY);
   SDL_FreeSurface(surface);
   image.Unlock;
   result:=TCursorHandle(cursor);
  except
   on e:Exception do
    raise EWarning.Create('Failed to load cursor from %s: %s',[fname,ExceptionMsg(e)]);
  end;
 end;

procedure TSDLPlatform.SetCursor(cur:TCursorHandle);
 begin
  SDL_SetCursor(pointer(cur));
 end;

procedure TSDLPlatform.FreeCursor(cur:TCursorHandle);
 begin
  SDL_FreeCursor(pointer(cur));
 end;


function TSDLGLWindow.GetHandle:THandle;
 begin
  if wnd=nil then exit(0);
  result:=THandle(SDL_GetWindowID(wnd));
 end;

procedure TSDLGLWindow.GetSize(out width,height:integer);
 begin
  if wnd=nil then begin
   width:=0; height:=0;
  end else
   SDL_GL_GetDrawableSize(wnd,@width,@height);
 end;

function TSDLGLWindow.GetDPI:integer;
 var
  displayIndex:integer;
 begin
  if wnd=nil then exit(96);
  displayIndex:=SDL_GetWindowDisplayIndex(wnd);
  if displayIndex<0 then begin
   Log.Warn('SDL: cannot tell which display window "%s" is on: %s',[name,SDL_GetError]);
   exit(96);
  end;
  result:=DisplayDPI(displayIndex);
 end;

// Re-query the display DPI and post it if it changed - the SDL counterpart of
// WM_DPICHANGED (see Apus.Engine.WindowsPlatform). SDL 2 has no single reliable event
// for this, so every event that might mean a new DPI is funnelled here; reportedDPI
// filters out the duplicates, which surface.dpi cannot do because it lags a frame behind.
procedure TSDLGLWindow.CheckDPI;
 var
  dpi:integer;
 begin
  dpi:=GetDPI;
  if dpi=reportedDPI then exit;
  reportedDPI:=dpi;
  Log.Msg('SDL: window "%s" is on display %d at %d DPI',
    [name,SDL_GetWindowDisplayIndex(wnd),dpi]);
  RequestDPI(dpi);
 end;

procedure MyLogHandler(userdata: Pointer; category: TSDL_LogCategory; priority: TSDL_LogPriority; const msg: PAnsiChar); cdecl;
 begin
  if priority>=SDL_LOG_PRIORITY_ERROR then
   Log.Force('SDL: '+msg)
  else
   Log.Msg('SDL: '+msg);
  if Assigned(savedLogHandler) then
   savedLogHandler(userData,category,priority,msg);
 end;

constructor TSDLPlatform.Create;
 var
  plName:AnsiString;
  ver:TSDL_Version;
 begin
  {$IFDEF MSWINDOWS}
  SetEnvironmentVariable('SDL_AUDIODRIVER','winmm');
  {$ENDIF}
  // closing the last window is a close request (TWindow.RequestClose), not SDL_QUIT on top of it
  SDL_SetHint(SDL_HINT_QUIT_ON_LAST_WINDOW_CLOSE,'0');
  if SDL_Init(SDL_INIT_EVERYTHING)<>0 then
   raise EError.Create('SDL init error: '+SDL_GetError);
  SDL_EventState(SDL_DROPFILE,SDL_ENABLE); // on by default in SDL2, but windows accept drops only while it is on
  plName:=SDL_GetPlatform;
  SDL_GetVersion(@ver);
  SDL_LogGetOutputFunction(@savedLogHandler,nil);
  SDL_LogSetOutputFunction(MyLogHandler,nil);
  Log.Msg('SDL Platform Initialized. System: %s, runtime %d.%d.%d, headers %d.%d.%d',
    [plName,ver.major,ver.minor,ver.patch,SDL_MAJOR_VERSION,SDL_MINOR_VERSION,SDL_PATCHLEVEL]);
  InitControllers;
 end;

procedure ApplyOpenGLContextAttributes(const graph:TOpenGLContextDesc;shareWithCurrent:boolean);
 var
  major,minor,profileMask,flags:integer;
 begin
  major:=graph.minMajor;
  minor:=graph.minMinor;
  {$IFDEF GLES}
  // ES 3.0 baseline: do NOT apply the desktop 3.3 minimum clamp.
  profileMask:=SDL_GL_CONTEXT_PROFILE_ES;
  major:=3;
  minor:=0;
  {$ELSE}
  if (major<3) or ((major=3) and (minor<3)) then begin
   major:=3;
   minor:=3;
  end;
  profileMask:=SDL_GL_CONTEXT_PROFILE_COMPATIBILITY;
  if graph.profile=oglpCore then
   profileMask:=SDL_GL_CONTEXT_PROFILE_CORE;
  {$ENDIF}
  flags:=0;
  if graph.debugContext then flags:=flags or SDL_GL_CONTEXT_DEBUG_FLAG;
  if graph.forwardCompatible then flags:=flags or SDL_GL_CONTEXT_FORWARD_COMPATIBLE_FLAG;
  SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION,major);
  SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION,minor);
  SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK,profileMask);
  SDL_GL_SetAttribute(SDL_GL_CONTEXT_FLAGS,flags);
  SDL_GL_SetAttribute(SDL_GL_SHARE_WITH_CURRENT_CONTEXT,byte(shareWithCurrent));
  SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE,24); // SDL default is 16
 end;

function TSDLPlatform.CreateWindow(const name:String8;title:string):TWindow;
 var
  ust:UTF8String;
  localWindow:PSDL_Window;
 begin
   Log.Msg('CreateWindow: %s (%s)',[name,title]);
   ApplyOpenGLContextAttributes(oglContextTemplate,false);
   ust:=title;
   if robotDriven then SDL_SetHint(SDL_HINT_WINDOW_NO_ACTIVATION_WHEN_SHOWN,'1');
   // NB: SDL_WINDOWS_DPI_SCALING is deliberately left off. It would make SDL express
   // window sizes in logical points, while the engine already scales the requested size
   // by deviceScale itself (TGameApplication.SetupGameSettings) - the two would fight.
   localWindow:=SDL_CreateWindow(PAnsiChar(ust),SDL_WINDOWPOS_UNDEFINED,SDL_WINDOWPOS_UNDEFINED,100,100,
   SDL_WINDOW_OPENGL+SDL_WINDOW_HIDDEN+SDL_WINDOW_ALLOW_HIGHDPI{+SDL_WINDOW_RESIZABLE});
   if localWindow=nil then
    raise EError.Create('SDL window creation failed: '+SDL_GetError);
   result:=TSDLGLWindow.Create(localWindow,name);
  end;

function PackWords(p1,p2:integer):TTag;
 begin
  result:=TTag((p1 and $FFFF)+(p2 and $FFFF) shl 16);
 end;

function GetMouseButtonNum(btn:integer):integer;
 begin
  case btn of
   SDL_BUTTON_LEFT:exit(1);
   SDL_BUTTON_RIGHT:exit(2);
   SDL_BUTTON_MIDDLE:exit(3);
  end;
  result:=0;
 end;

// TKey of a key event. Letters and digits follow the layout, as Windows VK codes do (a
// letter of a non-Latin layout gives the Latin letter of its key, as on Windows); the
// other keys - the key at the position on the US layout.
function KeyFromSDL(sym,scancode:integer):TKey;
 begin
  case sym of
   ord('a')..ord('z'):result:=TKey(sym-32);
   ord('0')..ord('9'):result:=TKey(sym);
  else
   result:=Scan.ToKey(scancode);
  end;
 end;

// Route an event: target is its window, nil if the event is not window-specific; false
// if it names a window that is not ours (any more). Call under sdlEvents.
function FindEventWindow(const event:TSDL_Event;out target:TSDLGLWindow):boolean;
 var
  id:cardinal;
  i:integer;
 begin
  target:=nil;
  case event.type_ of
   SDL_WINDOWEVENT:id:=event.window.windowID;
   SDL_MOUSEBUTTONDOWN,SDL_MOUSEBUTTONUP:id:=event.button.windowID;
   SDL_MOUSEWHEEL:id:=event.wheel.windowID;
   SDL_KEYDOWN,SDL_KEYUP:id:=event.key.windowID;
   SDL_TEXTINPUT:id:=event.text.windowID;
   SDL_DROPFILE..SDL_DROPCOMPLETE:id:=event.drop.windowID;
   SDL_QUITEV:begin // the app quits: the main window decides (TWindow.RequestClose)
    if mainWindow is TSDLGLWindow then target:=TSDLGLWindow(mainWindow);
    exit(true);
   end;
   SDL_JOYAXISMOTION..SDL_JOYDEVICEREMOVED,
   SDL_CONTROLLERAXISMOTION..SDL_CONTROLLERDEVICEREMAPPED:begin
    // Controller state and gamepad navigation belong to the main window.
    if mainWindow is TSDLGLWindow then target:=TSDLGLWindow(mainWindow);
    exit(true);
   end;
   else exit(true);
  end;
  if id=0 then exit(true); // e.g. a key without a focused window
  for i:=0 to high(sdlWindows) do
   if sdlWindows[i].sdlID=id then begin
    target:=sdlWindows[i];
    exit(true);
   end;
  result:=false;
 end;

procedure ProcessControllerEvent(event:TSDL_Event);
 var
  n,axis,button:integer;
  cButton:TConButtonType;
  tag:TTag;
  oldButtons:cardinal;
 begin
  case event.type_ of
   SDL_JOYDEVICEADDED:InitJoystick(event.jdevice.which);

   SDL_JOYDEVICEREMOVED:begin
    n:=ControllerSlot(event.jdevice.which);
    if n<0 then exit;
    Log.Msg('SDL: delete controller slot %d',[n]);
    oldButtons:=controllers[n].buttons;
    controllers[n]:=Default(TGameController);
    controllers[n].index:=n;
    with SDLcontrollers[n] do begin
     if controller<>nil then SDL_GameControllerClose(controller);
     SDL_JoystickClose(joystick);
    end;
    SDLcontrollers[n]:=Default(TSDLController);
    // A disconnected controller cannot leave a pressed button or UI gesture behind.
    for cButton:=low(TConButtonType) to high(TConButtonType) do
     if Bits.Get(oldButtons,ord(cButton)) then begin
      tag:=PackTag(ord(cButton),n,0,0);
      if cButton>=btButtonA then Signal('GAMEPAD\BTNUP\'+GetButtonName(cButton),tag)
       else Signal('JOY\BTNUP',tag);
     end;
   end;

   SDL_JOYAXISMOTION:begin
    n:=ControllerSlot(event.jaxis.which);
    if n<0 then exit;
    axis:=event.jaxis.axis;
    if axis in [0..7] then
     controllers[n].axes[TConAxisType(axis)]:=Clamp(event.jaxis.value/32767,-1,1);
   end;

   SDL_JOYBUTTONDOWN,SDL_JOYBUTTONUP:begin
    n:=ControllerSlot(event.jbutton.which);
    if n<0 then exit;
    button:=event.jbutton.button;
    if button in [0..15] then begin
     tag:=PackTag(button,n,0,0);
     if event.type_=SDL_JOYBUTTONDOWN then begin
      Bits.SetBit(controllers[n].buttons,button,true);
      Signal('JOY\BTNDOWN',tag);
     end else begin
      Bits.SetBit(controllers[n].buttons,button,false);
      Signal('JOY\BTNUP',tag);
     end;
    end;
   end;

   SDL_CONTROLLERAXISMOTION:begin
    n:=ControllerSlot(event.caxis.which);
    if n<0 then exit;
    axis:=event.caxis.axis;
    if axis in [SDL_CONTROLLER_AXIS_LEFTX..SDL_CONTROLLER_AXIS_RIGHTY] then
     controllers[n].axes[TConAxisType(ord(atLeftX)+axis)]:=Clamp(event.caxis.value/32767,-1,1);
   end;

   SDL_CONTROLLERBUTTONDOWN,SDL_CONTROLLERBUTTONUP:begin
    n:=ControllerSlot(event.cbutton.which);
    if n<0 then exit;
    cButton:=GamepadButton(event.cbutton.button);
    if cButton<btButtonA then exit;
    tag:=PackTag(ord(cButton),n,0,0);
    if event.type_=SDL_CONTROLLERBUTTONDOWN then begin
     Bits.SetBit(controllers[n].buttons,ord(cButton),true);
     Signal('GAMEPAD\BTNDOWN\'+GetButtonName(cButton),tag);
    end else begin
     Bits.SetBit(controllers[n].buttons,ord(cButton),false);
     Signal('GAMEPAD\BTNUP\'+GetButtonName(cButton),tag);
    end;
   end;
  end;
 end;

procedure TSDLGLWindow.AddEvent(const event:TSDL_Event);
 begin
  if eventCount>=length(events) then SetLength(events,eventCount*2+16);
  events[eventCount]:=event;
  inc(eventCount);
 end;

// Poll the shared SDL queue, route the events, then handle the ones of this window
// (and the ones of no window). Events polled by another window's thread are handled
// here at the latest on the next frame.
procedure TSDLGLWindow.ProcessMessages;
 var
  event:TSDL_Event;
  target:TSDLGLWindow;
  list:TSDLEvents;
  i,count:integer;
 begin
  sdlEvents.Enter;
  try
   while SDL_PollEvent(@event)<>0 do begin
    if not FindEventWindow(event,target) then begin
     if event.type_=SDL_WINDOWEVENT then continue; // a closed window: drop
     target:=self; // input with a stale window ID: as before routing existed
    end;
    if target=nil then target:=self;
    target.AddEvent(event);
   end;
   // The mouse position belongs to the focus window. Sample both before
   // another window can pump events, without taking sdlEvents under LockState.
   mouseFocus:=SDL_GetMouseFocus=wnd;
   if mouseFocus then SDL_GetMouseState(@mousePoint.x,@mousePoint.y);
   list:=events;
   count:=eventCount;
   events:=nil;
   eventCount:=0;
  finally
   sdlEvents.Leave;
  end;
  for i:=0 to count-1 do
   HandleEvent(list[i]);
  UpdateSizeLimits;
 end;

// Handle an event routed to this window, in this window's thread
procedure TSDLGLWindow.HandleEvent(const event:TSDL_Event);
 var
  ust:String8;
  wst:String16;
  i,len,w,h:integer;
  mbtn:integer;
 begin
  if game=nil then exit;
  case event.type_ of
   SDL_WINDOWEVENT:begin
    case event.window.event of
     // A visible window can regain focus without a SHOWN event (e.g. Tool -> Main).
     SDL_WINDOWEVENT_FOCUS_GAINED:if not active then Signal('ENGINE\SETACTIVE',1);
     // a drag does not survive switching to another window (SDL 2.0.22+ captures the
     // pointer while a button is held, so a release outside still comes), held keys are
     // released (SDL releases them too: the second release is dropped)
     SDL_WINDOWEVENT_FOCUS_LOST:begin
      PlatformCancelGesture;
      PlatformReleaseKeys;
      if active then Signal('ENGINE\SETACTIVE',0);
     end;
     SDL_WINDOWEVENT_HIDDEN:begin
      PlatformCancelGesture;
      PlatformReleaseKeys;
      Log.Msg('Window hidden');
      Signal('ENGINE\SETACTIVE',0);
      Signal('ENGINE\WINDOW\HIDDEN');
     end;
     SDL_WINDOWEVENT_SHOWN:begin
      Log.Msg('Window shown');
      Signal('ENGINE\SETACTIVE',1);
      Signal('ENGINE\WINDOW\SHOWN');
     end;
     SDL_WINDOWEVENT_MINIMIZED:begin
      PlatformCancelGesture;
      PlatformReleaseKeys;
      Log.Msg('Window minimized');
      Signal('ENGINE\SETACTIVE',0);
      PlatformStateChanged(TWindowState.Minimized);
     end;
     SDL_WINDOWEVENT_RESTORED:begin
      Log.Msg('Window restored');
      Signal('ENGINE\SETACTIVE',1);
      PlatformStateChanged(TWindowState.Normal);
      UpdateFrame;
     end;
     SDL_WINDOWEVENT_MAXIMIZED:begin
      Log.Msg('Window maximized');
      PlatformStateChanged(TWindowState.Maximized);
      UpdateFrame;
     end;
     SDL_WINDOWEVENT_CLOSE:RequestClose;
     // RESIZED covers user/window-manager resizing, SIZE_CHANGED also covers
      // programmatic ones (SDL_SetWindowSize) - both just post the request,
      // the window's own thread applies it at the start of its next frame.
     SDL_WINDOWEVENT_RESIZED,SDL_WINDOWEVENT_SIZE_CHANGED:begin
      GetSize(w,h);
      RequestResize(w,h);
      CheckDPI; // the display scale may have changed under a still window
     end;
     // The window may have landed on a display of a different DPI. DISPLAY_CHANGED is
     // the precise event (SDL 2.0.18+), MOVED the fallback for older runtimes; MOVED
     // also arrives per dragged pixel, hence the filtering inside CheckDPI.
     SDL_WINDOWEVENT_MOVED,SDL_WINDOWEVENT_DISPLAY_CHANGED:CheckDPI;
    end;
   end;

   // SDL_MOUSEMOTION intentionally not handled here:
   // mouse position is sampled once per frame via TWindow.SamplePointer,
   // which avoids OS-rate event flood on high-polling-rate mice.

   SDL_MOUSEBUTTONDOWN:begin
    if not game.GetSettings.showSystemCursor then systemPlatform.SetCursor(0);
    mbtn:=GetMouseButtonNum(event.button.button);
    // signals MOUSE\BTNDOWN, samples the pointer and dispatches (not in the virtual mouse mode)
    PlatformMouseButton(mbtn,true);
   end;

   SDL_MOUSEBUTTONUP:begin
    if not game.GetSettings.showSystemCursor then systemPlatform.SetCursor(0);
    mbtn:=GetMouseButtonNum(event.button.button);
    PlatformMouseButton(mbtn,false);
   end;

   SDL_MOUSEWHEEL:begin
    // SDL counts notches, the engine uses the Windows units (WHEEL_DELTA=120 per notch).
    // With natural scrolling (SDL_MOUSEWHEEL_FLIPPED) y is already inverted by the OS
    // setting - kept as is, as WM_MOUSEWHEEL delivers it
    PlatformMouseWheel(event.wheel.y*120);
   end;

   // the physical keyboard is ignored while the virtual input is active
   // the handlers see the shift keys of the event, not of the frame start
   SDL_KEYDOWN:if not virtualInput.IsActive then begin
    shiftState:=ModShiftState(event.key.keysym.mod_);
    Signal('KBD\KEYDOWN',ord(KeyFromSDL(event.key.keysym.sym,event.key.keysym.scancode))+
      integer(event.key.keysym.scancode) shl 16);
   end;

   SDL_KEYUP:if not virtualInput.IsActive then begin
    shiftState:=ModShiftState(event.key.keysym.mod_);
    Signal('KBD\KEYUP',ord(KeyFromSDL(event.key.keysym.sym,event.key.keysym.scancode))+
      integer(event.key.keysym.scancode) shl 16);
   end;

   SDL_TEXTINPUT:if not virtualInput.IsActive then begin
    len:=StrLen(event.text.text);
    SetLength(ust,len);
    move(event.text.text,ust[1],len);
    wst:=UTF8.ToWide(ust);
    for i:=1 to length(wst) do
     Signal('KBD\UNICHAR',word(wst[i]));
   end;

   // SDL2 reports no drop point
   SDL_DROPBEGIN:dropList:=nil;
   SDL_DROPFILE:begin
    len:=StrLen(event.drop.file_);
    SetLength(ust,len);
    if len>0 then move(event.drop.file_^,ust[1],len); // raw copy: SDL paths are UTF-8
    SDL_free(event.drop.file_);
    dropList.Add(ust);
   end;
   SDL_DROPTEXT:SDL_free(event.drop.file_);
   SDL_DROPCOMPLETE:begin
    PlatformDropFiles(dropList,Types.Point(-1,-1),false);
    dropList:=nil;
   end;

   // the OS quit command (Cmd+Q, Ctrl+C in a terminal), routed to the main window: a close
   // request of the main window
   SDL_QUITEV:
    if self=mainWindow then RequestClose
     else Signal('Engine\Cmd\Exit',0);

   SDL_JOYAXISMOTION..SDL_JOYDEVICEREMOVED:ProcessControllerEvent(event);
   SDL_CONTROLLERAXISMOTION..SDL_CONTROLLERDEVICEREMAPPED:ProcessControllerEvent(event);

  end;
 end;

function TSDLGLWindow.IsTerminated:boolean;
 begin
  result:=terminated;
 end;

procedure TSDLGLWindow.Minimize;
 begin
  SDL_MinimizeWindow(wnd);
 end;

// SDL hit test: called while SDL pumps events, under X11 possibly on another window's thread
function FrameHitTestCallback(win:PSDL_Window;const area:PSDL_Point;data:Pointer):TSDL_HitTestResult; cdecl;
 begin
  result:=SDL_HITTEST_NORMAL;
  try
   result:=TSDLGLWindow(data).FrameHitTestAt(area^);
  except
   on e:Exception do Log.Warn('Frame hit test: '+ExceptionMsg(e));
  end;
 end;

// Hit test of an app-drawn frame, p - window coordinates: resize edges first, then frameHitTest
function TSDLGLWindow.FrameHitTestAt(const p:TSDL_Point):TSDL_HitTestResult;
 const
  results:array[TWindowArea] of TSDL_HitTestResult=(SDL_HITTEST_NORMAL,SDL_HITTEST_DRAGGABLE,
   SDL_HITTEST_RESIZE_LEFT,SDL_HITTEST_RESIZE_RIGHT,SDL_HITTEST_RESIZE_TOP,SDL_HITTEST_RESIZE_BOTTOM,
   SDL_HITTEST_RESIZE_TOPLEFT,SDL_HITTEST_RESIZE_TOPRIGHT,SDL_HITTEST_RESIZE_BOTTOMLEFT,
   SDL_HITTEST_RESIZE_BOTTOMRIGHT);
 var
  flags:TSDL_WindowFlags;
  sizeable,left,right,top,bottom:boolean;
  ww,wh,dw,dh,border:integer;
  kx,ky:single;
  cp:TPoint;
  area:TWindowArea;
  hitTest:TWindowHitTest;
  oldWindow:TWindow;
 begin
  result:=SDL_HITTEST_NORMAL;
  if not customFrame then exit;
  flags:=SDL_GetWindowFlags(wnd);
  sizeable:=(flags and SDL_WINDOW_RESIZABLE<>0) and (flags and SDL_WINDOW_MAXIMIZED=0);
  SDL_GetWindowSize(wnd,@ww,@wh);
  SDL_GL_GetDrawableSize(wnd,@dw,@dh);
  if (ww<=0) or (wh<=0) then exit;
  kx:=dw/ww; ky:=dh/wh; // drawable pixels per window coordinate
  if sizeable then begin
   border:=Max(2,round(8*surface.dpi/96/kx)); // as the OS frame: 8 pixels at 96 DPI
   left:=p.x<border;
   right:=p.x>=ww-border;
   top:=p.y<border;
   bottom:=p.y>=wh-border;
   if top and left then exit(SDL_HITTEST_RESIZE_TOPLEFT);
   if top and right then exit(SDL_HITTEST_RESIZE_TOPRIGHT);
   if bottom and left then exit(SDL_HITTEST_RESIZE_BOTTOMLEFT);
   if bottom and right then exit(SDL_HITTEST_RESIZE_BOTTOMRIGHT);
   if left then exit(SDL_HITTEST_RESIZE_LEFT);
   if right then exit(SDL_HITTEST_RESIZE_RIGHT);
   if top then exit(SDL_HITTEST_RESIZE_TOP);
   if bottom then exit(SDL_HITTEST_RESIZE_BOTTOM);
  end;
  LockState;
  hitTest:=frameHitTest;
  UnlockState;
  area:=TWindowArea.Client;
  if Assigned(hitTest) and TryClientToCanvas(Types.Point(round(p.x*kx),round(p.y*ky)),cp) then begin
   // the provider may use the window's UI: the threadvar must point at this window
   oldWindow:=Apus.Engine.API.window;
   Apus.Engine.API.window:=self;
   try
    area:=hitTest(cp.x,cp.y);
   finally
    Apus.Engine.API.window:=oldWindow;
   end;
  end;
  if not sizeable and (area>TWindowArea.Caption) then area:=TWindowArea.Client;
  result:=results[area];
 end;

{$IFDEF MSWINDOWS}
// On Windows SDL keeps the client rect when the border changes and doesn't lay out a maximized
// window again: fit it to the work area of its monitor (the restore rect is kept by the OS)
procedure FitMaximizedToWorkArea(wnd:PSDL_Window);
 var
  info:TSDL_SysWMinfo;
  mi:TMonitorInfo;
 begin
  SDL_VERSION(info.version);
  if SDL_GetWindowWMInfo(wnd,@info)=SDL_FALSE then exit;
  mi.cbSize:=sizeof(mi);
  if not GetMonitorInfo(MonitorFromWindow(info.win.window,MONITOR_DEFAULTTONEAREST),@mi) then exit;
  with mi.rcWork do
   SetWindowPos(info.win.window,0,left,top,right-left,bottom-top,SWP_NOZORDER or SWP_NOACTIVATE);
 end;
{$ENDIF}

// SDL keeps the border state itself: a window maximized with CustomWhenMaximized loses it
procedure TSDLGLWindow.UpdateFrame;
 var
  flags:TSDL_WindowFlags;
  want:boolean;
 begin
  flags:=SDL_GetWindowFlags(wnd);
  if flags and SDL_WINDOW_FULLSCREEN<>0 then exit; // no border to change in fullscreen
  want:=(frame=TWindowFrame.Custom) or
   ((frame=TWindowFrame.CustomWhenMaximized) and (flags and SDL_WINDOW_MAXIMIZED<>0));
  if want=customFrame then exit;
  customFrame:=want;
  if want then SDL_SetWindowBordered(wnd,SDL_FALSE)
   else SDL_SetWindowBordered(wnd,SDL_TRUE);
  {$IFDEF MSWINDOWS}
  if flags and SDL_WINDOW_MAXIMIZED<>0 then FitMaximizedToWorkArea(wnd);
  {$ENDIF}
 end;

// sizeLimits are canvas units of the client, SDL limits - window coordinates of the client.
// SDL can't drop a limit: a removed one becomes the smallest/largest size it accepts
procedure TSDLGLWindow.UpdateSizeLimits;
 const
  NO_MAX=16384;
 var
  limits:TWindowSizeLimits;
  minSize,maxSize:TSize;
  ww,wh,dw,dh:integer;
  k:single;
 begin
  if SDL_GetWindowFlags(wnd) and SDL_WINDOW_FULLSCREEN<>0 then exit;
  LockState;
  limits:=sizeLimits;
  UnlockState;
  minSize.cx:=0; minSize.cy:=0;
  maxSize.cx:=0; maxSize.cy:=0;
  if Assigned(limits) then limits(minSize,maxSize);
  k:=1; // window coordinates per canvas unit
  if (surface.canvasSize.cx>0) and (surface.displayRect.Width>0) then
   k:=surface.displayRect.Width/surface.canvasSize.cx;
  SDL_GetWindowSize(wnd,@ww,@wh);
  SDL_GL_GetDrawableSize(wnd,@dw,@dh);
  if (ww>0) and (dw>0) then k:=k*ww/dw;
  minSize.cx:=round(minSize.cx*k); minSize.cy:=round(minSize.cy*k);
  maxSize.cx:=round(maxSize.cx*k); maxSize.cy:=round(maxSize.cy*k);
  if (minSize.cx<>limitMin.cx) or (minSize.cy<>limitMin.cy) then begin
   SDL_SetWindowMinimumSize(wnd,Max(1,minSize.cx),Max(1,minSize.cy));
   limitMin:=minSize;
  end;
  if (maxSize.cx<>limitMax.cx) or (maxSize.cy<>limitMax.cy) then begin
   if maxSize.cx<=0 then ww:=NO_MAX else ww:=maxSize.cx;
   if maxSize.cy<=0 then wh:=NO_MAX else wh:=maxSize.cy;
   SDL_SetWindowMaximumSize(wnd,ww,wh);
   limitMax:=maxSize;
  end;
 end;

procedure TSDLGLWindow.Maximize;
 begin
  SDL_MaximizeWindow(wnd);
 end;

procedure TSDLGLWindow.Restore;
 begin
  SDL_RestoreWindow(wnd);
 end;

procedure TSDLGLWindow.MoveTo(x,y:integer;width:integer;
  height: integer);
 begin
  if (width>0) and (height>0) then
   SDL_SetWindowSize(wnd,width,height);
  SDL_SetWindowPosition(wnd,x,y);
 end;

function TSDLGLWindow.CreateOpenGLContext(var graph:TOpenGLContextDesc;shareWithCurrent:boolean=false):UIntPtr;
 var
  major,minor,profile,flags:integer;
  requestedProfile:TOpenGLContextProfile;
  requestedDebug,requestedForward:boolean;
 begin
  Log.Msg('Create GL Context');
  requestedProfile:=graph.profile;
  requestedDebug:=graph.debugContext;
  requestedForward:=graph.forwardCompatible;
  ApplyOpenGLContextAttributes(graph,shareWithCurrent);
  try
   ctx:=SDL_GL_CreateContext(wnd);
  finally
   if shareWithCurrent then
    SDL_GL_SetAttribute(SDL_GL_SHARE_WITH_CURRENT_CONTEXT,0);
  end;
  result:=UIntPtr(ctx);

  {$IFDEF GLES}
  // dglOpenGLES has no lazy self-binding stubs like dglOpenGL: load entry points
  // explicitly, resolving through SDL instead of dlopen'ing the GLES library ourselves.
  if ctx<>nil then begin
   SetExternalProcAddressResolver(TdglExternalProcAddress(@SDL_GL_GetProcAddress));
   ReadOpenGLCore;
   ReadCoreVersion;
   ReadExtensions;
  end;
  {$ENDIF}

  graph.actualMajor:=0;
  graph.actualMinor:=0;
  graph.profile:=oglpAny;
  graph.debugContext:=false;
  graph.forwardCompatible:=false;
  graph.requestAccepted:=ctx<>nil;
  if ctx<>nil then begin
   SDL_GL_GetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION,@major);
   SDL_GL_GetAttribute(SDL_GL_CONTEXT_MINOR_VERSION,@minor);
   SDL_GL_GetAttribute(SDL_GL_CONTEXT_PROFILE_MASK,@profile);
   SDL_GL_GetAttribute(SDL_GL_CONTEXT_FLAGS,@flags);
   graph.actualMajor:=major;
   graph.actualMinor:=minor;
   case profile of
    SDL_GL_CONTEXT_PROFILE_CORE:graph.profile:=oglpCore;
    SDL_GL_CONTEXT_PROFILE_COMPATIBILITY:graph.profile:=oglpCompatibility;
    SDL_GL_CONTEXT_PROFILE_ES:graph.profile:=oglpES;
    else graph.profile:=oglpAny;
   end;
   graph.debugContext:=(flags and SDL_GL_CONTEXT_DEBUG_FLAG)<>0;
   graph.forwardCompatible:=(flags and SDL_GL_CONTEXT_FORWARD_COMPATIBLE_FLAG)<>0;
    graph.requestAccepted:=graph.requestAccepted and
     ((requestedProfile=oglpAny) or (graph.profile=requestedProfile)) and
     ((not requestedDebug) or graph.debugContext) and
     ((not requestedForward) or graph.forwardCompatible);
   end;
  end;

procedure TSDLGLWindow.InitGraph;
 begin
  graphInfo:=oglContextTemplate;
  graphInfo.actualMajor:=0;
  graphInfo.actualMinor:=0;
  graphInfo.requestAccepted:=false;
  if CreateOpenGLContext(graphInfo)=0 then
   raise EError.Create('Can''t create OpenGL context');
  oglContextInfo:=graphInfo;
 end;

procedure TSDLGLWindow.InitGraphShared(primary:TWindow;mainContextReleased:boolean=false);
 var
  src:TSDLGLWindow;
  vao:cardinal;
 begin
  ASSERT(primary<>nil);
  ASSERT(primary is TSDLGLWindow,'Primary must be TSDLGLWindow');
  src:=TSDLGLWindow(primary);
  ASSERT(src.ctx<>nil,'Primary window has no GL context');
  graphInfo:=src.graphInfo;
  graphInfo.actualMajor:=0;
  graphInfo.actualMinor:=0;
  graphInfo.requestAccepted:=false;
  if not mainContextReleased then begin
   Atomic.Exchange(glShareState,glcsReleaseRequested);
   Log.Msg('AddWindow: requesting SDL GL context release from main thread');
   while glShareState<>glcsReleased do
    CoreTime.Sleep(1);
   Log.Msg('AddWindow: main thread released SDL GL context');
  end else
   Log.Msg('AddWindow: main thread SDL GL context already released by caller');
  try
   if SDL_GL_MakeCurrent(src.wnd,src.ctx)<>0 then
    raise EError.Create('Can''t activate primary SDL GL context for sharing: '+SDL_GetError);
   try
    if CreateOpenGLContext(graphInfo,true)=0 then
     raise EError.Create('Can''t create shared OpenGL context: '+SDL_GetError);
   except
    SDL_GL_MakeCurrent(src.wnd,nil);
    raise;
   end;
   oglContextInfo:=graphInfo;
   SetupGLDebugOutputForCurrentContext(graphInfo,'secondary:'+name);
   if graphInfo.profile=oglpCore then begin
    vao:=0;
    glGenVertexArrays(1,@vao);
    if vao<>0 then TrackGLResource(grVAO,1);
    glBindVertexArray(vao);
    contextVAO:=vao;
    Log.Msg('Extra window VAO created: %d',[vao]);
   end;
  finally
   if not mainContextReleased then
    Atomic.Exchange(glShareState,glcsReady);
  end;
 end;

procedure TSDLGLWindow.PresentFrame;
 begin
  if self=mainWindow then
   if Atomic.CmpExchange(glShareState,glcsReleased,glcsReleaseRequested)=glcsReleaseRequested then begin
    ReleaseGraphContext;
    Log.Msg('Main thread released SDL GL context for AddWindow');
    while glShareState<>glcsReady do
     CoreTime.Sleep(1);
    ActivateGraphContext;
    Log.Msg('Main thread reacquired SDL GL context');
   end;
  SDL_GL_SwapWindow(wnd);
 end;

function TSDLGLWindow.SetVSync(divider:integer):boolean;
begin
  result:=SDL_GL_SetSwapInterval(divider)=0;
end;

procedure TSDLGLWindow.DoneGraph;
 begin
  if (ctx<>nil) and (SDL_GL_GetCurrentContext=ctx) then ReleaseGLThreadResources;
  if contextVAO<>0 then begin
   glDeleteVertexArrays(1,@contextVAO);
   TrackGLResource(grVAO,-1);
   Log.Msg('Extra window VAO deleted: %d',[contextVAO]);
   contextVAO:=0;
  end;
  if ctx<>nil then
   SDL_GL_DeleteContext(ctx);
  ctx:=nil;
 end;

procedure TSDLGLWindow.ReleaseGraphContext;
 begin
  SDL_GL_MakeCurrent(wnd,nil);
 end;

procedure TSDLGLWindow.ActivateGraphContext;
 begin
  if ctx=nil then exit;
  if SDL_GL_MakeCurrent(wnd,ctx)<>0 then
   Log.Warn('Failed to activate SDL GL context: '+SDL_GetError);
 end;

procedure TSDLGLWindow.Configure(params:TGameSettings);
 var
  mode:TSDL_DisplayMode;
  w,h,screenWidth,screenHeight,cw,ch:integer;
 begin
   Log.Msg('Configure main window');

   SDL_GetDesktopDisplayMode(0,@mode);
   screenWidth:=mode.w;
   screenHeight:=mode.h;
   w:=params.width;
   h:=params.height;
   if not configured then begin
    configured:=true;
    maximizePending:=params.maximized and (Apus.Engine.Types.dmWindow in [params.mode,params.altMode]);
   end;
   {$IFDEF ANDROID}
   // Android owns the native surface size. SDL_SetWindowSize only changes SDL's
   // logical drawable size here, leaving it out of sync with the Java surface.
   SDL_SetWindowResizable(wnd,SDL_TRUE);
   if params.mode in [dmFullScreen,dmSwitchResolution] then
     SDL_SetWindowFullscreen(wnd,SDL_WINDOW_FULLSCREEN_DESKTOP)
   else
     SDL_SetWindowFullscreen(wnd,0);
   {$ELSE}
   if params.mode in [dmWindow,dmFixedWindow] then frame:=params.frame
    else frame:=TWindowFrame.System;
   if SDL_SetWindowHitTest(wnd,FrameHitTestCallback,self)<>0 then
    Log.Warn('SDL_SetWindowHitTest: '+SDL_GetError);
   case params.mode of
    dmWindow,dmFixedWindow:begin
      SDL_SetWindowFullscreen(wnd,0);
      if params.mode=Apus.Engine.Types.dmWindow then
        SDL_SetWindowResizable(wnd,SDL_TRUE)
      else
        SDL_SetWindowResizable(wnd,SDL_FALSE);
      UpdateFrame;

      if not restoreWindowed then begin
        SDL_SetWindowSize(wnd,w,h);
        SDL_GetWindowSize(wnd,@w,@h);
        MoveTo((screenWidth-w) div 2,(screenHeight-h) div 2,-1,-1);
      end;
      restoreWindowed:=false;
      wasWindowed:=true;
      // the normal size is set above, so Restore returns to it
      if maximizePending and (params.mode=Apus.Engine.Types.dmWindow) then begin
        maximizePending:=false;
        SDL_MaximizeWindow(wnd);
      end;
    end;
    dmFullScreen:begin
      restoreWindowed:=wasWindowed;
      SDL_SetWindowFullscreen(wnd,SDL_WINDOW_FULLSCREEN_DESKTOP);
    end;
    dmSwitchResolution:begin
      restoreWindowed:=wasWindowed;
      SDL_SetWindowFullscreen(wnd,SDL_WINDOW_FULLSCREEN);
    end;
   end;
   {$ENDIF}

   Show(true);

   SDL_GL_GetDrawableSize(wnd,@cw,@ch);
   Log.Msg('Client size: %d %d',[cw,ch]);
   RequestResize(cw,ch);
 end;

procedure TSDLGLWindow.SetCaption(text:string);
 var
  ust:UTF8String;
 begin
  ust:=text;
  SDL_SetWindowTitle(wnd,PAnsiChar(ust));
 end;

procedure TSDLGLWindow.Show(show:boolean);
 begin
  {$IF defined(LINUX) and not defined(ANDROID)}
  // X11 waits for MapNotify/UnmapNotify here. PollEvent in a different
  // window must not consume the notification while SDL is waiting for it.
  sdlEvents.Enter;
  try
  {$ENDIF}
   if show then SDL_ShowWindow(wnd)
    else SDL_HideWindow(wnd);
  {$IF defined(LINUX) and not defined(ANDROID)}
  finally
   sdlEvents.Leave;
  end;
  {$ENDIF}
 end;


initialization
 sdlEvents.Init('SDLEvents',850);
end.
