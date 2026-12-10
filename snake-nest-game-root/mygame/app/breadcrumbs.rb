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

  # Breadcrumbs never take part in the screen transition fade: they are drawn
  # into their own list and composited above the fade, so opening a screen from
  # the strip does not make the strip itself vanish.
  def breadcrumb_overlay(interactive)
    @scene_primitive_target = []
    breadcrumbs(interactive) unless [:battle, :online_battle].include?(@screen)
    primitives = @scene_primitive_target
    @scene_primitive_target = nil
    snap_scene_primitives(primitives)
    primitives
  end

  def breadcrumbs(interactive)
    return if @screen == :quit
    path = breadcrumb_path
    # Reserve the bottom 16 pixels for the always-visible version stamp.
    rect(0, 16, 30, 704, [0, 12, 12], 235)
    y = 18
    path.each_with_index do |entry, index|
      title, destination = entry
      text = translate(title)
      height = editor_chars(text).length * 12
      breadcrumb_text(text, y, index == path.length - 1 ? [0, 220, 220] : [0, 150, 150])
      breadcrumb_navigate(destination) if interactive && index < path.length - 1 && hit?(0, y, 30, height)
      y += height
      if index < path.length - 1
        breadcrumb_text(' > ', y, [0, 130, 130])
        y += 36
      end
    end
  end
end
