module Main
  def start
    @circle = {
      x: 300,
      y: 0
    }

    @length_radians = 0
  end

  def tick
    outputs.background_color = [30, 30, 30]
    @length_radians += Math::PI.fdiv(60)
    @length_radians = @length_radians.clamp(0, Math::PI)
    @circle = Geometry.rotate_point(@circle, 1, { x: 0, y: 0 })
    outputs.primitives << comet_trail(
      circle: { x: 0, y: 0, radius: 300 },
      start_radians: Geometry.angle(Grid.center, @circle).to_r,
      thickness: 3,
      r: 128,
      g: 128,
      b: 232,
      a: Kernel.tick_count.fdiv(255).clamp(0, 1) * 255,
      length_radians: @length_radians
    )
    outputs.primitives << { **@circle,
                            w: 32,
                            h: 32,
                            r: 128,
                            g: 128,
                            b: 232,
                            anchor_x: 0.5,
                            anchor_y: 0.5,
                            path: "sprites/circle/solid.png" }
  end

  def comet_trail(circle:, r:, g:, b:, start_radians:, thickness:, length_radians:, a: nil)
    circumference = circle.radius * Math::PI * 2
    arc_length = circumference.fdiv(length_radians)
    number_of_segments = (arc_length.fdiv(circumference) * 128).to_i + 1
    number_of_segments.map do |i|
      theta = length_radians * i.fdiv(number_of_segments) + start_radians - length_radians
      next_theta = length_radians * (i + 1).fdiv(number_of_segments) + start_radians - length_radians

      thick_line(x: circle.x + circle.radius * theta.cos_r,
                 y: circle.y + circle.radius * theta.sin_r,
                 x2: circle.x + circle.radius * next_theta.cos_r,
                 y2: circle.y + circle.radius * next_theta.sin_r,
                 thickness: (thickness * i.fdiv(number_of_segments)).clamp(0, thickness),
                 r: r,
                 g: g,
                 b: b,
                 a: i.fdiv(number_of_segments) * (a || 256))
    end
  end

  def thick_line(x:, y:, x2:, y2:, thickness: 3, r: 0, g: 0, b: 0, a: 255)
    points = [{ x: x, y: y }, { x: x2, y: y2 }]
    distance = Geometry.distance(*points)
    angle = Geometry.angle(*points)
    perpendicular_angle = (angle + 90) % 360
    vec = perpendicular_angle.to_vector
    pad = thickness.abs
    {
      x: x - vec.x * (thickness / 2),
      y: y - vec.y * (thickness / 2),
      angle: angle,
      angle_anchor_x: 0,
      angle_anchor_y: 0,
      path: :solid,
      r: r, g: g, b: b, a: a,
      w: distance,
      h: thickness,
    }
  end
end

DR.reset
