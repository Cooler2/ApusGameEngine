# CLAUDE.md

This file provides guidance to Claude Code when working on the Apus Game Engine refactoring.

## Manuals for agents

Every agent working with Apus Engine must be familiar with **both** manuals.
Read both entry pages before choosing an API, then follow the relevant chapters.

- [Apus Engine manual](manual/README.md) covers application structure, rendering, UI, resources and integration.
- [Base library manual](Base/README.md) covers the shared Pascal foundation, including strings, collections, files, geometry, images, events and workers. Check here for reusable code even when working on an engine feature.

When a task crosses layers, check both sides of the boundary, such as CPU image ownership and texture lifetime. Verify signatures and behavior against the units and tests in this checkout.

## Overview

**Apus Game Engine** - cross-platform 2D/3D game engine in Delphi/Pascal by Ivan Polyacov. Used in Spectromancer, Astral Heroes, Astral Towers.

Structure: `Base/` (platform-independent utilities) + root (engine modules).

**`Game/` is NOT part of the engine project** — it is just an EXAMPLE of game code built on the engine (separate product). Do not migrate, refactor, or count it as a consumer during engine refactoring; it is not in the engine CI build and adapts downstream on its own.

## Building

- Projects: `.dproj` (Delphi), `.lpi` (Lazarus/FPC)
- FPC command-line builds: `build.cmd <Name|path>` (Windows) / `./build.sh <Name|path>` (Linux, macOS) - internal tools for the engine's own programs (demo/, tests/, tools/), not a build system for external projects (those wrap `build.cfg` in their own script). All compiler options live in `build.cfg` (+ optional `<project>/build.cfg`); CI builds demos through the same scripts, and every `demo/[1-3]-*/*/` folder with a `.dpr` is built automatically - never duplicate the option list elsewhere
- Defines: `DELPHI;OPENGL;LODEPNG;FREETYPE`
- Audio backends are opt-in: nothing is linked without `-dSDLMIX` (SDL2_mixer). Without it the sound system stays inactive; see the audio block in `defines.inc` (the old IMX/BASS backends are in `legacy/` and do not build)
- GL define family (full description in `defines.inc`): `OPENGL` = umbrella "any GL renderer"; `GLES` = ES 3.0 dialect (implies OPENGL; mobile, or `-dGLES` on desktop for debugging); `GLDESKTOP` = derived (OPENGL minus GLES), gates the desktop loader. RULE: unit `dglOpenGL` only under `{$IFDEF GLDESKTOP}`, unit `dglOpenGLES` only under `{$IFDEF GLES}`
- Output: `bin\` (Win32), `bin64\` (Win64)
- Entry point: `TGameApplication.Create` → `Prepare()` → `Run()`

## Code Style

- 2 spaces indent, no tabs, use 2 spaces indent for functions declared in the interface section
- No spaces around operators: `a:=b+c`
- No space between colon and type name: `var x:integer`, `function Foo(a:string):integer`
- `begin` on same line after `then/do/else`, new line for procedures
- Classes: `TName`, Interfaces: `IName`, vars: `camelCase`
- Comments in English, translate Russian when modifying
- Method directive order matters: `overload; static;` not `static; overload;` — wrong order is a compile error
- Preserve UTF-8 BOM

## Architecture

- Main target CPU is x64, but should also support x86 and ARM. `ASM` blocks must be inside conditional compilation directives and accompanied by a pure Pascal implementation. x64 baseline is SSE4.1: x64 asm may use SSE up to 4.1 without a CPU check.
- **x64 ASM and the two ABIs** (Win64 vs System V): write the body only in registers volatile in both — `rax rcx rdx r8-r11`, `xmm0-xmm5` (`rsi/rdi`, `xmm6+` are non-volatile on Win64). Parameters arrive in different registers, so a short `{$IFDEF MSWINDOWS}` preamble moves them into common ones (see `FillD_SSE`). If more registers are needed, save them on Win64 into the caller's 32-byte home space `[rsp+8..rsp+27h]` (see `TMat4MultiplySSE`), never below RSP (no red zone on Win64) and never via `push` or compiler locals: keep the routine frameless (`{$IFDEF FPC}nostackframe{$ENDIF}`, no locals), so unwind data stays true and no frame overhead appears.
- Code should be compatible with both Delphi 12+ and FPC 3.2+ compilers.
- **File access**: every engine file operation (read, write, exists, file info) goes through `Files` from `Apus.Files`, so installed providers (packs, extra data roots) see it. Direct `SysUtils`/Pascal file I/O only for `Folder` operations and diagnostic output that lives outside the VFS (logs, dumps). Third-party loaders get the data from `Files` as a memory buffer (e.g. `SDL_RWFromConstMem`), never a path.
- We use GitHub actions to run tests on Windows and Linux.
- **GL version policy**: baseline = GL 3.3 core (desktop) ↔ GLES 3.0 (mobile) — the only mandatory render path; newer GL (4.x) features only as extension-gated opt-in fast paths with baseline fallback, gated by capability flags, never by context version. See "GL Version Policy" in `engine5_feature_roadmap.md`.

### Coordinate Conventions

- World space: **Z-up**, right-handed.
- Camera/view space: **forward = Z** (matches the depth buffer), X-right, Y-down.
- This is not enforced on user content - users may pick any "up" axis for their own
  scenes/models. But engine demos, samples and generator defaults must use Z-up.

### String Types

- **Primary**: `String8` (UTF-8) — main string type for all text
- **Alternative**: `String32` (UCS-4) — not used yet, but plan to support in future
- **Compatibility**: built-in `string` — use when String8 doesn't fit (e.g. RTL interop)
- Focus on String8 for new code

**Function overloads for string parameters:**
```pascal
// String8 is primary - always present (unconditional)
function Foo(const st:String8):...;
// UnicodeString for compatibility - only in Unicode mode
{$IFDEF UNICODE}
function Foo(const st:UnicodeString):...;
{$ENDIF}
```
This replaces the old `ADDANSI` pattern. Use `{$IFDEF UNICODE}` directly.

### Base Library (`Base/Apus.*.pas`) - 57 modules

See the [Base API reference by system](Base/foundation_api_ref.md#systems) and [per-module build and test status](Base/engine5_status.md).

**Module Groups:**
- **Foundation**: Core, Types, Classes, Containers, HashMaps, EventMan, Lib (re-export facade)
- **Strings**: Strings, Conv, TextUtils
- **Geometry**: Geom2D, Geom3D, Spatial, VertexLayout
- **Graphics**: Colors, FastGFX, Images, GfxFormats, GfxFilters, Regions
- **Text**: UnicodeFont, FreeTypeFont, GlyphCache
- **Animation**: AnimatedValues, Tweenings
- **Network**: Socket, TCP, HttpRequests, HttpServer, WebSocket, WSClient, GeoIP
- **Platform**: Android
- **Utilities**: Utils, Files, Log, Logging, Threads, WorkPool, Profiling, StackTrace, CPU, MemoryLeakUtils
- **Specialized**: Crypto, RSA, Database, Translation, HtmlTree, Config, ControlFiles, Publics
- **Auxiliary**: Compress, Huffman, ADPCM, LongMath, RegExpr, SCGI

Foundation modules (Core, Types, Conv, Strings, Log, Threads, Files) have no dependencies on the
higher-level ones; `Apus.Common`/`Apus.CrossPlatform` are retired - never reintroduce them.

### Engine (`Apus.Engine.*.pas`) - 55 modules

**Core**: GameApp, Game, API, Types
**Scenes**: Scene, SceneEffects, UIScene, DebugScene, MessageScene, Notifications
**UI**: UITypes, UIWidgets, UIMenu, Actions, UITable, UI, UILayout, UIRender, UIScript, UIShapes, Style, DefaultStyle, CustomStyle, TextFXStyle
**Graphics**: Graphics, OpenGL, ResManGL, ShadersGL, GpuLayout, Draw, TextDraw, TextEffects, DebugDraw, DebugOverlays
**Resources**: Resources, ImageTools, ImgLoadQueue, NinePatch
**Platform**: Window, WindowsPlatform, SDLplatform, Keys, Controller, Clipboard
**3D**: Mesh, GpuMesh, MeshShapes, OBJLoader, Model and AEMLoader (experimental static AEM 0.x). The old Model3D, IQMloader and legacy AEM implementation live in `legacy/`.
**Audio**: Sound, SoundSDL (SoundBass/SoundImx are in `legacy/`)
**Networking**: HttpGameClient, HttpGameServer, UdpTransport
**Tools**: Tools, CmdProc, RobotAPI, Tuner

### Key Patterns

- **Interfaces**: `ISystemPlatform`, `IGraphicsSystem`, `IDrawer` for abstraction
- **Signals**: `"UI\Element\Click"` via `Link()` and `Apus.EventMan`
- **Scene lifecycle**: `Load()` (async) → `Initialize()` (fast) → `Process()` → `Render()`
- **Resources**: Reference counted, call `Free` when done
- **Singleton**: Global `game` object (NOT thread-safe, use `RunAsync`)

## Deprecated Code

**To remove/replace:**
- `Apus.Network.pas` → use `Apus.Socket`; moved to `legacy/Base/` (2026-12-06), `UdpTransport` no longer uses it
- `Apus.Engine.PainterGL.pas` / `Apus.Engine.PainterGL2.pas` - removed legacy painter backends
- `Apus.Engine.UdpTransport.pas` - symmetric UDP transport (legacy name: `Apus.Engine.Networking2`)
- `Apus.Engine.Networking3.pas` - renamed to `Apus.Engine.HttpGameClient`; no compatibility facade
- `legacy/`, `demo/legacy/`, `tools/legacy/` - code on the retired `Apus.Common` that does not build; migrate it when needed (move back out of `legacy/` once it compiles), never depend on it from live code

## Test Coverage

**Existing tests:**
- `Base/tests/Test*.dpr` - one per Base module area (Core, Conv, Strings, Types, Containers, HashMaps,
  Files, Config, Publics, EventMan, Threads, WorkPool, Tweenings, Geom2D, Geom3D, Spatial, Colors, GfxFilters, GfxFormats, GlyphCache,
  Compress, TCP, HttpRequests, HttpServer, WebSocket); `Bench*.dpr` - benchmarks
- `tests/` - engine tests: `TestStyle`, `TestUIHint`, `TestUIResize`, `TestUIScript`, `TestUIInspector`, `TestUISlider`, `TestTuner`, `TestWindowLock`, `TestVirtualMouse`, `TestNinePatch`, `TestSurface`, `TestGpuLayout`, `TestMesh3D`, `TestMeshOps`, `TestTransform`,
  `TestMeshShapes`, `TestObjMesh`, `TestAemLoader`, `TestHttpGameClient`, `TestUdpTransport`, `TestTextEffects`, `TestTextFXStyle`, `TestTextMetrics`, `TestBlendModes`, `TestFill`, `TestFillShapes`, `TestStyleFill`, `TestPixelGrid`, `TestBlitScaled`, `TestCulling`, `TestSceneEffectBuffers`, `TestWindowSceneShow`, `TestImageReload`, `TestTextureUnits`, `TestTextureNPOT`, `TestShaderCustomization`
  (needs a GL window), `TestCursorHandles` (needs an SDL window); `OpenGL`, `PlatformTest` - compile-only smoke; run by `tests/linux_smoke.sh`,
  `tests/windows_smoke.ps1`, `tests/macos_smoke.sh`. `tests/robot_mouse_smoke.sh` - local end-to-end
  run of the Robot API virtual mouse on demo/2-features/UILab (needs a GL display, e.g. Xvfb)

**Missing coverage:**
- Scene lifecycle and transitions
- UI system (widgets, layouts, rendering)
- Audio playback (only the CI sound smoke with SoundDemo)
- 3D models and animation (meshes are covered)
- Resource management (allocation/free cycles)
- Input handling

**Running tests:**
- `Base/tests/test.bat <TestName>` — compile and run tests (default: TestCore)
- Output: `test_results_64.txt` and `test_results_32.txt` (old files deleted on each run)
- Running .bat from Claude Code: use `cmd //c "full\path\to\test.bat Args"` (double slash required in Git Bash). Single-slash `cmd /c` opens interactive session and doesn't execute.
- IMPORTANT: always verify result files are fresh after running tests — stale results from previous runs can be misleading

**Test conventions:**
- Output format: `Testing XXX... OK` or `Testing XXX... FAIL` on single line
- Use `ExitCode:=1` instead of `halt(1)` for test failures
- Include `test.inc` just after the uses clause for common code
- End console tests with `if IsDebuggerPresent then readln;`

## Key Demos

- `HelloEngine` - first interactive example
- `UILab` - comprehensive UI showcase
- `Simple3D` - 3D basics
- `demo/legacy/CharAnimation` - skeletal animation (does not build yet, waits for R-03)
- `ProjectTemplate` - starting point

## Refactoring Notes

**Workflow**: when creating new modules, wait for user to review the interface before writing tests.

**Module migration algorithm:**
1. Remove `Apus.Common`, `Apus.CrossPlatform`, and any old modules that depend on them from `uses`
2. Compile with FPC directly to get the full list of errors: `fpc -MDelphi -Sd -Fu<base_path> <Module.pas>`
3. Fix each error: replace old calls with new API (from Apus.Core/Conv/Strings/Log/Threads), or extract missing functions to the appropriate new module

**Build tools:**
- Tests: build and run ONLY via the ready scripts (`test.bat`, `test.sh`, `buildtest.sh`) — do NOT build tests through lazbuild or ad-hoc `.lpi` projects
- Demos: `.lpi` (Lazarus) projects are welcome alongside `.dproj` (Delphi) — both are useful for IDE build/run-under-debug. Canonical build for CI stays the FPC scripts; keep `.lpi` defines/paths in sync with them. Do not commit `.lps` session files.
- Compile individual module: `fpc -MDelphi -Sd -Fu.. <Module.pas>` (run from `Base/tests/`)
- Run tests: `test.bat <TestName>` (e.g. `test.bat EventMan`)

### Assertions and Runtime Checks

- **`ASSERT`** — programmer error checks (invalid arguments, broken invariants). Controlled by `{$C+}/{$C-}`, disabled in release builds. Use freely including in hot paths.
- **`if` + raise/exit** — critical checks that must always run, even in release. Use for cases where silent corruption is unacceptable.
- Do NOT use `{$IFOPT R+}` for custom checks — use `ASSERT` instead for centralized control.

- use `UIntPtr` for pointer↔integer conversion
- add comments after `{$ELSE}` when far from condition
- short end-of-line comments start lowercase: `a:=1; // initialize`
- do not add unit finalization unless needed
- **FPC quirk**: `single(10)` is a reinterpret cast (wrong!), use `single(10.0)` for proper type conversion
- **FPC quirk**: `$FF00000000000000` is int64 (signed), use `uint64($FF00000000000000)` for unsigned comparison
- **FPC quirk**: a float literal not exact in single (`0.999999`, unlike `0.5`) is a double constant, so `a*0.999999` with `a:single` runs in double with conversions (measured 2x slower than the same code in double); in hot single-precision code use typed constants (`k:single=0.999999`)
- **Delphi quirk**: `Math` and `Apus.Core` both declare `Min`/`Max`; with both in uses Delphi rejects unqualified calls as ambiguous (FPC compiles them). Prefer dropping `Math` (`Clamp` replaces `EnsureRange`), otherwise qualify: `Apus.Core.Max`. CI enforces it with `tools/check_minmax.sh`
- **FPC quirk**: a non-ASCII string default parameter value (`const s:String8=#$E2#$80#$A6` or `='…'`) is converted in the caller's source codepage: a caller unit without a UTF-8 BOM gets mangled bytes. Never use one - add an overload without the parameter instead
- **Delphi quirk**: a one-character non-ASCII literal (`'я'`) is a char constant, converted through the ANSI code page even where a string is expected: `s+'я'`, `s:='я'`, `String8('я')`, `const c:String8='я'` all give one byte (`$FF` under cp1251), BOM or not. Literals of 2+ characters (`'яя'`) convert correctly. Build such a string from bytes or a longer literal

## License

BSD-3 - see `license.txt`
