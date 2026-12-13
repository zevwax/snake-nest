#!/usr/bin/env python3
"""Makes a white mask of every map symbol.

The map symbols of the drop are black silhouettes, and the drop colours a node
by the three swatches of screens/map/node/fg/color: dim, reachable and hover.
A sprite is tinted by multiplication, so black would stay black; a white copy of
the silhouette takes the colour instead. The runtime draws the colour through
the mask as an outline and the black art on top, which is exactly the look of
map_blueprint.png.

    python3 tools/map_nodes/build_masks.py
"""
import os

from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), '..', '..', 'mygame', 'sprites', 'nest',
                    'screens', 'map', 'node', 'fg', 'nodes')


def main():
    written = 0
    for name in sorted(os.listdir(ROOT)):
        art = os.path.join(ROOT, name, 'art.png')
        if not os.path.isfile(art):
            continue
        with Image.open(art) as image:
            source = image.convert('RGBA')
        mask = Image.new('RGBA', source.size, (255, 255, 255, 0))
        mask.putalpha(source.getchannel('A'))
        mask.save(os.path.join(ROOT, name, 'mask.png'), optimize=True)
        written += 1
    print('wrote %d masks' % written)


if __name__ == '__main__':
    main()
