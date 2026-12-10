const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

test('card assets match resources 01ed866 exactly', () => {
  const dir = path.join(__dirname, '../mygame/sprites/nest/resources_01ed866/card');
  const expected = {
    'card_frame.png': 'ab610ce21d4d7811b86f3b9824b0c08d1e2be5be065783b131998c55f41b21f7',
    'voucher_frame.png': '1e2f5ade7e0abe919c6aa912bf5aaace918dd233ce7da8ddf2903b1dc9d14819',
    'back.png': '350443b3d81c4ba1a04e19e6c2049a98ad1b245d6441e0b2a6ed2d4a75bc7e55',
    'card_content_containers_variant_1.png': 'f70ed91983974b24b352e7490fb749af8db88568ece9ace081a232a3842643b3',
    'voucher_content_containers_variant_1.png': 'e5b96105be1174e617d1feaf2c5768cf61a0fe7cdd4a645de44ceb6acff9f494',
    'voucher_content_containers_variant_2.png': 'ebfbe5e5c420a338b32dfd17c64c3fcfef43949bd6ec7fa2ce3e4c7209dd71d0',
    '2.png': 'de75928cf9bfbe03047b7fb1211441d820ed0cc213400f917af365d661f939c8',
    'card_example_en.png': 'fb60e59fa7a0fcab5647586a955378f4df4f88c9f4483e7b4da358a7aaa1d097',
    'card_example_ru.png': '3e0cd483c65157ab1a0aeeda373a5a4cdc382d9a9904453103a244f7ebb89e28'
  };
  for (const [name, sha] of Object.entries(expected)) {
    assert.equal(crypto.createHash('sha256').update(fs.readFileSync(path.join(dir, name))).digest('hex'), sha, name);
  }
});
