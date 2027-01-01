#!/bin/bash
# Compile Linux/FPC engine smoke targets without leaving build artifacts in the repo.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUTDIR="${OUTDIR:-/tmp/engine5_fpc_engine_smoke}"
FPC="${FPC:-fpc}"
FLAGS=(
  -dSDL
  -dOPENGL
  -MDelphi
  -Sd
  -Sa
  -RIntel
  -Fu.
  -Fuextra
  -Fuextra/sdl2
  -FuBase
  -FuBase/extra
  -Cr
  -Se1
)

cleanup() {
  rm -f "$ROOT/ppas.sh"
}
trap cleanup EXIT

rm -rf "$OUTDIR"
mkdir -p "$OUTDIR"
cd "$ROOT"

compile_only() {
  local target="$1"
  local unit_dir="${2:-}"
  local name
  local log
  local -a extra_flags=()

  name="$(basename "${target%.dpr}")"
  log="$OUTDIR/$name.log"
  if [ -n "$unit_dir" ]; then
    extra_flags+=("-Fu$unit_dir")
  fi

  if "$FPC" "${FLAGS[@]}" "${extra_flags[@]}" -Cn -FU"$OUTDIR" -FE"$OUTDIR" "$target" > "$log" 2>&1; then
    printf '[ ---- ] %s\n' "$target"
  else
    printf '[ FAIL ] %s\n' "$target"
    tail -n 40 "$log"
    return 1
  fi
}

run_test() {
  local target="$1"
  local name
  local log

  name="$(basename "${target%.dpr}")"
  log="$OUTDIR/$name.log"
  if "$FPC" "${FLAGS[@]}" -FU"$OUTDIR" -FE"$OUTDIR" "$target" > "$log" 2>&1 &&
     "$OUTDIR/$name" >> "$log" 2>&1; then
    printf '[ ---- ] %s\n' "$target"
  else
    printf '[ FAIL ] %s\n' "$target"
    tail -n 80 "$log"
    return 1
  fi
}

compile_only tests/PlatformTest.dpr
compile_only tests/OpenGL.dpr
compile_only tests/TestTextEffects.dpr # needs a GL window: run locally
compile_only tests/TestTextFXStyle.dpr # needs a GL window: run locally
compile_only tests/TestImageReload.dpr # needs a GL window: run locally
compile_only tests/TestTextureUnits.dpr # needs a GL window: run locally
compile_only tests/TestTextureNPOT.dpr # needs a GL window: run locally
compile_only tests/TestShaderCustomization.dpr # needs a GL window: run locally
compile_only tests/TestBlendModes.dpr # needs a GL window: run locally
compile_only tests/TestFillShapes.dpr # needs a GL window: run locally
compile_only tests/TestStyleFill.dpr # needs a GL window: run locally
compile_only tests/TestPixelGrid.dpr # needs a GL window: run locally
compile_only tests/TestBlitScaled.dpr # needs a GL window: run locally
compile_only tests/TestCulling.dpr # needs a GL window: run locally
compile_only tests/TestSceneEffectBuffers.dpr # needs a GL window: run locally
compile_only tests/TestWindowSceneShow.dpr # needs a GL window: run locally
compile_only tests/TestCursorHandles.dpr # needs an SDL window: run locally
run_test tests/TestFill.dpr
run_test tests/TestTextMetrics.dpr
run_test tests/TestStyle.dpr
run_test tests/TestUIHint.dpr
run_test tests/TestUIResize.dpr
run_test tests/TestUIScript.dpr
run_test tests/TestUIInspector.dpr
run_test tests/TestUISlider.dpr
run_test tests/TestTuner.dpr
run_test tests/TestWindowLock.dpr
run_test tests/TestVirtualMouse.dpr
run_test tests/TestNinePatch.dpr
run_test tests/TestEngineTypes.dpr
run_test tests/TestSurface.dpr
run_test tests/TestGpuLayout.dpr
run_test tests/TestHttpGameClient.dpr
run_test tests/TestUdpTransport.dpr
run_test tests/TestMesh3D.dpr
run_test tests/TestMeshOps.dpr
run_test tests/TestTransform.dpr
run_test tests/TestMeshShapes.dpr
run_test tests/TestObjMesh.dpr
run_test tests/TestAemLoader.dpr
run_test tests/TestSteam.dpr # no steam_api library here: checks the unavailable path

printf '\nSUMMARY: Linux/FPC engine smoke targets passed\n'
