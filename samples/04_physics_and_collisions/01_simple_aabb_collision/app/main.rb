module Main
  def start
    # define terrain of 32x32 sized squares
    @terrain = [
      { x: 640,          y: 360,          w: 32, h: 32, path: 'sprites/square/blue.png' },
      { x: 640,          y: 360 - 32,     w: 32, h: 32, path: 'sprites/square/blue.png' },
      { x: 640,          y: 360 - 32 * 2, w: 32, h: 32, path: 'sprites/square/blue.png' },
      { x: 640 + 32,     y: 360 - 32 * 2, w: 32, h: 32, path: 'sprites/square/blue.png' },
      { x: 640 + 32 * 2, y: 360 - 32 * 2, w: 32, h: 32, path: 'sprites/square/blue.png' },
    ]

    @player = {
      x: 600,
      y: 360,
      w: 32,
      h: 32,
      dx: 0,
      dy: 0,
      path: 'sprites/square/red.png'
    }
  end

  def tick args
    # set dx and dy based on inputs
    @player.dx = args.inputs.left_right * 5
    @player.dy = args.inputs.up_down * 5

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

    # render terrain and player
    args.outputs.sprites << @terrain
    args.outputs.sprites << @player
  end
end
