# Active resource-backed cards; legacy card definitions remain solely to read
# existing saves safely and can be enabled when new art/rules are supplied.
module SnakeNestResourceCards
  ACTIVE_CARDS = ['mouse', 'hacker', 'snake', 'double', 'alpha', 'flyer', 'siren', 'glitch_hacker']
  RESOURCE_ART = ['hacker', 'snake', 'double', 'alpha', 'flyer', 'siren', 'glitch_hacker']
  SIGIL_ICONS = { 'ALPHA' => '001', 'DIAGONAL' => '002', 'FLYING' => '003', 'GLITCH' => '004', 'SIREN' => '005', 'HACKER' => '006', 'NUTRITIOUS' => '007' }
  SIGIL_RULES = {
    'ALPHA' => 'Adjacent allies gain +1 attack.',
    'DIAGONAL' => 'Attacks adjacent opposing lanes.',
    'FLYING' => 'Attacks the opponent directly.',
    'GLITCH' => 'May be played left or right of the board.',
    'SIREN' => 'Forces a play opposite this card.',
    'HACKER' => 'Enter your email to repel the cyberattack.',
    'NUTRITIOUS' => 'Discard for 2 plates instead of 1.'
  }

  def resource_sigil_name(sigil)
    { 'DIAGONAL' => 'DOUBLET', 'FLYING' => 'DRAGON', 'NUTRITIOUS' => 'PREY' }[sigil] || sigil
  end

  def active_card?(id)
    ACTIVE_CARDS.include?(id)
  end

  def resource_card_art(primitives, id)
    if RESOURCE_ART.include?(id)
      primitives << { x: 9, y: 14, w: 26, h: 42, path: "sprites/nest/resources_68567c3/cards/#{id}.png", scale_quality_enum: 0 }
    else
      primitives << { x: 9, y: 17, w: 26, h: 36, path: card_art_path(id), source_x: 7, source_y: 10, source_w: 26, source_h: 36, scale_quality_enum: 0 }
    end
  end

  def resource_tooltip_sigils(tip)
    entry = tip[:entry] || tip[:id]
    card_sigils(entry).reject { |sigil| sigil == 'BALLAST' }
  end

  def resource_render_tooltip(tip)
    x = [[tip[:x] + 16, 0].max, 840].min
    sigils = resource_tooltip_sigils(tip)
    paragraphs = sigils.map do |sigil|
      text = SIGIL_RULES[sigil] || sigil
      [sigil, wrap_text(translate(text), 13 * Main::TEXT_SCALE, 350)]
    end
    height = 55 + paragraphs.inject(0) { |h, pair| h + [pair[1].length * 28, 42].max + 12 }
    height += 28 if sigils.empty?
    height += 28 if tip[:immortal]
    height = [[height, 110].max, 690].min
    y = [[tip[:y] + height, height + 10].max, 710].min
    rect(x, y - height, 430, height, [0, 12, 12], 245)
    border(x, y - height, 430, height, [0, 200, 200])
    label(x + 10, y - 5, Main::CARDS[tip[:id]][:name], 17, [0, 255, 255])
    cursor = y - 48
    if tip[:immortal]
      label(x + 10, cursor, 'IMMORTAL - Cannot be lost on defeat.', 13, [0, 190, 190])
      cursor -= 28
    end
    label(x + 10, cursor, 'NO SIGILS', 13, [0, 190, 190]) if sigils.empty?
    paragraphs.each do |sigil, lines|
      break if cursor < y - height + 30
      icon = SIGIL_ICONS[sigil]
      scene_primitives << { x: x + 10, y: cursor - 36, w: 38, h: 38, path: "sprites/nest/resources_68567c3/sigils/#{icon}.png", scale_quality_enum: 0 } if icon
      lines.each_with_index { |line, index| label(x + 58, cursor - index * 28, line, 13, [0, 190, 190]) }
      cursor -= [lines.length * 28, 42].max + 12
    end
  end
end
