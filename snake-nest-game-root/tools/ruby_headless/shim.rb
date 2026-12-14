$shim_files = {}

# Minimal DragonRuby stand-in so the Ruby test suite can be executed outside
# the engine (headless, in a WASM CRuby). Only what the tests touch is real.
class ShimKeys
  def initialize
    @h = {}
  end

  def [](key)
    @h[key]
  end

  def []=(key, value)
    @h[key] = value
  end

  def clear
    @h.clear
  end

  def any?
    @h.any? { |_k, v| v }
  end

  def method_missing(name, *args)
    key = name.to_s
    if key.end_with?('=')
      @h[key[0..-2]] = args.first
    else
      @h[key]
    end
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimPoint
  attr_accessor :x, :y

  def initialize(x, y)
    @x = x
    @y = y
  end
end

class ShimButton
  attr_accessor :down, :up, :clicked, :click
  attr_writer :mouse

  # DragonRuby reports down/click only on the press frame and keeps `held` alive
  # with the live cursor until the release, so the suite drives a whole gesture
  # with down -> cursor moves -> up and the game reads it exactly like the engine.
  def held
    return nil if @up || @down.nil?
    return ShimPoint.new(@mouse.x, @mouse.y) if @mouse
    @down
  end
end

class ShimButtons
  def initialize(mouse = nil)
    @left = ShimButton.new
    @right = ShimButton.new
    @middle = ShimButton.new
    [@left, @right, @middle].each { |button| button.mouse = mouse }
  end

  attr_reader :left, :right, :middle

  def method_missing(*)
    ShimButton.new
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimMouse
  attr_accessor :x, :y, :moved, :wheel, :inside, :active

  # DragonRuby wires mouse.down/click/up to the left button, and the suite
  # drives that button, so the shim has to mirror it instead of keeping its own
  # unrelated flags.
  def down; @down || @buttons.left.down; end
  def down=(value); @down = value; end
  def click; @click || @buttons.left.click; end
  def click=(value); @click = value; end
  def up; @up || @buttons.left.up; end
  def up=(value); @up = value; end

  attr_reader :key_held

  def initialize
    @x = 0
    @y = 0
    @buttons = ShimButtons.new(self)
    @key_held = ShimKeys.new
  end

  def buttons
    @buttons
  end

  def point
    { x: @x, y: @y, w: 0, h: 0 }
  end

  def point_offset_allscreen_offset
    point
  end

  def rect
    point
  end

  def moved?
    !!@moved
  end

  def click?
    !!@click
  end

  def down?
    !!@down
  end

  def up?
    !!@up
  end

  def method_missing(*)
    nil
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimKeyboard
  attr_accessor :raw_key, :has_focus, :text

  def initialize
    @down = ShimKeys.new
    @held = ShimKeys.new
    @up = ShimKeys.new
  end

  def key_down
    @down
  end

  def key_held
    @held
  end

  def key_up
    @up
  end

  def clear
    @down.clear
    @held.clear
    @up.clear
  end

  def method_missing(*)
    ShimKeys.new
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimInputs
  attr_reader :mouse, :keyboard

  def initialize
    @mouse = ShimMouse.new
    @keyboard = ShimKeyboard.new
  end

  def clear
    @keyboard.clear
  end

  def text
    @text ||= []
  end

  def texts
    @texts ||= []
  end

  def method_missing(*)
    nil
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimTarget
  attr_accessor :w, :h

  def initialize
    @primitives = []
  end

  def primitives
    @primitives
  end

  def labels
    @primitives
  end

  def sprites
    @primitives
  end

  def clear
    @primitives.clear
  end

  def [](_key)
    nil
  end

  def []=(_key, _value)
  end

  def method_missing(*)
    nil
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimOutputs
  attr_reader :primitives, :sprites, :labels, :lines, :solids, :borders, :sounds

  def initialize
    @targets = {}
    @primitives = []
    @sprites = []
    @labels = []
    @lines = []
    @solids = []
    @borders = []
    @sounds = []
  end

  def [](key)
    @targets[key] ||= ShimTarget.new
  end

  def clear
    [@primitives, @sprites, @labels, @lines, @solids, @borders, @sounds].each(&:clear)
    @targets.each_value(&:clear)
  end

  def method_missing(*)
    nil
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimState
  attr_accessor :tick_count

  def initialize
    @tick_count = 0
    @h = {}
  end

  def []=(key, value)
    @h[key] = value
  end

  def [](key)
    @h[key]
  end

  def method_missing(name, *args)
    key = name.to_s
    if key.end_with?('=')
      @h[key[0..-2]] = args.first
    else
      @h[key]
    end
  end

  def respond_to_missing?(*)
    true
  end
end

class ShimGrid
  # The engine reports the window's scale and the scale it actually renders at;
  # the display code reads both back, so the shim has to answer.
  attr_accessor :native_scale, :render_scale

  def initialize
    @native_scale = 1.0
    @render_scale = 1.0
  end

  def w
    1280
  end

  def h
    720
  end

  def left
    0
  end

  def bottom
    0
  end

  def right
    1280
  end

  def top
    720
  end

  def center_x
    640.0
  end

  def center_y
    360.0
  end

  def rect
    [0.0, 0.0, 1280.0, 720.0]
  end

  def origin_name
    :bottom_left
  end
end

class ShimArgs
  attr_reader :outputs, :inputs, :state, :audio, :grid, :passes, :runtime

  def initialize
    @outputs = ShimOutputs.new
    @inputs = ShimInputs.new
    @state = ShimState.new
    @audio = {}
    @grid = ShimGrid.new
    @passes = []
    @runtime = { platform: 'Shim' }
  end
end

module ShimAssert
  def equal!(expected, actual, message = nil)
    return if expected == actual

    raise "expected #{expected.inspect}, got #{actual.inspect}#{message ? " (#{message})" : ''}"
  end

  def true!(value, message = nil)
    raise "expected true, got #{value.inspect}#{message ? " (#{message})" : ''}" unless value
  end

  def false!(value, message = nil)
    raise "expected false, got #{value.inspect}#{message ? " (#{message})" : ''}" if value
  end

  def nil!(value, message = nil)
    raise "expected nil, got #{value.inspect}#{message ? " (#{message})" : ''}" unless value.nil?
  end
end

# DragonRuby's runtime helpers the game calls. Headless stand-ins: no network,
# no files written, no window calls.
module DR
  class << self
    def parse_json(text)
      require 'json'
      JSON.parse(text.to_s)
    rescue StandardError
      nil
    end

    def read_file(path)
      $shim_files[path]
    end

    def write_file(path, contents)
      $shim_files[path] = contents
      nil
    end

    def http_post_body(*)
      nil
    end

    def dismiss_request(*)
      nil
    end

    def start_text_input(*)
      $shim_text_input_starts = ($shim_text_input_starts || 0) + 1
      nil
    end

    def stop_text_input(*)
      nil
    end

    def request_quit(*)
      nil
    end

    def set_window_size(*)
      nil
    end

    def set_hd_max_scale(*)
      nil
    end

    def method_missing(*)
      nil
    end

    def respond_to_missing?(*)
      true
    end
  end
end

# DragonRuby exposes the global frame counter as Kernel.tick_count.
module Kernel
  def self.tick_count
    $shim_tick_count ||= 0
  end
end
