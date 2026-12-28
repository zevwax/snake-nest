# Music sequence and boss transitions from resources/audio/music/info.txt.
# The menus have their own theme from resources/screens/main_menu: the intro
# plays once, then the loop track carries the menu for ever.
module SnakeNestMusic
  # Campfire, Rattlesnake, Jesse Gallagher - Maestro Tlakaelel, in that order and
  # for ever; the boss track replaces them only while the boss round lasts.
  MUSIC_TRACKS = ['sounds/music/Campfire.mp3', 'sounds/music/Rattlesnake.mp3',
                  'sounds/music/Jesse_Gallagher_Maestro_Tlakaelel.mp3']
  AFTER_BOSS_TRACK = 2
  # Rattlesnake sits twice as loud in the mix as the rest of the playlist,
  # so the track itself is turned down by half wherever it plays; every
  # other track keeps the music channel's gain untouched.
  MUSIC_GAIN_FACTORS = { 'sounds/music/Rattlesnake.mp3' => 0.5 }.freeze
  BOSS_MUSIC = ['sounds/music/The_Wick.mp3', 'sounds/music/Authentic.mp3']
  MENU_MUSIC_INTRO = 'sounds/music/veron_main_menu_theme_intro.mp3'
  MENU_MUSIC_LOOP = 'sounds/music/veron_main_menu_theme_loop.mp3'
  MENU_MUSIC_SCREENS = [:auth_choice, :sn_menu, :menu, :credits, :play, :difficulty, :deck, :glossary,
                        :voucher_top, :online, :settings, :sound_settings, :video_settings,
                        :account_settings, :account_devices, :accounts, :account_login,
                        :account_password, :account_register, :account_loading, :run_victory].freeze
  MUSIC_FADE_TICKS = 60

  def update_audio_background
    @args.audio[:theme] ||= { input: 'sounds/ambient/ambient.mp3', looping: true, gain: volume_gain(:ambient) }
    @args.audio[:theme][:gain] = volume_gain(:ambient)
    music_update
  end

  def volume_for(channel)
    if channel == :master
      @master_volume || Main::DEFAULT_VOLUMES[:master]
    elsif channel == :music
      @music_volume || Main::DEFAULT_VOLUMES[:music]
    elsif channel == :ambient
      @ambient_volume || Main::DEFAULT_VOLUMES[:ambient]
    else
      @sfx_volume || Main::DEFAULT_VOLUMES[:effects]
    end
  end

  # Master scales every channel: each slider keeps its own level and the master
  # decides how loud the sum of them is.
  def volume_gain(channel)
    volume_for(channel) / 100.0 * (volume_for(:master) / 100.0)
  end

  def volume_set(channel, value)
    change_volume(channel, value.to_i - volume_for(channel))
  end

  # Sound screen geometry: one column per channel, the track on top and the
  # editable percentage under it, with the channel name below the field.
  VOLUME_COLUMNS = [[:master, 245, 'MASTER'], [:music, 505, 'MUSIC'],
    [:effects, 765, 'SOUND EFFECTS'], [:ambient, 1025, 'AMBIENT']]
  VOLUME_TRACK_Y = 200
  VOLUME_TRACK_W = 56
  VOLUME_TRACK_H = 260
  VOLUME_FIELD_W = 76
  VOLUME_FIELD_H = 34
  VOLUME_FIELD_GAP = 50
  VOLUME_TITLE_GAP = 33

  def volume_field_box(x, track_y = VOLUME_TRACK_Y)
    [x + VOLUME_TRACK_W / 2 - VOLUME_FIELD_W / 2, track_y - VOLUME_FIELD_GAP]
  end

  # Vertical mixer: the top of the track is 100%, the bottom is silence.
  # Pressing anywhere on the track snaps the handle under the cursor, and the
  # handle keeps following the cursor while the button stays down, even when the
  # cursor leaves the track. Values are rounded to 5%.
  def volume_slider(x, y, w, h, channel, title)
    value = volume_for(channel)
    mouse = @args.inputs.mouse
    left = mouse.buttons.left
    inside = mouse.x >= x - 20 && mouse.x <= x + w + 20 && mouse.y >= y - 12 && mouse.y <= y + h + 12
    if left.click && inside
      @volume_grab = channel
      play_card_sound if channel == :effects
    end
    if @volume_grab == channel
      # `click` is only true on the press frame; the drag follows `held`, which
      # carries the live cursor, and the release point is applied on the up frame.
      point = left.held || left.up
      if point
        level = ((point.y - y).to_f / h * 100).round
        level = [[level, 0].max, 100].min
        level = (level / 5) * 5
        if level != value
          volume_set(channel, level)
          value = volume_for(channel)
        end
      end
      @volume_grab = nil unless left.held
    end
    rect(x, y, w, h, [0, 26, 26])
    border(x, y, w, h, [0, 120, 120])
    fill = (h * value / 100.0).round
    rect(x + 3, y + 3, w - 6, [fill - 6, 0].max, [0, 190, 190], 210) if fill > 6
    4.times do |i|
      line_y = y + (h * (i + 1) / 5.0).round
      rect(x + 4, line_y, w - 8, 1, [0, 80, 80])
    end
    thumb = [[y + fill, y + 6].max, y + h - 6].min
    rect(x - 10, thumb - 4, w + 20, 9, [0, 255, 255])
    rect(x - 10, thumb - 4, w + 20, 9, [255, 255, 255], 60)
    box_x, box_y = volume_field_box(x, y)
    volume_percent_field(channel, box_x, box_y)
    label(x + w / 2, box_y - VOLUME_TITLE_GAP, title, 17, [0, 220, 220], 1)
  end

  # The percentage is a field, not a caption: it shows the handle position, and
  # a typed number moves the handle. Focus comes from a click on the box.
  def volume_percent_field(channel, x, y)
    focused = @volume_edit == channel
    text = focused ? (@volume_edit_text || '') : volume_for(channel).to_s
    rect(x, y, VOLUME_FIELD_W, VOLUME_FIELD_H, focused ? [0, 44, 44] : [0, 26, 26])
    border(x, y, VOLUME_FIELD_W, VOLUME_FIELD_H, focused ? [0, 255, 255] : [0, 120, 120])
    label(x + VOLUME_FIELD_W / 2, y + VOLUME_FIELD_H - 4, text.to_s + '%', 20, [0, 255, 255], 1)
  end

  # Keyboard and focus for the percentage fields. Runs before the sliders so a
  # click outside the focused box commits it and still reaches the track.
  def volume_edit_update
    mouse = @args.inputs.mouse
    if mouse.click
      hit = nil
      VOLUME_COLUMNS.each do |channel, column_x, _title|
        x, y = volume_field_box(column_x)
        hit = channel if mouse.x >= x && mouse.x <= x + VOLUME_FIELD_W && mouse.y >= y && mouse.y <= y + VOLUME_FIELD_H
      end
      if hit
        @volume_edit = hit
        @volume_edit_text = volume_for(hit).to_s
        @volume_edit_fresh = true
        DR.start_text_input
      else
        volume_edit_stop
      end
      return true
    end
    return false unless @volume_edit
    down = @args.inputs.keyboard.key_down
    text = (@volume_edit_text || '').to_s
    text = text[0...-1].to_s if down.backspace && !text.empty?
    @volume_edit_fresh = false if down.backspace
    @args.inputs.text.each do |chunk|
      editor_chars(chunk).each do |char|
        next unless char >= '0' && char <= '9'
        if @volume_edit_fresh
          text = ''
          @volume_edit_fresh = false
        end
        text += char if text.length < 3
      end
    end
    @volume_edit_text = text
    unless text.empty?
      level = [[text.to_i, 0].max, 100].min
      volume_set(@volume_edit, level) if level != volume_for(@volume_edit)
    end
    volume_edit_stop if down.enter || down.kp_enter || down.escape
    true
  end

  def volume_edit_stop
    DR.stop_text_input
    @volume_edit = nil
    @volume_edit_text = nil
    @volume_edit_fresh = false
  end

  def volume_mixer_columns
    VOLUME_COLUMNS.each do |channel, x, title|
      volume_slider(x, VOLUME_TRACK_Y, VOLUME_TRACK_W, VOLUME_TRACK_H, channel, title)
    end
  end

  def music_boss_active?
    return false unless @boss_battle
    destination = @transition && @transition[:to]
    return destination == :battle if destination
    @screen == :battle
  end

  # The boss round picks one of its two tracks - The Wick or Authentic - with an
  # even chance, and keeps it for the whole round.
  def music_boss_track
    @music_boss_track ||= BOSS_MUSIC.sample
  end

  def music_gain_factor(track)
    MUSIC_GAIN_FACTORS[track] || 1.0
  end

  def music_track_gain(track)
    volume_gain(:music) * music_gain_factor(track)
  end

  def music_start_track(index, boss)
    @music_track_index = index unless boss
    track = boss ? music_boss_track : MUSIC_TRACKS[index]
    @args.audio[:music] = { input: track, looping: boss, gain: music_track_gain(track) }
  end

  # Outside the hunt the menus carry their own theme. The transition's
  # destination already counts, so the theme starts fading in as the menu
  # arrives instead of a scene later.
  def music_menu_active?
    screen = (@transition && @transition[:to]) || @screen
    MENU_MUSIC_SCREENS.include?(screen)
  end

  def music_start_menu_track(looping)
    @args.audio[:music] = { input: looping ? MENU_MUSIC_LOOP : MENU_MUSIC_INTRO,
      looping: looping, gain: volume_gain(:music) }
  end

  def music_start_desired(desired, after_boss)
    if desired == :menu
      music_start_menu_track(false)
    elsif desired == :boss
      music_start_track(0, true)
    else
      # After a boss the playlist resumes at Maestro Tlakaelel, then loops the
      # three tracks from Campfire again.
      music_start_track(after_boss ? AFTER_BOSS_TRACK : 0, false)
    end
  end

  def music_update
    boss = music_boss_active?
    desired = boss ? :boss : (music_menu_active? ? :menu : :normal)
    if @music_mode.nil?
      @music_mode = desired
      music_start_desired(desired, false)
    end
    if @music_mode != desired
      after_boss = @music_mode == :boss
      @music_fade ||= MUSIC_FADE_TICKS
      @music_fade -= 1
      track = @args.audio[:music]
      track[:gain] = music_track_gain(track[:input]) * @music_fade / MUSIC_FADE_TICKS if track
      if @music_fade <= 0 || !track
        @music_mode = desired
        @music_fade = nil
        music_start_desired(desired, after_boss)
      end
    else
      @music_fade = nil
      if !@args.audio[:music]
        if @music_mode == :menu
          # The intro has ended (or the loop was stopped): the loop track
          # takes over at once and then plays for ever.
          music_start_menu_track(true)
        else
          music_start_track(@music_mode == :normal ? ((@music_track_index || 0) + 1) % MUSIC_TRACKS.length : 0, @music_mode == :boss)
        end
      end
      @args.audio[:music][:gain] = music_track_gain(@args.audio[:music][:input])
    end
  end
end
