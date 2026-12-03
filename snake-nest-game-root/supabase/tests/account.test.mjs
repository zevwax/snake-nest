import { test } from 'node:test';
import assert from 'node:assert/strict';
import { account } from '../functions/snake-nest-account/index.ts';
const env = { get: n => ({ SUPABASE_URL: 'https://example.invalid', SUPABASE_ANON_KEY: 'anon' })[n] };
const id = '0e44e138-cefb-45c1-9881-296f5a81ec81';
const req = body => new Request('https://example.invalid', { method: 'POST', headers: { authorization: 'Bearer valid.token' }, body: JSON.stringify(body) });
const ok = value => new Response(JSON.stringify(value), { status: 200 });
test('profile belongs to verified token user', async () => {
  const calls = [];
  const result = await account(req({ action: 'get', id: 'other' }), env, async (url, opts) => {
    calls.push([url, opts]);
    return url.endsWith('/auth/v1/user') ? ok({ id, email: 'a@example.invalid', created_at: '2026-11-20T14:35:20+02:00' }) : ok([{ username: 'snake_abc', passwordless: true }]);
  });
  assert.equal(result.status, 200);
  const profile = await result.json();
  assert.equal(profile.id, id);
  assert.equal(profile.passwordless, true);
  assert.equal(profile.created_at, '2026-11-20T12:35:20.000Z');
  assert.ok(calls[1][0].includes(id));
  assert.equal(calls[1][1].headers.Authorization, 'Bearer valid.token');
});
test('invalid username is rejected before update', async () => {
  const result = await account(req({ action: 'username', value: 'NOT VALID' }), env, async () => ok({ id }));
  assert.equal(result.status, 400);
});
test('email is changed by auth, not a profile column', async () => {
  const calls = [];
  const result = await account(req({ action: 'email', value: 'b@example.invalid' }), env, async (url, options) => {
    calls.push([url, options]); return ok({ id });
  });
  assert.equal(result.status, 200);
  assert.equal(calls[1][1].method, 'PUT');
  assert.deepEqual(JSON.parse(calls[1][1].body), { email: 'b@example.invalid' });
});
test('a failed token cannot touch profiles', async () => {
  let calls = 0;
  const result = await account(req({ action: 'get' }), env, async () => { calls++; return new Response('', { status: 401 }); });
  assert.equal(result.status, 401);
  assert.equal(calls, 1);
});
