const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const appDir = path.join(__dirname, '..', 'mygame', 'app');
const read = (name) => fs.readFileSync(path.join(appDir, name), 'utf8');

// mruby - and the game runs on mruby - divides two Integers into a Float: 7 / 3
// is 2.333, while the headless suite runs CRuby, where the same expression is 2.
// A frame name built from that quotient is "2.333", the file of that name does
// not exist, and the engine draws its missing-sprite checkerboard: that is
// exactly how the campfire of the drop vanished from the pause and from the
// remove screen while its twenty frames sat on the disk. Integer#div, #floor and
// #to_i cut a quotient; a bare one may not reach the name of a sprite.
test('the campfire cuts its frame with integer division', () => {
  const source = read('campfire.rb');
  const index = source.slice(source.indexOf('def campfire_frame_index'),
                             source.indexOf('def campfire_frame_name_for'));
  assert.match(index, /div\(CAMPFIRE_FRAME_TICKS\)/);
  assert.doesNotMatch(index, /\/\s*CAMPFIRE_FRAME_TICKS/);
  const name = source.slice(source.indexOf('def campfire_frame_name_for'),
                            source.indexOf('def campfire_frame_name\n'));
  assert.match(name, /to_i\.to_s\.rjust\(2, '0'\)/);
});

test('no sprite frame name is built from a plain quotient', () => {
  const offenders = [];
  fs.readdirSync(appDir)
    .filter((name) => name.endsWith('.rb'))
    .forEach((name) => {
      read(name).split('\n').forEach((line, i) => {
        if (!/rjust\(2, '0'\)/.test(line)) return;
        const expression = line.slice(0, line.indexOf('rjust(2'));
        // A division, not the slashes of a path: it is spaced out or it divides
        // by a constant.
        if (!/\s\/\s|\/\s*[A-Z][A-Z0-9_]{2,}\b/.test(expression)) return;
        if (/(\.to_i|\.floor|\.div\(|\.round)/.test(expression)) return;
        offenders.push(`${name}:${i + 1}: ${line.trim()}`);
      });
    });
  assert.deepEqual(offenders, []);
});
