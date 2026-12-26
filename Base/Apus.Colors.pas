// Some useful operations with color (for ARGB-mode, D3D compatible)
//
// Copyright (C) 2004 Apus Software
// Author: Ivan Polyacov (cooler@tut.by, ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.Colors;
interface
uses Apus.Geom3D;

const
 InvalidColor = $0000007F;
type
 // Packed ARGB color
 TARGBColor=packed record
  case integer of
  0:(b,g,r,a:byte);
  1:(color:cardinal);
  2:(m:array[0..3] of byte);
 end;
 PARGBColor=^TARGBColor;

 Color=record
  // constructors
  class function RGB(r,g,b:cardinal):cardinal; overload; static; inline;
  class function ARGB(a,r,g,b:cardinal):cardinal; overload; static; inline;
  class function ARGBf(a,r,g,b:single):cardinal; static;
  // Hue is measured in turns; saturation and value are in 0..1.
  class function FromHSV(h,s,v:single):cardinal; static;
  // The alpha channel is ignored. For achromatic colors, keep the caller's hue.
  class procedure ToHSV(color:cardinal;var h,s,v:single); static;
  class function Gray(gray:integer):cardinal; static;
  class function GrayAlpha(alpha:single):cardinal; static; inline;
  // channel access
  class function Alpha(color:cardinal):single; static; inline;
  class function HasAlpha(color:cardinal):boolean; static; inline;
  class function Swap(color:cardinal):cardinal; static; inline;
  // arithmetic
  class function Add(c1,c2:cardinal):cardinal; static;
  class function Sub(c1,c2:cardinal):cardinal; static;
  class function Mult(c1,c2:cardinal):cardinal; static;
  // alpha manipulation
  class function Scale(color:cardinal;alpha:single):cardinal; static; inline;    // multiply alpha channel
  class function SetAlpha(color:cardinal;alpha:single):cardinal; static; inline; // replace alpha channel
  // Interpolation from c1 to c2. The weight of c2 is 0..256 (integer) or 0..1 (single).
  // Mix interpolates all four channels independently.
  class function Mix(c1,c2:cardinal;value:integer):cardinal; overload; static;
  class function Mix(c1,c2:cardinal;t:single):cardinal; overload; static;
  // Blend weights RGB by alpha, so a fade to transparent keeps the visible hue.
  class function Blend(c1,c2:cardinal;value:integer):cardinal; overload; static;
  class function Blend(c1,c2:cardinal;t:single):cardinal; overload; static;
  // Two arguments: composite foreground over background.
  class function Blend(background,foreground:cardinal):cardinal; overload; static;
  // Samples in row order (top-left, top-right, bottom-left, bottom-right), u,v in 0..1.
  class function BilinearMix(c0,c1,c2,c3:cardinal;u,v:single):cardinal; static;
  class function BilinearBlend(c0,c1,c2,c3:cardinal;u,v:single):cardinal; static;
  // analysis
  class function Lightness(color:cardinal):byte; static; inline;
  class function Diff(c1,c2:cardinal):single; static; inline;
  class function SimpleDiff(c1,c2:cardinal):integer; static; inline;
  // adjustments: RGB only, alpha is kept; results are clamped to 0..255
  class function Brighten(c:cardinal;value:integer):cardinal; static;  // add value (-255..255) to each RGB channel
  class function ScaleRGB(c:cardinal;factor:single):cardinal; static;  // multiply RGB by factor (0.8 = 20% darker), rounded
  class function Contrast(c:cardinal;value:integer):cardinal; static;  // scale RGB around 128: value=256 - no change, 0 - flat gray, 512 - double
  // sRGB <-> linear (IEC 61966-2-1 transfer function). Colors in cardinal form are sRGB-encoded.
  // Linear colors are TVec4/TVec3 with x=r, y=g, z=b, w=a. Alpha is linear in both forms.
  class function SRGBToLinear(value:single):single; static; // sRGB-encoded component -> linear
  class function LinearToSRGB(value:single):single; static; // linear component -> sRGB-encoded
  class function ToLinear(color:cardinal):TVec4; static;
  // Components are clamped to 0..1 and rounded
  class function FromLinear(const color:TVec4):cardinal; overload; static;
  class function FromLinear(const color:TVec3;alpha:single=1.0):cardinal; overload; static;
 end;

 // Bilinear interpolation of scalar values — not a color operation
 function BilinearMixF(v0,v1,v2,v3:single;u,v:single):single; overload; inline;
 function BilinearMixF(values:PSingle;u,v:single):single; overload;
 // Pointer-based bilinear mix (SSE, 6x faster than scalar)
 function BilinearMix(values:PCardinal;u,v:single):cardinal; overload;

implementation
 uses Apus.Core;
 {$R-,Q-}
 {$EXCESSPRECISION OFF}
 {$IF DEFINED(FPC) AND (DEFINED(CPUX86) OR DEFINED(CPUX86_64))}
  {$ASMMODE INTEL}
 {$ENDIF}

 type
  TVector4=array[0..3] of single;
  TSSEConst=record
    ONE:TVector4;
    MINUS_ONE:TVector4;
  end;
 const
  ONE:single = 1.0;
  MINUS_ONE:single = -1.0;
  ONE_PACKED:TVector4=(1,1,1,1);
  MINUS_ONE_PACKED:TVector4=(-1,-1,-1,-1);

 var
  SSE_CONST:^TSSEConst;
  linearByByte:array[0..255] of single; // sRGB-encoded byte -> linear value

 // --- internal helpers (not in interface) ---

 function _ColorAdd(c1,c2:cardinal):cardinal;
  {$IFDEF CPU386}
  asm
   movd mm0,c1
   movd mm1,c2
   paddusb mm0,mm1
   movd eax,mm0
   emms
  end;
  {$ELSE}
  type
   mm=array[0..3] of byte;
  var
   mm1:mm absolute c1;
   mm2:mm absolute c2;
   i:integer;
  begin
   for i:=0 to 3 do
    if integer(mm1[i])+integer(mm2[i])>255 then mm1[i]:=255
     else mm1[i]:=mm1[i]+mm2[i];
   result:=c1;
  end;
  {$ENDIF}

 function _ColorSub(c1,c2:cardinal):cardinal;
  {$IFDEF CPU386}
  asm
   movd mm0,c1
   movd mm1,c2
   psubusb mm0,mm1
   movd eax,mm0
   emms
  end;
  {$ELSE}
  type
   mm=array[0..3] of byte;
  var
   mm1:mm absolute c1;
   mm2:mm absolute c2;
   i:integer;
  begin
   for i:=0 to 3 do
    if mm2[i]>mm1[i] then mm1[i]:=0
     else mm1[i]:=mm1[i]-mm2[i];
   result:=c1;
  end;
  {$ENDIF}

 function _ColorMult(c1,c2:cardinal):cardinal;
  {$IFDEF CPU386}
  asm
   movd mm0,c1
   movd mm1,c2
   pxor mm7,mm7
   punpcklbw mm0,mm7
   punpcklbw mm1,mm7
   pmullw mm0,mm1
   psrlw mm0,7
   packuswb mm0,mm7
   movd eax,mm0
   emms
  end;
  {$ELSE}
  type
   mm=array[0..3] of byte;
  var
   mm1:mm absolute c1;
   mm2:mm absolute c2;
   i:integer;
  begin
   for i:=0 to 3 do
    if mm2[i]*mm1[i]>$8000 then mm1[i]:=255
     else mm1[i]:=mm2[i]*mm1[i] shr 7;
   result:=c1;
  end;
  {$ENDIF}

 function _Blend(background,foreground:cardinal):cardinal;
  var
   v1:byte;
   c1:TARGBColor absolute background;
   c2:TARGBColor absolute foreground;
   v:cardinal;
  begin
   if c2.a=0 then
    result:=background
   else
   if c2.a=255 then
    result:=foreground
   else begin
    if c1.a=255 then begin
     // opaque background
     v1:=255-c2.a;
     result:=((c1.b*v1+c2.b*c2.a)*258 and $FF0000) shr 16+
             ((c1.g*v1+c2.g*c2.a)*258 and $FF0000) shr 8+
             ((c1.r*v1+c2.r*c2.a)*258 and $FF0000)+
             $FF000000;
    end else begin
     // transparent background
     v1:=258*c1.a*(255-c2.a) shr 16;
     v:=65792 div (v1+c2.a);
     result:=((c1.b*v1+c2.b*c2.a)*v and $FF0000) shr 16+
             ((c1.g*v1+c2.g*c2.a)*v and $FF0000) shr 8+
             ((c1.r*v1+c2.r*c2.a)*v and $FF0000)+
             ($FF000000-(255-c1.a)*(255-c2.a)*66051 and $FF000000);
    end;
   end;
  end;

 // --- Color methods ---

 class function Color.RGB(r,g,b:cardinal):cardinal;
  begin
   result:=$FF000000 or (r shl 16) or (g shl 8) or b;
  end;

 class function Color.ARGB(a,r,g,b:cardinal):cardinal;
  begin
   result:=a shl 24+r shl 16+g shl 8+b;
  end;

 class function Color.ARGBf(a,r,g,b:single):cardinal;
  begin
   result:=SRound(a*255) shl 24+
     SRound(r*255) shl 16+
     SRound(g*255) shl 8+
     SRound(b*255);
  end;

 class function Color.Gray(gray:integer):cardinal;
  begin
   gray:=Clamp(gray,0,255);
   result:=$FF000000 or (cardinal(gray) shl 16) or (cardinal(gray) shl 8) or cardinal(gray);
  end;

 class function Color.GrayAlpha(alpha:single):cardinal;
  begin
   result:=round(Clamp(alpha,0,1)*255) shl 24+$808080;
  end;

 class function Color.Alpha(color:cardinal):single;
  begin
   result:=(color shr 24)/255;
  end;

 class function Color.HasAlpha(color:cardinal):boolean;
  begin
   color:=color shr 24;
   result:=(color>0) and (color<255);
  end;

 class function Color.Swap(color:cardinal):cardinal;
  begin
   result:=color and $FF00FF00+(color shr 16) and $FF+(color and $FF) shl 16;
  end;

 class function Color.Add(c1,c2:cardinal):cardinal;
  begin
   result:=_ColorAdd(c1,c2);
  end;

 class function Color.Sub(c1,c2:cardinal):cardinal;
  begin
   result:=_ColorSub(c1,c2);
  end;

 class function Color.Mult(c1,c2:cardinal):cardinal;
  begin
   result:=_ColorMult(c1,c2);
  end;

 class function Color.Scale(color:cardinal;alpha:single):cardinal;
  begin
   alpha:=Clamp(alpha,0,1);
   result:=color and $FFFFFF+round(alpha*(color and $FF000000)) and $FF000000;
  end;

 class function Color.SetAlpha(color:cardinal;alpha:single):cardinal;
  begin
   alpha:=Clamp(alpha,0,1);
   result:=color and $FFFFFF+round(alpha*255) shl 24;
  end;

 class function Color.Mix(c1,c2:cardinal;value:integer):cardinal;
  const
   mask=$00FF00FF;
  var
   rb,ag,w1,w2:cardinal;
  begin
   if value<=0 then exit(c1);
   if value>=256 then exit(c2);
   w1:=256-value;
   w2:=value;
   // Two independent 16-bit lanes per product. Each sum is at most 255*256.
   rb:=(c1 and mask)*w1+(c2 and mask)*w2;
   ag:=((c1 shr 8) and mask)*w1+((c2 shr 8) and mask)*w2;
   // Round to nearest, ties to even, as in the single overload.
   rb:=rb+$007F007F+((rb shr 8) and $00010001);
   ag:=ag+$007F007F+((ag shr 8) and $00010001);
   result:=((rb shr 8) and mask) or (ag and $FF00FF00);
  end;

 class function Color.Mix(c1,c2:cardinal;t:single):cardinal;
  var
   a,r,g,b:single;
  begin
   if t<=0 then exit(c1);
   if t>=1 then exit(c2);
   a:=(c2 shr 24)*t+(c1 shr 24)*(1-t);
   r:=byte(c2 shr 16)*t+byte(c1 shr 16)*(1-t);
   g:=byte(c2 shr 8)*t+byte(c1 shr 8)*(1-t);
   b:=byte(c2)*t+byte(c1)*(1-t);
   result:=round(a) shl 24+round(r) shl 16+round(g) shl 8+round(b);
  end;

 class function Color.Blend(c1,c2:cardinal;value:integer):cardinal;
  begin
   result:=Color.Blend(c1,c2,value/256);
  end;

 class function Color.Blend(c1,c2:cardinal;t:single):cardinal;
  var
   w1,w2,a:single;
  begin
   if t<=0 then exit(c1);
   if t>=1 then exit(c2);
   w1:=(c1 shr 24)*(1-t);
   w2:=(c2 shr 24)*t;
   a:=w1+w2;
   if a<=0 then exit(Color.Mix(c1,c2,t));
   result:=cardinal(round(a)) shl 24+
     cardinal(round((byte(c1 shr 16)*w1+byte(c2 shr 16)*w2)/a)) shl 16+
     cardinal(round((byte(c1 shr 8)*w1+byte(c2 shr 8)*w2)/a)) shl 8+
     cardinal(round((byte(c1)*w1+byte(c2)*w2)/a));
  end;

 class function Color.Blend(background,foreground:cardinal):cardinal;
  begin
   result:=_Blend(background,foreground);
  end;

 class function Color.BilinearMix(c0,c1,c2,c3:cardinal;u,v:single):cardinal;
  var
   samples:array[0..3] of cardinal;
  begin
   samples[0]:=c0;
   samples[1]:=c1;
   samples[2]:=c2;
   samples[3]:=c3;
   result:=Apus.Colors.BilinearMix(@samples[0],u,v);
  end;

 class function Color.BilinearBlend(c0,c1,c2,c3:cardinal;u,v:single):cardinal;
  var
   w0,w1,w2,w3,a:single;
  begin
   // Equal alpha includes fully transparent samples, where Mix preserves hidden RGB.
   if ((c0 xor c1) or (c0 xor c2) or (c0 xor c3)) shr 24=0 then
    exit(Color.BilinearMix(c0,c1,c2,c3,u,v));
   // Unpremultiply once after accumulating all four samples. Intermediate
   // packed colors would lose the contributions of nearly transparent pixels.
   w0:=(c0 shr 24)*(1-u)*(1-v);
   w1:=(c1 shr 24)*u*(1-v);
   w2:=(c2 shr 24)*(1-u)*v;
   w3:=(c3 shr 24)*u*v;
   a:=w0+w1+w2+w3;
   if a<=0 then exit(Color.BilinearMix(c0,c1,c2,c3,u,v));
   result:=cardinal(round(a)) shl 24+
     cardinal(round((byte(c0 shr 16)*w0+byte(c1 shr 16)*w1+byte(c2 shr 16)*w2+byte(c3 shr 16)*w3)/a)) shl 16+
     cardinal(round((byte(c0 shr 8)*w0+byte(c1 shr 8)*w1+byte(c2 shr 8)*w2+byte(c3 shr 8)*w3)/a)) shl 8+
     cardinal(round((byte(c0)*w0+byte(c1)*w1+byte(c2)*w2+byte(c3)*w3)/a));
  end;

 class function Color.FromHSV(h,s,v:single):cardinal;
  var
   i:integer;
   f,p,q,t,r,g,b:single;
  begin
   i:=trunc(h); // floor without Math: its Max/Min make the Apus.Core ones ambiguous in Delphi
   if h<i then dec(i);
   h:=h-i;
   h:=h*6;
   i:=trunc(h); // h is in [0,6)
   f:=h-i;
   p:=v*(1-s); q:=v*(1-s*f); t:=v*(1-s*(1-f));
   case i of
    0:begin r:=v; g:=t; b:=p; end;
    1:begin r:=q; g:=v; b:=p; end;
    2:begin r:=p; g:=v; b:=t; end;
    3:begin r:=p; g:=q; b:=v; end;
    4:begin r:=t; g:=p; b:=v; end;
    else begin r:=v; g:=p; b:=q; end;
   end;
   result:=Color.RGB(round(255*r),round(255*g),round(255*b));
  end;

 class procedure Color.ToHSV(color:cardinal;var h,s,v:single);
  var
   r,g,b,lo,d:single;
  begin
   r:=((color shr 16) and 255)/255;
   g:=((color shr 8) and 255)/255;
   b:=(color and 255)/255;
   v:=Max(r,Max(g,b)); lo:=Min(r,Min(g,b)); d:=v-lo;
   if v=0 then begin s:=0; exit; end;
   s:=d/v;
   if d=0 then exit; // preserve hue for gray and black
   if v=r then h:=(g-b)/d
    else if v=g then h:=2+(b-r)/d
    else h:=4+(r-g)/d;
   h:=h/6;
   if h<0 then h:=h+1;
  end;

 class function Color.SRGBToLinear(value:single):single;
  begin
   if value<=0.04045 then result:=value/12.92
    else result:=exp(2.4*ln((value+0.055)/1.055));
  end;

 class function Color.LinearToSRGB(value:single):single;
  begin
   if value<=0.0031308 then result:=value*12.92
    else result:=1.055*exp(ln(value)/2.4)-0.055;
  end;

 class function Color.ToLinear(color:cardinal):TVec4;
  begin
   result.x:=linearByByte[(color shr 16) and $FF];
   result.y:=linearByByte[(color shr 8) and $FF];
   result.z:=linearByByte[color and $FF];
   result.w:=(color shr 24)/255;
  end;

 function EncodeByte(value:single):cardinal;
  begin
   result:=SRound(Color.LinearToSRGB(Clamp(value,0,1))*255);
  end;

 class function Color.FromLinear(const color:TVec4):cardinal;
  begin
   result:=SRound(Clamp(color.w,0,1)*255) shl 24+
     EncodeByte(color.x) shl 16+
     EncodeByte(color.y) shl 8+
     EncodeByte(color.z);
  end;

 class function Color.FromLinear(const color:TVec3;alpha:single):cardinal;
  begin
   result:=FromLinear(TVec4.Init(color.x,color.y,color.z,alpha));
  end;

 procedure InitLinearTable;
  var
   i:integer;
  begin
   for i:=0 to 255 do
    linearByByte[i]:=Color.SRGBToLinear(i/255);
  end;

 class function Color.Lightness(color:cardinal):byte;
  begin
   result:=round(
      0.2*(color and $FF)+
      0.5*((color shr 8) and $FF)+
      0.3*((color shr 16) and $FF));
  end;

 class function Color.Diff(c1,c2:cardinal):single;
  var
   col1:TARGBColor absolute c1;
   col2:TARGBColor absolute c2;
  begin
   result:=0.002*sqr(col1.r-col2.r)+0.003*sqr(col1.g-col2.g)+0.001*sqr(col1.b-col2.b)+0.001*sqr(col1.a-col2.a);
  end;

 class function Color.SimpleDiff(c1,c2:cardinal):integer;
  var
   col1:TARGBColor absolute c1;
   col2:TARGBColor absolute c2;
  begin
   result:=Max(Max(abs(col1.r-col2.r),abs(col1.g-col2.g)), Max(abs(col1.b-col2.b),abs(col1.a-col2.a)));
  end;

 class function Color.Brighten(c:cardinal;value:integer):cardinal;
  var
   col:TARGBColor absolute result;
  begin
   value:=Clamp(value,-255,255); // no integer overflow for extreme values
   result:=c;
   col.r:=Clamp(col.r+value,0,255);
   col.g:=Clamp(col.g+value,0,255);
   col.b:=Clamp(col.b+value,0,255);
  end;

 class function Color.ScaleRGB(c:cardinal;factor:single):cardinal;
  var
   col:TARGBColor absolute result;
  begin
   ASSERT(factor>=0);
   result:=c;
   col.r:=round(Clamp(col.r*factor,0.0,255.0));
   col.g:=round(Clamp(col.g*factor,0.0,255.0));
   col.b:=round(Clamp(col.b*factor,0.0,255.0));
  end;

 class function Color.Contrast(c:cardinal;value:integer):cardinal;
  var
   col:TARGBColor absolute result;
  begin
   result:=c;
   col.r:=Clamp(128+DivFloor((col.r-128)*value+128,256),0,255);
   col.g:=Clamp(128+DivFloor((col.g-128)*value+128,256),0,255);
   col.b:=Clamp(128+DivFloor((col.b-128)*value+128,256),0,255);
  end;

 // --- free functions ---

 function BilinearMixF(v0,v1,v2,v3:single;u,v:single):single;
  begin
   result:=v0+u*(v1-v0)+v*(v2-v0)+u*v*(v0+v3-v1-v2);
  end;

 function BilinearMixF(values:PSingle;u,v:single):single; overload;
 {$IFDEF CPUx64}
  asm
   {$IFDEF MSWINDOWS}
   // rcx=@values, xmm1=u,xmm2=v
   movups xmm0,[rcx]
   shufps xmm1,xmm1,0
   shufps xmm2,xmm2,0
   mulss xmm1,[rip+MINUS_ONE]
   mulss xmm2,[rip+MINUS_ONE]
   addss xmm1,[rip+ONE]
   addss xmm2,[rip+ONE]
   shufps xmm1,xmm1,$44 // (u, 1-u, u, 1-u)
   shufps xmm2,xmm2,$50 // (v, v, 1-v, 1-v)
   mulps xmm0,xmm1
   mulps xmm0,xmm2
   haddps xmm0,xmm0
   haddps xmm0,xmm0
   {$ENDIF}
   {$IFDEF UNIX}
   // rdi=@values, xmm0=u,xmm1=v
   movups xmm2,[rdi]
   shufps xmm0,xmm0,0
   shufps xmm1,xmm1,0
   mulss xmm0,[rip+MINUS_ONE]
   mulss xmm1,[rip+MINUS_ONE]
   addss xmm0,[rip+ONE]
   addss xmm1,[rip+ONE]
   shufps xmm0,xmm0,$44 // (u, 1-u, u, 1-u)
   shufps xmm1,xmm1,$50 // (v, v, 1-v, 1-v)
   mulps xmm0,xmm1
   mulps xmm0,xmm2
   haddps xmm0,xmm0
   haddps xmm0,xmm0
   {$ENDIF}
  end;
 {$ELSE}
  type
   PValues=^TVector4;
  var
   p:PValues absolute values;
  begin
   result:=BilinearMixF(p^[0],p^[1],p^[2],p^[3],u,v);
  end;
 {$ENDIF}

 // Bilinear interpolation (SSE), 6x faster than reference version
 function BilinearMix(values:PCardinal;u,v:single):cardinal; overload;
 {$IFDEF CPUx64}
  asm
   {$IFDEF MSWINDOWS}
   // rcx=values, xmm1=u, xmm2=v
   mov rax,[rip+SSE_CONST]
   pmovzxbd xmm0,[rcx+12]
   cvtdq2ps xmm3,xmm0  // values[3]
   shufps xmm1,xmm1,0
   mulps xmm3,xmm1  // *u
   shufps xmm2,xmm2,0
   mulps xmm3,xmm2  // xmm3=values[3]*u*v
   // next value
   pmovzxbd xmm0,[rcx+8]
   cvtdq2ps xmm0,xmm0  // values[2]
   movaps xmm4,xmm1
   mulps xmm4,[rax+16] // -u
   addps xmm4,[rax] // xmm4=1-u
   mulps xmm0,xmm2 // *v
   mulps xmm0,xmm4 // xmm0=values[2]*(1-u)*v
   addps xmm3,xmm0
   // next value
   pmovzxbd xmm0,[rcx+4]
   cvtdq2ps xmm0,xmm0  // values[1]
   movaps xmm5,xmm2
   mulps xmm5,[rax+16] // -v
   addps xmm5,[rax] // xmm5=1-v
   mulps xmm0,xmm1 // *u
   mulps xmm0,xmm5 // xmm0=values[1]*u*(1-v)
   addps xmm3,xmm0
   // final value
   pmovzxbd xmm0,[rcx]
   cvtdq2ps xmm0,xmm0  // values[0]
   mulps xmm0,xmm4 // *(1-u)
   mulps xmm0,xmm5 // xmm0=values[0]*(1-u)*(1-v)
   addps xmm3,xmm0
   // pack result color
   cvtps2dq xmm0,xmm3
   packusdw xmm0,xmm0
   packuswb xmm0,xmm0
   movd eax,xmm0
   {$ENDIF}
   {$IFDEF UNIX}
   // rdi=values, xmm0=u, xmm1=v
   mov rax,[rip+SSE_CONST]
   pmovzxbd xmm2,[rdi+12]
   cvtdq2ps xmm3,xmm2  // values[3]
   shufps xmm0,xmm0,0
   mulps xmm3,xmm0  // *u
   shufps xmm1,xmm1,0
   mulps xmm3,xmm1  // xmm3=values[3]*u*v
   // next value
   pmovzxbd xmm2,[rdi+8]
   cvtdq2ps xmm2,xmm2  // values[2]
   movaps xmm4,xmm0
   mulps xmm4,[rax+16] // -u
   addps xmm4,[rax] // xmm4=1-u
   mulps xmm2,xmm1 // *v
   mulps xmm2,xmm4 // xmm2=values[2]*(1-u)*v
   addps xmm3,xmm2
   // next value
   pmovzxbd xmm2,[rdi+4]
   cvtdq2ps xmm2,xmm2  // values[1]
   movaps xmm5,xmm1
   mulps xmm5,[rax+16] // -v
   addps xmm5,[rax] // xmm5=1-v
   mulps xmm2,xmm0 // *u
   mulps xmm2,xmm5 // xmm2=values[1]*u*(1-v)
   addps xmm3,xmm2
   // final value
   pmovzxbd xmm2,[rdi]
   cvtdq2ps xmm2,xmm2  // values[0]
   mulps xmm2,xmm4 // *(1-u)
   mulps xmm2,xmm5 // xmm2=values[0]*(1-u)*(1-v)
   addps xmm3,xmm2
   // pack result color
   cvtps2dq xmm2,xmm3
   packusdw xmm2,xmm2
   packuswb xmm2,xmm2
   movd eax,xmm2
   {$ENDIF}
  end;
 {$ELSE}
  type
   PColors=^TColors;
   TColors=array[0..3] of TARGBColor;
  var
   c:PColors absolute values;
   w0,w1,w2,w3:single;
   i:integer;
   res:TARGBColor;
  begin
   w0:=(1-u)*(1-v);
   w1:=u*(1-v);
   w2:=(1-u)*v;
   w3:=u*v;
   for i:=0 to 3 do
    res.m[i]:=Clamp(round(c^[0].m[i]*w0+c^[1].m[i]*w1+c^[2].m[i]*w2+c^[3].m[i]*w3),0,255);
   result:=res.color;
  end;
 {$ENDIF}

initialization
 InitLinearTable;
 new(SSE_CONST);
 SSE_CONST.ONE:=ONE_PACKED;
 SSE_CONST.MINUS_ONE:=MINUS_ONE_PACKED;
end.
