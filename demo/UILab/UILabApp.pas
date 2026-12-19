// UI Lab — interactive demo for the Apus Game Engine UI subsystem.
//
// Focus: behaviour of widgets and layouters (NOT visual styling).
// The theme switch applies the engine palette to the existing widgets.
//
// Copyright (C) 2021-2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit UILabApp;
interface
 uses Apus.Engine.GameApp, Apus.Engine.API;
 type
  TUILabApp=class(TGameApplication)
   procedure SetupApplication; override;
   procedure SetupGameSettings(var settings:TGameSettings); override;
   procedure CreateScenes; override;
  end;

 var
  application:TUILabApp;

implementation
 uses SysUtils, Apus.Core, Apus.Geom2D, Apus.EventMan, Apus.Colors, Apus.Strings, Apus.Files,
   Apus.Engine.Types, Apus.Engine.UI, Apus.Engine.UIShapes, Apus.Engine.Style,
   Apus.Engine.UITable, Apus.Engine.UIFileDialog, Apus.Engine.MessageScene, Apus.Engine.SceneEffects,
   Apus.Conv, Apus.Publics, Apus.Engine.UIColorPicker, Apus.Engine.UIMenu, Apus.Engine.Actions;

 type
  TUILabScene=class(TUIScene)
   procedure InitGfx; override;
   procedure Render; override;
   procedure FileDone(dialog:TUIFileDialog;const value:TFileDialogResult);
   procedure CompleteEdited;
   procedure ColorPreview(sender:TUIColorButton;oldColor,newColor:cardinal);
   procedure ColorChanged(sender:TUIColorButton;oldColor,newColor:cardinal);
   procedure ColorCancelled(sender:TUIColorButton;oldColor,newColor:cardinal);
   procedure SaveColors;
   procedure ToggleColorAlpha;
   procedure SliderChanging(sender:TUISlider);
   procedure SliderChanged(sender:TUISlider);
   procedure CreateActions;
   procedure UpdateActions; override;
   procedure BarCommand;
   procedure BarUndo;
   procedure TogglePanel;
   procedure SelectSize;
  end;

  // An application-owned editor, supplied through the color button's factory.
  // It uses child keyboard focus and exact input instead of the default H/SV fields.
  THexColorEditor=class(TUIColorEditor)
   constructor Create(parent:TUIElement;const name:String8); override;
   procedure SetColor(value:cardinal); override;
   function CanAccept:boolean; override;
   function PreferredSize:TVec2; override;
   function InitialFocus:TUIElement; override;
   procedure Refresh; override;
  private
   input:TUIEditBox;
   procedure EditChanged;
  end;

 const
  sideBarWidth=160;

 var
  scene:TUILabScene;
  content:TUIElement;       // page area to the right of the sidebar; rebuilt per tab
  btnTarget:TUIButton;      // States page: button toggled on/off by a checkbox
  dynList:TUIListBox;       // Scroll page: list grown/shrunk by Add/Remove buttons
  dynCount:integer;         // Scroll page: current item count of dynList
  dynCountLabel:TUILabel;   // Scroll page: shows dynCount
  freeSlider:TUIScrollBar;  // Scroll page: standalone scrollbar used as a slider
  sliderValLabel:TUILabel;  // Scroll page: live readout of freeSlider.value
  completeEdit:TUIEditBox;  // Input page: the field with a completion
  tabsPanel:TUIGroupBox;    // tab group in the scrollable sidebar
  themeBtn:TUIButton;       // bottom sidebar button; used as a geometry anchor
  darkTheme:boolean=true;
  themeBg:cardinal;         // single source of truth for the background color
  sideBarBg:cardinal;
  folderTable:TUITable;     // Table page: the listing of folderPath
  folderInfo:TUILabel;      // Table page: the folder and the selected or activated row
  folderPath:String8;       // Table page: the folder shown, '' - the drive roots
  folderItems:TFolderItems; // Table page: the items of folderPath, a row tag is an index here
  fileScene:TFileDialogScene;
  fileInfo:TUILabel;
  colorResult,saveResult:TUILabel;
  colorA,colorB:TUIColorButton;
  colorCommits,colorSaves:integer;
  sliderResult,hitResult:TUILabel;
  demoMenu:TUIPopupMenu;
  menuResult,barResult:TUILabel;

  // Commands and their shared state live for the lifetime of the scene.
  acts:record
   new,open,save,recent1,recent2,undo,cut,copy,paste,layers,colors,small,medium,large,
   zoomIn,zoomOut,about:TUIAction;
  end;
  barActions:array of TUIAction;
  barShortcuts:Strings8;
  barCommands:integer;
  showLayers,showColors:boolean;
  iconSize:integer;

// --- Theme -------------------------------------------------------------------

 procedure ApplyLabTheme;
  begin
   if darkTheme then ApplyTheme('dark')
    else ApplyTheme('light');
   themeBg:=ParseStyleColor(ExpandToken('&surface'));
   sideBarBg:=ParseStyleColor(ExpandToken('&surface-alt'));
  end;

 procedure ThemeToggleClick;
  begin
   darkTheme:=not darkTheme;
   ApplyLabTheme;
   if darkTheme then UIButton('Lab\Theme').Setup('Theme: Dark')
    else UIButton('Lab\Theme').Setup('Theme: Light');
  end;

// --- Small helpers -----------------------------------------------------------

 // Section caption stretched across the page width (follows horizontal resize).
 function AddTitle(const text:String8;y:single):TUILabel;
  begin
   result:=TUILabel.Create(content.clientWidth-32,18,content);
   result.Setup(text).SetPos(16,y);
   result.SetAnchors(anchorTop);
  end;

 // Narrow caption at an explicit (x,y); used for side-by-side column titles.
 function AddCaption(const text:String8;x,y,w:single):TUILabel;
  begin
   result:=TUILabel.Create(w,18,content);
   result.Setup(text).SetPos(x,y);
   result.SetAnchors(anchorTop);
  end;

 // Full-width host element fixed at (16,y); right edge follows the window.
 function AddRow(y,height:single):TUIElement;
  begin
   result:=TUIElement.Create(content.clientWidth-32,height,content);
   result.SetPos(16,y);
   result.SetAnchors(anchorTop);
  end;

 function AddTile(parent:TUIElement;width,height:single;const text:String8):TUILabel;
  begin
   result:=TUILabel.Create(width,height,parent);
   result.Centered(text);
   result.style.SetAttr('fill','$384E6A84');
   result.style.SetAttr('border-color','$90D8E6F2');
   result.style.SetAttr('radius','4');
  end;

// --- Page: Layouts -----------------------------------------------------------

 procedure PageLayouts;
  var
   row,flex,grid:TUIElement;
   tile:TUILabel;
   splitter:TUISplitter;
   i:integer;
  begin
   AddTitle('Layouters react every frame — drag the window edges to see reflow.',8);

   // TRowLayout: simple horizontal arrangement, fixed-size children.
   // The splitter after Item 1 resizes it (canResize), the layouter moves the rest.
   AddTitle('TRowLayout (horizontal; drag the bar after Item 1):',36);
   row:=CreateHorizontalContainer(32,content,0,8,'');
   row.SetPos(16,56);
   for i:=1 to 4 do begin
    tile:=AddTile(row,90,30,'Item '+IntToStr(i));
    if i=1 then begin
     tile.minSize:=Vec2(50,0);
     tile.maxSize:=Vec2(240,0);
     splitter:=TUISplitter.CreateV(6,row,$90D8E6F2);
     splitter.SetPaddings(2,2,2,2);
     splitter.canResize:=true;
    end;
   end;

   // TFlexboxLayout: middle child has weight=1, so it absorbs free space.
   // The first tile has a resizable edge: the stretching one gives it the room.
   AddTitle('TFlexboxLayout (middle item has weight=1; drag the right edge of the first one):',100);
   flex:=AddRow(120,32);
   flex.layout:=TFlexboxLayout.Create(8);
   tile:=AddTile(flex,110,32,'Resizable'); // the row's height: only the right edge is free
   tile.shape:=shapeFull; // a label lets the mouse through: the edge needs the element itself
   tile.minSize:=Vec2(60,0);
   tile.maxSize:=Vec2(400,0);
   tile.SetResizable;
   AddTile(flex,110,30,'Stretch').layoutData:=1;
   AddTile(flex,110,30,'Fixed');

   // TGridLayout (resizeable): column count derived from width → items reflow.
   AddTitle('TGridLayout (resizeable, ~120px cells, columns reflow):',168);
   grid:=AddRow(188,content.clientHeight-200);
   grid.SetAnchors(anchorAll);
   grid.layout:=TGridLayout.CreateResizeable(8,8,0,0,120);
   for i:=1 to 12 do
    AddTile(grid,120,40,'Cell '+IntToStr(i));
  end;

// --- Page: Widget states -----------------------------------------------------

 procedure EnableTargetClick;
  begin
   if btnTarget=nil then exit;
   if UICheckBox('Lab\EnableChk').checked then btnTarget.Enable
    else btnTarget.Disable;
  end;

 procedure PageStates;
  var
   col,group,seg:TUIElement;
  begin
   AddTitle('Hover / press the controls. Some states are driven dynamically.',8);

   // Left column: dynamic enable/disable + independent toggle.
   // Titles flow inside the container (no absolute SetPos) so they can't collide
   // with the page title or with the controls as the layout shifts.
   col:=CreateVerticalContainer(220,content,0,8,false,'');
   col.SetPos(16,40);
   TUILabel.Create(200,18,col).Setup('Dynamic enable & toggle:');
   btnTarget:=TUIButton.Create(200,30,col,'Lab\Target').Setup('Target button');
   TUICheckBox.Create(200,24,col,'Lab\EnableChk').Setup('Target enabled',true).onClick:=@EnableTargetClick;
   TUISplitter.CreateH(2,col,$60808080).SetPaddings(0,4,0,4);
   TUIToggleButton.Create(200,30,col,'').Setup('Independent toggle');
   TUIButton.Create(200,30,col,'').Setup('Disabled button').Disable;

   // Right column: radio group + segmented (toggle group) + checkboxes.
   col:=CreateVerticalContainer(220,content,0,8,false,'');
   col.SetPos(260,40);

   TUILabel.Create(200,18,col).Setup('Radio group (one of many):');
   group:=TUIGroupBox.Create(200,0,col);
   group.layout:=TRowLayout.CreateVertical(2,true);
   TUIRadioButton.Create(180,22,group,'').Setup('Option A',true);
   TUIRadioButton.Create(180,22,group,'').Setup('Option B');
   TUIRadioButton.Create(180,22,group,'').Setup('Option C');

   TUISplitter.CreateH(8,col);

   // Segmented control: toggle buttons in a group → radio behaviour.
   seg:=TUIGroupBox.Create(200,30,col);
   seg.layout:=TRowLayout.CreateHorizontal(0,true,true);
   TUIToggleButton.Create(60,30,seg,'').Setup('Day',true);
   TUIToggleButton.Create(60,30,seg,'').Setup('Week');
   TUIToggleButton.Create(60,30,seg,'').Setup('Month');

   TUISplitter.CreateH(8,col);
   TUICheckBox.Create(200,22,col,'').Setup('Independent A',true);
   TUICheckBox.Create(200,22,col,'').Setup('Independent B');
   TUICheckBox.Create(200,22,col,'').Setup('Disabled checkbox',true).Disable;
   TUIRadioButton.Create(200,22,col,'').Setup('Disabled radio').Disable;
  end;

// --- Page: Input & focus -----------------------------------------------------

 // Any edit drops the completion. A real field looks a new one up here;
 // this one offers the same word, shown while the typed text leads to it.
 procedure TUILabScene.CompleteEdited;
  begin
   completeEdit.completion:=Str32('autocompletion');
  end;

 procedure PageInput;
  var
   col:TUIElement;
   edit:TUIEditBox;
   combo:TUIComboBox;
  begin
   AddTitle('Tab moves focus between fields. Click to focus, type to edit.',8);

   col:=CreateVerticalContainer(280,content,0,8,false,'');
   col.SetPos(16,40);

   edit:=TUIEditBox.Create(260,26,col,'Lab\EditName');
   edit.defaultText:=Str32('Type your name...');   // placeholder

   edit:=TUIEditBox.Create(260,26,col,'Lab\EditLimited');
   edit.defaultText:=Str32('Max 8 chars');
   edit.maxLength:=8;

   edit:=TUIEditBox.Create(260,26,col,'Lab\EditPass');
   edit.defaultText:=Str32('Password');
   edit.password:=true;

   completeEdit:=TUIEditBox.Create(260,26,col,'Lab\EditComplete');
   completeEdit.onChange:=scene.CompleteEdited;
   scene.CompleteEdited;                           // ghost text, accepted on Enter

   // Selection widgets on the right. Titles are flowing children of the column,
   // so they track the real layout instead of being pinned at guessed Y offsets
   // (which used to land the combobox caption on top of the combobox).
   col:=CreateVerticalContainer(220,content,0,8,false,'');
   col.SetPos(320,40);
   TUILabel.Create(200,18,col).Setup('ListBox (single select):');
   TUIListBox.Create(200,120,col,'Lab\List',20).SetLines(
     ['Apple','Banana','Cherry','Date','Elderberry','Fig','Grape','Kiwi']);

   TUISplitter.CreateH(6,col);
   TUILabel.Create(200,18,col).Setup('ComboBox (popup):');
   combo:=TUIComboBox.Create(200,24,col,'Lab\Combo',['Low','Medium','High','Ultra']);
   combo.defaultText:='Select quality...'; // placeholder shown while nothing is picked
   combo.curItem:=-1;                       // refresh caption to the placeholder
  end;

// --- Page: Labels and UI windows --------------------------------------------

 procedure ShowLabWindow;
  begin
   FindElement('Lab\Window').Show;
  end;

 procedure HideLabWindow;
  begin
   FindElement('Lab\Window').Hide;
  end;

 procedure PageLabels;
  var
   col:TUIElement;
   lab:TUILabel;
   wnd:TUIWindow;
  begin
   AddTitle('Label alignment, padding and clipping; move or resize the window by its frame.',8);
   col:=CreateVerticalContainer(250,content,0,6,false,'');
   col.SetPos(16,42);
   TUILabel.Create(230,20,col).Setup('TUILabel');
   lab:=AddTile(col,230,30,'Left aligned');
   lab.Setup('Left aligned');
   AddTile(col,230,30,'Centered');
   AddTile(col,230,30,'Right aligned').Right('Right aligned');
   AddTile(col,230,30,'Padding (12, 4)').Setup('Padding (12, 4)').SetPaddings(12,4,12,4);
   AddTile(col,150,30,'Long text is clipped at the border');
   lab:=AddTile(col,230,30,'Shifted up');
   lab.verticalOffset:=3;
   lab:=AddTile(col,230,30,'Shifted down');
   lab.verticalOffset:=-3;

   TUIButton.Create(180,30,content,'Lab\OpenWindow').Setup('Show UI window').
    SetPos(300,42);
   UIButton('Lab\OpenWindow').onClick:=@ShowLabWindow;
   wnd:=TUIWindow.Create(300,164,true,content,'Lab\Window','Moveable UI window');
   wnd.SetPos(300,90);
   wnd.styleInfo:='fill:&surface-alt; header-fill:&control; header-line-color:&border; '+
    'color:&text; border-color:&border; border-width:1; text-shadow:none';
   wnd.minW:=220; wnd.minH:=156;
   TUILabel.Create(270,24,wnd).Setup('Drag the title or resize an edge.').SetPos(12,12);
   TUIEditBox.Create(190,26,wnd,'Lab\WindowEdit').SetPos(12,50).SetAnchors(anchorTop);
   TUIButton.Create(90,30,wnd,'Lab\WindowClose').Setup('Close').SetPos(12,100).SetAnchors(anchorBottomLeft);
   UIButton('Lab\WindowClose').onClick:=@HideLabWindow;
  end;

// --- Page: Scroll & clipping -------------------------------------------------

 // Rebuild dynList from scratch with dynCount generated items (SetLines is the
 // only public bulk setter; for a demo rebuilding the whole list is fine).
 procedure RebuildDynList;
  var
   i:integer;
   items:Strings8;
  begin
   if dynList=nil then exit;
   SetLength(items,dynCount);
   for i:=0 to dynCount-1 do
    items[i]:='Item '+IntToStr(i+1);
   dynList.SetLines(items);
   if dynCountLabel<>nil then dynCountLabel.Setup('Items: '+IntToStr(dynCount));
  end;

 procedure AddItemClick;    begin inc(dynCount); RebuildDynList; end;
 procedure RemoveItemClick; begin if dynCount>0 then dec(dynCount); RebuildDynList; end;

 procedure PageScroll;
  var
   panel,inner:TUIElement;
   slider:TUIScrollBar;
   btn:TUIButton;
   valueSlider:TUISlider;
  begin
   AddTitle('Add/remove items to watch the built-in scrollbar appear and hide.',8);

   // Dynamic list: starts below the scroll threshold (no bar); the Add/Remove
   // buttons grow/shrink it across the threshold so the scrollbar shows/hides.
   AddCaption('Dynamic list — Add/Remove items:',16,34,260);
   dynList:=TUIListBox.Create(220,140,content,'Lab\DynList',20);
   dynList.SetPos(16,56);

   btn:=TUIButton.Create(70,26,content,'Lab\AddItem');
   btn.Setup('+ Add').SetPos(16,204);
   btn.onClick:=@AddItemClick;
   btn:=TUIButton.Create(90,26,content,'Lab\RemoveItem');
   btn.Setup('- Remove').SetPos(92,204);
   btn.onClick:=@RemoveItemClick;
   dynCountLabel:=TUILabel.Create(120,18,content);
   dynCountLabel.SetPos(192,208);

   dynCount:=5;            // below threshold (140/20=7 visible) → no scrollbar yet
   RebuildDynList;

   // Clipping demonstration: a panel that clips its overflowing child,
   // plus a sibling marked noParentClip that escapes the clip rect.
   AddCaption('Clipping (gray clipped, orange escapes):',410,34,320);
   panel:=TUIElement.Create(240,150,content,'Lab\ClipPanel');
   panel.SetPos(410,56);
   panel.style.SetAttr('fill','$FF405068');
   panel.style.SetAttr('border-color','$FFFFFFFF');
   panel.shape:=TUIShape.shapeFull;

   inner:=TUIElement.Create(160,40,panel,'');
   inner.SetPos(140,120);                  // hangs off the panel → clipped
   inner.style.SetAttr('fill','$FF808890');
   inner.shape:=TUIShape.shapeFull;
   TUILabel.Create(-1,20,inner).Centered('clipped');

   inner:=TUIElement.Create(150,36,panel,'');
   inner.SetPos(180,20);                    // also outside, but escapes the clip
   inner.flags.noParentClip:=true;
   inner.style.SetAttr('fill','$FFE08040');
   inner.style.SetAttr('border-color','$FFFFFFFF');
   inner.shape:=TUIShape.shapeFull;
   TUILabel.Create(-1,20,inner).Centered('noParentClip');

   // Standalone scrollbar used as a value slider: drag the thumb or use the
   // wheel over it. The live value is shown by sliderValLabel, refreshed each
   // frame in TUILabScene.Render.
   AddCaption('Free scrollbar as a slider (drag the thumb or use the wheel):',16,250,440);
   slider:=TUIScrollBar.CreateH(360,18,content,'Lab\Slider');
   slider.SetPos(16,274);
   slider.SetRange(0,100,8);
   slider.step:=5;
   slider.MoveTo(30);
   freeSlider:=slider;
   sliderValLabel:=TUILabel.Create(120,18,content);
   sliderValLabel.Setup('Value: 30').SetPos(386,276);

   AddTitle('TUISlider: drag, move with arrow keys, or hold Shift for fine adjustment.',318);
   AddCaption('Linear (0..10, step 0.5)',16,354,240);
   valueSlider:=TUISlider.Create(320,22,content,'Linear').Setup(0,10,0.5);
   valueSlider.SetPos(260,350); valueSlider.value:=5;
   valueSlider.onChanging:=scene.SliderChanging; valueSlider.onChange:=scene.SliderChanged;
   TUILabel.Create(120,22,content,'Lab\LinearValue').Setup('5').SetPos(596,350);
   AddCaption('Logarithmic (0.01..100)',16,394,240);
   valueSlider:=TUISlider.Create(320,22,content,'Log').Setup(0.01,100,0,TVarScale.Log);
   valueSlider.SetPos(260,390); valueSlider.value:=1;
   valueSlider.onChanging:=scene.SliderChanging; valueSlider.onChange:=scene.SliderChanged;
   TUILabel.Create(120,22,content,'Lab\LogValue').Setup('1').SetPos(596,390);
   AddCaption('Cubic (-8..8)',16,434,240);
   valueSlider:=TUISlider.Create(320,22,content,'Cubic').Setup(-8,8,0,TVarScale.Cubic);
   valueSlider.SetPos(260,430); valueSlider.value:=0;
   valueSlider.onChanging:=scene.SliderChanging; valueSlider.onChange:=scene.SliderChanged;
   TUILabel.Create(120,22,content,'Lab\CubicValue').Setup('0').SetPos(596,430);
   sliderResult:=TUILabel.Create(content.clientWidth-32,22,content,'Lab\SliderResult').Setup('Drag a value slider.');
   sliderResult.SetPos(16,478).SetAnchors(anchorTop);

   AddTitle('Scrollbars with signed and non-zero minimum ranges:',516);
   AddCaption('-10..10 (page size 0)',16,550,240);
   slider:=TUIScrollBar.CreateH(320,18,content,'Lab\SignedScroll');
   slider.SetPos(260,550); slider.SetRange(-10,10,0); slider.MoveTo(0);
   AddCaption('100..300 (page size 50)',16,586,240);
   slider:=TUIScrollBar.CreateH(320,18,content,'Lab\OffsetScroll');
   slider.SetPos(260,586); slider.SetRange(100,300,50); slider.MoveTo(150);
  end;

 procedure TUILabScene.SliderChanging(sender:TUISlider);
  var
   valueText:String8;
  begin
   if sliderResult=nil then exit;
   valueText:=FloatToStrF(sender.value,ffGeneral,6,0);
   TUILabel(FindElement('Lab\'+sender.name+'Value')).caption:=valueText;
   sliderResult.caption:='Changing '+sender.name+' = '+valueText;
  end;

 procedure TUILabScene.SliderChanged(sender:TUISlider);
  begin
   if sliderResult=nil then exit;
   SliderChanging(sender);
   sliderResult.caption:='Committed '+sender.name+' = '+FloatToStrF(sender.value,ffGeneral,6,0);
  end;

// --- Page: Out-of-order elements ---------------------------------------------

 procedure HitClick;
  begin
   if hitResult<>nil then hitResult.caption:='Clicked: '+TUIButton.Sender.name;
  end;

 procedure PageOutOfOrder;
  var
   panel,pinned,mid:TUIElement;
   btn:TUIButton;
   i:integer;
  begin
   AddTitle('Out-of-order layout and clipping / hit testing.',8);
   AddTitle('Five tiles follow TRowLayout; the pinned tile is positioned manually.',30);

   // Managed children: laid out vertically by the panel's row layout.
   // Explicit height (8+8 padding + 5*28 + 4*6 spacing = 180) so clientHeight is
   // valid immediately — the auto-height overload reports 0 until the first
   // reflow, which made the pinned button below land at the top of the panel.
   panel:=CreateVerticalContainer(220,180,content,8,6,false,'Lab\OOOPanel');
   panel.SetPos(16,60);
   panel.style.SetAttr('fill','$FF304058');
   panel.style.SetAttr('border-color','$FF90A0C0');
   panel.shape:=TUIShape.shapeFull;
   for i:=1 to 5 do
    AddTile(panel,200,28,'Row item '+IntToStr(i));

   // Out-of-order child: order>=$10000 makes IsOutOfOrder true, so the layouter
   // skips it and it stays where we put it; noParentClip lets it cross the edge.
   pinned:=AddTile(panel,140,30,'Pinned');
   pinned.SetPos(panel.clientWidth-50,panel.clientHeight-15);
   pinned.order:=$10000;             // stay-on-top + excluded from layout
   pinned.flags.noParentClip:=true;  // not clipped by the panel

   AddCaption('Direct and deep noParentClip',360,60,360);
   panel:=TUIElement.Create(180,116,content,'HT\Panel');
   panel.SetPos(360,88);
   panel.styleInfo:='fill:#405068; border-color:#90A0C0; border-width:1';
   panel.shape:=shapeFull;
   btn:=TUIButton.Create(150,30,panel,'HT\Popup').Setup('Escapes clipping');
   btn.SetPos(194,14); btn.flags.noParentClip:=true; btn.onClick:=@HitClick;
   btn:=TUIButton.Create(150,30,panel,'HT\Clipped').Setup('Clipped button');
   btn.SetPos(120,62); btn.onClick:=@HitClick;

   panel:=TUIElement.Create(180,116,content,'HT\Panel2');
   panel.SetPos(360,230);
   panel.styleInfo:='fill:#405068; border-color:#90A0C0; border-width:1';
   panel.shape:=shapeFull;
   mid:=TUIElement.Create(140,90,panel,'HT\Mid');
   mid.SetPos(12,12); mid.shape:=shapeFull; mid.styleInfo:='fill:#304058';
   btn:=TUIButton.Create(150,30,mid,'HT\Deep').Setup('Deep escape');
   btn.SetPos(182,20); btn.flags.noParentClip:=true; btn.onClick:=@HitClick;
   AddTitle('Click escaped buttons; the hidden part of the clipped button cannot be hit.',366);
   hitResult:=TUILabel.Create(content.clientWidth-32,22,content,'HT\Result').Setup('Clicked: (none)');
   hitResult.SetPos(16,396).SetAnchors(anchorTop);
  end;

// --- Page: Hints -------------------------------------------------------------

 // Manual hint at the cursor; rich SML markup is honoured by BuildSimpleHint.
 procedure ShowManualHint;
  begin
   ShowSimpleHint('{B}Manual hint{/B} via ShowSimpleHint.~'+
     'Stays a few seconds, supports {I}markup{/I}.',nil,-1,-1,4000);
  end;

 procedure ShowQuestion;
  begin
   Ask('[Confirmation]~Apply these settings?','','');
  end;

 procedure PageHints;
  var
   col:TUIElement;
   b:TUIElement;
  begin
   AddTitle('Hints support rich SML markup. Hover the tiles, or trigger one manually.',8);

   // Hover hints: set TUIElement.hint with SML; the hover pipeline shows them after a short delay.
   col:=CreateVerticalContainer(280,content,0,8,false,'');
   col.SetPos(16,40);
   TUILabel.Create(260,18,col).Setup('Hover these (rich .hint):');

   b:=AddTile(col,260,30,'Bold in hint');
   b.hint:='This hint contains {B}bold{/B} text.';

   b:=AddTile(col,260,30,'Colored words');
   b.hint:='{C=ff8080}Red{/C}, {C=80ff80}green{/C} and {C=8cd0ff}blue{/C} words.';

   b:=AddTile(col,260,30,'Italic + underline');
   b.hint:='Mix of {I}italic{/I} and {U}underline{/U} styles.';

   b:=AddTile(col,260,30,'Multi-line hint');
   b.hint:='First line~{B}Second{/B} line~Third {C=ffd080}line{/C}';

   b:=AddTile(col,260,30,'Literal brace');
   b.hint:='Use {{ to show a literal brace: {{tag}.'; // {{ escapes the opening brace

   // Manual hint: shown on demand at the cursor.
   col:=CreateVerticalContainer(280,content,0,8,false,'');
   col.SetPos(320,40);
   TUILabel.Create(260,18,col).Setup('Manual hint (ShowSimpleHint):');
   TUIButton.Create(260,30,col,'Lab\ShowHint').Setup('Show hint now').onClick:=@ShowManualHint;
   TUILabel.Create(260,36,col).Setup('Appears at the cursor, fades out.');
   TUIButton.Create(260,30,col,'Lab\ShowQuestion').Setup('Open confirmation').onClick:=@ShowQuestion;
  end;

// --- Page: Table -------------------------------------------------------------

 type
  // Table events are methods
  TTablePage=class
   procedure RowSelected(table:TUITable;row:integer);
   procedure RowActivated(table:TUITable;row:integer);
  end;

 var
  tablePage:TTablePage;

 function SizeText(size:int64):String8;
  begin
   if size<1024 then result:=IntToStr(size)+' B'
    else if size<1024*1024 then result:=IntToStr((size+1023) div 1024)+' KB'
    else result:=IntToStr((size+512*1024) div (1024*1024))+' MB';
  end;

 // Folders first (group 0), then files (group 1); '..' above all (group -1, tag -1)
 procedure FillFolderTable;
  var
   roots:Strings8;
   i,row:integer;
  begin
   folderTable.ClearRows;
   if folderPath='' then begin
    roots:=Folder.Roots;
    SetLength(folderItems,length(roots));
    for i:=0 to high(roots) do begin
     folderItems[i].name:=roots[i];
     folderItems[i].info.isDirectory:=true;
     row:=folderTable.AddRow(i,0);
     folderTable.SetCell(row,0,roots[i]);
    end;
   end else begin
    folderTable.SetCell(folderTable.AddRow(-1,-1),0,'..');
    folderItems:=Folder.ListItems(folderPath);
    for i:=0 to high(folderItems) do
     with folderItems[i] do begin
      if info.isDirectory then row:=folderTable.AddRow(i,0)
       else row:=folderTable.AddRow(i,1);
      folderTable.SetCell(row,0,name);
      if not info.isDirectory then folderTable.SetCell(row,1,SizeText(info.size),info.size);
      folderTable.SetCell(row,2,FormatDateTime('yyyy-mm-dd hh:nn',info.timestamp),info.timestamp);
     end;
   end;
   folderTable.selected:=folderTable.RowAt(0);
   if folderPath='' then folderInfo.Setup('Drives')
    else folderInfo.Setup(folderPath);
  end;

 procedure TTablePage.RowSelected(table:TUITable;row:integer);
  begin
   if row>=0 then folderInfo.Setup(folderPath+'  >  '+table.CellText(row,0));
  end;

 procedure TTablePage.RowActivated(table:TUITable;row:integer);
  var
   tag:NativeInt;
  begin
   tag:=table.RowTag(row);
   if tag<0 then begin // '..': the parent folder, the drive roots above a root
    if ExtractFileDir(ExcludeTrailingPathDelimiter(folderPath))=ExcludeTrailingPathDelimiter(folderPath) then
     folderPath:=''
    else
     folderPath:=ExtractFileDir(ExcludeTrailingPathDelimiter(folderPath));
    FillFolderTable;
   end else
   if folderItems[tag].info.isDirectory then begin
    if folderPath='' then folderPath:=IncludeTrailingPathDelimiter(folderItems[tag].name)
     else folderPath:=IncludeTrailingPathDelimiter(folderPath)+folderItems[tag].name;
    FillFolderTable;
   end else
    folderInfo.Setup('Activated: '+folderItems[tag].name);
  end;

 procedure PageTable;
  var
   scope:TUIElement;
   edit:TUIEditBox;
  begin
   AddTitle('Click a header to sort, again to reverse. Double click or Enter opens a folder.',8);
   AddTitle('The arrows, PgUp/PgDn, Home/End and Enter work from the edit box too (keyScope).',30);
   if tablePage=nil then tablePage:=TTablePage.Create;
   if folderPath='' then folderPath:=GetCurrentDir;
   // the edit box and the table in one key scope
   scope:=AddRow(56,content.clientHeight-64);
   scope.SetAnchors(anchorAll);
   edit:=TUIEditBox.Create(320,26,scope,'Lab\TableEdit');
   edit.defaultText:=Str32('Focus here, then press Down');
   folderInfo:=TUILabel.Create(scope.clientWidth-340,18,scope);
   folderInfo.SetPos(340,4).SetAnchors(anchorTop);
   folderTable:=TUITable.Create(scope.clientWidth,scope.clientHeight-36,scope,'Lab\Table');
   folderTable.SetPos(0,36).SetAnchors(anchorAll);
   folderTable.AddColumn('Name',0);
   folderTable.AddColumn('Size',90,taRight,tsKey);
   folderTable.AddColumn('Modified',150,taLeft,tsKey);
   folderTable.SortBy(0);
   folderTable.keyScope:=scope;
   folderTable.onSelect:=tablePage.RowSelected;
   folderTable.onActivate:=tablePage.RowActivated;
   FillFolderTable;
  end;

// --- Page: Files -------------------------------------------------------------

 function LabRequest(mode:TFileDialogMode):TFileDialogRequest;
 begin
  result:=TFileDialogRequest.Init(mode);
  result.folder:='.';
  result.AddType('PNG image','*.png','.png');
  result.AddType('TGA image','*.tga','.tga');
 end;

 procedure OpenFileDialog;
 var
  request:TFileDialogRequest;
 begin
  request:=LabRequest(fdOpen);
  request.options:=[fdoMultiSelect,fdoAllFiles];
  fileScene.dialog.Setup(request);
  fileScene.Open;
 end;

 procedure SaveFileDialog;
 var
  request:TFileDialogRequest;
 begin
  request:=LabRequest(fdSave);
  request.fileName:='example';
  fileScene.dialog.Setup(request);
  fileScene.Open;
 end;

 procedure TUILabScene.FileDone(dialog:TUIFileDialog;const value:TFileDialogResult);
 begin
  if fileInfo=nil then exit;
  if not value.accepted then fileInfo.Setup('Cancelled')
  else if length(value.paths)>1 then
   fileInfo.Setup('Selected '+IntToStr(length(value.paths))+' files, the first: '+value.path)
  else fileInfo.Setup('Selected (no file is written): '+value.path);
 end;

 procedure PageFiles;
 begin
  AddTitle('Modal file selection: path, folders, several files, file name, format and overwrite confirmation.',6);
  AddTitle('Save returns a path only; this demo does not write the file.',30);
  TUIButton.Create(160,30,content,'Lab\FileOpen').Setup('Open...').SetPos(12,70);
  UIButton('Lab\FileOpen',true).onClick:=@OpenFileDialog;
  TUIButton.Create(160,30,content,'Lab\FileSave').Setup('Save As...').SetPos(184,70);
  UIButton('Lab\FileSave',true).onClick:=@SaveFileDialog;
  fileInfo:=TUILabel.Create(content.clientWidth-24,48,content,'Lab\FileResult');
  fileInfo.SetPos(12,116).SetAnchors(anchorTop);
 end;

// --- Page: Color picker ------------------------------------------------------

constructor THexColorEditor.Create(parent:TUIElement;const name:String8);
 begin
  inherited;
  TUILabel.Create(240,22,self,name+'\Title').Setup('Application HEX editor');
  input:=TUIEditBox.Create(240,26,self,name+'\Hex'); input.SetPos(0,26);
  input.maxLength:=8; input.onChange:=EditChanged;
 end;

procedure THexColorEditor.SetColor(value:cardinal);
 begin
  inherited;
  if alphaEnabled then input.text:=Conv.ToHex(color,8)
   else input.text:=Conv.ToHex(color and $FFFFFF,6);
 end;

function THexColorEditor.CanAccept:boolean;
 var
  n:int64;
  digits:integer;
 begin
  if alphaEnabled then digits:=8 else digits:=6;
  result:=(length(input.text)=digits) and TryStrToInt64('$'+string(input.text),n) and (n>=0) and (n<=High(cardinal));
 end;
function THexColorEditor.PreferredSize:TVec2;
 begin result:=Vec2(240,58); end;
function THexColorEditor.InitialFocus:TUIElement;
 begin result:=input; end;
procedure THexColorEditor.EditChanged;
 var n:int64;
 begin
  if CanAccept and TryStrToInt64('$'+string(input.text),n) then ChooseColor(cardinal(n));
 end;
procedure THexColorEditor.Refresh;
 begin
  if alphaEnabled then input.maxLength:=8 else input.maxLength:=6;
 end;

procedure TUILabScene.ColorPreview(sender:TUIColorButton;oldColor,newColor:cardinal);
 begin if colorResult<>nil then colorResult.caption:='Preview ARGB $'+Conv.ToHex(newColor,8); end;
procedure TUILabScene.ColorChanged(sender:TUIColorButton;oldColor,newColor:cardinal);
 begin
  if colorResult=nil then exit;
  inc(colorCommits);
  colorResult.caption:='Commit '+Conv.ToStr(colorCommits)+' ARGB $'+Conv.ToHex(newColor,8);
 end;
procedure TUILabScene.ColorCancelled(sender:TUIColorButton;oldColor,newColor:cardinal);
 begin if colorResult<>nil then colorResult.caption:='Cancel ARGB $'+Conv.ToHex(oldColor,8); end;
procedure TUILabScene.SaveColors;
 begin
  inc(colorSaves);
  saveResult.caption:='Save '+Conv.ToStr(colorSaves)+' ARGB $'+Conv.ToHex(colorA.color,8)+
   ' $'+Conv.ToHex(colorB.color,8);
 end;

procedure TUILabScene.ToggleColorAlpha;
 begin colorA.alphaEnabled:=TUIToggleButton(TUIButton.Sender).toggled; end;

procedure PageColors;
 var
  custom:TUIColorButton;
 begin

  colorCommits:=0; colorSaves:=0;
  AddTitle('Choose a color, then click Save or another swatch. Escape cancels.',8);
  AddCaption('RGBA',20,40,120);
  AddCaption('RGB only',150,40,120);
  AddCaption('HEX editor',280,40,180);
  colorA:=TUIColorButton.Create(100,36,content,'Colors\A');
  colorA.SetPos(20,64); colorA.color:=$FF40A0D0;
  colorA.onPreview:=scene.ColorPreview; colorA.onChange:=scene.ColorChanged; colorA.onCancel:=scene.ColorCancelled;
  colorB:=TUIColorButton.Create(100,36,content,'Colors\B');
  colorB.SetPos(150,64); colorB.color:=$FFD09040;
  colorB.alphaEnabled:=false;
  colorB.onPreview:=scene.ColorPreview; colorB.onChange:=scene.ColorChanged; colorB.onCancel:=scene.ColorCancelled;
  custom:=TUIColorButton.Create(100,36,content,'Colors\Custom');
  custom.SetPos(280,64); custom.color:=$FF406040; custom.editorClass:=THexColorEditor;
  custom.onPreview:=scene.ColorPreview; custom.onChange:=scene.ColorChanged; custom.onCancel:=scene.ColorCancelled;
  TUILabel.Create(240,22,content,'Colors\CustomLabel').Setup('Custom ARGB HEX editor').SetPos(280,104);
  TUICheckBox.Create(230,24,content,'Colors\AlphaEnabled').Setup('Alpha for first picker',true).SetPos(20,112);
  UIButton('Colors\AlphaEnabled').onClickMethod:=scene.ToggleColorAlpha;
  TUIButton.Create(100,32,content,'Colors\Save').Setup('Save').SetPos(460,64);
  UIButton('Colors\Save').onClickMethod:=scene.SaveColors;
  colorResult:=TUILabel.Create(content.clientWidth-40,26,content,'Colors\Result').Setup('Preview / commit / cancel'); colorResult.SetPos(20,150).SetAnchors(anchorTop);
  saveResult:=TUILabel.Create(content.clientWidth-40,26,content,'Colors\Saved').Setup('Saved colors: (none)'); saveResult.SetPos(20,182).SetAnchors(anchorTop);
  // Edge placement uses the same editor and shared recent colors.
  custom:=TUIColorButton.Create(80,30,content,'Colors\Edge');
  custom.SetPos(content.clientWidth-90,content.clientHeight-45).SetAnchors(1,1,1,1);
  custom.color:=$80A060C0;
  custom.onPreview:=scene.ColorPreview; custom.onChange:=scene.ColorChanged; custom.onCancel:=scene.ColorCancelled;
  AddCaption('Edge placement and shared recent colors',16,content.clientHeight-38,420).SetAnchors(anchorBottomLeft);
 end;

// --- Page: Menus and actions -------------------------------------------------

procedure CmdNew;
 begin
  menuResult.caption:='Menu: New';
 end;

procedure CmdOpen;
 begin
  menuResult.caption:='Menu: Open';
 end;

procedure CmdSave;
 begin
  menuResult.caption:='Menu: Save';
 end;

procedure CmdRecent;
 begin
  menuResult.caption:='Menu: '+TUIButton.Sender.caption;
 end;

// The Menu button owns the menu: the menu opens below it, the next press closes it.
// A tool button takes no focus, so closing the menu returns the focus where it was
procedure ShowDemoMenu;
 begin
  demoMenu.OpenBelow(UIButton('MenuBtn'));
 end;

// Popup menu: lines with shortcut texts (display only), separators, disabled lines, submenus.
// A line is a button: its command is onClick, onClickAsync, onClickEvent or a method in 'handler'.
// A submenu opens on hover (after a delay), a click or Right/Enter; Left/Esc close one level
procedure CreateDemoMenu;
 var
  recent,older:TUIPopupMenu;
 begin
  demoMenu:=TUIPopupMenu.Create(content,'DemoMenu');
  demoMenu.Add('New','Ctrl+N').onClick:=@CmdNew;
  demoMenu.Add('Open...','Ctrl+O').onClick:=@CmdOpen;
  recent:=demoMenu.AddSubmenu('Recent files');
  recent.Add('notes.txt').onClick:=@CmdRecent;
  recent.Add('picture.png').onClick:=@CmdRecent;
  older:=recent.AddSubmenu('Older');
  older.Add('draft.txt').onClick:=@CmdRecent;
  older.Add('old.png').onClick:=@CmdRecent;
  demoMenu.Add('Save','Ctrl+S').onClick:=@CmdSave;
  demoMenu.AddSeparator;
  demoMenu.Add('Undo','Ctrl+Z').Disable;
  demoMenu.Add('Redo','Ctrl+Y').Disable;
 end;

procedure TUILabScene.CreateActions;
 function Act(const id,caption:String8;handler:TObjProcedure;const shortcuts:String8=''):TUIAction;
  begin
   result:=AddAction(id,caption,handler);
   barActions:=barActions+[result];
   barShortcuts:=barShortcuts+[shortcuts];
  end;
 begin
  acts.new:=Act('file.new','&New',BarCommand,'Ctrl+N');
  acts.open:=Act('file.open','&Open...',BarCommand,'Ctrl+O');
  acts.recent1:=Act('file.recent1','&notes.txt',BarCommand);
  acts.recent2:=Act('file.recent2','&picture.png',BarCommand);
  acts.save:=Act('file.save','&Save',BarCommand,'Ctrl+S');
  acts.undo:=Act('edit.undo','&Undo',BarUndo,'Ctrl+Z');
  acts.cut:=Act('edit.cut','Cu&t',BarCommand,'Ctrl+X');
  acts.copy:=Act('edit.copy','&Copy',BarCommand,'Ctrl+C');
  acts.paste:=Act('edit.paste','&Paste',BarCommand,'Ctrl+V');
  acts.layers:=Act('view.layers','&Layers',TogglePanel,'F7');
  acts.layers.mark:=TActionMark.Check;
  acts.colors:=Act('view.colors','&Colors',TogglePanel,'F8');
  acts.colors.mark:=TActionMark.Check;
  acts.small:=Act('view.small','&Small',SelectSize);
  acts.medium:=Act('view.medium','&Medium',SelectSize);
  acts.large:=Act('view.large','&Large',SelectSize);
  acts.small.tag:=1; acts.medium.tag:=2; acts.large.tag:=3;
  acts.small.mark:=TActionMark.Radio;
  acts.medium.mark:=TActionMark.Radio;
  acts.large.mark:=TActionMark.Radio;
  iconSize:=2;
  acts.zoomIn:=Act('view.zoomIn','Zoom &in',BarCommand,'Ctrl+=, Ctrl+NumAdd');
  acts.zoomOut:=Act('view.zoomOut','Zoom &out',BarCommand,'Ctrl+-, Ctrl+NumSub');
  acts.about:=Act('help.about','&About',BarCommand);
  acts.undo.hint:='Undo the last command';
 end;

// One place for the state of all the actions: the engine calls it each frame
procedure TUILabScene.UpdateActions;
 var
  a:TUIAction;
  onPage:boolean;
 begin
  if acts.undo=nil then exit;
  onPage:=barResult<>nil;
  for a in barActions do a.enabled:=onPage;
  acts.undo.enabled:=onPage and (barCommands>0);
  acts.layers.checked:=showLayers;
  acts.colors.checked:=showColors;
  acts.small.checked:=iconSize=1;
  acts.medium.checked:=iconSize=2;
  acts.large.checked:=iconSize=3;
 end;

procedure ShowBarResult(const text:String8);
 begin
  if barResult<>nil then barResult.caption:='Menu bar: '+text;
 end;

// A handler of several actions: TUIAction.executing tells which one runs
procedure TUILabScene.BarCommand;
 begin
  inc(barCommands);
  ShowBarResult(MenuCaptionText(TUIAction.executing.caption));
 end;

procedure TUILabScene.BarUndo;
 begin
  dec(barCommands);
  ShowBarResult('Undo ('+Conv.ToStr(barCommands)+' left)');
 end;

procedure TUILabScene.TogglePanel;
 begin
  if TUIAction.executing=acts.layers then showLayers:=not showLayers
   else showColors:=not showColors;
  ShowBarResult(MenuCaptionText(TUIAction.executing.caption));
 end;

procedure TUILabScene.SelectSize;
 begin
  iconSize:=TUIAction.executing.tag;
  ShowBarResult('Size '+MenuCaptionText(TUIAction.executing.caption));
 end;

procedure PageMenus;
 var
  bar:TUIMenuBar;
  m,s:TUIPopupMenu;
  tools:TUIElement;
 begin
  AddTitle('F10 or Alt + letter opens the menu. The toolbar shares action state and shortcuts.',8);
  bar:=TUIMenuBar.Create(content,'MenuBar');
  bar.SetPos(0,36).SetAnchors(0,0,1,0);
  m:=bar.AddSubmenu('&File');
  m.Add(acts.new);
  m.Add(acts.open);
  s:=m.AddSubmenu('&Recent files');
  s.Add(acts.recent1);
  s.Add(acts.recent2);
  m.Add(acts.save);
  m:=bar.AddSubmenu('&Edit');
  m.Add(acts.undo);
  m.AddSeparator;
  m.Add(acts.cut);
  m.Add(acts.copy);
  m.Add(acts.paste);
  m:=bar.AddSubmenu('&View');
  s:=m.AddSubmenu('&Panels');
  s.Add(acts.layers);
  s.Add(acts.colors);
  s:=m.AddSubmenu('&Size');
  s.Add(acts.small);
  s.Add(acts.medium);
  s.Add(acts.large);
  m.AddSeparator;
  m.Add(acts.zoomIn);
  m.Add(acts.zoomOut);
  bar.AddSubmenu('&Tools').ownerItem.Disable; // a disabled heading is skipped
  bar.AddSubmenu('&Help').Add(acts.about);
  TUIEditBox.Create(200,24,content,'MenuBarEdit').SetPos(20,80);
  barResult:=TUILabel.Create(content.clientWidth-40,22,content,'MenuBarResult');
  barResult.SetPos(20,122);
  barResult.caption:='Menu bar: -';
  // the toolbar: the same actions, the hints show their shortcuts
  tools:=TUIElement.Create(400,30,content,'MenuBarTools');
  tools.SetPos(20,156);
  tools.layout:=TRowLayout.CreateHorizontal(6);
  TUIToolButton.Create(70,28,tools,'MenuBarTools\Undo').Setup('Undo').action:=acts.undo;
  TUIToolButton.Create(70,28,tools,'MenuBarTools\Save').Setup('Save').action:=acts.save;
  TUIToggleButton.Create(70,28,tools,'MenuBarTools\Layers').Setup('Layers').action:=acts.layers;
  TUIToggleButton.Create(70,28,tools,'MenuBarTools\Colors').Setup('Colors').action:=acts.colors;
  AddTitle('Standalone popup menu: nested submenus, disabled commands and shortcut labels.',226);
  TUIToolButton.Create(160,30,content,'MenuBtn').Setup('Open popup').SetPos(20,262);
  UIButton('MenuBtn').onClick:=@ShowDemoMenu;
  menuResult:=TUILabel.Create(400,24,content,'MenuResult').Setup('Menu: -');
  menuResult.SetPos(20,306);
  CreateDemoMenu;
 end;

// --- Navigation --------------------------------------------------------------

 procedure ShowPage(index:integer);
  var
   i:integer;
  begin
   // Disabled actions still consume their shortcuts: remove the bindings while
   // away from the menu page so they cannot interfere with other examples.
   for i:=0 to high(barActions) do barActions[i].shortcuts:='';
   // Clear page references before deleting the widgets (a color popup may cancel on removal).
   colorResult:=nil;
   saveResult:=nil;
   colorA:=nil; colorB:=nil;
   menuResult:=nil; barResult:=nil; demoMenu:=nil;
   sliderResult:=nil; hitResult:=nil;
   completeEdit:=nil;
   btnTarget:=nil;
   dynList:=nil;
   dynCountLabel:=nil;
   freeSlider:=nil;
   sliderValLabel:=nil;
   folderTable:=nil;
   folderInfo:=nil;
   fileInfo:=nil;
   content.DeleteChildren;
   case index of
    0: PageLayouts;
    1: PageStates;
    2: PageInput;
    3: PageScroll;
    4: PageOutOfOrder;
    5: PageHints;
    6: PageTable;
    7: PageFiles;
    8: PageLabels;
    9: PageColors;
    10: PageMenus;
   end;
   scene.UpdateActions;
   if index=10 then
    for i:=0 to high(barActions) do barActions[i].shortcuts:=barShortcuts[i];
  end;

 procedure TabLayouts;  begin ShowPage(0); end;
 procedure TabStates;   begin ShowPage(1); end;
 procedure TabInput;    begin ShowPage(2); end;
 procedure TabScroll;   begin ShowPage(3); end;
 procedure TabOutOfOrder; begin ShowPage(4); end;
 procedure TabHints;    begin ShowPage(5); end;
 procedure TabTable;    begin ShowPage(6); end;
 procedure TabFiles;    begin ShowPage(7); end;
 procedure TabLabels;   begin ShowPage(8); end;
 procedure TabColors;   begin ShowPage(9); end;
 procedure TabMenus;    begin ShowPage(10); end;

// --- Application -------------------------------------------------------------

procedure TUILabApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Apus Game Engine: UI Lab';
  requestBackend.graphicsAPI:=gaOpenGL2;
  startupScenes.debug:=true;
 end;

procedure TUILabApp.SetupGameSettings(var settings:TGameSettings);
 begin
  inherited;
  settings.mode:=dmWindow; // resizeable window — needed for layout demos
 end;

procedure TUILabApp.CreateScenes;
 begin
  inherited;
  scene:=TUILabScene.Create('UILab');
  scene.CreateActions;
  fileScene:=TFileDialogScene.Create('LabFile');
  fileScene.dialog.onDone:=scene.FileDone;
  game.SwitchToScene('UILab');
 end;

// --- Scene -------------------------------------------------------------------

procedure TUILabScene.InitGfx;
 var
  tabViewport:TUIScrollable;
  tabBar:TUIScrollBar;
 begin
  ApplyLabTheme;

  // Left sidebar: vertical tab stack. Scales to many tabs without crowding a top bar.
  tabViewport:=TUIScrollable.Create(sideBarWidth-18,UI.clientHeight-48,UI,'Lab\TabScroll');
  tabViewport.SetPos(6,6).SetAnchors(anchorLeft);
  tabsPanel:=TUIGroupBox.Create(sideBarWidth-18,11*36,tabViewport,'Lab\Tabs');
  tabsPanel.SetPos(0,0);
  tabBar:=TUIScrollBar.CreateV(10,UI.clientHeight-48,UI,'Lab\TabScrollbar');
  tabBar.SetPos(sideBarWidth-11,6).SetAnchors(anchorLeft);
  tabBar.autoHide:=true;
  tabBar.Link(tabViewport);
  tabsPanel.layout:=TRowLayout.CreateVertical(6);
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\LayoutsTab').Setup('Layouts',true).onClick:=@TabLayouts;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\StatesTab').Setup('States').onClick:=@TabStates;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\InputTab').Setup('Input').onClick:=@TabInput;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\ScrollTab').Setup('Scroll / sliders').onClick:=@TabScroll;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\HitTab').Setup('Layout / hit test').onClick:=@TabOutOfOrder;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\HintsTab').Setup('Hints').onClick:=@TabHints;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\TableTab').Setup('Table').onClick:=@TabTable;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\FilesTab').Setup('Files').onClick:=@TabFiles;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\LabelsTab').Setup('Labels / window').onClick:=@TabLabels;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\ColorsTab').Setup('Color picker').onClick:=@TabColors;
  TUIToggleButton.Create(sideBarWidth-24,30,tabsPanel,'Lab\MenusTab').Setup('Menus / actions').onClick:=@TabMenus;

  // Theme toggle pinned to the bottom of the sidebar.
  themeBtn:=TUIButton.Create(sideBarWidth-12,30,UI,'Lab\Theme').Setup('Theme: Dark');
  themeBtn.SetPos(6,UI.clientHeight-36).SetAnchors(anchorBottomLeft);
  themeBtn.onClick:=@ThemeToggleClick;

  // Content area fills everything to the right of the sidebar and follows the window.
  content:=TUIElement.Create(UI.clientWidth-sideBarWidth,UI.clientHeight,UI,'Lab\Content');
  content.SetPos(sideBarWidth,0);
  content.SetAnchors(anchorAll);

  ShowPage(0);
 end;

procedure TUILabScene.Render;
 var
  xPos:integer;
 begin
  gfx.target.Clear(themeBg);
  xPos:=content.globalRect.Left;
  draw.FillRect(0,0,xPos-1,window.canvasHeight-1,sideBarBg);
  if (freeSlider<>nil) and (sliderValLabel<>nil) then
   sliderValLabel.Setup('Value: '+IntToStr(round(freeSlider.value)));
  inherited;
 end;

end.
