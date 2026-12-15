# Wounds leave marks on the table itself. The table art is the only surface the
# blood may touch, so its opaque pixels are baked in as run-length runs and
# every drop is clipped to them. The colour is the documented red, so the hue
# pass of the scene shifts it like any other documented colour.
module SnakeNestBlood
  BLOOD_RGB = [85, 0, 0]
  SPRITE = 'sprites/nest/resources_5299979/table_sprite.png'
  SPRITE_W = 640
  SPRITE_H = 360
  # One sprite pixel is two screen pixels: the table is drawn at 1280x720.
  SCALE = 2
  # Four splashes past the victim, a beat apart, each one further away.
  SPLASHES = 4
  SPLASH_TICKS = 7
  # Wide enough that the four splashes read as four, not as one long smear, and
  # short enough that the spray stays near the card that took the blow.
  SPLASH_STEP = 6
  # A drop is a small ellipse stretched along the vertical.
  DOT_RX = 2
  DOT_RY = 3
  # Whole splashes are dropped, so a long fight cannot cost thousands of
  # primitives and no stain is ever left half drawn.
  MAX_STAINS = 40

  # Opaque pixels of the table art, one row per line, as runs of x,length:
  # the blood may only stain the table, never the background behind it.
  MASK = [
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '253,7;269,7;285,7;301,7;317,7;333,7;349,7;365,7;381,7',
    '251,11;267,11;283,11;299,11;315,11;331,11;347,11;363,11;379,11',
    '249,15;265,15;281,15;297,15;313,15;329,15;345,15;361,15;377,15',
    '248,145',
    '248,145',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '249,143',
    '250,141',
    '251,139',
    '251,139',
    '251,139',
    '253,135',
    '253,134',
    '252,136',
    '249,140',
    '132,32;186,215;423,32;477,32',
    '129,38;183,221;420,38;474,38',
    '128,40;182,223;419,40;473,40',
    '127,42;181,225;418,42;472,42',
    '127,42;181,225;418,42;472,42',
    '127,42;181,225;418,42;472,42',
    '126,44;180,227;417,44;471,44',
    '126,44;180,227;417,44;471,44',
    '126,44;180,227;417,44;471,44',
    '126,44;178,230;415,47;470,45',
    '126,45;177,232;414,48;470,45',
    '126,336;470,45',
    '126,337;469,46',
    '126,337;468,47',
    '126,338;467,48',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,50;177,287;469,46',
    '126,46;179,231;414,49;470,45',
    '126,44;180,228;415,47;471,44',
    '127,42;181,226;417,44;472,42',
    '127,42;181,225;418,42;472,42',
    '127,42;181,225;418,42;472,42',
    '128,40;182,223;419,40;473,40',
    '129,38;183,221;420,38;474,38',
    '132,32;186,215;423,32;477,32',
    '247,150',
    '250,144',
    '251,140',
    '250,142',
    '249,143',
    '248,145',
    '248,145',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '91,2;247,147',
    '88,13;102,3;106,3;111,2;153,8;166,5;247,147',
    '87,29;131,1;151,24;248,145',
    '81,36;118,7;128,15;150,29;248,145',
    '56,3;61,83;149,31;249,143',
    '50,137;250,140',
    '44,145;251,138',
    '42,148;250,139',
    '32,159;244,147',
    '31,162;240,161',
    '27,167;237,167',
    '25,170;236,169',
    '23,178;235,171',
    '22,181;235,171',
    '21,184;235,171',
    '20,186;234,173',
    '18,191;234,173',
    '17,195;234,173',
    '16,197;234,173',
    '16,198;234,173',
    '15,199;234,173',
    '14,201;234,173',
    '12,203;234,173',
    '12,204;234,173',
    '11,207;234,173',
    '10,209;234,173',
    '9,211;234,173',
    '9,212;234,173',
    '8,213;234,173',
    '8,214;234,173',
    '7,216;234,173',
    '7,216;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,218;234,173',
    '7,218;234,173',
    '7,219;234,173',
    '7,219;234,173',
    '7,219;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,219;234,173',
    '6,219;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '6,220;234,173',
    '5,221;234,173',
    '4,221;234,173',
    '4,221;234,173',
    '4,222;234,173',
    '3,223;234,173',
    '3,223;234,173',
    '4,222;234,173',
    '4,222;234,173',
    '4,222;235,42;278,42;321,42;364,42',
    '3,223;235,42;278,42;321,42;364,42',
    '3,223;235,42;278,42;321,42;364,42',
    '4,222;236,40;279,40;322,40;365,40',
    '4,222;237,38;280,38;323,38;366,38',
    '4,222;240,32;283,32;326,32;369,32',
    '4,222',
    '4,221',
    '4,222',
    '5,221',
    '5,221',
    '5,221;240,32;283,32;326,32;369,32',
    '5,220;237,38;280,38;323,38;366,38',
    '5,220;236,40;279,40;322,40;365,40',
    '5,220;235,42;278,42;321,42;364,42',
    '5,220;235,42;278,42;321,42;364,42',
    '5,220;235,42;278,42;321,42;364,42',
    '5,220;234,173',
    '5,219;234,173',
    '5,219;234,173',
    '5,219;234,173',
    '5,219;234,173',
    '5,219;234,173',
    '5,219;234,173',
    '5,219;234,173',
    '5,218;234,173',
    '5,219;234,173',
    '5,218;234,173',
    '5,218;234,173',
    '5,219;234,173',
    '5,219;234,173',
    '6,218;234,173',
    '6,218;234,173',
    '6,218;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,216;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '7,217;234,173',
    '8,216;234,173',
    '8,215;234,173',
    '9,214;234,173',
    '9,214;234,173',
    '9,213;234,173',
    '9,213;234,173',
    '10,212;234,173',
    '11,212;234,173',
    '12,211;234,173',
    '13,209;234,173',
    '14,208;234,173',
    '15,207;234,173',
    '17,204;234,173',
    '18,202;234,173',
    '19,200;234,173',
    '19,199;234,173',
    '20,197;234,173',
    '21,195;234,173',
    '22,193;234,173',
    '23,191;234,173',
    '24,189;235,171',
    '25,187;235,171',
    '26,185;235,171',
    '29,182;236,169',
    '30,179;237,167',
    '33,174;240,161',
    '34,172;250,147',
    '35,169;252,139',
    '38,2;43,157;252,138',
    '45,145;251,140',
    '56,132;249,143',
    '57,126;248,145',
    '60,119;248,145',
    '61,116;247,147',
    '65,9;75,23;123,2;132,2;135,17;153,13;168,2;247,147',
    '67,5;77,5;86,5;247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '248,145',
    '248,145',
    '249,143',
    '249,142',
    '250,140',
    '247,144',
    '244,150',
    '132,32;186,32;240,215;477,32',
    '129,38;183,38;237,221;474,38',
    '128,40;182,40;236,223;473,40',
    '127,42;181,42;235,225;472,42',
    '127,42;181,42;235,225;472,42',
    '127,42;180,44;234,226;472,42',
    '126,44;179,47;233,228;471,44',
    '126,45;178,49;231,231;469,46',
    '126,46;177,287;465,50',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,389',
    '126,48;177,338',
    '126,47;178,337',
    '126,46;178,337',
    '126,45;179,336',
    '126,45;179,48;232,232;470,45',
    '126,45;179,47;233,230;471,44',
    '126,44;180,44;234,227;471,44',
    '126,44;180,44;234,227;471,44',
    '126,44;180,44;234,227;471,44',
    '127,42;181,42;235,225;472,42',
    '127,42;181,42;235,225;472,42',
    '127,42;181,42;235,225;472,42',
    '128,40;182,40;236,223;473,40',
    '129,38;183,38;237,221;474,38',
    '132,32;186,32;240,215;477,32',
    '252,140',
    '253,136',
    '254,134',
    '253,135',
    '251,139',
    '251,139',
    '251,139',
    '250,141',
    '249,143',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '247,147',
    '248,145',
    '248,145',
    '249,15;265,15;281,15;297,15;313,15;329,15;345,15;361,15;377,15',
    '251,11;267,11;283,11;299,11;315,11;331,11;347,11;363,11;379,11',
    '253,7;269,7;285,7;301,7;317,7;333,7;349,7;365,7;381,7',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
  ].join('|').freeze

  def table_blood_mask
    @table_blood_mask ||= MASK.split('|', -1).map do |row|
      row.empty? ? [] : row.split(';').map { |run| x, length = run.split(','); [x.to_i, length.to_i] }
    end
  end

  # A clean table starts every fight.
  def clear_blood
    @blood_stains = []
    @blood_pending = []
  end

  # Sprite-pixel centre of a slot: the art is drawn at twice its own size, with
  # its first row at the top of the screen.
  def blood_slot_centre(lane, row_y)
    [(board_lane_x(lane) + Main::CARD_W / 2.0) / SCALE,
     (Main::LOGICAL_H - (row_y + Main::CARD_H / 2.0)) / SCALE]
  end

  # Damage from the slot of one side to the slot of the other throws four
  # splashes past the victim, along the line of the blow.
  def blood_from_slots(from_lane, from_row, to_lane, to_row, now = Kernel.tick_count)
    from_x, from_y = blood_slot_centre(from_lane, from_row)
    to_x, to_y = blood_slot_centre(to_lane, to_row)
    dx = to_x - from_x
    dy = to_y - from_y
    length = Math.sqrt((dx * dx) + (dy * dy))
    return [] if length <= 0.0
    dir_x = dx / length
    dir_y = dy / length
    # Past the slot, not from its centre: half a card plus a growing gap.
    edge = Main::CARD_H / (2.0 * SCALE)
    @blood_pending ||= []
    SPLASHES.times do |i|
      reach = edge + SPLASH_STEP * (i + 1)
      @blood_pending << { at: now + i * SPLASH_TICKS, x: to_x + (dir_x * reach), y: to_y + (dir_y * reach),
                          dx: dir_x, dy: dir_y, step: i }
    end
    @blood_pending
  end

  # The splashes land on their own delay; the stains stay until the next fight.
  def update_blood(now = Kernel.tick_count)
    @blood_stains ||= []
    return @blood_stains if @blood_pending.nil? || @blood_pending.empty?
    due = @blood_pending.select { |splash| splash[:at] <= now }
    return @blood_stains if due.empty?
    @blood_pending -= due
    due.each do |splash|
      rects = blood_splash_rects(splash)
      @blood_stains << rects unless rects.empty?
    end
    @blood_stains.shift while @blood_stains.length > MAX_STAINS
    @blood_stains
  end

  # A splash is a couple of drops thrown around the point, across the line.
  def blood_splash_rects(splash)
    rects = []
    count = 2 + (splash[:step] % 2)
    count.times do |i|
      spread = i - ((count - 1) / 2.0)
      along = (rand(5) - 2) * 0.9
      cx = splash[:x] + (splash[:dx] * along) - (splash[:dy] * spread * 4.5)
      cy = splash[:y] + (splash[:dy] * along) + (splash[:dx] * spread * 4.5)
      rects.concat(blood_drop_rects(cx, cy, DOT_RX + rand(2), DOT_RY + rand(2)))
    end
    rects
  end

  # One drop, clipped row by row to the opaque runs of the table art. Rects stay
  # in sprite pixels and are only doubled when they are drawn.
  def blood_drop_rects(centre_x, centre_y, radius_x, radius_y)
    rects = []
    top = [centre_y.round - radius_y, 0].max
    bottom = [centre_y.round + radius_y, SPRITE_H - 1].min
    (top..bottom).each do |y|
      offset = (y - centre_y) / radius_y.to_f
      next if offset.abs > 1.0
      half = radius_x * Math.sqrt(1.0 - (offset * offset))
      left = (centre_x - half).round
      right = (centre_x + half).round
      next if right < left
      table_blood_mask[y].each do |start, length|
        from = [left, start].max
        to = [right, start + length - 1].min
        next if to < from
        rects << [from, y, to - from + 1]
      end
    end
    rects
  end

  def render_blood
    return if @blood_stains.nil? || @blood_stains.empty?
    @blood_stains.each do |stain|
      stain.each do |x, y, width|
        rect(x * SCALE, Main::LOGICAL_H - ((y + 1) * SCALE), width * SCALE, SCALE, BLOOD_RGB)
      end
    end
  end
end
