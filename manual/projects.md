# Starting and shipping a project

[Manual](README.md) · [Application model](application.md) · [Runtime checks](timing.md)

The repository contains the engine source, reusable Base units and
applications built against them. A checkout and a Pascal compiler are
enough to inspect the code. A windowed project also needs the platform
libraries, graphics driver and data files for the features it uses.

## Pick a starting point

| If your first question is… | Start here | What to check |
|---|---|---|
| Can my existing tool use one unit? | [MeshInfo](application.md#using-selected-units) and [Delivery](jobs.md#choose-signal-delivery) | Imports, data ownership and whether you need an event pump |
| Can I open a window and draw? | [HelloEngine](../demo/1-start/HelloEngine/HelloEngineApp.pas) | Load a sprite, resize the window, try the controls and exit |
| Where does my code go? | [ProjectTemplate](../demo/1-start/ProjectTemplate/README.md) | Program entry point, application subclass and scene methods |
| Can I use my own assets? | [Sprites](sprites.md), [3D](meshes.md), [audio](audio.md) | File resolution, supported formats, GPU upload and runtime libraries |
| How can I drive it from a test? | [Runtime checks](timing.md) and [Robot API](../robot_api_protocol.md) | Stable element names, input, visible results and logs |

The [installation instructions](../README.md#download-and-try-it) list
compilers and platform prerequisites. With 64-bit FPC on Windows, run
these commands in PowerShell from the checkout root.

```powershell
.\build.cmd HelloEngine
.\bin64\HelloEngine.exe
```

On Linux and macOS the script writes the executable next to the program
source. Run these commands from the same root.

```sh
./build.sh HelloEngine
./demo/1-start/HelloEngine/HelloEngine
```

For Delphi or Lazarus, open the matching `.dproj` or `.lpi` where supplied.
Check the target architecture. A project may have its own additional
defines. Switching compilers, engine revisions or conditional defines is
a good reason to rebuild all units. With the FPC scripts add `-B`.

## Keep a separate application tree

Copy the [template](../demo/1-start/ProjectTemplate) into your project.
Keep an engine checkout at a known revision. Separate the program entry
point, application setup and views from rules and documents that can be
tested without a window. A map editor, for example, can share its file
reader and validation code with a command-line converter. Only the editor
needs camera and selection state.

The internal build scripts resolve names in `demo/`. For an independent
FPC build, run the compiler from the engine directory so relative paths
in [build.cfg](../build.cfg) resolve. Suppose the sibling directory
`MyTool` contains the template's `ProjectTemplate.dpr` and
`ProjectTemplateApp.pas`. Create `MyTool/units` and `MyTool/bin`, then run
this command from the engine root.

```text
fpc -B "@build.cfg" "-Fu../MyTool" "-FU../MyTool/units" "-FE../MyTool/bin" ../MyTool/ProjectTemplate.dpr
```

Use separate unit output directories per compiler, platform and build
configuration. Add project-specific defines explicitly. On Windows copy
the matching runtime DLLs from `bin64` (x64) or `bin` (x86) beside the
executable. A copied IDE project can still point at its old location.
Update the unit search path, output paths and project references together.
See [ProjectTemplate](../demo/1-start/ProjectTemplate/README.md#build-options).

### Desktop console targets

For a server or converter, pass `-dHEADLESS` **before** `@build.cfg` to skip
the default `OPENGL` and `FREETYPE` defines. Create a separate directory for
compiled units. Switching defines alone can leave FPC using the previous
target's PPUs.

```text
fpc -dHEADLESS "@build.cfg" "-Fu../MyTool" "-FU../MyTool/server-units" "-FE../MyTool/bin" ../MyTool/Server.dpr
```

For engine tests, `build.cmd tests\TestEngineTypes.dpr -dHEADLESS` and
`./build.sh tests/TestEngineTypes.dpr -dHEADLESS` put units in
`_fpc/headless`. The usual build still uses `_fpc`.

Choose imports according to the data you need. [Materials](../Apus.Engine.Materials.pas)
defines material values, [ModelData](../Apus.Engine.ModelData.pas) adds
meshes, bones and levels of detail, and [AEMLoader](../Apus.Engine.AEMLoader.pas)
reads them from files. All three work without graphics. Importing
`Apus.Engine.API` also compiles window and UI code, even in a console build.

### Find the implementation

- [Base](../Base/README.md) contains `Apus.*` units. `Apus.Core` defines
  `String8` (UTF-8). Indexing a `String8` accesses a byte. Use
  [Apus.Strings](../Base/Apus.Strings.pas) for text operations and
  [Apus.Conv](../Base/Apus.Conv.pas) for numbers in a file format.
  Check the target API's declared string type at RTL and OS boundaries.
- The root contains `Apus.Engine.*`. Look up public drawing and window
  services in [API](../Apus.Engine.API.pas). The
  [task index](using_the_engine.md#2-units-and-examples) also points at
  the implementing units. [UI](../Apus.Engine.UI.pas) re-exports common
  control and layout types.
- The [Base API reference](../Base/foundation_api_ref.md) groups reusable types and calls by unit.
  The [demo inventory](../demo/demo_inventory.md)
  covers interactive behavior. Check [migration notes](../engine_changes.md)
  before porting code that imports retired units.

## Select platform services

| Target or feature | Project decision |
|---|---|
| Windows desktop | The native window backend is the default. To use SDL, build with `-dSDL` and select `spSDL` in setup or launch with `-SDL`. This also enables SDL controller input. |
| Linux and macOS | Use SDL2 and FreeType. For macOS distribution see [building a bundle](../platform/BUILDING_BUNDLES.md). |
| Mobile | Check the actual host project first. The [Android toolchain](../platform/android/README.md) builds a TouchDemo application. The [iOS shell](../platform/ios/shell/README.md) demonstrates host integration separately from the renderer. |
| Graphics | The `gaOpenGL2` API name selects the shader renderer. Desktop targets use GL 3.3 core, the GLES path uses ES 3.0. Check custom shader versions and extensions on the intended device. |
| Audio and image formats | `SDLMIX` enables SDL2_mixer. `WEBP` enables decoding with libwebp. Include the relevant runtime dependencies. See [defines](../defines.inc) and [redistributables](../redist/README.md). |

## Locate data after installation

Set `appSetup.storageName` in `SetupApplication` to a stable identifier.
If omitted, the application title supplies the directory name. A translated
or versioned title can then change where the program looks for settings.

| Data | Location and access |
|---|---|
| Shipped assets | Resolve relative to `BaseDir` or an explicit provider root. Use [Files](../Base/Apus.Files.pas) for reads. The working directory can differ from the executable directory. |
| Editable settings | Set `appSetup.configFile` before `Prepare` finishes. For a bundle or read-only config directory, `Prepare` seeds a writable copy in `AppDataDir` if needed. Use the resulting `appConfig` and resolved path. |
| Documents and saved games | Select a writable directory and create it before saving. Keep user documents independent of updates to shipped content. |
| Diagnostics | Check `Logs/` beside the executable first. Bundles and read-only installations use `LogDir`. See [logging](ch18_application_lifecycle.md#logging). |

### Check a redistributable build

1. Build from the chosen revision into an empty output directory.
   Include assets, fonts, configuration defaults, required libraries
   and license notices for the components and content you distribute.
2. Launch from a different working directory with the source tree
   unavailable. Check a texture, a font, the active audio backend and
   any external shaders. Demo fallback paths can conceal missing files.
3. Save a setting, restart, and verify both its value and where it was
   written. Repeat with an installation directory the user cannot modify.
4. Exercise a resize, focus loss and shutdown while work is pending.
   Check the [log and frame history](timing.md). Keep a record of the
   compiler, target, engine revision and defines with the test results.

**Continue** · [Application, runtime and windows](application.md)
