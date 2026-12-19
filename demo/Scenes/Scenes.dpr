program Scenes;

uses {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,SysUtils,Types,Apus.EventMan,Apus.Geom2D,Apus.Engine.API,
  Apus.Engine.GameApp,Apus.Engine.UIScene,Apus.Engine.UI,Apus.Engine.UIShapes,
  Apus.Engine.SceneEffects,Apus.Engine.Types,Apus.Engine.Style;

type
  TSceneA=class(TUIScene)
   procedure Load; override;
   procedure Render; override;
  end;

  TSceneB=class(TUIScene)
   procedure Load; override;
   procedure Render; override;
  end;

  // A windowed scene is rendered above the fullscreen scene.
  TSceneW=class(TUIScene)
   procedure Load; override;
  end;

  TScenesApp=class(TGameApplication)
   procedure SetupApplication; override;
   procedure CreateScenes; override;
  end;

var
  application:TScenesApp;
  blurEffect:TBlurEffect;
  titleFont,bodyFont,letterFont:cardinal;

procedure TScenesApp.SetupApplication;
 begin
  inherited;
  appSetup.title:='Scenes';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(900,600);
  windowSetup.resizable:=true;
  SetupFixedCanvas(900,600);
 end;

procedure TScenesApp.CreateScenes;
 begin
  inherited;
  ApplyTheme('dark');
  titleFont:=txt.GetFont('Default',18,fsBold);
  bodyFont:=txt.GetFont('Default',10);
  letterFont:=txt.GetFont('Default',64,fsBold);
  TSceneA.Create('SceneA');
  TSceneB.Create('SceneB');
  TSceneW.Create('SceneW',false);
  game.SwitchToScene('SceneA');
 end;

procedure EventHandler(event:TEventStr;tag:TTag);
 var
  e:TEventStr;
  scene:TUIScene;
 begin
  if not EventOfClass(event,'Logic',e) then exit;
  scene:=TUIScene(game.GetScene('SceneW'));
  if SameText(e,'SwitchToSceneA') then
   TTransitionEffect.Create(game.GetScene('SceneA'),500)
  else if SameText(e,'SwitchToSceneB') then
   TTransitionEffect.Create(game.GetScene('SceneB'),500)
  else if SameText(e,'ShowWindowWithShadow') then begin
   if scene.IsActive then exit;
   scene.shadowColor:=$A0000000;
   TShowWindowEffect.Create(scene,400,sweShowModal,1);
  end else if SameText(e,'ShowWindowWithBlur') then begin
   if scene.IsActive then exit;
   scene.shadowColor:=0;
   blurEffect:=TBlurEffect.Create(game.TopmostVisibleScene,0.3,400,$202020,$404040);
   TShowWindowEffect.Create(scene,400,sweShowModal,4);
  end else if SameText(e,'CloseWindow') then begin
   TShowWindowEffect.Create(scene,400,sweHide,2);
   if blurEffect<>nil then blurEffect.Remove(400);
   blurEffect:=nil;
  end else if SameText(e,'AskExit') then
   application.Ask('Close the scenes demo?','Engine\Cmd\Exit','');
 end;

// Each button emits a UI signal, linked to a logic signal by name.
procedure AddButton(parent:TUIElement;y:integer;const name,caption,event:String8);
 begin
  TUIButton.Create(244,38,parent,name).Setup(caption).SetPos(44,y).styleInfo:=
   'fill:#2D465D; border-color:#47657F; border-width:1; radius:6; inner-fill:0; inner-border-color:0';
  Link('UI\'+name+'\OnClick','Logic\'+event);
 end;

procedure DrawPage(const letter,title,description:String8;bg,accent:cardinal);
 var
  i:integer;
 begin
  gfx.target.Clear(bg);
  draw.FillRRect(24,24,876,576,$FF172536,16);
  draw.FillRRect(342,46,854,554,accent,12);
  for i:=0 to 8 do
   draw.RRect(370+i*24,72+i*24,826-i*24,528-i*24,$38FFFFFF,10);
  draw.FillRRect(500,202,696,398,$D0172536,24);
  txt.Write(letterFont,598,256,$FFFFFFFF,letter,taCenter,toAddBaseline);
  txt.Write(titleFont,44,60,$FFF4F7FC,title,taLeft,toAddBaseline);
  txt.Write(bodyFont,44,109,$FFB4C7D9,description,taLeft,toAddBaseline);
 end;

procedure TSceneA.Load;
 begin
  AddButton(UI,176,'SceneA\Btn1','Switch to scene B','SwitchToSceneB');
  AddButton(UI,234,'SceneA\BtnShow1','Modal with shadow','ShowWindowWithShadow');
  AddButton(UI,292,'SceneA\BtnShow2','Modal with blur','ShowWindowWithBlur');
  AddButton(UI,510,'SceneA\BtnAsk','Exit...','AskExit');
 end;

procedure TSceneA.Render;
 begin
  DrawPage('A','Scene A','Switch scenes or open a modal.',$FF101B2A,$FF236F71);
  inherited;
 end;

procedure TSceneB.Load;
 begin
  AddButton(UI,176,'SceneB\Btn1','Back to scene A','SwitchToSceneA');
 end;

procedure TSceneB.Render;
 begin
  DrawPage('B','Scene B','A separate fullscreen scene.',$FF161B32,$FF4B4884);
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
  label1:=TUILabel.Create(318,36,panel).Centered('Modal window');
  label1.SetPos(16,18);
  label1.styleInfo:='font-size:14; font-weight:bold; color:#FFF4F7FC';
  label1:=TUILabel.Create(318,28,panel).Centered('The scene below cannot receive input.');
  label1.SetPos(16,70);
  label1.styleInfo:='color:#FFB4C7D9';
  TUIButton.Create(122,38,panel,'SceneW\Btn1').Setup('Close').
   SetPos(panel.clientWidth/2,144,pivotCenter);
  Link('UI\SceneW\Btn1\OnClick','Logic\CloseWindow');
 end;

begin
 SetEventHandler('Logic',EventHandler);
 application:=TScenesApp.Create;
 application.Prepare;
 application.Run;
 application.Free;
end.
