require 'app/map_pawn.rb'

# A location is a small directed graph: two routes leave the campfire and meet
# again at the second skull, so the player picks battles or bonus encounters.
# Every node sits in the dashed slot box from the b3e8b69 drop - cyan while it
# can be entered, red while it cannot - and the routes are beads that drift to
# the right. A visited node keeps a blood splatter, and only the nodes the
# player may travel to right now are bright.
module SnakeNestMapScreen
  NODE_PX = 49
  BOX_W = 116
  BOX_H = 116
  BOX_FRAME_TICKS = 7
  DASH_LENGTH = 16
  DASH_GAP = 12
  DASH_DRIFT_TICKS = 9 # one logical pixel of drift per this many ticks
  BEAD = 4
  BEAD_STEP = 4
  BLOOD = [85, 0, 0]
  BLOOD_DROPS = 22

  def map_node_art(key)
    return Main::MAP_NODE_ART[key] if Main::MAP_NODE_ART[key]
    "map/nodes/#{Main::BONUS_ART[@map[:bonuses][key == :bonus1 ? 0 : 1]]}"
  end

  def map_node_description(key)
    return Main::BONUS_DESCRIPTIONS[@map[:bonuses][key == :bonus1 ? 0 : 1]] if key == :bonus1 || key == :bonus2
    Main::MAP_NODES[key][:description]
  end

  def map_screen
    return unless @map
    label(640, 665, "#{translate('LOCATION')} #{@location_number || 1}#{@run_endless ? ' / ENDLESS' : ' / 4'}", 15, [0, 230, 230], 1)
    Main::MAP_EDGES.each do |from, destinations|
      destinations.each { |to| map_route(from, to) }
    end
    available = map_available
    visited = @map[:visited] || []
    hovered = nil
    half_w = NODE_PX * Main::PIXEL_X / 2
    half_h = NODE_PX * Main::PIXEL_Y / 2
    Main::MAP_NODES.each_key do |key|
      node = Main::MAP_NODES[key]
      x = node[:x]
      y = node[:y]
      hover = @args.inputs.mouse.x.between?(x - half_w, x + half_w) && @args.inputs.mouse.y.between?(y - half_h, y + half_h)
      hovered = key if hover
      open = available.include?(key)
      map_node_box(x, y, open)
      scale = hover ? 1.15 : 1.0
      w = NODE_PX * Main::PIXEL_X * scale
      h = NODE_PX * Main::PIXEL_Y * scale
      scene_primitives << { x: x - w / 2, y: y - h / 2, w: w, h: h, a: hover || open ? 255 : 90,
                            path: "sprites/nest/#{map_node_art(key)}.png", scale_quality_enum: 0 }
      map_blood(x, y, key) if visited.include?(key)
      map_choose(key) if hover && @click && open
    end
    render_map_pawn(map_position, @map[:motion])
    if hovered
      rect(280, 35, 720, 40, [0, 15, 15])
      label(640, 63, map_node_description(hovered), 17, [0, 230, 230], 1)
    end
  end

  # The six-frame dashed slot box: cyan frames invite the player in, red frames
  # hold a node that is out of reach right now.
  def map_node_box(x, y, open)
    frame = ((Kernel.tick_count / BOX_FRAME_TICKS) % 6).to_s.rjust(2, '0')
    state = open ? 'available' : 'unavailable'
    scene_primitives << { x: x - BOX_W / 2, y: y - BOX_H / 2, w: BOX_W, h: BOX_H,
                          path: "sprites/nest/resources_b3e8b69/card_slots/frames/#{state}_#{frame}.png",
                          scale_quality_enum: 0 }
  end

  # Beads march towards the destination, so every route flows to the right at
  # one logical pixel per DASH_DRIFT_TICKS ticks.
  def map_route(from, to)
    a = Main::MAP_NODES[from]
    b = Main::MAP_NODES[to]
    dx = b[:x] - a[:x]
    dy = b[:y] - a[:y]
    length = Math.sqrt((dx * dx) + (dy * dy))
    return if length < 1
    ux = dx / length
    uy = dy / length
    period = DASH_LENGTH + DASH_GAP
    phase = (Kernel.tick_count / DASH_DRIFT_TICKS.to_f) % period
    position = phase - period
    while position < length
      first = [position, 0.0].max
      last = [position + DASH_LENGTH, length].min
      map_dash(a, ux, uy, first, last)
      position += period
    end
  end

  def map_dash(a, ux, uy, first, last)
    distance = first
    while distance <= last
      x = (a[:x] + (ux * distance) - (BEAD / 2)).round
      y = (a[:y] + (uy * distance) - (BEAD / 2)).round
      rect(x, y, BEAD, BEAD, [0, 190, 190])
      distance += BEAD_STEP
    end
  end

  # Blood is one of the documented colours, so it follows the hue shift like
  # everything else. The pattern comes from the node name, which keeps it
  # identical on every frame.
  def map_blood(x, y, key)
    seed = 7
    key.to_s.each_byte { |byte| seed = ((seed * 131) + byte) % 100003 }
    BLOOD_DROPS.times do
      seed = ((seed * 1103515245) + 12345) % 2147483648
      drop_x = x - 46 + (seed % 92)
      seed = ((seed * 1103515245) + 12345) % 2147483648
      drop_y = y - 46 + (seed % 92)
      size = 2 + (seed % 7)
      scene_primitives << { x: drop_x, y: drop_y, w: size, h: size, path: :solid,
                            r: BLOOD[0], g: BLOOD[1], b: BLOOD[2], a: 235, blood: true }
    end
  end
end
