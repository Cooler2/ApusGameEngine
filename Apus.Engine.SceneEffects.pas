// Common scene effects
//
// Copyright (C) 2004 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

{$R-}
{$I defines.inc}
unit Apus.Engine.SceneEffects;
interface
 uses Apus.Core, Types, Apus.Engine.API, Apus.EventMan, Apus.Engine.UIScene, Apus.AnimatedValues;

type
 // Base scene switcher
 TBaseSceneSwitcher=class(TSceneSwitcher)
  procedure SwitchToScene(name:string8); override; // switch to a fullscreen scene
  procedure ShowWindowScene(name:string8;modal:boolean=true); override; // show a windowed scene
  procedure HideWindowScene(name:string8); override; // hide a windowed scene
 end;

 // Base class for effects used to switch fullscreen scenes from the current topmost visible scene to a chosen one
 TSwitchScreenEffect=class(TSceneEffect)
  prevScene:TGameScene;
  prevTimer:integer;
  constructor Create(scene:TGameScene;totalTime:integer);
  procedure DrawScene; override;
  destructor Destroy; override;
  procedure Initialize; virtual;
 protected
  initialized,dontPlay:boolean;
  buffer:TTexture;
  procedure UpdateBuffer; // keep the buffer as the owner window renders
  procedure DoFinish; override;
 end;

 // The incoming scene is composited over the current scene.
 TScreenTransition=(stFade,stDipToBlack,stWipeRight,stWipeLeft,stCurtain,
                    stZoom,stRise,stTurn);
 TTransitionEffect=class(TSwitchScreenEffect)
  constructor Create(scene:TGameScene;totalTime:integer;kind:TScreenTransition=stFade);
  procedure DrawScene; override;
 private
  transition:TScreenTransition;
  procedure Composite(wnd:TWindow;progress:single);
 end;

 // Two-scene form for callers switching from the current scene to nextScene.
 TRotScaleEffect=class(TTransitionEffect)
  newscene:TGameScene;
  constructor Create(scene,nextScene:TGameScene;TotalTime:integer);
 end;

const
 // Stable IDs accepted by TShowWindowEffect for both show and hide.
 weFade=1;
 weTV=2;
 weReverseTV=3;
 weFromBottom=4;
 weFromTop=5;
 weFromLeft=6;
 weFromRight=7;
 weSoftBottom=8;
 weSoftTop=9;
 weSoftLeft=10;
 weSoftRight=11;
 weScale=22;
 weStretch=23;
 weLift=24;
 weDrop=25;
 weGlide=26;
 weFocus=27;
 weReveal=28;

type
 // Show mode of a window scene (the scene must be a UI scene)
 TShowMode=(sweShow,       // just show
            sweShowModal,  // show and make the window modal
            sweHide);      // hide
 TShowWindowEffect=class(TSceneEffect)
  // Show or hide the scene. The scene state (activation, modal stack, focus) changes at once,
  // except a show requested while the scene still hides: it starts when the hide ends.
  // A hide requested then calls such a show off
  constructor Create(scene:TUIScene;duration:integer;effMode:TShowMode;effect:integer);
  procedure Initialize;
  procedure DrawScene; override;
  destructor Destroy; override;
  procedure onDone;
 protected
  procedure Replace; override;
  procedure DoFinish; override;
 private
  pending:boolean; // a show was requested while this hide plays
  pendingMode:TShowMode;
  pendingDuration,pendingEffect:integer;
  buffer:TTexture;
  mode:TShowMode;
  x,y,w,h:integer; // area on the canvas
  eff:integer;
  capture:TRect; // its enclosing pixel rectangle on the render surface
  viewW,viewH:integer;
  u1,v1,u2,v2:single; // exact area within the capture
  initialized,dontPlay:boolean;
  shadow:cardinal;
  savedSceneStatus:TSceneStatus;
  restored:boolean; // scene state handed back
  procedure UpdateBuffer(wnd:TWindow);
  procedure DrawBuffer(x1,y1,x2,y2:single;color:cardinal;visibleHeight:single=1);
  procedure RestoreScene;
  procedure StartPending;
 end;

 {$IFDEF OPENGL}
 TBlurEffect=class(TSceneEffect)
   constructor Create(scene:TGameScene;strength:single;time:integer;colorAdd,colorMult:cardinal);
   procedure Remove(time:integer);
   destructor Destroy; override;
   procedure DrawScene; override;
   procedure Initialize;
 private
  power:TAnimatedValue; // 0..1
  factor:single; // strength
  blurShader:TShader; // owns the uniforms for this effect's render context
  mainColorAdd,mainColorMult:cardinal;
  buffer:TTexture; // the scene
  levels:array[1..3] of TTexture; // the scene downsampled 2x, 4x, 8x
  numLevels:integer; // levels in use: more on a higher DPI
  initialized,dontPlay:boolean;
  procedure UpdateBuffers; // keep the buffers as the owner window renders
  procedure Downsample; // fill the levels from the scene buffer
 end;
 {$ENDIF}

 var
  // Pixel budget per window effect texture. Zero uses the surface resolution.
  // Halve both axes until the capture fits a positive limit (less memory, softer edges).
  windowEffectMaxPixels:integer=0;
  disableEffects:boolean=false; // true - disable all effects

implementation
 uses Apus.Images, Apus.Geom2D, Apus.Geom3D,
      {$IFDEF GLDESKTOP}dglOpenGL, {$ENDIF}
      {$IFDEF GLES}dglOpenGLES, {$ENDIF}
      Apus.Colors,Apus.Engine.UI,Apus.Engine.UITypes,Apus.Engine.UIRender,
      Apus.Engine.Window,
      Apus.Lib, Apus.Utils;

{ Scene buffers }

// Effects that capture a whole scene render it the way its window does: at the
// surface render size, in the window's canvas coordinates. The requested window
// size (game.GetSettings) is not the surface: fullscreen and resize change it.

function OwnerWindow(scene:TGameScene):TWindow;
begin
 result:=TWindow(scene.ownerWindow);
 ASSERT(result<>nil,'Scene '+scene.name+' has no owner window');
end;

// Keep buf at the window render size divided by divider; reallocated when the surface changes.
// Every effect instance owns its buffers and effects may overlap (a transition starts while
// another one plays, or in another window), so the name gets the '_' prefix: not unique,
// stays out of the global name registry
procedure EnsureSceneBuffer(var buf:TTexture;wnd:TWindow;flags:cardinal;const name:String8;divider:integer=1);
var
 w,h:integer;
begin
 w:=Max(1,wnd.surface.renderSize.cx div divider);
 h:=Max(1,wnd.surface.renderSize.cy div divider);
 if (buf<>nil) and (buf.width=w) and (buf.height=h) then exit;
 if buf<>nil then FreeImage(buf);
 buf:=AllocImage(w,h,pfRenderTarget,flags,'_'+name);
end;

// Start drawing into buf with the canvas of wnd stretched over it
procedure BeginSceneBuffer(buf:TTexture;wnd:TWindow);
begin
 gfx.BeginPaint(buf);
 gfx.target.Viewport(0,0,buf.width,buf.height,wnd.canvasWidth,wnd.canvasHeight);
end;

// Draw buf over the whole canvas of wnd
procedure DrawSceneBuffer(buf:TTexture;wnd:TWindow;color:cardinal);
begin
 draw.TexturedRect(0,0,wnd.canvasWidth-1,wnd.canvasHeight-1,buf,0,0,1,0,1,1,color);
end;

{ TFullScreenEffect }

constructor TSwitchScreenEffect.Create(scene: TGameScene; totalTime: integer);
var
 wnd:TWindow;
begin
 wnd:=TWindow(scene.ownerWindow);
 ASSERT(wnd<>nil,'Can''t resolve owner window for scene '+scene.name);
 wnd.LockState({$IFDEF FPC}get_caller_addr(get_frame){$ELSE}System.ReturnAddress{$ENDIF});
 try
 if scene.effect<>nil then begin
  Log.Force('Scene '+scene.name+' already has an effect!');
 end;
 initialized:=false;
 prevScene:=game.TopmostVisibleScene(true);
 ASSERT(scene<>prevScene);
 if scene is TUIScene then Log.Msg('Effect %s on scene %s',[ClassName,TUIScene(scene).name]);
 if prevScene is TUIScene then Log.Msg('Prev scene: '+TUIScene(prevScene).name);
 inherited Create(scene,totaltime);

 // both scenes get no input until the effect is freed; lock before the activation,
 // so the new scene never accepts input in between
 LockSceneInput(target);
 LockSceneInput(prevScene);
 if prevScene is TUIScene then
  with TUIScene(prevScene).UI do
   if HasFocus then ClearFocus(GetWindow);
 target.SetStatus(TSceneStatus.ssActive);

 if scene.zOrder=prevScene.zOrder then begin
  inc(scene.zOrder);
  Log.Msg('zOrder incremented: %s=%d, %s=%d',[scene.name,scene.zOrder,prevScene.name,prevScene.zOrder]);
 end;
 if scene.zorder<prevScene.zorder then begin
  Swap(scene.zOrder,prevScene.zOrder);
  Log.Msg('zOrder swap: %s=%d, %s=%d',[scene.name,scene.zOrder,prevScene.name,prevScene.zOrder]);
 end;
 prevTimer:=0;
 dontPlay:=disableEffects;
 if pfRenderTarget=ipfNone then dontPlay:=true;
 finally
  wnd.UnlockState;
 end;
end;

destructor TSwitchScreenEffect.Destroy;
begin
 if buffer<>nil then FreeImage(buffer);
 inherited;
end;

procedure TSwitchScreenEffect.DrawScene;
begin
 if DontPlay then begin
  done:=true; prevscene.SetStatus(TSceneStatus.ssFrozen);
  exit;
 end;
 if not initialized then Initialize;
end;

procedure TSwitchScreenEffect.DoFinish;
begin
 done:=true;
 if prevScene<>nil then prevScene.SetStatus(TSceneStatus.ssFrozen);
end;

procedure TSwitchScreenEffect.UpdateBuffer;
var
 flags:cardinal;
begin
 flags:=aiRenderTarget+aiTexture;
 if game.GetSettings.zbuffer>0 then Bits.SetFlag(flags,aiDepthBuffer);
 EnsureSceneBuffer(buffer,OwnerWindow(target),flags,'SceneEffect');
end;

procedure TSwitchScreenEffect.Initialize;
begin
 try
  UpdateBuffer;
 except
  on e:exception do begin
   Log.Error('ERROR: eff allocation - '+ExceptionMsg(e));
   dontPlay:=true;
   duration:=1;
  end;
 end;
 initialized:=true;
end;

{ TTransitionEffect }

constructor TTransitionEffect.Create(scene:TGameScene;totalTime:integer;kind:TScreenTransition);
begin
 transition:=kind;
 inherited Create(scene,totalTime);
end;

function SmoothStep(t:single):single;
begin
 result:=t*t*(3-2*t);
end;

function Opacity(alpha:single):cardinal;
begin
 result:=cardinal(round(255*alpha)) shl 24+$808080;
end;

procedure DrawEffectQuad(buffer:TTexture;x1,y1,x2,y2,u1,v1,u2,v2:single;
  leftColor,rightColor:cardinal);
var
 vertices:array[0..5] of TVertex;
 procedure Corner(index:integer;px,py,u,v:single;color:cardinal);
 begin
  vertices[index].Init(px-0.5,py-0.5,0,u,v,color);
 end;
begin
 // Canvas coordinates address pixel centers. Map the edges as in TexturedRect.
 Corner(0,x1,y1,u1,v1,leftColor);
 Corner(1,x2,y1,u2,v1,rightColor);
 Corner(2,x2,y2,u2,v2,rightColor);
 vertices[3]:=vertices[0];
 vertices[4]:=vertices[2];
 Corner(5,x1,y2,u1,v2,leftColor);
 draw.TrgList(@vertices[0],2,buffer);
end;

procedure TTransitionEffect.Composite(wnd:TWindow;progress:single);
var
 w,h,t,scale,angle,motion:single;
 // Mesh strips stay in scene UV space. Only the leading edge changes opacity.
 procedure Strip(left,right,alphaLeft,alphaRight:single);
 begin
  if left>=right then exit;
  DrawEffectQuad(buffer,left*w,0,right*w,h,left,0,right,1,Opacity(alphaLeft),Opacity(alphaRight));
 end;
 procedure Wipe(origin,span:single);
 const
  feather=0.16;
 var
  edge,start,stop,a,b:single;
 begin
  edge:=t*(1+feather);
  start:=Max(0.0,edge-feather);
  stop:=Min(1.0,edge);
  a:=(edge-start)/feather;
  b:=(edge-stop)/feather;
  if span>0 then begin
   Strip(origin,origin+span*start,1,1);
   Strip(origin+span*start,origin+span*stop,a,b);
  end else begin
   Strip(origin+span*start,origin,1,1);
   Strip(origin+span*stop,origin+span*start,b,a);
  end;
 end;
begin
 w:=wnd.canvasWidth;
 h:=wnd.canvasHeight;
 t:=SmoothStep(progress);
 case transition of
  stFade:DrawSceneBuffer(buffer,wnd,Opacity(progress));
  stDipToBlack:begin
   if progress>=0.5 then DrawSceneBuffer(buffer,wnd,$FF808080);
   draw.FillRect(0,0,w-1,h-1,Opacity(SmoothStep(1-abs(2*progress-1))) and $FF000000);
  end;
  stWipeRight:Wipe(0,1);
  stWipeLeft:Wipe(1,-1);
  stCurtain:begin
   Wipe(0.5,-0.5);
   Wipe(0.5,0.5);
  end;
  stRise:begin
   // Slide an opaque sheet over the dimming scene, keeping both sets of text sharp.
   draw.FillRect(0,0,w-1,h-1,Opacity(0.55*t) and $FF000000);
   draw.TexturedRect(0,round(h*(1-t)),wnd.canvasWidth-1,
     round(h*(1-t))+wnd.canvasHeight-1,buffer,0,0,1,0,1,1);
  end;
  stZoom,stTurn:begin
   // Dim the outgoing content before the incoming lettering becomes legible.
   draw.FillRect(0,0,w-1,h-1,Opacity(SmoothStep(Min(1.0,progress*2))) and $FF000000);
   motion:=sqr(1-progress);
   angle:=0;
   scale:=1+0.12*motion;
   if transition=stTurn then begin
    scale:=1-0.18*motion;
    angle:=-0.09*motion;
   end;
   // Cancel RotScaled's odd-texel centering: here we align canvas edges.
   draw.RotScaled(w/2-(buffer.width mod 2)/2,h/2-(buffer.height mod 2)/2,
     scale*w/buffer.width,scale*h/buffer.height,angle,buffer,Opacity(t));
  end;
 end;
end;

procedure TTransitionEffect.DrawScene;
var
 wnd:TWindow;
begin
 inherited;
 if DontPlay or (timer>=duration) then begin
  if not done then DoFinish;
  target.Render;
  exit;
 end;
 try
  wnd:=OwnerWindow(target);
  UpdateBuffer;
  BeginSceneBuffer(buffer,wnd);
  try
   target.Render;
  finally
   gfx.EndPaint;
  end;
  if not replaced then Composite(wnd,Max(0,timer)/duration);
 except
  on E:Exception do begin
   Log.Force('TransEff error: '+ExceptionMsg(e));
   DontPlay:=true;
  end;
 end;
 prevtimer:=timer;
end;

constructor TRotScaleEffect.Create(scene,nextScene:TGameScene;TotalTime:integer);
begin
 ASSERT(scene=game.TopmostVisibleScene(true));
 newscene:=nextScene;
 inherited Create(nextScene,totalTime,stTurn);
end;

{ TShowWindowEffect }

// A request the scene state does not take now: a show of a scene that still hides waits for
// the end of the hide, a hide calls such a show off; other requests for a scene that is
// already in the state are ignored
function Deferred(scene:TUIScene;effMode:TShowMode;duration,effect:integer):boolean;
var
 wnd:TWindow;
 hiding:TShowWindowEffect; // the hide the scene plays, nil - none
begin
 result:=false;
 wnd:=OwnerWindow(scene);
 wnd.LockState;
 try
  hiding:=nil;
  if (scene.effect is TShowWindowEffect) and (TShowWindowEffect(scene.effect).mode=sweHide) and
     not scene.effect.done then hiding:=TShowWindowEffect(scene.effect);
  if (effMode in [sweShow,sweShowModal]) and scene.IsActive then begin
   result:=true;
   if hiding<>nil then begin
    hiding.pending:=true;
    hiding.pendingMode:=effMode;
    hiding.pendingDuration:=duration;
    hiding.pendingEffect:=effect;
    Log.Msg('SWE: %s is shown when its hide ends',[scene.name]);
   end else
    Log.Msg('SWE for active scene IGNORED! '+scene.name+' : '+scene.UI.name);
  end else
  if (effMode=sweHide) and not scene.activated then begin
   result:=true;
   if (hiding<>nil) and hiding.pending then begin
    hiding.pending:=false;
    Log.Msg('SWE: the show of %s requested while it hides is called off',[scene.name]);
   end else
    Log.Msg('sweHide for inactive scene IGNORED! '+scene.name+' : '+scene.UI.name);
  end;
 finally
  wnd.UnlockState;
 end;
end;
constructor TShowWindowEffect.Create(scene: TUIScene; duration: integer;
  effMode: TShowMode;effect:integer);
var
 wnd:TWindow; // window that owns the modal state for this scene
 activates:boolean; // the show activates the scene: onShow when its state is complete
begin
 try
 if Deferred(scene,effMode,duration,effect) then exit;
 activates:=false;
 initialized:=false;
 buffer:=nil;
 // Show a modal window
 wnd:=scene.UI.GetWindow;
 wnd.LockState;
 try
  // RenderFrame and effect replacement must use the same owning-window lock.
  Log.Msg('WndEffStart(%s,%d,%d,%d)',[scene.UI.name,duration,ord(effMode),effect]);
  inherited Create(scene,duration);
  dontPlay:=DisableEffects or (duration<=0);
  if pfRenderTargetAlpha=ipfNone then DontPlay:=true;
  mode:=effMode; buffer:=nil;
  shadow:=scene.shadowColor;
  if effMode<>sweHide then scene.shadowColor:=0;

{ if (mode=sweShowModal) or (mode=sweShow) then
  scene.UI.visible:=true;}

 LockSceneInput(scene); // no input while the window moves: the hit-test uses its final layout
 if (mode<>sweHide) and not target.IsActive then begin
  savedSceneStatus:=target.status;
  target.holdOnShow:=true;
  try
   target.SetStatus(TSceneStatus.ssActive);
  finally
   target.holdOnShow:=false;
  end;
  activates:=target.IsActive;
 end;
 wnd:=scene.UI.GetWindow; // modal state lives on the owning window

 if mode=sweShowModal then begin
  scene.shadowColor:=0;
  ClearFocus(wnd); // simulate mouse buttons release
  // Push handles order layering and stack insertion. It must run before the
  // zorder/order sync below, which reads the possibly bumped scene.UI.order.
  if not wnd.modal.Push(scene.UI) then begin
   Log.Error('Modal stack overflow in TShowWindowEffect.Create for scene %s',[scene.name]);
   dontPlay:=true;
   duration:=1;
  end;
  if scene.zorder<scene.UI.order then scene.zorder:=scene.ui.order
   else scene.UI.order:=scene.zorder;
  Log.Msg('ModalStack: %s',[wnd.modal.Info]);
 end;
 // scene is being closed
 if (mode=sweHide) then begin
  if scene.UI.HasFocus then ClearFocus(wnd);
  scene.activated:=false;
  wnd.modal.Pop(scene.UI); // remove from the modal stack, reactivate previous (if any)
  Log.Msg('ModalStack: %s',[wnd.modal.Info]);
 end;

 eff:=effect;
 if activates then target.onShow; // active, shown and on the modal stack
 if duration=0 then onDone; // Immediate action

 finally
  wnd.UnlockState;
 end;
 except
  on e:exception do Log.Force('Failed to create SWE effect: '+ExceptionMsg(e));
 end;
end;

function GetModeName(m:TShowMode):string;
begin
 case m of
  sweShow:result:='Show';
  sweHide:result:='Hide';
  sweShowModal:result:='ShowModal';
 end;
end;

procedure TShowWindowEffect.Initialize;
begin
 Signal('UI\onEffect\'+GetModeName(mode)+'\'+(target as TUIScene).name);
 initialized:=true;
end;

// Crop the owner's projection, keeping the global pixel grid even when the
// window starts between two pixels. A resize can change both scale and layout.
procedure TShowWindowEffect.UpdateBuffer(wnd:TWindow);
var
 r:TRect;
 bw,bh:integer;
begin
 r:=TUIScene(target).GetArea;
 x:=r.Left;
 y:=r.Top;
 w:=r.Width;
 h:=r.Height;
 if (w<=0) or (h<=0) then raise EError.Create('WndEffect: empty window area');
 viewW:=Max(1,wnd.surface.renderSize.cx);
 viewH:=Max(1,wnd.surface.renderSize.cy);
 repeat
  capture.Left:=DivFloor(int64(x)*viewW,wnd.canvasWidth);
  capture.Top:=DivFloor(int64(y)*viewH,wnd.canvasHeight);
  capture.Right:=-DivFloor(-int64(r.Right)*viewW,wnd.canvasWidth);
  capture.Bottom:=-DivFloor(-int64(r.Bottom)*viewH,wnd.canvasHeight);
  bw:=capture.Width;
  bh:=capture.Height;
  if (windowEffectMaxPixels<=0) or (int64(bw)*bh<=windowEffectMaxPixels) then break;
  if (viewW=1) and (viewH=1) then raise EError.Create('WndEffect: texture budget too small');
  viewW:=Max(1,viewW div 2);
  viewH:=Max(1,viewH div 2);
 until false;
 if (buffer=nil) or (buffer.width<>bw) or (buffer.height<>bh) then begin
  if buffer<>nil then FreeImage(buffer);
  Log.Msg('WndEffect: allocating %d x %d buffer',[bw,bh]);
  buffer:=AllocImage(bw,bh,pfRenderTargetAlpha,aiRenderTarget+aiTexture+aiClampUV,'_WndEffect');
  if buffer=nil then raise EError.Create('WndEffect: buffer not allocated!');
 end;
 // Only sample the exact canvas bounds. Stretching the rounded buffer back
 // over the area would resample even a stationary fade.
 u1:=buffer.u1+(int64(x)*viewW/wnd.canvasWidth-capture.Left)*2*buffer.stepU;
 v1:=buffer.v1+(int64(y)*viewH/wnd.canvasHeight-capture.Top)*2*buffer.stepV;
 u2:=buffer.u1+(int64(r.Right)*viewW/wnd.canvasWidth-capture.Left)*2*buffer.stepU;
 v2:=buffer.v1+(int64(r.Bottom)*viewH/wnd.canvasHeight-capture.Top)*2*buffer.stepV;
end;

// All animations use the same cropped UVs, including those with subpixel motion.
procedure TShowWindowEffect.DrawBuffer(x1,y1,x2,y2:single;color:cardinal;visibleHeight:single);
begin
 DrawEffectQuad(buffer,x1,y1,x2,y2,u1,v1,u2,v1+(v2-v1)*visibleHeight,color,color);
end;

// Finish the show/hide and restore the scene shadow (once)
procedure TShowWindowEffect.RestoreScene;
begin
 if restored then exit;
 restored:=true;
 if not done then onDone;
 if target<>nil then target.shadowColor:=shadow;
end;

// The scene state is handed back at once: the new effect starts from it even if
// this object lives until its DrawScene returns
procedure TShowWindowEffect.Replace;
begin
 RestoreScene;
 inherited;
end;

destructor TShowWindowEffect.Destroy;
begin
 try
  RestoreScene;
  if initialized and (buffer<>nil) then FreeImage(buffer);
  inherited;
 except
  on e:exception do Log.Force('Failed to delete SWE effect: '+ExceptionMsg(e));
 end;
end;

// An integer edge can land on a pixel center only if the reduced scale
// has an even denominator. Only common powers of two matter.
function HasHalfPixelEdges(pixels,units:integer):boolean;
begin
 while not odd(units) and not odd(pixels) do begin
  units:=units div 2;
  pixels:=pixels div 2;
 end;
 result:=not odd(units);
end;

procedure TShowWindowEffect.DrawScene;
var
 stage:integer;
 col:cardinal;
 cx,cy,dx,dy:integer;
 scaleX,scaleY,centerX,centerY:double;
 t,offset,inset:single;
 oldTranspBgnd,backbuffer:boolean;
 proj:TMat4d;
 wnd:TWindow;
begin
 if DontPlay then begin
  onDone;
  StartPending;
  exit;
 end;
 if not initialized then Initialize;
 try
  wnd:=OwnerWindow(target);
  UpdateBuffer(wnd);
  backbuffer:=gfx.transform.ProjMatrix[1,1]<0;
  gfx.BeginPaint(buffer);
  try
   gfx.target.Viewport(-capture.Left,-capture.Top,viewW,viewH,
     wnd.canvasWidth,wnd.canvasHeight);
   // Backbuffer Y runs opposite to texture Y. At half-pixel edges, move the
   // projection by 1/256 pixel so both targets pick the same row.
   if backbuffer and HasHalfPixelEdges(viewH,wnd.canvasHeight) then begin
    proj:=gfx.transform.ProjMatrix;
    proj[3,1]:=proj[3,1]+2/(256*viewH);
    gfx.transform.SetProjection(proj);
   end;
   // Keep this diagnostic clear opaque. Clearing to transparent hides incorrect alpha
   // blending in the scene. Visible violet means the background missed pixels or blended
   // with the buffer. Fix the scene via TUIScene.BackgroundRenderBegin/End.
   gfx.target.Clear($FFAA00FF,-1,-1);
   target.Process;
   oldTranspBgnd:=transpBgnd;
   transpBgnd:=true;
   try
    target.Render;
   finally
    transpBgnd:=oldTranspBgnd;
   end;
  finally
   gfx.EndPaint;
  end;
 except
  on e:exception do begin
   dontPlay:=true;
   Log.Force('Error: SWE:D '+ExceptionMsg(e));
   exit;
  end;
 end;
 if replaced then exit; // a new effect took the scene from inside Process/Render

 stage:=round(255*timer/duration);
 if stage<0 then stage:=0;
 if stage>255 then begin
  stage:=255;
  onDone;
 end;
 try
 if mode=sweHide then stage:=255-stage;
 if shadow<>0 then
  target.shadowColor:=Color.Mix(shadow and $FFFFFF,shadow,stage);

 try
 if (stage=0) or (stage=255) then begin
  if stage=255 then DrawBuffer(x,y,x+w,y+h,$FF808080);
  exit;
 end;
 if eff in [weLift..weReveal] then begin
  t:=SmoothStep(stage/255);
  col:=Opacity(t);
  case eff of
   weLift,weDrop:begin
    offset:=Min(32.0,h*0.15)*(1-t);
    if eff=weDrop then offset:=-offset;
    DrawBuffer(x,y+offset,x+w,y+h+offset,col);
   end;
   weGlide:begin
    offset:=Min(48.0,w*0.16)*(1-t);
    DrawBuffer(x+offset,y,x+w+offset,y+h,col);
   end;
   weFocus:begin
    inset:=0.035*(1-t);
    DrawBuffer(x+w*inset,y+h*inset,x+w-w*inset,y+h-h*inset,col);
   end;
   weReveal:begin
    // Uncover the contents from the top without stretching the text.
    DrawBuffer(x,y,x+w,y+h*t,Opacity(Min(1.0,3*t)),t);
   end;
  end;
 end;
 if eff=weFade then begin
  // Opacity change effect
  col:=cardinal(stage) shl 24+$808080;
  DrawBuffer(x,y,x+w,y+h,col);
 end;
 if eff=weTV then begin
  // "TV" effect
//  col:=round(300-10000/(stage+34));
  col:=stage;
  if col>255 then col:=255;
  col:=col shl 24+$808080;
  cx:=x+w div 2; cy:=y+h div 2;
  dx:=round(w*sqrt(sin(pi*stage/512))/2);
  dy:=round((h-4)*(1-sqrt(cos(pi*stage/510)))/2)+2;
  DrawBuffer(cx-dx,cy-dy,cx+dx,cy+dy,col);
 end;
 if eff=weReverseTV then begin
  // reverse TV (turning off)
  stage:=255-stage;
  col:=round(stage*0.9);
  col:=Color.Add($FF808080,col+col shl 8+col shl 16);
  col:=Color.Sub(col,Clamp(stage*2-250,0,255) shl 24);
  cx:=x+w div 2; cy:=y+h div 2;
  dy:=round(h*exp(-stage/70)/2);
  dx:=round(w/2+exp(2+stage/60)-7);
  DrawBuffer(cx-dx,cy-dy,cx+dx,cy+dy,col);
 end;
 if eff in [weFromBottom,weSoftBottom] then begin
  // appear from the bottom
  col:=Clamp(round(stage*1.2),0,255) shl 24+$808080;
//  dy:=round(h*spline(stage/256,0,1.2,1,0,0.6));
  dy:=round(h*spline(stage/256,0,0,1,0,0.7));
  cy:=round(36-sqr(stage-160)/256);
  if eff>=weSoftBottom then cy:=round((36-sqr(stage-160)/256)/3);
  DrawBuffer(x,y+h-dy-cy,x+w,y+h-cy,col);
 end;
 if eff in [weFromTop,weSoftTop] then begin
  // appear from the top
  col:=Clamp(round(stage*1.2),0,255) shl 24+$808080;
  dy:=round(h*spline(stage/256,0,0,1,0,0.7));
  cy:=round(36-sqr(stage-160)/256);
  if eff>=weSoftBottom then cy:=round((36-sqr(stage-160)/256)/3);
  DrawBuffer(x,y+cy,x+w,y+cy+dy,col);
 end;
 if eff in [weFromLeft,weSoftLeft] then begin
  // appear from the left
  col:=Clamp(round(stage*1.2),0,255) shl 24+$808080;
  dx:=round(w*spline(stage/256,0,0,1,0,0.7));
  cx:=round(36-sqr(stage-160)/256);
  if eff>=weSoftBottom then cx:=round((36-sqr(stage-160)/256)/3);
  DrawBuffer(x+cx,y,x+cx+dx,y+h,col);
 end;
 if eff in [weFromRight,weSoftRight] then begin
  // appear from the right
  col:=Clamp(round(stage*1.2),0,255) shl 24+$808080;
  dx:=round(w*spline(stage/256,0,0,1,0,0.7));
  cx:=round(36-sqr(stage-160)/256);
  if eff>=weSoftBottom then cx:=round((36-sqr(stage-160)/256)/3);
  DrawBuffer(x-cx+w-dx,y,x+w-cx,y+h,col);
 end;
 if eff=weScale then begin
  // Scaling effect (not quite linear)
  col:=stage;
  if col>255 then col:=255;
  col:=col shl 24+$808080;
  centerX:=x+w/2; centerY:=y+h/2;
  scaleX:=Spline(stage/255,0.6,0.3,1,0,0.5);
  scaleY:=scaleX;
  DrawBuffer(centerX-scaleX*w/2,centerY-scaleY*h/2,
    centerX+scaleX*w/2,centerY+scaleY*h/2,col);
 end;
 if eff=weStretch then begin
  // Scaling effect (not quite linear)
  col:=stage;
  if col>255 then col:=255;
  col:=col shl 24+$808080;
  centerX:=x+w/2; centerY:=y+h/2;
  scaleX:=Spline(stage/255,0.6,0.3,1,0.05,0.5);
  scaleY:=Spline(stage/255,0.3,0.4,1,0.05,0.5);
  DrawBuffer(centerX-scaleX*w/2,centerY-scaleY*h/2,
    centerX+scaleX*w/2,centerY+scaleY*h/2,col);
 end;

 except
  on e:exception do Log.Force('WndEff error: '+ExceptionMsg(e));
 end;
 finally
  if done then StartPending; // after the last frame of the hide: the new effect takes the scene
 end;
end;

// The hide is over: the show requested while it played starts now. Only when the hide ends
// by itself: an effect that replaces it takes the scene instead
procedure TShowWindowEffect.StartPending;
begin
 if not pending then exit;
 pending:=false;
 Log.Msg('SWE: %s is hidden, the requested show starts',[target.name]);
 TShowWindowEffect.Create(target as TUIScene,pendingDuration,pendingMode,pendingEffect);
end;

procedure TShowWindowEffect.DoFinish;
begin
 onDone;
 StartPending;
end;

procedure TShowWindowEffect.onDone;
var
 needStatus:TSceneStatus;
begin
 needStatus:=savedSceneStatus;
 if needStatus=TSceneStatus.ssActive then needStatus:=TSceneStatus.ssFrozen;
 if (mode=sweHide) and (target.status<>needStatus) then target.SetStatus(needStatus);
 done:=true;
end;

{$IFDEF OPENGL}
const
 {$I glsl_preamble.inc}
 // version for GLPainter2
 vBlurShader2=
  GLSL_VERTEX_HEADER+
  'layout (location=0) in vec3 aPosition;    '#13#10+
  'layout (location=1) in vec4 color;      '#13#10+
  'layout (location=2) in vec2 texCoord; '#13#10+
  'uniform float yFactor; '#13#10+
  'out vec2 vTexcoord;'#13#10+
  ''#13#10+
  'void main(void) '#13#10+
  '{ '#13#10+
  '  vTexcoord = vec2(0.5+aPosition.x/200,0.5+aPosition.y*yFactor/200);    '#13#10+
  '  gl_Position = vec4(0.01 * aPosition, 1.0);   '#13#10+
  '}';

 fBlurShader2=
  GLSL_FRAGMENT_HEADER+
  // texN is bound to texture stage N by the engine
  'uniform sampler2D tex0; '#13#10+
  'uniform sampler2D tex1; '#13#10+
  'uniform float offsetX; '#13#10+
  'uniform float offsetY; '#13#10+
  'uniform float v1; '#13#10+
  'uniform float v2; '#13#10+
  'uniform vec4 colorAdd; '#13#10+
  'uniform vec4 colorMult; '#13#10+
  'in vec2 vTexcoord;'#13#10+
  'out vec4 fragColor;'#13#10+
  'void main(void)   '#13#10+
  '{   '#13#10+
  '   vec4 value = v1 * texture(tex0, vTexcoord);  '#13#10+
  '   value += v2 * texture(tex1, vTexcoord+vec2(offsetX,offsetY));  '#13#10+
  '   value += v2 * texture(tex1, vTexcoord+vec2(-offsetX,offsetY));  '#13#10+
  '   value += v2 * texture(tex1, vTexcoord+vec2(offsetX,-offsetY));  '#13#10+
  '   value += v2 * texture(tex1, vTexcoord+vec2(-offsetX,-offsetY));  '#13#10+
  '   fragColor = colorAdd + value*colorMult;  '#13#10+
  '}';

const
 BLUR_RADIUS = 1.5; // sample offset in pixels at 96 DPI and full strength 1.0

destructor TBlurEffect.Destroy;
var
 i:integer;
begin
 blurShader.Free;
 inherited;
 FreeImage(buffer);
 for i:=low(levels) to high(levels) do
  if levels[i]<>nil then FreeImage(levels[i]);
end;

constructor TBlurEffect.Create(scene: TGameScene; strength: single;time:integer;colorAdd,colorMult:cardinal);
begin
 if scene.effect<>nil then begin
  Log.Warn('WARN! BlurEff skipped - scene already has effect: '+scene.name);
  exit;
 end;
 Log.Msg('BlurEff for '+scene.name);
 initialized:=false;

 power.Init(0);
 power.Animate(1.0,time,spline0);
 factor:=strength;
 dontPlay:=disableEffects;
 mainColorAdd:=colorAdd;
 mainColorMult:=colorMult;
 inherited Create(scene,1000000);
end;

procedure TBlurEffect.UpdateBuffers;
var
 wnd:TWindow;
 offset:single;
 i:integer;
begin
 wnd:=OwnerWindow(target);
 EnsureSceneBuffer(buffer,wnd,aiRenderTarget+aiClampUV,'BlurBuf');
 // The samples of the last level must stay about a texel apart, or their bilinear footprints
 // don't overlap and the blur turns into shifted copies. A larger radius (strength, DPI) needs
 // a smaller level; the level is chosen for the full strength so it doesn't switch while
 // the effect fades in. The texel of level N spans 2^N render pixels.
 offset:=BLUR_RADIUS*sqrt(factor)*wnd.canvasDPI/96*
   wnd.surface.renderSize.cx/Max(1,wnd.canvasWidth); // in render pixels
 numLevels:=1;
 while (numLevels<high(levels)) and ((2 shl numLevels)<=offset*sqrt(2.0)) do inc(numLevels);
 for i:=low(levels) to high(levels) do
  if i<=numLevels then
   EnsureSceneBuffer(levels[i],wnd,aiRenderTarget+aiClampUV,'BlurLevel'+Conv.ToStr(i),1 shl i)
  else
  if levels[i]<>nil then FreeImage(levels[i]);
end;

procedure TBlurEffect.Downsample;
var
 i:integer;
 src,dst:TTexture;
begin
 src:=buffer;
 for i:=1 to numLevels do begin
  // each texel of dst gets the average of 2x2 texels of src
  dst:=levels[i];
  gfx.BeginPaint(dst);
  try
   gfx.target.BlendMode(blMove);
   draw.TexturedRect(0,0,dst.width-1,dst.height-1,src,0,0,1,0,1,1,$FF808080);
  finally
   gfx.target.BlendMode(blAlpha);
   gfx.EndPaint;
  end;
  src:=dst;
 end;
end;

procedure TBlurEffect.Initialize;
var
 vsh,fsh,attrib:string;
begin
 try
 if blurShader=nil then begin
  vsh:=vBlurShader2;
  fsh:=fBlurShader2;
  attrib:='aPosition,aColor,aTexcoord';
  blurShader:=gfx.shader.Build(vsh,fsh,attrib);
  if blurShader=nil then begin
   dontPlay:=true; exit;
  end;
 end;

 UpdateBuffers;
 initialized:=true;
 except
  on e:exception do begin
   dontPlay:=true;
   Log.Error('Error in BlurEff init: '+ExceptionMsg(e));
  end;
 end;
end;

procedure TBlurEffect.DrawScene;
var
 u,v,phase:single;
 i:integer;
 wnd:TWindow;
 cb:array[0..3] of byte;
 cf:TQuat;
begin
 try
  if not initialized then Initialize;
  if dontPlay or ((power.value=0) and (power.finalValue=0)) then begin
   done:=true;
   target.Render;
   exit;
  end;
  // Render source scene
  UpdateBuffers;
  BeginSceneBuffer(buffer,OwnerWindow(target));
  try
   target.Render;
  finally
   gfx.EndPaint;
  end;

  Downsample;

  shader.UseCustom(blurShader);
  shader.UseTexture(buffer,0);
  shader.UseTexture(levels[numLevels],1);
  phase:=power.Value;
  v:=sqrt(phase*factor);

  // the radius grows with the DPI: canvas units carry it
  wnd:=OwnerWindow(target);
  u:=BLUR_RADIUS*v*wnd.canvasDPI/96;
  blurShader.SetUniform('offsetX',u/wnd.canvasWidth);
  blurShader.SetUniform('offsetY',u/wnd.canvasHeight);
  blurShader.SetUniform('v1',2/6);
  blurShader.SetUniform('v2',1/6);
  // Since we don't use engine's transformation, we should manually flip Y-coordinate when needed
  blurShader.SetUniform('yFactor',IfThen(gfx.transform.ProjMatrix[1,1]>0,1.0,-1.0));

  v:=phase;
  move(mainColorAdd,cb,4);
  cf.Init(cb[2]*v/255,cb[1]*v/255,cb[0]*v/255,0);
  blurShader.SetUniform('colorAdd',cf);

  move(mainColorMult,cb,4);
  for i:=0 to 2 do cf.v[i]:=(1-v)+cb[i]*v*2/255;
  cf.v[3]:=1.0;
  blurShader.SetUniform('colorMult',cf);

  u:=200*(1/buffer.width);
  v:=200*(1/buffer.height);
  draw.Scaled(-100-u,-100-v,100+u,100+v,buffer);

  shader.Reset;

  //draw.FillRect(0,0,1000,500,$FF009000);

 except
  on e:exception do begin
   Log.Force('Error in BlurEff: '+ExceptionMsg(e));
   dontPlay:=true;
  end;
 end;
end;

procedure TBlurEffect.Remove(time: Integer);
begin
 if not done then power.Animate(0,time,spline2);
end;
{$ENDIF}

{ TSceneSwitcher }

procedure TBaseSceneSwitcher.HideWindowScene(name:string8);
 begin
  TShowWindowEffect.Create(game.GetScene(name) as TUIScene,250,sweHide,weFade);
 end;

procedure TBaseSceneSwitcher.ShowWindowScene(name:string8;modal:boolean=true);
 var
  mode:TShowMode;
 begin
  if modal then mode:=sweShowModal
   else mode:=sweShow;
  TShowWindowEffect.Create(game.GetScene(name) as TUIScene,250,mode,weFade);
 end;

procedure TBaseSceneSwitcher.SwitchToScene(name:string8);
 begin
  TTransitionEffect.Create(game.GetScene(name),250);
 end;


initialization
 TSceneSwitcher.defaultSwitcher:=TBaseSceneSwitcher.Create;
end.
