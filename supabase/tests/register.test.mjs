import { test } from 'node:test';
import assert from 'node:assert/strict';
import { register } from '../functions/snake-nest-register/index.ts';

const env = { get: name => ({ SUPABASE_URL: 'https://example.invalid', SUPABASE_SERVICE_ROLE_KEY: 'service-test', RESEND_API_KEY: 'resend-test' })[name] };
const request = body => new Request('https://example.invalid/register', { method: 'POST', body: JSON.stringify(body) });
const ok = data => new Response(JSON.stringify(data), { status: 200 });
const id = '0e44e138-cefb-45c1-9881-296f5a81ec81';

test('register sends credentials only to Resend and not to the caller', async () => {
  const calls = [];
  const fetcher = async (url, options) => {
    calls.push([url, options]);
    if (url.includes('reserve_registration')) return ok(true);
    if (url.includes('/admin/users')) return ok({ id });
    if (url.includes('/snake_nest_profiles')) return ok([{ username: 'snake_abc' }]);
    if (url.includes('api.resend.com')) return ok({ id: 'mail' });
    throw Error('unexpected request');
  };
  const response = await register(request({ email: ' Test@example.invalid ' }), env, fetcher);
  assert.equal(response.status, 200);
  const message = await response.text();
  assert.equal(JSON.parse(message).sent, true);
  const mail = JSON.parse(calls[3][1].body);
  assert.deepEqual(mail.to, ['test@example.invalid']);
  assert.match(mail.text, /Password: [a-f0-9]{48}/);
  assert.match(mail.text, /Username: snake_abc/);
  assert.match(mail.html, /Password: [a-f0-9]{48}/);
  assert.match(mail.html, /Email: test@example.invalid/);
  assert.ok(!message.includes(mail.text));
  assert.ok(!message.includes(id));
  assert.equal(calls[3][1].headers['Idempotency-Key'], `snake-nest-signup/${id}`);
});

test('rejects invalid email without calling services', async () => {
  const response = await register(request({ email: 'nope' }), env, () => { throw Error('unexpected'); });
  assert.equal(response.status, 400);
});

test('blocked reservations do not create accounts or send email', async () => {
  let calls = 0;
  const response = await register(request({ email: 'a@example.invalid' }), env, async () => { calls++; return ok(false); });
  assert.equal(response.status, 200);
  assert.equal((await response.json()).sent, false);
  assert.equal(calls, 1);
});

test('provider rejection deletes only the new account', async () => {
  const calls = [];
  const fetcher = async (url, options) => {
    calls.push([url, options]);
    if (options?.method === 'DELETE') return ok({});
    if (url.includes('reserve_registration')) return ok(true);
    if (url.includes('/admin/users')) return ok({ id });
    if (url.includes('/snake_nest_profiles')) return ok([{ username: 'snake_abc' }]);
    return new Response('', { status: 429 });
  };
  assert.equal((await register(request({ email: 'a@example.invalid' }), env, fetcher)).status, 503);
  assert.equal(calls.at(-1)[1].method, 'DELETE');
  assert.ok(calls.at(-1)[0].endsWith(id));
});

test('ambiguous network failure does not delete a possibly delivered account', async () => {
  const calls = [];
  const fetcher = async (url, options) => {
    calls.push([url, options]);
    if (url.includes('reserve_registration')) return ok(true);
    if (url.includes('/admin/users')) return ok({ id });
    if (url.includes('/snake_nest_profiles')) return ok([{ username: 'snake_abc' }]);
    throw Error('network timeout');
  };
  assert.equal((await register(request({ email: 'a@example.invalid' }), env, fetcher)).status, 503);
  assert.ok(!calls.some(([, options]) => options?.method === 'DELETE'));
});
