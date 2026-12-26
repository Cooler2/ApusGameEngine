# UI and input

[Manual](README.md) · Part I · [Previous](drawing.md) · [Next](ch18_application_lifecycle.md)

The engine keeps a tree of controls for each `TUIScene`. The tree
describes what is visible, how positions are calculated, and which
element can receive input. A button can change a field in a scene,
and the next `Render` can draw the result without rebuilding the tree.

[Apus.Engine.UI](../Apus.Engine.UI.pas) brings the common control classes,
layouts and position constants into scope. The hierarchy and geometry
live in [UITypes](../Apus.Engine.UITypes.pas), control behavior in
[UIWidgets](../Apus.Engine.UIWidgets.pas), and routing between the tree
and the scene in [UIScene](../Apus.Engine.UIScene.pas).

## Ownership and identity

Pass the parent as the third argument when creating a standard button.
The parent owns the child. Keep a field if you need to change the button
later. A local variable suffices to set it up. Freeing a panel also frees
its descendants. Avoid keeping child references after replacing the panel.

A name such as `Tools\Save` identifies a live element for signals, lookup
and the Robot API. Its caption can be translated independently. The
backslash is part of the name. The parent argument determines the actual
hierarchy. Use unique registered names, including across simultaneous
instances of a dialog. For temporary controls that need no lookup, a
name starting with an underscore skips registration.

## Layout

An element's position is expressed in the parent's client coordinates.
Padding reduces the client area. A pivot selects the point on the child
being positioned. Anchors say how its edges respond to a later change
in the parent's size.

```pascal
// In a TUIScene.Load override with Apus.Engine.UI in scope
btn:=TUIButton.Create(100,32,UI,'Tools\Save').Setup('Save');
btn.SetPos(UI.clientWidth-12,12,pivotTopRight).SetAnchors(anchorTopRight);
btn.onClickMethod:=SaveDocument;
```

Here `btn` is a `TUIButton` and `SaveDocument` is a parameterless method
of the scene. The pivot puts the button's right edge 12 units from the
right edge of `UI`. If the parent grows 80 units wider, both horizontal
edges of the button move by 80. The button keeps its width.

For a search field that should grow with the parent, give it the initial
width `UI.clientWidth-24`, position it at (12,12) and call
`SetAnchors(0,0,1,0)`. The right edge moves and the left stays fixed.
`Center` sets both the initial position and centering anchors by default.

For a collection of items, let the parent arrange its children. Assign
`TRowLayout.CreateHorizontal(6)` to `panel.layout` for a toolbar, or
`TGridLayout.CreateResizeable` for a grid whose column count changes with
the available width. A layouter can overwrite positions you set by hand.
See [UILayout](../Apus.Engine.UILayout.pas) and [UILab](../demo/2-features/UILab/UILabApp.pas)
for rows, grids and flexible layouts. [Resizable panels](panels.md)
combines anchors, flex layout and table navigation in one pane.

## Callbacks, commands and signals

| Need | Mechanism |
|---|---|
| One button invokes a method on an object | Assign `onClickMethod`. Keep the receiver alive as long as the button can invoke it. |
| A slider previews values during a drag and commits once | Use `onChanging` for the preview and `onChange` for a completed change. Defer expensive rebuilds to the latter. |
| Several controls and a shortcut share enabled state | Give the scene a [UI action](ui_actions.md) and update its state in `UpdateActions`. |
| A named event should invoke an existing engine command | Use `Link` from [Apus.EventMan](../Base/Apus.EventMan.pas). Check the sender and payload in [Engine signals](engine_signal_inventory.md). |

A synchronous handler runs during input processing. A long operation here
delays the next frame. Move CPU work to a worker and arrange a safe handoff
to the owning window. A callback queued for later must not dereference
a control that may have been destroyed in the meantime.
See [Window ownership](application.md#which-window-am-i-working-with).

## Keyboard routing

Keyboard focus belongs to a window. A key press normally passes through
the following stages until one consumes it.

1. The focused element handles the key, after the UI preview and
   any active popup. An edit box can accept Enter through `onEnter`.
2. UI hotkeys can claim the remaining key.
3. The scene checks action shortcuts and then `RegisterHotKey` bindings.
   The modifier mask must match.
4. The scene's `onKeyDown` receives an unclaimed press. `onKeyUp` handles
   unconsumed releases.

**The return conventions differ.** `TUIElement.onKey` returns **false**
to consume a key. `TGameScene.onKeyDown` and `onKeyUp` return **true**
to consume it. For text entry, use a text control or the character input
path. A physical key code does not identify a Unicode character.

## Pointer input and dialogs

The window samples the pointer and updates UI hover even when the pointer
is still. An element moving under the cursor can therefore receive a hover
change. A drag can retain capture outside the element. Test press, motion,
release outside the control and focus loss separately.

Use a windowed scene for an independent dialog. Call
`game.ShowWindowScene(name,true)` to make it modal. Build its controls
once in `Load` and set initial values and focus in `onShow`. For an
editable setting, decide whether changes apply immediately, on confirmation
or provisionally with rollback. [Choosing a color](ui_color_picker.md)
shows how the preview and committed values interact.

For a missing click, inspect visibility, enabled state, modal layers and
hit shape before changing the handler. For a missing shortcut, inspect
keyboard focus and the consuming handler. In a debug build use the
[UI inspector](../Apus.Engine.UIInspector.pas). For repeated checks use
`ui.tree`, `ui.element` and the input commands in the [Robot API](../robot_api_protocol.md).

**Next** · [Application lifecycle](ch18_application_lifecycle.md)
