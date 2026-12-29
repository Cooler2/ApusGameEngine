program Scenes;
{$APPTYPE GUI}

uses {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,SysUtils,Types,Apus.EventMan,Apus.Geom2D,Apus.Engine.API,
  Apus.Engine.GameApp,Apus.Engine.UIScene,Apus.Engine.UI,Apus.Engine.UIShapes,
  Apus.Engine.SceneEffects,Apus.Engine.Types,Apus.Engine.Style;

type
  TGalleryScene=class(TUIScene)
   speedButton,shadowButton,blurButton:TUIButton;
   procedure Load; override;
   procedure Render; override;
  end;

  // A windowed scene is rendered above the fullscreen scene.
  TSceneW=class(TUIScene)
   modalTitle:TUILabel;
   shadowButton,blurButton:TUIButton;
   procedure Load; override;
   procedure Render; override;
  end;

  TScenesApp=class(TGameApplication)
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;

const
  screenNames:array[TScreenTransition] of String8=(
    'Crossfade','Dip to black','Wipe right','Wipe left','Curtain','Zoom','Rise','Turn');
  windowIDs:array[0..17] of integer=(
    weFade,weLift,weDrop,weGlide,weFocus,weReveal,
    weScale,weStretch,weTV,weReverseTV,weFromBottom,weFromTop,
    weFromLeft,weFromRight,weSoftBottom,weSoftTop,weSoftLeft,weSoftRight);
  windowNames:array[0..17] of String8=(
    'Fade','Lift','Drop','Glide','Focus','Reveal',
    'Scale','Stretch','TV','Reverse TV','From bottom','From top',
    'From left','From right','Soft bottom','Soft top','Soft left','Soft right');
  speeds:array[boolean] of String8=('Speed   1x','Speed   0.25x');
  blurLabels:array[boolean] of String8=('Blur off','Blur on');
  shadowLabels:array[boolean] of String8=('Shadow off','Shadow on');
  shadowColors:array[boolean] of cardinal=(0,$90000000);
  blurStrength=0.0625; // radius of one physical pixel at 96 DPI, two at 192 DPI

var
  application:TScenesApp;
  titleFont,bodyFont,sceneFont:cardinal;
  slow:boolean;
  useBlur:boolean=true;
  useShadow:boolean=true;
  selectedWindow:integer;

procedure TScenesApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Scenes';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(960,640);
  windowSetup.resizable:=true;
  SetupFixedCanvas(960,640);
 end;

procedure TScenesApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  titleFont:=txt.GetFont('Default',16,fsBold);
  bodyFont:=txt.GetFont('Default',10);
  sceneFont:=txt.GetFont('Default',32,fsBold);
  TGalleryScene.Create('SceneA');
  TGalleryScene.Create('SceneB');
  TSceneW.Create('SceneW',false);
  game.SwitchToScene('SceneA');
 end;

procedure EventHandler(event:TEventStr;tag:TTag);
 var
  e,arg:TEventStr;
  scene:TUIScene;
  nextScene,background:TGameScene;
  index,duration:integer;

  procedure SetBlur(enabled:boolean);
  begin
   if background.effect is TBlurEffect then begin
    if enabled then TBlurEffect(background.effect).Apply(duration)
     else TBlurEffect(background.effect).Remove(duration);
   end else
   if enabled and (background.effect=nil) then
    TBlurEffect.Create(background,blurStrength,duration,0,$808080);
  end;

 begin
  if not EventOfClass(event,'Logic',e) then exit;
  scene:=TUIScene(game.GetScene('SceneW'));
  background:=game.TopmostVisibleScene(true);
  duration:=360;
  if slow then duration:=duration*4;
  if SameText(e,'CloseWindow') then begin
   TShowWindowEffect.Create(scene,duration,sweHide,windowIDs[selectedWindow]);
   SetBlur(false);
  end else if SameText(e,'Speed') then slow:=not slow
  else if SameText(e,'Backdrop') then begin
   useBlur:=not useBlur;
   if scene.IsActive then SetBlur(useBlur);
  end
  else if SameText(e,'Shadow') then begin
   useShadow:=not useShadow;
   if scene.IsActive then scene.shadowColor:=shadowColors[useShadow];
  end
  else if SameText(e,'AskExit') then
   application.Ask('Close the scenes demo?','Engine\Cmd\Exit','')
  else if EventOfClass(e,'Screen',arg) then begin
   index:=StrToIntDef(arg,-1);
   if (index<0) or (index>ord(high(screenNames))) then exit;
   if background=game.GetScene('SceneA') then
    nextScene:=game.GetScene('SceneB')
   else nextScene:=game.GetScene('SceneA');
   TTransitionEffect.Create(nextScene,duration*3 div 2,TScreenTransition(index));
  end else if EventOfClass(e,'Window',arg) then begin
   if scene.IsActive then exit;
   index:=StrToIntDef(arg,-1);
   if (index<0) or (index>high(windowIDs)) then exit;
   selectedWindow:=index;
   scene.shadowColor:=shadowColors[useShadow];
   SetBlur(useBlur);
   TShowWindowEffect.Create(scene,duration,sweShowModal,windowIDs[selectedWindow]);
  end;
 end;

procedure TGalleryScene.Load;
 var
  kind:TScreenTransition;
  i:integer;
  function Button(x,y,w:integer;const caption,event:String8):TUIButton;
  var
   id:String8;
  begin
   id:=name+'\'+event;
   result:=TUIButton.Create(w,38,UI,id).Setup(caption);
   result.SetPos(x,y);
   result.styleInfo:='fill:#25364A; border-color:#40536B; border-width:1; radius:7; inner-fill:0; inner-border-color:0';
   Link('UI\'+id+'\OnClick','Logic\'+event);
  end;
 begin
  for kind:=low(screenNames) to high(screenNames) do begin
   i:=ord(kind);
   Button(36+i mod 2*164,286+i div 2*48,154,screenNames[kind],'Screen\'+IntToStr(i));
  end;
  for i:=0 to high(windowIDs) do
   Button(402+i mod 3*177,286+i div 3*48,167,windowNames[i],'Window\'+IntToStr(i));
  speedButton:=Button(36,526,154,speeds[slow],'Speed');
  shadowButton:=Button(652,225,136,shadowLabels[useShadow],'Shadow');
  blurButton:=Button(798,225,126,blurLabels[useBlur],'Backdrop');
  Button(200,526,154,'Exit...','AskExit');
 end;

procedure TGalleryScene.Render;
 var
  dawn:boolean;
  procedure Ridge(x,y,width:integer;color:cardinal);
  begin
   draw.FillTriangle(x-width,205,x,y,x+width,205,color,color,color);
  end;
 begin
  dawn:=name='SceneA';
  if dawn then begin
   gfx.target.Clear($FF111E2B);
   draw.FillGradRect(0,0,959,204,$FF226775,$FFFFBD88,true);
   draw.FillRRect(642,55,734,147,$FFFFE5AA,46,24);
   Ridge(552,93,260,$FF55848A);
   Ridge(847,51,290,$FF346570);
   Ridge(752,139,220,$FF224754);
   Ridge(362,123,340,$FF183947);
  end else begin
   gfx.target.Clear($FF1C1B30);
   draw.FillGradRect(0,0,959,204,$FF292E60,$FFAF849F,true);
   draw.FillRRect(487,38,555,106,$FFE2E5FF,34,24);
   Ridge(760,95,320,$FF685F8A);
   Ridge(365,73,340,$FF41446D);
   Ridge(591,146,295,$FF303359);
   Ridge(919,86,280,$FF242949);
  end;
  if dawn then txt.Write(sceneFont,36,49,$FFFFFFFF,'Scene A',taLeft,toAddBaseline)
   else txt.Write(sceneFont,36,49,$FFFFFFFF,'Scene B',taLeft,toAddBaseline);
  txt.Write(titleFont,36,230,$FFF4F7FC,'Fullscreen',taLeft,toAddBaseline);
  txt.Write(titleFont,402,230,$FFF4F7FC,'Modal window',taLeft,toAddBaseline);
  txt.Write(bodyFont,36,594,$FFB4C7D9,'Choose a transition to switch scenes or open a window. Close the window to play it in reverse.',taLeft,toAddBaseline);
  speedButton.caption:=speeds[slow];
  blurButton.caption:=blurLabels[useBlur];
  shadowButton.caption:=shadowLabels[useShadow];
  inherited;
 end;

procedure TSceneW.Load;
 var
  panel:TUIElement;
  label1:TUILabel;
 begin
  zOrder:=100;
  panel:=TUIElement.Create(350,204,UI,'SceneW\Frame');
  panel.Center;
  // Opaque elements define the window area used by scene effects.
  panel.shape:=shapeFull;
  panel.styleInfo:='fill:#F5283C50; border-color:#FF92AFC6; border-width:1; radius:12';
  modalTitle:=TUILabel.Create(318,36,panel).Centered(windowNames[selectedWindow]);
  modalTitle.SetPos(16,18);
  modalTitle.styleInfo:='font-size:14; font-weight:bold; color:#FFF4F7FC';
  label1:=TUILabel.Create(318,28,panel).Centered('The scene below cannot receive input.');
  label1.SetPos(16,70);
  label1.styleInfo:='color:#FFB4C7D9';
  shadowButton:=TUIButton.Create(116,38,panel,'SceneW\Shadow').Setup(shadowLabels[useShadow]);
  shadowButton.SetPos(74,144,pivotCenter);
  Link('UI\SceneW\Shadow\OnClick','Logic\Shadow');
  blurButton:=TUIButton.Create(96,38,panel,'SceneW\Backdrop').Setup(blurLabels[useBlur]);
  blurButton.SetPos(188,144,pivotCenter);
  Link('UI\SceneW\Backdrop\OnClick','Logic\Backdrop');
  TUIButton.Create(90,38,panel,'SceneW\Btn1').Setup('Close').
   SetPos(289,144,pivotCenter);
  Link('UI\SceneW\Btn1\OnClick','Logic\CloseWindow');
 end;

procedure TSceneW.Render;
 var
  bounds:TRect;
 begin
  // The rounded panel leaves transparent corners in the transition buffer.
  bounds:=GetArea;
  BackgroundRenderBegin;
  draw.FillRect(bounds.Left,bounds.Top,bounds.Right-1,bounds.Bottom-1,$00000000);
  BackgroundRenderEnd;
  modalTitle.caption:=windowNames[selectedWindow];
  blurButton.caption:=blurLabels[useBlur];
  shadowButton.caption:=shadowLabels[useShadow];
  inherited;
 end;

begin
 SetEventHandler('Logic',EventHandler);
 application:=TScenesApp.Create;
 application.Prepare;
 application.Run;
 application.Free;
end.
