# One notification strip, driven by the fixed 60 Hz simulation clock.
module SnakeNestErrorNotice
  ERROR_SLIDE_TICKS = 18
  ERROR_HOLD_TICKS = 240

  def error_notify(message, now = Kernel.tick_count)
    text = editor_chars(translate(message.to_s).gsub('—', '-').gsub('–', '-')).map { |char| card_glyph_position(char) ? char : '?' }.join
    return if text.empty?
    if !@error_notice
      @error_notice = { phase: :enter, start: now, text: text }
    else
      notice = @error_notice
      if notice[:phase] == :exit
        elapsed = [[now - notice[:start], 0].max, ERROR_SLIDE_TICKS].min
        notice[:phase] = :enter
        notice[:start] = now - (ERROR_SLIDE_TICKS - elapsed)
      end
      notice[:next] = text
      unless notice[:phase] == :enter
        notice[:phase] = :erase
        notice[:start] = now
        notice[:base] = notice[:text]
      end
    end
  end

  def error_advance(now = Kernel.tick_count)
    n = @error_notice
    return unless n
    elapsed = [now - n[:start], 0].max
    case n[:phase]
    when :enter
      if elapsed >= ERROR_SLIDE_TICKS
        n[:phase] = n[:next] ? :erase : :hold
        n[:base] = n[:text] if n[:next]
        n[:start] = now
      end
    when :erase
      chars = editor_chars(n[:base])
      count = [(elapsed * 1000.0 / 60 / 20).to_i, chars.length].min
      n[:text] = chars[0, chars.length - count].join
      if count >= chars.length
        n[:phase] = :type
        n[:base] = n[:next]
        n[:next] = nil
        n[:start] = now
      end
    when :type
      chars = editor_chars(n[:base])
      count = [(elapsed * 1000.0 / 60 / 20).to_i, chars.length].min
      n[:text] = chars[0, count].join
      if count >= chars.length
        n[:phase] = :hold
        n[:start] = now
      end
    when :hold
      if elapsed >= ERROR_HOLD_TICKS
        n[:phase] = :exit
        n[:start] = now
      end
    when :exit
      @error_notice = nil if elapsed >= ERROR_SLIDE_TICKS
    end
  end

  def error_present
    error_advance
    n = @error_notice
    return unless n
    elapsed = [Kernel.tick_count - n[:start], 0].max
    fraction = n[:phase] == :enter ? [elapsed.to_f / ERROR_SLIDE_TICKS, 1].min : (n[:phase] == :exit ? 1 - [elapsed.to_f / ERROR_SLIDE_TICKS, 1].min : 1)
    smooth = fraction * fraction * (3 - 2 * fraction)
    chars = editor_chars(n[:text])
    stamp_right = editor_chars(build_stamp).length * 6 + 12
    capacity = ((1280 - stamp_right) / Main::PIXEL_X / 6).to_i
    offset = n[:phase] == :hold && chars.length > capacity ? [((elapsed / 5).to_i), chars.length - capacity].min : 0
    visible = chars[offset, capacity].to_a.join
    width = editor_chars(visible).length * 6 * Main::PIXEL_X
    # The line stands in the middle of the screen. Only a line too long to
    # fit there clear of the build stamp is centred in the strip beside the
    # stamp instead, so it never covers the stamp it shares the row with.
    center_x = width <= 1280 - 2 * stamp_right ? 640 : stamp_right + (1275 - stamp_right) / 2
    pixel_grid_text(:nest_error_notice, visible, center_x, 8 - (1 - smooth) * 32, 1280 - stamp_right, [255, 0, 0])
    @args.outputs.primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_error_notice, scale_quality_enum: 0 }
  end
end
