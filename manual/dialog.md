# Editing the place name

[Apus Engine manual](README.md) · Postcard, part 4 of 4 · [Previous](scenes.md)

Suppose the card says *Lake Orta*. You open the editor, type *Lake Bled*,
then change your mind. What should the postcard say while you are typing?
What should it say after you press Escape?

![Lake Orta remains on the card while the dialog holds Lake Bled](postcard/edit.png)

Keep the accepted name in `application.place` and the draft in an edit box.
Only **Apply** copies the draft to the postcard. **Cancel** can simply close
the dialog. Opening it again starts with the accepted name.

## Give the dialog its own UI tree

Add `Apus.Engine.UIShapes` to the `implementation` uses list in
`PostcardApp.pas`. In the same `type` block as the two scenes, add this class.

```pascal
  TPlaceDialog=class(TUIScene)
    field:TUIEditBox;
    procedure Load; override;
    procedure onShow; override;
    procedure Apply;
    procedure Cancel;
  end;
```

Add its methods before the unit's final `end.`. First build the controls.

```pascal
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
```

The dialog has three levels. Its UI root covers the canvas. The panel is
a child of that root. The label, edit box and buttons are children of the
panel, so their positions are measured from its top left. Centering the panel
moves the whole group. Try changing its width from 360 to 400. The panel
recenters but its children keep their offsets. To make the edit box expand
too, use `panel.clientWidth-40` for its width at construction.

The shape and the style do different jobs. `shapeFull` gives the panel a
rectangular area for hit testing and for the window effect. `styleInfo`
specifies how to paint it. The panel has a solid fill all the way to its
corners. `shadowColor` dims the scene beneath it.

Only the edit box needs a field in `TPlaceDialog`. The other controls can
stay in the tree without the scene keeping a separate reference to each one.

## Decide when a change takes effect

```pascal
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
```

`Load` creates the field once. `onShow` runs each time the dialog opens,
after the engine has put it on the modal stack. It copies in the accepted
name and gives the field keyboard focus. By default, the edit box selects
its contents on focus, ready for replacement.

The focused edit box gets the first chance to handle typing. Its `onEnter`
calls the same method as **Apply**. Escape reaches the scene hotkey and
calls the same method as **Cancel**. The `text` property reads and writes
`String8`, the engine's UTF-8 string type. The length limit keeps this
exercise to short names. For a real caption, measure the rendered width
as well. Fourteen wide letters and fourteen narrow ones occupy different
amounts of space.

## Open the dialog from the editor

Insert this line in `TMainApp.CreateScenes`, just before `game.SwitchToScene`.

```pascal
  TPlaceDialog.Create('Place',false);
```

The second argument says the scene occupies only part of the window.
Whether it blocks input to the editor is a separate choice we make when
showing it.

Declare `procedure EditPlace;` in `TMainScene`. Add its implementation
beside `TMainScene.Preview`.

```pascal
procedure TMainScene.EditPlace;
begin
  game.ShowWindowScene('Place',true);
end;
```

Here `true` makes the dialog modal. The editor remains visible behind it
but its buttons cannot receive clicks. `ShowWindowScene` returns immediately.
The application will learn the result later, when the user confirms or cancels.

Insert the last button in `TMainScene.Load`, just before the Preview button.

```pascal
  btn:=TUIButton.Create(148,36,UI,'Main\Place').Setup('Edit name');
  btn.SetPos(352,470);
  btn.onClickMethod:=EditPlace;
```

## Try to lose an edit

1. Choose **Edit name**, type a new name and click **Day / night** behind
   the dialog. The sky should stay the same.
2. Press **Escape**. Reopen the dialog. The old name should be selected.
3. Type a different name and press **Enter**. Open **Preview**. The new
   name should appear on the card. Press **Escape** to return.
4. Open the dialog once more and use the mouse to cancel. The last
   accepted name should remain.

The card lives in memory until you quit. To keep it between runs, save
`place` and `night` in the application's [configuration](config_files.md).
The draft belongs to the dialog and can be discarded.

[Complete source](postcard/PostcardApp.pas) · [Manual contents](README.md)

## Where to go next

- For several ways to invoke the same command, see [UI actions](ui_actions.md).
  The button, menu item and hotkey can share one enabled state.
- For a choice with live feedback, see the [color picker](ui_color_picker.md).
  Here the picture changes before confirmation, so cancelling must restore
  the original color.
- For a closer look at layout, explore [UILab](../demo/2-features/UILab)
  and compare its controls with the [standard widget styles](using_the_engine.md#standard-widget-themes).
