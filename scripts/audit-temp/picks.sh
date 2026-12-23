#!/bin/bash
# TEMPORARY, for the audit only: puts the code the report prints for the owner's choices into this
# checkout, with the engine package copied in and told what processor it runs on.
set -eu
cd "$(dirname "$0")/../.."
git apply scripts/audit-temp/picks.patch
mkdir -p Packages
git clone -q --depth 1 --branch 0.6.0 --recurse-submodules --shallow-submodules https://github.com/chesskit-app/chesskit-engine.git Packages/chesskit-engine
rm -rf Packages/chesskit-engine/.git
patch -p1 -d Packages/chesskit-engine/Sources/ChessKitEngineCore/Engines/Stockfish < scripts/audit-temp/engine-fork.patch
python3 - <<'P'
def swap(f, a, b):
    s = open(f).read()
    assert s.count(a) == 1, (f, a)
    open(f, 'w').write(s.replace(a, b))
swap('Packages/chesskit-engine/Package.swift', '                .define("NO_PEXT")\n', '                .define("NO_PEXT"),\n                .define("NDEBUG")\n')
swap('project.yml', '    url: https://github.com/chesskit-app/chesskit-engine\n    exactVersion: 0.6.0\n', '    path: Packages/chesskit-engine\n')
P
git diff --stat; git diff project.yml
