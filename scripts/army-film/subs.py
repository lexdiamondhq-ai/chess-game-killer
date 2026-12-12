# Army film words, re-laid so every line fits inside an iPhone screen.
# The film is 1080x1920 shown aspect-fill on ~19.5:9 phones: only x 98..981 is seen.
# Lines are wrapped to MAXW px, centered on x=540, bottom-anchored, over the same scrim as cut2.
import sys, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
FONT = sys.argv[1]; OUT = sys.argv[2]
SIZE = 58; PITCH = 72; MAXW = 720; BOTTOM = 1730
IVORY = (245, 238, 222); GOLD = (210, 175, 110)
SUBS = [  # hand-broken lines, each at most MAXW wide
 ["Your sixteen pieces are your army.", "Each one remembers", "every game it plays."],
 ["Win with them and they earn XP.", "After each game, the piece", "that did the most is your", "Piece of the Match."],
 ["With enough XP,", "a piece earns a name.", "Then a battle scar.", "Then a gold name."],
 ["Every piece remembers.", "This is your army."],
]
f = ImageFont.truetype(FONT, SIZE)
def w(s): return f.getlength(s)
if len(sys.argv) > 3:  # calibrate
    print(w("After each game, the piece that did the most")); sys.exit()
def wrap(text):
    lines = []
    for sent in [s.strip() + ('.' if not s.strip().endswith('.') else '') for s in text.split('. ') if s.strip()]:
        words = sent.split(); cur = ''
        for wd in words:
            t = (cur + ' ' + wd).strip()
            if w(t) <= MAXW: cur = t
            else: lines.append(cur); cur = wd
        lines.append(cur)
    # balance: avoid a lone short last word by pulling one word down
    out = []
    for l in lines: out.append(l)
    return out
for i, s in enumerate(SUBS):
    lines = s; assert all(w(l) <= MAXW for l in lines), lines
    img = Image.new('RGBA', (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    top = BOTTOM - PITCH * len(lines)
    sh = Image.new('RGBA', img.size, (0, 0, 0, 0)); sd = ImageDraw.Draw(sh)
    for k, l in enumerate(lines):
        y = top + k * PITCH
        sd.text((540, y + 2), l, font=f, fill=(0, 0, 0, 150), anchor='ma')
        d.text((540, y), l, font=f, fill=IVORY + (255,), anchor='ma')
    sh = sh.filter(ImageFilter.GaussianBlur(4))
    dy = top - 40
    d.line([(505, dy), (575, dy)], fill=GOLD + (200,), width=2)
    out = Image.alpha_composite(sh, img); out.save(f'{OUT}/sub{i+1}.png')
    bb = out.getbbox(); print(i + 1, lines, 'x', bb[0], bb[2])
# scrim: 1.0 at 1170 -> 0.30 at 1700, flat after
a = np.zeros((1920, 1080, 4), np.uint8)
for y in range(1920):
    r = 1.0 if y < 1170 else max(0.30, 1.0 - 0.70 * (y - 1170) / 530)
    a[y, :, 3] = int(round((1 - r) * 255))
Image.fromarray(a).save(f'{OUT}/scrim.png')
