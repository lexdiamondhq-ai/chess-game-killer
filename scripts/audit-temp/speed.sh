#!/bin/bash
# TEMPORARY, for the audit only: the engine as the phone builds it, against the same source with
# engine-fork.patch and Xcode's own -Os. Nothing here is part of the app.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
T="${RUNNER_TEMP:-/tmp}/audit"; mkdir -p "$T"; cd "$T"
uname -m; lscpu | grep -E "Model name"
"$ROOT/scripts/fetch_nnue.sh" "$T/nets" & NETS=$!
git clone -q --depth 1 --branch 0.6.0 --recurse-submodules --shallow-submodules https://github.com/chesskit-app/chesskit-engine.git ck 2>/dev/null
cp -r ck/Sources/ChessKitEngineCore/Engines/Stockfish a; cp -r a b
patch -p1 -d b < "$ROOT/scripts/audit-temp/engine-fork.patch"
build() {
  name=$1; dir=$2; shift 2; mkdir -p "$T/$name"; cd "$T/$dir/src"
  printf '#include "_main.h"\nint main(int c, char** v) { return _main(c, v); }\n' > main.cpp
  for f in *.cpp nnue/*.cpp nnue/features/*.cpp syzygy/*.cpp; do echo "$f"; done | xargs -P 4 -I{} sh -c 'o=$(echo "$1" | tr / _).o; out=$2; src=$1; shift 2; clang++ -std=gnu++17 -w -Os -DNNUE_EMBEDDING_OFF -DNO_PEXT "$@" -c "$src" -o "$out/$o"' _ {} "$T/$name" "$@" || echo "BUILD FAILED $name"
  clang++ -o "$T/nets/$name" "$T/$name"/*.o -lpthread || echo "LINK FAILED $name"
}
wait $NETS
build phone a
build fork b -DNDEBUG
cd "$T/nets"
for r in 1 2; do for v in phone fork; do
  echo "$v run $r: $(./$v bench 64 1 13 default depth 2>&1 | grep -E 'Total time|Nodes searched|Nodes/second' | tr -s ' ' | tr '\n' ';')"
done; done
F1="r1bq1rk1/pp2bppp/2n1pn2/2pp4/3P1B2/2PBPN2/PP1N1PPP/R2QK2R w KQ - 0 8"
F2="2r2rk1/1bqnbppp/pp1ppn2/8/2P1P3/1PN1BP2/PB2N1PP/2RQ1RK1 w - - 0 14"
F3="8/5pk1/3p2p1/2pPp2p/1pP1P3/1P2KPPP/8/8 w - - 0 40"
for v in phone fork; do for ms in 1500 200; do for F in "$F1" "$F2" "$F3"; do
  D=$( (printf 'setoption name Hash value 64\nsetoption name Threads value 2\nisready\nposition fen %s\ngo movetime %s\n' "$F" $ms; sleep 2.2; echo quit) | ./$v | grep -E '^info depth' | tail -1 | grep -oE '(^info depth [0-9]+| nodes [0-9]+| nps [0-9]+)' | tr '\n' ' ')
  echo "$v, $ms ms, 2 threads: $D"
done; done; done
for v in phone fork; do for F in "$F1" "$F2" "$F3"; do
  M=$( (printf 'setoption name Hash value 64\nsetoption name Threads value 2\nsetoption name MultiPV value 2\nisready\nposition fen %s\ngo depth 14\n' "$F"; sleep 4; echo quit) | ./$v | grep -E '^info depth 14 ' | tail -1 | grep -oE '( nodes [0-9]+| time [0-9]+)' | tr '\n' ' ')
  echo "$v, depth 14, 2 lines: $M"
done; done
echo "=== DONE"
