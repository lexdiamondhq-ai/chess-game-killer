# The game board's Floating Cut-outs, drawn bolder (Alex's pick C, 2026-12-07): each picture from
# cutouts.js with a thicker edge round the whole shape, dark ink round White and gold round Black,
# so the pieces stand out on the busy marble. The small still boards keep the thin pictures.
#
# Usage: python3 bolder.py <Cutouts dir, such as ChessGameKiller/Assets.xcassets/Cutouts>
import json, os, sys
from PIL import Image, ImageFilter

CUTOUTS = sys.argv[1]
EDGE = 9  # px at 512: about a fiftieth of the picture
INK = {'w': (0x2A, 0x1F, 0x16), 'b': (0xE2, 0xB8, 0x5E)}

for color in 'wb':
    for kind in 'KQRBNP':
        name = f'cutout-{color}{kind}'
        shape = Image.open(os.path.join(CUTOUTS, f'{name}.imageset', f'{name}.png')).convert('RGBA')
        grown = shape.getchannel('A').filter(ImageFilter.MaxFilter(EDGE * 2 + 1)).filter(ImageFilter.GaussianBlur(1))
        bold = Image.new('RGBA', shape.size, INK[color] + (0,))
        bold.putalpha(grown)
        bold.alpha_composite(shape)
        out = f'cutout-bold-{color}{kind}'
        folder = os.path.join(CUTOUTS, f'{out}.imageset')
        os.makedirs(folder, exist_ok=True)
        bold.save(os.path.join(folder, f'{out}.png'), optimize=True)
        with open(os.path.join(folder, 'Contents.json'), 'w') as f:
            json.dump({'images': [{'filename': f'{out}.png', 'idiom': 'universal'}],
                       'info': {'author': 'xcode', 'version': 1}}, f, indent=2)
            f.write('\n')
