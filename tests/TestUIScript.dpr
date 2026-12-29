// Tests of the UI element fields published for the console (Apus.Engine.UIScript):
// each field is written by a console command and read back from the element itself
{$APPTYPE CONSOLE}
program TestUIScript;
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  SysUtils,
  Apus.Core,
  Apus.Strings,
  Apus.Publics,
  Apus.Engine.CmdProc,
  Apus.Engine.UITypes,
  Apus.Engine.UIWidgets,
  Apus.Engine.UIScript;

{$I ..\Base\tests\Test.inc}

var
  box:TUIElement;
  btn:TUIButton;
  edit:TUIEditBox;
  img:TUIImage;
  list:TUIListBox;
  bar:TUIScrollBar;
  lbl:TUILabel;

// Value of a published variable as the console shows it ('?' operator)
function Ask(const name:String8):String8;
 var
  v:pointer;
  vc:TVarClass;
 begin
  v:=FindVar(name,vc);
  if (v=nil) or (vc=nil) then exit('<undefined>');
  result:=vc.GetValue(v);
 end;

// Field list of a published element, as the inspector gets it
function FieldsOf(const name:String8):String8;
 var
  v:pointer;
  vc:TVarClass;
 begin
  v:=FindVar(name,vc);
  if (v=nil) or not vc.InheritsFrom(TVarTypeStruct) then exit('<undefined>');
  result:=','+TVarClassStruct(vc).ListFieldsOf(v)+',';
 end;

// Names from the element's field list that GetField does not resolve
function UnresolvedFields(const name:String8):String8;
 var
  v,f:pointer;
  vc,fc:TVarClass;
  list:Strings8;
  i:integer;
 begin
  result:='';
  v:=FindVar(name,vc);
  list:=TVarClassStruct(vc).ListFieldsOf(v).Split(',');
  for i:=0 to high(list) do begin
   f:=TVarClassStruct(vc).GetField(v,list[i],fc);
   if (f=nil) or (fc=nil) then result:=result+name+'.'+list[i]+' ';
  end;
 end;

function Near(a,b:single):boolean;
 begin
  result:=abs(a-b)<0.001;
 end;

procedure TestStrings;
 var
  hint,text:String8;
 begin
  StartTest('String fields');
  // expected values in variables: a non-ASCII literal compared directly is converted at
  // run time, which gives '?' without cwstring (Linux)
  hint:='Привет';
  text:='Текст';
  ExecCmd('TBtn.caption="Hello"');
  Check(btn.caption='Hello','caption: '+btn.caption);
  ExecCmd('TBtn.hint="Привет"');
  Check(btn.hint=hint,'hint keeps UTF-8: '+btn.hint);
  ExecCmd('TImg.src="res/pic"');
  Check(img.src='res/pic','image src: '+img.src);
  ExecCmd('TEdit.text="Текст"');
  Check(UTF8.Encode(edit.realText)=text,'edit box text'); // String32 is an array: = compares pointers
  Check(Ask('TEdit.text')=text,'edit box text reads back: '+Ask('TEdit.text'));
  EndTest;
 end;

procedure TestNumbers;
 begin
  StartTest('Numeric fields');
  btn.cursor:=-1; // all bits set: a write of the low half only would leave the high half
  ExecCmd('TBtn.cursor=5');
  Check(btn.cursor=5,'cursor is written whole');
  ExecCmd('TBox.width=12.5');
  Check(Near(box.size.x,12.5),'width takes a fraction (decimal separator ","): '+Ask('TBox.width'));
  ExecCmd('TList.lineheight=17');
  Check(Near(list.lineHeight,17),'list line height');
  ExecCmd('TBar.min=2');
  Check(Near(bar.min,2),'scroll bar min');
  ExecCmd('TBar.max=50');
  Check(Near(bar.max,50),'scroll bar max');
  ExecCmd('TBar.pagesize=10');
  Check(Near(bar.pagesize,10),'scroll bar page size');
  ExecCmd('TBox.anchors.x2=0.5');
  Check(Near(box.anchors.x2,0.5),'anchors field');
  EndTest;
 end;

procedure TestComputed;
 begin
  StartTest('Computed and flag fields');
  box.Resize(100,40);
  Check(Ask('TBox.clientheight')='40','client height: '+Ask('TBox.clientheight'));
  ExecCmd('TBox.clipchildren=false');
  Check(box.flags.dontClipChildren,'clipchildren=false: children are not clipped');
  ExecCmd('TBox.parentclip=false');
  Check(box.flags.noParentClip,'parentclip=false: not clipped by the parent');
  ExecCmd('TBox.color=$FF112233');
  Check(box.style.GetValue('color')='$FF112233','color: '+box.style.GetValue('color'));
  ExecCmd('TBox.font=Arial');
  Check(box.style.GetValue('font')='Arial','font goes to the style');
  Check(Ask('TBox.children')='[0:TUIButton(''TBtn'')]','children: '+Ask('TBox.children'));
  EndTest;
 end;

procedure TestFieldList;
 type
  TEnumClass=class of TVarTypeEnum;
 var
  v:pointer;
  vc:TVarClass;
  st:String8;
 begin
  StartTest('Field list');
  st:=UnresolvedFields('TBox')+UnresolvedFields('TBtn')+UnresolvedFields('TEdit')+
    UnresolvedFields('TImg')+UnresolvedFields('TList')+UnresolvedFields('TBar')+UnresolvedFields('TLbl');
  Check(st='','every listed field resolves: '+st);
  Check(pos(',caption,',FieldsOf('TBox'))>0,'common field is listed');
  Check(pos(',pressed,',FieldsOf('TBtn'))>0,'button field is listed for a button');
  Check(pos(',pressed,',FieldsOf('TBox'))=0,'button field is not listed for an element');
  Check(Ask('TBox.pressed')='<undefined>','button field does not resolve for an element');
  v:=FindVar('TBox',vc);
  st:=','+TVarClassStruct(vc).ListFields+',';
  Check((pos(',visible,',st)>0) and (pos(',pressed,',st)=0),'ListFields: fields of any element only');
  Check(Ask('TBox.parent')='nil','no parent: nil');
  Check(Ask('TBtn.parent')='TUIElement(''TBox'')','parent is shown by name: '+Ask('TBtn.parent'));
  Check(pos('parent:TUIElement(''TBox'')',Ask('TBtn'))>0,'element dump shows the parent by name');
  ExecCmd('TBtn.parent.width=120');
  Check(Near(box.size.x,120),'field of the parent is written through the reference');
  ExecCmd('TBox.children[0].caption="Kid"');
  Check(btn.caption='Kid','field of a child is written through the reference');
  v:=FindVar('TLbl.align',vc);
  Check((v<>nil) and vc.InheritsFrom(TVarTypeEnum) and
    (TEnumClass(vc).ListValues='Left,Right,Center,Justify'),'alignment lists its values');
  EndTest;
 end;

begin
  FormatSettings.DecimalSeparator:=','; // as on a Russian Windows
  box:=TUIElement.Create(100,40,nil,'TBox');
  btn:=TUIButton.Create(50,20,box,'TBtn');
  edit:=TUIEditBox.Create(100,20,nil,'TEdit');
  img:=TUIImage.Create(10,10,nil,'TImg','');
  list:=TUIListBox.Create(100,100,nil,'TList',20);
  bar:=TUIScrollBar.Create(10,100,nil,'TBar');
  lbl:=TUILabel.Create(50,20,nil,'TLbl');
  TestStrings;
  TestNumbers;
  TestComputed;
  TestFieldList;
  StartTest('Shorter edit text');
  edit.text:='shorten.praw';
  edit.cursorPos:=12;
  edit.selStart:=8;
  edit.selCount:=4;
  edit.text:='shorten.png';
  Check((edit.cursorPos=11) and (edit.selStart=8) and (edit.selCount=3),'extension selection clipped');
  edit.text:='';
  Check((edit.cursorPos=0) and (edit.selStart=0) and (edit.selCount=0),'empty selection');
  EndTest;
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
