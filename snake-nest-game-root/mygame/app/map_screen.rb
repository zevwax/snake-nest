require 'app/map_pawn.rb'

# A location is drawn as one plain row of nodes from left to right. Only the
# nodes the player may travel to right now are bright; the rest stay dim, so
# the way through the location reads at a glance. The pawn never rotates, and
# the shop node sits directly behind every battle node.
module SnakeNestMapScreen
  NODE_PX = 49

  def map_node_art(key)
    return Main::MAP_NODE_ART[key] if Main::MAP_NODE_ART[key]
    "resources_13830/nodes/#{Main::BONUS_ART[@map[:bonuses][key == :bonus1 ? 0 : 1]]}/art"
  end

  def map_node_description(key)
    return Main::BONUS_DESCRIPTIONS[@map[:bonuses][key == :bonus1 ? 0 : 1]] if key == :bonus1 || key == :bonus2
    Main::MAP_NODES[key][:description]
  end

  def map_screen
    return unless @map
    label(640, 665, "#{translate('LOCATION')} #{@location_number || 1}#{@run_endless ? ' / ENDLESS' : ' / 4'}", 15, [0, 230, 230], 1)
    Main::MAP_EDGES.each do |from, destinations|
      destinations.each do |to|
        a = Main::MAP_NODES[from]
        b = Main::MAP_NODES[to]
        scene_primitives << { x: a[:x], y: a[:y], x2: b[:x], y2: b[:y], r: 0, g: 100, b: 100, primitive_marker: :line }
      end
    end
    available = map_available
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
      scale = hover ? 1.15 : 1.0
      w = NODE_PX * Main::PIXEL_X * scale
      h = NODE_PX * Main::PIXEL_Y * scale
      scene_primitives << { x: x - w / 2, y: y - h / 2, w: w, h: h, a: hover || open ? 255 : 90,
                            path: "sprites/nest/#{map_node_art(key)}.png", scale_quality_enum: 0 }
      map_choose(key) if hover && @click && open
    end
    render_map_pawn(map_position, @map[:motion])
    if hovered
      rect(280, 35, 720, 40, [0, 15, 15])
      label(640, 63, map_node_description(hovered), 17, [0, 230, 230], 1)
    end
  end
end
