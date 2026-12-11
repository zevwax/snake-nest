# The map token from the 0085723 resource drop. The pawn never rotates: it
# stands with the idle pose and plays the eight-frame walk cycle only while it
# travels to the chosen node (700 ms). The 300 ms pause after arrival and the
# fade out when the map closes belong to the map flow itself, so the pawn is
# back in its idle pose for both.
module SnakeNestMapPawn
  IDLE_ART = 'sprites/nest/map/pawn/idle.png'
  WALK_FRAMES = 8
  PAWN_W = 34
  PAWN_H = 16

  def map_pawn_path(motion)
    return IDLE_ART unless motion
    step = (motion[:elapsed].to_f / Main::MAP_MOVE_TICKS * WALK_FRAMES).floor
    step = [[step, 0].max, WALK_FRAMES - 1].min
    "sprites/nest/map/pawn/moving_#{step.to_s.rjust(2, '0')}.png"
  end

  # The walk cycle covers exactly one move, so a long pause or a stalled
  # transition cannot leave the pawn mid-stride.
  def render_map_pawn(position, motion)
    scene_primitives << { x: position[0] - PAWN_W * 0.5 * Main::PIXEL_X, y: position[1] - PAWN_H * 0.5 * Main::PIXEL_Y,
                          w: PAWN_W * Main::PIXEL_X, h: PAWN_H * Main::PIXEL_Y,
                          path: map_pawn_path(motion), scale_quality_enum: 0 }
  end
end
