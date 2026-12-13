const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// Red pixels cannot be multiplied into their hue shift, so every sprite that
// contains red is pre-rotated once per shift by tools/hue_variants/generate.py.
// These checks keep the table and the generated folders in step: a missing copy
// would silently draw the documented red on every screen.
const root = path.join(__dirname, '..', 'mygame');
const sprites = path.join(root, 'sprites', 'nest');
const table = fs.readFileSync(path.join(root, 'app', 'hue_assets.rb'), 'utf8');

const section = (name) => {
  const start = table.indexOf(`${name} = {`);
  const end = table.indexOf('}', start);
  return [...table.slice(start, end).matchAll(/'([^']+)' => true/g)].map((match) => match[1]);
};
const variants = section('VARIANTS');
const tintable = section('TINTABLE');
const shifts = [-25, -10, 5, 20];

test('red sprites have a pre-rotated copy for every shift', () => {
  assert.ok(variants.length > 20, 'the table lists the red sprites');
  for (const shift of shifts) {
    for (const relative of variants) {
      const file = path.join(sprites, `hue${shift}`, relative);
      assert.ok(fs.existsSync(file), `${file} is missing`);
    }
  }
});

test('pre-rotated copies really differ from the source', () => {
  for (const relative of ['card_back.png', 'cards/moon.png', 'resources_b3e8b69/card_slots/frames/unavailable_00.png']) {
    const source = fs.readFileSync(path.join(sprites, relative));
    for (const shift of shifts) {
      const copy = fs.readFileSync(path.join(sprites, `hue${shift}`, relative));
      assert.ok(!source.equals(copy), `hue${shift}/${relative} still matches the source`);
    }
  }
});

test('white and cyan sprites are not copied', () => {
  assert.ok(!variants.includes('resources_13830/d6/result/3.png'), 'white dice are drawn as they are');
  assert.ok(!variants.includes('cards/poison.png'), 'a card without red is not copied, only tinted');
  assert.ok(tintable.includes('resources_01ed866/card/card_frame.png'), 'pure cyan frames only take the tint');
  assert.ok(tintable.includes('map/nodes/Door.png'), 'map icons are pure cyan');
  assert.ok(!tintable.includes('resources_13830/d6/result/3.png'), 'white dice are never tinted');
});

test('the generator is part of the repository', () => {
  const tool = path.join(__dirname, '..', 'tools', 'hue_variants', 'generate.py');
  assert.ok(fs.existsSync(tool), 'tools/hue_variants/generate.py');
  assert.match(fs.readFileSync(tool, 'utf8'), /SHIFTS = \[-25, -10, 5, 20\]/);
});
