# The documentation draws every screen with two hues: red (0) and cyan (180).
# A hue shift moves exactly that pair, so one transform recolours the whole
# game consistently. shift 0 keeps the documented colours, -25 turns red into
# 335 and cyan into 155, 20 turns them into 20 and 200, and so on.
module SnakeNestHue
  # palette/palette.png of the resources drop holds the four palettes as plain
  # hue rotations of the documented pair: #1 is +5, #2 is -25, #3 is +20 and #4
  # is -10. Palette #1 is the default of the whole game and always falls
  # together with the snow; locations 2, 3 and 4 wear their own palette.
  PALETTE_SHIFTS = [5, -25, 20, -10]
  SHIFT_CHOICES = PALETTE_SHIFTS
  DEFAULT_SHIFT = PALETTE_SHIFTS[0]
  SNOW_SHIFT = PALETTE_SHIFTS[0]
  # The drop paints the flakes itself: three 3x3 sprites authored in the
  # documented cyan #00aaaa. The palette tint turns them into #009aaa, the cyan
  # of palette #1, so the snow stays part of the winter night instead of turning
  # into a separate white layer.
  SNOW_SPRITES = ['snowflake1.png', 'snowflake2.png', 'snowflake3.png']
  # The map route tiles are already the exact shade of the drop's palette and
  # the drop animates them on their own, so the hue pass leaves them alone.
  HUE_LOCKED = ['screens/map/other/line/']
  SNOW_SPRITE_ROOT = 'sprites/nest/resources_e3d2ddf/background/'
  # The drop ships each flake as a 3x3 sprite, so it is drawn 6x6: one art pixel
  # is two screen pixels here exactly as everywhere else.
  SNOW_SIZE = 6
  SNOW_FLAKES = 70
  # Three depth layers: the snow sits in front of the scenery, so a flake drifts
  # slower than the camera when it is far (0.6) and overtakes the scenery when it
  # is close (1.45).
  SNOW_PARALLAX = [0.6, 1.0, 1.45]
  # One sprite pixel every other tick: the fall is half as fast as it used to be,
  # which reads as drifting snow instead of a screen full of rain.
  SNOW_FALL = 0.5
  SPRITE_ROOT = 'sprites/nest/'

  # The shift itself: a run paints each location with its own one, an online
  # duel with the shift both clients derive from the match token, and every
  # other screen falls back to the default.
  def hue_shift_degrees
    online_shift = online_hue_shift if @net_token && [:online, :online_battle, :online_result].include?(@screen)
    return online_shift if online_shift
    run_shift = location_hue_shift
    return run_shift if run_shift
    DEFAULT_SHIFT
  end

  # Both clients derive the same shift from the match token, so a duel is
  # always painted in one palette.
  def online_hue_shift
    return nil unless @net_token
    return @online_hue_shift if @online_hue_shift_token == @net_token
    bytes = @net_token.to_s.bytes
    return nil if bytes.empty?
    index = bytes.inject(0) { |sum, byte| (sum + byte) % SHIFT_CHOICES.length }
    @online_hue_shift_token = @net_token
    @online_hue_shift = SHIFT_CHOICES[index]
  end

  def location_hue_shift
    return nil unless @map
    run_hue_shifts if @run_hue_shifts.nil? || @run_hue_shifts.empty?
    return nil unless [:map, :battle, :shop, :bonus, :encounter_result, :result, :run_victory].include?(@screen)
    @run_hue_shifts[((@location_number || 1) - 1) % @run_hue_shifts.length]
  end

  # The palettes are fixed per location now: location 1 wears palette #1 and so
  # on, so the fourth location always closes the run on the same colour.
  def run_hue_shifts
    @run_hue_shifts = PALETTE_SHIFTS.dup
  end

  def hue_shift_color(color)
    return color if color.nil? || color.length < 3
    shift = hue_shift_degrees
    return color if shift.zero?
    cache = (@hue_cache ||= {})
    bucket = (cache[shift] ||= {})
    cached = bucket[color]
    return cached if cached
    shifted = hue_shift_rgb(color[0].to_i, color[1].to_i, color[2].to_i, shift)
    bucket[color] = shifted
    shifted
  end

  def hue_wrap(degrees)
    wrapped = degrees % 360
    wrapped.negative? ? wrapped + 360 : wrapped
  end

  # Only the two documented hues move; greys, black and any other hue stay put.
  def hue_shift_rgb(r, g, b, shift)
    high = [r, g, b].max
    low = [r, g, b].min
    return [r, g, b] if high == low || high.zero?
    value = high.to_f
    sat = (high - low) / value
    span = (high - low).to_f
    hue = if high == r
            (60.0 * ((g - b) / span)) % 360.0
          elsif high == g
            (60.0 * ((b - r) / span)) + 120.0
          else
            (60.0 * ((r - g) / span)) + 240.0
          end
    base = if hue <= 30.0 || hue >= 330.0
             0.0
           elsif hue >= 150.0 && hue <= 210.0
             180.0
           else
             return [r, g, b]
           end
    hue_shift_hsv(hue_wrap(base + shift), sat, value)
  end

  def hue_shift_hsv(hue, sat, value)
    sector = (hue / 60.0).floor % 6
    fraction = (hue / 60.0) - (hue / 60.0).floor
    p = value * (1 - sat)
    q = value * (1 - (sat * fraction))
    t = value * (1 - (sat * (1 - fraction)))
    rgb = case sector
          when 0 then [value, t, p]
          when 1 then [q, value, p]
          when 2 then [p, value, t]
          when 3 then [p, q, value]
          when 4 then [t, p, value]
          else [value, p, q]
          end
    rgb.map { |channel| [[channel.round, 0].max, 255].min }
  end

  # Cyan-authored sprites keep their brightness when multiplied by this tint,
  # so buttons, frames and icons follow the pair without a second asset set.
  def hue_shift_tint
    shift = hue_shift_degrees
    return nil if shift.zero?
    cache = (@hue_tint_cache ||= {})
    cached = cache[shift]
    return cached if cached
    _r, green, blue = hue_shift_hsv(hue_wrap(180.0 + shift), 1.0, 255.0)
    cache[shift] = [255, green, blue]
  end

  def hue_asset_relative(path)
    return nil unless path.is_a?(String) && path.start_with?(SPRITE_ROOT)
    path[SPRITE_ROOT.length, path.length - SPRITE_ROOT.length]
  end

  # Sprites with red pixels cannot be multiplied into their shift, so they are
  # pre-rotated per shift (tools/hue_variants) and swapped here.
  def hue_shift_asset_path(path)
    relative = hue_asset_relative(path)
    return path if relative.nil? || hue_shift_degrees.zero?
    return path unless SnakeNestHueAssets::VARIANTS[relative]
    SPRITE_ROOT + 'hue' + hue_shift_degrees.to_s + '/' + relative
  end

  def hue_shift_color_keys!(primitive)
    return unless primitive[:r].is_a?(Numeric) && primitive[:g].is_a?(Numeric) && primitive[:b].is_a?(Numeric)
    shifted = hue_shift_color([primitive[:r], primitive[:g], primitive[:b]])
    primitive[:r] = shifted[0]
    primitive[:g] = shifted[1]
    primitive[:b] = shifted[2]
  end

  # A red sprite swaps to its pre-rotated copy, a pure cyan one takes the exact
  # tint, and white or grey art stays as drawn: it has no hue to rotate.
  def hue_shift_sprite!(primitive)
    return unless primitive.is_a?(Hash)
    path = primitive[:path]
    return unless path.is_a?(String) && path.end_with?('.png')
    swapped = hue_shift_asset_path(path)
    if swapped != path
      primitive[:path] = swapped
      primitive.delete(:r)
      primitive.delete(:g)
      primitive.delete(:b)
      return
    end
    return if primitive[:r].is_a?(Numeric)
    relative = hue_asset_relative(path)
    return if relative && HUE_LOCKED.any? { |root| relative.start_with?(root) }
    return unless relative && SnakeNestHueAssets::TINTABLE[relative]
    tint = hue_shift_tint
    return unless tint
    primitive[:r] = tint[0]
    primitive[:g] = tint[1]
    primitive[:b] = tint[2]
  end

  # Recolours one primitive in place: explicit colours move, sprites are swapped
  # or tinted. Every drawn colour in the game is one of the two documented hues.
  def hue_shift_primitive!(primitive)
    return unless primitive.is_a?(Hash)
    # A primitive drawn with its final colours (the logo fallback) is left alone.
    return if primitive[:hue_locked]
    # A colour on a sprite is its mask colour (glyph atlases, dice), so it moves
    # too; the sprite pass then swaps or tints the picture itself.
    hue_shift_color_keys!(primitive)
    hue_shift_sprite!(primitive)
  end

  def hue_shift_primitives!(primitives)
    primitives.each { |primitive| hue_shift_primitive!(primitive) }
  end

  # Weather belongs to the palette. Palette #1 is the winter night and keeps its
  # snow; every other palette is veiled in fog instead. Neither layer is part of
  # the scenery: both are composited straight onto the background frames, so the
  # scene and the HUD always cover them.
  def snow_visible?
    hue_shift_degrees == SNOW_SHIFT
  end

  def fog_visible?
    hue_shift_degrees != SNOW_SHIFT
  end

  # One flake at one moment. The camera carries a flake the way it carries a
  # layer standing in front of the scenery: a turn to the right (the camera of
  # the panorama falling) moves every flake left, and a near layer moves further
  # than a far one. Nothing is rounded: half a pixel a tick is a smooth fall,
  # while a flake pressed onto whole pixels moves one pixel every other tick and
  # visibly stutters.
  def snow_flake_position(index, tick, camera = 0.0)
    speed = SNOW_FALL * (1 + (index % 3))
    fall = ((index * 97) + (tick * speed)) % 760
    wobble = Math.sin((tick + (index * 31)) / 70.0) * 24 +
             Math.sin((tick + (index * 17)) / 23.0) * 6
    parallax = SNOW_PARALLAX[index % SNOW_PARALLAX.length]
    x = ((index * 137) + wobble + (camera * parallax)) % 1280
    { x: x, y: 720 - fall }
  end

  # The clock is the one the scenery uses, so the flakes and the panorama move
  # together: a background that is paused - the battle of a hunt - holds the snow
  # in place instead of sawing it sideways every six ticks.
  def snow_flakes(animation_tick = 0)
    return nil unless snow_visible?
    tick = Kernel.tick_count
    camera = SnakeNestBackgroundCamera.offset_at(animation_tick.to_f / 6.0)
    tint = hue_shift_tint || [255, 255, 255]
    SNOW_FLAKES.times.map do |i|
      at = snow_flake_position(i, tick, camera)
      { x: at[:x], y: at[:y], w: SNOW_SIZE, h: SNOW_SIZE,
        path: SNOW_SPRITE_ROOT + SNOW_SPRITES[i % SNOW_SPRITES.length],
        r: tint[0], g: tint[1], b: tint[2], a: 235, scale_quality_enum: 0 }
    end
  end

  def render_snow(animation_tick = 0)
    flakes = snow_flakes(animation_tick)
    return unless flakes
    flakes.each { |flake| @args.outputs.primitives << flake }
  end

  # Fog: three veils of drifting banks, each veil at its own pace of a few
  # pixels per second. A bank leaves the frame on the right and comes back on the
  # left, so the drift loops without a seam, and the banks differ in width, so
  # they never wrap at the same moment and the field never blinks. A bank is one
  # broad dome with two smaller puffs riding on it, which keeps the silhouette
  # billowy instead of a clean lens.
  FOG_ROW = 12
  FOG_TINT = [0, 170, 170]
  # How far the bank colour leans towards white: fog is pale, not painted.
  FOG_PALE = 0.72
  FOG_WIDTHS = [320, 460, 380, 540]
  FOG_OFFSETS = [0, 380, 760, 1040]
  # px per tick: the fastest veil crosses the frame in about four minutes.
  FOG_LAYERS = [
    { y: 96, h: 168, speed: 0.030, alpha: 38 },
    { y: 228, h: 192, speed: 0.055, alpha: 30 },
    { y: 376, h: 216, speed: 0.090, alpha: 22 }
  ]
  FOG_PUFFS = [[0.0, 0.0, 1.0, 1.0], [-0.26, 0.22, 0.52, 0.62], [0.28, 0.30, 0.46, 0.55]]

  def fog_color
    hue_shift_color(FOG_TINT).map { |channel| (channel * (1.0 - FOG_PALE) + 255.0 * FOG_PALE).round }
  end

  # The banks of this moment: where each one stands and how hard it veils. The
  # clock is a parameter so the drift can be followed a tick at a time.
  def fog_banks(tick = Kernel.tick_count)
    return nil unless fog_visible?
    color = fog_color
    banks = []
    FOG_LAYERS.each_with_index do |layer, index|
      FOG_OFFSETS.each_with_index do |offset, i|
        width = FOG_WIDTHS[(i + index) % FOG_WIDTHS.length]
        travelled = tick * layer[:speed]
        x = (offset + index * 211 + travelled) % (1280 + width) - width
        # A bank is a soft rectangle, so it moves on single pixels: a 2 px step
        # would stand still for a whole second at this pace.
        banks << { index: index * FOG_OFFSETS.length + i, x: x.round,
                   y: layer[:y] + (i % 3) * 18, w: width, h: layer[:h],
                   alpha: layer[:alpha], color: color }
      end
    end
    banks
  end

  # A bank is a stack of one solid row per few pixels: widest and densest in the
  # middle, thinning to nothing at both ends, with a ragged edge on every row.
  def fog_bank_primitives(bank)
    primitives = []
    FOG_PUFFS.each_with_index do |(dx, dy, width_share, height_share), puff|
      width = bank[:w] * width_share
      base_x = bank[:x] + bank[:w] * dx
      base_y = bank[:y] + bank[:h] * dy
      scale = puff.zero? ? 1.0 : 0.7
      rows = [2, (bank[:h] * height_share / FOG_ROW).to_i].max
      rows.times do |row|
        veil = Math.sin(Math::PI * (row + 0.5) / rows)
        alpha = (bank[:alpha] * scale * veil).round
        next if alpha <= 0
        inset = ((1 - veil) * width * 0.30) / 2
        seed = (bank[:index] * 11 + row * 7 + puff * 5) % 17
        left = (inset + (seed % 5) * 5).round
        right = (inset + ((seed * 3) % 5) * 5).round
        w = (width - left - right).round
        next if w <= 0
        primitives << { x: (base_x + left).round, y: (base_y + row * FOG_ROW).round,
                        w: w, h: FOG_ROW, path: :solid,
                        r: bank[:color][0], g: bank[:color][1], b: bank[:color][2], a: alpha }
      end
    end
    primitives
  end

  def fog_primitives(tick = Kernel.tick_count)
    banks = fog_banks(tick)
    return nil unless banks
    primitives = []
    banks.each { |bank| primitives.concat(fog_bank_primitives(bank)) }
    primitives
  end

  def render_fog(tick = Kernel.tick_count)
    primitives = fog_primitives(tick)
    return unless primitives
    primitives.each { |primitive| @args.outputs.primitives << primitive }
  end

  # One call for both halves of the sky: the palette picks the weather.
  def render_weather(animation_tick = 0)
    snow_visible? ? render_snow(animation_tick) : render_fog
  end
end
