# Resizable panels, themes and keyboard focus

[Manual](README.md) · Part III · [Previous](ui.md) · [Next](ui_actions.md)

Consider a pane with a search field, a button and a table. Resizing should
give extra width to the field, keep the button readable and give extra
height to the table. Typing belongs to the field. Arrow keys should move
through results when the field passes them on. These requirements suggest
a tree with a common parent for keyboard scope and a separate row for
horizontal layout.

## Give each dimension one owner

Use anchors to pin the row to three edges and the table to all four.
Inside the row a flex layout owns horizontal positions and widths. The
table owns its column layout. The following code belongs in a scene's
`Load`. Bring `Apus.Engine.UI` and `Apus.Engine.UITable` into scope.
Declare `scope,row:TUIElement`, `query:TUIEditBox`, `goBtn:TUIButton`,
`results:TUITable` and `flow:TFlexboxLayout`. Keep the references you
will need in handlers as scene fields.

```pascal
scope:=TUIElement.Create(UI.clientWidth-24,UI.clientHeight-24,UI);
scope.SetPos(12,12).SetAnchors(anchorAll);

row:=TUIElement.Create(scope.clientWidth,32,scope);
row.SetAnchors(anchorTop);
flow:=TFlexboxLayout.Create(8);
row.layout:=flow;
query:=TUIEditBox.Create(160,32,row,'Browser\Query');
query.layoutData:=1;
goBtn:=TUIButton.Create(88,32,row,'Browser\Find').Setup('Find');

results:=TUITable.Create(scope.clientWidth,scope.clientHeight-40,
  scope,'Browser\Results');
results.SetPos(0,40).SetAnchors(anchorAll);
results.AddColumn('Name',0);
results.AddColumn('Size',90);
results.keyScope:=scope;
```

This sets up geometry and key handling. Bind the button to your search
operation. For a table with selectable rows, call `results.AddRow` and
`SetCell` as in `FillFolderTable` in [UILab](../demo/2-features/UILab/UILabApp.pas).
Store a model identifier in the row tag. After sorting, `RowAt` translates
a visible position to a row index. `RowTag` retrieves the identifier.
Use `onSelect` for the current row and `onActivate` for opening it.

The parent owns the controls. The `layout` field holds a separate object
reference. If you create a layout for this pane, detach it with
`row.layout:=nil` and free `flow` when dismantling the pane, while the
row still exists. Do this on the owning window thread.

### Predict a resize

For a row with a 600-unit client width, the field gets 504 units after the button
and gap. If two children have weights 1 and 2, the second takes twice as
much of the **change** in width. Their final widths also depend on their
initial sizes. A negative change shrinks weighted children. Set a minimum
window size or switch to a vertical layout before controls become unusable.

[TFlexboxLayout](../Apus.Engine.UILayout.pas) considers visible children
in layout order. A disabled button still takes space. A hidden one does
not. To position a badge independently, put it outside the managed row
or make it an out-of-order child. [IsOutOfOrder](../Apus.Engine.UITypes.pas)
recognizes negative `order`, `order >= $10000` and `flags.noParentClip`.
The last option also changes clipping. Use the **Layout / hit test** page
of UILab to compare drawing and pointer hits.

## Scope navigation to the pane

Call `query.SetFocus` in `onShow` to start editing on entry. With
`results.keyScope:=scope`, the table registers navigation hotkeys and
checks the focus against that subtree. The focused field can still consume
a key first. For example, an Enter handler in the field can submit a
search before the table gets a chance to activate a row. Choose one
meaning for Enter in each focus state.

Keep unrelated fields outside `scope`. A scope equal to the scene root
can make an arrow in a different pane move this table. Set `keyScope`
to nil to require focus on the table itself. For a command that should
work throughout a scene, use a [UI action](ui_actions.md).

## Change a theme without rebuilding the panel

Call `ApplyTheme('light')` or `ApplyTheme('dark')` from
[Apus.Engine.Style](../Apus.Engine.Style.pas). Standard widgets resolve
theme colors when they draw. A local literal color stays fixed across
themes, which can make a caption disappear against a new background.
Set only the attributes the design actually overrides. For example,
`goBtn.style.SetAttr('radius','4')` keeps the theme's colors. Assigning
`styleInfo` replaces the element's style block.

For a custom drawer, use `DrawElementBox`, `ResolveUITextStyle` and
`WriteUIText` from [DefaultStyle](../Apus.Engine.DefaultStyle.pas).
Check normal, hover, pressed, disabled and keyboard focus states in
both palettes. See [widget style keys](using_the_engine.md#standard-widget-themes)
and [StyleDemo](../demo/2-features/StyleDemo/StyleDemoApp.pas).

## Verify the interaction

1. Query `Browser\Query` and `Browser\Find` with [ui.element](../robot_api_protocol.md).
   Enlarge the window. After layout the right gap and button width should
   stay constant. The field absorbs the width change. Compare `size` in
   layout units and `globalRect` in canvas coordinates. At 2× UI scale an
   88-unit button occupies 176 canvas units.
2. With results populated, type into the field, press Down, then Enter.
   Check focus, selection and the number of activations independently.
3. Move focus outside the pane and repeat Down. Its selection should stay
   put. Open a modal dialog over it and verify that the dialog gets input.
4. Sort by size and activate a row. Check the model identifier against
   the displayed name. A stale position-to-row mapping opens the wrong item.

**Next** · [UI actions](ui_actions.md)
