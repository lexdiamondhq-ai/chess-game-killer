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

    python3 tools/golden.py --engine <workshop>/puppet-engine4 [--hall DIR] --out out/golden-next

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

    undo     moves taken back in the middle of a move and after it, a jump to another position
    hands    moves taken back by the hands that made them: one, two, three and four at once (quiet
             moves, takes, castling with the rook still to come), then six at once (the pieces glide)
    hands2   the same with en passant and pawns that became a queen and a knight; the player has black
    air      one move taken back at twelve moments of it (in the reach, in the air, as it lands, while
             the taken piece is put away, on the way home), for the player's hand and for the rival's
    glide    the `undo` game with `byHand` off: the hands never take a move back
    rush     a move every 0.4 seconds: the hands fall behind and hurry; three moves taken back at the end
    rushb    the same hurry with the black pieces
    nolife   the `undo` game and an ending with `life` off
    lively   a rig that says how lively each player is (`reach.life`, `reach.home_follows`)
    slim     pieces with a `piece_scale` of their own
    end0, end1, end2   the rival loses, the player loses (his hand still out), a draw
    endmid, endmid2    a king in the open is laid down on the board; then the position is put back
                       (while it is going down, and once it lies) and the game goes on
    endrim, endrim2    a pawn before the king on his own last row: over the edge he would lie behind
                       the pieces that were taken, so he is carried to the next square first
    endfar, endfar2    a king on the far row, the same way
    endshut, endnone   a king shut in on both sides (carried to where he has room); a table with no such king
    endback  a move taken back after the king is laid down, and mate again
    odd      the rare ways through a position put back: a jump while a taken piece, still leaning,
             is in the hand; a takeback as a pawn becomes a rook in the hand; a jump in the middle
             of a hurried hand's fastest hop (it coasts on, held to 1500 px a second)
    again    the position the table already shows is asked for: at rest, after four moves that lead
             back to it, with a piece in the air, with a taken piece on its way off, while a move is
             being taken back, and a jump asked for twice. Nothing is touched
    bareback the rig with no place beside the board: a quiet move goes back by hand, a take cannot
             (the taken piece fades back in from the hand, or comes out of nothing once it is put
             away); a jump to two bare kings (29 pieces fade) and to a full table (30 appear)

The Python must be the engine the Swift was ported from (`puppet-engine4`, 25 December 2026). A set
made with an earlier one no longer fits: a king that would lie hidden is carried to a clear square,
a lying piece has a shadow along it, a position the table already shows is left alone, and a piece
a hand sets back down is announced.

A frame is taken every 0.05 to 0.25 seconds and at every start, middle and end of every step of
a hand (in the long game: every start and end). `PuppetCheck` replays the same calls on the Swift
and compares the times `play`, `resetTo` and `end` return, which way a position was put back (by
the hands, by glide, or not at all) and when each hand is free after it, the position the engine holds after
every move, everything the stage was told (the events and their times), and, for every frame, the
kinds, names and sizes of its items and every one of their numbers:

    docker run --rm -v <repo>:/repo -v <workshop>:/scenes -w /repo/scripts/broadcast/puppet \
        mirror.gcr.io/library/swift:6.1-noble \
        swift run -c release PuppetCheck /scenes/out/golden-next --tolerance 1e-9

With `--kit <repo>/ChessGameKiller/Broadcast/Puppet/Kits --hall cub` the rig and the pieces are
read from the kit as packed for the app (the golden set must then have been made on that kit:
`golden.py --kit ...`), and the check also fails when a picture the engine can name is not in that
folder. `--game NAME` runs one game,
`--tolerance X` sets how far apart two numbers may be (1e-6 unless given). It ends with `OK` and
exit code 0, or says where the first differences are and ends with 1.

On the kits as packed (25 December 2026), 34 games each: 515 moves, 73 positions put back or asked
for again (29 by the hands, 38 by glide, 6 already there). The lists of items are the same in every
frame, and 99.9% of the numbers are the same to the last bit (the two languages' maths libraries
round the last digit of a sine, a square root or an exponential differently):

    hall         frames       numbers    worst difference, in pixels
    cub          29,987   196,724,129    2.0e-11
    apprentice   29,634   190,416,489    2.5e-11
    hunter       30,056   217,409,001    6.5e-11
    berserker    30,008   211,507,693    1.0e-11
    lionheart    30,210   254,211,576    2.3e-11
    ashenKing    30,718   230,406,986    1.4e-12

Run with line coverage, these games go through every line of the engine but the Swift's own extras
(`isSound`, a scale given to `init`, the guards against nonsense, which `PuppetCoreTests` tries)
and one tie-break for two pieces on the very same spot:

    swift build -c debug --product PuppetCheck -Xswiftc -profile-generate -Xswiftc -profile-coverage-mapping --scratch-path /tmp/cov
    LLVM_PROFILE_FILE=/tmp/cov/check.profraw /tmp/cov/debug/PuppetCheck /scenes/out/golden
    llvm-profdata merge -o /tmp/cov/check.profdata /tmp/cov/check.profraw
    llvm-cov report /tmp/cov/debug/PuppetCheck -instr-profile=/tmp/cov/check.profdata

## The app's own test, run here

`ChessGameKillerTests/PuppetCoreTests.swift` is the proof's twin for Xcode: one short game from
`puppet-golden-cub.json` (every item of every frame boiled down to one to three numbers), ten
small scenes for moves taken back (by the hands, in the air, six at once, with the hands not
allowed), a position the table already shows, the king laid down (over the edge, on the board,
carried to a clear square first, not at all after a draw), hands that hurry and the table with
life off, a whole game on every hall's kit, and what must always be true of the table. The fixture
is made on the kit that is packed in the app, so make it again whenever the Cub's kit is packed again:

    python3 tools/golden.py --engine <workshop>/puppet-engine4 --kit <repo>/ChessGameKiller/Broadcast/Puppet/Kits \
            --fixture <repo>/ChessGameKillerTests/puppet-golden-cub.json --fixture-only

It runs here as it is:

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
3. Make the golden set again with the new Python (`--engine`), and the fixture with it (`--kit`,
   on the kit as packed in the app).
4. Run `PuppetCheck` and `swift test` here until both pass.
