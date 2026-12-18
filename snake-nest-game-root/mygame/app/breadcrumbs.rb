# A vertical strip along the left edge. Glyphs rotate counterclockwise as a
# unit and their advance and click boxes run from the bottom toward the top.
module SnakeNestBreadcrumbs
  def breadcrumb_text(text, y, color)
    value = translate(text.to_s).gsub('—', '-').gsub('–', '-')
    chars = editor_chars(value).map { |c| card_glyph_position(c) ? c : '?' }
    chars.each_with_index do |char, i|
      src = card_glyph_position(char)
      scene_primitives << { x: 9, y: y + i * 12 - 2, w: 12, h: 16, angle: 90,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: src[0], source_y: 384 - src[1] - 8,
        source_w: 6, source_h: 8, r: color[0], g: color[1], b: color[2], scale_quality_enum: 0,
        semantic_text: i == 0 ? value : nil }
    end
  end

  # Three text colours and one for the arrows, straight from the swatches of the
  # drop: ui/text/breadcrumbs/text_color/{can_be_chosen,cant_be_chosen,hover}.png
  # and ui/text/breadcrumbs/arrow.png. Every arrow is the dim colour, whatever
  # the crumbs around it are.
  CRUMB_CAN = [0, 170, 170]
  CRUMB_CANT = [0, 85, 85]
  CRUMB_HOVER = [0, 255, 255]
  CRUMB_ARROW = [0, 85, 85]
  CRUMB_STRIP_W = 30

  def breadcrumb_hover?(y, height)
    mouse = @args && @args.inputs.mouse
    return false unless mouse
    mouse.x >= 0 && mouse.x < CRUMB_STRIP_W && mouse.y >= y && mouse.y < y + height
  end

  # A crumb leads somewhere only when it is above the screen of the strip. The
  # pause of a hunt is a state of its own: while it stands, neither SN nor PAUSE
  # MENU leads anywhere, so both of them read as "cant be chosen".
  def breadcrumb_clickable?(index, path)
    return false if index >= path.length - 1
    return false if @hunt_pause && path.length == 2 && path[1][0] == Main::PAUSE_CRUMB
    true
  end

  # Breadcrumbs never take part in the screen transition fade: they are drawn
  # into their own list and composited above the fade, so opening a screen from
  # the strip does not make the strip itself vanish.
  def breadcrumb_overlay(interactive)
    @scene_primitive_target = []
    breadcrumbs(interactive)
    primitives = @scene_primitive_target
    @scene_primitive_target = nil
    snap_scene_primitives(primitives)
    primitives
  end

  def breadcrumbs(interactive)
    return if @screen == :quit
    path = breadcrumb_path
    # Reserve the bottom 16 pixels for the always-visible version stamp. The
    # plate is solid black: a translucent strip let the scenery of the screen
    # below read through the crumbs, which made the text hard to pick out.
    rect(0, 16, CRUMB_STRIP_W, 704, [0, 0, 0], 255)
    y = 18
    path.each_with_index do |entry, index|
      title, destination = entry
      text = translate(title)
      height = editor_chars(text).length * 12
      link = breadcrumb_clickable?(index, path)
      colour = if !link
                 CRUMB_CANT
               elsif breadcrumb_hover?(y, height)
                 CRUMB_HOVER
               else
                 CRUMB_CAN
               end
      breadcrumb_text(text, y, colour)
      breadcrumb_navigate(destination) if interactive && link && hit?(0, y, CRUMB_STRIP_W, height)
      y += height
      if index < path.length - 1
        breadcrumb_text(' > ', y, CRUMB_ARROW)
        y += 36
      end
    end
  end
end
