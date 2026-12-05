#!/bin/bash
# Autobahn TestSuite (fuzzingclient) against WsEcho: the RFC 6455 conformance of Apus.HttpServer.
# Needs Docker and the Linux build of WsEcho: ./build.sh tools/WsEcho (in WSL on Windows).
# Run from anywhere (Linux, WSL, Git Bash): bash tools/WsEcho/autobahn/server.sh [cases]
#   cases - e.g. '6.*' or '1.1.1,7.*' (default: all but permessage-deflate)
# The report: tools/WsEcho/autobahn/reports/server/index.html
# WsEcho runs in its own container: the Autobahn image has an older glibc.
set -euo pipefail
dir="$(cd "$(dirname "$0")/.." && pwd)"
if command -v cygpath >/dev/null; then dir="$(cygpath -m "$dir")"; export MSYS_NO_PATHCONV=1; fi
net=apus-autobahn
config="$dir/autobahn/fuzzingclient.json"
if [ $# -ge 1 ]; then
  # a temporary config with the given cases
  config="$dir/autobahn/fuzzingclient.tmp.json"
  cases="\"${1//,/\",\"}\""
  sed "s|\"cases\": \[\"\*\"\]|\"cases\": [$cases]|" "$dir/autobahn/fuzzingclient.json" > "$config"
fi
docker network create "$net" >/dev/null 2>&1 || true
docker rm -f apus-wsecho >/dev/null 2>&1 || true
docker run -d --rm --name apus-wsecho --network "$net" -v "$dir:/work" ubuntu:24.04 /work/WsEcho 9001 -all >/dev/null
trap 'docker logs apus-wsecho > "$dir/autobahn/wsecho.log" 2>&1 || true; docker rm -f apus-wsecho >/dev/null 2>&1 || true' EXIT
sleep 1
docker run --rm --network "$net" -v "$dir/autobahn:/config" crossbario/autobahn-testsuite \
  wstest -m fuzzingclient -s "/config/$(basename "$config")"
echo "Report: $dir/autobahn/reports/server/index.html"
