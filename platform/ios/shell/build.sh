#!/bin/bash

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
SHELL_DIR="$ROOT/platform/ios/shell"
BUILD_DIR="$SHELL_DIR/build"
PASCAL_DIR="$BUILD_DIR/pascal"
FPC_ROOT="${FPC_ROOT:-$HOME/Developer/fpc/3.3.1}"
FPC_VERSION="3.3.1"
FPC_LIB="$FPC_ROOT/lib/fpc/$FPC_VERSION"
FPC="$FPC_LIB/ppcrossa64"

# Target selection: "device" (default) builds for a real iPhone (iphoneos,
# aarch64-ios); "simulator" builds for the iOS Simulator on Apple Silicon
# (iphonesimulator, aarch64-iphonesim). The two differ only in the FPC target
# OS, the unit directory, the Xcode SDK/destination and the vendored SDL2 slice
# — the Pascal source, main.c and the .xcodeproj are identical.
TARGET="${1:-${IOS_TARGET:-device}}"

case "$TARGET" in
  device)
    FPC_OS="ios"
    FPC_DEFS=()
    UNITS_ARCH="aarch64-ios"
    XCODE_SDK="iphoneos"
    XCODE_DEST="generic/platform=iOS"
    PRODUCTS_DIR="Debug-iphoneos"
    SDL_DIR="$ROOT/redist/ios"
    SDL_BINARY_SHA256="ff75fb376c754839b040e58b5f9ef3879446162681a213224e3ec31384fd5793"
    XCODE_EXTRA=()
    ;;
  simulator|sim)
    FPC_OS="iphonesim"
    # -dIOS: the iphonesim target predefines DARWIN but not IOS, so the SDL2
    # binding would otherwise take its desktop-macOS (CocoaAll) path. Forcing
    # IOS selects the UIKit/iOS binding path, matching a real device build.
    FPC_DEFS=("-dIOS")
    UNITS_ARCH="aarch64-iphonesim"
    XCODE_SDK="iphonesimulator"
    XCODE_DEST="generic/platform=iOS Simulator"
    PRODUCTS_DIR="Debug-iphonesimulator"
    SDL_DIR="$ROOT/redist/ios-simulator"
    SDL_BINARY_SHA256="2c698a10abc2d82dac084fdf9bf6381878d0cc90806a79b923b4c20e4305934b"
    # the FPC iphonesim RTL and Pascal archive are arm64-only; a generic
    # simulator destination would otherwise also build the x86_64 slice and
    # fail to link. Restrict to the arm64 (Apple Silicon) simulator slice.
    XCODE_EXTRA=(ARCHS=arm64 ONLY_ACTIVE_ARCH=NO)
    ;;
  *)
    echo "Unknown target '$TARGET' (expected: device | simulator)" >&2
    exit 2
    ;;
esac

SDK="$(xcrun --sdk "$XCODE_SDK" --show-sdk-path)"
SDL_FRAMEWORK="$SDL_DIR/SDL2.framework"

test -x "$FPC" || { echo "Missing iOS compiler: $FPC" >&2; exit 1; }
test -d "$FPC_LIB/units/$UNITS_ARCH/rtl" || {
  echo "Missing $UNITS_ARCH RTL under $FPC_LIB/units — build it first" >&2
  exit 1
}
test -d "$SDL_FRAMEWORK" || {
  echo "Missing SDL2 framework: $SDL_FRAMEWORK" >&2
  [ "$TARGET" = "device" ] || \
    echo "  vendor an iphonesimulator SDL2 slice into redist/ios-simulator/ (see Work/R-30 notes)" >&2
  exit 1
}
if [ -n "$SDL_BINARY_SHA256" ]; then
  actualSDLHash="$(shasum -a 256 "$SDL_FRAMEWORK/SDL2" | awk '{print $1}')"
  test "$actualSDLHash" = "$SDL_BINARY_SHA256" || {
    echo "SDL2 binary hash mismatch: $actualSDLHash" >&2
    exit 1
  }
else
  echo "Warning: no pinned SDL2 hash for $TARGET; skipping integrity check" >&2
fi

# Engine build defines (same on device and simulator). -dGLES selects the
# GLES 3.0 render path; -dSDL selects the SDL platform backend; -dOPENGL is the
# umbrella GL define. The shell pulls the whole engine via `uses TouchDemoApp`.
ENGINE_DEFS=(-dOPENGL -dGLES -dSDL)
# Engine + Base + demo source on the unit path; -Fi for defines.inc at the root.
ENGINE_UNITS=(
  "-Fu$ROOT"
  "-Fu$ROOT/Base"
  "-Fu$ROOT/Base/extra"
  "-Fu$ROOT/extra"
  "-Fu$ROOT/extra/sdl2"
  "-Fu$ROOT/demo/2-features/TouchDemo"
  "-Fi$ROOT"
)

mkdir -p "$PASCAL_DIR"
(
  cd "$BUILD_DIR"
  "$FPC" "-T$FPC_OS" -Paarch64 -MDelphi -Sd -Cn "${FPC_DEFS[@]}" "${ENGINE_DEFS[@]}" \
    "-XR$SDK" \
    "-Fu$FPC_LIB/units/$UNITS_ARCH/*" \
    "${ENGINE_UNITS[@]}" \
    "-FU$PASCAL_DIR" \
    "-FE$PASCAL_DIR" \
    "$SHELL_DIR/pascal/shell.lpr"
)

# The archive must contain every object the engine references: the freshly
# compiled engine/Base/demo/shell units (in PASCAL_DIR) plus all the precompiled
# FPC package objects (rtl and the packages built by build_iphonesim_packages.sh),
# whose .o live in the unit prefix. -force_load (set in the .xcodeproj) then keeps
# every unit's Mach-O init constructor so unit initialization runs before main().
rm -f "$BUILD_DIR/libShellPascal.a"
ar rcs "$BUILD_DIR/libShellPascal.a" \
  "$PASCAL_DIR"/*.o \
  "$FPC_LIB/units/$UNITS_ARCH"/*/*.o

# FRAMEWORK_SEARCH_PATHS is pinned to redist/ios in the .xcodeproj for the
# device build; override it on the command line for the simulator slice.
xcodebuild \
  -project "$SHELL_DIR/ApusShell.xcodeproj" \
  -scheme ApusShell \
  -configuration Debug \
  -sdk "$XCODE_SDK" \
  -destination "$XCODE_DEST" \
  -derivedDataPath "$SHELL_DIR/DerivedData" \
  FRAMEWORK_SEARCH_PATHS="$SDL_DIR" \
  ${XCODE_EXTRA[@]+"${XCODE_EXTRA[@]}"} \
  CODE_SIGNING_ALLOWED=NO \
  build

APP="$SHELL_DIR/DerivedData/Build/Products/$PRODUCTS_DIR/ApusShell.app"
mkdir -p "$APP/Frameworks"
ditto "$SDL_FRAMEWORK" "$APP/Frameworks/SDL2.framework"
cmp "$SDL_FRAMEWORK/SDL2" "$APP/Frameworks/SDL2.framework/SDL2"

# Bundle the TouchDemo assets at the .app root. BaseDir resolves to the bundle's
# resource dir on iOS, and the app's `../demo/2-features/TouchDemo` source-tree fallback is
# absent there, so the demo loads these copies.
for asset in sprite.png game.ctl; do
  cp "$ROOT/demo/2-features/TouchDemo/$asset" "$APP/$asset"
done

echo "Built unsigned shell ($TARGET): $APP"
