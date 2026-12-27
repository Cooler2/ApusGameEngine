// 2D primitives gallery demo for Apus Engine
//
// Screen scaling (HiDPI) shown here: REAL PIXELS + UI SCALE.
// The canvas is in screen pixels. Every layout number goes through S(), which multiplies
// it by game.screenScale (1, 1.2, 1.5, 2...); fonts from txt.GetFont follow that scale
// by themselves.
// Good for: pixel-precise output - images at native size, 1px details.
// Costs: every number has to be wrapped, and a forgotten one stays small on a HiDPI
// display.
// Other demos show other ways: check which one fits your case before copying.
//
// Copyright (C) 2026 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit Draw2DApp;
interface
uses Apus.Engine.GameApp,Apus.Engine.API;
type
  TMainApp=class(TGameApplication)
    procedure SetupApplication; override;
    procedure SetupGameSettings(var settings:TGameSettings); override;
    procedure CreateScenes; override;
  end;

var
  application:TMainApp;

implementation
uses
  SysUtils,
  Types,
  Apus.Core,
  Apus.Files,
  Apus.Images,
  Apus.Colors,
  Apus.Geom2D,
  Apus.Engine.Keys,
  Apus.Engine.Types,
  Apus.Engine.NinePatch,
  Apus.Engine.UI;

type
  TMainScene=class(TUIScene)
    checkerTex,helperTex,atlasTex:TTexture;
    rampTex:TTexture; // gradient colors for TFill.WithRamp
    atlasPart:TTexture; // cloned part of atlasTex (2x2 cells)
    stretchPatch,tiledPatch,filePatch:TNinePatch;
    fxTex:TTexture; // two particle sprites and a ribbon profile
    particles:array[0..719] of TParticle;
    bandParts:array[0..96] of TParticle;
    titleFont,menuFont,hintFont,bodyFont:TFontHandle;
    currentScreen:integer;
    animTime:double;
    animTimeFrame:integer;
    blockClipActive:boolean;
    uiScale:single; // game.screenScale the metrics are built for
    menuWidth,menuTop,menuItemHeight,contentPadding,screenTopOffset:integer;
    procedure Load; override;
    function Process:boolean; override;
    procedure Render; override;
    procedure BuildCheckerTexture;
    procedure BuildHelperTexture;
    procedure BuildAtlasTexture;
    procedure BuildRampTexture;
    procedure BuildNinePatches;
    function BuildPatch(size:integer;tileMode:boolean;
      topCol,botCol,rimCol,accentCol:cardinal;const name:string):TNinePatch;
    procedure BuildEffectsTexture;
    function S(v:integer):integer;
    procedure UpdateMetrics;
    procedure RebuildFonts;
    procedure HandleInput;
    procedure DrawMenu(const menuRect:TRect);
    procedure DrawScreenTitle(const contentRect:TRect; const title,subtitle:string);
    // returns inner content rect (below title bar)
    procedure DrawBlock(const r:TRect; const title:string; out innerR:TRect);
    procedure FinishBlockClipping;
    // compute cell rect for grid layout; gap between cells = GAP
    function GridCell(const area:TRect; col,row,cols,rows,gap:integer):TRect;
    procedure DrawScreenLines(const contentRect:TRect);
    procedure DrawScreenRects(const contentRect:TRect);
    procedure DrawScreenFillGrad(const contentRect:TRect);
    procedure DrawScreenTriShade(const contentRect:TRect);
    procedure DrawScreenTextured(const contentRect:TRect);
    procedure DrawScreenCombo(const contentRect:TRect);
    procedure DrawScreenImageOps(const contentRect:TRect);
    procedure DrawScreenParticles(const contentRect:TRect);
    procedure DrawScreenNinePatch(const contentRect:TRect);
    procedure DrawScreenClipBlend(const contentRect:TRect);
    procedure UpdateAnimTime;
  end;

const
  SCREEN_COUNT=10;
  MENU_WIDTH=360;
  MENU_TOP=76;
  MENU_ITEM_HEIGHT=58;
  CONTENT_PADDING=18;
  BLOCK_TITLE_H=26; // height of block title bar
  BLOCK_RADIUS=8;
  BLOCK_GAP=10;

SCREEN_TITLES:array[0..SCREEN_COUNT-1] of string=(
  'Lines & Paths',
  'Rects & Rounded',
  'Fill & Gradients',
  'Triangles & Shading',
  'TexturedRect & UV',
  'Combined Playground',
  'Image Helpers',
  'Particles & Band',
  'NinePatch',
  'Clipping & Blend'
);

SCREEN_HINTS:array[0..SCREEN_COUNT-1] of string=(
  'Line / Polyline / Polygon',
  'Rect / RRect / FillRRect / RoundRect',
  'TFill: linear, edge, stops, spread, units, ramp, Mix',
  'FillTriangle / ShadedRect',
  'TexturedRect overloads / RotScaled / IndexedMesh',
  'Mixed static + animated cases',
  'Image / Centered / ImagePart / Scaled / Cover / DoubleTex',
  'Particles / Band',
  'TNinePatch stretch / tile / resize / PNG markers',
  'gfx.clip rect / BlendMode add vs alpha'
);

var
  sceneMain:TMainScene;

function LMBClicked:boolean;
begin
  result:=Mouse.WasPressed;
end;

function ClampI(v,minV,maxV:integer):integer;
begin
  if v<minV then exit(minV);
  if v>maxV then exit(maxV);
  result:=v;
end;

procedure TMainApp.SetupApplication;
begin
  inherited;
  appSetup.title:='Apus Engine: Draw2D';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(1520,860);
end;

procedure TMainApp.SetupGameSettings(var settings:TGameSettings);
begin
  inherited;
  settings.mode:=dmFixedWindow;
end;

procedure TMainApp.CreateScenes;
begin
  inherited;
  sceneMain:=TMainScene.Create('Main');
  game.SwitchToScene('Main');
end;

procedure TMainScene.BuildCheckerTexture;
var
  x,y:integer;
  row:PCardinalRow;
  color:cardinal;
begin
  checkerTex:=AllocImage(96,96,ipfARGB,aiTexture,'Draw2DChecker');
  checkerTex.Lock;
  for y:=0 to checkerTex.height-1 do begin
    row:=PCardinalRow(checkerTex.ScanLine(y));
    for x:=0 to checkerTex.width-1 do begin
      if ((x div 12+y div 12) and 1)=0 then
        color:=$FF9ABBE7
      else
        color:=$FF24466F;
      row^[x]:=color;
    end;
  end;
  checkerTex.Unlock;
end;

// A ramp for TFill.WithRamp: the middle row is read left to right - here a rainbow,
// more colors than the 4 stops of a fill
procedure TMainScene.BuildRampTexture;
const
  KEYS:array[0..6] of cardinal=($FFE04040,$FFF0A030,$FFF0E050,$FF50C060,$FF40A0E0,$FF6050D0,$FFE04040);
var
  x,y,i:integer;
  row:PCardinalRow;
  p:single;
begin
  rampTex:=AllocImage(128,4,ipfARGB,aiTexture+aiClampUV,'Draw2DRamp');
  rampTex.Lock;
  for y:=0 to rampTex.height-1 do begin
    row:=PCardinalRow(rampTex.ScanLine(y));
    for x:=0 to rampTex.width-1 do begin
      p:=x/(rampTex.width-1)*6;
      i:=Min(trunc(p),5);
      row^[x]:=Color.Mix(KEYS[i],KEYS[i+1],p-i);
    end;
  end;
  rampTex.Unlock;
end;

procedure TMainScene.BuildHelperTexture;
var
  x,y,w,h,cx,cy:integer;
  row:PCardinalRow;
  dx,dy,dist,alpha:single;
  col:cardinal;
begin
  w:=128;
  h:=128;
  cx:=w div 2;
  cy:=h div 2;
  helperTex:=AllocImage(w,h,ipfARGB,aiTexture,'Draw2DHelper');
  helperTex.Lock;
  for y:=0 to h-1 do begin
    row:=PCardinalRow(helperTex.ScanLine(y));
    for x:=0 to w-1 do begin
      dx:=x-cx;
      dy:=y-cy;
      dist:=sqrt(dx*dx+dy*dy);
      alpha:=Clamp((58-dist)*0.08,0,1);
      col:=Color.Mix($FF3D6EA8,$FF9DD2F0,Clamp((x+y)/(w+h),0,1));
      row^[x]:=Color.SetAlpha(col,alpha);
    end;
  end;
  helperTex.Unlock;
end;

procedure TMainScene.BuildAtlasTexture;
var
  x,y,w,h,cxCell,cyCell:integer;
  row:PCardinalRow;
  cellX,cellY:integer;
  baseCol,col:cardinal;
  dx,dy,dist:single;
begin
  w:=128;
  h:=128;
  atlasTex:=AllocImage(w,h,ipfARGB,aiTexture,'Draw2DAtlas');
  atlasTex.Lock;
  for y:=0 to h-1 do begin
    row:=PCardinalRow(atlasTex.ScanLine(y));
    for x:=0 to w-1 do begin
      cellX:=x div 32;
      cellY:=y div 32;
      cxCell:=cellX*32+16;
      cyCell:=cellY*32+16;
      dx:=x-cxCell;
      dy:=y-cyCell;
      dist:=sqrt(dx*dx+dy*dy);
      baseCol:=Color.Mix($FF2A3A54,$FF82B8EA,(cellX+cellY*4)/15);
      col:=baseCol;
      if dist<11 then
        col:=Color.Mix($FFFFFFFF,baseCol,dist/11)
      else
      if dist>14 then
        col:=Color.Mix(baseCol,$FF1A2538,Clamp((dist-14)/7,0,1));
      row^[x]:=$FF000000 or (col and $FFFFFF);
    end;
  end;
  atlasTex.Unlock;
end;

// Build a marked image and turn it into a 9-patch.
// Markers live on the top edge (horizontal ranges) and left edge (vertical ranges):
//   transparent = fixed corner, black = stretched, green = tiled.
// Corners are rounded; since corner regions are fixed, the rounding survives any resize.
// Build a 9-patch procedurally: a rounded panel with a rim, vertical gradient
// and (for tiled patches) a dotted accent. No pixel markup — the content fills
// the whole texture and TCustomNinePatch.CreateMargins defines the fixed corners.
function TMainScene.BuildPatch(size:integer;tileMode:boolean;
  topCol,botCol,rimCol,accentCol:cardinal;const name:string):TNinePatch;
var
  img:TTexture;
  x,y,corner,margin,cxRef,cyRef:integer;
  row:PCardinalRow;
  col:cardinal;
  ty,d:single;
begin
  corner:=size div 4;
  img:=AllocImage(size,size,ipfARGB,aiTexture,name);
  img.Lock;
  for y:=0 to size-1 do begin
    row:=PCardinalRow(img.ScanLine(y));
    for x:=0 to size-1 do begin
      // vertical gradient interior
      ty:=y/(size-1);
      col:=Color.Mix(topCol,botCol,ty);
      // tiled accent so repetition is visible when drawn as tiles
      if tileMode and ((x mod 6) in [2,3]) and ((y mod 6) in [2,3]) then
        col:=accentCol;
      // distance to the nearest corner center (for rounded corners)
      cxRef:=x; if size-1-x<cxRef then cxRef:=size-1-x;
      cyRef:=y; if size-1-y<cyRef then cyRef:=size-1-y;
      if (cxRef<corner) and (cyRef<corner) then begin
        // rounded corner: rim follows the arc, transparent beyond it
        d:=sqrt(sqr(corner-cxRef)+sqr(corner-cyRef));
        if d>corner then col:=$00000000 // outside rounded corner
        else if d>corner-1.5 then col:=rimCol; // rim along the rounded edge
      end else begin
        // straight edges: outermost row/column is a 1px rim
        if (x=0) or (y=0) or (x=size-1) or (y=size-1) then
          col:=rimCol;
      end;
      row^[x]:=col;
    end;
  end;
  img.Unlock;
  // Widen the fixed corners by 1px for the stretched patch: under bilinear the
  // stretched middle would otherwise sample the corner's rounded AA rim at the
  // seam and leak it inward. The tiled path clamps per tile, so it doesn't.
  margin:=corner;
  if not tileMode then inc(margin);
  result:=TCustomNinePatch.CreateMargins(img,margin,margin,margin,margin,tileMode);
end;

procedure TMainScene.BuildNinePatches;
var
  path:String8;
begin
  path:='res/redPatch.png';
  if not Files.Exists(path) then path:=BaseDir+path;
  if not Files.Exists(path) then path:=BaseDir+'../demo/2-features/Draw2D/res/redPatch.png';
  if Files.Exists(path) then filePatch:=LoadNinePatch(path);
  // bluish stretchable patch
  stretchPatch:=BuildPatch(40,false,$FF5E86C8,$FF2C4A78,$FFAFD0F4,$FFFFFFFF,'Draw2DPatchStretch');
  // greenish tiled patch with a dotted accent
  tiledPatch:=BuildPatch(40,true,$FF4F9E72,$FF234B36,$FFB6ECCB,$FFEFF8C0,'Draw2DPatchTiled');
end;

// Two 64px cells for Particles. Band stretches the last strip across its width.
procedure TMainScene.BuildEffectsTexture;
const
  NEUTRAL=$FF808080; // default texture modulation doubles the RGB product
var
  x,y:integer;
  row:PCardinalRow;
  u,v,r,alpha:single;
begin
  fxTex:=AllocImage(192,64,ipfARGB,aiTexture+aiClampUV,'Draw2DEffects');
  fxTex.Lock;
  for y:=0 to 63 do begin
    row:=PCardinalRow(fxTex.ScanLine(y));
    v:=(y-31.5)/31.5;
    for x:=0 to 63 do begin
      u:=(x-31.5)/31.5;
      r:=sqrt(u*u+v*v);
      // Soft halo, four-point spark, then a ribbon with a bright central filament.
      alpha:=Clamp(1-r,0,1);
      row^[x]:=Color.SetAlpha(NEUTRAL,sqr(alpha));
      row^[64+x]:=Color.SetAlpha(NEUTRAL,alpha/(1+abs(u*v)*100));
      row^[128+x]:=Color.SetAlpha(NEUTRAL,0.5*sqr(1-abs(u))+0.5*exp(-sqr(u*10)));
    end;
  end;
  fxTex.Unlock;
end;

procedure TMainScene.Load;
var
  i:integer;
begin
  currentScreen:=0;
  for i:=1 to ParamCount do // -screen=N opens screen N (1-based) at start
    if SameText(copy(ParamStr(i),1,8),'-screen=') then
      currentScreen:=Clamp(StrToIntDef(copy(ParamStr(i),9,3),1)-1,0,SCREEN_COUNT-1);
  animTime:=0;
  animTimeFrame:=-1;
  blockClipActive:=false;
  UpdateMetrics;
  RebuildFonts;
  BuildCheckerTexture;
  BuildHelperTexture;
  BuildAtlasTexture;
  BuildRampTexture;
  atlasPart:=atlasTex.ClonePart(Rect(32,32,96,96));
  BuildNinePatches;
  BuildEffectsTexture;
  loaded:=true;
end;

procedure TMainScene.UpdateAnimTime;
begin
  if window.frameNum=animTimeFrame then exit;
  animTimeFrame:=window.frameNum;
  if window.frameDeltaMs>0 then
    animTime:=animTime+window.frameDeltaMs*0.001
  else
    animTime:=animTime+1/60;
end;

// Layout sizes are given for 96 DPI: scaled by the UI scale, as the text is
function TMainScene.S(v:integer):integer;
begin
  result:=SRound(v*uiScale);
end;

procedure TMainScene.UpdateMetrics;
begin
  uiScale:=game.screenScale;
  menuWidth:=ClampI(S(MENU_WIDTH),0,window.canvasWidth div 2);
  menuTop:=S(MENU_TOP);
  menuItemHeight:=S(MENU_ITEM_HEIGHT);
  contentPadding:=S(CONTENT_PADDING);
  screenTopOffset:=S(84);
end;

// GetFont applies the UI scale itself (TGameApplication.SetupHighDPI)
procedure TMainScene.RebuildFonts;
begin
  titleFont:=txt.GetFont('Default',12);
  menuFont:=txt.GetFont('Default',10);
  hintFont:=txt.GetFont('Default',8);
  bodyFont:=txt.GetFont('Default',8);
end;

function TMainScene.Process:boolean;
begin
  result:=inherited;
  // input reactions belong here: Render may be skipped, Process runs every frame
  if loaded then HandleInput; // the menu metrics come from Load
end;

procedure TMainScene.HandleInput;
var
  i,item:integer;
const
  SC_DIGIT:array[0..9] of integer=(Scan.D1,Scan.D2,Scan.D3,Scan.D4,Scan.D5,
    Scan.D6,Scan.D7,Scan.D8,Scan.D9,Scan.D0); // row keys 1..9,0
  SC_NUM:array[0..9] of integer=(Scan.Num1,Scan.Num2,Scan.Num3,Scan.Num4,Scan.Num5,
    Scan.Num6,Scan.Num7,Scan.Num8,Scan.Num9,Scan.Num0); // numpad 1..9,0
begin
  for i:=0 to SCREEN_COUNT-1 do begin
    if (window.shiftState=0) and (IsKeyPressed(SC_DIGIT[i]) or IsKeyPressed(SC_NUM[i])) then
      currentScreen:=i;
  end;

  if LMBClicked and (window.mousePos.x>=0) and (window.mousePos.x<menuWidth) and
     (window.mousePos.y>=menuTop) then begin
    item:=(window.mousePos.y-menuTop) div menuItemHeight;
    if (item>=0) and (item<SCREEN_COUNT) then
      currentScreen:=item;
  end;
end;

procedure TMainScene.DrawMenu(const menuRect:TRect);
var
  i,top,bottom:integer;
  r:TRect;
  isActive,isHovered:boolean;
  bg,border,txtCol:cardinal;
begin
  draw.FillRect(menuRect.Left,menuRect.Top,menuRect.Right,menuRect.Bottom,$FF1A2230);
  draw.Rect(menuRect.Left,menuRect.Top,menuRect.Right,menuRect.Bottom,$FF3B4B60);

  txt.Write(titleFont,S(20),S(30),$FFE8F0FA,'Draw2D Screens',taLeft,toWithShadow);
  txt.Write(hintFont,S(20),S(52),$FFA4B7CE,'Mouse click or keys [1..9,0]',taLeft,0);

  for i:=0 to SCREEN_COUNT-1 do begin
    top:=menuTop+i*menuItemHeight;
    bottom:=top+menuItemHeight-S(6);
    r:=Rect(menuRect.Left+S(12),top,menuRect.Right-S(12),bottom);
    isActive:=i=currentScreen;
    isHovered:=PtInRect(r,Point(window.mousePos.x,window.mousePos.y));
    if isActive then begin
      bg:=$FF34506D;
      border:=$FF8CB8E8;
      txtCol:=$FFFFFFFF;
    end else
    if isHovered then begin
      bg:=$FF27384D;
      border:=$FF5F7FA5;
      txtCol:=$FFE8EEF8;
    end else begin
      bg:=$FF202C3B;
      border:=$FF3F5168;
      txtCol:=$FFC9D7E8;
    end;

    draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,bg,S(8));
    draw.RRect(r.Left,r.Top,r.Right,r.Bottom,1,S(8),border);
    // vertically center the single text line within the item box (y is the baseline)
    txt.Write(menuFont,r.Left+S(12),(r.Top+r.Bottom+txt.Height(menuFont)) div 2,txtCol,
      IntToStr(i+1)+'. '+SCREEN_TITLES[i],taLeft,0);
  end;
end;

procedure TMainScene.DrawScreenTitle(const contentRect:TRect; const title,subtitle:string);
begin
  draw.FillRect(contentRect.Left,contentRect.Top,contentRect.Right,contentRect.Top+screenTopOffset-S(10),$FF1F2A3A);
  draw.Rect(contentRect.Left,contentRect.Top,contentRect.Right,contentRect.Top+screenTopOffset-S(10),$FF3D5067);
  txt.Write(titleFont,contentRect.Left+S(14),contentRect.Top+S(20),$FFEAF2FC,title,taLeft,toWithShadow);
  txt.Write(hintFont,contentRect.Left+S(14),contentRect.Top+S(42),$FFA8BDD5,subtitle,taLeft,0);
end;

// draw a labeled block; innerR = area below the title bar for content
procedure TMainScene.DrawBlock(const r:TRect; const title:string; out innerR:TRect);
begin
  FinishBlockClipping;
  draw.FillRRect(r.Left,r.Top,r.Right,r.Bottom,$FF1C2836,S(BLOCK_RADIUS));
  draw.FillRect(r.Left+S(1),r.Top+S(1),r.Right-S(1),r.Top+S(BLOCK_TITLE_H),$28AACCFF);
  draw.Rect(r.Left,r.Top,r.Right,r.Bottom,$FF3D5270);
  draw.Line(r.Left+1,r.Top+S(BLOCK_TITLE_H),r.Right-1,r.Top+S(BLOCK_TITLE_H),$FF3D5270);
  txt.Write(bodyFont,r.Left+S(10),r.Top+S(BLOCK_TITLE_H)-S(5),$FFDDEEFF,title,taLeft,toWithShadow);
  innerR:=Rect(r.Left+S(8),r.Top+S(BLOCK_TITLE_H)+S(6),r.Right-S(8),r.Bottom-S(8));
  gfx.clip.Rect(innerR);
  blockClipActive:=true;
end;

procedure TMainScene.FinishBlockClipping;
begin
  if not blockClipActive then exit;
  gfx.clip.Restore;
  blockClipActive:=false;
end;

// returns rect of grid cell (col,row) within area, zero-based
function TMainScene.GridCell(const area:TRect; col,row,cols,rows,gap:integer):TRect;
var
  w,h,x,y:integer;
begin
  w:=(area.Right-area.Left-(cols-1)*gap) div cols;
  h:=(area.Bottom-area.Top-(rows-1)*gap) div rows;
  x:=area.Left+col*(w+gap);
  y:=area.Top+row*(h+gap);
  result:=Rect(x,y,x+w,y+h);
end;

// screen 0: Line / Polyline / Polygon — 3 blocks in a row
procedure TMainScene.DrawScreenLines(const contentRect:TRect);
var
  area,r,innerR:TRect;
  p:array[0..6] of TVec2;
  i:integer;
  t,cx,cy,w,h:single;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  FillChar(p,SizeOf(p),0);

  // block 0: draw.Line (horizontal ramp)
  r:=GridCell(area,0,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.Line',innerR);
  draw.BeginLines;
  for i:=0 to 12 do
    draw.Line(innerR.Left+S(10),innerR.Top+S(14)+i*((innerR.Bottom-innerR.Top-S(20)) div 13),
      innerR.Right-S(10),innerR.Top+S(14)+i*((innerR.Bottom-innerR.Top-S(20)) div 13),
      $FF2E4866+i*$000A0A0A);
  draw.EndLines;

  // block 1: draw.Line (animated fan)
  r:=GridCell(area,1,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.Line  [animated]',innerR);
  draw.BeginLines;
  t:=animTime*2.5;
  cx:=innerR.Left+(innerR.Right-innerR.Left)*0.4;
  cy:=innerR.Top+(innerR.Bottom-innerR.Top)*0.55;
  for i:=0 to 5 do
    draw.Line(cx,cy,
      cx+cos(t+i)*((innerR.Right-innerR.Left)*0.45),
      cy+sin(t*1.2+i)*((innerR.Bottom-innerR.Top)*0.42),
      $FFA0D8FF-i*$00141000);
  draw.EndLines;
  draw.FillRRect(cx-S(6),cy-S(6),cx+S(6),cy+S(6),$FFEEF6FF,S(5));

  // block 2: draw.Polyline + draw.Polygon
  r:=GridCell(area,2,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.Polyline / draw.Polygon',innerR);
  // Keep the entire path inside the clip rectangle as the column changes width.
  w:=innerR.Right-innerR.Left;
  h:=innerR.Bottom-innerR.Top;
  for i:=0 to high(p) do begin
    if odd(i) then t:=0.14 else t:=0.88;
    p[i].Init(innerR.Left+w*(0.06+0.88*i/high(p)),innerR.Top+h*(t+0.07*sin(i*2.1)));
  end;
  draw.Polyline(@p[0],length(p),$FFFFD070,false);
  // A filled polygon with a closed outline.
  p[0].Init(innerR.Left+w*0.18,innerR.Top+h*0.26);
  p[1].Init(innerR.Left+w*0.44,innerR.Top+h*0.14);
  p[2].Init(innerR.Left+w*0.69,innerR.Top+h*0.28);
  p[3].Init(innerR.Left+w*0.57,innerR.Top+h*0.43);
  p[4].Init(innerR.Left+w*0.24,innerR.Top+h*0.44);
  draw.Polygon(@p[0],5,$4060C0FF);
  draw.Polyline(@p[0],5,$FFBEE8FF,true);
end;

// screen 1: Rect / RRect / FillRRect / RoundRect — 2x2 grid
procedure TMainScene.DrawScreenRects(const contentRect:TRect);
var
  area,r,innerR:TRect;
  t:single;
  cx,cy,hw,hh:single;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  t:=animTime*2.0;

  // block [0,0]: draw.Rect
  r:=GridCell(area,0,0,2,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.Rect',innerR);
  draw.BeginLines;
  draw.Rect(innerR.Left+S(14),innerR.Top+S(14),innerR.Right-S(14),innerR.Bottom-S(14),$FFE9BE78);
  draw.Rect(innerR.Left+S(34),innerR.Top+S(34),innerR.Right-S(34),innerR.Bottom-S(34),$FF87D3FF);
  draw.Rect(innerR.Left+S(54),innerR.Top+S(54),innerR.Right-S(54),innerR.Bottom-S(54),$FF70C090);
  // sub-pixel rect
  draw.Rect(innerR.Left+S(70)+0.5,innerR.Top+S(70)+0.5,innerR.Right-S(70)-0.5,innerR.Bottom-S(70)-0.5,$FFFFC060);
  draw.EndLines;

  // block [1,0]: draw.RRect
  r:=GridCell(area,1,0,2,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.RRect',innerR);
  draw.RRect(innerR.Left+S(12),innerR.Top+S(12),innerR.Right-S(12),innerR.Top+(innerR.Bottom-innerR.Top) div 3,$FFE7A870,S(10));
  draw.RRect(innerR.Left+S(20),innerR.Top+(innerR.Bottom-innerR.Top) div 3+S(10),
    innerR.Right-S(20),innerR.Top+2*(innerR.Bottom-innerR.Top) div 3,S(4),S(16),$FF79DAA9);
  draw.RRect(innerR.Left+S(30),innerR.Top+2*(innerR.Bottom-innerR.Top) div 3+S(10),
    innerR.Right-S(30),innerR.Bottom-S(12),S(2),S(22),$FFB080FF);

  // block [0,1]: draw.FillRRect
  r:=GridCell(area,0,1,2,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.FillRRect',innerR);
  draw.FillRRect(innerR.Left+S(10),innerR.Top+S(10),innerR.Right-S(10),innerR.Bottom-S(10),$40607090,S(12));
  draw.FillRRect(innerR.Left+S(30),innerR.Top+S(30),innerR.Right-S(30),innerR.Bottom-S(30),$80B7704A,S(16));
  draw.FillRRect(innerR.Left+S(50),innerR.Top+S(50),innerR.Right-S(50),innerR.Bottom-S(50),$B0C8A060,S(20));

  // block [1,1]: draw.RoundRect (animated)
  r:=GridCell(area,1,1,2,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.RoundRect  [animated]',innerR);
  cx:=(innerR.Left+innerR.Right)*0.5;
  cy:=innerR.Top+(innerR.Bottom-innerR.Top)*0.28;
  hw:=((innerR.Right-innerR.Left-S(60))*0.5+sin(t)*((innerR.Right-innerR.Left-S(60))*0.25))*0.5;
  hh:=((innerR.Bottom-innerR.Top)*0.28+cos(t*1.3)*((innerR.Bottom-innerR.Top)*0.08))*0.5;
  draw.RoundRect(cx-hw,cy-hh,cx+hw,cy+hh,S(20)+sin(t*1.5)*S(7),S(3),$FFBFD8F7,$704F6FA4);

  // linear gradient fill, a rotating angle
  draw.RoundRect(innerR.Left+S(20),innerR.Top+(innerR.Bottom-innerR.Top) div 2+S(8),
    innerR.Left+(innerR.Right-innerR.Left) div 2-S(8),innerR.Bottom-S(18),S(16),1,
    TFill.Solid($FFEAF6FF),TFill.Linear(t*30,$C07AA8D8,$C0304A80).AddStop(0.5,$C05680B8));

  // per-corner radii, a "metal" frame by the distance from the edge, a vertical fill
  draw.RoundRect(innerR.Left+(innerR.Right-innerR.Left) div 2+S(8),innerR.Top+(innerR.Bottom-innerR.Top) div 2+S(8),
    innerR.Right-S(20),innerR.Bottom-S(18),TCornerRadii.Init(S(18),S(4),S(18),S(4)),S(5),
    TFill.Edge(0,$FF5A6270,$FF3A4250).AddStop(0.4,$FFC8D0DC),
    TFill.Linear(180,$C0787AA0,$C0464870));

  // glass highlight: fades to transparent without darkening (premultiplied interpolation)
  draw.RoundRect(innerR.Left+(innerR.Right-innerR.Left) div 2+S(18),innerR.Top+(innerR.Bottom-innerR.Top) div 2+S(18),
    innerR.Right-S(30),innerR.Top+(innerR.Bottom-innerR.Top) div 2+S(54),S(12),0,
    TFill.None,TFill.Linear(180,$60FFFFFF,$00FFFFFF));
end;

// screen 2: FillRect / FillGradrect / TFill — 3x2 blocks
procedure TMainScene.DrawScreenFillGrad(const contentRect:TRect);
var
  area,r,ir:TRect;
  t,k,x,y,sw,sh,gap:single;
  L,T0,W,H,i:integer;
  f,a,b:TFill;
  star:array[0..9] of TVec2;
 procedure Lbl(x,y:single;const s:string);
  begin
   txt.Write(bodyFont,round(x),round(y),$FFB8C8DC,s,taLeft,0);
  end;
 // the block's inner area as L,T0,W,H
 procedure Inner(col,row:integer;const title:string);
  begin
   r:=GridCell(area,col,row,3,2,S(BLOCK_GAP));
   DrawBlock(r,title,ir);
   L:=ir.Left; T0:=ir.Top;
   W:=ir.Right-ir.Left; H:=ir.Bottom-ir.Top;
  end;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  t:=animTime*1.5;
  gap:=S(10);

  // [0,0] the color calls: solid with alpha, FillGradrect (a wrapper over TFill.Linear)
  Inner(0,0,'draw.FillRect / draw.FillGradrect');
  draw.FillRect(L+gap,T0+gap,L+W*0.42,T0+H*0.42,$B0E97B5A);
  draw.FillRect(L+W*0.22,T0+H*0.22,L+W*0.58,T0+H*0.52,$909CE8A8);
  draw.FillGradrect(round(L+W*0.64),round(T0+gap),round(L+W-gap),round(T0+H*0.52),$FFF0A040,$FF7030A0,false);
  draw.FillGradrect(round(L+gap),round(T0+H*0.6),round(L+W-gap),round(T0+H-gap-S(14)),$FFE06060,$FF50A0E0,true);
  Lbl(L+gap,T0+H-S(6),'FillGradrect = FillRect with TFill.Linear(90/180)');

  // [1,0] linear gradients: CSS angles, stops, hard edges, spread
  Inner(1,0,'TFill.Linear: angles, stops, spread');
  sw:=(W-gap*7)/6; sh:=H*0.26;
  for i:=0 to 5 do begin
    x:=L+gap+i*(sw+gap);
    if i<5 then f:=TFill.Linear(i*45,$FF203048,$FFF0C060)
      else f:=TFill.Linear(t*40,$FF203048,$FFF0C060); // animated angle
    draw.RoundRect(x,T0+gap,x+sw,T0+gap+sh,S(6),0,TFill.None,f);
    if i<5 then Lbl(x,T0+gap+sh+S(14),IntToStr(i*45)+'deg')
      else Lbl(x,T0+gap+sh+S(14),'anim');
  end;
  y:=T0+gap+sh+S(24);
  sh:=(T0+H-y-gap*3-S(42))/3;
  // two stops at one position: a hard edge
  draw.RoundRect(L+gap,y,L+W-gap,y+sh,S(4),0,TFill.None,
    TFill.Linear(90,$FF2F8EFF,$FFE04848).AddStop(0.5,$FF2F8EFF).AddStop(0.5,$FFE04848));
  Lbl(L+gap,y+sh+S(13),'hard edge: two stops at 50%');
  y:=y+sh+S(20);
  // repeat: hard stripes moving along
  draw.RoundRect(L+gap,y,L+W-gap,y+sh,S(4),0,TFill.None,
    TFill.Linear(TVec2.Init(frac(t*0.1),0),TVec2.Init(frac(t*0.1)+0.08,0.4),$FF404A58,$FFD8C060)
      .AddStop(0.5,$FF404A58).AddStop(0.5,$FFD8C060).WithSpread(fsRepeat));
  Lbl(L+gap,y+sh+S(13),'fsRepeat, 4 stops: stripes');
  y:=y+sh+S(20);
  // reflect: a smooth wave
  draw.RoundRect(L+gap,y,L+W-gap,y+sh,S(4),0,TFill.None,
    TFill.Linear(TVec2.Init(0,0),TVec2.Init(0.2,0),$FF20304A,$FF70D8B0).AddStop(0.5,$FF4080C0).WithSpread(fsReflect));
  Lbl(L+gap,y+sh+S(13),'fsReflect, 3 stops');

  // [2,0] simple primitives: vertex colors when exact, the shape shader otherwise
  Inner(2,0,'FillRRect / FillRect / Polygon with TFill');
  draw.FillRRect(L+gap,T0+gap,L+W-gap,T0+H*0.3,TFill.Linear(t*57.3,$FFF1B45F,$FF4F92D8),S(16));
  Lbl(L+gap,T0+H*0.3+S(14),'2 stops: vertex colors, no program switch');
  draw.FillRect(L+gap,T0+H*0.36,L+W-gap,T0+H*0.6,
    TFill.Linear(TVec2.Init(0,0),TVec2.Init(0.35+0.15*sin(t),0.35),$FF73DCAA,$FF4B4EA9)
      .AddStop(0.5,$FFE0E8F0).WithSpread(fsReflect));
  Lbl(L+gap,T0+H*0.6+S(14),'3 stops, reflect: the shape shader');
  // a star polygon: local units use the bbox of its points
  x:=L+W*0.5; y:=T0+H*0.8;
  sh:=Min(W,H)*0.16;
  for i:=0 to 9 do begin
    if odd(i) then k:=sh*0.45 else k:=sh;
    star[i].x:=x+k*sin(i*Pi/5+t*0.3);
    star[i].y:=y-k*cos(i*Pi/5+t*0.3);
  end;
  draw.Polygon(@star[0],10,TFill.Linear(180,$FFFFE080,$FFE06020));

  // [0,1] gradients by the distance from the edge: bevel, glow, frame, pill
  Inner(0,1,'TFill.Edge: bevel, glow, frame, pill');
  sw:=(W-gap*3)/2; sh:=(H-gap*3-S(28))/2;
  x:=L+gap; y:=T0+gap;
  draw.RoundRect(x,y,x+sw,y+sh,S(8),S(1),TFill.Solid($FF101820),
    TFill.Edge(S(8),$FFA8C8F0,$FF3A6AB0).AddStop(0.5,$FF5A8AD0));
  Lbl(x,y+sh+S(13),'bevel: an edge fill');
  x:=L+gap*2+sw;
  draw.RoundRect(x,y,x+sw,y+sh,S(12),0,TFill.None,TFill.Edge(S(16),$FFFFC060,$00FFC060));
  Lbl(x,y+sh+S(13),'inner glow');
  x:=L+gap; y:=T0+gap*2+sh+S(14);
  draw.RoundRect(x,y,x+sw,y+sh,S(10),S(8),
    TFill.Edge(0,$FF5A6270,$FF3A4250).AddStop(0.4,$FFE0E6EE),TFill.None);
  Lbl(x,y+sh+S(13),'frame: edge border');
  x:=L+gap*2+sw;
  draw.RoundRect(x,y+sh*0.2,x+sw,y+sh*0.8,999,S(2),TFill.Solid($FFE0F0FF),
    TFill.Edge(S(10),$FF2F8EFF,$FF9FD8FF));
  Lbl(x,y+sh+S(13),'pill: radius 999');

  // [1,1] units and transparency
  Inner(1,1,'Units, transparency');
  sw:=(W-gap*2)/6; sh:=H*0.18;
  y:=T0+gap;
  for i:=0 to 5 do begin
    x:=L+gap+i*sw;
    draw.RoundRect(x+S(2),y,x+sw-S(2),y+sh,S(4),0,TFill.None,TFill.Linear(90,$FF2F8EFF,$FFF0C060));
    draw.RoundRect(x+S(2),y+sh+gap,x+sw-S(2),y+sh*2+gap,S(4),0,TFill.None,
      TFill.Linear(TVec2.Init(L+gap,0),TVec2.Init(L+W-gap,0),$FF2F8EFF,$FFF0C060,fuAbsolute));
  end;
  Lbl(L+gap,y+sh*2+gap+S(14),'fuLocal: per shape / fuAbsolute: one across');
  // a fade to transparent over stripes: premultiplied, no dark band
  y:=y+sh*2+gap+S(26);
  for i:=0 to 11 do
    if odd(i) then draw.FillRect(L+gap+i*(W-gap*2)/12,y,L+gap+(i+1)*(W-gap*2)/12-1,T0+H-gap-S(14),$FFD0D8E0);
  draw.RoundRect(L+gap,y+S(6),L+W-gap,T0+H-gap-S(20),S(8),0,TFill.None,TFill.Linear(90,$FFE03030,$00000000));
  Lbl(L+gap,T0+H-S(6),'red -> $00000000: fades without darkening');

  // [2,1] a ramp texture and transitions
  Inner(2,1,'Ramp texture, TFill.Mix');
  sh:=(H-gap*4-S(42))/3;
  y:=T0+gap;
  draw.RoundRect(L+gap,y,L+W-gap,y+sh,S(6),0,TFill.None,
    TFill.Linear(TVec2.Init(frac(t*0.05),0),TVec2.Init(frac(t*0.05)+0.5,0),0,0).WithRamp(rampTex).WithSpread(fsRepeat));
  Lbl(L+gap,y+sh+S(13),'colors from a ramp image, repeat');
  // interpolable: angle and colors blend
  k:=0.5+0.5*sin(t);
  y:=y+sh+S(20);
  a:=TFill.Linear(90,$FF2F8EFF,$FF0A2050);
  b:=TFill.Linear(180,$FFF0C060,$FF803010);
  TFill.Mix(a,b,k,f);
  draw.RoundRect(L+gap,y,L+W-gap,y+sh,S(6),0,TFill.None,f);
  Lbl(L+gap,y+sh+S(13),'Mix: 90deg blue -> 180deg orange');
  // not interpolable: drawn as a cross-fade, as style transitions do
  y:=y+sh+S(20);
  a:=TFill.Linear(180,$FF5A6A80,$FF283040);
  b:=TFill.Edge(S(10),$FFFFE0A0,$FFB04020);
  draw.RoundRect(L+gap,y,L+W-gap,y+sh,S(6),0,TFill.None,a);
  draw.RoundRect(L+gap,y,L+W-gap,y+sh,S(6),0,TFill.None,b.Faded(k));
  Lbl(L+gap,y+sh+S(13),'linear vs edge: no Mix, cross-fade');
end;

// screen 3: FillTriangle / ShadedRect — 3 blocks
procedure TMainScene.DrawScreenTriShade(const contentRect:TRect);
var
  area,r,innerR:TRect;
  cx,cy,t:single;
  i,h3:integer;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  t:=animTime*2.2;

  // block 0: draw.FillTriangle (static)
  r:=GridCell(area,0,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.FillTriangle',innerR);
  cx:=(innerR.Left+innerR.Right)*0.5;
  draw.FillTriangle(innerR.Left+S(20),innerR.Bottom-S(20),innerR.Right-S(20),innerR.Bottom-S(20),cx,innerR.Top+S(20),
    $FFE96A6A,$FF63E18C,$FF5A86ED);
  draw.FillTriangle(innerR.Left+S(50),innerR.Bottom-S(60),innerR.Right-S(50),innerR.Bottom-S(55),cx,innerR.Top+S(80),
    $60FFFFFF,$C0FFD080,$50A0B0FF);

  // block 1: draw.FillTriangle (animated)
  r:=GridCell(area,1,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.FillTriangle  [animated]',innerR);
  cx:=(innerR.Left+innerR.Right)*0.5;
  cy:=(innerR.Top+innerR.Bottom)*0.5;
  for i:=0 to 2 do
    draw.FillTriangle(cx,cy,
      cx+cos(t+i*2.09)*((innerR.Right-innerR.Left)*0.44),
      cy+sin(t+i*2.09)*((innerR.Bottom-innerR.Top)*0.44),
      cx+cos(t+i*2.09+0.9)*((innerR.Right-innerR.Left)*0.42),
      cy+sin(t+i*2.09+0.9)*((innerR.Bottom-innerR.Top)*0.42),
      $30FF8060+i*$00202020,$50A0C0FF,$30A0FFB0);
  draw.FillRRect(cx-S(12),cy-S(12),cx+S(12),cy+S(12),$FFEFF5FC,S(10));

  // block 2: draw.ShadedRect (three variants)
  r:=GridCell(area,2,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.ShadedRect',innerR);
  h3:=(innerR.Bottom-innerR.Top-S(20)) div 3;
  draw.ShadedRect(innerR.Left+S(14),innerR.Top+S(10),innerR.Right-S(14),innerR.Top+S(10)+h3,3,$FFD0DCEC,$FF4A5C71);
  draw.ShadedRect(innerR.Left+S(14),innerR.Top+S(10)+h3+S(10),innerR.Right-S(14),innerR.Top+S(10)+h3*2,1,$FFD3E0EE,$FF415266);
  draw.ShadedRect(innerR.Left+S(30),innerR.Top+S(10)+h3*2+S(10),innerR.Right-S(30),innerR.Bottom-S(10),2,$FFD0DCEC,$FF455A72);
end;

// Each column shares its top and bottom vertices with the next strip.
procedure DrawWave(const r:TRect;tex:TTexture;time:single);
const
  segments=32;
var
  vertices:array[0..segments*2+1] of TVertex;
  indices:array[0..segments*6-1] of word;
  column,v,i:integer;
  u,x,offset,height:single;
begin
  height:=r.Bottom-r.Top;
  for column:=0 to segments do begin
    u:=column/segments;
    x:=r.Left+(0.04+0.92*u)*(r.Right-r.Left);
    offset:=0.15*height*u*sin(9*u-time*2);
    v:=column*2;
    vertices[v].Init(x,r.Top+height*0.2+offset,0,u,0,$FF808080);
    vertices[v+1].Init(x,r.Top+height*0.8+offset,0,u,1,$FF808080);
    if column=segments then break;
    i:=column*6;
    indices[i]:=v;
    indices[i+1]:=v+2;
    indices[i+2]:=v+3;
    indices[i+3]:=v;
    indices[i+4]:=v+3;
    indices[i+5]:=v+1;
  end;
  draw.IndexedMesh(@vertices[0],TVertex.layoutTex,@indices[0],segments*2,length(vertices),tex);
end;

// screen 4: TexturedRect / RotScaled — 3 blocks
procedure TMainScene.DrawScreenTextured(const contentRect:TRect);
var
  area,r,innerR:TRect;
  t,k:single;
  cx,cy:single;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  if checkerTex=nil then exit;
  t:=animTime*1.8;
  k:=1.2+0.35*sin(t);

  // block 0: draw.TexturedRect(TRect) with color tint
  r:=GridCell(area,0,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.TexturedRect(TRect)',innerR);
  draw.TexturedRect(Rect(innerR.Left+S(10),innerR.Top+S(10),innerR.Left+S(180),innerR.Bottom-S(10)),
    checkerTex,$FF8CB0FF);
  draw.TexturedRect(Rect(innerR.Left+S(195),innerR.Top+S(10),innerR.Right-S(10),innerR.Bottom-S(10)),
    checkerTex,$FFB6F0B0);

  // block 1: draw.TexturedRect(UV overload)
  r:=GridCell(area,1,0,3,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.TexturedRect(UV)',innerR);
  draw.TexturedRect(innerR.Left+S(10),innerR.Top+S(10),innerR.Right-S(10),innerR.Bottom-S(10),
    checkerTex,0,0,1,0,0.5,1,$FFFFFFFF);
  draw.Rect(innerR.Left+S(10),innerR.Top+S(10),innerR.Right-S(10),innerR.Bottom-S(10),$FFEAF3FF);

  r:=GridCell(area,1,1,3,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.IndexedMesh  [wave]',innerR);
  DrawWave(innerR,checkerTex,t);

  // block 2: draw.RotScaled (animated)
  r:=GridCell(area,2,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'draw.RotScaled  [animated]',innerR);
  cx:=(innerR.Left+innerR.Right)*0.5;
  cy:=(innerR.Top+innerR.Bottom)*0.5;
  draw.TexturedRect(Rect(innerR.Left+S(6),innerR.Top+S(6),innerR.Right-S(6),innerR.Bottom-S(6)),
    checkerTex,$FF94A6C8);
  draw.RotScaled(cx,cy,k,k,t,checkerTex,$FFE8F0FF);
  draw.RRect(innerR.Left+S(6),innerR.Top+S(6),innerR.Right-S(6),innerR.Bottom-S(6),1,S(8),$FF7C91AD);
end;

// screen 5: Combined Playground — 2x2 blocks
procedure TMainScene.DrawScreenCombo(const contentRect:TRect);
var
  area,r,innerR:TRect;
  i,cx,cy:integer;
  t:single;
  p:array[0..4] of TVec2;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  FillChar(p,SizeOf(p),0);
  t:=animTime*3.0;

  // block [0,0]: ShadedRect + FillGradrect
  r:=GridCell(area,0,0,2,2,S(BLOCK_GAP));
  DrawBlock(r,'ShadedRect + FillGradrect',innerR);
  draw.ShadedRect(innerR.Left+S(10),innerR.Top+S(10),innerR.Right-S(10),innerR.Top+S(60),2,$FFD0DCEC,$FF495B70);
  draw.FillGradrect(innerR.Left+S(10),innerR.Top+S(75),innerR.Right-S(10),innerR.Bottom-S(10),$FF5C86E0,$FF2F4565,true);

  // block [1,0]: Polygon + Polyline + Line
  r:=GridCell(area,1,0,2,2,S(BLOCK_GAP));
  DrawBlock(r,'Polygon + Polyline + Line',innerR);
  p[0].Init(innerR.Left+S(30), innerR.Bottom-S(30));
  p[1].Init(innerR.Left+S(80), innerR.Top+S(30));
  p[2].Init(innerR.Left+S(200),innerR.Bottom-S(40));
  p[3].Init(innerR.Left+S(310),innerR.Top+S(40));
  p[4].Init(innerR.Right-S(30),innerR.Bottom-S(30));
  draw.Polygon(@p[0],5,$4060C0FF);
  draw.Polyline(@p[0],5,$FFBEE8FF,true);
  for i:=0 to 7 do
    draw.Line(innerR.Left+S(10),innerR.Top+S(12)+i*((innerR.Bottom-innerR.Top-S(20)) div 8),
      innerR.Right-S(10),innerR.Top+S(12)+i*((innerR.Bottom-innerR.Top-S(20)) div 8),$30447296);

  // block [0,1]: gradient FillRRect + Line (animated)
  r:=GridCell(area,0,1,2,2,S(BLOCK_GAP));
  DrawBlock(r,'Gradient FillRRect + Line  [animated]',innerR);
  cx:=(innerR.Left+innerR.Right) div 2;
  cy:=(innerR.Top+innerR.Bottom) div 2;
  draw.FillRRect(innerR.Left+S(16),innerR.Top+S(16),innerR.Right-S(16),innerR.Bottom-S(16),
    TFill.Linear(t*57.3,$FFF1B25C,$FF4E8DD0),S(16));
  for i:=0 to 6 do
    draw.Line(cx,cy,cx+PRound(cos(t+i*0.7)*((innerR.Right-innerR.Left) div 2-S(20))),
      cy+PRound(sin(t*1.2+i*0.7)*((innerR.Bottom-innerR.Top) div 2-S(20))),$FFD8EEFF);
  draw.FillRRect(cx-S(10),cy-S(10),cx+S(10),cy+S(10),$FFFFFFFF,S(8));

  // block [1,1]: TexturedRect + RoundRect + FillTriangle
  r:=GridCell(area,1,1,2,2,S(BLOCK_GAP));
  DrawBlock(r,'TexturedRect + RoundRect + FillTriangle',innerR);
  if checkerTex<>nil then begin
    draw.TexturedRect(Rect(innerR.Left+S(6),innerR.Top+S(6),innerR.Right-S(6),innerR.Bottom-S(6)),
      checkerTex,$FFBACBE2);
    draw.RoundRect(innerR.Left+S(20),innerR.Top+S(20),innerR.Right-S(20),innerR.Bottom-S(20),S(16),S(2),$FFF0F8FF,$20406080);
    draw.FillTriangle(
      innerR.Left+S(30),innerR.Bottom-S(30),
      innerR.Right-S(30),innerR.Bottom-S(30),
      (innerR.Left+innerR.Right)*0.5,innerR.Top+S(30),
      $FFE96B6B,$FF66DF90,$FF6D92EF);
  end;
end;

// screen 6: Image Helpers — 3x2 grid
procedure TMainScene.DrawScreenImageOps(const contentRect:TRect);
var
  area,r,innerR:TRect;
  uvRect:TRect;
  cScale,iScale:single;
  c,sn:single;
  uv:TMat32;
  cx,cy:integer;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  if (checkerTex=nil) or (helperTex=nil) or (atlasTex=nil) then exit;
  uvRect:=Rect(32,32,95,95);

  // row 0, col 0: draw.Image / draw.Centered
  r:=GridCell(area,0,0,3,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.Image / draw.Centered',innerR);
  cx:=(innerR.Left+innerR.Right) div 2;
  draw.Image(innerR.Left+S(10),innerR.Top+S(10),checkerTex,$FF95B0FF);
  draw.Image(innerR.Left+S(120),innerR.Top+S(10),1.2,helperTex,$FFD8F4FF,0.5,0.5);
  draw.Centered(cx,innerR.Top+S(60),atlasTex,$FFFFFFFF);
  draw.Centered(cx+S(80),innerR.Top+S(60),0.75,atlasTex,$FFC0FFD0);

  // row 0, col 1: draw.ImagePart / ImagePart90 / ImageFlipped
  r:=GridCell(area,1,0,3,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.ImagePart / ImagePart90 / ImageFlipped',innerR);
  draw.ImagePart(innerR.Left+S(10),innerR.Top+S(10),atlasTex,$FFFFFFFF,uvRect);
  draw.ImagePart90(innerR.Left+S(90),innerR.Top+S(10),atlasTex,$FFFFFFFF,uvRect,1);
  draw.ImageFlipped(innerR.Left+S(10),innerR.Top+S(80),checkerTex,true,false,$FFE0F2FF);
  draw.ImageFlipped(innerR.Left+S(120),innerR.Top+S(80),checkerTex,false,true,$FFFFD6A0);

  // row 0, col 2: draw.Scaled
  r:=GridCell(area,2,0,3,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.Scaled',innerR);
  draw.Scaled(innerR.Left+S(10),innerR.Top+S(10),innerR.Left+S(130),innerR.Bottom-S(10)-S(70),checkerTex,$FFFFFFFF);
  draw.Scaled(innerR.Left+S(140),innerR.Top+S(20),0.85,helperTex,$FFD8EEFF);

  // row 1, col 0: draw.SetZ
  r:=GridCell(area,0,1,3,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.SetZ',innerR);
  cx:=(innerR.Left+innerR.Right) div 2;
  cy:=(innerR.Top+innerR.Bottom) div 2;
  // Valid Z range in 2D default view: NDC_z = -z, so z must be in [-1..1].
  // With depth test: inner rect (z=0.5, closer) drawn first, stays visible
  // even though outer rect (z=-0.5, farther) is drawn second.
  gfx.target.SetDepthMode(TDepthTest.Less,TDepthWrite.On);
  gfx.target.ClearDepth(1.0);
  draw.SetZ(0.5);  // closer to camera
  draw.FillRRect(cx-S(38),cy-S(38),cx+S(38),cy+S(38),$FFE8F4FF,S(10));
  draw.SetZ(-0.5); // farther from camera — drawn 2nd but can't cover the closer rect
  draw.FillRRect(innerR.Left+S(10),innerR.Top+S(10),innerR.Right-S(10),innerR.Bottom-S(10),$FF1E3655,S(12));
  gfx.target.SetDepthMode(TDepthTest.Disabled,TDepthWrite.Off);
  draw.SetZ(0);
  txt.Write(bodyFont,innerR.Left+S(8),innerR.Bottom-S(8),$FF8AABCF,
    'inner Z=0.5 > outer Z=-0.5 (both drawn, depth wins)',taLeft,0);

  // row 1, col 1: draw.Cover / draw.Inside
  r:=GridCell(area,1,1,3,2,S(BLOCK_GAP));
  DrawBlock(r,'draw.Cover / draw.Inside',innerR);
  draw.Rect(innerR.Left+S(10),innerR.Top+S(10),innerR.Right-S(10),innerR.Top+(innerR.Bottom-innerR.Top) div 2-S(4),$FF6E8CAC);
  cScale:=draw.Cover(innerR.Left+S(10),innerR.Top+S(10),innerR.Right-S(10),innerR.Top+(innerR.Bottom-innerR.Top) div 2-S(4),checkerTex,$FFFFFFFF);
  draw.Rect(innerR.Left+S(10),innerR.Top+(innerR.Bottom-innerR.Top) div 2+S(4),innerR.Right-S(10),innerR.Bottom-S(10),$FF6E8CAC);
  iScale:=draw.Inside(innerR.Left+S(10),innerR.Top+(innerR.Bottom-innerR.Top) div 2+S(4),innerR.Right-S(10),innerR.Bottom-S(10),checkerTex,$FFFFFFFF);
  txt.Write(bodyFont,innerR.Left+S(14),innerR.Top+(innerR.Bottom-innerR.Top) div 2-S(6),$FFCFE2F8,
    'Cover='+FormatFloat('0.00',cScale),taLeft,0);
  txt.Write(bodyFont,innerR.Left+S(14),innerR.Bottom-S(12),$FFCFE2F8,
    'Inside='+FormatFloat('0.00',iScale),taLeft,0);

  // row 1, col 2: draw.DoubleTex / draw.DoubleTexturedRect / draw.DoubleRotScaled
  // Double* require caller to enable stage 1 via shader.TexMode before drawing.
  r:=GridCell(area,2,1,3,2,S(BLOCK_GAP));
  DrawBlock(r,'DoubleTex: multiply / add / rotate',innerR);
  cx:=(innerR.Left+innerR.Right) div 2;
  shader.TexMode(1,tblModulate,tblModulate);
  draw.DoubleTex(cx-S(104),innerR.Top+S(10),checkerTex,helperTex,$FFE8F8FF);
  // atlas part rotated around its center; scale 0.7 keeps the corners inside the part
  c:=0.7*cos(animTime*1.2); sn:=0.7*sin(animTime*1.2);
  uv[0,0]:=c; uv[0,1]:=sn;
  uv[1,0]:=-sn; uv[1,1]:=c;
  uv[2,0]:=0.5-0.5*(c-sn); uv[2,1]:=0.5-0.5*(sn+c);
  shader.TexMode(1,tblAdd,tblKeep);
  draw.DoubleTexturedRect(cx+S(8),innerR.Top+S(10),cx+S(103),innerR.Top+S(105),
    checkerTex,IdentMat32,atlasPart,uv,$FF404040);
  shader.TexMode(1,tblModulate,tblModulate);
  draw.DoubleRotScaled(cx,(innerR.Top+innerR.Bottom) div 2+S(60),
    1.0,1.0,1.2,0.8,animTime*1.8,checkerTex,helperTex,$FFE8F8FF);
  shader.DefaultTexMode;
end;

// screen 7: Particles / Band — 2 blocks side by side
procedure TMainScene.DrawScreenParticles(const contentRect:TRect);
var
  area,innerR:TRect;
  i,arm,cx,cy:integer;
  radius,t,u,a,r,size,spread,pulse:single;
  tint:cardinal;

  procedure BeginEffect(col:integer;const title:string);
  begin
    DrawBlock(GridCell(area,col,0,2,1,S(BLOCK_GAP)),title,innerR);
    cx:=(innerR.Left+innerR.Right) div 2;
    cy:=(innerR.Top+innerR.Bottom) div 2;
    radius:=Min(innerR.Right-innerR.Left,innerR.Bottom-innerR.Top)*0.46;
    draw.FillRect(innerR.Left,innerR.Top,innerR.Right,innerR.Bottom,$FF091125);
  end;

begin
  if fxTex=nil then exit;
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  t:=animTime;

  // Three spirals of sparks. Each particle travels from the centre to the rim.
  // The additive sprites all have z=0, so Particles can skip depth sorting.
  BeginEffect(0,'draw.Particles  /  sparks and halos');
  gfx.target.BlendMode(blAdd);
  for i:=0 to high(particles) do begin
    arm:=i mod 3;
    u:=frac(i*0.618034+t*0.15);
    spread:=sin(i*73.9);
    a:=arm*(2*Pi/3)+t*0.8-5*u+spread*0.31;
    r:=radius*(0.07+0.87*u+0.04*sin(i*37.1+t));
    size:=radius*(0.028+0.064*sqr(spread));
    case arm of
      0:tint:=Color.Mix($FFFFDA8A,$FFFF5726,u);
      1:tint:=Color.Mix($FF92FFFF,$FF228DFF,u);
      else tint:=Color.Mix($FFFF85D4,$FF9140FF,u);
    end;
    particles[i].x:=r*cos(a);
    particles[i].y:=r*sin(a);
    particles[i].angle:=a+t;
    particles[i].index:=0;
    if i mod 5=0 then begin
      particles[i].index:=partPosU;
      size:=size*2.7;
    end;
    particles[i].scale:=size/64;
    particles[i].color:=Color.Scale(tint,sin(u*Pi)*(0.83+0.17*sin(i+t*4)));
  end;
  draw.Particles(cx,cy,@particles[0],length(particles),fxTex,64,240);
  gfx.target.BlendMode(blAlpha);

  // Draw three tapered trails along the same moving curve. Each sample gives
  // Band a centre point, half-width and tint. The strip uses a single texture row.
  BeginEffect(1,'draw.Band  /  tapered light trails');
  gfx.target.BlendMode(blAdd);
  for arm:=0 to 2 do begin
    for i:=0 to high(bandParts) do begin
      u:=i/high(bandParts);
      a:=t*0.72+arm*(2*Pi/3)-u*4.8;
      r:=radius*(0.63+0.22*sin(3*a-t*1.5+arm*0.65));
      bandParts[i].x:=r*cos(a);
      bandParts[i].y:=r*sin(a);
      pulse:=0.5+0.5*cos(u*12+t*4);
      bandParts[i].scale:=radius*(0.075+0.085*pulse)*sin(Pi*u);
      case arm of
        0:tint:=Color.Mix($FF78FFFF,$FF147CFF,u);
        1:tint:=Color.Mix($FFFFD875,$FFFF3868,u);
        else tint:=Color.Mix($FFFF86EF,$FF6644FF,u);
      end;
      bandParts[i].color:=Color.Scale(tint,1-u*u*u);
    end;
    draw.Band(cx,cy,@bandParts[0],length(bandParts),fxTex,Rect(128,0,192,64));
  end;
  gfx.target.BlendMode(blAlpha);
end;

// screen 8: NinePatch — stretch / tiled / animated resize (3 blocks in a row)
procedure TMainScene.DrawScreenNinePatch(const contentRect:TRect);
var
  area,r,innerR:TRect;
  t,k:single;
  dw,dh,by2,bh2,i,y,h:integer;
const
  scales:array[0..1] of string=('1.0x','1.5x');
  procedure Patch(p:TNinePatch;x,y,w,h:integer);
  begin
    if p=nil then exit;
    draw.Rect(x-S(1),y-S(1),x+w,y+h,$50FFFFFF);
    p.Draw(x,y,w,h);
  end;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  t:=animTime;

  // block 0: stretched patch at several fixed sizes
  r:=GridCell(area,0,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'patch.Draw  [stretched]',innerR);
  Patch(stretchPatch,innerR.Left+S(16),innerR.Top+S(14),S(60),S(40));
  Patch(stretchPatch,innerR.Left+S(16),innerR.Top+S(70),innerR.Right-innerR.Left-S(32),S(46));
  Patch(stretchPatch,innerR.Left+S(16),innerR.Top+S(130),S(120),innerR.Bottom-innerR.Top-S(150));

  // block 1: tiled patch at several fixed sizes
  r:=GridCell(area,1,0,3,1,S(BLOCK_GAP));
  DrawBlock(r,'patch.Draw  [tiled]',innerR);
  Patch(tiledPatch,innerR.Left+S(16),innerR.Top+S(14),S(70),S(50));
  Patch(tiledPatch,innerR.Left+S(16),innerR.Top+S(78),innerR.Right-innerR.Left-S(32),S(52));
  Patch(tiledPatch,innerR.Left+S(16),innerR.Top+S(144),S(150),innerR.Bottom-innerR.Top-S(164));

  r:=GridCell(area,2,0,3,2,S(BLOCK_GAP));
  DrawBlock(r,'patch.Draw  [animated resize]',innerR);
  k:=0.5+0.5*sin(t*1.6);
  dw:=SRound(k*(innerR.Right-innerR.Left-S(130)));
  dh:=SRound((0.5+0.5*sin(t*1.1))*S(90));
  Patch(stretchPatch,innerR.Left+S(16),innerR.Top+S(12),S(70)+dw,S(40)+dh div 3);
  by2:=innerR.Top+S(94);
  bh2:=ClampI(S(50)+dh,0,innerR.Bottom-S(8)-by2);
  if bh2>0 then Patch(tiledPatch,innerR.Left+S(16),by2,S(90)+dw,bh2);

  // The marker border defines the stretchable ranges. Scale changes the corners.
  r:=GridCell(area,2,1,3,2,S(BLOCK_GAP));
  DrawBlock(r,'LoadNinePatch  [redPatch.png]',innerR);
  if filePatch=nil then begin
    txt.Write(bodyFont,innerR.Left,innerR.Top+S(24),$FFFFAAAA,'Missing res/redPatch.png');
    exit;
  end;
  for i:=0 to 1 do begin
    y:=innerR.Top+i*(innerR.Bottom-innerR.Top) div 2;
    h:=(innerR.Bottom-innerR.Top) div 2-S(18);
    if h<=0 then exit;
    txt.Write(bodyFont,innerR.Left+S(8),y+h div 2+S(12),$FFEAF2FC,scales[i]);
    draw.FillRect(innerR.Left+S(56),y+S(4),innerR.Right-S(8),y+h+S(14),$FFDCE6F0);
    filePatch.Draw(innerR.Left+S(62),y+S(9),innerR.Right-innerR.Left-S(76),h,1+i*0.5);
  end;
end;

// screen 9: Clipping && Blend — absorbs EngineTest clip + blend-mode 2D cases (2 blocks)
procedure TMainScene.DrawScreenClipBlend(const contentRect:TRect);
var
  area,r,innerR,clipR:TRect;
  t:single;
  i,x,y,cx,cy:integer;
begin
  area:=Rect(contentRect.Left+S(BLOCK_GAP),contentRect.Top+screenTopOffset,
    contentRect.Right-S(BLOCK_GAP),contentRect.Bottom-S(BLOCK_GAP));
  t:=animTime;

  // block 0: gfx.clip — moving box clipped to a window (nested under the block clip)
  r:=GridCell(area,0,0,2,1,S(BLOCK_GAP));
  DrawBlock(r,'gfx.clip.Rect  [animated]',innerR);
  clipR:=Rect(innerR.Left+S(30),innerR.Top+S(30),innerR.Left+S(230),innerR.Top+S(230));
  draw.Rect(clipR.Left-S(1),clipR.Top-S(1),clipR.Right,clipR.Bottom,$FFF0C080);
  gfx.clip.Rect(clipR);
  x:=(clipR.Left+clipR.Right) div 2+SRound(S(70)*cos(t*1.3));
  y:=(clipR.Top+clipR.Bottom) div 2-SRound(S(70)*sin(t*1.3));
  draw.FillRRect(x-S(40),y-S(40),x+S(40),y+S(40),$FF3080C0,S(8));
  draw.FillRRect(x-S(16),y-S(16),x+S(16),y+S(16),$FFEAF6FF,S(5));
  gfx.clip.Restore; // back to the block clip
  txt.Write(bodyFont,clipR.Left,clipR.Bottom+S(16),$FFB7C8DC,'box is clipped to the framed window',taLeft,0);

  // block 1: BlendMode — same translucent stack drawn with alpha vs additive
  r:=GridCell(area,1,0,2,1,S(BLOCK_GAP));
  DrawBlock(r,'gfx.target.BlendMode  [alpha vs add]',innerR);
  cx:=innerR.Left+(innerR.Right-innerR.Left) div 4;
  cy:=(innerR.Top+innerR.Bottom) div 2;
  // left: alpha blending
  draw.FillRect(innerR.Left+S(10),innerR.Top+S(10),(innerR.Left+innerR.Right) div 2-S(6),innerR.Bottom-S(30),$FF101822);
  for i:=0 to 5 do begin
    x:=cx+SRound(S(34)*cos(t*0.7+i*1.05));
    y:=cy+SRound(S(34)*sin(t*0.7+i*1.05));
    draw.FillRRect(x-S(40),y-S(40),x+S(40),y+S(40),$60FF8060+(i shl 18),S(16));
  end;
  txt.Write(bodyFont,innerR.Left+S(14),innerR.Bottom-S(12),$FFB7C8DC,'blAlpha',taLeft,0);
  // right: additive blending
  cx:=innerR.Left+3*(innerR.Right-innerR.Left) div 4;
  draw.FillRect((innerR.Left+innerR.Right) div 2+S(6),innerR.Top+S(10),innerR.Right-S(10),innerR.Bottom-S(30),$FF101822);
  gfx.target.BlendMode(blAdd);
  for i:=0 to 5 do begin
    x:=cx+SRound(S(34)*cos(t*0.7+i*1.05));
    y:=cy+SRound(S(34)*sin(t*0.7+i*1.05));
    draw.FillRRect(x-S(40),y-S(40),x+S(40),y+S(40),$60FF8060+(i shl 18),S(16));
  end;
  gfx.target.BlendMode(blAlpha);
  txt.Write(bodyFont,(innerR.Left+innerR.Right) div 2+S(10),innerR.Bottom-S(12),$FFB7C8DC,'blAdd',taLeft,0);
end;

procedure TMainScene.Render;
var
  menuRect,contentRect:TRect;
begin
  if game.screenScale<>uiScale then RebuildFonts; // the DPI changed
  UpdateMetrics;
  UpdateAnimTime;
  gfx.target.Clear($FF151C27);

  menuRect:=Rect(0,0,menuWidth-1,window.canvasHeight-1);
  contentRect:=Rect(menuWidth+contentPadding,contentPadding,
    window.canvasWidth-contentPadding-1,window.canvasHeight-contentPadding-1);

  DrawMenu(menuRect);
  DrawScreenTitle(contentRect,SCREEN_TITLES[currentScreen],SCREEN_HINTS[currentScreen]);

  case currentScreen of
    0:DrawScreenLines(contentRect);
    1:DrawScreenRects(contentRect);
    2:DrawScreenFillGrad(contentRect);
    3:DrawScreenTriShade(contentRect);
    4:DrawScreenTextured(contentRect);
    5:DrawScreenCombo(contentRect);
    6:DrawScreenImageOps(contentRect);
    7:DrawScreenParticles(contentRect);
    8:DrawScreenNinePatch(contentRect);
    9:DrawScreenClipBlend(contentRect);
  end;
  FinishBlockClipping;

  txt.Write(hintFont,contentRect.Left+S(12),window.canvasHeight-S(8),$FF9BB0C8,
    'Tip: switch screens with mouse or numeric keys [1..9,0]',taLeft,0);
  inherited;
end;

end.
