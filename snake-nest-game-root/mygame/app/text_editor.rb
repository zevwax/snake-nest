# Single-line account fields share one selection and the operating-system clipboard.
module SnakeNestTextEditor
  # Two presses in the same field inside this window take the whole value.
  EDITOR_DOUBLE_CLICK_TICKS = 24
  # The caret is one glyph's ink: 5x6 game pixels, which is 10x12 logical
  # pixels at the common 2x. Its left edge is the caret position, always a
  # glyph boundary.
  EDITOR_CARET_W = 5 * 2
  EDITOR_CARET_H = 6 * 2
  # Text stands one game pixel inside the frame: the border itself is one
  # game pixel wide, so glyph cells start 4 logical pixels from the left
  # edge of the box instead of touching the border.
  EDITOR_TEXT_INSET = 4

  # Every field text is composited into its own full-screen render target
  # (nest_editor_<field>), and a target that has never been drawn shows the
  # missing-texture checkerboard - the password field's target was opened by
  # the password screen itself, so arriving there flashed that grid. All
  # three are opened once at boot, like the card targets, so no field's
  # first frame is ever a fresh texture.
  EDITOR_TARGET_FIELDS = [:username, :password, :email].freeze

  def warm_editor_targets
    return if @editor_targets_warmed
    @editor_targets_warmed = true
    @editor_targets_warm = {}
    EDITOR_TARGET_FIELDS.each do |field|
      name = "nest_editor_#{field}".to_sym
      target = @args.outputs[name]
      target.w = 1280
      target.h = 720
      target.background_color = [0, 0, 0, 0]
      target.primitives << { x: 0, y: 0, w: 1, h: 1, path: :solid, r: 0, g: 0, b: 0, a: 0 }
      @editor_targets_warm[name] = true
    end
    # The error strip's full-screen target is opened here too, at boot: its
    # first real use used to be the first error itself, and a target shown
    # before it was ever drawn covers the field (the centre of the screen
    # included) with the engine's missing-texture placeholder for a frame.
    target = @args.outputs[:nest_error_notice]
    target.w = 1280
    target.h = 720
    target.background_color = [0, 0, 0, 0]
    target.primitives << { x: 0, y: 0, w: 1, h: 1, path: :solid, r: 0, g: 0, b: 0, a: 0 }
    @editor_targets_warm[:nest_error_notice] = true
  rescue StandardError
    nil
  end

  # DragonRuby's mruby indexes strings by byte; do not split UTF-8 glyphs.
  def editor_chars(text)
    bytes = text.to_s.bytes
    result = []
    i = 0
    while i < bytes.length
      lead = bytes[i]
      count = if lead < 128 then 1
              elsif lead >= 194 && lead <= 223 then 2
              elsif lead >= 224 && lead <= 239 then 3
              elsif lead >= 240 && lead <= 244 then 4
              else 0
              end
      valid = count > 0 && i + count <= bytes.length
      if valid && count > 1
        (1...count).each { |n| valid = false unless bytes[i + n] >= 128 && bytes[i + n] <= 191 }
      end
      if valid
        result << text[i, count]
        i += count
      else
        i += 1
      end
    end
    result
  end

  def editor_begin(field)
    value = @account_fields[field] || ''
    length = editor_chars(value).length
    if @editor_field != field
      @editor_field = field
      @editor_caret = length
      @editor_anchor = @editor_caret
      @editor_view_start = 0
      @editor_drag = false
    end
    @editor_caret = [[@editor_caret || length, 0].max, length].min
    @editor_anchor = [[@editor_anchor || @editor_caret, 0].max, length].min
    value
  end

  def editor_range
    [@editor_anchor, @editor_caret].minmax
  end

  def editor_clipboard_read
    $gtk.ffi_misc.getclipboard
  end

  def editor_clipboard_write(text)
    $gtk.ffi_misc.setclipboard(text) == true
  rescue
    false
  end

  def editor_replace(value, text, limit)
    first, last = editor_range
    chars = editor_chars(value)
    room = [limit - (chars.length - (last - first)), 0].max
    clean = []
    editor_chars(text.to_s).each do |char|
      next if char.ord < 32 || char.ord == 127
      # Account names and passwords never carry a space: typing one leaves an underscore.
      if (@editor_field == :username || @editor_field == :password) && (char == ' ' || char.bytes == [194, 160])
        char = '_'
      end
      if @editor_field == :username
        byte = char.bytes
        next unless byte.length == 1
        code = byte[0]
        char = (code + 32).chr if code >= 65 && code <= 90
        next unless (char >= 'a' && char <= 'z') || (char >= '0' && char <= '9') || char == '_'
      end
      break if clean.length >= room
      clean << char
    end
    value = chars[0...first].join + clean.join + chars[last..-1].to_a.join
    @editor_caret = first + clean.length
    @editor_anchor = @editor_caret
    value
  end

  def editor_command(value, command, limit, shift = false)
    first, last = editor_range
    chars = editor_chars(value)
    case command
    when :select_all
      @editor_anchor = 0
      @editor_caret = chars.length
    when :copy, :cut
      if first != last && editor_clipboard_write(chars[first...last].join) && command == :cut
        value = editor_replace(value, '', limit)
      end
    when :paste
      begin
        text = editor_clipboard_read
        value = editor_replace(value, text, limit) if text.is_a?(String)
      rescue
        # If clipboard access fails, leave the field and selection intact.
      end
    when :backspace
      @editor_anchor = first - 1 if first == last && first > 0
      value = editor_replace(value, '', limit) if @editor_anchor != @editor_caret
    when :delete
      @editor_anchor = last + 1 if first == last && last < chars.length
      value = editor_replace(value, '', limit) if @editor_anchor != @editor_caret
    when :left, :right, :home, :end
      pos = if command == :home
              0
            elsif command == :end
              chars.length
            elsif !shift && first != last
              command == :left ? first : last
            else
              @editor_caret + (command == :left ? -1 : 1)
            end
      @editor_caret = [[pos, 0].max, chars.length].min
      @editor_anchor = @editor_caret unless shift
    end
    value
  end

  def editor_update
    return if @account_request || !@account_focus
    value = editor_begin(@account_focus)
    limit = @account_focus == :email ? 254 : (@account_focus == :username ? ((@screen == :account_register || @screen == :auth_choice) ? 1024 : 2048) : 128)
    keys = @args.inputs.keyboard
    down = keys.key_down
    shortcut = down.control || keys.key_held.control || down.meta || keys.key_held.meta
    shift = down.shift || keys.key_held.shift
    if shortcut
      command = if down.a then :select_all
                elsif down.c then :copy
                elsif down.x then :cut
                elsif down.v then :paste
                end
      value = editor_command(value, command, limit) if command
    else
      command = if down.backspace then :backspace
                elsif down.delete then :delete
                elsif down.left then :left
                elsif down.right then :right
                elsif down.home then :home
                elsif down.end then :end
                end
      value = editor_command(value, command, limit, shift) if command
      @args.inputs.text.each { |text| value = editor_replace(value, text, limit) }
    end
    @account_fields[@account_focus] = value
  end

  def editor_width(text, size)
    return 0 if text.empty?
    return editor_chars(text).length * 6 * 2.0 if @editor_pixel_mode
    DR.calcstringbox(text, size_px: size, font: SnakeNestLocalization::FONT)[0]
  end

  # Horizontal scrolling keeps the caret visible without dropping text.
  # A masked field draws asterisks; the caller decides who wants that.
  def editor_draw(field, x, y, width, height, size, mask = false)
    y += (height - 10 * 2.0) / 2
    height = 10 * 2.0
    value = @account_fields[field] || ''
    chars = editor_chars(value)
    # Keep text, caret, hit testing and selection on the same font metrics.
    # An unsupported glyph makes the entire field use the previous font.
    @editor_pixel_mode = true
    focused = @account_focus == field
    editor_begin(field) if focused
    start = focused ? [[@editor_view_start || 0, 0].max, chars.length].min : 0
    caret = focused ? @editor_caret : 0
    start = caret if focused && start > caret
    start += 1 while focused && start < caret && editor_width(chars[start...caret].join, size) > width - 6
    finish = start
    finish += 1 while finish < chars.length && editor_width(chars[start..finish].join, size) <= width - 6
    @editor_view_start = start if focused

    if !@account_request && hit?(x, y, width, height)
      @account_focus = field
      editor_begin(field)
      now = Kernel.tick_count
      double = @editor_press_field == field && !@editor_press_tick.nil? &&
        now >= @editor_press_tick && now - @editor_press_tick <= EDITOR_DOUBLE_CLICK_TICKS
      if double
        # A double click takes the whole value, so typing replaces it.
        @editor_anchor = 0
        @editor_caret = chars.length
        @editor_drag = false
        @editor_press_tick = nil
        @editor_press_field = nil
      else
        # Recompute from the displayed segment, then pick the closest glyph boundary.
        mouse_x = @args.inputs.mouse.x - (x + EDITOR_TEXT_INSET)
        cursor = start
        (start...finish).each do |i|
          midpoint = (editor_width(chars[start...i].join, size) + editor_width(chars[start..i].join, size)) / 2.0
          break if mouse_x < midpoint
          cursor = i + 1
        end
        @editor_caret = cursor
        @editor_anchor = cursor
        @editor_drag = true
        @editor_press_tick = now
        @editor_press_field = field
      end
      focused = true
    elsif focused && @editor_drag && @args.inputs.mouse.key_held.left
      mouse_x = @args.inputs.mouse.x - (x + EDITOR_TEXT_INSET)
      cursor = start
      (start...finish).each do |i|
        midpoint = (editor_width(chars[start...i].join, size) + editor_width(chars[start..i].join, size)) / 2.0
        break if mouse_x < midpoint
        cursor = i + 1
      end
      cursor = [@editor_caret + 1, chars.length].min if mouse_x >= width - 4
      cursor = [@editor_caret - 1, 0].max if mouse_x < 0
      @editor_caret = cursor
    elsif focused && !@args.inputs.mouse.key_held.left
      @editor_drag = false
    end

    # Extend the flat middle of the supplied 99-pixel textbox without scaling
    # its one-pixel border away from the common game grid.
    path = 'sprites/nest/resources_68567c3/ui/textboxes/textbox_from_0_to_16_chars.png'
    unit = 2.0
    columns = [(width / unit).round, 2].max
    columns.times do |i|
      source = i == 0 ? 0 : (i == columns - 1 ? 98 : 1)
      scene_primitives << { x: x + i * unit, y: y, w: unit, h: height, path: path,
        source_x: source, source_y: 0, source_w: 1, source_h: 10, scale_quality_enum: 0 }
    end
    if focused
      first, last = editor_range
      left = [[first, start].max, finish].min
      right = [[last, start].max, finish].min
      if right > left
        sel_x = x + EDITOR_TEXT_INSET + editor_width(chars[start...left].join, size)
        sel_w = editor_width(chars[left...right].join, size)
        rect(sel_x, y + 2, sel_w, height - 4, [0, 95, 95])
      end
    end
    shown = chars[start...finish]
    shown = shown.map { '*' } if mask
    visible = shown.map { |char| card_glyph_position(char) ? char : '?' }.join
    if @editor_pixel_mode
      target = "nest_editor_#{field}".to_sym
      # The transparent pixel of the boot warm is dropped by the first real
      # field drawn into the target, mirroring the card targets.
      if @editor_targets_warm && @editor_targets_warm.delete(target)
        @args.outputs[target].primitives.clear
      end
      pixel_grid_text(target, visible, x + EDITOR_TEXT_INSET + editor_width(visible, size) / 2.0,
        y + (height - 8 * 2.0) / 2.0, width - 6, [0, 220, 220])
      scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: target, scale_quality_enum: 0 }
    else
      scene_primitives << { x: x + EDITOR_TEXT_INSET, y: y + (height + size) / 2, text: visible,
        font: SnakeNestLocalization::FONT, size_px: size, r: 0, g: 220, b: 220, primitive_marker: :label }
    end
    if focused && Kernel.tick_count % 60 < 30
      caret_x = x + EDITOR_TEXT_INSET + editor_width(chars[start...@editor_caret].join, size)
      # The top of the ink sits one game pixel under the top of its glyph
      # cell, which is itself one game pixel under the frame border.
      rect(caret_x, y + 4, EDITOR_CARET_W, EDITOR_CARET_H, [0, 255, 255])
    end
    @editor_pixel_mode = false
  end
end
