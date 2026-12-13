const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// DragonRuby compiles every class/module body (and every file body) into an
// mruby irep. A single irep addresses its symbols with an 8 bit operand, so a
// body that touches 256 distinct symbols is the last one that compiles and
// 257+ dies with "codegen error". The game shipped broken that way once:
//
//   * WARNING: app/main.rb has a class or module using 256 distinct symbols
//     (method names, ivars, constants, symbol literals). The limit is 256.
//   mruby raises "too big operand" past 256. Split this class or module.
//   * ERROR: Exception while requiring app/main.rb. (codegen error)
//
// Nothing else in the toolchain models that limit (mruby-wasm and CRuby both
// compile the file happily), so it is pinned here. The count below mirrors the
// engine's: method names defined in the body, constants defined or referenced
// there, symbol literals and @ivars in the body text; method bodies live in
// their own ireps and are skipped.
// Measured with DragonRuby's own compiler (mruby 3.0.0 plus the ten official
// dragonruby-mruby patches): every irep of every app file tops out at 113
// symbols today (main_part2.rb), against a hard 256. The pre-split main.rb
// reproduces the player-visible failure there: "codegen error: ...: too big
// operand". The measured history is in docs/codegen-budget.md.
const ENGINE_LIMIT = 256;
// The counter is a close approximation, not the engine itself (it measured 253
// on the file the engine reported as 256), so the guard trips well before 256.
const BUDGET = 210;

const appDir = path.join(__dirname, '..', 'mygame', 'app');
// mygame/tests is not compiled by the engine (nothing there matches *tests.rb);
// it would blow the budget on its own and that is fine while it stays cold.


const stripMethodBodies = (source) => {
  const kept = [];
  let inDef = false;
  for (const line of source.split('\n')) {
    if (!inDef && /^ {2}def\s/.test(line)) {
      inDef = true;
      kept.push(line.replace(/^ {2}def\s+([^\s(]+).*/, '  def $1'));
      continue;
    }
    if (inDef) {
      if (/^ {2}end\s*$/.test(line)) inDef = false;
      continue;
    }
    kept.push(line);
  }
  return kept.join('\n');
};

const collect = (pattern, text) => new Set([...text.matchAll(pattern)].map((m) => m[1]));

const bodySymbols = (file) => {
  const body = stripMethodBodies(fs.readFileSync(file, 'utf8'));
  const symbols = new Set();
  for (const name of collect(/^\s*def\s+([A-Za-z_][\w?!=[\]]*)/gm, body)) symbols.add(`def:${name}`);
  for (const name of collect(/^\s*([A-Z][A-Z0-9_]*)\s*=/gm, body)) symbols.add(`const:${name}`);
  for (const name of collect(/(?<![\w:])([A-Z][A-Z0-9_]{2,})\b/g, body)) symbols.add(`const:${name}`);
  for (const name of collect(/(?<![:\w]):([a-z_][a-z_0-9]*[?!]?)/g, body)) symbols.add(`sym:${name}`);
  for (const name of collect(/(?<![\w:])@([a-z_][a-z_0-9]*)/g, body)) symbols.add(`ivar:${name}`);
  return symbols.size;
};

const rubyFiles = (dir) => fs.readdirSync(dir).filter((name) => name.endsWith('.rb')).map((name) => path.join(dir, name));

const budgetOf = (file) => ({ file: path.basename(file), symbols: bodySymbols(file) });

test('no Ruby body is close to the engine 256 symbol codegen limit', () => {
  const files = rubyFiles(appDir);
  const measured = files.map(budgetOf).sort((a, b) => b.symbols - a.symbols);
  const over = measured.filter((entry) => entry.symbols >= BUDGET);
  assert.deepEqual(
    over,
    [],
    `split these bodies before the engine refuses to compile them (limit ${ENGINE_LIMIT}): ${JSON.stringify(measured.slice(0, 5))}`,
  );
  assert.ok(measured.length > 0, 'the game has Ruby files to measure');
});

test('helpers that were split keep every method in one place', () => {
  // Main is spread over main.rb and main_part*.rb on purpose; a method defined
  // twice would silently override, so names stay unique across the app.
  const seen = new Map();
  const duplicates = [];
  for (const file of rubyFiles(appDir)) {
    const source = fs.readFileSync(file, 'utf8');
    for (const match of source.matchAll(/^ {2}def ([A-Za-z_][\w?!=[\]]*)/gm)) {
      const name = match[1];
      if (seen.has(name)) duplicates.push(`${name} (${seen.get(name)} and ${path.basename(file)})`);
      else seen.set(name, path.basename(file));
    }
  }
  assert.deepEqual(duplicates, [], 'a method defined twice overrides itself across the split');
});

test('main.rb keeps the boot contract while its body stays small', () => {
  const main = fs.readFileSync(path.join(appDir, 'main.rb'), 'utf8');
  assert.match(main, /^module Main$/m, 'main.rb still opens module Main');
  assert.match(main, /require 'app\/main_part1\.rb'/, 'main.rb requires the first Main part');
  assert.match(main, /include SnakeNestEngineGuard/, 'the engine guard is still mixed in');
  assert.match(main, /^Main::CARDS\['glitch_hacker'\]/m, 'the hacker card is still patched in');
});

test('every Main part the game requires exists and is loaded by main.rb', () => {
  const main = fs.readFileSync(path.join(appDir, 'main.rb'), 'utf8');
  const parts = [...main.matchAll(/require 'app\/(main_part\d+\.rb)'/g)].map((m) => m[1]);
  assert.ok(parts.length >= 2, 'Main is split across main.rb plus parts');
  for (const part of parts) {
    assert.ok(fs.existsSync(path.join(appDir, part)), `main.rb requires app/${part}`);
  }
});

