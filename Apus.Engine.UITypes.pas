// -----------------------------------------------------
// User Interface classes
// This is independent brick.
//
// Author: Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
// ------------------------------------------------------
unit Apus.Engine.UITypes;
interface
uses Apus.Core, Apus.Lib, Apus.Engine.Types, Apus.Engine.Keys, Apus.Engine.UIShapes,
  Apus.Engine.Scene, Apus.Engine.Window, Apus.Engine.Style;
{$WRITEABLECONST ON}
{$IFDEF CPUARM} {$R-} {$ENDIF}

const
 uiInherit = -999999; // in Resize: take parent's client size
 uiKeep    = -1;      // in Resize: keep this dimension unchanged (implicit: >-1 check)
 FILL_PARENT   = -1;      // in Create: fill parent's client size
 USE_PARENT    = -1;      // alias: use when intent is "match parent size" rather than "fill"

 // Predefined pivot point configuration
 pivotTopLeft:TVec2=(x:0; y:0);
 pivotTopRight:TVec2=(x:1; y:0);
 pivotBottomLeft:TVec2=(x:0; y:1);
 pivotBottomRight:TVec2=(x:1; y:1);
 pivotCenter:TVec2=(x:0.5; y:0.5);

type
 TUIRect=TRect2;
 TAnchorMode=TUIRect;

 // UI snapping modes
 TSnapMode=(smNone,
            smTop,     // width=parents clientwidth, top=0
            smRight,   // height=parents clientheight, left=0
            smBottom,
            smLeft,
            smParent); // area = parents client area

 // UI Verbosity modes
 TSendSignals=(ssNone, // No signals at all
      ssMajor,         // Normal mode: major signals only
      ssAll);          // Verbose mode: all signals

 // How mouse movement is limited between mouseDown and mouseUp
 TClipMouse=(cmNo,        // not limited
             cmVirtual,   // control see mouse as limited, while it is really not
             cmReal,      // mouse pointer is really limited inside the element
             cmLimited);  // mouse pointer is limited, but element may see its "out" to track real relative mouse movement


 TUIScrollDirection=(sdVertical,    // Vertical only
                     sdHorizontal,  // Horizontal only
                     sdBoth,        // Either vertical or horizontal
                     sdFree);       // Free directional

 // Behaviour: how element reacts on parent resize
 TUIPlacementMode=(pmAnchored,      // Anchors are used
                   pmProportional,  // Elements area (position/size) is changed proportionally
                   pmMoveProportional);  // Elements is moved proportionally, but size remains

 TGameScene=Apus.Engine.Scene.TGameScene;
 TWindow=Apus.Engine.Window.TWindow;
 TUIElement=class;
 TUIElements=array of TUIElement;

 // Element drawer procedure type
 TUIDrawer=procedure(element:TUIElement);


 // Base class for Layouters: objects that layout child elements or adjust elements considering its children
 TLayouter=class
  procedure Layout(item:TUIElement); virtual; abstract;
 protected
  function GetItems(parent:TUIElement):TUIElements; // get aaray of objects to layout
 end;

 // External scrollbar interface
 IScroller=interface
  function GetElement:TUIElement; // scrollbar element
  procedure SetRange(min,max:single);
  procedure SetValue(v:single);
  procedure SetStep(step:single);
  procedure SetPageSize(pageSize:single);
  procedure MoveRel(delta:single;smooth:boolean);
  function GetValue:single;
  function GetStep:single;
  function GetPageSize:single;
 end;

 TUIElementFlags = record
   enabled:boolean;          // can react on input (inheritable)
   visible:boolean;
   canHaveFocus:boolean;
   blurOnOutsidePress:boolean; // drop keyboard focus on a press outside this element
   autoScroll:boolean;       // scroll automatically with mouse wheel
   manualDraw:boolean;       // ignored by regular DrawUI call, should be drawn manually
   noParentClip:boolean;     // do NOT clip this element by parent's client rect
   dontClipChildren:boolean; // do NOT clip children by self client rect
 end;

 {$SCOPEDENUMS ON}
 // Built-in visual states in priority order: a later state overrides an earlier one
 // where both declare a key (':focused' < ':hover' < ... < ':disabled')
 TElementState=(Focused,Hover,Checked,Selected,Pressed,Disabled);
 {$SCOPEDENUMS OFF}
 TElementStates=set of TElementState;
 TElementStateWeights=array[TElementState] of single; // 0..1, transition progress

 // A state to blend a style value toward, and its weight (TUIElement.BlendStates)
 TStateWeight=record
  name:String8;
  weight:single;
 end;
 TStateWeights=array of TStateWeight;

 TStateTransition=record
  from,target:single;
  start:int64;
  duration:integer; // ms
 end;

 // Transition progress of the built-in states of an element. Created on the first draw
 // (TUIElement.UpdateVisualState); all weights of a frame are taken at one time.
 // Durations: style keys '<state>-time', '<state>-time-in', '<state>-time-out' (ms)
 TUIVisualState=class
  states:TElementStates; // the target set of the last update
  function Weight(s:TElementState):single;     // progress at the time of the last update
  function Weights:TElementStateWeights;
  function Animating:boolean; overload;        // some transition is running
  function Animating(s:TElementState):boolean; overload;
  // Move toward newStates; time - frame time (ms)
  procedure Update(element:TUIElement;newStates:TElementStates;time:int64);
 private
  trans:array[TElementState] of TStateTransition;
  time:int64; // frame time of the last update
  initialized:boolean;
 end;

 // Base class of the UI element
 TUIElement=class(TNamedObject)
  // Outer geometry: position and size in PARENT space (unaffected by self scale)
  position:TVec2;  // root point position in parent's client rect
  size:TVec2;      // element dimensions
  pivot:TVec2;     // relative root point: (0,0)=top-left, (1,1)=bottom-right, (0.5,0.5)=center
  // Anchoring: how element reacts to parent resize
  anchors:TUIRect;                // how much each border absorbs from parent's resize delta
  placementMode:TUIPlacementMode; // algorithm used when parent resizes

  // Inner space: scaled by self.scale, affects children
  scale:single;    // scale factor for inner parts and all children
  padding:TUIRect; // client area definition (deducted from element area, in own scale)
  scroll:TVec2;    // offset applied when drawing children (subtract from child positions)
  shape:TUIShape;  // which part of the element reacts to mouse input (in own scaled CS)

  // Interaction & display
  flags:TUIElementFlags;    // important behavioral options
  // Clipping: clipped when BOTH: not parent.flags.dontClipChildren AND not self.flags.noParentClip
  cursor:NativeInt;         // cursor identifier (0 = default)
  order:integer;            // Z-order ($10000 = StayOnTop, <0 = out-of-order/special)
  hint:String8;             // tooltip text
  sendSignals:TSendSignals; // which signals are sent on interaction
  caption:String8;          // primary text associated with element
  timer:integer;            // ms until onTimer fires (0 = disabled); fires once, not earlier than next frame

  // Style (R-05 pipeline)
  style:TStyleBlock;        // parsed style data (created in constructor)
  drawer:TUIDrawer;         // direct drawer reference (nil = use default style drawer)
  styleInfoChanged:boolean; // set true whenever styleInfo changes
  styleContext:TObject;     // custom context object used by drawer
  visualState:TUIVisualState; // state transitions; nil until the element is drawn

  // Custom data
  attributes:TNameValueList; // miscellaneous named attributes

  // Hierarchy
  ownerScene:TGameScene; // used for root element only
  parent:TUIElement;
  children:TUIElements;

  // Layout
  layout:TLayouter; // child layout manager
  layoutData:single; // custom data for layouter (e.g. weight in flow layout)
  minSize,maxSize:TVec2; // limits of a mouse resize (SetResizable, TUISplitter), parent space; 0 - no limit

  // Cached state (may be outdated; use GetPosOnScreen for accurate position)
  globalRect:TRect;

  class threadvar sender:TUIElement; // sender element in callback handlers

  // --- Lifecycle ---
  // The element enters its parent's children in AfterConstruction - only when the whole
  // constructor chain has finished, so no thread sees it half-built
  constructor Create(width,height:single;parent_:TUIElement;name_:String8='');
  procedure AfterConstruction; override;
  destructor Destroy; override;
  // Delete the element: take it out of the tree now, free it later - on its window's
  // thread at the start of the next frame (right away if it is not in a window). Any
  // thread. The memory stays valid until then, so an element may remove itself in its own
  // handler. Removing again does nothing; a removed element (or its child) must not be
  // attached again (see `deleted`). Direct Free is for the window's own thread outside
  // handlers.
  procedure Remove;
  // Called once when marked deleted, possibly from another thread under the window lock.
  // Release held references only: do not modify the tree or invoke application callbacks.
  procedure onRemoved; virtual;
  // Remove the root UI element of a scene that is being destroyed (TUIScene.Destroy)
  procedure RemoveSceneRoot;
  // Keep the element alive across threads: a held element may be removed, but it is not
  // freed until released. False if it is already removed.
  function Acquire:boolean;
  procedure Release;

  // --- Tree: navigation ---
  function GetNext:TUIElement; virtual;     // next sibling by order
  function GetPrev:TUIElement; virtual;     // previous sibling by order
  function GetRoot:TUIElement;              // topmost ancestor
  function GetScene:TGameScene;             // owning scene
  function GetWindow:TWindow;              // owning window, nil outside a scene tree
  function ChildIndex:integer;              // index in parent.children (-1 if no parent)
  function IsVisible:boolean;              // visible including all ancestors
  function IsEnabled:boolean;              // enabled including all ancestors
  function HasParent(c:TUIElement):boolean; // is self a strict descendant of c?
  function HasChild(c:TUIElement):boolean;  // is c a strict descendant of self?

  // --- Tree: modification ---
  procedure AttachTo(newParent:TUIElement;pos:integer=-1); // attach at position (or end if pos<0)
  // Take the element out of its parent. The default (shouldAddToRootControls=true) raises
  // EWarning: detached roots are not supported; pass false, then AttachTo another element.
  procedure Detach(shouldAddToRootControls:boolean=true);
  procedure InsertAfter(element:TUIElement);
  procedure InsertBefore(element:TUIElement);
  procedure DeleteChildren(filter:String8=''); // Delete children; filter: 'start:prefix', '!start:prefix', 'substr'

  // --- Geometry ---
  // Element's CS: (0,0)..(clientWidth,clientHeight), origin at top-left of client area
  function TransformTo(const p:TVec2;target:TUIElement):TVec2; overload; // to target CS (nil = screen)
  function TransformTo(const r:TRect2;target:TUIElement):TRect2; overload;
  function TransformToScreen(const p:TVec2):TVec2; overload;
  function TransformToScreen(const r:TRect2):TRect2; overload;
  function TransformFromScreen(const p:TVec2):TVec2; overload;
  function TransformFromScreen(const r:TRect2):TRect2; overload;
  function GetRect:TRect2;              // element area in own CS (relative to pivot)
  function GetRectInParentSpace:TRect2; // element area in parent's client CS
  function GetClientRect:TRect2;        // client area in own CS (0,0,clientWidth,clientHeight)
  function GetPosOnScreen:TRect;        // element area in screen pixels
  function GetClientPosOnScreen:TRect;  // client area in screen pixels

  // --- Layout & sizing ---
  function SetPos(x,y:single;pivotPoint:TVec2;autoSnap:boolean=false):TUIElement; overload;
  function SetPos(x,y:single;autoSnap:boolean=false):TUIElement; overload;
  procedure MoveBy(dx,dy:single);                            // move by screen pixels
  procedure Center(setAnchors:boolean=true);                 // center in parent
  procedure Snap(snapTo:TSnapMode;shrinkParent:boolean=true); // snap to parent edge
  function SetAnchors(left,top,right,bottom:single):TUIElement; overload;
  function SetAnchors(anchorMode:TAnchorMode):TUIElement; overload;
  function SetPadding(padding:single):TUIElement; overload;
  function SetPaddings(left,top,right,bottom:single):TUIElement; overload;
  function SetScale(newScale:single):TUIElement;
  procedure Resize(newWidth,newHeight:single); virtual;      // new size in parent space; -1 = keep
  procedure ResizeClient(newClientWidth,newClientHeight:single); virtual;
  procedure ScrollTo(newX,newY:integer); virtual;
  procedure SetupScrollers; virtual;
  // Let the user resize the element by dragging its edge with the mouse. zone - the grab width
  // inside the element at the edge, in parent space units; 0 - off. The edge is a side that
  // doesn't touch the parent: on each axis the one facing more room (under TRowLayout and
  // TGridLayout - only the right/bottom one). A child covering the edge keeps the mouse. The size
  // stays within minSize/maxSize, the parent's layouter places the element.
  // Signal 'UI\<name>\Resize': tag 0 - the size changed, 1 - the button is released
  function SetResizable(zone:single=6):TUIElement;

  // --- Focus ---
  procedure SetFocus; virtual;
  function HasFocus:boolean; virtual;
  procedure SetFocusToNext;
  procedure SetFocusToPrev;
  procedure CheckAndSetFocus; // take focus if focusable and no other element has it

  // --- Event handlers ---
  procedure onMouseMove; virtual;
  procedure onMouseScroll(value:integer); virtual;
  procedure onMouseButtons(button:byte;state:boolean); virtual;
  // Key press/release for the focused element. Return false for the keys the element handled
  // (consumed: UI hotkeys and the scene don't get them), true to pass the key on.
  function onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean; virtual;
  procedure onChar(ch:char;scancode:byte); virtual; // legacy, never called (use onUniChar); remove
  procedure onUniChar(ch:Char32;scancode:byte); virtual;
  function onHotKey(keycode:byte;shiftstate:byte):boolean; virtual;
  procedure onTimer; virtual;
  procedure onLostFocus; virtual;

  // --- Search ---
  function FindElementAt(x,y:integer;out c:TUIElement):boolean;    // true if found element is enabled
  function FindAnyElementAt(x,y:integer;out c:TUIElement):boolean; // ignores transparency (any visible element)
  function FindChildByName(const name:string8):TUIElement;

  // --- Queries ---
  function IsOpaque(x,y:single):boolean; virtual; // hit test in tmCustom mode (coords in 0..1 range)
  function IsOutOfOrder:boolean; virtual;          // out-of-order elements skip layouter and group ops
  // Drawn as hovered: the mouse is over the element or its descendant ('hover-target:parent' -
  // over the parent). Physical hover (cursor, hints, button press cancel) is underMouse
  function IsHovered:boolean; virtual;
  class function IsWindow:boolean; virtual;        // windows track focused child
  function IsActiveWindow:boolean; virtual;

  // --- Helpers ---
  procedure Show;
  procedure Hide;
  procedure Toggle;        // toggle visibility
  procedure Enable;
  procedure Disable;
  procedure ToggleEnabled;
  procedure SetHotKey(vKeyCode:integer;shiftstate:byte=0);
  procedure RemoveHotKey(vKeyCode:integer;shiftstate:byte=0);
  class procedure SetDefault(name:String8;value:variant); // set class-level default attribute

  // R-05: style system — use element.style.Assign/Add/SetState/GetColor etc. directly
  function HasState(const name:String8):boolean;  // shortcut for style.HasState
  procedure SetState(const name:String8; active:boolean);  // shortcut for style.SetState
  // Built-in states of the element now (focus, hover, enabled; widgets add theirs)
  function GetStates:TElementStates; virtual;
  // Transition progress of a state: by visualState, 0/1 by GetStates before the first draw
  function StateWeight(s:TElementState):single;
  // Called before the drawer each frame: GetStates -> style states (':hover {}'...) -> transitions
  procedure UpdateVisualState(time:int64);
  // States to blend the base values toward, in priority order: the built-in ones with a weight
  // above 0 (fading out included), then the active custom ones (SetState) with weight 1
  function BlendStates:TStateWeights;
  // The value as it is drawn now: the base value blended toward each state of BlendStates.
  // Equals GetStyleColor/Number/Fill when no transition runs
  function GetBlendedStyleColor(const key:String8; defVal:cardinal=0):cardinal;
  function GetBlendedStyleNumber(const key:String8; defVal:single=0):single;
  function GetBlendedStyleFill(const key:String8; const defVal:TFill):TBlendedFill;
  // Parts: 'header { ... }' blocks of the style (and of its @refs), see ResolvePartAttr. The
  // drawer gives a part its own states by weights (a hovered row). Box keys come from the part
  // only; typography falls back to the element (its value as drawn now)
  function GetPartStyleValue(const part,key:String8; const defVal:String8=''):String8;
  function GetBlendedPartColor(const part,key:String8; const weights:TElementStateWeights;
    defVal:cardinal=0):cardinal;
  function GetBlendedPartNumber(const part,key:String8; const weights:TElementStateWeights;
    defVal:single=0):single;
  function GetBlendedPartFill(const part,key:String8; const weights:TElementStateWeights;
    const defVal:TFill):TBlendedFill;
  // A line width in logical units -> canvas pixels: whole physical pixels
  // (gfx.target.pixelRatio), at least one for w>0
  function PixelWidth(w:single):single;
  // Resolve style attribute value considering cascade (own block → parent chain)
  function GetStyleValue(const key:String8; const defVal:String8=''):String8;
  function GetStyleColor(const key:String8; defVal:cardinal=0):cardinal;
  function GetStyleNumber(const key:String8; defVal:single=0):single;
  function GetStyleInt(const key:String8; defVal:integer=0):integer;
  // Font of the style cascade ('font', 'font-size') at the element's global scale: the UI scale
  // (DPI included) reaches the text through globalScale only, the thread's text scale is ignored
  function StyleFont:TFontHandle;
  // Base value without state overrides — for transition blending
  function GetBaseStyleColor(const key:String8; defVal:cardinal=0):cardinal;
  function GetBaseStyleNumber(const key:String8; defVal:single=0):single;
  // Value declared for one specific state (own ':state' blocks + those of its @refs),
  // whether or not that state is active — the other half of transition blending
  function GetStateStyleValue(const state,key:String8; const defVal:String8=''):String8;
  function GetStateStyleColor(const state,key:String8; defVal:cardinal=0):cardinal;
  function GetStateStyleNumber(const state,key:String8; defVal:single=0):single;
  // <fill> values (R-39): 'fill', 'border-color', 'fill-shade'... - a color or a gradient;
  // defVal for a missing or invalid value. edge() width is in logical units
  function GetStyleFill(const key:String8; const defVal:TFill):TFill;
  function GetBaseStyleFill(const key:String8; const defVal:TFill):TFill;
  function GetStateStyleFill(const state,key:String8; const defVal:TFill):TFill;

 protected
  focusedChild:TUIElement; // child element which should get focus instead of self

  procedure DeleteHotkeys(vKeyCode:integer;shiftstate:byte=0);

 private
  fStyleInfo:String8; // additional style info string (see styleInfo property)
  fDeleted:boolean;   // Remove was called for this element or an ancestor
  holdCount:integer;  // references taken by Acquire
  fInitialSize:TVec2; // element's initial size (used for proportional resize)
  procedure MarkDeleted;
  function InSubtree(e:TUIElement):boolean; // e is self or a descendant
  function SubtreeHeld:boolean;
  procedure ForgetSubtree(wnd:TWindow); // drop references to the subtree from window/thread state
  procedure RemoveIn(wnd:TWindow); // Remove for an element of this window (nil - of none)
  procedure FreeChildren;
  function GetClientWidth:single;
  function GetClientHeight:single;
  function GetGlobalScale:single;
  procedure SetName(n:String8); override;
  procedure SetStyleInfo(sInfo:String8);
  procedure ClientSizeChanged(dX,dY:single); // client area was resized because of size or scale change
  procedure ParentSizeChanged(dX,dY:single); // parent's client area was resized - adopt element position/size
  procedure InsertRel(element:TUIElement;rel:integer);

  class function ClassHash:pointer; override;
 public
  property width:single read size.x write size.x;
  property height:single read size.y write size.y;
  property clientWidth:single read GetClientWidth;
  property clientHeight:single read GetClientHeight;
  property globalScale:single read GetGlobalScale; // how many screen pixels are in an element with size=1.0
  property initialSize:TVec2 read fInitialSize; // size when created
  property styleInfo:String8 read fStyleInfo write SetStyleInfo;
  property deleted:boolean read fDeleted;
 end;

 // General-purpose container that tracks one "active" child at a time.
 // Useful for tab panels, wizard steps, or any exclusive-visibility group.
 // selectedChild holds the index into children[] of the active child (-1 = none).
 TUIGroupBox=class(TUIElement)
  selectedChild:integer; // index of active child element (-1 if none)
  constructor Create(width,height:single;parent_:TUIElement;name_:String8='');
 end;

 // Element that can have linked visual scrollbars controlling its scroll position
 TUIScrollable=class(TUIElement)
  scrollerH,scrollerV:IScroller; // visual scrollbars linked to this element
  procedure SetupScrollers; override;
  procedure ScrollTo(newX,newY:integer); override;
  procedure onMouseScroll(value:integer); override;
 protected
  childrenBound:TRect2; // bounding rect of scrollable children
 end;

 // Typed, behavior-rich access to TWindow.modal (declared as raw TObject fields
 // in Apus.Engine.Window). Confines all TObject<->TUIElement casts to one place.
 // Push/Pop manage the modal stack; Allows() is the mouse hit-test gate.
 TModalStateHelper=record helper for TModalState
  function Root:TUIElement;                  // active modal UI root (nil if none)
  function Allows(uiRoot:TUIElement):boolean; // true if no modal, or uiRoot is the active modal root
  function Push(uiRoot:TUIElement):boolean;  // activate uiRoot as modal; false on stack overflow
  procedure Pop(uiRoot:TUIElement);          // remove uiRoot from the stack, reactivate previous
  function Info:String8;                      // human-readable stack dump for logging
 end;

const
 // Names of the built-in states in style text (':hover { ... }')
 ElementStateNames:array[TElementState] of String8=
   ('focused','hover','checked','selected','pressed','disabled');


threadvar
  // Mouse dispatch state of the thread's window. Only the window's thread writes it (mouse
  // dispatch and the handlers it calls) and reads it (handlers, rendering), so a threadvar
  // is the window's state here; other threads see their own empty copies.
  // State that code sets from any thread lives in TWindow: modal dialogs (TWindow.modal),
  // keyboard focus (TWindow.focus, see FocusedElement), hint (TWindow.hint).
  underMouse:TUIElement;     // element currently under mouse cursor
  hooked:TUIElement;         // if set, receives mouse events even without focus

  clipMouse:TClipMouse;   // mouse movement clipping mode
  clipMouseRect:TRect;    // allowed mouse movement area

  curMouseX,curMouseY,oldMouseX,oldMouseY:integer; // mouse cursor coordinates (valid during onMouseMove)

  lastGroupBox:TUIGroupBox; // last created TUIGroupBox (convenience reference for UI building)

function DescribeElement(c:TUIElement):String8;
// Element with keyboard focus in the thread's window (nil if none or no window context)
function FocusedElement:TUIElement;
// Focus the element in its window; nil - drop the focus of the thread's window
procedure SetFocusTo(control:TUIElement);
// Drop the keyboard focus of wnd (any thread)
procedure ClearFocus(wnd:TWindow);
// Drop the mouse capture of an element removed from another thread (TUIElement.Remove
// can't reach the window thread's mouse state). Called by the window's mouse dispatch.
procedure DropRemovedMouseState;

 // Keycode - virtual key. Tries the hotkeys of the elements in wnd (the caller's window)
 // Returns true if a hotkey matched and consumed the key
 function ProcessHotKey(wnd:TWindow;keycode:integer;shiftstate:byte):boolean;
 // Free the elements deleted in this window (see TUIElement.Remove) that nobody holds.
 // Called by the window's thread at frame start and when the window is destroyed.
 procedure DestroyQueuedElements(wnd:TWindow);

 var
  // Keyboard preview of a UI scene: each key event (press and release) of the scene with its
  // root element, before the focused element; true - the key is taken. Set once by a unit that
  // needs keys regardless of the focus (the menu bar: F10, Alt, Alt+letter)
  UIKeyPreview:function(wnd:TWindow;root:TUIElement;keycode:integer;shift:byte;pressed:boolean):boolean;

implementation
 uses Classes, SysUtils, Apus.EventMan, Apus.Engine.API,
  Apus.Geom2D,
  Apus.Conv,
  Apus.Strings;

 type
  // Hotkey handler
  THotKey=record
   vKey:integer;
   shiftstate:byte;
   element:TUIElement;
  end;
  THotKeys=array of THotKey;

 var
  // TUIElement class hash
  UIHash:TObjectHash;
  uiElementCounter:integer=0; // global counter for auto-generated element names
 var
  // Hotkeys of the elements of all windows: SetHotKey may run in any thread (scenes are
  // built by the control thread), ProcessHotKey takes the ones of its own window
  hotKeys:THotKeys;
  hotKeyLock:TLock; // a leaf lock
  // deleted elements outside any window that were held at the time: freed by the next
  // DestroyQueuedElements of any window once released
  orphans:array of TUIElement;
  orphanLock:TLock; // a leaf lock

 function ProcessHotKey(wnd:TWindow;keycode:integer;shiftstate:byte):boolean;
  var
   i,n:integer;
   c,modal:TUIElement;
   keys:TUIElements;
  begin
   result:=false;
   if wnd=nil then exit;
   // Collect the matching elements of wnd, then run the handlers outside the lock: they
   // may add or remove hotkeys. The collected elements stay alive: only the thread of wnd
   // frees them, and that is the caller (see TUIElement.Destroy)
   hotKeyLock.Enter;
   try
    SetLength(keys,length(hotKeys));
    n:=0;
    for i:=0 to high(hotKeys) do
     if (hotKeys[i].vKey=keycode) and ShiftMatches(hotKeys[i].shiftstate,shiftstate) and // the modifiers exactly
        (hotKeys[i].element.GetWindow=wnd) then begin
      keys[n]:=hotKeys[i].element;
      inc(n);
     end;
   finally
    hotKeyLock.Leave;
   end;
   modal:=wnd.modal.Root;
   for i:=0 to n-1 do begin
    c:=keys[i];
    // the element should be alive, visible and enabled; under a modal element - inside it
    if c.deleted or not c.IsVisible or not c.IsEnabled then continue;
    if (modal=nil) or (c=modal) or c.HasParent(modal) then
     if c.onHotKey(keycode,shiftstate) then exit(true);
   end;
  end;

{ TModalStateHelper }

function TModalStateHelper.Root:TUIElement;
 begin
  result:=TUIElement(element);
 end;

function TModalStateHelper.Allows(uiRoot:TUIElement):boolean;
 begin
  result:=(element=nil) or (uiRoot=TUIElement(element)); // no modal, or this is the modal root
 end;

// Activate uiRoot as the modal element. The previously active modal (if any) is
// pushed onto the stack at a position determined by its order, so closing dialogs
// reactivates them in the right sequence.
// Returns false if the modal stack overflowed (caller may skip the effect).
function TModalStateHelper.Push(uiRoot:TUIElement):boolean;
 var
  cur:TUIElement;
  i:integer;
 begin
  result:=true;
  cur:=Root; // currently active modal (may be nil)
  if cur<>nil then begin
   cur:=cur.GetRoot;
   // keep the new modal above the current one within the same order layer
   if (cur.order and $FF0000=uiRoot.order and $FF0000) and
      (cur.order>uiRoot.order) then uiRoot.order:=cur.order+1;
  end;
  inc(stackSize);
  if stackSize>High(stack) then begin
   stackSize:=High(stack);
   result:=false; // overflow: clamp and still place at top
  end;
  i:=stackSize;
  while (i>1) and (cur<>nil) and (stack[i-1]<>nil) and
        (TUIElement(stack[i-1]).order>cur.order) do begin
   stack[i]:=stack[i-1];
   dec(i);
  end;
  stack[i]:=element;  // suspend the previously active modal
  if i=stackSize then begin
   element:=uiRoot;   // uiRoot becomes the active modal
   uiRoot.SetFocus;
  end;
 end;

// Remove uiRoot from the modal stack. If it was the active modal, the topmost
// suspended modal is reactivated.
procedure TModalStateHelper.Pop(uiRoot:TUIElement);
 var
  i:integer;
 begin
  if stackSize<=0 then exit;
  i:=1;
  while (i<=stackSize) and (stack[i]<>uiRoot) do inc(i);
  if (i>stackSize) and (element=uiRoot) then begin // uiRoot is the active (top) modal
   element:=stack[stackSize];
   if element<>nil then TUIElement(element).SetFocus;
   dec(stackSize);
  end;
  if (i>1) and (i<=stackSize) then begin // uiRoot found somewhere inside the stack
   while i<stackSize do begin
    stack[i]:=stack[i+1];
    inc(i);
   end;
   dec(stackSize);
  end;
 end;

function TModalStateHelper.Info:String8;
 var
  i:integer;
 begin
  result:='';
  for i:=1 to stackSize do
   if stack[i]<>nil then result:=result+TUIElement(stack[i]).name+' > '
    else result:=result+'empty > ';
  if element<>nil then result:=result+'('+TUIElement(element).name+')'
   else result:=result+'(nil)';
  result:=result+' #'+Conv.ToStr(stackSize);
 end;

function DescribeElement(c:TUIElement):String8;
 begin
  if c=nil then begin
   result:='nil'; exit;
  end;
  result:=c.ClassName+'('+Conv.ToStr(c)+')='+c.name;
 end;

 function FocusedElement;
  begin
   if window<>nil then result:=TUIElement(window.focus.element)
    else result:=nil;
  end;

 procedure SetFocusTo(control:TUIElement);
  var
   wnd:TWindow;
  begin
   if control=nil then begin
    if window<>nil then ClearFocus(window);
    exit;
   end;
   wnd:=control.GetWindow;
   if wnd=nil then exit; // focus is window state
   wnd.LockState;
   try
    control.SetFocus;
   finally
    // a window passes the focus to its child: keep it there
    if (wnd.focus.element=nil) or not TUIElement(wnd.focus.element).HasParent(control) then
     wnd.focus.element:=control;
    wnd.UnlockState;
   end;
  end;

 procedure ClearFocus(wnd:TWindow);
  begin
   wnd.LockState;
   try
    if wnd.focus.element<>nil then TUIElement(wnd.focus.element).onLostFocus;
   finally
    wnd.focus.element:=nil;
    wnd.focus.activeWnd:=nil;
    wnd.UnlockState;
   end;
  end;

 procedure DropRemovedMouseState;
  begin
   if (underMouse<>nil) and underMouse.deleted then underMouse:=nil;
   if (hooked<>nil) and hooked.deleted then begin
    hooked:=nil;
    clipMouse:=cmNo;
   end;
  end;

 { TUIElement }

 // Transform point from element own CS to the target parent element's CS (nil - to the screen)
 // I.e. (0,0) is a top-left corner of the element's CLIENT area
 function TUIElement.TransformTo(const p:TVec2;target:TUIElement):TVec2;
  var
   parentScrollX,parentScrollY:single;
   c:TUIElement;
  begin
   c:=self;
   result:=p;
   if c=target then exit;
   repeat
    with c do begin
     if parent<>nil then begin
      parentScrollX:=parent.scroll.X;
      parentScrollY:=parent.scroll.Y;
     end else begin
      parentScrollX:=0;
      parentScrollY:=0;
     end;
     // Explanation of transformation:
     //  result.x:=(p.x+paddingLeft); // now relative to the element corner
     //  result.x:=result.x-size.x*pivot.x; // now relative to the pivot point
     //  result.x:=result.x*scale.x; // now in the parent scale
     //  result.x:=position.x-parentScrollX+result.x; // now relative to the top-left corner of the parent client area
     result.x:=position.x-parentScrollX-size.x*pivot.x+scale*(result.x+padding.Left);
     result.y:=position.y-parentScrollY-size.y*pivot.y+scale*(result.y+padding.Top);
    end;
    c:=c.parent;
   until (c=nil) or (c=target);
  end;

 function TUIElement.TransformTo(const r:TRect2;target:TUIElement):TRect2;
  var
   p1,p2:TVec2;
  begin
   p1:=TransformTo(Vec2(r.x1,r.y1),target);
   p2:=TransformTo(Vec2(r.x2,r.y2),target);
   result.Init(p1.x,p1.y, p2.x,p2.y);
  end;

 function TUIElement.TransformToScreen(const p:TVec2):TVec2;
  begin
   result:=TransformTo(p,nil);
  end;

 function TUIElement.TransformToScreen(const r:TRect2):TRect2;
  begin
   result:=TransformTo(r,nil);
  end;

 function TUIElement.TransformFromScreen(const p:TVec2):TVec2;
  var
   kx,ky,bx,by:single;
  begin
   // Xscr = k*x+b, so test x=0 and x=1 to calculate K and B
   // This is probably not very efficient, but easier and safier
   with TransformToScreen(Vec2(0,0)) do begin
    bx:=x;
    by:=y;
   end;
   with TransformToScreen(Vec2(1,1)) do begin
    kx:=x-bx;
    ky:=y-by;
   end;
   ASSERT(abs(kx-ky)<0.001);
   // X = (Xscr-B)/K
   result.x:=(p.x-bx)/kx;
   result.y:=(p.y-by)/ky;
  end;

 function TUIElement.TransformFromScreen(const r:TRect2):TRect2;
  begin
   result.topLeft:=TransformFromScreen(r.topLeft);
   result.bottomRight:=TransformFromScreen(r.bottomRight);
  end;

 function TUIElement.GetPosOnScreen:TRect;
  begin
   globalRect:=TransformToScreen(GetRect).Rounded;
   result:=globalRect;
  end;

 function TUIElement.GetClientPosOnScreen:TRect;
  begin
   result:=TransformToScreen(GetClientRect).Rounded;
  end;

 function TUIElement.GetRect:TRect2; // Get element's area in own CS
  begin
   result.x1:=-padding.Left;
   result.y1:=-padding.Top;
   result.x2:=size.x/scale-padding.Left;
   result.y2:=size.y/scale-padding.Top;
  end;

 function TUIElement.GetClientRect:TRect2; // Get element's client area in own CS
  begin
   result.InitWH(0,0,clientWidth,clientHeight);
  end;

 function TUIElement.GetRectInParentSpace:TRect2; // Get element's area in parent client space)
  begin
   result.left:=position.x-size.x*pivot.x;
   result.top:=position.y-size.y*pivot.y;
   result.right:=position.x+size.x*(1-pivot.x);
   result.bottom:=position.y+size.y*(1-pivot.y);
  end;

 procedure TUIElement.Center(setAnchors:boolean=true);
  begin
   ASSERT(parent<>nil,'Cannot center a root UI element');
   SetPos(parent.clientWidth/2,parent.clientHeight/2,pivotCenter);
   if setAnchors then self.SetAnchors(0.5,0.5,0.5,0.5);
  end;

 procedure TUIElement.CheckAndSetFocus;
  var
   wnd:TWindow;
  begin
   if not flags.canHaveFocus then exit;
   wnd:=GetWindow;
   if (wnd<>nil) and (wnd.focus.element=nil) then SetFocus;
  end;

 class function TUIElement.ClassHash:pointer;
  begin
   result:=@UIHash;
  end;

procedure TUIElement.DeleteChildren(filter:String8='');
  var
   wnd:TWindow;
   list:TUIElements;
   child:TUIElement;
   items:Strings8;
   value:string8;
   mode:integer;
   function ShouldDelete(e:TUIElement):boolean;
    begin
     case mode of
      0:result:=pos(value,e.name)>0;
      1:result:=e.name.StartsWith(value,true);
      2:result:=not e.name.StartsWith(value,true);
     else
      result:=true;
     end;
    end;
  begin
   wnd:=GetWindow;
   if wnd<>nil then wnd.LockState;
   try
    mode:=-1;
    if filter<>'' then begin
     items:=filter.split {TODO: use st.Split(char)}(':');
     value:=items[1];
     mode:=0;
     if SameText(items[0],'start') then mode:=1;
     if SameText(items[0],'!start') then mode:=2;
    end;
    list:=children; // Detach replaces the array, the snapshot stays intact
    for child in list do
     if ShouldDelete(child) then child.Remove;
   finally
    if wnd<>nil then wnd.UnlockState;
   end;
  end;

 // Free the children directly (from Destroy: the element is being freed right now)
 procedure TUIElement.FreeChildren;
  var
   i:integer;
   list:TUIElements;
  begin
   list:=children;
   children:=nil;
   for i:=0 to high(list) do
    list[i].Free; // parent stays set: the child resolves its window in Destroy
  end;

constructor TUIGroupBox.Create(width,height:single;parent_:TUIElement;name_:String8='');
  begin
   inherited Create(width,height,parent_,name_);
   selectedChild:=-1;
   lastGroupBox:=self;
  end;

constructor TUIElement.Create(width,height:single;parent_:TUIElement;name_:String8='');
  var
   defColor:cardinal;
  begin
   position:=Vec2(0,0);
   size:=Vec2(width,height);
   scale:=GetClassAttribute('defaultScale',1.0);
   pivot:=Vec2(0,0);
   SetPadding(GetClassAttribute('defaultPadding',0));
   padding.left:=GetClassAttribute('defaultPaddingLeft',padding.left);
   padding.right:=GetClassAttribute('defaultPaddingRight',padding.right);
   padding.top:=GetClassAttribute('defaultPaddingTop',padding.top);
   padding.bottom:=GetClassAttribute('defaultPaddingBottom',padding.bottom);
   shape:=shapeFull;
   timer:=0;
   parent:=parent_;
   if name_='' then
    name:=ClassName+'_'+IntToStr(Atomic.Inc(uiElementCounter))
   else
    name:=name_;
   hint:='';
   // No anchors: element's size doesn't change when parent is resized
   //anchors:=anchorNone;
   cursor:=int64(GetClassAttribute('defaultCursor',CursorID.Default));
   flags.enabled:=GetClassAttribute('defaultEnabled',true);
   flags.visible:=GetClassAttribute('defaultVisible',true);
   flags.canHaveFocus:=GetClassAttribute('defaultCanHaveFocus',false);
   flags.autoScroll:=false;
   flags.manualDraw:=false;
   flags.noParentClip:=not GetClassAttribute('defaultParentClip',true);
   flags.dontClipChildren:=not GetClassAttribute('defaultClipChildren',true);
   style:=TStyleBlock.Create;
   styleInfo:=GetClassAttribute('defaultStyleInfo','');
   defColor:=GetClassAttribute('defaultColor',clDefault);
   if defColor<>clDefault then style.SetAttr('color','$'+IntToHex(defColor,8));
   sendSignals:=ssNone;
   scroll:=Vec2(0,0);
   focusedChild:=nil;
   ownerScene:=nil;

   // not in the tree yet (see AfterConstruction): no window lock needed
   if parent<>nil then begin
    order:=length(parent.children)+1;
    if width=FILL_PARENT then begin
     size.x:=parent.clientWidth;
     anchors.left:=0; anchors.right:=1;
    end;
    if height=FILL_PARENT then begin
     size.y:=parent.clientHeight;
     anchors.top:=0; anchors.bottom:=1;
    end;
   end else begin
    order:=1;
   end;
   fInitialSize:=size;
   globalRect:=GetPosOnScreen;
  end;

 procedure TUIElement.AfterConstruction;
  var
   n:integer;
   wnd:TWindow;
  begin
   inherited;
   if parent<>nil then begin // publish: add to the parent's children
    wnd:=GetWindow;
    if wnd<>nil then wnd.LockState;
    try
     ASSERT(not parent.deleted,'Creating a UI element in a deleted parent');
     n:=length(parent.children);
     SetLength(parent.children,n+1);
     parent.children[n]:=self;
    finally
     if wnd<>nil then wnd.UnlockState;
    end;
   end;
   Signal('UI\ItemCreated',TTag(self));
  end;

destructor TUIElement.Destroy;
  var
   wnd:TWindow;
  begin
   ASSERT(holdCount=0,'UI element '+name+' freed while held (Acquire)');
   wnd:=GetWindow;
   ASSERT((wnd=nil) or wnd.IsOwnerThread,'UI element '+name+' freed from another thread: use Remove');
   try
    if wnd<>nil then begin
     wnd.LockState;
     try
      if wnd.hint.element=self then wnd.hint.element:=nil;
      if wnd.focus.activeWnd=self then wnd.focus.activeWnd:=nil;
      if wnd.focus.element=self then ClearFocus(wnd);
     finally
      wnd.UnlockState;
     end;
    end;
    // mouse state is the window thread's, and so is this call (see the ASSERT above)
    if underMouse=self then underMouse:=parent;
    if hooked=self then hooked:=nil; // drop mouse capture so we never deref a freed element
    if parent<>nil then
     Detach(false);
    FreeChildren;
    if (shape<>nil) and not shape.persistent then FreeAndNil(shape);
    FreeAndNil(styleContext);
    FreeAndNil(visualState);
    FreeAndNil(style);
    DeleteHotkeys(0);
    Signal('UI\ItemDestroyed',TTag(self));
   except
    on e:Exception do raise EError.Create(Format('Destroy error for %s: %s',[name,ExceptionMsg(e)]));
   end;
   inherited;
  end;

 procedure TUIElement.Detach(shouldAddToRootControls:boolean=true);
  var
   i,pos,n:integer;
   list:TUIElements;
  begin
   if parent=nil then exit;
   n:=high(parent.children);
   pos:=-1;
   for i:=0 to n do
    if parent.children[i]=self then begin
     pos:=i; break;
    end;
   if pos>=0 then begin
    // a new array: loops that iterate a snapshot of children (list:=children) stay intact
    SetLength(list,n);
    for i:=0 to pos-1 do list[i]:=parent.children[i];
    for i:=pos to n-1 do list[i]:=parent.children[i+1];
    parent.children:=list;
   end;
   parent:=nil;
   if shouldAddToRootControls then
    raise EWarning.Create('Detached root UI elements are not supported; attach element to a scene root');
  end;

 procedure TUIElement.AttachTo(newParent:TUIElement;pos:integer=-1);
  var
   i,n:integer;
  begin
   ASSERT(newParent<>nil);
   ASSERT(not fDeleted and not newParent.deleted,'Attaching a deleted UI element');
   if parent=newParent then exit;
   if parent<>nil then Detach(false);
   parent:=newParent;
   n:=length(parent.children);
   SetLength(parent.children,n+1);
   if pos<0 then pos:=n
    else
     for i:=n downto pos+1 do
      parent.children[i]:=parent.children[i-1];
   parent.children[pos]:=self;
  end;

 procedure TUIElement.InsertRel(element:TUIElement;rel:integer);
  var
   p:TUIElement;
   n:integer;
  begin
   p:=element.parent;
   ASSERT(p<>nil);
   //Detach(false);
   n:=element.ChildIndex;
   AttachTo(p,n+rel);
  end;

 procedure TUIElement.InsertAfter(element:TUIElement);
  begin
   InsertRel(element,1);
  end;

 procedure TUIElement.InsertBefore(element:TUIElement);
  begin
   InsertRel(element,0);
  end;

 function TUIElement.FindChildByName(const name:string8):TUIElement;
  var
   i:integer;
   c:TUIElement;
  begin
   if SameText(self.name,name) then begin
    result:=self; exit;
   end;
   for i:=0 to length(children)-1 do begin
    c:=children[i].FindChildByName(name);
    if c<>nil then begin
     result:=c; exit;
    end;
   end;
   result:=nil;
  end;

 // Sentinel "no clip" rect used to seed the recursion and to represent the
 // unclipped region a noParentClip child sees. Picked large enough to contain
 // any plausible screen coordinate without overflowing in TRect.Contains math.
 const
  UNCLIPPED_RECT:TRect=(Left:-1000000000;Top:-1000000000;Right:1000000000;Bottom:1000000000);

 // Clip-threaded hit-test traversal (R-08). Internal helper for the two public
 // find methods; kept out of the interface because its extra parameters carry
 // recursion state, not caller intent.
 // - clip = screen-space rect inside which `elem` is actually visible (the
 //   accumulated intersection of ancestor clips, reset to UNCLIPPED_RECT at a
 //   noParentClip boundary, just like DrawUITree's GL clip stack).
 // - ignoreDisabled = true switches to "any visible element" semantics used by
 //   FindAnyElementAt (shape/IsOpaque tests no longer let the point fall
 //   through; disabled elements still claim hits).
 // - escapingOnly = true means we are walking a subtree that is itself fully
 //   out-of-clip; self is not a candidate, and only noParentClip descendants
 //   (which reset the clip) can still produce a hit.
 function FindElementAtImpl(elem:TUIElement;x,y:integer;const clip:TRect;
                            ignoreDisabled,escapingOnly:boolean;out c:TUIElement):boolean;
  var
   selfRect,clientRect,childClip,effChildClip:TRect;
   p:TPoint;
   i,j,cnt:integer;
   fl,en,childEscaping:boolean;
   c2:TUIElement;
   ca:array of TUIElement;
  begin
   result:=elem.flags.enabled and elem.flags.visible;
   c:=nil;
   if not elem.flags.visible then exit; // an invisible element hits nothing
   p:=Point(x,y);
   selfRect:=elem.GetPosOnScreen; // also refreshes elem.globalRect
   // Compute clip passed down to non-escaping children (used only when we
   // ourselves are reachable, i.e. not escapingOnly)
   if escapingOnly or elem.flags.dontClipChildren then
    childClip:=clip
   else begin
    clientRect:=elem.GetClientPosOnScreen;
    childClip.Left  :=Apus.Core.Max(clip.Left  ,clientRect.Left);
    childClip.Top   :=Apus.Core.Max(clip.Top   ,clientRect.Top);
    childClip.Right :=Apus.Core.Min(clip.Right ,clientRect.Right);
    childClip.Bottom:=Apus.Core.Min(clip.Bottom,clientRect.Bottom);
   end;
   // Collect visible children
   cnt:=0;
   SetLength(ca,length(elem.children));
   for i:=0 to length(elem.children)-1 do
    if elem.children[i].flags.visible then begin
     ca[cnt]:=elem.children[i];
     inc(cnt);
    end;
   // Sort topmost first (order descending) — matches the reverse of DrawUITree
   if cnt>1 then
    for i:=0 to cnt-2 do
     for j:=cnt-1 downto i+1 do
      if ca[j-1].order<ca[j].order then begin
       c2:=ca[j]; ca[j]:=ca[j-1]; ca[j-1]:=c2;
      end;
   // Descend topmost-first; first hit wins
   fl:=false;
   for i:=0 to cnt-1 do begin
    if ca[i].flags.noParentClip then begin
     // The child resets clipping to the whole screen — descend normally.
     effChildClip:=UNCLIPPED_RECT;
     childEscaping:=false;
    end else if escapingOnly then begin
     // We are already in an out-of-clip walk; keep digging for escape boundaries.
     effChildClip:=clip; // unused inside the child; kept defined
     childEscaping:=true;
    end else begin
     effChildClip:=childClip;
     // If the point is outside the child's clipped region, the child itself is
     // not hittable here, but a deeper noParentClip descendant still might be.
     childEscaping:=not effChildClip.Contains(p);
    end;
    en:=FindElementAtImpl(ca[i],x,y,effChildClip,ignoreDisabled,childEscaping,c2);
    if c2<>nil then begin
     c:=c2; result:=result and en;
     fl:=true; break;
    end;
   end;
   // Self is a candidate only when this subtree is itself reachable (not
   // escapingOnly), the point is inside the incoming clip and inside own rect.
   if not fl and not escapingOnly and clip.Contains(p) and selfRect.Contains(p) then begin
    if elem.shape=shapeFull then c:=elem
    else if elem.shape=shapeEmpty then begin
     if ignoreDisabled then c:=elem; // FindAnyElementAt: any visible element under point counts
    end else
     if elem.IsOpaque((x-selfRect.Left)/selfRect.Width,(y-selfRect.Top)/selfRect.Height) then c:=elem
     else if ignoreDisabled then c:=elem;
   end;
   if c=nil then result:=false;
  end;

 function TUIElement.FindElementAt(x,y:integer; out c:TUIElement):boolean;
  begin
   result:=FindElementAtImpl(self,x,y,UNCLIPPED_RECT,false,false,c);
  end;

 function TUIElement.FindAnyElementAt(x,y:integer; out c:TUIElement):boolean;
  begin
   result:=FindElementAtImpl(self,x,y,UNCLIPPED_RECT,true,false,c);
  end;

 procedure TUIElement.SetName(n:String8);
  var
   oldName:String8;
  begin
   oldName:=name;
   inherited;
   if (oldName<>'') and (name<>oldName) then
     Signal('UI\ItemRenamed',TTag(self));
  end;

 procedure TUIElement.Snap(snapTo:TSnapMode;shrinkParent:boolean=true);
  begin
   if parent=nil then exit;
   if snapTo=smNone then exit;
   if snapTo in [smTop,smBottom] then Resize(parent.clientWidth,-1);
   if snapTo in [smLeft,smRight] then Resize(-1,parent.clientHeight);
   if snapTo=smParent then Resize(parent.clientWidth,parent.clientHeight);
   case snapTo of
    smTop:SetAnchors(0,0,1,0).SetPos(0,0,pivotTopLeft);
    smLeft:SetAnchors(0,0,0,1).SetPos(0,0,pivotTopLeft);
    smRight:SetAnchors(1,0,1,1).SetPos(parent.clientWidth,0,pivotTopRight);
    smBottom:SetAnchors(0,1,1,1).SetPos(0,parent.clientHeight,pivotBottomLeft);
    smParent:SetAnchors(0,0,1,1).SetPos(0,0,pivotTopLeft);
   end;

{   if shrinkParent then begin
    r:=parent.padding;
    case snapTo of
     smTop:r.top:=r.top+
     smLeft:SetAnchors(0,0,0,1).SetPos(0,0,pivotTopLeft);
     smRight:SetAnchors(1,0,1,1).SetPos(parent.clientWidth,0,pivotTopRight);
     smBottom:SetAnchors(0,1,1,1).SetPos(0,parent.clientHeight,pivotBottomLeft);
     smParent:SetAnchors(0,0,1,1).SetPos(0,0,pivotTopLeft);
    end;
   end;}
  end;

 function TUIElement.ChildIndex:integer;
  var
   i:integer;
   p:TUIElement;
  begin
   result:=-1;
   p:=parent;
   if p=nil then exit;
   for i:=0 to high(p.children) do
    if p.children[i]=self then exit(i);
  end;

 function TUIElement.GetNext:TUIElement;
  var
   i:integer;
  begin
   if parent=nil then exit(self);
   i:=childIndex+1;
   if i>high(parent.children) then i:=0;
   result:=parent.children[i];
  end;

 function TUIElement.GetPrev:TUIElement;
  var
   i:integer;
  begin
   if parent=nil then exit(self);
   i:=childIndex-1;
   if i<0 then i:=high(parent.children);
   result:=parent.children[i];
  end;

function TUIElement.GetRoot:TUIElement;
  begin
   result:=self;
   if self=nil then exit;
   while result.parent<>nil do result:=result.parent;
  end;

function TUIElement.GetScene:TGameScene;
 var
  root:TUIElement;
 begin
  root:=GetRoot;
  if root=nil then exit(nil);
  result:=root.ownerScene;
 end;

function TUIElement.GetWindow:TWindow;
 var
  scene:TGameScene;
 begin
  // only through ownership links: an element outside a scene tree (detached, not built
  // into a scene yet) has no window, so resolving it never locks or scans other windows
  scene:=GetScene;
  if scene<>nil then
   result:=TWindow(scene.ownerWindow)
  else
   result:=nil;
 end;

procedure TUIElement.Show;
  begin
   flags.visible:=true;
  end;

 procedure TUIElement.Hide;
  begin
   flags.visible:=false;
  end;

 procedure TUIElement.Toggle;
  begin
   flags.visible:=not flags.visible;
  end;

 procedure TUIElement.Enable;
  begin
   flags.enabled:=true;
  end;

 procedure TUIElement.Disable;
  begin
   flags.enabled:=false;
  end;

 procedure TUIElement.ToggleEnabled;
  begin
   flags.enabled:=not flags.enabled;
  end;

 function TUIElement.IsVisible:boolean;
  var
   c:TUIElement;
  begin
   result:=false;
   if self=nil then exit;
   result:=flags.visible;
   c:=self;
   while c.parent<>nil do begin
    c:=c.parent;
    result:=result and c.flags.visible;
   end;
  end;

 class function TUIElement.IsWindow: boolean;
  begin
   result:=false;
  end;

function TUIElement.IsEnabled:boolean;
  var
   c:TUIElement;
  begin
   result:=false;
   if self=nil then exit;
   result:=flags.enabled;
   c:=self;
   while c.parent<>nil do begin
    c:=c.parent;
    result:=result and c.flags.enabled;
   end;
  end;

 function TUIElement.IsActiveWindow: boolean;
  var
   wnd:TWindow;
  begin
   wnd:=GetWindow;
   result:=(wnd<>nil) and (wnd.focus.activeWnd=self);
  end;

 function TUIElement.HasFocus:boolean;
  var
   c:TUIElement;
   wnd:TWindow;
  begin
   result:=false;
   wnd:=GetWindow;
   if wnd=nil then exit;
   c:=TUIElement(wnd.focus.element);
   while c<>nil do begin
    if c=self then begin
      result:=true; exit;
    end;
    c:=c.parent;
   end;
  end;

 function TUIElement.HasParent(c:TUIElement):boolean;
  var
   con:TUIElement;
  begin
   result:=false;
   if c=nil then exit;
   con:=self.parent; // strict: self is not its own parent
   while con<>nil do begin
    if con=c then begin
     result:=true; exit;
    end;
    con:=con.parent;
   end;
  end;

 function TUIElement.HasChild(c:TUIElement):boolean;
  begin
   if c=nil then exit(false);
   result:=c.HasParent(self);
  end;

 function TUIElement.IsOpaque(x,y:single):boolean;
  begin
   result:=shape.IsOpaque(x,y);
  end;

 function TUIElement.IsOutOfOrder:boolean;
  begin
   result:=(order<0) or (order>=$10000) or flags.noParentClip;
  end;

 function TUIElement.IsHovered:boolean;
  var
   hoverEl:TUIElement;
  begin
   hoverEl:=self;
   if (parent<>nil) and SameText(GetStyleValue('hover-target'),'parent') then hoverEl:=parent;
   result:=(underMouse=hoverEl) or hoverEl.HasChild(underMouse);
  end;

 procedure TUIElement.onChar(ch:char; scancode:byte);
  begin
   if (sendSignals=ssAll) and (name<>'') then begin
    Signal('UI\'+name+'\Char',byte(ch)+scancode shl 8);
   end;
  end;

 procedure TUIElement.onUniChar(ch:Char32; scancode:byte);
  begin
   if (sendSignals=ssAll) and (name<>'') then begin
    Signal('UI\'+name+'\UniChar',word(ch)+scancode shl 16);
   end;
  end;

 function TUIElement.onHotKey(keycode,shiftstate:byte):boolean;
  begin
   result:=false;
  end;

 function TUIElement.onKey(keycode:byte; pressed:boolean;shiftstate:byte):boolean;
  begin
   if pressed and (TKey.From(keyCode)=TKey.Tab) then begin
    if shiftState and sscShift<>0 then SetFocusToPrev
     else SetFocusToNext;
    result:=false;
    exit;
   end;
   if (sendSignals=ssAll) and (name<>'') then begin
    if pressed then
     Signal('UI\'+name+'\KeyDown',keycode+shiftstate shl 8);
   end;
   result:=true;
  end;

 procedure TUIElement.onLostFocus;
  begin
   if (sendSignals=ssAll) and (name<>'') then Signal('UI\'+name+'\Focus',0);
  end;

 procedure TUIElement.onTimer;
  begin
  end;

 procedure TUIElement.onMouseButtons(button:byte;state:boolean);
  begin
   if state then begin
    if flags.enabled and flags.canHaveFocus then SetFocus
     else begin
      // if the element owning the focus is a descendant of this one, keep the focus on it!
  //    if not IsChild(FocusedControl) then SetFocusTo(nil);
  {    c:=self;
      while (c.parent<>nil) and not (c is TUIWindow) do c:=c.parent;
      c.SetFocus; // move the focus to the root/window of the clicked element
  }
     end;
   end;
   if name<>'' then begin
    if state then Signal('UI\'+name+'\MouseDown',button)
     else Signal('UI\'+name+'\MouseUp',button);
   end;
  end;

 procedure TUIElement.onMouseMove;
  begin
   globalRect:=GetPosOnScreen;
   if (sendSignals=ssAll) and (name<>'') then
    Signal('UI\'+name+'\MouseMove',0);
  end;

 procedure TUIElement.onMouseScroll(value: integer);
  begin
   if (sendSignals=ssAll) and (name<>'') then
    Signal('UI\'+name+'\MouseScroll',value);
   if flags.autoScroll then begin // no scroller, but autoscroll is enabled
    onMouseMove;
    exit;
   end;
   if parent<>nil then
    parent.onMouseScroll(value);
  end;

 procedure TUIElement.RemoveHotKey(vKeyCode:integer;shiftstate:byte);
  begin
   DeleteHotKeys(vKeyCode,shiftState);
  end;

procedure TUIElement.DeleteHotKeys(vKeyCode:integer;shiftstate:byte);
  var
   i,max:integer;
  begin
   hotKeyLock.Enter;
   try
    i:=0; max:=high(hotKeys);
    while i<=max do
     if (hotKeys[i].element=self) and
       ((vKeyCode=0) or
        ((hotKeys[i].vKey=vKeyCode) and
        (hotKeys[i].shiftstate=shiftstate))) then begin
      hotKeys[i]:=hotKeys[max];
      dec(max);
     end else
      inc(i);
    SetLength(hotKeys,max+1);
   finally
    hotKeyLock.Leave;
   end;
  end;

 function TUIElement.GetClientWidth:single;
  begin
   result:=size.x/scale-padding.left-padding.right;
  end;

function TUIElement.GetClientHeight:single;
  begin
   result:=size.y/scale-padding.Top-padding.Bottom;
  end;

  function TUIElement.GetGlobalScale:single;
  var
   c:TUIElement;
  begin
   result:=1.0;
   c:=parent;
   while c<>nil do begin
    result:=result*c.scale;
    c:=c.parent;
   end;
  end;

 function TUIElement.SetPos(x,y:single;pivotPoint:TVec2;autoSnap:boolean):TUIElement;
  var
   r:TRect2;
  begin
   position:=Vec2(x,y);
   pivot:=pivotPoint;
   globalRect:=GetPosOnScreen;
   if autoSnap and (parent<>nil) then begin // should snap?
    r:=GetRectInParentSpace;
    if (round(r.x1)=0) or (round(r.y1)=0) then begin // top-left corner
     anchors.left:=0; anchors.top:=0;
     if round(r.Width-parent.clientWidth)=0 then begin // snap to the top
      anchors.right:=1;
      if r.height>parent.clientHeight*0.8 then anchors.bottom:=1;
      if r.height<parent.clientHeight*0.2 then anchors.bottom:=0;
     end;
     if round(r.Height-parent.clientHeight)=0 then begin // snap to the left
      anchors.bottom:=1;
      if r.width>parent.clientWidth*0.8 then anchors.right:=1;
      if r.width<parent.clientWidth*0.2 then anchors.right:=0;
     end;
    end;
    if round(r.x2-parent.clientWidth)=0 then begin
     anchors.right:=1;
     if r.width<parent.clientWidth*0.6 then anchors.left:=1;
    end;
    if round(r.y2-parent.clientHeight)=0 then begin
     anchors.bottom:=1;
     if r.height<parent.clientHeight*0.6 then anchors.top:=1;
    end;
   end;
   result:=self;
  end;

 function TUIElement.SetPos(x,y:single;autoSnap:boolean):TUIElement;
  begin
   result:=SetPos(x,y,pivotTopLeft,autoSnap);
  end;

 procedure TUIElement.MoveBy(dx,dy:single);
  var
   s:single;
  begin
   s:=1/globalScale;
   dx:=dx*s; dy:=dy*s;
   position.Add(Vec2(dx,dy));
  end;

 function TUIElement.SetAnchors(left,top,right,bottom:single):TUIElement;
  begin
   anchors.Left:=left;
   anchors.Top:=top;
   anchors.Bottom:=bottom;
   anchors.Right:=right;
   result:=self;
  end;

 function TUIElement.SetPaddings(left,top,right,bottom:single):TUIElement;
  begin
   padding.Left:=left;
   padding.Top:=top;
   padding.Right:=right;
   padding.Bottom:=bottom;
   Resize(size.x,size.y);
   result:=self;
  end;

 function TUIElement.SetPadding(padding:single):TUIElement;
  begin
   result:=SetPaddings(padding,padding,padding,padding);
  end;

 function TUIElement.SetScale(newScale:single):TUIElement;
  var
   oldW,oldH:single;
  begin
   result:=self;
   if newScale<>scale then begin
    oldW:=clientWidth;
    oldH:=clientHeight;
    scale:=newScale;
    ClientSizeChanged(clientWidth-oldW,clientHeight-oldH); // update children
   end;
  end;

 procedure TUIElement.Resize(newWidth,newHeight:single);
  var
   oldW,oldH:single;
  begin
   oldW:=clientWidth;
   oldH:=clientHeight;
   if newWidth>-1 then size.x:=newWidth;
   if newHeight>-1 then size.y:=newHeight;
   if newWidth=uiInherit then size.x:=parent.clientWidth;
   if newHeight=uiInherit then size.y:=parent.clientHeight;
   ClientSizeChanged(clientWidth-oldW,clientHeight-oldH); // update children
  end;

 function TUIElement.SetResizable(zone:single):TUIElement;
  begin
   result:=self;
   if zone>0 then attributes.Item['resizeZone']:=Conv.ToStr(zone)
    else attributes.Item['resizeZone']:='';
  end;

 procedure TUIElement.ResizeClient(newClientWidth,newClientHeight:single);
  var
   dW,dH:single;
  begin
   dW:=newClientWidth-clientWidth;
   dH:=newClientHeight-clientHeight;
   if newClientWidth<0 then dW:=0;
   if newClientHeight<0 then dH:=0;
   size.x:=size.x+dW*scale;
   size.y:=size.y+dH*scale;
   ClientSizeChanged(dW,dH); // update children
  end;

 procedure TUIElement.ClientSizeChanged(dX,dY:single);
  var
   i:integer;
  begin
   for i:=0 to length(children)-1 do
    children[i].ParentSizeChanged(dX,dY);
   SetupScrollers;
  end;

 procedure TUIElement.ParentSizeChanged(dX,dY:single);
  var
   rect:TRect2;
   pW,pH,rX,rY:single;
  begin
   case placementMode of
    pmAnchored:begin // move/resize considering anchors
     Resize(size.x+dX*(anchors.Right-anchors.Left),size.y+dY*(anchors.Bottom-anchors.Top));
     rect:=GetRectInParentSpace;
     // adjust rect boundary according to anchors
     rect.x1:=rect.left+dX*anchors.Left;
     rect.y1:=rect.top+dY*anchors.Top;
     rect.x2:=rect.right+dX*anchors.Right;
     rect.y2:=rect.bottom+dY*anchors.Bottom;
     // set position to the calculated pivot point
     position.x:=rect.x1*(1-pivot.x)+rect.x2*pivot.x;
     position.y:=rect.y1*(1-pivot.y)+rect.y2*pivot.y;
    end;
    pmProportional,pmMoveProportional:begin // parent is "rubber", move proportionally
     pW:=parent.clientWidth;
     rX:=pW/(pW-dX);
     pH:=parent.clientHeight;
     rY:=pH/(pH-dY);
     if placementMode=pmProportional then
      Resize(size.x*rX,size.y*rY);
     position:=position*Vec2(rX,rY);
    end;
   end;
  end;

 procedure TUIElement.SetStyleInfo(sInfo:String8);
  begin
   if fStyleInfo<>sInfo then begin
    fStyleInfo:=sInfo;
    styleInfoChanged:=true;
    style.ParseText(sInfo);  // eager: style is always non-nil
   end;
  end;

 function TUIElement.HasState(const name:String8):boolean;
  begin
   result:=style.HasState(name);
  end;

 procedure TUIElement.SetState(const name:String8; active:boolean);
  begin
   style.SetState(name,active);
  end;

 function TUIElement.GetStates:TElementStates;
  begin
   result:=[];
   if FocusedElement=self then include(result,TElementState.Focused);
   if IsHovered then include(result,TElementState.Hover);
   if not IsEnabled then include(result,TElementState.Disabled);
  end;

 function TUIElement.StateWeight(s:TElementState):single;
  begin
   if visualState<>nil then result:=visualState.Weight(s)
    else result:=ord(s in GetStates);
  end;

 // Write the built-in states into style.activeStates in priority order, then the custom ones
 // (SetState) in their order: the plain resolver (last active state wins) and the blending
 // drawers see one priority
 procedure SyncStyleStates(style:TStyleBlock;states:TElementStates);
  var
   list:Strings8;
   s:TElementState;
   res,n:String8;
   i:integer;
   builtIn:boolean;
  begin
   res:='';
   for s:=low(TElementState) to high(TElementState) do
    if s in states then begin
     if res<>'' then res:=res+',';
     res:=res+ElementStateNames[s];
    end;
   list:=style.activeStates.Split(',');
   for i:=0 to high(list) do begin
    n:=list[i].Trim;
    if n='' then continue;
    builtIn:=false;
    for s:=low(TElementState) to high(TElementState) do
     if n=ElementStateNames[s] then begin builtIn:=true; break; end;
    if builtIn then continue;
    if res<>'' then res:=res+',';
    res:=res+n;
   end;
   if res<>style.activeStates then begin
    style.activeStates:=res;
    style.dirty:=true;
   end;
  end;

 procedure TUIElement.UpdateVisualState(time:int64);
  var
   st:TElementStates;
  begin
   st:=GetStates;
   if visualState=nil then begin
    visualState:=TUIVisualState.Create;
    visualState.Update(self,st,time);
    SyncStyleStates(style,st);
    exit;
   end;
   if st<>visualState.states then SyncStyleStates(style,st);
   visualState.Update(self,st,time);
  end;

 function TUIElement.BlendStates:TStateWeights;
  var
   s:TElementState;
   list:Strings8;
   i,n:integer;
   w:single;
   nm:String8;
   builtIn:boolean;
  begin
   SetLength(result,length(ElementStateNames)+4);
   n:=0;
   for s:=low(TElementState) to high(TElementState) do begin
    w:=StateWeight(s);
    if w<=0 then continue;
    result[n].name:=ElementStateNames[s];
    result[n].weight:=w;
    inc(n);
   end;
   if style.activeStates<>'' then begin
    list:=style.activeStates.Split(',');
    for i:=0 to high(list) do begin
     nm:=list[i].Trim;
     if nm='' then continue;
     builtIn:=false;
     for s:=low(TElementState) to high(TElementState) do
      if nm=ElementStateNames[s] then begin builtIn:=true; break; end;
     if builtIn then continue;
     if n>=length(result) then SetLength(result,n*2);
     result[n].name:=nm;
     result[n].weight:=1;
     inc(n);
    end;
   end;
   SetLength(result,n);
  end;

 function ParseColorDef(const s:String8;defVal:cardinal):cardinal;
  begin
   if s='' then exit(defVal);
   result:=ParseStyleColor(s);
   if (result=0) and (s<>'0') then result:=defVal;
  end;

 function TUIElement.GetBlendedStyleColor(const key:String8; defVal:cardinal):cardinal;
  var
   st:TStateWeights;
   i:integer;
   v:String8;
  begin
   v:=ResolveBlockAttrBase(style,key,'');
   if v<>'' then result:=ParseColorDef(v,defVal)
    else if (parent<>nil) and IsInheritedStyleKey(key) then result:=parent.GetBlendedStyleColor(key,defVal)
    else result:=defVal;
   st:=BlendStates;
   for i:=0 to high(st) do begin
    v:=ResolveBlockStateAttr(style,st[i].name,key,'');
    if v<>'' then result:=Color.Mix(result,ParseColorDef(v,result),st[i].weight);
   end;
  end;

 function TUIElement.GetBlendedStyleNumber(const key:String8; defVal:single):single;
  var
   st:TStateWeights;
   i:integer;
   v:String8;
  begin
   v:=ResolveBlockAttrBase(style,key,'');
   if v<>'' then result:=ParseStyleNumber(v)
    else if (parent<>nil) and IsInheritedStyleKey(key) then result:=parent.GetBlendedStyleNumber(key,defVal)
    else result:=defVal;
   st:=BlendStates;
   for i:=0 to high(st) do begin
    v:=ResolveBlockStateAttr(style,st[i].name,key,'');
    if v<>'' then result:=result+(ParseStyleNumber(v)-result)*st[i].weight;
   end;
  end;

 function TUIElement.GetBlendedStyleFill(const key:String8; const defVal:TFill):TBlendedFill;
  var
   st:TStateWeights;
   i:integer;
   v:String8;
   f:TFill;
  begin
   v:=ResolveBlockAttrBase(style,key,'');
   if (v<>'') and ParseStyleFill(v,f) then result.Init(f)
    else if (v='') and (parent<>nil) and IsInheritedStyleKey(key) then result:=parent.GetBlendedStyleFill(key,defVal)
    else result.Init(defVal);
   st:=BlendStates;
   for i:=0 to high(st) do
    if ParseStyleFill(ResolveBlockStateAttr(style,st[i].name,key,''),f) then
     result.Blend(f,st[i].weight);
  end;

 function TUIElement.GetPartStyleValue(const part,key:String8; const defVal:String8):String8;
  begin
   result:=ResolvePartAttr(style,part,'',key);
   if result<>'' then exit;
   if IsInheritedStyleKey(key) then result:=GetStyleValue(key,defVal)
    else result:=defVal;
  end;

 function TUIElement.GetBlendedPartColor(const part,key:String8; const weights:TElementStateWeights;
    defVal:cardinal):cardinal;
  var
   s:TElementState;
   v:String8;
  begin
   v:=ResolvePartAttr(style,part,'',key);
   if v<>'' then result:=ParseColorDef(v,defVal)
    else if IsInheritedStyleKey(key) then result:=GetBlendedStyleColor(key,defVal)
    else result:=defVal;
   for s:=low(TElementState) to high(TElementState) do
    if weights[s]>0 then begin
     v:=ResolvePartAttr(style,part,ElementStateNames[s],key);
     if v<>'' then result:=Color.Mix(result,ParseColorDef(v,result),weights[s]);
    end;
  end;

 function TUIElement.GetBlendedPartNumber(const part,key:String8; const weights:TElementStateWeights;
    defVal:single):single;
  var
   s:TElementState;
   v:String8;
  begin
   v:=ResolvePartAttr(style,part,'',key);
   if v<>'' then result:=ParseStyleNumber(v)
    else if IsInheritedStyleKey(key) then result:=GetBlendedStyleNumber(key,defVal)
    else result:=defVal;
   for s:=low(TElementState) to high(TElementState) do
    if weights[s]>0 then begin
     v:=ResolvePartAttr(style,part,ElementStateNames[s],key);
     if v<>'' then result:=result+(ParseStyleNumber(v)-result)*weights[s];
    end;
  end;

 function TUIElement.GetBlendedPartFill(const part,key:String8; const weights:TElementStateWeights;
    const defVal:TFill):TBlendedFill;
  var
   s:TElementState;
   v:String8;
   f:TFill;
  begin
   v:=ResolvePartAttr(style,part,'',key);
   if (v<>'') and ParseStyleFill(v,f) then result.Init(f)
    else if (v='') and IsInheritedStyleKey(key) then result:=GetBlendedStyleFill(key,defVal)
    else result.Init(defVal);
   for s:=low(TElementState) to high(TElementState) do
    if (weights[s]>0) and ParseStyleFill(ResolvePartAttr(style,part,ElementStateNames[s],key),f) then
     result.Blend(f,weights[s]);
  end;

 function TUIElement.PixelWidth(w:single):single;
  var
   k:single;
  begin
   if w<=0 then exit(0);
   k:=1;
   if (gfx<>nil) and (gfx.target<>nil) then k:=gfx.target.pixelRatio;
   if k<=0 then k:=1;
   result:=Max(1,round(w*globalScale*k))/k;
  end;

{ TUIVisualState }

 // Transition time (ms) of entering (or leaving) a state: '<state>-time[-in|-out]',
 // the old names are aliases with a lower priority
 function TransitionTime(element:TUIElement;s:TElementState;entering:boolean):integer;
  const
   DEF_IN:array[TElementState] of integer=(0,50,120,0,120,0);
   DEF_OUT:array[TElementState] of integer=(0,250,80,0,80,0);
  var
   name:String8;
  begin
   if entering then result:=DEF_IN[s] else result:=DEF_OUT[s];
   case s of
    TElementState.Pressed:begin
     result:=element.GetStyleInt('press-time',result);
     if not entering then result:=element.GetStyleInt('release-time',result);
    end;
    TElementState.Disabled:begin
     result:=element.GetStyleInt('disable-time',result);
     if not entering then result:=element.GetStyleInt('enable-time',result);
    end;
   end;
   name:=ElementStateNames[s];
   result:=element.GetStyleInt(name+'-time',result);
   if entering then result:=element.GetStyleInt(name+'-time-in',result)
    else result:=element.GetStyleInt(name+'-time-out',result);
  end;

 function TUIVisualState.Weight(s:TElementState):single;
  begin
   with trans[s] do
    if (duration<=0) or (time>=start+duration) then result:=target
     else if time<=start then result:=from
     else result:=from+(target-from)*(time-start)/duration;
  end;

 function TUIVisualState.Weights:TElementStateWeights;
  var
   s:TElementState;
  begin
   for s:=low(TElementState) to high(TElementState) do
    result[s]:=Weight(s);
  end;

 function TUIVisualState.Animating(s:TElementState):boolean;
  begin
   with trans[s] do
    result:=(duration>0) and (time<start+duration) and (from<>target);
  end;

 function TUIVisualState.Animating:boolean;
  var
   s:TElementState;
  begin
   for s:=low(TElementState) to high(TElementState) do
    if Animating(s) then exit(true);
   result:=false;
  end;

 procedure TUIVisualState.Update(element:TUIElement;newStates:TElementStates;time:int64);
  var
   s:TElementState;
   cur,v:single;
   first:boolean;
  begin
   first:=not initialized;
   initialized:=true;
   self.time:=time;
   for s:=low(TElementState) to high(TElementState) do begin
    v:=ord(s in newStates);
    if first then begin // the first draw shows the states as they are
     trans[s].from:=v; trans[s].target:=v; trans[s].duration:=0;
     continue;
    end;
    if trans[s].target=v then continue;
    cur:=Weight(s);
    trans[s].from:=cur;
    trans[s].target:=v;
    trans[s].start:=time;
    // a reversed transition takes the part of the time it has to cover
    trans[s].duration:=round(TransitionTime(element,s,v=1)*abs(v-cur));
   end;
   states:=newStates;
  end;

 // Resolve style value: own block (with refs) → parent chain, but only for inherited keys
 // (IsInheritedStyleKey); box chrome never cascades down the tree
 function TUIElement.GetStyleValue(const key:String8; const defVal:String8):String8;
  var
   item:TUIElement;
  begin
   // own block first
   result:=ResolveBlockAttr(style,key,'');
   if result<>'' then exit;
   // walk parent chain — only for inheritable attributes (typography, content color)
   if IsInheritedStyleKey(key) then begin
    item:=parent;
    while item<>nil do begin
     result:=ResolveBlockAttr(item.style,key,'');
     if result<>'' then exit;
     item:=item.parent;
    end;
   end;
   result:=defVal;
  end;

 function TUIElement.GetStyleColor(const key:String8; defVal:cardinal):cardinal;
  var
   s:String8;
  begin
   s:=GetStyleValue(key,'');
   if s='' then exit(defVal);
   result:=ParseStyleColor(s);
   if (result=0) and (s<>'0') then result:=defVal;
  end;

 function TUIElement.GetStyleNumber(const key:String8; defVal:single):single;
  var
   s:String8;
  begin
   s:=GetStyleValue(key,'');
   if s='' then exit(defVal);
   result:=Conv.ToFloat(s);
  end;

 function TUIElement.GetStyleInt(const key:String8; defVal:integer):integer;
  begin
   result:=round(GetStyleNumber(key,defVal));
  end;

 function TUIElement.StyleFont:TFontHandle;
  var
   fontFlags:integer;
  begin
   fontFlags:=fsIgnoreScale;
   if SameText(GetStyleValue('font-weight'),'bold') then fontFlags:=fontFlags or fsBold;
   result:=txt.GetFont(GetStyleValue('font','Default'),
     round(GetStyleNumber('font-size',9)*globalScale),fontFlags);
  end;

 function TUIElement.GetStateStyleValue(const state,key:String8; const defVal:String8):String8;
  begin
   result:=ResolveBlockStateAttr(style,state,key,defVal);
  end;

 function TUIElement.GetStateStyleColor(const state,key:String8; defVal:cardinal):cardinal;
  begin
   result:=ResolveBlockStateColor(style,state,key,defVal);
  end;

 function TUIElement.GetStateStyleNumber(const state,key:String8; defVal:single):single;
  begin
   result:=ResolveBlockStateNumber(style,state,key,defVal);
  end;

 function TUIElement.GetStyleFill(const key:String8; const defVal:TFill):TFill;
  begin
   if not ParseStyleFill(GetStyleValue(key,''),result) then result:=defVal;
  end;

 function TUIElement.GetBaseStyleFill(const key:String8; const defVal:TFill):TFill;
  begin
   // box keys never inherit, so the element's own block is enough
   if not ParseStyleFill(ResolveBlockAttrBase(style,key,''),result) then result:=defVal;
  end;

 function TUIElement.GetStateStyleFill(const state,key:String8; const defVal:TFill):TFill;
  begin
   if not ParseStyleFill(ResolveBlockStateAttr(style,state,key,''),result) then result:=defVal;
  end;

 function TUIElement.GetBaseStyleColor(const key:String8; defVal:cardinal):cardinal;
  var
   s:String8;
   item:TUIElement;
  begin
   s:=ResolveBlockAttrBase(style,key,'');
   if (s='') and IsInheritedStyleKey(key) then begin
    item:=parent;
    while item<>nil do begin
     s:=ResolveBlockAttrBase(item.style,key,'');
     if s<>'' then break;
     item:=item.parent;
    end;
   end;
   if s='' then exit(defVal);
   result:=ParseStyleColor(s);
   if (result=0) and (s<>'0') then result:=defVal;
  end;

 function TUIElement.GetBaseStyleNumber(const key:String8; defVal:single):single;
  var
   s:String8;
   item:TUIElement;
  begin
   s:=ResolveBlockAttrBase(style,key,'');
   if (s='') and IsInheritedStyleKey(key) then begin
    item:=parent;
    while item<>nil do begin
     s:=ResolveBlockAttrBase(item.style,key,'');
     if s<>'' then break;
     item:=item.parent;
    end;
   end;
   if s='' then exit(defVal);
   result:=Conv.ToFloat(s);
  end;

 procedure TUIElement.SetupScrollers;
  begin
  end;

procedure TUIElement.MarkDeleted;
  var
   child:TUIElement;
  begin
   fDeleted:=true;
   UIHash.Remove(self); // not found by name any more: the name may be reused at once
   onRemoved;
   for child in children do child.MarkDeleted;
  end;

 procedure TUIElement.onRemoved;
  begin
  end;

 function TUIElement.InSubtree(e:TUIElement):boolean;
  begin
   result:=(e<>nil) and ((e=self) or e.HasParent(self));
  end;

 function TUIElement.SubtreeHeld:boolean;
  var
   child:TUIElement;
  begin
   result:=holdCount>0;
   if not result then
    for child in children do
     if child.SubtreeHeld then exit(true);
  end;

 // The window's own state (modal, hint) is cleared here. Thread-local UI state (focus, mouse, hotkeys)
 // can only be cleared for the calling thread; the window thread's copies are cleared by
 // Destroy at the next frame start - until then they point to a detached, live element.
 procedure TUIElement.ForgetSubtree(wnd:TWindow);
  var
   i,max:integer;
   c:TUIElement;
  begin
   if (wnd<>nil) and InSubtree(TUIElement(wnd.hint.element)) then wnd.hint.element:=nil;
   if (wnd<>nil) and InSubtree(TUIElement(wnd.popup.anchorGuard)) then wnd.popup.anchorGuard:=nil;
   if wnd<>nil then
    with wnd.modal do begin
     for i:=stackSize downto 1 do
      if (stack[i]<>nil) and InSubtree(TUIElement(stack[i])) then Pop(TUIElement(stack[i]));
     if InSubtree(Root) then Pop(Root);
    end;
   if wnd<>nil then begin
    if InSubtree(TUIElement(wnd.focus.element)) then ClearFocus(wnd);
    if InSubtree(TUIElement(wnd.focus.activeWnd)) then wnd.focus.activeWnd:=nil;
   end;
   // the calling thread's mouse state; the window thread drops its own via DropRemovedMouseState
   if InSubtree(underMouse) then underMouse:=parent;
   if InSubtree(hooked) then begin
    hooked:=nil;
    clipMouse:=cmNo;
   end;
   c:=parent;
   while c<>nil do begin
    if InSubtree(c.focusedChild) then c.focusedChild:=nil;
    c:=c.parent;
   end;
   i:=0; max:=high(hotKeys);
   while i<=max do
    if InSubtree(hotKeys[i].element) then begin
     hotKeys[i]:=hotKeys[max];
     dec(max);
    end else
     inc(i);
   SetLength(hotKeys,max+1);
  end;

 procedure TUIElement.Remove;
  begin
   ASSERT(ownerScene=nil,'A scene root UI element is freed with its scene');
   RemoveIn(GetWindow); // before Detach: a detached element has no window
  end;

 procedure TUIElement.RemoveSceneRoot;
  var
   wnd:TWindow;
  begin
   ASSERT((ownerScene<>nil) and (parent=nil));
   wnd:=GetWindow; // through the scene
   ownerScene:=nil;
   RemoveIn(wnd);
  end;

 procedure TUIElement.RemoveIn(wnd:TWindow);
  var
   n:integer;
   freeNow:boolean;
  begin
   freeNow:=false;
   if wnd<>nil then wnd.LockState;
   try
    if fDeleted then exit;
    MarkDeleted;
    ForgetSubtree(wnd);
    Detach(false);
    if wnd<>nil then begin
     n:=length(wnd.deletedUI);
     SetLength(wnd.deletedUI,n+1);
     wnd.deletedUI[n]:=self;
    end else
    if SubtreeHeld then begin
     orphanLock.Enter;
     try
      n:=length(orphans);
      SetLength(orphans,n+1);
      orphans[n]:=self;
     finally
      orphanLock.Leave;
     end;
    end else
     freeNow:=true; // not in a window and not held: only the caller can reach it
   finally
    if wnd<>nil then wnd.UnlockState;
   end;
   if freeNow then Free;
  end;

 function TUIElement.Acquire:boolean;
  begin
   Atomic.Inc(holdCount);
   if fDeleted then begin
    Atomic.Dec(holdCount);
    exit(false);
   end;
   result:=true;
  end;

 procedure TUIElement.Release;
  begin
   ASSERT(holdCount>0,'UI element '+name+': Release without Acquire');
   Atomic.Dec(holdCount);
  end;

 procedure TUIElement.ScrollTo(newX,newY:integer);
  begin
   scroll.X:=newX; scroll.Y:=newY;
  end;

 procedure TUIScrollable.SetupScrollers;
  var
   i:integer;
  begin
   childrenBound.Init(0,0,0,0);
   for i:=0 to length(children)-1 do
    if children[i].flags.visible and not children[i].IsOutOfOrder then
     childrenBound.Include(children[i].GetRectInParentSpace);
   if scrollerV<>nil then begin
    scrollerV.SetRange(childrenBound.y1,childrenBound.y2);
    scrollerV.SetPageSize(clientHeight);
    scrollerV.SetStep(clientHeight/3);
   end;
   if scrollerH<>nil then begin
    scrollerH.SetRange(childrenBound.x1,childrenBound.x2);
    scrollerH.SetPageSize(clientWidth);
    scrollerH.SetStep(clientWidth/3);
   end;
  end;

 procedure TUIScrollable.ScrollTo(newX,newY:integer);
  begin
   scroll.X:=newX; scroll.Y:=newY;
   if scrollerH<>nil then scrollerH.SetValue(scroll.X);
   if scrollerV<>nil then scrollerV.SetValue(scroll.Y);
  end;

 procedure TUIScrollable.onMouseScroll(value:integer);
  begin
   if scrollerV<>nil then begin
    scrollerV.MoveRel(-scrollerV.GetStep*value/100,true);
    exit;
   end;
   inherited;
  end;

 function TUIElement.SetAnchors(anchorMode:TAnchorMode):TUIElement;
  begin
   anchors:=anchorMode;
   result:=self;
  end;

 class procedure TUIElement.SetDefault(name:String8;value:variant);
  begin
   if name[1] in ['a'..'z'] then name[1]:=UpCase(name[1]);
   SetClassAttribute('default'+name,value);
  end;

 procedure TUIElement.SetFocus;
  var
   c,old:TUIElement;
   i:integer;
   wnd:TWindow;
  begin
   if not (flags.enabled and flags.visible) then exit;
   wnd:=GetWindow;
   if wnd=nil then exit; // focus is window state: an element outside any window can't get it
   wnd.LockState;
   try
    // notify the element losing the focus
    old:=TUIElement(wnd.focus.element);
    if (old<>nil) and (old<>self) then begin
     old.onLostFocus;
     if hooked<>nil then hooked.onLostFocus;
    end;
    // remember the focused element of its window (if it's inside one)
    old:=TUIElement(wnd.focus.element);
    if old<>nil then begin
     c:=old;
     while (c.parent<>nil) and not c.IsWindow do c:=c.parent;
     if c<>old then c.focusedChild:=old; // a focused window is not its own child
    end;
    wnd.focus.element:=nil; // allows recursive calls

    // an element inside a window makes that window active
    c:=self;
    while (c.parent<>nil) and not c.IsWindow do c:=c.parent;
    if c.IsWindow then begin
     wnd.focus.activeWnd:=c;
     if self=c then begin // focusing the window itself
      if (focusedChild<>nil) and (focusedChild<>self) then begin
       focusedChild.SetFocus; exit
      end else // focus the first focusable child
       {$IFNDEF IOS}  // don't auto set focus for mobile devices
       for i:=0 to length(children)-1 do
        if children[i].flags.canHaveFocus then begin
         children[i].SetFocus;
         exit;
        end;
       {$ENDIF}
      exit;
     end
      else wnd.focus.element:=self;
    end else begin
     wnd.focus.activeWnd:=nil;
     wnd.focus.element:=self;
    end;
   finally
    wnd.UnlockState;
   end;

   // focus gained signal
   if (sendSignals=ssAll) and (name<>'') then Signal('UI\'+name+'\Focus',1);
  end;

 // The element after c in pre-order (children first), wrapping from the last one to the root
 function NextInTabOrder(c:TUIElement):TUIElement;
  var
   i:integer;
  begin
   if length(c.children)>0 then exit(c.children[0]);
   // no children: the next sibling of c or of its nearest ancestor that has one
   while c.parent<>nil do begin
    for i:=0 to high(c.parent.children)-1 do
     if c.parent.children[i]=c then exit(c.parent.children[i+1]);
    c:=c.parent;
   end;
   result:=c; // the root
  end;

 // A Tab stop: focusable, and it and its ancestors are visible and enabled
 function IsTabStop(c:TUIElement):boolean;
  begin
   result:=c.flags.canHaveFocus and c.IsEnabled and c.IsVisible;
  end;

 procedure TUIElement.SetFocusToNext;
  var
   c:TUIElement;
  begin
   // returning from the children to their parent is not a step: the parent precedes them,
   // so a focusable element with children (a table with its scrollbars) passes the focus on
   c:=self;
   repeat
    c:=NextInTabOrder(c);
   until (c=self) or IsTabStop(c);
   if c<>self then c.SetFocus;
  end;

 // reverse of SetFocusToNext: the preceding element in pre-order, wrapping at the root
 procedure TUIElement.SetFocusToPrev;
  var
   c:TUIElement;
   i,idx:integer;
  begin
   c:=self;
   repeat
    idx:=-1;
    if c.parent<>nil then
     for i:=0 to high(c.parent.children) do
      if c.parent.children[i]=c then begin
       idx:=i; break;
      end;
    if idx>0 then c:=c.parent.children[idx-1] // previous sibling: then its last descendant
     else
      if c.parent<>nil then begin
       c:=c.parent; continue; // first child: the parent precedes it
      end;
    // the last element of the subtree (from the root: wrap around to the end of the tree)
    while length(c.children)>0 do c:=c.children[high(c.children)];
   until (c=self) or IsTabStop(c);
   if c<>self then c.SetFocus;
  end;

 procedure TUIElement.SetHotKey(vKeyCode:integer;shiftstate:byte);
  var
   i:integer;
  begin
   hotKeyLock.Enter;
   try
    // Check for duplicate
    for i:=0 to high(hotKeys) do
     if (hotKeys[i].element=self) and (hotKeys[i].vKey=vKeyCode) and
        (hotKeys[i].shiftstate=shiftstate) then exit;
    i:=length(hotKeys);
    SetLength(hotKeys,i+1);
    hotKeys[i].vKey:=vKeyCode;
    hotKeys[i].shiftstate:=shiftstate;
    hotKeys[i].element:=self;
   finally
    hotKeyLock.Leave;
   end;
  end;

procedure DestroyQueuedElements(wnd:TWindow);
 var
  i,n:integer;
  e:TUIElement;
  ready:array of TUIElement;
 begin
  wnd.LockState;
  try
   i:=0;
   while i<length(wnd.deletedUI) do begin // Destroy may delete more elements: they join the queue
    e:=TUIElement(wnd.deletedUI[i]);
    if e.SubtreeHeld then begin
     inc(i); continue;
    end;
    n:=high(wnd.deletedUI);
    wnd.deletedUI[i]:=wnd.deletedUI[n];
    SetLength(wnd.deletedUI,n);
    e.Free;
   end;
  finally
   wnd.UnlockState;
  end;
  if length(orphans)=0 then exit; // unlocked peek: a missed orphan waits for the next frame
  orphanLock.Enter;
  try
   n:=0;
   SetLength(ready,length(orphans));
   for i:=high(orphans) downto 0 do
    if not orphans[i].SubtreeHeld then begin
     ready[n]:=orphans[i]; inc(n);
     orphans[i]:=orphans[high(orphans)];
     SetLength(orphans,high(orphans));
    end;
  finally
   orphanLock.Leave;
  end;
  for i:=0 to n-1 do ready[i].Free; // outside the leaf lock: Destroy sends signals
 end;

{ TLayouter }

 function TLayouter.GetItems(parent:TUIElement):TUIElements;
  var
   i,n:integer;
   item:TUIElement;
  begin
   SetLength(result,length(parent.children));
   n:=0;
   for i:=0 to high(parent.children) do begin
    item:=parent.children[i];
    if not item.flags.visible or item.IsOutOfOrder then continue;
    result[n]:=item;
    inc(n);
   end;
   SetLength(result,n);
  end;

initialization
 UIHash.Init;
 orphanLock.Init('UIOrphans',810);
 hotKeyLock.Init('UIHotKeys',810);
 TUIElement.SetClassAttribute('handleMouseIfDisabled',false);
finalization
end.

