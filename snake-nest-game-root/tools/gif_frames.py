#!/usr/bin/env python3
"""Splits an animation GIF of the resources drop into single PNG frames.

DragonRuby cannot play a GIF, so every animated art of the drop is imported as
`00.png`, `01.png`, ... next to the GIF it came from, and the game picks the
frame by time. The colours and the alpha of each frame are copied as they are,
so the hue pass (tools/hue_variants) sees exactly the pixels the drop drew.

    python3 tools/gif_frames.py mygame/sprites/nest/screens/other/campfire/art.gif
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
    gif = sys.argv[1]
    target = os.path.dirname(os.path.abspath(gif))
    with Image.open(gif) as animation:
        frames = []
        for index in range(animation.n_frames):
            animation.seek(index)
            frames.append(animation.convert('RGBA').copy())
        size = animation.size
        delay = animation.info.get('duration')
    for name in os.listdir(target):
        if name.endswith('.png') and name[:-4].isdigit() and len(name) == 6:
            os.remove(os.path.join(target, name))
    for index, frame in enumerate(frames):
        frame.save(os.path.join(target, '%02d.png' % index))
    print('%s: %d frames of %dx%d, %s ms each' % (os.path.basename(target), len(frames), size[0], size[1], delay))


if __name__ == '__main__':
    main()
