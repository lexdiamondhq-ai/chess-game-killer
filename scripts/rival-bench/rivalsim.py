"""Self-play test bench for rival styles of play.

A rival's strength in the app is a Stockfish search at a Skill Level and a depth (see
MatchController.Level). A style re-picks among the search's four best moves, close in score
to the move the search itself chose. This bench plays a styled rival against the plain one at
the same level, to see that the style shows on the board and that the strength stays put.

Run: python rivalsim.py <style> [games] [workers]
"""
import json
import math
import multiprocessing as mp
import random
import sys
import time

import chess
import chess.engine

STOCKFISH = "/usr/games/stockfish"

LEVELS = {
    "cub": dict(skill=3, depth=5),
    "hunter": dict(skill=6, depth=5),
    "berserker": dict(skill=10, depth=5),
    "lionheart": dict(skill=14, depth=5),
}

VALUE = {chess.PAWN: 1, chess.KNIGHT: 3, chess.BISHOP: 3, chess.ROOK: 5, chess.QUEEN: 9, chess.KING: 0}

# Eight plies each: common openings, so games start from places people really reach.
OPENINGS = [
    "e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6",
    "e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6",
    "e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6",
    "e4 e5 Nf3 Nf6 Nxe5 d6 Nf3 Nxe4",
    "e4 e5 Nc3 Nf6 f4 d5 fxe5 Nxe4",
    "e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6",
    "e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 g6",
    "e4 c5 Nc3 Nc6 g3 g6 Bg2 Bg7",
    "e4 e6 d4 d5 Nc3 Nf6 Bg5 Be7",
    "e4 e6 d4 d5 e5 c5 c3 Nc6",
    "e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5",
    "e4 c6 d4 d5 e5 Bf5 Nf3 e6",
    "e4 d5 exd5 Qxd5 Nc3 Qa5 d4 Nf6",
    "e4 d6 d4 Nf6 Nc3 g6 Nf3 Bg7",
    "d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7",
    "d4 d5 c4 c6 Nf3 Nf6 Nc3 dxc4",
    "d4 d5 c4 dxc4 Nf3 Nf6 e3 e6",
    "d4 Nf6 c4 e6 Nc3 Bb4 e3 O-O",
    "d4 Nf6 c4 g6 Nc3 Bg7 e4 d6",
    "d4 Nf6 c4 e6 Nf3 b6 g3 Bb7",
    "d4 Nf6 Bf4 d5 e3 e6 Nf3 c5",
    "d4 d5 Nf3 Nf6 Bf4 e6 e3 Bd6",
    "c4 e5 Nc3 Nf6 Nf3 Nc6 g3 d5",
    "Nf3 d5 g3 Nf6 Bg2 e6 O-O Be7",
]


def opening_board(index):
    board = chess.Board()
    for san in OPENINGS[index % len(OPENINGS)].split():
        board.push_san(san)
    return board


def cp(score, turn):
    """A search score from the mover's side, in centipawns; mates are far out."""
    pov = score.pov(turn)
    if pov.is_mate():
        m = pov.mate()
        return (100000 - abs(m) * 100) * (1 if m > 0 else -1)
    return pov.score()


# ---------------------------------------------------------------------------------------------
# What a move is like. Everything here can be read off the position, the move, and the search's
# expected reply, so the app can work it out the same way.

def relative_rank(square, color):
    rank = chess.square_rank(square)
    return rank if color == chess.WHITE else 7 - rank


def king_distance(square, king):
    return max(abs(chess.square_file(square) - chess.square_file(king)),
               abs(chess.square_rank(square) - chess.square_rank(king)))


def features(board, move, pv):
    me = board.turn
    piece = board.piece_type_at(move.from_square)
    their_king = board.king(not me)
    my_king = board.king(me)
    f = {}
    capture = board.is_capture(move)
    taken = 0
    if capture:
        taken = 1 if board.is_en_passant(move) else VALUE[board.piece_type_at(move.to_square)]
    given = VALUE[piece]
    f["capture"] = capture
    f["taken"] = taken
    f["check"] = board.gives_check(move)
    f["castle"] = board.is_castling(move)
    f["pawn"] = piece == chess.PAWN
    f["knight"] = piece == chess.KNIGHT
    f["queen"] = piece == chess.QUEEN
    f["king"] = piece == chess.KING
    advance = relative_rank(move.to_square, me) - relative_rank(move.from_square, me)
    f["advance"] = advance
    f["retreat"] = piece not in (chess.PAWN, chess.KING) and advance < 0 and not capture
    before = king_distance(move.from_square, their_king)
    after = king_distance(move.to_square, their_king)
    f["approach"] = piece not in (chess.PAWN, chess.KING) and after < before
    f["near_king"] = piece != chess.KING and after <= 2
    # A pawn thrown at the enemy king: on his side of the board, and past its own half or on its way.
    f["storm"] = (piece == chess.PAWN and abs(chess.square_file(move.to_square) - chess.square_file(their_king)) <= 2
                  and relative_rank(move.to_square, me) >= 3 and relative_rank(their_king, not me) <= 1)
    # A pawn moved from in front of its own castled king.
    f["loosens_king"] = (piece == chess.PAWN and abs(chess.square_file(move.from_square) - chess.square_file(my_king)) <= 1
                         and relative_rank(my_king, me) == 0 and chess.square_file(my_king) not in (3, 4)
                         and relative_rank(move.from_square, me) == 1)
    f["center_pawn"] = (piece == chess.PAWN and chess.square_file(move.to_square) in (2, 3, 4, 5)
                        and relative_rank(move.to_square, me) in (3, 4))
    f["develops"] = (piece in (chess.KNIGHT, chess.BISHOP) and relative_rank(move.from_square, me) == 0
                     and board.fullmove_number <= 14)
    f["queen_early"] = piece == chess.QUEEN and board.fullmove_number <= 10
    # The search expects the piece to be taken where it lands.
    reply = pv[1] if len(pv) > 1 else None
    retaken = reply is not None and reply.to_square == move.to_square
    f["sacrifice"] = retaken and given - taken >= 2
    f["trade"] = capture and retaken and given == taken
    f["wins_material"] = capture and (not retaken) or (capture and taken > given)
    return f


# ---------------------------------------------------------------------------------------------
# Styles. `weights` say what the rival likes; `down` and `up` how far from the search's own
# choice (in centipawns, worse and better) a move may be and still be played; `leeway` gives
# some kinds of move more room below. `skill` may change with the stage of the game.

def phase(board):
    """'opening', 'middle' or 'end', from what is left on the board."""
    heavy = 0
    for color in (chess.WHITE, chess.BLACK):
        heavy += (len(board.pieces(chess.QUEEN, color)) * 9 + len(board.pieces(chess.ROOK, color)) * 5
                  + len(board.pieces(chess.BISHOP, color)) * 3 + len(board.pieces(chess.KNIGHT, color)) * 3)
    if heavy <= 26:
        return "end"
    return "opening" if board.fullmove_number <= 12 else "middle"


STYLES = {}


def style(name, **kw):
    STYLES[name] = kw


style("plain", level=None)

# Same search, MultiPV 4 asked for outright, no re-pick: should score 50% against plain.
style("echo", weights={}, down=0, up=0)


def describe(move_features, weights):
    """How much the rival likes a move: each thing it is, times how much he likes that."""
    total = 0.0
    for key, weight in weights.items():
        value = move_features.get(key, 0)
        if isinstance(value, bool):
            value = 1.0 if value else 0.0
        total += weight * float(value)
    return total


def choose(board, pick, lines, st, stats=None):
    """The styled rival's move: the best-liked of the search's moves near its own choice."""
    weights = st.get("weights") or {}
    if not weights or not lines:
        return pick
    turn = board.turn
    scored = []
    pick_score = None
    for line in lines:
        pv = line.get("pv") or []
        if not pv or "score" not in line:
            continue
        s = cp(line["score"], turn)
        scored.append((pv[0], s, pv))
        if pv[0] == pick:
            pick_score = s
    if pick_score is None:
        return pick
    down, up = st.get("down", 0), st.get("up", 0)
    leeway = st.get("leeway") or {}
    likes = {}
    for move, s, pv in scored:
        f = features(board, move, pv)
        like = describe(f, weights)
        likes[move] = (like, f, s)
    pick_like = likes[pick][0]
    # The best-liked move near his own choice; the search's order breaks a tie. It is played
    # only when he likes it clearly more than his own choice (by more than `edge`).
    top, top_like = None, None
    for move, (like, f, s) in likes.items():
        if move == pick:
            continue
        room = down + max([leeway[k] for k in leeway if f.get(k) is True] or [0])
        # Never walk into a lost game, or out of a won one, for style.
        if s < pick_score - room or s > pick_score + up:
            continue
        if st.get("floor") is not None and s < st["floor"] and s < pick_score:
            continue
        if top is None or like > top_like:
            top, top_like = move, like
    best = pick
    if top is not None and top_like > pick_like + st.get("edge", 0.0):
        best = top
    if stats is not None:
        stats["moves"] += 1
        if best != pick:
            stats["swaps"] += 1
            stats["swap_cp"] += likes[best][2] - pick_score
        f = likes[best][1]
        for k in ("capture", "check", "castle", "storm", "sacrifice", "trade", "retreat", "approach",
                  "near_king", "loosens_king", "center_pawn", "queen_early", "knight", "pawn"):
            if f.get(k) is True:
                stats[k] = stats.get(k, 0) + 1
    return best


def skill_for(board, st, level):
    base = LEVELS[level]["skill"]
    by_phase = st.get("skill")
    if not by_phase:
        return base
    return by_phase.get(phase(board), base)


def depth_for(board, st, level):
    """How far ahead he looks: his level's depth, unless the style changes it for a stage of the game."""
    base = LEVELS[level]["depth"]
    by_phase = st.get("depth")
    if not by_phase:
        return base
    return by_phase.get(phase(board), base)


# ---------------------------------------------------------------------------------------------

class Player:
    def __init__(self, level, style_name):
        self.level = level
        self.style_name = style_name
        self.st = STYLES[style_name]
        self.engine = chess.engine.SimpleEngine.popen_uci(STOCKFISH)
        self.engine.configure({"Threads": 1, "Hash": 16})
        self.skill = None
        self.stats = {"moves": 0, "swaps": 0, "swap_cp": 0}

    def set_skill(self, skill):
        if skill != self.skill:
            self.engine.configure({"Skill Level": skill})
            self.skill = skill

    def move(self, board):
        depth = LEVELS[self.level]["depth"] if self.style_name == "plain" else depth_for(board, self.st, self.level)
        limit = chess.engine.Limit(depth=depth)
        if self.style_name == "plain":
            self.set_skill(LEVELS[self.level]["skill"])
            result = self.engine.play(board, limit)
            self.count_plain(board, result.move)
            return result.move
        self.set_skill(skill_for(board, self.st, self.level))
        analysis = self.engine.analysis(board, limit, multipv=self.st.get("multipv", 4))
        best = analysis.wait()
        return choose(board, best.move, analysis.multipv, self.st, self.stats)

    def count_plain(self, board, move):
        f = features(board, move, [move])
        self.stats["moves"] += 1
        for k in ("capture", "check", "castle", "storm", "retreat", "approach", "near_king", "loosens_king",
                  "center_pawn", "queen_early", "knight", "pawn"):
            if f.get(k) is True:
                self.stats[k] = self.stats.get(k, 0) + 1

    def close(self):
        self.engine.quit()


def adjudicate(board, judge):
    info = judge.analyse(board, chess.engine.Limit(depth=12))
    s = cp(info["score"], chess.WHITE)
    if s >= 300:
        return 1.0
    if s <= -300:
        return 0.0
    return 0.5


def play_game(white, black, opening, judge, max_plies=260):
    board = opening_board(opening)
    plies = 0
    while not board.is_game_over(claim_draw=True) and plies < max_plies:
        mover = white if board.turn == chess.WHITE else black
        board.push(mover.move(board))
        plies += 1
    if board.is_game_over(claim_draw=True):
        result = board.result(claim_draw=True)
        score = {"1-0": 1.0, "0-1": 0.0}.get(result, 0.5)
    else:
        score = adjudicate(board, judge)
    return score, board.fullmove_number, phase(board)


def worker(args):
    level, style_name, games, seed, against = args
    random.seed(seed)
    styled = Player(level, style_name)
    plain = Player(level, against)
    judge = chess.engine.SimpleEngine.popen_uci(STOCKFISH)
    judge.configure({"Threads": 1, "Hash": 16})
    total = 0.0
    wins = draws = losses = 0
    lengths = []
    for g in range(games):
        opening = seed * 7 + g // 2
        if g % 2 == 0:
            s, n, _ = play_game(styled, plain, opening, judge)
        else:
            s, n, _ = play_game(plain, styled, opening, judge)
            s = 1 - s
        total += s
        wins += s == 1.0
        draws += s == 0.5
        losses += s == 0.0
        lengths.append(n)
    out = dict(score=total, games=games, wins=wins, draws=draws, losses=losses,
               styled=styled.stats, plain=plain.stats, lengths=lengths)
    styled.close()
    plain.close()
    judge.quit()
    return out


def run(level, style_name, games=120, workers=3, against="plain", quiet=False):
    per = games // workers
    started = time.time()
    with mp.Pool(workers) as pool:
        results = pool.map(worker, [(level, style_name, per, seed, against) for seed in range(workers)])
    n = sum(r["games"] for r in results)
    score = sum(r["score"] for r in results)
    wins = sum(r["wins"] for r in results)
    draws = sum(r["draws"] for r in results)
    losses = sum(r["losses"] for r in results)
    share = score / n
    # A rough two-sigma band on the share.
    sigma = math.sqrt(max(share * (1 - share), 0.01) / n)
    elo = -400 * math.log10(1 / min(max(share, 0.01), 0.99) - 1)

    def merged(key):
        stats = {}
        for r in results:
            for k, v in r[key].items():
                stats[k] = stats.get(k, 0) + v
        return stats

    styled, plain = merged("styled"), merged("plain")
    lengths = [x for r in results for x in r["lengths"]]
    summary = dict(level=level, style=style_name, against=against, games=n, share=round(share, 3),
                   plus_minus=round(2 * sigma, 3), elo=round(elo), wins=wins, draws=draws, losses=losses,
                   mean_moves=round(sum(lengths) / len(lengths), 1), seconds=round(time.time() - started))
    if not quiet:
        print(json.dumps(summary))

        def rates(stats):
            moves = max(stats.get("moves", 1), 1)
            return {k: round(100 * v / moves, 1) for k, v in sorted(stats.items()) if k not in ("moves", "swap_cp")}
        print("  styled per 100 moves:", rates(styled))
        print("  plain  per 100 moves:", rates(plain))
        if styled.get("swaps"):
            print("  mean cp given by a swap:", round(styled["swap_cp"] / styled["swaps"], 1))
    return summary, styled, plain


def main(argv):
    import styles  # noqa: F401  (fills STYLES)
    name = argv[1]
    games = int(argv[2]) if len(argv) > 2 else 120
    workers = int(argv[3]) if len(argv) > 3 else 3
    level = STYLES[name].get("level") or (argv[4] if len(argv) > 4 else "berserker")
    against = argv[5] if len(argv) > 5 else "plain"
    run(level, name, games, workers, against)


if __name__ == "__main__":
    # Run as the module itself, so the styles file fills the same table the bench reads.
    import rivalsim
    rivalsim.main(sys.argv)
