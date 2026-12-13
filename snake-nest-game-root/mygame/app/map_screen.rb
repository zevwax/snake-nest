require 'app/map_pawn.rb'

# The map of the resources drop: six stars drawn on screens/map/bg.png, joined
# by the tiled route lines of screens/map/other/line. Every star sits on the
# box plate of its node (clean, or the blood trail once the node was visited),
# carries the black symbol of its encounter and turns slowly on its own axis -
# one random starting angle per location, one direction per node.
#
# Only the nodes the player may enter right now glow bright; the others keep the
# dim colour and show a lock. Hovering a node grows it, makes it pulse and shows
# the description of the encounter underneath the map.
module SnakeNestMapScreen
  BOX_W = 128
  BOX_H = 96
  STAR_PX = 96
  STAR_TURN_TICKS = 240 # one full turn per four seconds at DragonRuby's 60 Hz
  STAR_PULSE_TICKS = 24
  TILE_W = 24
  TILE_H = 4
  LINE_FRAMES = 24
  LINE_FRAME_TICKS = 6 # the drop animates the lines at 100 ms per frame
  LOCK_PX = 24
  DIM = [0, 85, 85]
  OPEN_COLOR = [0, 170, 170]
  HOVER_COLOR = [0, 255, 255]

  MAP_ART = 'sprites/nest/screens/map/'

  def map_node_art(key)
    art = Main::MAP_NODES[key][:art]
    return art if art
    Main::BONUS_ART[bonus_type_of(key)]
  end

  def bonus_type_of(key)
    index = key == :bonus1 ? 0 : 1
    (@map[:bonuses] || Main::MAP_BONUSES)[index]
  end

  def map_node_description(key)
    return Main::BONUS_DESCRIPTIONS[bonus_type_of(key)] if key == :bonus1 || key == :bonus2
    Main::MAP_NODES[key][:description]
  end

  def map_screen
    return unless @map
    map_background
    Main::MAP_EDGES.each do |from, destinations|
      destinations.each { |to| map_route(from, to) if from.to_s < to.to_s }
    end
    available = map_available
    visited = @map[:visited] || []
    hovered = nil
    Main::MAP_NODES.each do |key, node|
      hover = map_node_hovered?(node)
      hovered = key if hover
      open = available.include?(key)
      map_node_box(node, key, visited.include?(key))
      map_node_star(node, key, open, hover)
      map_node_symbol(node, key)
      map_node_lock(node, open, visited.include?(key)) unless open || visited.include?(key)
      map_choose(key) if hover && @click && open
    end
    render_map_pawn(map_position, @map[:motion])
    label(640, 694, "#{translate('LOCATION')} #{@location_number || 1}#{@run_endless ? ' / ENDLESS' : ' / 4'}",
          15, [0, 230, 230], 1)
    if hovered
      rect(Main::MAP_BG_X, 0, Main::MAP_BG_W, 44, [0, 12, 12, 220])
      label(640, 15, map_node_description(hovered), 16, [0, 230, 230], 1)
    elsif @map[:motion].nil? && available.empty?
      label(640, 15, 'No route left on this location.', 16, [0, 150, 150], 1)
    end
  end

  def map_node_hovered?(node)
    half = STAR_PX / 2
    @args.inputs.mouse.x.between?(node[:x] - half, node[:x] + half) &&
      @args.inputs.mouse.y.between?(node[:y] - half, node[:y] + half)
  end

  # The sky of the drop is 960x720, so it fills the middle of the scene and the
  # nodes keep their blueprint coordinates one to one.
  def map_background
    scene_primitives << { x: Main::MAP_BG_X, y: 0, w: Main::MAP_BG_W, h: Main::MAP_BG_H,
                          path: "#{MAP_ART}bg.png", scale_quality_enum: 0 }
  end

  # The box plate marks where a node stands: clean while it is untouched, the
  # blood trail once the player has been there.
  def map_node_box(node, key, visited)
    art = visited ? 'art_blood_trail.png' : 'art_clean.png'
    scene_primitives << { x: node[:x] - BOX_W / 2, y: node[:y] - BOX_H / 2, w: BOX_W, h: BOX_H,
                          path: "#{MAP_ART}node/box/#{art}", scale_quality_enum: 0 }
  end

  # Each star starts at its own random angle and turns slowly; the direction and
  # the speed differ per node, so the six of them never march in step.
  def map_node_angle(key)
    angles = (@map[:angles] ||= {})
    angles[key] ||= { start: rand(360), direction: rand(2).zero? ? 1 : -1, speed: 3 + rand(3) }
    angle = angles[key]
    angle[:start] + angle[:direction] * angle[:speed] * Kernel.tick_count / STAR_TURN_TICKS.to_f
  end

  def map_node_star(node, key, open, hover)
    color = if hover
              HOVER_COLOR
            elsif open
              OPEN_COLOR
            else
              DIM
            end
    scale = 1.0
    if hover
      pulse = (Math.sin(Kernel.tick_count / STAR_PULSE_TICKS.to_f * Math::PI) + 1) / 2
      scale = 1.1 + (pulse * 0.08)
    end
    width = STAR_PX * scale
    scene_primitives << { x: node[:x] - width / 2, y: node[:y] - width / 2, w: width, h: width,
                          angle: map_node_angle(key), angle_anchor_x: 0.5, angle_anchor_y: 0.5,
                          path: 'sprites/nest/map/star.png',
                          r: color[0], g: color[1], b: color[2], a: open || hover ? 255 : 120,
                          scale_quality_enum: 0 }
  end

  # The black silhouettes of the drop are the symbols inside the stars; the
  # symbol never turns with the star, it stays readable.
  def map_node_symbol(node, key)
    art = map_node_art(key)
    return unless art
    width, height = Main::MAP_ART_SIZE[art] || Main::MAP_ART_SIZE_DEFAULT
    scene_primitives << { x: node[:x] - width / 2, y: node[:y] - height / 2, w: width, h: height,
                          path: "#{MAP_ART}node/nodes/#{art}/art.png", scale_quality_enum: 0 }
  end

  def map_node_lock(node, _open, _visited)
    scene_primitives << { x: node[:x] + STAR_PX / 2 - LOCK_PX, y: node[:y] - STAR_PX / 2 - LOCK_PX / 4,
                          w: LOCK_PX, h: LOCK_PX, path: "#{MAP_ART}other/lock_locked.png",
                          scale_quality_enum: 0 }
  end

  # The route lines are tiles of the drop's animation, never a stretched sprite.
  # The line the pawn is walking turns into the active one.
  def map_route(from, to)
    a = Main::MAP_NODES[from]
    b = Main::MAP_NODES[to]
    dx = b[:x] - a[:x]
    dy = b[:y] - a[:y]
    length = Math.sqrt((dx * dx) + (dy * dy))
    return if length < TILE_W
    angle = Math.atan2(dy, dx) * 180.0 / Math::PI
    frame = ((Kernel.tick_count / LINE_FRAME_TICKS) % LINE_FRAMES).to_s.rjust(2, '0')
    state = map_route_active?(from, to) ? 'active' : 'inactive'
    tiles = (length / TILE_W).floor
    tiles.times do |index|
      distance = (index * TILE_W) + (TILE_W / 2)
      cx = a[:x] + (dx / length * distance)
      cy = a[:y] + (dy / length * distance)
      scene_primitives << { x: cx - TILE_W / 2, y: cy - TILE_H / 2, w: TILE_W, h: TILE_H,
                            angle: angle, angle_anchor_x: 0.5, angle_anchor_y: 0.5,
                            path: "#{MAP_ART}other/line/#{state}/#{frame}.png",
                            scale_quality_enum: 0 }
    end
  end

  def map_route_active?(from, to)
    motion = @map && @map[:motion]
    return false unless motion
    (motion[:from] == from && motion[:to] == to) || (motion[:from] == to && motion[:to] == from)
  end
end
