// Shared compiler/platform defines for Apus.Engine.* units.
// Keep only cross-module defaults here; module-specific toggles stay in modules.

{$IFDEF FPC}
  // Unify syntax with Delphi for FPC builds.
  {$MODE DELPHI}
  // Engine asm snippets are written in Intel syntax.
  {$IF DEFINED(CPUX86) OR DEFINED(CPUX86_64)}
    {$ASMMODE intel}
  {$ENDIF}
{$ELSE}
  // Normalize compiler check to one symbol in code paths.
  {$DEFINE DELPHI}
{$ENDIF}

{$IFDEF CPUAARCH64}
  // Normalize FPC's AArch64 symbol to the Delphi-style ARM64 name.
  {$DEFINE CPUARM64}
{$ENDIF}

{$IF DEFINED(CPUX64) OR DEFINED(CPUARM64)}
  // Backward-compatible alias used by legacy code paths.
  {$DEFINE CPU64}
{$ENDIF}

// ---------------------------------------------------------------------------
// GL define family - three symbols, two axes:
//   OPENGL - umbrella: a GL-family renderer is compiled in (desktop GL or GLES).
//            Gate "any GL" code with it. Set by the build (-dOPENGL); forced
//            below for mobile targets.
//   GLES   - dialect: OpenGL ES 3.0 baseline instead of desktop GL 3.3 core.
//            Implies OPENGL. Forced for iOS/Android; may also be set manually
//            (-dGLES) on desktop for bring-up/debugging (native ES context or
//            ANGLE). Bindings unit: extra/dglOpenGLES.pas.
//   GLDESKTOP - derived (= OPENGL minus GLES), never set manually: the
//            desktop loader unit dglOpenGL is in scope.
// RULE: unit dglOpenGL must only ever be referenced under {$IFDEF GLDESKTOP}.
// Gating it with OPENGL pulls the desktop loader into GLES builds, where its
// ReadOpenGLCore/ReadExtensions shadow the dglOpenGLES ones (implementation
// uses outranks interface uses) and GL entry points silently stay nil.
// ---------------------------------------------------------------------------

{$IFDEF IOS}
  // iOS uses OpenGL ES 3.0 profile.
  {$DEFINE GLES}
  // Marks OpenGL-family backend (desktop GL or GLES).
  {$DEFINE OPENGL}
{$ENDIF}

{$IFDEF ANDROID}
  // Android uses OpenGL ES 3.0 profile.
  {$DEFINE GLES}
  // Marks OpenGL-family backend (desktop GL or GLES).
  {$DEFINE OPENGL}
{$ENDIF}

{$IF (Defined(MSWINDOWS) or Defined(LINUX) or Defined(DARWIN)) and not Defined(GLES) and not Defined(HEADLESS)}
  // Desktop OpenGL loader path (unit dglOpenGL + InitOpenGL/extension handling).
  // Not defined when GLES is active (macOS desktop stays GLDESKTOP; iOS/Android define GLES above).
  {$DEFINE GLDESKTOP}
{$ENDIF}

// Platform layer: SDL is the only platform backend outside Windows (spDefault
// resolves to spSDL there), so it is always compiled in. On Windows it is opt-in
// (-dSDL) next to the native backend.
{$IFNDEF MSWINDOWS}
  {$DEFINE SDL}
{$ENDIF}

// ---------------------------------------------------------------------------
// Audio backend family - all backends are opt-in, no audio is linked by default
//   SDLMIX - SDL2_mixer backend (Apus.Engine.SoundSDL): plays samples, streams
//            music, controls volume. The recommended desktop backend: add
//            -dSDLMIX to the project build to enable audio.
//   IMX    - legacy Win32-only IMixerPro backend; Apus.Engine.SoundImx was moved
//            to legacy/ and does not build until migrated.
// Nothing is defined here on purpose. A backend binding is a load-time import,
// so linking one makes the executable depend on its library (SDL2_mixer.dll
// ships in bin*/, Linux uses the distro package) - a project that does not
// need sound must not pay for that. With no backend compiled in the sound
// system simply stays inactive (see ISoundSystem.Init in Apus.Engine.Sound).
// ---------------------------------------------------------------------------

// Keep deterministic floating-point behavior across compilers.
{$EXCESSPRECISION OFF}
