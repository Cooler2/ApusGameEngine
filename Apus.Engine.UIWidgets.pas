// -----------------------------------------------------
// Standard widget classes
//
// Author: Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
// ------------------------------------------------------

unit Apus.Engine.UIWidgets;
interface
 uses Apus.Core, Apus.Lib, Apus.Publics, Apus.Engine.API, Apus.Engine.Types, Apus.Engine.UITypes,
  Apus.Engine.UIShapes, Apus.Engine.Window, Apus.Engine.Actions;

 {$WRITEABLECONST ON}
 {$IFDEF CPUARM} {$R-} {$ENDIF}

 const
  UI_POPUP_ORDER=$10000;
  UI_HINT_ORDER=High(integer);

  // Window defaults (writable constants, can be changed)
  wcFrameBorder:integer=5;   // window frame border width
  wcTitleHeight:integer=24;  // window title bar height

  // Window area flags
  wcLeftFrame   =  1;
  wcTopFrame    =  2;
  wcRightFrame  =  4;
  wcBottomFrame =  8;
  wcHeader      = 16; // area that can be used to drag and move the window
  wcClient      = 32; // client part of the window

 type
  // Horizontal or vertical separator bar that spans the full parent width (CreateH)
  // or height (CreateV). The element has two visual zones:
  //   outer — transparent area defined by padding (marginH, marginV);
  //   inner — colored client area, color set via style key 'inner-fill'.
  // Pass color=0 to leave the inner area transparent (spacer mode).
  // canResize: dragging the splitter resizes the neighbour before it (the nearest visible
  // sibling in children order) within its minSize/maxSize; the parent's layouter places the
  // rest (TRowLayout moves the next ones, TFlexboxLayout gives the difference to the weighted
  // ones). Works under a layouter only.
  TUISplitter=class(TUIElement)
   canResize:boolean; // true - allow resizing neighbour elements
   // Horizontal bar: spans full parent width, height is the only meaningful dimension.
   // Use .SetPaddings(marginH,marginV,marginH,marginV) for spacing around inner area.
   constructor CreateH(height:single;parent:TUIElement;color:cardinal=0;name:String8='');
   // Vertical bar: spans full parent height, width is the only meaningful dimension.
   constructor CreateV(width:single;parent:TUIElement;color:cardinal=0;name:String8='');
   procedure onMouseMove; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
  private
   vertical:boolean;  // CreateV: neighbours to the left and right
   dragStart:integer; // the mouse at the press, screen pixels
   dragSize:single;   // the size of the neighbour at the press
   function Neighbour:TUIElement; // the one to resize, nil - none
   procedure Drag(final:boolean); // final - the button is released
  end;

  // Static image or custom-rendered area. src defines what to draw:
  //   'file:name'       — load from file
  //   'tex:name'        — registered texture (TTexture.FindByName)
  //   'event:name'      — fire event to let external code draw
  //   'proc:XXXXXXXX'   — call render procedure by pointer (see SetRenderProc)
  //   ''                — nothing drawn (use as transparent container)
  // shape defaults to shapeEmpty so mouse events pass through by default.
  // Note: file/event src variants will likely move to R-05 style attributes;
  //       the proc variant (SetRenderProc) is the unique feature of this class.
  // Also serves as base class for TUIHint and TUIWindow.
  TUIImage=class(TUIScrollable)
   src:String8;
   constructor Create(width,height:single;parent:TUIElement;name:String8='';source:String8='');
   procedure SetRenderProc(proc:pointer); // shorthand for src:='proc:...'
  end;

  // Touch-screen scroll overlay: placed over another element to capture drag events and scroll it.
  // Captures mouse drag events, but passes clicks through.
  TUIScrollArea=class(TUIElement)
   fullWidth,fullHeight:single; // full content area dimensions
   direction:TUIScrollDirection;
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
   function Setup(fullW,fullH:single;dir:TUIScrollDirection):TUIScrollArea;
   procedure onMouseMove; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure onTimer; override;
  protected
   speedX,speedY:single;
   lastTime:cardinal;
   isHooked:boolean;
  end;

  // Tooltip popup. Usually created partially filled; creator or drawer may complete it.
  TUIHint=class(TUIImage)
   simpleText:String8; // plain caption text
   // Simple hint layout in canvas units, local to this window's hint.
   hintLines:Strings8;
   hintFont:cardinal;
   lineHeight,textInset:integer;
   hintRatio:single;
   active:boolean;     // active hint: may contain child elements
   created:int64;      // creation timestamp in ms
   adjusted:boolean;   // drawer may set this after adjusting hint parameters
   hiding:boolean;     // hint is currently hiding

   constructor Create(x,y:single;text:String8;parent_:TUIElement);
   destructor Destroy; override;
   procedure Hide;
   // Hint shown by ShowSimpleHint in the window, nil if none. Removing or freeing the hint
   // by any path (including with its parent) resets it, so it never dangles.
   class function Current(wnd:TWindow):TUIHint; static;
   // Remove the window's hint at once and cancel the pending one (a popup opens)
   class procedure Drop(wnd:TWindow); static;
   procedure MakeCurrent; // current in its window; the previous current hint is not freed
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure onTimer; override;
  end;

  // Read-only text element with configurable alignment.
  // autoSize lets the drawer shrink/grow the element to fit the caption text.
  TUILabel=class(TUIElement)
   align:TTextAlignment;
   autoSize:boolean; // render should adjust element size to match caption
   verticalOffset:integer; // vertical text shift (positive = up)
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
   function Setup(text:String8):TUILabel;    // left-aligned
   function Centered(text:String8):TUILabel; // centered
   function Right(text:String8):TUILabel;    // right-aligned
   procedure CaptionWidthIs(width:single);
  end;

  // Push button: fires onClick/onClickAsync once on click (not latching).
  // Use onClick for inline UI updates (runs on render thread).
  // onClickMethod is the same for a method; it runs last, after the other handlers.
  // Use onClickAsync for slow work (runs in a new thread). That thread gets the button's
  // window as its `window` context and the button as `sender`; it does not hold the
  // window lock (take window.Lock around UI changes). The button is held (Acquire) until
  // the handler returns, even if onClick deletes it.
  // A click focuses the button (Enter/Space repeat it); class attribute 'defaultCanHaveFocus'
  // overrides that for a class and its descendants.
  TUIButton=class(TUIElement)
   default:boolean;          // default button (affects rendering only)
   pressed:boolean;          // transient: true while mouse is held down
   pending:boolean;          // temporarily unavailable (ignores input)
   autoPendingTime:integer;  // ms to stay pending after click (0 = disabled)
   onClick:TProcedure;       // called inline on render thread (use for UI updates)
   onClickMethod:TObjProcedure; // onClick for a method (a plain procedure can't be one)
   onClickAsync:TProcedure;  // called in a new thread (use for slow work), see above
   onClickEvent:String8;
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
   function Setup(caption:String8):TUIButton;
   destructor Destroy; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure onMouseMove; override;
   function onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean; override;
   function onHotKey(keycode:byte;shiftstate:byte):boolean; override;
   procedure onTimer; override;
   procedure SetPressed(pr:boolean); virtual;
   procedure Click; virtual; // simulate click
   function GetStates:TElementStates; override; // + pressed
   procedure onRemoved; override;
   class function Sender:TUIButton;
   // The action changed (or was assigned): copy its state. Button: enabled and the hint -
   // its own hint (set before the action), else the action hint, else the action caption,
   // plus ' (shortcut)'. The caption of the button stays its own
   procedure ActionChanged; virtual;
  protected
   procedure DoClick; virtual;
  private
   lastPressed,pendingUntil:int64;
   lastOver:boolean; // was under mouse when onMouseMove was called last time
   fActionLink:TActionLink;
   ownHint:String8; // the hint before the action was assigned
   function GetAction:TUIAction;
   procedure SetAction(value:TUIAction);
  public
   // A click runs the action (Execute) instead of the onClick handlers, which must not be set.
   // nil - no action
   property action:TUIAction read GetAction write SetAction;
  end;

  // Button of a toolbar or a menu owner: never takes the focus, so a click leaves the keys
  // where they were (an edit box, the scene hotkeys). Otherwise the same as TUIButton.
  TUIToolButton=class(TUIButton)
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
  end;

  // Toggle button: latches in toggled state on click. With an action it doesn't latch:
  // toggled follows action.checked.
  // Radio-group behavior: if parent is TUIGroupBox, clicking untoggles
  // all sibling TUIToggleButtons (only one active at a time).
  // If parent is not TUIGroupBox, toggles independently.
  // Renders like TUIButton by default; appearance can differ per style (e.g. iOS switch).
  TUIToggleButton=class(TUIButton)
   toggled:boolean;          // persistent latch state (true = on)
   linkedToggled:PBoolean;   // optional external bool synced with toggled
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
   function Setup(caption:String8;toggled:boolean=false):TUIToggleButton;
   procedure SetToggled(v:boolean); virtual;
   class function GetSwitchIndex(parent:TUIElement):integer;
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure onMouseMove; override;
   function onHotKey(keycode:byte;shiftstate:byte):boolean; override;
   procedure SetPressed(pr:boolean); override;
   function GetStates:TElementStates; override; // + checked
   procedure ActionChanged; override; // + toggled = action.checked
  protected
   procedure DoClick; override;
  end;

  // Checkbox: a TUIToggleButton with checkbox visual rendering.
  // checked is an alias for toggled.
  TUICheckBox=class(TUIToggleButton)
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
   function Setup(caption:String8;checked:boolean=false):TUICheckBox;
  private
   function GetChecked:boolean;
   procedure SetChecked(v:boolean);
  public
   property checked:boolean read GetChecked write SetChecked;
  end;

  // Radio button: checkbox in a group (group=1); exactly one sibling is checked at a time.
  TUIRadioButton=class(TUICheckBox)
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
   function Setup(caption:String8;checked:boolean=false):TUIRadioButton;
  end;

  // Decorative frame / panel border
  TUIFrame=class(TUIElement)
   constructor Create(width,height:single;parent_:TUIElement;depth:integer=1;style_:integer=0;
    const name:String8='_UIFrame');
   procedure SetBorderWidth(w:integer); virtual;
  protected
   borderWidth:integer; // frame border width in pixels
  end;

  TPopupFocusOnClose=(pfcLeave,pfcClear,pfcRestore);

  // One popup per window. Subclasses choose how to dismiss their contents.
  TUIPopup=class(TUIFrame)
   constructor Create(width,height:single;parent:TUIElement;const name:String8;depth:integer=0);
   destructor Destroy; override;
   procedure onRemoved; override;
   function ContainsElement(element:TUIElement):boolean; virtual; // the popup and what it shows (a menu: its open submenus)
   function IsAnchorTarget(target:TUIElement):boolean;
   // While the popup is open only its own content shows hints: not the anchor, not a menu bar
   function AllowsHint(element:TUIElement):boolean; virtual;
   function HandleFocusedKey(focused:TUIElement;keycode:byte;pressed:boolean;shiftstate:byte):boolean; virtual;
   function ConsumesSceneButtons:boolean; virtual;
   class function Current(wnd:TWindow):TUIPopup; static;
   class function TakeAnchorGuard(anchor:TUIElement):boolean; static;
  protected
   procedure DismissPopup; virtual; abstract;
   procedure OutsidePress(target:TUIElement); virtual;
   function RegisterPopup(root,anchor:TUIElement):boolean;
   procedure UnregisterPopup;
   procedure PlacePopup(root:TUIElement;x,y,aboveY:single);
   procedure SavePopupFocus(wnd:TWindow);
   procedure EndPopup(focusMode:TPopupFocusOnClose);
  private
   popupWindow:TWindow;
   popupAnchor:TUIElement;
   previousFocus:TUIElement;
  end;

  // Basic window: moveable and optionally resizeable.
  // A window with a 'background-image' style (or an explicit dragRegion) is "skinned":
  //   - the drawer paints only the image (no header/frame/caption)
  //   - GetAreaType uses dragRegion for hit-testing instead of the standard frame logic
  //     (nil = the whole window is the drag area)
  // See SetupSkinnedWindow in Apus.Engine.Tools.
  TUIWindow=class(TUIImage)
   header:integer;          // title bar height
   autoBringToFront:boolean; // bring to front on click (self or any child)
   moveable:boolean;        // user can drag to move
   resizeable:boolean;      // user can drag edges to resize
   minW,minH,maxW,maxH:integer; // size constraints for resizeable windows
   dragRegion:TUIShape;     // skinned mode: drag area shape (nil = whole window)

   constructor Create(innerWidth,innerHeight:single;sizeable:boolean;parent_:TUIElement;wndName:String8='';wndCaption:String8='');
   destructor Destroy; override;

   // Returns area flags (wcXxx) and cursor for the given screen point.
   function GetAreaType(x,y:integer;out cur:NativeInt):integer; virtual;
   function IsSkinned:boolean; // true if the window is drawn from a 'background-image' (or has a dragRegion)

   procedure onMouseMove; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure onLostFocus; override;
   procedure Resize(newWidth,newHeight:single); override;
   class function IsWindow:boolean; override;

   // Make the window the frame of its OS window (the app-drawn frame, see TGameSettings.frame).
   // The window fills its parent and has no paddings; the top 'header' units of its own area
   // (wcTitleHeight, UI units after binding) drag the OS window, opaque children there work as
   // the client area. Moving and resizing are left to the OS, minW..maxH limit the OS window
   // (no limits after binding). The drawer paints only the body: the caption row, its buttons
   // and the reaction to TWindow.CustomFrameShown are up to the app
   procedure BindToWindow;
  private
   bound:boolean;
   hooked:boolean;
   area:integer;   // area type under cursor (wcXxx flags)
   function FrameHitTest(x,y:integer):TWindowArea;
   procedure FrameSizeLimits(out minSize,maxSize:TSize);
  public
   property boundToWindow:boolean read bound; // BindToWindow was called
  end;

  // Single-line text input. Supports Unicode, mouse selection, password masking,
  // auto-complete (completion), placeholder (defaultText), and horizontal scroll.
  TUIEditBox=class(TUIElement)
   realText:String32; // real text value of the edit box
   completion:String32; // grayed tail of the text, Enter makes it realText (see HasCompletion). Any change of the text drops it: onChange is the place to set a new one
   defaultText:String32; // grayed background text, displayed if realText is empty
   cursorPos:integer;     // caret position in String32 (0..length, 0-based)
   maxLength:integer;      // max allowed length
   password:boolean;    // if true, all characters are displayed as '*'
   selStart,selCount:integer; //
   cursorTimer:int64;  // time offset for cursor blinking
   needPos:integer;    // mouse x for the drawer to turn into the caret (-1 - none), then it calls MouseCaretPlaced
   needAnchor:integer; // mouse x of the press for the drawer to turn into the selection anchor (-1 - none)
   msSelect:boolean;   // mouse selection mode is ON
   // Getting the focus selects the whole text (default): Tab, SetFocus, a click without a drag;
   // a drag from it still selects a part. Off: the caret goes to the click point or the text end
   selectOnFocus:boolean;
   protection:byte;    // xor all characters with this value
   offset:integer;     // shift text right by this number of pixels
   onChange:TObjProcedure; // the user changed the text (assigning realText/text doesn't call it)
   onEnter:TObjProcedure;  // Enter with no modifiers: consumes the key (a completion takes Enter first)

   constructor Create(width,height:single;parent_:TUIElement;name:String8='');
   procedure onChar(ch:char;scancode:byte); override;
   procedure onUniChar(ch:Char32;scancode:byte); override;
   function onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure onMouseMove; override;

   procedure SetFocus; override;
   procedure onLostFocus; override;
   procedure SelectAll; virtual;
   // For the drawer: needAnchor and needPos turned into caret positions (-1 - was not pending)
   procedure MouseCaretPlaced(anchor,caret:integer);
   // For the drawer, every frame: a mouse selection with the pointer beyond a side of the box
   // (side: -1 - the text start, 1 - the end, 0 - inside) scrolls the text that way, faster
   // the farther the pointer is. Returns the scroll step for this frame in pixels (<0 - to the
   // start); the drawer puts the caret at the last visible char of that side itself
   function DragScroll(out side:integer):single;
   // The completion is in force: it continues the text (letter case aside), the caret is at the end, nothing is selected
   function HasCompletion:boolean;
  private
   savedText:String32;
   lastClickTime:int64;
   msSelStart:integer; // mouse selection anchor (0-based), -1 if not set
   focusClick:boolean; // the button is held after a press that gave the focus (with selectOnFocus)
   dragTime:int64;     // the last DragScroll of this drag (0 - none yet)
   procedure AdjustState;
   function MouseX:integer;
   procedure TextChanged(const oldText:String32);
   function GetText:String8;
   procedure SetText(s:String8);
  public
   property text:String8 read GetText write SetText;  // Current value in UTF-8 encoding
  end;

  // Horizontal or vertical scrollbar with configurable range, page size, and step.
  // Link to a TUIScrollable element via Link() to control its scroll position.
  // Supports smooth animation and optional auto-hide when content fits.
  TUIScrollBar=class(TUIElement)
  private
   rValue:TAnimatedValue;
   sliderRect:TRect;
   function GetValue:single;
   procedure SetValue(v:single);
   function GetAnimating:boolean;
   procedure SetPageSize(pageSize:single);
   function GetStep:single;
   procedure CheckAutoHide; 
  public
   horizontal:boolean; // orientation
   isInteger:boolean; // should value be always integer
   min,max:single; // range
   pagesize:single; // slider size (within range)
   step:single; // add/subtract this amount with mouse scroll or similar events
   sliderUnder:boolean; // mouse is over slider
   sliderStart,sliderEnd:single; // relative position of slider (in 0..1 range)
   autoHide:boolean; // hide if pagesize>=range
   constructor Create(width,height:single;parent_:TUIElement;barName:String8=''); overload; // orientation from size ratio (fragile, prefer CreateH/CreateV)
   constructor CreateH(width,height:single;parent_:TUIElement;barName:String8=''); // explicit horizontal
   constructor CreateV(width,height:single;parent_:TUIElement;barName:String8=''); // explicit vertical
   function GetScroller:IScroller;
   function SetRange(newMin,newMax,newPageSize:single):TUIScrollBar;
   procedure MoveTo(val:single;smooth:boolean=false); virtual;
   procedure MoveRel(delta:single;smooth:boolean=false); virtual;
   procedure Link(elem:TUIScrollable); virtual; // link to a scrollable element
   procedure UseButtons(lessBtn,moreBtn:String8); // TODO: implement: scroll on lessBtn/moreBtn press signals; empty now
   procedure CalcSliderPos(minSize:single=0.5); // minSize <2 - share of bar thickness, >=2 - pixels
   procedure onTimer; override;

   procedure onMouseMove; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure onMouseScroll(value:integer); override;
   procedure onLostFocus; override;
   property value:single read GetValue write SetValue;
   property isAnimating:boolean read GetAnimating;
  protected
   linkedControl:TUIScrollable;
   delta:integer; // cursor offset from slider start (when hooked)
   moving:boolean;
   scroller:TObject;
  end;

  TUISlider=class;
  TUISliderEvent=procedure(sender:TUISlider) of object;

  // Value slider: drag the knob along a horizontal track to pick a value in min..max.
  // scale maps the track: Linear, Log (0<min<max, else works as Linear) or Cubic (any signs,
  // finer near zero).
  // step>0 - the result is a multiple of step counted from min (for Log/Cubic too, e.g. step 1
  // for integer variables); step=0 - Linear is continuous, Log/Cubic round to 3 significant digits.
  // value set by code is not clamped: a value outside the range pins the knob to the end and
  // stays as it is until the user moves the slider.
  // Mouse: press on the knob or on the track (the knob jumps there) and drag;
  // Shift while dragging - 10x finer. Keys (focused): Left/Right - one step (step, else 1% of
  // the track), Home/End - min/max. The mouse wheel is left to the parent (a scrolled list).
  TUISlider=class(TUIElement)
   min,max:single;
   step:single;
   scale:TVarScale;
   knobWidth:single; // in element units, the drawer sets it from its style; the track ends are knobWidth/2 inside
   onChanging:TUISliderEvent; // each new value during the interaction (drag, key)
   onChange:TUISliderEvent;   // the interaction ended (release, key) with a value other than at its start
   constructor Create(width,height:single;parent:TUIElement;name:String8='');
   function Setup(minValue,maxValue:single;stepValue:single=0;
     scaleValue:TVarScale=TVarScale.Linear):TUISlider;
   function ValueToPos(v:single):single; // 0..1 along the track, clamped
   function PosToValue(pos:single):single; // with step/rounding applied, within min..max
   function IsDragging:boolean;
   procedure onMouseMove; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
   function onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean; override;
   procedure onLostFocus; override;
   function GetStates:TElementStates; override; // + pressed while dragging
  private
   fValue:single;
   startValue:single; // at the start of the interaction
   dragPos:single;    // knob position 0..1 while dragging (not stepped)
   grabOffset:single; // cursor - knob center at the press, screen pixels
   lastMouseX:integer;
   procedure SetValue(v:single);
   procedure UserSet(v:single;final:boolean); // onChanging and, if final, onChange
   procedure EndDrag;
   procedure TrackSpan(out x0,len:single); // the knob center range on screen
   function UsesLog:boolean;
  public
   property value:single read fValue write SetValue; // no events
  end;

  // Scrollable list of text items with single selection.
  // Each item may carry a tag (cardinal) and a per-item hint string.
  // Supports hover highlight and optional auto-select on hover.
  TUIListBox=class(TUIScrollable)
   lines:Strings8;
   tags:array of cardinal;
   hints:Strings8; // each element may have its own hint
   lineHeight:single; // in self CS
   selectedLine:integer; // index of selected line (or -1)
   hoverLine:integer; // index of line under mouse (or -1)
   autoSelectMode:boolean; // when true, hover line is automatically selected
   bgColor,bgHoverColor,bgSelColor,textColor,hoverTextColor,selTextColor:cardinal; // clDefault uses the style
   constructor Create(width,height:single;parent:TUIElement;listName:String8='';lHeight:single=0);
   destructor Destroy; override;
   procedure AddLine(line:String8;tag:cardinal=0;hint:String8=''); virtual;
   procedure SetLine(index:integer;line:String8;tag:cardinal=0;hint:String8=''); virtual;
   procedure ClearLines;
   procedure SetLines(newLines:Strings8); virtual;
   procedure SelectLine(line:integer); virtual;
   procedure onMouseMove; override;
   procedure onMouseButtons(button:byte;state:boolean); override;
   procedure SetupScrollers; override; // recompute range from line count, not children bound
   procedure UpdateScroller;
  end;

  TUIComboBox=class;
  TUIComboPopup=class(TUIPopup)
   destructor Destroy; override;
   procedure onRemoved; override;
  protected
   procedure DismissPopup; override;
   procedure OutsidePress(target:TUIElement); override;
  private
   combo:TUIComboBox;
   procedure ForgetCombo;
  end;

  // Drop-down selector: visually a button, opens a popup TUIListBox on click.
  // Tracks current item by index (curItem), tag (curTag), and text (text property).
  TUIComboBox=class(TUIButton)
   items,hints:Strings8;
   tags:IntArray;
   defaultText:String8;
   fCurItem,fCurTag:integer;
   // pop up elements
   frame:TUIComboPopup;
   popup:TUIListBox;
   maxlines:integer; // max lines to show without scrolling
   constructor Create(width,height:single;parent_:TUIElement;name:String8='';list:Strings8=nil);
   destructor Destroy; override;
   procedure AddItem(item:String8;tag:cardinal=0;hint:String8=''); virtual;
   procedure SetItem(index:integer;item:String8;tag:cardinal=0;hint:String8=''); virtual;
   procedure ClearItems;
   procedure onDropDown; virtual; // toggle: open if closed, close (no commit) if open
   procedure OpenPopup; virtual;
   procedure ClosePopup(commit:boolean); virtual; // commit=true applies the hovered/selected line
   procedure onMouseButtons(button:byte;state:boolean); override;
   function onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean; override;
   procedure onTimer; override; // safety net: close when focus leaves the combo+popup
   procedure SetCurItem(item:integer); virtual;
   procedure SetCurItemByText(value:String8); virtual;
   procedure SetCurItemByTag(tag:integer); virtual;
  protected
   function GetText:String8;
   procedure NotifySelect; // emit ONSELECT signals for the current item
   procedure EnsureHoverVisible; // scroll the open popup so hoverLine is visible
  public
   property curItem:integer read fCurItem write SetCurItem;
   property curTag:integer read fCurTag write SetCurItemByTag;
   property text:String8 read GetText;
  end;

implementation
 uses SysUtils, Types, Apus.Utils, Apus.EventMan, Apus.Geom2D, Apus.Engine.Clipboard,
  Apus.Strings, Apus.Threads, Apus.Engine.Keys, Apus.Engine.UIRender, Apus.Engine.UI;

 type
  TScrollBarInterface=class(TInterfacedObject, IScroller)
   owner:TUIScrollBar;
   constructor Create(owner:TUIScrollbar);
   function GetElement:TUIElement;
   procedure SetRange(min,max:single);
   procedure SetValue(v:single);
   procedure SetStep(step:single);
   procedure SetPageSize(pageSize:single);
   procedure MoveRel(delta:single;smooth:boolean);
   function GetValue:single;
   function GetStep:single;
   function GetPageSize:single;
  end;

{ TUISpacer }

 constructor TUISplitter.CreateH(height:single;parent:TUIElement;color:cardinal;name:String8);
  begin
   inherited Create(FILL_PARENT,height,parent,name);
   if color<>0 then
    style.SetAttr('inner-fill','$'+IntToHex(color,8));
  end;

 constructor TUISplitter.CreateV(width:single;parent:TUIElement;color:cardinal;name:String8);
  begin
   inherited Create(width,FILL_PARENT,parent,name);
   vertical:=true;
   if color<>0 then
    style.SetAttr('inner-fill','$'+IntToHex(color,8));
  end;

 function TUISplitter.Neighbour:TUIElement;
  var
   c:TUIElement;
  begin
   result:=nil;
   if not canResize or (parent=nil) or (parent.layout=nil) then exit;
   for c in parent.children do begin
    if c=self then exit;
    if c.flags.visible and not c.IsOutOfOrder then result:=c;
   end;
   result:=nil;
  end;

 procedure TUISplitter.Drag(final:boolean);
  var
   n:TUIElement;
   v,lo,hi:single;
  begin
   n:=Neighbour;
   if n=nil then exit;
   if vertical then begin
    v:=curMouseX-dragStart; lo:=n.minSize.x; hi:=n.maxSize.x;
   end else begin
    v:=curMouseY-dragStart; lo:=n.minSize.y; hi:=n.maxSize.y;
   end;
   v:=dragSize+v/n.globalScale;
   if (hi>0) and (v>hi) then v:=hi;
   v:=Apus.Core.Max(v,Apus.Core.Max(lo,0.0));
   if vertical then n.Resize(v,-1) else n.Resize(-1,v);
   if n.name<>'' then Signal('UI\'+n.name+'\Resize',ord(final));
  end;

 procedure TUISplitter.onMouseMove;
  begin
   inherited;
   if Neighbour<>nil then
    if vertical then cursor:=CursorID.ResizeW else cursor:=CursorID.ResizeH;
   if hooked=self then Drag(false);
  end;

 procedure TUISplitter.onMouseButtons(button:byte;state:boolean);
  var
   n:TUIElement;
  begin
   inherited;
   if button<>1 then exit;
   if state then begin
    n:=Neighbour;
    if n=nil then exit;
    if vertical then begin dragStart:=curMouseX; dragSize:=n.size.x; end
     else begin dragStart:=curMouseY; dragSize:=n.size.y; end;
    hooked:=self;
   end else
    if hooked=self then begin
     Drag(true); // the mouse may have moved since the last frame
     hooked:=nil;
    end;
  end;

 { TUIimage }

 constructor TUIImage.Create(width,height:single;parent:TUIElement;name:String8;source:String8);
  begin
   inherited Create(width,height,parent,name);
   src:=source;
   shape:=shapeEmpty;
  end;

 procedure TUIImage.SetRenderProc(proc:pointer);
  begin
   src:='proc:'+Conv.ToHex(UIntPtr(proc));
  end;

 { onClickAsync }

 type
  // launch data of an async click handler, owned by its thread
  TAsyncClick=record
   proc:TProcedure;
   wnd:TWindow; // the element's window, acquired; nil if the element is not in a window
   sender:TUIElement; // acquired
  end;
  PAsyncClick=^TAsyncClick;

 function AsyncClickThread(ctx:TThreadContext):UIntPtr;
  var
   p:PAsyncClick;
  begin
   result:=0;
   p:=ctx.Parameter;
   try
    window:=p.wnd; // the clicked element's window, not the one of the dispatching thread
    TUIElement.sender:=p.sender;
    p.proc;
   finally
    window:=nil;
    p.sender.Release;
    if p.wnd<>nil then p.wnd.Release;
    Dispose(p);
   end;
  end;

 // Capture the element and its window for an async click handler. Called before the
 // inline handlers, which may delete the element. The click may be dispatched by any
 // thread (Click from a worker) and the element may belong to another window, so the
 // context comes from the element itself. Nil: nothing to run.
 function PrepareAsyncClick(element:TUIElement;proc:TProcedure):PAsyncClick;
  var
   wnd:TWindow;
   held:boolean;
  begin
   result:=nil;
   if not Assigned(proc) then exit;
   wnd:=element.GetWindow;
   if wnd<>nil then begin
    if not wnd.Acquire then exit; // the window is closing: drop the click
    wnd.LockState; // deleted elements are freed under it: Acquire must not race with that
    try
     held:=element.Acquire;
    finally
     wnd.UnlockState;
    end;
    if not held then begin
     wnd.Release;
     exit;
    end;
   end else
    if not element.Acquire then exit;
   New(result);
   result.proc:=proc;
   result.wnd:=wnd;
   result.sender:=element;
  end;

 procedure StartAsyncClick(p:PAsyncClick);
  begin
   if p<>nil then
    Thread.Start('UIClick:'+String8(p.sender.name),@AsyncClickThread,p);
  end;

 { TUIButton }

 procedure TUIButton.Click;
  begin
   onMouseButtons(1,true);
   onMouseButtons(1,false);
  end;

 constructor TUIButton.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
   shape:=shapeFull;
   flags.canHaveFocus:=GetClassAttribute('defaultCanHaveFocus',true);
   sendSignals:=ssMajor;
  end;

 function TUIButton.Setup(caption:String8):TUIButton;
  begin
   self.caption:=caption;
   result:=self;
  end;

type
 // The link of a button to its action
 TButtonActionLink=class(TActionLink)
  button:TUIButton;
  procedure Changed; override;
 end;

 procedure TButtonActionLink.Changed;
  begin
   if button<>nil then button.ActionChanged;
  end;

 destructor TUIButton.Destroy;
  begin
   FreeAndNil(fActionLink); // a direct Free skips onRemoved
   inherited;
  end;

 // The scene frees its actions before the elements leave the window queue: release the link now
 procedure TUIButton.onRemoved;
  begin
   FreeAndNil(fActionLink);
   inherited;
  end;

 function TUIButton.GetAction:TUIAction;
  begin
   if fActionLink<>nil then result:=fActionLink.action
    else result:=nil;
  end;

 procedure TUIButton.SetAction(value:TUIAction);
  var
   link:TButtonActionLink;
  begin
   if value=GetAction then exit;
   if fActionLink<>nil then begin
    FreeAndNil(fActionLink);
    hint:=ownHint;
   end;
   if value=nil then exit;
   ASSERT(not Assigned(onClick) and not Assigned(onClickMethod) and not Assigned(onClickAsync) and
     (onClickEvent=''),'Button '+name+': an action and a click handler at once');
   ownHint:=hint;
   link:=TButtonActionLink.Create(value);
   link.button:=self;
   fActionLink:=link;
   ActionChanged;
  end;

 procedure TUIButton.ActionChanged;
  var
   a:TUIAction;
   st,cut:String8;
  begin
   a:=GetAction;
   if a=nil then exit;
   flags.enabled:=a.enabled;
   st:=ownHint;
   if st='' then st:=a.hint;
   if st='' then st:=MenuCaptionText(a.caption);
   cut:=a.ShortcutText;
   if (st<>'') and (cut<>'') then st:=st+' ('+cut+')';
   hint:=st;
  end;

 procedure TUIButton.DoClick;
  var
   async:PAsyncClick;
   a:TUIAction;
  begin
   TUIElement.sender:=self;
   if pending then exit;
   if (sendSignals<>ssNone) and (CoreTime.Ticks>lastPressed+50) then begin
    a:=GetAction;
    if a<>nil then begin
     Signal('UI\'+name+'\OnClick',byte(pressed));
     Signal('UI\Button\Click\'+name,TTag(self));
     lastPressed:=CoreTime.Ticks;
     a.Execute; // it may delete the button
     exit;
    end;
    async:=PrepareAsyncClick(self,onClickAsync); // before the handlers: they may delete the button
    Signal('UI\'+name+'\OnClick',byte(pressed));
    Signal('UI\Button\Click\'+name,TTag(self));
    if Assigned(onClick) then onClick;
    StartAsyncClick(async);
    if onClickEvent<>'' then Signal(onClickEvent,TTag(self));
    lastPressed:=CoreTime.Ticks;
    if Assigned(onClickMethod) then onClickMethod;
   end;
  end;

 function TUIButton.onHotKey(keycode,shiftstate:byte):boolean;
  begin
   result:=false;
   if not flags.enabled then exit;
   SetPressed(true);
   DoClick;
   SetPressed(false);
   timer:=150;
   result:=true;
  end;

 function TUIButton.onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean;
  begin
   result:=inherited onKey(keycode,pressed,shiftstate);
   if pressed and (TKey(keycode) in [TKey.Enter,TKey.Space]) then begin // Enter
    onHotKey(keycode,shiftstate);
    result:=false;
   end;
  end;

 procedure TUIButton.onMouseButtons(button:byte;state:boolean);
  begin
   if not flags.enabled then begin
    Signal('UI\'+name+'\ClickDisabled',button);
    exit;
   end;
   if button=1 then begin
    if not pressed and state then SetPressed(true);
    if pressed and not state then begin
     DoClick;
     SetPressed(false);
    end;
   end;
   inherited;
  end;

 procedure TUIButton.onMouseMove;
  begin
   inherited;
   if not lastover and (undermouse=self) then
    Signal('UI\Button\Over\'+name);
   if lastover and (undermouse<>self) then
    Signal('UI\Button\Out\'+name);
   if pressed and (underMouse<>self) then
    SetPressed(false);
   lastover:=undermouse=self;
  end;

 function TUIButton.GetStates:TElementStates;
  begin
   result:=inherited;
   if pressed then include(result,TElementState.Pressed);
  end;

 procedure TUIButton.onTimer;
  begin
   SetPressed(false);
  end;

 class function TUIButton.Sender:TUIButton;
  begin
   result:=TUIElement.sender as TUIButton;
  end;

 procedure TUIButton.SetPressed(pr:boolean);
  begin
   pressed:=pr;
   if sendSignals<>ssNone then begin
    if pr then Signal('UI\Button\Down\'+name,UIntPtr(self))
          else Signal('UI\Button\Up\'+name,UIntPtr(self));
   end;
  end;

{ TUIToolButton }

 constructor TUIToolButton.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
   flags.canHaveFocus:=GetClassAttribute('defaultCanHaveFocus',false);
  end;

{ TUIToggleButton }

 constructor TUIToggleButton.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
  end;

 function TUIToggleButton.Setup(caption:String8;toggled:boolean):TUIToggleButton;
  begin
   self.caption:=caption;
   SetToggled(toggled);
   result:=self;
  end;

 procedure TUIToggleButton.SetToggled(v:boolean);
  begin
   toggled:=v;
   // NB: do NOT mirror into `pressed` — rendering reads `toggled`/`checked`
   // (GetStates, DrawUICheckbox), and TUIButton.onMouseMove clears `pressed` on
   // mouse-out, which would silently untoggle this element (via SetPressed override).
   if linkedToggled<>nil then linkedToggled^:=toggled;
   if sendSignals<>ssNone then begin
    Signal('UI\Button\Toggle\'+name,UIntPtr(self));
    Signal('UI\'+name+'\Toggle');
   end;
  end;

 function TUIToggleButton.GetStates:TElementStates;
  begin
   result:=inherited;
   if toggled then include(result,TElementState.Checked);
  end;

 procedure TUIToggleButton.ActionChanged;
  var
   a:TUIAction;
  begin
   inherited;
   a:=GetAction;
   if (a<>nil) and (toggled<>a.checked) then SetToggled(a.checked);
  end;

 procedure TUIToggleButton.SetPressed(pr:boolean);
  begin
   SetToggled(pr);
  end;

 procedure TUIToggleButton.DoClick;
  var
   list:TUIElements;
   c:TUIElement;
   async:PAsyncClick;
   a:TUIAction;
  begin
   TUIElement.sender:=self;
   a:=GetAction;
   if a<>nil then begin // no latch: toggled follows action.checked
    if sendSignals<>ssNone then begin
     Signal('UI\'+name+'\OnClick',byte(toggled));
     Signal('UI\Button\Down\'+name,TTag(self));
    end;
    a.Execute; // it may delete the button
    exit;
   end;
   if parent is TUIGroupBox then begin
    // radio group: untoggle all siblings, activate self (a snapshot: toggle signals run handlers)
    list:=parent.children;
    for c in list do
     if (c is TUIToggleButton) and (c<>self) then
      TUIToggleButton(c).SetToggled(false);
    SetToggled(true);
   end else
    SetToggled(not toggled);
   if sendSignals<>ssNone then begin
    async:=PrepareAsyncClick(self,onClickAsync); // before the handlers: they may delete the button
    Signal('UI\'+name+'\OnClick',byte(toggled));
    Signal('UI\Button\Down\'+name,TTag(self));
    if Assigned(onClick) then onClick;
    StartAsyncClick(async);
    if onClickEvent<>'' then Signal(onClickEvent,TTag(self));
    if Assigned(onClickMethod) then onClickMethod;
   end;
  end;

 procedure TUIToggleButton.onMouseButtons(button:byte;state:boolean);
  begin
   if not flags.enabled then begin
    Signal('UI\'+name+'\ClickDisabled',button);
    exit;
   end;
   if (button=1) and state then DoClick; // fire on mouse DOWN
   // don't call TUIButton.onMouseButtons (push logic)
  end;

 procedure TUIToggleButton.onMouseMove;
  begin
   inherited;
  end;

 function TUIToggleButton.onHotKey(keycode,shiftstate:byte):boolean;
  begin
   result:=false;
   if not flags.enabled then exit;
   // in a group box, don't click if already toggled (would have no effect)
   if toggled and (parent is TUIGroupBox) then exit;
   DoClick;
   result:=true;
  end;

 class function TUIToggleButton.GetSwitchIndex(parent:TUIElement):integer;
  var
   e:TUIElement;
  begin
   result:=-1;
   for e in parent.children do
    if e is TUIToggleButton then begin
     inc(result);
     if TUIToggleButton(e).toggled then exit;
    end;
   result:=-1;
  end;

{ TUICheckBox }

 constructor TUICheckBox.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
  end;

 function TUICheckBox.Setup(caption:String8;checked:boolean):TUICheckBox;
  begin
   self.caption:=caption;
   SetToggled(checked);
   result:=self;
  end;

 function TUICheckBox.GetChecked:boolean;
  begin
   result:=toggled;
  end;

 procedure TUICheckBox.SetChecked(v:boolean);
  begin
   SetToggled(v);
  end;

{ TUIRadioButton }

 constructor TUIRadioButton.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
   // radio behavior is implicit when parent is TUIGroupBox
  end;

 function TUIRadioButton.Setup(caption:String8;checked:boolean):TUIRadioButton;
  begin
   self.caption:=caption;
   if checked then SetToggled(true);
   result:=self;
  end;

{ TUILabel }

 procedure TUILabel.CaptionWidthIs(width:single);
  var
   oldW,dW:single;
  begin
   width:=width/globalScale;
   oldW:=size.x;
   ResizeClient(width,clientHeight);
   dW:=size.x-oldW;
   case align of
    taCenter: position.x:=position.x+dW/2;
    taRight: position.x:=position.x+dW;
   end;
  end;

constructor TUILabel.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
   shape:=shapeFull;
   align:=taLeft;
   sendSignals:=ssMajor;
   verticalOffset:=0;
  end;

function TUILabel.Setup(text:String8):TUILabel;
  begin
   caption:=text;
   align:=taLeft;
   result:=self;
  end;

function TUILabel.Centered(text:String8):TUILabel;
  begin
   caption:=text;
   align:=taCenter;
   result:=self;
  end;

function TUILabel.Right(text:String8):TUILabel;
  begin
   caption:=text;
   align:=taRight;
   result:=self;
  end;


{ TUIWindow }

 constructor TUIWindow.Create(innerWidth,innerHeight:single;sizeable:boolean;parent_:TUIElement;wndName:String8='';wndCaption:String8='');
  var
   deltaX,deltaY:integer;
  begin
   resizeable:=sizeable;
   if resizeable then begin
    deltaX:=wcFrameBorder; deltay:=wcFrameBorder;
   end else begin
    deltaX:=2; deltay:=2;
   end;
   inherited Create(innerWidth+deltaX*2,innerHeight+deltay+wcTitleHeight,parent_,wndName);
   padding.Left:=deltaX; padding.Top:=wcTitleHeight;
   padding.Right:=deltaX; padding.Bottom:=deltaY;

   shape:=shapeFull;
   caption:=wndCaption;
   header:=round(Dp(wcTitleHeight));
   autoBringToFront:=true;
   flags.canhavefocus:=false;
   moveable:=true;
   minW:=32; minH:=32;
   maxW:=1600; maxH:=1200;
   style.SetAttr('fill','$FFBCB8B0');
   area:=0;
   order:=100; // above other elements.
  end;

 destructor TUIWindow.Destroy;
  var
   wnd:TWindow;
  begin
   if bound then begin
    wnd:=GetWindow;
    if wnd<>nil then begin
     wnd.LockState;
     try
      if TMethod(wnd.frameHitTest).Data=pointer(self) then wnd.frameHitTest:=nil;
      if TMethod(wnd.sizeLimits).Data=pointer(self) then wnd.sizeLimits:=nil;
     finally
      wnd.UnlockState;
     end;
    end;
   end;
   if (dragRegion<>nil) and not dragRegion.persistent then dragRegion.Free;
   inherited;
  end;

 procedure TUIWindow.BindToWindow;
  var
   wnd:TWindow;
  begin
   wnd:=GetWindow;
   ASSERT((wnd<>nil) and (parent<>nil),'BindToWindow: window '+name+' is not in a scene');
   if (wnd=nil) or (parent=nil) then exit;
   SetPaddings(0,0,0,0);
   SetPos(0,0,pivotTopLeft);
   maxW:=0; maxH:=0;
   Resize(parent.clientWidth,parent.clientHeight);
   SetAnchors(0,0,1,1);
   header:=wcTitleHeight;
   wnd.LockState;
   try
    wnd.frameHitTest:=FrameHitTest;
    wnd.sizeLimits:=FrameSizeLimits;
   finally
    wnd.UnlockState;
   end;
   bound:=true;
  end;

 // Caption: own area of the window in the top 'header' units. Children are the client area,
 // except transparent ones (shapeEmpty): a caption row container lets the caption through
 function TUIWindow.FrameHitTest(x,y:integer):TWindowArea;
  var
   c:TUIElement;
   r:TRect;
  begin
   result:=TWindowArea.Client;
   if not moveable then exit;
   FindElementAt(x,y,c);
   if c<>self then exit;
   r:=GetPosOnScreen;
   if (y-r.Top)<header*globalScale then result:=TWindowArea.Caption;
  end;

 procedure TUIWindow.FrameSizeLimits(out minSize,maxSize:TSize);
  var
   s:single;
  begin
   s:=globalScale; // canvas units per unit of the window size
   minSize.cx:=round(minW*s); minSize.cy:=round(minH*s);
   maxSize.cx:=round(maxW*s); maxSize.cy:=round(maxH*s);
  end;

 function TUIWindow.GetAreaType(x,y:integer;out cur:NativeInt):integer;
  const
   CORNER_LENGTH=18; // units along each frame edge that resize both axes
  var
   c:byte;
   r:TRect;
   border,corner,xSide,ySide:integer;
  function Edge(pos,extent,band,lowSide,highSide:integer):integer;
   begin
    if pos<band then exit(lowSide);
    if pos>=extent-band then exit(highSide);
    result:=0;
   end;
  begin
   result:=0; cur:=CursorID.Default;
   r:=GetPosOnScreen;
   if (x<r.left) or (y<r.top) or (x>=r.Right) or (y>=r.Bottom) then exit;
   dec(x,r.Left);
   dec(y,r.Top);
   // skinned mode: use dragRegion for hit-testing
   if IsSkinned then begin
    if moveable then result:=wcHeader else result:=wcClient;
    if (dragRegion<>nil) and not dragRegion.IsOpaque(x/r.Width,y/r.Height) then
     result:=wcClient;
    exit;
   end;
   if resizeable then begin
    border:=round(wcFrameBorder*globalScale);
    corner:=round(CORNER_LENGTH*globalScale);
    xSide:=Edge(x,r.Width,border,wcLeftFrame,wcRightFrame);
    ySide:=Edge(y,r.Height,border,wcTopFrame,wcBottomFrame);
    // A corner extends along either frame edge, leaving the client and caption usable.
    if (xSide=0) and (ySide<>0) then
     xSide:=Edge(x,r.Width,Apus.Core.Min(corner,r.Width div 2),wcLeftFrame,wcRightFrame)
    else if (ySide=0) and (xSide<>0) then
     ySide:=Edge(y,r.Height,Apus.Core.Min(corner,r.Height div 2),wcTopFrame,wcBottomFrame);
    result:=xSide or ySide;
   end;
   if (result=0) and (y<header) then result:=wcHeader;
   if result=0 then inc(result,wcClient);

   c:=0;
   if result and (wcLeftFrame+wcRightFrame)>0 then inc(c);
   if result and (wcTopFrame+wcBottomFrame)>0 then inc(c,2);
   case c of
    1:cur:=CursorID.ResizeW;
    2:cur:=CursorID.ResizeH;
    3:if result and (wcLeftFrame+wcTopFrame) in [wcLeftFrame+wcTopFrame,0] then
       cur:=CursorID.ResizeNWSE // top-left or bottom-right corner
      else
       cur:=CursorID.ResizeNESW;
   end;
  end;

 function TUIWindow.IsSkinned:boolean;
  begin
   result:=(dragRegion<>nil) or (GetStyleValue('background-image')<>'');
  end;

 procedure TUIWindow.onLostFocus;
  begin
   if Apus.Engine.UITypes.hooked=self then Apus.Engine.UITypes.hooked:=nil;
   hooked:=false;
  end;

 procedure TUIWindow.onMouseButtons(button:byte;state:boolean);
  var
   pnt:TPoint;
  begin
   inherited;
   if bound then exit; // the OS moves and resizes the window
   if (button=1) and state and not hooked then
    area:=GetAreaType(curMouseX,curMouseY,cursor);
   if (button=1) and not (area in [0,wcClient]) then begin
    if not hooked and state then begin
     hooked:=true;
     Apus.Engine.UITypes.hooked:=self;
    end;
    if hooked and not state then begin
     hooked:=false;
     if Apus.Engine.UITypes.hooked=self then Apus.Engine.UITypes.hooked:=nil;
     // Don't allow window center to be moved outside screen
     pnt:=GetPosOnScreen.CenterPoint;
     /// TODO: implement action
    end;
   end;
  end;

 procedure TUIWindow.onMouseMove;
  var
   iScale:single;
   dx,dy,oldSize:single;
  begin
   if hooked then begin
    iScale:=scale/globalScale; // pixels to parent's space scale
    dx:=(curMouseX-oldMouseX)*iScale;
    dy:=(curMouseY-oldMouseY)*iScale;
    // Drag
    if area=wcHeader then begin
     position.Add(Vec2(dx,dy));
    end;
    // Resize: the opposite side stays, whatever the pivot
    if area and wcRightFrame>0 then begin
     oldSize:=size.x;
     Resize(size.x+dx,-1);
     position.x:=position.x+(size.x-oldSize)*pivot.x;
    end;
    if area and wcBottomFrame>0 then begin
     oldSize:=size.y;
     Resize(-1,size.y+dy);
     position.y:=position.y+(size.y-oldSize)*pivot.y;
    end;
    if area and wcLeftFrame>0 then begin
     oldSize:=size.x;
     Resize(size.x-dx,-1);
     position.x:=position.x-(size.x-oldSize)*(1-pivot.x);
    end;
    if area and wcTopFrame>0 then begin
     oldSize:=size.y;
     Resize(-1,size.y-dy);
     position.y:=position.y-(size.y-oldSize)*(1-pivot.y);
    end;
    inherited;
    exit;
   end;

   inherited;
   if bound then exit;
   area:=GetAreaType(curMouseX,curMouseY,cursor);
   if area in [0,wcClient] then hooked:=false;
  end;

 procedure TUIWindow.Resize(newWidth,newHeight:single);
  begin
   if newwidth<>-1 then begin
    if newwidth<minW then newwidth:=minW;
    if (newwidth>maxW) and (maxW>0) then newwidth:=maxW;
   end;
   if newheight<>-1 then begin
    if newheight<minH then newheight:=minH;
    if (newheight>maxH) and (maxH>0) then newheight:=maxH;
   end;
   inherited;
  end;

 class function TUIWindow.IsWindow:boolean;
  begin
   result:=true;
  end;


 { TUIEditBox }

 procedure TUIEditBox.AdjustState;
  begin
   if cursorpos<0 then cursorpos:=0;
   if cursorpos>length(realtext) then cursorpos:=length(realtext);
   if selstart<0 then selstart:=0;
   if selstart>length(realtext) then selstart:=length(realtext);
   if selcount<0 then selcount:=0;
   if selstart+selcount>length(realtext) then selcount:=length(realtext)-selstart;
  end;

 function TUIEditBox.HasCompletion:boolean;
  var
   len:integer;
  begin
   len:=length(realText);
   result:=(length(completion)>len) and (cursorPos=len) and (selCount=0) and
     completion.ToLower.StartsWith(realText.ToLower);
  end;

 procedure TUIEditBox.TextChanged(const oldText:String32);
  begin
   completion:=[];
   if sendSignals<>ssAll then exit;
   savedText:=oldText;
   Signal('UI\'+name+'\changed',0);
   if Assigned(onChange) then onChange;
  end;

 constructor TUIEditBox.Create(width,height:single;parent_:TUIElement;name:String8='');
  begin
   inherited Create(width,height,parent_,name);
   shape:=shapeFull;
   cursor:=CursorID.Input;
   selstart:=0;
   selcount:=0;
   cursorpos:=0;
   maxlength:=240;
   password:=false;
   protection:=0;
   needPos:=-1;
   needAnchor:=-1;
   offset:=0;
   flags.canhavefocus:=true;
   sendSignals:=ssAll;
   lastClickTime:=0;
   msSelStart:=-1;
   selectOnFocus:=true;
  end;


function TUIEditBox.GetText:String8;
  begin
   result:=UTF8.Encode(realText);
  end;

 procedure TUIEditBox.SetText(s:String8);
  begin
   if s<>GetText then completion:=[];
   realtext:=UTF8.Decode(s);
   AdjustState;
   if msSelStart>length(realtext) then msSelStart:=length(realtext);
  end;

 procedure TUIEditBox.onChar(ch:char;scancode:byte);
  begin
   inherited;
  end;

 procedure TUIEditBox.onUniChar(ch:Char32;scancode:byte);
  var
   oldText:String32;
  begin
   oldText:=realText;
   AdjustState;
   cursortimer:=CoreTime.Ticks;
   TUIElement.sender:=self;
   // Enter/Escape are handled in onKey (control chars aren't delivered via SDL text input)
   if (ch>=32) and (selcount>0) then begin
    delete(realtext,selstart,selcount);
    insert(ch,realtext,selstart);
    selcount:=0;
    cursorpos:=selstart+1;
   end else
    if (length(realtext)<maxlength) and (ch>=32) then begin
     insert(ch,realtext,cursorpos);
     inc(cursorpos);
    end;
   if oldText<>realText then TextChanged(oldText);
  end;

 function TUIEditBox.onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean;
   procedure ClipCopy(cut:boolean=false);
    var
     str:String32;
    begin
     if password or (protection<>0) then exit;
     str:=copy(realtext,selstart,selcount);
     Clipboard.SetText(UTF8.Encode(str));
     if cut then begin
      delete(realtext,selstart,selcount); selcount:=0; cursorpos:=selstart;
     end;
    end;
   procedure ClipPaste;
    var
     wst:String32;
    begin
     wst:=UTF8.Decode(Clipboard.GetText);
     if not wst.IsEmpty then begin
     if selcount>0 then begin
      delete(realtext,selstart,selcount);
      cursorpos:=selstart;
      end else
       selstart:=cursorpos;
      insert(wst,realtext,cursorpos);
      selcount:=length(wst);
      if length(realtext)>maxlength then setLength(realtext,maxlength);
      if selstart+selcount>length(realtext) then selcount:=length(realtext)-selstart;
     cursorpos:=selstart+selcount;
     end;
    end;
   function IsWordSeparator(ch:Char32):boolean;
    begin
     result:=(ch<=32) or (ch=Char32('.')) or (ch=Char32(',')) or (ch=Char32(';')) or
      (ch=Char32(':')) or (ch=Char32('!')) or (ch=Char32('?')) or (ch=Char32('"')) or
      (ch=Char32('''')) or (ch=Char32('(')) or (ch=Char32(')')) or (ch=Char32('[')) or
      (ch=Char32(']')) or (ch=Char32('{')) or (ch=Char32('}')) or (ch=Char32('/')) or
      (ch=Char32('\')) or (ch=Char32('|')) or (ch=Char32('+')) or (ch=Char32('-')) or
      (ch=Char32('*')) or (ch=Char32('=')) or (ch=Char32('<')) or (ch=Char32('>'));
    end;
   function PrevWordPos(pos:integer):integer;
    begin
     result:=pos;
     while (result>0) and IsWordSeparator(realText[result-1]) do dec(result); // skip separators
     while (result>0) and not IsWordSeparator(realText[result-1]) do dec(result); // go to word start
    end;
   function NextWordPos(pos:integer):integer;
    var
     txtLen:integer;
    begin
     txtLen:=length(realText);
     result:=pos;
     while (result<txtLen) and IsWordSeparator(realText[result]) do inc(result); // skip separators
     while (result<txtLen) and not IsWordSeparator(realText[result]) do inc(result); // go to word end
    end;
   procedure MoveCaret(newPos:integer;extendSelection:boolean);
    var
     anchor,oldCursor:integer;
    begin
     oldCursor:=cursorPos;
     if newPos<0 then newPos:=0;
     if newPos>length(realText) then newPos:=length(realText);
     if not extendSelection then begin
      cursorPos:=newPos;
      selStart:=0;
      selCount:=0;
      exit;
     end;

     // Keep the fixed edge of selection as anchor and move the caret edge.
     if selCount=0 then anchor:=oldCursor
      else
       if oldCursor=selStart then anchor:=selStart+selCount
        else anchor:=selStart;

     cursorPos:=newPos;
     if cursorPos=anchor then begin
      selStart:=cursorPos;
      selCount:=0;
     end else
      if cursorPos<anchor then begin
       selStart:=cursorPos;
       selCount:=anchor-cursorPos;
      end else begin
       selStart:=anchor;
       selCount:=cursorPos-anchor;
      end;
    end;
   // Keys the edit box handles: the ones that type text (they come as characters via onUniChar)
   // alone, with Shift or with AltGr (= Ctrl+Alt), and the editing and caret keys
   function IsOwnKey(key:TKey;mods:byte):boolean;
    begin
     if key.IsText and (((mods and not sscShift)=0) or ((mods and (sscCtrl+sscAlt))=sscCtrl+sscAlt)) then
      exit(true);
     case key of
      TKey.Left,TKey.Right,TKey.Home,TKey.EndKey,TKey.Backspace,TKey.Delete:result:=true;
      TKey.Insert:result:=(mods and (sscCtrl+sscShift))<>0;
      TKey.C,TKey.X,TKey.V,TKey.A,TKey.Z:result:=mods=sscCtrl;
      else result:=false;
     end;
    end;
  var
   newPos,txtLen:integer;
   useCtrl,useShift:boolean;
   oldText:String32;
  begin
   oldText:=realText;
   AdjustState;
   result:=inherited onKey(keycode,pressed,shiftstate);
   if pressed then begin
    cursortimer:=CoreTime.Ticks;
    txtLen:=length(realText);
    shiftState:=shiftState and sscBaseMask; // right Ctrl/Alt/Shift give the same shortcuts as the left ones
    useCtrl:=(shiftstate and sscCtrl)>0;
    useShift:=(shiftstate and sscShift)>0;

    // [Enter]: accept autocompletion if present, otherwise emit Enter signal
    if (TKey(keycode)=TKey.Enter) and (sendSignals<>ssNone) then begin
     TUIElement.sender:=self;
     if HasCompletion then begin
      realText:=completion;
      completion:=[];
      cursorpos:=length(realtext);
      selcount:=0;
      Signal('UI\'+name+'\AutoCompletion',0);
      Signal('UI\Editbox\AutoCompletion\'+name,0);
      result:=false; // Enter accepted the completion: it is not the dialog's Enter
     end else begin
      Signal('UI\'+name+'\Enter',0);
      Signal('UI\Editbox\Enter\'+name,0);
      if Assigned(onEnter) and (shiftState=0) then begin
       onEnter;
       exit(false); // the text is the same; the key doesn't go on to the hotkeys
      end;
     end;
    end;
    if (TKey(keycode)=TKey.Escape) and (sendSignals<>ssNone) then begin
     TUIElement.sender:=self;
     Signal('UI\'+name+'\Escape',0);
    end;

    // Arrow navigation:
    // - no Shift: move caret and clear selection
    // - with Shift: extend/shrink selection from fixed anchor point
    // - with Ctrl: jump by words
    if (TKey(keycode)=TKey.Left) then begin
     if not useShift and (selCount>0) then newPos:=selStart
      else
       if useCtrl then newPos:=PrevWordPos(cursorPos)
        else newPos:=cursorPos-1;
     MoveCaret(newPos,useShift);
    end;

    if (TKey(keycode)=TKey.Right) then begin
     if not useShift and (selCount>0) then newPos:=selStart+selCount
      else
       if useCtrl then newPos:=NextWordPos(cursorPos)
        else newPos:=cursorPos+1;
     MoveCaret(newPos,useShift);
    end;

    // [Home], [End] navigation with optional selection extension.
    if TKey(keycode)=TKey.HOME then begin
     MoveCaret(0,useShift);
    end;
    if TKey(keycode)=TKey.EndKey then begin
     MoveCaret(txtLen,useShift);
    end;

    if (TKey(keycode)=TKey.Backspace) and (shiftState and sscAlt=0) then begin // backspace
     if selcount>0 then
      begin delete(realtext,selstart,selcount); selcount:=0; cursorpos:=selstart; end
     else begin
      if cursorpos>0 then begin delete(realtext,cursorpos-1,1); dec(cursorpos); end;
     end;
    end;

    // Ctrl+C = Copy
    if (keycode=ord('C')) and (shiftState=sscCtrl) and (selcount>0) then clipCopy;
    // Ctrl+X = Cut
    if (keycode=ord('X')) and (shiftState=sscCtrl) and (selcount>0) then clipCopy(true);
    // Ctrl+V = Paste
    if (keycode=ord('V')) and (shiftState=sscCtrl) then
     clipPaste;
    // Ctrl+A: Select all
    if (keycode=ord('A')) and (shiftState=sscCtrl) then
     SelectAll;

    // Ctrl+Z or Alt+BkSp - undo
    if ((keycode=ord('Z')) and (shiftState=sscCtrl)) or
       ((TKey(keycode)=TKey.Backspace) and (shiftState=sscAlt)) then begin
     realText:=savedText;
    end;

    if TKey(keycode)=TKey.Insert then begin // ins
     if (selcount>0) and (shiftstate=sscCtrl) then clipCopy;
     if shiftstate and sscShift>0 then clipPaste;
    end;
    if TKey(keycode)=TKey.Delete then begin // del
     if selcount>0 then begin
      if shiftstate and sscShift>0 then ClipCopy(true) // Cut
       else begin
        delete(realtext,selstart,selcount); selcount:=0; cursorpos:=selstart;
       end;
     end else begin
      if (cursorpos<length(realtext)) then begin
       delete(realtext,cursorpos,1);
      end;
     end;
    end;
    AdjustState;
    // Enter (unless it took a completion), Esc, F-keys and shortcuts like Ctrl+S go on
    if IsOwnKey(TKey(keycode),shiftState) then result:=false;
   end;
   if oldText<>realText then TextChanged(oldText);
  end;

 procedure TUIEditBox.onMouseButtons(button:byte;state:boolean);
  var
   doubleClick,hadFocus:boolean;
  begin
   doubleClick:=false;
   if (button=1) and state then begin
    if CoreTime.Ticks<lastClickTime+300 then doubleClick:=true;
    lastClickTime:=CoreTime.Ticks;
   end;
   hadFocus:=FocusedElement=self;
   AdjustState;
   inherited;
   if button<>1 then exit;
   if state then begin
    selStart:=0; selCount:=0;
    msSelStart:=-1;
    focusClick:=selectOnFocus and not hadFocus and (FocusedElement=self);
    if doubleClick then begin
     SelectAll;
     needPos:=-1; needAnchor:=-1;
     msSelect:=false;
     exit;
    end;
    // The drawer turns both into caret positions, the anchor even if the button is
    // released before the next frame
    needPos:=MouseX;
    needAnchor:=needPos;
    msSelect:=true;
    dragTime:=0;
    if hooked=nil then hooked:=self; // the drag goes on outside the box, the release comes back here
   end else begin
    msSelect:=false;
    if hooked=self then hooked:=nil;
    // a click without a drag (the anchor may still wait for the drawer)
    if focusClick and (selCount=0) and ((needAnchor<0) or (needPos=needAnchor)) then begin
     SelectAll;
     needPos:=-1; needAnchor:=-1;
    end;
    focusClick:=false;
   end;
  end;

 procedure TUIEditBox.onMouseMove;
  begin
   AdjustState;
   inherited;
   if not msSelect then exit;
   if underMouse<>self then begin // the capture was not available or was taken away
    msSelect:=false;
    exit;
   end;
   // Only the last position before the frame matters: the selection follows
   // the caret when the drawer places it, not here
   needPos:=MouseX;
  end;

 function TUIEditBox.MouseX:integer;
  begin
   result:=Max(0,curMouseX-globalRect.Left-offset); // left of the box is the text start, and -1 stays "none"
  end;

 procedure TUIEditBox.MouseCaretPlaced(anchor,caret:integer);
  begin
   if caret>=0 then cursorPos:=caret;
   if anchor>=0 then msSelStart:=anchor // a press finishes its selection even after the release
    else if not msSelect then exit;
   if msSelStart<0 then exit;
   selStart:=Min(msSelStart,cursorPos);
   selCount:=abs(cursorPos-msSelStart);
  end;

 function TUIEditBox.DragScroll(out side:integer):single;
  const
   MIN_SPEED=60;  // pixels per second just beyond the side
   SPEED=10;      // + pixels per second for each pixel beyond it
   MAX_STEP=100;  // ms: a stalled frame doesn't jump
  var
   x,w,dist:integer;
   t,dt:int64;
  begin
   result:=0;
   side:=0;
   if not msSelect then exit;
   t:=CoreTime.Ticks;
   x:=curMouseX-globalRect.Left;
   w:=globalRect.Width;
   if x<0 then dist:=x
    else if x>=w then dist:=x-w+1
    else dist:=0;
   if dist<>0 then begin
    if dragTime>0 then begin
     dt:=t-dragTime;
     if dt>MAX_STEP then dt:=MAX_STEP;
     result:=(MIN_SPEED+SPEED*abs(dist))*dt/1000;
     if dist<0 then result:=-result;
    end;
    if dist<0 then side:=-1 else side:=1;
    needPos:=-1; // a move out there doesn't place the caret by itself
   end;
   dragTime:=t;
  end;

 procedure TUIEditBox.SelectAll;
  begin
   selStart:=0;
   selCount:=length(realText);
   cursorpos:=length(realtext);
  end;

 procedure TUIEditBox.SetFocus;
  begin
   AdjustState;
   inherited;
   if selectOnFocus then SelectAll
    else begin
     selCount:=0;
     cursorPos:=length(realText);
    end;
   {$IFDEF IOS}
   Signal('UI\EditBox\SetFocus',TTag(self));
   {$ENDIF}
  end;

 procedure TUIEditBox.onLostFocus;
  begin
   inherited;
   if hooked=self then hooked:=nil;
   msSelect:=false;
   focusClick:=false;
   {$IFDEF IOS}
   Signal('UI\EditBox\LostFocus',TTag(self));
   {$ENDIF}
  end;

 { TUIScrollBar }

 constructor TUIScrollBar.Create(width,height:single;parent_:TUIElement;barName:String8='');
  begin
   inherited Create(width,height,parent_,barName);
   shape:=shapeFull;
   min:=0; max:=100; rValue.Init(0); pagesize:=0;
   linkedControl:=nil; step:=1;
   //color:=$FFB0B0B0;
   horizontal:=size.x>size.y;
   // hooked:=false;
   scroller:=TScrollBarInterface.Create(self);
  end;

 procedure TUIScrollBar.SetPageSize(pageSize:single);
  begin
   SetRange(min,max,pageSize);
   CheckAutoHide;
  end;

function TUIScrollBar.SetRange(newMin,newMax,newPageSize:single):TUIScrollBar;
  var
   realMax:single;
   v:single;
  begin
   min:=newMin; max:=newMax; pageSize:=newPageSize;
   realMax:=Apus.Core.Max(min,max-pageSize);
   v:=rValue.Value;
  if (v<min) or (v>realMax) then begin
   rValue.Assign(Clamp(rValue.FinalValue,min,realMax));
   onTimer;
  end;
  CheckAutoHide;
  result:=self;
 end;

 function TUIScrollBar.GetValue:single;
  begin
   result:=rValue.value;
   if isInteger then result:=round(result);
   result:=Clamp(result,min,Apus.Core.Max(min,max-pageSize));
  end;

 procedure TUIScrollBar.Link(elem:TUIScrollable);
  begin
   linkedControl:=elem;
   if horizontal then linkedControl.scrollerH:=GetScroller
    else linkedControl.scrollerV:=GetScroller;
   if HasParent(elem) then flags.noParentClip:=true;
   elem.SetupScrollers;
   CheckAutoHide;
  end;

 procedure TUIScrollBar.SetValue(v:single);
  begin
   v:=Clamp(v,min,Apus.Core.Max(min,max-pageSize));
   rValue.Assign(v);
   onTimer;
   CheckAutoHide;
  end;

 procedure TUIScrollBar.CheckAutoHide;
  begin
   if autoHide then
    flags.visible:=max-min>pageSize;
  end;

constructor TUIScrollBar.CreateH(width,height:single;parent_:TUIElement;barName:String8='');
  begin
   Create(width,height,parent_,barName);
   horizontal:=true;
  end;

 constructor TUIScrollBar.CreateV(width,height:single;parent_:TUIElement;barName:String8='');
  begin
   Create(width,height,parent_,barName);
   horizontal:=false;
  end;

function TUIScrollBar.GetAnimating;
  begin
   result:=rValue.isAnimating;
  end;

 function TUIScrollBar.GetScroller:IScroller;
  begin
   result:=scroller as TScrollBarInterface;
  end;

function TUIScrollBar.GetStep:single;
  begin
   result:=step;
  end;

// This calculate sliderStart, cliderEnd and sliderUnder fields
procedure TUIScrollBar.CalcSliderPos(minSize:single);
 var
  minSliderSize,sliderSize,fullSize,v,addSpace:single;
 begin
  if max<=min then begin
   sliderStart:=0;
   sliderEnd:=1;
   sliderUnder:=false;
   exit;
  end;

  minSliderSize:=minSize; // absolute pixels unless a relative size is requested
  if horizontal then begin
   if minSize<2 then // relative to width?
    minSliderSize:=size.y*minSize;
   fullSize:=size.x;
  end else begin
   if minSize<2 then
    minSliderSize:=size.x*minSize;
   fullSize:=size.y;
  end;
  v:=rValue.Value;
  v:=Clamp(v,min,Apus.Core.Max(min,max-pageSize));

  sliderStart:=(v-min)/(max-min);
  sliderStart:=Clamp(sliderStart,0,1);
  sliderEnd:=(v+pageSize-min)/(max-min);
  sliderEnd:=Clamp(sliderEnd,sliderStart,1);

  sliderSize:=fullSize*(sliderEnd-sliderStart);
  if sliderSize<minSliderSize then begin // expand slider to meet the minimal size requirement
   addSpace:=(minSliderSize-sliderSize)/fullSize; // relative value to expand
   sliderStart:=sliderStart-addSpace*(v-min)/(max-min);
   sliderEnd:=sliderEnd+addSpace*(1-(v-min)/(max-min));
  end;

  if hooked=self then begin
   sliderUnder:=true;
   exit;
  end;
  sliderRect:=globalRect;
  if horizontal then begin
   sliderRect.left:=round(Lerp(globalRect.left,globalRect.Right,sliderStart));
   sliderRect.right:=round(Lerp(globalRect.left,globalRect.Right,sliderEnd));
  end else begin
   sliderRect.Top:=round(Lerp(globalRect.Top,globalRect.Bottom,sliderStart));
   sliderRect.Bottom:=round(Lerp(globalRect.Top,globalRect.Bottom,sliderEnd));
  end;
  sliderUnder:=PtInRect(sliderRect,Point(curMouseX,curMouseY));
 end;

procedure TUIScrollBar.MoveRel(delta:single;smooth:boolean=false);
  begin
   MoveTo(round(rValue.FinalValue)+delta,smooth);
  end;

 procedure TUIScrollBar.MoveTo(val:single;smooth:boolean=false);
  var
   time:integer;
  begin
   TUIElement.sender:=self;
   // Content fitting in one page has a single valid position: min.
   val:=Clamp(val,min,Apus.Core.Max(min,max-pageSize));
   if smooth and (pageSize>0) then begin
    time:=Round(500*abs(val-rValue.Value)/pagesize);
    time:=Clamp(time,60,350);
    rValue.Animate(val,time,spline1);
    timer:=1;
   end
    else SetValue(val);

   Signal('UI\'+name+'\Changed',round(val));
   Signal('UI\ScrollBar\Changed\'+name,UIntPtr(self));
  end;

 procedure TUIScrollBar.onLostFocus;
  begin
   if hooked=self then hooked:=nil;
   clipMouse:=cmNo;
  end;

 procedure TUIScrollBar.onMouseButtons(button:byte;state:boolean);
  var
   p:single;
  begin
   inherited;
   globalRect:=GetPosOnScreen;
   CalcSliderPos;
   if max<=min then exit; // empty range: bar is not interactive
   // Mouse pressed over the slider - hook it!
   if state and (hooked=nil) and sliderUnder then begin
    hooked:=self;
    delta:=-1;
    clipMouse:=cmVirtual;
    clipMouseRect:=globalrect;
    // grab offset at the press point: on the first move it would swallow that move
    // (a fast drag, a virtual mouse jump)
    onMouseMove;
   end;
   // Mouse released when slider is hooked - release it
   if (hooked=self) and not state then begin
    hooked:=nil;
    clipmouse:=cmNo;
    Signal('Mouse\UpdatePos');
   end;
   // Slider not hooked, pressed outside slider
   if not (sliderUnder or (hooked=self)) and state and
      globalrect.Contains(Point(curMouseX,curMouseY)) then begin
    if horizontal then
     p:=(curMouseX-globalRect.Left)/(globalRect.Width)
    else
     p:=(curMouseY-globalRect.Top)/(globalRect.Height);

    Clamp(p,0,1);
    MoveTo(min+ (max-min-pagesize)*p {round((max-min-pagesize)*p)});
    // jumped the slider to the click — now grab it for dragging.
    // (was: recursive onMouseButtons, which span forever if the slider never
    //  ended up under the cursor — degenerate geometry → stack overflow)
    hooked:=self;
    delta:=-1;
    clipMouse:=cmVirtual;
    clipMouseRect:=globalrect;
    onMouseMove;
   end;
  end;

 procedure TUIScrollBar.onMouseMove;
  var
   p1,p2:single;
   v:integer;
  begin
   inherited;
   if max<=min then begin // empty range: nothing to scroll, slider fills the track
    sliderUnder:=false;
    exit;
   end;
   if delta=-1 then begin
    p1:=(value-min)/(max-min);
    if p1<0 then p1:=0;
    if horizontal then delta:=curMouseX-globalrect.Left-round(p1*(globalRect.width-8))
     else delta:=curMouseY-globalrect.top-round(p1*(globalRect.height-8));
   end;

   if hooked=self then
    if horizontal then begin
     p1:=(curMouseX-delta-globalrect.Left)/(globalRect.width-8);
     if p1<0 then p1:=0; if p1>1 then p1:=1;
     v:=round(min+(max-min)*p1);
     if v<>value then begin
      MoveTo(v);
     end;
    end else begin
     p1:=(curMouseY-delta-globalrect.top)/(globalRect.Height-8);
     if p1<0 then p1:=0; if p1>1 then p1:=1;
     v:=round(min+(max-min)*p1);
     if v<>value then begin
      MoveTo(v);
     end;
    end;

   p1:=(value-min)/(max-min);
   p2:=(value+pagesize-min)/(max-min);
   if p1<0 then p1:=0;
   if p2>1 then p2:=1;
   if horizontal then begin
    sliderUnder:=(curMouseY>=globalrect.Top) and (curMouseY<globalrect.Bottom) and
          (curMouseX>=globalrect.Left+round(p1*(globalRect.width-8))) and
          (curMouseX<globalrect.Left+8+round(p2*(globalrect.width-8)));
   end else begin
    sliderUnder:=(curMouseX>=globalrect.Left) and (curMouseX<globalrect.Right) and
          (curMouseY>=globalrect.Top+round(p1*(globalrect.height-8))) and
          (curMouseY<globalrect.top+8+round(p2*(globalrect.height-8)));
   end;
  end;

 procedure TUIScrollBar.onMouseScroll(value:integer);
  begin
   inherited;
   if linkedControl<>nil then
    linkedControl.onMouseScroll(value)
   else
    MoveRel(-step*value/100,true); // free scrollbar: same wheel scaling as TUIScrollable (value~100/notch)
  end;

procedure TUIScrollBar.onTimer;
  var
   val:single;
  begin
   val:=GetValue;
   if linkedControl<>nil then begin
    if linkedcontrol.scrollerH<>nil then
     if linkedcontrol.scrollerH.GetElement=self then
      linkedControl.scroll.X:=val;
    if linkedcontrol.scrollerV<>nil then
     if linkedcontrol.scrollerV.GetElement=self then
      linkedControl.scroll.Y:=val;
   end;
   Signal('UI\'+name+'\Changing',round(val));
   Signal('UI\Scrollbar\Changing\'+name,round(val));
   if isAnimating then timer:=1;
  end;

procedure TUIScrollBar.UseButtons(lessBtn,moreBtn:String8);
  begin

  end;

 { TUISlider }

 function CubeRoot(x:single):single;
  begin
   if x=0 then exit(0);
   result:=exp(ln(abs(x))/3);
   if x<0 then result:=-result;
  end;

 // x rounded to 3 significant digits
 function RoundSignificant(x:single):single;
  var
   e:integer;
   l,m:double;
  begin
   if x=0 then exit(0);
   l:=ln(abs(x))/ln(10.0);
   e:=trunc(l);
   if e>l then dec(e); // floor
   m:=exp((2-e)*ln(10.0));
   result:=round(x*m)/m;
  end;

 constructor TUISlider.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
   flags.canHaveFocus:=GetClassAttribute('defaultCanHaveFocus',true);
   min:=0; max:=1;
   knobWidth:=8;
  end;

 function TUISlider.Setup(minValue,maxValue:single;stepValue:single;scaleValue:TVarScale):TUISlider;
  begin
   min:=minValue; max:=maxValue;
   step:=stepValue; scale:=scaleValue;
   result:=self;
  end;

 function TUISlider.UsesLog:boolean;
  begin
   result:=(scale=TVarScale.Log) and (min>0) and (max>min);
  end;

 function TUISlider.ValueToPos(v:single):single;
  var
   a,b:single;
  begin
   if max<=min then exit(0);
   if UsesLog then begin
    if v<=min then exit(0);
    result:=ln(v/min)/ln(max/min);
   end else
   if scale=TVarScale.Cubic then begin
    a:=CubeRoot(min); b:=CubeRoot(max);
    result:=(CubeRoot(v)-a)/(b-a);
   end else
    result:=(v-min)/(max-min);
   result:=Clamp(result,0,1);
  end;

 function TUISlider.PosToValue(pos:single):single;
  var
   c:single;
  begin
   if max<=min then exit(min);
   pos:=Clamp(pos,0,1);
   if pos=0 then exit(min);
   if (pos=1) and (step<=0) then exit(max);
   if UsesLog then
    result:=min*exp(ln(max/min)*pos)
   else
   if scale=TVarScale.Cubic then begin
    c:=Lerp(CubeRoot(min),CubeRoot(max),pos);
    result:=c*c*c;
   end else
    result:=min+(max-min)*pos;
   if step>0 then
    result:=min+round((result-min)/step)*step
   else
   if scale<>TVarScale.Linear then
    result:=RoundSignificant(result);
   result:=Clamp(result,min,max);
  end;

 function TUISlider.IsDragging:boolean;
  begin
   result:=hooked=self;
  end;

 function TUISlider.GetStates:TElementStates;
  begin
   result:=inherited;
   if IsDragging then include(result,TElementState.Pressed);
  end;

 procedure TUISlider.SetValue(v:single);
  begin
   fValue:=v;
  end;

 procedure TUISlider.UserSet(v:single;final:boolean);
  begin
   fValue:=v;
   TUIElement.sender:=self;
   if Assigned(onChanging) then onChanging(self);
   if final and (fValue<>startValue) and Assigned(onChange) then onChange(self);
  end;

 procedure TUISlider.TrackSpan(out x0,len:single);
  var
   k:single;
  begin
   if size.x>0 then k:=globalRect.Width/size.x else k:=1;
   x0:=globalRect.Left+knobWidth*k/2;
   len:=globalRect.Width-knobWidth*k;
   if len<1 then len:=1;
  end;

 procedure TUISlider.onMouseButtons(button:byte;state:boolean);
  var
   x0,len,knobX:single;
  begin
   inherited;
   if button<>1 then exit;
   if state then begin
    if not IsEnabled or (hooked<>nil) or (max<=min) then exit;
    globalRect:=GetPosOnScreen;
    if not globalRect.Contains(Point(curMouseX,curMouseY)) then exit;
    TrackSpan(x0,len);
    startValue:=fValue;
    dragPos:=ValueToPos(fValue);
    knobX:=x0+dragPos*len;
    if abs(curMouseX-knobX)<=Apus.Core.Max(globalRect.Width-len,4)/2 then // over the knob: keep the grab point
     grabOffset:=curMouseX-knobX
    else begin // on the track: the knob jumps under the cursor
     grabOffset:=0;
     dragPos:=Clamp((curMouseX-x0)/len,0,1);
     UserSet(PosToValue(dragPos),false);
    end;
    lastMouseX:=curMouseX;
    hooked:=self;
   end else
    if hooked=self then EndDrag;
  end;

 procedure TUISlider.onMouseMove;
  var
   x0,len:single;
   v:single;
   wnd:TWindow;
  begin
   inherited;
   if hooked<>self then exit;
   TrackSpan(x0,len);
   wnd:=GetWindow;
   if (wnd<>nil) and (wnd.shiftState and sscShift<>0) then begin // fine mode: relative
    dragPos:=Clamp(dragPos+0.1*(curMouseX-lastMouseX)/len,0,1);
    grabOffset:=curMouseX-(x0+dragPos*len); // no jump when Shift is released
   end else
    dragPos:=Clamp((curMouseX-grabOffset-x0)/len,0,1);
   lastMouseX:=curMouseX;
   v:=PosToValue(dragPos);
   if v<>fValue then UserSet(v,false);
  end;

 procedure TUISlider.EndDrag;
  begin
   hooked:=nil;
   TUIElement.sender:=self;
   if (fValue<>startValue) and Assigned(onChange) then onChange(self);
  end;

 procedure TUISlider.onLostFocus;
  begin
   if hooked=self then EndDrag;
   inherited;
  end;

 function TUISlider.onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean;
  var
   key:TKey;
   v:single;
   dir:integer;
  begin
   result:=inherited onKey(keycode,pressed,shiftstate);
   if not result or not pressed or not IsEnabled or (max<=min) or IsDragging then exit;
   key:=TKey.From(keycode);
   dir:=0;
   case key of
    TKey.Left:dir:=-1;
    TKey.Right:dir:=1;
    TKey.Home:v:=min;
    TKey.EndKey:v:=max;
    else exit;
   end;
   if dir<>0 then begin
    if (scale=TVarScale.Linear) and (step>0) then
     v:=Clamp(fValue+dir*step,min,max)
    else begin
     v:=PosToValue(ValueToPos(fValue)+dir*0.01);
     if (v=fValue) and (step>0) then v:=Clamp(fValue+dir*step,min,max); // 1% rounds back to the same value
    end;
   end;
   result:=false;
   if v=fValue then exit;
   startValue:=fValue;
   UserSet(v,true);
  end;


 { TUIHint }

 constructor TUIHint.Create(x,y:single;text:String8;parent_:TUIElement);
  begin
   inherited Create(1,1,parent_,'_hint'); // not a unique name: every window may show a hint
   order:=UI_HINT_ORDER; // above the popup layer
   SetPos(x,y,pivotTopLeft);
   shape:=shapeEmpty;
   simpleText:=text;
   active:=false;
   adjusted:=false;
   created:=CoreTime.Ticks;
   flags.noParentClip:=true;
  end;

 destructor TUIHint.Destroy;
  begin
   inherited; // drops the window's reference
  end;

 class function TUIHint.Current(wnd:TWindow):TUIHint;
  begin
   if wnd<>nil then
    result:=TUIHint(wnd.hint.element)
   else
    result:=nil;
  end;

 class procedure TUIHint.Drop(wnd:TWindow);
  var
   h:TUIHint;
  begin
   if wnd=nil then exit;
   wnd.LockState;
   try
    h:=Current(wnd);
    if h<>nil then h.Remove; // resets the current hint
    wnd.hint.showTime:=0; // lastText stays: the same element does not plan its hint again
   finally
    wnd.UnlockState;
   end;
  end;

 procedure TUIHint.MakeCurrent;
  var
   wnd:TWindow;
  begin
   wnd:=GetWindow;
   if wnd<>nil then wnd.hint.element:=self;
  end;

 procedure TUIHint.Hide;
  begin
   if not hiding then begin
    Log.Debug('UIHint Hide');
    hiding:=true;
    created:=CoreTime.Ticks;
   end;
  end;

 procedure TUIHint.onMouseButtons(button:byte;state:boolean);
  begin
   inherited;
   if state then Hide;
  end;

 procedure TUIHint.onTimer;
  begin
   Hide;
  end;

 { TUIScrollArea }

 constructor TUIScrollArea.Create(width,height:single;parent:TUIElement;name:String8);
  begin
   inherited Create(width,height,parent,name);
   shape:=shapeFull;
  end;

 function TUIScrollArea.Setup(fullW,fullH:single;dir:TUIScrollDirection):TUIScrollArea;
  begin
   fullWidth:=fullW;
   fullHeight:=fullH;
   direction:=dir;
   result:=self;
  end;

 procedure TUIScrollArea.onMouseButtons(button:byte;state:boolean);
  begin
   if parent<>nil then parent.onMouseButtons(button,state);
  end;

 procedure TUIScrollArea.onMouseMove;
  begin
   if parent<>nil then parent.onMouseMove;
  end;

 procedure TUIScrollArea.onTimer;
  begin

  end;

 { TUIListBox }

 procedure TUIListBox.AddLine(line:String8;tag:cardinal=0;hint:String8='');
  begin
   lines:=lines+[line];
   tags:=tags+[tag];
   hints:=hints+[hint];
   UpdateScroller;
  end;

 procedure TUIListBox.ClearLines;
  begin
   SetLength(lines,0);
   SetLength(tags,0);
   SetLength(hints,0);
   SelectedLine:=-1;
   UpdateScroller;
  end;

 constructor TUIListBox.Create(width,height:single;parent:TUIElement;listName:String8='';lHeight:single=0);
  var
   scrollbar:TUIScrollbar;
  begin
   inherited Create(width,height,parent,listName);
   shape:=shapeFull;
   lineHeight:=lHeight;
   selectedLine:=-1;
   hoverLine:=-1;
   flags.canHaveFocus:=true;
   sendSignals:=ssMajor;

   scrollBar:=TUIScrollBar.CreateV(8,clientHeight,self,listName+'_scroll');
   scrollBar.SetPos(clientWidth,0,pivotTopRight).SetAnchors(1,0,1,1);
   scrollBar.horizontal:=false;
   scrollBar.flags.noParentClip:=true;
   scrollerV:=scrollBar.GetScroller;
   bgColor:=clDefault;
   textColor:=clDefault;
   bgHoverColor:=clDefault;
   hoverTextColor:=clDefault;
   bgSelColor:=clDefault;
   selTextColor:=clDefault;
   autoSelectMode:=false;
   UpdateScroller;
  end;

 destructor TUIListBox.Destroy;
  begin
   SetLength(lines,0);
   SetLength(tags,0);
   SetLength(hints,0);
   inherited;
  end;

 procedure TUIListBox.onMouseButtons(button:byte;state:boolean);
  begin
   inherited;
   if (button=1) then begin
    if hoverLine>=0 then
     SelectLine(hoverLine);
   end;
  end;

 procedure TUIListBox.onMouseMove;
  var
   cx,cy,n:integer;
   gScale:single;
  begin
   inherited;
   cx:=curMouseX-globalRect.Left;
   cy:=curMouseY-globalRect.Top;
   if (cx>=0) and (cy>=0) and (cx<globalRect.width) and (cy<globalRect.height) then begin
    gScale:=globalScale;
    n:=trunc((cy+scrollerV.GetValue*gScale)/(lineHeight*gScale));
    if (n>=0) and (n<length(lines)) then hoverLine:=n
     else hoverLine:=-1;
   end;
   if autoSelectMode then selectedLine:=hoverLine;
   hint:='';
   if (hoverLine>=0) and (hoverLine<=high(hints)) then hint:=hints[hoverLine];
  end;

 procedure TUIListBox.SelectLine(line:integer);
  begin
   if (line>=0) and (line<=high(lines)) then begin
    if selectedLine<>line then begin
     selectedLine:=line;
     if sendSignals<>ssNone then begin
      Signal('UI\'+name+'\SELECTED',selectedLine);
      Signal('UI\ListBox\onSelect\'+name,TTag(self));
     end;
    end;
   end else
    selectedLine:=-1;
  end;

procedure TUIListBox.SetLine(index:integer;line:String8;tag:cardinal=0;hint:String8='');
  begin
   ASSERT((index>=0) and (index<length(lines)));
   lines[index]:=line;
   tags[index]:=tag;
   hints[index]:=hint;
   UpdateScroller;
  end;

 procedure TUIListBox.SetLines(newLines:Strings8);
  var
   i,count:integer;
  begin
   count:=length(newLines);
   SetLength(lines,count);
   SetLength(tags,count);
   SetLength(hints,count);
   for i:=0 to count-1 do begin
    lines[i]:=newLines[i];
    tags[i]:=0;
    hints[i]:='';
   end;
   if selectedLine>=length(lines) then selectedLine:=length(lines)-1;
   UpdateScroller;
  end;

 procedure TUIListBox.SetupScrollers;
  begin
   // A listbox draws its lines directly (they are not child elements), so the
   // generic children-bound range from TUIScrollable would be wrong. Recompute
   // from the line count instead — this also runs when a layout resizes us.
   // Guard against the early call during construction (before scrollerV exists).
   if scrollerV<>nil then UpdateScroller;
  end;

  procedure TUIListBox.UpdateScroller;
   var
    max:single;
   begin
    max:=length(lines)*lineHeight;
    scrollerV.SetRange(0,max);
    scrollerV.SetStep(lineHeight*(round(clientHeight/2) div round(lineHeight)));
    scrollerV.SetPageSize(clientHeight);
    scrollerV.GetElement.SetPos(clientWidth,0,pivotTopRight);
    scrollerV.GetElement.size.y:=clientHeight;
    scrollerV.GetElement.flags.visible:=max>clientHeight;
   end;

  { TUIFrame }

 constructor TUIFrame.Create(width,height:single;parent_:TUIElement;depth:integer;style_:integer;
   const name:String8);
  begin
   inherited Create(width,height,parent_,name);
   shape:=shapeFull;
   borderWidth:=depth;
   if style_<>0 then drawer:=GetUIStyle(style_);
   padding.Left:=depth;  padding.Top:=depth;
   padding.Right:=depth; padding.Bottom:=depth;
  end;

 constructor TUIPopup.Create(width,height:single;parent:TUIElement;const name:String8;depth:integer);
  begin
   inherited Create(width,height,parent,depth,0,name);
   flags.visible:=false;
   flags.noParentClip:=true;
   order:=UI_POPUP_ORDER;
  end;

 destructor TUIPopup.Destroy;
  begin
   EndPopup(pfcLeave);
   inherited;
  end;

 procedure TUIPopup.onRemoved;
  begin
   EndPopup(pfcLeave);
   inherited;
  end;

 function TUIPopup.ContainsElement(element:TUIElement):boolean;
  begin
   result:=(element<>nil) and ((element=self) or element.HasParent(self));
  end;

 function TUIPopup.AllowsHint(element:TUIElement):boolean;
  begin
   result:=(element<>nil) and ((element=self) or element.HasParent(self));
  end;

 function TUIPopup.HandleFocusedKey(focused:TUIElement;keycode:byte;pressed:boolean;shiftstate:byte):boolean;
  begin
   result:=true;
  end;

 function TUIPopup.ConsumesSceneButtons:boolean;
  begin
   result:=false;
  end;

 class function TUIPopup.Current(wnd:TWindow):TUIPopup;
  begin
   if wnd=nil then exit(nil);
   result:=TUIPopup(wnd.popup.element);
  end;

 class function TUIPopup.TakeAnchorGuard(anchor:TUIElement):boolean;
  var wnd:TWindow;
  begin
   wnd:=anchor.GetWindow;
   result:=(wnd<>nil) and (wnd.popup.anchorGuard=anchor);
   if result then wnd.popup.anchorGuard:=nil;
  end;

 function TUIPopup.IsAnchorTarget(target:TUIElement):boolean;
  begin
   result:=(popupAnchor<>nil) and (target<>nil) and
     ((target=popupAnchor) or target.HasParent(popupAnchor));
  end;

 procedure TUIPopup.OutsidePress(target:TUIElement);
  begin
   DismissPopup;
  end;

 procedure PopupMouseDown(event:TEventStr;tag:TTag);
  var
   active:TUIPopup;
   target:TUIElement;
  begin
   if window=nil then exit;
   window.popup.anchorGuard:=nil;
   active:=TUIPopup.Current(window);
   if (active=nil) or active.deleted or active.ContainsElement(hooked) then exit;
   FindElementAt(window.mousePos.x,window.mousePos.y,target);
   if active.ContainsElement(target) then exit;
   if active.IsAnchorTarget(target) then window.popup.anchorGuard:=active.popupAnchor;
   active.OutsidePress(target);
  end;

 function TUIPopup.RegisterPopup(root,anchor:TUIElement):boolean;
  var
   wnd:TWindow;
   active:TUIPopup;
  begin
   wnd:=root.GetWindow;
   active:=Current(wnd);
   if (active<>nil) and (active<>self) then active.DismissPopup;
   // A close callback can remove the anchor or open another popup.
   if deleted or root.deleted or ((anchor<>nil) and anchor.deleted) then exit(false);
   active:=Current(wnd);
   if (active<>nil) and (active<>self) then exit(false);
   popupWindow:=wnd;
   popupAnchor:=anchor;
   if wnd<>nil then wnd.popup.element:=self;
   TUIHint.Drop(wnd); // a hint must not cover the popup
   result:=true;
  end;

 procedure TUIPopup.UnregisterPopup;
  begin
   if (popupWindow<>nil) and (popupWindow.popup.element=self) then popupWindow.popup.element:=nil;
   popupWindow:=nil;
   popupAnchor:=nil;
  end;

 procedure TUIPopup.PlacePopup(root:TUIElement;x,y,aboveY:single);
  begin
   if y+size.y>root.clientHeight then y:=aboveY-size.y;
   pivot:=Vec2(0,0);
   position:=Vec2(Clamp(x,0,Max(0,root.clientWidth-size.x)),
     Clamp(y,0,Max(0,root.clientHeight-size.y)));
  end;

 procedure TUIPopup.SavePopupFocus(wnd:TWindow);
  var focus:TUIElement;
  begin
   if wnd=nil then exit;
   focus:=TUIElement(wnd.focus.element);
   if (focus<>nil) and (focus<>self) and focus.Acquire then previousFocus:=focus;
  end;

 procedure TUIPopup.EndPopup(focusMode:TPopupFocusOnClose);
  var
   focus:TUIElement;
   wnd:TWindow;
  begin
   focus:=previousFocus;
   previousFocus:=nil;
   wnd:=popupWindow;
   UnregisterPopup;
   try
    if (focusMode<>pfcLeave) and (wnd<>nil) and ContainsElement(TUIElement(wnd.focus.element)) then begin
     ClearFocus(wnd);
     if (focusMode=pfcRestore) and (focus<>nil) and not focus.deleted and
       focus.IsVisible and focus.IsEnabled then focus.SetFocus;
    end;
   finally
    if focus<>nil then focus.Release;
   end;
  end;

 { TUIComboBox }

 procedure TUIComboPopup.ForgetCombo;
  begin
   if combo=nil then exit;
   if combo.frame=self then combo.frame:=nil;
   combo:=nil;
  end;

 destructor TUIComboPopup.Destroy;
  begin
   ForgetCombo;
   inherited;
  end;

 procedure TUIComboPopup.onRemoved;
  begin
   ForgetCombo;
   inherited;
  end;

 procedure TUIComboPopup.DismissPopup;
  begin
   if combo<>nil then combo.ClosePopup(false);
  end;

 procedure TUIComboPopup.OutsidePress(target:TUIElement);
  begin
   // The combo's own mouse handler toggles the drop-down on a header press.
   if IsAnchorTarget(target) then begin
    window.popup.anchorGuard:=nil;
    exit;
   end;
   DismissPopup;
  end;

 procedure TUIComboBox.AddItem(item:String8;tag:cardinal;hint:String8);
  var
   n:integer;
  begin
   n:=length(items)+1;
   SetLength(items,n);
   SetLength(tags,n);
   SetLength(hints,n);
   items[n-1]:=item;
   tags[n-1]:=tag;
   hints[n-1]:=hint;
  end;

 procedure TUIComboBox.ClearItems;
  begin
   SetLength(items,0);
   SetLength(tags,0);
   SetLength(hints,0);
  end;

 procedure ComboEventHandler(event:TEventStr;tag:TTag);
  var active:TUIPopup;
  begin
   active:=TUIPopup.Current(window);
   if (active is TUIComboPopup) and (TUIComboPopup(active).combo<>nil) then
    TUIComboPopup(active).combo.ClosePopup(true);
  end;

 function TUIComboBox.GetText:String8;
  begin
   if fCurItem>=0 then result:=items[fCurItem]
    else result:='';
  end;

constructor TUIComboBox.Create(width,height:single;parent_:TUIElement;name:String8='';list:Strings8=nil);
  var
   i,j:integer;
  begin
   inherited Create(width,height,parent_,name);
   shape:=shapeFull;
   items:=Copy(list);
   SetLength(tags,length(items));
   // Source lines can be in the format "tag|text|hint" or "tag|text" or "text"
   for i:=0 to high(items) do begin
    j:=pos('|',items[i]);
    if (j>1) and (items[i][1] in ['0'..'9']) then begin
     tags[i]:=StrToIntDef(copy(items[i],1,j-1),0);
     delete(items[i],1,j);
     j:=pos('|',items[i]);
     if j>0 then begin
      if length(items)<>length(hints) then SetLength(hints,length(items));
      hints[i]:=copy(items[i],j+1,length(items[i]));
      SetLength(items[i],j-1);
     end;
    end;
   end;
   flags.canHaveFocus:=true;
   maxlines:=15;
   if defaultText='' then defaultText:=GetClassAttribute('defaultText');
   curItem:=-1; // after defaultText so the empty caption shows the placeholder

   // Default properties for child controls
   frame:=TUIComboPopup.Create(size.x,2,self,'_UIFrame',1);
   frame.combo:=self;
   popup:=TUIListBox.Create(size.x-2,0,frame,'_ComboBoxPopUp',20);

   SetEventHandler('UI\ListBox\onSelect\_ComboBoxPopUp',ComboEventHandler,emInstant); // commit on line click
  end;

 destructor TUIComboBox.Destroy;
  begin
   if (frame<>nil) and (frame.parent<>self) then frame.Remove;
   inherited;
  end;

 procedure TUIComboBox.onDropDown;
  begin
   if frame.flags.visible then ClosePopup(false) // header click while open -> just close
    else OpenPopup;
  end;

 procedure TUIComboBox.OpenPopup;
  var
   r:TRect2;
   lCount,lHeight,i:integer;
   hint:String8;
   tag:cardinal;
   root:TUIElement;
  begin
   if frame.flags.visible then exit;
   Signal('UI\COMBOBOX\ONDROP\'+name,TTag(self));
   root:=GetRoot;
   if not frame.RegisterPopup(root,self) then exit;
   r:=TransformTo(GetRect,root);
   frame.size.x:=size.x;
   frame.AttachTo(root);

   lCount:=length(items);
   if lCount>=maxlines then lCount:=round(maxLines*0.75);
   // size and position
   /// TODO: simplify and rework this
   lHeight:=round(popup.lineHeight);
   popup.size.y:=lHeight*lcount;
   popup.size.x:=frame.size.x-2*frame.borderWidth;
   frame.size.y:=popup.size.y+frame.borderWidth*2;
   frame.PlacePopup(root,r.x1,r.y2+1,r.y1-1);
   // Content
   popUp.ClearLines;
   for i:=0 to high(items) do begin
    if i<=high(hints) then hint:=hints[i]
     else hint:='';
    if i<=high(tags) then tag:=tags[i]
     else tag:=i;
    popUp.AddLine(items[i],tag,hint);
   end;
   frame.flags.visible:=true;
   popup.hoverLine:=curItem;
   popup.selectedLine:=-1; // fresh: a selection only happens by an explicit click
   timer:=1;
  end;

 procedure TUIComboBox.ClosePopup(commit:boolean);
  var
   oldItem:integer;
  begin
   if not frame.flags.visible then exit;
   Signal('UI\COMBOBOX\ONHIDE\'+name,TTag(self));
   oldItem:=curItem;
   if commit and (popup.selectedLine>=0) then curItem:=popup.selectedLine; // updates caption via setter
   frame.flags.visible:=false;
   frame.AttachTo(self);
   timer:=0;
   frame.EndPopup(pfcLeave);
   if curItem<>oldItem then NotifySelect;
  end;

 procedure TUIComboBox.NotifySelect;
  begin
   Signal('UI\'+name+'\ONSELECT',curItem);
   Signal('UI\COMBOBOX\ONSELECT\'+name,TTag(self));
  end;

 procedure TUIComboBox.EnsureHoverVisible;
  var
   top,bottom,v,ph:single;
  begin
   if (popup.scrollerV=nil) or (popup.hoverLine<0) then exit;
   top:=popup.hoverLine*popup.lineHeight;
   bottom:=top+popup.lineHeight;
   v:=popup.scrollerV.GetValue;
   ph:=popup.clientHeight;
   if top<v then popup.scrollerV.SetValue(top)
    else if bottom>v+ph then popup.scrollerV.SetValue(bottom-ph);
  end;

 procedure TUIComboBox.onMouseButtons(button:byte;state:boolean);
  begin
   inherited;
   if (button=1) and state then begin
    Signal('UI\ComboBox\DropDown',PtrUInt(self));
    onDropDown;
   end;
  end;

 function TUIComboBox.onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean;
  var
   n:integer;
  begin
   // Leave Enter to the dialog without activating the inherited button.
   if (TKey(keycode)=TKey.Enter) and not frame.flags.visible then exit(true);
   if pressed then
    case TKey(keycode) of
     TKey.Up,TKey.Down:begin
      if frame.flags.visible then begin
       // open popup: move the highlighted line
       n:=popup.hoverLine;
       if n<0 then n:=curItem;
       if TKey(keycode)=TKey.Up then dec(n) else inc(n);
       if n<0 then n:=0;
       if n>high(items) then n:=high(items);
       if (n>=0) and (n<=high(items)) then begin
        popup.hoverLine:=n;
        EnsureHoverVisible;
       end;
      end else begin
       // closed popup: change the current item directly (Windows-style)
       n:=curItem;
       if TKey(keycode)=TKey.Up then dec(n) else inc(n);
       if n<0 then n:=0;
       if n>high(items) then n:=high(items);
       if (n<>curItem) and (n>=0) and (n<=high(items)) then begin
        curItem:=n; // updates caption via setter
        NotifySelect;
       end;
      end;
      exit(false);
     end;
     TKey.Enter,TKey.Space:begin
      if frame.flags.visible then begin
       if popup.hoverLine>=0 then popup.selectedLine:=popup.hoverLine;
       ClosePopup(true);
      end else
       OpenPopup;
      exit(false);
     end;
     TKey.Escape:
      if frame.flags.visible then begin
       ClosePopup(false);
       exit(false);
      end;
    end;
   result:=inherited onKey(keycode,pressed,shiftstate);
  end;

 procedure TUIComboBox.onTimer;
  var
   f:TUIElement;
  begin
   // Selection commits via the popup's SELECTED signal and click-outside closes
   // via the global MOUSE\BTNDOWN handler. The timer is only a safety net that
   // closes the popup once focus leaves the combo and its drop-down subtree.
   if (frame=nil) or not frame.flags.visible then exit;
   timer:=1;
   f:=FocusedElement;
   if (f=self) or (f=frame) or ((f<>nil) and (f.HasParent(self) or f.HasParent(frame))) then exit;
   ClosePopup(false);
  end;

 procedure TUIComboBox.SetCurItem(item:integer);
  begin
   fCurItem:=item;
   if (item>=0) and (item<=high(items)) then caption:=Items[fCurItem]
    else caption:=defaultText;
   if (item>=0) and (item<=high(tags)) then fCurTag:=tags[item]
    else fCurTag:=-1;
  end;

 procedure TUIComboBox.SetCurItemByText(value:String8);
  var
   i:integer;
  begin
   for i:=0 to high(items) do
    if items[i]=value then begin
      SetCurItem(i);
      exit;
    end;
  end;

 procedure TUIComboBox.SetCurItemByTag(tag:integer);
  begin
   SetCurItem(tags.IndexOf(tag));
  end;

 procedure TUIComboBox.SetItem(index:integer;item:String8;tag:cardinal;
    hint:String8);
  begin
   items[index]:=item;
   tags[index]:=tag;
   hints[index]:=hint;
  end;

 procedure TUIFrame.SetBorderWidth(w:integer);
  begin
   borderWidth:=w;
   padding.Left:=w; padding.Right:=w; padding.Bottom:=w; padding.Top:=w;
  end;

 { TScrollBarInterface }

 constructor TScrollBarInterface.Create(owner:TUIScrollbar);
  begin
   inherited Create;
   self.owner:=owner;
  end;

function TScrollBarInterface.GetElement:TUIElement;
  begin
   result:=owner;
  end;

 function TScrollBarInterface.GetPageSize:single;
  begin
   result:=owner.pagesize;
  end;

 function TScrollBarInterface.GetStep:single;
  begin
   result:=owner.step;
  end;

 function TScrollBarInterface.GetValue:single;
  begin
   result:=owner.value;
  end;

 procedure TScrollBarInterface.MoveRel(delta:single;smooth:boolean);
  begin
   owner.MoveRel(delta,smooth);
  end;

 procedure TScrollBarInterface.SetPageSize(pageSize:single);
  begin
   owner.SetPageSize(pageSize);
  end;

 procedure TScrollBarInterface.SetRange(min,max:single);
  begin
   owner.SetRange(min,max,owner.pageSize);
  end;

 procedure TScrollBarInterface.SetStep(step:single);
  begin
   owner.step:=step;
  end;

 procedure TScrollBarInterface.SetValue(v:single);
  begin
   owner.value:=v;
  end;

initialization
 TUIButton.SetClassAttribute('handleMouseIfDisabled',true);
 //TUIButton.SetClassAttribute('defaultColor',$FFC0D0D0);
 //TUIImage.SetClassAttribute('defaultColor',$FF808080);
 TUIComboBox.SetClassAttribute('handleMouseIfDisabled',false);
 SetEventHandler('MOUSE\BTNDOWN',PopupMouseDown,emInstant);
end.
