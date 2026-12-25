const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// snake-nest-download-root is deployed to the site as is, so the archive inside
// it has to be the build that the game itself calls current. A stale or
// misnamed zip means players download an old or missing game.
const root = path.join(__dirname, '..', '..');
const downloadRoot = path.join(root, 'snake-nest-download-root');
const downloadDir = path.join(downloadRoot, 'download');
const index = fs.readFileSync(path.join(downloadRoot, 'index.html'), 'utf8');
const release = fs.readFileSync(path.join(root, 'snake-nest-game-root', 'mygame', 'app', 'release.rb'), 'utf8');

const version = release.match(/CLIENT_VERSION\s*=\s*(\d+)/)[1].padStart(4, '0');
const expected = `snake_nest_v${version}.zip`;
const archives = fs.readdirSync(downloadDir).filter((name) => name.endsWith('.zip'));

test('the deploy folder holds exactly one archive, named after the client version', () => {
  assert.deepEqual(archives, [expected]);
});

test('the download button points at the manually placed exe and names the client version', () => {
  const links = [...index.matchAll(/href="(\/download\/[^"]+)"/g)].map((match) => match[1]);
  assert.deepEqual(links, ['/download/Snake_Nest.exe']);
  assert.ok(index.includes(`Download V${version} for Windows`), 'button text names the client version');
});

test('the archive is a complete playable build', () => {
  const file = path.join(downloadDir, expected);
  const size = fs.statSync(file).size;
  // GitHub refuses files above 100 MB; keep the deploy archive well below it.
  assert.ok(size < 100 * 1024 * 1024, `archive is ${Math.round(size / 1048576)} MB`);
  const head = fs.readFileSync(file, { encoding: 'latin1', flag: 'r' });
  for (const entry of [
    'Snake Nest/dragonruby.exe',
    'Snake Nest/mygame/app/main.rb',
    'Snake Nest/mygame/app/map_pawn.rb',
    'Snake Nest/mygame/app/map_screen.rb',
    'Snake Nest/mygame/app/release.rb',
    'Snake Nest/mygame/sprites/nest/resources_331c410/nodes/Shop.png',
    'Snake Nest/mygame/sprites/nest/resources_331c410/nodes/Door.png',
  ]) {
    assert.ok(head.includes(entry), `archive is missing ${entry}`);
  }
  assert.ok(!head.includes('Snake Nest/mygame/app/repl.rb'), 'template file leaked into the build');
});
