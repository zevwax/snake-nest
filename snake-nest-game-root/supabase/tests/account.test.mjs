import { test } from 'node:test';
import assert from 'node:assert/strict';
import { account as realAccount } from '../functions/snake-nest-account/index.ts';
const account = (request, env, fetcher) => realAccount(request, env, (url, opts) => url.endsWith('/snake_nest_require_active_account_lease') ? Promise.resolve(new Response('null', {status:200})) : fetcher(url,opts));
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

test('only a confirmed non-internal email is exposed as linked', async () => {
  for (const [email, confirmed, expected] of [
    ['abc@snake-nest.invalid', '2026-01-01T00:00:00Z', ''],
    ['user@example.com', null, ''],
    ['user@example.com', '2026-01-01T00:00:00Z', 'user@example.com'],
  ]) {
    const result = await account(req({ action: 'get' }), env, async url =>
      url.endsWith('/auth/v1/user') ? ok({ id, email, email_confirmed_at: confirmed }) : ok([{ username: 'snake', passwordless: true }]));
    assert.equal((await result.json()).email, expected);
  }
});
test('password changes require confirmed non-internal email', async () => {
  for (const [email, confirmed, allowed] of [
    ['abc@snake-nest.invalid', '2026-01-01T00:00:00Z', false],
    ['ABC@SNAKE-NEST.INVALID', '2026-01-01T00:00:00Z', false],
    ['user@example.com', null, false],
    ['', '2026-01-01T00:00:00Z', false],
    ['user@example.com', '2026-01-01T00:00:00Z', true],
  ]) {
    let updates = 0;
    const result = await account(req({ action: 'password', value: 'password123' }), env, async (url, opts) => {
      if (opts.method === 'PUT') { updates++; return ok({}); }
      return ok({ id, email, email_confirmed_at: confirmed });
    });
    assert.equal(result.status, allowed ? 200 : 400);
    assert.equal(updates, allowed ? 1 : 0);
  }
});

test('first email link sends stable credentials then finalizes and never returns password', async () => {
  const creds = { get: n => ({ SUPABASE_URL: 'https://example.invalid', SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_ROLE_KEY: 'service', RESEND_API_KEY: 'resend' })[n] };
  const attempt = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
  const calls = [];
  const fake = async (url, opts) => {
    calls.push([url, opts]);
    if (url.endsWith('/auth/v1/user')) return ok({ id, email: 'internal@snake-nest.invalid' });
    if (url.endsWith('/snake_nest_begin_email_link')) return ok({ attempt, username: 'snake', email: 'player@example.com' });
    if (url === 'https://api.resend.com/emails') return ok({ id: 'mail' });
    if (url.endsWith('/snake_nest_finish_email_link')) return ok({ linked: true, email: 'player@example.com' });
    throw Error(url);
  };
  const result = await account(req({ action: 'link_email', value: 'player@example.com' }), creds, fake);
  const data = await result.json();
  assert.equal(result.status, 200); assert.deepEqual(data, { linked: true, email: 'player@example.com' });
  const mail = JSON.parse(calls[2][1].body), finish = JSON.parse(calls[3][1].body);
  assert.match(finish.password, /^[a-z]+_[a-z]+$/);
  assert.ok(mail.text.includes(`Username: snake\nPassword: ${finish.password}`));
  assert.equal(calls[2][1].headers['Idempotency-Key'], `snake-nest-email-link/${attempt}`);
  assert.equal(JSON.stringify(data).includes(finish.password), false);
  const again = await account(req({ action: 'link_email', value: 'player@example.com' }), creds, fake);
  assert.equal(again.status, 200);
  assert.equal(JSON.parse(calls[7][1].body).password, finish.password);
});

test('rejected or ambiguous delivery never invokes account finalization', async () => {
  const creds = { get: n => ({ SUPABASE_URL: 'https://example.invalid', SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_ROLE_KEY: 'service', RESEND_API_KEY: 'resend' })[n] };
  for (const ambiguous of [false, true]) {
    const calls=[];
    const result = await account(req({action:'link_email', value:'player@example.com'}), creds, async (url) => {
      calls.push(url);
      if(url.endsWith('/auth/v1/user')) return ok({id});
      if(url.endsWith('/snake_nest_begin_email_link')) return ok({attempt:'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',username:'snake',email:'player@example.com'});
      if(url==='https://api.resend.com/emails') { if (ambiguous) throw Error('timeout'); return new Response('',{status:400}); }
      throw Error('unexpected');
    });
    assert.equal(result.status,503);
    assert.equal(calls.some(url=>url.endsWith('/snake_nest_finish_email_link')),false);
  }
});


test('forwards per-process lease to profile requests', async () => {
 const seen=[]; const req=new Request('https://example.invalid',{method:'POST',headers:{authorization:'Bearer valid.token','x-snake-lease':'a'.repeat(64)},body:JSON.stringify({action:'get'})});
 const r=await account(req,env,async (url,opts)=>{seen.push(opts.headers);return url.endsWith('/auth/v1/user')?ok({id,email:'a@example.invalid',created_at:'2026-01-01T00:00:00Z'}):ok([{username:'snake',passwordless:true}]);});
 assert.equal(r.status,200); assert.equal(seen[1]['x-snake-lease'],'a'.repeat(64));
});


test('account service rejects requests without a live account lease', async () => {
 const calls=[]; const r=await realAccount(req({action:'password',value:'safe_password'}),env,async (url,opts)=>{calls.push(url); if(url.endsWith('/auth/v1/user'))return ok({id}); if(url.endsWith('/snake_nest_require_active_account_lease'))return new Response('',{status:401});throw new Error('unexpected');});
 assert.equal(r.status,401); assert.equal((await r.json()).error,'Session expired'); assert.equal(calls.length,2);
});
