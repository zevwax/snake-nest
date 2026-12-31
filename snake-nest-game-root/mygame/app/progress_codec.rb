# Serialize DragonRuby's primitive game state without evaluating saved code.
# Symbols and hash keys are tagged explicitly so combat state round-trips.
module SnakeNestProgressCodec
  PROGRESS_FIELDS = [
    :foils, :equipped, :glossary_seen, :glossary_online_new, :bonus_new_ids, :immortal_voucher_indices, :glitch_reward_granted, :suspended_foils, :music_volume, :sfx_volume, :master_volume, :language,
    :completed_runs, :run_counted, :counted_match_token, :started_battles, :counted_started_match_token, :difficulty, :master_unlocked, :rank, :run_difficulty, :run_promotion, :location_number, :run_endless,
    :run_deck, :run_earned_foils, :run_staked_indices, :run_hue_shifts, :encounter, :run_battles_fought, :boss_battle, :fangs, :map,
    :player, :enemy, :hand, :draw, :discard, :player_hp, :enemy_hp, :battle_health_version, :battle_player_base_hp, :battle_player_perm_hp, :battle_enemy_base_hp, :battle_enemy_perm_hp,
    :enemy_energy, :enemy_fangs, :enemy_discard, :enemy_draw, :enemy_hand, :turn, :energy, :hacker_autoplay_done,
    :selected, :message, :animation_queue, :animation, :battle_outcome, :wounds,
    :dying, :record_wounds, :hp_pulse, :shop_offers, :shop_after_boss,
    :bonus_type, :bonus_return, :bonus_selected, :bonus_page, :bonus_message,
    :bonus_choices, :bonus_slots, :result_title, :result_text, :screen, :resume_screen,
    :net_token, :net_view, :net_visual, :net_history_due, :net_history_retry,
    :net_searching, :net_leaving, :net_message, :net_next_poll, :net_op, :net_selected, :net_seq,
    :net_events, :net_steps, :net_animation, :net_wounds
  ]

  def progress_encode_value(value, depth = 0)
    raise 'Progress nesting too deep' if depth > 32
    if value.nil?
      '["n"]'
    elsif value == true || value == false
      '["b",' + (value ? 'true' : 'false') + ']'
    elsif value.is_a?(Numeric)
      '["d",' + value.to_s + ']'
    elsif value.is_a?(String)
      '["s",' + account_json_string(value) + ']'
    elsif value.is_a?(Symbol)
      '["y",' + account_json_string(value.to_s) + ']'
    elsif value.is_a?(Array)
      '["a",[' + value.map { |item| progress_encode_value(item, depth + 1) }.join(',') + ']]'
    elsif value.is_a?(Hash)
      pairs = value.map { |key, item| '[' + progress_encode_value(key, depth + 1) + ',' + progress_encode_value(item, depth + 1) + ']' }
      '["h",[' + pairs.join(',') + ']]'
    else
      raise 'Unsupported progress value'
    end
  end

  def progress_decode_value(value, depth = 0)
    raise 'Invalid progress' if depth > 32 || !value.is_a?(Array)
    type, data = value
    case type
    when 'n' then nil
    when 'b' then (raise 'Invalid boolean' unless data == true || data == false; data)
    when 'd' then (raise 'Invalid number' unless data.is_a?(Numeric); data)
    when 's' then (raise 'Invalid string' unless data.is_a?(String); data)
    when 'y' then (raise 'Invalid symbol' unless data.is_a?(String) && data.length <= 128; data.to_sym)
    when 'a'
      raise 'Invalid array' unless data.is_a?(Array) && data.length <= 10000
      data.map { |item| progress_decode_value(item, depth + 1) }
    when 'h'
      raise 'Invalid hash' unless data.is_a?(Array) && data.length <= 10000
      result = {}
      data.each do |pair|
        raise 'Invalid pair' unless pair.is_a?(Array) && pair.length == 2
        key = progress_decode_value(pair[0], depth + 1)
        raise 'Invalid key' unless key.is_a?(String) || key.is_a?(Symbol) || key.is_a?(Numeric)
        result[key] = progress_decode_value(pair[1], depth + 1)
      end
      result
    else raise 'Unknown progress type'
    end
  end

  def progress_snapshot_json
    data = {}
    PROGRESS_FIELDS.each do |field|
      value = instance_variable_get("@#{field}")
      next if field == :glitch_reward_granted && !value
      data[field] = value
    end
    screen = @transition && @transition[:to] != :quit ? @transition[:to] : @screen
    screen = :menu if [:auth_choice, :sn_menu, :accounts, :glossary, :credits, :account_login, :account_password, :account_register, :account_settings, :account_loading, :settings, :sound_settings].include?(screen)
    data[:screen] = screen
    '{"format":1,"ambient_volume":' + (@ambient_volume || 25).to_s + ',"snapshot":' + progress_encode_value(data) + '}'
  end

  def progress_parse_snapshot(data)
    raise 'Unsupported progress format' unless data.is_a?(Hash) && data['format'] == 1
    decoded = progress_decode_value(data['snapshot'])
    raise 'Invalid snapshot' unless decoded.is_a?(Hash)
    raise 'Invalid fields' unless decoded.keys.all? { |key| PROGRESS_FIELDS.include?(key) }
    decoded[:ambient_volume] = data['ambient_volume'] if data.key?('ambient_volume')
    decoded
  end
end
