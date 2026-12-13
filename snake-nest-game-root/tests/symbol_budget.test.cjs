const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// DragonRuby compiles every class/module body and every method body into its
// own mruby irep, and an irep addresses its symbols with an 8 bit operand. A
// body that touches 256 distinct symbols is the last one that compiles; 257+
// dies with "codegen error" before the game draws a frame. The game shipped
// broken that way once:
//
//   * WARNING: app/main.rb has a class or module using 256 distinct symbols
//     (method names, ivars, constants, symbol literals). The limit is 256.
//   mruby raises "too big operand" past 256. Split this class or module.
//   * ERROR: Exception while requiring app/main.rb. (codegen error)
//
// Measured with DragonRuby's own compiler (mruby 3.0.0 plus the ten official
// dragonruby-mruby patches): the largest irep in the app is 113 symbols today
// (a method in main_part2.rb) against 256. The pre-split main.rb reproduces the
// player-visible failure there: "codegen error: ...: too big operand". The
// measured history per version is in docs/codegen-budget.md.
//
// Nothing in this repository can raise that ceiling: it is the engine's own
// bytecode format. What this file does is keep every irep far away from it and
// fail on the commit instead of on a player's machine. The counter below is a
// close approximation of the engine's (it reads ~10% high on module bodies), so
// the guard trips at BUDGET, well before the real 256.
const ENGINE_LIMIT = 256;
const BUDGET = 210;

const appDir = path.join(__dirname, '..', 'mygame', 'app');
const KEYWORDS = new Set(
  ('if unless while until case when then else elsif end do begin rescue ensure return yield and or not ' +
    'nil true false self super def class module next break redo retry lambda proc puts raise loop')
    .split(' '),
);

const rubyFiles = (dir) => fs.readdirSync(dir).filter((name) => name.endsWith('.rb')).map((name) => path.join(dir, name));

// Strings are pool literals in mruby, not symbols, so they are wiped before
// counting; comments too.
const scrub = (text) =>
  text
    .split('\n')
    .filter((line) => !/^\s*#/.test(line))
    .join('\n')
    .replace(/'(\\.|[^'\\])*'/g, "''")
    .replace(/"(\\.|[^"\\])*"/g, '""')
    .replace(/#.*$/gm, '');

const collect = (pattern, text) => [...new Set([...text.matchAll(pattern)].map((match) => match[1]))];

const addAll = (target, prefix, names) => {
  for (const name of names) target.add(`${prefix}${name}`);
};

// Symbols an irep has to intern: constants, @ivars, :literals, names it calls
// (including operators, which mruby interns like any other method name).
const countSymbols = (rawText, extra = []) => {
  const text = scrub(rawText);
  const symbols = new Set(extra);
  addAll(symbols, 'C:', collect(/(?<![\w:])([A-Z][A-Za-z0-9_]{2,})\b/g, text));
  addAll(symbols, '@:', collect(/(?<![\w:])@([a-z_][a-z_0-9]*)/g, text));
  addAll(symbols, ':', collect(/(?<![:\w]):([a-z_][a-z_0-9]*[?!]?)/g, text));

  const assigned = new Set(collect(/^\s*([a-z_][a-z_0-9]*)\s*(?:=(?!=)|\+=|-=|\|\|=|&&=|\*=|\/=)/gm, text));
  for (const params of collect(/def\s+[A-Za-z_][\w?!=]*\s*\(([^)]*)\)/g, text)) {
    for (const param of params.split(',')) assigned.add(param.trim().replace(/[=*&:].*/s, '').trim());
  }
  const calls = new Set([
    ...collect(/\.([a-z_][a-z_0-9]*[?!]?)/g, text),
    ...collect(/(?<![\w.:$@])([a-z_][a-z_0-9]*[?!]?)\s*\(/g, text),
    ...collect(/(?<![\w.:$@])([a-z_][a-z_0-9]*[?!]?)(?=[\s,)\]}]|$)/gm, text),
  ]);
  for (const name of calls) {
    if (!assigned.has(name) && !KEYWORDS.has(name) && name.length > 0) symbols.add(`m:${name}`);
  }
  for (const op of ['<=>', '===', '==', '!=', '<=', '>=', '<<', '>>', '**', '=~', '[]=', '[]', '+', '-', '*', '/', '%', '<', '>', '&', '|', '^', '~', '!']) {
    if (text.includes(op)) symbols.add(`op:${op}`);
  }
  return symbols.size;
};

// Every unit the engine compiles on its own: class/module bodies (they hold the
// method names) and each method body.
const unitsOf = (file) => {
  const lines = fs.readFileSync(file, 'utf8').split('\n');
  const units = [];
  const body = [];
  let i = 0;
  while (i < lines.length) {
    const def = /^ {2}def\s+([A-Za-z_][\w?!=[\]]*)/.exec(lines[i]);
    if (!def) {
      body.push(lines[i]);
      i += 1;
      continue;
    }
    body.push(`  def ${def[1]}`);
    const start = i;
    i += 1;
    while (i < lines.length && lines[i] !== '  end') i += 1;
    const methodText = lines.slice(start, i + 1).join('\n');
    units.push({ unit: `${path.basename(file)}#${def[1]}`, symbols: countSymbols(methodText, [`def:${def[1]}`]) });
    i += 1;
  }
  // A def line keeps its name, so the body counter sees every method name the
  // body has to intern (that is what the engine counts for a class/module).
  units.push({ unit: `${path.basename(file)} (body)`, symbols: countSymbols(body.join('\n')) });
  return units;
};

const measured = () => {
  const all = [];
  for (const file of rubyFiles(appDir)) all.push(...unitsOf(file));
  return all.sort((a, b) => b.symbols - a.symbols);
};

test('no irep is close to the engine 256 symbol codegen limit', () => {
  const all = measured();
  assert.ok(all.length > 100, 'the app has many compilable units');
  const over = all.filter((entry) => entry.symbols >= BUDGET);
  assert.deepEqual(
    over,
    [],
    `split these before the engine refuses to compile them (real limit ${ENGINE_LIMIT}): ${JSON.stringify(all.slice(0, 5))}`,
  );
  const mainBody = all.find((entry) => entry.unit === 'main.rb (body)');
  assert.ok(mainBody && mainBody.symbols < 40, `main.rb stays a thin file of requires (${mainBody && mainBody.symbols})`);
});

test('the biggest units are far from the limit, and the split keeps Main small', () => {
  const all = measured();
  const worst = all[0];
  assert.ok(worst.symbols < BUDGET, `worst unit is ${worst.unit} at ${worst.symbols}`);
  const mainParts = all.filter((entry) => /^main_part\d\.rb \(body\)/.test(entry.unit));
  assert.equal(mainParts.length, 3, 'Main is spread over three part files');
  for (const part of mainParts) assert.ok(part.symbols < BUDGET / 2, `${part.unit} at ${part.symbols}`);
});

test('helpers that were split keep every method in one place', () => {
  // Main is spread over main.rb and main_part*.rb on purpose; a method defined
  // twice would silently override, so names stay unique across the app.
  const seen = new Map();
  const duplicates = [];
  for (const file of rubyFiles(appDir)) {
    const source = fs.readFileSync(file, 'utf8');
    for (const match of source.matchAll(/^ {2}def (self\.)?([A-Za-z_][\w?!=[\]]*)/gm)) {
      const name = `${match[1] || ''}${match[2]}`;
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
  assert.match(main, /SNAKE NEST BOOT 1\/5/, 'main.rb announces itself before the first require');
  assert.match(main, /SNAKE NEST BOOT 5\/5/, 'main.rb announces a completed boot');
  assert.match(main, /SnakeNestBuild::ID/, 'boot checkpoints name the build they came from');
});

test('the build names itself in the boot log', () => {
  const buildId = path.join(appDir, 'build_id.rb');
  assert.ok(fs.existsSync(buildId), 'app/build_id.rb names the build');
  assert.match(fs.readFileSync(buildId, 'utf8'), /ID = '[^']+'/, 'the build id is a constant');
  const main = fs.readFileSync(path.join(appDir, 'main.rb'), 'utf8');
  const firstRequire = /^require 'app\/([^']+)'/m.exec(main);
  assert.equal(firstRequire[1], 'build_id.rb', 'the build id loads before anything else');
  assert.match(main, /require 'app\/boot_marker\.rb'/, 'the boot marker helper is loaded');
});

test('every Main part the game requires exists and is loaded by main.rb', () => {
  const main = fs.readFileSync(path.join(appDir, 'main.rb'), 'utf8');
  const parts = [...main.matchAll(/require 'app\/(main_part\d+\.rb)'/g)].map((m) => m[1]);
  assert.ok(parts.length >= 2, 'Main is split across main.rb plus parts');
  for (const part of parts) {
    assert.ok(fs.existsSync(path.join(appDir, part)), `main.rb requires app/${part}`);
  }
});
