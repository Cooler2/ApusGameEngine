# Engine5 Feature Roadmap
Last updated: 2026-12-11

Language policy: this roadmap is maintained in English.

This file captures what remains to be done. Completed stage notes live in Work/.

## 1) Vision
- [ ] Engine5 as a stable cross-platform foundation for 2D/3D projects.
- [ ] A unified, predictable API across UI/Scene/Resources/Audio/3D.
- [ ] A smooth path from demo/template to production build.

## Feature Status Overview

| ID | Feature | Status | Readiness | Remaining |
|----|---------|--------|-----------|-----------|
| R-01 | Core GL Pipeline Modernization | done | 100% | — |
| R-02 | Multi-Window / Multi-Monitor / DPI | in-progress | ~75% | Window locking, cross-thread entry and hot DPI change (UI scale + text follow without lag) landed; UI style caches safe for window render threads (2026-11-01). Mutable GL programs are isolated per render context (2026-11-30). Extra windows release their scenes on close (ab15a068). Repeated window creation and teardown passed on Win64 native and SDL. Remaining checks include multi-monitor placement, fullscreen, mixed-DPI transfers, cross-window texture lifetime and overlay refresh on focus changes. |
| R-03 | Native AEM Pipeline + Blender Export | in-progress | ~50% | Static AEM 0.1 verified in ModelMaterials and on the Racing grandstand across all three LODs (Win64/OpenGL), rendered with the stock PBR shader (R-41). Stock materials prepare on the CPU and upload on the graphics thread. Left: mobile GLES, Delphi, skeletal export and runtime, compact encoding |
| R-04 | Robot Interaction Layer | done | 100% | — |
| R-05 | CSS-Like UI Style System | in-progress | ~70% | Token/theme foundation, selective key inheritance and skin/content keys landed; partial real-screen validation (port B-16). Drawer rework agreed 2026-11-01 (`Work/R-05_drawers_rework.md`, PaintRaw E-38/E-39); stage 1 done 2026-11-02: element states with a fixed priority and transitions (`:checked` apart from `:pressed`), blended values, a style box for any drawer (`ResolveStyleBox`/`DrawStyleBox`/`DrawElementBox`), parts (`header { }`), default tokens, `PixelWidth`. Next: underlay/overlay drawing phases, variants, text by style, style sheets in files. Left also: distinct `selected` state, resolver profiling/caching if needed, broader real-project acceptance, automated visual regression |
| R-06 | 3D Material: Normal Mapping | done | 100% | Shipped: ComputeTangents/Normals, stock-shader TBN, demo port, CI smoke; visual handedness sign-off passed |
| R-07 | Geometry Overhaul (Single-First + Spatial) | in-progress | ~90% | Geometry/Spatial tests in CI on Win/Linux/macOS, benchmarks and vector SSE done. Left: UNIX branches of the matrix SSE paths (Pascal fallback works), Delphi check of the asm, an explicit list of active consumers still to migrate (legacy excluded) |
| R-08 | UI Hit-Test for Out-of-Bounds Children | done | 100% | — |
| R-09 | GL Performance Modernization | in-progress | ~45% | Done: telemetry, state-cache wins, fixed texture units, capability-gated DSA and `clearTexture`, `-GLBASELINE` clamp (no measured win claimed yet). Left: representative NSight baseline with a measured bottleneck; opt-in batching (Track C) if justified; redraw on changes (`window.KeepRendering(ms)`, PaintRaw E-11); Simple shader follow-ups |
| R-10 | UI Widget System Refactor | done | 100% | — |
| R-11 | Headless/NOGFX CI Backend | idea | 0% | NoGfx platform stub, headless frame pump, CI integration |
| R-12 | Graphics: Text + Streaming Buffers | planned | ~5% | Ring-buffer streaming, persistent text cache, profiling |
| R-13 | Robot API Input Simulation | in-progress | ~90% | Virtual mouse and keyboard (holds, modifiers, text, ordered queue, physical-input isolation) checked by tests and Racing. `-ROBOT=VIRTUAL` starts without taking focus on native Windows (RQ-13). Left: `ui.focus`; SDL activation behavior is platform-dependent. Element-level shortcuts are optional |
| R-14 | UI Widget Expansion | in-progress | ~20% | Table and file dialog shipped and accepted by PaintRaw. Edge resize and splitter landed (PaintRaw E-10), including resizable navigation and favorites/recent Places in the file dialog. Color picker shipped and checked in Racing (RQ-40). Value slider `TUISlider` shipped (2026-12-09, linear/log/cubic scale; first consumer: the R-42 tuner). Left: window frame via style boxes, table callbacks, panel stack and sidebar/dock host, Color Combo and other widget types |
| R-15 | Demo Suite Restructuring | in-progress | ~95% | All 20 demos built and launched on Windows (FPC and Delphi) and Linux (FPC). Remaining work: macOS and CI acceptance. |
| R-16 | Console Modernization | in-progress | ~90% | Wheel scrolling and following the newest line landed with R-42. Console input and Enter passed with virtual input on Win64 native and SDL. Physical keyboard and scrolling checks remain. |
| R-17 | 3D Game Architecture Probe | design | ~5% | Seam-ordered probe plan exists (`Work/R-17_probe_plan_seam_ordered.md`): realistic multiplicity, several cameras/passes/materials, inline baseline, written abstraction verdicts. Racing findings are input, not acceptance |
| R-18 | Debug Draw Primitives (3D Gizmos) | in-progress | ~95% | `Apus.Engine.DebugDraw` with solid + line sets, `materialColor` tint, MeshLab showcase and NormalMap port committed and author-verified; demos build on Linux CI. Left: Delphi compile check. Follow-ups: unit-global GPU-mesh cache/session lifetime, multi-window and context recreation |
| R-19 | Mesh Representation Unification & Rework | done | 100% | — |
| R-20 | Mesh Shape Generators (Procedural Primitives) | done | 100% | — |
| R-21 | Mesh Editing Operations (Stateful Wrapper) | idea | 0% | Design-now / build-on-demand; first heavy consumer gates implementation |
| R-22 | Toast Notifications (Implement + Extend `FireMessage`) | done | 100% | `Apus.Engine.Notifications` overlay; ShowToast/kinds/anchors/config, R-05-themed, SML, stacking+dissolve, hover-freeze; committed `d489ef8` on engine5 |
| R-23 | Keyboard Input Pipeline Unification (Callbacks over Signals) | done | 100% | Collapsed 2 parallel `KBD\` consumers into one ordered `PumpInput`→`DispatchKey` pipeline; key signals dropped; scene `RegisterHotKey`. Committed (`f811e93`..`361bb9a`) on engine5. Scoped action bindings and the next input-routing stage stay with R-36 |
| R-24 | Android Platform Revival | in-progress | ~50% | TouchDemo runs immersive fullscreen on the ARM64 emulator with GLES 3, packaged PNG, primary-touch drag and logcat; mobile audio deferred. Left: lifecycle/pause-resume and GLES context restore, text/IME input, clean exit, physical-device acceptance, reproducible CI compile/package gate |
| R-25 | Immediate Mode GUI API Wrapper | design | ~5% | API design and acceptance checklist in `Work/R-25_immediate_mode_gui.md`; left: review, retained-backed ImUI MVP (identity/reuse/pruning), demo |
| R-26 | Mouse/Pointer Input Pipeline Unification | done | 100% | Window-level mouse dispatch (single hit-test/frame), `TMoveKind`, capture-aware button delivery; mouse-side analogue of R-23 |
| R-27 | Networking Demo + Server-Side Code (Astral Heroes server as base) | in-progress | ~85% | Stages A-D merged (2026-06-29): `Apus.HttpServer` (Base), `Apus.Engine.HttpGameServer`, loopback test in CI, multi-process `demo/2-features/Networking`; extraction/transport decisions recorded. Left: finalize the assessment write-up, demo acceptance and operational checks (loopback does not prove the 1000-connection envelope), optional real AH-server check |
| R-28 | Audio Subsystem Activation | in-progress | ~70% | Level 1 on SDL2_mixer, file playback, `sound:ISoundSystem`, loop points, pitch, procedural streams, click-free stop and GUI SoundDemo for the implemented capabilities. Left: audibly smooth volume/pan slides (SDL: ~23 ms steps), music crossfade and its GUI example (needs miniaudio), diagnostics and backend/platform capability map (T6) |
| R-29 | macOS Desktop Support (SDL2/GL) | in-progress | ~95% | Base+demos on macOS CI, Original SimpleDemo via SDL2/OpenGL with Robot-API smoke (updated to HelloEngine; revalidation pending), distributable `.app` bundle, storage dirs out of the read-only bundle, `SIZE_CHANGED` handled. Left: Retina finding #1 (Linux HiDPI gating), real-hardware Retina/monitor-transfer acceptance, fullscreen/VSync/capture runtime checks (multi-window under R-02) |
| R-30 | iOS Platform Support | in-progress | ~40% | Gate-zero compile+link half proven by `platform/ios/shell/` (FPC trunk static archive in Xcode target, SDL2 UIKit lifecycle, GLES 3.0); engine TouchDemo renders on the iOS Simulator (2026-07-12) as a bring-up checkpoint. Left: HiDPI drawable size, touch and text/IME input, lifecycle, orientation/safe area, clean launch/exit on a physical iPhone |
| R-31 | Working Surface, Size & Orientation Model | in-progress | ~75% | **Schedule blocker (P1)**. Stages A (types+resolver+`tests/TestSurface`) and B (engine cutover, renames, registry) done, logical canvas (`canvasDPI` + `SetupLogicalCanvas`). Left: C (`FitPreviewWindow`, preview/CLI knobs), D (mobile safe area/orientation), runtime resize/fullscreen/DPI and device/preview acceptance; E (present shader, integer scale) on demand only |
| R-32 | Image Decoders: WebP / AVIF + PNG Decoder Choice | done | 100% | Done for WebP decoding and the PNG decoder decision: opt-in `-dWEBP`, bundled decoders for Win64/Linux x64/Android arm64, FPC reader Mono8/A8 fix; PNG choice stays compile-time (LodePNG faster). Outside: AVIF (on demand), Win32 binary, macOS/iOS, Android on-device run |
| R-33 | Text with Effects (`Apus.Engine.TextEffects`) | done | 100% | Port blocker B-17: `DrawTextFX` with color/offset/spread/gaussian-blur layers, GPU bake via `txt.Write` + LRU sprite cache, TextFXStyle integration; TextDemo screen 9, GL test vs CPU reference checked locally (CI only compiles GL tests) |
| R-34 | Steam Integration | done | 100% | Port blocker B-24, adopted by the port (`Spectro.Steam`): `Apus.Engine.SteamAPI` on Steamworks SDK 1.65, runtime-loaded `steam_api`, DLC ownership, achievements, callbacks pumped on `Engine\Frame\Begin`. The store-neutral entitlements API moved to R-37 |
| R-35 | Resource Sets: Overlay Data Roots + In-Place Texture Reload | done | 100% | Port blocker B-28. In-place reload done (2026-10-17): `ReloadFileImages` (single render window, between frames, image creation/destruction suspended), `Files.SelectFile`/`SelectNewest`, `tests/TestImageReload`. Overlay roots: the port switches themes through its own ZIP/folder provider on the public `IFileProvider` chain, so no engine work is needed for it; a stock overlay/PAK provider goes with B-03. Android context restore is R-24's integration |
| R-36 | UI Actions: Commands with Scoped Hotkeys | in-progress | ~60% | Scene actions share command state and handlers across menus, buttons and shortcuts. The API has a guide, a demo and tests. Left: bindings for focused subtrees, elements, windows and the application, input routing and Robot `ui.actions` |
| R-37 | Store Entitlements: Store-Neutral API + Mobile Stores | planned | ~5% | Split from R-34 (2026-10-22). Design only: ownership query by a game product id + "entitlements changed" signal; StoreKit (R-30) and Play Billing (R-24) backends, Steam as one more backend. Waits for mobile work |
| R-38 | UI Inspector (F12-like) | in-progress | ~70% | Inspect live elements and fields, pick by click and highlight geometry, edit style declarations and tokens, browse by scene and copy edits. Left: trace where resolved style values come from. Optional: forced states and shared style editing |
| R-39 | Gradient Fills for UI Shapes | in progress | ~90% | Drawing and styles done (2026-11-01): `TFill` (solid/linear/edge, up to 4 stops or a ramp), SDF shape shader on a tight mesh for `RoundRect` (fill + border, per-corner radii), `FillRect`/`FillRRect`/`Polygon` with a fill (vertex colors when exact); styles: `fill`/`border-color`/`fill-shade` take `linear(...)`/`edge(...)`, per-corner `radius`, `TFill.Mix` in transitions with a cross-fade fallback. Stock boxes already support a mesh-based `box-shadow`. Left: the SDF shadow profile (`Work/R-05_drawers_rework.md` 2.7), a style demo and later an ellipse shape |
| R-40 | Local GL Program Binary Cache | idea | 0% | Optional disk cache for generated GL programs. Measure repeat-launch gains and verify GLSL fallback. |
| R-41 | Stock 3D Shading: PBR + Shader Customization | in-progress | ~55% | Stock PBR (GGX, linear color, layout-keyed variants, normal maps, cutout shadows) works on desktop GL and desktop GLES. Implemented the hooks from customization stages 1, 3 and 5 (2026-12-05): `TShaderCustomization` with `Surface`, `Coverage` (shadow follows the cut-outs), `ObjectVertex`/`WorldVertex` (shadow moves with the mesh), `UsePBR(custom)`. Left: Racing acceptance of ground and wheel materials (RQ-49), `std/*` library, mobile GLES and Delphi, variant preparation (RQ-51), point lights, instancing |
| R-42 | Runtime Tuner for Published Variables | in-progress | implementation complete | Client acceptance, starting with Racing (RQ-53). Console and tuner UI verified in ShadowMap. |
| R-43 | Basic HDR Support | in-progress | RGBA16F 2D available | Preserve linear radiance through stock rendering. Applications choose how to present it. |
| R-44 | Resource System Evolution | design | audit pending | Audit ownership, loading and GPU memory. Add cubemaps and define recovery and format support. |

## GL Version Policy (locked 2026-07-03)

Two tiers, not a version ladder:
- **Baseline = GL 3.3 core (desktop) ↔ GLES 3.0 (mobile)** — the only complete, mandatory, fully tested render path. Contexts are always requested as 3.3 core / ES 3.0, never 4.x.
- **Modern = capability-gated opt-in fast paths** (in practice "GL 4.6 minus macOS"): persistent-mapped buffers (R-12), named resources/DSA (state-cache hygiene), MDI/compute when justified. Call sites test per-feature capability flags; the flags themselves are detected version-first (context ≥ the feature's core version ⇒ true, no extension-string parsing needed) with an extension check only as fallback for pre-core hardware. Every modern path keeps its baseline fallback.
- **GL 4.1 is not a tier — it is the macOS ceiling**: nothing load-bearing above baseline while macOS runs on GL.
- **Debug clamp**: a define (+ runtime switch) forces all modern caps off so the baseline path stays exercised on capable GPUs and in CI.
- Details: `Work/R-09_gl4x_research.md` (desktop, "Соглашение о версиях GL") + `Work/gles_mobile_research.md` (mobile).

## 2) Strategic Directions

### A. Engine Module Refactoring
- [ ] A1. Refine engine modules to use the new foundation API more idiomatically
- [ ] A2. Remove temporary migration leftovers and compatibility-style code
- [ ] A3. Simplify and reduce engine-module dependencies

### B. Targeted Base Refactoring
- [ ] B1. Identify small Base API gaps discovered during engine migration
- [ ] B2. Apply focused Base refactors with immediate engine adoption
- [ ] B3. Keep Base tracking/docs aligned when interfaces change

### C. Base Performance Optimization
- [ ] C1. Benchmark representative Base modules and hot paths
- [ ] C2. Identify bottlenecks and weak implementation points
- [ ] C3. Optimize internals while preserving existing APIs and behavior

### D. Architecture Changes
- [ ] D1. Identify architecture areas now worth redesigning after migration
- [ ] D2. Implement changes incrementally with working-demo validation
- [ ] D3. Preserve compatibility where practical during transition

### E. Platform & Build
- [ ] E1. Unify build scripts for engine/demo/tests
- [ ] E2. CI smoke pipeline for key demos
- [ ] E3. Close known FPC/Linux compatibility gaps
- [ ] E4. Restore Android as a supported mobile target
- [ ] E5. Add Apple (macOS desktop + iOS) as supported targets

### F. Core Runtime & Scenes
- [ ] F2. Safe scene transitions (including async loading)
- [ ] F3. Lifecycle diagnostics and error logging

### G. UI System
- [ ] G1. Core widgets with consistent behavior
- [ ] G2. Layout engine (adaptive behavior, alignment, spacing)
- [ ] G3. Testability of UI logic and events
- [ ] G4. Immediate-mode API wrapper for fast developer/debug UI on top of retained widgets

### H. Graphics / Render
- [ ] H1. Shader pipeline stability and diagnostics
- [ ] H2. Reliable texture/shader/buffer resource lifecycle
- [ ] H3. Performance improvements on representative scenes

### I. Assets & Resource Management
- [ ] I1. Allocation/free cycle control
- [ ] I2. Loading queues and priorities. The [file-image pipeline](manual/ch21_resource_system.md) now supports explicit background preparation via `RequestImage` / `IImageRequest`, backed by `Apus.WorkPool`. Callers take the prepared image or create a texture when needed. DDS textures use the mip chain from the file.
- [ ] I3. Unified resource ownership rules

### J. Audio
- [ ] J1. Backend behavior unification (BASS/SDL/IMX)
- [ ] J2. Playback/streaming diagnostics
- [ ] J3. Test scenarios for baseline audio use cases

### K. Networking
- [ ] K1. TCP/HTTP baseline scenarios
- [ ] K2. Error handling/timeouts/retry behavior
- [ ] K3. Minimal integration tests

### L. Tooling & Developer Experience
- [ ] L1. Engine5 project template
- [ ] L2. Migration-path documentation (Engine4 -> Engine5)
- [ ] L3. Pre-release check suite
- [ ] L4. Consumer onboarding and fail-early diagnostics (from the Racing MaterialLab first-contact feedback, 2026-11-17; detailed list with code references in `Work/engine_friendliness_2026-11-17.md`). Entry page [Using the Engine](manual/using_the_engine.md) is tracked. Review it and link it from the READMEs. Fail early: validate UI element names in the constructor instead of the `UI\ItemCreated` handler whose exception EventMan swallows; name the owner in `Duplicate object name`. Opposite key-handler result conventions (`TUIElement.onKey` false = consumed, `TGameScene.onKeyDown` true = consumed). Readable failures: line info in `ExceptionMsg` stack traces, collapse a repeated frame error, a toast for the first swallowed error in debug builds. Doc fixes: `TTexture.SetFilter` comment, `IShader.Build` error contract, signal lists in widget class comments. Tactical: scrollbar drag rounds to an integer (`TUIScrollBar`)

## 3) Feature Cards

### [R-01] Core OpenGL Pipeline Modernization
- Status: **done**
- Core profile, VBO/IBO pipeline, NSight debugging complete.

### [R-02] Multi-Window, Multi-Monitor, and Hot DPI-Awareness
- Status: in-progress (~75%) | Priority: P0 | Area: Platform
- Value: Modern desktop app behavior across displays and DPI changes without restart.
- Scope: support multiple engine windows with shared GL context; map windows to monitors; react to runtime DPI changes and re-layout/re-scale correctly without restart. Per-window render threads, shared context, `AddWindow`/`RemoveWindow` API.
- Out of scope: per-platform native custom window chrome; multi-GPU collaborative rendering.
- Remaining:
  - [ ] Window placement and fullscreen behavior validated on multiple monitors.
  - [ ] Runtime DPI change triggers correct viewport/UI scaling without restart.
  - [x] Style caches safe for window render threads (2026-11-01): the fill cache (`Apus.Engine.Style`) and the `url()`/unsupported image lists (`Apus.Engine.DefaultStyle`) are guarded by leaf locks, `transpBgnd`/`blendModeChanged` are per render thread. Hints now draw directly on the canvas (`0896ec62`). Left: the lazy `tickImage` in DefaultStyle and style catalog/token changes during rendering.
  - [x] Isolate mutable GL programs per render context (2026-11-30, `acc51da1`). `TestWindowSceneShow` checks that the main and secondary windows use distinct shape programs.
  - WindowLab on Win64 FPC (2026-12-26): three cycles of opening two tool windows together, updating both counters and closing each window passed on native Windows and SDL. The earlier hang and lock timeout did not recur.
  - The debug overlay follows the last activated window (`c5ae624e`). FPS was visible on the main window after closing the tools. Verify refresh when switching focus back while a tool remains open.
- Plan: `Work/R-02_multiwindow_plan.md`

### [R-03] Native AEM Pipeline + Blender Export
- Status: in-progress (~50%) | Priority: P1 | Area: Resources
- Value: Make AEM the native high-performance path for models/animations, with a Blender export plugin.
- Delivery order: prototype the static workflow using [AEM v0](aem_format.md), then add skeletal models and animation. Both stages include direct Blender export and a documented game workflow.
- Out of scope: full DCC ecosystem beyond Blender in first iteration.
- Acceptance Criteria:
  - [x] Stage 1: Blender exports static AEM directly. The engine loads all three grandstand levels and renders the baked atlases in a standalone OpenGL scene.
  - [x] Stage 1: Racing loads and renders the grandstand with material slots, baked maps and all three LODs. Verified on Win64/OpenGL in Racing `4cf0ac1` with EngineRev `d44fa201` (2026-11-29), including the LOD transitions on Homeland.
  - [x] Stage 1: The [static AEM guide](manual/aem_static_assets.md) covers Blender preparation, AEM export, and game-side loading, placement and rendering.
  - [x] Stage 1: [Stock materials](manual/model_materials.md) render procedural meshes and static AEM 0.1 assets with sRGB color maps, GGX and cutout shadows (the shader itself is R-41). ModelMaterials was exercised on desktop GL and desktop GLES with the baseline feature set.
  - [x] Stage 1: Prepare stock material textures through the VFS in scene `Load` (`TModelStockMaterials.Create(asset)` and `Prepare`), then call `Upload` in `InitGfx`. Games can supply their own textures per binding via `SetTextures`. Engine support for staged preparation is in `694c21a2` (Racing RQ-50). See [Stock materials](manual/model_materials.md).
  - [ ] Stage 1: Run ModelMaterials on a mobile GLES target and check the Delphi build.
  - [ ] Stage 2: Blender export and the runtime support at least one production-like skeletal asset. CharAnimation runs through AEM, and the manual covers rig setup, clip export and playback.
  - [ ] Ultra-compact encoding mode documented and loadable.
- Notes: OBJ remains the baseline loader and AEM is the native model format. The `TModelAsset` and `TModelInstance` design comes from R-19 and provides the model layer for the 3D preview work. `demo/legacy/CharAnimation` returns on the AEM animation runtime in Stage 2. Plan: `Work/R-03_aem_pipeline_notes.md`.
- The stock PBR shader and the shadow pass were built during this work and moved to R-41 (2026-12-05): they are a render feature, not part of the AEM format.

### [R-04] Robot Interaction Layer
- Status: **done**
- File-based protocol, all commands, FPS telemetry, UI diagnostics. Protocol: `robot_api_protocol.md`.

### [R-05] CSS-Like UI Style System
- Status: in-progress (~70%) | Priority: P1 | Area: UI
- Value: Declarative, reusable UI styling via inherited text-defined styles.
- Scope: CSS-like text syntax for styles (`color: #fff; font: bold 14`), style inheritance from parent elements, `@ref` includes, state blocks (`hover:`, `pressed:`, `disabled:`), patch operations (`+key:val` / `-key`), named style catalog (`Styles['btn'] := '...'`), animated transitions via Tweenings. Drawer objects resolve styles instead of per-element draw procedures.
- Out of scope: full web-CSS parity; advanced layout features (→ R-14).
- Done: TStyleBlock, resolver, @refs, state blocks, patch, transitions, draw migration, StyleDemo, TStyleCatalog; font/color/styleClass removed from TUIElement; canonical key vocabulary + selective inheritance (`IsInheritedStyleKey`, 2026-09-02, driven by port blocker B-16); skinned widgets through the common box path (`background-image/tint/size/offset-x/y`, buttons and windows on `DrawCommonStyle`, `:focused` state, `TUIWindow.background` removed, 2026-09-05); content keys (`text-align/shadow/decoration/offset-x/y`) + state blocks inside named styles fixed (refs+tokens, 2026-09-05).
- Remaining:
  - [ ] Style resolution validated on real project screens (not only StyleDemo).
  - [ ] Resolver performance profiled; caching added if needed.
  - [ ] Visual regression tests via Robot API `pixel` command.
  - [x] Drawer rework stage 1 (2026-11-02): per-element state runtime with a fixed priority and a `pressed`/`checked` split, `ResolveStyleBox`/`DrawStyleBox`/`DrawElementBox`, blended values, default tokens under the theme, parts (`header { }`), `PixelWidth`; the file dialog buttons use it.
  - [x] Stock widgets use shared semantic theme tokens (2026-11-28). The standard focus mark follows the control contour, with a marker beside checkbox and radio labels. See [Standard widget themes](manual/using_the_engine.md#standard-widget-themes).
  - [ ] Drawer rework (`Work/R-05_drawers_rework.md`, 2026-11-01): stage 3 underlay/overlay phases (`box-shadow`, `outline`, `glow`, a border over the children by an explicit key); stage 5 text by style, typed values and units; stage 6 style sheets in files (PaintRaw E-38).
  - Deferred: `$varName` substitution via `Apus.Publics`.
- Design: `Work/R-05_notes.md`; drawer rework: `Work/R-05_drawers_rework.md`

### [R-06] 3D Material Pipeline: Normal Mapping
- Status: done | Priority: P1 | Area: Render
- Value: Per-pixel normal mapping in the stock mesh shader for static `TMesh`/`TGpuMesh` geometry.
- Implemented (committed on `engine5`, T1–T3): `MeshOps.ComputeNormals`/`ComputeTangents` co-located in `Apus.Engine.Mesh` (as a `MeshOps` class with static methods, not a bare proc — minor deviation from the locked design, but co-located in the unit as decided); normal-map branch in stock mesh shader (`LIGHT_NORMALMAP` flag, TBN reconstruction with Gram-Schmidt + `vTangent.w` handedness, `normalMap`/`normalStrength` uniforms, bound to unit 3); `shader.NormalMap(tex;strength)` / `NormalMapOff` state; `demo/3-advanced/NormalMap` ported onto `TMesh`+`MeshShapes.Box`+stock shader with computed/analytic toggle (key C); handedness fix (`35a79c5`/`33c698e`).
- Scope: see Implemented above.
- Out of scope: full PBR (→ R-41); `TMaterial` type (→ R-17/R-41); skinned-model tangents; procedural texture baking.
- Acceptance Criteria:
  - [x] `ComputeTangents(mesh)` in `Apus.Engine.Mesh` (`MeshOps.ComputeTangents`).
  - [x] Headless test: degenerate UV does not NaN; handedness sign correctness — `tests/TestMeshOps.dpr`, 9 checks, passes FPC x86+x64; no bugs found.
  - [x] Stock mesh shader does TBN normal mapping when normal map bound + mesh carries tangents; non-mapped draws unchanged.
  - [x] `demo/3-advanced/NormalMap` ported onto stock shader + ComputeTangents (TMesh SoA + MeshShapes.Box + MeshShapes.Torus).
  - [x] Tangent handedness validated on real surface — algebraically covered by TestMeshOps + guard test `TangentFrameMatchesShader`; visual sign-off passed (generated/computed paths identical, 2026-06-19).
  - [x] `TestMeshOps` wired into engine CI smoke (`tests/linux_smoke.sh` + `tests/windows_smoke.ps1`) — runs Win+Linux.
- Plan: `Work/R-06_normal_mapping_plan.md`

### [R-07] Geometry Library Overhaul (Single-First + Spatial)
- Status: in-progress (~88%) | Priority: P1 | Area: Core
- Value: Single-precision default for game math; spatial primitives and intersection/culling tests at DirectXMath-level coverage.
- Scope: make `single` (32-bit) the default precision in `Apus.Geom2D`/`Apus.Geom3D` (double-precision kept as explicit overloads); TVec3=12B (storage-compatible), TVec4=16B (SSE-friendly); add spatial primitives (ray, AABB, frustum, plane) with intersection and culling tests; SSE optimization for hot paths with pure Pascal fallback.
- Out of scope: full broadphase physics; BVH/scene-graph; OBB and sweep tests (deferred follow-up).
- Done: baseline merged into `engine5`; TVec3=12B / TVec4=16B; spatial primitives.
- Remaining:
  - [ ] Linux behavior fixed and validated.
  - [ ] Benchmarks executed; baseline deltas recorded.
  - [ ] Highest-impact functions get SSE optimization (with pure Pascal fallback).
  - [ ] Remaining modules (including SDL paths) migrated to current foundation APIs.
- Plan: `Work/R-07_geometry_library_plan.md`

### [R-08] UI Hit-Test for Out-of-Bounds Children
- Status: **done**
- Clip-threaded `FindElementAt` with `escapingOnly` mode for deep `noParentClip` descendants. Details: `Work/R-08_hittest_overlay_notes.md`.

### [R-09] GL Performance Modernization (Diagnose-First)
- Status: in-progress (~45%) | Priority: P1 | Area: Render
- Value: CPU/GPU efficiency improvements driven by measurement, not speculative batching.
- Key finding: no cheap 4.x wins remain standalone — real per-draw cost is `glBufferSubData` stream sync, which pays off only with R-12 (persistent ring-buffer) + Track C. **Next blocker: NSight baseline (author runs it).**
- Tracks:
  - **A — Telemetry** (done): per-frame draw/shader/texture/scissor counters in debug overlay.
  - **B — Cheap state wins** (done): redundant `glBindBuffer`/`glVertexAttribPointer`/`glUseProgram` eliminated.
  - **C — Opt-in batch API** (pending): `draw.Batching(on/off)` coalesces same-signature primitives; flushes on type/texture/state change. Target: tilemaps, sprite fields; integration seam for R-18 DebugDraw.
  - **D — GL 4.x research** (drafted): `Work/R-09_gl4x_research.md`.
- Remaining:
  - [ ] NSight baseline on a representative real scene; bottleneck documented.
  - [ ] Track C `draw.Batching` implemented if real use case warrants it.
  - [ ] One texture for fills and text: a white texel in the glyph-cache texture, so `FillRect`/shapes and text do not alternate textures (R-39 bench: ~6.5 us per fill+caption pair goes to the texture switch alone, more than the cost of the fill).
  - [ ] `debugGL` is always `true` (`Apus.Engine.OpenGL.pas:99`): `glGetError` after GL calls in every build; R-39 bench: x1.8 on consecutive `FillRect`, x7.6 on consecutive `RoundRect`. Turn it off in release builds.
  - [ ] Redraw on changes (PaintRaw E-11): `window.KeepRendering(ms)` - an atomic max of a render deadline, a consumable next-frame request (`0`), a guaranteed final frame, one decision method for the main and the extra windows; style transitions call it themselves, endless animations extend it from the drawer; children outside the clip are not drawn; then `TUIScene.Process` returns `false` when idle. Design: `Work/R-05_drawers_rework.md` 2.6.
  - [ ] Simple stock shader fixes, found in R-03 (`Work/R-03_stock_materials.md`, section 14). The PBR shader is covered by R-41.
    - Lighting is applied only when both ambient and direct light are set (`HasAll(LIGHT_AMBIENT_ON+LIGHT_DIRECT_ON)` in `BuildFragmentShader`).
    - `PointLight` sets `LIGHT_POINT_ON`. The shader still needs to apply the point light.
    - `Material(color,shininess)` applies only the RGB tint. Shininess and material alpha are unused.
    - Stage 0 defaults to `Modulate2x`, which applies a gain of `255/128` to the texture modulation. Decide on a default for mesh draws.
- Journal: `Work/R-09_notes.md`

### [R-10] UI Widget System Refactor
- Status: **done**
- TUIElement slimmed, widget decomposition complete, draw infrastructure migrated. Follow-ups: R-14 (new widgets), R-05 (style pipeline).

### [R-11] Headless/NOGFX Backend for CI
- Status: idea | Priority: P2 | Area: Platform
- Value: Run app/scene/UI tests on CI without native window or GPU.
- Scope: add a `NoGfx` platform backend + headless `IGraphicsSystem` stub that satisfies all engine interfaces with no-ops; controllable frame pump and time; synthetic input injection (`ui.click`/`ui.move`/`ui.type`); CI integration. Tests observe UI state/event outcomes without a display.
- Out of scope: full software rasterizer in MVP; pixel-perfect visual parity with hardware rendering.
- Acceptance Criteria:
  - [ ] Engine starts and executes frames in headless mode (no window/OpenGL context).
  - [ ] Tests inject synthetic input and observe deterministic UI state.
  - [ ] At least one GUI flow validated in CI via headless mode.
- Staged delivery: (1) NoGfx no-op backend + headless platform + frame pump; (2) test helpers (`click`/`move`/`type`/`advanceFrames`); (3) optional CPU offscreen rendering.

### [R-12] Graphics: Text + Streaming Buffers
- Status: planned (~5%) | Priority: P1 | Area: Render
- Value: Reduce CPU overhead in text-heavy UI and dynamic geometry updates.
- Scope: persistent text-draw cache (reuse vertex buffers for static labels); ring-buffer transient streaming path (`IRingBuffer`); deterministic invalidation on glyph atlas change.
- Out of scope: text layout/shaping rewrite; replacing glyph cache.
- Notes: gated on NSight baseline from R-09 Track A. Targets the 2D/text painter path (R-19 §15 COEXIST left it untouched). GL 4.4 persistent-mapped-buffer option tracked in `Work/R-09_gl4x_research.md`.
- Acceptance Criteria:
  - [ ] Repeated persistent labels reuse geometry (no per-frame rebuild in steady state).
  - [ ] Glyph cache invalidation reliably invalidates dependent text buffers.
  - [ ] Public `IRingBuffer` interface implemented and used as transient streaming contract.
  - [ ] Ring-buffer overflow behavior is deterministic and documented.
  - [ ] Profiling on one representative scene shows measurable CPU reduction.

### [R-13] Robot API Input Simulation
- Status: in-progress (~90%) | Priority: P2 | Area: Tooling
- Value: Enable automated UI interaction tests via Robot API without manual user input.
- Scope: extend the existing file-based Robot API (R-04) with input simulation. Enables scripted test flows: open dialog → fill field → click button → verify state via `ui.element`.
- Done (a different shape than planned: OS-free virtual input per window instead of element-level commands; spec `robot_api_protocol.md`, "Virtual input"):
  - [x] virtual mouse: `input.mode`/`reset`/`state`/`wait`, `mouse.move/down/up/click/wheel` through the regular routing (hit-test, hover, capture)
  - [x] Virtual keyboard (2026-10-20). `key.down/up/tap` (`KEY`/`SCAN`, `MODS`, `HOLD` ms) and `key.type` use regular window input dispatch. Scancodes are USB HID on every platform (`Scan.*`).
  - [x] `-ROBOT=VIRTUAL` starts with physical input isolated. Startup without taking focus was checked in Racing on native Windows (RQ-13). SDL activation limits are documented in the [Robot API protocol](robot_api_protocol.md#run-without-a-user--robotvirtual).
- Remaining:
  - [ ] `ui.focus` command (programmatic focus set)
  - [ ] element-level shortcuts if scripts need them (`ui.click` by name = `ui.element` + `mouse.click` today)

### [R-14] UI Widget Expansion
- Status: in-progress (~20%) | Priority: P1 | Area: UI
- Value: Extend the UI toolkit with commonly needed widgets absent from the current set.
- Widget list:
  1. **TUIProgressBar** — display-only bar (value/min/max/fill direction)
  2. **TUISection** — collapsing/expanding section header with arrow indicator
  3. **TUINumericField** — Blender-style display+drag+edit for float/int
  4. **TUITabControl** — tab strip + content area
  5. **TUIMenu** — menu bar + popup/context menus with keyboard nav
  6. **TUISpinner** — numeric EditBox with ▲▼ step buttons
  7. **TUITreeView** — hierarchical list with expand/collapse
  8. **TUIColorPicker** — shipped 2026-11-15 (`Apus.Engine.UIColorPicker`). Color button with a replaceable picker, optional alpha, RGB/HEX readouts, a shared five-color ARGB MRU and preview/commit/cancel. `demo/2-features/UILab` includes a custom HEX editor. Racing checked the picker under RQ-40. Color Combo remains open. See [Color Picker](manual/ui_color_picker.md).
  9. **TUIFileDialog** — modal open/save (own module, custom UI not OS-native; done, merged into engine5 2026-11-01)
  10. **TUITable** — columns, sorting, single selection (own module `UITable`, done, merged into engine5 2026-11-01; the file dialog lists folders with it)
  11. **TUISlider** — shipped 2026-12-09 (`UIWidgets`). Horizontal value slider: min/max/step, linear, logarithmic or cubic scale (`TVarScale` of `Apus.Publics`), `onChanging` while dragging and `onChange` at the end, Shift for a fine drag, Left/Right/Home/End. A value set by code is not clamped. `tests/TestUISlider`, three sliders in `demo/2-features/UILab`. Not yet: `linkedValue:PSingle`, vertical orientation.
- Label/button enhancements: icon support (texture region beside text), Ctrl+C text copy from focused static labels.
- Module split: `UIWidgets` (primitives) + `UIComposite` (composites that own child widgets) + `UIColorPicker` + `UIFileDialog`.
- Out of scope: animation on Section; TreeView drag-drop; OS-native file dialog.
- Mouse resize (PaintRaw E-10, `Work/R-14_ui_resize.md`). `SetResizable` with min/max size, `TUISplitter.canResize`, and edge-resizable file-dialog navigation and Places panes (`TestUIResize`). Favorites precede recent folders. Remaining work includes the panel stack and sidebar/dock host (`panel-resizing.md` in PaintRaw). The popup-menu sketch in `Work/R-14_popup_menu.md` awaits review.
- Next (2026-11-01, `Work/R-05_drawers_rework.md`): the window frame through the shared style box path with a soft shadow (PaintRaw E-32 p. 3, E-39 p. 21; frame geometry agrees with the drag/resize zones of `GetAreaType`) as the first consumer of the drawer rework; a cell/row callback for `TUITable` (E-39 p. 17); a dialog request with roles in `MessageScene` (E-32 p. 6); an engine icon set (E-39 p. 20).

### [R-15] Demo Suite Restructuring
- Status: in-progress (~95%) | Priority: P1 | Area: Tooling
- Value: Coherent, progressive demo suite for onboarding, API reference, and CI validation.
- Done: `InputDemo`, `Draw2D`, `TextDemo` created and integrated.
- 2026-12-19: audited all 23 active projects, reviewed the legacy examples and agreed the 20-project target suite. Fixed the ProjectTemplate DPI positioning, Networking event handling, Draw2D depth example and UI contrast issues. See [Demo Plan](demo/demo_plan.md) and [Demo Inventory](demo/demo_inventory.md).
- Remaining:
  - [x] Directory structure → `1-start/`, `2-features/`, `3-advanced/`
  - [x] HelloEngine demo (replaces SimpleDemo); Scenes and Tweenings revised.
  - [x] Text demo with font/Unicode/formatting showcase (`TextDemo`)
  - [x] Draw2D with NinePatch (procedural stretch/tiled/animated) and clip/blend screens (10 screens).
  - [x] File-loaded nine-patch example, remaining EngineTest graphics/resource cases, shared font resource.
  - [x] Merge UI into UILab, transfer disabled styling examples to StyleDemo (verified Win64 FPC).
  - [x] InputDemo merges keyboard/mouse diagnostics and ControllerDemo, including four device slots and D-pad navigation (verified Win64 native, SDL and virtual SDL devices).
  - [x] WindowLab combines MultiWindow, UIScaleDPI, WindowFrame and the legacy Borderless example (verified Win64 native and SDL).
  - [x] MeshLab focus framing; MeshStress (VertexBuffer), cascaded shadows in ShadowMap and nested render targets in AdvTex.
  - [x] SoundDemo GUI with console-script compatibility.
  - [x] Retired EngineTest and NinePatch after transferring the useful cases to active demos and tests.
  - [x] All 20 demos built, captured a frame and exited on Win64 (FPC 3.2.2 and Delphi 12.2) and Linux (FPC 3.2.2, WSL/Xvfb) on 2026-12-26.
  - [ ] Verify macOS and the grouped demo builds in CI.
- Plan: `demo/demo_plan.md`

### [R-16] Console Modernization
- Status: in-progress (~90%) | Priority: P1 | Area: Tooling
- Value: Replace the monolithic `Console.pas` (mixed buffer/render/command logic) with a layered, maintainable in-game console.
- Scope: dissolve `Console.pas` into separate concerns — log mirror feeds `ConsoleScene`'s buffer, `CmdProc` handles commands with an `OnOutput` sink, DEBUG/ERROR messages bridge to the log. UX improvements: two-tier log filter, timestamp toggle, `clear`/`loglevel` commands, Ctrl+C clipboard copy, DPI-scaled font, per-source color palette.
- Done: Console.pas dissolved; ConsoleScene owns log buffer; two-tier filter, timestamp toggle, `clear`/`loglevel`, Ctrl+C clipboard, DPI-scaled font, per-source colors. Merged to master.
- Scroll rework: R-42 restored wheel scrolling. The console follows new lines when at the bottom and computes the end position from the rendered viewport height (`e0ea2e1f`).
- Remaining:
  - [ ] SDL: verify Enter on a physical keyboard. The virtual keyboard submitted `clear` on Win64 (2026-12-26).
  - [ ] GUI build: verify title-bar scaling across monitors and physical Enter. The Win64 FPC GUI build submitted `clear` with virtual input at 192 DPI.
- Plan: `Work/R-16_console_modernization.md`

### [R-17] 3D Game Architecture Probe (Skeleton-First)
- Status: design (~5%) — seam-ordered plan `Work/R-17_probe_plan_seam_ordered.md` | Priority: P1 | Area: Render/Core
- Value: No real 3D game has been built on this engine. Build a top-down integrated 3D skeleton to expose architecture white spots at subsystem seams — before committing to features like R-06 or a real game.
- Guiding rule: new abstractions only if they provably simplify calling code vs. inline. Entities are hypotheses, not a checklist. Scale matters — pain only appears at realistic multiplicity (many objects, several passes, several materials).
- Scope: render a scene with ≥2 passes + ≥2 materials; start fully inline; add abstractions only where inline actually hurts. Placeholder content is fine.
- Out of scope: real game; full PBR; committing to final public API.
- Seam audit (2026-06-05): no retained-mode 3D types exist — no `TCamera`, `TMaterial`, `TRenderPass`, `TSceneGraph`. Engine = 2D immediate-mode painter with 3D bolted onto global services.
- Acceptance Criteria:
  - [ ] Skeleton renders multi-pass 3D at realistic multiplicity, coexisting with UI.
  - [ ] Written fully inline first (measurable no-abstraction baseline).
  - [ ] Per-candidate entity: verdict recorded — adopted (with concrete call-site simplification) or rejected/deferred.
  - [ ] Findings report: each point of raw-GL/global-state/duplicate-logic → new card or "leave inline."

### [R-18] Debug Draw Primitives (3D Gizmos)
- Status: in-progress (~95%) — T1–T5 committed on engine5 (`6348db78`, `27030e44`, `0e14aef7`), author-verified 2026-06-17; demos build on Linux CI; left: Delphi compile check | Priority: P2 | Area: Render/Tooling
- Value: Ready-made debug/visualization primitives (axes, arrows, grid, box, sphere, capsule) without hand-rolling gizmos in every demo.
- Scope:
  - **Solids** (primary): cached `TGpuMesh` from R-20 MeshShapes, lit by stock mesh shader, colour via `materialColor` tint uniform. Set: `Arrow3D`, `Axes`, `Box`, `Sphere`, `Capsule`.
  - **Lines** (exception): `Grid`, `Arrow2D`, `BoxWire`, `Line` — immediate `draw.Line3D`.
  - **Session model**: `SetupRender`/`Flush`; no retained queue. Batching deferred to R-09 Track C.
  - `materialColor` tint uniform: implements `shader.Material` colour in mesh-path only; painter untouched; default white = no-op.
  - Showcase folded into `demo/2-features/MeshLab` (no separate demo/DebugDraw).
- Out of scope: 3D line batching (→ R-09 Track C); retained draw queue with per-shape duration; oriented box `BoxM`; specular in `shader.Material`.
- Acceptance Criteria:
  - [ ] `Apus.Engine.DebugDraw` provides solid set + line set without modifying `IDrawer`/`TDrawer`.
  - [ ] Solid shapes rendered as cached `TGpuMesh` via stock mesh shader + `materialColor` tint.
  - [ ] `demo/3-advanced/NormalMap` `DrawGrid` ported onto `DebugDraw` with equivalent visuals.
  - [ ] `demo/2-features/MeshLab` showcases all primitives.
  - [ ] Compiles FPC+Delphi, Win/Linux.
- Implementation plan (T1–T5): `Work/R-18_implementation_plan.md`. Design: `Work/R-18_debug_shapes.md`.

### [R-19] Mesh Representation Unification & Rework
- Status: **done** (geometry level, 2026-06-12)
- `TGpuLayout` + SoA `TMesh` + `TGpuMesh` + geometry-only OBJ loader. Headless gates pass; MeshLab author-validated. Design: `Work/R-19_mesh_design.md`.
- Moved OUT: `TModel`/AEM + GPU-skin/instancing → R-03; legacy migration (`Mesh3D`→`Mesh` rename, IQM drop) → deferred.

### [R-20] Mesh Shape Generators (Procedural Primitives)
- Status: **done** (2026-06-13)
- 6 generators (Box/Cylinder/Plane/Octasphere/UVSphere/Torus) + `TMesh.Append`. 59 tests pass Win32/Win64. Design: `Work/R-20_meshshapes_design.md`.
- Note: Plane uses XY/+Z orientation (author decision; differs from design doc's XZ/+Y).

### [R-21] Mesh Editing Operations (Stateful Wrapper)
- Status: idea | Priority: P2 | Area: Render/Tooling
- Value: A home for topology-heavy mesh operations (smoothing, subdivision, decimation, boolean, bridge) that share expensive derived structures, without bloating the lean `TMesh` container.
- Disposition: **design now, build on demand.** No commitment to implement yet — the first real heavy consumer gates the build (otherwise we design adjacency/BVH against imaginary ops).
- Model — hybrid:
  - **One-pass, structure-free ops** (ComputeNormals/ComputeTangents/Weld/RecalculateBounds/Flip) stay as plain unit-level procedures in `Apus.Engine.Mesh` — no wrapper, no ceremony at the call site. (ComputeTangents lands here via R-06.)
  - **Heavy ops sharing a derived structure** get a stateful coordinator (`TMeshEditor`) that builds the structure once and dirty-tracks it across a chain of edits.
- Derived structures are **detachable first-class objects**, not private fields of the editor:
  - `TMeshAdjacency` (vertex→faces, vertex→vertex, edge→faces / half-edge)
  - `TMeshSpatial` (octree / BVH / hash — variant chosen per query: weld/raycast/boolean)
  - `TMeshTags` (per-vertex / face / edge marks)
  - Lifetime owned by the holder: can be passed into the editor (reuse), detached and kept after editing (e.g. an octree surviving as a runtime accelerator), or dropped. The editor coordinates + invalidates them while editing; once detached, a structure is a snapshot whose validity is the holder's contract.
- Orientation op: **bridge** — join two loops/polylines with a surface (the join itself only; boundary/loop *selection* is a separate subtask). Reveals that even one op splits across the hybrid: bridging two raw polylines is pure construction (one-pass/generator), bridging two boundary loops of a live mesh needs adjacency (editor).
- Out of scope (until a driver appears): concrete heavy ops, the editor's public API shape, structure internals (half-edge layout, BVH vs octree).
- Note: detailed design deferred to a `Work/R-21_*` doc when promoted to a real card. Background: discussed 2026-06-17 alongside R-06/R-19.

### [R-22] Toast Notifications (Implement + Extend `FireMessage`)
- Status: **done** (2026-06-20) | commits `d489ef8`, `eef94aa` on engine5
- `Apus.Engine.Notifications` overlay: `ShowToast`/kinds/4 anchors/`toastConfig`, R-05-themed, SML, stacking+dissolve via `TTweening`, hover-freeze, click-dismiss, thread-safe ingest. `FireMessage`→`ShowToast`. Design: `Work/R-22_notifications_design.md`.
- Deferred: cross-line SML spans, 9-patch/icon look, top/edge anchors, OS-native/tray, history, sound, in-toast buttons.

### [R-23] Keyboard Input Pipeline Unification (Callbacks over Signals)
- Status: **done** — committed on engine5 (`f811e93`..`361bb9a`) | Priority: P1 | Area: Core Runtime / Input
- Value: keyboard input used to flow through **two independent `KBD\*` subscribers** — `TGame.onKbdEvent` (per-scene buffer + `SCENE\<name>\KeyDown` signal + internal hotkeys) and `TUIScene.KbdEventHandler` (focus / `ProcessHotKey`). Running in parallel, a gameplay hotkey (e.g. `[C]`) fired even while typing into a focused/modal field. The fix collapses both into one ordered pipeline, replacing key signals with synchronous callbacks (deterministic order, easier debug; async is now explicit via `Threads`/`Signal` inside a callback).
- **IMPLEMENTED 2026-06-19** (branch `engine5`, compiles x64+x86 on the full demo graph):
  - `KBD\*` is the single platform ingress, consumed only by `TGame`, which buffers into the kbd-topmost scene. `TWindow.OnFrame` drains every active scene via `PumpInput` (each key with the shift keys of its event) before `ProcessScenes` (render-synced, not in `Process`).
  - `TGameScene` (Scene.pas): key buffer split into `keyBuffer` (down/up → dispatched) + `charBuffer` (text → `ReadKey`); `WriteKey` packs `keyCode|scancode<<16|pressed<<24` (key-up included), `WriteChar` feeds char buffer; `SetStatus` clears buffers on leaving active.
  - `DispatchKey(key;scancode;shift;pressed):boolean` = single routing dispatcher, owns the `RegisterHotKey` table (matched on press). `onKeyDown`/`onKeyUp` are final-receiver virtuals (symmetric with `onMouseDown/Up`) — table lives in the dispatcher so a receiver override can't bypass it. `TUIScene.DispatchKey` runs focus/`ProcessHotKey` first, falls to `inherited` (gameplay) only when no element holds focus — the gate that kills `[C]`-while-typing.
  - Removed: `SCENE\..\KeyDown/KeyUp` signal (Game.pas), `TUIScene`'s `SetEventHandler('Kbd',...)`. `ProcessHotKey` (UITypes.pas) now returns `boolean`. `MessageScene` Enter/Escape → button `SetHotKey`.
  - Demos: NormalMap (`RegisterHotKey` showcase), MeshLab (`onKeyDown` override), InputDemo (`onKeyDown`/`onKeyUp` + char via `ReadKey`) — all drop `SetEventHandler`/`WordFromTag`/`RemoveEventHandler`.
- Out of scope (deliberate): `ConsoleScene`/`TweakScene` stay on raw `KBD\KeyDown` (global debug overlays, like `HandleInternalHotkeys`); full hotkey-mechanism unification = architecture-review #6. `ReadKey`/`KeyPressed` polling kept (orthogonal channel); no separate `onChar` hook this pass.
- Pending: runtime/visual sign-off (input now deferred ~1 frame, frame-synced like mouse) + commit.
- Mouse-side analogue: see **R-26** (window-level mouse dispatch); same "callbacks/single dispatch over per-scene loops" direction.
- Design doc: `Work/scene_onkeydown_design.md`.

### [R-24] Android Platform Revival
- Status: in-progress | Priority: P1 | Area: Platform / Build / Mobile
- Value: Restore Android as a real supported Engine5 target instead of legacy code behind stale project metadata. A working Android path proves the platform layer, GLES renderer, resource loading, touch/input, and mobile audio abstractions are not desktop-only assumptions.
- Restoration spike, not a full mobile port. Five staged layers: bootstrap/lifecycle, window/GLES context, GLES renderer, input, resources/audio. SDL-first shell locked (Android as "just another SDL target"); native JNI bridge stays a documented follow-up (legacy GLSurfaceView bindings parked behind `ANDROID_NATIVE_JNI`).
- Done, S0 of S0–S5 (2026-07-06, merged to engine5): IDE-independent CLI pipeline under `platform/android/` — FPC trunk cross-compiler with NDK `ld.lld` linking (`-XLL`, local patch `patches/fpc-android-lld.patch`), SDL 2.30.9 APK packaging (Gradle 8.11.1 / AGP 8.10.1 / SDK 36 / NDK r27d / min API 21, all pinned), and an Engine5 compile gate linking the full `GameApp` closure for aarch64-android into the debug APK. Toolchain status quo recorded in `platform/android/toolchain.lock.md`. GLES runtime path proven on Windows via a native ES context (SimpleDemo renders; `GLDESKTOP`/`GLES` define split, `oglpES` profile).
- Done, S1 (2026-07-12): TouchDemo runs on the API 36 ARM64 emulator through Pascal `SDL_main`, creates an accepted GLES 3.0 context, and renders the line diagnostic and packaged PNG sprite at the native `720x1280` / 320 dpi smoke-profile size. SDL's unified pointer path handles primary-touch drag; immersive sticky mode covers the entire display; continuous demo redraw avoids relying on undefined mobile backbuffer preservation; `Apus.Log` mirrors `Forced+` messages to logcat under `ApusEngine`.
- Next: pause/resume and GLES context restoration, clean exit, text input, then CI compile/package/runtime gates. Add safe-area placement when TouchDemo gains important edge UI.
- Out of scope for MVP: iOS revival, store packaging polish, push, background services, full gamepad coverage, Android UI skins.
- Acceptance Criteria:
  - [x] A minimal Engine5 demo builds for Android64 from documented steps. *(TouchDemo, arm64-v8a debug APK.)*
  - [ ] The demo starts, creates a GLES context, renders a textured/UI scene, and exits cleanly.
  - [x] Assets load from APK/package resources and writable app storage is documented. *(`sprite.png` is copied through `Apus.Android` into app-private `app_Data`.)*
  - [ ] Touch input and text input reach the unified Engine5 input/UI path.
  - [x] At least one baseline sound/media playback path is verified or explicitly deferred. *(Explicitly deferred to R-28/miniaudio; legacy SoundPool/MediaPlayer path parked behind `ANDROID_LEGACY_AUDIO`.)*
  - [x] Android code paths compile without deprecated `PainterGL`/`PainterGL2`. *(Full-closure compile gate is green; `Apus.Engine.AndroidGame.pas` deleted in the GLES cleanup.)*
- Design / options / staging / build process: `Work/R-24_android_revival.md`. GLES versions/bindings/limitations research (shared with R-30): `Work/gles_mobile_research.md`.

### [R-25] Immediate Mode GUI API Wrapper
- Status: design (~5%) — API and acceptance in `Work/R-25_immediate_mode_gui.md`, no code yet | Priority: P2 | Area: UI / Tooling
- Goal: add an ImGui-like API wrapper for quickly declaring developer-facing UI each frame, without replacing the existing retained UI system.
- Value: make debug panels, runtime tuning controls, demo knobs, lightweight inspectors, and future `TweakScene`-style tools cheap to write and easy to remove, while keeping the engine's current input, focus, style, DPI, Robot API, and widget rendering path.
- Direction: **hybrid immediate-over-retained**. User code calls `BeginFrame`/`BeginWindow`/`Button`/`SliderFloat`/`Checkbox` each frame; the implementation keeps a stable cache of `TUIElement`/`TUIButton`/`TUIEditBox`/`TUIWindow` instances keyed by immediate IDs and updates/hides them at `EndFrame`.
- First scope:
  - [ ] `Apus.Engine.ImUI` context with `BeginFrame(root)` / `EndFrame`.
  - [ ] window/panel stack, vertical cursor layout, stable ID stack (`PushID`/`PopID`).
  - [ ] MVP widgets: `Text`, `Button`, `Checkbox`, `SliderFloat`, `InputText`, separator/spacer.
  - [ ] optional overlay scene for debug tools, plus direct use over any `TUIScene`.
  - [ ] demo or UI Lab section showing a stats/tuning panel and at least one editable value.
- Out of scope for MVP: docking, tables, complex popups/menus, custom skin editor, a second independent hit-test/input/rendering system, replacing production retained UI screens.
- Acceptance Criteria:
  - [ ] A demo panel can be rebuilt every frame from immediate calls without leaking UI elements or losing stable interactive state.
  - [ ] Button click, checkbox toggle, float slider, and text edit round-trip through caller-owned variables.
  - [ ] Controls use existing `TUIScene` input/focus/style/rendering behavior and appear in Robot API UI tree diagnostics.
  - [ ] Duplicate labels can be disambiguated with `PushID` or explicit IDs.
  - [ ] The retained widget tree is pruned/hidden predictably when immediate calls disappear.
  - [ ] The first implementation compiles on Delphi/FPC and does not require new external libraries.
- Design note: `Work/R-25_immediate_mode_gui.md`.

### [R-26] Mouse/Pointer Input Pipeline Unification (Window-Level Dispatch)
- Status: **done** (2026-06-25) | Priority: P1 | Area: Core Runtime / Input
- Value: mouse input used to run a per-scene `NotifyScenesMouse*` loop — every active `TUIScene` re-ran the same hit-test, causing double-toggle when scenes overlapped, and button release could miss a capturing element. The mouse-side analogue of R-23 (keyboard): one ordered window-level dispatch instead of parallel per-scene consumers.
- Implemented (committed on `engine5`, `1083666f` + capture/drag fixes `e20e4f18`/`c3ceaa48`/`f87c8413`/`ac8e0385`):
  - `DispatchMouseMove/Button/Wheel` in `UIScene`: hit-test + UI delivery happen once per window per frame (fixes double-toggle on overlapping active scenes).
  - `TMoveKind` (`mkLeave/mkMove/mkEnter`) on move events so a gameplay scene distinguishes in-world motion from the cursor crossing onto/off a consuming UI element; dispatcher tracks prev-frame `overUI` on the window. Demos/tools moved from `underMouse.GetRoot` guards to `window.moveKind=mkMove`.
  - Capture-aware button delivery: while an element holds the mouse (`hooked`/`cmVirtual`), button events go to it so it can end the capture (fixes frozen subtree after a slider drag); `onMouseMove` reaches `cmVirtual`-captured elements during drag.
  - Wheel consumed by a real control; buttons still forwarded to all active scenes (TweakScene/StyleDemo right-click bind rely on it); disabled UI roots skipped so fading scenes stop receiving input.
- Out of scope: full pointer-occlusion/capture parity on SDL (tracked in `Work/engine_work_ahead.md` release-tail).

### [R-27] Networking Demo + Server-Side Code (Astral Heroes server as base)
- Status: in-progress (~85%) — stages A-D merged into engine5 (`cf64c089`, 2026-06-29); left: stage E assessment (AC3), demo sign-off, optional F (real AH server) | Priority: P1 | Area: Networking / Tooling
- Value: `Apus.Engine.HttpGameClient` (former `Networking3`) is a client of an online game service (accounts/auth, long-poll + batched POST over HTTP) that currently has **no server to talk to** — it is effectively dead, untestable code. The original counterpart it was written against is the **Astral Heroes server** (author-owned, external to this repo). Base it on that instead of building a server from scratch.
- Direction: take the AH server as the reference/starting point; build a demo where the engine client talks to a running server; **assess which parts of the server code are generic enough to extract into the engine/Base** (candidate: an `Apus.HttpServer` over `Apus.Socket`/`Apus.TCP`, reusing `Apus.HttpRequests` parsing and/or `Apus.SCGI`) versus what stays game-specific demo code. The extraction scope is itself part of the task — decide, don't assume.
- Existing building blocks: `Apus.Socket` → `Apus.TCP` → `Apus.HttpRequests` (client-side parse), `Apus.SCGI` (server protocol). The HTTP server class `Apus.HttpServer` was added by this card (stage A).
- Scope:
  - Stand up the AH server (or a trimmed slice of it) as the demo backend.
  - A demo where `HttpGameClient` performs a real session against it (account/auth, message round-trip).
  - Extract reusable server pieces into the engine/Base where it clearly pays off; keep game-specific logic demo-local.
  - Add loopback integration tests for the networking stack (`Socket`→`TCP`→`HttpRequests`→`HttpGameClient`) runnable in CI.
- Out of scope: a general-purpose production web server; full AH server feature parity; replacing the existing AH backend.
- Open assessment (decide during the task): how much of the AH server is generic vs game-specific; whether `Apus.SCGI`/`Apus.TCP` already cover the listener/accept needs or a new `Apus.HttpServer` is warranted; licensing/dependency footprint of the server code.
- Acceptance Criteria:
  - [ ] A demo runs the engine client against the server over loopback (auth + message round-trip).
  - [ ] At least one networking integration test runs in CI (Win+Linux) on the loopback path.
  - [ ] A recorded decision on what (if anything) moves into the engine/Base, and where.

### [R-28] Audio Subsystem Activation
- Status: in-progress (~70%) | Priority: **P1 — schedule blocker** | Area: Audio
- Working doc (authoritative for detail): `Work/R-28_audio_activation.md` — code inventory, backend landscape, decisions, plan T0–T8, status log.
- Requirements (author, 2026-07-03): level 1 (the gate) = play samples and music as-is + volume control; level 2 = loops with loop points, fades and music crossfades, pitch, panning, live control of playing channels.
- Backends: **SDL2_mixer** (`Apus.Engine.SoundSDL`) closed the gate and stays a maintained backend; **miniaudio** remains the strategic one (planned, not started); BASS 2.4 = optional alternative. Audio is opt-in: nothing is linked without `-dSDLMIX` (2026-08-31).
- Wanted → got:
  - Level 1 on Win64 and Linux → done 2026-08-24: samples, ogg/mp3/MOD music, volume, pan, pause (Win64 by ear); console `SoundDemo` script runs as a headless smoke in CI on Win+Linux (`SDL_AUDIODRIVER=dummy`).
  - Typed API over the `SOUND\` signals → done 2026-10-19: `sound:ISoundSystem`; calls from any thread are queued to the sound thread, a playback handle is given out at once; the signals stay.
  - One-off file sounds → done 2026-10-03: `PlayFile`, groups with music ducking, `Sound\FilePlayed`, generation-checked handles.
  - Loop points → done 2026-10-19 on SDL: sample-exact; config `loopTime` (seconds) or `loopPos` (samples of the file, so Engine 2 data works unchanged).
  - Pitch and live slides of volume/pan/speed → done 2026-10-19 on SDL: the backend mixes samples itself over SDL_mixer channels; speed slides per frame in the mixing, volume/pan are animated by the sound thread but SDL_mixer applies a channel volume once per mixed buffer (~23 ms steps).
  - Click-free stops → done 2026-10-19 on SDL: an early stop and a fade to the stop ramp down per frame in the mixing; pause and the stop of `Mix_Music` music are still instant.
  - Procedural sound → done 2026-10-19: `PlayStream` (consumer request Racing RQ-3).
  - Music crossfades (all transition modes) → impossible on SDL by construction (one music stream): miniaudio.
  - GUI `SoundDemo` (T5) → available for the implemented SDL capabilities, with console scripts retained (2026-12-20). Crossfade controls depend on backend support. Diagnostics (T6) → open.
- Ceiling of the SDL path: one music stream (no crossfade); pitch and panning for samples only, not for music.
- Out of scope (deferred): full backend unification (J1); spatial/3D audio; effects/DSP; BASS backend implementation; Android/AAudio validation (→ R-24).
- Acceptance Criteria (one capability each, so a backend can close them one by one; working doc §8):
  - [x] Level 1: one backend reliably plays samples and streams music; global/per-channel volume.
  - [x] Loops with loop points: sample-exact and seamless (SDL; checked on a pure sine and on Spectromancer tracks).
  - [x] Pitch: speed of a playing sample, set at once or slid (SDL).
  - [x] Procedural sound: a stream generated by a callback, mixed with the samples (SDL).
  - [x] Click-free stop: an early stop and a fade to the stop ramp per frame (SDL).
  - [ ] Smooth live slides of volume and pan with no audible steps *(SDL: ~23 ms steps; needs the channel volume in the backend's mixing)*.
  - [ ] Music crossfades in all transition modes *(impossible on SDL: needs two music streams, miniaudio)*.
  - [ ] Headless CI test covers at least level 1 *(console `SoundDemo` script wired into CI on Win+Linux; tick after a green run is confirmed)*.
  - [ ] GUI `SoundDemo` covers both tiers (T5). *Implemented for SDL playback, fades, loops, volume/pan/pitch, file groups, and procedural streams. True music crossfades await backend support.*
  - [ ] The backend/platform decision and its limits are documented *(SDL ceiling above; platform map pending)*.

### [R-29] macOS Desktop Support (SDL2/GL)
- Status: in-progress (~95%) | Priority: P2 | Area: Platform / Build
- Value: bring macOS arm64 back as a real Engine5 desktop target — and a portability proof for Darwin / Apple-Silicon / native-libs that also de-risks iOS (R-30).
- Split out of the former Apple umbrella (2026-07-02); the iOS half is now R-30.
- Direction: SDL2 + OpenGL 3.2/4.1 Core (transitional). **macOS GL ceiling = 4.1** (deprecated, frozen): no compute/SSBO/DSA and no GL 4.4 persistent-mapped buffers — constrains R-12 (streaming buffers) and the R-09 Track D GL-4.x path (`Work/R-09_gl4x_research.md`). Long-term Apple graphics (Metal / SDL_GPU) is a separate future card, tracked in R-30.
- Progress: Base builds+tests on macOS arm64 in CI; selected engine units/demos compile; SimpleDemo runs via SDL2/OpenGL with a Robot-API runtime smoke (Retina/pointer fixes reviewed). `.app` bundle done — both dev (ad-hoc) and **distributable** (vendored official SDL2 in `redist/macos/`, controlled deployment target, recursive dep-walk, `platform/BUILDING_BUNDLES.md`); engine now has per-platform storage dirs (`BaseDir/LogDir/AppDataDir/TempDir` + `bundleMode`) so a signed `.app` writes config/logs to `~/Library`, never its read-only Resources. macOS core-profile NPOT render-target UV bug fixed (`4ce9874b`). Lazarus dev build-mode `macos` added. Remaining = closing Retina review findings #1–2.
- Distribution (current conditions): ad-hoc-signed bundle for dev/CI; storefront clients (Steam/itch) are the practical public channel — their installs skip the quarantine attribute, so no notarization needed. Direct public downloads without notarization degraded on macOS 15 (no more right-click→Open bypass). Developer ID + notarization deferred until a Developer Program payment path exists (RF card restrictions); it layers on top of the ad-hoc flow without architectural changes.
- Out of scope: non-GL renderer (see R-30), App Store packaging (iOS), Intel/universal binaries unless proven needed, `.dmg`/installer packaging & notarization tooling (downstream/product concern — the engine only assembles a runnable `.app`).
- Acceptance Criteria:
  - [x] Base builds and tests pass on macOS arm64 in CI.
  - [x] Selected engine units/demos compile on macOS; the original SimpleDemo ran via SDL2/OpenGL with a Robot-API smoke. The scripts now target HelloEngine; rerun during preview acceptance.
  - [x] `.app` bundle with resources/dylibs (controlled deployment target, not Homebrew), `@rpath`, ad-hoc signing; runtime smoke passes from inside the bundle *(dev 2026-07-03; distributable via vendored official SDL2 2026-07-04)*.
  - [x] Distribution path documented: storefront (no notarization) vs Developer ID + notarization (when a payment path exists — not a blocker for closing the task) — see `platform/BUILDING_BUNDLES.md`.
  - [ ] Retina-review findings #1–2 closed (Linux HiDPI double-scaling gating, `SDL_WINDOWEVENT_SIZE_CHANGED`) before multi-monitor / R-02 builds on this mechanism. *Deferred: current dev stand is 1440p non-Retina (scale 1) — verify on real HiDPI hardware (home 4K).*
- Plan / status log / review: `Work/R-29_macos_desktop.md`.

### [R-30] iOS Platform Support
- Status: in-progress (~40%) | Priority: P2 | Area: Platform / Build / Mobile
- Progress: gate-zero compile+link half proven by the reproducible lifecycle shell `platform/ios/shell/` (FPC trunk 3.3.1 static archive inside an Xcode app target, `SDL_UIKitRunApp` + GLES 3.0 + `SDL_iPhoneSetAnimationCallback`, vendored `redist/ios/SDL2.framework`); integration shape A and SDL-first settled by demonstration. Engine bring-up on the Simulator (2026-07-12, fixes committed on engine5): TouchDemo main scene renders with no GL errors (`Work/R-30_ios_bringup_fixes.md`). Remaining: HiDPI drawable size (content fills ~1/3 of the screen), touch input, on-device run (personal-team signing, physical iPhone).
- Value: bring iOS arm64 back as the primary Apple mobile target with its own lifecycle/view/input/graphics/packaging. Existing iOS code (`Apus.Engine.IOSgame.pas`, `EAGLViewU.pas`) is near-fully commented-out OpenGL ES 1.1 legacy — historical hints, not a backend. Builds on the Darwin/FPC/CI/runtime work already done for macOS (R-29).
- Split out of the former Apple umbrella (2026-07-02).
- Direction / open assessments (decide during recon, do NOT assume):
  - **FPC iOS toolchain viability is gate-zero** — iOS is a separate FPC target (`aarch64-ios`, not darwin): build a cross-FPC over the Xcode SDK, verify the link step on current Xcode (known Xcode 15+ linker breakage, `-ld_classic` workaround), confirm a signable, Xcode-integrable binary. Riskiest, least-trodden part; settle before any hardware spend. Split in two halves: compile+codesign checks run remotely/in CI; the on-device half needs a physical Mac + iPhone (MacInCloud can't attach a device).
  - **Integration shape — compare in gate-zero**: (A) Pascal as a static library inside an Xcode app target (classic FPC-iOS route, native signing/provisioning) vs (B) FPC-linked executable + scripted `.app` (closer to the R-29 macOS flow, manual provisioning). SDL2-on-iOS hijacks `main` (`SDL_UIKitRunApp`) — entry point must be reconciled either way.
  - **SDL-first: evaluate SDL2's maintained iOS UIKit backend (lifecycle/touch/orientation/safe-areas/GL-ES/Metal-view) as option 0** before committing to a hand-written native Objective-Pascal (`objcclass`) shell (documented fallback).
  - **Renderer for the iOS MVP = revive OpenGL ES** (deprecated since iOS 12 but still functional in current SDKs, GLES 3.0) as an architecture probe. The GLES renderer + touch input are **shared work with Android revival (R-24)** — plan them as shared, not iOS-specific. **Metal is a future idea only, explicitly out of scope of this card** (a real Metal backend would double as an `IGraphicsSystem`-abstraction stress test — its own future card).
  - **Signing**: a free Apple ID ("Personal Team", 7-day provisioning) suffices for gate-zero and Stage 1 device installs; the paid $99/yr account is only needed for TestFlight/App Store (Stage 2; RF payment issue shared with R-29 notarization).
  - **SDL3 / `SDL_GPU` — evaluate but parked to a major-version boundary (engine5.1 / engine6), NOT engine5** (SDL2→SDL3 is a migration touching platform + shaders + graphics abstraction; FPC SDL3 bindings immature; `SDL_GPU` needs precompiled shaders, breaking runtime-GLSL in `ShadersGL.pas`).
- Out of scope: full Metal renderer, App Store/TestFlight packaging polish, Simulator-as-primary.
- Acceptance Criteria:
  - [ ] Stage-0 recon report: FPC arm64-iOS toolchain go/no-go and a chosen iOS renderer.
  - [ ] A minimal scene launches and exits cleanly on a physical iPhone.
- Plan / staging / infra / hardware notes: `Work/R-30_ios_platform.md`. GLES versions/bindings/limitations research (shared with R-24): `Work/gles_mobile_research.md`.

### [R-31] Working Surface, Size & Orientation Model
- Status: stages A+B done (2026-08-25) — the public contract is in place | Priority: **P1 — schedule blocker** | Area: Platform / Render / API
- Next step: the author's manual sign-off on Alt+Enter, a live DPI change (drag between monitors) and the WindowLab demo; then **stage C** (Setup* presets already exist — left: `FitPreviewWindow`, `-PREVIEW`/`-CLIENTSIZE`/`-RENDERSCALE`/`-SAFEAREA`/`-UISCALE`, orientation validation). D (mobile safe area + packaging) goes with the next mobile iteration, E (present shader, integerScale blit) on demand. Detail and the per-stage record: `Work/R-31_api_design.md` §8.
- Value: one coherent model for every "sizes don't match" case — mobile portrait/landscape apps, their desktop previews, HiDPI, letterbox, performance render scale, retina-style rendering — replacing the current `dfm*`×`dsm*`×`directRenderOnly` combination space (dead modes, silent degradations, `TGameSettings.width/height` mutated at runtime).
- Design core (agreed in discussion):
  - Per-window state: three sizes — **canvasSize** (draw+input coordinate space; that is what current `renderWidth` actually is), renderSize (pixels shaded), clientSize (native) — plus derived `displayRect`. Settings become read-only intent. Confirmed space terminology: canvas space (draw/input) / UI space (widgets, per-widget inherited scale) / world space (gameplay, not engine's).
  - Three intent axes: fixed-vs-flexible canvas size (constants `canvasWidth/Height`, 0 = flexible axis), render policy (native / fixed — `scaled(k)` dropped: a fraction has no external source; game computes fixed from the offered surface via a **configuration hook** running before the resolver), presentation fit (fill / keepAspect / center / integerScale). Normative resolver order + aspect invariant; invalid combos rejected at configuration; mechanism (mapping stage, need for dRT) is derived. Presets = helper procedures over the axes. DPI-aware process is a model precondition (clientSize = physical pixels; `useRealDPI` flag to be removed).
  - Four mapping stages: none / **layout** (UI transforms coords before draw calls — pixel-exact, today's `screenScale`) / render (matrix, virtual coords — kept as supported non-default for hardcoded direct-draw designs) / presentation (blit — for pixel-jointed designs). Choice between the last two is driven by the design itself.
  - Mobile: orientation as project policy (declared in code → packaging-script parameter → runtime validation), safe-area insets in canvas coords, fixed-one-axis default layout, `FitPreviewWindow` helper for desktop previews (preview scale is derived, never stored).
  - Atomic surface-changed notification fired **after** rebuild + surface generation counter (today scene `onResize` fires before viewport/dRT update).
- Out of scope (v1): adaptive orientation, engine-level phone/tablet size classes, engine dynamic resolution (internal-k mechanism reserved), crop/overscan fit, post-blit native debug layer (rejected: single-consumer engine mode; frame slot documented). UI-at-native over low-res 3D turned out to be a scene-level pattern available today, not an engine feature. Engine-level postprocessing = final-blit shader hook only (its presence implies the presentation RT).
- Relation: R-02 owns multi-window/monitor/DPI mechanics; this card owns the coordinate/size model those mechanics feed, so R-31 core (A+B) should land before the remaining R-02 work. Mobile consumers: R-24 / R-30. Stage B shares the resize path with the open **R-29 findings #1–2** (`SDL_WINDOWEVENT_SIZE_CHANGED`, HiDPI double-scaling) — close them in the same pass rather than separately; the renames in §7 touch every demo, tool and test, which collides with **R-15** (demo restructuring, in progress) — sequence the two deliberately.
- Acceptance Criteria (draft, to finalize with the design):
  - [ ] Axes implemented; every scenario from the design doc expressible; invalid combos rejected at configuration time.
  - [ ] Renames applied per approved terminology; input↔render coordinate round-trip tests pass at displayRect edges.
  - [ ] A mobile demo declares orientation once and runs both on device and as a fitted desktop preview.
- Design doc (RU, agreed 2026-07-20; §8.1–8.3 = accepted decisions, §8.4 = two items deferred to API sketch): `Work/surface_size_design.md`; companions: `Work/mobile_surface_orientation.md`, `Work/render_size_model.md`.

### [R-32] Image Decoders: WebP / AVIF + PNG Decoder Choice
- Status: done (2026-09-26, WebP scope) | Area: Assets / Formats
- Wanted: smaller shipped art than PNG/JPEG where it matters (WebP first, AVIF only on demand), decode-only and opt-in like `LODEPNG`; plus a verdict on FPC `FPReadPNG` vs LodePNG and smart decoder selection in FPC builds.
- Got: `-dWEBP` links a decode-only libwebp 1.6.0 (`LoadWebP`, `ifWebP` + static VP8/VP8L/VP8X header check, animated rejected); `.webp` accepted by `LoadImageFromFile`, the async preloader and extension probing; on/off line in the debug overlay. Decoders are built from a pinned, hash-checked source by `platform/webp/build_*` and bundled for Win64 (`bin64/`), Linux x64 and Android arm64 (`redist/`, private name `libapuswebpdecoder`, libc-only deps). Side fix: the FPC image reader now honours the target format/pitch (grayscale PNG into Mono8 used to write 4 bytes per pixel).
- PNG verdict: LodePNG is 2.5-9x faster than the FPC reader on every sample, but decoder choice stays compile-time - runtime probing is not worth its loader/deployment cost. Numbers and limits: `Base/PNG_DECODERS.md`.
- Proof: `TestGfxFormats` (header cases always; decode of lossless, lossy+alpha, Mono8/A8 targets under `WEBP`), Linux CI step runs it against the bundled `.so` with `$ORIGIN` rpath; Simple3D loads `cubetex.webp` when built with `WEBP`.
- Left out: AVIF (on demand only), macOS/iOS decoders, Android on-device run, Win32 binary, animated WebP, encoding.
- Docs: `platform/webp/README.md`, `Base/engine5_changes.md`.

### [R-33] Text with Effects (`Apus.Engine.TextEffects`)
- Status: done (2026-09-26) | Area: Render / Text | Origin: Spectromancer port blocker B-17 (the port adopts it on its side)
- Wanted: glow / outline / shadow around text for the port (loading-screen version string, fading outlined combat numbers) as in Engine 2 `WriteEx`, without reviving the lagging `toDrawToBitmap` CPU path.
- Got: `DrawTextFX(font,x,y,color,st,align,layers,options)` + `FlushTextFXCache`. A layer is color + offset + spread (round dilation) + gaussian blur (value = visible radius), with `Glow`/`Outline`/`Shadow` constructors; the Engine 2 parameters were dropped (no compatibility kept). The text is baked once on GPU through the regular `txt.Write` path (same glyphs, SML, multi-line and anchor as plain text) and cached as a sprite in a per-thread LRU; alpha is applied at draw time, so fading never re-bakes.
- Proof: TextDemo screen 9 (visual sign-off 2026-09-26); `tests/TestTextEffects.dpr` matches a CPU reference within 2/255 (run locally - needs a GL window; CI only compiles it).
- Left out: uncached mode for volatile text, cache atlas, `TTextObject`/`DrawTextWithGlow` migration, SDF fonts (engine6), manual section (chapter 24 "Text and Fonts" is not written yet).
- Design (RU): `Work/R-33_text_effects_design.md`.

### [R-34] Steam Integration
- Status: done 2026-10-04 (verified against the Steam client: user, language, ownership of the three Spectromancer DLCs; adopted by the port as `Spectro.Steam`) | Area: Platform | Origin: Spectromancer port blocker B-24
- Value: the game asks Steam "does the player own product X" (Spectromancer: three expansions, Steam DLC 22510/22520/22521), sets achievements, reads the account language.
- Stage 1 - Steam: migrate `legacy/Apus.Engine.SteamAPI` (the newest copy of the Astral Heroes / Engine 3 binding: init, SteamID, game language, persona name, auth ticket, achievements, microtransaction callback):
  - off `Apus.Common` onto the foundation modules;
  - target the current Steamworks SDK and its redistributable `steam_api`; the binding was written against a ~10 year old DLL - no compatibility with it is kept (interface versions, flat function names and init are taken from the current SDK);
  - add `ISteamApps` ownership calls (`BIsDlcInstalled`, `BIsSubscribedApp`) and the DLC-installed callback;
  - callbacks: replace the fake C++ object passed to `SteamAPI_RegisterCallback` (a one-parameter `stdcall` in a hand-made VMT slot works only on Win32: on Win64 the handler receives `this` instead of the payload, on Linux the slot order differs too) with manual callback dispatch, pumped by the engine every frame (today the game had to call `SteamAPI_RunCallbacks` itself);
  - client achievements: `SetAchievement`/`ClearAchievement` + `StoreStats`, and `GetAchievement` to restore the account state (no `RequestCurrentStats` since SDK 1.61: the client syncs stats before the game starts; Astral Heroes set them server-side through the Web API);
  - GameApp's `{$IFDEF STEAM}` path (language on first launch) moves with it.
- Stage 2 (store-neutral entitlements, mobile stores) moved to R-37 on 2026-10-22.
- Out of scope: purchase/checkout UI, server-side receipt validation (Astral Heroes did microtransactions through its own server), leaderboards/workshop.

### [R-35] Resource Sets: Overlay Data Roots + In-Place Texture Reload
- Status: done 2026-10-22 - layer 2 done 2026-10-17 (`31552ec6` `ReloadFileImages`, `803280d4` `Files.SelectFile`; report `Work/B-28_image_reload_report.md`); layer 1 is covered by the port's own providers (`Spectro.ZipProvider`, `Spectro.Files`) on the public `IFileProvider` chain, a stock engine provider goes with B-03 | Area: Assets / Resources | Origin: Spectromancer port blocker B-28
- Wanted by the port: switch the graphics theme at runtime (`Mods/<theme>/` first, base data second; ~30 themes, most replace only `Cards.pak`/`Faces.pak` and a loading background, one re-skins the whole UI), already loaded images update while every holder keeps its reference, switching back restores the originals. Engine 2 did it by reloading every texture with its saved load options and swapping object instances in memory.
- Scope split (agreed 2026-10-03):
  1. **Overlay data roots in `Files`** ("look in `Mods/X/` first, then the base data"), added and removed at runtime - engine, cheap, the same provider-chain mechanism as the B-03 PAK provider (the port's themes are mostly PAKs); also serves mods, DLC content, localized images, HD packs. Built together with B-03.
  2. **Reloading file-sourced textures in place** — shipped for one render window between frames. The caller suspends image creation/destruction and cancels requests and discards images prepared against the old data roots before requesting them again. Android context restore remains under R-24. See the [resource system guide](manual/ch21_resource_system.md).
  3. **The theme itself** (theme list, dictionary, combat script, UI lock while reloading) - game policy, not engine.
- Engine 2 swapped object instances in memory (`SwapTextures`) - not portable: the reload must change `TTexture` contents through the normal API.
- Known hard parts: render-thread swap vs async loaders, shared immutable sources, `ClonePart` clones that copy parent UVs, size/format change of a replaced file, atlases and UI caches.

### [R-36] UI Actions: Commands with Scoped Hotkeys
- Status: in-progress (~60%) | Priority: P2 | Area: UI / Input
- Goal: one action object - execute, availability (enabled), checked, caption/icon, shortcut - shared by buttons, menu items and keys. Hotkeys bind to actions, each binding has an explicit scope: focused subtree, element, scene, window, application.
- Value: editors (a 4X map editor, a texture editor) and game dialogs get one consistent command system: Undo keeps working when the toolbar is hidden, a button shows its action's shortcut and state, commands without a UI element use the same mechanism as element-bound ones.
- Done (2026-11-22, `9b567f22`). Scene-owned `TUIAction` shares the handler and state across menu items, buttons and exact-match shortcuts. `UpdateActions` refreshes availability and check marks. See the [UI actions guide](manual/ui_actions.md), the Menus / actions page in `demo/2-features/UILab` and the action cases in `TestVirtualMouse`.
- The existing scene and element hotkey APIs are still available. Element hotkeys use a synchronized registry filtered by window and modal root. Scene shortcuts and element hotkeys both use exact modifier matching.
- Remaining work includes action bindings for focused subtrees, elements, windows and the application, plus dispatch and conflict rules across those scopes. The keyboard routing design covers text focus, key ownership, release and cancellation. Robot action inspection is also pending.
- Design references: `Work/R-36_actions_step1.md` documents what shipped. `Work/R-36_actions_menus_design.md` covers the proposed input routing and scopes. `Work/R-36_ui_actions.md` records the initial use cases.

### [R-37] Store Entitlements: Store-Neutral API + Mobile Stores
- Status: planned (~5%, design only) - split from R-34 on 2026-10-22 | Area: Platform | Origin: R-34 stage 2
- Value: the game asks "does the player own product X" without knowing the store; on mobile the same question is an in-app purchase with restore, on Steam it is DLC ownership (R-34).
- Scope: an ownership query by a game product id (the product -> store id map belongs to the game) and an "entitlements changed" signal, because mobile stores answer asynchronously; a build without a store reports "no store" and the game decides what that means. Backends: StoreKit (R-30), Play Billing (R-24), Steam (wraps R-34).
- Out of scope: purchase/checkout UI, server-side receipt validation, leaderboards/workshop.

### [R-38] UI Inspector (F12-like)
- Status: in-progress (~70%) | Priority: P2 | Area: UI / Tooling
- Value: debugging UI layout and styles without query-answer console sessions: see the element tree, pick an element by clicking it in the game, see its frames, view and edit its fields and style live.
- Shape: in-process, a separate engine window (`TGame.AddWindow`) working on live elements under the inspected window's lock - no browser, server or tree snapshots. Fields come from the console publication (`Apus.Engine.UIScript`), edits go through the same `SetValue` as console commands. The inspector UI uses engine widgets with its own literal style (no tokens), so the inspected app's theme edits cannot break it.
- Threads: the inspector takes the inspected window's lock for live access. Click-picks are handed off through the pending selection, and the inspected window draws the highlight.
- Done (2026-10-27 to 2026-11-30). UIScript field table, separate debug inspector window (`Ctrl+Shift+I` or `inspector`), scene tree and live properties. `Ctrl+Alt+left-click` in the inspected window selects and flashes the element (`dc1e8da1`). The style editor shows the active states and lets users edit declarations and tokens with text fields and color controls. It also offers a scrollable raw style view and copy commands for style and token changes (`4c263b29`, `b7b3c07f`). `TestUIScript` and `TestUIInspector` cover the field and inspector basics.
- Remaining (`Work/ui_inspector.md` sections 6–7). Trace resolver lookups to show where each effective value comes from. Optional follow-ups are forced states and editing shared named styles.
- Out of scope: mobile (no second window; an overlay on the same core if ever needed), remote inspection, layout editing by dragging.

### [R-39] Gradient Fills for UI Shapes
- Status: in progress (~90%) - drawing and styles done 2026-11-01 | Priority: P2 | Area: Render / UI
- Value: buttons, window frames, panels, tabs and sliders drawn by primitives with good-looking fills (gradient body, bevel, gradient border) instead of flat colors or generated textures; the "primitive gradient tier" of `Work/R-05_button_patch_cache.md`.
- Today there are three unrelated mechanisms, each limited: `WithGradient`/`TColorGradient` (threadvar state honoured only by `FillRect`, per-vertex clamping breaks narrow gradients, aspect-distorted angle, `CalcGradient` and `TMonoGradient.ValueAt` disagree on the coordinate range), `TRoundRectExtParams` (color deltas per axis, `RoundRect` only, solid border), `FillGradrect` (2 colors, horizontal/vertical, integer coords).
- Must have: linear gradients with 2+ stops inside rounded rectangles (fill and border separately), antialiased edges; CSS-like angle (end colors land exactly in the corners at any aspect). Wanted: per-corner radii, edge gradient (color by distance from the shape edge - bevel, inner glow), gradients on other primitives (ellipse, pill, polygon), local (primitive bbox) vs absolute (shared across several primitives) coordinates.
- Shape: one fill description `TFill` (solid / linear / edge, up to 4 stops or a ramp texture, spread, local units 0..1 over the bbox or absolute), always an explicit parameter of drawing calls (no fill state); CPU evaluation (`ColorAt`) and `Mix` for style transitions; R-05 style syntax `fill:linear(...)`.
- Backend: `RoundRect` was already an SDF shader (fill + border + AA in one quad) and DefaultStyle draws its boxes, sliders and checkboxes with it, so UI already paid the shader switch and per-draw uniforms. It grows into a general UI shape shader - gradient fill and border from `TFill`, per-corner radii, edge gradient, later ellipse and shadows. Simple primitives (`FillRect`, `FillRRect`, polygons) use vertex colors from `TFill.ColorAt` when that is exact (solid; 2 stops, no clamping over the vertices, equal alphas or equal RGB) and the shape shader in the "coverage by geometry" mode otherwise.
- Coverage: the shape shader runs on a tight mesh, not on the whole bounding quad - a frame is a ring of quads along the edge (inset by max(radius, border) + AA), the interior quad is added only when the fill is visible; a large window frame otherwise shades millions of empty fragments.
- Program choice (measure first, `drawCalls`/`shaderChanges` in the debug overlay): a dedicated program with all parameters packed into one `vec4` array (one `glUniform4fv`) vs the shape mode inside the standard 2D shader. The latter removes switches only if one program serves text, images and shapes (today texMode/layout variants already switch, e.g. 8-bit glyph text vs rects), and pays off mostly together with batching (R-09 Track C), where shape and paint parameters must move to vertex attributes. Keep the SDF/paint GLSL as a reusable piece so it can move into the standard shader later.
- Current `RoundRect` limits to fix on the way: AA band is one virtual pixel (blurry at `pixelRatio`>1; use `fwidth`), `borderWidth` is clamped to `radius-1` (no border on sharp corners), `fillColor=0` means "border color, transparent", z is 0 instead of `zPlane`, string-keyed uniforms in `UseCustomized` (16 slots) - measure on a UI-heavy screen.
- Migration: remove `WithGradient`/`NoGradient`, `TColorGradient`/`TMonoGradient`, `TRoundRectExtParams` (users: Draw2D demo only); `FillGradrect` becomes a thin wrapper; DefaultStyle buttons move to the new fills.
- Out of scope (first version): radial/conic gradients (not needed), text gradients, blurred shadows, OKLab interpolation.
- Bench (`tests/BenchUIShapes.dpr`, results in the design doc section 10): a full-quad shader wastes 4x (1080p) to 12x (4K) GPU on large frames vs a tight mesh; CPU per button with a caption: geometry/9-patch ~20-22 us, dedicated shader ~28 us (one program switch ~6 us), current `RoundRect` ~31 us - not a multiple, so quality and simplicity decide.
- Decision: dedicated SDF shader on a tight mesh. Where many shapes alternate with text (lists, grids), draw all backgrounds first and then all captions to avoid switches. Geometry was dropped: its AA between rings (fringe, border, bevel) needs extra work, the shader gives edge gradients for free. Design (RU): `Work/R-39_ui_gradients.md`.
- Done (2026-11-01): `TFill`/`TCornerRadii` in `Apus.Engine.Types` (`ramp` is a `TObject` holding a `TTexture`: textures live in a higher unit; `fuAngle` units keep the CSS angle until the bbox is known); `TShader.UniformLocation`/`SetUniformVec4Array` - a location-based upload path; the shape shader in `Apus.Engine.Draw` (`p[14]` in one `glUniform4fv`: 8 vec4 without a border, 14 with it; ramps on texture units 0/1); `RoundRect` (3 overloads), `FillRect`/`FillRRect`/`Polygon` with `TFill`; `FillGradrect` is a wrapper; Draw2D shows gradients, per-corner radii and an edge-gradient frame. Removed: `WithGradient`/`NoGradient`, `TColorGradient`/`TMonoGradient`, `TRoundRectExtParams`, the center-based `RoundRect`. Tests: `TestFill` (CPU, CI), `TestFillShapes` (GL vs a CPU reference, local). Bench re-run: the engine `RoundRect` matches prototype D (S1 1.78 vs 1.91 ms, S3x4K GPU 0.25 vs 0.15 ms; the old `RoundRect` was 1.52 ms).
- Behavior changes: the fill blends premultiplied (a fade to transparent no longer darkens); `borderWidth` is no longer clamped to `radius-1` (borders on sharp corners); `fillColor=0` just means no fill.
- Styles done (2026-11-01): `ParseStyleFill` in `Apus.Engine.Style` (`<color>` / `none` / `linear(<angle>, <stop>... [, repeat|reflect])` / `linear(<angle>, url(<image>))` / `edge(<width>, <stop>...)`, CSS-like stop positions, tokens inside the parts; a direct-mapped parse cache keyed by the text and `stylesRevision`; `StyleImageResolver` hook for ramps), `ParseStyleRadii`, `ResolveBlockFill`; `TUIElement.GetStyleFill`/`GetBaseStyleFill`/`GetStateStyleFill`. DefaultStyle box path: `fill`, `border-color`, `fill-shade`, `inner-fill`, `inner-border-color` are fills, `radius`/`inner-radius` take 1-4 values; states blend through `TFill.Mix`, a non-interpolable state fill becomes a cross-fade layer (exact for opaque fills); derived button state fills via `TFill.Add/Sub/MixWith`; edge widths scale with `globalScale`. The procedural button's hardcoded shade is now the default `fill-shade`, composited into a solid fill as one gradient (still one vertex-colored `FillRect`, no program switch). Toasts take fills too. Tests: `TestStyle` (+5 cases: parsing, tokens, cache, radii), `TestStyleFill` (GL, local: default button, gradient + border, per-corner radius, edge scale, shade layer, cross-fade).
- `ResolveStyleBox` reads `box-shadow` (color, offset, blur and spread). `DrawStyleBox` renders it in the shadow layer with a mesh and piecewise-linear falloff. Stock button depth and press feedback use this path (`7d2c6124`).
- Implement the SDF shadow profile in `Work/R-05_drawers_rework.md` 2.7 (PaintRaw E-32 p. 4). Draw a band around the box and keep the area below a translucent box clear. Check different corner radii, negative spread and `blur=0`. Add a style-fill demo and consider an ellipse shape (`radius: 999` already gives pill ends).

### [R-40] Local GL Program Binary Cache
- Status: idea (0%) | Priority: P2 | Area: Render
- Value: reduce shader build time on repeat launches by reusing locally compiled and linked GL programs.
- Scope: start with generated stock shaders. Use `glGetProgramBinary` and `glProgramBinary` when the backend exposes the capability and at least one binary format. Save the result of a successful link in a local cache.
- Cache identity: use the generated shader sources, link settings and GL implementation identity. Compile and link from GLSL when the capability is unavailable or a cache entry is missing, incompatible, unreadable or rejected by the driver.
- Acceptance Criteria:
  - [ ] On a representative demo or game scene, compare shader build time and frame times on a cold launch and a repeat launch. Record cache hits and verify identical output.
  - [ ] Exercise the GLSL path with the capability disabled, with an invalid entry, and after changing a shader source.
- Related work: R-09 for performance measurement and Racing RQ-51 for preparing the required variants before first use on a cold launch.

### [R-41] Stock 3D Shading: PBR + Shader Customization
- Status: in-progress (~55%) | Priority: P1 | Area: Render
- Value: A stock 3D shading path that games build on instead of writing lighting from scratch. Lighting, shadows, coverage, linear color and GL/GLES portability stay in the engine; a game can customize the surface independently, and its materials pick up new lighting features without edits.
- Split from R-03 (2026-12-05): the PBR shader appeared there as the renderer for AEM materials, but it is a render feature with its own consumers (procedural meshes, Racing ground and wheels).
- Done: `UsePBR` with `Material(TModelMaterial, colorMap, normalMap)`; GGX with an analytic environment term, linear lighting and sRGB output; program variants keyed by the mesh layout and the GLSL-changing features (color map, vertex color, normal map, cutout, double-sided, direct light, shadow map count, depth pass); cutout coverage shared by the color and depth passes; sampleable depth textures for the shadow pass on GL and GLES, with the caller's framebuffer bindings restored. Checked in ModelMaterials (desktop GL and desktop GLES) and on the Racing grandstand.
- Scope: customization of the stock shaders by named GLSL hook functions, as proposed in `Work/stock_shader_surface_hooks.md`: `TShaderCustomization` objects, `UsePBR(custom)`, a `Surface` function over shared input/output structures, a `Coverage` function used by both passes, object- and world-space vertex functions, a small `std/*` GLSL library, diagnostics with `#line`. Later the same mechanism for the Simple family (proposed name Composite) to replace `UseCustomized`.
- Out of scope: custom lighting models and post-processing (stay with `UseCustom`); the GL program binary cache (R-40); the material asset type (R-17).
- Acceptance Criteria:
  - [x] Directional shadows (Racing RQ-52). `UseShadowCascades` takes one to three nested orthographic maps, inner to outer. The game owns projections, depth targets, caster selection, LOD and update timing. Stock PBR selects maps by light-space coverage and attenuates only direct sunlight. See [Directional light cascades](manual/model_materials.md#directional-light-cascades).
  - [x] One PBR variant per map count for a given layout and material configuration. Per-map comparison bias and PCF radius, adjustable blend and fade widths. `UseShadowMap` retains legacy sampling.
  - [x] `TestShaderCustomization` on desktop GL and GLES via SDL covers selection, transitions, PCF, binding changes, customized materials and unchanged ambient light and emission.
  - [ ] Later, visualize cascade coverage, blend bands and outer fade in stock PBR using the same weights as the lit pass (RQ-52).
  - [ ] Later, evaluate a per-light or per-pass GLSL hook for PCF sampling, such as screen-space jitter. Keep cascade selection and lighting shared across materials. Consider a wider visibility hook if sampling alone proves insufficient.
  - [ ] ModelMaterials on a mobile GLES target; Delphi build.
  - [ ] Racing ground on the stock PBR with a `Surface` customization: no own light parameters, receives the sun and shadow maps like the asphalt (RQ-49).
  - [ ] Racing wheel with a `Coverage` customization: roughness/metallic from a mask, per-wheel roughness by uniform, spoke cutouts matching in color and shadow (RQ-49).
  - [x] `tests/TestShaderCustomization`: an empty `Surface` matches the stock output (max difference 1 per channel); uniform values reach every variant; missing inputs, unset uniforms and compile errors are reported with the customization name and line. Passes on desktop GL and desktop GLES (stage 1, `a51f757c`).
  - [ ] Variants can be prepared before the first draw with the same key as drawing (RQ-51, together with R-40).
  - [ ] Point lights in the PBR family.
- Related work: R-03 (AEM materials are the first consumer), R-06 (normal mapping in the Simple shader), R-09 (Simple shader fixes), R-17 (material architecture), R-40 (program cache). Original proposal: `Work/stock_shader_customization_proposal.md`.

### [R-42] Runtime Tuner for Published Variables
- Status: implementation complete, client acceptance pending | Priority: P2 | Area: Tooling / UI | Origin: Racing RQ-53
- Value: tune game and render parameters live (e.g. shadow cascade width and PCF radii during a race) with editors chosen by type, instead of typing console commands; the console and the tuner edit the same value.
- Shape: tuning descriptions (group, caption, hint, units, a linear/logarithmic/cubic range, read-only, apply-on-release, changed flag) live in `Apus.Publics` as a table by name, set at `PublishVar` through chained setters or later by `DescribeVar`; a description opts the variable into the tuner. `SetPublicValue` writes by name (`SetValue` + the owner's changed flag) and is shared by the console and the tuner, so a change that needs re-initialization works from both. `DebugScene` replaces the console scene and hosts independent tool windows (console Win+~, tuner Ctrl+~), one visible at a time, each with its own geometry. Active groups are set by the app (`SetTunerGroups`); rows are refreshed by polling.
- Keyboard: no new API. UI already consumes key events; a game that polls `IsKeyDown` checks `FocusedElement` itself.
- Removed: `Apus.Engine.TweakScene`, `startupScenes.tweaker`, the `gF0..gC3` globals and `SetGlobals` contexts in `Apus.Publics` (`demo/3-advanced/ShadowMap` moves to its own described variables).
- Out of scope (first version): writes from another thread, persistence, graphs and texture views (future tool windows), a separate engine window for post-effect tuning (the tuner core does not depend on its host).
- Acceptance Criteria:
  - [x] Interface reviewed (`Work/R-42_runtime_tuning.md`).
  - [x] Stage 1: descriptions and `SetPublicValue` in `Apus.Publics`, the console writes through it, Tweaker removed, `demo/3-advanced/ShadowMap` on described variables; `Base/tests/TestPublics` (x86/x64, CI).
  - [x] Dependency: `TUISlider` with a linear, logarithmic or cubic scale and events on drag and on release — shipped in R-14.
  - [x] Stage 2: `DebugScene` hosts the tuner window and console. `TestTuner` covers the editors, polling, filters and window focus.
  - [x] Console and tuner UI polish (`e0ea2e1f`), reviewed in `demo/3-advanced/ShadowMap`. Wheel scrolling, thumb drag, tuner resize and light/dark styling were checked locally.
  - [ ] Client acceptance, starting with Racing shadow parameters during a race and a replay (RQ-53).
    - Console and tuner changes are visible to each other. Both set the changed flag, and one shared flag gives one re-initialization.
    - Check box, enum, slider and exact input work with live parameters. Invalid numbers or enum values keep the old value and show the reason. App updates preserve unconfirmed input.
    - Search matches names and captions. A group change or unpublishing releases the row focus.
- Related work: R-16 (console), R-38 (UI Inspector: type-to-editor mapping), R-14 (slider, color button), R-25 (ImGUI wrapper, independent).

### [R-43] Basic HDR Support
- Status: in-progress | Priority: P2 | Area: Graphics / Render
- Goal: Let applications render and sample linear values above 1.0 while keeping the existing display path as the default.
- Acceptance criteria:
  - [x] Linear RGBA16F 2D textures, authored mip chains and render targets where supported. See [Sky and HDR textures](manual/Sky.md) and `tests/TestTextureNPOT.dpr`.
  - [ ] Document GL and GLES capabilities for sampling, filtering, mip generation, rendering and readback. Verify that precomputed HDR maps remain usable without floating-point render targets.
  - [ ] Expose opt-in linear output for stock PBR (R-41) and panorama rendering. Preserve values above 1.0 without display clamping or sRGB encoding. Keep output selection independent of the target format.
  - [ ] Render known values including 0.5, 1 and 4 to RGBA16F and sample them in a second pass. Switch back to default output and compare with the existing display result on GL and GLES.
  - [ ] Verify the same behavior on RGBA16F cubemap faces once R-44 provides them.
- Open decision: whether the engine should own a complete HDR pipeline. Applications retain control of scene exposure, tone mapping, bloom, post-processing order and UI composition.

### [R-44] Resource System Evolution
- Status: design, audit pending | Priority: P1 | Area: Assets / Resources
- Goal: Make resource ownership, loading costs and GPU lifetime predictable across threads, windows and context changes.
- First step: audit textures, shaders and buffers from creation to release. Trace the [file-image pipeline](manual/ch21_resource_system.md), including background preparation, upload, sharing, reload and failure paths. Record existing guarantees, measured costs and gaps before choosing API changes.
- Scope and acceptance criteria:
  - [ ] Document ownership of shared handles, views, CPU copies and GPU objects. Specify which thread and context may create, update and release each resource.
  - [ ] Measure queue latency, render-thread upload time and peak CPU/GPU memory during loading and replacement. Use these results to prioritize scheduling, upload limits and memory diagnostics.
  - [ ] Add cubemap resources and sampler binding for RGBA8 and RGBA16F. Validate all six faces, document orientation and edge filtering, and support generated or authored mip chains.
  - [ ] Render to a selected face and mip with matching depth. Restore the previous target and viewport. Compare a labeled cube loaded from files with one captured using the documented camera axes.
  - [ ] Evaluate KTX2 and GPU compression separately. Check format support, fallback behavior, load time and resident size before selecting formats. Preserve authored mip levels exactly.
  - [ ] Test repeated load, reload and release cycles, cancellation, failed uploads and context recreation. Verify that live handles remain valid after failed replacement and that resource counts return to baseline after release.
- Related work: R-35 covers in-place image reload, R-24 covers Android context recovery, R-43 covers linear HDR output, R-41 owns PBR environment reflections and R-15 covers examples.
