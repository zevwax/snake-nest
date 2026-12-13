# Music sequence and boss transitions from resources/audio/music/info.txt.
module SnakeNestMusic
  MUSIC_TRACKS = ['sounds/music/Rattlesnake.mp3', 'sounds/music/Jesse_Gallagher_Maestro_Tlakaelel.mp3']
  BOSS_MUSIC = 'sounds/music/The_Wick.mp3'
  MUSIC_FADE_TICKS = 60

  def update_audio_background
    @args.audio[:theme] ||= { input: 'sounds/ambient/ambient.mp3', looping: true, gain: volume_gain(:ambient) }
    @args.audio[:theme][:gain] = volume_gain(:ambient)
    music_update
  end

  def volume_for(channel)
    if channel == :master
      @master_volume || 100
    elsif channel == :music
      @music_volume || 0
    elsif channel == :ambient
      @ambient_volume || 25
    else
      @sfx_volume || 100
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
    label(x + w / 2, y + h + 48, title, 17, [0, 220, 220], 1)
    label(x + w / 2, y + h + 22, "#{value}%", 20, [0, 220, 220], 1)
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
  end

  def music_boss_active?
    return false unless @boss_battle
    destination = @transition && @transition[:to]
    return destination == :battle if destination
    @screen == :battle
  end

  def music_start_track(index, boss)
    @music_track_index = index unless boss
    @args.audio[:music] = { input: boss ? BOSS_MUSIC : MUSIC_TRACKS[index],
      looping: boss, gain: volume_gain(:music) }
  end

  def music_update
    boss = music_boss_active?
    if @music_mode.nil?
      @music_mode = boss ? :boss : :normal
      music_start_track(0, boss)
    end
    desired = boss ? :boss : :normal
    if @music_mode != desired
      @music_fade ||= MUSIC_FADE_TICKS
      @music_fade -= 1
      track = @args.audio[:music]
      track[:gain] = volume_gain(:music) * @music_fade / MUSIC_FADE_TICKS if track
      if @music_fade <= 0 || !track
        @music_mode = desired
        @music_fade = nil
        # After a boss, the second track begins from the start.
        music_start_track(desired == :normal ? 1 : 0, desired == :boss)
      end
    else
      @music_fade = nil
      if !@args.audio[:music]
        music_start_track(@music_mode == :normal ? ((@music_track_index || 0) + 1) % 2 : 0, @music_mode == :boss)
      end
      @args.audio[:music][:gain] = volume_gain(:music)
    end
  end
end
