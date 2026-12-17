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

  def campfire_frame_index(tick)
    (tick.to_i / CAMPFIRE_FRAME_TICKS) % CAMPFIRE_FRAMES
  end

  def campfire_frame_name_for(tick)
    campfire_frame_index(tick).to_s.rjust(2, '0')
  end

  def campfire_frame_name
    campfire_frame_name_for(Kernel.tick_count)
  end

  # The fire is red art, so the hue tool pre-rotates every frame into the folder
  # of the palette the screen wears. That swap happens in the sprite pass, after
  # the primitive is built, and it is the only thing that ever decides which
  # copy is drawn: a build whose palette folder lacks a frame, or one that was
  # running while the frames arrived, ends up with the checkerboard of a missing
  # sprite where the fire should be. The fire therefore picks a frame it has
  # seen on the disk itself, the palette copy first and the plain art of the
  # drop second, and locks the primitive so the sprite pass leaves the checked
  # path alone. Same rule as the wordmark of the main menu.
  def campfire_frame_path(index)
    @campfire_frame_paths ||= {}
    return @campfire_frame_paths[index] if @campfire_frame_paths.key?(index)
    plain = "#{CAMPFIRE_PATH}#{index.to_s.rjust(2, '0')}.png"
    shifted = hue_shift_asset_path(plain)
    path = if shifted != plain && sprite_file?(shifted)
             shifted
           elsif sprite_file?(plain)
             plain
           else
             plain
           end
    puts "[campfire] #{plain} is missing from this build" if !$gtk.nil? && !sprite_file?(plain)
    # DragonRuby caches a failed lookup too, so the record of the frame is
    # dropped once: the fire is read from the disk again even in a client that
    # was already running when the frames landed.
    campfire_reset_sprite(path)
    @campfire_frame_paths[index] = path
  end

  def campfire_reset_sprite(path)
    return if $gtk.nil? || !$gtk.respond_to?(:reset_sprite)
    $gtk.reset_sprite(path, log: false)
  rescue StandardError
    nil
  end

  # One art pixel is two screen pixels, like every other sprite of the game, so
  # the fire covers 96x144 and the caller passes the same scale only when it
  # wants the default.
  def campfire(x, y, scale = Main::PIXEL_X)
    index = campfire_frame_index(Kernel.tick_count)
    scene_primitives << { x: x, y: y, w: CAMPFIRE_ART_W * scale, h: CAMPFIRE_ART_H * scale,
                         path: campfire_frame_path(index), hue_locked: true, scale_quality_enum: 0 }
  end
end
