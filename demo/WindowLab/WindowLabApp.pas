// Desktop window examples for the Apus Game Engine.
//
// Copyright (C) 2021-2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit WindowLabApp;
interface
 uses Apus.Engine.GameApp,Apus.Engine.API;
 type
  TWindowLabApp=class(TGameApplication)
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;

 var
  application:TWindowLabApp;

implementation
 uses Apus.Core,Apus.Conv,Apus.Strings,Apus.EventMan,Apus.Threads,
   Apus.Engine.Types,Apus.Engine.UI,Apus.Engine.UITypes,Apus.Engine.UILayout,
   Apus.Engine.MessageScene,Apus.Engine.Style;

 const
  CAPTION_H=32;
  TAB_H=44;
  SAMPLE_SIZE=10;
  zoomValues:array[0..6] of single=(0.75,0.85,1.0,1.15,1.25,1.5,1.75);
  frameNames:array[TWindowFrame] of String8=('System','Custom','Custom when maximized');
  stateNames:array[TWindowState] of String8=('Normal','Minimized','Maximized');

 type
  TPage=(pgWindows,pgFrames,pgDPI,pgFonts);

  // The font probe is opt-in. A is resolved in the control thread, B in
  // the window's render thread, C by the UI renderer from the label style.
  TFontProbe=record
   ctorFont:TFontHandle;
   serial:integer;
   procedure Resolve;
   procedure Draw(parent:TUIElement);
  end;

  TToolScene=class(TUIScene)
   index:integer;
   diagnostic:boolean;
   clicks:integer;
   info,counter:TUILabel;
   probeArea:TUIElement;
   probe:TFontProbe;
   constructor Create(number:integer;wnd:TWindow;showProbe:boolean);
   procedure Increment;
   procedure Render; override;
  end;

  TMainScene=class(TUIScene)
   frameWnd:TUIWindow;
   captionRow,tabRow,content:TUIElement;
   pages:array[TPage] of TUIElement;
   tabs:array[TPage] of TUIToggleButton;
   current:TPage;
   windowStatus,mainMetrics,frameStatus,dpiStatus,dpiRender:TUILabel;
   askBox:TUICheckBox;
   fontToggle:TUIToggleButton;
   zoomCombo:TUIComboBox;
   zoomPreview,probeArea:TUIElement;
   probe:TFontProbe;
   userZoom:single;
   procedure CreateUI;
   procedure BuildWindows;
   procedure BuildFrames;
   procedure BuildDPI;
   procedure BuildFonts;
   procedure SelectPage(page:TPage);
   procedure Render; override;
  end;

 var
  mainScene:TMainScene;
  toolSerial,openTools:integer;
  askOnClose,asking:boolean;
  fontPercent:integer=100;
  // Reselect is published as a handle and generation. Tool scenes own their
  // probes, so this command never walks pointers to potentially closing windows.
  reselectedFont,reselectSerial:integer;

 function LabelAt(parent:TUIElement;const title:String8;x,y,w,h:single):TUILabel;
 begin
  result:=TUILabel.Create(w,h,parent).Setup(title);
  result.SetPos(x,y);
  result.style.SetAttr('color','#EEE');
 end;

 function ButtonAt(parent:TUIElement;const name,title:String8;x,y,w:single;
    handler:TProcedure):TUIButton;
 begin
  result:=TUIButton.Create(w,34,parent,name).Setup(title);
  result.SetPos(x,y);
  result.onClick:=handler;
 end;

 procedure CloseWindow;
 begin
  window.RequestClose;
 end;

 procedure MinimizeWindow;
 begin
  window.Minimize;
 end;

 procedure MaximizeWindow;
 begin
  if window.state=TWindowState.Maximized then window.Restore
   else window.Maximize;
 end;

 procedure SetFrame(frame:TWindowFrame);
 var
  settings:TGameSettings;
 begin
  settings:=game.GetSettings;
  if settings.frame=frame then exit;
  // Retain a manually resized client when changing the windowed frame.
  // On macOS SDL expects logical points rather than drawable pixels.
  {$IFNDEF DARWIN}
  if (settings.mode=dmWindow) and (window.state=TWindowState.Normal) then begin
   settings.width:=window.clientWidth;
   settings.height:=window.clientHeight;
  end;
  {$ENDIF}
  settings.frame:=frame;
  game.SetSettings(settings);
 end;

 procedure SystemFrame;
 begin
  SetFrame(TWindowFrame.System);
 end;

 procedure CustomFrame;
 begin
  SetFrame(TWindowFrame.Custom);
 end;

 procedure MaximizedFrame;
 begin
  SetFrame(TWindowFrame.CustomWhenMaximized);
 end;

 procedure ToggleFullscreen;
 begin
  game.SwitchToAltSettings;
 end;

 procedure OnCloseRequest(event:TEventStr;tag:TTag);
 begin
  // Tool windows close independently, even while the main window asks.
  if (window<>mainWindow) or not askOnClose then exit;
  window.ClosePending;
  if asking then exit;
  asking:=true;
  Ask('Close WindowLab?','Demo\Close\Yes','Demo\Close\No');
 end;

 procedure OnCloseAnswer(event:TEventStr;tag:TTag);
 begin
  asking:=false;
  if event.Same('Demo\Close\Yes') then mainWindow.Terminate;
 end;

 procedure OnNewWindow(event:TEventStr;tag:TTag);
 var
  wnd:TWindow;
  scene:TToolScene;
  title:String8;
  w,h:integer;
 begin
  inc(toolSerial);
  title:='Tool '+Conv.ToStr(toolSerial);
  if tag<>0 then title:='Font probe '+Conv.ToStr(toolSerial);
  w:=480; h:=330;
  {$IFNDEF DARWIN}
  w:=round(w*mainWindow.surface.dpi/96);
  h:=round(h*mainWindow.surface.dpi/96);
  {$ENDIF}
  // Queued to the control thread. AddWindow sets up its shared GL context
  // and starts the window's own loop before returning.
  wnd:=game.AddWindow(string(title),w,h,'Tool'+Conv.ToStr(toolSerial));
  Atomic.Inc(openTools);
  // The target may already process native close or resize messages. Build
  // the scene under its window lock and activate it only after loading.
  if not wnd.Lock then exit;
  try
   scene:=TToolScene.Create(toolSerial,wnd,tag<>0);
   scene.Load;
   scene.SetStatus(TSceneStatus.ssActive);
  finally
   wnd.Unlock;
  end;
 end;

 procedure OnWindowClosed(event:TEventStr;tag:TTag);
 begin
  if TWindow(tag)<>mainWindow then Atomic.Dec(openTools);
 end;

 procedure NewTool;
 begin
  Signal('Demo\Cmd\NewWindow',0);
 end;

 procedure NewProbe;
 begin
  Signal('Demo\Cmd\NewWindow',1);
 end;

 procedure OnFontScale(event:TEventStr;tag:TTag);
 begin
  // User font zoom is relative to the engine's normal DPI scale.
  txt.SetScale(game.screenScale*integer(tag)/100);
  Atomic.Exchange(fontPercent,integer(tag));
 end;

 procedure ToggleFonts;
 begin
  if mainScene.fontToggle.toggled then Signal('Demo\Cmd\FontScale',125)
   else Signal('Demo\Cmd\FontScale',100);
 end;

 procedure ReselectFonts;
 begin
  Signal('Demo\Cmd\ReselectFonts');
 end;

 procedure OnReselect(event:TEventStr;tag:TTag);
 begin
  Atomic.Exchange(reselectedFont,integer(txt.GetFont('Default',SAMPLE_SIZE)));
  Atomic.Inc(reselectSerial);
 end;

 procedure ShowWindows;
 begin
  mainScene.SelectPage(pgWindows);
 end;

 procedure ShowFrames;
 begin
  mainScene.SelectPage(pgFrames);
 end;

 procedure ShowDPI;
 begin
  mainScene.SelectPage(pgDPI);
 end;

 procedure ShowFonts;
 begin
  mainScene.SelectPage(pgFonts);
 end;

 procedure OnZoomSelect(event:TEventStr;tag:TTag);
 begin
  mainScene.userZoom:=zoomValues[Clamp(mainScene.zoomCombo.curItem,0,high(zoomValues))];
  mainScene.zoomPreview.SetScale(mainScene.userZoom);
 end;

 procedure TestDialog;
 begin
  application.Confirm('DPI-aware dialog~Move WindowLab to another monitor to test live DPI.','','');
 end;

{ TWindowLabApp }

procedure TWindowLabApp.SetupApplication;
begin
 inherited;
 {$IFDEF SDL}
 requestBackend.platform:=spSDL;
 {$ENDIF}
 appSetup.title:='WindowLab';
 requestBackend.graphicsAPI:=gaOpenGL2;
 windowSetup.size:=MakeSize(760,500);
 windowSetup.resizable:=true;
 windowSetup.frame:=TWindowFrame.System;
end;

procedure TWindowLabApp.CreateScenes;
begin
 inherited;
 ApplyTheme('dark');
 SetEventHandler('Demo\Cmd\NewWindow',OnNewWindow,emQueued);
 SetEventHandler('Demo\Cmd\FontScale',OnFontScale,emQueued);
 SetEventHandler('Demo\Cmd\ReselectFonts',OnReselect,emQueued);
 SetEventHandler('ENGINE\WINDOW\CLOSED',OnWindowClosed,emQueued);
 SetEventHandler('ENGINE\WINDOW\CLOSEREQUEST',OnCloseRequest);
 SetEventHandler('Demo\Close',OnCloseAnswer);
 SetEventHandler('UI\DPI\Zoom\OnSelect',OnZoomSelect,emInstant);
 mainScene:=TMainScene.Create('WindowLab');
 mainScene.CreateUI;
 game.SwitchToScene(mainScene.name);
end;

{ TFontProbe }

procedure TFontProbe.Resolve;
begin
 ctorFont:=txt.GetFont('Default',SAMPLE_SIZE);
 serial:=Atomic.Load(reselectSerial);
end;

procedure TFontProbe.Draw(parent:TUIElement);
var
 r:TRect;
 frameFont:TFontHandle;
 currentSerial:integer;
 x,y,scale:single;
begin
 currentSerial:=Atomic.Load(reselectSerial);
 if currentSerial<>serial then begin
  ctorFont:=TFontHandle(Atomic.Load(reselectedFont));
  serial:=currentSerial;
 end;
 r:=parent.GetClientPosOnScreen;
 scale:=parent.globalScale;
 x:=r.Left+8*scale;
 y:=r.Top+20*scale;
 frameFont:=txt.GetFont('Default',SAMPLE_SIZE);
 txt.Write(game.smallFont,x,y,$FFC8D8E8,'Render thread: '+CurrentThread.Name);
 y:=y+24*scale;
 txt.Write(game.smallFont,x,y,$FFC8D8E8,UTF8.Format(
   'DPI %.0f   Canvas DPI %.0f   Screen scale %.2f   Zoom %d%%',
   [window.surface.dpi,window.canvasDPI,game.screenScale,Atomic.Load(fontPercent)]));
 y:=y+34*scale;
 txt.Write(ctorFont,x,y,$FFFFE080,UTF8.Format('A  control thread   h=%d   Sample Ag',[txt.Height(ctorFont)]));
 y:=y+Max(34*scale,txt.Height(ctorFont)*1.5);
 txt.Write(frameFont,x,y,$FF90FFA0,UTF8.Format('B  render thread    h=%d   Sample Ag',[txt.Height(frameFont)]));
end;

{ Independent tool windows }

constructor TToolScene.Create(number:integer;wnd:TWindow;showProbe:boolean);
var
 namePrefix:String8;
 sample:TUILabel;
begin
 index:=number;
 diagnostic:=showProbe;
 namePrefix:='Tool'+Conv.ToStr(index);
 inherited Create(string(namePrefix),true,wnd);
 UI.SetScale(wnd.surface.dpi/96);
 LabelAt(UI,'Tool window #'+Conv.ToStr(index),16,12,300,30).style.SetAttr('font-size','18');
 info:=LabelAt(UI,'',16,49,UI.clientWidth-32,26);
 info.SetAnchors(anchorTop);
 if diagnostic then begin
  probeArea:=TUIElement.Create(UI.clientWidth-32,176,UI);
  probeArea.SetPos(16,87).SetAnchors(anchorTop);
  probeArea.styleInfo:='fill:FF263747; radius:6';
  sample:=LabelAt(probeArea,'C  UI style               Sample Ag',8,144,350,28);
  sample.style.SetAttr('font-size','10');
  probe.Resolve;
 end else begin
  LabelAt(UI,'Independent scene and render loop.',16,87,440,24);
  counter:=LabelAt(UI,'',16,128,300,40);
  counter.style.SetAttr('font-size','20');
  ButtonAt(UI,namePrefix+'\Count','Increment counter',16,180,180,nil).onClickMethod:=Increment;
 end;
 ButtonAt(UI,namePrefix+'\Close','Close tool',16,UI.clientHeight-48,130,CloseWindow).
  SetAnchors(anchorBottomLeft);
end;

procedure TToolScene.Increment;
begin
 inc(clicks);
end;

procedure TToolScene.Render;
begin
 UI.SetScale(window.surface.dpi/96);
 gfx.target.Clear($FF202B38);
 info.caption:=UTF8.Format('%dx%d  |  DPI %.0f  |  %.0f FPS',
  [window.canvasWidth,window.canvasHeight,window.surface.dpi,window.timings.fps]);
 if not diagnostic then counter.caption:='Local clicks: '+Conv.ToStr(clicks);
 inherited;
 if diagnostic then probe.Draw(probeArea);
end;

{ Main window }

procedure TMainScene.CreateUI;
var
 p:TPage;
 title:TUILabel;
begin
 userZoom:=1;
 UI.SetScale(window.surface.dpi/96);
 frameWnd:=TUIWindow.Create(UI.clientWidth,UI.clientHeight,true,UI,'MainFrame');
 frameWnd.styleInfo:='fill:FF202B38';
 frameWnd.BindToWindow;
 frameWnd.header:=CAPTION_H;
 frameWnd.minW:=490; frameWnd.minH:=440;

 // Transparent hit-test area lets the platform drag the custom caption.
 captionRow:=TUIElement.Create(-1,CAPTION_H,frameWnd,'CaptionRow');
 captionRow.shape:=TUIShape.shapeEmpty;
 captionRow.styleInfo:='fill:FF17212B';
 title:=LabelAt(captionRow,'WindowLab',12,0,180,CAPTION_H);
 title.shape:=TUIShape.shapeEmpty;
 ButtonAt(captionRow,'Frame\Minimize','_',captionRow.clientWidth-138,0,46,MinimizeWindow).
  Resize(46,CAPTION_H);
 UIButton('Frame\Minimize').SetAnchors(anchorTopRight);
 ButtonAt(captionRow,'Frame\Maximize','[ ]',captionRow.clientWidth-92,0,46,MaximizeWindow).
  Resize(46,CAPTION_H);
 UIButton('Frame\Maximize').SetAnchors(anchorTopRight);
 ButtonAt(captionRow,'Frame\Close','X',captionRow.clientWidth-46,0,46,CloseWindow).
  Resize(46,CAPTION_H);
 UIButton('Frame\Close').SetAnchors(anchorTopRight);

 tabRow:=TUIElement.Create(-1,TAB_H,frameWnd,'Tabs');
 tabRow.styleInfo:='fill:FF344456';
 tabs[pgWindows]:=TUIToggleButton.Create(108,32,tabRow,'Tab\Windows').Setup('Windows',true);
 tabs[pgFrames]:=TUIToggleButton.Create(108,32,tabRow,'Tab\Frames').Setup('Frames');
 tabs[pgDPI]:=TUIToggleButton.Create(108,32,tabRow,'Tab\DPI').Setup('DPI / zoom');
 tabs[pgFonts]:=TUIToggleButton.Create(108,32,tabRow,'Tab\Fonts').Setup('Font probe');
 tabs[pgWindows].onClick:=ShowWindows;
 tabs[pgFrames].onClick:=ShowFrames;
 tabs[pgDPI].onClick:=ShowDPI;
 tabs[pgFonts].onClick:=ShowFonts;
 for p:=low(TPage) to high(TPage) do tabs[p].SetPos(10+ord(p)*114,6);
 content:=TUIElement.Create(frameWnd.clientWidth,frameWnd.clientHeight-TAB_H,frameWnd,'Content');
 content.SetPos(0,TAB_H).SetAnchors(anchorAll);
 for p:=low(TPage) to high(TPage) do begin
  if p=pgDPI then pages[p]:=TUIElement.Create(-1,-1,content)
  else begin
   pages[p]:=TUIElement.Create(480,-1,content);
   pages[p].SetPos(content.clientWidth/2,0,pivotTopCenter).SetAnchors(0.5,0,0.5,1);
  end;
  pages[p].shape:=TUIShape.shapeEmpty;
  pages[p].flags.visible:=p=pgWindows;
 end;
 current:=pgWindows;
 BuildWindows;
 BuildFrames;
 BuildDPI;
 BuildFonts;
end;

procedure TMainScene.BuildWindows;
var
 page:TUIElement;
begin
 page:=pages[pgWindows];
 LabelAt(page,'Multiple native windows',20,16,430,34).style.SetAttr('font-size','20');
 LabelAt(page,'Each tool has its own scene and render loop.',20,58,440,28);
 LabelAt(page,'Move, resize and close each tool independently.',20,86,440,28);
 ButtonAt(page,'Windows\New','New tool window',20,132,180,NewTool);
 ButtonAt(page,'Windows\Exit','Exit',212,132,96,CloseWindow);
 windowStatus:=LabelAt(page,'',20,190,430,30);
 windowStatus.style.SetAttr('font-size','16');
 LabelAt(page,'Backend: '+String8(systemPlatform.GetPlatformName),20,228,430,28);
 mainMetrics:=LabelAt(page,'',20,260,440,28);
 LabelAt(page,'Open two tools and compare their counters.',20,304,440,30);
end;

procedure TMainScene.BuildFrames;
var
 page:TUIElement;
begin
 page:=pages[pgFrames];
 LabelAt(page,'Window frame policy',20,16,430,34).style.SetAttr('font-size','20');
 ButtonAt(page,'Frames\System','OS frame',20,66,134,SystemFrame);
 ButtonAt(page,'Frames\Custom','Custom frame',164,66,134,CustomFrame);
 ButtonAt(page,'Frames\CustomMax','Custom if max.',308,66,152,MaximizedFrame);
 ButtonAt(page,'Frames\Min','Minimize',20,116,134,MinimizeWindow);
 ButtonAt(page,'Frames\Max','Max / restore',164,116,134,MaximizeWindow);
 ButtonAt(page,'Frames\Fullscreen','Fullscreen',308,116,152,ToggleFullscreen);
 askBox:=TUICheckBox.Create(230,32,page,'Frames\Ask').Setup('Ask before closing',false);
 askBox.SetPos(20,166);
 askBox.linkedToggled:=@askOnClose;
 ButtonAt(page,'Frames\Close','Request close',270,166,190,CloseWindow);
 frameStatus:=LabelAt(page,'',20,220,440,32);
 LabelAt(page,'Drag or double-click the caption. Resize by its edges.',20,264,440,28);
 LabelAt(page,'Alt+Enter toggles fullscreen. Try window snapping.',20,292,440,28);
end;

procedure TMainScene.BuildDPI;
const
 palette:array[0..7] of cardinal=(
  $FF4A90D9,$FF50B878,$FFD4A04A,$FFD95050,$FF9B59B6,$FF1ABC9C,$FFE67E22,$FF3498DB);
 names:array[0..23] of String8=('sunset.jpg','portrait.png','landscape.jpg','macro.jpg',
  'cityscape.png','forest.jpg','ocean.jpg','mountain.png','flower.jpg','bridge.png','cat.jpg',
  'night_sky.jpg','autumn.png','waterfall.jpg','desert.jpg','snow.png','garden.jpg','abstract.png',
  'bird.jpg','river.jpg','clouds.png','beach.jpg','aurora.png','fireworks.jpg');
 sizes:array[0..23] of String8=('3840x2160','2048x2048','5120x2880','4032x3024',
  '3840x2560','6000x4000','5472x3648','4288x2848','3024x4032','3840x2160','2400x1600',
  '6016x4016','4000x3000','3648x5472','4608x3456','4928x3264','3840x2560','2048x2048',
  '4288x2848','5472x3648','3840x2160','4032x3024','6144x4096','5184x3456');
var
 page,card:TUIElement;
 grid:TUIScrollable;
 scroll:TUIScrollBar;
 zoomItems:Strings8;
 i:integer;
begin
 page:=pages[pgDPI];
 LabelAt(page,'Image viewer',12,8,190,30).style.SetAttr('font-size','16');
 ButtonAt(page,'DPI\Dialog','Test dialog',212,8,108,TestDialog);
 LabelAt(page,'Zoom',334,8,52,30);
 SetLength(zoomItems,length(zoomValues));
 for i:=0 to high(zoomValues) do zoomItems[i]:=Conv.ToStr(round(zoomValues[i]*100))+'%';
 zoomCombo:=TUIComboBox.Create(80,30,page,'DPI\Zoom',zoomItems);
 zoomCombo.SetPos(386,8);
 zoomCombo.curItem:=2;

 // The preview has its own user scale, multiplied by the root's DPI scale.
 // The toolbar remains reachable at every zoom level while the card grid reflows.
 zoomPreview:=TUIElement.Create(page.clientWidth-24,page.clientHeight-108,page,'DPI\Preview');
 zoomPreview.SetPos(12,48).SetAnchors(anchorAll);
 zoomPreview.styleInfo:='fill:FF17212B';
 zoomPreview.flags.dontClipChildren:=false;
 grid:=TUIScrollable.Create(zoomPreview.clientWidth-14,-1,zoomPreview,'DPI\CardGrid');
 grid.layout:=TGridLayout.Create(8,8,12,12,true);
 grid.SetAnchors(anchorTop);
 scroll:=TUIScrollBar.CreateV(12,-1,zoomPreview,'DPI\Scroll');
 scroll.SetPos(zoomPreview.clientWidth-12,0);
 scroll.SetAnchors(1,0,1,1);
 scroll.autoHide:=true;
 scroll.Link(grid);
 scroll.styleInfo:='variant:flat; radius:0.3; track-width:0.2';
 for i:=0 to high(names) do begin
  card:=TUIElement.Create(140,120,grid,'DPI\Card'+Conv.ToStr(i));
  card.styleInfo:='fill:'+Conv.ToHex(palette[i mod length(palette)])+
   '; radius:6; hover.border-width:2; hover.border-color:FFEE; hover-time:0';
  card.SetPaddings(6,6,6,6);
  LabelAt(card,names[i],0,card.clientHeight-36,128,18);
  LabelAt(card,sizes[i],0,card.clientHeight-18,128,18);
 end;
 dpiStatus:=LabelAt(page,'',12,page.clientHeight-54,page.clientWidth-24,24);
 dpiStatus.SetAnchors(anchorBottom);
 dpiRender:=LabelAt(page,'',12,page.clientHeight-30,page.clientWidth-24,24);
 dpiRender.SetAnchors(anchorBottom);
end;

procedure TMainScene.BuildFonts;
var
 page:TUIElement;
 sample:TUILabel;
begin
 page:=pages[pgFonts];
 LabelAt(page,'Font scale diagnostics',20,12,430,34).style.SetAttr('font-size','20');
 LabelAt(page,'Compare three samples of the same nominal font size.',20,49,440,26);
 LabelAt(page,'Drag a probe window to a different-DPI monitor.',20,77,440,26);
 ButtonAt(page,'Fonts\New','New probe window',20,116,168,NewProbe);
 fontToggle:=TUIToggleButton.Create(130,34,page,'Fonts\Large').Setup('125% fonts',false);
 fontToggle.SetPos(198,116);
 fontToggle.onClick:=ToggleFonts;
 ButtonAt(page,'Fonts\Reselect','Re-select A',338,116,125,ReselectFonts);
 probeArea:=TUIElement.Create(page.clientWidth-40,188,page,'Fonts\Samples');
 probeArea.SetPos(20,166).SetAnchors(anchorTop);
 probeArea.styleInfo:='fill:FF263747; radius:6';
 sample:=LabelAt(probeArea,'C  UI style               Sample Ag',8,148,420,28);
 sample.style.SetAttr('font-size','10');
 probe.Resolve;
end;

procedure TMainScene.SelectPage(page:TPage);
var
 p:TPage;
begin
 if current<>page then begin
  case current of
   pgFrames:begin
    askOnClose:=false;
    askBox.toggled:=false;
    if game.GetSettings.mode=dmFullScreen then ToggleFullscreen;
    SystemFrame;
   end;
   pgDPI:begin
    userZoom:=1;
    zoomCombo.curItem:=2;
    zoomPreview.SetScale(1);
   end;
   pgFonts:begin
    fontToggle.toggled:=false;
    Signal('Demo\Cmd\FontScale',100);
    Signal('Demo\Cmd\ReselectFonts');
   end;
  end;
  current:=page;
 end;
 for p:=low(TPage) to high(TPage) do begin
  pages[p].flags.visible:=p=current;
  tabs[p].toggled:=p=current;
 end;
end;

procedure TMainScene.Render;
var
 top:integer;
 dpiScale:single;
begin
 dpiScale:=window.surface.dpi/96;
 UI.SetScale(dpiScale);
 gfx.target.Clear($FF202B38);
 captionRow.flags.visible:=window.CustomFrameShown;
 top:=0;
 if captionRow.flags.visible then top:=CAPTION_H;
 tabRow.SetPos(0,top);
 content.SetPos(0,top+TAB_H);
 content.Resize(frameWnd.clientWidth,frameWnd.clientHeight-top-TAB_H);
 windowStatus.caption:='Open tool windows: '+Conv.ToStr(Atomic.Load(openTools));
 mainMetrics.caption:=UTF8.Format('Main canvas: %dx%d   |   DPI %.0f',[window.canvasWidth,window.canvasHeight,window.surface.dpi]);
 frameStatus.caption:='Frame: '+frameNames[window.frame]+'   |   State: ';
 if game.GetSettings.mode=dmFullScreen then frameStatus.caption:=frameStatus.caption+'Fullscreen'
  else frameStatus.caption:=frameStatus.caption+stateNames[window.state];
 dpiStatus.caption:=UTF8.Format('DPI %.0f  |  Scale %d%%  |  Zoom %d%%  |  Effective %d%%',
   [window.surface.dpi,round(dpiScale*100),round(userZoom*100),round(dpiScale*userZoom*100)]);
 dpiRender.caption:=UTF8.Format('Canvas %dx%d  |  Resize to reflow the cards.',
   [window.canvasWidth,window.canvasHeight]);
 inherited;
 if current=pgFonts then probe.Draw(probeArea);
end;

end.
