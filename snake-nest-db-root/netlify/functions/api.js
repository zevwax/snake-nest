'use strict';
const crypto = require('node:crypto');
const BASE = 'https://ieypkiicvvnmvnvkxlea.supabase.co';
const result=(status,body,headers={})=>({statusCode:status,headers:{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff',...headers},body:JSON.stringify(body)});
function equal(a,b){ const x=crypto.createHash('sha256').update(a).digest(), y=crypto.createHash('sha256').update(b).digest();return crypto.timingSafeEqual(x,y); }
function sign(text,key){return crypto.createHmac('sha256',key).update('snake-nest-cookie-v1:'+text).digest('hex')}
function makeSession(key){const t=String(Math.floor(Date.now()/1000)), n=crypto.randomBytes(16).toString('hex'), body=t+'.'+n;return body+'.'+sign(body,key)}
function valid(raw,key){if(!raw||!key)return false;let p=raw.split('.');if(p.length!==3||!/^\d{10,12}$/.test(p[0])||!/^[a-f0-9]{32}$/.test(p[1])||!/^[a-f0-9]{64}$/.test(p[2]))return false;const t=Number(p[0]),now=Date.now()/1000;return t<=now+60&&now-t<=604800&&equal(p[2],sign(p[0]+'.'+p[1],key))}
function decode(v,depth=0){if(depth>32||!Array.isArray(v)||!v.length)throw Error('invalid');let [tag,x]=v;if(tag==='n')return null;if((tag==='s'||tag==='y')&&typeof x==='string')return x;if(tag==='b'&&typeof x==='boolean')return x;if(tag==='d'&&typeof x==='number'&&Number.isFinite(x))return x;if(tag==='a'&&Array.isArray(x)&&x.length<=10000)return x.map(q=>decode(q,depth+1));if(tag==='h'&&Array.isArray(x)&&x.length<=10000){let out=Object.create(null);for(const p of x){if(!Array.isArray(p)||p.length!==2)throw Error('invalid');let k=decode(p[0],depth+1);if(!['string','number'].includes(typeof k))throw Error('invalid');out[String(k)]=decode(p[1],depth+1)}return out}throw Error('invalid')}
function clean(state){try{if(state?.format!==1)return null;const obj=decode(state.snapshot);if(!obj||Array.isArray(obj)||typeof obj!=='object')return null;for(const k of Object.keys(obj))if(k.startsWith('net_'))delete obj[k];return obj}catch{return null}}
async function rpc(name,key){let r=await fetch(`${BASE}/rest/v1/rpc/${name}`,{method:'POST',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:'{}',signal:AbortSignal.timeout(12000)});if(!r.ok)throw Error('upstream');return r.json()}
exports.handler=async event=>{
  const key=process.env.SNAKE_ADMIN_KEY||'', service=process.env.SUPABASE_SERVICE_ROLE_KEY||'';
  const action=(event.path||'').split('/').filter(Boolean).pop(), method=event.httpMethod;
  const cookie=(event.headers?.cookie||'').split(';').map(s=>s.trim()).find(s=>s.startsWith('snake_admin='))?.slice(12);
  const authenticated=key.length>=32&&valid(cookie,key);
  if(action==='session'&&method==='GET')return result(200,{authenticated});
  if(method==='POST'){
    const origin=event.headers?.origin,host=event.headers?.host;
    if(origin&&origin!==`https://${host}`)return result(403,{error:'Запрос с другого сайта запрещён'});
  }
  if(action==='logout'&&method==='POST')return result(200,{ok:true},{'Set-Cookie':'snake_admin=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0'});
  if(action==='login'&&method==='POST'){
    if(key.length<32||!service)return result(503,{error:'В Netlify не настроены серверные переменные.'});
    if(!event.body||event.body.length>2048)return result(400,{error:'Некорректный запрос'});
    let input;try{input=JSON.parse(event.body);if(typeof input.key!=='string')throw Error()}catch{return result(400,{error:'Некорректный запрос'})}
    try{if(await rpc('snake_nest_admin_login_reserve',service)!==true)return result(429,{error:'Слишком много попыток. Подождите 15 минут.'})}catch{return result(503,{error:'Защита входа недоступна. Попробуйте позже.'})}
    if(!equal(input.key,key))return result(401,{error:'Неверный ключ'});
    return result(200,{ok:true},{'Set-Cookie':`snake_admin=${makeSession(key)}; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=604800`});
  }
  if(action==='dashboard'&&method==='GET'){
    if(!authenticated)return result(401,{error:'Требуется вход'});
    if(!service)return result(503,{error:'В Netlify не настроен SUPABASE_SERVICE_ROLE_KEY'});
    try{let data=await rpc('snake_nest_admin_snapshot',service);if(!Array.isArray(data.users))throw Error('invalid');for(const u of data.users)u.state=clean(u.state);return result(200,data)}catch{return result(502,{error:'Не удалось получить данные Supabase'})}
  }
  return result(404,{error:'Не найдено'});
};
exports._test={decode,clean,valid,makeSession};
