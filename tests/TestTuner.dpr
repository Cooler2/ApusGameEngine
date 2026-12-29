// TTunerWindow: rows for the described published variables - the shown set (groups, search,
// collapsed groups, unpublishing), editors by type, writes through the editors (changed flag,
// ApplyOnRelease, a bad number), polling that keeps the focused input, reset and
// ChangedAsCommands, group styling and click-away focus. Runs without a GL window.
{$APPTYPE CONSOLE}
program TestTuner;
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  SysUtils, Types,
  Apus.Core,
  Apus.Colors,
  Apus.Strings,
  Apus.Publics,
  Apus.Engine.API,
  Apus.Engine.Keys,
  Apus.Engine.Window,
  Apus.Engine.Scene,
  Apus.Engine.UITypes,
  Apus.Engine.UIWidgets,
  Apus.Engine.UIScene,
  Apus.Engine.Style,
  Apus.Engine.DebugScene,
  Apus.Engine.Tuner;

{$I ..\Base\tests\Test.inc}

type
  TVarTypeMode=class(TVarTypeEnum)
    class procedure SetValue(variable:pointer;v:String8); override;
    class function GetValue(variable:pointer):String8; override;
    class function ListValues:String8; override;
  end;

const
  MODE_NAMES:array[0..2] of String8=('low','mid','high');

var
  scene:TGameScene;
  wnd:TWindow;
  root:TUIElement;
  tuner:TTunerWindow;
  tInt:integer=5;
  tSingle:single=0.5;
  tBool:boolean=false;
  tMode:integer=0;
  tColor:cardinal=$FF000000;
  tText:String8='abc';
  tStat:single=1.5;
  tHidden:integer=1; // published, not described
  singleChanged:boolean;

class procedure TVarTypeMode.SetValue(variable:pointer;v:String8);
 var
  i:integer;
 begin
  for i:=0 to high(MODE_NAMES) do
   if SameText(MODE_NAMES[i],v) then begin
    PInteger(variable)^:=i;
    exit;
   end;
  raise EWarning.Create(v+' is not a mode');
 end;

class function TVarTypeMode.GetValue(variable:pointer):String8;
 begin
  result:=MODE_NAMES[PInteger(variable)^];
 end;

class function TVarTypeMode.ListValues:String8;
 begin
  result:='low,mid,high';
 end;

function Near(a,b:single):boolean;
 begin
  result:=abs(a-b)<0.0001;
 end;

function Child(parent:TUIElement;const name:String8):TUIElement;
 var
  i:integer;
 begin
  for i:=0 to high(parent.children) do
   if parent.children[i].name=name then exit(parent.children[i]);
  result:=nil;
 end;

function SearchBox:TUIEditBox;
 begin
  result:=Child(tuner,'TunerWnd\Search') as TUIEditBox;
 end;

// Group header button of the list by its caption
function Header(const caption:String8):TUIButton;
 var
  list:TUIElement;
  i:integer;
 begin
  list:=Child(tuner,'TunerWnd\List');
  for i:=0 to high(list.children) do
   if (list.children[i] is TUIButton) and (list.children[i].caption=caption) then
    exit(TUIButton(list.children[i]));
  result:=nil;
 end;

procedure Publish;
 begin
  PublishVar(@tInt,'TunerInt',TVarTypeInteger).Group('Test/Int').Caption('Integer').Range(0,10).Limits(-2,12);
  PublishVar(@tSingle,'TunerSingle',TVarTypeSingle).Group('Test').Range(0,1).Units('m').Changed(@singleChanged);
  PublishVar(@tBool,'TunerBool',TVarTypeBool).Group('Test');
  PublishVar(@tMode,'TunerMode',TVarTypeMode).Group('Test');
  PublishVar(@tColor,'TunerColor',TVarTypeARGB).Group('Other');
  PublishVar(@tText,'TunerText',TVarTypeString8).Group('Other');
  PublishVar(@tStat,'TunerStat',TVarTypeSingle).Group('Other').ReadOnly;
  PublishVar(@tHidden,'TunerHidden',TVarTypeInteger);
  DescribeVar('TunerUnpublished').Group('Test').Range(0,1);
 end;

procedure Refresh;
 begin
  tuner.Refresh;
  DestroyQueuedElements(wnd);
 end;

procedure TestRows;
 var
  r:TTunerRow;
 begin
  StartTest('Rows and editors');
  Refresh;
  r:=tuner.RowOf('TunerInt');
  Check((r<>nil) and (r.editor=TTunerEditor.Number),'integer with a range: Number');
  Check((r<>nil) and (r.slider<>nil) and (r.slider.step=1) and (r.edit<>nil),'slider with step 1 and an edit box');
  Check((r<>nil) and (r.edit.text='5') and (r.slider.value=5),'shows the value');
  r:=tuner.RowOf('TunerSingle');
  Check((r<>nil) and (r.title.caption='TunerSingle, m'),'no caption: the name, with units');
  r:=tuner.RowOf('TunerBool');
  Check((r<>nil) and (r.editor=TTunerEditor.Bool) and (r.check<>nil),'bool: check box');
  r:=tuner.RowOf('TunerMode');
  Check((r<>nil) and (r.editor=TTunerEditor.Enum) and (length(r.combo.items)=3) and (r.combo.curItem=0),'enum: combo box');
  r:=tuner.RowOf('TunerColor');
  Check((r<>nil) and (r.editor=TTunerEditor.Color) and (r.colorBtn.color=$FF000000),'ARGB: color button');
  r:=tuner.RowOf('TunerText');
  Check((r<>nil) and (r.editor=TTunerEditor.Text) and (r.edit.text='abc'),'string: edit box');
  r:=tuner.RowOf('TunerStat');
  Check((r<>nil) and (r.editor=TTunerEditor.ReadOnly) and (r.valueLabel.caption='1.5') and (r.resetBtn=nil),
    'read-only: label, no reset');
  Check(tuner.RowOf('TunerHidden')=nil,'not described: no row');
  Check(tuner.RowOf('TunerUnpublished')=nil,'described, not published: no row');
  EndTest;
 end;

procedure TestFilters;
 begin
  StartTest('Groups, search, collapse');
  tuner.SetGroups('Test');
  Refresh;
  Check((tuner.RowOf('TunerInt')<>nil) and (tuner.RowOf('TunerSingle')<>nil),'a group covers its subgroups');
  Check(tuner.RowOf('TunerText')=nil,'other groups hidden');
  tuner.SetGroups('test/int');
  Refresh;
  Check((tuner.RowOf('TunerInt')<>nil) and (tuner.RowOf('TunerSingle')=nil),'subgroup only, case ignored');
  tuner.SetGroups('Other;Test/Int');
  Refresh;
  Check((tuner.RowOf('TunerInt')<>nil) and (tuner.RowOf('TunerText')<>nil) and (tuner.RowOf('TunerBool')=nil),
    'several groups');
  tuner.SetGroups('');
  SearchBox.text:='integ';
  Refresh;
  Check((tuner.RowOf('TunerInt')<>nil) and (tuner.RowOf('TunerSingle')=nil),'search by caption');
  SearchBox.text:='TUNERTEXT';
  Refresh;
  Check((tuner.RowOf('TunerText')<>nil) and (tuner.RowOf('TunerInt')=nil),'search by name');
  SearchBox.text:='';
  Refresh;
  Check((Header('Test')<>nil) and (Header('Test').hint=''),'expanded group header without a hint');
  Header('Test').Click;
  Refresh;
  Check((tuner.RowOf('TunerSingle')=nil) and (tuner.RowOf('TunerInt')<>nil),'collapsed: its rows hidden, a subgroup is separate');
  Check((Header('Test')<>nil) and (Header('Test').hint=''),'collapsed group header without a hint');
  Header('Test').Click;
  Refresh;
  Check(tuner.RowOf('TunerSingle')<>nil,'expanded again');
  EndTest;
 end;

procedure TestGroupStyle;
 var
  heading:TUIButton;
  lightFill,darkFill,rowFill:cardinal;
 begin
  StartTest('Group styling');
  heading:=Header('Test');
  lightFill:=heading.GetStyleColor('fill',0);
  Check(heading.GetStyleValue('font-weight')='bold','group headings are bold');
  Check((heading.GetStateStyleColor('hover','color')<>0) and
    (heading.GetStateStyleColor('hover','color')<>heading.GetStyleColor('color',0)) and
    (heading.GetStateStyleValue('hover','border-color')='') and (heading.GetStateStyleValue('pressed','border-color')=''),
    'hover changes the heading ink alone');
  Check(tuner.RowOf('TunerSingle').title.GetStyleNumber('font-size',9)<heading.GetStyleNumber('font-size',9),
    'parameter captions use a smaller font');
  Check((lightFill<>0) and (lightFill<>Header('Other').GetStyleColor('fill',0)),
    'different group names can select different tints');
  rowFill:=tuner.RowOf('TunerSingle').GetStyleColor('fill',0);
  Check((rowFill shr 24>0) and (rowFill shr 24<255) and ((rowFill and $FFFFFF)=(lightFill and $FFFFFF)),
    'the parameter row has a lighter tint of the same hue');
  Check(rowFill<>tuner.RowOf('TunerText').GetStyleColor('fill',0),'other groups tint their rows differently');
  heading.Click;
  Refresh;
  heading:=Header('Test');
  Check(heading.GetStyleColor('fill',0)=lightFill,'collapse keeps the group tint');
  ApplyTheme('dark');
  darkFill:=heading.GetStyleColor('fill',0);
  Check((darkFill<>0) and (darkFill<>lightFill),'the existing header picks up the dark palette');
  heading.Click;
  Refresh;
  rowFill:=tuner.RowOf('TunerSingle').GetStyleColor('fill',0);
  Check((rowFill shr 24>0) and (rowFill shr 24<255) and ((rowFill and $FFFFFF)=(darkFill and $FFFFFF)),
    'the expanded rows use the dark palette');
  ApplyTheme('light');
  EndTest;
 end;

procedure TestWrites;
 var
  r:TTunerRow;
 begin
  StartTest('Writes');
  Refresh;
  r:=tuner.RowOf('TunerSingle');
  singleChanged:=false;
  r.slider.value:=0.8;
  r.slider.onChanging(r.slider);
  Check(Near(tSingle,0.8) and singleChanged,'slider writes while dragging, sets the changed flag');
  Check(r.edit.text='0.8','and shows the value in the edit box');

  DescribeVar('TunerInt').ApplyOnRelease;
  Refresh;
  r:=tuner.RowOf('TunerInt');
  r.slider.value:=8;
  r.slider.onChanging(r.slider);
  Check(tInt=5,'ApplyOnRelease: no write while dragging');
  r.slider.onChange(r.slider);
  Check(tInt=8,'written on release');

  r.edit.text:='13';
  r.edit.onEnter;
  Check((tInt=8) and (tuner.StatusText<>''),'exact edit respects limits');
  Check(r.Apply('12') and (tInt=12),'limits allow values beyond slider range');
  r.Apply('8');
  r.edit.text:='abc';
  r.edit.onEnter;
  Check((tInt=8) and (tuner.StatusText<>''),'a bad number keeps the value and shows why: '+tuner.StatusText);
  r.edit.text:=' 3 ';
  r.edit.onEnter;
  Check((tInt=3) and (tuner.StatusText=''),'a number is written, the status cleared');

  r:=tuner.RowOf('TunerSingle');
  r.edit.text:='0,25';
  r.edit.onEnter;
  Check(Near(tSingle,0.25),'a comma works as the decimal separator');

  r:=tuner.RowOf('TunerBool');
  r.check.Click;
  Check(tBool,'check box');

  r:=tuner.RowOf('TunerMode');
  r.combo.curItem:=2;
  Refresh;
  Check(tMode=2,'combo box choice is written by the next poll');
  with r.combo do begin
   Check(onKey(ord(TKey.Enter),true,0),'closed Enter reaches the dialog');
   Check(not onKey(ord(TKey.Space),true,0),'Space opens the list');
   onKey(ord(TKey.Up),true,0);
   Check(not onKey(ord(TKey.Escape),true,0) and (curItem=2),'Escape cancels only the list');
   onKey(ord(TKey.Space),true,0);
   onKey(ord(TKey.Up),true,0);
   Check(not onKey(ord(TKey.Enter),true,0) and (curItem=1),'Enter commits only the list');
   Check(onKey(ord(TKey.Enter),true,0),'second Enter reaches the dialog');
   curItem:=2;
  end;

  r:=tuner.RowOf('TunerColor');
  r.colorBtn.onChange(r.colorBtn,$FF000000,$FF112233);
  Check(tColor=$FF112233,'color button');

  r:=tuner.RowOf('TunerText');
  r.edit.text:='hello world';
  r.edit.onEnter;
  Check(tText='hello world','text');
  EndTest;
 end;

procedure TestPolling;
 var
  r:TTunerRow;
 begin
  StartTest('Polling');
  Refresh;
  tInt:=4; tBool:=false; tMode:=1; tColor:=$FF808080; tStat:=2.5;
  Refresh;
  Check(tuner.RowOf('TunerInt').edit.text='4','edit box follows the variable');
  Check(tuner.RowOf('TunerInt').slider.value=4,'slider too');
  Check(not tuner.RowOf('TunerBool').check.checked,'check box');
  Check(tuner.RowOf('TunerMode').combo.curItem=1,'combo box');
  Check(tuner.RowOf('TunerColor').colorBtn.color=$FF808080,'color button');
  Check(tuner.RowOf('TunerStat').valueLabel.caption='2.5','read-only label');
  Check(tMode=1,'polling does not write the combo value back');

  r:=tuner.RowOf('TunerSingle');
  SetFocusTo(r.edit);
  Check(FocusedElement=r.edit,'edit box focused');
  r.edit.text:='0.9';
  tSingle:=0.3;
  Refresh;
  Check(r.edit.text='0.9','the focused edit box is not overwritten');
  Check(Near(r.slider.value,0.3),'the slider follows');
  SetFocusTo(nil);
  Refresh;
  Check(r.edit.text='0.3','after the focus leaves');
  EndTest;
 end;

procedure TestResetAndCopy;
 var
  cmds:String8;
 begin
  StartTest('Reset and ChangedAsCommands');
  Refresh;
  cmds:=tuner.ChangedAsCommands;
  Check(pos('TunerText=hello world',cmds)>0,'edited text listed: '+cmds);
  Check(pos('TunerInt=4',cmds)>0,'current value, not the edited one');
  Check(pos('TunerStat',cmds)=0,'not edited: not listed');
  Check(tuner.RowOf('TunerText').resetBtn.flags.visible,'reset button shown for an edited value');
  tuner.RowOf('TunerText').resetBtn.Click;
  Check(tText='abc','reset restores the value before the first edit');
  Refresh;
  Check(not tuner.RowOf('TunerText').resetBtn.flags.visible,'reset button hidden');
  Check(pos('TunerText',tuner.ChangedAsCommands)=0,'and not listed');
  tBool:=false; // the value before the edit
  Check(pos('TunerBool',tuner.ChangedAsCommands)=0,'changed back by the program: not listed');
  tuner.ResetRow('TunerInt');
  Check(tInt=5,'ResetRow');
  EndTest;
 end;

procedure TestUnpublish;
 var
  r:TTunerRow;
 begin
  StartTest('Unpublish');
  Refresh;
  r:=tuner.RowOf('TunerText');
  SetFocusTo(r.edit);
  UnpublishVar(@tText);
  Refresh;
  Check(tuner.RowOf('TunerText')=nil,'unpublished: row removed');
  Check(FocusedElement=nil,'its focus released');
  PublishVar(@tText,'TunerText',TVarTypeString8);
  Refresh;
  Check(tuner.RowOf('TunerText')<>nil,'published again: the description is kept');
  DescribeVar('TunerText').Group('Moved');
  Refresh;
  Check(Header('Moved')<>nil,'a description change rebuilds the rows');
  EndTest;
 end;

// An explicit request to focus the tuner window passes focus to a child
procedure TestWindowFocus;
 var
  f:TUIElement;
 begin
  StartTest('Window focus');
  SetFocusTo(tuner);
  f:=FocusedElement;
  Check((f<>nil) and (f<>tuner) and f.HasParent(tuner),'a child of the window gets the focus');
  SetFocusTo(nil);
  SetFocusTo(tuner);
  Check(FocusedElement=f,'focused again: the same child');
  wnd.focus.element:=tuner; // the window itself focused (as SetFocusTo left it before)
  SetFocusTo(tuner); // the window is not its own focusedChild: no endless recursion
  f:=FocusedElement;
  Check((f<>nil) and (f<>tuner) and f.HasParent(tuner),'and from the window itself');
  SetFocusTo(nil);
  EndTest;
 end;

// The console is always dark, even when the editor next to it follows a light theme.
procedure CheckConsolePalette(debug:TDebugScene);
 var
  input,enter,timeBtn:TUIElement;
  severity:TUIComboBox;
  bg,fg,selection:cardinal;
 begin
  input:=debug.UI.FindChildByName('Console\Input');
  enter:=debug.UI.FindChildByName('Console\Enter');
  timeBtn:=debug.UI.FindChildByName('ConsoleTimeBtn');
  severity:=debug.UI.FindChildByName('ConsoleSeverity') as TUIComboBox;
  bg:=input.GetStyleColor('fill');
  fg:=input.GetStyleColor('color');
  selection:=input.GetStyleColor('selection-fill');
  Check((bg shr 24=255) and (Color.Lightness(bg)<64) and (Color.Lightness(fg)>180),
    'console uses light text on an opaque dark input');
  Check((Color.Lightness(selection)>Color.Lightness(bg)+40) and
    (Color.Lightness(input.GetStyleColor('selection-color'))>Color.Lightness(selection)+90) and
    (Color.Lightness(input.GetStyleColor('caret-color'))>180),'selection and caret are visible');
  ApplyTheme('dark');
  try
   Check((input.GetStyleColor('fill')=bg) and (input.GetStyleColor('color')=fg) and
     (input.GetStyleColor('selection-fill')=selection),'changing theme preserves the console input');
   Check((enter.GetStyleColor('fill')=severity.GetStyleColor('fill')) and
     (timeBtn.GetStateStyleColor('checked','fill')=selection),'console buttons share the same palette');
   Check((severity.frame.GetStyleColor('fill')=bg) and
     (severity.popup.GetStyleColor('selection-fill')=selection),'severity popup uses the console palette');
  finally
   ApplyTheme('light');
  end;
 end;

procedure TestDebugSceneFocus;
 var
  debug:TDebugScene;
  search,edit:TUIElement;
  r:TRect;
  procedure ClickAt(x,y:integer);
   begin
    wnd.mousePos:=Types.Point(x,y);
    DispatchMouseButton(wnd,1,true);
    DispatchMouseButton(wnd,1,false);
   end;
  procedure ClickElement(el:TUIElement);
   begin
    r:=el.GetPosOnScreen;
    ClickAt((r.Left+r.Right) div 2,(r.Top+r.Bottom) div 2);
   end;
 begin
  StartTest('Debug tuner keyboard focus');
  wnd.surface.canvasSize:=Types.Size(800,600);
  debug:=TDebugScene.Create;
  try
   debug.UI.Resize(627,364.5);
   debug.tuner.Resize(360,360);
   debug.tuner.SetPos(617,10,pivotTopRight);
   debug.ShowTool(TDebugTool.Tuner);
   Check(debug.tuner.GetRectInParentSpace.y2<=364.5,'tuner fits at 1254x729 and 2x');
   Check((FocusedElement=nil) and not debug.AcceptsKeyboardInput,'opening the tuner leaves keyboard input to the game');
   search:=Child(debug.tuner,'TunerWnd\Search');
   ClickElement(search);
   Check((FocusedElement=search) and debug.AcceptsKeyboardInput,'clicking search takes focus immediately');
   ClickElement(Child(debug.tuner,'TunerWnd\Status'));
   Check((FocusedElement=nil) and not debug.tuner.IsActiveWindow and not debug.AcceptsKeyboardInput,
     'clicking the tuner outside an editor releases focus before the next frame');
   edit:=debug.tuner.RowOf('TunerText').edit;
   ClickElement(edit);
   Check((FocusedElement=edit) and debug.AcceptsKeyboardInput,'clicking a parameter editor takes focus');
   ClickAt(4,4);
   Check((FocusedElement=nil) and not debug.AcceptsKeyboardInput,'clicking the game releases focus immediately');
   debug.ShowTool(TDebugTool.Console);
   Check(debug.AcceptsKeyboardInput,'the console still focuses its command input');
   CheckConsolePalette(debug);
   debug.ShowTool(TDebugTool.Tuner);
   Check((FocusedElement=nil) and not debug.AcceptsKeyboardInput,'switching to the tuner clears the old console focus');
   ClickElement(search);
   debug.ShowTool(TDebugTool.None);
   Check((FocusedElement=nil) and not debug.AcceptsKeyboardInput,'hiding the tuner releases its focus');
  finally
   debug.ShowTool(TDebugTool.None);
   wnd.RemoveScene(debug);
   debug.Free;
   DestroyQueuedElements(wnd);
  end;
  EndTest;
 end;

begin
  {$IFDEF FPC}{$WARN 4046 OFF}{$ELSE}{$WARN CONSTRUCTING_ABSTRACT OFF}{$ENDIF} // constructing a class with abstract methods: they are never called here
  wnd:=TWindow.Create('TunerTestWnd');
  scene:=TGameScene.Create(false);
  {$IFDEF FPC}{$WARN 4046 ON}{$ELSE}{$WARN CONSTRUCTING_ABSTRACT ON}{$ENDIF}
  scene.name:='TunerScene';
  window:=wnd; // the current window: TUIWindow takes its DPI
  scene.ownerWindow:=pointer(wnd);
  root:=TUIElement.Create(800,600,nil,'root');
  root.ownerScene:=scene;
  tuner:=TTunerWindow.Create(400,300,root,'TunerWnd');
  Publish;
  Sleep(60); // TUIButton.DoClick ignores clicks in the first 50 ms (CoreTime.Ticks>lastPressed+50)

  TestRows;
  TestFilters;
  TestGroupStyle;
  TestWrites;
  TestPolling;
  TestResetAndCopy;
  TestUnpublish;
  TestWindowFocus;

  root.Free;
  DestroyQueuedElements(wnd);
  TestDebugSceneFocus;
  wnd.Free;
  writeln;
  if testsFailed=0 then
    writeln('All tests passed ('+IntToStr(testsTotal)+')')
  else begin
    writeln('FAILED: '+IntToStr(testsFailed)+' of '+IntToStr(testsTotal));
    ExitCode:=1;
  end;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
