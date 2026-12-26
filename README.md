# Apus Game Engine

Apus Engine is an open-source, cross-platform 2D and 3D library for Delphi and Free Pascal. You can use it to create games or applications for Windows, Linux, macOS, iOS and Android. OpenGL handles rendering, and SDL provides cross-platform support.

Under the hood, there is a foundation library (I/O, threading, math, data structures, etc.) and a set of engine units that provide rendering, GUI, resource management, input and other features commonly needed in games.

Apus Engine has been developed by Ivan Polyacov ([Apus Software](https://apus-software.com)) since the early 2000s and has been used in several commercial games.

## Who is it for?

Apus Engine is a good fit for developers who prefer to build games and graphical applications in code and are familiar with or interested in using Pascal. It grew out of commercial card and strategy games, and its UI system lends itself to games with complex interfaces, simulations and graphical tools.

- **For automated and AI-assisted development.** Small projects compile in seconds. The complete build, run and verification cycle can be scripted through the command line and the [Robot API](robot_api_protocol.md), which can simulate input, inspect UI and capture frames.
- **For Pascal developers.** Use the language, compiler, IDE and debugger you already know, with the same workflow for game logic and graphics.
- **For modernizing older Pascal games.** Move your existing game code to a modern engine.
- **For projects where size and distribution matter.** Small Win64 demos build to executables of a few megabytes, plus any required runtime libraries. You control your own branding, including the startup screen. The [BSD 3-Clause license](license.txt) permits commercial use, modification and redistribution.
- **For those who want to adapt the engine to their game.** Adopt an approach common among AAA game developers and tailor the engine to the needs of your game. Get the most out of both!

## Download and try it

Download a version from [GitHub Releases](https://github.com/Cooler2/ApusGameEngine/releases) or clone the Engine 5 development branch.

```sh
git clone --branch engine5 https://github.com/Cooler2/ApusGameEngine.git
cd ApusGameEngine
```

You can also use GitHub's **Code → Download ZIP** on the `engine5` branch.

Use Free Pascal 3.2.2 or later. You can also use Delphi 12 or later.

On Windows, with 64-bit FPC on your PATH, run the following commands from the repository root.

```bat
build.cmd HelloEngine
bin64\HelloEngine.exe
```

With a 32-bit Windows compiler, the executable goes to `bin\`. The required Windows DLLs are included.

On Linux, install SDL2 and FreeType development packages (on Debian or Ubuntu, `libsdl2-dev libfreetype-dev`). On macOS, install SDL2 and FreeType via Homebrew. Run the following commands.

```sh
./build.sh HelloEngine
./demo/1-start/HelloEngine/HelloEngine
```

In Delphi, open [HelloEngine.dproj](demo/1-start/HelloEngine/HelloEngine.dproj). In Lazarus, open [HelloEngine.lpi](demo/1-start/HelloEngine/HelloEngine.lpi).

To start your own project, copy [ProjectTemplate](demo/1-start/ProjectTemplate/README.md). Compiler settings are collected in [build.cfg](build.cfg). The template explains how to set up a project outside the engine repository.

## What to explore

Each demo is a small Pascal project showing a part of the engine. With FPC, build any of the examples below by passing its folder name to `build.cmd` or `build.sh`.

| Demo | What it shows |
| --- | --- |
| [Draw2D](demo/2-features/Draw2D), [TextDemo](demo/2-features/TextDemo) | 2D drawing, textures, gradients, blending, Unicode fonts and text effects |
| [UILab](demo/2-features/UILab), [StyleDemo](demo/2-features/StyleDemo) | Widgets, layout, color picker, menus, actions, dialogs and state-dependent styles |
| [MeshLab](demo/2-features/MeshLab), [ModelMaterials](demo/2-features/ModelMaterials) | Procedural meshes, OBJ, static AEM models, PBR materials and normal mapping |
| [ShadowMap](demo/3-advanced/ShadowMap) | Shadow mapping and the runtime variable tuner |
| [Scenes](demo/2-features/Scenes), [Tweenings](demo/2-features/Tweenings) | Scene transitions, modal windows and smooth value interpolation |
| [WindowLab](demo/2-features/WindowLab) | Multiple windows, custom frames and DPI-aware layouts |
| [InputDemo](demo/2-features/InputDemo), [TouchDemo](demo/2-features/TouchDemo) | Keyboard, mouse, gamepads (SDL) and touch |
| [SoundDemo](demo/2-features/SoundDemo), [Networking](demo/2-features/Networking) | SDL_mixer audio and HTTP-based game client/server |

| Draw2D — fills and gradients | ModelMaterials — PBR materials |
| --- | --- |
| ![Draw2D gradients, shapes and translucent fills](docs/images/draw2d.png) | ![ModelMaterials demo rendering matte and glossy materials with shadows](docs/images/model-materials.png) |

| NormalMap — normal mapping | ShadowMap — shadows and runtime light tuning |
| --- | --- |
| ![NormalMap brick material on a torus, with color and normal maps](docs/images/normal-map.png) | ![ShadowMap casting shadows through the model openings, with the Runtime Tuner](docs/images/shadow-map.png) |

| UILab — widgets and layout | StyleDemo — live style editor |
| --- | --- |
| ![UILab light theme widget states](docs/images/uilab-light.png) | ![StyleDemo widgets and runtime style editor in the dark theme](docs/images/style-demo.png) |

The engine also includes [Base](Base/README.md), a standalone Pascal library. Its units cover math and geometry, UTF-8 strings, collections, image processing, files, compression, cryptography, threading, work queues, TCP, HTTP and WebSocket. Base can be used on its own in console applications, servers and other projects.

## Platforms

The renderer uses OpenGL 3.3 core on desktop and OpenGL ES 3.0 on mobile. See the [platform build notes](platform/README.md) for platform-specific requirements and packaging.

See the [releases](https://github.com/Cooler2/ApusGameEngine/releases) and [roadmap](engine5_feature_roadmap.md) for version-specific compatibility, limitations and planned features.

## Documentation

- [Engine manual](manual/README.md) — which projects the engine fits, what you can reuse separately and how the main components work together.
- [Base library manual](Base/README.md) — choosing and using the Pascal units shared by the engine and standalone programs.
- [Base API reference](Base/foundation_api_ref.md) — systems, units, interfaces and functions with usage notes.
- [API guide by task](manual/using_the_engine.md) — units, source files and working examples.
- [Demo inventory](demo/demo_inventory.md).
- [Platform build notes](platform/README.md) and [macOS application bundles](platform/BUILDING_BUNDLES.md).
- Migrating from Engine 4 — [engine changes](engine_changes.md) and [Base library changes](Base/engine5_changes.md).
- [Engine 5 roadmap](engine5_feature_roadmap.md).

[License](license.txt) · [Third-party notices](THIRD-PARTY.md) · [VK community](https://vk.com/apusgameengine)
