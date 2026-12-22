// -----------------------------------------------------
// User Interface rendering block
//
// Author: Ivan Polyacov (C) 2003-2014, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)
// ------------------------------------------------------
unit Apus.Engine.UIRender;
interface
 uses Apus.Core, Apus.Engine.API, Apus.Engine.UITypes, Apus.Engine.UI;

 // Render an UI element and all its descendants (skip elements with manualDraw=true)
 procedure DrawUI(item:TUIElement);
 // Draw the elements of this subtree that have manualDraw=true
 // (recursive=false: this element only)
 procedure DrawManualUI(item:TUIElement;recursive:boolean=false);
 // Render single UI element
 procedure DrawUIElement(item:TUIElement;styleOverride:integer=-1);

 procedure BackgroundRenderBegin;
 procedure BackgroundRenderEnd;

 // fill the whole window canvas with color (a global veil, not an actual shadow)
 procedure DrawGlobalShadow(color:cardinal);

 // Register a custom style drawer (0..50). 0 is the default style and is already taken;
 // 1..9 are engine styles, 10..19 private game styles, 20..50 third-party libraries.
 procedure RegisterUIStyle(style:byte;drawer:TUIDrawer;name:string8='');

 // Get registered style drawer by ID (for backward-compat numeric style APIs)
 function GetUIStyle(n:byte):TUIDrawer;

 // Fill control rect with image (helper function)
 procedure DrawControlWithImage(c:TUIElement;img:TTexture;centered:boolean=false);

 var
  // Global variable for renderers: may contain the time elapsed since
  // the previous render (frame time), but may also contain 0
  //frameTime:int64;

  defaultHintFont:cardinal=0; // font used to show hints

 threadvar
  // Window effect capture requires a background with explicit alpha. The target starts
  // opaque violet. Use BackgroundRenderBegin/End for the base layer on this render thread.
  transpBgnd:boolean;

implementation
 uses Apus.Images, SysUtils, Types,
    Apus.EventMan, Apus.Geom2D, Apus.Engine.DefaultStyle,
  Apus.Log;

 var
  styleDrawers:array[0..50] of TUIDrawer;

 procedure DrawGlobalShadow(color:cardinal);
  begin
   draw.FillRect(0,0,window.canvasWidth,window.canvasHeight,color);
  end;

 procedure BackgroundRenderBegin;
  begin
   if transpBgnd then gfx.target.BlendMode(blMove);
  end;

 procedure BackgroundRenderEnd;
  begin
   if transpBgnd then gfx.target.BlendMode(blAlpha);
  end;

 procedure DrawUITree(item:TUIElement;manualDraw:boolean;recursive:boolean);
  var
   i,j,n,cnt:integer;
   tmp:pointer;
   r:TRect;
   list:array of TUIElement;
   clipping:boolean;
  begin
   if not item.flags.visible then exit;
   if item.layout<>nil then begin
    item.layout.Layout(item);
    item.Resize(-1,-1);
    if item is TUIScrollable then
     item.SetupScrollers;
   end;
   // Draw self first
   if (item.size.x<=0) or (item.size.y<=0) then exit;
   item.globalRect:=item.GetPosOnScreen;
{   /// TODO: alpha should be masked ONLY if semi-transparent element is drawn on an opaque background, not vice-versa.
   ///  Need to find a generic approach.
   maskChange:=(item.parent<>nil) and (item.parent.transpmode<>tmTransparent);
   maskChange:=false;
   if maskChange then gfx.target.Mask(true,false);}
   try
    // Draw element
    if item.flags.manualDraw=manualDraw then
      DrawUIElement(item);

    // Debug: Highlight with border when Ctrl+Alt+Win pressed
    if (window.shiftState and $F=sscCtrl+sscWin+sscAlt) then
     if (item=underMouse) or
        ((underMouse<>nil) and (item=underMouse.parent)) then
       with item.globalRect do begin
         if (item=underMouse) and (window.frameStartMs and $100=0) then
          draw.FillRect(left,top,right-1,bottom-1,$1800FF00);
         draw.Rect(left,top,right-1,bottom-1,$80FFFFFF xor ($FFFFFF*((CoreTime.Ticks shr 8) and 1)));
       end;
   except
    on E:Exception do begin
     Log.Force('Error drawing control '+item.name+' - '+ExceptionMsg(e));
     CoreTime.Sleep(0);
    end;
   end;

   if not recursive then exit;

   // Now prepare list of child elements to draw
   n:=length(item.children);
   cnt:=0;
   SetLength(list,n);
   for i:=0 to n-1 do
    if item.children[i].flags.visible then begin
     list[cnt]:=item.children[i];
     inc(cnt);
    end;

   // Process children elements
   if cnt>0 then begin
    // Then sort and draw the nested elements
    for i:=0 to cnt-2 do
     for j:=cnt-1 downto i+1 do
      if list[j].order<list[j-1].order then begin
       tmp:=list[j];
       list[j]:=list[j-1];
       list[j-1]:=tmp;
      end;

    clipping:=not item.flags.dontClipChildren;
    if clipping then begin
     r:=item.GetClientPosOnScreen;
     gfx.clip.Rect(r);
    end;

    for i:=0 to cnt-1 do begin
     // if the element is not clipped and its background is opaque - draw without clipping
     if clipping and list[i].flags.noParentClip and not transpBgnd then begin
      gfx.clip.Nothing;
      DrawUITree(list[i],manualDraw,true);
      gfx.clip.Restore;
     end else
      DrawUITree(list[i],manualDraw,true);
    end;

    if clipping then gfx.clip.Restore;
   end;
{   // restore the mask
   if maskChange then gfx.target.UnMask;}
  end;

 procedure DrawUI(item:TUIElement);
  begin
   DrawUITree(item,false,true);
  end;

 procedure DrawManualUI(item:TUIElement;recursive:boolean=false);
  begin
   DrawUITree(item,true,recursive);
  end;

 procedure DrawUIElement(item:TUIElement;styleOverride:integer=-1);
  var
   drawerProc:TUIDrawer;
  begin
   if styleOverride=-1 then begin
    if @item.drawer<>nil then drawerProc:=item.drawer
     else drawerProc:=styleDrawers[0];
   end else
    drawerProc:=styleDrawers[styleOverride];
   ASSERT(@drawerProc<>nil,'Style not registered: '+item.name);
   // states for ':hover {}' blocks and transitions, custom drawers included
   item.UpdateVisualState(window.frameStartMs);
   try
    drawerProc(item);
   except
    on e:Exception do raise EError.Create('Error drawing UI element: '+item.ObjInfo+' - '+ExceptionMsg(e));
   end;
  end;

 function GetUIStyle(n:byte):TUIDrawer;
  begin
   if n<=high(styleDrawers) then result:=styleDrawers[n]
    else result:=nil;
  end;

 procedure RegisterUIStyle(style:byte;drawer:TUIDrawer;name:string8='');
  begin
   ASSERT(style in [0..high(styleDrawers)]);
   styleDrawers[style]:=drawer;
   if name<>'' then Log.Msg(Format('UI style registered: %d - %s',[style,name]));
  end;

 procedure DrawControlWithImage(c:TUIElement;img:TTexture;centered:boolean=false);
  var
   r:TRect;
   scale:single;
  begin
   r:=c.GetPosOnScreen;
   if centered then begin
    scale:=c.globalScale;
    draw.RotScaled((r.left+r.right)/2,(r.top+r.bottom)/2,scale,scale,0,img);
   end else begin
    with r do draw.Scaled(left,top,right+1,bottom+1,img);
   end;
  end;

end.

