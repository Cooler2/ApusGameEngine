# Your first scene

[Postcard workshop](README.md) · Step 1 of 4

Click **Day / night** and the whole window changes color. The button handler
changes one Boolean. The next frame makes that change visible. Following
those two steps will take us through most of the code in our first scene.

## Start with a running program

You will need Delphi or Free Pascal and a checkout of Apus Engine. The
[build instructions](../../README.md) use **HelloEngine** to check the compiler,
libraries and graphics driver. Run it and click **Change color**. Watch the
orbit and the trail change together.

In [HelloEngineApp.pas](../../demo/1-start/HelloEngine/HelloEngineApp.pas),
`ChangeColor` selects a palette. `Render` reads it each frame. The orbit
and all the sprites use that same choice. We will use the same arrangement
to change the light over a lake.

## A project with two files

Create a directory named `MyCard` in the engine checkout. Put the following
two files there. This is a small variation on
[ProjectTemplate](../../demo/1-start/ProjectTemplate/README.md). If you prefer
to keep projects outside the engine tree, the template explains how to set
up the search paths and runtime libraries.

### MyCard.dpr

```pascal
program MyCard;
{$APPTYPE GUI}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  PostcardApp in 'PostcardApp.pas';

begin
  application:=TMainApp.Create;
  application.Prepare;
  application.Run;
  application.Free;
end.
```

`Prepare` reads the startup options. `Run` brings up a window and runs the
application until it closes. You supply methods the engine calls along the
way. A **scene** owns a set of things that appear together in a window.
Our editor is one scene. Its two buttons belong to that scene's UI tree.

### PostcardApp.pas

Read the declarations first. `TMainApp` holds the name of the place and
the light setting. `TMainScene` handles the editor controls. Both will
soon share the picture with a second scene.

```pascal
unit PostcardApp;
interface
uses Apus.Core,Apus.Engine.GameApp,Apus.Engine.API;

type
  TMainApp=class(TGameApplication)
    night:boolean;
    place:String8;
    procedure SetupApplication; override;
    procedure CreateScenes; override;
    procedure DrawCard;
  end;

var
  application:TMainApp;

implementation
uses Apus.EventMan,Apus.Engine.Types,Apus.Engine.UI,Apus.Engine.Style;

type
  TMainScene=class(TUIScene)
    procedure Load; override;
    procedure ToggleLight;
    procedure Render; override;
  end;

procedure TMainApp.SetupApplication;
begin
  inherited;
  appSetup.title:='Postcard';
  requestBackend.graphicsAPI:=gaOpenGL2;
  windowSetup.size:=MakeSize(960,540);
  windowSetup.resizable:=true;
  SetupFixedCanvas(960,540);
end;

procedure TMainApp.CreateScenes;
begin
  inherited;
  ApplyTheme('dark');
  place:='Lake Orta';
  TMainScene.Create('Main');
  game.SwitchToScene('Main');
end;

procedure TMainApp.DrawCard;
begin
  if night then gfx.target.Clear($FF16212D)
   else gfx.target.Clear($FF406080);
end;

procedure TMainScene.Load;
var
  btn:TUIButton;
begin
  btn:=TUIButton.Create(148,36,UI,'Main\Light').Setup('Day / night');
  btn.SetPos(352,470);
  btn.onClickMethod:=ToggleLight;

  btn:=TUIButton.Create(96,36,UI,'Main\Close').Setup('Exit');
  btn.SetPos(512,470);
  Link('UI\Main\Close\OnClick','Engine\Cmd\Exit');
end;

procedure TMainScene.ToggleLight;
begin
  application.night:=not application.night;
end;

procedure TMainScene.Render;
begin
  application.DrawCard;
  inherited;
end;

end.
```

### Build and run

In the root of the checkout, run these commands on Windows with Free Pascal.

```bat
.\build.cmd MyCard
.\bin64\MyCard.exe
```

On Linux or macOS use the shell script.

```sh
./build.sh MyCard
./MyCard/MyCard
```

In Delphi, open `MyCard.dpr`, select Win64 and set the conditional defines
to `DELPHI;OPENGL;LODEPNG;FREETYPE`. For the directory layout above, add
`..`, `..\extra`, `..\extra\sdl2`, `..\Base` and `..\Base\extra` to the
unit search path. Set the executable output directory to `..\bin64` so
the program finds the runtime DLLs. See the [template project](../../demo/1-start/ProjectTemplate/ProjectTemplate.dproj)
for the remaining IDE settings.

The window should start blue. Click **Day / night** twice. It should turn
dark and then blue again. Resize the window to a different shape. The
buttons keep their position relative to the picture.

## Follow one click

1. `CreateScenes` registers an instance under the name `Main`. The call to
   `SwitchToScene` asks the engine to show it once loading is complete.
2. `Load` builds the controls. Both buttons have `UI` as their parent.
   Reusing the local variable `btn` is safe because the parent owns both
   objects. `Setup` sets the caption. The name `Main\Light` stays the same
   even if the caption changes.
3. When you click, the first button calls `ToggleLight` on its scene.
   `application.night` changes immediately. You can put a breakpoint here
   and see that no drawing has taken place in the handler.
4. `Render` calls `DrawCard` to paint the background. The call to
   `inherited` then lets `TUIScene` draw the buttons on top. Reverse the
   calls for one run and the background covers the controls.

**Exit** takes a different route. The button emits a signal whose name
includes its UI name. `Link` forwards that signal to `Engine\Cmd\Exit`.
The engine already knows how to shut down, so we can reuse its command.

## Where the code runs

The explicit `gaOpenGL2` setting selects the engine's shader renderer.
The name is historical. The desktop renderer uses OpenGL 3.3 core or newer.

At startup the engine can load scenes while the window is already drawing.
Build the UI in `Load`. For work that needs the graphics context before
the first frame, use `InitGfx`. In HelloEngine that is where the scene
loads `orb.png`. The destructor releases the image with `FreeImage`.
Our postcard uses only shapes and the built-in font.

An application can have several windows, each with its own render thread.
This example has one. The button method and `Render` use the same window,
so a plain field is enough to pass the light setting between them.
See [Application lifecycle](../ch18_application_lifecycle.md) for the thread
rules when you add a worker or a second window.

**Next** · [Drawing the lake](drawing.md)
