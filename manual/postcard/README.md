# Postcard workshop

[Apus Engine manual](../README.md)

A button changes the light over a lake. Another opens a dialog where you can
rename the place. Press **Preview** and the controls disappear, leaving the
picture you made.

![The Postcard editor with the lake in daylight and four controls](day.png)

The four steps below build this little application in Object Pascal.
The engine draws everything from the mountains to the lettering. You can
start with a checkout and a compiler, without preparing any artwork.

## Build a postcard

1. **[Your first scene](first_scene.md)**. Bring up a window, add two buttons
   and follow a click from the input handler to the next frame.
2. **[Drawing the lake](drawing.md)**. Choose a canvas, layer shapes and
   gradients, and add text that stays centered when the window changes size.
3. **[A second scene for preview](scenes.md)**. Share the picture between
   screens and give each screen its own controls and keyboard shortcuts.
4. **[Editing the place name](dialog.md)**. Put a modal dialog over the
   editor and let the user accept or discard a change.

Each chapter ends with a working program. If you prefer to read the finished
code first, open [Postcard.dpr](Postcard.dpr) and
[PostcardApp.pas](PostcardApp.pas). With Free Pascal installed,
run the following commands from the repository root. See the
[installation instructions](../../README.md) for platform dependencies.

**Windows**

```bat
.\build.cmd manual\postcard\Postcard.dpr
.\bin64\Postcard.exe
```

**Linux and macOS**

```sh
./build.sh manual/postcard/Postcard.dpr
./manual/postcard/Postcard
```

Click **Day / night**, choose **Edit name** and type a place. Enter accepts
it and Escape cancels. In **Preview**, press Escape to return to the editor.
