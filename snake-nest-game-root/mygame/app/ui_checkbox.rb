# The checkboxes of the resources drop: a 12x12 glyph per state. The regular
# set has enabled and disabled boxes, each checked or unchecked, plus a hover
# frame; the eye set is the password toggle and only exists enabled.
module SnakeNestUiCheckbox
  CHECKBOX_PX = 12
  # One art pixel is two screen pixels, the rule every sprite of the game
  # follows: the 12x12 box of the drop is drawn at 24x24, the size the password
  # eye has always used.
  CHECKBOX_SCALE = 2
  CHECKBOX_DIR = 'sprites/nest/ui/checkboxes/'

  def checkbox_size
    CHECKBOX_PX * CHECKBOX_SCALE
  end

  def checkbox_hovered?(x, y)
    size = checkbox_size
    @args.inputs.mouse.x.between?(x, x + size - 1) && @args.inputs.mouse.y.between?(y, y + size - 1)
  end

  def checkbox_art(checked, hover, enabled, kind)
    if kind == :eye
      return checked ? (hover ? 'checked_hover' : 'checked') : (hover ? 'unchecked_hover' : 'unchecked')
    end
    return checked ? 'disabled_checked' : 'disabled_unchecked' unless enabled
    return checked ? (hover ? 'enabled_checked_hover' : 'enabled_checked') : (hover ? 'enabled_unchecked_hover' : 'enabled_unchecked')
  end

  # Draws the box and reports a click on it. The caller keeps its own state, so
  # a checkbox can drive a password eye as well as a settings switch.
  def checkbox(x, y, checked, enabled = true, kind = :regular)
    size = checkbox_size
    hover = enabled && checkbox_hovered?(x, y)
    folder = kind == :eye ? 'eye' : 'regular'
    scene_primitives << { x: x, y: y, w: size, h: size,
                          path: "#{CHECKBOX_DIR}#{folder}/#{checkbox_art(checked, hover, enabled, kind)}.png",
                          scale_quality_enum: 0 }
    enabled && hover && @click ? true : false
  end
end
