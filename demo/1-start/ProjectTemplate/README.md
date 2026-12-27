# ProjectTemplate

A minimal starting point for your own project: one window, one UI scene and an
Exit button. Everything app-wide goes in `TMainApp.SetupApplication` (commented
options for window size, fixed canvas and pixel-art canvas are there);
scenes are created in `TMainApp.CreateScenes`.

## Start a new project

1. Copy this folder to `demo/1-start/MyGame/`.
2. In the copy, replace `ProjectTemplate` with `MyGame` in the names and
   contents of the four project files (`.dpr`, `.pas`, `.dproj` and `.lpi`).
   The unit becomes `MyGameApp.pas`. This also updates the program name,
   the unit declaration and both IDEs' references to the source files.
3. Build from the repository root with FPC.

   On Windows with a 64-bit compiler, run

   ```bat
   build.cmd MyGame
   bin64\MyGame.exe
   ```

   With a 32-bit compiler, run `bin\MyGame.exe`. Each directory already
   contains the DLLs for that architecture.

   On Linux or macOS, run

   ```sh
   ./build.sh MyGame
   ./demo/1-start/MyGame/MyGame
   ```

   See the [platform prerequisites](../../../README.md#download-and-try-it) for SDL2 and FreeType.

For Delphi 12 or later, open `MyGame.dproj`. For Lazarus, open `MyGame.lpi`.
Both include the search paths and compiler settings for this folder layout.

`build.cmd`/`build.sh` are internal tools of the engine repository (demos, tests,
tools). A project kept outside the repository writes its own build script around
the engine option list `build.cfg`, run from the engine root (its paths are
relative to it):

```
fpc @build.cfg -Fu<project> -FU<project>/_fpc -FE<output> <project>/<name>.dpr
```

On Windows copy the required DLLs from `bin64\` (Win64) or `bin\` (Win32) next to the exe.
For Lazarus/Delphi, point the search paths at the engine root, `extra`,
`extra/sdl2`, `Base` and `Base/extra` (the list in `build.cfg`).

## Build options

Pass them after the project name (`./build.sh MyGame -dSDLMIX`), or put them in
`MyGame/build.cfg`, one per line - the scripts pick that file up automatically.


- `-dSDLMIX` - link the SDL_mixer audio backend. Audio is opt-in: without it the
  sound system stays inactive.
- `-dSDL` - compile in the SDL platform layer on Windows (Linux and macOS always use
  SDL). Native Windows stays the default; SDL is selected with
  `requestBackend.platform:=spSDL` or the `-SDL` command-line parameter.
- `-dWEBP` - load `.webp` images (decode-only libwebp, bundled for Windows x64 and Linux x64).

See `defines.inc` in the engine root for the full list, and `build.cfg` for the
options every build uses.
