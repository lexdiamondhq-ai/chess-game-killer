"""Packs what the app needs to draw the weather of the sideways scenes (BroadcastWeatherPainter).

    python pack.py <masters> <traces> [hall ...]

masters: one folder for each hall, named as in the app (ashenKing, cub, apprentice, hunter, berserker,
         lionheart), with the pictures it has:
           sky.png    the backdrop without what moves in it (the painted bolts, rain, dragons)
           sky-living.png  the same for a living painting (Broadcast/Puppet), where that has more to
                      leave out: the Hunter's horse tosses its head there, so its head, the bow and
                      the arrows on its back are not painted into the forest behind it
           extra.png  what else moves: the Berserker's banner, the King's dragons, the Lionheart's
                      gold banners, the Cub's lantern, the Apprentice's wall behind the smoke
           fires.png  the flames, cut out; for the Apprentice his stove's smoke, 105 pictures of
                      it, three to a cell: the red one, the green one and the blue one
           ours.png   how much of the picture is ours to draw, white all of it (960 by 540)
           ours-living.png  the same for a living painting (1920 by 1080), where a player leans away from
                      what stands behind him: the King from his throne, the Berserker from his spears
           rest.png   the players' shape at rest (320 by 180)
         and common/bolts.png, the lightning (red the bolt, green the light close round it).
         They are kept in the project's files: rival-landscapes/weather.
traces:  the players' shapes in every film, from trace.py (one .npz for each film).
         They are kept there too: rival-landscapes/weather/traces.

Writes weather-bolts.jpg, weather-<hall>-<sky|sky-living|extra|fires>.jpg, weather-<hall>-ours-living.png and
weather-<hall>.shapes into ChessGameKiller/Broadcast/Weather. What is in a .shapes file: BroadcastShapes.swift.
"""
import glob, json, os, sys, zlib
import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '../../../ChessGameKiller/Broadcast/Weather')
HALLS = {'ashenKing': ('king-', 'knight-'), 'cub': ('cub-',), 'apprentice': ('apprentice-',),
         'hunter': ('hunter-',), 'berserker': ('berserker-',), 'lionheart': ('lionheart-',)}
WIDTH, HEIGHT, LEVELS, TOGETHER = 320, 180, 32, 8
# The films a game ends with: they play once and hold (BroadcastClip.holds).
ENDINGS = ('win', 'lose')


def rows(hall):
    """How far down the shapes are kept: as far as the hall's weather reaches behind the players. In
    the Hunter's camp that is all the way, where hands and hoofs pass in front of it."""
    return HEIGHT if hall == 'hunter' else 100


def deflate(data):
    """Raw deflate, which is what iOS calls zlib."""
    packer = zlib.compressobj(9, zlib.DEFLATED, -15, 9)
    return packer.compress(data) + packer.flush()


def spread(color, alpha):
    """Carries a cut-out's color on past its edge, so that the JPEG has no hard edge to ring at."""
    full = alpha.astype(np.float32)[..., None] / 255
    levels = [(color.astype(np.float32) * full, full)]
    while min(levels[-1][0].shape[:2]) > 2:
        c, w = levels[-1]
        size = (max(1, c.shape[1] // 2), max(1, c.shape[0] // 2))
        levels.append((cv2.resize(c, size, interpolation=cv2.INTER_AREA),
                       cv2.resize(w, size, interpolation=cv2.INTER_AREA)[..., None]))
    c, w = levels[-1]
    out = c / np.maximum(w, 1e-4)
    for c, w in reversed(levels[:-1]):
        wide = cv2.resize(out, (c.shape[1], c.shape[0]), interpolation=cv2.INTER_LINEAR)
        out = c + wide * (1 - w)
    # Inside the cut-out nothing changes.
    return np.where(full > 0.98, color, np.clip(out, 0, 255).round()).astype(np.uint8)


def jpeg(name, picture, quality, sharp=True):
    sampling = cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444 if sharp else cv2.IMWRITE_JPEG_SAMPLING_FACTOR_420
    path = f'{OUT}/{name}.jpg'
    cv2.imwrite(path, picture, [cv2.IMWRITE_JPEG_QUALITY, quality, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, sampling,
                                cv2.IMWRITE_JPEG_OPTIMIZE, 1])
    return os.path.getsize(path)


def film(path, rows):
    """A film's shapes, small, in 32 steps. Eight go together in a block, each but the first as its
    difference from the one before. And the most of all its shapes, as the app reads a shape (0 to
    255): everywhere a player is at any time of the film."""
    trace = np.load(path)
    small = np.stack([cv2.resize(m, (WIDTH, HEIGHT), interpolation=cv2.INTER_AREA)[:rows] for m in trace['m']])
    steps = np.round(small.astype(np.float32) / 255 * (LEVELS - 1)).astype(np.uint8)
    blocks = []
    for i in range(0, len(steps), TOGETHER):
        change = steps[i:i + TOGETHER].copy()
        change[1:] -= steps[i:i + len(change) - 1]
        blocks.append(deflate(change.tobytes()))
    most = ((steps.max(axis=0).astype(np.uint16) * 255 + 15) // (LEVELS - 1)).astype(np.uint8)
    return [int(k) for k in trace['k']], int(trace['n']), blocks, most


def pack(hall, masters, traces):
    folder = f'{masters}/{hall}'
    contents, blocks, sizes = {'rows': rows(hall), 'films': [], 'masks': []}, [], {}
    at = 0

    def add(kind, entry, *new):
        nonlocal at
        contents[kind].append({**entry, 'at': at, 'bytes': [len(block) for block in new]})
        blocks.extend(new)
        at += sum(map(len, new))

    def mask(name, picture):
        add('masks', {'name': name, 'width': picture.shape[1], 'height': picture.shape[0]}, deflate(picture.tobytes()))

    mask('rest', cv2.imread(f'{folder}/rest.png', cv2.IMREAD_GRAYSCALE))
    mask('ours', cv2.imread(f'{folder}/ours.png', cv2.IMREAD_GRAYSCALE))
    for part in ('sky', 'sky-living', 'extra', 'fires'):
        if not os.path.exists(f'{folder}/{part}.png'):
            continue
        picture = cv2.imread(f'{folder}/{part}.png', cv2.IMREAD_UNCHANGED)
        if picture.ndim == 3 and picture.shape[2] == 4:
            mask(part, picture[..., 3])
            picture = spread(picture[..., :3], picture[..., 3])
        sizes[part] = jpeg(f'weather-{hall}-{part}', picture, 90 if part != 'extra' or picture.ndim == 3 else 86, sharp=not part.startswith('sky'))
    living = cv2.imread(f'{folder}/ours-living.png', cv2.IMREAD_GRAYSCALE) if os.path.exists(f'{folder}/ours-living.png') else None
    if living is not None:
        path = f'{OUT}/weather-{hall}-ours-living.png'
        cv2.imwrite(path, living, [cv2.IMWRITE_PNG_COMPRESSION, 9])
        sizes['ours-living'] = os.path.getsize(path)
    # Everywhere a player comes while the game goes on: where the two sit at rest, and wherever a
    # film has one of them but an ending, in which he rises or falls. What lands on the glass in
    # front of the scene (BroadcastGlass) keeps off all of it, so that nothing is wiped off a
    # moment after it landed because a head swung under it.
    reach = cv2.imread(f'{folder}/rest.png', cv2.IMREAD_GRAYSCALE)
    for path in sorted(sum((glob.glob(f'{traces}/{stem}*.npz') for stem in HALLS[hall]), [])):
        name = os.path.basename(path)[:-4]
        keys, frames, packed, most = film(path, rows(hall))
        add('films', {'name': name, 'frames': frames, 'keys': keys}, *packed)
        if name.split('-')[-1] not in ENDINGS:
            reach[:rows(hall)] = np.maximum(reach[:rows(hall)], most)
    # After the films, so that nothing before it moves.
    mask('reach', reach)
    table = json.dumps(contents, separators=(',', ':')).encode()
    with open(f'{OUT}/weather-{hall}.shapes', 'wb') as out:
        out.write(len(table).to_bytes(4, 'little') + table + b''.join(blocks))
    sizes['shapes'] = os.path.getsize(out.name)
    print(hall, len(contents['films']), 'films', {k: f'{v // 1024} KB' for k, v in sizes.items()})


if __name__ == '__main__':
    masters, traces, only = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(OUT, exist_ok=True)
    print('bolts', jpeg('weather-bolts', cv2.imread(f'{masters}/common/bolts.png'), 92) // 1024, 'KB')
    for hall in only or HALLS:
        pack(hall, masters, traces)
