# The living painting's engine, tried without Xcode

The sideways scenes are paintings that move: a rival and the player sit at a little table and move
the game's own pieces by hand; while they wait they breathe, blink, look about and take it to heart
when a piece is taken, and the animals around them stir. What moves, and where every corner of every
picture is at every moment, is worked out by `ChessGameKiller/Broadcast/Puppet/PuppetCore.swift`. That file is a port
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

    python3 tools/golden.py --engine <workshop>/puppet-engine7 [--hall DIR] --out out/golden-next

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

    idle     nobody plays for two minutes: the breath, the habits, the blinks, the wind, the animals
    alive    a rig with everything set that the acting and the animals can have (acts of its own, a
             share for each thing he does, wind, a hand at the face that goes with the head, an animal
             with every key and an answer to a taken piece), opened in the middle of a habit
             (`idleFrom`): takes on both sides, moves taken back while both still act, a jump, an
             ending, a draw

The Python must be the engine the Swift was ported from (`puppet-engine7`, 25 December 2026: the hands
go out, carry and come home in one sweep each, their fingers bend, a piece they pass comes in
front of the sleeve little by little, and the soft shadow round the knight's resting arm goes with the
arm). A set made with an earlier engine does not fit: its hands take other ways at other times.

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
folder (shut eyes and animals it only names: a kit may do without them). `--game NAME` runs one game,
`--tolerance X` sets how far apart two numbers may be (1e-6 unless given). It ends with `OK` and
exit code 0, or says where the first differences are and ends with 1.

On the six kits as they are packed in the app (25 December 2026), 36 games each:

    hall             frames    numbers compared   the same to the last bit   largest difference (px)
    the Cub          29,420         494,328,939                   99.97 %                   1.2e-12
    the Apprentice   29,108         206,278,017                   99.94 %                   1.1e-12
    the Hunter       29,524         364,583,084                   99.97 %                   1.1e-12
    the Berserker    29,493         316,440,955                   99.96 %                   1.1e-12
    Lionheart        29,686         313,257,657                   99.93 %                   1.1e-12
    the Ashen King   30,321         319,878,705                   99.93 %                   1.4e-12

Together 2.0 billion numbers, none further apart than 1.4e-12 of a pixel: what the two
machines' cosines round differently in the last digit.
Run with line coverage, these games go through every line of the engine but the Swift's own extras
(`isSound`, `playArea`, a scale given to `init`, the guards against nonsense, which `PuppetCoreTests` tries)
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
life off, a whole game on every hall's kit, and what must always be true of the table; and, on the
Cub's rig with a life of the test's own, that both blink, that an animal answers what the player
takes and nothing else, that a fire's light comes and goes and moves nothing, that the bull's hoof is
down when his kit says so, that acting gives way to a hand that goes out, that a taken piece is felt,
and that a rig that makes no sense is refused. The fixture
is made on the kit that is packed in the app, so make it again whenever the Cub's kit is packed again:

    python3 tools/golden.py --engine <workshop>/puppet-engine7 --kit <repo>/ChessGameKiller/Broadcast/Puppet/Kits \
            --fixture <repo>/ChessGameKillerTests/puppet-golden-cub.json --fixture-only

It runs here as it is:

    docker run --rm -v <repo>:/repo -w /repo/scripts/broadcast/puppet \
        -e PUPPET_TEST_FILES=/repo/ChessGameKiller/Broadcast/Puppet/Kits:/repo/ChessGameKillerTests \
        mirror.gcr.io/library/swift:6.1-noble swift test

(In Xcode the files come from the app and the tests' bundle; `PUPPET_TEST_FILES` is only for here.)

## Packing a hall's kit

    python3 tools/kit_pack.py <hall dir> <hall's name in the app> <repo>/ChessGameKiller/Broadcast/Puppet/Kits

writes `puppet-<hall>-rig.json`, `-pieces.json`, `-plate.jpg` and one PNG for every picture the
rig names (bodies, arms, hands, the 24 pieces, the shadow; and where the hall has its life, both
players' shut eyes `<side>-lids`, `mover-<name>` and `mover-<name>-lids`, and `light-<name>`, a wall
as it looks when the fire near it burns high), and prints every size and the total. A mover
without see-through parts is written as a JPEG when that is smaller. Pictures are not cropped or
shrunk: a mesh's corner (0, 0) is its picture's top-left pixel.
The cut-outs carry the painting's own colour under all their see-through pixels, which is a third of
their size; `--trim 4` blacks it out beyond 4 pixels from the painted part (nothing seen changes). It
is off unless asked for, except for the shut eyes and the movers, where it is always on. The six kits
in the app are packed with `--trim 4`: 317 files, 12.3 MB together, the Cub's the biggest (61 files,
2.60 MB) and the Apprentice's the smallest (47 files, 1.71 MB).

## A film of the real app

Run the workflow "iOS build and tests" by hand with `only` naming one or more of the films
(`LivingPaintingFilmTests/testTheCub`). A test Mac opens the app, lays the phone on its side and taps
a short game in; `film.sh` records the screen and prints the film into the job's log, between
`BEGIN-FILM` and `END-FILM`.

A test Mac is too slow to draw a hand in motion in time. So the game is played sixteen times slower
there (`-livingPaintingsPace 0.0625`, see `PuppetPace`) and the film is run as much faster. When a
picture comes late all the same, the scene waits for it (`PuppetClock`) and `film.sh` cuts the wait
out: a hand moves as evenly in the film as on a phone.

## When the engine changes

1. Change the Python first, and look at it (the workshop's preview films).
2. Port the change into `PuppetCore.swift`, in the Python's shape: same names, same order of
   arithmetic, the Python's stable sorts written out as explicit tie-breaks.
3. Make the golden set again with the new Python (`--engine`), and the fixture with it (`--kit`,
   on the kit as packed in the app).
4. Run `PuppetCheck` and `swift test` here until both pass.
