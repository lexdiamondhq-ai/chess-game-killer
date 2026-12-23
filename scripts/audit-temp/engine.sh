#!/bin/bash
# TEMPORARY, for the audit only: how the phone's Stockfish is compiled, how fast it is, and what
# it does with a castling right whose rook is gone. Nothing here is part of the app.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
T="${RUNNER_TEMP:-/tmp}/audit"; mkdir -p "$T"; cd "$T"
XCODE=$(ls -d /Applications/Xcode_26*.app 2>/dev/null | sort -V | tail -1)
[ -n "$XCODE" ] && sudo xcode-select -s "$XCODE"
xcodebuild -version; uname -m; sysctl -n machdep.cpu.brand_string hw.ncpu
"$ROOT/scripts/fetch_nnue.sh" "$T/nets" & NETS=$!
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

echo "=== 2. FOUR BUILDS of the same source"
cd "$T/ck/Sources/ChessKitEngineCore/Engines/Stockfish/src"
SRC=$(ls *.cpp nnue/*.cpp nnue/features/*.cpp syzygy/*.cpp | grep -v '^_main.cpp')
build() {
  name=$1; shift; mkdir -p "$T/$name"
  echo "$name: $*"
  for f in $SRC; do echo "$f"; done | xargs -P 4 -I{} sh -c 'o=$(echo "$1" | tr / _).o; out=$2; src=$1; shift 2; clang++ -std=gnu++17 -w -DNNUE_EMBEDDING_OFF -DNO_PEXT "$@" -c "$src" -o "$out/$o"' _ {} "$T/$name" "$@" || echo "BUILD FAILED $name"
  clang++ -o "$T/nets/$name" "$T/$name"/*.o -lpthread || echo "LINK FAILED $name"
}
wait $NETS
build sf-phone $OPT
build sf-phone-noasserts $OPT -DNDEBUG
build sf-right -O3 -DNDEBUG -DIS_64BIT -DUSE_POPCNT -DUSE_NEON=8
build sf-right-dotprod -O3 -DNDEBUG -DIS_64BIT -DUSE_POPCNT -DUSE_NEON=8 -DUSE_NEON_DOTPROD -march=armv8.2-a+dotprod

echo "=== 3. SPEED (bench: 64 MB, 1 thread, depth 13, twice)"
cd "$T/nets"
for r in 1 2; do for v in sf-phone sf-phone-noasserts sf-right sf-right-dotprod; do
  echo "$v run $r: $(./$v bench 64 1 13 default depth 2>&1 | grep -E 'Total time|Nodes searched|Nodes/second' | tr -s ' ' | tr '\n' ';')"
done; done
echo "=== 4. DEPTH IN THE ASHEN KING'S 1.5 SECONDS (2 threads, 64 MB) and the coach's look ahead (depth 14, 2 lines)"
F1="r1bq1rk1/pp2bppp/2n1pn2/2pp4/3P1B2/2PBPN2/PP1N1PPP/R2QK2R w KQ - 0 8"
F2="2r2rk1/1bqnbppp/pp1ppn2/8/2P1P3/1PN1BP2/PB2N1PP/2RQ1RK1 w - - 0 14"
F3="8/5pk1/3p2p1/2pPp2p/1pP1P3/1P2KPPP/8/8 w - - 0 40"
for v in sf-phone sf-phone-noasserts sf-right sf-right-dotprod; do for F in "$F1" "$F2" "$F3"; do
  D=$( (printf 'setoption name Hash value 64\nsetoption name Threads value 2\nisready\nposition fen %s\ngo movetime 1500\n' "$F"; sleep 2.2; echo quit) | ./$v | grep -E '^info depth' | tail -1 | grep -oE '(^info depth [0-9]+| nodes [0-9]+| nps [0-9]+)' | tr '\n' ' ')
  M=$( (printf 'setoption name Hash value 64\nsetoption name Threads value 2\nsetoption name MultiPV value 2\nisready\nposition fen %s\ngo depth 14\n' "$F"; sleep 4; echo quit) | ./$v | grep -E '^info depth 14 ' | tail -1 | grep -oE '( nodes [0-9]+| time [0-9]+)' | tr '\n' ' ')
  echo "$v: 1.5 s: $D | depth 14, 2 lines: $M"
done; done
echo "=== 5. A CASTLING RIGHT WITHOUT ITS ROOK (positions from ordinary beginner games)"
N=0; CRASH=0; LAST=""
while IFS= read -r fen; do
  [ -z "$fen" ] && continue
  N=$((N+1))
  (printf 'position fen %s\ngo depth 6\n' "$fen"; sleep 0.4; echo quit) | ./sf-phone > out.txt 2> err.txt
  code=${PIPESTATUS[1]}
  [ "$code" != 0 ] && { CRASH=$((CRASH+1)); LAST="exit $code: $(tail -1 err.txt)"; }
done < "$ROOT/scripts/audit-temp/ghost-fens.txt"
echo "as the phone builds it: $CRASH of $N positions end the engine. Last: $LAST"
N=0; CRASH=0
while IFS= read -r fen; do
  [ -z "$fen" ] && continue
  N=$((N+1))
  (printf 'position fen %s\ngo depth 6\n' "$fen"; sleep 0.4; echo quit) | ./sf-right > out.txt 2> err.txt
  code=${PIPESTATUS[1]}; [ "$code" != 0 ] && CRASH=$((CRASH+1))
done < "$ROOT/scripts/audit-temp/ghost-fens.txt"
echo "with its checks off: $CRASH of $N positions end the engine (one position each, a fresh engine)"
echo "=== DONE"
