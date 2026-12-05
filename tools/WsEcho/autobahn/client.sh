#!/bin/bash
# Autobahn TestSuite (fuzzingserver) against WsEcho -client: the RFC 6455 conformance of Apus.WSClient.
# Needs Docker and the Linux build of WsEcho: ./build.sh tools/WsEcho (in WSL on Windows).
# Run from anywhere (Linux, WSL, Git Bash): bash tools/WsEcho/autobahn/client.sh [cases]
#   cases - e.g. '6.*' or '1.1.1,7.*' (default: all but permessage-deflate)
# The report: tools/WsEcho/autobahn/reports/client/index.html
# WsEcho runs in its own container: the Autobahn image has an older glibc.
set -euo pipefail
dir="$(cd "$(dirname "$0")/.." && pwd)"
if command -v cygpath >/dev/null; then dir="$(cygpath -m "$dir")"; export MSYS_NO_PATHCONV=1; fi
net=apus-autobahn
config="$dir/autobahn/fuzzingserver.json"
if [ $# -ge 1 ]; then
  # a temporary config with the given cases
  config="$dir/autobahn/fuzzingserver.tmp.json"
  cases="\"${1//,/\",\"}\""
  sed "s|\"cases\": \[\"\*\"\]|\"cases\": [$cases]|" "$dir/autobahn/fuzzingserver.json" > "$config"
fi
docker network create "$net" >/dev/null 2>&1 || true
docker rm -f apus-autobahn >/dev/null 2>&1 || true
docker run -d --rm --name apus-autobahn --network "$net" -v "$dir/autobahn:/config" \
  crossbario/autobahn-testsuite wstest -m fuzzingserver -s "/config/$(basename "$config")" >/dev/null
trap 'docker rm -f apus-autobahn >/dev/null 2>&1 || true' EXIT
docker run --rm --network "$net" -v "$dir:/work" ubuntu:24.04 /work/WsEcho -client ws://apus-autobahn:9001
echo "Report: $dir/autobahn/reports/client/index.html"
