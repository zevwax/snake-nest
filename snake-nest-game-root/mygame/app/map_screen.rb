require 'app/map_pawn.rb'

# The map of the resources drop: a lens between two doors. The left door is the
# start of the location, the right door closes it; the two battle skulls and the
# two changing bonus encounters run as parallel routes and meet again on the
# boss.
#
# Layers of the drop follow their folders: node/bg/box holds the black plate of
# every node (clean, or with the blood trail once it was visited) and
# node/fg holds the symbols and the three state colours. The route lines are
# tiles of the drop's animation, never a stretched sprite, and the pawn of the
# same drop walks them in 700 ms plus a 300 ms pause.
module SnakeNestMapScreen
  BOX_W = 128
  BOX_H = 96
  OUTLINE = 2
  TILE_W = 24
  TILE_H = 4
  LINE_FRAMES = 24
  LINE_FRAME_TICKS = 6 # the drop animates the lines at 100 ms per frame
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
      colour = map_node_colour(open, hover)
      map_node_box(node, key, visited.include?(key))
      map_node_symbol(node, key, colour)
      map_choose(key) if hover && @click && open
    end
    render_map_pawn(map_position, @map[:motion])
    label(640, 694, "#{translate('LOCATION')} #{@location_number || 1}#{@run_endless ? ' / ENDLESS' : ' / 4'}",
          15, [0, 230, 230], 1)
    if hovered
      rect(0, 0, 1280, 44, [0, 12, 12, 215])
      label(640, 15, map_node_description(hovered), 16, [0, 230, 230], 1)
    elsif @map[:motion].nil? && available.empty?
      label(640, 15, 'No route left on this location.', 16, [0, 150, 150], 1)
    end
  end

  def map_node_hovered?(node)
    @args.inputs.mouse.x.between?(node[:x] - BOX_W / 2, node[:x] + BOX_W / 2) &&
      @args.inputs.mouse.y.between?(node[:y] - BOX_H / 2, node[:y] + BOX_H / 2)
  end

  # Three colours of the drop: the dim one for a node that cannot be entered,
  # the chosen one for the routes that are open right now and the bright one
  # under the cursor.
  def map_node_colour(open, hover)
    return HOVER_COLOR if hover
    open ? OPEN_COLOR : DIM
  end

  def map_node_box(node, key, visited)
    art = visited ? 'art_blood_trail.png' : 'art_clean.png'
    scene_primitives << { x: node[:x] - BOX_W / 2, y: node[:y] - BOX_H / 2, w: BOX_W, h: BOX_H,
                          path: "#{MAP_ART}node/bg/box/#{art}", scale_quality_enum: 0 }
  end

  # The silhouette is black, so its colour comes from the white mask drawn as an
  # outline under it: dim while the node is out of reach, bright while it is open
  # and brightest under the cursor. The black art itself sits on top.
  def map_node_symbol(node, key, colour)
    art = map_node_art(key)
    return unless art
    width, height = Main::MAP_ART_SIZE[art] || Main::MAP_ART_SIZE_DEFAULT
    left = node[:x] - width / 2
    bottom = node[:y] - height / 2
    mask = "#{MAP_ART}node/fg/nodes/#{art}/mask.png"
    [[-OUTLINE, 0], [OUTLINE, 0], [0, -OUTLINE], [0, OUTLINE]].each do |dx, dy|
      scene_primitives << { x: left + dx, y: bottom + dy, w: width, h: height, path: mask,
                            r: colour[0], g: colour[1], b: colour[2], scale_quality_enum: 0 }
    end
    scene_primitives << { x: left, y: bottom, w: width, h: height,
                          path: "#{MAP_ART}node/fg/nodes/#{art}/art.png", scale_quality_enum: 0 }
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
