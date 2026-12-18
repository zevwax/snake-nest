const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// Every caption of the game goes through translate(), which answers from the RU
// table and only falls back to a short list of word replacements. A caption that
// is neither is drawn in English on a Russian screen - the surrender panel kept
// saying YES and NO that way. This file reads the sources and fails on the
// commit instead of on a player's screen.
const appDir = path.join(__dirname, '..', 'mygame', 'app');
const localization = fs.readFileSync(path.join(appDir, 'localization.rb'), 'utf8');

const keysOf = (source) => {
  const keys = new Set();
  for (const match of source.matchAll(/'((?:\\'|[^'])*)'\s*=>/g)) keys.add(match[1]);
  for (const match of source.matchAll(/"((?:\\"|[^"])*)"\s*=>/g)) keys.add(match[1]);
  return keys;
};

// The fallback list of translate() is a list of [english, russian] pairs.
const replacementsOf = (source) => {
  const start = source.indexOf('replacements = [');
  const end = source.indexOf('\n    ]', start);
  const block = source.slice(start, end > start ? end : undefined);
  const pairs = [...block.matchAll(/\[\s*'((?:\\'|[^'])*)'\s*,\s*'((?:\\'|[^'])*)'\s*\]/g)];
  return pairs.map((pair) => pair[1]);
};

const keys = keysOf(localization);
const replacements = replacementsOf(localization);
assert.ok(keys.size > 300, `the RU table holds the captions (${keys.size})`);
assert.ok(replacements.length > 10, `the fallback list is read (${replacements.length})`);

const UI_CALLS = ['label(', 'button(', 'glyph_cell_text(', 'menu_pixel_text(', 'menu_nav_button(', 'pixel_grid_text(', 'with_button_group(', 'translate('];
const NOT_A_CAPTION = /(sprites\/|sounds\/|fonts\/|app\/|\.png|\.wav|\.mp3|\.json|\.ttf|\.rb|%\{|^[a-z0-9_]+$|\{|\}|\\n|^\s*$|^https?:)/;

const captions = new Map();
for (const name of fs.readdirSync(appDir).filter((file) => file.endsWith('.rb'))) {
  if (name === 'localization.rb' || name === 'repl.rb') continue;
  const lines = fs.readFileSync(path.join(appDir, name), 'utf8').split('\n');
  lines.forEach((line, index) => {
    const code = line.trim().startsWith('#') ? '' : line.split('#')[0];
    if (!UI_CALLS.some((call) => code.includes(call))) return;
    // A caption picked by the language itself is already both ways.
    if (code.includes('@language')) return;
    for (const match of code.matchAll(/'((?:\\'|[^'])*)'|"((?:\\"|[^"])*)"/g)) {
      const text = match[1] !== undefined ? match[1] : match[2];
      if (!text || !/[A-Za-z]{2}/.test(text) || NOT_A_CAPTION.test(text)) continue;
      captions.set(text, `${name}:${index + 1}`);
    }
  });
}

test('every caption drawn in a menu has its Russian line', () => {
  const missing = [...captions].filter(([text]) => !keys.has(text) && !replacements.includes(text));
  assert.deepEqual(
    missing.map(([text, where]) => `${text} (${where})`),
    [],
    'add these to RU in app/localization.rb, or pick the line by the language',
  );
});

test('the Russian table carries no English left behind', () => {
  // Snake Nest is a name, HTTP and %{...} are formats: everything else that
  // keeps Latin letters in a Russian line is a caption nobody translated.
  const allowed = /^(Snake Nest|HTTP|%\{.*\}|SN)$/;
  const left = [];
  for (const match of localization.matchAll(/'((?:\\'|[^'])*)'\s*=>\s*'((?:\\'|[^'])*)'/g)) {
    const [key, value] = [match[1], match[2]];
    if (!/^[A-Za-z]/.test(value)) continue;
    for (const word of value.match(/[A-Za-z][A-Za-z .:%-]{2,}/g) || []) {
      const trimmed = word.trim();
      if (!trimmed || allowed.test(trimmed)) continue;
      left.push(`${key} -> ${value}`);
      break;
    }
  }
  assert.deepEqual(left, [], 'translate these lines');
});

test('a caption never shares one key with another meaning', () => {
  const seen = new Map();
  const twice = [];
  for (const match of localization.matchAll(/'((?:\\'|[^'])*)'\s*=>\s*'((?:\\'|[^'])*)'/g)) {
    if (seen.has(match[1])) twice.push(`${match[1]} (${seen.get(match[1])} and ${match[2]})`);
    else seen.set(match[1], match[2]);
  }
  assert.deepEqual(twice, [], 'one caption, one Russian line');
});
