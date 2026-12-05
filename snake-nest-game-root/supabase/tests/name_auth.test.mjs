import { test } from 'node:test';
import assert from 'node:assert/strict';
import { nameAuth } from '../functions/snake-nest-name-auth/index.ts';
const env = { get: key => ({ SUPABASE_URL: 'https://test.invalid', SUPABASE_SERVICE_ROLE_KEY: 'service', SUPABASE_ANON_KEY: 'anon' })[key] };
const id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const req = body => new Request('https://test.invalid', { method:'POST', body: JSON.stringify(body) });
const ok = x => new Response(JSON.stringify(x), { status: 200 });
const sess = { access_token: 'access', refresh_token: 'refresh', expires_in: 3600 };
test('registration creates a name-only account without exposing internal credentials', async () => {
  let seenName; const calls = [];
  const result = await nameAuth(req({ action:'register', username:'HELLO' }), env, async (url, opts) => {
    calls.push([url, opts]);
    if (url.endsWith('snake_nest_reserve_registration')) return ok(true);
    if (url.endsWith('/admin/users')) return ok({ id });
    if (url.endsWith('snake_nest_claim_name')) { seenName=JSON.parse(opts.body).requested; return ok('hello_1234'); }
    if (url.includes('/snake_nest_profiles?id=')) return ok([{id}]);
    if (url.endsWith('/admin/generate_link')) return ok({hashed_token:'one-time'});
    if (url.endsWith('/auth/v1/verify')) return ok(sess);
    throw Error(url);
  });
  assert.equal(result.status, 200); assert.equal(seenName,'hello');
  assert.deepEqual(await result.json(), { ...sess, username:'hello_1234' });
  assert.ok(calls.some(([,o])=>o.method === 'PATCH' && JSON.parse(o.body).passwordless === true));
});
test('check returns password prompt for existing protected accounts', async () => {
  const calls=[];
  const result=await nameAuth(req({action:'check',username:'SNAKE'}),env,async (url,opts)=>{
    calls.push(url);
    if(url.endsWith('snake_nest_reserve_login')) return ok(true);
    if(url.includes('/snake_nest_profiles?')) return ok([{id,passwordless:false}]);
    throw Error(url);
  });
  assert.deepEqual(await result.json(),{password_required:true}); assert.equal(calls.length,2);
});
test('passwordless check signs in without returning the service credential', async () => {
  const result=await nameAuth(req({action:'check',username:'snake'}),env,async (url,opts)=>{
    if(url.endsWith('snake_nest_reserve_login')) return ok(true);
    if(url.includes('/snake_nest_profiles?')) return ok([{id,passwordless:true}]);
    if(url.includes('/admin/users/')) return ok({id,email:'synthetic@snake-nest.invalid'});
    if(url.endsWith('/admin/generate_link')) return ok({hashed_token:'one-time'});
    if(url.endsWith('/auth/v1/verify')) return ok(sess);
    throw Error(url);
  });
  assert.equal(result.status,200); assert.deepEqual(await result.json(),{...sess,username:'snake'});
});
test('invalid input and failed registration are handled safely', async () => {
  let calls=0;
  const bad=await nameAuth(req({action:'check',username:'bad!'}),env,async()=>{calls++;return ok(true)});
  assert.equal(bad.status,400); assert.equal(calls,0);
  let deleted=false;
  const fail=await nameAuth(req({action:'register',username:''}),env,async(url,opts)=>{
    if(url.endsWith('snake_nest_reserve_registration')) return ok(true);
    if(url.endsWith('/admin/users')) return ok({id});
    if(url.endsWith('snake_nest_claim_name')) return new Response('',{status:500});
    if(opts.method==='DELETE') {deleted=true; return ok({});}
    throw Error(url);
  });
  assert.equal(fail.status,503); assert.equal(deleted,true);
});

test('setting password during passwordless check does not return the session', async () => {
  let profileReads=0;
  const result=await nameAuth(req({action:'check',username:'snake'}),env,async (url,opts)=>{
    if(url.endsWith('snake_nest_reserve_login')) return ok(true);
    if(url.includes('/snake_nest_profiles?')) { profileReads++; return ok([{id,passwordless:profileReads===1}]); }
    if(url.includes('/admin/users/')) return ok({id,email:'synthetic@snake-nest.invalid'});
    if(url.endsWith('/admin/generate_link')) return ok({hashed_token:'one-time'});
    if(url.endsWith('/auth/v1/verify')) return ok(sess);
    throw Error(url);
  });
  assert.deepEqual(await result.json(),{password_required:true});
});

test('password login delegates verification to auth', async () => {
  let passwordSeen;
  const result=await nameAuth(req({action:'login',username:'SNAKE',password:'my-password'}),env,async (url,opts)=>{
    if(url.endsWith('snake_nest_reserve_login')) return ok(true);
    if(url.includes('/snake_nest_profiles?')) return ok([{id,passwordless:false}]);
    if(url.includes('/admin/users/')) return ok({id,email:'player@example.invalid'});
    if(url.includes('/auth/v1/token?')) { passwordSeen=JSON.parse(opts.body).password; return ok(sess); }
    throw Error(url);
  });
  assert.equal(result.status,200); assert.equal(passwordSeen,'my-password');
  assert.deepEqual(await result.json(),{...sess,username:'snake'});
});


test('pending first password login displays email, then successful login clears notice', async () => {
  const calls = [];
  const fetcher = async (url, opts) => {
    calls.push([url, opts]);
    if (url.endsWith('snake_nest_reserve_login')) return ok(true);
    if (url.includes('/snake_nest_profiles?') && opts.method === 'PATCH') return ok([]);
    if (url.includes('/snake_nest_profiles?')) return ok([{ id, passwordless: false, password_email_notice_pending: true, linked_email: 'player@example.com' }]);
    if (url.includes('/admin/users/')) return ok({ id, email: 'player@example.com' });
    if (url.includes('/auth/v1/token?')) return ok(sess);
    throw Error(url);
  };
  const check = await nameAuth(req({ action: 'check', username: 'snake' }), env, fetcher);
  assert.deepEqual(await check.json(), { password_required: true, password_sent_email: 'player@example.com' });
  const login = await nameAuth(req({ action: 'login', username: 'snake', password: 'blue_chair' }), env, fetcher);
  assert.equal(login.status, 200);
  assert.ok(calls.some(([, opts]) => opts.method === 'PATCH' && JSON.parse(opts.body).password_email_notice_pending === false));
});

test('failed password login leaves the pending email notice intact', async () => {
  let patched = false;
  const result = await nameAuth(req({ action: 'login', username: 'snake', password: 'bad' }), env, async (url, opts) => {
    if (url.endsWith('snake_nest_reserve_login')) return ok(true);
    if (url.includes('/snake_nest_profiles?')) { if (opts.method === 'PATCH') patched = true; return ok([{ id, passwordless: false, password_email_notice_pending: true, linked_email: 'player@example.com' }]); }
    if (url.includes('/admin/users/')) return ok({ id, email: 'player@example.com' });
    if (url.includes('/auth/v1/token?')) return new Response('', { status: 401 });
    throw Error(url);
  });
  assert.equal(result.status, 401); assert.equal(patched, false);
});
