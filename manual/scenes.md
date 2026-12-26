# A second scene for preview

[Apus Engine manual](README.md) · Postcard, part 3 of 4 · [Previous](drawing.md)

A preview should show exactly what we drew, all the way down to the
bottom edge. We could hide each editor control, draw a frame and restore
everything on Escape. As the editor grows, every new control would have to
obey that rule. A separate scene gives us a simpler way to choose what
appears and what accepts input.

We will keep one copy of the card. The editor and the preview each have
their own UI root, and both call `application.DrawCard`. Switching scenes
changes the controls without copying the picture or the user's choices.

## Give the preview a way back

In the implementation section of `PostcardApp.pas`, add a second class
immediately after the `TMainScene` declaration, within the same `type` block.

```pascal
  TPreviewScene=class(TUIScene)
    procedure Load; override;
    procedure Back;
    procedure Render; override;
  end;
```

Add its methods before the final `end.` of the unit.

```pascal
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
```

`RegisterHotKey` binds Escape with no modifiers to a method on this scene.
The binding belongs to the preview. In the editor we are free to give
Escape a different meaning. `inherited` in `Render` still draws the scene's
UI tree, which happens to be empty.

## Connect the two screens

Add `procedure Preview;` to `TMainScene` and implement it beside `ToggleLight`.

```pascal
procedure TMainScene.Preview;
begin
  game.SwitchToScene('Preview');
end;
```

In `TMainScene.Load`, move **Day / night** to (192,470) and **Exit** to
(672,470). Insert this button between them. The gap on the left of Preview
will hold one more button in the next chapter.

```pascal
  btn:=TUIButton.Create(148,36,UI,'Main\Preview').Setup('Preview');
  btn.SetPos(512,470);
  btn.hint:='Press Escape to return';
  btn.onClickMethod:=Preview;
```

Finally, replace `CreateScenes`. Create both scenes here, even though only
one will be visible at startup.

```pascal
procedure TMainApp.CreateScenes;
begin
  inherited;
  ApplyTheme('dark');
  place:='Lake Orta';
  TMainScene.Create('Main');
  TPreviewScene.Create('Preview');
  game.SwitchToScene('Main');
end;
```

Run the program. Switch to night, click **Preview** and press **Escape**.
The buttons should come back and the sky should still be dark. Put a
breakpoint in `TMainScene.Load` and repeat the trip. It will not fire
again. Returning to a scene reuses the controls you created on the first
visit.

![Night preview with the editor controls hidden](postcard/preview.png)

## What happens during the switch

The names `Main` and `Preview` identify live objects. At startup the
application creates both before the loading pass. `SwitchToScene` can
request the first screen while it is still loading. The engine waits for
the target to finish loading before starting the transition.

During a normal switch, the default transition draws both scenes and
temporarily locks their input. That is why the click that opens a new
screen cannot also press a button under the pointer on that screen.
At the end, the previous scene freezes. Its fields and controls stay alive.

| Scene status | `Process` | `Render` |
|---|---|---|
| `ssActive` | Receives updates | Draws when visible |
| `ssBackground` | Receives updates | Skipped |
| `ssFrozen` | Skipped | Skipped |

The postcard has no simulation, so it only overrides `Render`. For a game,
use `Process` to advance a simulation. The scene's `frequency` sets the
update rate. At zero, processing runs once per frame. With a fixed rate,
one frame can contain several updates or none at all. Advancing the world
once per draw would tie its speed to the display.

Use `Load` to build a scene, `InitGfx` for its first graphics setup, and
`onShow` to refresh values on each opening. The next chapter makes the
difference between `Load` and `onShow` visible.

## One window, several layers

A fullscreen scene covers the canvas of its window. The OS window can
still be resizable. A windowed scene can occupy just part of that canvas,
leaving the scene underneath visible. The engine draws the topmost
fullscreen scene and the visible layers above it in `zOrder` order.

Try [Scenes](../demo/2-features/Scenes/Scenes.dpr) at quarter speed.
Compare **Wipe right** with a modal window. In the first case, one
fullscreen scene replaces another. In the second, the gallery stays
visible behind the dialog. Look for `TTransitionEffect` and
`TShowWindowEffect` in the demo to choose those effects explicitly.
For a separate OS window, see [WindowLab](../demo/2-features/WindowLab).

**Next** · [Editing the place name](dialog.md)
