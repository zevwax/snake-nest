# The documentation draws every screen with two hues: red (0) and cyan (180).
# A hue shift moves exactly that pair, so one transform recolours the whole
# game consistently. shift 0 keeps the documented colours, -25 turns red into
# 335 and cyan into 155, 20 turns them into 20 and 200, and so on.
module SnakeNestHue
  SHIFT_CHOICES = [-25, -10, 5, 20]
  DEFAULT_SHIFT = 20
  SNOW_SHIFT = 20
  SNOW_FLAKES = 70
  SNOW_PIXEL = 2
  # These assets are white or grey on purpose (dice pips, a few card faces,
  # docs sheets), so multiplying them by a hue tint would only wash them pink.
  HUE_TINT_SKIP = ['/d6/', '/fonts/', 'infographics/', 'cards/mouse.png', 'cards/alpha.png',
                   'cards/double.png', 'cards/poison.png', 'cards/siren.png',
                   'table_english_example2.png', 'card_slot.png']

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

  # One un-repeating shift per location: the list is shuffled once per run.
  def run_hue_shifts
    @run_hue_shifts = SHIFT_CHOICES.shuffle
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

  # Recolours one primitive in place: explicit colours move, and a cyan-authored
  # sprite picks up the equivalent tint. Primitives marked no_hue keep their
  # colour (blood is documented as a fixed RGB value).
  def hue_tint_asset?(path)
    return false unless path.is_a?(String) && path.end_with?('.png')
    HUE_TINT_SKIP.none? { |skip| path.include?(skip) }
  end

  def hue_shift_primitive!(primitive)
    return unless primitive.is_a?(Hash) && !primitive[:no_hue]
    if primitive[:r].is_a?(Numeric) && primitive[:g].is_a?(Numeric) && primitive[:b].is_a?(Numeric)
      shifted = hue_shift_color([primitive[:r], primitive[:g], primitive[:b]])
      primitive[:r] = shifted[0]
      primitive[:g] = shifted[1]
      primitive[:b] = shifted[2]
    elsif hue_tint_asset?(primitive[:path])
      tint = hue_shift_tint
      return unless tint
      primitive[:r] = tint[0]
      primitive[:g] = tint[1]
      primitive[:b] = tint[2]
    end
  end

  # Artwork inside a render target already carries shifted glyph colours, so
  # only the plain sprites there need the tint.
  def hue_shift_sprite_tint!(primitive)
    return unless primitive.is_a?(Hash) && !primitive[:no_hue]
    return unless hue_tint_asset?(primitive[:path])
    return if primitive[:r].is_a?(Numeric)
    tint = hue_shift_tint
    return unless tint
    primitive[:r] = tint[0]
    primitive[:g] = tint[1]
    primitive[:b] = tint[2]
  end

  def hue_shift_primitives!(primitives)
    primitives.each { |primitive| hue_shift_primitive!(primitive) }
  end

  # Snow belongs to the shift 20 weather. One flake is one game pixel and the
  # fall path wobbles with two out-of-step sines, so no flake repeats.
  def snow_flakes
    return nil unless hue_shift_degrees == SNOW_SHIFT
    tick = Kernel.tick_count
    flakes = []
    SNOW_FLAKES.times do |i|
      drift = 1 + (i % 3)
      y = 720 - ((i * 97 + tick * drift) % 760)
      wobble = (Math.sin(((tick + (i * 31)) / 70.0)) * 24).round +
               (Math.sin(((tick + (i * 17)) / 23.0)) * 6).round
      x = ((i * 137) % 1280) + wobble
      x -= 1280 while x < 0
      x -= 1280 while x >= 1280
      flakes << { x: x, y: y, w: SNOW_PIXEL, h: SNOW_PIXEL, path: :solid,
                  r: 255, g: 255, b: 255, a: 210 }
    end
    flakes
  end

  def render_snow
    flakes = snow_flakes
    return unless flakes
    @args.outputs.primitives << flakes
  end
end
