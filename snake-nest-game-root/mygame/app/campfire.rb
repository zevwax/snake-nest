# The campfire of the resources drop: one GIF of twenty frames, 48x72 each and
# 50 ms per frame. DragonRuby does not play a GIF, so tools/gif_frames.py splits
# it into 00.png..19.png and the game picks the frame by tick: at the fixed
# 60 Hz three ticks make a frame and sixty ticks make the whole loop.
#
# The drop asks for the fire in two places: the pause of the hunt, above its
# labels and buttons, and the REMOVE CARD encounter, where the slot a card is
# burned in stands on the fire itself.
module SnakeNestCampfire
  CAMPFIRE_PATH = 'sprites/nest/screens/other/campfire/'.freeze
  CAMPFIRE_FRAMES = 20
  CAMPFIRE_FRAME_TICKS = 3
  CAMPFIRE_ART_W = 48
  CAMPFIRE_ART_H = 72

  def campfire_frame_name_for(tick)
    ((tick.to_i / CAMPFIRE_FRAME_TICKS) % CAMPFIRE_FRAMES).to_s.rjust(2, '0')
  end

  def campfire_frame_name
    campfire_frame_name_for(Kernel.tick_count)
  end

  # One art pixel is two screen pixels, like every other sprite of the game, so
  # the fire covers 96x144 and the caller passes the same scale only when it
  # wants the default.
  def campfire(x, y, scale = Main::PIXEL_X)
    scene_primitives << { x: x, y: y, w: CAMPFIRE_ART_W * scale, h: CAMPFIRE_ART_H * scale,
                         path: CAMPFIRE_PATH + campfire_frame_name + '.png', scale_quality_enum: 0 }
  end
end
