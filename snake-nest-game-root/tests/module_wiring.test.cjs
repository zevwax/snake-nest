const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// DragonRuby loads app/main.rb first and then only the files main.rb requires.
// The welcome screen already died once on "uninitialized constant
// Main::SnakeNestMapPawn" because a new module was included but never required,
// so the wiring is pinned here instead of waiting for a build.
const appDir = path.join(__dirname, '..', 'mygame', 'app');
const read = (file) => fs.readFileSync(path.join(appDir, file), 'utf8');
const files = fs.readdirSync(appDir).filter((file) => file.endsWith('.rb'));
const main = read('main.rb');

// Files loaded only by DragonRuby templates, never by the game itself.
const UNLOADED = new Set(['repl.rb']);

const requires = (source) => [...source.matchAll(/require 'app\/([^']+)'/g)].map((match) => match[1]);

const owners = new Map();
for (const file of files) {
  for (const match of read(file).matchAll(/^module (\w+)/gm)) owners.set(match[1], file);
}

const reachable = () => {
  const seen = new Set();
  const stack = ['main.rb'];
  while (stack.length) {
    const file = stack.pop();
    if (seen.has(file)) continue;
    seen.add(file);
    stack.push(...requires(read(file)));
  }
  return seen;
};

test('every module main.rb includes is required before the include runs', () => {
  const loaded = reachable();
  const includes = [...main.matchAll(/^  include (\w+)/gm)].map((match) => match[1]);
  assert.ok(includes.includes('SnakeNestMapPawn'), 'the map token module is included');
  assert.ok(includes.includes('SnakeNestMapScreen'), 'the map screen module is included');
  for (const name of includes) {
    const file = owners.get(name);
    assert.ok(file, `${name} must be defined by a file in mygame/app`);
    assert.ok(loaded.has(file), `main.rb must load app/${file} before including ${name}`);
  }
});

test('every helper file in mygame/app is loaded by the game', () => {
  const loaded = reachable();
  const orphaned = files.filter((file) => file !== 'main.rb' && !UNLOADED.has(file) && !loaded.has(file));
  assert.deepEqual(orphaned, [], 'a module file that nothing requires never reaches the build');
});

test('main.rb still requires each helper exactly once and lists no ghosts', () => {
  const listed = requires(main);
  assert.equal(listed.length, new Set(listed).size, 'duplicate require in main.rb');
  for (const file of listed) {
    assert.ok(files.includes(file), `main.rb requires missing app/${file}`);
  }
});

test('no mygame/tests file is hot-loaded by the engine', () => {
  // DragonRuby compiles every mygame/tests/*tests.rb at boot (runtime/auto_test.rb).
  // Mygame's Ruby suite is far past that compiler's limits: it dies with
  // "codegen error" about a second into a dev run, so it must not match.
  const testsDir = path.join(__dirname, '..', 'mygame', 'tests');
  const hotloaded = fs.readdirSync(testsDir).filter((name) => name.endsWith('tests.rb'));
  assert.deepEqual(hotloaded, []);
  assert.ok(fs.existsSync(path.join(testsDir, 'game_suite.rb')), 'the suite keeps its name');
});
