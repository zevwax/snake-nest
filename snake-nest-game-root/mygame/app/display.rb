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

  # The video screen is a segmented control of four modes. The canvas is
  # 1280x720 and one art pixel is two canvas pixels, so a mode that puts one art
  # pixel on exactly N physical pixels asks the engine for a render scale of N/2
  # and for a window the size of the canvas times that scale: 640x360 at 1x,
  # 1280x720 at 2x and 1920x1080 at 3x. Fullscreen hands the scale back to the
  # window manager.
  VIDEO_MODES = [:fullscreen, :window_1x, :window_2x, :window_3x].freeze
  VIDEO_MODE_LABELS = {
    fullscreen: 'Fullscreen',
    window_1x: 'Windowed, Pixel-Perfect 1x',
    window_2x: 'Windowed, Pixel-Perfect 2x',
    window_3x: 'Windowed, Pixel-Perfect 3x'
  }.freeze
  VIDEO_MODE_SCALES = { window_1x: 0.5, window_2x: 1.0, window_3x: 1.5 }.freeze

  # The speed of the game's animations, picked on the video screen like the
  # window mode and stored beside it: a quarter speed up to the ordinary
  # pace, which is the default a device that never picked one opens with.
  ANIMATION_SPEEDS = [0.25, 0.5, 0.75, 1.0].freeze

  def display_setup
    @pixel_perfect = display_read
    @pixel_perfect_applied = nil
    @pixel_perfect_limited = false
  end

  def pixel_perfect_enabled?
    @pixel_perfect == true
  end

  def display_data
    raw = DR.read_file(DISPLAY_FILE)
    return {} unless raw.is_a?(String) && !raw.empty?
    data = DR.parse_json(raw)
    data.is_a?(Hash) ? data : {}
  rescue StandardError
    {}
  end

  def display_read
    value = display_data['pixel_perfect']
    value.nil? ? true : value == true
  end

  # A device that never picked a mode opens windowed at 2x: a 1280x720 window in
  # which one art pixel is exactly two physical pixels, the size the canvas was
  # authored for.
  def video_mode
    return @video_mode if @video_mode
    saved = display_data['video']
    name = saved.is_a?(String) ? saved.to_sym : nil
    @video_mode = VIDEO_MODES.include?(name) ? name : :window_2x
  end

  def display_payload
    quot = 34.chr
    '{' + quot + 'pixel_perfect' + quot + ':' + (pixel_perfect_enabled? ? 'true' : 'false') +
      ',' + quot + 'video' + quot + ':' + quot + video_mode.to_s + quot +
      ',' + quot + 'animation_speed' + quot + ':' + animation_speed.to_s + '}'
  end

  def animation_speed
    return @animation_speed if @animation_speed
    saved = display_data['animation_speed']
    value = saved.is_a?(Numeric) ? saved.to_f : saved.to_s.to_f
    @animation_speed = ANIMATION_SPEEDS.include?(value) ? value : 1.0
  end

  def set_animation_speed(value)
    return false unless ANIMATION_SPEEDS.include?(value.to_f)
    @animation_speed = value.to_f
    display_write
    true
  end

  # One game tick at the chosen animation speed. The fraction is carried
  # in the state's own accumulator (a quarter speed steps once in four
  # frames), and the elapsed still lands on every whole tick it passes,
  # so the beats that listen for an exact tick keep theirs.
  def animation_ticks(state)
    state[:speed_acc] = (state[:speed_acc] || 0.0) + animation_speed
    ticks = 0
    while state[:speed_acc] >= 1.0
      state[:speed_acc] -= 1.0
      ticks += 1
    end
    ticks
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

  # A browser window cannot be resized by the game, and the canvas is stretched
  # to whatever box the page gives it. The windowed pixel-perfect ceilings
  # assume a window the game itself sized (1280x720 at 2x): applied on the web
  # they cap the backing store at 1280x720 and let CSS stretch that much too
  # small, smoothly filtered canvas — the blurry web picture. The web build
  # therefore takes no ceiling (stretch) and relies on the canvas's
  # pixelated CSS in the html5 stub for nearest-neighbour enlargement.
  def web_build?
    dr = display_dr_module
    return false unless dr
    value = begin
      dr.platform?(:web)
    rescue StandardError
      false
    end
    value == true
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
        # DR delegates to the runtime by method_missing, so respond_to? lies
        # for its readers exactly as it did for the window setters: call and
        # let the rescue absorb a source without the reader.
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
    # A device that already picked a mode gets that window back on the first
    # frame; a device that never did keeps the window the player gave it.
    if @video_applied_mode.nil?
      @video_applied_mode = video_mode
      apply_video_mode(video_mode, args) if display_data['video']
    end
    desired = video_desired_scale
    return if desired == @pixel_perfect_applied
    display_apply_cap(desired)
    @pixel_perfect_applied = desired
    @pixel_perfect_limited = false
  end

  # The render scale the window mode asks for, as hd_max_scale. Fullscreen takes
  # no ceiling: the window manager picks the scale from the screen. The web
  # build takes no ceiling either, whatever mode was picked: it has no window
  # to resize, so a ceiling only shrinks the backing store under a CSS-stretched
  # canvas.
  def video_desired_scale
    return 0 if web_build?
    step = VIDEO_MODE_SCALES[video_mode]
    step ? (step * 100).round : 0
  end

  # The engine entry points are reached through DR, which delegates to the
  # runtime by method_missing: DR does not answer respond_to? for them until
  # they have been called once, so a respond_to? guard here silently skips
  # every call in a real build while the headless stand-in happened to answer.
  # Call first and let the rescue absorb a platform without the function.
  def video_call(name, *params)
    dr = display_dr_module
    return false unless dr
    dr.public_send(name, *params)
    true
  rescue StandardError
    false
  end

  # Picking a mode moves the window and the ceiling together, so one art pixel
  # lands on exactly one, two or three physical pixels. The choice is stored
  # first: a platform that refuses to move its window still switches the scale,
  # and nothing there may undo the pick.
  def apply_video_mode(mode, args = nil)
    mode = mode.to_sym
    return false unless VIDEO_MODES.include?(mode)
    @args ||= args
    @video_mode = mode
    @video_applied_mode = mode
    display_write
    @pixel_perfect_applied = nil
    video_apply_window(mode)
    display_update(@args)
    true
  rescue StandardError
    @video_mode = mode if VIDEO_MODES.include?(mode)
    true
  end

  def video_apply_window(mode)
    # The browser owns the window: asking it for a 1280x720 "window" would
    # letterbox the game down to that box instead of filling the page.
    return if web_build?
    if mode == :fullscreen
      video_call(:set_window_fullscreen, true)
      return
    end
    scale = VIDEO_MODE_SCALES[mode]
    video_call(:set_window_fullscreen, false)
    video_call(:set_window_size, (1280 * scale).round, (720 * scale).round)
  end

  # A ceiling that the window never reaches does nothing, so the scale the engine
  # actually renders at decides the step: if it is not on the grid, the ceiling
  # drops to the largest step that still fits.
  def display_apply_cap(desired)
    @pixel_perfect_cap = desired
    video_call(:set_hd_max_scale, desired)
    video_call(:set_hd_letterbox, true) if desired > 0
    return if desired.zero?
    actual = display_render_scale
    return if actual.nil? || pixel_perfect_step_for(actual)
    lower = PIXEL_PERFECT_STEPS.map { |step| step[0] }.select { |value| value < actual - 0.001 }.max
    capped = lower && pixel_perfect_step_for(lower)
    return if capped.nil? || capped >= desired
    @pixel_perfect_cap = capped
    video_call(:set_hd_max_scale, capped)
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

end
