module SnakeNestHackerTooltip
  # The email form is a hover tooltip, anchored directly against its hacker
  # card so the pointer can move from the card into the form without a gap.
  def hacker_notice_rect
    card = @hacker_notice_card
    return nil unless card
    x = card[:x] + card[:w]
    x = card[:x] - 540 if x + 540 > Main::LOGICAL_W
    y = [[card[:y] + card[:h] - 310, 0].max, Main::LOGICAL_H - 310].min
    [x, y, 540, 310]
  end

  def hacker_notice_mouse_in_panel?
    return false unless @hacker_notice_open && @args
    rect = hacker_notice_rect
    rect && point_in?(@args.inputs.mouse, *rect)
  end

  # Linking the email kills the hacker with a visible glitch instead of
  # removing it between two frames.
  def hacker_email_linked
    close_hacker_notice
    @account_focus = nil
    @editor_field = nil
    DR.stop_text_input
    glitch_death_start
  end

  def close_hacker_notice
    @hacker_notice_open = false
    @hacker_notice_card = nil
    if @account_focus == :email
      @account_focus = nil
      @editor_field = nil
      DR.stop_text_input
    end
  end

  def update_hacker_notice(interactive)
    return unless @hacker_notice_open
    card = @hacker_notice_card
    unless interactive && card && card[:screen] == @screen && @account_id && (@account_confirmed_email || '').empty?
      close_hacker_notice
      return
    end
    visual_lane = ((card[:x] - Main::HAND_LEFT) / Main::CARD_W).to_i
    unit = nil
    offset = 0
    if visual_lane >= 0 && visual_lane < Main::LANES && board_lane_x(visual_lane) == card[:x]
      if @screen == :battle
        unit = (@enemy || [])[visual_lane]
        offset = attack_offset(:enemy, visual_lane)
      elsif @screen == :online_battle
        view = @net_visual || @net_view
        if view && view['enemy'] && view['enemy']['board']
          lane = online_lane(view, visual_lane)
          unit = view['enemy']['board'][lane]
          offset = online_attack_offset(:enemy, lane)
        end
      end
    end
    id = unit && (unit[:id] || unit['id'])
    unless id == 'hacker'
      close_hacker_notice
      return
    end
    card[:y] = Main::ENEMY_ROW_Y + offset
    mouse = @args.inputs.mouse
    close_hacker_notice unless point_in?(mouse, card[:x], card[:y], card[:w], card[:h]) || hacker_notice_mouse_in_panel?
  end

  def render_hacker_notice
    bounds = hacker_notice_rect
    return unless bounds
    x, y, w, h = bounds
    rect(x, y, w, h, [0, 12, 12], 250)
    border(x, y, w, h, [0, 200, 200])
    label(x + 20, y + 295, 'HACKER', 17, [0, 255, 255])
    scene_primitives << { x: x + 20, y: y + 220, w: 38, h: 38, path: 'sprites/nest/resources_68567c3/sigils/004.png', scale_quality_enum: 0 }
    paragraph(x + 70, y + 260, 'May be played left or right of the board.', 13, 440)
    scene_primitives << { x: x + 20, y: y + 150, w: 38, h: 38, path: 'sprites/nest/resources_68567c3/sigils/006.png', scale_quality_enum: 0 }
    paragraph(x + 70, y + 190, 'Enter your email to repel the cyberattack.', 13, 440)
    label(x + 20, y + 81, 'Email:', 13, [0, 220, 220])
    account_text_input if @account_focus == :email
    editor_draw(:email, x + 100, y + 55, 320, 42, 33)
    DR.start_text_input if @account_focus == :email
    if account_field_submit?(:email, auth_submit_button(x + 155, y + 19, 220, 34, 'KILL HACKER', !@account_request), !@account_request)
      account_send(:link_email, @account_fields[:email].strip)
    end
    auth_present_text
  end

end
