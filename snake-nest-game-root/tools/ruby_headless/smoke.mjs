// Smoke test: load the shipped archive exactly the way DragonRuby does
// (require app/main.rb once, then extend Main onto the game object) and tick
// every screen. Any exception here is the crash a player sees in the first
// second.
//
//   node smoke.mjs "<path to extracted archive>/Snake Nest/mygame"
import { DefaultRubyVM } from '@ruby/wasm-wasi/dist/node';
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const game = process.argv[2] || path.join(here, '..', '..', 'mygame');
const wasmPath = path.join(here, 'node_modules', '@ruby', '3.4-wasm-wasi', 'dist', 'ruby+stdlib.wasm');
const wasm = await WebAssembly.compile(readFileSync(wasmPath));
const { vm } = await DefaultRubyVM(wasm);

// base64 keeps #{...} interpolation out of the generated Ruby literal
const sources = {};
for (const file of readdirSync(path.join(game, 'app')).filter((name) => name.endsWith('.rb'))) {
  sources[`app/${file}`] = readFileSync(path.join(game, 'app', file), 'utf8');
}
const packed = Object.fromEntries(Object.entries(sources).map(([key, value]) => [key, Buffer.from(value, 'utf8').toString('base64')]));

vm.eval(readFileSync(path.join(here, 'shim.rb'), 'utf8'));
const rubyHash = '{ ' + Object.entries(packed).map(([key, value]) => `'${key}' => '${value}'`).join(', ') + ' }';
vm.eval(`$APP = ${rubyHash}.map { |key, value| [key, value.unpack1('m').force_encoding('UTF-8')] }.to_h
$LOADED_APP = {}
class ClickPoint
  attr_reader :x, :y
  def initialize(x, y); @x = x; @y = y; end
  def w; 0; end
  def h; 0; end
  def inside_rect?(rect); false; end
  def inside_circle?(*); false; end
  def to_s; "click(#{@x}, #{@y})"; end
end
def require(target)
  key = target.to_s.sub(%r{^/}, '')
  key = key[0..-4] if key.end_with?('.rb')
  key = "#{key}.rb" unless key.end_with?('.rb')
  return false if $LOADED_APP[key]
  source = $APP[key]
  raise LoadError, "cannot load such file -- #{target}" if source.nil?
  $LOADED_APP[key] = true
  eval(source, TOPLEVEL_BINDING, key)
  true
end
`);

const loadError = vm.eval(`begin
  require 'app/main.rb'
  'loaded'
rescue Exception => e
  'LOAD FAILED: ' + e.class.to_s + ': ' + e.message + "\\n" + (e.backtrace || []).first(8).join("\\n")
end`).toString();
console.log(loadError);
if (loadError !== 'loaded') process.exit(1);
vm.eval(readFileSync(path.join(here, 'compat.rb'), 'utf8'));

const loaded = vm.eval(`$LOADED_APP.keys.sort.join(', ')`).toString();
console.log('required:', loaded);

const screens = [
  'auth_choice', 'accounts', 'account_login', 'account_password', 'account_register', 'account_settings',
  'account_devices', 'account_loading', 'menu', 'glossary', 'play', 'voucher_top', 'difficulty',
  'run_victory', 'settings', 'sound_settings', 'deck', 'battle', 'map', 'shop', 'bonus',
  'encounter_result', 'result', 'online', 'online_battle', 'online_result'
];

const report = vm.eval(`
results = []
game = Object.new
game.extend(Main)
args = ShimArgs.new
begin
  args.outputs.clear
  game.tick(args)
  results << ['boot tick', 'ok']
rescue Exception => e
  results << ['boot tick', e.class.to_s + ': ' + e.message + "\\n" + (e.backtrace || []).first(8).join("\\n")]
end
started = false
begin
  game.start_run
  started = true
rescue Exception => e
  results << ['start_run', e.class.to_s + ': ' + e.message + "\\n" + (e.backtrace || []).first(8).join("\\n")]
end
results << ['start_run', started ? 'ok' : 'failed']
${JSON.stringify(screens)}.each do |screen|
  begin
    game.instance_variable_set(:@screen, screen.to_sym)
    game.instance_variable_set(:@transition, nil)
    args.outputs.clear
    game.tick(args)
    crash = game.instance_variable_get(:@crash)
    if crash
      results << [screen, 'CRASH ' + crash[:title] + ': ' + crash[:message]]
      game.instance_variable_set(:@crash, nil)
    else
      results << [screen, 'ok']
    end
  rescue Exception => e
    results << [screen, e.class.to_s + ': ' + e.message + "\\n" + (e.backtrace || []).first(8).join("\\n")]
  end
end
# walk the whole map row by clicking the nodes
begin
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@transition, nil)
  nodes = Main::MAP_NODES
  order = [:camp, :skull1, :shop1, :bonus1, :skull2, :shop2, :bonus2, :boss, :shop3, :door_out]
  order.each do |node|
    spot = nodes[node]
    args.inputs.mouse.x = spot[:x]
    args.inputs.mouse.y = spot[:y]
    args.inputs.mouse.click = ClickPoint.new(spot[:x], spot[:y])
    args.outputs.clear
    game.tick(args)
    args.inputs.mouse.click = nil
    62.times { args.outputs.clear; game.tick(args) }
  end
  results << ['map walk', 'ok: ' + game.instance_variable_get(:@screen).to_s + ' location ' + game.instance_variable_get(:@location_number).to_s]
rescue Exception => e
  results << ['map walk', e.class.to_s + ': ' + e.message + "\\n" + (e.backtrace || []).first(8).join("\\n")]
end
results.map { |name, status| name.to_s.ljust(18) + status }.join("\\n")
`).toString();

console.log(report);
process.exit(report.includes('Error') || report.includes('failed') ? 1 : 0);
