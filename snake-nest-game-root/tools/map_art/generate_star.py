#!/usr/bin/env python3
"""Draws the white star that the map nodes are built from.

The drop ships the node colours (screens/map/node/color) and the black node
symbols, but no star silhouette: the blueprint draws it. The star is white, so
the runtime tints it with the colour of the palette and rotates it per node;
white has no hue to rotate, so a single copy serves every palette.

    python3 tools/map_art/generate_star.py
"""
import os
import math
from PIL import Image, ImageDraw

SIZE = 128
OUTER = 62.0
INNER = 27.0
POINTS = 5
SUPERSAMPLE = 4


def star_points():
    points = []
    for i in range(POINTS * 2):
        radius = OUTER if i % 2 == 0 else INNER
        theta = -math.pi / 2 + math.pi * i / POINTS
        points.append((radius * math.cos(theta), radius * math.sin(theta)))
    return points


def main():
    big = Image.new('L', (SIZE * SUPERSAMPLE, SIZE * SUPERSAMPLE), 0)
    draw = ImageDraw.Draw(big)
    centre = SIZE * SUPERSAMPLE / 2.0
    draw.polygon([(centre + x * SUPERSAMPLE, centre + y * SUPERSAMPLE) for x, y in star_points()], fill=255)
    mask = big.resize((SIZE, SIZE), Image.LANCZOS)
    star = Image.new('RGBA', (SIZE, SIZE), (255, 255, 255, 0))
    star.putalpha(mask)
    target = os.path.join(os.path.dirname(__file__), '..', '..', 'mygame', 'sprites', 'nest', 'map', 'star.png')
    star.save(os.path.abspath(target), optimize=True)
    print('wrote', os.path.abspath(target))


if __name__ == '__main__':
    main()
