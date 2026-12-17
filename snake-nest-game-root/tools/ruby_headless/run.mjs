// Runs mygame/tests/game_suite.rb without DragonRuby: the app files are
// concatenated in require order on top of a small headless stand-in for the
// engine (tools/ruby_headless/shim.rb), then every test_* method is called with
// a fresh args and an assert object that mirrors the engine's assert.
//
//   npm install            # once, inside this folder
//   node run.mjs           # everything
//   node run.mjs map shop  # only tests whose name contains one of the filters
//
// The engine itself still has to be used for a final smoke test: sprites,
// sounds and the real font rasteriser are not emulated here.
import { DefaultRubyVM } from '@ruby/wasm-wasi/dist/node';
import { readFileSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const game = path.join(here, '..', '..', 'mygame');
const wasmPath = path.join(here, 'node_modules', '@ruby', '3.4-wasm-wasi', 'dist', 'ruby+stdlib.wasm');

const wasm = await WebAssembly.compile(readFileSync(wasmPath));
const { vm } = await DefaultRubyVM(wasm);

// The engine resolves require against the app folder; the harness splices the
// files together instead, in the order the requires ask for.
const strip = (source) => source.split('\n').filter((line) => !/^\s*require ['"]app\//.test(line)).join('\n');
const sources = new Map();
for (const file of readdirSync(path.join(game, 'app')).filter((name) => name.endsWith('.rb'))) {
  sources.set(file, readFileSync(path.join(game, 'app', file), 'utf8'));
}
// The engine runs mruby, where `defined?` is not a keyword: it compiles into a
// method call on main, so the frame stops with "Undefined method 'defined?'"
// (that is how the settings screen died). CRuby accepts the keyword, so this
// suite would stay green while the shipped build crashes - refuse the line.
const MRUBY_TRAPS = [
  [/(^|[^.\w])defined\?/, "defined? is a method call in the engine's mruby, not a keyword"],
];
for (const [file, source] of sources) {
  source.split('\n').forEach((line, index) => {
    if (/^\s*#/.test(line)) return;
    for (const [pattern, reason] of MRUBY_TRAPS) {
      if (pattern.test(line)) {
        console.error(`${file}:${index + 1}: ${reason}`);
        process.exit(1);
      }
    }
  });
}

const order = [];
const seen = new Set();
const visit = (file) => {
  if (seen.has(file)) return;
  seen.add(file);
  const deps = [...(sources.get(file) || '').matchAll(/require 'app\/([^']+)'/g)].map((match) => match[1]);
  for (const dep of deps) visit(dep);
  order.push(file);
};
visit('main.rb');

const parts = [readFileSync(path.join(here, 'shim.rb'), 'utf8')];
for (const file of order) parts.push(strip(sources.get(file)));
parts.push(strip(readFileSync(path.join(game, 'tests', 'game_suite.rb'), 'utf8')));

// mruby strings are byte oriented while CRuby counts characters, so the one
// helper that depends on it is re-stated with byte semantics.
parts.push(`
module Main
  def editor_chars(text)
    bytes = text.to_s.bytes
    result = []
    i = 0
    while i < bytes.length
      lead = bytes[i]
      count = if lead < 128 then 1
              elsif lead >= 194 && lead <= 223 then 2
              elsif lead >= 224 && lead <= 239 then 3
              elsif lead >= 240 && lead <= 244 then 4
              else 0
              end
      valid = count > 0 && i + count <= bytes.length
      if valid && count > 1
        (1...count).each { |n| valid = false unless bytes[i + n] >= 128 && bytes[i + n] <= 191 }
      end
      if valid
        result << bytes[i, count].pack('C*').force_encoding('UTF-8')
        i += count
      else
        i += 1
      end
    end
    result
  end
end
`);

parts.push(`
$shim_failures = []
$shim_passes = 0
def shim_run(names)
  all = Object.private_instance_methods(false).grep(/^test_/).sort
  names = (names.nil? || names.empty?) ? all : all.select { |name| names.any? { |part| name.to_s.include?(part) } }
  names.each do |name|
    args = ShimArgs.new
    assert = Object.new
    assert.extend(ShimAssert)
    begin
      method(name).call(args, assert)
      $shim_passes += 1
    rescue Exception => e
      $shim_failures << [name.to_s, e.class.to_s, e.message.to_s, (e.backtrace || []).first(12)]
    end
  end
end
`);

vm.eval(parts.join('\n\n'));
vm.eval(`shim_run(${JSON.stringify(process.argv.slice(2))})`);

const passes = Number(vm.eval('$shim_passes').toString());
const failures = vm.eval('$shim_failures.map { |f| f[0] + " :: " + f[1] + ": " + f[2] + "\\n    " + f[3].join("\\n    ") }.join("\\n")').toString();
console.log(`pass ${passes}, fail ${Number(vm.eval('$shim_failures.length').toString())}`);
if (failures.trim()) console.log('\n' + failures);
