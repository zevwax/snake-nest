# Music sequence and boss transitions from resources/audio/music/info.txt.
module SnakeNestMusic
  MUSIC_TRACKS = ['sounds/music/Rattlesnake.mp3', 'sounds/music/Jesse_Gallagher_Maestro_Tlakaelel.mp3']
  BOSS_MUSIC = 'sounds/music/The_Wick.mp3'
  MUSIC_FADE_TICKS = 60

  def update_audio_background
    @args.audio[:theme] ||= { input: 'sounds/ambient/ambient.mp3', looping: true, gain: (@ambient_volume || 25) / 100.0 }
    @args.audio[:theme][:gain] = (@ambient_volume || 25) / 100.0
    music_update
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
      looping: boss, gain: (@music_volume || 0) / 100.0 }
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
      track[:gain] = (@music_volume || 0) / 100.0 * @music_fade / MUSIC_FADE_TICKS if track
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
      @args.audio[:music][:gain] = (@music_volume || 0) / 100.0
    end
  end
end
