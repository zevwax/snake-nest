#!/usr/bin/env python3
"""Extracts the d6 roll frames of the resources drop into single sprites.

The drop ships the roll as `d6/rolling_anim.gif` (9 frames, 100 ms each) and the
game draws one PNG per frame, because DragonRuby cannot play a GIF. The frames
are written next to the GIF, as `roll_00.png` ... `roll_08.png`, with the colours
of the drop and no tint: the die of the drop is cyan, so the palette pass of the
game rotates it with the rest of the cyan sprites.

    python3 tools/d6_frames.py
"""
import os
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit('Pillow is required: pip install --break-system-packages pillow')

D6 = os.path.join(os.path.dirname(__file__), '..', 'mygame', 'sprites', 'nest', 'resources_13830', 'd6')
GIF = os.path.join(D6, 'rolling_anim.gif')


def main():
    with Image.open(GIF) as animation:
        frames = []
        for index in range(animation.n_frames):
            animation.seek(index)
            frames.append(animation.convert('RGBA').copy())
        size = animation.size
    for path in os.listdir(D6):
        if path.startswith('roll_') and path.endswith('.png'):
            os.remove(os.path.join(D6, path))
    for index, frame in enumerate(frames):
        frame.save(os.path.join(D6, 'roll_%02d.png' % index))
    print('d6: %d frames of %dx%d -> %s' % (len(frames), size[0], size[1], D6))


if __name__ == '__main__':
    main()
