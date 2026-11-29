from rivalsim import style

# ----- The Berserker: charges in, then slips when it counts -----
BERSERK = {"check": 3, "storm": 2.5, "sacrifice": 3, "near_king": 1.5, "approach": 1, "capture": 1,
           "advance": 0.3, "retreat": -2, "castle": -0.5}

# b1: a same-sized band both ways, with more room below for the moves he lives for.
style("b1", level="berserker", weights=BERSERK, down=25, up=25,
      leeway={"check": 30, "sacrifice": 80, "storm": 30}, edge=0.5)
# b2: no extra room: only moves about as good as his own choice.
style("b2", level="berserker", weights=BERSERK, down=25, up=25, edge=0.5)
# b3: a wide band.
style("b3", level="berserker", weights=BERSERK, down=60, up=60,
      leeway={"check": 40, "sacrifice": 120, "storm": 40}, edge=0.5)
# b4: b1 with a weaker endgame and a stronger middlegame.
style("b4", level="berserker", weights=BERSERK, down=25, up=25,
      leeway={"check": 30, "sacrifice": 80, "storm": 30}, edge=0.5,
      skill={"opening": 11, "middle": 11, "end": 7})
# phases alone, no re-pick, to see what the stages do on their own.
style("b-phases", level="berserker", weights={"capture": 0}, down=0, up=0,
      skill={"opening": 11, "middle": 11, "end": 7})

# The plain rival again, counted the same way as a styled one (no move is ever swapped).
for _level in ("cub", "hunter", "berserker", "lionheart"):
    style("count-" + _level, level=_level, weights={"capture": 0}, down=0, up=0)

# ----- What a step of skill is worth at this depth (no move is ever swapped) -----
for _s in (7, 8, 9, 11, 12, 13):
    style("s%d" % _s, level="berserker", weights={"capture": 0}, down=0, up=0,
          skill={"opening": _s, "middle": _s, "end": _s})

# b5: the free band, room below for a sacrifice only, paid for by a sharper middlegame and a softer endgame.
style("b5", level="berserker", weights=BERSERK, down=25, up=25, leeway={"sacrifice": 60}, edge=0.5,
      skill={"opening": 12, "middle": 12, "end": 8})
# b6: b1's room, with a sharper opening and middlegame.
style("b6", level="berserker", weights=BERSERK, down=25, up=25,
      leeway={"check": 30, "sacrifice": 80, "storm": 30}, edge=0.5,
      skill={"opening": 12, "middle": 12, "end": 9})

# ----- The Lionheart: rules by the hammer, and never yields a square -----
LION = {"castle": 3, "develops": 1.5, "center_pawn": 1.5, "sacrifice": -4, "loosens_king": -2,
        "queen_early": -1, "trade": 0.5, "check": 0.3}
style("l1", level="lionheart", weights=LION, down=25, up=25, edge=0.5)

# ----- The Hunter: knows the trail, then loses the scent -----
HUNT = {"knight": 1.5, "develops": 1, "castle": 1.5, "retreat": 0.5, "storm": -1, "sacrifice": -2,
        "check": 0.5, "capture": 0.5}
style("h1", level="hunter", weights=HUNT, down=25, up=25, edge=0.5)

# ----- The Cub: still learning the hunt -----
CUB = {"capture": 2.5, "check": 2.5, "queen": 1, "queen_early": 1.5, "castle": -1}
style("c1", level="cub", weights=CUB, down=25, up=25, edge=0.5)

# ===== Second round (2026-11-29): every rival, with the stage of the game he plays well or badly =====

# The Cub: grabs, checks, queen out early, forgets his king. Lost in an endgame.
style("c2", level="cub", weights=CUB, down=25, up=25, edge=0.5, skill={"opening": 4, "middle": 4, "end": 2})
CUB3 = {"capture": 2.5, "check": 1.5, "queen": 1, "queen_early": 1.5, "castle": -1}
style("c3", level="cub", weights=CUB3, down=25, up=25, edge=0.5, skill={"opening": 4, "middle": 4, "end": 2})
style("c4", level="cub", weights=CUB, down=15, up=15, edge=0.5, skill={"opening": 4, "middle": 4, "end": 3})

# The Hunter: knights, king tucked away, patient; loses the trail late.
style("h2", level="hunter", weights=HUNT, down=25, up=25, edge=0.5, skill={"opening": 7, "middle": 7, "end": 4})
HUNT3 = {"knight": 2, "develops": 1, "castle": 2, "retreat": 0.5, "storm": -1.5, "sacrifice": -2,
         "check": 0.5, "capture": 0.5, "approach": 0.5}
style("h3", level="hunter", weights=HUNT3, down=25, up=25, edge=0.5, skill={"opening": 7, "middle": 7, "end": 4})
style("h4", level="hunter", weights=HUNT3, down=25, up=25, edge=0.5,
      skill={"opening": 7, "middle": 8, "end": 6}, depth={"end": 4})

# The Berserker with a shallower endgame.
style("b7", level="berserker", weights=BERSERK, down=25, up=25, leeway={"sacrifice": 60}, edge=0.5,
      skill={"opening": 12, "middle": 10, "end": 10}, depth={"middle": 6, "end": 4})
style("b8", level="berserker", weights=BERSERK, down=25, up=25, leeway={"sacrifice": 60}, edge=0.5,
      skill={"opening": 12, "middle": 13, "end": 8}, depth={"end": 4})

# The Lionheart: the middle, his king safe, never a piece given, trades down and squeezes.
LION2 = {"castle": 3, "develops": 1.5, "center_pawn": 2, "sacrifice": -4, "loosens_king": -2.5,
         "queen_early": -1.5, "trade": 1.5, "retreat": -1.5, "storm": -1, "check": 0.2, "advance": 0.2}
style("l2", level="lionheart", weights=LION2, down=25, up=25, edge=0.5, skill={"opening": 13, "middle": 13, "end": 16})
style("l3", level="lionheart", weights=LION2, down=35, up=35, edge=0.5, skill={"opening": 13, "middle": 13, "end": 16})
style("l4", level="lionheart", weights=LION2, down=25, up=25, edge=0.5,
      skill={"opening": 13, "middle": 13, "end": 14}, depth={"end": 6})

# ===== Third round (2026-11-29): over 2,000 games the Cub's c2 came out a little strong (0.553),
# so two softer ones: an even weaker endgame, or his own opening. =====
style("c5", level="cub", weights=CUB, down=25, up=25, edge=0.5, skill={"opening": 4, "middle": 4, "end": 1})
style("c6", level="cub", weights=CUB, down=25, up=25, edge=0.5, skill={"opening": 3, "middle": 4, "end": 2})

# Over 2,000 games the Berserker's b5 came out a little soft (0.466), so his endgame closer to his own.
style("b9", level="berserker", weights=BERSERK, down=25, up=25, leeway={"sacrifice": 60}, edge=0.5,
      skill={"opening": 12, "middle": 12, "end": 10})
style("b10", level="berserker", weights=BERSERK, down=25, up=25, leeway={"sacrifice": 60}, edge=0.5,
      skill={"opening": 12, "middle": 12, "end": 9})
