// Companion to the Apus Engine manual. See manual/README.md.
unit PostcardApp;
interface
uses Apus.Core,Apus.Engine.GameApp,Apus.Engine.API;

type
  TMainApp=class(TGameApplication)
    night:boolean;
    place:String8;
    procedure SetupApplication; override;
    procedure CreateScenes; override;
    procedure DrawCard;
  end;

var
  application:TMainApp;

implementation
uses Apus.EventMan,Apus.Engine.Types,Apus.Engine.UI,Apus.Engine.UIShapes,
  Apus.Engine.Style;

type
  TMainScene=class(TUIScene)
    procedure Load; override;
    procedure ToggleLight;
    procedure Preview;
    procedure EditPlace;
    procedure Render; override;
  end;

  TPreviewScene=class(TUIScene)
    procedure Load; override;
    procedure Back;
    procedure Render; override;
  end;

  TPlaceDialog=class(TUIScene)
    field:TUIEditBox;
    procedure Load; override;
    procedure onShow; override;
    procedure Apply;
    procedure Cancel;
  end;

procedure TMainApp.SetupApplication;
begin
  inherited;
  appSetup.title:='Postcard';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(960,540);
  windowSetup.resizable:=true;
  SetupFixedCanvas(960,540);
end;

procedure TMainApp.CreateScenes;
begin
  inherited;
  ApplyTheme('dark');
  place:='Lake Orta';
  TMainScene.Create('Main');
  TPreviewScene.Create('Preview');
  TPlaceDialog.Create('Place',false);
  game.SwitchToScene('Main');
end;

procedure TMainApp.DrawCard;
var
  sky,horizon,ridge,water:cardinal;
  i,x,y,w:integer;

  procedure Peak(left,topX,topY,right:integer;color:cardinal);
  begin
    draw.FillTriangle(left,338,topX,topY,right,338,color,color,color);
  end;

begin
  if night then begin
    sky:=$FF141833;
    horizon:=$FFB47A98;
    ridge:=$FF514975;
    water:=$FF817899;
  end else begin
    sky:=$FF1D647E;
    horizon:=$FFFFCF8B;
    ridge:=$FF447E87;
    water:=$FF4DA6A5;
  end;
  draw.FillGradRect(0,0,959,337,sky,horizon,true);
  if night then
    for i:=1 to 60 do begin
      x:=(i*173) mod 960;
      y:=(i*i*31) mod 195;
      draw.FillRect(x,y,x+1,y+1,$90FFFFFF);
    end;

  draw.FillRRect(656,174,768,286,$FFFFEDC1,56,32);
  Peak(55,302,191,632,ridge);
  Peak(354,574,244,850,ridge);
  Peak(696,864,178,1120,ridge);
  Peak(-320,96,164,470,$FF234960);
  Peak(574,993,211,1290,$FF234960);
  Peak(-240,28,257,365,$FF112F41);
  Peak(738,985,254,1350,$FF112F41);

  draw.FillGradRect(0,338,959,539,water,$FF091D32,true);
  for i:=0 to 17 do begin
    y:=341+i*6;
    x:=712+(i*47 mod 31)-15;
    w:=46-2*i+(i*7 mod 13);
    draw.FillRect(x-w,y,x+w,y+1,$80FFE7AD);
  end;
  txt.Write(txt.GetFont('Default',10),480,72,$FFFEEFD7,'G R E E T I N G S   F R O M',taCenter);
  txt.Write(txt.GetFont('Default',36,fsBold),480,139,$FFFFFFFF,place,taCenter);
end;

procedure TMainScene.Load;
var
  btn:TUIButton;
begin
  btn:=TUIButton.Create(148,36,UI,'Main\Light').Setup('Day / night');
  btn.SetPos(192,470);
  btn.onClickMethod:=ToggleLight;

  btn:=TUIButton.Create(148,36,UI,'Main\Place').Setup('Edit name');
  btn.SetPos(352,470);
  btn.onClickMethod:=EditPlace;

  btn:=TUIButton.Create(148,36,UI,'Main\Preview').Setup('Preview');
  btn.SetPos(512,470);
  btn.hint:='Press Escape to return';
  btn.onClickMethod:=Preview;

  btn:=TUIButton.Create(96,36,UI,'Main\Close').Setup('Exit');
  btn.SetPos(672,470);
  Link('UI\Main\Close\OnClick','Engine\Cmd\Exit');
end;

procedure TMainScene.ToggleLight;
begin
  application.night:=not application.night;
end;

procedure TMainScene.Preview;
begin
  game.SwitchToScene('Preview');
end;

procedure TMainScene.EditPlace;
begin
  game.ShowWindowScene('Place',true);
end;

procedure TMainScene.Render;
begin
  application.DrawCard;
  inherited;
end;

procedure TPreviewScene.Load;
begin
  RegisterHotKey(TKey.Escape,0,Back);
end;

procedure TPreviewScene.Back;
begin
  game.SwitchToScene('Main');
end;

procedure TPreviewScene.Render;
begin
  application.DrawCard;
  inherited;
end;

procedure TPlaceDialog.Load;
var
  panel:TUIElement;
  btn:TUIButton;
begin
  zOrder:=100;
  shadowColor:=$80000000;
  panel:=TUIElement.Create(360,168,UI,'Place\Panel');
  panel.Center;
  panel.shape:=shapeFull;
  panel.styleInfo:='fill:#FF16283C; border-color:#FF7992A2; border-width:1';
  TUILabel.Create(320,24,panel).Centered('Place name').SetPos(20,14);

  field:=TUIEditBox.Create(320,32,panel,'Place\Name');
  field.SetPos(20,48);
  field.maxLength:=14;
  field.onEnter:=Apply;

  btn:=TUIButton.Create(112,34,panel,'Place\Cancel').Setup('Cancel');
  btn.SetPos(54,108);
  btn.onClickMethod:=Cancel;
  btn:=TUIButton.Create(112,34,panel,'Place\Apply').Setup('Apply');
  btn.SetPos(194,108);
  btn.onClickMethod:=Apply;
  RegisterHotKey(TKey.Escape,0,Cancel);
end;

procedure TPlaceDialog.onShow;
begin
  inherited;
  field.text:=application.place;
  field.SetFocus;
end;

procedure TPlaceDialog.Apply;
begin
  application.place:=field.text;
  game.HideWindowScene('Place');
end;

procedure TPlaceDialog.Cancel;
begin
  game.HideWindowScene('Place');
end;

end.
