# Display preferences are per-device: the same account may be opened on a
# 1366x768 laptop and a 2560x1440 desktop, so pixel perfect scaling is stored
# locally instead of in the cloud progress snapshot.
#
# Why it exists: the game draws its 1280x720 canvas, and all art is authored on
# a 2x2 grid (43x67 cards are blitted at 86x134). When the window is stretched
# to an arbitrary size (for example 1917x1080 -> 1.4977x), one authored pixel
# lands on 2.995 physical pixels, so strokes alternate between 2 and 3 pixels
# and the whole screen looks crooked. Capping the render scale to a whole
# multiple of the art grid keeps every pixel the same size.
module SnakeNestDisplay
  DISPLAY_FILE = 'snake_nest_display.json'
  # [window scale, DragonRuby hd_max_scale]. Only scales that keep the
  # 640x360 art grid on whole physical pixels are listed; 1.25/1.75/2.5 would
  # reintroduce the uneven strokes.
  PIXEL_PERFECT_STEPS = [[4.0, 400], [3.0, 300], [2.0, 200], [1.5, 150], [1.0, 100]]

  def display_setup
    @pixel_perfect = display_read
    @pixel_perfect_applied = nil
    @pixel_perfect_limited = false
  end

  def pixel_perfect_enabled?
    @pixel_perfect == true
  end

  def display_read
    raw = DR.read_file(DISPLAY_FILE)
    return true unless raw.is_a?(String) && !raw.empty?
    data = DR.parse_json(raw)
    return true unless data.is_a?(Hash) && data.key?('pixel_perfect')
    data['pixel_perfect'] == true
  rescue
    true
  end

  def display_payload
    quot = 34.chr
    '{' + quot + 'pixel_perfect' + quot + ':' + (pixel_perfect_enabled? ? 'true' : 'false') + '}'
  end

  def display_write
    DR.write_file(DISPLAY_FILE, display_payload)
    true
  rescue
    false
  end

  def display_native_scale(args)
    grid = args.grid
    value = grid.respond_to?(:native_scale) ? grid.native_scale : 0
    value.is_a?(Numeric) ? value.to_f : 0.0
  rescue
    0.0
  end

  # `defined?(DR)` is a keyword in CRuby and a method call in the engine's
  # mruby: the settings screen died on "Undefined method 'defined?' for main"
  # the moment the scale label asked for it. An undefined constant is caught
  # instead, which is the only thing the keyword was guarding here.
  def display_dr_module
    DR
  rescue NameError
    nil
  end

  # hd_max_scale is only a ceiling: DragonRuby still picks its own render scale
  # from the window, so a 1917 px wide window renders at 1.4977 even when the
  # ceiling says 150. The engine's own scale is read back, so the setting can
  # never claim 1.5x while the frame is drawn at 1.4977.
  def display_render_scale
    sources = [(@args && @args.grid), display_dr_module]
    sources.each do |source|
      next unless source
      [:render_scale, :applied_scale, :native_scale].each do |name|
        next unless source.respond_to?(name)
        value = begin
          source.public_send(name)
        rescue StandardError
          nil
        end
        return value.to_f if value.is_a?(Numeric) && value.to_f > 0.01
      end
    end
    nil
  end

  def pixel_perfect_step_for(scale)
    step = PIXEL_PERFECT_STEPS.find { |value| (value[0] - scale.to_f).abs < 0.001 }
    step ? step[1] : nil
  end

  # Largest whole step that fits a window of the given native scale. Windows
  # smaller than 1280x720 cannot show an unshrunken canvas, so they fall back
  # to stretch.
  def pixel_perfect_enum_for(native)
    native = native.to_f
    return 0 if native < 0.99
    PIXEL_PERFECT_STEPS.each do |step|
      return step[1] if native + 0.001 >= step[0]
    end
    100
  end

  def pixel_perfect_enum(args)
    pixel_perfect_enum_for(display_native_scale(args))
  end

  # Called every tick: resizing the window re-evaluates the cap, but the engine
  # is only touched when the value actually changes.
  def display_update(args)
    return unless @ready && args
    @args = args
    desired = pixel_perfect_enabled? ? pixel_perfect_enum(args) : 0
    return if desired == @pixel_perfect_applied
    display_apply_cap(desired)
    @pixel_perfect_applied = desired
    @pixel_perfect_limited = pixel_perfect_enabled? && desired == 0
  end

  # A ceiling that the window never reaches does nothing, so the scale the engine
  # actually renders at decides the step: if it is not on the grid, the ceiling
  # drops to the largest step that still fits.
  def display_apply_cap(desired)
    return unless DR.respond_to?(:set_hd_max_scale)
    @pixel_perfect_cap = desired
    DR.set_hd_max_scale desired
    DR.set_hd_letterbox true if desired > 0 && DR.respond_to?(:set_hd_letterbox)
    return if desired.zero?
    actual = display_render_scale
    return if actual.nil? || pixel_perfect_step_for(actual)
    lower = PIXEL_PERFECT_STEPS.map { |step| step[0] }.select { |value| value < actual - 0.001 }.max
    capped = lower && pixel_perfect_step_for(lower)
    return if capped.nil? || capped >= desired
    @pixel_perfect_cap = capped
    DR.set_hd_max_scale capped
  end

  def toggle_pixel_perfect(args = nil)
    @pixel_perfect = !pixel_perfect_enabled?
    display_write
    @pixel_perfect_applied = nil
    display_update(args)
    @pixel_perfect
  end

  # The label names the scale the frame is really drawn at, not the one that was
  # asked for: a window 1917 px wide shows 1.5x only when the engine renders it.
  def pixel_perfect_scale_label(args)
    @args ||= args
    actual = display_render_scale
    return '-' if actual.nil?
    # A whole step reads "1.5x"; anything the engine stuck to instead keeps three
    # digits, so the screen never rounds a crooked scale into a clean one.
    return format('%.1fx', actual) if pixel_perfect_step_for(actual)
    format('%.3fx', actual)
  end

  # One row of the settings screen: the switch shows the current state and
  # toggles on click, matching the volume rows above it.
  def display_settings_row(args, y)
    @args ||= args
    label(290, y, 'PIXEL PERFECT', 20, [0, 220, 220])
    state = pixel_perfect_enabled? ? 'ON' : 'OFF'
    label(640, y, state, 20, pixel_perfect_enabled? ? [0, 220, 220] : [0, 150, 150], 1)
    toggle_pixel_perfect(args) if checkbox(790, y - 14, pixel_perfect_enabled?, true)
    hint = if !pixel_perfect_enabled?
             nil
           elsif @pixel_perfect_limited
             'WINDOW TOO SMALL FOR PIXEL PERFECT'
           else
             "#{translate('RENDER')} #{pixel_perfect_scale_label(args)}"
           end
    label(290, y - 26, hint, 12, [0, 150, 150]) if hint
  end
end
