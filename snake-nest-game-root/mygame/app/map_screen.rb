require 'app/map_pawn.rb'

# The map of the resources drop: a lens between two doors. The left door is the
# start of the location, the right door closes it; the two battle skulls and the
# two changing bonus encounters run as parallel routes and meet again on the
# boss.
#
# Every layer is taken from the drop and drawn in its own order, exactly as the
# drop stacks it: the thick black conduit between the boxes lies under
# everything, the black plates of node/bg/box sit on it, the animated lines of
# other/line tile across the plates, and the symbols of node/fg/nodes close the
# picture. A symbol is a black silhouette, so it is painted through its own mask
# with the colour of node/fg/color: dim, open or hovered.
module SnakeNestMapScreen
  MAP_ART = 'sprites/nest/screens/map/'
  BOX_W = 128
  BOX_H = 96
  TILE_W = 24 # the tile of the drop is 24x4 pixels
  TILE_H = 4
  # A route is drawn on the same 2x pixel grid as the pawn, so a tile takes
  # 48x8 game pixels; it is still repeated, never stretched.
  LINE_SCALE = 2
  TILE_DRAW_W = TILE_W * LINE_SCALE
  TILE_DRAW_H = TILE_H * LINE_SCALE
  LINE_FRAMES = 24
  LINE_FRAME_TICKS = 6 # the drop animates the lines at 100 ms per frame
  # The three swatches of node/fg/color, in the order of their files.
  DIM = [0, 85, 85]
  OPEN_COLOR = [0, 170, 170]
  HOVER_COLOR = [0, 255, 255]
  # The conduit between two boxes is a black line of 25 game pixels of the drop.
  CONNECTOR_WIDTH = 25
  TOOLTIP_W = 380

  # The drop ships one description per node kind in desc.txt; the map repeats
  # them in the tooltip of every node, reachable or not.
  NODE_TITLES = {
    'Door' => 'DOOR', 'Campfire' => 'CAMPFIRE', 'Cardbattle' => 'CARD BATTLE',
    'Bossbattle' => 'BOSS BATTLE', 'Cardchoice' => 'CHOOSE CARDS', 'Removecard' => 'REMOVE CARD',
    'Duplicatecard' => 'DUPLICATE CARD', 'Cardmerge' => 'SACRIFICE', 'Mushrooms' => 'SEW CARDS',
    'Egress' => 'EGRESS', 'Backpack' => 'BACKPACK'
  }

  NODE_TEXTS = {
    'Door' => 'The way between locations. The left door opens a location, the right one closes it and leads on.',
    'Campfire' => 'The start of every location. The pawn stands here before the first pick.',
    'Cardbattle' => 'A normal round. Lose it and the run ends: every voucher, found or taken, is lost.',
    'Bossbattle' => 'The boss round of the location. Lose it and the run ends: every voucher is lost.',
    'Cardchoice' => 'Take one card out of three.',
    'Removecard' => 'Remove one card from the run.',
    'Duplicatecard' => 'Pick a card and take a copy of it.',
    'Cardmerge' => 'Two slots: drag a card of the run into either one. Sacrifice merges the left card into the right one, which keeps its sigils and gains those of the left.',
    'Mushrooms' => 'Two slots: sew two cards of the same name into one, with the sigils of both and their damage and health added up.',
    'Egress' => 'The exit: taking this node ends the run and keeps every voucher found.',
    'Backpack' => 'Take one of two vouchers for free. It is never on the map: after a location boss the shop offers it with a 50 percent chance, and the chance halves each time.'
  }

  def map_node_art(key)
    art = Main::MAP_NODES[key][:art]
    return art if art
    Main::BONUS_ART[bonus_type_of(key)]
  end

  def bonus_type_of(key)
    index = key == :bonus1 ? 0 : 1
    (@map[:bonuses] || Main::MAP_BONUSES)[index]
  end

  def map_node_title(key)
    NODE_TITLES[map_node_art(key)].to_s
  end

  def map_screen
    return unless @map
    map_warm_sprites
    # Bottom to top: the conduit, the plates of the nodes, the animated lines,
    # the symbols, the pawn and, over everything, the tooltip of the node under
    # the cursor.
    map_connectors
    visited = @map[:visited] || []
    Main::MAP_NODES.each do |key, node|
      map_node_box(node, key, visited.include?(key))
    end
    Main::MAP_EDGES.each do |from, destinations|
      destinations.each { |to| map_route(from, to) if from.to_s < to.to_s }
    end
    available = map_available
    hovered = nil
    Main::MAP_NODES.each do |key, node|
      hover = map_node_hovered?(node)
      hovered = key if hover
      open = available.include?(key)
      map_node_symbol(node, key, map_node_colour(open, hover))
      map_choose(key) if hover && @click && open
    end
    render_map_pawn(map_position, @map[:motion])
    map_node_tooltip(hovered) if hovered
  end

  # DragonRuby caches a sprite lookup, including one that failed: a game that was
  # already running when the drop's map art arrived would keep drawing the
  # missing-sprite checkerboard. The map forgets its own paths once per process.
  def map_warm_sprites
    return if @map_sprites_warm
    @map_sprites_warm = true
    return unless $gtk && $gtk.respond_to?(:reset_sprite)
    arts = Main::MAP_NODES.values.map { |node| node[:art] } + Main::BONUS_ART.values
    arts.compact.uniq.each do |art|
      $gtk.reset_sprite("#{MAP_ART}node/fg/nodes/#{art}/mask.png", log: false)
      $gtk.reset_sprite("#{MAP_ART}node/fg/nodes/#{art}/art.png", log: false)
    end
    %w[active inactive].each do |state|
      LINE_FRAMES.times { |index| $gtk.reset_sprite("#{MAP_ART}other/line/#{state}/#{index.to_s.rjust(2, '0')}.png", log: false) }
    end
    $gtk.reset_sprite("#{MAP_ART}node/bg/box/art_clean.png", log: false)
    $gtk.reset_sprite("#{MAP_ART}node/bg/box/art_blood_trail.png", log: false)
  rescue StandardError
    nil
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

  # The symbol of the drop is a black bitmap and a sprite can only be tinted by
  # multiplication, so the colour of a node is the white mask of the same folder
  # painted in the state colour: the silhouette of the drop, in the shade of the
  # colour swatch, with no outline of its own.
  def map_node_symbol(node, key, colour)
    art = map_node_art(key)
    return unless art
    width, height = Main::MAP_ART_SIZE[art] || Main::MAP_ART_SIZE_DEFAULT
    scene_primitives << { x: node[:x] - width / 2, y: node[:y] - height / 2, w: width, h: height,
                          path: "#{MAP_ART}node/fg/nodes/#{art}/mask.png",
                          r: colour[0], g: colour[1], b: colour[2], scale_quality_enum: 0 }
  end

  # The route lines are the drop's animated tile repeated, never stretched. They
  # start at the edge of a symbol and end at the edge of the next one, and each
  # tile is a quad of its own texture so the 24x4 sprite is not drawn as one
  # rotated bitmap.
  def map_route(from, to)
    a = Main::MAP_NODES[from]
    b = Main::MAP_NODES[to]
    dx = b[:x] - a[:x]
    dy = b[:y] - a[:y]
    length = Math.sqrt((dx * dx) + (dy * dy))
    return if length <= 0
    ux = dx / length
    uy = dy / length
    # The line starts at the edge of the symbol itself, not at the edge of the
    # plate it stands on, and ends at the edge of the next symbol.
    start = [map_symbol_reach(from, ux, uy), length / 2.0].min
    finish = [map_symbol_reach(to, ux, uy), length / 2.0].min
    span = length - start - finish
    return if span < TILE_DRAW_W
    state = map_route_active?(from, to) ? 'active' : 'inactive'
    frame = ((Kernel.tick_count / LINE_FRAME_TICKS) % LINE_FRAMES).to_s.rjust(2, '0')
    path = "#{MAP_ART}other/line/#{state}/#{frame}.png"
    (span / TILE_DRAW_W).floor.times do |index|
      distance = start + ((index + 0.5) * TILE_DRAW_W)
      map_line_tile(a[:x] + (ux * distance), a[:y] + (uy * distance), ux, uy, path)
    end
  end

  # How far the symbol of a node reaches from its centre towards a direction:
  # the rectangle of its own art, not the plate of the box.
  def map_symbol_reach(key, ux, uy)
    art = map_node_art(key)
    width, height = Main::MAP_ART_SIZE[art] || Main::MAP_ART_SIZE_DEFAULT
    [(width / 2.0) / ux.abs, (height / 2.0) / uy.abs].min
  end

  def map_line_tile(cx, cy, ux, uy, path)
    half = TILE_DRAW_W / 2.0
    nx = -uy * (TILE_DRAW_H / 2.0)
    ny = ux * (TILE_DRAW_H / 2.0)
    ax = cx - (ux * half)
    ay = cy - (uy * half)
    bx = cx + (ux * half)
    by = cy + (uy * half)
    scene_primitives << { x: ax - nx, y: ay - ny, x2: bx - nx, y2: by - ny, x3: bx + nx, y3: by + ny,
                          source_x: 0, source_y: 0, source_x2: TILE_W, source_y2: 0,
                          source_x3: TILE_W, source_y3: TILE_H, path: path }
    scene_primitives << { x: ax - nx, y: ay - ny, x2: bx + nx, y2: by + ny, x3: ax + nx, y3: ay + ny,
                          source_x: 0, source_y: 0, source_x2: TILE_W, source_y2: TILE_H,
                          source_x3: 0, source_y3: TILE_H, path: path }
  end

  # The conduit of the drop: one black line of 25 pixels between every pair of
  # boxes, under all of them, so the plates read as one hive.
  def map_connectors
    Main::MAP_EDGES.each do |from, destinations|
      destinations.each do |to|
        next unless from.to_s < to.to_s
        a = Main::MAP_NODES[from]
        b = Main::MAP_NODES[to]
        scene_primitives << { x: a[:x], y: a[:y], x2: b[:x], y2: b[:y], w: CONNECTOR_WIDTH,
                              r: 0, g: 0, b: 0, a: 255, primitive_marker: :line }
      end
    end
  end

  # The tooltip of the map: the plate, the title and the description of the drop
  # of the node under the cursor, laid out like the tooltip of the cards.
  def map_node_tooltip(key)
    title = map_node_title(key)
    text = NODE_TEXTS[map_node_art(key)].to_s
    return if title.empty? || text.empty?
    lines = wrap_text(translate(text), 13 * Main::TEXT_SCALE, TOOLTIP_W - 28)
    height = 34 + (lines.length * 26)
    mouse = @args.inputs.mouse
    x = [[mouse.x + 20, 12].max, 1280 - TOOLTIP_W - 12].min
    top = [[mouse.y + 24 + height, 12].max, 702].min
    rect(x, top - height, TOOLTIP_W, height, [0, 12, 12], 245)
    border(x, top - height, TOOLTIP_W, height, [0, 200, 200])
    label(x + 14, top + 11, title, 17, [0, 255, 255])
    lines.each_with_index { |line, index| label(x + 14, top - 13 - (index * 26), line, 13, [0, 190, 190]) }
  end

  def map_route_active?(from, to)
    motion = @map && @map[:motion]
    return false unless motion
    (motion[:from] == from && motion[:to] == to) || (motion[:from] == to && motion[:to] == from)
  end
end
