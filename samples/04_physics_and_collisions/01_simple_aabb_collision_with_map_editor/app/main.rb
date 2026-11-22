module Main
  def start
    # if it's the first tick, read the terrain data from disk
    # and create the player
    @terrain = read_terrain_data

    @player = {
      x: 320,
      y: 320,
      w: 16,
      h: 16,
      dx: 0,
      dy: 0,
      path: 'sprites/square/red.png'
    }
  end

  # the sample app is an expansion of ./01_simple_aabb_collision
  # but includes an in game map editor that saves map data to disk
  def tick
    # tick the game (where input and aabb collision is processed)
    tick_game

    # tick the map editor
    tick_map_editor
  end

  def tick_game
    # render terrain and player
    outputs.sprites << @terrain
    outputs.sprites << @player

    # set dx and dy based on inputs
    @player.dx = inputs.left_right * 2
    @player.dy = inputs.up_down * 2

    # check for collisions on the x and y axis independently

    # increment the player's position by dx
    @player.x += @player.dx

    # check for collision on the x axis first
    collision = @terrain.find { |t| Geometry.intersect_rect? t, @player }

    # if there is a collision, move the player to the edge of the collision
    # based on the direction of the player's movement and set the player's
    # dx to 0
    if collision
      if @player.dx > 0
        @player.x = collision.x - @player.w
      elsif @player.dx < 0
        @player.x = collision.x + collision.w
      end
      @player.dx = 0
    end

    # increment the player's position by dy
    @player.y += @player.dy

    # check for collision on the y axis next
    collision = @terrain.find { |t| Geometry.intersect_rect? t, @player }

    # if there is a collision, move the player to the edge of the collision
    # based on the direction of the player's movement and set the player's
    # dy to 0
    if collision
      if @player.dy > 0
        @player.y = collision.y - @player.h
      elsif @player.dy < 0
        @player.y = collision.y + collision.h
      end
      @player.dy = 0
    end
  end

  def tick_map_editor
    # determine the location of the mouse, but
    # aligned to the grid
    grid_aligned_mouse_rect = {
      x: inputs.mouse.x.idiv(16) * 16,
      y: inputs.mouse.y.idiv(16) * 16,
      w: 16,
      h: 16
    }

    # determine if there's a tile at the grid aligned mouse location
    existing_terrain = @terrain.find { |t| Geometry.intersect_rect? t, grid_aligned_mouse_rect }

    # if there is, then render a red square to denote that
    # the tile will be deleted
    if existing_terrain
      outputs.sprites << {
        x: inputs.mouse.x.idiv(16) * 16,
        y: inputs.mouse.y.idiv(16) * 16,
        w: 16,
        h: 16,
        path: "sprites/square/red.png",
        a: 128
      }
    else
      # otherwise, render a blue square to denote that
      # a tile will be added
      outputs.sprites << {
        x: inputs.mouse.x.idiv(16) * 16,
        y: inputs.mouse.y.idiv(16) * 16,
        w: 16,
        h: 16,
        path: "sprites/square/blue.png",
        a: 128
      }
    end

    # if the mouse is clicked, then add or remove a tile
    if inputs.mouse.click
      if existing_terrain
        @terrain.delete existing_terrain
      else
        @terrain << { **grid_aligned_mouse_rect, path: "sprites/square/blue.png" }
      end

      # once the terrain state has been updated
      # save the terrain data to disk
      write_terrain_data
    end
  end

  def read_terrain_data
    # create the terrain data file if it doesn't exist
    contents = DR.read_file "data/terrain.txt"
    if !contents
      DR.write_file "data/terrain.txt", ""
    end

    # read the terrain data from disk which is a csv
    DR.read_file('data/terrain.txt').split("\n").map do |line|
      x, y, w, h = line.split(',').map(&:to_i)
      { x: x, y: y, w: w, h: h, path: 'sprites/square/blue.png' }
    end
  end

  def write_terrain_data
    terrain_csv = @terrain.map { |t| "#{t.x},#{t.y},#{t.w},#{t.h}" }.join "\n"
    DR.write_file 'data/terrain.txt', terrain_csv
  end
end
