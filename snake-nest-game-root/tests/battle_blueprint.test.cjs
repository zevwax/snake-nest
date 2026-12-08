const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

// The overlay is the resource table_sprite, preserving all alpha and black
// fills. Only 402 baked-in main-deck logo pixels become opaque black so that
// an empty deck does not show a phantom back. Pin both files to catch any
// accidental transparency conversion or alteration of the original blueprint.
test('battle table retains the source blueprint and opaque fills', () => {
  const dir = path.join(__dirname, '../mygame/sprites/nest/resources_5299979');
  const hash = name => crypto.createHash('sha256').update(fs.readFileSync(path.join(dir, name))).digest('hex');
  assert.equal(hash('table_sprite.png'), 'd45d044a80943d889cb9b7573a17ce57917a533ce75a7c2e8784368234f39d02');
  assert.equal(hash('battle_table_overlay.png'), '0e50ea6195b9293663533287e0e9cd9992439176bf2bcfd354052d27e47be764');
});
