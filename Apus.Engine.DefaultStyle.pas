// Default UI style (0) inspired by CSS
//
// Copyright (C) 2022 Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit Apus.Engine.DefaultStyle;
interface
uses Apus.Core, Apus.Engine.Types, Apus.Engine.API, Apus.Engine.UI, Apus.Engine.UITypes;
 type
  // Outer-shadow description stored in TStyleBox.shadow and drawn by DrawStyleBox
  // when its Shadow layer is selected. ResolveStyleBox fills it from 'box-shadow';
  // a custom drawer may adjust it on the resolved box before drawing. Distances
  // are already in screen pixels.
  TBoxShadow=record
   color:cardinal;           // 0 - none
   dx,dy,blur,spread:single; // pixels
  end;
  // Rendering stage selected through DrawStyleBox's layers argument: Shadow is
  // the outer box shadow, Background includes fills/shading/images, and Border is
  // the outline. Select stages to compose a styled box with custom content.
  {$SCOPEDENUMS ON}
  TStyleBoxLayer=(Shadow,Background,Border);
  {$SCOPEDENUMS OFF}
  // Layer mask accepted by DrawStyleBox, e.g. [TStyleBoxLayer.Shadow]. Draw the
  // shadow/background first, add custom content, then draw the border above it.
  // Omitting the layers argument draws all stages in one call.
  TStyleBoxLayers=set of TStyleBoxLayer;

  // One background-image layer in TStyleBox.images[0..imageCount-1]. ResolveStyleBox
  // supplies the base image and any state cross-fades; DrawStyleBox consumes them
  // in its Background layer. Custom drawers may inspect or replace these entries.
  // The record borrows tex: copying it does not acquire ownership, and textures
  // supplied by the resolver must not be freed through this record.
  TBoxImage=record
   tex:TTexture;
   tint:cardinal;
   weight:single; // cross-fade weight (alpha multiplier)
  end;

  // Per-draw box description returned by either ResolveStyleBox overload for a
  // custom element or named-part drawer. Resolve after updating element geometry
  // and visual state, optionally adjust this value, then pass it to DrawStyleBox.
  // ContentRect gives content bounds that reserve the widest border across states;
  // use DrawElementBox when resolving, drawing and obtaining those bounds is enough.
  // Colors/fills reflect current state weights; geometry is already in screen
  // pixels. Texture references are borrowed and must stay valid through drawing.
  TStyleBox=record
   rect:TRect;              // screen bounds; Right and Bottom are exclusive
   scale:single;            // globalScale of the element
   radii:TCornerRadii;
   borderWidth:single;
   reserve:single;          // the widest border over the base and all state blocks
   fill,border,shade:TBlendedFill; // 'fill', 'border-color', 'fill-shade' (over the fill)
   shadow:TBoxShadow;       // 'box-shadow'
   outerBorder:boolean;     // the border lies outside rect (list boxes)
   // 'background-image' layers: the base and state cross-fades; 'background-size: stretch',
   // 'background-position: top-left', 'background-offset-x/y'
   images:array[0..3] of TBoxImage;
   imageCount:integer;
   imageStretch,imageTopLeft:boolean;
   imageOfs:TVec2;
   moveBlend:boolean;       // the shape is not empty: copy over a transparent target (blMove)
   function IsEmpty:boolean;   // nothing to draw (the shadow aside)
   function ContentRect:TRect; // rect deflated by reserve: does not move on hover/focus
  end;

 // The box of an element: base values blended toward its states (call after UpdateVisualState,
 // which DrawUIElement does). The style only: the default drawer adds the look of a plain
 // button (a default fill, a shade, derived state colors), this does not
 procedure ResolveStyleBox(element:TUIElement; out box:TStyleBox); overload;
 // The box of a part ('header { ... }') in rect, with the part states given by the drawer;
 // keys come from the part block (no background images yet)
 procedure ResolveStyleBox(element:TUIElement; const part:String8; const rect:TRect;
   const weights:TElementStateWeights; out box:TStyleBox); overload;
 // Draw a resolved box: the shadow, the background (fill, shade, images), the border
 procedure DrawStyleBox(const box:TStyleBox;
   layers:TStyleBoxLayers=[TStyleBoxLayer.Shadow..TStyleBoxLayer.Border]);
 // Resolve and draw the box with the inner block; returns the content rect. One call for a
 // simple drawer
 function DrawElementBox(element:TUIElement):TRect;

 type
  // Result of ResolveEmboss, exposed so custom UI drawers can share the default
  // disabled appearance of captions, checkbox marks and other content.
  // A transient value describing the fully disabled appearance: draw the offset
  // highlight first, then the main content. The caller handles state transitions
  // and explicit style overrides. Highlight offsets are screen pixels.
  TUIEmbossStyle=record
   color,highlightColor:cardinal;
   highlightX,highlightY:single;
   dimRGB:boolean; // light content keeps its coverage when darkened
  end;

  // Per-draw caption description returned by ResolveUITextStyle so custom drawers
  // can reuse the default typography, text effects and state transitions. Resolve
  // after updating the element's visual state, optionally adjust font/color/align,
  // then pass this value and a screen-space text anchor/baseline to WriteUIText.
  // Offsets are already in screen pixels; the font handle is borrowed. Re-resolve
  // when style, state or UI scale changes.
  TUITextStyle=record
   font:TFontHandle;
   color:cardinal;
   align:TTextAlignment;
   options:cardinal;
   shadowColor:cardinal;
   shadowX,shadowY:single;
   ofsX,ofsY:single; // screen pixels
   hover,pressed,disabled:single; // transition progress
   disabledEmboss:boolean;
   emboss:TUIEmbossStyle; // derived from content color before disabled dimming
  end;

 // Compute fully disabled emboss parameters from the original content color.
 // surfaceColor is an optional known opaque solid background (0 = unknown).
 // Use ResolveUITextStyle when element styles and state transitions are also needed.
 function ResolveEmboss(baseColor:cardinal;surfaceColor:cardinal=0):TUIEmbossStyle;

 // Retain the standard skin/focus/transitions while optionally replacing caption.
 procedure DrawDefaultUI(element:TUIElement;drawButtonCaption:boolean=true);
 // Build TUITextStyle for a custom caption drawer from the element's current
 // styles/state weights and the caller's defaults. UpdateVisualState first
 // (the normal DrawUIElement path does this before calling the drawer).
 function ResolveUITextStyle(element:TUIElement;defColor:cardinal;
   defAlign:TTextAlignment=taLeft;defOptions:cardinal=0;
   defHoverColor:cardinal=0;defDisabledColor:cardinal=0;defPressOfsY:single=0):TUITextStyle;
 // Resolve a button or label caption with the standard drawer's palette and alignment.
 function ResolveStockCaptionStyle(element:TUIElement):TUITextStyle;
 // Draw a resolved TUITextStyle, including its offsets and shadow. x is the
 // alignment anchor and y the baseline in screen pixels; targetWidth controls
 // text layout, for example justification. The caller supplies any clipping.
 procedure WriteUIText(const style:TUITextStyle;x,y:single;const text:String8;targetWidth:integer=0);

 var
  defaultBtnColor:cardinal=$FFB0A0C0;

implementation
 uses Apus.Images, SysUtils, Types, Apus.Tweenings,
    Apus.Colors, Apus.EventMan, Apus.Geom2D,
    Apus.Engine.UIWidgets, Apus.Engine.UIMenu, Apus.Engine.UITable, Apus.Engine.Actions,
    Apus.Engine.UIRender,
    Apus.Engine.Style, // ParseStyleColor/Number for compound values (text-shadow)
    Apus.Lib, Apus.Utils, Apus.Strings, Apus.Threads;

 var
  hintImage,tickImage:TTexture;
  //imgHash:TObjectMap;  // hash of loaded images: filename -> TTexture
  // shared by the render threads of all windows: guarded by imageLock (a leaf lock,
  // images are loaded outside it)
  imageLock:TLock;
  unsupportedImageSources:Strings8; // already reported to the log
  fillImageSrc:Strings8; // url() images of fills (ResolveFillImage)
  fillImageTex:array of TTexture;

 threadvar
  blendModeChanged:boolean; // per render thread: windows draw in their own threads

 type
  // Drawer memo of an element (state transitions are in element.visualState)
  TContext=class
   skinned:boolean; // set by the box path: a background-image was drawn this frame
   destructor Destroy; override;
   // Resolve a 'background-image' value to a texture. 'file:' textures are loaded once
   // and memoized (the context holds one reference each); 'tex:' ones are looked up
   // every call and never owned (the creator of a named texture keeps it alive)
   function GetImage(const src:String8):TTexture;
  private
   imgSrc:array of String8;  // memo: source string -> texture (small, linear)
   imgTex:array of TTexture; // one reference per entry, released in the destructor
  end;

 function PrepareContext(element:TUIElement):TContext;
  begin
   if element.styleContext<>nil then begin
    if element.styleContext is TContext then exit(TContext(element.styleContext));
    element.StyleContext.Free;
   end;
   result:=TContext.Create;
   element.styleContext:=result;
  end;

 procedure SetProperBlendMode(element:TUIElement);
  begin
   if transpBgnd and (element.shape<>TUIShape.shapeEmpty) then begin
    gfx.target.BlendMode(blMove);
    blendModeChanged:=true;
   end;
  end;

 procedure RestoreBlendMode;
  begin
   if blendModeChanged then begin
    gfx.target.BlendMode(blAlpha);
    blendModeChanged:=false;
   end;
  end;

 // styleinfo="00000000 11111111 22222222 33333333" - list of colors (hex)
{ function GetStyleColor(control:TUIElement;index:integer=0):cardinal;
  var
   i,v:integer;
  begin
   result:=0;
   for i:=1 to length(control.styleinfo) do begin
    if control.styleinfo[i]<'0' then begin
     dec(index);
     if index<0 then exit;
     continue;
    end;
    if index=0 then begin
     v:=(ord(control.styleinfo[i]) and $1F)-$10;
     if v<0 then inc(v,25);
     result:=result shl 4+v;
    end;
   end;
  end;}


 // Light content must cover the bright copy underneath instead of letting it shine
 // through the body of each stroke. Dark content keeps the accepted fading behavior.
 function DimEmbossColor(baseColor:cardinal;lightContent:boolean):cardinal;
  const DIM_FACTOR:single=0.45;
  begin
   if lightContent then result:=Color.ScaleRGB(baseColor,DIM_FACTOR)
    else result:=Color.Scale(baseColor,DIM_FACTOR);
  end;

 function ResolveEmboss(baseColor:cardinal;surfaceColor:cardinal):TUIEmbossStyle;
  var brightness,strength,alpha:single;
  function SmoothStep(value,lowValue,highValue:single):single;
   begin
    result:=Clamp((value-lowValue)/(highValue-lowValue),0,1);
    result:=result*result*(3-2*result);
   end;
  begin
   brightness:=Color.Lightness(baseColor)/255;
   alpha:=0.18+0.17*SmoothStep(brightness,0.25,0.75);
   // On a light surface the white rim needs more contrast, even for dark text.
   if surfaceColor shr 24=$FF then begin
    strength:=SmoothStep(Color.Lightness(surfaceColor)/255,0.65,0.85);
    alpha:=Lerp(alpha,0.95,strength);
   end;
   result.dimRGB:=brightness>=0.5;
   result.color:=DimEmbossColor(baseColor,result.dimRGB);
   if result.dimRGB then
    // Keep the rim visibly lighter than the gray strokes without a near-white highlight.
    result.highlightColor:=Color.Brighten(result.color,48)
   else
    result.highlightColor:=Color.Scale($FFFFFFFF,alpha*(baseColor shr 24)/255);
   result.highlightX:=1; result.highlightY:=1;
  end;

 // A button with the standard look: the default box, the procedural chrome, the pressed content
 // offset. Button classes with their own look (checkbox, combo, menu lines and headings) set
 // the class default 'proceduralButtonChrome' to false and are drawn by their own branch
 function IsStandardButton(element:TUIElement):boolean;
  begin
   result:=(element is TUIButton) and element.GetClassAttribute('defaultProceduralButtonChrome',false);
  end;

 function ThemeColor(const token:String8;fallback:cardinal):cardinal;
  var value:String8;
  begin
   value:=ExpandToken(GetToken(token));
   if value='' then exit(fallback);
   result:=ParseStyleColor(value);
  end;

 // Resolve only a known solid surface. Images, gradients, shades and translucent
 // layers keep the content-color fallback rather than guessing their displayed color.
 function EmbossSurfaceColor(element:TUIElement):cardinal;
  var
   fill,shade:TBlendedFill;
   image:String8;
   plainButton:boolean;
  begin
   result:=0;
   while element<>nil do begin
    image:=element.GetStyleValue('background-image');
    if (image<>'') and not SameText(image,'none') then exit;
    plainButton:=element.GetClassAttribute('defaultProceduralButtonChrome',false);
    // The procedural button skin includes a default fill and gradient shade.
    if plainButton and ((element.GetStyleValue('fill')='') or
      (element.GetStyleValue('fill-shade')='')) then exit;
    shade:=element.GetBlendedStyleFill('fill-shade',TFill.None);
    if not shade.IsEmpty then exit;
    fill:=element.GetBlendedStyleFill('fill',TFill.None);
    if not fill.IsSingle then exit;
    case fill.fill.kind of
     fkNone:;
     fkSolid:begin
      if fill.fill.stops[0].color shr 24=$FF then exit(fill.fill.stops[0].color);
      if fill.fill.stops[0].color shr 24<>0 then exit;
     end;
     else exit;
    end;
    element:=element.parent;
   end;
  end;

 type
  // Content (text) style of an element, resolved for its current state.
  // Offsets are screen pixels (logical style units multiplied by globalScale).
  TTextStyle=TUITextStyle;

 // Resolve the content keys for the element's current state: font, color, text-align,
 // text-decoration, text-shadow, text-offset-x/y. Colors and offsets are tweened through
 // the state values (like the box path); align, decoration and shadow switch instantly.
 // defHoverColor/defDisabledColor - drawer defaults for those states (0 = keep the base
 // color); defPressOfsY - default caption shift while pressed (data can override it).
 function ResolveTextStyle(element:TUIElement;context:TContext;defColor:cardinal;
    defAlign:TTextAlignment=taLeft;defOptions:cardinal=0;
    defHoverColor:cardinal=0;defDisabledColor:cardinal=0;defPressOfsY:single=0):TTextStyle;
  var
   scale,cv:single;
   surfaceColor:cardinal;
   st:String8;
   parts:Strings8;
   i,n:integer;
  procedure BlendColor(const state:String8;v:single;defC:cardinal);
   begin
    if v<=0 then exit;
    if defC=0 then defC:=result.color;
    result.color:=Color.Mix(result.color,element.GetStateStyleColor(state,'color',defC),v);
   end;
  procedure BlendOffset(const state:String8;v,defY:single);
   begin
    if v<=0 then exit;
    result.ofsX:=Lerp(result.ofsX,element.GetStateStyleNumber(state,'text-offset-x',result.ofsX),v);
    result.ofsY:=Lerp(result.ofsY,element.GetStateStyleNumber(state,'text-offset-y',result.ofsY+defY),v);
   end;
  begin
   scale:=element.globalScale;
   result.font:=element.StyleFont;
   result.hover:=element.StateWeight(TElementState.Hover);
   result.pressed:=element.StateWeight(TElementState.Pressed);
   result.disabled:=element.StateWeight(TElementState.Disabled);
   cv:=element.StateWeight(TElementState.Checked);
   result.options:=defOptions;
   result.shadowColor:=0;
   result.shadowX:=scale; result.shadowY:=scale;
   // Base values (states are blended in, so the base must ignore them)
   result.color:=element.GetBaseStyleColor('color',defColor);
   result.ofsX:=element.GetBaseStyleNumber('text-offset-x');
   result.ofsY:=element.GetBaseStyleNumber('text-offset-y');
   // priority order (TElementState); 'checked' looks pressed by default
   BlendColor('hover',result.hover,defHoverColor);
   BlendColor('checked',cv,0);
   BlendColor('selected',element.StateWeight(TElementState.Selected),0);
   BlendColor('pressed',result.pressed,0);
   st:=element.GetStyleValue('disabled-effect');
   if st='' then st:=element.GetClassAttribute('defaultDisabledEffect','');
   result.disabledEmboss:=SameText(st,'emboss');
   surfaceColor:=0;
   if result.disabledEmboss and (result.disabled>0) then surfaceColor:=EmbossSurfaceColor(element);
   result.emboss:=ResolveEmboss(result.color,surfaceColor);
   if result.disabledEmboss then begin
    result.shadowX:=1; result.shadowY:=1; // screen pixels for the generated relief
    defDisabledColor:=result.emboss.color;
    if result.disabled>0 then begin
     result.options:=result.options and not toWithShadow;
     result.shadowColor:=Color.Scale(result.emboss.highlightColor,result.disabled);
     result.shadowX:=result.emboss.highlightX;
     result.shadowY:=result.emboss.highlightY;
    end;
   end;
   BlendColor('disabled',result.disabled,defDisabledColor);
   BlendOffset('hover',result.hover,0);
   BlendOffset('checked',cv,defPressOfsY);
   BlendOffset('pressed',result.pressed,defPressOfsY);
   BlendOffset('disabled',result.disabled,0);
   // Alignment: the style overrides the drawer's default (e.g. TUILabel.align)
   result.align:=defAlign;
   st:=element.GetStyleValue('text-align');
   if st<>'' then
    if SameText(st,'left') then result.align:=taLeft else
    if SameText(st,'center') then result.align:=taCenter else
    if SameText(st,'right') then result.align:=taRight else
    if SameText(st,'justify') then result.align:=taJustify;
   // Decoration
   st:=element.GetStyleValue('text-decoration');
   if SameText(st,'underline') then result.options:=result.options or toUnderline else
   if SameText(st,'none') then result.options:=result.options and not toUnderline;
   // Shadow: '<color> [dx dy]' or 'none'; an explicit shadow replaces the built-in one
   st:=element.GetStyleValue('text-shadow');
   if st<>'' then begin
    result.options:=result.options and not toWithShadow;
    result.shadowColor:=0; // explicit 'none' also suppresses automatic emboss
    result.shadowX:=scale; result.shadowY:=scale;
    if not SameText(st,'none') then begin
     parts:=st.Split(' ');
     n:=0;
     for i:=0 to high(parts) do
      if parts[i].Trim<>'' then begin
       parts[n]:=parts[i].Trim; inc(n);
      end;
     if n>0 then result.shadowColor:=ParseStyleColor(ExpandToken(parts[0]));
     if n>=3 then begin
      result.shadowX:=ParseStyleNumber(parts[1])*scale;
      result.shadowY:=ParseStyleNumber(parts[2])*scale;
     end;
    end;
   end;
   result.ofsX:=result.ofsX*scale;
   result.ofsY:=result.ofsY*scale;
  end;

 // Anchor point matching ts.align inside a horizontal span (x2 = inclusive right edge)
 function AlignAnchor(const ts:TTextStyle;x1,x2:integer):single;
  begin
   case ts.align of
    taRight:result:=x2;
    taCenter:result:=(x1+x2)/2;
    else result:=x1;
   end;
  end;

 // Draw text with a resolved content style: offsets, shadow layer and options included.
 // x matches ts.align (left edge / center / right edge), y is the baseline.
 procedure WriteStyled(const ts:TTextStyle;x,y:single;const st:String32;targetWidth:integer=0); overload;
  begin
   x:=x+ts.ofsX; y:=y+ts.ofsY;
   if ts.shadowColor<>0 then
    txt.WriteW(ts.font,x+ts.shadowX,y+ts.shadowY,ts.shadowColor,st,ts.align,ts.options,targetWidth);
   txt.WriteW(ts.font,x,y,ts.color,st,ts.align,ts.options,targetWidth);
  end;

 procedure WriteStyled(const ts:TTextStyle;x,y:single;const st:String8;targetWidth:integer=0); overload;
  begin
   x:=x+ts.ofsX; y:=y+ts.ofsY;
   if ts.shadowColor<>0 then
    txt.Write(ts.font,x+ts.shadowX,y+ts.shadowY,ts.shadowColor,st,ts.align,ts.options,targetWidth);
   txt.Write(ts.font,x,y,ts.color,st,ts.align,ts.options,targetWidth);
  end;

 // Resolve an image reference used by style values and TUIImage.src:
 //   tex:<name>  - registered texture (TTexture.FindByName); weak reference: the
 //                 creator of the texture keeps it alive, nothing to free
 //   file:<name> - image file via LoadImage: the first user loads it, later users share
 //                 the same texture; the caller owns one reference (FreeImage when done)
 //   none or ''  - no image (e.g. to cancel an image set by a named style)
 // Returns nil if the reference can't be resolved (yet). An unsupported source is
 // reported to the log once per distinct value.
 function ResolveStyleImage(const src:String8):TTexture;
  var
   i:integer;
  begin
   result:=nil;
   if (src='') or SameText(src,'none') then exit;
   if src.StartsWith('tex:',true) then
    result:=TTexture(TTexture.FindByName(copy(src,5,200)))
   else
   if src.StartsWith('file:',true) then
    LoadImage(result,copy(src,6,200))
   else begin
    imageLock.Enter;
    try
     for i:=0 to high(unsupportedImageSources) do
      if unsupportedImageSources[i]=src then exit;
     i:=length(unsupportedImageSources);
     SetLength(unsupportedImageSources,i+1);
     unsupportedImageSources[i]:=src;
    finally
     imageLock.Leave;
    end;
    Log.Warn('Unsupported image source: '+src);
   end;
  end;

 // StyleImageResolver for 'url(...)' fills: textures are resolved once and kept for the
 // lifetime of the program (ramps are small and shared by many elements)
 function ResolveFillImage(const src:String8):TObject;
  var
   i,n:integer;
   tex:TTexture;
  begin
   imageLock.Enter;
   try
    for i:=0 to high(fillImageSrc) do
     if fillImageSrc[i]=src then exit(fillImageTex[i]);
   finally
    imageLock.Leave;
   end;
   tex:=ResolveStyleImage(src); // may load a file: not under the lock
   if tex=nil then exit(nil);
   imageLock.Enter;
   try
    // another thread may have resolved it meanwhile: keep the first one
    for i:=0 to high(fillImageSrc) do
     if fillImageSrc[i]=src then begin
      if src.StartsWith('file:',true) then FreeImage(tex); // our own reference
      exit(fillImageTex[i]);
     end;
    n:=length(fillImageSrc);
    SetLength(fillImageSrc,n+1);
    SetLength(fillImageTex,n+1);
    fillImageSrc[n]:=src;
    fillImageTex[n]:=tex;
    result:=tex;
   finally
    imageLock.Leave;
   end;
  end;

 procedure DrawUIElement(element:TUIElement;x1,y1,x2,y2:integer;context:TContext);
  var
   ts:TTextStyle;
  begin
   if (element.caption<>'') and (element.ClassType=TUIElement) then begin
    ts:=ResolveTextStyle(element,context,$FF808080,taCenter,toWithShadow);
    WriteStyled(ts,AlignAnchor(ts,x1,x2),(y1+y2)/2,Str32(element.caption));
   end;
  end;

 procedure BuildSimpleHint(hnt:TUIHint);
  var
   lines:Strings8;
   i,h,iWidth,iHeight,dw,lw:integer;
   font:TFontHandle;
   bodyColor,shadowColor:cardinal;
  begin
   font:=hnt.StyleFont;
   if font=0 then font:=defaultHintFont;
   if font=0 then font:=txt.GetFont('Default',7);
   with hnt do begin
    // line breaks: '~' or a literal '\n' sequence -> a real newline char.
    hnt.simpleText:=StringReplace(hnt.simpleText,'\n',#10,[rfReplaceAll]);
    hnt.simpleText:=StringReplace(hnt.simpleText,'~',#10,[rfReplaceAll]);
    lines:=hnt.simpleText.Split(#10);
    h:=round(txt.Height(font)*1.5);
    iHeight:=h*length(lines)+9;
    iWidth:=0;
    for i:=0 to high(lines) do begin
     lw:=txt.Measure(font,lines[i],toComplexText).Width; // SML-aware width via the real layout path
     if iWidth<lw then iWidth:=lw;
    end;
    dw:=txt.Width(font,'M');
    inc(iWidth,4+dw);
    if (hintImage=nil) or (hintImage.width<>iWidth) or (hintImage.height<>iHeight) then begin
     Log.Debug('[Re]alloc hint image');
     if HintImage<>nil then FreeImage(HintImage);
     hintImage:=AllocImage(iWidth,iHeight,pfRenderTargetAlpha,aiTexture+aiRenderTarget,'UI_HintImage');
     if hintImage=nil then
       raise EError.Create('Failed to alloc hint image!');
    end;
    size.Init(iWidth/globalScale,iHeight/globalScale);
    gfx.BeginPaint(hintImage);
    try
     gfx.target.Mask(true,true); // may potentially break drawing of the following elements
     gfx.target.Clear(0,-1,-1);
     draw.FillRect(0,0,iwidth-3,iheight-3,GetStyleColor('hint-fill',ThemeColor('surface-alt',$FFFFFFD0)));
     draw.Rect(0,0,iwidth-3,iheight-3,GetStyleColor('border-color',ThemeColor('control-border',clBlack)));
     // shadow
     shadowColor:=ThemeColor('shadow',$50000000);
     draw.Line(1,iHeight-2,iwidth-2,iheight-2,shadowColor);
     draw.Line(iwidth-2,iheight-2,iwidth-2,0.5,shadowColor);
     shadowColor:=Color.Scale(shadowColor,0.5);
     draw.Line(2,iHeight-1,iwidth-1,iheight-1,shadowColor);
     draw.Line(iwidth-1,iheight-2,iwidth-1,1.5,shadowColor);
     gfx.target.UnMask;
     // SML markup can override the text color for individual runs.
     bodyColor:=GetStyleColor('color',ThemeColor('text',$D0000000));
     for i:=0 to high(lines) do
      txt.Write(font,1+dw div 2,round(2+h div 7+(i+0.75)*h),bodyColor,lines[i],taLeft,toComplexText);
    finally
     gfx.EndPaint;
    end;
   end;
  end;

 procedure AdjustHint(scrX,scrY:integer;hnt:TUIHint);
  var
   pnt:TVec2;
   remainer:single;
  begin
   with hnt do begin
    adjusted:=true;
    pnt.x:=scrX+(5+size.x)*globalscale; // right side in screen coordinates
    pnt.y:=scrY+(12+size.y)*globalScale; // bottom in screen coordinates
    // Adjust Y
    remainer:=window.canvasHeight-pnt.y;
    if remainer<0 then begin
     position.y:=position.y-size.y;
    end else
     position.y:=position.y+12;
    // Adjust X
    remainer:=window.canvasWidth-pnt.x;
    if remainer<0 then begin
     pnt.x:=scrX+remainer;
     pnt:=parent.TransformFromScreen(pnt);
     position.x:=pnt.x;
    end else
     position.x:=position.x+5;
   end;
  end;

 procedure DrawUIHint(control:TUIHint;x1,y1,x2,y2:integer);
  var
   v:integer;
   c:cardinal;
   savePos:TVec2;
  begin
    with control as TUIHint do begin
     if pfRenderTargetAlpha=ipfNone then exit;
     if not adjusted then begin
      // initialize hint contents before the first draw
      Log.Debug('InitHint '+inttohex(UIntPtr(control),SizeOf(UIntPtr)*2));
      if not active then try
       BuildSimpleHint(control as TUIHint);
      except
       on e:exception do begin
        Log.Warn('Failed to build simple hint - deleted');
        control.flags.visible:=false;
        exit;
       end;
      end;
      // adjust the on-screen position (so it is always visible)
      savePos:=position;
      AdjustHint(x1,y1,control as TUIHint);
      savePos.Sub(position);
      inc(x1,round(savepos.x));
      inc(y1,round(savepos.y));
      control.globalRect:=control.GetPosOnScreen;
      x1:=control.globalRect.Left;
      y1:=control.globalRect.Top;
     end;
     if not hiding then
      v:=(CoreTime.Ticks-created)*2
     else begin
      v:=256-(CoreTime.Ticks-created) div 2;
      if v<=0 then begin
        {FreeImage(HintImage);
        HintImage:=nil;}
        control.flags.visible:=false;
        exit;
      end;
     end;
     if hintImage=nil then begin
      Log.Force('Hint has no image! '+inttohex(UIntPtr(control),SizeOf(UIntPtr)*2));
      exit;
     end;
     if v>256 then v:=256;
     c:=Color.Scale(clNeutral,v/256);
     gfx.clip.Nothing;
     draw.Image(x1,y1,HintImage,c);
     gfx.clip.Restore;
    end;
  end;

 procedure DrawUILabel(control:TUILabel);
  var
   mY,targetWidth:integer;
   wst:String32;
   r:TRect;
   ts:TTextStyle;
  begin
   ts:=ResolveStockCaptionStyle(control);
   with control do begin
     r:=GetClientPosOnScreen;
     gfx.clip.Rect(r);
     mY:=round((r.top+r.bottom)*0.5+txt.Height(ts.font)*0.45)-verticalOffset;
     wst:=Str32(caption);
     if ts.align=taJustify then targetWidth:=r.Width
      else targetWidth:=0;
     WriteStyled(ts,AlignAnchor(ts,r.left,r.Right-1),mY,wst,targetWidth);
     gfx.clip.Restore;
    end;
  end;

 procedure DrawUICheckbox(element:TUICheckbox;x1,y1,x2,y2:integer);
  const
   TICK_IMAGE = '20 1F ((((~SSS(SSS^SSSESSSDSSS_SSSBSSS &A(*-+&@(*+$&>(%$)*&=(*-$)*&=(*+$+*&=(*+$+*&=(*$)+*&<(%&()*'+
    '&<(*-&()*&<(*,&()/*&;(*-&(),*&<(*&()-*&<(*&().*&<(*+&()*&<(*+&()*&1(&(*&+(*.&(),*&0(*/++,*&)(*,&()+*&0(*-&().*'+
    '&((*&))*&1(.&*)/*#*+&(),*&1(*+&))+*(*-&().*&3(*+&)),%&))*&5(*&*)*&)),*&5(*,&))+&()+*&7(*&.)/*&7(*,&,).*&9(*&,)*'+
    '&:(*,&*)!\SSS*&;(*&))+*&<(*.$)-*&>(*$-*&?(*.%&:(';
  var
   col,vColor,baseCol,baseTick,lightColor,focusColor:cardinal;
   font:TFontHandle;
   d,y,yy,fontH,size,captionLeft:integer;
   v,ss,tt,alpha,lightX,lightY:single;
   context:TContext;
   ts:TTextStyle;
   inTransition:boolean;
  begin
   context:=element.styleContext as TContext;

   baseCol:=element.GetBaseStyleColor('border-color',$FF808080);
   ts:=ResolveTextStyle(element,context,ThemeColor('text',baseCol));
   ts.align:=taLeft;
   // Explicit disabled colors take precedence over automatic emboss dimming.
   col:=element.GetBlendedStyleColor('border-color',baseCol);
   if ts.disabledEmboss and (element.GetStateStyleValue('disabled','border-color')='') then
    col:=Color.Mix(col,DimEmbossColor(col,ts.emboss.dimRGB),ts.disabled);
   if (FocusedElement=element) and element.IsEnabled and
     (element.GetStateStyleValue('focused','border-color')='') then begin
    focusColor:=element.GetStyleColor('focus-color',ThemeColor('focus',col xor $808080));
    if focusColor shr 24<>0 then col:=focusColor;
   end;
   if element.classType=TUICheckBox then baseTick:=Color.Add(baseCol,$808080)
    else baseTick:=baseCol;
   baseTick:=element.GetBlendedStyleColor('tick-color',baseTick);
   if ts.disabledEmboss and (element.GetStateStyleValue('disabled','tick-color')='') then
    baseTick:=Color.Mix(baseTick,DimEmbossColor(baseTick,ts.emboss.dimRGB),ts.disabled);
   // The indicator shares the caption's derived highlight, unless explicitly overridden.
   lightColor:=0;
   if ts.disabled>0 then begin
    if ts.disabledEmboss then lightColor:=ts.emboss.highlightColor;
    lightColor:=Color.Scale(element.GetStyleColor('border-light',lightColor),ts.disabled);
   end;
   lightX:=ts.emboss.highlightX;
   lightY:=ts.emboss.highlightY;
   font:=ts.font;
   fontH:=txt.Height(font);
   y:=y2-round((y2-y1+1-fontH)/2);
   size:=round(fontH*1.2);
   inc(x1,round(size*0.3));
   d:=round(size*0.15);
   //
   inTransition:=(element.visualState<>nil) and element.visualState.Animating(TElementState.Checked);
   if element.classType=TUICheckBox then begin
    vColor:=baseTick;
    if lightColor shr 24<>0 then
     draw.RoundRect(x1+lightX,y-size+d+lightY,x1+size+lightX,y+d+lightY,size*0.24,element.globalScale,lightColor,0);
    draw.RoundRect(x1,y-size+d,x1+size,y+d,size*0.24,element.globalScale,col,0);
    if tickImage=nil then tickImage:=CreateImageFrom(TICK_IMAGE,1);
    if element.checked or inTransition then begin
     alpha:=1; ss:=1.1;
     if inTransition then begin // transition
      tt:=element.StateWeight(TElementState.Checked);
      if element.checked then begin
       // appear
       alpha:=splines.easeOut(tt,0,1,0.5,1);
       ss:=Spline(tt, 0.5,3, 1.1,-1);
      end else begin
       // dissolve
       alpha:=tt;
      end;
     end;
     if lightColor shr 24<>0 then
      draw.Centered(x1+size*0.65+lightX,y-size*0.4+lightY,ss*size/tickImage.height,tickImage,Color.Scale(lightColor,alpha));
     draw.Centered(x1+size*0.65,y-size*0.4,ss*size/tickImage.height,tickImage,Color.Scale(vColor,alpha));
    end;
   end;
   if element.ClassType=TUIRadioButton then begin
    yy:=y-size+d;
    if lightColor shr 24<>0 then
     draw.RoundRect(x1+lightX,yy+lightY,x1+size+lightX,yy+size+lightY,size*0.5+1,element.globalScale,lightColor,0);
    draw.RoundRect(x1,yy,x1+size,yy+size,size*0.5+1,element.globalScale,col,0);
    if element.checked or inTransition then begin
     alpha:=1;
     v:=size*0.24;
     if inTransition then begin // transition
      tt:=element.StateWeight(TElementState.Checked);
      if element.checked then begin
       // appear
       alpha:=tt;
       v:=size*Spline(tt, 0.4,-0.8, 0.24,0.8);
      end else begin
       // dissolve
       alpha:=tt;
       v:=size*(0.24+tt*0.2);
      end;
     end;
     vColor:=Color.Scale(baseTick,alpha);
     if lightColor shr 24<>0 then
      draw.RoundRect(x1+v+lightX,yy+v+lightY,x1+size-v+lightX,yy+size-v+lightY,size*0.5+1-v,1,
       Color.Scale(lightColor,alpha),Color.Scale(lightColor,alpha));
     draw.RoundRect(x1+v,yy+v,x1+size-v,yy+size-v,size*0.5+1-v,1,vColor,vColor);
    end;
   end;
   // Caption
   inc(x1,round(size*1.5));
   // The gap before the caption also reserves room for an upper-left highlight.
   captionLeft:=x1;
   if (ts.shadowColor shr 24<>0) and (ts.shadowX<0) then inc(captionLeft,round(ts.shadowX));
   gfx.clip.Rect(Rect(captionLeft,y1,x2,y2));
   WriteStyled(ts,x1,y,element.caption);
   gfx.clip.Restore;
  end;

 procedure DrawUIButton(control:TUIButton;x1,y1,x2,y2:integer;context:TContext;drawCaption:boolean);
  var
   localRect:TRect2;
   captionRect:TRect;
   mY:integer;
   c,c2:cardinal;
   hv,av,dv:single;
   wst:String32;
   ts:TTextStyle;
  begin
   with control do begin
      hv:=StateWeight(TElementState.Hover);
      av:=Max(StateWeight(TElementState.Pressed),StateWeight(TElementState.Checked));
      dv:=StateWeight(TElementState.Disabled);

      // The box (fill / fill-shade / background-image, state-blended) is drawn by the common
      // box path. Procedural look adds bevel frames on top of it; a skin has them baked in.
      if not context.skinned then begin
       c:=control.GetBaseStyleColor('border-light',$60000000);
       c2:=control.GetBaseStyleColor('border-dark',$80FFFFFF);
       draw.ShadedRect(x1,y1,x2,y2,1,c,c2); // outer frame
       if av<1 then begin
        c:=control.GetBaseStyleColor('border-light',$A0FFFFFF);
        c2:=control.GetBaseStyleColor('border-dark',$70000000);
        c:=Color.Mix(c,control.GetStateStyleColor('hover','border-light',c),hv);
        c2:=Color.Mix(c2,control.GetStateStyleColor('hover','border-dark',c2),hv);
        c:=Color.Mix(c,control.GetStateStyleColor('disabled','border-light',c),dv);
        c2:=Color.Mix(c2,control.GetStateStyleColor('disabled','border-dark',c2),dv);
        draw.ShadedRect(x1+1,y1+1,x2-1,y2-1,1,c,c2);
       end;
      end;
      // The caption and child widgets share the same client-content displacement.
      // Explicit text-offset values remain an additional caption-only adjustment.
      if drawCaption and (caption<>'') and
         not SameText(control.GetStyleValue('caption-display'),'none') then begin
       gfx.clip.Rect(Rect(x1+2,y1+2,x2-2,y2-2));
       ts:=ResolveStockCaptionStyle(control);
       localRect:=GetRect;
       localRect.MoveBy(-scroll.X,-scroll.Y);
       captionRect:=TransformToScreen(localRect).Rounded;
       mY:=round((captionRect.Top+captionRect.Bottom-1)*0.5+txt.Height(ts.font)*0.45);
       wSt:=Str32(caption);
       WriteStyled(ts,AlignAnchor(ts,captionRect.Left,captionRect.Right-1),mY,wst);
       gfx.clip.Restore;
      end;
    end;
  end;

 // Menu caption: without the '&' marks (MenuCaptionText); with the keyboard cues its mnemonic
 // character is underlined below the baseline y
 procedure WriteMenuCaption(const ts:TTextStyle;x1,x2,y:integer;const caption:String8;cues:boolean);
  var
   text:String8;
   pos,len,uy,thick:integer;
   x,u1,u2:single;
  begin
   text:=MenuCaptionText(caption,pos,len);
   x:=AlignAnchor(ts,x1,x2);
   WriteStyled(ts,x,y,text);
   if not cues or (len=0) then exit;
   case ts.align of
    taCenter:x:=x-txt.Width(ts.font,text)/2;
    taRight:x:=x-txt.Width(ts.font,text);
   end;
   x:=x+ts.ofsX;
   u1:=x+txt.Width(ts.font,copy(text,1,pos-1));
   u2:=x+txt.Width(ts.font,copy(text,1,pos+len-1));
   thick:=Max(1,round(txt.Height(ts.font)*0.09));
   uy:=round(y+ts.ofsY)+Max(1,round(txt.Height(ts.font)*0.18));
   draw.FillRect(round(u1),uy,round(u2)-1,uy+thick-1,ts.color);
  end;

 // Menu line: the box (hover = the current line) is drawn by the common path. Caption on the
 // left, shortcut on the right in 'shortcut-color' (the text color by default; the text color
 // anyway while highlighted or disabled). A menu with submenu lines keeps a column on the
 // right; the arrow of a submenu line, in the text color, is in the right padding
 // A thick segment as a quad
 procedure DrawThickSegment(x1,y1,x2,y2,width:single;color:cardinal);
  var
   pts:array[0..3] of TVec2;
   dx,dy,l:single;
  begin
   dx:=x2-x1; dy:=y2-y1;
   l:=sqrt(dx*dx+dy*dy);
   if l<0.01 then exit;
   dx:=-dy/l*width*0.5; dy:=(x2-x1)/l*width*0.5; // half of the normal
   pts[0]:=Vec2(x1+dx,y1+dy); pts[1]:=Vec2(x2+dx,y2+dy);
   pts[2]:=Vec2(x2-dx,y2-dy); pts[3]:=Vec2(x1-dx,y1-dy);
   draw.Polygon(@pts[0],4,color);
  end;

 // The mark of a checked menu line: a check or a radio dot, centered at (cx,cy); size - the font height
 procedure DrawMenuMark(mark:TActionMark;cx,cy,size:single;color:cardinal);
  var
   s,w,r:single;
  begin
   s:=size*0.75;
   if mark=TActionMark.Radio then begin
    r:=Max(2,s*0.2);
    draw.RoundRect(cx-r,cy-r,cx+r,cy+r,r,0,0,color);
   end else begin
    w:=Max(1.5,s*0.13);
    DrawThickSegment(cx-s*0.45,cy+s*0.02,cx-s*0.12,cy+s*0.36,w,color);
    DrawThickSegment(cx-s*0.12,cy+s*0.36,cx+s*0.5,cy-s*0.38,w,color);
   end;
  end;

 procedure DrawUIMenuItem(item:TUIMenuItem;context:TContext);
  var
   r:TRect;
   ts:TTextStyle;
   y,right,left:integer;
   arrowW,markW,x2,cy,h:single;
  begin
   ts:=ResolveTextStyle(item,context,clBlack,taLeft);
   r:=item.GetClientPosOnScreen;
   y:=round((r.Top+r.Bottom-1)*0.5+txt.Height(ts.font)*0.45);
   arrowW:=item.ArrowWidth*item.globalScale;
   markW:=item.MarkWidth*item.globalScale;
   right:=round(r.Right-1-arrowW);
   left:=round(r.Left+markW);
   gfx.clip.Rect(item.GetPosOnScreen);
   if item.checked and (item.mark<>TActionMark.None) and (markW>0) then
    DrawMenuMark(item.mark,r.Left+markW*0.35,(r.Top+r.Bottom-1)*0.5,txt.Height(ts.font),ts.color);
   WriteMenuCaption(ts,left,r.Right-1,y,item.caption,item.ShowsMnemonic);
   if item.submenu<>nil then begin
    h:=txt.Height(ts.font)*0.4; // half height of the arrow
    x2:=item.GetPosOnScreen.Right-1-item.padding.Right*0.5*item.globalScale; // the tip: in the middle of the right padding
    cy:=(r.Top+r.Bottom-1)*0.5;
    draw.FillTriangle(x2-h,cy-h,x2,cy,x2-h,cy+h,ts.color,ts.color,ts.color);
   end;
   if item.shortcut<>'' then begin
    ts.align:=taRight;
    ts.font:=item.ShortcutFont; // smaller by default, on the same baseline
    ts.color:=Color.Mix(item.GetStyleColor('shortcut-color',ts.color),ts.color,
      Max(item.StateWeight(TElementState.Hover),item.StateWeight(TElementState.Disabled)));
    WriteStyled(ts,right,y,item.shortcut);
   end;
   gfx.clip.Restore;
  end;

 // Menu bar heading: the caption in the middle; the box (hover; selected - its menu is open)
 // is drawn by the common path
 procedure DrawUIMenuHeading(item:TUIMenuHeading;context:TContext);
  var
   r:TRect;
   ts:TTextStyle;
   y:integer;
  begin
   ts:=ResolveTextStyle(item,context,clBlack,taCenter);
   r:=item.GetClientPosOnScreen;
   y:=round((r.Top+r.Bottom-1)*0.5+txt.Height(ts.font)*0.45);
   gfx.clip.Rect(item.GetPosOnScreen);
   WriteMenuCaption(ts,r.Left,r.Right-1,y,item.caption,item.ShowsMnemonic);
   gfx.clip.Restore;
  end;

 procedure DrawUIMenuSeparator(sep:TUIMenuSeparator;x1,y1,x2,y2:integer);
  var
   d,y:integer;
  begin
   d:=round(4*sep.globalScale);
   y:=(y1+y2) div 2;
   draw.Line(x1+d,y,x2-d,y,sep.GetStyleColor('line-color',$60000000));
  end;

 procedure DrawUIFrame(control:TUIFrame;x1,y1,x2,y2:integer);
  var
   c1,c2:cardinal;
   i:integer;
  begin
   c1:=control.GetStyleColor('border-color',clBlack);
   c2:=control.GetStyleColor('border-dark',0); // 0 = flat frame
   for i:=0 to round(control.padding.Left)-1 do begin
    if c2=0 then draw.Rect(x1+i,y1+i,x2-i,y2-i,c1)
     else draw.ShadedRect(x1+i,y1+i,x2-i,y2-i,1,c1,c2);
   end;
  end;

 procedure DrawUIImage(control:TUIImage;x1,y1,x2,y2:integer;context:TContext);
  type
   TImageDrawProc=procedure(img:TUIImage);
  var
   tex:TTexture;
   proc:TImageDrawProc;
  begin
    with control do begin
     if src<>'' then begin
      // SRC = procesure address?
      if src.StartsWith('proc:',true) then begin
       proc:=pointer(Conv.HexToInt(copy(src,6,20)));
       proc(control);
       exit;
      end;
      // SRC = event (must be immediate)
      if src.StartsWith('event:',true) then begin
       Signal(copy(src,7,200),PtrUInt(control));
       exit;
      end;
      // SRC = image reference: 'tex:<name>' or 'file:<name>'
      tex:=context.GetImage(src);
      if tex<>nil then begin
       draw.Scaled(x1,y1,x2-1,y2-1,tex,control.GetStyleColor('tint',clWhite));
      end;
     end;
    end;
  end;

 // Window chrome (header, frame, caption). A skinned window (background-image) has its
 // chrome painted by the artist, so only the box path draws it.
 procedure DrawUIWindow(element:TUIWindow;x1,y1,x2,y2:integer;context:TContext);
  var
   c,col:cardinal;
   inset,ty,titleBottom:integer;
   flatHeader:boolean;
   ts:TTextStyle;
  begin
   if context.skinned then exit;
   flatHeader:=element.GetStyleValue('header-fill')<>'';
   col:=element.GetStyleColor('fill',$FFB0B0C0);
   ts:=ResolveTextStyle(element,context,$FFFFFFD0,taCenter);
   if not flatHeader and (ts.shadowColor=0) then ts.shadowColor:=$B0000000; // classic title shadow
   with element do begin
    // body: the common box path already drew 'fill' when the style defines it;
    // draw the default body only for a style without 'fill' (avoids double blending)
    if element.GetStyleValue('fill')='' then draw.FillRect(x1,y1,x2,y2,col);
    if boundToWindow then exit; // the app draws the caption row of an OS window frame
    titleBottom:=y1+header;
    if flatHeader then begin
     // The common box draws the background and border. Keep the header inside it.
     inset:=round(element.GetStyleNumber('border-width')*element.globalScale);
     titleBottom:=element.GetClientPosOnScreen.Top;
     draw.FillRect(x1+inset,y1+inset,x2-inset,titleBottom-1,
       element.GetStyleFill('header-fill',TFill.None));
     draw.FillRect(x1+inset,titleBottom-Max(1,round(element.globalScale)),x2-inset,titleBottom-1,
       element.GetStyleColor('header-line-color',0));
    end else begin
     if element.IsActiveWindow then c:=$FF8080E0 // current window
      else c:=$FFB0B0B0;
     c:=Color.Mix(col,c,128);
     draw.FillRect(x1,y1,x2,titleBottom-1,c);
     if resizeable then begin
       draw.FillRect(x1,titleBottom,x1+wcFrameBorder-1,y2,c);
       draw.FillRect(x2-wcFrameBorder+1,titleBottom,x2,y2,c);
       draw.FillRect(x1+wcFrameBorder,y2-wcFrameBorder+1,x2-wcFrameBorder,y2,c);
       draw.ShadedRect(x1+wcFrameBorder-1,titleBottom-1,x2-wcFrameBorder+1,y2-wcFrameBorder+1,1,$80000000,$80FFFFFF);
     end else
       draw.ShadedRect(x1+3,titleBottom-1,x2-3,titleBottom,1,$80000000,$80FFFFFF);
     draw.ShadedRect(x1,y1,x2,y2,2,$C0FFFFFF,$C0000000);
    end;

    gfx.clip.Rect(Rect(x1+2,y1+2,x2-2,titleBottom-2));
    if flatHeader then ty:=round((y1+titleBottom-1)*0.5+txt.Height(ts.font)*0.45)
     else ty:=y1+round(header*0.7);
    WriteStyled(ts,AlignAnchor(ts,x1,x2),ty,caption);
    gfx.clip.Restore;
   end;
  end;

 procedure DrawUIScrollbar(element:TUIScrollbar;x1,y1,x2,y2:integer);
  var
   col,trackColor:cardinal;
   size,width:integer;
   scale,trackWidth,sliderWidth,hoverWidth,sliderRadius,f,hv:single;
   sStyle:string8;
   context:TContext;
   sliderVisible,alignEnd:boolean;
   r:TRect2;
  begin
   size:=x2-x1; width:=y2-y1;
   if not element.horizontal then Swap(size,width);
   // Calculate parameters
   element.CalcSliderPos(element.GetStyleNumber('min-size',0.75));
   sliderVisible:=(element.sliderEnd>element.sliderStart) and (element.sliderEnd-element.sliderStart<1);

   // Draw
   context:=TContext(element.styleContext);
   sStyle:=element.GetStyleValue('variant','flat');
   col:=element.GetStyleColor('color',$FFA8B0BC); // slider color
   scale:=element.globalScale;

   if SameText(sStyle,'flat') then begin
    // Flat style. The widths may grow under the mouse (':hover { slider-width }'), dragging keeps
    // them grown; with 'slider-align:end' a narrow slider and track hug the far edge
    hv:=element.StateWeight(TElementState.Hover);
    if hooked=element then hv:=1;
    trackWidth:=element.GetBaseStyleNumber('track-width',1);
    trackWidth:=Lerp(trackWidth,element.GetStateStyleNumber('hover','track-width',trackWidth),hv);
    sliderWidth:=element.GetBaseStyleNumber('slider-width',0.9);
    hoverWidth:=element.GetStateStyleNumber('hover','slider-width',sliderWidth);
    sliderWidth:=Lerp(sliderWidth,hoverWidth,hv);
    alignEnd:=SameText(element.GetStyleValue('slider-align','center'),'end');
    sliderRadius:=element.GetStyleNumber('radius',0)*width*sliderWidth;
    // Draw track
    trackColor:=element.GetBaseStyleColor('track-color',Color.Scale(col,0.5));
    trackColor:=Color.Mix(trackColor,element.GetStateStyleColor('hover','track-color',trackColor),hv);
    r.Init(x1,y1,x2,y2);
    if alignEnd then f:=1-trackWidth else f:=(1-trackWidth)/2;
    if element.horizontal then begin
     r.y1:=Lerp(y1,y2,f);
     r.y2:=Lerp(y1,y2,f+trackWidth);
    end else begin
     r.x1:=Lerp(x1,x2,f);
     r.x2:=Lerp(x1,x2,f+trackWidth);
    end;
    draw.FillRect(r.x1,r.y1,r.x2,r.y2,trackColor);

    // Draw slider
    if sliderVisible then begin
     // slider rect: at the end it keeps the far side of the widest slider
     if alignEnd then f:=(1+Max(sliderWidth,hoverWidth))/2-sliderWidth
      else f:=(1-sliderWidth)/2;
     if element.horizontal then begin
      r.x1:=Lerp(x1,x2,element.sliderStart);
      r.y1:=Lerp(y1,y2,f);
      r.x2:=Lerp(x1,x2,element.sliderEnd);
      r.y2:=Lerp(y1,y2,f+sliderWidth);
     end else begin
      r.x1:=Lerp(x1,x2,f);
      r.y1:=Lerp(y1,y2,element.sliderStart);
      r.x2:=Lerp(x1,x2,f+sliderWidth);
      r.y2:=Lerp(y1,y2,element.sliderEnd);
     end;
     // col
     if hooked=element then
      col:=element.GetStyleColor('active-color',Color.Add(col,$404040)) // pressed/dragging
     else if element.sliderUnder then
      col:=element.GetStateStyleColor('hover','color',Color.Add(col,$202020)); // hover col
     if sliderRadius=0 then
      draw.FillRect(r.left,r.top,r.right,r.bottom,col)
     else begin
      r.Round;
      draw.RoundRect(r.left,r.top,r.right,r.bottom,sliderRadius,0,col,col);
     end;
    end;
   end else begin
    // Default (3D) style

    // Draw track
{    c:=colorAdd(col,$202020);
    d:=Color.Sub(col,$202020);
    iwidth:=x2-x1;
    iheight:=y2-y1;
    draw.FillGradrect(x1,y1,x2,y2,d,c,element.horizontal);
    // Draw slider (if needed)

    if element.horizontal then begin
     minWidth:=Max(8,round((y2-y1)*0.75));
     if element.flags.enabled and (iwidth>=minWidth) and (pagesize<max-min) then begin
      v:=colorMix(Color.Add(col,$80101010),$FF6090C0,192);
      c:=colorMix(v,$FFFFFFFF,160);
      d:=colorMix(v,$FF404040,128);
      if sliderUnder and not (hooked=element) then v:=Color.Add(v,$101010);
      i:=round((x2-x1)*(sliderStart/size.x));
      j:=round((x2-x1)*(sliderEnd/size.x));
      if i<0 then i:=0;
      if j>iwidth then j:=iwidth;
      if j>i+6 then begin
       draw.FillGradrect(x1+i,y1,x1+j,y2,colorMix(v,$FFC0E0F0,192),colorMix(v,$FF0000A0,192),true);
       if (hooked=element) then draw.ShadedRect(x1+i,y1,x1+j,y2,1,d,d)
        else draw.ShadedRect(x1+i,y1,x1+j,y2,1,c,d);
       i:=x1+(i+j) div 2;
       draw.ShadedRect(i-2,y1+3,i-1,y2-3,1,d,c);
       draw.ShadedRect(i+1,y1+3,i+2,y2-3,1,d,c);
      end;
     end;
    end else begin
     // Vertical scrollbar
     draw.FillGradrect(x1,y1,x2,y2,d,c,false);
     minWidth:=Max(8,round((x2-x1)*0.75));
     if enabled and (iheight>=minWidth) and (pagesize<max-min) then begin
      v:=colorMix(Color.Add(col,$80101010),$FF6090C0,192);
      c:=colorMix(v,$FFFFFFFF,160);
      d:=colorMix(v,$FF404040,128);
      if sliderUnder and not (hooked=element) then v:=Color.Add(v,$101010);
      i:=round((y2-y1)*(sliderStart/size.y));
      j:=round((y2-y1)*(sliderEnd/size.y));
      if i<0 then i:=0;
      if j>iheight then j:=iheight;
      if j>i+6 then begin
       draw.FillGradrect(x1,y1+i,x2,y1+j,colorMix(v,$FFC0E0F0,192),colorMix(v,$FF0000A0,192),false);
       if (hooked=element) then draw.ShadedRect(x1,y1+i,x2,y1+j,1,d,d)
        else draw.ShadedRect(x1,y1+i,x2,y1+j,1,c,d);
       i:=y1+(i+j) div 2;
       draw.ShadedRect(x1+3,i-2,x2-3,i-1,1,d,c);
       draw.ShadedRect(x1+3,i+1,x2-3,i+2,1,d,c);
      end;
     end;
    end;}
   end;
  end;

 // Track across the middle (track-width - share of the height), its part from the origin
 // (min, or 0 inside the range) to the knob in fill-color, the knob (knob-width units, radius -
 // share of the knob width) in color: states via ':hover', ':pressed' (dragging), ':disabled'
 procedure DrawUISlider(element:TUISlider;x1,y1,x2,y2:integer);
  var
   w,h,kw,x0,len,kx,ox,tw,ty,radius:single;
   col,trackColor,fillColor:cardinal;
  begin
   element.knobWidth:=element.GetStyleNumber('knob-width',8);
   kw:=element.knobWidth*element.globalScale;
   w:=x2+1-x1; h:=y2+1-y1;
   x0:=x1+kw/2;
   len:=Max(w-kw,1);
   kx:=x0+element.ValueToPos(element.value)*len;
   if (element.min<0) and (element.max>0) then ox:=x0+element.ValueToPos(0)*len
    else ox:=x0;
   // track
   tw:=Max(element.GetStyleNumber('track-width',0.25)*h,1);
   ty:=y1+(h-tw)/2;
   trackColor:=element.GetBlendedStyleColor('track-color',$FF606060);
   fillColor:=element.GetBlendedStyleColor('fill-color',$FF4080C0);
   draw.FillRect(x0,ty,x0+len,ty+tw,trackColor);
   if kx>ox then draw.FillRect(ox,ty,kx,ty+tw,fillColor)
    else if kx<ox then draw.FillRect(kx,ty,ox,ty+tw,fillColor);
   // knob
   col:=element.GetBlendedStyleColor('color',$FFA8B0BC);
   radius:=element.GetStyleNumber('radius',0)*kw;
   if radius<=0 then
    draw.FillRect(kx-kw/2,y1,kx+kw/2,y2+1,col)
   else
    draw.RoundRect(kx-kw/2,y1,kx+kw/2,y2+1,radius,0,col,col);
  end;

 procedure DrawUIEditBox(control:TUIEditBox;x1,y1,x2,y2:integer);
  var
   wst,rest:String32;
   i,j,mY,d,curX,scrollPixels,xStart,selX1,selX2,txtLen,anchor,caret,side,visW:integer;
   capH,caretW,caretTop,caretBottom:integer;
   font:TFontHandle;
   col:cardinal;
   step,caretWidth:single;
   pos,cpos:SingleArray;
  // caret before character i, from the text start (the ink start of the first glyph)
  function CaretX(i:integer):integer;
   begin
    result:=Max(0,round(pos[i]));
   end;
  // caret nearest to the mouse x, from the box left (TUIEditBox.needPos)
  function CaretAt(x:integer):integer;
   var
    targetX:integer;
   begin
    targetX:=x-3+round(control.scroll.X);
    result:=0;
    while result<txtLen do begin
     if targetX<(CaretX(result)+CaretX(result+1)) div 2 then break;
     inc(result);
    end;
   end;
  begin
   font:=control.StyleFont;
   col:=control.GetBlendedStyleColor('color',ThemeColor('text',$FF202020));
   with control do begin
    wst:=realtext;
    if password then begin
      SetLength(wst,length(wst));
      for j:=0 to high(wst) do
        wst[j]:=Char32('*');
    end;
    if (scroll.X>0) and (txt.WidthW(font,wst)<(x2-x1)) then Scroll.X:=0;
    gfx.clip.Rect(Rect(x1+2,y1,x2-2,y2));
    my:=round(y1*0.47+y2*0.53+txt.Height(font)*0.4);
    // Default text? (same left margin as the real text)
    if realtext.IsEmpty and (not defaultText.IsEmpty) and (FocusedElement<>control) then begin
     txt.WriteW(font,x1+round((y2-y1)*0.15)+offset,mY,
      GetStyleColor('placeholder-color',Color.Mix(col,$00808080,160)),defaultText,taLeft,toDontTranslate);
     gfx.clip.Restore;
     exit;
    end;
    txtLen:=length(wst);
    // Pen positions of the whole string, the same for the caret, the mouse hit-test and
    // the selection bounds
    txt.PenPositions(font,wst,pos);

    d:=round((y2-y1)*0.15)+8; // left text margin + right padding to keep cursor visible
    visW:=x2-x1-d-offset; // the caret is visible up to this x from the scroll
    // A mouse selection beyond a side scrolls the text (up to the scroll of the caret at the
    // end) and moves the caret to the last visible boundary of that side
    step:=DragScroll(side);
    if side<>0 then scroll.X:=Clamp(scroll.X+step,0,Max(0,CaretX(txtLen)-visW));
    if (needPos>=0) or (needAnchor>=0) or (side<>0) then begin
     anchor:=-1; caret:=-1;
     if needAnchor>=0 then anchor:=CaretAt(needAnchor);
     if side<0 then begin
      caret:=0;
      while (caret<txtLen) and (CaretX(caret)<scroll.X) do inc(caret);
     end else
     if side>0 then begin
      caret:=txtLen;
      while (caret>0) and (CaretX(caret)-scroll.X>visW) do dec(caret);
     end else
      if needPos>=0 then caret:=CaretAt(needPos);
     needPos:=-1; needAnchor:=-1;
     MouseCaretPlaced(anchor,caret);
    end;
    i:=CaretX(cursorpos); // caret x in text-local coordinates
    if i-scroll.X<0 then scroll.X:=i;
    if i-scroll.X>visW then scroll.X:=i-visW;
    scrollPixels:=round(scroll.X); // scroll.X is already in screen pixels
    xStart:=x1+round((y2-y1)*0.15)-scrollPixels;
    if HasCompletion then begin
     rest:=copy(completion,length(wst),length(completion)-length(wst));
     txt.PenPositions(font,rest,cpos);
     j:=xStart+round(pos[txtLen]-cpos[0]); // the completion goes on from the pen
     txt.WriteW(font,j+offset,mY,GetStyleColor('placeholder-color',Color.Mix(col,$00808080,160)),
      rest,taLeft,toDontTranslate);
    end;
    j:=xStart+offset;
    // the font's line (not the box): the caret and the selection span it
    capH:=txt.Height(font);
    caretTop:=Max(y1+2,mY-round(capH*1.3));
    caretBottom:=Min(y2-2,mY+round(capH*0.3));
    selX1:=0; selX2:=0;
    if (selcount>0) and (txtLen>0) and (FocusedElement=control) then begin // part of the text is selected
     selX1:=j+CaretX(selstart);
     selX2:=j+CaretX(selstart+selcount);
    end;
    if selX2>selX1 then begin
     // The whole string is drawn each time with the same layout, only clipped differently:
     // separately drawn parts would start at rounded positions and shift the glyphs
     draw.FillRect(selX1,caretTop,selX2-1,caretBottom,GetStyleColor('selection-fill',$FF4488CC));
     gfx.clip.Rect(Rect(x1,y1,selX1,y2));
     txt.WriteW(font,j,mY,col,wst,taLeft,toDontTranslate);
     gfx.clip.Restore;
     gfx.clip.Rect(Rect(selX1,y1,selX2,y2));
     txt.WriteW(font,j,mY,GetStyleColor('selection-color',$FFFFFFFF),wst,taLeft,toDontTranslate);
     gfx.clip.Restore;
     gfx.clip.Rect(Rect(selX2,y1,x2,y2));
     txt.WriteW(font,j,mY,col,wst,taLeft,toDontTranslate);
     gfx.clip.Restore;
    end else
     txt.WriteW(font,j,mY,col,wst,taLeft,toDontTranslate);
    if (FocusedElement=control) and ((CoreTime.Ticks-cursortimer) mod 360<200) then begin // cursor
     caretWidth:=GetStyleNumber('caret-width');
     if caretWidth>0 then caretW:=Max(1,round(caretWidth*globalScale))
      else caretW:=Max(1,round(capH/12));
     curX:=j+i-(caretW+1) div 2; // centered on the glyph boundary
     draw.FillRect(curX,caretTop,curX+caretW-1,caretBottom,GetStyleColor('caret-color',col));
    end;
    gfx.clip.Restore;
   end;
  end;

 procedure DrawUIListBox(control:TUIListBox;x1,y1,x2,y2:integer);
  var
   i,lY:integer;
   c,rowText,hoverText,selectionText,hoverFill,selectionFill:cardinal;
   scrollPos,lineH:single;
   font:TFontHandle;
  function ListColor(const key:String8;legacy,fallback:cardinal):cardinal;
   begin
    if legacy<>clDefault then exit(legacy);
    result:=control.GetBaseStyleColor(key,fallback);
   end;
  begin
   font:=control.StyleFont;
   with control do begin
     if (bgColor<>clDefault) and (bgColor<>0) then draw.FillRect(x1,y1,x2,y2,bgColor);
     rowText:=ListColor('color',textColor,ThemeColor('text',$E0D0D0D0));
     hoverText:=ListColor('row-hover-color',hoverTextColor,rowText);
     selectionText:=ListColor('selection-color',selTextColor,ThemeColor('accent-text',$FFF0F0F0));
     hoverFill:=ListColor('row-hover-fill',bgHoverColor,ThemeColor('overlay',0));
     selectionFill:=ListColor('selection-fill',bgSelColor,ThemeColor('accent',$90406070));
     if scrollerV<>nil then scrollPos:=scrollerV.GetValue*globalScale
      else scrollPos:=0;
      gfx.clip.Rect(Rect(x1,y1,x2+1,y2+1));
      lineH:=lineHeight*globalScale;
      for i:=0 to length(lines)-1 do begin
       lY:=y1+round(i*lineH-scrollPos); /// TODO: check
       if lY+lineH<y1 then continue;
       if lY>y2 then break;
       if i=selectedLine then begin
        draw.FillRect(x1,lY,x2,round(lY+lineH)-1,selectionFill);
        c:=selectionText;
       end else
       if i=hoverLine then begin
        draw.FillRect(x1,lY,x2,round(lY+lineH)-1,hoverFill);
        c:=hoverText;
       end else
        c:=rowText;
       txt.Write(font,x1+4,lY+round(lineH*0.73),c,lines[i],taLeft,toComplexText);
      end;
     gfx.clip.Restore;
    end;
  end;

 // Table: the box is drawn by the common path. The header in 'header-fill' with captions in
 // 'header-color', the column under the mouse in 'header-hover-fill', a triangle for the sort
 // column and 'line-color' lines; rows striped with 'row-alt-fill', the hovered one in
 // 'row-hover-fill', the selected ones in 'selection-fill' with 'selection-color' text; of several
 // selected rows the focused one has a 'focus-color' outline
 procedure DrawUITable(table:TUITable);
  var
   r,cell:TRect;
   font:TFontHandle;
   scale,rowH,pos:single;
   textColor,selColor,lineColor,c:cardinal;
   headerBottom,rowsRight,first,place,row,col,y,base,pad,tri,x,cx1,cx2:integer;

  // the columns are clipped by the rows' width (the scrollbar keeps its place)
  function ColumnRect(col:integer;y1,y2:integer):TRect;
   begin
    result.Left:=r.Left+round((table.ColumnLeft(col)-table.ScrollX)*scale);
    result.Right:=Min(rowsRight,r.Left+round((table.ColumnLeft(col)+table.ColumnWidth(col)-table.ScrollX)*scale));
    result.Top:=y1;
    result.Bottom:=y2;
   end;

  // a text that doesn't fit loses its part at cut, an ellipsis takes its place
  procedure WriteCell(const area:TRect;align:TTextAlignment;cut:TTextCut;color:cardinal;
    const text:String8;rightGap:integer);
   begin
    if (text='') or (area.Right-area.Left<=2*pad) then exit;
    gfx.clip.Rect(Rect(area.Left+pad,area.Top,area.Right-pad-rightGap,area.Bottom));
    case align of
     taRight:x:=area.Right-pad-rightGap-1;
     taCenter:x:=(area.Left+area.Right-rightGap) div 2;
     else x:=area.Left+pad;
    end;
    base:=round((area.Top+area.Bottom-1)*0.5+txt.Height(font)*0.45);
    txt.Write(font,x,base,color,txt.FitText(font,text,area.Right-area.Left-2*pad-rightGap,cut),align);
    gfx.clip.Restore;
   end;

  begin
   font:=table.StyleFont;
   scale:=table.globalScale;
   r:=table.GetClientPosOnScreen;
   r.Bottom:=r.Top+round((table.headerHeight+table.RowsHeight)*table.globalScale);
   textColor:=table.GetStyleColor('color',$FFE0E0E0);
   selColor:=table.GetStyleColor('selection-color',textColor);
   lineColor:=table.GetStyleColor('line-color',$40808080);
   pad:=round(5*scale);
   headerBottom:=r.Top+round(table.headerHeight*scale);
   rowsRight:=r.Left+round(table.RowsWidth*scale);
   // rows
   rowH:=table.rowHeight*scale;
   pos:=table.ScrollPos*scale;
   gfx.clip.Rect(Rect(r.Left,headerBottom,rowsRight,r.Bottom));
   if rowH>0 then first:=trunc(pos/rowH) else first:=table.RowCount;
   for place:=first to table.RowCount-1 do begin
    y:=headerBottom+round(place*rowH-pos);
    if y>=r.Bottom then break;
    row:=table.RowAt(place);
    c:=0;
    if table.IsSelected(row) then c:=table.GetStyleColor('selection-fill',$90406070)
    else
    if row=table.hoverRow then c:=table.GetStyleColor('row-hover-fill',0)
    else
    if odd(place) then c:=table.GetStyleColor('row-alt-fill',0);
    cell:=Rect(r.Left,y,rowsRight,headerBottom+round((place+1)*rowH-pos));
    if c<>0 then draw.FillRect(cell.Left,cell.Top,cell.Right-1,cell.Bottom-1,c);
    // several rows selected: the focused one is outlined
    if table.multiSelect and (row=table.selected) and (table.SelectedCount>1) then
     draw.Rect(cell.Left,cell.Top,cell.Right-1,cell.Bottom-1,table.GetStyleColor('focus-color',textColor));
    if table.IsSelected(row) then c:=selColor else c:=textColor;
    for col:=0 to high(table.columns) do
     WriteCell(ColumnRect(col,cell.Top,cell.Bottom),table.columns[col].align,table.columns[col].cut,c,
       table.CellText(row,col),0);
   end;
   gfx.clip.Restore;
   // header: over the column of the vertical bar too, the bar starts under it
   if headerBottom>r.Top then begin
    gfx.clip.Rect(Rect(r.Left,r.Top,r.Right,headerBottom));
    c:=table.GetStyleColor('header-fill',0);
    if c<>0 then draw.FillRect(r.Left,r.Top,r.Right-1,headerBottom-1,c);
    c:=table.GetStyleColor('header-color',textColor);
    tri:=round(table.headerHeight*scale*0.18);
    for col:=0 to high(table.columns) do begin
     cell:=ColumnRect(col,r.Top,headerBottom);
     if cell.Right<=cell.Left then continue;
     if col=table.hoverColumn then
      draw.FillRect(cell.Left,cell.Top,cell.Right-1,cell.Bottom-2,table.GetStyleColor('header-hover-fill',0));
     if col=table.sortColumn then begin
      // a triangle at the right edge: up - ascending, down - descending
      cx2:=cell.Right-pad;
      cx1:=cx2-2*tri;
      y:=(cell.Top+cell.Bottom) div 2;
      if table.sortDescending then
       draw.FillTriangle(cx1,y-tri*0.5,cx2,y-tri*0.5,(cx1+cx2)*0.5,y+tri*0.5,c,c,c)
      else
       draw.FillTriangle(cx1,y+tri*0.5,cx2,y+tri*0.5,(cx1+cx2)*0.5,y-tri*0.5,c,c,c);
      WriteCell(cell,table.columns[col].align,TTextCut.atEnd,c,table.columns[col].caption,2*tri+pad);
     end else
      WriteCell(cell,table.columns[col].align,TTextCut.atEnd,c,table.columns[col].caption,0);
     if col<high(table.columns) then
      draw.Line(cell.Right-0.5,cell.Top+3*scale,cell.Right-0.5,cell.Bottom-3*scale,lineColor);
    end;
    draw.Line(r.Left,headerBottom-0.5,r.Right,headerBottom-0.5,lineColor);
    gfx.clip.Restore;
   end;
  end;

 procedure DrawUIComboBox(x1,y1,x2,y2:integer;combo:TUIComboBox;context:TContext);
  var
   st:string8;
   i,cx,cy,pad,arrowW,arrowH:integer;
   c:cardinal;
   ts:TTextStyle;
  begin
   with combo do begin
    ts:=ResolveTextStyle(combo,context,ThemeColor('text',clBlack));
    pad:=round(5*globalScale);
    arrowW:=Max(1,round(4*globalScale));
    arrowH:=Max(1,round(2*globalScale));
    cx:=x2-pad-arrowW;
    cy:=(y1+y2+1-Max(1,round(globalScale))) div 2;
    c:=GetBlendedStyleColor('arrow-color',ts.color);
    if frame.flags.visible then arrowH:=-arrowH;
    if (curItem>=0) and (curItem<=high(items)) then st:=items[curItem]
     else st:=defaultText;
    if (st<>'') and (cx-arrowW-pad>x1+pad) then begin
     gfx.clip.Rect(Rect(x1+pad,y1+1,cx-arrowW-pad,y2));
     ts.align:=taLeft;
     WriteStyled(ts,x1+pad,round((y1+y2)*0.5+txt.Height(ts.font)*0.45),st);
     gfx.clip.Restore;
    end;
    gfx.clip.Rect(Rect(x1,y1,x2+1,y2+1));
    for i:=0 to Max(1,round(globalScale))-1 do begin
     draw.Line(cx,cy+arrowH+i,cx-arrowW,cy-arrowH+i,c);
     draw.Line(cx,cy+arrowH+i,cx+arrowW,cy-arrowH+i,c);
    end;
    gfx.clip.Restore;
   end;
  end;

 // 'box-shadow: <color> [dx dy [blur [spread]]]' or 'none'; logical units -> box pixels
 procedure ResolveBoxShadow(const st:String8;scale:single;out shadow:TBoxShadow);
  var
   parts:Strings8;
   i,n:integer;
  begin
   FillChar(shadow,sizeof(shadow),0);
   if (st='') or SameText(st,'none') then exit;
   parts:=st.Split(' ');
   n:=0;
   for i:=0 to high(parts) do
    if parts[i].Trim<>'' then begin
     parts[n]:=parts[i].Trim; inc(n);
    end;
   if n=0 then exit;
   shadow.color:=ParseStyleColor(ExpandToken(parts[0]));
   if shadow.color shr 24=0 then begin
    shadow.color:=0; exit;
   end;
   if n>=3 then begin
    shadow.dx:=ParseStyleNumber(parts[1])*scale;
    shadow.dy:=ParseStyleNumber(parts[2])*scale;
   end;
   if n>=4 then shadow.blur:=Max(ParseStyleNumber(parts[3])*scale,0);
   if n>=5 then shadow.spread:=ParseStyleNumber(parts[4])*scale;
  end;

 // The blur is a piecewise linear falloff: full color inside, half at the shifted box edge,
 // zero at blur/2 outside; corners are fans. The core is not filled under the box itself,
 // except a strip of the corner radius - the box covers the rest.
 procedure DrawBoxShadow(const box:TStyleBox);
  const
   CORNER_STEPS=6;
   MAX_VERTICES=2*(4+4*CORNER_STEPS)*6+4*6;
  var
   cnt:integer;
   col,half,none:cardinal;
   b2,radius,sp:single;
   mx1,my1,mx2,my2,ix1,iy1,ix2,iy2,c:single;
   vrt:array[0..MAX_VERTICES-1] of TVertex;
  procedure Add(x,y:single;color:cardinal);
   begin
    vrt[cnt].Init(x,y,0,color);
    inc(cnt);
   end;
  procedure Quad(x1,y1,x2,y2,x3,y3,x4,y4:single;c1,c2:cardinal); // edge 1-2 in c1, 3-4 in c2
   begin
    Add(x1,y1,c1); Add(x2,y2,c1); Add(x3,y3,c2);
    Add(x1,y1,c1); Add(x3,y3,c2); Add(x4,y4,c2);
   end;
  procedure Fill(x1,y1,x2,y2:single);
   begin
    if (x2>x1) and (y2>y1) then Quad(x1,y1,x2,y1,x2,y2,x1,y2,col,col);
   end;
  // A band from distance d1 (color c1) to d2 (color c2) around the core box
  procedure Band(d1,d2:single;c1,c2:cardinal);
   procedure Corner(cx,cy,a:single);
    var
     k:integer;
     a0,a1:single;
    begin
     for k:=0 to CORNER_STEPS-1 do begin
      a0:=a+k*(Pi/2)/CORNER_STEPS;
      a1:=a0+(Pi/2)/CORNER_STEPS;
      Quad(cx+cos(a0)*d1,cy+sin(a0)*d1,cx+cos(a1)*d1,cy+sin(a1)*d1,
           cx+cos(a1)*d2,cy+sin(a1)*d2,cx+cos(a0)*d2,cy+sin(a0)*d2,c1,c2);
     end;
    end;
   begin
    Quad(ix1,iy1-d1,ix2,iy1-d1,ix2,iy1-d2,ix1,iy1-d2,c1,c2); // top
    Quad(ix2+d1,iy1,ix2+d1,iy2,ix2+d2,iy2,ix2+d2,iy1,c1,c2); // right
    Quad(ix2,iy2+d1,ix1,iy2+d1,ix1,iy2+d2,ix2,iy2+d2,c1,c2); // bottom
    Quad(ix1-d1,iy2,ix1-d1,iy1,ix1-d2,iy1,ix1-d2,iy2,c1,c2); // left
    Corner(ix1,iy1,Pi);
    Corner(ix2,iy1,Pi*1.5);
    Corner(ix2,iy2,0);
    Corner(ix1,iy2,Pi*0.5);
   end;
  begin
   col:=box.shadow.color;
   if col shr 24=0 then exit;
   half:=(col and $FFFFFF) or ((col shr 25) shl 24);
   none:=col and $FFFFFF;
   // the box in vertex coordinates (pixel edges), the core: the shifted box grown by the
   // spread and shrunk by blur/2
   with box.rect do begin
    mx1:=Left-0.5; my1:=Top-0.5;
    mx2:=Right-0.5; my2:=Bottom-0.5;
   end;
   b2:=box.shadow.blur/2;
   sp:=box.shadow.spread;
   ix1:=mx1+box.shadow.dx+b2-sp; ix2:=mx2+box.shadow.dx-b2+sp;
   iy1:=my1+box.shadow.dy+b2-sp; iy2:=my2+box.shadow.dy-b2+sp;
   if ix2<ix1 then begin c:=(ix1+ix2)/2; ix1:=c; ix2:=c; end;
   if iy2<iy1 then begin c:=(iy1+iy2)/2; iy1:=c; iy2:=c; end;
   cnt:=0;
   if b2>=0.5 then begin
    Band(0,b2,col,half);
    Band(b2,box.shadow.blur,half,none);
   end;
   // the core minus the box (inset by the radius)
   radius:=box.radii.MaxRadius;
   mx1:=mx1+radius; my1:=my1+radius;
   mx2:=mx2-radius; my2:=my2-radius;
   if (mx2<=ix1) or (mx1>=ix2) or (my2<=iy1) or (my1>=iy2) then
    Fill(ix1,iy1,ix2,iy2)
   else begin
    Fill(ix1,iy1,ix2,my1); // above
    Fill(ix1,my2,ix2,iy2); // below
    Fill(ix1,Max(iy1,my1),mx1,Min(iy2,my2)); // left
    Fill(mx2,Max(iy1,my1),ix2,Min(iy2,my2)); // right
   end;
   if cnt>0 then draw.TrgList(@vrt[0],cnt div 3,nil);
  end;

 function LerpRadii(const a,b:TCornerRadii;v:single):TCornerRadii;
  begin
   result.topLeft:=Lerp(a.topLeft,b.topLeft,v);
   result.topRight:=Lerp(a.topRight,b.topRight,v);
   result.bottomRight:=Lerp(a.bottomRight,b.bottomRight,v);
   result.bottomLeft:=Lerp(a.bottomLeft,b.bottomLeft,v);
  end;

 // Each radius scaled by k, then grown by d (only rounded corners grow; never below 0)
 function AdjustRadii(const r:TCornerRadii;k,d:single):TCornerRadii;
  function One(v:single):single;
   begin
    v:=v*k;
    if v>0 then result:=Max(v+d,0) else result:=0;
   end;
  begin
   result.topLeft:=One(r.topLeft);
   result.topRight:=One(r.topRight);
   result.bottomRight:=One(r.bottomRight);
   result.bottomLeft:=One(r.bottomLeft);
  end;

 // 'radius' as declared for a state ('' = not declared)
 function ParseRadii(const s:String8;out r:TCornerRadii):boolean;
  begin
   result:=(s<>'') and ParseStyleRadii(s,r);
  end;

 // edge() band width is in logical units in styles
 function ScaleFill(const f:TFill;scale:single):TFill;
  begin
   result:=f;
   if result.kind=fkEdge then result.p0.x:=result.p0.x*scale;
  end;

{ TStyleBox }

 function TStyleBox.IsEmpty:boolean;
  begin
   result:=fill.IsEmpty and border.IsEmpty and (radii.MaxRadius=0) and (borderWidth=0) and
     (imageCount=0) and (shade.count=0) and not shade.fill.IsVisible;
  end;

 function TStyleBox.ContentRect:TRect;
  var
   d:integer;
  begin
   result:=rect;
   if outerBorder then exit;
   d:=trunc(reserve+0.99); // whole pixels, rounded up
   result.Inflate(-d,-d);
  end;

 // A 'background-image' texture of the element: memoized by the default drawer's context
 // ('file:' images); with a context of another drawer only the 'tex:' ones are available
 function BoxImage(element:TUIElement;const src:String8):TTexture;
  begin
   if (element.styleContext=nil) or (element.styleContext is TContext) then
    exit(PrepareContext(element).GetImage(src));
   if src.StartsWith('file:',true) then exit(nil);
   result:=ResolveStyleImage(src);
  end;

 // widgetDefaults - the default drawer's look of a plain button: a default fill and shade,
 // derived state fills
 procedure ResolveBox(element:TUIElement; out box:TStyleBox; widgetDefaults:boolean);
  const
   IMAGE_STATES:array[0..3] of TElementState=
     (TElementState.Hover,TElementState.Checked,TElementState.Pressed,TElementState.Disabled);
  var
   scale,w:single;
   isButton:boolean;
   fillDef,f:TFill;
   st:TStateWeights;
   i:integer;
   baseImage:String8;
   s:TElementState;
   r:TCornerRadii;
  function StateFill(const state,key:String8;out f:TFill):boolean;
   begin
    result:=ParseStyleFill(element.GetStateStyleValue(state,key),f);
    if result then f:=ScaleFill(f,scale);
   end;
  // Add a state image layer: same image -> blend tint only, other image -> cross-fade layer
  procedure AddImageState(const state:String8;v:single);
   var
    src:String8;
    tex:TTexture;
    tint:cardinal;
   begin
    // requested even when the state is inactive: preloads it, no file load on the first hover
    src:=element.GetStateStyleValue(state,'background-image',baseImage);
    tex:=BoxImage(element,src);
    if (v<=0) or (tex=nil) then exit;
    with box do begin
     tint:=element.GetStateStyleColor(state,'background-tint',images[imageCount-1].tint);
     if tex=images[imageCount-1].tex then begin
      images[imageCount-1].tint:=Color.Mix(images[imageCount-1].tint,tint,v);
      exit;
     end;
     if imageCount>high(images) then exit;
     images[imageCount].tex:=tex;
     images[imageCount].tint:=tint;
     images[imageCount].weight:=v;
     inc(imageCount);
    end;
   end;
  // Derived state colors of a plain button without its own state fill
  function DerivedFill(const state:String8;const cur:TFill;out f:TFill):boolean;
   begin
    result:=true;
    if state='hover' then f:=cur.Add($101010) else
    if (state='checked') or (state='pressed') then f:=cur.Sub($282020) else
    if state='disabled' then f:=cur.MixWith(ThemeColor('surface-alt',$FFA0A0A0),0.5) else
     result:=false;
   end;
  procedure ResolveButtonFocus(button:TUIButton);
   var
    focused:boolean;
    color:cardinal;
   begin
    if not button.IsEnabled then exit;
    focused:=FocusedElement=button;
    if focused then begin
     if (button.GetStateStyleValue('focused','border-color')<>'') or
        (button.GetStateStyleValue('focused','border-width')<>'') then exit;
    end else
     if not button.default or (FocusedElement is TUIButton) then exit;
    color:=button.GetStyleColor('focus-color',ThemeColor('focus',$80FFFF80));
    if color shr 24=0 then exit;
    box.border.Init(TFill.Solid(color));
    if box.borderWidth<=0 then box.borderWidth:=1;
   end;
  begin
   FillChar(box,sizeof(box),0);
   box.rect:=element.globalRect;
   scale:=element.globalScale;
   box.scale:=scale;
   box.moveBlend:=element.shape<>TUIShape.shapeEmpty;
   // Plain/toggle buttons (not checkbox/radio/combo) have a default box and derived state colors
   isButton:=widgetDefaults and IsStandardButton(element);

   // Base values
   if isButton then fillDef:=TFill.Solid(defaultBtnColor)
    else fillDef:=TFill.None;
   box.fill.Init(ScaleFill(element.GetBaseStyleFill('fill',fillDef),scale));
   box.border.Init(ScaleFill(element.GetBaseStyleFill('border-color',TFill.None),scale));
   if not ParseRadii(ResolveBlockAttrBase(element.style,'radius'),box.radii) then box.radii:=TCornerRadii.All(0);
   box.borderWidth:=element.GetBaseStyleNumber('border-width');
   ResolveBoxShadow(element.GetStyleValue('box-shadow'),scale,box.shadow);

   // Background image: base layer + state layers (cross-fade)
   baseImage:=element.GetStyleValue('background-image');
   if baseImage<>'' then begin
    box.images[0].tex:=BoxImage(element,baseImage);
    if box.images[0].tex<>nil then begin
     box.images[0].tint:=element.GetBaseStyleColor('background-tint',clNeutral);
     box.images[0].weight:=1;
     box.imageCount:=1;
     for s in IMAGE_STATES do
      AddImageState(ElementStateNames[s],element.StateWeight(s));
     box.imageStretch:=SameText(element.GetStyleValue('background-size','auto'),'stretch');
     box.imageTopLeft:=SameText(element.GetStyleValue('background-position','center'),'top-left');
     box.imageOfs.x:=element.GetBlendedStyleNumber('background-offset-x')*scale;
     box.imageOfs.y:=element.GetBlendedStyleNumber('background-offset-y')*scale;
    end;
   end;
   // Shade over the fill: procedural buttons have a light-to-dark one by default
   // (a skin has its own look baked in)
   if isButton and (box.imageCount=0) then fillDef:=TFill.Linear(180,$30FFFFFF,$30000000)
    else fillDef:=TFill.None;
   box.shade.Init(ScaleFill(element.GetBaseStyleFill('fill-shade',fillDef),scale));

   // the content does not move when a state has a thicker border
   box.reserve:=box.borderWidth;
   for s:=low(TElementState) to high(TElementState) do
    box.reserve:=Max(box.reserve,element.GetStateStyleNumber(ElementStateNames[s],'border-width',0));
   // States in priority order, layered; a button state without its own fill gets a derived one
   // ('checked' looks pressed)
   st:=element.BlendStates;
   for i:=0 to high(st) do begin
    w:=st[i].weight;
    if StateFill(st[i].name,'fill',f) then box.fill.Blend(f,w)
     else if isButton and DerivedFill(st[i].name,box.fill.fill,f) then box.fill.Blend(f,w);
    if StateFill(st[i].name,'border-color',f) then box.border.Blend(f,w);
    if StateFill(st[i].name,'fill-shade',f) then box.shade.Blend(f,w);
    if ParseRadii(element.GetStateStyleValue(st[i].name,'radius'),r) then box.radii:=LerpRadii(box.radii,r,w);
    box.borderWidth:=Lerp(box.borderWidth,element.GetStateStyleNumber(st[i].name,'border-width',box.borderWidth),w);
   end;
   // Recolor the same contour as the face. Image skins define their own focus appearance.
   if isButton and (box.imageCount=0) then ResolveButtonFocus(TUIButton(element));
   // logical units -> pixels
   box.radii:=AdjustRadii(box.radii,scale,0);
   box.borderWidth:=box.borderWidth*scale;
   box.reserve:=box.reserve*scale;
   // no border: also a transparent one, which would cut the fill
   if (box.borderWidth<=0) or (box.border.IsSingle and (box.border.fill.kind=fkSolid) and
      (box.border.fill.stops[0].color shr 24=0)) then begin
    box.border.Init(TFill.None);
    box.borderWidth:=0;
   end;
  end;

 procedure ResolveStyleBox(element:TUIElement; out box:TStyleBox);
  begin
   ResolveBox(element,box,false);
  end;

 procedure ResolveStyleBox(element:TUIElement; const part:String8; const rect:TRect;
   const weights:TElementStateWeights; out box:TStyleBox);
  var
   scale:single;
   s:TElementState;
   r:TCornerRadii;
  begin
   FillChar(box,sizeof(box),0);
   box.rect:=rect;
   scale:=element.globalScale;
   box.scale:=scale;
   box.moveBlend:=element.shape<>TUIShape.shapeEmpty;
   box.fill:=element.GetBlendedPartFill(part,'fill',weights,TFill.None);
   box.border:=element.GetBlendedPartFill(part,'border-color',weights,TFill.None);
   box.shade:=element.GetBlendedPartFill(part,'fill-shade',weights,TFill.None);
   box.fill.ScaleEdge(scale);
   box.border.ScaleEdge(scale);
   box.shade.ScaleEdge(scale);
   box.borderWidth:=element.GetBlendedPartNumber(part,'border-width',weights,0);
   box.reserve:=ParseStyleNumber(ResolvePartAttr(element.style,part,'','border-width'));
   if not ParseRadii(ResolvePartAttr(element.style,part,'','radius'),box.radii) then
    box.radii:=TCornerRadii.All(0);
   for s:=low(TElementState) to high(TElementState) do begin
    box.reserve:=Max(box.reserve,ParseStyleNumber(
      ResolvePartAttr(element.style,part,ElementStateNames[s],'border-width')));
    if (weights[s]>0) and ParseRadii(ResolvePartAttr(element.style,part,ElementStateNames[s],'radius'),r) then
     box.radii:=LerpRadii(box.radii,r,weights[s]);
   end;
   // the shadow of the part (no state blending)
   ResolveBoxShadow(ResolvePartAttr(element.style,part,'','box-shadow'),scale,box.shadow);
   box.radii:=AdjustRadii(box.radii,scale,0);
   box.borderWidth:=box.borderWidth*scale;
   box.reserve:=box.reserve*scale;
   if (box.borderWidth<=0) or (box.border.IsSingle and (box.border.fill.kind=fkSolid) and
      (box.border.fill.stops[0].color shr 24=0)) then begin
    box.border.Init(TFill.None);
    box.borderWidth:=0;
   end;
  end;

 // Fill, shade and border of a box rect x1..y2 (pixel-inclusive); outer - the border lies
 // outside the rect
 procedure DrawBoxBlock(x1,y1,x2,y2:integer;const radii:TCornerRadii;w:single;
   fill,border,shade:TBlendedFill;outer:boolean;layers:TStyleBoxLayers);
  var
   i,bw:integer;
   c:cardinal;
   plain:boolean;
  // A shape fill without a border
  procedure FillOne(const f:TFill);
   begin
    if not f.IsVisible then exit;
    if plain then draw.FillRect(x1,y1,x2,y2,f)
     else draw.RoundRect(x1,y1,x2,y2,radii,0,TFill.None,f);
   end;
  // The fill, its cross-fade layers and the shade. Only the base fill goes in the blMove
  // mode (render to a transparent target): layers over it must blend
  procedure FillShapes;
   var
    i:integer;
   begin
    FillOne(fill.fill);
    if (fill.count=0) and (shade.count=0) and not shade.fill.IsVisible then exit;
    RestoreBlendMode;
    for i:=0 to fill.count-1 do FillOne(fill.Layer(i));
    FillOne(shade.fill);
    for i:=0 to shade.count-1 do FillOne(shade.Layer(i));
   end;
  procedure DrawBorder(const f:TFill);
   begin
    if not f.IsVisible then exit;
    if outer then
     draw.RoundRect(x1-w,y1-w,x2+w,y2+w,AdjustRadii(radii,1,w),w,f,TFill.None)
    else
     draw.RoundRect(x1,y1,x2,y2,radii,w,f,TFill.None);
   end;
  begin
   if not (TStyleBoxLayer.Background in layers) then begin
    fill.Init(TFill.None); shade.Init(TFill.None);
   end;
   if (w<=0) or not (TStyleBoxLayer.Border in layers) then begin
    border.Init(TFill.None); w:=0;
   end;
   // A shade over a solid fill is one gradient: the shade stops composited over the fill color
   // (exact, the shader interpolates premultiplied). The default button stays one call.
   if (fill.count=0) and (shade.count=0) and (fill.fill.kind=fkSolid) and
      shade.fill.IsVisible and (shade.fill.ramp=nil) then begin
    c:=fill.fill.stops[0].color;
    fill.Init(shade.fill);
    for i:=0 to fill.fill.stopCount-1 do
     fill.fill.stops[i].color:=Color.Blend(c,fill.fill.stops[i].color);
    shade.Init(TFill.None);
   end;
   // pixel rectangles with a solid border: the cheap path without the shape shader
   // (edge fills need the shape distance, FillRect has none)
   plain:=(radii.MaxRadius<=1) and (border.count=0) and (border.fill.kind in [fkNone,fkSolid]) and
     not fill.HasEdge and not shade.HasEdge;
   if plain then begin
    FillShapes;
    if border.fill.kind=fkSolid then begin
     c:=border.fill.stops[0].color;
     bw:=round(w);
     if c<>0 then
      if outer then begin
       for i:=0 to bw-1 do
        draw.Rect(x1-1-i,y1-1-i,x2+1+i,y2+1+i,c)
      end else begin
       for i:=0 to bw-1 do
        draw.Rect(x1+i,y1+i,x2-i,y2-i,c)
      end;
    end;
    exit;
   end;
   // one shader call for the usual case: fill + an opaque border, no layers and no shade.
   // The shader puts the fill inside the border, so a translucent border goes the layered
   // way: over the fill, as the other paths draw it (CSS background-clip: border-box)
   if not outer and (fill.count=0) and (border.count=0) and not border.HasAlpha and
      not shade.fill.IsVisible and (shade.count=0) then begin
    draw.RoundRect(x1,y1,x2,y2,radii,w,border.fill,fill.fill);
    exit;
   end;
   // layered: fills, the shade, then the border over them
   FillShapes;
   if w>0 then begin
    DrawBorder(border.fill);
    for i:=0 to border.count-1 do DrawBorder(border.Layer(i));
   end;
  end;

 procedure DrawBoxImages(const box:TStyleBox);
  var
   i:integer;
   tint:cardinal;
   w,h,cx,cy,dx,dy,scale:single;
   x1,y1,x2,y2:integer;
  begin
   x1:=box.rect.Left; x2:=box.rect.Right-1;
   y1:=box.rect.Top; y2:=box.rect.Bottom-1;
   dx:=box.imageOfs.x; dy:=box.imageOfs.y;
   scale:=box.scale;
   for i:=0 to box.imageCount-1 do begin
    tint:=box.images[i].tint;
    if box.images[i].weight<1 then tint:=Color.Scale(tint,box.images[i].weight);
    if box.imageStretch then
     draw.Scaled(x1-0.5+dx,y1-0.5+dy,x2+0.5+dx,y2+0.5+dy,box.images[i].tex,tint)
    else begin
     // auto: native size in logical units (scaled by globalScale), centered by default or anchored at the top left
     w:=box.images[i].tex.width*scale; h:=box.images[i].tex.height*scale;
     if box.imageTopLeft then begin
      cx:=x1+dx+w/2; cy:=y1+dy+h/2;
     end else begin
      cx:=(x1+x2+1)/2+dx; cy:=(y1+y2+1)/2+dy;
     end;
     draw.Image(cx-w/2,cy-h/2,scale,box.images[i].tex,tint,0,0);
    end;
   end;
  end;

 procedure DrawStyleBox(const box:TStyleBox; layers:TStyleBoxLayers);
  begin
   if TStyleBoxLayer.Shadow in layers then DrawBoxShadow(box); // under the box
   if box.IsEmpty or (layers*[TStyleBoxLayer.Background,TStyleBoxLayer.Border]=[]) then exit;
   // This is important for drawing large semi-transparent areas on a transparent background
   // (render to texture) to avoid duplicate alpha blending (resulting in alpha=sqr(alpha))
   if transpBgnd and box.moveBlend and (TStyleBoxLayer.Background in layers) and
      (box.fill.HasAlpha or (box.imageCount>0)) then begin
    gfx.target.BlendMode(blMove);
    blendModeChanged:=true;
   end;
   with box.rect do
    DrawBoxBlock(Left,Top,Right-1,Bottom-1,box.radii,box.borderWidth,box.fill,box.border,box.shade,
      box.outerBorder,layers);
   if (TStyleBoxLayer.Background in layers) and (box.imageCount>0) then DrawBoxImages(box);
   RestoreBlendMode;
  end;

 // Inner (client) block: 'inner-fill', 'inner-border-color', 'inner-radius' (the outer radii
 // by default), 'inner-border-width' (the outer one by default); no states, no shade
 procedure DrawInnerBlock(element:TUIElement;const box:TStyleBox);
  var
   fill,border,none:TBlendedFill;
   radii:TCornerRadii;
   w:single;
   r:TRect;
   d:integer;
  begin
   fill.Init(ScaleFill(element.GetBaseStyleFill('inner-fill',TFill.None),box.scale));
   border.Init(ScaleFill(element.GetBaseStyleFill('inner-border-color',TFill.None),box.scale));
   if fill.IsEmpty and border.IsEmpty then exit;
   none.Init(TFill.None);
   if ParseRadii(ResolveBlockAttrBase(element.style,'inner-radius'),radii) then
    radii:=AdjustRadii(radii,box.scale,0)
   else
    radii:=box.radii;
   w:=element.GetBaseStyleNumber('inner-border-width',box.borderWidth/box.scale)*box.scale;
   r:=element.GetClientPosOnScreen;
   d:=round(w);
   DrawBoxBlock(r.Left-d,r.Top-d,r.Right-1+d,r.Bottom-1+d,radii,w,fill,border,none,false,
     [TStyleBoxLayer.Background,TStyleBoxLayer.Border]);
  end;

 function DrawElementBox(element:TUIElement):TRect;
  var
   box:TStyleBox;
  begin
   ResolveStyleBox(element,box);
   DrawStyleBox(box);
   DrawInnerBlock(element,box);
   result:=box.ContentRect;
  end;

 // Common box path of the default drawer; sets context.skinned when a background-image was drawn
 procedure DrawCommonStyle(element:TUIElement;context:TContext;outerBorder:boolean=false);
  var
   box:TStyleBox;
  begin
   ResolveBox(element,box,true);
   box.outerBorder:=outerBorder;
   DrawStyleBox(box);
   context.skinned:=(box.imageCount>0) and not box.IsEmpty;
   DrawInnerBlock(element,box);
  end;

 // Default UI drawer
 procedure DrawDefaultUI(element:TUIElement;drawButtonCaption:boolean);
  var
   x1,y1,x2,y2:integer;
   context:TContext;
  begin
   context:=PrepareContext(element);
   if IsStandardButton(element) then begin
    // Buttons use scroll to move all children as a group. Assign absolutely.
    element.scroll.X:=0;
    element.scroll.Y:=-Max(element.StateWeight(TElementState.Pressed),element.StateWeight(TElementState.Checked))*
      element.GetStyleNumber('content-press-offset',1);
   end;
   DrawCommonStyle(element,context,element is TUIListBox);

   with element.globalrect do begin
    x1:=Left; x2:=right-1;
    y1:=top; y2:=bottom-1;
   end;

   // Plain container - fill plus frame
   if element.ClassType=TUIElement then
    DrawUIElement(element,x1,y1,x2,y2,context)
   else
   // Label
   if element is TUILabel then
    DrawUILabel(element as TUILabel)
   else
   // Button, toggle button (tabs, segmented controls: toggled=pressed)
   if IsStandardButton(element) then
    DrawUIButton(element as TUIButton,x1,y1,x2,y2,context,drawButtonCaption)
   else
   if element is TUICheckbox then
    DrawUICheckbox(element as TUICheckbox,x1,y1,x2,y2)
   else
   // Frame
   if (element.ClassType=TUIFrame) or (element is TUIComboPopup) then begin
    if (element.ClassType=TUIFrame) or (element.GetBaseStyleNumber('border-width')=0) then
     DrawUIFrame(element as TUIFrame,x1,y1,x2,y2);
   end
   else
   // Arbitrary image
   if element.ClassType=TUIImage then
    DrawUIImage(element as TUIImage,x1,y1,x2,y2,context)
   else
   // popup hint
   if element is TUIHint then
    DrawUIHint(element as TUIHint,x1,y1,x2,y2)
   else
   // Window
   if element is TUIWindow then
    DrawUIWindow(element as TUIWindow,x1,y1,x2,y2,context)
   else
   // Scrollbar
   if element.ClassType=TUIScrollBar then
    DrawUIScrollbar(element as TUIScrollBar,x1,y1,x2,y2)
   else
   if element is TUISlider then
    DrawUISlider(element as TUISlider,x1,y1,x2,y2)
   else
   // EditBox
   if element is TUIEditBox then
    DrawUIEditBox(element as TUIEditBox,x1,y1,x2,y2)
   else
   // ListBox
   if element is TUIListBox then
    DrawUIListBox(element as TUIListBox,x1,y1,x2,y2)
   else
   if element is TUITable then
    DrawUITable(element as TUITable)
   else
   // Combo box
   if element is TUIComboBox then
    DrawUIComboBox(x1,y1,x2,y2,element as TUIComboBox,context)
   else
   // Popup menu: the panel is drawn by the common box path
   if element is TUIMenuItem then
    DrawUIMenuItem(element as TUIMenuItem,context)
   else
   // Menu bar: the bar itself is just the box
   if element is TUIMenuHeading then
    DrawUIMenuHeading(element as TUIMenuHeading,context)
   else
   if element is TUIMenuSeparator then
    DrawUIMenuSeparator(element as TUIMenuSeparator,x1,y1,x2,y2);
   {else
    DrawUIElement(element,x1,y1,x2,y2);}
  end;

 procedure DefaultDrawer(element:TUIElement);
  begin
   DrawDefaultUI(element);
  end;

 function ResolveUITextStyle(element:TUIElement;defColor:cardinal;
   defAlign:TTextAlignment;defOptions:cardinal;
   defHoverColor:cardinal;defDisabledColor:cardinal;defPressOfsY:single):TUITextStyle;
  var context:TContext; temporary:boolean;
  begin
   // Reading parent text must not destroy another drawer's private context.
   temporary:=(element.styleContext<>nil) and not (element.styleContext is TContext);
   if temporary then context:=TContext.Create
    else context:=PrepareContext(element);
   try
    result:=ResolveTextStyle(element,context,defColor,defAlign,defOptions,
      defHoverColor,defDisabledColor,defPressOfsY);
   finally
    if temporary then context.Free;
   end;
  end;

 function ResolveStockCaptionStyle(element:TUIElement):TUITextStyle;
  begin
   if element is TUILabel then
    exit(ResolveUITextStyle(element,ThemeColor('text',$FF808080),TUILabel(element).align));
   // The button's scroll already moves the caption together with its children.
   result:=ResolveUITextStyle(element,ThemeColor('text',clBlack),taCenter,0,0,ThemeColor('text-muted',0));
  end;

 procedure WriteUIText(const style:TUITextStyle;x,y:single;const text:String8;targetWidth:integer);
  begin
   WriteStyled(style,x,y,text,targetWidth);
  end;

{ TContext }

destructor TContext.Destroy;
 var
  i:integer;
 begin
  for i:=0 to high(imgTex) do FreeImage(imgTex[i]);
  inherited;
 end;

function TContext.GetImage(const src:String8):TTexture;
 var
  i,n:integer;
 begin
  if not src.StartsWith('file:',true) then exit(ResolveStyleImage(src)); // weak reference, no memo
  for i:=0 to high(imgSrc) do
   if imgSrc[i]=src then exit(imgTex[i]);
  result:=ResolveStyleImage(src);
  if result=nil then exit; // not available yet: retry next frame
  n:=length(imgSrc);
  SetLength(imgSrc,n+1);
  SetLength(imgTex,n+1);
  imgSrc[n]:=src;
  imgTex[n]:=result;
 end;

const
 INPUT_BOX_STYLE='border-width:1; radius:3; border-color:&control-border; fill:&input; '+
   ':hover { border-color:&focus; } :focused { border-color:&focus; } '+
   ':disabled { fill:&surface-alt; border-color:&control-border; color:&text-muted; }';

initialization
 imageLock.Init('StyleImages',820);
 RegisterUIStyle(0,DefaultDrawer,'Default');
 StyleImageResolver:=ResolveFillImage;
 TUIButton.SetDefault('proceduralButtonChrome',true);
 // Inset the hard shadow by the corner radius so only one pixel shows below the rounded plate.
 TUIButton.SetDefault('styleInfo','fill:&control; fill-shade:linear(180deg,$16FFFFFF,$18000000); '+
   'radius:3; border-width:1; border-color:$33000000; border-light:0; border-dark:0; '+
   'box-shadow:&shadow 0 4 0 -3; text-shadow:&button-text-shadow 1 1; '+
   ':checked { fill:&accent; color:&accent-text; box-shadow:none; text-shadow:&shadow 1 1; } '+
   ':pressed { fill-shade:linear(180deg,$18000000,$0AFFFFFF); box-shadow:none; } '+
   ':disabled { fill:&surface-alt; color:&text-muted; fill-shade:none; box-shadow:none; text-shadow:none; }');
 TUICheckBox.SetDefault('proceduralButtonChrome',false);
 TUICheckBox.SetDefault('disabledEffect','emboss');
 TUICheckBox.SetDefault('styleInfo','border-color:&control-border; tick-color:&text; disabled-effect:none; '+
   ':hover { border-color:&text-muted; } '+
   ':disabled { color:&text-muted; border-color:&text-muted; tick-color:&text-muted; }');
 TUIComboBox.SetDefault('proceduralButtonChrome',false);
 TUIComboBox.SetDefault('styleInfo',INPUT_BOX_STYLE);
 TUIComboPopup.SetDefault('styleInfo','fill:&surface-alt; border-color:&control-border; border-width:1; '+
   'radius:3; box-shadow:&shadow 2 3 4');
 TUIMenuItem.SetDefault('proceduralButtonChrome',false);
 TUIMenuItem.SetDefault('disabledEffect','emboss');
 TUIEditBox.SetDefault('styleInfo',INPUT_BOX_STYLE+
   'placeholder-color:&text-muted; selection-fill:&accent; selection-color:&accent-text; '+
   'caret-color:&focus; caret-width:1.5');
 Styles['edge-scrollbar']:='variant:flat; color:&text-muted; track-color:0; '+
   'active-color:&focus; slider-width:0.4; slider-align:end; radius:0.5; '+
   ':hover { slider-width:0.9; color:&text; track-color:&overlay; }';
 TUIScrollBar.SetDefault('styleInfo','color:&control-border; track-color:&surface-alt; active-color:&focus; '+
   ':hover { color:&text-muted; }');
 TUISlider.SetDefault('styleInfo','color:&control-border; track-color:&surface-alt; fill-color:&accent; '+
   'knob-width:8; radius:0.3; :hover { color:&text-muted; } :pressed { color:&focus; } '+
   ':disabled { color:&surface-alt; fill-color:&text-muted; }');
 TUIPopupMenu.SetDefault('styleInfo','fill:&surface-alt; border-color:&border-dark; border-width:1; radius:3; '+
   'color:&text; box-shadow:&shadow 2 3 4');
 TUIMenuItem.SetDefault('styleInfo','radius:2; hover-time:0; '+
   ':hover { fill:&accent; color:&accent-text; }');
 TUIMenuSeparator.SetDefault('styleInfo','line-color:&border-dark');
 TUIMenuHeading.SetDefault('proceduralButtonChrome',false);
 TUIMenuBar.SetDefault('styleInfo','fill:&surface-alt; color:&text');
 TUIMenuHeading.SetDefault('styleInfo','radius:2; hover-time:0; '+
   ':hover { fill:&overlay; } :selected { fill:&accent; color:&accent-text; }');
 TUITable.SetDefault('styleInfo','fill:&surface; border-color:&border-dark; border-width:1; '+
   'color:&text; header-fill:&surface-alt; header-hover-fill:&overlay; line-color:&border-dark; '+
   'row-alt-fill:$0C808080; row-hover-fill:$20808080; selection-fill:&accent; selection-color:&accent-text');
end.

