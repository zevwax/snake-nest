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
# drawn the same way: one plain path, nothing locked, no work of its own.
module SnakeNestCampfire
  CAMPFIRE_PATH = 'sprites/nest/campfire/'
  CAMPFIRE_FRAMES = 20
  CAMPFIRE_FRAME_TICKS = 3
  CAMPFIRE_ART_W = 48
  CAMPFIRE_ART_H = 72
  # The flame of the burning token is the same art of the drop, framed tighter,
  # and every build already draws it. It is the last fire the game falls back
  # to, so the pause and the remove screen never show the checkerboard of a
  # missing sprite where the fire should be.
  CAMPFIRE_STANDIN_PATH = 'sprites/nest/resources_0e32418/fire/'
  CAMPFIRE_STANDIN_FRAMES = 10

  def campfire_frame_index(tick)
    (tick.to_i / CAMPFIRE_FRAME_TICKS) % CAMPFIRE_FRAMES
  end

  def campfire_frame_name_for(tick)
    campfire_frame_index(tick).to_s.rjust(2, '0')
  end

  def campfire_frame_name
    campfire_frame_name_for(Kernel.tick_count)
  end

  # A frame is drawn only from a file that is on the disk and, when the engine
  # can be asked at all, that the engine itself reports as a sprite it can load.
  # The palette copy comes first, the plain frame of the drop in the documented
  # colours second, and the flame of the token when a build has neither.
  # The answer is kept per frame: twenty short questions in a whole session.
  def campfire_frame_path(index)
    @campfire_frame_paths ||= {}
    cached = @campfire_frame_paths[index]
    return cached[0] if cached
    plain = "#{CAMPFIRE_PATH}#{index.to_s.rjust(2, '0')}.png"
    shifted = hue_shift_asset_path(plain)
    path, locked =
      if shifted != plain && campfire_drawable?(shifted)
        [shifted, false]
      elsif campfire_drawable?(plain)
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
    "#{CAMPFIRE_STANDIN_PATH}#{(index % CAMPFIRE_STANDIN_FRAMES).to_s.rjust(2, '0')}.png"
  end

  def campfire_drawable?(path)
    return true if $gtk.nil?
    return false unless campfire_on_disk?(path)
    return true unless campfire_engine_answers?
    campfire_sprite?(path)
  end

  def campfire_on_disk?(path)
    return true if $gtk.nil?
    !$gtk.stat_file(path).nil?
  rescue StandardError
    false
  end

  # DragonRuby reports the size of a sprite it can load and 0x0 of one it
  # cannot, which is the only way to know that the picture behind a path is
  # really there. A build whose question is answered with 0x0 for art that is on
  # the screen of every battle cannot answer it at all, and then the files on
  # the disk are the whole answer.
  def campfire_engine_answers?
    return @campfire_engine_answers unless @campfire_engine_answers.nil?
    return true if $gtk.nil?
    return false unless $gtk.respond_to?(:get_sprite_rect)
    @campfire_engine_answers = campfire_sprite?("#{CAMPFIRE_STANDIN_PATH}00.png")
  end

  def campfire_sprite?(path)
    rect = $gtk.get_sprite_rect(path)
    !rect.nil? && rect.w.to_i.positive? && rect.h.to_i.positive?
  rescue StandardError
    false
  end

  # One art pixel is two screen pixels, like every other sprite of the game, so
  # the fire covers 96x144 and the caller passes the same scale only when it
  # wants the default.
  def campfire(x, y, scale = Main::PIXEL_X)
    campfire_report
    index = campfire_frame_index(Kernel.tick_count)
    primitive = { x: x, y: y, w: CAMPFIRE_ART_W * scale, h: CAMPFIRE_ART_H * scale,
                  path: campfire_frame_path(index), scale_quality_enum: 0 }
    primitive[:hue_locked] = true if campfire_frame_locked?(index)
    scene_primitives << primitive
  end

  # One line in the boot log the first time a fire is drawn: which file the
  # pause and the remove screen take their frame from and what the engine said
  # about the flame of the token, the palette copy and the plain frame. A build
  # that shows the checkerboard again can then be read instead of guessed at.
  def campfire_report
    return if @campfire_reported
    @campfire_reported = true
    return if $gtk.nil?
    plain = "#{CAMPFIRE_PATH}00.png"
    shifted = hue_shift_asset_path(plain)
    words = ["SNAKE NEST FIRE draws=#{campfire_frame_path(0)}",
             "engine=#{campfire_engine_answers? ? 'answers' : 'silent'}",
             "flame=#{campfire_sprite?("#{CAMPFIRE_STANDIN_PATH}00.png") ? 'ok' : 'no'}",
             "hue=#{campfire_sprite?(shifted) ? 'ok' : 'no'}",
             "plain=#{campfire_sprite?(plain) ? 'ok' : 'no'}"]
    SnakeNestBoot.mark(words.join(' '))
  rescue StandardError
    nil
  end
end
