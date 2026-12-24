"""Each rival against the next one up, as the app plays them: is every step of the climb a step?

`rivalsim.py` compares a rival with his own plain self, so it can't see two neighbours who are
the same strength. This does: Stockfish at each rival's skill and depth
(`MatchController.Level`), his style on top (`RivalCharacter`), and an empty memory before every
move, as the app gives it to everyone below the Ashen King.

Run: python ladder.py [seconds per pair] [workers] [stockfish]
"""
import math
import multiprocessing as mp
import sys
import time

import chess
import chess.engine

import rivalsim

# Copied by hand from MatchController.Level (depth) and RivalCharacter.swift (the rest).
# Skill: opening, middle, end. `label` is the rating the app shows.
RIVALS = {
    "Apprentice": dict(label=600, depth=1, skill=(0, 0, 0), style=dict(
        weights={"retreat": 2.5, "approach": -1, "near_king": -1, "check": -1, "castle": -2},
        down=250, up=25, edge=0.3)),
    "Cub": dict(label=800, depth=3, skill=(2, 2, 1), style=dict(
        weights={"capture": 2.5, "check": 2.5, "queen": 1, "queen_early": 1.5, "castle": -1},
        down=50, up=25, leeway={"capture": 90}, edge=0.5)),
    "Hunter": dict(label=1200, depth=5, skill=(7, 7, 4), style=dict(
        weights={"knight": 2, "develops": 1, "castle": 2, "retreat": 0.5, "storm": -1.5, "sacrifice": -2,
                 "check": 0.5, "capture": 0.5, "approach": 0.5},
        down=25, up=25, edge=0.5)),
    "Berserker": dict(label=1600, depth=6, skill=(12, 12, 9), style=dict(
        weights={"check": 3, "storm": 2.5, "sacrifice": 3, "near_king": 1.5, "approach": 1, "capture": 1,
                 "advance": 0.3, "retreat": -2, "castle": -0.5},
        down=25, up=25, leeway={"sacrifice": 60}, edge=0.5)),
    "Lionheart": dict(label=2000, depth=7, skill=(13, 13, 16), style=dict(
        weights={"castle": 3, "develops": 1.5, "center_pawn": 2, "sacrifice": -4, "loosens_king": -2.5,
                 "queen_early": -1.5, "trade": 1.5, "retreat": -1.5, "storm": -1, "check": 0.2, "advance": 0.2},
        down=25, up=25, edge=0.5)),
}
STAGES = ("opening", "middle", "end")


class Rival:
    def __init__(self, name, stockfish):
        self.rival = RIVALS[name]
        self.engine = chess.engine.SimpleEngine.popen_uci(stockfish)
        self.engine.configure({"Threads": 1, "Hash": 16})

    def move(self, board):
        skill = self.rival["skill"][STAGES.index(rivalsim.phase(board))]
        self.engine.configure({"Skill Level": skill, "Clear Hash": None})
        search = self.engine.analysis(board, chess.engine.Limit(depth=self.rival["depth"]), multipv=4)
        best = search.wait()
        return rivalsim.choose(board, best.move, search.multipv, self.rival["style"])


def worker(args):
    lower, upper, seconds, seed, stockfish = args
    a, b = Rival(lower, stockfish), Rival(upper, stockfish)
    judge = chess.engine.SimpleEngine.popen_uci(stockfish)
    judge.configure({"Threads": 1, "Hash": 16})
    scores = []
    ends = time.time() + seconds
    opening = seed * 7
    # Two games from each opening, colours swapped.
    while time.time() < ends:
        scores.append(rivalsim.play_game(a, b, opening, judge)[0])
        scores.append(1 - rivalsim.play_game(b, a, opening, judge)[0])
        opening += 1
    for engine in (a.engine, b.engine, judge):
        engine.quit()
    return scores


def rating_gap(share):
    share = min(max(share, 0.005), 0.995)
    return 400 * math.log10(1 / share - 1)


def main(argv):
    seconds = float(argv[1]) if len(argv) > 1 else 60
    workers = int(argv[2]) if len(argv) > 2 else 3
    stockfish = argv[3] if len(argv) > 3 else rivalsim.STOCKFISH
    names = list(RIVALS)
    for lower, upper in zip(names, names[1:]):
        with mp.Pool(workers) as pool:
            parts = pool.map(worker, [(lower, upper, seconds, seed, stockfish) for seed in range(workers)])
        scores = [s for part in parts for s in part]
        n = len(scores)
        share = sum(scores) / n
        spread = math.sqrt(sum((s - share) ** 2 for s in scores) / n / n)
        low, high = rating_gap(share + 1.96 * spread), rating_gap(share - 1.96 * spread)
        labels = RIVALS[upper]["label"] - RIVALS[lower]["label"]
        print(f"{lower} against {upper}: {n} games, {lower} scores {share:.3f}, "
              f"{rating_gap(share):.0f} points apart ({low:.0f} to {high:.0f}), the labels say {labels}", flush=True)


if __name__ == "__main__":
    main(sys.argv)
