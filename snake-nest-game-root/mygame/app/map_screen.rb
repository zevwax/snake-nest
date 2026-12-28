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
  # The plate of the drop is 128x96 author pixels; the map doubles every pixel
  # like the rest of the game, so the plate covers 256x192 screen pixels. The
  # numbers are repeated here because this module is loaded before Main exists.
  BOX_W = 256
  BOX_H = 192
  # The hunt deck stands on the map in the free corner under the left door for
  # the whole hunt, drawn and pressed exactly like the main deck pile of the
  # table. A battle may empty the main deck, but by the time the map is back
  # every card of the hunt deck is in it again.
  HUNT_DECK_X = 70
  HUNT_DECK_Y = 60
  TILE_W = 24 # the tile of the drop is a 24x4 dash
  TILE_H = 4
  # The frames are stored as 24x16 palette PNGs with the dash centred, because
  # DragonRuby draws a 4 pixel tall texture as its missing-texture checkerboard.
  TILE_SPRITE_H = 16
  # A route is drawn on the same 2x pixel grid as the pawn, so a tile takes
  # 48x32 game pixels of which the dash is 8; it is still repeated, never
  # stretched.
  LINE_SCALE = 2
  TILE_DRAW_W = TILE_W * LINE_SCALE
  TILE_DRAW_H = TILE_SPRITE_H * LINE_SCALE
  LINE_FRAMES = 24
  LINE_FRAME_TICKS = 6 # the drop animates the lines at 100 ms per frame
  # The three swatches of node/fg/color, in the order of their files.
  DIM = [0, 85, 85]
  OPEN_COLOR = [0, 170, 170]
  HOVER_COLOR = [0, 255, 255]
  # The conduit between two boxes is three route dashes thick (3 x 8), the 25
  # author pixels of the drop, so 50 screen pixels at the map's 2x.
  CONNECTOR_WIDTH = 50
  # The two crossroads of the lens stream against the journey order: on these
  # two roads the dashes run from the later node back to the earlier one,
  # their tiles turned through half a turn, so the X in the middle of the lens
  # reaches up both ways instead of streaming down.
  REVERSED_ROUTES = [[:skull1, :bonus2], [:skull2, :bonus1]].freeze
  TOOLTIP_W = 380

  # The drop ships one description per node kind in desc.txt; the map repeats
  # them in the tooltip of every node, reachable or not.
  NODE_TITLES = {
    'Door' => 'DOOR', 'Campfire' => 'CAMPFIRE', 'Cardbattle' => 'CARD BATTLE',
    'Bossbattle' => 'BOSS BATTLE', 'Cardchoice' => 'CHOOSE CARDS',
    'Duplicatecard' => 'DUPLICATE CARD', 'Cardmerge' => 'SACRIFICE', 'Twins' => 'SEW CARDS',
    'Backpack' => 'BACKPACK', 'Gate' => 'GATE'
  }

  # One line per node kind, the words of the scenario document
  # (descriptions.txt): the Russian is the document verbatim, the English
  # its direct translation.
  NODE_TEXTS = {
    'Door' => 'Transition between locations.',
    'Campfire' => 'Burn a card to increase your health.',
    'Cardbattle' => 'A battle and a trip to the shop.',
    'Bossbattle' => 'BOSS',
    'Cardchoice' => 'Choose 1 of 3 cards to add to your deck.',
    'Duplicatecard' => 'Create a clone of any card.',
    'Cardmerge' => 'Sacrifice 1 card to another.',
    'Twins' => 'Sew 2 identical cards together.',
    'Backpack' => 'A special reward.',
    'Gate' => 'Stepping through it ends the hunt, and every voucher is kept.'
  }

  def map_node_art(key)
    # The door out of the last location is the Gate: going through it ends
    # the hunt, and every voucher, taken into the run and found, is kept.
    return 'Gate' if key == :door_out && (@location_number || 1) == 4 && !@run_endless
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

  def map_node_text(key)
    NODE_TEXTS[map_node_art(key)].to_s
  end

  def map_screen
    @map_tooltip_key = nil
    return unless @map
    map_warm_sprites
    # Bottom to top: the routes - the black conduit of the one line
    # template directly under its animated tiles, joining centre to
    # centre - then the plates of the nodes and their symbols closing
    # over the lines, the pawn and, over everything, the tooltip of the
    # node under the cursor.
    Main::MAP_EDGES.each do |from, destinations|
      destinations.each { |to| map_route(from, to) if map_journey_before?(from, to) }
    end
    blood = @map[:blood] || []
    Main::MAP_NODES.each do |key, node|
      map_node_box(node, key, blood.include?(key))
    end
    available = map_open_nodes
    choosable = map_available
    map_blink_check(choosable)
    flashing = map_blink_flash?
    hovered = nil
    Main::MAP_NODES.each do |key, node|
      hover = map_node_hovered?(node)
      hovered = key if hover
      open = available.include?(key)
      colour = flashing && choosable.include?(key) ? MAP_BLINK_COLOR : map_node_colour(open, hover)
      map_node_symbol(node, key, colour)
      map_choose(key) if hover && @click && choosable.include?(key)
    end
    # The backpacks waiting on the road, in the places the blueprint circles:
    # over the routes, under the pawn. A backpack opens only from a node the
    # red road joins to it, and the pawn does not move for it.
    if @map[:backpacks]
      Main::MAP_BACKPACK_SPOTS.each do |spot_key, spot|
        next unless @map[:backpacks][spot_key]
        hover = map_backpack_hovered?(spot)
        hovered = spot_key if hover
        pressable = map_backpack_pressable?(spot_key)
        colour = flashing && pressable ? MAP_BLINK_COLOR : map_node_colour(pressable, hover)
        map_backpack_symbol(spot, colour)
        map_choose_backpack(spot_key) if hover && @click && pressable
      end
    end
    render_map_pawn(map_position, @map[:motion])
    map_hunt_deck
    label(640, 34, map_location_text, 16, [0, 220, 220], 1)
    # Drawn later, above the breadcrumb strip: see map_tooltip_overlay.
    @map_tooltip_key = hovered
  end

  # The hunt deck of the map: the pile and its caption are the table's own,
  # and a press opens the whole hunt deck full-screen.
  def map_hunt_deck
    pile(HUNT_DECK_X, HUNT_DECK_Y, 'HUNT DECK', (@run_deck || []).length)
    battle_vertical_label(HUNT_DECK_X - 12, HUNT_DECK_Y, 'HUNT DECK')
    if @click && point_in?(@click, HUNT_DECK_X, HUNT_DECK_Y, Main::CARD_W, Main::CARD_H)
      @deck_view_source = :hunt
      switch_screen(:run_deck_view)
    end
  end

  # The number of the location under the map, centred at its foot; the last
  # location of the hunt is named instead of numbered.
  def map_location_text
    if (@location_number || 1) == 4 && !@run_endless
      translate('Final Location')
    else
      "#{translate('Location')}: #{@location_number || 1}/4"
    end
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

  # A click that lands on nothing is a nudge, not a lost gesture: the nodes the
  # player may walk to flash red. The rhythm is the one of the deck slot of the
  # table, which turns red when a card may not be dragged - four plain flashes,
  # nine ticks on and nine off, no fade.
  MAP_BLINK_BLINKS = 4
  MAP_BLINK_HALF_TICKS = 9
  MAP_BLINK_COLOR = [255, 0, 0]

  def map_blink_check(choosable)
    return if choosable.empty? || map_blink_active?
    click = @click
    return unless click
    # The strip of crumbs on the left edge answers the clicks of its own, and a
    # click on a node the player may enter walks there instead.
    return if click.x < SnakeNestBreadcrumbs::CRUMB_STRIP_W
    return if point_in?(click, HUNT_DECK_X, HUNT_DECK_Y, Main::CARD_W, Main::CARD_H)
    return if choosable.any? { |key| map_node_clicked?(Main::MAP_NODES[key], click) }
    @map_blink_at = Kernel.tick_count
  end

  def map_node_clicked?(node, point)
    point_in?(point, node[:x] - BOX_W / 2, node[:y] - BOX_H / 2, BOX_W, BOX_H)
  end

  def map_blink_active?
    @map_blink_at && Kernel.tick_count - @map_blink_at < MAP_BLINK_BLINKS * MAP_BLINK_HALF_TICKS * 2
  end

  # tick_count is a Float in the player build, so the flash is decided with
  # arithmetic only, exactly as the deck slot of the table decides its own.
  def map_blink_flash?
    return false unless map_blink_active?
    ((Kernel.tick_count - @map_blink_at) / MAP_BLINK_HALF_TICKS) % 2 < 1
  end

  def map_node_hovered?(node)
    @args.inputs.mouse.x.between?(node[:x] - BOX_W / 2, node[:x] + BOX_W / 2) &&
      @args.inputs.mouse.y.between?(node[:y] - BOX_H / 2, node[:y] + BOX_H / 2)
  end

  # Three colours of the drop: the dim one for a node that cannot be entered,
  # the chosen one for the routes that are open right now and the bright one
  # under the cursor.
  # A node that cannot be entered keeps its dim colour even under the cursor:
  # only its tooltip answers the hover.
  def map_node_colour(open, hover)
    return HOVER_COLOR if hover && open
    open ? OPEN_COLOR : DIM
  end

  # Only a node whose encounter is finished carries the trail of blood.
  def map_node_box(node, key, blood)
    art = blood ? 'art_blood_trail.png' : 'art_clean.png'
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

  # The symbol of a backpack on the road is painted like a node's, through its
  # white mask in the colour of its state: dim while it cannot be pressed,
  # open from a joined node, bright under the cursor.
  def map_backpack_symbol(spot, colour)
    width, height = Main::MAP_ART_SIZE_DEFAULT
    scene_primitives << { x: spot[:x] - width / 2, y: spot[:y] - height / 2, w: width, h: height,
                          path: "#{MAP_ART}node/fg/nodes/Backpack/mask.png",
                          r: colour[0], g: colour[1], b: colour[2], scale_quality_enum: 0 }
  end

  def map_backpack_hovered?(spot)
    width, height = Main::MAP_ART_SIZE_DEFAULT
    @args.inputs.mouse.x.between?(spot[:x] - width / 2, spot[:x] + width / 2) &&
      @args.inputs.mouse.y.between?(spot[:y] - height / 2, spot[:y] + height / 2)
  end

  # A backpack may be pressed only while the pawn stands on a node the red
  # road joins to the place it waits in, with the map at rest: no walk, no
  # arrival still to enter, and no backpack encounter already open.
  def map_backpack_pressable?(spot_key)
    return false unless @map && @map[:backpacks] && @map[:backpacks][spot_key]
    return false if @map[:motion] || @map[:arrived] || @map[:backpack_open]
    spot = Main::MAP_BACKPACK_SPOTS[spot_key]
    # The node the screen paints the pawn on: while a walk is frozen on
    # screen, the backpack keeps the colour of the click as well.
    spot && spot[:ends].include?(map_shown_node)
  end

  # Pressing the backpack opens its encounter where it waits: the pawn does
  # not move, and returning to the map takes the backpack away.
  def map_choose_backpack(spot_key)
    return false unless map_backpack_pressable?(spot_key)
    @map[:backpack_open] = spot_key
    enter_map_node(:backpack)
    true
  end

  # The route lines are the drop's animated tile repeated, never stretched,
  # one rotated sprite of the drop's own frame per tile, drawn by the one
  # line template of the game between the centres of the two nodes, from
  # the node the road leaves to the node it enters.
  # The road is drawn once, from the node earlier in the journey to the
  # node later - the nodes are listed door to door along the player's way -
  # so the tiles stream in the direction of travel.
  def map_journey_before?(one, two)
    Main::MAP_NODES.keys.index(one) < Main::MAP_NODES.keys.index(two)
  end

  def map_route(from, to)
    a = Main::MAP_NODES[from]
    b = Main::MAP_NODES[to]
    state = map_route_active?(from, to) ? 'active' : 'inactive'
    path = "#{MAP_ART}other/line/#{state}/#{map_route_frame}.png"
    # The crossroads are drawn from the far node back, so their tiles turn
    # through 180 degrees and the dashes stream the opposite way; the road
    # itself, conduit included, is the same line either way.
    if REVERSED_ROUTES.include?([from, to]) || REVERSED_ROUTES.include?([to, from])
      line_link(b[:x], b[:y], a[:x], a[:y], path)
    else
      line_link(a[:x], a[:y], b[:x], b[:y], path)
    end
  end

  # tick_count is a Float in the player build, so the frame index is cut to a
  # whole number before it becomes a file name: 5.0 would ask for "5.0.png"
  # and draw a missing texture.
  def map_route_frame(tick = Kernel.tick_count)
    ((tick / LINE_FRAME_TICKS).to_i % LINE_FRAMES).to_s.rjust(2, '0')
  end

  # The one line template of the game turns its tile exactly along the
  # direction of travel: the sprite's own right side points from the first
  # object to the second, whatever the compass says. There is no folding
  # back to a quarter turn - a line running left carries its tiles turned
  # through 180 degrees, and the dash of the drop still streams along the
  # way from the first object to the second.
  def map_route_angle(ux, uy)
    Math.atan2(uy, ux) * 180.0 / Math::PI
  end

  # The one line template of the whole game, on the map and in a battle
  # alike: a black conduit drawn directly under the animated tiles, both
  # running from the centre of the first object to the centre of the
  # second, the tiles repeating - never stretched - and turned along the
  # direction of travel from the first object to the second. The caller
  # draws the line over everything but the two joined objects and closes
  # it by drawing those two over the line again, so they alone stand
  # above it.
  def line_link(from_x, from_y, to_x, to_y, path)
    dx = to_x - from_x
    dy = to_y - from_y
    length = Math.sqrt((dx * dx) + (dy * dy))
    return if length <= 0
    ux = dx / length
    uy = dy / length
    map_conduit({ x: from_x, y: from_y }, { x: to_x, y: to_y })
    tiles = (length / TILE_DRAW_W).floor
    if tiles < 1
      # Two neighbours closer than one whole tile still earn their single
      # dash, in the middle of the way, over the black conduit.
      map_line_tile(from_x + (ux * length / 2.0), from_y + (uy * length / 2.0), ux, uy, path)
    else
      tiles.times do |index|
        distance = (index + 0.5) * TILE_DRAW_W
        map_line_tile(from_x + (ux * distance), from_y + (uy * distance), ux, uy, path)
      end
    end
  end

  def map_line_tile(cx, cy, ux, uy, path)
    angle = map_route_angle(ux, uy)
    scene_primitives << { x: cx - (TILE_DRAW_W / 2.0), y: cy - (TILE_DRAW_H / 2.0),
                          w: TILE_DRAW_W, h: TILE_DRAW_H, angle: angle,
                          angle_anchor_x: 0.5, angle_anchor_y: 0.5,
                          path: path, scale_quality_enum: 0 }
  end

  # A :line primitive is one pixel wide whatever w says (the Line class has no
  # width at all), which is why the conduit used to shrink to a hairline. The
  # band is therefore the built-in :solid texture stretched to the edge and
  # turned like a route tile: sprites are the primitives that take an angle.
  def map_conduit(a, b)
    dx = b[:x] - a[:x]
    dy = b[:y] - a[:y]
    length = Math.sqrt((dx * dx) + (dy * dy))
    return if length < CONNECTOR_WIDTH
    scene_primitives << { x: ((a[:x] + b[:x]) - length) / 2.0,
                          y: ((a[:y] + b[:y]) - CONNECTOR_WIDTH) / 2.0,
                          w: length, h: CONNECTOR_WIDTH,
                          angle: Math.atan2(dy, dx) * 180.0 / Math::PI,
                          angle_anchor_x: 0.5, angle_anchor_y: 0.5,
                          path: :solid, r: 0, g: 0, b: 0, a: 255 }
  end

  # The tooltip of the map: the plate, the title and the description of the drop
  # of the node under the cursor, laid out like the tooltip of the cards.
  def map_node_tooltip(key)
    spot = Main::MAP_BACKPACK_SPOTS[key]
    title = spot ? NODE_TITLES['Backpack'] : map_node_title(key)
    text = spot ? NODE_TEXTS['Backpack'] : map_node_text(key)
    return if title.empty? || text.empty?
    # A node tooltip is the card tooltip: same plate, same title, same body that
    # hangs off the divider and ends above the foot. The plate takes the size of
    # the content it carries in the container of the blueprint.
    blocks = [tooltip_wrap_block({ text: text }, TOOLTIP_W)]
    node = spot || Main::MAP_NODES[key]
    width = tooltip_width(title, blocks, TOOLTIP_W)
    height = tooltip_content_height(blocks)
    x, top = tooltip_position([node[:x] - (BOX_W / 2), node[:y] - (BOX_H / 2), BOX_W, BOX_H], width, height)
    tooltip_plate(x, top, width, height)
    tooltip_title(x, top, title, width)
    tooltip_body(x, top, blocks, width, true, height)
  end

  # The drop has two lines: the bright one joins the node the pawn stands on with
  # a node the player may walk to, the dim one is every other route. Both ends
  # are read from the frozen state of the screen, so a walk never repaints a line.
  def map_route_active?(from, to)
    return false unless @map
    open = map_open_nodes
    return false if open.empty?
    node = map_shown_node
    (from == node && open.include?(to)) || (to == node && open.include?(from))
  end
end
