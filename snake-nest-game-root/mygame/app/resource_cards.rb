# Active resource-backed cards; legacy card definitions remain solely to read
# existing saves safely and can be enabled when new art/rules are supplied.
module SnakeNestResourceCards
  ACTIVE_CARDS = ['mouse', 'hacker', 'snake', 'double', 'alpha', 'flyer', 'siren', 'glitch_hacker']
  RESOURCE_ART = ['mouse', 'hacker', 'snake', 'double', 'alpha', 'flyer', 'siren', 'glitch_hacker']
  # The MOUSE card ("rat" in the drop) is the eighth card of the 0085723 pack.
  CARD_ART_PACK = { 'mouse' => 'sprites/nest/resources_0085723/cards/mouse.png' }
  SIGIL_ICONS = { 'ALPHA' => '001', 'DIAGONAL' => '002', 'FLYING' => '003', 'GLITCH' => '004', 'SIREN' => '005', 'HACKER' => '006', 'NUTRITIOUS' => '007' }
  # One line per sigil, the words of the scenario document (descriptions.txt):
  # the Russian is the document verbatim, the English its direct translation.
  SIGIL_RULES = {
    'ALPHA' => 'Neighboring allies gain +1 damage.',
    'DIAGONAL' => 'Attacks diagonally.',
    'FLYING' => 'Attacks the opponent directly.',
    'GLITCH' => 'Can be played left or right of the table.',
    'SIREN' => 'Forces the opponent to play into the slot opposite.',
    'HACKER' => 'To repel a cyberattack, enter your email.',
    'NUTRITIOUS' => 'When discarded, it yields 2 scales instead of 1.',
    'POISON' => 'Damage to a card is lethal.',
    'ARMOR' => 'Reduces incoming damage by 1.',
    'WEAKEN' => 'The card opposite has 1 less damage.',
    'WOUNDS' => 'Damage equals the number of wounds taken.',
    'ALLIES' => 'Damage equals the number of allies, including itself.',
    'EMPTY' => 'Damage equals the number of your empty cells.'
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

  # The name is drawn into the card's own texture, and that texture is built
  # before the scene pass that recolours the screen, so the colour has to be
  # rotated here: without this the name kept the documented cyan while the
  # frame around it moved with the palette.
  def card_vertical_name(primitives, text, color = [0, 255, 255])
    color = hue_shift_color(color)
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

  # The plate of the drop is one box, 69x81 art pixels, cut into nine pieces with
  # a one pixel gap between them: columns 1-30, 32-36 and 38-67 and rows 1-41,
  # 43-48 and 50-79, counted from the top of the picture. Every piece is used as
  # the artist drew it - a corner never changes, a side is stretched with nearest
  # neighbour along its own side only, and the 5x6 centre is stretched both ways
  # until the whole of the content fits in the container underneath it. The box
  # itself is rows 1-79 of the sheet, so the pieces reassembled without a stretch
  # are its own 134x158 screen pixels at two screen pixels per art pixel.
  TOOLTIP_SHEET = 'sprites/nest/resources_c1f3ec3/ui/tooltips/box_spritesheet.png'
  TOOLTIP_SHEET_W = 69
  TOOLTIP_SHEET_H = 81
  TOOLTIP_SCALE = 2
  TOOLTIP_COLUMNS = [[1, 30], [32, 5], [38, 30]].freeze
  TOOLTIP_BANDS = [[39, 41], [32, 6], [1, 30]].freeze
  # The example of the drop ("тултип пример 1 символ") is the smallest tooltip:
  # one character in the title and one in the body. Its numbers, in screen pixels
  # under the top left corner of the plate, the sheet being drawn at two pixels
  # per art pixel, are the whole layout:
  #   plate        65 x 77 art pixels = 130 x 154 - the 67 x 79 of the sheet
  #                without its two one pixel cut columns and rows
  #   pink column  art columns 32-36 = x 60 .. width - 60: the caps of 30 art
  #                pixels never take part in a stretch
  #   pink title   art rows 18-23 = y 34 .. 46, one glyph row: the head band
  #                keeps its height, only its width grows
  #   pink body    art rows 43-48 = y 82 .. height - 60: the middle band is the
  #                only one that grows, so the content pushes the foot down
  #   cells        the frames drawn around those two: x 32 .. width - 32, the
  #                title's inside 32 .. 48, the body's 54 .. height - 32
  # In the example the one character of the title sits on rows 34-46 and the one
  # of the body on rows 82-94: the ink fills the pink area of both cells exactly,
  # and the plate is exactly that ink plus the caps, the head and the foot.
  TOOLTIP_INSET = TOOLTIP_COLUMNS[0][1] * TOOLTIP_SCALE
  TOOLTIP_PINK_TOP = TOOLTIP_BANDS[0][1] * TOOLTIP_SCALE
  TOOLTIP_PINK_BOTTOM = TOOLTIP_BANDS[2][1] * TOOLTIP_SCALE
  # The ink of a glyph row starts two pixels inside its sixteen pixel cell, which
  # is where the first and the last row of the body go.
  TOOLTIP_BODY_INK = TOOLTIP_PINK_TOP - 2
  TOOLTIP_TAIL = TOOLTIP_PINK_BOTTOM - 2
  TOOLTIP_TITLE_INK = 32
  TOOLTIP_TEXT_H = 16
  TOOLTIP_TITLE_BOTTOM = TOOLTIP_TITLE_INK - 5
  TOOLTIP_PLATE_W = 470
  # Prose keeps the column the tooltips have always been wrapped to, and a line
  # that does not fit it widens the plate (up to TOOLTIP_MAX_W) instead of
  # leaving the pink area.
  TOOLTIP_WRAP_W = TOOLTIP_PLATE_W
  TOOLTIP_MAX_W = 900
  TOOLTIP_MIN_W = TOOLTIP_SCALE * 65
  TOOLTIP_GLYPH_W = 12
  TOOLTIP_MIN_H = TOOLTIP_SCALE * 77

  def tooltip_plate(x, top, width = TOOLTIP_PLATE_W, height = nil)
    height = [height || TOOLTIP_MIN_H, TOOLTIP_MIN_H].max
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

  # A tooltip is one thing, card or map node: the plate, the title in its own
  # cell, and a body that starts in the cell under it. The body is a list of
  # blocks - a text line, a run of wrapped lines, or a sigil icon with its lines
  # beside it - each 10 pixels apart, and the plate ends far enough under the
  # last one for the foot of its container. Nothing about a tooltip is specific
  # to what it describes.
  TOOLTIP_LINE = 26
  TOOLTIP_BLOCK_GAP = 10
  TOOLTIP_ICON = 38

  def tooltip_block_height(block)
    ink = TOOLTIP_TEXT_H + ((block[:lines].length - 1) * TOOLTIP_LINE)
    block[:icon] ? [ink, TOOLTIP_ICON].max : ink
  end

  # The height of the body's content: its blocks, ten pixels apart.
  def tooltip_body_height(blocks)
    return 0 if blocks.empty?
    blocks.inject(0) { |sum, block| sum + tooltip_block_height(block) + TOOLTIP_BLOCK_GAP } -
      TOOLTIP_BLOCK_GAP
  end

  # The plate is as tall as the ink of the body plus the head over it and the foot
  # under it, and never shorter than the box the artist drew: the content is what
  # the pink band holds, and the band is what grows.
  def tooltip_content_height(blocks)
    tail = blocks.last && blocks.last[:icon] ? TOOLTIP_PINK_BOTTOM : TOOLTIP_TAIL
    [TOOLTIP_BODY_INK + tooltip_body_height(blocks) + tail, TOOLTIP_MIN_H].max
  end

  # The title is centred in its own cell of the plate, whose inside is exactly
  # one glyph tall.
  def tooltip_title(x, top, title, width = TOOLTIP_WRAP_W)
    label(x + (width / 2.0), top - TOOLTIP_TITLE_BOTTOM, title, 16, [0, 255, 255], 1)
  end

  # Every line is centred in the container of the plate. A block that carries an
  # icon keeps its lines to the right of the icon, and a description that is a
  # list rather than a sentence is passed in left aligned. A plate of a fixed
  # height drops the ink that would leave it instead of growing over the board it
  # explains, so a battle can keep one plate of one size for every tooltip.
  def tooltip_body(x, top, blocks, width = TOOLTIP_WRAP_W, centred = true, height = nil)
    at = TOOLTIP_BODY_INK
    blocks.each do |block|
      block_h = tooltip_block_height(block)
      ink = TOOLTIP_TEXT_H + ((block[:lines].length - 1) * TOOLTIP_LINE)
      text_x = x + TOOLTIP_INSET
      if block[:icon]
        next if height && at + TOOLTIP_ICON > height - TOOLTIP_TAIL
        scene_primitives << { x: text_x, y: top - at - TOOLTIP_ICON, w: TOOLTIP_ICON, h: TOOLTIP_ICON,
          path: block[:icon], scale_quality_enum: 0 }
        text_x += TOOLTIP_ICON + 8
      end
      # The ink of a line starts five pixels under the distance its label is
      # given, so a row is placed by the top of its own ink and never by the
      # size of the cell around it.
      ink_top = at + ((block_h - ink) / 2).to_i
      block[:lines].each_with_index do |line, index|
        next if height && ink_top + (index * TOOLTIP_LINE) + TOOLTIP_TEXT_H > height - TOOLTIP_TAIL
        y = top - ink_top - (index * TOOLTIP_LINE) + 5
        if centred && !block[:icon]
          label(x + (width / 2.0), y, line, 13, [0, 190, 190], 1)
        else
          label(text_x, y, line, 13, [0, 190, 190])
        end
      end
      at += block_h + TOOLTIP_BLOCK_GAP
    end
  end

  # A line of the pixel font is twelve pixels wide per character, so the width of
  # the content is what decides the width of the plate.
  def tooltip_line_width(line)
    editor_chars(line.to_s).length * TOOLTIP_GLYPH_W
  end

  # The glyph cells of a line are what the pink column of the drop holds, so the
  # plate is that plus the two caps: the widths come out one glyph cell wide,
  # never a stretched side, and the plate is never narrower than the box the
  # artist drew.
  def tooltip_content_width(blocks)
    blocks.map do |block|
      widest = block[:lines].map { |line| tooltip_line_width(line) }.max || 0
      widest + (block[:icon] ? TOOLTIP_ICON + 8 : 0)
    end.max || 0
  end

  def tooltip_width(title, blocks, max_w = TOOLTIP_MAX_W)
    widest = [tooltip_content_width(blocks), tooltip_line_width(translate(title.to_s))].max
    [[widest + (2 * TOOLTIP_INSET), TOOLTIP_MIN_W].max, max_w].min
  end

  # A line of stats stands on one row, and only a translation that would leave
  # the widest plate is wrapped; a plate of a known width, the battle plate,
  # wraps it to that width instead.
  def tooltip_line_block(line, max_w = TOOLTIP_MAX_W)
    room = max_w - (2 * TOOLTIP_INSET)
    return { lines: [line] } if tooltip_line_width(line) <= room
    { text: line, lines: wrap_text(line, 13 * Main::TEXT_SCALE, room) }
  end

  # A block of prose wraps inside the widest container its plate may have; a
  # block with an icon first gives the icon its cut.
  def tooltip_wrap_block(block, max_w = TOOLTIP_WRAP_W)
    return block unless block[:text]
    room = max_w - (2 * TOOLTIP_INSET) - (block[:icon] ? TOOLTIP_ICON + 8 : 0)
    block.merge(lines: wrap_text(translate(block[:text].to_s), 13 * Main::TEXT_SCALE, room))
  end

  # The three lines every card tooltip opens with, in the words the drop uses.
  # The card face shows the same numbers: the scales it costs, the wounds it
  # deals, and either a fixed health or the roll it is played with.
  TOOLTIP_WORDS = {
    'en' => { cost: 'Cost', power: 'Power', health: 'Health', deals: 'deals',
              rolled: 'rolled upon play', from: 'from', to: 'to',
              scale: ['scale', 'scales'], wound: ['wound', 'wounds'], die: ['die', 'dice'] },
    'ru' => { cost: 'Стоимость', power: 'Сила', health: 'Здоровье', deals: 'наносит',
              rolled: 'выпадает при розыгрыше', from: 'от', to: 'до',
              scale: ['пластина', 'пластины', 'пластин'], wound: ['рану', 'раны', 'ран'],
              die: ['кубик', 'кубика', 'кубиков'] }
  }.freeze

  def tooltip_words
    TOOLTIP_WORDS[@language == 'ru' ? 'ru' : 'en']
  end

  # One plate, two plates, five plates: Russian needs the third form for the
  # counts that end in 0, 5 to 9 and the teens, and a tooltip of a card that
  # costs nothing reads «0 пластин», not «0 пластины».
  def tooltip_count(count, forms)
    number = count.to_i
    tens = number % 100
    word = if tens >= 11 && tens <= 14
             forms[2] || forms[1]
           elsif number % 10 == 1
             forms[0]
           elsif number % 10 >= 2 && number % 10 <= 4
             forms[1]
           else
             forms[2] || forms[1]
           end
    "#{count} #{word}"
  end

  def tooltip_stat_lines(tip, data)
    words = tooltip_words
    entry = tip[:entry]
    cost = data[:cost].to_i
    wounds = data[:atk].to_i * ((entry && entry[:attack_multiplier]) || 1)
    power = data[:atk_label] ? translate(data[:atk_label]) : "#{words[:deals]} #{tooltip_count(wounds, words[:wound])}"
    dice = (entry && entry[:dice]) || 1
    health = if tip[:id] == 'mouse'
               '1'
             elsif dice > 1
               "#{words[:rolled]}, #{tooltip_count(dice, words[:die])} (#{words[:from]} #{dice} #{words[:to]} #{dice * 6})"
             else
               "#{words[:rolled]} (#{words[:from]} 1 #{words[:to]} 6)"
             end
    ["#{words[:cost]}: #{tooltip_count(cost, words[:scale])}",
     "#{words[:power]}: #{power}",
     "#{words[:health]}: #{health}"]
  end

  def resource_tooltip_blocks(tip, sigils, plate_width = nil)
    data = Main::CARDS[tip[:id]] || {}
    blocks = tooltip_stat_lines(tip, data).map do |line|
      plate_width ? tooltip_line_block(line, plate_width) : tooltip_line_block(line)
    end
    blocks << { lines: ['IMMORTAL - Cannot be lost on defeat.'] } if tip[:immortal]
    blocks << { lines: ['NO SIGILS'] } if sigils.empty?
    sigils.each do |sigil|
      text = SIGIL_RULES[sigil] || sigil
      icon = SIGIL_ICONS[sigil]
      block = { text: text }
      block[:icon] = "sprites/nest/resources_68567c3/sigils/#{icon}.png" if icon
      blocks << tooltip_wrap_block(block, plate_width || TOOLTIP_WRAP_W)
    end
    blocks
  end

  # A battle keeps one plate for every tooltip. It stands in the empty corner of
  # the table, always in the same place and always the same size, and it is drawn
  # empty while nothing is under the pointer: a plate that followed the cursor
  # would cover the board it is explaining. The plate keeps a padding of its own
  # on both sides: clear of the enemy hand on the left and of the screen edge on
  # the right, instead of running from one to the other.
  BATTLE_TOOLTIP_PAD = 16
  # The plate keeps the 16 inset on its right edge of the blueprint rect
  # [806, 196, 470, 308]; on the left it stands further in, clear of the TABLE
  # caption of the enemy row, whose ink ends at 824.
  BATTLE_TOOLTIP = [806 + 30, 196, 470 - 30 - BATTLE_TOOLTIP_PAD, 308].freeze

  def battle_tooltip_plate?
    @screen == :battle || @screen == :online_battle
  end

  # The empty plate of a battle, drawn under the content of any tooltip.
  def battle_tooltip_box
    return unless battle_tooltip_plate?
    x, y, w, h = BATTLE_TOOLTIP
    tooltip_plate(x, y + h, w, h)
  end

  # The line of a battle tooltip: the animated route line of the map joins the
  # middle of the hovered card to the middle of the plate, by the map's own
  # rules. The black conduit of the map runs under it from centre to centre;
  # the bright tiles repeat - never stretched - between the edge of the card
  # and the edge of the plate, folded upright like a route tile and turned
  # the twenty-four frames of the drop at a hundred milliseconds each. The
  # caller redraws the hovered card over the line and the plate closes over
  # it, so the card and its plate are the only things above the line.
  def battle_tooltip_link(tip, plate_x, plate_y, plate_w, plate_h)
    return unless tip[:rect]
    from = [tip[:rect][0] + tip[:rect][2] / 2.0, tip[:rect][1] + tip[:rect][3] / 2.0]
    to = [plate_x + plate_w / 2.0, plate_y + plate_h / 2.0]
    dx = to[0] - from[0]
    dy = to[1] - from[1]
    length = Math.sqrt((dx * dx) + (dy * dy))
    return if length <= 0
    ux = dx / length
    uy = dy / length
    start = [battle_link_reach(tip[:rect][2], tip[:rect][3], ux, uy), length / 2.0].min
    finish = [battle_link_reach(plate_w, plate_h, ux, uy), length / 2.0].min
    span = length - start - finish
    return if span <= 0
    # The black conduit runs directly under the dashes, from the edge of one
    # object to the edge of the other: neither the band nor the tiles ever
    # paint over the interiors of the two joined objects.
    map_conduit({ x: from[0] + (ux * start), y: from[1] + (uy * start) },
                { x: from[0] + (ux * (start + span)), y: from[1] + (uy * (start + span)) })
    path = "#{SnakeNestMapScreen::MAP_ART}other/line/active/#{map_route_frame}.png"
    tiles = (span / SnakeNestMapScreen::TILE_DRAW_W).floor
    if tiles < 1
      # Two neighbours close enough for less than one whole tile still earn
      # their single dash in the middle of the span, over the black conduit.
      map_line_tile(from[0] + (ux * (start + span / 2.0)), from[1] + (uy * (start + span / 2.0)), ux, uy, path)
    else
      tiles.times do |index|
        distance = start + ((index + 0.5) * SnakeNestMapScreen::TILE_DRAW_W)
        map_line_tile(from[0] + (ux * distance), from[1] + (uy * distance), ux, uy, path)
      end
    end
  end

  # How far a rectangle reaches from its centre towards a direction: the
  # rectangle of the card, or of the plate, as the map measures a symbol.
  def battle_link_reach(w, h, ux, uy)
    [(w / 2.0) / ux.abs, (h / 2.0) / uy.abs].min
  end

  def resource_render_tooltip(tip)
    # Remember the plate so the pointer can travel into it without dropping the
    # tooltip (and the opposing card flip) on the way.
    @tip_id = tip[:id]
    @tip_key = tip[:key]
    @tip_mouse = [tip[:x], tip[:y]]
    battle = battle_tooltip_plate?
    blocks = resource_tooltip_blocks(tip, resource_tooltip_sigils(tip), battle ? BATTLE_TOOLTIP[2] : nil)
    title = Main::CARDS[tip[:id]][:name]
    width = tooltip_width(title, blocks)
    height = tooltip_content_height(blocks)
    if battle
      bx, by, bw, bh = BATTLE_TOOLTIP
      x = bx
      y = by + bh
      width = bw
      height = bh
    elsif tip[:rect]
      x, y = tooltip_position(tip[:rect], width, height)
    else
      x = [[tip[:x] + 16, 0].max, [Main::LOGICAL_W - width - 10, 0].max].min
      y = [[tip[:y] + height, height + 10].max, 710].min
    end
    @tip_rect = [x, y - height, width, height]
    if battle
      # The hovered card is joined to the middle of the plate by the map
      # line; the card is drawn again over the line, and the plate below
      # closes over both, so they alone stand above it.
      battle_tooltip_link(tip, x, y - height, width, height)
      (tip[:prims] || []).each { |prim| scene_primitives << prim }
    end
    tooltip_plate(x, y, width, height)
    tooltip_title(x, y, title, width)
    # The card description is a list of sigils with their rules, so it keeps its
    # lines aligned to the left of the container.
    tooltip_body(x, y, blocks, width, false, height)
  end
end
