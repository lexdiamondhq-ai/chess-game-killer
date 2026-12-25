"""Traces the two players through every film of the sideways scenes, so that the weather can stay
behind them (BroadcastShapes). Run it again for a film that has changed, then pack.py.

    python trace.py <isnet-general-use.onnx> <masters> <traces> [film ...]

A film is named as in ChessGameKiller/Broadcast/Films, without "broadcast-": berserker-bull. Needs
ffmpeg, numpy, OpenCV and onnxruntime. The model is free (github.com/danielgatis/rembg, release
v0.0.0). The masters are in the project's files, rival-landscapes/weather, and so are the traces.
Those traces have been mended where the model lost a part of somebody for a moment, and the Hunter's
horse is left to us, without its painted breath, while it stands still. So trace a film again only if
it has changed, then look at its edge along the whole film (preview/rev there: outline.py, pops.py).

Writes <traces>/<film>.npz: k, the pictures it was traced at (whenever somebody has moved enough), n,
how many pictures the film has, and m, the shapes, 480 by 270. A shape is a soft ramp: half at the
player's edge, all of it 16 film pixels inside and nothing 16 pixels outside. So it can be small, be
drawn large and be blended from one picture to the next, and its edge stays sharp and moves along.
"""
import glob, os, subprocess, sys
import cv2
import numpy as np

FILMS = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../../ChessGameKiller/Broadcast/Films')
WIDE, HIGH = 1920, 1080
SMALL = (480, 270)

# Where the players are looked for: x, y, width, height.
LEFT, RIGHT = (0, 0, 960, 1080), (960, 0, 960, 1080)
CUB = (900, 0, 1020, 1080)
# Beside his master the model sometimes loses the Berserker's bull, and the Hunter's horse.
BULL = ((1240, 140, 680, 680), (1400, 140, 520, 620), (1360, 200, 560, 480))
HORSE = (1440, 100, 480, 560)
WHOLE_HORSE = ((1420, 60, 500, 860), (1300, 60, 620, 1020))
# Where the horse stands in the Hunter's forest as we draw it.
HORSE_AT_REST = [(1552, 480), (1580, 425), (1605, 380), (1625, 345), (1680, 300), (1737, 240), (1800, 215),
                 (1850, 300), (1880, 380), (1895, 450), (1885, 640), (1850, 935), (1800, 935), (1760, 800),
                 (1740, 935), (1690, 935), (1660, 840), (1620, 720), (1555, 590)]
# In these films the Hunter's camera stands still, so what differs from the still has moved.
CAMERA_STILL = ('near', 'far', 'strike', 'think', 'horse-shake', 'horse-stamp', 'horse-stomp',
                'knight-near', 'knight-far', 'knight-strike', 'knight-think')


class Film:
    def __init__(self, name):
        self.name = name
        self.path = f'{FILMS}/broadcast-{name}.mp4'
        first, _, self.part = name.partition('-')
        self.hall = 'ashenKing' if first in ('king', 'knight') else first
        self.knight = 'knight' in name
        # A rival's endings hold both players, except the King's, whose films hold nobody else.
        self.both = self.hall != 'ashenKing' and self.part in ('win', 'lose')
        self.boxes = [LEFT] if self.knight else [CUB if self.hall == 'cub' else RIGHT]
        if self.both:
            self.boxes = [LEFT] + self.boxes

    def pictures(self, only=None, size=(WIDE, HIGH)):
        """The film's pictures as the phone decodes them, all of them or only some."""
        pick = "select='" + '+'.join(f'eq(n\\,{n})' for n in only) + "'," if only else ''
        exact = 'in_color_matrix=bt709:in_range=tv:out_range=pc:flags=accurate_rnd+full_chroma_int+full_chroma_inp+bicubic'
        run = subprocess.run(['ffmpeg', '-v', 'error', '-i', self.path, '-vf', f'{pick}scale={exact}:w={size[0]}:h={size[1]}',
                              '-fps_mode', 'passthrough', '-pix_fmt', 'bgr24', '-f', 'rawvideo', '-'], stdout=subprocess.PIPE, check=True)
        return np.frombuffer(run.stdout, np.uint8).reshape(-1, size[1], size[0], 3)


def moments(film):
    """The pictures to trace: the first, the last, and whenever somebody has moved enough since."""
    gray = film.pictures(size=SMALL).astype(np.float32).mean(3)
    gray = np.stack([cv2.GaussianBlur(g, (0, 0), 2.2) for g in gray])
    def moved(a, b):
        change = np.abs(a - b)
        return cv2.resize(change, (change.shape[1] // 10, change.shape[0] // 10), interpolation=cv2.INTER_AREA).max()
    # Only the storms and the snow have open sky round the players: elsewhere fewer will do.
    gap, most, enough = (3, 30, 5) if film.hall in ('ashenKing', 'berserker', 'hunter') else (6, 36, 8)
    upper = gray[:, :170, 0 if film.knight or film.both else 225:240 if film.knight else 480]
    found = [0]
    for i in range(1, len(gray)):
        if i - found[-1] >= gap and (moved(upper[i], upper[found[-1]]) > enough or i - found[-1] >= most):
            found.append(i)
    found = sorted({*found, len(gray) - 1})
    if film.hall == 'hunter':       # his weather goes on down to the snow, past hands and hoofs
        lower = gray[:, 120:].copy()
        lower[:, 15:67, 215:276] = 0    # not the campfire
        lower = lower[:, :, :240] if film.knight else lower[:, :, 240:]
        for i in range(1, len(gray)):
            before = max(k for k in found if k <= i)
            if i - before >= 3 and moved(lower[i], lower[before]) > enough and min(abs(i - k) for k in found) >= 2:
                found = sorted([*found, i])
    return found, len(gray)


class Cutter:
    """Cuts people and animals out of a picture with the isnet model."""
    def __init__(self, model):
        import onnxruntime
        self.net = onnxruntime.InferenceSession(model, providers=['CPUExecutionProvider'])

    def cut(self, picture, boxes):
        """How sure the model is of somebody at each place, 0 to 1: the surest of a look into each box."""
        found = np.zeros((HIGH, WIDE), np.float32)
        for x, y, w, h in boxes:
            look = cv2.resize(picture[y:y + h, x:x + w], (1024, 1024), interpolation=cv2.INTER_AREA)[..., ::-1].astype(np.float32)
            look = look / max(look.max(), 1e-6) - 0.5
            sure = self.net.run(None, {self.net.get_inputs()[0].name: look.transpose(2, 0, 1)[None]})[0][0, 0]
            sure = cv2.resize(sure, (w, h), interpolation=cv2.INTER_CUBIC).clip(0, 1)
            found[y:y + h, x:x + w] = np.maximum(found[y:y + h, x:x + w], sure)
        return found


def ramp(shape, reach=16):
    inside = (shape > 0.5).astype(np.uint8)
    far = cv2.distanceTransform(inside, cv2.DIST_L2, 5) - cv2.distanceTransform(1 - inside, cv2.DIST_L2, 5)
    return (cv2.resize(np.clip(0.5 + far / (2 * reach), 0, 1).astype(np.float32), SMALL, interpolation=cv2.INTER_AREA) * 255).round().astype(np.uint8)


def differs(a, b):
    return cv2.GaussianBlur(np.abs(a.astype(np.float32) - b.astype(np.float32)).max(2), (0, 0), 1.6)


def trace(film, cutter, masters):
    keys, count = moments(film)
    shapes, horses = [], []
    for picture in film.pictures(only=keys):
        sure = cutter.cut(picture, film.boxes)
        if film.hall == 'hunter' and not film.knight:
            horse = cutter.cut(picture, [HORSE])
            horse[:, :1585] = 0      # left of there it is only its breath
            sure = np.maximum(sure, horse)
        if film.name == 'berserker-bull':
            bull = cutter.cut(picture, BULL)
            bull[:, :1440] = 0
            sure = np.maximum(sure, bull)
        shapes.append(ramp(sure))
        if film.hall == 'hunter' and film.both:
            # The horse steps aside in his endings, and our forest still has it where it stood.
            horse = (cutter.cut(picture, WHOLE_HORSE) > 0.3).astype(np.uint8)
            horse[:, :1400] = 0
            cv2.fillPoly(horse, [np.int32(HORSE_AT_REST)], 1)
            horses.append(ramp(cv2.morphologyEx(horse, cv2.MORPH_CLOSE, np.ones((17, 17), np.uint8))))
    shapes = mend(film, keys, np.stack(shapes), masters)
    return keys, count, np.maximum(shapes, np.stack(horses)) if horses else shapes


def mend(film, keys, shapes, masters):
    """What the model lost for a picture or two comes back, from the still and from the pictures next to it."""
    folder = f'{masters}/{film.hall}'
    still = cv2.imread(f"{FILMS}/broadcast-{'' if film.hall == 'ashenKing' else film.hall + '-'}plate.jpg")
    still = cv2.resize(still, SMALL, interpolation=cv2.INTER_AREA)
    rest = cv2.resize(cv2.imread(f'{folder}/rest.png', cv2.IMREAD_GRAYSCALE), SMALL, interpolation=cv2.INTER_LINEAR)
    pictures = film.pictures(only=keys, size=SMALL)
    x = np.arange(SMALL[0])
    side = np.ones((SMALL[1], SMALL[0]), bool)
    if not film.both:
        side[:] = x < 240 if film.knight else x >= (225 if film.hall == 'cub' else 240)
    small = np.ones((3, 3), np.uint8)
    same = lambda a, b: cv2.erode((differs(a, b) < 6).astype(np.uint8), small) > 0
    # Where the picture is the still's, the shape is the still's.
    resting = [same(p, still) & side for p in pictures]
    shapes = np.stack([np.where(r, rest, s) for r, s in zip(resting, shapes)])
    # Where the picture is its neighbor's, nobody has left.
    for order, last in ((range(1, len(keys)), -1), (range(len(keys) - 2, -1, -1), 1)):
        for i in order:
            shapes[i] = np.where(same(pictures[i], pictures[i + last]) & ~resting[i], np.maximum(shapes[i], shapes[i + last]), shapes[i])
    if film.hall == 'hunter' and film.part in CAMERA_STILL:
        # Whatever has moved, a leg, a lowered head, snow a hoof threw up, is the film's. Not the campfire.
        place = np.zeros(side.shape, bool)
        place[:, :215], place[:, 276:] = film.knight, not film.knight
        place[187:, :240] |= film.knight
        place[187:, 240:] |= not film.knight
        for i, picture in enumerate(pictures):
            new = ((differs(picture, still) > 9) & place).astype(np.uint8)
            new = cv2.morphologyEx(cv2.morphologyEx(new, cv2.MORPH_OPEN, small), cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
            shapes[i] = np.maximum(shapes[i], cv2.GaussianBlur(cv2.dilate(new, small) * 255, (0, 0), 1.4))
    if film.name == 'berserker-bull':       # thin gaps in the bull's back
        round_ = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))
        shapes[:, :, 355:] = np.stack([cv2.morphologyEx(s, cv2.MORPH_CLOSE, round_) for s in shapes])[:, :, 355:]
    return shapes


if __name__ == '__main__':
    model, masters, traces, only = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
    os.makedirs(traces, exist_ok=True)
    cutter = Cutter(model)
    for name in only or sorted(os.path.basename(f)[10:-4] for f in glob.glob(f'{FILMS}/broadcast-*.mp4')):
        film = Film(name)
        if film.part.split('-')[-1] in ('pawn', 'piece', 'queen'):
            continue        # the King's big moments, which hold the whole scene: no weather then
        keys, count, shapes = trace(film, cutter, masters)
        np.savez_compressed(f'{traces}/{name}.npz', k=np.array(keys), n=count, m=shapes)
        print(name, count, 'pictures, traced at', len(keys), flush=True)
