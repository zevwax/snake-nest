#!/usr/bin/env python3
"""Turns the in-game bitmap font into a TrueType file for the website.

The game draws every label from the glyph atlas sprites/nest/fonts/dinowyde_wip.png:
6x8 cells, ASCII 32..126 on the first rows and Cyrillic 0x400..0x45f further
down (see card_glyph_position). A browser cannot use that atlas, so this script
traces the same cells into square contours and writes a real TTF: the landing
page then shows exactly the letters of the game.

    python3 tools/site_font/build_dinowyde.py

Writes snake-nest-download-root/assets/Dinowyde.ttf (one pixel = 100 units,
upem 1000, advance 600).
"""
import os

from PIL import Image
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
ATLAS = os.path.join(ROOT, 'mygame', 'sprites', 'nest', 'fonts', 'dinowyde_wip.png')
TARGET = os.path.join(ROOT, '..', 'snake-nest-download-root', 'assets', 'Dinowyde.ttf')
CELL_W, CELL_H = 6, 8
UNIT = 100          # one atlas pixel in font units
UPEM = 1000
ADVANCE = CELL_W * UNIT


def cells():
    """Yields (codepoint, x, y) of every glyph the game can draw."""
    for code in range(32, 127):
        yield code, (code % 16) * CELL_W, (code // 16) * CELL_H
    for code in range(0x400, 0x460):
        if code < 0x400 + 0x40:
            yield code, 96 + ((code - 0x400) % 16) * CELL_W, 120 + ((code - 0x400) // 16) * CELL_H


def glyph_name(code):
    return 'space' if code == 32 else 'uni%04X' % code


def trace(bitmap, width, height):
    """One contour per horizontal run of lit pixels, so the outline stays short."""
    pen = TTGlyphPen(None)
    for row in range(height):
        column = 0
        while column < width:
            if not bitmap[column, row]:
                column += 1
                continue
            start = column
            while column < width and bitmap[column, row]:
                column += 1
            left = start * UNIT
            right = column * UNIT
            bottom = (height - 1 - row) * UNIT
            top = bottom + UNIT
            pen.moveTo((left, bottom))
            pen.lineTo((left, top))
            pen.lineTo((right, top))
            pen.lineTo((right, bottom))
            pen.closePath()
    return pen.glyph()


def main():
    with Image.open(ATLAS) as atlas:
        alpha = atlas.convert('LA').getchannel('A')
        width = atlas.size[0]
        glyphs, metrics = {}, {}
        glyphs['.notdef'] = trace({}, 0, 0)
        metrics['.notdef'] = (ADVANCE, 0)
        for code, x, y in cells():
            if x + CELL_W > width or y + CELL_H > atlas.size[1]:
                continue
            box = alpha.crop((x, y, x + CELL_W, y + CELL_H))
            pixels = box.load()
            bitmap = {(cx, cy): pixels[cx, cy] > 110 for cx in range(CELL_W) for cy in range(CELL_H)}
            name = glyph_name(code)
            glyphs[name] = trace(bitmap, CELL_W, CELL_H)
            metrics[name] = (ADVANCE, 0)
    order = ['.notdef'] + [name for name in glyphs if name != '.notdef']
    builder = FontBuilder(UPEM, isTTF=True)
    builder.setupGlyphOrder(order)
    builder.setupCharacterMap({code: glyph_name(code) for code, _x, _y in cells() if glyph_name(code) in glyphs})
    builder.setupGlyf(glyphs)
    builder.setupHorizontalMetrics(metrics)
    builder.setupHorizontalHeader(ascent=CELL_H * UNIT, descent=-(UPEM - CELL_H * UNIT))
    builder.setupNameTable({
        'familyName': 'Dinowyde',
        'styleName': 'Regular',
        'uniqueFontIdentifier': 'Dinowyde-Regular',
        'fullName': 'Dinowyde Regular',
        'psName': 'Dinowyde-Regular',
        'version': 'Version 1.0',
    })
    builder.setupOS2(sTypoAscender=CELL_H * UNIT, sTypoDescender=-(UPEM - CELL_H * UNIT), usWinAscent=CELL_H * UNIT,
                     usWinDescent=UPEM - CELL_H * UNIT)
    builder.setupPost()
    builder.save(TARGET)
    print('wrote %s with %d glyphs' % (os.path.abspath(TARGET), len(order)))


if __name__ == '__main__':
    main()
