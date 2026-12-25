# The living painting's engine, tried without Xcode

The sideways scenes are paintings that move: a rival and the player sit at a little table and move
the game's own pieces by hand. What moves, and where every corner of every picture is at every
moment, is worked out by `ChessGameKiller/Broadcast/Puppet/PuppetCore.swift`. That file is a port
of the workshop's Python engine (`puppet/core.py`), where the look is made and judged.

This folder proves that the two are the same engine. Nothing here is a copy: the package compiles
the app's own files through links.

    Sources/PuppetCheck/PuppetCore.swift      -> ChessGameKiller/Broadcast/Puppet/PuppetCore.swift
    Sources/PuppetCheck/main.swift            the checker
    Sources/ChessGameKiller/PuppetCore.swift  -> the same file, under the app's module name
    Tests/PuppetCoreTests/PuppetCoreTests.swift -> ChessGameKillerTests/PuppetCoreTests.swift

## The proof: every number

The workshop's `tools/golden.py` plays scripted games on a hall's kit with the Python engine and
writes down every call and every number that comes back:

    python3 tools/golden.py [--engine DIR] [--hall DIR] --out out/golden \
            [--fixture <repo>/ChessGameKillerTests/puppet-golden-cub.json]

    film20   the preview film's 20 moves with its own timing (castling both ways, en passant, takes)
    black20  the same moves with the player on the black side
    promo    a pawn becomes a queen while taking, others a rook, a bishop and a knight
    wild     150 moves in which every kind of piece is taken on both sides, at changing tempos
    burst    moves asked for faster than hands can make them
    same     moves asked for at one moment, from a position with pieces already off the board
    extra    a position with two queens and three knights (pawns that became pieces earlier),
             on the hall's rig with both arms behind their bodies
    bare     the hall's rig with every option taken out (no painted arm at rest, no hands, no
             piles), both arms in front of their bodies
    rich     the hall's rig with every option set, the arms' layers the other way round

With an engine that has them (`--engine`), it also writes `undo` (moves taken back in the middle of
a move and after it, a jump to another position) and `end0`, `end1`, `end2` (the rival loses, the
player loses, a draw). The Swift has those two calls as stubs for now, so these four fail until
they are ported.

A frame is taken every 0.05 to 0.25 seconds and at every start, middle and end of every step of
a hand (in the long game: every start and end). `PuppetCheck` replays the same calls on the Swift and compares the times `play` returns
and, for every frame, the kinds, names and sizes of its items and every one of their numbers:

    docker run --rm -v <repo>:/repo -v <workshop>:/scenes -w /repo/scripts/broadcast/puppet \
        mirror.gcr.io/library/swift:6.1-noble \
        swift run -c release PuppetCheck /scenes/out/golden \
            --kit /repo/ChessGameKiller/Broadcast/Puppet/Kits --hall cub

With `--kit` the rig and the pieces are read from the kit as packed for the app, and the check also
fails when a picture the engine can name is not in that folder. `--game NAME` runs one game,
`--tolerance X` sets how far apart two numbers may be (1e-6 unless given). It ends with `OK` and
exit code 0, or says where the first differences are and ends with 1.

On the Cub's kit (25 December 2026): 9 games, 284 moves, 10,750 frames, 72,036,281 numbers. The
lists of items are the same in every frame; 99.86% of the numbers are the same to the last bit and
the worst difference is 2.2e-11 of a pixel (the two languages' maths libraries round the last digit
of a sine or a square root differently). Run with line coverage, these games go through every line
of the engine but the Swift's own extras (`isSound`, the two stubs, the guards against nonsense,
which `PuppetCoreTests` tries) and one tie-break for two pieces on the very same spot.

    swift build -c debug --product PuppetCheck -Xswiftc -profile-generate -Xswiftc -profile-coverage-mapping --scratch-path /tmp/cov
    LLVM_PROFILE_FILE=/tmp/cov/check.profraw /tmp/cov/debug/PuppetCheck /scenes/out/golden
    llvm-profdata merge -o /tmp/cov/check.profdata /tmp/cov/check.profraw
    llvm-cov report /tmp/cov/debug/PuppetCheck -instr-profile=/tmp/cov/check.profdata

## The app's own test, run here

`ChessGameKillerTests/PuppetCoreTests.swift` is the proof's twin for Xcode: one short game from
`puppet-golden-cub.json` (every item of every frame boiled down to one to three numbers), and what
must always be true of the table. It runs here as it is:

    docker run --rm -v <repo>:/repo -w /repo/scripts/broadcast/puppet \
        -e PUPPET_TEST_FILES=/repo/ChessGameKiller/Broadcast/Puppet/Kits:/repo/ChessGameKillerTests \
        mirror.gcr.io/library/swift:6.1-noble swift test

(In Xcode the files come from the app and the tests' bundle; `PUPPET_TEST_FILES` is only for here.)

## Packing a hall's kit

    python3 tools/kit_pack.py <hall dir> <hall's name in the app> <repo>/ChessGameKiller/Broadcast/Puppet/Kits

writes `puppet-<hall>-rig.json`, `-pieces.json`, `-plate.jpg` and one PNG for every picture the
rig names (bodies, arms, hands, the 24 pieces, the shadow), and prints every size and the total.
Pictures are not cropped or shrunk: a mesh's corner (0, 0) is its picture's top-left pixel.
The Cub's kit is 41 files, 2.40 MB. The cut-outs carry the painting's own colour under all their
see-through pixels, which is a third of that; `--trim 6` blacks it out beyond 6 pixels from the
painted part (1.51 MB, nothing seen changes). It is off unless asked for.

## When the engine changes

1. Change the Python first, and look at it (the workshop's preview films).
2. Port the change into `PuppetCore.swift`, in the Python's shape: same names, same order of
   arithmetic, the Python's stable sorts written out as explicit tie-breaks.
3. Make the golden set again with the new Python (`--engine`), and the fixture with it.
4. Run `PuppetCheck` and `swift test` here until both pass.
