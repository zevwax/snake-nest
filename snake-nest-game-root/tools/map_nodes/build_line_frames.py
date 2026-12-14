#!/usr/bin/env python3
"""Pads every route tile the way the drop's own small sprites are stored.

The map routes are 24x4 tiles of the drop. DragonRuby draws a 4 pixel tall
sprite as its missing-texture checkerboard (the red and white stripes seen in
the game), while the 3x3 snowflakes of the drop, which are palette PNGs of the
same tiny size, draw fine. Every tile is therefore stored as a palette PNG of
24x16 with the 4 pixel line centred in it: the sprite is eight times taller, the
visible dash keeps its size, and nothing is stretched.

    python3 tools/map_nodes/build_line_frames.py
"""
import os
from collections import Counter

from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), '..', '..', 'mygame', 'sprites', 'nest',
                    'screens', 'map', 'other', 'line')
WIDTH = 24
SOURCE_H = 4
PADDED_H = 16
OFFSET_Y = (PADDED_H - SOURCE_H) // 2


def palette_image(source):
    counts = Counter(px for px in source.getdata() if px[3] > 0)
    colour = counts.most_common(1)[0][0][:3] if counts else (0, 0, 0)
    image = Image.new('P', source.size)
    image.putpalette(list(colour) + [0, 0, 0] + [0, 0, 0] * 254)
    image.putdata([0 if px[3] > 0 else 1 for px in source.getdata()])
    return image


def main():
    written = 0
    for state in ('active', 'inactive'):
        for index in range(24):
            path = os.path.join(ROOT, state, '%02d.png' % index)
            with Image.open(path) as handle:
                frame = handle.convert('RGBA')
            padded = Image.new('RGBA', (WIDTH, PADDED_H), (0, 0, 0, 0))
            padded.paste(frame, (0, OFFSET_Y))
            image = palette_image(padded)
            try:
                image.save(path, transparency=1, optimize=True, bits=1)
            except TypeError:
                image.save(path, transparency=1, optimize=True)
            written += 1
    # The two animations of the drop stay next to their tiles.
    print('wrote %d route tiles of %dx%d' % (written, WIDTH, PADDED_H))


if __name__ == '__main__':
    main()
