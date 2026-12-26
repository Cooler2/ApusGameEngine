# Render resource lifetime proposal for engine contributors

The following design describes the intended resource lifetime. **The proposed
`InitRenderResources` hook and `game.renderGen` counter are unavailable to
applications.** Use the [current application hooks](../manual/ch18_application_lifecycle.md#8-settings-changes-and-derived-render-resources) when writing a scene.

## One phase, two reasons to run it

Some resources are *derived*: font handles resolved for a given size and DPI, metrics
and colours taken from the theme, per-thread caches. They depend on inputs that can
change while the program runs — the DPI of the window they are drawn in, and the
program-wide UI scale preference.

There is no separate "settings changed" handler. Instead, **each render thread runs
again the same basic initialisation phase it runs at startup**. One phase, two reasons
to enter it: the thread just started, or its derived resources were invalidated.

At the scene level this contract already exists and is correct: `InitGfx` is run by
the owning window's render thread, lazily, between frames, before the first `Render`,
gated by `gfxInitialized`, and is never called manually.

## The application-level phase

```text
// Rebuild derived render resources: font handles, theme-derived metrics and colours,
// per-thread caches. Called by EVERY window render thread — at startup and whenever
// the resources were invalidated. Must be idempotent and cheap.
// Runs with `window` set to the window being served; `window=mainWindow` tells the
// main window apart, for resources that only it has to rebuild.
procedure InitRenderResources; virtual;
```

The phase takes no parameters: like `Render`, it reads its context from `window`,
which a render thread always has. An implementation that keeps some resources
application-wide guards them with `window=mainWindow`:

```text
procedure TMyApp.InitRenderResources;
begin
 uiFont:=txt.GetFont('Default',10);      // thread-local: every window rebuilds it
 if window=mainWindow then
  RebuildSharedAtlas;                    // one window is enough
end;
```

**Do not use thread identity for this test.** `game.mainThread` looks like the right
question to ask and is not: it is `nil` on macOS and on iOS, because there the main
window's loop runs on a thread the engine did not create (see the [platform note](../manual/ch18_application_lifecycle.md#11-the-platform-note-about-main)). A guarded
`(game.mainThread<>nil) and game.mainThread.IsCurrent` therefore answers *false* in
the main window's render thread on exactly those platforms — a silent failure on a
configuration the author never runs. `window=mainWindow` asks what is actually meant
— "am I drawing the main window?" — and is correct everywhere.

The guarantee this phase gives a project — and the reason it is worth the churn — is
that it runs **in the thread that will draw with the resources it creates**. Today no
such guarantee exists.

## Invalidation

Invalidation is a generation counter, not a broadcast: `game.renderGen`, incremented
atomically by anything that invalidates derived resources (the UI scale preference, a
theme change, a DPI change). Every window render thread keeps its own `lastRenderGen`
and compares it at the same point in the frame where it already checks
`gfxInitialized`; if it is behind, it runs the phase — the application hook plus a
reset of `gfxInitialized` on its own scenes — and catches up.

A counter rather than an event because:

- no delivery is needed to threads that may not exist yet when the setting changes;
- a window created later starts at the current generation and does not run the phase a
  second time;
- there is no "the signal arrived mid-frame" race: the comparison happens at a point
  where re-initialisation is already legal.

## Consequences

- **Font handles become thread-local.** If every render thread runs the phase, its
  results must be per-thread, otherwise the thread that ran it last overwrites the
  others' values. A single-window application sees no difference.
- **Scope.** Only cheap derived things belong in the phase. Heavy loading stays in
  `Load`, which runs outside the render threads.
- **Triggers stop calling the phase directly.** A settings change, `SetupHighDPI` and
  `onResize` bump the generation; they do not call the phase themselves.

## Implementation status

| # | What the code does | What it should do |
|---|---|---|
| 1 | `SelectFonts` is called from the control thread at startup and from a window render thread on `ENGINE\SURFACECHANGED` (and again from `onResize`), storing results in ordinary fields | one phase, `InitRenderResources`, run by every render thread, with thread-local results |
| 2 | Nothing invalidates `gfxInitialized`, so a scene's `InitGfx` runs once per scene lifetime | reset it when the generation advances |
| 3 | No generation counter exists; triggers call the phase directly | `game.renderGen` plus a per-thread `lastRenderGen` |
| 4 | `TTextDrawer.globalScale` is a `class threadvar` carrying both the per-window DPI scale and the program-wide preference | split the two roles; the preference is global, the DPI scale is per-window |
| 5 | `game.screenScale` is application-global but computed only from `mainWindow` (`UpdateScreenScale` returns early for any other window) | per-window UI scale |
| 6 | The control thread relies on `window` being set to `mainWindow` for scene and UI setup | pass the window explicitly |
