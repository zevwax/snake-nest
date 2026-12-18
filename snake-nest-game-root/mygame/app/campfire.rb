# The campfire of the resources drop: one GIF of twenty frames, 48x72 each and
# 50 ms per frame. DragonRuby does not play a GIF, so tools/gif_frames.py splits
# it into 00.png..19.png and the game picks the frame by tick: at the fixed
# 60 Hz three ticks make a frame and sixty ticks make the whole loop.
#
# The drop asks for the fire in two places: the pause of the hunt, above its
# labels and buttons, and the REMOVE CARD encounter, where the slot a card is
# burned in stands on the fire itself.
#
# The frames sit in sprites/nest/campfire/, in a folder of their own and not
# under the screens/ tree of the drop: the fire is red art, so the hue tool
# pre-rotates every frame into sprites/nest/hue<shift>/ and the sprite pass
# swaps the plain path for the copy of the palette the screen wears. Every
# sprite of the game that the pass swaps lives in a folder of its own under
# sprites/nest - cards/, pixel_grid/, logo/, resources_<hash>/ - and the fire is
# drawn the same way: a plain path, no work of its own.
#
# Nothing here touches the engine's sprite cache: no $gtk.reset_sprite and no
# $gtk.get_sprite_rect, before or after a draw. Both were tried and both are what
# left the checkerboard on the pause: the engine writes what it is asked into the
# cache, and the fire was the only sprite of the game that asked.
module SnakeNestCampfire
  CAMPFIRE_PATH = 'sprites/nest/campfire/'
  CAMPFIRE_FRAMES = 20
  CAMPFIRE_FRAME_TICKS = 3
  CAMPFIRE_ART_W = 48
  CAMPFIRE_ART_H = 72
  # The flames of the art do not fill the frame: the opaque rows are 21..70 of
  # 72, so what a player sees starts 4 pixels above the bottom of the sprite and
  # is 98 tall at the game's 2x scale. A screen that centres the fire centres
  # these flames, and this is the distance from their middle to the sprite's
  # bottom.
  CAMPFIRE_VISUAL_MIDDLE = 4 + 98 / 2
  # The flame of the burning token is the same art of the drop, framed tighter,
  # and every build already draws it. It is the last fire the game falls back
  # to, so the pause and the remove screen never show the checkerboard of a
  # missing sprite where the fire should be.
  CAMPFIRE_STANDIN_PATH = 'sprites/nest/resources_0e32418/fire/'
  CAMPFIRE_STANDIN_FRAMES = 10

  # mruby - and the engine is mruby - divides two Integers into a Float: 7 / 3 is
  # 2.333. A frame name built from that quotient is "2.333", the file of that
  # name does not exist, and the fire becomes the checkerboard of a missing
  # sprite. Integer#div keeps the frame a whole number, exactly as the frame of
  # the map's route lines is cut, and the name is cut to an Integer once more so
  # that nothing of the sort can ever reach a path.
  def campfire_frame_index(tick)
    tick.to_i.div(CAMPFIRE_FRAME_TICKS) % CAMPFIRE_FRAMES
  end

  def campfire_frame_name_for(tick)
    campfire_frame_index(tick).to_i.to_s.rjust(2, '0')
  end

  def campfire_frame_name
    campfire_frame_name_for(Kernel.tick_count)
  end

  # A frame is a plain path, the same way every other sprite of the game is a
  # plain path: the palette copy of the drop's frame when the pass has one, the
  # drop's own red art locked to its documented colours when it has not, and the
  # flame of the burning token when the campfire art is not part of the build at
  # all. The answer comes from the files on the disk and from nowhere else, which
  # is exactly how the wordmark of the menu is drawn - and the fire was the only
  # sprite of the game that asked the engine about itself first, with
  # get_sprite_rect (and, before that, reset_sprite). The engine records whatever
  # it answers in its sprite cache, and a fire that was quizzed before its first
  # draw came out as the missing-sprite checkerboard on the pause and on the
  # remove screen while the twenty frames sat on the disk and the battle drew the
  # same art of the drop ten times a second.
  def campfire_frame_path(index)
    index = index.to_i
    @campfire_frame_paths ||= {}
    cached = @campfire_frame_paths[index]
    return cached[0] if cached
    plain = "#{CAMPFIRE_PATH}#{index.to_s.rjust(2, '0')}.png"
    shifted = hue_shift_asset_path(plain)
    path, locked =
      if shifted != plain && campfire_on_disk?(shifted)
        [shifted, false]
      elsif campfire_on_disk?(plain)
        [plain, true]
      else
        [campfire_standin_path(index), false]
      end
    @campfire_frame_paths[index] = [path, locked]
    path
  end

  # The plain frame is the only one the sprite pass would change: it is red art
  # with no copy to swap to, so the primitive says that its colours are final.
  # The palette copy and the flame of the token are paths the pass leaves alone
  # on its own.
  def campfire_frame_locked?(index)
    campfire_frame_path(index)
    cached = @campfire_frame_paths[index]
    cached ? cached[1] : false
  end

  def campfire_standin_path(index)
    "#{CAMPFIRE_STANDIN_PATH}#{(index.to_i % CAMPFIRE_STANDIN_FRAMES).to_s.rjust(2, '0')}.png"
  end

  # A file is there when the engine says the path is a regular file. Nothing here
  # asks the engine to load the picture: a query is a cache record, and a draw is
  # the only thing that may write one.
  def campfire_on_disk?(path)
    return true if $gtk.nil?
    return false unless $gtk.respond_to?(:stat_file)
    info = $gtk.stat_file(path)
    return false if info.nil?
    return true unless info.respond_to?(:file_type)
    info.file_type.to_s == 'regular'
  rescue StandardError
    false
  end

  # One art pixel is two screen pixels, like every other sprite of the game, so
  # the fire covers 96x144 and the caller passes the same scale only when it
  # wants the default.
  def campfire(x, y, scale = Main::PIXEL_X)
    index = campfire_frame_index(Kernel.tick_count)
    campfire_report(index)
    primitive = { x: x, y: y, w: CAMPFIRE_ART_W * scale, h: CAMPFIRE_ART_H * scale,
                  path: campfire_frame_path(index), scale_quality_enum: 0 }
    primitive[:hue_locked] = true if campfire_frame_locked?(index)
    scene_primitives << primitive
  end

  # One line in the boot log the first time a fire is drawn: which file the
  # pause and the remove screen take their frame from and which of the three the
  # build carries. A build that shows the checkerboard again can then be read
  # instead of guessed at.
  def campfire_report(index = 0)
    return if @campfire_reported
    @campfire_reported = true
    return if $gtk.nil?
    plain = "#{CAMPFIRE_PATH}00.png"
    shifted = hue_shift_asset_path(plain)
    words = ["SNAKE NEST FIRE draws=#{campfire_frame_path(index)}",
             "hue=#{campfire_on_disk?(shifted) ? 'on disk' : 'missing'}",
             "plain=#{campfire_on_disk?(plain) ? 'on disk' : 'missing'}",
             "flame=#{campfire_on_disk?("#{CAMPFIRE_STANDIN_PATH}00.png") ? 'on disk' : 'missing'}"]
    SnakeNestBoot.mark(words.join(' '))
  rescue StandardError
    nil
  end
end
