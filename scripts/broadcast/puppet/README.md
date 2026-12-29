# The living painting's engine, tried without Xcode

The sideways scenes are paintings that move: a rival and the player sit at a little table and move
the game's own pieces by hand; while they wait they breathe, blink, look about and take it to heart
when a piece is taken, and the animals around them stir. When the game is over the loser lays his king
down, and both show what they feel, in little films cut out along their edges. What moves, and where every
corner of every picture is at every moment, is worked out by `PuppetCore.swift`, `PuppetArm.swift`,
`PuppetPortrait.swift` and `PuppetFeelings.swift` in `ChessGameKiller/Broadcast/Puppet`. They are a port of
the workshop's Python engine (`puppet/core.py`), where the look is made and judged.

This folder proves that the two are the same engine. Nothing here is a copy: the package compiles
the app's own files through links.

    Sources/PuppetCheck/PuppetCore.swift      -> ChessGameKiller/Broadcast/Puppet/PuppetCore.swift
                       /PuppetArm.swift       -> the arms: every corner of one piece from shoulder to wrist
                       /PuppetPortrait.swift  -> a player at one moment: which pictures he is seen in
                       /PuppetFeelings.swift  -> a player whose game is over: his little film, and how he gets into it
    Sources/PuppetCheck/main.swift            the checker
    Sources/ChessGameKiller/                  -> the same four files, under the app's module name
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
    endrim, endrim2    a pawn before the king on his own last row: there is no room for him to lie on the
                       board there, so he is carried to the next square first
    endfar, endfar2    a king on the far row, the same way
    endedge, endedge2  a board with no room for him anywhere: only then does he go down over his edge
    endshut, endnone   a king shut in on both sides (carried to where he has room); a table with no such king
    feelback, feelback2   the position is put back at nine moments of what each of the two feels: just before his
                       film comes in, while it does, while he still glides into it, and long after it stands still
    endback  a move taken back after the king is laid down, and mate again
    odd      the rare ways through a position put back: a jump while a taken piece is in the hand; a
             takeback as a pawn becomes a rook in the hand; a jump in the middle of a hurried hand's
             fastest hop (it coasts on, held to 1500 px a second)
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

In every other game that ends, both are seen in their films too.

The Python must be the engine the Swift was ported from (`puppet-engine7`, 29 December 2026, 8.35). Its arms
are one piece from the shoulder to the wrist. One that turns over as it goes out is seen in a row of pictures
of that way, each giving way to the next, and its upper arm in a row of sleeves, by how far the elbow is bent.
The players lean in from the hips for what is far away. The body takes the whole of a step to go from what the one
place asks of it to what the next one does, and stays with an arm that begins to bend a little longer, so neither
it nor an elbow ever hops. One that shows the same side all the way (the knight's) changes its look near home part
by part, each between distances of its own, and his hand is a fist by his knee however fast it goes. The paws of
his wolf's pelt hang from their clasps, straight down however far he leans, and not stretched with his chest. A set made
with an earlier engine does not fit: its hands take other ways at other times, and its arms are cut otherwise.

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

On the six kits as they are packed for the app with 8.35 (29 December 2026), 40 games each:

    hall             frames    numbers compared   the same to the last bit   largest difference (px)
    the Cub          34,335     1,103,697,329                       94.61 %                   1.2e-12
    the Apprentice   34,050       935,847,754                       93.76 %                   1.0e-12
    the Hunter       34,313       754,453,835                       93.65 %                   2.3e-12
    the Berserker    34,388       554,883,606                       95.50 %                   9.7e-13
    Lionheart        34,438       409,504,487                       91.70 %                   1.4e-12
    the Ashen King   35,239     1,722,932,125                       88.54 %                   2.8e-12

Together 5.5 billion numbers, none further apart than 2.8e-12 of a pixel: what the two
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
`puppet-golden-cub.json` (every item of every frame boiled down to one to three numbers), eleven
small scenes for moves taken back (by the hands, in the air, six at once, with the hands not
allowed), a position the table already shows, the king laid down (on the board, carried to a
clear square first, over the edge of a full board, not at all after a draw), a taken piece that
is shoved aside and stands again, is never seen through while the other one comes, and comes out from
behind that one little by little, a castling rook that goes over its king, hands that hurry and the table
with life off, a whole game on every hall's kit, that no shoulder, elbow, wrist or hand jumps on its way
in any hall, near or far, that an arm goes from one picture of its way to the next without showing what
is behind it, that the knight's hand is a fist again before it touches his knee, and what must always be
true of the table; and, on the
Cub's rig with a life of the test's own, that both blink, that an animal answers what the player
takes and nothing else, that a fire's light comes and goes and moves nothing, that the bull's hoof is
down when his kit says so, that acting gives way to a hand that goes out, that a taken piece is felt,
and that a rig that makes no sense is refused; and of what they feel when it is over, that the loser is seen
in his film and the winner is glad, that nobody ever vanishes on his way into it or back to the table, and what
happens when a film is late or lost. The fixture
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

writes `puppet-<hall>-rig.json`, `-pieces.json`, `-plate.jpg` and one PNG for every picture the rig names:
bodies, hands, the 24 pieces and the shadow; for each player his arm as painted at rest (`-rest`) and the
painting itself round it (`-patch`); and, for an arm that turns over, the pictures of its way (`-turn20` and so
on), the reaching arm (`-reach`, its sleeve `-reachu`, its cuff), the sleeves for a bent elbow (`-bent...`, and
`-lit...` in the light the arm comes into) and the cloth over his shoulder (`-cover`, `-cover-home`). An arm that
does not turn over has its sleeve and its forearm a second time, as they look near home (`-armu-home`, `-arm-home`:
the fur that lies under his cuff there is not in that one). What stays
put when the body leans has a picture of its own (`-knee`, `-chin`, `-lap`). Where the hall has its life there are
both players' shut eyes `<side>-lids`, `mover-<name>` and `mover-<name>-lids`, and `light-<name>`, a wall as it
looks when the fire near it burns high, or water that catches its light: parts of it may move like any mover's, but it
hides nothing of the weather. It prints every size and the total. The rig is written as the app reads it
(`tools/kit_slim.py`): without the workshop's notes, weights to a thousandth. A mover without see-through parts is
written as a JPEG when that is smaller. Pictures are not cropped or shrunk: a mesh's corner (0, 0) is its picture's
top-left pixel. The cut-outs carry the painting's own colour under all their see-through pixels, which is a third
of their size; `--trim 4` blacks it out beyond 4 pixels from the painted part (nothing seen changes). It is off
unless asked for, except for the shut eyes and the movers, where it is always on. The six kits in the app are
packed with `--trim 4`: 531 files, 21.3 MB together, the Ashen King's the biggest (102 files, 4.9 MB), the
Hunter's the smallest (2.8 MB). The little films come on top: 24 files, 15.3 MB.

## What they feel: the little films

Each kit has four films, `puppet-<hall>-<player or rival>-<lost or won>.mp4`: HEVC, sixty pictures a second, about two
to three and a half seconds long. A picture has the player's colours in its upper half and, in its lower half, how solid
each of them is, in gray. The rig says where a film lies in the painting, how many pictures it has, at which height he
runs out into the painting (`join`), how each corner of its grid goes with his breath (`loose`), and how he gets from
where he sat into the film's first pictures (`start`), measured on the pictures themselves. `on` instead of `join`: it
shows his face alone, on so many cells of his body's grid. The knight's grin is one of those, in every hall.

When a film comes in, the puppet is seldom quite where he was painted: he breathes, he leans, he has just let go of his
king, and his head can be twenty pixels away. So the film begins where he is at that moment and gets to its own place
within 0.45 s, and the puppet beneath it goes the same way (`PuppetDrift`): both have one shape as long as one sees
both, and no head is there twice. That is not long: the film comes in over the puppet, which then goes, all in 0.15 s,
so a hand that sets off at once is not seen twice either.

The workshop cuts them out of the endings of the old sideways films (`clip.py` for all of a player, `face.py` for his
face), measures the way into them (`start.py`) and puts them into a hall (`feel_pack.py`); `kit_pack.py` takes them
along. In the app `PuppetFilm` reads them a few pictures ahead (`PuppetReel` says which), `PuppetProjector` sees to it
that they are there in time, and `PuppetShader` puts the two halves together.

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
2. Port the change into the four Swift files, in the Python's shape: same names, same order of
   arithmetic, the Python's stable sorts written out as explicit tie-breaks.
3. Make the golden set again with the new Python (`--engine`), and the fixture with it (`--kit`,
   on the kit as packed in the app).
4. Run `PuppetCheck` and `swift test` here until both pass.
