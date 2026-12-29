// Debug scene: tool windows over the game - the console (command interpreter, log view)
// and the tuner of published variables (Apus.Engine.Tuner). One tool is visible at a time,
// each keeps its own geometry. Win+[~] - console, Ctrl+[~] - tuner: the key of the visible
// tool hides the scene, the key of the other one switches to it.
//
// Copyright (C) 2004 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
unit Apus.Engine.DebugScene;
interface
 uses Apus.Core, Apus.Engine.API, Apus.Engine.UI, Apus.Engine.UIScene, Apus.Engine.Tuner;
type
 {$SCOPEDENUMS ON}
 TDebugTool=(None,Console,Tuner);
 {$SCOPEDENUMS OFF}

 TDebugScene=class(TUIScene)
  tuner:TTunerWindow;
  constructor Create;
  procedure ShowTool(tool:TDebugTool); // show one tool window, hide the other; None - hide the scene
  function VisibleTool:TDebugTool;     // None - the scene is hidden
  procedure ScrollToEnd; // console: to the newest line
  procedure ApplyStatus(status:TSceneStatus); override;
  function Process:boolean; override;
  function AcceptsKeyboardInput:boolean; override;
 private
  editbox:TUIEditBox;
  scroll:TUIScrollBar;
  img:TUIImage;
  wnd:TUIWindow; // console
  severityBox:TUIComboBox;
  tool:TDebugTool; // the tool shown when the scene is active
  scrollToNewest:boolean;
  defWidth,defHeight:integer; // default console window size, for the reset-on-show safety net
  procedure ResetWindowIfOffscreen(w:TUIWindow;defW,defH:single);
  procedure ToolShown;
 end;

var
 debugScene:TDebugScene;

 procedure AddDebugScene;
 // Groups shown by the tuner: ';'-separated paths, a path covers its subgroups; '' - all.
 // Cheap: may be called every frame (e.g. by game mode)
 procedure SetTunerGroups(const groups:String8);

implementation
 uses SysUtils, Classes, Apus.Strings, Apus.EventMan, Apus.Lib, Apus.Log,
  Apus.Engine.Clipboard,
  Apus.Engine.Types,
  Apus.Engine.UIWidgets, Apus.Engine.UITypes, Apus.Engine.UIShapes,
  Apus.Engine.CmdProc;

 const
  CON_BUFFER_SIZE=2048; // max console lines kept in memory
  CON_LINE_HEIGHT=19;   // base rendered line height (px) before UI scale
  CON_TEXT_SIZE=8.5;    // base console font size before UI scale
  CON_SCROLL_W=12;
  TUNER_INITIAL_H=360;
  CON_OVERLAY_H=22;     // filter button height (px) at top of the text area
  // The log uses a fixed dark palette. Keep its controls independent of the
  // application's theme too, including the popup that moves to the UI root.
  CON_FRAME='border-width:1; border-color:$FF60748A; radius:3; ';
  CON_FOCUS=':focused { border-color:$FF9FCBFF; } ';
  CON_SELECTION='selection-fill:$FF325F94; selection-color:$FFFFFFFF; ';
  CON_INPUT=CON_FRAME+CON_FOCUS+CON_SELECTION+
    'fill:$FF151E28; color:$FFE0FFD0; placeholder-color:$FFA4B4C4; '+
    'caret-color:$FF9FCBFF; caret-width:1.5; :hover { border-color:$FF9FCBFF; }';
  CON_BUTTON=CON_FRAME+CON_FOCUS+
    'font-size:7.5; fill:$FF303A46; color:$FFE8F7FF; fill-shade:none; '+
    ':hover { fill:$FF445668; color:$FFFFFFFF; } '+
    ':checked { fill:$FF325F94; color:$FFFFFFFF; } '+
    ':pressed { fill:$FF5A6F84; color:$FFFFFFFF; }';
  CON_SCROLL='@edge-scrollbar; color:$FFA4B4C4; track-color:0; active-color:$FF9FCBFF; '+
    ':hover { color:$FFE8F7FF; track-color:$C0303A46; }';

  // Line colors: color = f(kind, level). Two families by source:
  //  - log/diagnostics: neutral->warm severity ramp (minor grey ... hot red);
  //  - command I/O: cool/vivid (clearly not a log line).
  CON_COLOR_DEBUG:cardinal =$FF7896B8; // diag Debug  - dim blue (least important)
  CON_COLOR_INFO:cardinal  =$FF9FCBFF; // diag Info   - clear blue
  CON_COLOR_NORMAL:cardinal=$FFC6E8FF; // diag Normal - readable cyan (default)
  CON_COLOR_FORCED:cardinal=$FFF2F2F2; // diag Forced - bright white (important, not a problem)
  CON_COLOR_WARN:cardinal  =$FFF2C24E; // diag Warn   - amber
  CON_COLOR_ERROR:cardinal =$FFFF6A4D; // diag Error  - red-orange
  CON_COLOR_FATAL:cardinal =$FFFF3B30; // diag Fatal  - bright red (most important)
  CON_COLOR_ECHO:cardinal  =$FF7CC4FF; // command echo (user input)  - sky blue
  CON_COLOR_CMD:cardinal   =$FF86E8B0; // command result             - mint green
  CON_COLOR_CMDERR:cardinal=$FFFFA53C; // command failed / eval error - orange

 type
  TConsoleOutput=class(TUIImage)
   procedure SetupScrollers; override;
  end;

  TConsoleLine=record
   text:String8;
   level:TSeverity;     // for diagnostics; command I/O uses kind for coloring
   kind:TConsoleKind;   // Diag / Command / CmdError / Echo
   stamp:TDateTime;     // capture time, for the timestamp toggle (F1)
  end;

 var
  cmdList:TStringList;
  cmdPos:integer;
  // Console line ring buffer. Written by any thread via the log mirror or command
  // sink, read by the render thread in DrawContent — guarded by conLock.
  conLock:TLock;
  conBuf:array[0..CON_BUFFER_SIZE-1] of TConsoleLine;
  conCount:integer;     // lines currently stored (<=CON_BUFFER_SIZE)
  conHead:integer;      // index where the next line will be written
  conCaptureLevel:TSeverity=TSeverity.Normal; // min severity captured from the log
  showTimestamps:boolean=false; // Ctrl+Alt+1: prepend per-line capture time (toggled via overlay)
  visibleSeverity:TSeverity=TSeverity.Normal; // display threshold for diagnostic lines

 // Rendered console line height in pixels at the given UI scale.
 function ConLineHeight(scale:single):integer;
  begin
   result:=round(CON_LINE_HEIGHT*scale);
  end;

 procedure SetVisibleSeverity(sev:TSeverity);
  begin
   visibleSeverity:=sev;
   conCaptureLevel:=sev;
   if (debugScene<>nil) and (debugScene.severityBox<>nil) then
    debugScene.severityBox.SetCurItemByTag(ord(sev));
  end;

 procedure ChangeVisibleSeverity(delta:integer);
  var
   n:integer;
  begin
   n:=ord(visibleSeverity)+delta;
   n:=Clamp(n,ord(TSeverity.Debug),ord(TSeverity.Fatal));
   SetVisibleSeverity(TSeverity(n));
  end;

 // Short capture-time prefix for the timestamp toggle.
 function StampStr(t:TDateTime):String8;
  begin
   result:=String8(FormatDateTime('hh:nn:ss ',t));
  end;

 // Append a line to the ring buffer (thread-safe).
 procedure ConsoleAddLine(const text:String8;level:TSeverity;kind:TConsoleKind);
  begin
   conLock.Enter;
   try
    conBuf[conHead].text:=text;
    conBuf[conHead].level:=level;
    conBuf[conHead].kind:=kind;
    conBuf[conHead].stamp:=CoreTime.Now;
    conHead:=(conHead+1) mod CON_BUFFER_SIZE;
    if conCount<CON_BUFFER_SIZE then inc(conCount);
   finally
    conLock.Leave;
   end;
  end;

 // Flush the console ring buffer (the `clear` command).
 procedure ConsoleClear;
  begin
   conLock.Enter;
   try
    conCount:=0;
    conHead:=0;
   finally
    conLock.Leave;
   end;
  end;

 procedure ClearCmd(cmd:string8);
  begin
   ConsoleClear;
  end;

 function SeverityName(sev:TSeverity):String8;
  begin
   case sev of
    TSeverity.Debug:result:='debug';
    TSeverity.Info:result:='info';
    TSeverity.Normal:result:='normal';
    TSeverity.Forced:result:='forced';
    TSeverity.Warn:result:='warn';
    TSeverity.Error:result:='error';
    TSeverity.Fatal:result:='fatal';
    else result:='?';
   end;
  end;

 function ParseSeverity(const s:String8;out sev:TSeverity):boolean;
  begin
   result:=true;
   if s='debug' then sev:=TSeverity.Debug
   else if s='info' then sev:=TSeverity.Info
   else if s='normal' then sev:=TSeverity.Normal
   else if s='forced' then sev:=TSeverity.Forced
   else if (s='warn') or (s='warning') then sev:=TSeverity.Warn
   else if s='error' then sev:=TSeverity.Error
   else if s='fatal' then sev:=TSeverity.Fatal
   else result:=false;
  end;

 // `loglevel [sev]` reads or sets the console severity threshold (non-retrospective:
 // hidden low-severity lines are not stored in the bounded ring).
 procedure LogLevelCmd(cmd:string8);
  var
   arg:String8;
   p:integer;
   sev:TSeverity;
  begin
   arg:=cmd;
   p:=pos(' ',arg);
   if p=0 then arg:='' else delete(arg,1,p); // drop the operator word
   arg:=arg.Trim.ToLower;
   if arg='' then begin
    CmdOutput('Console severity level: '+SeverityName(conCaptureLevel),TConsoleKind.Command);
    exit;
   end;
   if not ParseSeverity(arg,sev) then
    raise EWarning.Create('Unknown severity: '+arg+' (debug|info|normal|warn|error|fatal)');
   SetVisibleSeverity(sev);
   CmdOutput('Console severity level set to '+SeverityName(sev),TConsoleKind.Command);
  end;

 // Resolve a line color from its kind and severity.
 function ConsoleColor(const line:TConsoleLine):cardinal;
  begin
   case line.kind of
    TConsoleKind.Command:result:=CON_COLOR_CMD;
    TConsoleKind.CmdError:result:=CON_COLOR_CMDERR;
    TConsoleKind.Echo:result:=CON_COLOR_ECHO;
    else begin // Diag - severity gradient
     case line.level of
      TSeverity.Debug:result:=CON_COLOR_DEBUG;
      TSeverity.Info:result:=CON_COLOR_INFO;
      TSeverity.Forced:result:=CON_COLOR_FORCED;
      TSeverity.Warn:result:=CON_COLOR_WARN;
      TSeverity.Error:result:=CON_COLOR_ERROR;
      TSeverity.Fatal:result:=CON_COLOR_FATAL;
      else result:=CON_COLOR_NORMAL; // Normal
     end;
    end;
   end;
  end;

 // Display filter: command I/O is always visible, diagnostics use the active severity.
 function ConsoleLineVisible(const line:TConsoleLine):boolean;
  begin
   case line.kind of
    TConsoleKind.Command,
    TConsoleKind.Echo,
    TConsoleKind.CmdError:result:=true;
    else begin // Diag
     result:=line.level>=visibleSeverity;
    end;
   end;
  end;

 // Copy the currently visible (filtered) console lines to the clipboard as plain
 // text, oldest first. The buffer is held only to snapshot line references.
 procedure ConsoleCopyToClipboard;
  var
   i,idx,n:integer;
   lines:array of String8;
   s:String8;
  begin
   conLock.Enter;
   try
    setLength(lines,conCount);
    n:=0;
    for i:=conCount-1 downto 0 do begin // oldest -> newest
     idx:=conHead-1-i;
     while idx<0 do inc(idx,CON_BUFFER_SIZE);
     if not ConsoleLineVisible(conBuf[idx]) then continue;
     if showTimestamps then lines[n]:=StampStr(conBuf[idx].stamp)+conBuf[idx].text
      else lines[n]:=conBuf[idx].text;
     inc(n);
    end;
   finally
    conLock.Leave;
   end;
   s:='';
   for i:=0 to n-1 do s:=s+lines[i]+#13#10;
   if s<>'' then Clipboard.SetText(s);
  end;

 // Log mirror: feeds engine diagnostics into the console buffer. Any thread.
 procedure ConsoleLogHandler(const msg:String8;category:byte;level:TSeverity);
  begin
   if level<conCaptureLevel then exit;    // tier-1 capture threshold (non-retrospective)
   if category=CAT_CONSOLE_CMD then exit; // command I/O arrives via the command sink
   ConsoleAddLine(msg,level,TConsoleKind.Diag);
  end;

 // Command output sink (assigned to CmdProc.OnOutput).
 procedure ConsoleCmdOutput(const line:String8;kind:TConsoleKind);
  var
   level:TSeverity;
  begin
   case kind of
    TConsoleKind.CmdError:level:=TSeverity.Error;
    TConsoleKind.Echo:level:=TSeverity.Info;
    else level:=TSeverity.Normal;
   end;
   ConsoleAddLine(line,level,kind);
  end;

 procedure SeveritySelectHandler(event:TEventStr;tag:TTag);
  begin
   if (debugScene=nil) or (debugScene.severityBox=nil) then exit;
   SetVisibleSeverity(TSeverity(debugScene.severityBox.curTag));
   debugScene.ScrollToEnd;
  end;

 procedure KbdHandler(event:TEventStr;tag:TTag);
 var
  c:TUIElement;
  key:TDebugTool;
  w:TUIWindow;
begin
 // Win+[~] - console, Ctrl+[~] - tuner
 key:=TDebugTool.None;
 if TKey(tag and 255)=TKey.Tilde then
  if window.shiftState and sscWin>0 then key:=TDebugTool.Console
  else if window.shiftState and sscBaseMask=sscCtrl then key:=TDebugTool.Tuner;
 if key<>TDebugTool.None then begin
  if debugScene.VisibleTool=key then begin
   w:=debugScene.wnd;
   if (key=TDebugTool.Tuner) or
     ((FocusedElement<>nil) and ((FocusedElement=w) or FocusedElement.HasParent(w))) then
    debugScene.ShowTool(TDebugTool.None)
   else
    w.SetFocus;
  end else
   debugScene.ShowTool(key);
  // A virtual key tap may produce no text at all.
  window.suppressedTextScan:=GetKeyEventScanCode(tag);
  exit;
 end;
 if debugScene.VisibleTool<>TDebugTool.Console then exit; // the rest is for the console

 // When the console is active and nothing is focused, focus the edit box.
 if focusedElement=nil then
  SetFocusTo(debugScene.editbox);

 // Console view hotkeys: Ctrl+Alt+1..3, so function keys stay available to demos.
 if (debugScene.activated) and ((window.shiftState and sscBaseMask)=(sscCtrl+sscAlt)) then begin
  case TKey(tag and $FF) of
   TKey.D1:begin
    showTimestamps:=not showTimestamps;
    window.suppressedTextScan:=GetKeyEventScanCode(tag);
    exit;
   end;
   TKey.D2:begin
    ChangeVisibleSeverity(-1);
    debugScene.ScrollToEnd;
    window.suppressedTextScan:=GetKeyEventScanCode(tag);
    exit;
   end;
   TKey.D3:begin
    ChangeVisibleSeverity(1);
    debugScene.ScrollToEnd;
    window.suppressedTextScan:=GetKeyEventScanCode(tag);
    exit;
   end;
  end;
 end;

 // Ctrl+C with an empty input line - copy the visible console lines to the clipboard
 // (a non-empty input keeps the edit box's own copy behavior).
 if (debugScene.activated) and
    (TKey(tag and $FF)=TKey.C) and
    (window.shiftState and sscCtrl>0) and
    (debugScene.editbox.text='') then
  ConsoleCopyToClipboard;

 // Select from command history
 if (debugScene.activated) and
    (window.shiftState and sscBaseMask=0) and
    (focusedElement=debugScene.editbox) then
  with debugScene do begin
   // [UP] / {DOWN] - select previous commands
    if (TKey(tag and $FF)=TKey.Up) or (TKey(tag and $FF)=TKey.Down) then begin
     if TKey(tag and $FF)=TKey.Up then
      if cmdPos>0 then dec(cmdPos);
     if TKey(tag and $FF)=TKey.Down then
      if cmdPos<cmdList.Count-1 then inc(cmdPos);
    if cmdPos<cmdList.Count then begin
     editBox.text:=cmdList[cmdPos];
     editBox.SelectAll;
    end;
   end;
  end;

 // Move/resize current element with arrow keys
 if debugScene.activated and
    (curObj<>nil) and
    (curObjClass.ClassNameIs('TVarTypeUIControl')) and
    (TKey(tag and $FF) in [TKey.Left,TKey.Right,TKey.Up,TKey.Down]) then begin
  c:=curObj;
  // SHIFT+CTRL+arrows - move
   if window.shiftState and sscCtrl>0 then begin
    if TKey(tag and $FF)=TKey.Left then c.position.x:=c.position.x-1;
    if TKey(tag and $FF)=TKey.Up then c.position.y:=c.position.y-1;
    if TKey(tag and $FF)=TKey.Right then c.position.x:=c.position.x+1;
    if TKey(tag and $FF)=TKey.Down then c.position.y:=c.position.y+1;
   end;
  // SHIFT+ALT+arrows - resize
   if window.shiftState and sscAlt>0 then begin
    if TKey(tag and $FF)=TKey.Left then c.size.x:=c.size.x-1;
    if TKey(tag and $FF)=TKey.Up then c.size.y:=c.size.y-1;
    if TKey(tag and $FF)=TKey.Right then c.size.x:=c.size.x+1;
    if TKey(tag and $FF)=TKey.Down then c.size.y:=c.size.y+1;
   end;
 end;
end;

procedure AddDebugScene;
 var
  i:integer;
 begin
  conLock.Init('Console',900); // log sink: entered under any lock, only Log (1000) inside
  i:=wcTitleHeight;
  wcTitleHeight:=20;
  debugScene:=TDebugScene.Create;
  wcTitleHeight:=i;
  SetEventHandler('KBD\KeyDown',KbdHandler);
  cmdList:=TStringList.Create;
  Logger.SetCustomHandler(@ConsoleLogHandler,false); // mirror the log into the console buffer
  OnOutput:=@ConsoleCmdOutput;                       // receive command I/O directly
  SetCmdFunc('CLEAR',opFirst,ClearCmd);              // `clear` flushes the console buffer
  SetCmdFunc('LOGLEVEL',opFirst,LogLevelCmd);        // `loglevel [sev]` tier-1 capture threshold
 end;

procedure ConsoleOnEnter(event:TEventStr;tag:TTag);
var
 e:TUIEditBox;
 i:integer;
begin
 e:=FindElement('Console\Input',false) as TUIEditBox;
 if e=nil then exit;
 i:=cmdList.IndexOf(e.text);
 if i>=0 then begin
  cmdList.Delete(i);
  if cmdPos>=i then dec(cmdPos);
 end;
 cmdList.Add(e.text);
 cmdPos:=cmdList.Count;
 CmdOutput(e.text,TConsoleKind.Echo); // echo input: logs it and shows it in the console
 ExecCmd(e.text);
 debugScene.ScrollToEnd;
 e.text:='';
 e.cursorpos:=0;
end;

procedure TConsoleOutput.SetupScrollers;
begin
 // The procedurally drawn log has no child rows. DrawContent sets the range.
end;

procedure DrawContent(item:TUIElement);
var
 r:TRect;
 i,cnt,head,vcnt,ypos,lineHeight,idx:integer;
 col,font:cardinal;
 bar:TUIScrollBar;
 followEnd:boolean;
begin
 r:=item.globalRect;
 lineHeight:=ConLineHeight(item.globalScale);
 conLock.Enter;
 try
  cnt:=conCount;
  head:=conHead;
  vcnt:=0;
  for i:=1 to cnt do begin
   idx:=(head-i+CON_BUFFER_SIZE) mod CON_BUFFER_SIZE;
   if ConsoleLineVisible(conBuf[idx]) then inc(vcnt);
  end;
 finally
  conLock.Leave;
 end;

 bar:=debugScene.scroll;
 followEnd:=debugScene.scrollToNewest or
   ((bar.value>=bar.max-bar.pageSize) and not bar.isAnimating);
 bar.SetRange(0,vcnt*lineHeight,r.height);
 bar.step:=3*lineHeight;
 if followEnd and ((bar.value<bar.max-bar.pageSize) or bar.isAnimating) then
  bar.value:=bar.max-bar.pageSize;
 debugScene.scrollToNewest:=false;

 gfx.clip.Rect(r);
 // The scrollbar owns the offset, including the animation started by the wheel.
 ypos:=vcnt*lineHeight-round(bar.value)-lineHeight div 4;
 font:=txt.GetFont('Default',round(CON_TEXT_SIZE*item.globalScale),fsIgnoreScale);
 txt.BeginBlock;
 conLock.Enter;
 try
  for i:=1 to cnt do begin
   idx:=(head-i+CON_BUFFER_SIZE) mod CON_BUFFER_SIZE;
   if not ConsoleLineVisible(conBuf[idx]) then continue;
   if ypos<-lineHeight then break;
   if ypos<r.height+lineHeight then begin
    col:=ConsoleColor(conBuf[idx]);
    if showTimestamps then
     txt.Write(font,r.left+2,r.top+yPos,col,StampStr(conBuf[idx].stamp)+conBuf[idx].text,taLeft,toWithShadow)
    else
     txt.Write(font,r.left+2,r.top+yPos,col,conBuf[idx].text,taLeft,toWithShadow);
   end;
   dec(ypos,lineHeight);
  end;
 finally
  conLock.Leave;
 end;
 txt.EndBlock;
 gfx.clip.Restore;
 draw.Line(r.left,r.bottom-1,r.right+round(CON_SCROLL_W*item.globalScale)-1,r.bottom-1,$40FFFFFF);
end;

{ TDebugScene }
constructor TDebugScene.Create;
var
 wndRef:TWindow;
 btn:TUIToggleButton;
 enterBtn:TUIButton;
 filterPanel:TUIElement;
 h:integer;
 dpi:integer;
begin
 inherited Create('DEBUG',false); // pure foreground scene
 wndRef:=window;
 if wndRef=nil then wndRef:=mainWindow;
 if wndRef<>nil then dpi:=round(wndRef.canvasDPI) // the console lives in canvas units
  else dpi:=96;
 if dpi>120 then
  ui.SetScale(dpi/96);
 status:=TSceneStatus.ssFrozen;
 frequency:=12;

 h:=round(ui.clientHeight*0.7);
 defWidth:=480; defHeight:=h; // remembered for ResetWindowIfOffscreen
 wnd:=TUIWindow.Create(480,h,true,UI,'ConsoleWnd','Console');
 wnd.SetPos(10,10,pivotTopLeft);
 wnd.moveable:=true;
 wnd.minW:=120; wnd.minH:=160;
 wnd.styleInfo:='fill:$E018202A; color:$FFE8F7FF; border-width:1; border-color:$FF60748A; '+
   'header-fill:$FF303A46; header-line-color:$FF60748A';
 zorder:=$FF0000;

 // View controls float over the text area in the top-right corner.
 filterPanel:=TUIElement.Create(160,CON_OVERLAY_H,wnd,'ConsoleFilter');
 filterPanel.SetPos(456,4,pivotTopRight);
 filterPanel.SetAnchors(1,0,1,0);
 filterPanel.order:=1000;
 btn:=TUIToggleButton.Create(38,CON_OVERLAY_H,filterPanel,'ConsoleTimeBtn');
 btn.Setup('Time');
 btn.styleInfo:=CON_BUTTON;
 btn.hint:='Show timestamps for console lines (Ctrl+Alt+1)';
 btn.SetPos(0,0,pivotTopLeft);
 btn.linkedToggled:=@showTimestamps; // Ctrl+Alt+1: toggle per-line timestamps

 severityBox:=TUIComboBox.Create(116,CON_OVERLAY_H,filterPanel,'ConsoleSeverity');
 severityBox.AddItem('Debug',ord(TSeverity.Debug),'Show debug and above');
 severityBox.AddItem('Info',ord(TSeverity.Info),'Show info and above');
 severityBox.AddItem('Normal',ord(TSeverity.Normal),'Show normal and above');
 severityBox.AddItem('Warn',ord(TSeverity.Warn),'Show warnings and above');
 severityBox.AddItem('Error',ord(TSeverity.Error),'Show errors and fatal only');
 severityBox.AddItem('Fatal',ord(TSeverity.Fatal),'Show fatal only');
 severityBox.SetCurItemByTag(ord(visibleSeverity));
 severityBox.styleInfo:=CON_BUTTON;
 severityBox.hint:='Minimum severity shown (Ctrl+Alt+2/Ctrl+Alt+3)';
 severityBox.SetPos(42,0,pivotTopLeft);
 severityBox.maxlines:=6;
 severityBox.frame.styleInfo:=CON_FRAME+'fill:$FF151E28; box-shadow:$A0000000 2 3 4';
 severityBox.popup.styleInfo:=CON_SELECTION+'color:$FFE8F7FF; row-hover-fill:$FF445668; row-hover-color:$FFFFFFFF';
 severityBox.popup.scrollerV.GetElement.styleInfo:=CON_SCROLL;

 img:=TConsoleOutput.Create(480-CON_SCROLL_W,h-18,wnd,'ConsoleMain');
 img.SetPos(0,0,pivotTopLeft);
 img.SetAnchors(0,0,1,1);
 img.shape:=shapeFull; // receive the wheel over the log viewport
 img.flags.canHaveFocus:=false;
 img.drawer:=DrawContent;

 editbox:=TUIEditBox.Create(460,18,wnd,'Console\Input');
 editbox.styleInfo:=CON_INPUT;
 editBox.SetPos(0,h,pivotBottomLeft);
 editBox.SetAnchors(0,1,1,1);

 enterBtn:=TUIButton.Create(20,18,wnd,'Console\Enter').Setup('>');
 enterBtn.styleInfo:=CON_BUTTON;
 enterBtn.SetPos(480,h,pivotBottomRight).SetAnchors(1,1,1,1);
 Link('UI\Console\Enter\OnClick','UI\Console\Input\Enter');

 scroll:=TUIScrollBar.CreateV(CON_SCROLL_W,h-18,wnd,'Console\Scroll');
 scroll.SetPos(480,0,pivotTopRight);
 scroll.styleInfo:=CON_SCROLL;
 scroll.autoHide:=true;
 scroll.SetAnchors(1,0,1,1);
 scroll.Link(img);

 SetEventHandler('UI\Console\Input\Enter',ConsoleOnEnter);
 SetEventHandler('UI\ConsoleSeverity\ONSELECT',SeveritySelectHandler);

 // Tuner: compact by default, on the right side.
 tuner:=TTunerWindow.Create(360,Min(TUNER_INITIAL_H,h),UI,'TunerWnd');
 tuner.SetPos(ui.clientWidth-10,10,pivotTopRight);
 tuner.flags.visible:=false;
 tool:=TDebugTool.Console;
end;

procedure TDebugScene.ShowTool(tool:TDebugTool);
begin
 if tool=TDebugTool.None then begin
  SetStatus(TSceneStatus.ssFrozen);
  exit;
 end;
 self.tool:=tool;
 wnd.flags.visible:=tool=TDebugTool.Console;
 tuner.flags.visible:=tool=TDebugTool.Tuner;
 if activated then ToolShown // switched to the other tool
  else SetStatus(TSceneStatus.ssActive);
end;

function TDebugScene.VisibleTool:TDebugTool;
begin
 if activated then result:=tool else result:=TDebugTool.None;
end;

procedure SetTunerGroups(const groups:String8);
begin
 if debugScene<>nil then debugScene.tuner.SetGroups(groups);
end;

function TDebugScene.Process:boolean;
begin
 if activated and (tool=TDebugTool.Tuner) then tuner.Refresh;
 result:=inherited;
end;

function TDebugScene.AcceptsKeyboardInput:boolean;
var
 f:TUIElement;
begin
 if not inherited AcceptsKeyboardInput then exit(false);
 f:=FocusedElement;
 if tool=TDebugTool.Console then exit(f=editBox);
 // The tuner popup can sit at the scene root, outside the tuner window itself.
 result:=(f<>nil) and f.HasParent(UI) and f.IsVisible and f.IsEnabled;
end;

procedure TDebugScene.ScrollToEnd;
begin
 scrollToNewest:=true;
end;

// Safety net: TUIWindow move/resize can leave the window off-screen or at an unusable size
// (a widget-level bug). On show, restore the default geometry if the current one is bad.
procedure TDebugScene.ResetWindowIfOffscreen(w:TUIWindow;defW,defH:single);
var
 cw,ch:single;
 r:TRect2;
begin
 if w=nil then exit;
 cw:=ui.clientWidth;
 ch:=ui.clientHeight;
 r:=w.GetRectInParentSpace; // the tuner has the top-right pivot: not position
 if w=tuner then begin
  // Keep the user's size and position where possible, including the margin
  // below the top-right pivot on a small high-DPI canvas.
  w.Resize(Clamp(w.size.x,w.minW,Max(w.minW,cw-20)),
           Clamp(w.size.y,w.minH,Max(w.minH,ch-20)));
  w.SetPos(Clamp(r.x2,w.size.x,Max(w.size.x,cw)),
           Clamp(r.y1,0,Max(0.0,ch-w.size.y)),pivotTopRight);
  exit;
 end;
 if (r.x1<0) or (r.y1<0) or
    (r.x1>cw-40) or (r.y1>ch-40) or
    (w.size.x<w.minW) or (w.size.y<w.minH) or
    (w.size.x>cw) or (w.size.y>ch) then begin
  w.Resize(defW,defH);
  w.SetPos(10,10,pivotTopLeft);
 end;
end;

procedure TDebugScene.ApplyStatus(status: TSceneStatus);
var
 f:TUIElement;
begin
 inherited;
 if status=TSceneStatus.ssActive then ToolShown
 else begin
  f:=FocusedElement;
  if (f<>nil) and f.HasParent(UI) then SetFocusTo(nil);
  ScrollToEnd;
 end;
end;

// Bring the visible tool back on screen if its geometry went bad.
procedure TDebugScene.ToolShown;
var
 f:TUIElement;
begin
 if tool=TDebugTool.Tuner then begin
  f:=FocusedElement;
  if (f<>nil) and f.HasParent(UI) and not f.IsVisible then SetFocusTo(nil);
  ResetWindowIfOffscreen(tuner,360,Min(TUNER_INITIAL_H,defHeight));
  tuner.Refresh;
 end else begin
  ResetWindowIfOffscreen(wnd,defWidth,defHeight); // before ScrollToEnd (uses window size)
  ScrollToEnd;
  SetFocusTo(editbox);
 end;
end;

end.



