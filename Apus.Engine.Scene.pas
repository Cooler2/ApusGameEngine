// Base Scene and SceneEffect classes
//
// Copyright (C) 2022 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
unit Apus.Engine.Scene;
interface
uses Apus.Core, Apus.Classes, Apus.Containers, Apus.Engine.Keys, Apus.Engine.Actions;

type
 TGameScene=class;

 // Scene-level hotkey handler (see TGameScene.RegisterHotKey). Parameterless: the binding
 // already encodes the trigger, so it's a pure action. Need the key value? override onKeyDown.
 TKeyHandler=procedure of object;

 // One entry in a scene's declarative hotkey table
 TSceneHotKey=record
  vKey:TKey;
  shiftState:byte;
  handler:TKeyHandler;
 end;

 // Base effect for a background scene
 TSceneEffect=class
  timer:integer; // time (in ms) elapsed since the effect started
  duration:integer;  // time the effect should take
  done:boolean;  // flag signalling that the effect is finished
  target:TGameScene;
  name:String8; // description for debug reasons
  constructor Create(scene:TGameScene;TotalTime:integer); // create an effect for the given time (in ms), replacing the current effect of the scene
  procedure DrawScene; virtual; abstract; // must fully draw the scene with the effect (into the current RT)
  procedure Paint; // the engine draws the scene through this, not DrawScene directly
  // The window is not drawn (minimized): end the effect at once if it has a final state,
  // the engine calls this instead of Paint. The effect may be freed: re-read scene.effect
  procedure Finish;
  destructor Destroy; override; // releases the input locks taken by LockSceneInput
 protected
  replaced:boolean; // replaced by a new effect from inside its own DrawScene: freed when DrawScene returns
  procedure Replace; virtual; // a new effect takes the scene: free now, or after DrawScene if it is running
  // Apply the final state of the effect and set done. Default: nothing, the effect keeps
  // running until the window is drawn again (an overlay like blur has no final state)
  procedure DoFinish; virtual;
  // Block the input of a scene for the lifetime of this effect (the scene stays drawn as is)
  procedure LockSceneInput(scene:TGameScene);
 private
  drawing:boolean; // DrawScene in progress
  lockedScenes:array of TGameScene; // scenes whose input this effect holds locked
 end;

 // Base scene switcher interface
 TSceneSwitcher=class
  class var defaultSwitcher:TSceneSwitcher; // global scene switcher is here
  procedure SwitchToScene(name:string8); virtual; abstract; // switch to a fullscreen scene
  procedure ShowWindowScene(name:string8;modal:boolean=true); virtual; abstract; // show a windowed scene, see TGameBase.ShowWindowScene
  procedure HideWindowScene(name:string8); virtual; abstract; // hide a windowed scene
 end;


  TSceneStatus=(ssFrozen,     // scene is completely frozen (not processed, not rendered)
               ssBackground, // scene is processed but not rendered
               ssActive);    // scene is active: processed and rendered

 // -------------------------------------------------------------------
 // TGameScene — a visual layer bound to a window.
 //
 // Lifecycle:
 //   Create(name, fullscreen, wnd) — any thread. Set up all state not requiring a render context.
 //   Load            — called automatically, not from the render thread.
 //                      Load heavy resources here (textures, data).
 //   InitGfx         — render thread, once, automatic. Allocate render targets, shaders, etc.
 //                      Most scenes leave this empty. Never call manually.
 //   Process         — called at specified frequency while not frozen.
 //   Render          — render thread, each frame while active.
 // -------------------------------------------------------------------
TGameScene=class(TNamedObject)
  ownerWindow:pointer; // window that owns this scene (Apus.Engine.Window.TWindow)
  status:TSceneStatus;
  fullscreen:boolean; // true - opaque scene, no any underlying scenes can be seen, false - scene layer is drawn above underlying image
  frequency:integer; // how many times per second Process is called (0 - once every frame); may change any time
  effect:TSceneEffect; // effect applied when the scene is drawn
  zOrder:integer; // defines the scene drawing order
  activated:boolean; // true if the scene has started showing or is shown, but has no closing effect yet
  shadowColor:cardinal; // if not 0, it is drawn before the scene is drawn
  ignoreKeyboardEvents:boolean; // if true, the scene doesn't receive keyboard input signals even when it is on top
  inputLocks:integer; // >0: the scene gets no input (mouse, keyboard, UI hit-test); drawing is not affected
  gfxInitialized:boolean; // true after InitGfx was called by the render loop
  loaded:boolean; // true after Load has completed
  // A show effect activates the scene and then puts it on the modal stack: SetStatus leaves
  // onShow to the effect, which calls it when the state is complete
  holdOnShow:boolean;

  // Timing of Process when frequency>0 (driven by the window). Process runs exactly frequency
  // times per second of frame time, 0..N calls per frame; the first call comes at once after
  // the scene is added or frequency changes. In Render, clock.Alpha is the share of the next
  // Process already elapsed (to interpolate between the last two states)
  clock:TStepClock;

  constructor Create(fullscreen:boolean=true); overload;
  // Unified constructor: optional scene name and optional owner window object.
  // If wnd=nil then scene is attached to global window (when available).
  constructor Create(sceneName:string='';fullscreen:boolean=true;wnd:TObject=nil); overload;
  destructor Destroy; override;

  // Called from the constructor; can be overridden to initialize without touching the constructor
  // !!! Call this manually from constructor!
  procedure onCreate; virtual;

  // Use only this to change the status! On a change: onBeforeShow, ApplyStatus, then onShow
  // or onHide
  procedure SetStatus(st:TSceneStatus);
  // What the scene class does on SetStatus, also without a change: override it (call inherited)
  // instead of SetStatus, never call it directly
  procedure ApplyStatus(st:TSceneStatus); virtual;

  // status=ssActive
  function IsActive:boolean;

  // Input lock: calls must be paired. Scene effects lock the scenes they animate,
  // game code may use it too (cutscenes, scripted sequences)
  procedure LockInput;
  procedure UnlockInput;
  // Active and not locked: the scene may get mouse and keyboard input
  function AcceptsInput:boolean;
  function AcceptsKeyboardInput:boolean; virtual; // checked when routing each key and text event

  // Called automatically outside the render thread to load heavy resources
  procedure Load; virtual;

  // Called once by the render loop before the first Render(). Never call manually.
  // Override only to allocate GPU resources (render targets, shaders, etc.)
  procedure InitGfx; virtual;

  // Called with the specified frequency (regardless of the FPS, see clock) unless scene is Frozen
  // Can return false if scene doesn't change and doesn't need to be rendered
  function Process:boolean; virtual;

  // Draw the scene. Called every frame, only if the scene is active and has changed
  // When called, the RenderTarget is set and everything is ready for drawing
  // If the scene has its own UI layer, this method must call
  // the UI renderer to display it
  procedure Render; virtual;

  // --- Keyboard callbacks (synchronous; dispatched by the engine once per frame) ---
  // Final receivers: override in scenes to handle keys not consumed by UI focus or
  // hotkeys. Return true if the key was consumed. Symmetric with onMouseDown/onMouseUp.
  function onKeyDown(key:TKey;scancode:integer;shift:byte):boolean; virtual;
  function onKeyUp(key:TKey;scancode:integer;shift:byte):boolean; virtual;
  // Dispatcher seam, invoked per buffered key by PumpInput. Default runs the RegisterHotKey
  // table (on press) then the onKeyDown/onKeyUp receivers. UI scenes override it to run
  // focus/hotkey logic first and fall through to inherited for gameplay.
  function DispatchKey(key:TKey;scancode:integer;shift:byte;pressed:boolean):boolean; virtual;
  // Declarative scene-level hotkeys, matched by the default DispatchKey before onKeyDown
  // (after the actions), the modifiers exactly
  procedure RegisterHotKey(key:TKey;shift:byte;handler:TKeyHandler);
  procedure UnregisterHotKeys;

  // --- Actions (see Apus.Engine.Actions) ---
  // Create an action owned by the scene: its shortcuts work while the scene gets the keys,
  // menu lines and buttons may show and run it. The scene frees its actions after its UI.
  // Add them while the scene is built (Create, onCreate, Load); id is unique in the scene.
  // The window starts calling UpdateActions once loaded is true, and TGameScene.Load sets it
  // at its start: in an overridden Load add the actions before inherited, or let
  // UpdateActions skip the ones not created yet.
  // handler: a procedure, a method or nil
  function AddAction(const id,caption:String8;handler:TProcedure;const shortcuts:String8=''):TUIAction; overload;
  function AddAction(const id,caption:String8;handler:TObjProcedure;const shortcuts:String8=''):TUIAction; overload;
  function AddAction(const id,caption:String8;handler:pointer;const shortcuts:String8=''):TUIAction; overload;
  function FindAction(const id:String8):TUIAction;
  // Refresh the state of the actions: override it as the one place that sets enabled, checked
  // and captions of all the actions. Called by the engine (RefreshActions, TUIAction.Execute),
  // not by the app
  procedure UpdateActions; virtual;
  // Called by the window each frame for an active scene, and by a menu before it shows
  // a panel: UpdateActions, then onUpdate of each action. Nothing if there are no actions
  procedure RefreshActions;
  // Drain the key buffer and dispatch each event with the shift keys of its time.
  // Called by the engine before Process.
  procedure PumpInput;

  // Check if there are any buffered text-input chars (polling channel, see ReadKey)
  function KeyPressed:boolean; virtual;
  // Read buffered text char: 0xAAAABBCC or 0 if none.
  // AAAA - unicode char, BB - scancode, CC - ansi char
  function ReadKey:cardinal; virtual;
  // Put a key (press/release) into the key buffer (packing: keyCode|scancode<<8|pressed<<24),
  // with the current shiftState of the owner window
  procedure WriteKey(key:cardinal); virtual;
  // Put an entered character into the text buffer (for polling via ReadKey)
  procedure WriteChar(ch:cardinal); virtual;
  // Clear the input buffers
  procedure ClearKeyBuf; virtual;

  // Notification that the rendering area (it can be a part of the window) changed its size; the scene can react to it
  procedure onResize; virtual;
  // Mouse events
  procedure onMouseMove(x,y:integer); virtual;
  procedure onMouseBtn(btn:byte;pressed:boolean); virtual;
  procedure onMouseWheel(delta:integer); virtual;
  procedure onBeforeShow; virtual; // the scene is about to become active: it is not active yet, its UI is hidden
  // The scene became active: its UI is shown, a modal one is on the modal stack, the focus can
  // be set. A show effect may still play; a show that waits for the end of a hide comes later
  procedure onShow; virtual;
  procedure onHide; virtual; // called when status changed from Active
  procedure onEvent(eventPart:String8;tag:NativeInt); virtual; // called when 'Scenes\[SceneName]\xxx' event is fired, "xxx" part is passed

  // For non-fullscreen scenes return occupied area
  function GetArea:TRect; virtual; abstract;
  // Return scene UI root object when available (nil for non-UI scenes)
  function GetUIRoot:TObject; virtual;

  // Call "Load" for all scenes (if applicable)
  class procedure LoadAllScenes;

 protected
  class function ClassHash:pointer; override;

 private
   // Keyboard input
   keyBuffer:TQueue;  // key down/up events (dispatched via PumpInput → DispatchKey)
   charBuffer:TQueue; // text chars (polling channel via ReadKey)
   sceneHotKeys:array of TSceneHotKey;
   actions:array of TUIAction;
   function NewAction(const id,caption,shortcuts:String8):TUIAction;
 end;

implementation
uses SysUtils,
  Apus.Strings,
  Apus.EventMan,
  Apus.Conv,
  Apus.Lib,
  Apus.Engine.Window,
  Apus.Engine.API;

 var
  scenesHash:TObjectHash; // used to search scenes by name
  scenesToLoad:TObjectList; // order of scenes to load
  eventSet:boolean=false;

 // SCENES\* handler
 procedure EventHandler(event:TEventStr;tag:TTag);
  var
   scene:TGameScene;
   p:integer;
   name:String8;
  begin
   p:=event.IndexOf('\',8);
   name:=Copy(event,8,p-8);
   scene:=TGameScene.FindByName(name) as TGameScene;
   if scene<>nil then
    scene.onEvent(Copy(event,p+1,1000),tag);
  end;

 { TGameScene }

 class function TGameScene.ClassHash: pointer;
  begin
   result:=@scenesHash;
  end;

 procedure TGameScene.ClearKeyBuf;
  begin
   keyBuffer.Clear;
   charBuffer.Clear;
  end;

constructor TGameScene.Create(fullScreen:boolean=true);
  begin
   ownerWindow:=nil;
   status:=ssFrozen;
   self.fullscreen:=fullscreen;
   frequency:=0;
   keyBuffer.Init(64);
   charBuffer.Init(64);
   zorder:=0;
   activated:=false;
   effect:=nil;
   name:=ClassName;
   ignoreKeyboardEvents:=false;
   if classType=TGameScene then onCreate; // each generic child class must call this in the constructors last string
   scenesToLoad.Add(self);

   if not eventSet then begin
    eventSet:=true;
    SetEventHandler('SCENES\',eventHandler,emInstant);
   end;
  end;

constructor TGameScene.Create(sceneName:string;fullscreen:boolean;wnd:TObject);
 var
  targetWnd:TWindow;
 begin
  Create(fullscreen);
  if sceneName<>'' then
   name:=sceneName;
  if wnd=nil then
   targetWnd:=window
  else
  if wnd is TWindow then
   targetWnd:=TWindow(wnd)
  else
   targetWnd:=nil;
  if (targetWnd<>nil) and (ownerWindow=nil) then
   targetWnd.AddScene(self);
 end;

 destructor TGameScene.Destroy;
  var
   i:integer;
  begin
   if status<>ssFrozen then
     raise EError.Create('Scene must be frozen before deletion: '+name+' ('+ClassName+')');
   ASSERT(inputLocks=0,'Scene is freed with its input locked (by an effect?): '+name);
   scenesToLoad.Remove(self);
   // after the UI (a UI scene removes it before inherited): its elements only borrow them
   for i:=0 to high(actions) do actions[i].Free;
   actions:=nil;
   inherited; // the name leaves the scene name hash
  end;

 procedure TGameScene.InitGfx;
  begin
  end;

 function TGameScene.IsActive: boolean;
  begin
   result:=status=ssActive;
  end;

 procedure TGameScene.LockInput;
  begin
   Atomic.Inc(inputLocks);
  end;

 procedure TGameScene.UnlockInput;
  begin
   ASSERT(inputLocks>0,'Unpaired UnlockInput: '+name);
   Atomic.Dec(inputLocks);
  end;

 function TGameScene.AcceptsInput:boolean;
  begin
   result:=(status=ssActive) and (inputLocks=0);
  end;

 function TGameScene.AcceptsKeyboardInput:boolean;
  begin
   result:=AcceptsInput and not ignoreKeyboardEvents;
  end;

 procedure TGameScene.onMouseBtn(btn: byte; pressed: boolean);
  begin
  end;

 procedure TGameScene.onMouseMove(x, y: integer);
  begin
  end;

 procedure TGameScene.onMouseWheel(delta:integer);
  begin
  end;

 procedure TGameScene.onResize;
  begin
  end;

 procedure TGameScene.onBeforeShow;
  begin
  end;

 procedure TGameScene.onShow;
  begin
  end;

 procedure TGameScene.onHide;
  begin
  end;

function TGameScene.Process:boolean;
  begin
   result:=true;
  end;

function TGameScene.GetUIRoot:TObject;
 begin
  result:=nil;
 end;

 procedure TGameScene.onCreate;
  begin
  end;

 procedure TGameScene.onEvent(eventPart:String8;tag:NativeInt);
  begin
  end;

 procedure TGameScene.Load;
  begin
   loaded:=true;
  end;

class procedure TGameScene.LoadAllScenes;
  var
   scene:TGameScene;
  begin
   Log.Force('Loading all scenes');
   repeat
    scene:=scenesToLoad.RemoveFirst as TGameScene;
    if scene=nil then break;
    if not scene.loaded then begin
     Log.Msg('Loading scene: "%s"',[scene.name]);
     scene.Load;
     Log.Msg('Scene "%s" loaded!',[scene.name]);
     scene.loaded:=true;
    end;
   until false;
  Log.Force('All scenes loaded!');
 end;

 function TGameScene.KeyPressed:boolean;
  begin
   result:=not charBuffer.Empty;
  end;

 function TGameScene.ReadKey:cardinal;
  var
   item:TDataItem;
  begin
   if charBuffer.Get(item) then
    result:=cardinal(item.data)
   else
    result:=0;
  end;

 procedure TGameScene.WriteKey(key:cardinal);
  var
   item:TDataItem;
  begin
   item.data:=integer(key);
   // the shift keys of the event: by the time the buffer is drained they may be released
   if ownerWindow<>nil then item.value:=TWindow(ownerWindow).shiftState
    else item.value:=0;
   keyBuffer.Add(item);
  end;

 procedure TGameScene.WriteChar(ch:cardinal);
  var
   item:TDataItem;
  begin
   item.data:=integer(ch);
   charBuffer.Add(item);
  end;

 function TGameScene.onKeyDown(key:TKey;scancode:integer;shift:byte):boolean;
  begin
   result:=false;
  end;

 function TGameScene.onKeyUp(key:TKey;scancode:integer;shift:byte):boolean;
  begin
   result:=false;
  end;

 function TGameScene.DispatchKey(key:TKey;scancode:integer;shift:byte;pressed:boolean):boolean;
  var
   i:integer;
  begin
   if pressed then begin
    // the actions, then the declarative hotkeys take priority over the onKeyDown receiver;
    // a disabled action takes its key too (Execute does nothing): no other command fires
    for i:=0 to high(actions) do
     if actions[i].Matches(key,shift) then begin
      actions[i].Execute;
      exit(true);
     end;
    for i:=0 to high(sceneHotKeys) do
     if (sceneHotKeys[i].vKey=key) and ShiftMatches(sceneHotKeys[i].shiftState,shift) then begin
      sceneHotKeys[i].handler;
      exit(true);
     end;
    result:=onKeyDown(key,scancode,shift);
   end else
    result:=onKeyUp(key,scancode,shift);
  end;

 procedure TGameScene.RegisterHotKey(key:TKey;shift:byte;handler:TKeyHandler);
  var
   n:integer;
  begin
   n:=length(sceneHotKeys);
   SetLength(sceneHotKeys,n+1);
   sceneHotKeys[n].vKey:=key;
   sceneHotKeys[n].shiftState:=shift;
   sceneHotKeys[n].handler:=handler;
  end;

 procedure TGameScene.UnregisterHotKeys;
  begin
   SetLength(sceneHotKeys,0);
  end;

 function TGameScene.NewAction(const id,caption,shortcuts:String8):TUIAction;
  var
   i,j,k,n:integer;
   wnd:TWindow;
  begin
   ASSERT(FindAction(id)=nil,'Scene '+name+': action '+id+' already exists');
   result:=TUIAction.Create(id,caption,shortcuts);
   result.updater:=UpdateActions;
   // a shortcut taken twice: the first one wins, the second never fires
   for k:=0 to high(result.keys) do begin
    for i:=0 to high(actions) do
     if actions[i].Matches(result.keys[k].key,result.keys[k].shift) then
      Log.Warn('Scene %s: action %s has the shortcut of %s',[name,id,actions[i].id]);
    for j:=0 to high(sceneHotKeys) do
     if (sceneHotKeys[j].vKey=result.keys[k].key) and (sceneHotKeys[j].shiftState=result.keys[k].shift) then
      Log.Warn('Scene %s: action %s has the shortcut of a hotkey',[name,id]);
   end;
   // the window thread reads the list (keys, frames): add under its lock
   wnd:=TWindow(ownerWindow);
   if wnd<>nil then wnd.LockState;
   try
    n:=length(actions);
    SetLength(actions,n+1);
    actions[n]:=result;
   finally
    if wnd<>nil then wnd.UnlockState;
   end;
  end;

 function TGameScene.AddAction(const id,caption:String8;handler:TProcedure;const shortcuts:String8):TUIAction;
  begin
   result:=NewAction(id,caption,shortcuts);
   result.SetHandler(handler);
  end;

 function TGameScene.AddAction(const id,caption:String8;handler:TObjProcedure;const shortcuts:String8):TUIAction;
  begin
   result:=NewAction(id,caption,shortcuts);
   result.SetHandler(handler);
  end;

 function TGameScene.AddAction(const id,caption:String8;handler:pointer;const shortcuts:String8):TUIAction;
  begin
   result:=NewAction(id,caption,shortcuts);
   result.SetHandler(handler);
  end;

 function TGameScene.FindAction(const id:String8):TUIAction;
  var
   i:integer;
  begin
   for i:=0 to high(actions) do
    if actions[i].id=id then exit(actions[i]);
   result:=nil;
  end;

 procedure TGameScene.UpdateActions;
  begin
  end;

 procedure TGameScene.RefreshActions;
  var
   i:integer;
  begin
   if actions=nil then exit;
   UpdateActions;
   for i:=0 to high(actions) do
    if Assigned(actions[i].onUpdate) then actions[i].onUpdate;
  end;

 procedure TGameScene.PumpInput;
  var
   item:TDataItem;
   k:cardinal;
  begin
   while keyBuffer.Get(item) do begin
    k:=cardinal(item.data);
    // keys buffered before an input lock: drop the presses, keep the releases
    if ((k shr 24) and 1<>0) and not AcceptsInput then continue;
    DispatchKey(TKey(k and $FF),(k shr 8) and $FFFF,round(item.value),(k shr 24) and 1<>0);
   end;
  end;

 procedure TGameScene.Render;
  begin
  end;

 procedure TGameScene.SetStatus(st:TSceneStatus);
  var
   changed,wasActive:boolean;
  begin
   changed:=status<>st;
   wasActive:=status=ssActive;
   if changed and (st=ssActive) then begin
    if not loaded then
     Log.Warn('WARN! Activating scene "%s" which was not loaded',[name]);
    onBeforeShow;
   end;
   ApplyStatus(st);
   if not changed then exit;
   if wasActive and (status<>ssActive) then begin
    ClearKeyBuf; // drop any buffered input so it isn't dispatched on reactivation
    onHide;
   end;
   if (status=ssActive) and not holdOnShow then onShow;
  end;

 procedure TGameScene.ApplyStatus(st:TSceneStatus);
  begin
   if status=st then exit; // no change
   status:=st;
   activated:=st=ssActive;
  end;

 { TSceneEffect }

 constructor TSceneEffect.Create(scene:TGameScene;TotalTime:integer);
  begin
   done:=false;
   duration:=TotalTime;
   if duration=0 then duration:=10;
   timer:=0;
   if scene.effect<>nil then begin
    Log.Force('New scene effect replaces old one! '+scene.name+' previous='+scene.effect.name);
    scene.effect.Replace;
   end;
   scene.effect:=self;
   target:=scene;
   name:=self.ClassName+' for '+scene.name+' created '+FormatDateTime('nn:ss.zzz',Now);
   Log.Msg('Effect %s: %s',[Conv.ToStr(self),name]);
  end;

 procedure TSceneEffect.Paint;
  begin
   drawing:=true;
   try
    DrawScene;
   finally
    drawing:=false;
    if replaced then Free;
   end;
  end;

 // Like Paint: DoFinish may start a new effect for the same scene, this one survives until
 // DoFinish returns
 procedure TSceneEffect.Finish;
  begin
   drawing:=true;
   try
    DoFinish;
   finally
    drawing:=false;
    if replaced then Free;
   end;
  end;

 procedure TSceneEffect.DoFinish;
  begin
  end;

 // The scene's Process/Render (called from DrawScene) may create a new effect for the
 // same scene: the running effect must survive until its DrawScene returns
 procedure TSceneEffect.Replace;
  begin
   if drawing then replaced:=true
    else Free;
  end;

 procedure TSceneEffect.LockSceneInput(scene:TGameScene);
  begin
   if scene=nil then exit;
   scene.LockInput;
   lockedScenes:=lockedScenes+[scene];
  end;

 destructor TSceneEffect.Destroy;
  var
   scene:TGameScene;
  begin
    Log.Msg('Scene effect %s deleted: %s',[Conv.ToStr(self),name]);
    for scene in lockedScenes do scene.UnlockInput;
    lockedScenes:=nil;
    inherited;
  end;

initialization
 scenesHash.Init(40);
end.
