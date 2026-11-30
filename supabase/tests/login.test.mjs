import { test } from 'node:test';
import assert from 'node:assert/strict';
import { login } from '../functions/snake-nest-login/index.ts';
const env = { get: name => ({ SUPABASE_URL: 'https://example.invalid', SUPABASE_SERVICE_ROLE_KEY: 'service-test', SUPABASE_ANON_KEY: 'anon-test' })[name] };
const req = body => new Request('https://example.invalid/login', { method: 'POST', body: JSON.stringify(body) });
const ok = data => new Response(JSON.stringify(data));
const id = '0e44e138-cefb-45c1-9881-296f5a81ec81';

test('username login verifies password without returning email or service key', async () => {
  const calls = [];
  const response = await login(req({ username: 'snake_abc', password: 'secret' }), env, async (url, options) => {
    calls.push([url, options]);
    if (url.includes('reserve_login')) return ok(true);
    if (url.includes('snake_nest_profiles')) return ok([{ id }]);
    if (url.includes('/admin/users/')) return ok({ email: 'private@example.invalid' });
    if (url.includes('grant_type=password')) return ok({ access_token: 'access', refresh_token: 'refresh', expires_in: 3600, user: { email: 'private@example.invalid' } });
    throw Error('unexpected');
  });
  assert.equal(response.status, 200);
  const text = await response.text();
  assert.deepEqual(JSON.parse(text), { access_token: 'access', refresh_token: 'refresh', expires_in: 3600 });
  assert.ok(!text.includes('private@example.invalid'));
  assert.deepEqual(JSON.parse(calls[3][1].body), { email: 'private@example.invalid', password: 'secret' });
});

test('missing user uses generic auth failure', async () => {
  const response = await login(req({ username: 'unknown', password: 'wrong' }), env, async url => {
    if (url.includes('reserve_login')) return ok(true);
    if (url.includes('snake_nest_profiles')) return ok([]);
    if (url.includes('grant_type=password')) return new Response('', { status: 400 });
    throw Error('unexpected');
  });
  assert.equal(response.status, 401);
  assert.deepEqual(await response.json(), { error: 'Invalid credentials' });
});

test('rate-limited username never reaches password verification', async () => {
  let calls = 0;
  const response = await login(req({ username: 'snake_abc', password: 'wrong' }), env, async () => { calls++; return ok(false); });
  assert.equal(response.status, 429);
  assert.equal(calls, 1);
});

test('rejects malformed usernames without service calls', async () => {
  const response = await login(req({ username: 'snake%26select=*', password: 'secret' }), env, () => { throw Error('unexpected'); });
  assert.equal(response.status, 400);
});

test('a missing username cannot obtain a dummy account session', async () => {
  const response = await login(req({ username: 'unknown', password: 'wrong' }), env, async url => {
    if (url.includes('reserve_login')) return ok(true);
    if (url.includes('snake_nest_profiles')) return ok([]);
    if (url.includes('grant_type=password')) return ok({ access_token: 'must-not-leak', refresh_token: 'must-not-leak' });
    throw Error('unexpected');
  });
  assert.equal(response.status, 401);
  assert.ok(!(await response.text()).includes('must-not-leak'));
});
