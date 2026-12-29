# Scenes and updates

[Manual](README.md) · Part I · [Previous](application.md) · [Next](drawing.md)

A scene is a layer of one window with its own lifetime, update schedule and
input handlers. It can contain a 3D world, a menu, a document view or a
dialog. Choose a scene boundary when something needs to be activated,
updated or hidden independently. A row of controls that moves and disappears
with its parent usually belongs in the same scene as the parent.

## Choosing a layer

| Requirement | Mechanism | Consequence |
|---|---|---|
| Draw a world with custom input | [`TGameScene`](../Apus.Engine.Scene.pas) | Implement the update and drawing methods you need. |
| Mix drawing and controls | [`TUIScene`](../Apus.Engine.UIScene.pas) | The scene supplies a UI root and routes input to its elements. |
| Replace one main screen with another | `game.SwitchToScene(name)` | The standard transition activates the new scene and freezes the old one when finished. |
| Show a dialog above an existing screen | Create a `TUIScene` with `fullscreen=false`, then call `game.ShowWindowScene(name,true)` | The lower screen remains visible. The modal layer restricts interaction. |
| Show a floating tool in the same window | `game.ShowWindowScene(name,false)` | Other UI can remain interactive. Close either type of overlay with `game.HideWindowScene(name)`. |
| Move a view to another monitor independently | `game.AddWindow` | The new OS window has its own surface, scene list and render thread. |

Here **fullscreen** describes coverage of the canvas. A resizable OS window
can contain a fullscreen scene. In normal composition the window draws the
topmost active fullscreen scene, then visible layers above it in increasing
`zOrder`. A fullscreen scene should paint its whole background. A windowed
scene that clears the entire target can erase the layers beneath it.

## Loading, showing and hiding

A class describes a kind of view. Its registered name identifies one live
instance. In `CreateScenes` you can create several instances of one class,
provided each has a different name. The names passed to the switching
methods must identify scenes you have already constructed.

```pascal
// In CreateScenes, after inherited. Both classes descend from TUIScene.
TMapScene.Create('Map');
TOptionsScene.Create('Options',false);
game.SwitchToScene('Map');
```

The normal startup pass calls `Load` on the queued scenes. The initial
switch can be requested before that pass finishes. The engine waits for
the destination to load. Reopening an existing scene reuses its objects.

| Method | When to use it |
|---|---|
| `Load` | Build persistent controls and prepare CPU data. The startup loader runs outside the render thread. |
| `InitGfx` | Create GPU resources in the owning render thread before the first draw. Recheck size-dependent resources when the surface changes. |
| `onShow` | Refresh values for this visit or give a control focus. Activation can precede the end of the opening effect. |
| `Process` | Advance state and report whether it changed. Preserve inherited UI processing in a `TUIScene`. |
| `Render` | Draw the current state. In a `TUIScene`, `inherited` paints the UI at the point where you call it. |
| `onHide` | Respond to leaving the active state. A later visit may reuse the same scene. |

The default switcher locks both screens against input during a transition.
An animated hide returns before the effect completes. Keep the scene alive
while an effect is using it. Destruction requires a frozen scene with no
outstanding input locks. For custom transitions see
[Apus.Engine.SceneEffects](../Apus.Engine.SceneEffects.pas) and the
[Scenes demo](../demo/2-features/Scenes/Scenes.dpr).

### Blurring the scene behind a dialog

Apply `TBlurEffect` to the opaque fullscreen scene before showing the dialog.
The background is drawn every frame. Layers above it stay sharp. The dialog's
`shadowColor` controls dimming independently.

```pascal
// background is the fullscreen TGameScene. Times are in milliseconds.
if background.effect=nil then
  TBlurEffect.Create(background,0.0625,360,0,$808080);

// When closing the dialog
if background.effect is TBlurEffect then
  TBlurEffect(background.effect).Remove(360);
```

The peak radius in render pixels is `4 * sqrt(strength) * DPI / 96`.
The example above gives one pixel at 96 DPI and two at 192 DPI. For an
untinted background with a peak radius above one and up to two pixels,
the engine combines reduction and reconstruction with the two Gaussian
passes. Other radii and tinted scenes use the multilevel filter. The
choice uses the peak radius so the filter stays consistent during a fade.

Strength zero applies only the color adjustment. Each RGB
channel is multiplied by its `colorMult` byte divided by 128, then increased
by its `colorAdd` byte. The example keeps colors unchanged.

Call `Apply(360)` on a blur that is fading out to reverse it. The window
frees the effect after removal, so look it up through `background.effect`
each time. In the Scenes demo, toggle **Blur** and **Shadow** independently
in the open dialog to compare the effects on the same background.

## Updating independently of drawing

The window calls `Process` according to the scene's status and `frequency`.
`Render` depends on visibility and the need to redraw. Counting calls to
`Render` as simulation ticks makes simulation speed depend on rendering.

| Status | Updates | Drawing |
|---|---|---|
| `ssActive` | Scheduled | Eligible when visible |
| `ssBackground` | Scheduled | Skipped |
| `ssFrozen` | Skipped | Skipped |

Use `SetStatus` for a direct state change. Assigning `status` bypasses
the callbacks and, for UI scenes, the visibility and input changes.
Use the switching methods for normal navigation so the engine also manages
focus, modal state and effects.

At `frequency=0`, the scene receives one update per window frame. A positive
value requests that many steps per second of frame time. At 60 steps per
second, a 30 FPS window usually runs two updates per frame. A faster display
can present a frame between updates. For smooth motion, retain the previous
and current simulation states and interpolate in `Render` with `clock.Alpha`.
The clock limits catch-up after long stalls. Use a separate time source for
deadlines that must include wall-clock delays.

A modal dialog governs input. The scene underneath may still process updates.
If opening a menu should pause play, suspend simulation explicitly while
continuing to process the UI.

## Animate a value between updates

A menu sliding into view has a destination and a duration. Reversing it
halfway should start from the current position. Use `TTweening` from
[Apus.Tweenings](../Base/Apus.Tweenings.pas) for this kind of motion.

1. Store a `TTweening` field and initialize it once with `slide.Assign(0)`.
2. On the open command call `slide.Animate(1,250)`. The duration is in
   milliseconds. On close call `slide.Animate(0,250)`. A new target can
   interrupt a running transition. Starting it again every frame keeps
   moving the end time.
3. In `Render` read `slide.Value` and map it to your position. In an
   on-demand view, request redraws while `slide.IsAnimating` and once
   when it finishes so the exact endpoint appears.
4. For a point use `Assign(point,2)`, `AnimateVec(target,250)` and
   `GetValue(point)` with two packed `Single` components. The same
   rule applies to three or four components.

The default curve is linear. The [Tweenings demo](../demo/2-features/Tweenings/TweeningsApp.pas)
compares easing curves and interrupted motion. The tween reads
`CoreTime.Ticks`. Freezing a scene stops updates but leaves this clock
running. For simulation time that must pause, use your own elapsed time
or interpolate between the fixed-step states described above.

**Source** · [Scene hooks and status](../Apus.Engine.Scene.pas) · [Window scheduling](../Apus.Engine.Window.pas) · [Frame order](ch18_application_lifecycle.md#5-the-frame)

**Next** · [2D drawing](drawing.md)
