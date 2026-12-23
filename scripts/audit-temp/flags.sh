#!/bin/bash
# TEMPORARY, for the audit only: how Xcode compiles the phone's Stockfish in a Release build.
set -u
T="${RUNNER_TEMP:-/tmp}/audit"; mkdir -p "$T"; cd "$T"
XCODE=$(ls -d /Applications/Xcode_26*.app 2>/dev/null | sort -V | tail -1)
[ -n "$XCODE" ] && sudo xcode-select -s "$XCODE"
xcodebuild -version; uname -m
git clone -q --depth 1 --branch 0.6.0 --recurse-submodules --shallow-submodules https://github.com/chesskit-app/chesskit-engine.git ck 2>/dev/null
git -C ck submodule status

echo "=== 1. THE PHONE'S RELEASE BUILD: how Xcode compiles position.cpp"
cd ck
xcodebuild build -scheme ChessKitEngine -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -derivedDataPath "$T/dd" > "$T/rel.log" 2>&1 &
XB=$!
LINE=""
for i in $(seq 1 100); do
  sleep 4
  LINE=$(grep -m1 -E "clang.*-c .*Stockfish/src/position.cpp" "$T/rel.log" || true)
  [ -n "$LINE" ] && break
  kill -0 $XB 2>/dev/null || break
done
echo "$LINE" | tr ' ' '\n' | grep -E '^(-O|-D|-target|-arch|-march|-mcpu|-std|-g|arm64|-U|-fno|-ffast)' | tr '\n' ' '; echo
echo "$LINE" | tr ' ' '\n' | grep -E '^@' | tr '\n' ' '; echo
# Xcode 26 keeps the shared flags in response files.
for r in $(echo "$LINE" | tr ' ' '\n' | grep '^@' | sed 's/^@//'); do echo "--- $r"; tr ' ' '\n' < "$r" | grep -E '^(-O|-D|-target|-march|-mcpu|-std|-U)' | tr '\n' ' '; echo; done
[ -z "$LINE" ] && { echo "not seen; the log's end:"; tail -15 "$T/rel.log"; }
OPT=$( (echo "$LINE" | tr ' ' '\n'; for r in $(echo "$LINE" | tr ' ' '\n' | grep '^@' | sed 's/^@//'); do tr ' ' '\n' < "$r"; done) | grep -E '^-O' | tail -1)
kill $XB 2>/dev/null; wait $XB 2>/dev/null
echo "optimisation level seen: ${OPT:-none}"
OPT=${OPT:--Os}

