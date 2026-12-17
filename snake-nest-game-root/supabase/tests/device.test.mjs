import { test } from 'node:test';
import assert from 'node:assert/strict';
import { deviceService } from '../functions/snake-nest-device/index.ts';
const user = '0e44e138-cefb-45c1-9881-296f5a81ec81', session = '7e44e138-cefb-45c1-9881-296f5a81ec81';
const device = '1e44e138-cefb-45c1-9881-296f5a81ec81', installation = '2e44e138-cefb-45c1-9881-296f5a81ec81';
const key = 'a'.repeat(64), lease = 'b'.repeat(64);
const token = 'header.' + Buffer.from(JSON.stringify({session_id:session})).toString('base64url') + '.signature';
const env = { get: n => ({SUPABASE_URL:'https://example.invalid', SUPABASE_ANON_KEY:'anon', SUPABASE_SERVICE_ROLE_KEY:'service', SNAKE_NEST_DEVICE_ENCRYPTION_KEY:'z'.repeat(64)})[n] };
const request = (data, headers={}) => new Request('https://example.invalid', {method:'POST',headers:{authorization:`Bearer ${token}`,...headers},body:JSON.stringify(data)});
const ok = data => new Response(JSON.stringify(data),{status:200});

test('generates cryptographic installation identifier and key', async () => {
 const a=await (await deviceService(request({action:'new_installation'}),env)).json();
 const b=await (await deviceService(request({action:'new_installation'}),env)).json();
 assert.match(a.installation_key,/^[a-f0-9]{64}$/); assert.notEqual(a.installation_key,b.installation_key); assert.notEqual(a.installation_id,b.installation_id);
});

test('never uses client supplied IP and fails closed without proxy IP', async () => {
 let calls=0; const r=await deviceService(request({action:'auto_login',installation_id:installation,installation_key:key,ip:'192.0.2.1'},{'x-forwarded-for':'192.0.2.1'}),env,async()=>{calls++;return ok([])});
 assert.equal(r.status,503); assert.equal(calls,0);
});

test('active lease required for managing trusted devices', async () => {
 const calls=[]; const fetcher=async(url,opts)=>{calls.push([url,opts]); if(url.endsWith('/auth/v1/user'))return ok({id:user}); if(url.endsWith('/snake_nest_heartbeat_active_account'))return ok(false); throw new Error('unexpected');};
 const r=await deviceService(request({action:'trust',installation_id:installation,installation_key:key,lease_token:lease},{'cf-connecting-ip':'192.0.2.1'}),env,fetcher);
 assert.equal(r.status,401); assert.equal(calls.length,2);
});

test('duplicate login rejected and session identity is verified', async () => {
 const calls=[]; const fetcher=async(url,opts)=>{calls.push([url,opts]); if(url.endsWith('/auth/v1/user')) return ok({id:user}); if(url.endsWith('/snake_nest_claim_active_account')) return ok({claimed:false}); throw new Error('unexpected');};
 const r=await deviceService(request({action:'claim'}),env,fetcher); assert.equal(r.status,409);
 assert.equal((await r.json()).error,'Someone is already playing on this account');
 assert.deepEqual(JSON.parse(calls[1][1].body),{target:user,auth_session:session});
});

test('trust uses gateway address, not request address', async () => {
 const calls=[]; const fetcher=async(url,opts)=>{calls.push([url,opts]); if(url.endsWith('/auth/v1/user')) return ok({id:user}); if(url.endsWith('/snake_nest_heartbeat_active_account'))return ok(true); if(url.endsWith('/snake_nest_trust_device'))return ok(device); throw new Error('unexpected');};
 const r=await deviceService(request({action:'trust',installation_id:installation,installation_key:key,lease_token:lease,ip:'198.51.100.2'},{'cf-connecting-ip':'192.0.2.1','x-forwarded-for':'198.51.100.2'}),env,fetcher);
 assert.equal(r.status,200); const body=JSON.parse(calls[2][1].body); assert.equal(body.client_ip,'192.0.2.1'); assert.equal(body.target,user);
});

test('auto login returns credentials only after trusted match and lease acquisition', async () => {
 const calls=[]; let found=0;
 const fetcher=async(url,opts)=>{calls.push([url,opts]);
  if(url.endsWith('/snake_nest_find_trusted_device')){found++;return ok([{user_id:user,device_id:device}]);}
  if(url.includes('/auth/v1/admin/users/'))return ok({email:'hidden@snake-nest.invalid'});
  if(url.endsWith('/auth/v1/admin/generate_link'))return ok({hashed_token:'hash'});
  if(url.endsWith('/auth/v1/verify'))return ok({access_token:token,refresh_token:'refresh',expires_in:3600});
  if(url.endsWith('/auth/v1/user'))return ok({id:user});
  if(url.endsWith('/snake_nest_claim_active_account'))return ok({claimed:true,lease_token:lease});
  if(url.endsWith('/snake_nest_touch_trusted_devices'))return ok(true);
  throw new Error('unexpected');
 };
 const result=await deviceService(request({action:'auto_login',installation_id:installation,installation_key:key},{'cf-connecting-ip':'192.0.2.1'}),env,fetcher);
 const body=await result.json(); assert.equal(result.status,200); assert.equal(body.trusted,true); assert.equal(body.lease_token,lease); assert.equal(body.refresh_token,'refresh'); assert.equal(found,2);
 assert.ok(calls.findIndex(([u])=>u.endsWith('/snake_nest_claim_active_account')) < calls.findIndex(([u])=>u.endsWith('/snake_nest_touch_trusted_devices')));
});

test('revoked trust during auto login releases lease and returns no tokens', async () => {
 let found=0, released=false;
 const fetcher=async(url)=>{
  if(url.endsWith('/snake_nest_find_trusted_device'))return ok(++found===1?[{user_id:user,device_id:device}]:[]);
  if(url.includes('/auth/v1/admin/users/'))return ok({email:'hidden@snake-nest.invalid'});
  if(url.endsWith('/auth/v1/admin/generate_link'))return ok({hashed_token:'hash'});
  if(url.endsWith('/auth/v1/verify'))return ok({access_token:token,refresh_token:'refresh'});
  if(url.endsWith('/auth/v1/user'))return ok({id:user});
  if(url.endsWith('/snake_nest_claim_active_account'))return ok({claimed:true,lease_token:lease});
  if(url.endsWith('/snake_nest_release_active_account')) {released=true;return ok(null);}
  throw new Error('unexpected');
 };
 const result=await deviceService(request({action:'auto_login',installation_id:installation,installation_key:key},{'cf-connecting-ip':'192.0.2.1'}),env,fetcher);
 assert.deepEqual(await result.json(),{trusted:false}); assert.equal(released,true);
});

test('auto login denies occupied account without exposing created auth session', async () => {
 const fetcher=async(url)=>{
  if(url.endsWith('/snake_nest_find_trusted_device'))return ok([{user_id:user,device_id:device}]);
  if(url.includes('/auth/v1/admin/users/'))return ok({email:'hidden@snake-nest.invalid'});
  if(url.endsWith('/auth/v1/admin/generate_link'))return ok({hashed_token:'hash'});
  if(url.endsWith('/auth/v1/verify'))return ok({access_token:token,refresh_token:'refresh'});
  if(url.endsWith('/auth/v1/user'))return ok({id:user});
  if(url.endsWith('/snake_nest_claim_active_account'))return ok({claimed:false});
  throw new Error('unexpected');
 };
 const result=await deviceService(request({action:'auto_login',installation_id:installation,installation_key:key},{'cf-connecting-ip':'192.0.2.1'}),env,fetcher);
 assert.equal(result.status,409); assert.deepEqual(await result.json(),{error:'Someone is already playing on this account'});
});


test('release accepts empty PostgREST void response', async () => {
 const fetcher=async(url)=>url.endsWith('/auth/v1/user')?ok({id:user}):new Response(null,{status:204});
 const r=await deviceService(request({action:'release',lease_token:lease}),env,fetcher);
 assert.equal(r.status,200); assert.deepEqual(await r.json(),{released:true});
});

test('failed last-online update releases newly claimed lease', async () => {
 let released=false; const fetcher=async(url)=>{
  if(url.endsWith('/auth/v1/user'))return ok({id:user});
  if(url.endsWith('/snake_nest_claim_active_account'))return ok({claimed:true,lease_token:lease});
  if(url.endsWith('/snake_nest_touch_trusted_devices'))return new Response('',{status:500});
  if(url.endsWith('/snake_nest_release_active_account')){released=true;return new Response(null,{status:204});}
  throw new Error('unexpected');
 };
 const r=await deviceService(request({action:'claim'}),env,fetcher); assert.equal(r.status,503); assert.equal(released,true);
});

test('launch screen takes the address from the gateway, never from the body', async () => {
 const calls=[]; const fetcher=async(url,opts)=>{calls.push([url,opts]); if(url.endsWith('/snake_nest_ip_seen')) return ok(true); throw new Error('unexpected');};
 const r=await deviceService(request({action:'seen',ip:'198.51.100.2'},{'cf-connecting-ip':'192.0.2.1','x-forwarded-for':'198.51.100.2'}),env,fetcher);
 assert.equal(r.status,200); assert.deepEqual(await r.json(),{seen:true});
 assert.equal(JSON.parse(calls[0][1].body).client_ip,'192.0.2.1');
});

test('launch screen fails closed without a gateway address', async () => {
 let calls=0; const r=await deviceService(request({action:'seen',ip:'192.0.2.1'},{'x-forwarded-for':'192.0.2.1'}),env,async()=>{calls++;return ok(true)});
 assert.equal(r.status,503); assert.equal(calls,0);
});

test('an unreadable answer opens the sign-up screen', async () => {
 const r=await deviceService(request({action:'seen'},{'cf-connecting-ip':'192.0.2.1'}),env,async()=>ok(null));
 assert.equal(r.status,200); assert.deepEqual(await r.json(),{seen:false});
});
