"""Packs what the app needs to draw the weather of the sideways scenes (BroadcastWeatherPainter).

    python pack.py <masters> [hall ...]

masters: one folder for each hall, named as in the app (ashenKing, cub, apprentice, hunter, berserker,
         lionheart), with the pictures it has:
           sky.png    the backdrop without what moves in it: the painted bolts, the rain, the dragons,
                      and in the Hunter's forest his horse's head with the bow and the arrows on its back
           extra.png  what else moves: the Berserker's banner, the King's dragons, the Lionheart's
                      gold banners, the Cub's lantern, the Apprentice's wall behind the smoke
           fires.png  the flames, cut out; for the Apprentice his stove's smoke, 105 pictures of
                      it, three to a cell: the red one, the green one and the blue one
           ours.png   how much of the painting is the weather's to draw, white all of it: 960 by 540, or
                      1920 by 1080 where a player leans away from what stands behind him (the King from
                      his throne, the Berserker from his spears)
           rest.png   the two players' shape as they sit in the still (320 by 180)
           reach.png  everywhere the two, their hands and their animals come while the game goes on
                      (320 by 180): nothing lands on the glass in front of that (BroadcastGlass)
         and common/bolts.png, the lightning (red the bolt, green the light close round it).
         They are kept in the project's files: landscape-code-scenes/weather/masters.

Writes weather-bolts.jpg, weather-<hall>-<sky|extra|fires>.jpg and weather-<hall>.shapes into
ChessGameKiller/Broadcast/Weather. What is in a .shapes file: BroadcastShapes.swift.
"""
import json, os, sys, zlib
import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '../../../ChessGameKiller/Broadcast/Weather')
HALLS = ('ashenKing', 'cub', 'apprentice', 'hunter', 'berserker', 'lionheart')
PLAYERS = (180, 320)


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


def pack(hall, masters):
    folder = f'{masters}/{hall}'
    masks, blocks, sizes = [], [], {}

    def mask(name, picture):
        block = deflate(picture.tobytes())
        masks.append({'name': name, 'width': picture.shape[1], 'height': picture.shape[0],
                      'at': sum(map(len, blocks)), 'bytes': [len(block)]})
        blocks.append(block)

    def gray(name):
        picture = cv2.imread(f'{folder}/{name}.png', cv2.IMREAD_GRAYSCALE)
        assert picture is not None, f'{folder}/{name}.png is missing'
        return picture

    rest, reach = gray('rest'), gray('reach')
    assert rest.shape == reach.shape == PLAYERS, hall
    mask('rest', rest)
    # Where they sit in the still, they are.
    mask('reach', np.maximum(rest, reach))
    mask('ours', gray('ours'))
    for part in ('sky', 'extra', 'fires'):
        if not os.path.exists(f'{folder}/{part}.png'):
            continue
        picture = cv2.imread(f'{folder}/{part}.png', cv2.IMREAD_UNCHANGED)
        if picture.ndim == 3 and picture.shape[2] == 4:
            mask(part, picture[..., 3])
            picture = spread(picture[..., :3], picture[..., 3])
        sizes[part] = jpeg(f'weather-{hall}-{part}', picture, 90 if part != 'extra' or picture.ndim == 3 else 86, sharp=part != 'sky')
    table = json.dumps({'masks': masks}, separators=(',', ':')).encode()
    with open(f'{OUT}/weather-{hall}.shapes', 'wb') as out:
        out.write(len(table).to_bytes(4, 'little') + table + b''.join(blocks))
    sizes['shapes'] = os.path.getsize(out.name)
    print(hall, {k: f'{v // 1024} KB' for k, v in sizes.items()})


if __name__ == '__main__':
    masters, only = sys.argv[1], sys.argv[2:]
    os.makedirs(OUT, exist_ok=True)
    print('bolts', jpeg('weather-bolts', cv2.imread(f'{masters}/common/bolts.png'), 92) // 1024, 'KB')
    for hall in only or HALLS:
        pack(hall, masters)
