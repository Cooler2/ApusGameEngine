#!/bin/bash
# Build one of the engine's own programs with FPC (Linux, macOS).
# INTERNAL TOOL of the engine repository: demos, tests and tools for development
# and CI. It is not a build system for projects on the engine - such a project
# writes its own build script around build.cfg (see build.cfg).
# Usage: ./build.sh <Name|path> [extra fpc options...]
#   <Name>  - a demo folder name, e.g. HelloEngine (-> demo/1-start/HelloEngine)
#   <path>  - a program folder or .dpr in the repository, e.g. tools/upgrade5.dpr
# The program is <folder>/<folder>.dpr, or the only .dpr in the folder.
# Options come from build.cfg (engine-wide) and <folder>/build.cfg (if present).
# The executable is written next to the .dpr, units go to <folder>/_fpc.
# Windows counterpart: build.cmd.
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: $0 <Name|path> [extra fpc options...]" >&2
  exit 1
fi
ROOT="$(cd "$(dirname "$0")" && pwd)"
target="$1"
shift

if [ -f "$target" ]; then
  dpr="$(cd "$(dirname "$target")" && pwd)/$(basename "$target")"
else
  if [ -d "$target" ]; then
    dir="$(cd "$target" && pwd)"
  else
    dir=""
    for group in "$ROOT"/demo/[1-3]-*; do
      if [ -d "$group/$target" ]; then
        dir="$group/$target"
        break
      fi
    done
  fi
  if [ -z "$dir" ]; then
    echo "ERROR: project not found: $target" >&2
    exit 2
  fi
  dpr="$dir/$(basename "$dir").dpr"
  if [ ! -f "$dpr" ]; then
    dprs=("$dir"/*.dpr)
    if [ ${#dprs[@]} -ne 1 ] || [ ! -f "${dprs[0]}" ]; then
      echo "ERROR: expected $(basename "$dpr") or a single .dpr in $dir" >&2
      exit 2
    fi
    dpr="${dprs[0]}"
  fi
fi
dir="$(dirname "$dpr")"

# Keep the profile before @build.cfg and its units out of the graphical cache.
opts=()
extra=()
cache="$dir/_fpc"
for arg in "$@"; do
  if [[ "$arg" == -dHEADLESS ]]; then
    opts+=("$arg")
    cache="$dir/_fpc/headless"
  else
    extra+=("$arg")
  fi
done
opts+=("@$ROOT/build.cfg")
if [ -f "$dir/build.cfg" ]; then opts+=("@$dir/build.cfg"); fi
mkdir -p "$cache"

cd "$ROOT" # build.cfg paths are relative to the repository root
echo "Building $dpr"
extra+=("$dpr")
fpc "${opts[@]}" -Fu"$dir" -FU"$cache" "${extra[@]}"
