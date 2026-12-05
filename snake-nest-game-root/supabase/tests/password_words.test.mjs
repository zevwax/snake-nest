import { test } from 'node:test';
import assert from 'node:assert/strict';
import { adjectives, nouns, generatePassword } from '../functions/snake-nest-account/index.ts';

test('password words are unique, lowercase and have exactly 1024 combinations', () => {
  assert.equal(adjectives.length, 32); assert.equal(new Set(adjectives).size, 32);
  assert.equal(nouns.length, 32); assert.equal(new Set(nouns).size, 32);
  assert.ok([...adjectives, ...nouns].every(word => /^[a-z]+$/.test(word)));
});

test('each byte maps uniformly and independently to a word', () => {
  const first = Array(32).fill(0), second = Array(32).fill(0);
  for (let i = 0; i < 256; i++) {
    const random = { getRandomValues(bytes) { bytes[0] = i; bytes[1] = 255 - i; return bytes; } };
    const [adj, noun] = generatePassword(random).split('_');
    first[adjectives.indexOf(adj)]++; second[nouns.indexOf(noun)]++;
  }
  assert.deepEqual(first, Array(32).fill(8)); assert.deepEqual(second, Array(32).fill(8));
});
