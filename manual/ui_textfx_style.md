# Optional TextFX captions

[Apus Engine manual](README.md) · Part III · [Previous](gradient_fills.md)

`Apus.Engine.TextFXStyle` adds effect captions without changing the standard button
background, skin, focus ring or state transitions. Use it for game UI; ordinary
application controls can keep the default drawer. The module is opt-in.

## Button wrapper

```pascal
uses Apus.Engine.TextFXStyle;

button.style.Assign('color:#FFFFFF; text-glow-color:#000000; text-glow-blur:3;');
button.drawer:=@DrawTextFXStyle;
```

The wrapper calls DrawDefaultUI(button,false) before drawing the caption. It supports
ordinary TUIButton and TUIToggleButton, excluding TUICheckBox and TUIRadioButton.
Other specialized button subclasses need their own renderer.

## Caption child

```pascal
// Also uses Apus.Engine.UIWidgets and Apus.Engine.UIShapes (shapeEmpty).
button.style.Assign('caption-display:none; color:#FFFFFF;');
captionLabel:=TUILabel.Create(130,32,button);
captionLabel.SetPos(34,0,pivotTopLeft);
captionLabel.shape:=shapeEmpty; // let the button receive mouse input
captionLabel.style.Assign(
  'caption-source:parent; text-glow-color:#000000; text-glow-blur:3;'+
  ':hover { text-glow-color:#FFD080; font-size:11; }'+
  ':pressed { text-glow-blur:2; }'+
  ':disabled { text-glow-color:$60000000; }');
captionLabel.drawer:=@DrawTextFXStyle;
```

The parent retains its caption for application code and UI inspection. Its ordinary
drawer skips the caption when caption-display:none is set. TUILabel and plain
TUIElement caption views need shape:=shapeEmpty inside a button. TUIImage is also
supported and is mouse transparent by default; this drawer ignores its src.
Caption views draw text only: fill, border and background-image are not drawn.
Each view clips text/effects to its client rectangle; leave enough room for the glow.
An image child can alternatively use SetRenderProc with a caller-provided DrawTextFX
procedure.

With caption-source:parent, caption, text color, alignment, offsets and their animated
state follow the parent. The child may override font, font-size and effect parameters.
For those keys, the child's state blocks (including @refs) use the caption source's
active states, rather than the child's hover/pressed/disabled state. State overrides
win over the child's plain attributes, local state blocks win over named references,
and absent child values fall back to the source's style. All source active states
are supported, including :focused and application-defined states.

Effect and font overrides switch with the active state; they do not have a separate
tween. The parent's text color and offsets keep their standard transitions. Resolving
child overrides does not change its own activeStates or the parent's private context.
An unrelated parent drawer's text state is read as an instantaneous snapshot. The
child retains its own geometry and scale. Without caption-source:parent, the view
uses its own caption and active states.

A standalone TUILabel uses its align field as the default for text-align and keeps
verticalOffset. Effect captions use left/center/right alignment; a justified
TUILabel falls back to ordinary text with its target width.

## Content and effect parameters

- content-press-offset: downward displacement of the button caption and all children
  in logical units (default 1). Set 0 to disable it. The default drawer sets scroll
  absolutely every frame from pressed/toggled progress; it resets to zero on release.
  Checkboxes and radio buttons are excluded. Explicit text-offset-x/y add an extra
  caption-only adjustment; they are independent of the group displacement.
- caption-display:none: skip the button's own caption, including a TextFX wrapper.
- text-glow-color: effect color (default black). Its alpha controls effect intensity.
- text-glow-blur and text-glow-spread: logical units, scaled to screen pixels and
  clamped to TextEffects limits. Both default to 0; with no effect, ordinary text is
  drawn using the shared default-style text path.

Migration note: a previous :pressed { text-offset-y:1 } now adds to the default
one-unit group shift, giving a total two-unit caption displacement. Remove that old
caption offset to keep the default one-unit movement for the whole group, or set
content-press-offset:0 to retain caption-only movement.

Call FlushTextFXCache on the render thread after a font option/reload or dictionary
change. The text key is the input string, so a dictionary switch otherwise leaves
the old translated shape cached.

An active glow replaces the separate default text shadow. TextFXStyle currently
provides a single glow layer; custom render procedures can use all TextEffects layers.
RegisterTextFXStyle(id) optionally makes the drawer available to numeric UI scripts
(the caller reserves an unused ID in 1..50); direct assignment needs no registration.

## Cache and opacity

DrawTextFXLayers draws cached effect layers without the glyph foreground. For opaque
text, TextFXStyle draws these layers followed by the current glyph color, so hover
color changes reuse the same effect texture. Layer-only and composite cache entries
are distinct; the cache remains bounded by the existing LRU limits.

For translucent text, TextFXStyle uses the original composite DrawTextFX path so
opacity is applied once to the composed image. A changing RGB color can rebake this
composite during a transition. This preserves blending at partially covered pixels.

## Compare the two techniques

Run [StyleDemo](../demo/2-features/StyleDemo). The first two buttons show
a wrapper and a separate caption child beside an icon. Press each button
and watch how the text moves with the rest of the content. The disabled
sample shows how the wrapper follows the button state.

For executable examples of clipping, opacity and effect caching, see
[TestTextFXStyle](../tests/TestTextFXStyle.dpr) and
[TestTextEffects](../tests/TestTextEffects.dpr).
