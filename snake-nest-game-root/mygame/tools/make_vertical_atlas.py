"""Bake 90-degree rotated Dinowyde glyphs into a padded vertical-text atlas.

The card and voucher name columns draw one glyph per 6-pixel row. Rotating a
sub-rectangle of the WIP sheet at runtime made GPU renderers bleed the
neighbouring atlas row into the name column, which looked like a stray bar
after the last letter. Pre-rotating the cells removes that sampling edge and
keeps the name identical on every backend.
"""
from PIL import Image

SOURCE = 'mygame/sprites/nest/fonts/dinowyde_wip.png'
TARGET = 'mygame/sprites/nest/fonts/dinowyde_vertical.png'
CELL_W, CELL_H = 8, 6      # rotated cell
PITCH_X, PITCH_Y = 10, 8   # 1px transparent padding around each cell
CYRILLIC_ROW = 7           # first atlas row used by the Cyrillic block
ROWS = CYRILLIC_ROW + 6

source = Image.open(SOURCE).convert('RGBA')
atlas = Image.new('RGBA', (16 * PITCH_X, ROWS * PITCH_Y), (0, 0, 0, 0))


def paste(code, source_x, source_y, row):
    cell = source.crop((source_x, source_y, source_x + 6, source_y + 8))
    # Pillow's rotate(90) turns the cell counter-clockwise, which matches the
    # angle: 90 card names used before the atlas existed.
    atlas.paste(cell.rotate(90, expand=True), ((code % 16) * PITCH_X + 1, row * PITCH_Y + 1))


for code in range(32, 127):
    paste(code, (code % 16) * 6, (code // 16) * 8, code // 16)
for code in range(0x400, 0x460):
    paste(code, 96 + (code % 16) * 6, 120 + ((code - 0x400) // 16) * 8,
          CYRILLIC_ROW + (code - 0x400) // 16)

atlas.save(TARGET)
print('wrote', TARGET, atlas.size)
