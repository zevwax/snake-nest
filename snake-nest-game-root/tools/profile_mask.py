#!/usr/bin/env python3
"""Turns the flat picture of the drop into the white mask the game paints.

The profile picture of the resources drop is one colour, RGB(0, 85, 85), on
transparent: a sprite can only be tinted by multiplication, so it can never come
out brighter than 85. The game paints the silhouette instead - the alpha of the
picture in pure white - with the colour of the badge, exactly as every symbol of
the map is painted through its own mask.

    python3 tools/profile_mask.py mygame/sprites/nest/resources_e43c7cf/screens/main_menu/profile_picture.png

writes profile_picture_mask.png next to it (pass the output path to put it
somewhere else).
"""
import os
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit('Pillow is required: pip install --break-system-packages pillow')


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__.strip())
    source = sys.argv[1]
    target = sys.argv[2] if len(sys.argv) > 2 else os.path.splitext(source)[0] + '_mask.png'
    with Image.open(source) as picture:
        art = picture.convert('RGBA')
    mask = Image.new('RGBA', art.size, (255, 255, 255, 0))
    mask.putalpha(art.getchannel('A'))
    mask.save(target)
    print(f'{target}: {mask.width}x{mask.height}')


if __name__ == '__main__':
    main()
