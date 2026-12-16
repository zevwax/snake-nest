# Active resource-backed cards; legacy card definitions remain solely to read
# existing saves safely and can be enabled when new art/rules are supplied.
module SnakeNestResourceCards
  ACTIVE_CARDS = ['mouse', 'hacker', 'snake', 'double', 'alpha', 'flyer', 'siren', 'glitch_hacker']
  RESOURCE_ART = ['mouse', 'hacker', 'snake', 'double', 'alpha', 'flyer', 'siren', 'glitch_hacker']
  # The MOUSE card ("rat" in the drop) is the eighth card of the 0085723 pack.
  CARD_ART_PACK = { 'mouse' => 'sprites/nest/resources_0085723/cards/mouse.png' }
  SIGIL_ICONS = { 'ALPHA' => '001', 'DIAGONAL' => '002', 'FLYING' => '003', 'GLITCH' => '004', 'SIREN' => '005', 'HACKER' => '006', 'NUTRITIOUS' => '007' }
  SIGIL_RULES = {
    'ALPHA' => 'Adjacent allies gain +1 attack.',
    'DIAGONAL' => 'Attacks adjacent opposing lanes.',
    'FLYING' => 'Attacks the opponent directly.',
    'GLITCH' => 'May be played left or right of the board.',
    'SIREN' => 'Forces a play opposite this card.',
    'HACKER' => 'Enter your email to repel the cyberattack.',
    'NUTRITIOUS' => 'Discard for 2 scales instead of 1.'
  }

  def resource_sigil_name(sigil)
    { 'DIAGONAL' => 'DOUBLET', 'FLYING' => 'DRAGON', 'NUTRITIOUS' => 'PREY' }[sigil] || sigil
  end

  def active_card?(id)
    ACTIVE_CARDS.include?(id)
  end

  def resource_card_art(primitives, id)
    if RESOURCE_ART.include?(id)
      path = CARD_ART_PACK[id] || "sprites/nest/resources_68567c3/cards/#{id}.png"
      primitives << { x: 9, y: 14, w: 26, h: 42, path: path, scale_quality_enum: 0 }
    else
      primitives << { x: 9, y: 17, w: 26, h: 36, path: card_art_path(id), source_x: 7, source_y: 10, source_w: 26, source_h: 36, scale_quality_enum: 0 }
    end
  end

  # Card and voucher names read bottom-to-top in the 6-pixel name plate.
  # Rotating a sub-rectangle of the WIP sheet at runtime made GPU renderers
  # sample the neighbouring atlas row, which showed up as a loose bar after the
  # last letter. dinowyde_vertical.png stores the same cells already rotated
  # (8x6 with 1px padding); drawing them axis-aligned reproduces the reference
  # card_example_en.png name column texel for texel.
  VERTICAL_FONT = 'sprites/nest/fonts/dinowyde_vertical.png'
  VERTICAL_FONT_H = 104
  VERTICAL_FONT_CYRILLIC_ROW = 7

  def vertical_glyph_source(char)
    b = char.to_s.bytes
    code = if b.length == 1
             b[0]
           elsif b.length == 2
             ((b[0] & 31) << 6) | (b[1] & 63)
           else
             -1
           end
    row = if code >= 32 && code <= 126
            (code / 16).to_i
          elsif code >= 0x400 && code <= 0x45f
            VERTICAL_FONT_CYRILLIC_ROW + ((code - 0x400) / 16).to_i
          end
    return nil unless row
    [(code % 16) * 10 + 1, VERTICAL_FONT_H - (row * 8 + 1) - 6]
  end

  def card_vertical_name(primitives, text, color = [0, 255, 255])
    chars = editor_chars(text.to_s)[0, 6].to_a
    return primitives if chars.empty?
    # The blueprint (resources_01ed866/card/card_content_containers_variant_1)
    # marks six five-pixel name slots in the plate at sprite y 18, 24, 30, 36,
    # 42 and 48. Names read bottom-to-top from the lowest slot, so every length
    # starts at y 18 and a sixth letter fills the top slot instead of pushing
    # the whole column one slot down.
    base = 18
    chars.each_with_index do |char, index|
      source = vertical_glyph_source(char) || vertical_glyph_source('?')
      primitives << { x: 0, y: base + index * 6, w: 8, h: 6, path: VERTICAL_FONT,
        source_x: source[0], source_y: source[1], source_w: 8, source_h: 6,
        r: color[0], g: color[1], b: color[2], scale_quality_enum: 0 }
    end
    primitives
  end

  def resource_tooltip_sigils(tip)
    entry = tip[:entry] || tip[:id]
    card_sigils(entry).reject { |sigil| sigil == 'BALLAST' }
  end

  TOOLTIP_GAP = 6

  # The tooltip plate of the drop (ui/tooltips/box_spritesheet.png, 19×31). It is
  # a nine-slice of 1-pixel art, so only the plain parts may stretch. The sheet
  # surrounds its empty margin (column 0, row 0, column 18, row 30) and keeps a
  # 1-pixel transparent gutter at columns 6 and 12 to mark where the middle may
  # stretch; the margin and the two gutters are not sampled at all, otherwise
  # hairlines of nothing would cut through the frame at every join. The head is
  # the outer frame plus the title box (rows 1–16, 32 screen pixels), the foot
  # the bottom of the body box and the outer frame (rows 25–29, 10 pixels), and
  # the rows between them are plain black fill. A sheet pixel is two screen
  # pixels, like every other sprite of the game.
  TOOLTIP_SHEET = 'sprites/nest/resources_c1f3ec3/ui/tooltips/box_spritesheet.png'
  TOOLTIP_SHEET_H = 31
  TOOLTIP_SCALE = 2
  TOOLTIP_PLATE_W = 430
  # The content container of the blueprint (box_content_containers.png) marks the
  # area the text lives in: columns 7-11 of the sheet, seven sheet pixels in from
  # the frame on both sides. A plate is exactly as large as the content that sits
  # in that area plus the container itself.
  TOOLTIP_PAD = 14
  TOOLTIP_MAX_W = TOOLTIP_PLATE_W
  TOOLTIP_MIN_W = 150
  TOOLTIP_GLYPH_W = 12
  # Head 32 + tail 12 + foot 10: the smallest plate still holds one line.
  TOOLTIP_MIN_H = 54
  # Columns 1–5 and 13–17 hold the frame, the title box and the body box; only
  # the plain 7–11 stretches. Bands are rows 1–16, 18–23 and 25–29, as
  # source_y counts from the bottom of the sheet.
  TOOLTIP_COLUMNS = [[1, 5], [7, 5], [13, 5]].freeze
  TOOLTIP_BANDS = [[14, 16], [7, 6], [1, 5]].freeze

  def tooltip_plate(x, top, width = TOOLTIP_PLATE_W, height = nil)
    height = [[height || TOOLTIP_MIN_H, TOOLTIP_MIN_H].max, 690].min
    s = TOOLTIP_SCALE
    caps = [TOOLTIP_COLUMNS[0][1] * s, TOOLTIP_COLUMNS[2][1] * s]
    head = TOOLTIP_BANDS[0][1] * s
    foot = TOOLTIP_BANDS[2][1] * s
    body = height - head - foot
    widths = [caps[0], width - caps[0] - caps[1], caps[1]]
    xs = [x, x + caps[0], x + width - caps[1]]
    ys = [top - head, top - head - body, top - height]
    heights = [head, body, foot]
    ys.each_with_index do |band_y, band|
      sy, sh = TOOLTIP_BANDS[band]
      next if heights[band] <= 0
      TOOLTIP_COLUMNS.each_with_index do |(sx, sw), column|
        next if widths[column] <= 0
        scene_primitives << { x: xs[column], y: band_y, w: widths[column], h: heights[band],
          path: TOOLTIP_SHEET, source_x: sx, source_y: sy, source_w: sw, source_h: sh,
          scale_quality_enum: 0 }
      end
    end
  end

  # A tooltip hangs off the object it belongs to: above the object while the
  # object sits in the lower half of the screen and below it in the upper half,
  # centred on the object along X, and pressed against the screen edge it would
  # otherwise cross. Returns the top of the plate, which is what the callers draw
  # downwards from.
  def tooltip_position(object_rect, width, height)
    x0, y0, w, h = object_rect
    centre_x = x0 + w / 2.0
    centre_y = y0 + h / 2.0
    x = (centre_x - width / 2.0).round
    x = 0 if x < 0
    x = Main::LOGICAL_W - width if x + width > Main::LOGICAL_W
    y = if centre_y < Main::LOGICAL_H / 2.0
          y0 + h + TOOLTIP_GAP + height
        else
          y0 - TOOLTIP_GAP
        end
    y = Main::LOGICAL_H - 8 if y > Main::LOGICAL_H - 8
    y = height + 8 if y - height < 8
    [x, y]
  end

  # A tooltip is one thing, card or map node: the plate with its 32-pixel head,
  # the title inside that head, and a body that starts right under the divider.
  # The body is a list of blocks - a text line, a run of wrapped lines, or a
  # sigil icon with its lines beside it - each 10 pixels apart, and the plate
  # ends six pixels under the last one. Nothing about a tooltip is specific to
  # what it describes.
  TOOLTIP_BODY_TOP = 32
  TOOLTIP_LINE = 26
  TOOLTIP_BLOCK_GAP = 10
  TOOLTIP_ICON = 38
  # The content container ends where the foot of the plate begins (10 pixels), and
  # the last line keeps two of those pixels free.
  TOOLTIP_TAIL = 12
  TOOLTIP_TEXT_H = 16

  def tooltip_block_height(block)
    ink = TOOLTIP_TEXT_H + ((block[:lines].length - 1) * TOOLTIP_LINE)
    block[:icon] ? [ink, TOOLTIP_ICON].max : ink
  end

  def tooltip_content_height(blocks)
    return TOOLTIP_BODY_TOP + TOOLTIP_TAIL if blocks.empty?
    body = blocks.inject(0) { |sum, block| sum + tooltip_block_height(block) + TOOLTIP_BLOCK_GAP }
    TOOLTIP_BODY_TOP + body - TOOLTIP_BLOCK_GAP + TOOLTIP_TAIL
  end

  # The title is centred in its own container: the glyph cell is sixteen pixels
  # tall, so it starts eight below the top of the plate and the ink of the title
  # box stays whole.
  def tooltip_title(x, top, title, width = TOOLTIP_MAX_W)
    label(x + (width / 2.0), top - 3, title, 17, [0, 255, 255], 1)
  end

  # Every line is centred in the container of the plate. A block that carries an
  # icon keeps its lines to the right of the icon, and a description that is a
  # list rather than a sentence is passed in left aligned.
  def tooltip_body(x, top, blocks, width = TOOLTIP_MAX_W, centred = true)
    at = TOOLTIP_BODY_TOP
    blocks.each do |block|
      height = tooltip_block_height(block)
      ink = TOOLTIP_TEXT_H + ((block[:lines].length - 1) * TOOLTIP_LINE)
      cell = at + ((height - ink) / 2).to_i
      text_x = x + TOOLTIP_PAD
      if block[:icon]
        scene_primitives << { x: x + TOOLTIP_PAD, y: top - at - TOOLTIP_ICON, w: TOOLTIP_ICON, h: TOOLTIP_ICON,
          path: block[:icon], scale_quality_enum: 0 }
        text_x = x + TOOLTIP_PAD + TOOLTIP_ICON + 8
      end
      block[:lines].each_with_index do |line, index|
        y = top - cell - (index * TOOLTIP_LINE) + 5
        if centred && !block[:icon]
          label(x + (width / 2.0), y, line, 13, [0, 190, 190], 1)
        else
          label(text_x, y, line, 13, [0, 190, 190])
        end
      end
      at += height + TOOLTIP_BLOCK_GAP
    end
  end

  # A line of the pixel font is twelve pixels wide per character, so the width of
  # the content is what decides the width of the plate.
  def tooltip_line_width(line)
    editor_chars(line.to_s).length * TOOLTIP_GLYPH_W
  end

  def tooltip_content_width(blocks)
    blocks.map do |block|
      widest = block[:lines].map { |line| tooltip_line_width(line) }.max || 0
      widest + (block[:icon] ? TOOLTIP_ICON + 8 : 0)
    end.max || 0
  end

  # The plate is as wide as the widest thing in its container plus the two
  # paddings of the container, and never wider than the container may stretch.
  def tooltip_width(title, blocks, max_w = TOOLTIP_MAX_W)
    widest = [tooltip_content_width(blocks), tooltip_line_width(translate(title.to_s))].max
    [[widest + (2 * TOOLTIP_PAD), TOOLTIP_MIN_W].max, max_w].min
  end

  # A block of prose wraps inside the widest container its plate may have; a
  # block with an icon first gives the icon its cut.
  def tooltip_wrap_block(block, max_w = TOOLTIP_MAX_W)
    return block unless block[:text]
    room = max_w - (2 * TOOLTIP_PAD) - (block[:icon] ? TOOLTIP_ICON + 8 : 0)
    block.merge(lines: wrap_text(translate(block[:text].to_s), 13 * Main::TEXT_SCALE, room))
  end

  def resource_tooltip_blocks(tip, sigils)
    blocks = []
    blocks << { lines: ['IMMORTAL - Cannot be lost on defeat.'] } if tip[:immortal]
    blocks << { lines: ['NO SIGILS'] } if sigils.empty?
    sigils.each do |sigil|
      text = SIGIL_RULES[sigil] || sigil
      icon = SIGIL_ICONS[sigil]
      block = { text: text }
      block[:icon] = "sprites/nest/resources_68567c3/sigils/#{icon}.png" if icon
      blocks << tooltip_wrap_block(block)
    end
    blocks
  end

  def resource_render_tooltip(tip)
    # Remember the plate so the pointer can travel into it without dropping the
    # tooltip (and the opposing card flip) on the way.
    @tip_id = tip[:id]
    @tip_key = tip[:key]
    @tip_mouse = [tip[:x], tip[:y]]
    blocks = resource_tooltip_blocks(tip, resource_tooltip_sigils(tip))
    title = Main::CARDS[tip[:id]][:name]
    width = tooltip_width(title, blocks)
    height = [[tooltip_content_height(blocks), TOOLTIP_MIN_H].max, 690].min
    if tip[:rect]
      x, y = tooltip_position(tip[:rect], width, height)
    else
      x = [[tip[:x] + 16, 0].max, [Main::LOGICAL_W - width - 10, 0].max].min
      y = [[tip[:y] + height, height + 10].max, 710].min
    end
    @tip_rect = [x, y - height, width, height]
    tooltip_plate(x, y, width, height)
    tooltip_title(x, y, title, width)
    # The card description is a list of sigils with their rules, so it keeps its
    # lines aligned to the left of the container.
    tooltip_body(x, y, blocks, width, false)
  end
end
