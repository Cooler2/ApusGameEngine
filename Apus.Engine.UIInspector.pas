// UI inspector (like F12 in a browser): a separate engine window that shows the UI tree
// of another window and the published fields of the selected element, live.
//
// Linked by GameApp under {$IFDEF DEBUG}; opened with Ctrl+Shift+I in the window to
// inspect or with the console command `inspector`. Fields are the console publication
// (Apus.Engine.UIScript): values are read and written through the same TVarClass.
//
// Threads: the inspector works in its own window's thread. Under its own window lock it
// takes the lock of the inspected window (TWindow.Lock), reads into its own data and
// writes the edits; the inspected window never takes the inspector's lock.
// Design: Work/ui_inspector.md
//
// Copyright (C) 2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
unit Apus.Engine.UIInspector;
interface
uses Apus.Core, Apus.Publics, Apus.Engine.UITypes, Apus.Engine.Window;

type
 {$SCOPEDENUMS ON}
 // How a field value is edited
 TFieldEdit=(Text,     // edit box
             Bool,     // check box
             Enum,     // list of values (TVarTypeEnum.ListValues)
             Ref,      // reference to an element: a click selects it
             Color,    // swatch next to the text value
             Style,    // opens the style editor
             Heading,
             ReadOnly);
 {$SCOPEDENUMS OFF}

 // Line of the element tree
 TTreeRow=record
  element:TUIElement; // not held: compare only, or find in the tree under the window lock
  depth:integer;
  hasChildren,expanded:boolean;
  visible,enabled:boolean;
  text:String8;
 end;
 TTreeRows=array of TTreeRow;

 // Line of the field table
 TFieldRow=record
  name,value:String8;
  edit:TFieldEdit;
  ref:TUIElement; // Ref: the element the field points to (not held)
  color:cardinal; // Color: straight ARGB
  indent:integer; // visual depth in the style editor
 end;
 TFieldRows=array of TFieldRow;

 // Register the hotkey, the console command and the window handlers (control thread)
 procedure InitInspector;

 // Hooks on the inspected window's thread, under its lock
 function InspectorMousePick(wnd:TWindow;pressed:boolean):boolean;
 function InspectorNeedsRedraw(wnd:TWindow):boolean;
 procedure DrawInspectorHighlight(wnd:TWindow);

 // --- Core: the caller holds the lock of the elements' window ---
 // Rows of the trees under the roots: children of an expanded element follow it
 function BuildTree(const roots:array of TUIElement):TTreeRows;
 // Optionally expand the path to e once found. e may be a stale pointer.
 function FindInTree(const roots:array of TUIElement;e:TUIElement;expandPath:boolean=false):boolean;
 procedure SetExpanded(e:TUIElement;expanded:boolean);
 function IsExpanded(e:TUIElement):boolean;
 // Published fields of the element with their current values
 function ReadFields(e:TUIElement):TFieldRows;
 // Write a field as the console does; raises EWarning on a bad name or value
 procedure WriteField(e:TUIElement;const name,value:String8);

 // --- Selection ---
 // Select an element (nil - nothing): the inspector holds it (Acquire) until another one
 // is selected. Inspector's thread, under the lock of the element's window
 procedure SetSelected(e:TUIElement);
 // The selected element; nil if nothing is selected or it was removed. Inspector's thread
 function SelectedElement:TUIElement;
 // The selected element held for another thread (Release it); nil - nothing or removed
 function HoldSelected:TUIElement;

implementation
uses SysUtils, Types, Apus.Conv, Apus.EventMan, Apus.Strings, Apus.Log, Apus.Threads, Apus.Engine.API,
  Apus.Engine.Scene, Apus.Engine.UI, Apus.Engine.UIScene, Apus.Engine.UIWidgets,
  Apus.Engine.UIScript, Apus.Engine.CmdProc, Apus.Engine.Style, Apus.Engine.UIColorPicker, Apus.Engine.Clipboard;

const
 PICK_HINT='Ctrl+Alt+left-click an element in the inspected window.';
 OPEN_EVENT='Engine\Inspector\Open';
 INSPECTOR_NAME='Inspector'; // window name
 TREE_REFRESH_MS=500; // the tree is rebuilt this often (the fields - every frame)
 STYLE_REFRESH_MS=100;
 BLINK_STEP_MS=180;
 BLINK_DURATION_MS=5*BLINK_STEP_MS;
 // own sizes in the root's units (the root has the scale of the window's DPI): the
 // inspected app's theme and UI scale must not change the inspector
 FONT_SIZE='7.5'; // style value: a fraction gives 1 pixel steps at the scale 2
 ROW_HEIGHT=18;
 PANEL_TOP=4;
 STYLE_BAR_HEIGHT=24;
 SWATCH_WIDTH=24;
 // own literal colors: the inspected app's theme must not change the inspector
 COLOR_BACK=$FF1E2228;
 COLOR_PANEL=$FF262B33;
 COLOR_TEXT=$FFD8DCE0;
 COLOR_DIM=$FF7C848C;      // hidden elements, read-only values
 COLOR_DISABLED=$FFB08070;
 COLOR_NAME=$FF8FB4D8;     // field names
 COLOR_REF=$FF9CD49C;      // references to elements
 COLOR_SELECTED=$FF34506C;
 COLOR_HOVER=$FF2E3540;
 COLOR_ERROR=$FFFF8080;
 COLOR_HIGHLIGHT=$FF58DFFF;

type
 TEnumClass=class of TVarTypeEnum;

 TStyleEntryKind=(seAttr,seRef,seToken,seAdd);
 // Indexes are valid for the style text captured with these rows.
 TStyleEntry=record
  kind:TStyleEntryKind;
  path:String8; // slash-separated part names
  stateIndex,index:integer;
 end;
 TStyleEntries=array of TStyleEntry;

 TInspectorColor=class(TUIColorButton)
  row:integer;
 end;

 // Element tree: draws the rows itself (indents, expand marks), a click on the mark
 // expands or collapses, a click elsewhere selects the element
 TInspectorTree=class(TUIListBox)
  rows:TTreeRows;
  constructor Create(width,height:single;parent:TUIElement);
  procedure onMouseButtons(button:byte;state:boolean); override;
  procedure SelectLine(line:integer); override;
  function Indent:single;
 end;

 // Field table: "name - value" lines drawn by the table itself; editors appear over a
 // value only when it is clicked
 TInspectorTable=class(TUIListBox)
  fields:TFieldRows;
  nameWidth:single;
  constructor Create(width,height:single;parent:TUIElement);
  procedure onMouseButtons(button:byte;state:boolean); override;
 end;

 // List of enum values, opened under the edited value
 TInspectorEnumList=class(TUIListBox)
  procedure SelectLine(line:integer); override;
 end;

 // Use the edit box's horizontal scrolling and selection to view the raw property.
 TInspectorStyleInfo=class(TUIEditBox)
  procedure onUniChar(ch:Char32;scancode:byte); override;
  function onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean; override;
 end;

 TInspectorScene=class(TUIScene)
  windowTitle:String8;
  tree:TInspectorTree;
  table:TInspectorTable;
  editor:TUIEditBox;          // text editor over a value
  enumList:TInspectorEnumList;
  boxes:array of TUICheckBox; // check boxes of the bool fields (nil for other fields)
  boxShown:array of boolean;  // what each check box showed: a difference = the user's click
  swatches:array of TInspectorColor; // nil for non-color rows
  styleButton,backButton,infoButton,copyStyleButton,copyTokensButton:TUIButton;
  styleInfoLine:TUIEditBox;
  showStyleInfo:boolean;
  editedTokens:Strings8;
  copyNotice:String8;
  copyNoticeUntil:int64;
  editRow:integer;            // -1 when no value is being edited
  initialValue:String8;
  styleMode:boolean;
  styleText:String8;
  styleEntries:TStyleEntries;
  propertiesScroll:single;
  nextStyleTime:int64;
  shownElement:TUIElement;    // the element the field rows were built for (not held)
  lastError:String8;
  nextTreeTime:int64;
  revealSelection:boolean;
  constructor Create(wnd:TWindow);
  function OwnScale:single;
  function Process:boolean; override;
  procedure Render; override;
  procedure Refresh;
  procedure RefreshNow;
  procedure ShowHelp;
  procedure UpdateWindowTitle(const title:String8);
  procedure SetRows(const fields:TFieldRows);
  procedure PlaceEditors;
  procedure BeginEdit(row:integer);
  procedure EndEdit;
  procedure FinishEdit;
  procedure Commit(row:integer;const value:String8);
  procedure ColorChanged(sender:TUIColorButton;oldColor,newColor:cardinal);
  procedure OpenStyle;
  procedure BackToProperties;
  procedure ToggleStyleInfo;
  procedure LayoutStylePanel;
  procedure CopyStyle;
  procedure CopyTokens;
  procedure CopyText(const value,notice:String8);
  procedure SetStyleMode(enabled:boolean);
  procedure SelectElement(e:TUIElement); // under no lock: finds e in the inspected tree first
  procedure SelectInTarget(const roots:TUIElements;e:TUIElement); // under the target lock
 end;

var
 selLock:TLock;
 selected:TUIElement;     // held by Acquire
 pendingPick:TUIElement;  // held by Acquire until consumed by the inspector
 blinkStart:int64;
 expandedList:array of pointer;
 inspWindow:TWindow;      // nil once it starts closing (ENGINE\WINDOW\CLOSED)
 inspScene:TInspectorScene; // freed with the window
 target:TWindow;          // held by Acquire; other window threads read it under selLock

threadvar
 pickButtonHeld:boolean;  // swallow the release even if the inspector closed or Ctrl+Alt was released
 highlightDrawn:boolean;  // request a clean frame when a visible highlight ends

{ Core }

function ElementVarClass:TVarClassStruct;
 begin
  result:=TVarClassStruct(GetVarTypeFor('TUIElement'));
 end;

procedure SetExpanded(e:TUIElement;expanded:boolean);
 var
  i,n:integer;
 begin
  n:=length(expandedList);
  for i:=0 to n-1 do
   if expandedList[i]=pointer(e) then begin
    if not expanded then begin
     expandedList[i]:=expandedList[n-1];
     SetLength(expandedList,n-1);
    end;
    exit;
   end;
  if expanded then begin
   SetLength(expandedList,n+1);
   expandedList[n]:=e;
  end;
 end;

function IsExpanded(e:TUIElement):boolean;
 var
  i:integer;
 begin
  for i:=0 to high(expandedList) do
   if expandedList[i]=pointer(e) then exit(true);
  result:=false;
 end;

function ElementText(e:TUIElement):String8;
 begin
  result:=String8(e.ClassName);
  if e.name<>'' then result:=result+' '''+e.name+'''';
  if not e.flags.visible then result:=result+' [hidden]';
  if not e.flags.enabled then result:=result+' [disabled]';
 end;

procedure AppendTree(e:TUIElement;level:integer;var rows:TTreeRows;var count:integer);
 var
  child:TUIElement;
  open:boolean;
 begin
  if e.deleted then exit;
  if count>=length(rows) then SetLength(rows,count*2+16);
  open:=(length(e.children)>0) and IsExpanded(e);
  with rows[count] do begin
   element:=e;
   depth:=level;
   hasChildren:=length(e.children)>0;
   expanded:=open;
   visible:=e.flags.visible;
   enabled:=e.flags.enabled;
   text:=ElementText(e);
  end;
  inc(count);
  if open then
   for child in e.children do AppendTree(child,level+1,rows,count);
 end;

function BuildTree(const roots:array of TUIElement):TTreeRows;
 var
  root:TUIElement;
  count:integer;
 begin
  count:=0;
  result:=nil;
  for root in roots do AppendTree(root,0,result,count);
  SetLength(result,count);
 end;

function FindInTree(const roots:array of TUIElement;e:TUIElement;expandPath:boolean):boolean;
 function Find(c:TUIElement):boolean;
  var
   i:integer;
  begin
   if c=e then exit(not c.deleted);
   for i:=0 to high(c.children) do
    if Find(c.children[i]) then begin
     if expandPath then SetExpanded(c,true);
     exit(true);
    end;
   result:=false;
  end;
 var
  i:integer;
 begin
  if e=nil then exit(false);
  for i:=0 to high(roots) do
   if Find(roots[i]) then exit(true);
  result:=false;
 end;

function EditOf(varClass:TVarClass):TFieldEdit;
 begin
  if varClass.InheritsFrom(TVarTypeBool) then result:=TFieldEdit.Bool
  else if varClass.InheritsFrom(TVarTypeEnum) then result:=TFieldEdit.Enum
  else if varClass.InheritsFrom(TVarTypeElementRef) then result:=TFieldEdit.Ref
  else if varClass.InheritsFrom(TVarTypeElementColor) then result:=TFieldEdit.Color
  else if varClass.InheritsFrom(TVarTypeStyleInfo) then result:=TFieldEdit.Style
  else if varClass.InheritsFrom(TVarTypeElements) or varClass.InheritsFrom(TVarTypeRect) then
   result:=TFieldEdit.ReadOnly
  else result:=TFieldEdit.Text;
 end;

function ReadFields(e:TUIElement):TFieldRows;
 var
  vc:TVarClassStruct;
  fc:TVarClass;
  names:Strings8;
  p:pointer;
  i:integer;
 begin
  result:=nil;
  if e=nil then exit;
  vc:=ElementVarClass;
  names:=vc.ListFieldsOf(e).Split(',');
  SetLength(result,length(names));
  for i:=0 to high(names) do begin
   result[i].name:=names[i];
   result[i].edit:=TFieldEdit.ReadOnly;
   result[i].ref:=nil;
   p:=vc.GetField(e,names[i],fc);
   if (p=nil) or (fc=nil) then begin
    result[i].value:='<unknown>';
    continue;
   end;
   result[i].edit:=EditOf(fc);
   try
    result[i].value:=fc.GetValue(p);
   except
    on ex:Exception do result[i].value:='<'+String8(ex.Message)+'>';
   end;
   if result[i].edit=TFieldEdit.Ref then result[i].ref:=TUIElement(p^);
   if result[i].edit=TFieldEdit.Color then result[i].color:=ParseStyleColor(result[i].value);
  end;
 end;

procedure WriteField(e:TUIElement;const name,value:String8);
 var
  fc:TVarClass;
  p:pointer;
 begin
  p:=ElementVarClass.GetField(e,name,fc);
  if (p=nil) or (fc=nil) then raise EWarning.Create('No field '+string(name));
  fc.SetValue(p,value);
 end;

// Values of an enum field; under the lock of the element's window
function EnumValues(e:TUIElement;const name:String8):String8;
 var
  fc:TVarClass;
 begin
  result:='';
  if e=nil then exit;
  if (ElementVarClass.GetField(e,name,fc)<>nil) and (fc<>nil) and fc.InheritsFrom(TVarTypeEnum) then
   result:=TEnumClass(fc).ListValues;
 end;

procedure SetSelected(e:TUIElement);
 var
  old:TUIElement;
 begin
  if (e<>nil) and not e.Acquire then e:=nil;
  if e<>nil then Log.Msg('UI inspector: selected %s',[e.ObjInfo]);
  selLock.Enter;
  old:=selected;
  selected:=e;
  if e<>nil then blinkStart:=CoreTime.Ticks;
  selLock.Leave;
  if old<>nil then old.Release;
 end;

function SelectedElement:TUIElement;
 begin
  result:=selected;
  if (result<>nil) and result.deleted then result:=nil;
 end;

function HoldSelected:TUIElement;
 begin
  selLock.Enter;
  result:=selected;
  if (result<>nil) and not result.Acquire then result:=nil;
  selLock.Leave;
 end;

{ Style rows }

function TrySwatch(const value:String8;allowBare:boolean;out color:cardinal):boolean;
 var
  s:String8;
  first,i:integer;
 begin
  s:=ExpandToken(value).Trim;
  if s='' then exit(false);
  first:=1;
  if s[1] in ['#','$'] then inc(first)
  else if not allowBare then exit(false);
  if (s='0') and allowBare then begin
   color:=0;
   exit(true);
  end;
  if not ((length(s)-first+1) in [3,4,6,8]) then exit(false);
  for i:=first to length(s) do
   if not (s[i] in ['0'..'9','A'..'F','a'..'f']) then exit(false);
  color:=ParseStyleColor(s);
  result:=true;
 end;

// Under the inspected window's lock. The inspector keeps strings and locations only.
procedure ReadStyle(block:TStyleBlock;out fields:TFieldRows;out entries:TStyleEntries);
 var
  refs,tokens:Strings8;
  i,row:integer;
  value:String8;
  named:TStyleBlock;

 function AddRow(const name,value:String8;edit:TFieldEdit;depth:integer):integer;
  begin
   result:=length(fields);
   SetLength(fields,result+1);
   SetLength(entries,result+1);
   fields[result].name:=name;
   fields[result].value:=value;
   fields[result].edit:=edit;
   fields[result].indent:=depth;
  end;

 procedure AddUnique(var list:Strings8;const name:String8);
  var
   item:String8;
  begin
   for item in list do
    if item=name then exit;
   list:=list+[name];
  end;

 procedure CollectTokens(const value:String8);
  var
   i,start:integer;
  begin
   i:=1;
   while i<=length(value) do
    if (value[i]='&') and ((i=1) or (value[i-1] in [#9,#10,#13,' ','(',','])) then begin
     inc(i);
     start:=i;
     while (i<=length(value)) and not (value[i] in [#9,#10,#13,' ',')',',',';']) do inc(i);
     if i>start then AddUnique(tokens,Copy(value,start,i-start).ToLower);
    end else
     inc(i);
  end;

 procedure AddAttrs(const attrs:TStyleAttrs;const path:String8;stateIndex,depth:integer;editable:boolean);
  var
   i,row:integer;
   key:String8;
   edit:TFieldEdit;
  begin
   edit:=TFieldEdit.ReadOnly;
   if editable then edit:=TFieldEdit.Text;
   for i:=0 to high(attrs) do begin
    key:=attrs[i].key;
    row:=AddRow(key,attrs[i].value,edit,depth);
    CollectTokens(attrs[i].value);
    if editable then begin
     entries[row].kind:=seAttr;
     entries[row].path:=path;
     entries[row].stateIndex:=stateIndex;
     entries[row].index:=i;
     if TrySwatch(attrs[i].value,(key='color') or key.EndsWith('-color') or
       (key='tint') or key.EndsWith('-tint') or (key='fill') or key.EndsWith('-fill'),
       fields[row].color) then fields[row].edit:=TFieldEdit.Color;
    end;
   end;
  end;

 procedure AddBlock(block:TStyleBlock;const path:String8;depth:integer;editable:boolean);
  var
   i,row:integer;
   edit:TFieldEdit;
  begin
   edit:=TFieldEdit.ReadOnly;
   if editable then edit:=TFieldEdit.Text;
   for i:=0 to high(block.refs) do begin
    row:=AddRow('Reference','@'+block.refs[i],edit,depth);
    entries[row].kind:=seRef;
    entries[row].path:=path;
    entries[row].index:=i;
    AddUnique(refs,block.refs[i]);
   end;
   AddAttrs(block.attrs,path,-1,depth,editable);
   for i:=0 to high(block.stateAttrs) do begin
    AddRow(':'+block.stateAttrs[i].stateName,'',TFieldEdit.Heading,depth);
    AddAttrs(block.stateAttrs[i].attrs,path,i,depth+1,editable);
   end;
   for i:=0 to high(block.parts) do begin
    AddRow(block.parts[i].name+' { }','',TFieldEdit.Heading,depth);
    AddBlock(block.parts[i].block,path+block.parts[i].name+'/',depth+1,editable);
   end;
  end;

 begin
  fields:=nil;
  entries:=nil;
  value:=block.activeStates;
  if value='' then value:='none';
  AddRow('Active states',value,TFieldEdit.ReadOnly,0);
  row:=AddRow('Add declaration','',TFieldEdit.Text,0);
  entries[row].kind:=seAdd;
  AddBlock(block,'',0,true);
  if length(refs)>0 then begin
   AddRow('Referenced styles','',TFieldEdit.Heading,0);
   named:=TStyleBlock.Create;
   try
    i:=0;
    while i<length(refs) do begin
     named.ParseText(Styles[refs[i]]);
     AddRow('@'+refs[i],'',TFieldEdit.Heading,1);
     AddBlock(named,'',2,false);
     inc(i);
    end;
   finally
    named.Free;
   end;
  end;
  if length(tokens)>0 then AddRow('Theme tokens (all windows)','',TFieldEdit.Heading,0);
  i:=0;
  while i<length(tokens) do begin
   value:=GetToken(tokens[i],'<undefined>');
   row:=AddRow('&'+tokens[i],value,TFieldEdit.Text,0);
   entries[row].kind:=seToken;
   if TrySwatch(value,false,fields[row].color) then fields[row].edit:=TFieldEdit.Color;
   CollectTokens(value);
   inc(i);
  end;
 end;

// Merge declarations while preserving existing blocks and their active states.
procedure MergeStyle(block,patch:TStyleBlock);
 var
  i,j,k,n:integer;
  name:String8;
  attr:TStyleAttr;
  part:TStyleBlock;
 begin
  for name in patch.refs do block.AddRef(name);
  for attr in patch.attrs do block.SetAttr(attr.key,attr.value);
  for i:=0 to high(patch.stateAttrs) do begin
   name:=patch.stateAttrs[i].stateName;
   j:=0;
   while (j<length(block.stateAttrs)) and (block.stateAttrs[j].stateName<>name) do inc(j);
   if j=length(block.stateAttrs) then begin
    SetLength(block.stateAttrs,j+1);
    block.stateAttrs[j].stateName:=name;
   end;
   for attr in patch.stateAttrs[i].attrs do begin
    k:=0;
    n:=length(block.stateAttrs[j].attrs);
    while (k<n) and (block.stateAttrs[j].attrs[k].key<>attr.key) do inc(k);
    if k=n then SetLength(block.stateAttrs[j].attrs,n+1);
    block.stateAttrs[j].attrs[k]:=attr;
   end;
  end;
  for i:=0 to high(patch.parts) do begin
   name:=patch.parts[i].name;
   part:=block.Part(name);
   if part=nil then begin
    n:=length(block.parts);
    SetLength(block.parts,n+1);
    part:=TStyleBlock.Create;
    block.parts[n].name:=name;
    block.parts[n].block:=part;
   end;
   MergeStyle(part,patch.parts[i].block);
  end;
  block.dirty:=true;
 end;

procedure WriteStyleEntry(block:TStyleBlock;const entry:TStyleEntry;const name,value:String8);
 var
  partName,s:String8;
  patch:TStyleBlock;
  i:integer;
 begin
  s:=value.Trim;
  if entry.kind=seToken then begin
   SetToken(Copy(name,2,length(name)-1),s);
   exit;
  end;
  if entry.kind=seAdd then begin
   if s='' then exit;
   patch:=TStyleBlock.Create;
   try
    patch.ParseText(s);
    if length(patch.refs)+length(patch.attrs)+length(patch.stateAttrs)+length(patch.parts)=0 then
     raise EWarning.Create('Enter a style declaration');
    MergeStyle(block,patch);
   finally
    patch.Free;
   end;
   exit;
  end;
  for partName in entry.path.Split('/') do
   if partName<>'' then block:=block.Part(partName);
  case entry.kind of
   seRef:begin
    if (s<>'') and (s[1]='@') then s:=Copy(s,2,length(s)-1);
    s:=s.Trim.ToLower;
    if s='' then begin
     Delete(block.refs,entry.index,1); // preserve precedence
    end else begin
     for i:=0 to high(block.refs) do
      if (i<>entry.index) and (block.refs[i]=s) then raise EWarning.Create('Style is already referenced');
     if (s.IndexOf(';',1)>0) or (s.IndexOf(' ',1)>0) then raise EWarning.Create('Enter one style name');
     block.refs[entry.index]:=s;
    end;
   end;
   seAttr:
    if entry.stateIndex<0 then begin
     if s='' then Delete(block.attrs,entry.index,1)
     else block.attrs[entry.index].value:=s;
    end else begin
     if s='' then Delete(block.stateAttrs[entry.stateIndex].attrs,entry.index,1)
     else block.stateAttrs[entry.stateIndex].attrs[entry.index].value:=s;
    end;
  end;
  block.dirty:=true;
 end;

{ Inspected window }

// UI roots of the window's scenes; under its lock
function TargetRoots(wnd:TWindow):TUIElements;
 var
  i,n:integer;
 begin
  result:=nil;
  n:=0;
  for i:=0 to high(wnd.scenes) do
   if (wnd.scenes[i] is TUIScene) and (TUIScene(wnd.scenes[i]).UI<>nil) then begin
    SetLength(result,n+1);
    result[n]:=TUIScene(wnd.scenes[i]).UI;
    inc(n);
   end;
 end;

// Scene headings have no element and cannot be selected. Keep inactive scenes
// inspectable and list active scenes first.
function BuildWindowTree(wnd:TWindow;const previous:TTreeRows):TTreeRows;
 const
  statusText:array[TSceneStatus] of String8=('frozen','background','active');
 var
  sc:TGameScene;
  root:TUIElement;
  row:TTreeRow;
  active,known:boolean;
  pass,count:integer;
 begin
  result:=nil;
  count:=0;
  for pass:=0 to 1 do
   for sc in wnd.scenes do begin
    if not (sc is TUIScene) then continue;
    active:=sc.status=TSceneStatus.ssActive;
    if active<>(pass=0) then continue;
    root:=TUIScene(sc).UI;
    if (root=nil) or root.deleted then continue;
    if count>=length(result) then SetLength(result,count*2+16);
    result[count].text:=sc.name+' ['+statusText[sc.status]+']';
    result[count].visible:=active;
    inc(count);

    // Open a newly initialized root once. Later refreshes respect manual collapse.
    known:=false;
    for row in previous do
     if (row.depth=1) and (row.element=root) then begin
      known:=true;
      break;
     end;
    if not known then SetExpanded(root,true);
    AppendTree(root,1,result,count);
   end;
  SetLength(result,count);
 end;

function IsInTarget(e:TUIElement;wnd:TWindow):boolean;
 var
  sc:TGameScene;
  root:TUIElement;
 begin
  if e=nil then exit(false);
  root:=e.GetRoot;
  for sc in wnd.scenes do
   if (sc is TUIScene) and (TUIScene(sc).UI=root) then exit(true);
  result:=false;
 end;

// Inspector's thread: inspect another window (wnd is held; nil - none)
procedure SetTarget(wnd:TWindow);
 var
  oldTarget:TWindow;
  oldPick:TUIElement;
 begin
  SetSelected(nil);
  selLock.Enter;
  oldTarget:=target;
  oldPick:=pendingPick;
  target:=wnd;
  pendingPick:=nil;
  selLock.Leave;
  if oldPick<>nil then oldPick.Release;
  if oldTarget<>nil then oldTarget.Release;
  if target<>nil then Log.Msg('UI inspector: inspecting window %s',[target.name]);
  expandedList:=nil;
  if inspScene<>nil then begin
   inspScene.SetStyleMode(false);
   inspScene.SetRows(nil);
   inspScene.shownElement:=nil;
   inspScene.tree.rows:=nil;
   inspScene.tree.ClearLines;
   inspScene.tree.scrollerV.SetValue(0);
   inspScene.lastError:='';
   inspScene.copyNoticeUntil:=0;
   inspScene.nextTreeTime:=0;
   inspScene.revealSelection:=false;
  end;
 end;

function InspectorMousePick(wnd:TWindow;pressed:boolean):boolean;
 var
  e,oldPick:TUIElement;
 begin
  if not pressed then begin
   result:=pickButtonHeld;
   pickButtonHeld:=false;
   exit;
  end;
  pickButtonHeld:=false;
  selLock.Enter;
  result:=target=wnd;
  selLock.Leave;
  if not result then exit;
  wnd.UpdateShiftState;
  if (wnd.shiftState and sscBaseMask)<>(sscCtrl or sscAlt) then exit(false);
  FindAnyElementAt(wnd.mousePos.x,wnd.mousePos.y,e);
  if e=nil then exit(false);
  selLock.Enter;
  try
   if (target<>wnd) or not e.Acquire then exit(false);
   oldPick:=pendingPick;
   pendingPick:=e;
  finally
   selLock.Leave;
  end;
  if oldPick<>nil then oldPick.Release;
  pickButtonHeld:=true;
  result:=true;
 end;

function InspectorNeedsRedraw(wnd:TWindow):boolean;
 begin
  selLock.Enter;
  result:=highlightDrawn or ((target=wnd) and (selected<>nil) and
    (CoreTime.Ticks-blinkStart<BLINK_DURATION_MS));
  selLock.Leave;
 end;

procedure DrawInspectorHighlight(wnd:TWindow);
 var
  elapsed:int64;
  e:TUIElement;
  r:TRect;
 begin
  highlightDrawn:=false;
  selLock.Enter;
  try
   if (target<>wnd) or (selected=nil) then exit;
   elapsed:=CoreTime.Ticks-blinkStart;
   if (elapsed>=BLINK_DURATION_MS) or ((elapsed div BLINK_STEP_MS) mod 2<>0) then exit;
   e:=selected;
   if not e.Acquire then exit;
  finally
   selLock.Leave;
  end;
  try
   if e.GetWindow<>wnd then exit;
   r:=e.GetPosOnScreen;
   if (r.Width<=0) or (r.Height<=0) then exit;
   draw.Rect(r.Left-1,r.Top-1,r.Right,r.Bottom,$FF16222C);
   draw.Rect(r.Left,r.Top,r.Right-1,r.Bottom-1,COLOR_HIGHLIGHT);
   highlightDrawn:=true;
  finally
   e.Release;
  end;
 end;

// Inspector's thread at every frame start (it queues itself again): lets go of the
// inspected window once it starts closing - otherwise the held window would make its
// close wait. `window` is the inspector's one: inspWindow is nil while it closes
procedure WatchCall(param:pointer);
 begin
  if (target<>nil) and (target.closing or window.closing) then SetTarget(nil);
  if not window.closing then window.QueueCall(WatchCall);
 end;

// Inspector's thread (TWindow.QueueCall): inspect the window passed in param (held)
procedure ShowCall(param:pointer);
 begin
  if window.closing then begin
   TWindow(param).Release;
   exit;
  end;
  SetTarget(TWindow(param));
 end;

{ TInspectorTree }

procedure DrawTree(elem:TUIElement);
 var
  tree:TInspectorTree;
  font:TFontHandle;
  i,y,x1,y1,x2,y2:integer;
  lineH,indent,scrollPos:single;
  x,mx,my,s:single;
  color:cardinal;
 begin
  tree:=elem as TInspectorTree;
  font:=tree.StyleFont;
  with tree.globalRect do begin x1:=left; y1:=top; x2:=right-1; y2:=bottom-1; end;
  draw.FillRect(x1,y1,x2,y2,COLOR_PANEL);
  lineH:=tree.lineHeight*tree.globalScale;
  indent:=tree.Indent*tree.globalScale;
  scrollPos:=tree.scrollerV.GetValue*tree.globalScale;
  gfx.clip.Rect(Rect(x1,y1,x2+1,y2+1));
  for i:=0 to high(tree.rows) do begin
   y:=y1+round(i*lineH-scrollPos);
   if y+lineH<y1 then continue;
   if y>y2 then break;
   if i=tree.selectedLine then draw.FillRect(x1,y,x2,round(y+lineH),COLOR_SELECTED)
   else if i=tree.hoverLine then draw.FillRect(x1,y,x2,round(y+lineH),COLOR_HOVER);
   with tree.rows[i] do begin
    if element=nil then begin
     draw.FillRect(x1,y,x2,round(y+lineH),COLOR_HOVER);
     if visible then color:=COLOR_NAME else color:=COLOR_DIM;
     txt.Write(font,x1+6,y+round(lineH*0.73),color,text);
     continue;
    end;
    x:=x1+4+depth*indent;
    // expand mark: a small triangle, right (collapsed) or down (expanded)
    if hasChildren then begin
     mx:=x+indent*0.5; my:=y+lineH*0.5; s:=lineH*0.18;
     if expanded then
      draw.FillTriangle(mx-s,my-s*0.6,mx+s,my-s*0.6,mx,my+s*0.8,COLOR_DIM,COLOR_DIM,COLOR_DIM)
     else
      draw.FillTriangle(mx-s*0.6,my-s,mx-s*0.6,my+s,mx+s*0.8,my,COLOR_DIM,COLOR_DIM,COLOR_DIM);
    end;
    if not visible then color:=COLOR_DIM
    else if not enabled then color:=COLOR_DISABLED
    else color:=COLOR_TEXT;
    txt.Write(font,x+indent,y+round(lineH*0.73),color,text);
   end;
  end;
  gfx.clip.Restore;
 end;

constructor TInspectorTree.Create(width,height:single;parent:TUIElement);
 begin
  inherited Create(width,height,parent,'_InspectorTree',ROW_HEIGHT);
  drawer:=DrawTree;
 end;

function TInspectorTree.Indent:single;
 begin
  result:=lineHeight*0.8;
 end;

procedure TInspectorTree.onMouseButtons(button:byte;state:boolean);
 var
  x:single;
  line:integer;
 begin
  if (button=1) and not state then exit; // select once, on press
  line:=hoverLine;
  if (button=1) and (line>=0) and (line<=high(rows)) and rows[line].hasChildren then begin
   x:=(curMouseX-globalRect.left)/globalScale-4;
   if (x>=rows[line].depth*Indent) and (x<(rows[line].depth+1)*Indent) then begin
    SetExpanded(rows[line].element,not rows[line].expanded);
    inspScene.nextTreeTime:=0;
    exit;
   end;
  end;
  inherited;
 end;

procedure TInspectorTree.SelectLine(line:integer);
 begin
  if (line>=0) and (line<=high(rows)) and (rows[line].element=nil) then exit;
  inherited;
  if (line>=0) and (line<=high(rows)) then inspScene.SelectElement(rows[line].element);
 end;

{ TInspectorTable }

procedure DrawTable(elem:TUIElement);
 var
  table:TInspectorTable;
  font:TFontHandle;
  i,y,x1,y1,x2,y2,xv,valueX:integer;
  lineH,scrollPos:single;
  valueColor:cardinal;
 begin
  table:=elem as TInspectorTable;
  font:=table.StyleFont;
  with table.globalRect do begin x1:=left; y1:=top; x2:=right-1; y2:=bottom-1; end;
  draw.FillRect(x1,y1,x2,y2,COLOR_PANEL);
  lineH:=table.lineHeight*table.globalScale;
  scrollPos:=table.scrollerV.GetValue*table.globalScale;
  xv:=x1+round(table.nameWidth*table.globalScale);
  gfx.clip.Rect(Rect(x1,y1,x2+1,y2+1));
  for i:=0 to high(table.fields) do begin
   y:=y1+round(i*lineH-scrollPos);
   if y+lineH<y1 then continue;
   if y>y2 then break;
   if i=table.hoverLine then draw.FillRect(x1,y,x2,round(y+lineH),COLOR_HOVER);
   with table.fields[i] do begin
    if edit=TFieldEdit.Heading then begin
     draw.FillRect(x1,y,x2,round(y+lineH),COLOR_HOVER);
     txt.Write(font,x1+6+round(indent*8*table.globalScale),y+round(lineH*0.73),COLOR_TEXT,name);
     continue;
    end;
    gfx.clip.Rect(Rect(x1,y1,xv-4,y2+1));
    txt.Write(font,x1+6+round(indent*8*table.globalScale),y+round(lineH*0.73),COLOR_NAME,name);
    gfx.clip.Restore;
    if edit in [TFieldEdit.Bool,TFieldEdit.Style] then continue;
    if i=inspScene.editRow then continue; // the editor covers it
    valueX:=xv;
    case edit of
     TFieldEdit.Ref:valueColor:=COLOR_REF;
     TFieldEdit.ReadOnly:valueColor:=COLOR_DIM;
     else valueColor:=COLOR_TEXT;
    end;
    if edit=TFieldEdit.Color then inc(valueX,round((SWATCH_WIDTH+4)*table.globalScale));
    if inspScene.styleMode and (inspScene.styleEntries[i].kind=seAdd) then
     txt.Write(font,valueX,y+round(lineH*0.73),COLOR_NAME,'key: value or @style')
    else
     txt.Write(font,valueX,y+round(lineH*0.73),valueColor,value);
   end;
  end;
  draw.Line(xv-4,y1,xv-4,y2,COLOR_HOVER);
  gfx.clip.Restore;
 end;

constructor TInspectorTable.Create(width,height:single;parent:TUIElement);
 begin
  inherited Create(width,height,parent,'_InspectorTable',ROW_HEIGHT);
  drawer:=DrawTable;
  nameWidth:=100;
 end;

procedure TInspectorTable.onMouseButtons(button:byte;state:boolean);
 var
  x:single;
  line:integer;
 begin
  inherited;
  line:=hoverLine;
  if (button<>1) or not state or (line<0) or (line>high(fields)) then exit;
  x:=(curMouseX-globalRect.left)/globalScale;
  if x<nameWidth then exit;
  case fields[line].edit of
   TFieldEdit.Ref:inspScene.SelectElement(fields[line].ref);
   TFieldEdit.Text,TFieldEdit.Enum,TFieldEdit.Color:inspScene.BeginEdit(line);
  end;
 end;

{ TInspectorEnumList }

procedure TInspectorEnumList.SelectLine(line:integer);
 begin
  inherited;
  if (line<0) or (line>high(lines)) or (inspScene.editRow<0) then exit;
  inspScene.Commit(inspScene.editRow,lines[line]);
  inspScene.EndEdit;
 end;

{ TInspectorStyleInfo }

procedure TInspectorStyleInfo.onUniChar(ch:Char32;scancode:byte);
 begin
 end;

function TInspectorStyleInfo.onKey(keycode:byte;pressed:boolean;shiftstate:byte):boolean;
 begin
  case TKey(keycode) of
   TKey.Left,TKey.Right,TKey.Home,TKey.EndKey,TKey.A,TKey.C:
    result:=inherited onKey(keycode,pressed,shiftstate);
   else result:=true;
  end;
 end;

{ TInspectorScene }

procedure EditorEnter(event:TEventStr;tag:TTag);
 begin
  inspScene.FinishEdit;
 end;

procedure EditorEscape(event:TEventStr;tag:TTag);
 begin
  inspScene.EndEdit;
 end;

constructor TInspectorScene.Create(wnd:TWindow);
 var
  w,h:single;
  button:TUIButton;
 begin
  inherited Create('_Inspector',true,wnd);
  editRow:=-1;
  UI.SetScale(OwnScale);
  UI.styleinfo:=UTF8.Format('%x',[COLOR_BACK]);
  UI.style.Assign('font-size:'+FONT_SIZE+';');
  w:=UI.clientWidth; h:=UI.clientHeight; // children are placed in the root's own (scaled) units
  button:=TUIButton.Create(60,STYLE_BAR_HEIGHT-4,UI,'_InspectorRefresh').Setup('Refresh');
  button.SetPos(4,PANEL_TOP);
  button.onClickMethod:=RefreshNow;
  button:=TUIButton.Create(22,STYLE_BAR_HEIGHT-4,UI,'_InspectorHelp').Setup('?');
  button.SetPos(68,PANEL_TOP);
  button.onClickMethod:=ShowHelp;
  tree:=TInspectorTree.Create(w*0.45-6,h-PANEL_TOP-STYLE_BAR_HEIGHT-4,UI);
  tree.SetPos(4,PANEL_TOP+STYLE_BAR_HEIGHT).SetAnchors(0,0,0.45,1);
  table:=TInspectorTable.Create(w*0.55-6,h-PANEL_TOP-4,UI);
  table.SetPos(w*0.45+2,PANEL_TOP).SetAnchors(0.45,0,1,1);

  styleButton:=TUIButton.Create(76,ROW_HEIGHT-2,table,'_InspectorEditStyle').Setup('Edit Style');
  styleButton.onClickMethod:=OpenStyle;
  styleButton.flags.visible:=false;
  backButton:=TUIButton.Create(46,STYLE_BAR_HEIGHT-4,UI,'_InspectorBack').Setup('Back');
  backButton.SetPos(table.position.x,PANEL_TOP).SetAnchors(0.45,0,0.45,0);
  backButton.onClickMethod:=BackToProperties;
  backButton.flags.visible:=false;
  infoButton:=TUIButton.Create(68,STYLE_BAR_HEIGHT-4,UI,'_InspectorStyleInfoButton').Setup('Style Info');
  infoButton.SetPos(backButton.position.x+backButton.width+4,PANEL_TOP).SetAnchors(0.45,0,0.45,0);
  infoButton.onClickMethod:=ToggleStyleInfo;
  infoButton.flags.visible:=false;
  copyStyleButton:=TUIButton.Create(74,STYLE_BAR_HEIGHT-4,UI,'_InspectorCopyStyle').Setup('Copy Style');
  copyStyleButton.SetPos(infoButton.position.x+infoButton.width+4,PANEL_TOP).SetAnchors(0.45,0,0.45,0);
  copyStyleButton.onClickMethod:=CopyStyle;
  copyStyleButton.flags.visible:=false;
  copyTokensButton:=TUIButton.Create(82,STYLE_BAR_HEIGHT-4,UI,'_InspectorCopyTokens').Setup('Copy Tokens');
  copyTokensButton.SetPos(copyStyleButton.position.x+copyStyleButton.width+4,PANEL_TOP).SetAnchors(0.45,0,0.45,0);
  copyTokensButton.onClickMethod:=CopyTokens;
  copyTokensButton.flags.visible:=false;

  styleInfoLine:=TInspectorStyleInfo.Create(table.size.x,ROW_HEIGHT,UI,'_InspectorStyleInfo');
  styleInfoLine.SetPos(table.position.x,PANEL_TOP+STYLE_BAR_HEIGHT).SetAnchors(0.45,0,1,0);
  styleInfoLine.defaultText:=UTF8.Decode('(empty styleInfo)');
  styleInfoLine.flags.visible:=false;

  editor:=TUIEditBox.Create(100,table.lineHeight,table,'_InspectorEditor');
  editor.sendSignals:=ssMajor;
  editor.flags.visible:=false;
  SetEventHandler('UI\_InspectorEditor\Enter',EditorEnter,emInstant);
  SetEventHandler('UI\_InspectorEditor\Escape',EditorEscape,emInstant);

  enumList:=TInspectorEnumList.Create(100,100,UI,'_InspectorEnum',ROW_HEIGHT);
  enumList.bgColor:=COLOR_BACK;
  enumList.textColor:=COLOR_TEXT;
  enumList.bgHoverColor:=COLOR_HOVER;
  enumList.bgSelColor:=COLOR_SELECTED;
  enumList.selTextColor:=COLOR_TEXT;
  enumList.autoSelectMode:=false;
  enumList.order:=$10000; // stay on top
  enumList.flags.visible:=false;
 end;

// UI scale of the inspector's own window. The app's UI scale follows the main window,
// and the app applies it to this window too after a DPI change: Process puts it back
function TInspectorScene.OwnScale:single;
 begin
  result:=TWindow(ownerWindow).canvasDPI/96;
 end;

function TInspectorScene.Process:boolean;
 var
  s:single;
 begin
  result:=inherited Process;
  s:=OwnScale;
  if abs(UI.scale-s)>0.001 then UI.SetScale(s);
  Refresh;
 end;

procedure TInspectorScene.Render;
 begin
  gfx.target.Clear(COLOR_BACK);
  inherited;
 end;

procedure TInspectorScene.UpdateWindowTitle(const title:String8);
 var
  caption:String8;
 begin
  caption:='UI Inspector - '+title;
  if caption=windowTitle then exit;
  windowTitle:=caption;
  TWindow(ownerWindow).SetCaption(string(caption));
 end;

procedure TInspectorScene.Refresh;
 var
  roots:TUIElements;
  rows:TTreeRows;
  fields:TFieldRows;
  entries:TStyleEntries;
  sel,pick:TUIElement;
  newTree,newFields:boolean;
  i:integer;
  title,snapshot,rawStyleInfo:String8;
  now:int64;
  rowTop,scrollPos:single;
 begin
  if target=nil then begin
   UpdateWindowTitle('Press Ctrl+Shift+I in the window to inspect');
   SetStyleMode(false);
   shownElement:=nil;
   tree.rows:=nil;
   if length(tree.lines)>0 then tree.ClearLines;
   SetRows(nil);
   exit;
  end;
  if not target.Lock then begin
   SetTarget(nil);
   exit;
  end;
  now:=CoreTime.Ticks;
  try
   sel:=SelectedElement;
   if (selected<>nil) and not IsInTarget(sel,target) then SetSelected(nil);
   selLock.Enter;
   pick:=pendingPick;
   pendingPick:=nil;
   selLock.Leave;
   if pick<>nil then
    try
     roots:=TargetRoots(target);
     SelectInTarget(roots,pick);
    finally
     pick.Release;
    end;
   sel:=SelectedElement;
   newTree:=now>=nextTreeTime;
   if newTree then rows:=BuildWindowTree(target,tree.rows);

   newFields:=true;
   if styleMode then begin
    newFields:=(sel<>shownElement) or (now>=nextStyleTime);
    if newFields then begin
     if sel<>nil then begin
      snapshot:=sel.style.GetText;
      rawStyleInfo:=sel.styleInfo;
      ReadStyle(sel.style,fields,entries);
     end;
     nextStyleTime:=now+STYLE_REFRESH_MS;
    end;
   end else begin
    // The check boxes are inspector controls. Only their changes are written to the target.
    if (sel<>nil) and (sel=shownElement) then
     for i:=0 to high(boxes) do
      if (boxes[i]<>nil) and (boxes[i].checked<>boxShown[i]) then
       try
        WriteField(sel,table.fields[i].name,String8(BoolToStr(boxes[i].checked,true)));
       except
        on e:Exception do lastError:=String8(e.Message);
       end;
    fields:=ReadFields(sel);
   end;
   title:=target.name;
   if sel<>nil then title:=title+'  >  '+ElementText(sel)
    else title:=title+'  >  Select in the tree or Ctrl+Alt+click in the app';
  finally
   target.Unlock;
  end;

  if newTree then begin
   nextTreeTime:=now+TREE_REFRESH_MS;
   tree.rows:=rows;
   SetLength(tree.lines,length(rows));
   for i:=0 to high(rows) do tree.lines[i]:=rows[i].text;
   tree.UpdateScroller;
  end;
  tree.selectedLine:=-1;
  for i:=0 to high(tree.rows) do
   if (sel<>nil) and (tree.rows[i].element=sel) then begin
    tree.selectedLine:=i;
    if revealSelection then begin
     rowTop:=i*tree.lineHeight;
     scrollPos:=tree.scrollerV.GetValue;
     if rowTop<scrollPos then tree.scrollerV.SetValue(rowTop)
     else if rowTop+tree.lineHeight>scrollPos+tree.clientHeight then
      tree.scrollerV.SetValue(rowTop+tree.lineHeight-tree.clientHeight);
    end;
    break;
   end;
  revealSelection:=false;

  if sel<>shownElement then begin
   SetRows(nil); // close any picker still open for the old element
   shownElement:=sel;
   propertiesScroll:=0;
   table.scrollerV.SetValue(0);
  end else if (editRow>=0) and editor.flags.visible and (FocusedElement<>editor) then begin
   FinishEdit;
   // The snapshot was taken before the edit was committed.
   if styleMode then newFields:=false;
  end;

  if newFields then begin
   if styleMode then begin
    styleText:=snapshot;
    styleEntries:=entries;
    if styleInfoLine.text<>rawStyleInfo then begin
     styleInfoLine.text:=rawStyleInfo;
     styleInfoLine.cursorPos:=0;
     styleInfoLine.selCount:=0;
     styleInfoLine.offset:=0;
    end;
   end;
   SetRows(fields);
  end;
  infoButton.flags.enabled:=sel<>nil;
  copyStyleButton.flags.enabled:=sel<>nil;
  copyTokensButton.flags.visible:=styleMode and (length(editedTokens)>0);
  styleInfoLine.flags.enabled:=sel<>nil;
  PlaceEditors;

  if lastError<>'' then title:=title+'   ! '+lastError
  else if now<copyNoticeUntil then title:=title+'   | '+copyNotice;
  UpdateWindowTitle(title);
 end;

procedure TInspectorScene.RefreshNow;
 begin
  FinishEdit;
  nextTreeTime:=0;
  nextStyleTime:=0;
  Refresh;
 end;

procedure DrawInspectorHelp(element:TUIElement);
 var
  r:TRect;
  font:TFontHandle;
  text:String8;
 begin
  if TUIHint(element).hiding then begin
   element.flags.visible:=false;
   exit;
  end;
  r:=element.globalRect;
  font:=element.StyleFont;
  text:=TUIHint(element).simpleText;
  r.Right:=Min(r.Right,r.Left+txt.Width(font,text)+16);
  draw.FillRect(r.Left,r.Top,r.Right-1,r.Bottom-1,COLOR_BACK);
  draw.Rect(r.Left,r.Top,r.Right-1,r.Bottom-1,COLOR_NAME);
  txt.Write(font,r.Left+8,(r.Top+r.Bottom+txt.Height(font)) div 2,COLOR_TEXT,
    text);
 end;

procedure TInspectorScene.ShowHelp;
 var
  hint:TUIHint;
  wnd:TWindow;
  x,y:integer;
 begin
  wnd:=TWindow(ownerWindow);
  TUIHint.Drop(wnd);
  hint:=TUIHint.Create(4,PANEL_TOP+STYLE_BAR_HEIGHT,PICK_HINT,UI);
  hint.drawer:=DrawInspectorHelp;
  hint.Resize(UI.clientWidth-8,STYLE_BAR_HEIGHT);
  hint.SetAnchors(0,0,1,0);
  hint.timer:=6000;
  hint.MakeCurrent;
  x:=wnd.mousePos.x;
  y:=wnd.mousePos.y;
  wnd.hint.area:=Rect(x-16,y-16,x+16,y+16);
 end;

// Keep the row controls (and an open picker) when only a value changes.
procedure TInspectorScene.SetRows(const fields:TFieldRows);
 var
  i:integer;
  rebuild:boolean;
 begin
  rebuild:=length(fields)<>length(table.fields);
  if not rebuild then
   for i:=0 to high(fields) do
    if (fields[i].name<>table.fields[i].name) or (fields[i].edit<>table.fields[i].edit) or
      (fields[i].indent<>table.fields[i].indent) then begin
     rebuild:=true;
     break;
    end;
  table.fields:=fields;
  if rebuild then begin
   EndEdit;
   for i:=0 to high(boxes) do
    if boxes[i]<>nil then boxes[i].Remove;
   for i:=0 to high(swatches) do
    if swatches[i]<>nil then begin
     swatches[i].Cancel;
     swatches[i].Remove;
    end;
   boxes:=nil;
   swatches:=nil;
   SetLength(boxes,length(fields));
   SetLength(swatches,length(fields));
   SetLength(boxShown,length(fields));
   SetLength(table.lines,length(fields));
   table.hoverLine:=-1;
   for i:=0 to high(fields) do begin
    table.lines[i]:=fields[i].name;
    case fields[i].edit of
     TFieldEdit.Bool:begin
      boxes[i]:=TUICheckBox.Create(table.lineHeight-4,table.lineHeight-4,table,'');
      boxes[i].Setup('',false);
      boxes[i].style.SetAttr('tick-color','$'+Conv.ToHex(COLOR_TEXT,8));
     end;
     TFieldEdit.Color:begin
      swatches[i]:=TInspectorColor.Create(SWATCH_WIDTH,table.lineHeight-2,table,
        '_InspectorColor'+Conv.ToStr(i));
      swatches[i].row:=i;
      swatches[i].onChange:=ColorChanged;
     end;
    end;
   end;
   table.UpdateScroller;
  end;
  for i:=0 to high(fields) do begin
   if boxes[i]<>nil then begin
    boxShown[i]:=fields[i].value='true';
    boxes[i].checked:=boxShown[i];
   end;
   if (swatches[i]<>nil) and not swatches[i].IsOpen and (swatches[i].color<>fields[i].color) then
    swatches[i].color:=fields[i].color;
  end;
 end;

procedure TInspectorScene.PlaceEditors;
 var
  i:integer;
  x,y,lineH,scrollPos:single;
  visible:boolean;
 begin
  table.nameWidth:=Min(100,table.clientWidth*0.46);
  if styleMode then table.nameWidth:=Min(154,table.clientWidth*0.48);
  lineH:=table.lineHeight;
  scrollPos:=table.scrollerV.GetValue;
  styleButton.flags.visible:=false;
  for i:=0 to high(table.fields) do begin
   y:=i*lineH-scrollPos;
   visible:=(y>-lineH) and (y<table.clientHeight);
   if boxes[i]<>nil then begin
    boxes[i].SetPos(table.nameWidth,y+2,false);
    boxes[i].flags.visible:=visible;
   end;
   if swatches[i]<>nil then begin
    swatches[i].SetPos(table.nameWidth,y+1,false);
    swatches[i].flags.visible:=visible;
    if not visible then swatches[i].Cancel;
   end;
   if table.fields[i].edit=TFieldEdit.Style then begin
    styleButton.SetPos(table.nameWidth,y+1,false);
    styleButton.flags.visible:=visible;
   end;
  end;
  if editRow<0 then exit;
  y:=editRow*lineH-scrollPos;
  x:=table.nameWidth;
  if swatches[editRow]<>nil then x:=x+SWATCH_WIDTH+4;
  editor.SetPos(x,y,false);
  editor.Resize(Max(0,table.clientWidth-x-8),lineH);
 end;

procedure TInspectorScene.BeginEdit(row:integer);
 var
  values:String8;
 begin
  if (editRow>=0) and editor.flags.visible then FinishEdit
   else EndEdit;
  editRow:=row;
  initialValue:=table.fields[row].value;
  if table.fields[row].edit=TFieldEdit.Enum then begin
   values:='';
   if (target<>nil) and target.Lock then
    try
     if SelectedElement=shownElement then values:=EnumValues(shownElement,table.fields[row].name);
    finally
     target.Unlock;
    end;
   enumList.SetLines(values.Split(','));
   enumList.selectedLine:=-1;
   enumList.Resize(table.clientWidth-table.nameWidth,length(enumList.lines)*enumList.lineHeight);
   enumList.SetPos(table.position.x+table.nameWidth,
     table.position.y+(row+1)*table.lineHeight-table.scrollerV.GetValue,false);
   enumList.flags.visible:=true;
   enumList.SetFocus;
   exit;
  end;
  editor.text:=initialValue;
  editor.defaultText:=default(String32);
  editor.hint:='';
  if styleMode then
   case styleEntries[row].kind of
    seAdd:begin
     editor.defaultText:=UTF8.Decode('key: value or @style');
     editor.hint:='Style syntax also supports :state { ... } and part { ... }';
    end;
    seAttr,seRef:editor.hint:='Clear the value to remove this declaration';
   end;
  editor.flags.visible:=true;
  PlaceEditors;
  editor.SetFocus;
  editor.SelectAll;
 end;

procedure TInspectorScene.FinishEdit;
 begin
  if (editRow>=0) and editor.flags.visible and (editor.text<>initialValue) then Commit(editRow,editor.text);
  EndEdit;
 end;

procedure TInspectorScene.EndEdit;
 begin
  editRow:=-1;
  editor.flags.visible:=false;
  enumList.flags.visible:=false;
 end;

procedure TInspectorScene.Commit(row:integer;const value:String8);
 var
  sel:TUIElement;
  name,token:String8;
 begin
  if (target=nil) or (row<0) or (row>high(table.fields)) then exit;
  if not target.Lock then exit;
  try
   sel:=SelectedElement;
   if (sel<>shownElement) or not IsInTarget(sel,target) then exit;
   name:=table.fields[row].name;
   lastError:='';
   try
    if styleMode then begin
     if sel.style.GetText<>styleText then raise EWarning.Create('Style changed while editing');
     WriteStyleEntry(sel.style,styleEntries[row],name,value);
     if styleEntries[row].kind=seToken then begin
      token:=Copy(name,2,length(name)-1);
      if not editedTokens.Contains(token) then editedTokens.Add(token);
     end;
     nextStyleTime:=0;
    end else
     WriteField(sel,name,value);
   except
    on e:Exception do lastError:=name+': '+String8(e.Message);
   end;
  finally
   target.Unlock;
  end;
 end;

procedure TInspectorScene.ColorChanged(sender:TUIColorButton;oldColor,newColor:cardinal);
 begin
  Commit(TInspectorColor(sender).row,'$'+Conv.ToHex(newColor,8));
 end;

procedure TInspectorScene.OpenStyle;
 begin
  if (shownElement=nil) or styleMode then exit;
  FinishEdit;
  SetStyleMode(true);
  Refresh;
 end;

procedure TInspectorScene.BackToProperties;
 begin
  FinishEdit;
  SetStyleMode(false);
  Refresh;
  table.scrollerV.SetValue(propertiesScroll);
  PlaceEditors;
 end;

procedure TInspectorScene.ToggleStyleInfo;
 begin
  FinishEdit;
  showStyleInfo:=not showStyleInfo;
  LayoutStylePanel;
 end;

procedure TInspectorScene.LayoutStylePanel;
 var
  offset:single;
 begin
  styleInfoLine.flags.visible:=styleMode and showStyleInfo;
  offset:=0;
  if styleMode then offset:=STYLE_BAR_HEIGHT;
  if styleInfoLine.flags.visible then offset:=offset+ROW_HEIGHT+4;
  table.SetPos(table.position.x,PANEL_TOP+offset,false);
  table.Resize(table.size.x,Max(0,UI.clientHeight-table.position.y-4));
 end;

procedure TInspectorScene.CopyStyle;
 var
  sel:TUIElement;
  value:String8;
 begin
  lastError:='';
  FinishEdit;
  if (lastError<>'') or (target=nil) or not target.Lock then exit;
  try
   sel:=SelectedElement;
   if (sel<>shownElement) or not IsInTarget(sel,target) then exit;
   value:=sel.style.GetText;
  finally
   target.Unlock;
  end;
  CopyText(value,'Style copied');
 end;

procedure TInspectorScene.CopyTokens;
 var
  token,value,code:String8;
 begin
  lastError:='';
  FinishEdit;
  if lastError<>'' then exit;
  code:='';
  for token in editedTokens do begin
   value:=GetToken(token).Replace('''','''''').Replace(#13,'''#13''').Replace(#10,'''#10''');
   code:=code+'SetToken('''+token.Replace('''','''''')+''', '''+value+''');'+#13#10;
  end;
  if code<>'' then CopyText(code,'Theme tokens copied');
 end;

procedure TInspectorScene.CopyText(const value,notice:String8);
 begin
  try
   Clipboard.SetText(value);
   copyNotice:=notice;
   copyNoticeUntil:=CoreTime.Ticks+2400;
  except
   on e:Exception do lastError:=String8(e.Message);
  end;
 end;

procedure TInspectorScene.SetStyleMode(enabled:boolean);
 begin
  if styleMode=enabled then exit;
  if enabled then propertiesScroll:=table.scrollerV.GetValue;
  SetRows(nil);
  styleMode:=enabled;
  styleEntries:=nil;
  styleText:='';
  nextStyleTime:=0;
  backButton.flags.visible:=enabled;
  infoButton.flags.visible:=enabled;
  copyStyleButton.flags.visible:=enabled;
  copyTokensButton.flags.visible:=enabled and (length(editedTokens)>0);
  LayoutStylePanel;
  styleButton.flags.visible:=false;
 end;

procedure TInspectorScene.SelectElement(e:TUIElement);
 var
  roots:TUIElements;
 begin
  if (target=nil) or (e=nil) then exit;
  if not target.Lock then exit;
  try
   roots:=TargetRoots(target);
   SelectInTarget(roots,e);
  finally
   target.Unlock;
  end;
 end;

procedure TInspectorScene.SelectInTarget(const roots:TUIElements;e:TUIElement);
 begin
  if not FindInTree(roots,e,true) then exit;
  if (e<>SelectedElement) and (editRow>=0) and editor.flags.visible and (editor.text<>initialValue) then
   Commit(editRow,editor.text);
  SetSelected(e);
  nextTreeTime:=0;
  revealSelection:=true;
 end;

{ Opening and closing }

// Any window's thread: open the inspector for this window
procedure OpenFor(wnd:TWindow);
 begin
  if (wnd=nil) or (wnd=inspWindow) then exit;
  if wnd.Acquire then Signal(OPEN_EVENT,TTag(wnd));
 end;

// A window with this name exists (a closed inspector keeps the name for a moment)
function WindowExists(const name:String8):boolean;
 var
  item:TWindow;
 begin
  for item in ListWindows do
   if SameText(item.name,name) then exit(true);
  result:=false;
 end;

// Control thread (queued): create the window if there is none, then inspect the window
// in tag (held) there
procedure OpenHandler(event:TEventStr;tag:TTag);
 var
  wnd,insp:TWindow;
  w,h,sw,sh:integer;
  scale:single;
  t:int64;
 begin
  wnd:=TWindow(tag);
  insp:=inspWindow; // the inspector's thread clears it when the window closes
  try
   if insp=nil then begin
    t:=CoreTime.Ticks+1000;
    while WindowExists(INSPECTOR_NAME) and (CoreTime.Ticks<t) do
     CoreTime.Sleep(10);
    // the size is given in real pixels: scale it by DPI, the content is scaled too
    scale:=systemPlatform.GetScreenDPI/96;
    systemPlatform.GetRealScreenSize(sw,sh);
    w:=Min(round(640*scale),round(sw*0.9));
    h:=Min(round(800*scale),round(sh*0.85));
    insp:=game.AddWindow('UI Inspector',w,h,INSPECTOR_NAME);
    inspScene:=TInspectorScene.Create(insp);
    inspScene.SetStatus(TSceneStatus.ssActive);
    insp.QueueCall(WatchCall);
    inspWindow:=insp;
   end;
  except
   on e:Exception do begin
    Log.Error('UI inspector: '+String8(e.Message));
    wnd.Release;
    exit;
   end;
  end;
  if not insp.QueueCall(ShowCall,wnd) then wnd.Release; // it is closing: open again later
 end;

// Window's thread: Ctrl+Shift+I opens the inspector for this window; in the inspector - closes it
procedure KbdHandler(event:TEventStr;tag:TTag);
 begin
  if (TKey(tag and $FF)<>TKey.I) or ((window.shiftState and sscBaseMask)<>sscCtrl+sscShift) then exit;
  if window=inspWindow then window.Terminate
   else OpenFor(window);
  game.SuppressKbdEvent;
 end;

// Inspector window's thread, it starts closing: let go of everything, the engine frees
// the window and the scene a moment later
procedure ClosedHandler(event:TEventStr;tag:TTag);
 begin
  if (inspWindow=nil) or (TWindow(tag)<>inspWindow) then exit;
  SetTarget(nil);
  inspScene:=nil;
  inspWindow:=nil;
  Log.Msg('UI inspector: closed');
 end;

procedure InspectorCmd(cmd:string8);
 begin
  OpenFor(window);
 end;

procedure InitInspector;
 begin
  SetEventHandler('KBD\KeyDown',KbdHandler,emInstant);
  SetEventHandler(OPEN_EVENT,OpenHandler,emQueued);
  SetEventHandler('ENGINE\WINDOW\CLOSED',ClosedHandler,emInstant);
  SetCmdFunc('INSPECTOR',opFirst,InspectorCmd);
 end;

initialization
 selLock.Init('UIInspector',30); // entered under a window lock (20)
end.
