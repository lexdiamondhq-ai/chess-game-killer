# The rival bench

Each rival has a way of his own at the board (`ChessGameKiller/Rivals/RivalCharacter.swift`): the
Cub grabs and checks, the Hunter hunts with his knights, the Berserker throws pawns at the king, the
Lionheart takes the middle and trades down. A style has to do two things: show on the board, and
leave the rival as strong as he was. This bench checks both. It plays a rival with his style against
the same rival without one, a few thousand times, and counts what each of them did.

    apt-get install -y stockfish            # the bench looks for /usr/games/stockfish
    python3 -m venv venv && venv/bin/pip install chess
    venv/bin/python rivalsim.py <style> [games] [workers]

`styles.py` holds every style that was tried, by name. `rivalsim.py` reads a move the way
`RivalStyle.swift` does (`features` there is `MoveTraits` here), and picks among the search's four
lines the way `RivalStyle.choose` does. Two thousand games take about six minutes on three workers.

## How a style works

A rival is a Stockfish search at a Skill Level and a depth. Below skill 20 the engine already weighs
four lines and picks one of them with some noise. Asking for the four lines (`MultiPV 4`) shows them
and changes nothing (1,200 games: 0.501 ± 0.029). The style then looks at the lines that score about
as well as the engine's own pick (`down` and `up`, in hundredths of a pawn) and plays the one the
rival likes best, when he likes it clearly more (`edge`). His skill may also change with the stage of
the game (opening, middle, end), which is how a style that costs a little is paid for.

## Results (2026-11-29)

Two thousand games each against the same rival without a style, from 24 common openings, colours
swapped. The share is the styled rival's score: 0.500 is the same strength, and ± 0.022 is two sigma.

| Rival | Style | Skill (opening / middle / end, plain) | Share | What shows, per 100 moves (styled against plain) |
| --- | --- | --- | --- | --- |
| Cub | `c5` | 4 / 4 / 1 (3) | 0.493 | captures 20.1 against 16.8, checks 11.7 against 7.9, queen out early 2.1 against 1.0 |
| Hunter | `h3` | 7 / 7 / 4 (6) | 0.508 | knight moves 14.6 against 10.4, pawn storms 3.3 against 6.7, castles 1.3 against 1.0 |
| Berserker | `b10` | 12 / 12 / 9 (10) | 0.484 | checks 12.5 against 8.1, pawn storms 9.6 against 5.7, moves next to the king 20.4 against 12.4, retreats 9.1 against 11.5 |
| Lionheart | `l2` | 13 / 13 / 16 (14) | 0.513 | centre pawns 6.5 against 5.2, retreats 9.4 against 12.7, castles 1.4 against 1.2 |

The Ashen King has no style: he plays the best move he finds.

## What was learned on the way

- A wide band costs strength fast. The Berserker with 60 hundredths either way scored 0.338.
- Extra room below, for one kind of move only (`leeway`), is how the Berserker gets his sacrifices.
- A step of skill is worth more to a weak rival than to a strong one: the Cub with his endgame at
  skill 2 scored 0.553, at skill 1 he scored 0.493. The Berserker with his endgame at skill 8
  scored 0.466, at 9 he scored 0.484, at 10 he scored 0.487.
- Six hundred games are not enough to settle a rival (± 0.041). The Cub and the Berserker both
  looked level at 600 and were not at 2,000.
- `RivalSoulTests` keeps the rivals in their order in every stage of the game, so a style may not
  lift one rival's skill past the next one's.
