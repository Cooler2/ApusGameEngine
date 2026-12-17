// Runtime tuner: a window with editors for the described variables of Apus.Publics
//
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
unit Apus.Engine.Tuner;
interface
 uses Apus.Core, Apus.Publics, Apus.Engine.UITypes, Apus.Engine.UIWidgets, Apus.Engine.UIColorPicker;

 type
  {$SCOPEDENUMS ON}
  TTunerEditor=(ReadOnly, // label: ReadOnly flag, or a type without a text form to edit
                Bool,     // check box
                Enum,     // combo box of ListValues
                Number,   // slider + edit box: a number with a range
                Color,    // color button: TVarTypeARGB
                Text);    // edit box: any other value
  {$SCOPEDENUMS OFF}

  TTunerWindow=class;

  // Row of one variable: caption, editor, reset button. Built and owned by TTunerWindow
  // (public for tests and custom hosts; the window recreates rows when the set changes).
  TTunerRow=class(TUIElement)
   varName:String8;
   info:TVarInfo;
   varClass:TVarClass;
   editor:TTunerEditor;
   title:TUILabel;
   slider:TUISlider;        // Number
   edit:TUIEditBox;         // Number, Text: Enter writes, a bad number is refused
   check:TUICheckBox;       // Bool
   combo:TUIComboBox;       // Enum
   colorBtn:TUIColorButton; // Color
   valueLabel:TUILabel;     // ReadOnly
   resetBtn:TUIToolButton;  // visible when the tuner changed the value
   constructor Create(owner_:TTunerWindow;width:single;const name_:String8;const info_:TVarInfo;vc:TVarClass);
   // Write through SetPublicValue; false - refused, the window status shows why
   function Apply(const value:String8):boolean;
   procedure Sync; // editors <- the variable (a focused edit box and a dragged slider are kept)
  private
   owner:TTunerWindow;
   values:Strings8;   // Enum: ListValues
   comboItem:integer; // Enum: the item set by Sync
   isInt:boolean;     // Number: integer variable
   function NumberText(v:single):String8;
   function DisplayText(const v:String8):String8;
   procedure EditEnter;
   procedure SliderChanging(sender:TUISlider);
   procedure SliderChange(sender:TUISlider);
   procedure CheckClick;
   procedure ColorPreview(sender:TUIColorButton;oldColor,newColor:cardinal);
   procedure ColorChange(sender:TUIColorButton;oldColor,newColor:cardinal);
   procedure ColorCancel(sender:TUIColorButton;oldColor,newColor:cardinal);
   procedure ResetClick;
  end;

  // Rows for the described variables (Apus.Publics) of the active groups, grouped under
  // collapsible headers. Editors by type: Bool - check box, Enum - combo box (ListValues),
  // a number with a range - slider + edit box, ARGB - color button, other - edit box,
  // ReadOnly - label. Writes go through SetPublicValue; a bad value keeps the old one and
  // shows the reason in the status line. Window thread only.
  TTunerWindow=class(TUIWindow)
   constructor Create(width,height:single;parent:TUIElement;name:String8='TunerWnd');
   // Groups shown: ';'-separated paths, a path covers its subgroups; '' - all. Cheap if unchanged
   procedure SetGroups(const groups:String8);
   // Poll, call regularly (the host scene does it): rebuild rows if the described/published
   // set changed, update values except the focused input
   procedure Refresh;
   // 'name=value' lines (console commands) of the variables edited by the tuner, '' - none
   function ChangedAsCommands:String8;
   // Back to the value before the first tuner edit; the row needn't be shown
   procedure ResetRow(const name:String8);
   function RowOf(const name:String8):TTunerRow; // nil - not shown
   function StatusText:String8; // the last error, '' - none
  private
   searchBox:TUIEditBox;
   copyBtn:TUIButton;
   list:TUIScrollable;
   bar:TUIScrollBar;
   status:TUILabel;
   statusMessage:String8;
   matchingCount:integer;
   rows:array of TTunerRow;
   rowKey:String8;      // what the rows are built for
   groupsText:String8;
   groupFilter:Strings8; // lower case
   collapsed:Strings8;   // lower case group paths
   editNames,editOrigins:Strings8; // variables edited by the tuner and their values before
   procedure ShowStatus(const msg:String8);
   procedure NoteEdit(const name,oldValue:String8);
   function EditIndex(const name:String8):integer;
   function GroupShown(const group:String8):boolean;
   procedure CopyChanged;
   procedure HeaderClick;
  end;

implementation
 uses SysUtils, Apus.Strings, Apus.Conv, Apus.Engine.API, Apus.Engine.DefaultStyle,
  Apus.Engine.Clipboard;

 const
  ROW_H=22;
  HEADER_H=20;
  PARAMETER_TEXT_STYLE='font-size:8';
  GROUP_TINTS:array[0..5] of String8=('amber','blue','green','rose','teal','violet');
  TOP_H=36;    // search line
  STATUS_H=24;
  SCROLL_W=12;
  INSET=8;
  RESET_W=20;
  NUMBER_EDIT_W=62;
  FLAT_BUTTON='radius:3; border-light:0; border-dark:0; fill-shade:none; text-shadow:none; ';

 type
  TEnumClass=class of TVarTypeEnum;

  TTunerHeader=class(TUIToolButton)
   group:String8;
   collapsed:boolean;
  end;

  TTunerEntry=record
   name:String8;
   info:TVarInfo;
   vc:TVarClass;
   hidden:boolean; // the group is collapsed
  end;

 procedure DrawTunerHeader(element:TUIElement);
  var
   x,y,s:single;
   ink:cardinal;
  begin
   DrawDefaultUI(element);
   x:=element.globalRect.Left+11*element.globalScale;
   y:=(element.globalRect.Top+element.globalRect.Bottom)*0.5;
   s:=3.5*element.globalScale;
   ink:=element.GetBlendedStyleColor('color');
   if TTunerHeader(element).collapsed then
    draw.FillTriangle(x-s*0.6,y-s,x-s*0.6,y+s,x+s*0.8,y,ink,ink,ink)
   else
    draw.FillTriangle(x-s,y-s*0.6,x+s,y-s*0.6,x,y+s*0.8,ink,ink,ink);
  end;

 function IsNumberClass(vc:TVarClass):boolean;
  begin
   result:=(vc.InheritsFrom(TVarTypeInteger) or vc.InheritsFrom(TVarTypeCardinal) or
     vc.InheritsFrom(TVarTypeSingle)) and not vc.InheritsFrom(TVarTypeARGB);
  end;

 function IsIntClass(vc:TVarClass):boolean;
  begin
   result:=vc.InheritsFrom(TVarTypeInteger) or vc.InheritsFrom(TVarTypeCardinal);
  end;

 function EditorOf(const info:TVarInfo;vc:TVarClass):TTunerEditor;
  begin
   if TVarInfoFlag.ReadOnly in info.flags then exit(TTunerEditor.ReadOnly);
   if vc.InheritsFrom(TVarTypeBool) then result:=TTunerEditor.Bool
   else if vc.InheritsFrom(TVarTypeEnum) then result:=TTunerEditor.Enum
   else if vc.InheritsFrom(TVarTypeARGB) then result:=TTunerEditor.Color
   else if IsNumberClass(vc) and info.HasRange then result:=TTunerEditor.Number
   else if vc.InheritsFrom(TVarTypeStruct) or vc.InheritsFrom(TVarTypeList) then result:=TTunerEditor.ReadOnly
   else result:=TTunerEditor.Text;
  end;

 // Strict number parsing: Conv.ToFloat/ToInt accept any text (as 0)
 function ParseNumber(st:String8;isInt:boolean;out v:double):boolean;
  var
   i:int64;
   fs:TFormatSettings;
  begin
   st:=st.Trim;
   if isInt then begin
    result:=TryStrToInt64(string(st),i);
    v:=i;
   end else begin
    fs:=FormatSettings;
    fs.DecimalSeparator:='.';
    st:=st.Replace(',','.');
    result:=TryStrToFloat(string(st),v,fs);
   end;
  end;

 function ComboOpen(combo:TUIComboBox):boolean;
  begin
   result:=(combo.frame<>nil) and combo.frame.flags.visible;
  end;

 function FlagsText(flags:TVarInfoFlags):String8;
  var
   f:TVarInfoFlag;
  begin
   result:='';
   for f:=low(TVarInfoFlag) to high(TVarInfoFlag) do
    if f in flags then result:=result+'1' else result:=result+'0';
  end;

 function ColorText(c:cardinal):String8;
  begin
   result:='$'+Conv.ToHex(c,8);
  end;

 // Entry order: by group, then by name
 function EntryLess(const a,b:TTunerEntry):boolean;
  var
   c:integer;
  begin
   c:=CompareText(string(a.info.group),string(b.info.group));
   if c=0 then c:=CompareText(string(a.name),string(b.name));
   result:=c<0;
  end;

{ TTunerRow }

 constructor TTunerRow.Create(owner_:TTunerWindow;width:single;const name_:String8;
   const info_:TVarInfo;vc:TVarClass);
  var
   x1,x2:single;
   text,tip:String8;
   step:single;
   scale:TVarScale;
   i:integer;
  begin
   inherited Create(width,ROW_H,owner_.list,'');
   styleInfo:=PARAMETER_TEXT_STYLE;
   owner:=owner_;
   varName:=name_;
   info:=info_;
   varClass:=vc;
   editor:=EditorOf(info,vc);
   isInt:=IsIntClass(vc);
   comboItem:=-1;
   x1:=round(width*0.4);
   x2:=width-RESET_W-4;

   text:=info.caption;
   if text='' then text:=varName;
   if info.units<>'' then text:=text+', '+info.units;
   tip:=info.hint;
   if tip<>'' then tip:=tip+#13#10;
   tip:=tip+varName;
   hint:=tip;
   title:=TUILabel.Create(x1-6,ROW_H,self,'');
   title.Setup(text);
   title.hint:=tip;
   title.SetPos(4,0,pivotTopLeft);
   title.SetAnchors(0,0,0.4,0);

   case editor of
    TTunerEditor.Number:begin
     step:=info.step;
     scale:=info.scale;
     if scale<>TVarScale.Linear then step:=0;
     if isInt and (step<1) then step:=1;
     slider:=TUISlider.Create(x2-x1-NUMBER_EDIT_W-4,ROW_H-6,self,'');
     slider.flags.canHaveFocus:=false;
     slider.Setup(info.minValue,info.maxValue,step,scale);
     slider.SetPos(x1,3,pivotTopLeft);
     slider.SetAnchors(0.4,0,1,0);
     slider.onChanging:=SliderChanging;
     slider.onChange:=SliderChange;
     edit:=TUIEditBox.Create(NUMBER_EDIT_W,ROW_H-2,self,'');
     edit.SetPos(x2,1,pivotTopRight);
     edit.SetAnchors(1,0,1,0);
    end;
    TTunerEditor.Text:begin
     edit:=TUIEditBox.Create(x2-x1,ROW_H-2,self,'');
     edit.SetPos(x1,1,pivotTopLeft);
     edit.SetAnchors(0.4,0,1,0);
    end;
    TTunerEditor.Bool:begin
     check:=TUICheckBox.Create(ROW_H-4,ROW_H-4,self,'');
     check.flags.canHaveFocus:=false;
     check.SetPos(x1,2,pivotTopLeft);
     check.SetAnchors(0.4,0,0.4,0);
     check.onClickMethod:=CheckClick;
    end;
    TTunerEditor.Enum:begin
     values:=TEnumClass(vc).ListValues.Split(',');
     combo:=TUIComboBox.Create(x2-x1,ROW_H-2,self,'');
     combo.flags.blurOnOutsidePress:=true;
     combo.popup.flags.canHaveFocus:=false;
     combo.popup.styleInfo:=PARAMETER_TEXT_STYLE;
     for i:=0 to high(values) do begin
      values[i]:=values[i].Trim;
      combo.AddItem(values[i]);
     end;
     combo.SetPos(x1,1,pivotTopLeft);
     combo.SetAnchors(0.4,0,1,0);
    end;
    TTunerEditor.Color:begin
     colorBtn:=TUIColorButton.Create(48,ROW_H-4,self,'');
     colorBtn.flags.canHaveFocus:=false;
     colorBtn.SetPos(x1,2,pivotTopLeft);
     colorBtn.SetAnchors(0.4,0,0.4,0);
     colorBtn.onPreview:=ColorPreview;
     colorBtn.onChange:=ColorChange;
     colorBtn.onCancel:=ColorCancel;
    end;
    TTunerEditor.ReadOnly:begin
     valueLabel:=TUILabel.Create(width-x1-4,ROW_H,self,'');
     valueLabel.SetPos(x1,0,pivotTopLeft);
     valueLabel.SetAnchors(0.4,0,1,0);
    end;
   end;
   if edit<>nil then begin
    edit.flags.blurOnOutsidePress:=true;
    edit.onEnter:=EditEnter;
    edit.selectOnFocus:=true;
   end;

   if editor<>TTunerEditor.ReadOnly then begin
    resetBtn:=TUIToolButton.Create(RESET_W,ROW_H-4,self,'');
    resetBtn.Setup('R');
    resetBtn.SetPos(width-2,2,pivotTopRight);
    resetBtn.SetAnchors(1,0,1,0);
    resetBtn.onClickMethod:=ResetClick;
    resetBtn.flags.visible:=false;
   end;
  end;

 function TTunerRow.NumberText(v:single):String8;
  var
   d:double;
  begin
   d:=v;
   if isInt then result:=Conv.ToStr(int64(round(v)))
    else result:=Conv.ToStr(d);
  end;

 // The value as the edit box shows it: numbers with a dot whatever the locale
 function TTunerRow.DisplayText(const v:String8):String8;
  begin
   if IsNumberClass(varClass) and not isInt then result:=Conv.ToStr(Conv.ToFloat(v))
    else result:=v;
  end;

 function TTunerRow.Apply(const value:String8):boolean;
  var
   p:pointer;
   vc:TVarClass;
   old:String8;
  begin
   result:=false;
   p:=FindVar(varName,vc);
   if (p=nil) or (vc=nil) then begin
    owner.ShowStatus(varName+' is not published');
    exit;
   end;
   old:=vc.GetValue(p);
   try
    SetPublicValue(p,vc,value);
   except
    on e:Exception do begin
     owner.ShowStatus(varName+': '+String8(e.Message));
     exit;
    end;
   end;
   owner.NoteEdit(varName,old);
   owner.ShowStatus('');
   result:=true;
  end;

 procedure TTunerRow.Sync;
  var
   p:pointer;
   vc:TVarClass;
   v,st:String8;
   i,idx:integer;
   c:cardinal;
  begin
   // a choice in the combo box (it has no handler of its own)
   if (combo<>nil) and (combo.curItem>=0) and (combo.curItem<>comboItem) and not ComboOpen(combo) then begin
    comboItem:=combo.curItem;
    if comboItem<=high(values) then Apply(values[comboItem]);
   end;
   p:=FindVar(varName,vc);
   if (p=nil) or (vc=nil) then exit;
   try
    v:=vc.GetValue(p);
   except
    on e:Exception do v:='<'+String8(e.Message)+'>';
   end;
   case editor of
    TTunerEditor.Number,TTunerEditor.Text:begin
     st:=DisplayText(v);
     if (FocusedElement<>edit) and (edit.text<>st) then edit.text:=st;
     if (slider<>nil) and not slider.IsDragging then slider.value:=Conv.ToFloat(v);
    end;
    TTunerEditor.Bool:check.checked:=SameText(v,'true');
    TTunerEditor.Enum:begin
     idx:=-1;
     for i:=0 to high(values) do
      if SameText(values[i],v) then idx:=i;
     if (idx<>comboItem) and not ComboOpen(combo) then begin
      comboItem:=idx;
      combo.curItem:=idx;
     end;
    end;
    TTunerEditor.Color:begin
     c:=cardinal(Conv.ToInt(v));
     if not colorBtn.IsOpen and (colorBtn.color<>c) then colorBtn.color:=c;
    end;
    TTunerEditor.ReadOnly:valueLabel.caption:=v;
   end;
   if resetBtn<>nil then begin
    idx:=owner.EditIndex(varName);
    resetBtn.flags.visible:=(idx>=0) and (owner.editOrigins[idx]<>v);
    if idx>=0 then resetBtn.hint:='Reset to '+owner.editOrigins[idx];
   end;
  end;

 procedure TTunerRow.EditEnter;
  var
   st:String8;
   v:double;
  begin
   st:=edit.text.Trim;
   if IsNumberClass(varClass) then begin
    if not ParseNumber(st,isInt,v) then begin
     owner.ShowStatus(title.caption+': "'+st+'" is not a number');
     exit;
    end;
    if isInt then st:=Conv.ToStr(int64(round(v)))
     else st:=Conv.ToStr(v);
   end;
   if Apply(st) then edit.text:=st;
  end;

 procedure TTunerRow.SliderChanging(sender:TUISlider);
  begin
   if FocusedElement<>edit then edit.text:=NumberText(sender.value);
   if not (TVarInfoFlag.ApplyOnRelease in info.flags) then Apply(NumberText(sender.value));
  end;

 procedure TTunerRow.SliderChange(sender:TUISlider);
  begin
   if TVarInfoFlag.ApplyOnRelease in info.flags then Apply(NumberText(sender.value));
  end;

 procedure TTunerRow.CheckClick;
  begin
   if check.checked then Apply('true') else Apply('false');
  end;

 procedure TTunerRow.ColorPreview(sender:TUIColorButton;oldColor,newColor:cardinal);
  begin
   if not (TVarInfoFlag.ApplyOnRelease in info.flags) then Apply(ColorText(newColor));
  end;

 procedure TTunerRow.ColorChange(sender:TUIColorButton;oldColor,newColor:cardinal);
  begin
   Apply(ColorText(newColor));
  end;

 procedure TTunerRow.ColorCancel(sender:TUIColorButton;oldColor,newColor:cardinal);
  begin
   if not (TVarInfoFlag.ApplyOnRelease in info.flags) then Apply(ColorText(oldColor)); // undo the previews
  end;

 procedure TTunerRow.ResetClick;
  begin
   owner.ResetRow(varName);
  end;

{ TTunerWindow }

 constructor TTunerWindow.Create(width,height:single;parent:TUIElement;name:String8);
  var
   w,h:single;
  begin
   inherited Create(width,height,true,parent,name,'Runtime Tuner');
   minW:=220; minH:=120;
   styleInfo:='fill:&tuner-surface; color:&text; border-width:1; border-color:&control-border; '+
     'header-fill:&overlay; header-line-color:&control-border; box-shadow:&shadow 0 3 8';
   w:=clientWidth; h:=clientHeight;

   searchBox:=TUIEditBox.Create(w-62-3*INSET,24,self,name+'\Search');
   searchBox.flags.blurOnOutsidePress:=true;
   searchBox.SetPos(INSET,6,pivotTopLeft);
   searchBox.SetAnchors(0,0,1,0);
   searchBox.defaultText:=UTF8.Decode('Search variables');
   searchBox.hint:='Filter rows by caption and name';

   copyBtn:=TUIButton.Create(62,24,self,name+'\Copy');
   copyBtn.flags.canHaveFocus:=false;
   copyBtn.Setup('Copy');
   copyBtn.styleInfo:=FLAT_BUTTON+'fill:&control; border-width:1; border-color:&control-border; '+
     ':hover { border-color:&focus; } :pressed { fill:&overlay; }';
   copyBtn.SetPos(w-INSET,6,pivotTopRight);
   copyBtn.SetAnchors(1,0,1,0);
   copyBtn.hint:='Copy the values changed by the tuner as console commands';
   copyBtn.onClickMethod:=CopyChanged;

   list:=TUIScrollable.Create(w-2*INSET-SCROLL_W,h-TOP_H-STATUS_H,self,name+'\List');
   list.SetPos(INSET,TOP_H,pivotTopLeft);
   list.SetAnchors(0,0,1,1);

   bar:=TUIScrollBar.CreateV(SCROLL_W,h-TOP_H-STATUS_H,self,name+'\Scroll');
   bar.SetPos(w-INSET,TOP_H,pivotTopRight);
   bar.SetAnchors(1,0,1,1);
   bar.styleInfo:='@edge-scrollbar';
   bar.autoHide:=true;
   bar.Link(list);

   status:=TUILabel.Create(w,STATUS_H,self,name+'\Status');
   status.SetPos(0,h,pivotBottomLeft);
   status.SetAnchors(0,1,1,1);
   status.padding.Left:=INSET;
   status.padding.Right:=INSET;
   status.styleInfo:='fill:&overlay; font-size:8';
   ShowStatus('');
  end;

 procedure TTunerWindow.SetGroups(const groups:String8);
  var
   i:integer;
  begin
   if groups=groupsText then exit;
   groupsText:=groups;
   groupFilter:=groups.ToLower.Split(';');
   for i:=0 to high(groupFilter) do groupFilter[i]:=groupFilter[i].Trim;
   if (length(groupFilter)=1) and (groupFilter[0]='') then groupFilter:=nil;
  end;

 function TTunerWindow.GroupShown(const group:String8):boolean;
  var
   g:String8;
   i:integer;
  begin
   if groupFilter=nil then exit(true);
   g:=group.ToLower;
   for i:=0 to high(groupFilter) do
    if (groupFilter[i]<>'') and ((g=groupFilter[i]) or g.StartsWith(groupFilter[i]+'/')) then exit(true);
   result:=false;
  end;

 procedure TTunerWindow.Refresh;
  var
   names:Strings8;
   entries:array of TTunerEntry;
   e:TTunerEntry;
   p:pointer;
   i,j,n:integer;
   search,key,lastGroup,tint:String8;
   y,w:single;
   header:TTunerHeader;
   row:TTunerRow;
  begin
   // the shown set
   search:=searchBox.text.Trim.ToLower;
   names:=ListDescribedVars;
   SetLength(entries,length(names));
   n:=0;
   for i:=0 to high(names) do begin
    if not GetVarInfo(names[i],e.info) then continue;
    p:=FindVar(names[i],e.vc);
    if (p=nil) or (e.vc=nil) then continue;
    if not GroupShown(e.info.group) then continue;
    if (search<>'') and (pos(search,names[i].ToLower)=0) and (pos(search,e.info.caption.ToLower)=0) then continue;
    e.name:=names[i];
    e.hidden:=collapsed.IndexOf(e.info.group.ToLower)>=0;
    // insertion by group, then name
    j:=n;
    while (j>0) and EntryLess(e,entries[j-1]) do begin
     entries[j]:=entries[j-1];
     dec(j);
    end;
    entries[j]:=e;
    inc(n);
   end;
   SetLength(entries,n);
   key:='';
   for i:=0 to n-1 do
    with entries[i] do
     key:=key+name+'|'+vc.ClassName+'|'+info.group+'|'+info.caption+'|'+info.units+'|'+info.hint+'|'+
      Conv.ToStr(info.minValue)+'|'+Conv.ToStr(info.maxValue)+'|'+Conv.ToStr(info.step)+'|'+
      Conv.ToStr(ord(info.scale))+'|'+FlagsText(info.flags)+'|'+Conv.ToStr(hidden)+#10;

   // rebuild
   if key<>rowKey then begin
    rowKey:=key;
    if (FocusedElement<>nil) and FocusedElement.HasParent(list) then SetFocusTo(nil);
    list.DeleteChildren;
    rows:=nil;
    y:=0; w:=list.clientWidth;
    lastGroup:=#0;
    for i:=0 to n-1 do begin
     if not SameText(entries[i].info.group,lastGroup) then begin
      lastGroup:=entries[i].info.group;
      tint:='';
      if lastGroup<>'' then begin
       header:=TTunerHeader.Create(w,HEADER_H,list,'');
       header.group:=lastGroup;
       header.collapsed:=entries[i].hidden;
       header.Setup(lastGroup);
       header.drawer:=DrawTunerHeader;
       tint:=GROUP_TINTS[(StrHash(lastGroup.ToLower) shr 16) mod length(GROUP_TINTS)];
       header.styleInfo:=FLAT_BUTTON+'fill:&tuner-group-'+tint+'; color:&tuner-group-text; '+
         'font-weight:bold; text-align:left; text-offset-x:21; border-width:1; border-color:$30000000; '+
         ':hover { color:&focus; }';
       header.SetPos(0,y,pivotTopLeft);
       header.SetAnchors(0,0,1,0);
       header.onClickMethod:=HeaderClick;
       y:=y+HEADER_H;
      end;
     end;
     if entries[i].hidden then continue;
     row:=TTunerRow.Create(self,w,entries[i].name,entries[i].info,entries[i].vc);
     if tint<>'' then row.styleInfo:=PARAMETER_TEXT_STYLE+'; fill:&tuner-group-row-'+tint;
     row.SetPos(0,y,pivotTopLeft);
     row.SetAnchors(0,0,1,0);
     y:=y+ROW_H;
     SetLength(rows,length(rows)+1);
     rows[high(rows)]:=row;
    end;
    list.SetupScrollers;
    matchingCount:=n;
    ShowStatus(statusMessage);
   end;

   for i:=0 to high(rows) do rows[i].Sync;
  end;

 procedure TTunerWindow.HeaderClick;
  var
   h:TUIElement;
   g:String8;
   i:integer;
  begin
   h:=TUIElement.sender;
   if not (h is TTunerHeader) then exit;
   g:=TTunerHeader(h).group.ToLower;
   i:=collapsed.IndexOf(g);
   if i>=0 then collapsed.Delete(i)
    else collapsed.Add(g);
   // the rows are rebuilt by the next Refresh: not inside the header's own click
  end;

 function TTunerWindow.RowOf(const name:String8):TTunerRow;
  var
   i:integer;
  begin
   for i:=0 to high(rows) do
    if SameText(rows[i].varName,name) then exit(rows[i]);
   result:=nil;
  end;

 function TTunerWindow.EditIndex(const name:String8):integer;
  var
   i:integer;
  begin
   for i:=0 to high(editNames) do
    if SameText(editNames[i],name) then exit(i);
   result:=-1;
  end;

 procedure TTunerWindow.NoteEdit(const name,oldValue:String8);
  begin
   if EditIndex(name)>=0 then exit;
   editNames.Add(name);
   editOrigins.Add(oldValue);
  end;

 procedure TTunerWindow.ResetRow(const name:String8);
  var
   i:integer;
  begin
   i:=EditIndex(name);
   if i<0 then exit;
   try
    SetPublicValue(editNames[i],editOrigins[i]);
    ShowStatus('');
   except
    on e:Exception do begin
     ShowStatus(name+': '+String8(e.Message));
     exit;
    end;
   end;
   editNames.Delete(i);
   editOrigins.Delete(i);
  end;

 function TTunerWindow.ChangedAsCommands:String8;
  var
   i:integer;
   p:pointer;
   vc:TVarClass;
   v:String8;
  begin
   result:='';
   for i:=0 to high(editNames) do begin
    p:=FindVar(editNames[i],vc);
    if (p=nil) or (vc=nil) then continue;
    v:=vc.GetValue(p);
    if v=editOrigins[i] then continue;
    result:=result+editNames[i]+'='+v+#13#10;
   end;
  end;

 procedure TTunerWindow.CopyChanged;
  var
   st:String8;
  begin
   st:=ChangedAsCommands;
   if st='' then begin
    ShowStatus('Nothing changed');
    exit;
   end;
   Clipboard.SetText(st);
  end;

 procedure TTunerWindow.ShowStatus(const msg:String8);
  begin
   statusMessage:=msg;
   if msg='' then begin
    status.style.SetAttr('color','&text-muted');
    if matchingCount=1 then status.caption:='1 variable'
     else status.caption:=Conv.ToStr(matchingCount)+' variables';
   end else begin
    status.style.SetAttr('color','&text');
    status.caption:=msg;
   end;
  end;

 function TTunerWindow.StatusText:String8;
  begin
   result:=statusMessage;
  end;

end.
