const { test } = require('node:test');
const assert = require('node:assert/strict');
const api = require('../../snake-nest-db-root/netlify/functions/api.js');
process.env.SNAKE_ADMIN_KEY = 'test-long-admin-key-12345678901234567890';
process.env.SUPABASE_SERVICE_ROLE_KEY = 'test-service-key';
const req = (path,method='GET',body,headers={}) => ({path:'/api/'+path,httpMethod:method,body:body&&JSON.stringify(body),headers:{host:'snake-nest-db.netlify.app',...headers}});
test('authentication and safe dashboard',async()=>{
 global.fetch=async (url,opts)=>({ok:true,json:async()=>url.endsWith('reserve')?true:{users:[{state:{format:1,snapshot:['h',[[['y','net_token'],['s','secret']],[['y','foils'],['a',[['s','snake']]]]]]}}]}});
 assert.equal((await api.handler(req('dashboard'))).statusCode,401);
 assert.equal((await api.handler(req('login','POST',{key:'incorrect'}))).statusCode,401);
 let login=await api.handler(req('login','POST',{key:process.env.SNAKE_ADMIN_KEY}));assert.equal(login.statusCode,200);assert.match(login.headers['Set-Cookie'],/HttpOnly; Secure; SameSite=Strict/);assert.ok(!login.headers['Set-Cookie'].includes(process.env.SNAKE_ADMIN_KEY));
 let cookie=login.headers['Set-Cookie'].split(';')[0], res=await api.handler(req('dashboard','GET',null,{cookie}));assert.equal(res.statusCode,200);assert.ok(!res.body.includes('secret'));assert.deepEqual(JSON.parse(res.body).users[0].state.foils,['snake']);
 assert.equal((await api.handler(req('dashboard','GET',null,{cookie:cookie+'a'}))).statusCode,401);
 assert.equal((await api.handler(req('login','POST',{key:'x'},{origin:'https://evil.invalid'}))).statusCode,403);
});
test('login fails closed if rate limiter fails',async()=>{global.fetch=async()=>({ok:false});assert.equal((await api.handler(req('login','POST',{key:process.env.SNAKE_ADMIN_KEY}))).statusCode,503)});
test('tamper resistant, expiring signed cookie',()=>{let key='01234567890123456789012345678912',cookie=api._test.makeSession(key);assert.equal(api._test.valid(cookie,key),true);assert.equal(api._test.valid(cookie+'0',key),false);assert.equal(api._test.valid(cookie,'other'),false)});
