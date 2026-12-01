#!/usr/bin/env python3
"""Snake Nest landing and private dashboard; no client-side service credentials."""
import base64, hashlib, hmac, json, mimetypes, os, pathlib, secrets, tempfile, time, urllib.request, zipfile
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import URLError

ROOT = pathlib.Path(__file__).resolve().parent
REPO = ROOT.parent
ADMIN_KEY = os.getenv('SNAKE_ADMIN_KEY', '')
SERVICE_KEY = os.getenv('SUPABASE_SERVICE_ROLE_KEY', '')
SUPABASE = os.getenv('SUPABASE_URL', 'https://ieypkiicvvnmvnvkxlea.supabase.co').rstrip('/')
COOKIE_KEY = hmac.new(ADMIN_KEY.encode(), b'snake-nest-admin-cookie-v1', hashlib.sha256).digest() if ADMIN_KEY else secrets.token_bytes(32)
COOKIE_SECURE = os.getenv('COOKIE_SECURE', 'true').lower() == 'true'
FAILURES = {}

def decode(node, depth=0):
    if depth > 32 or not isinstance(node, list) or not node: raise ValueError('invalid snapshot')
    tag = node[0]; value = node[1] if len(node) > 1 else None
    if tag == 'n': return None
    if tag in ('s','y') and isinstance(value,str): return value
    if tag == 'b' and isinstance(value,bool): return value
    if tag == 'd' and isinstance(value,(int,float)) and not isinstance(value,bool): return value
    if tag == 'a' and isinstance(value,list) and len(value)<=10000: return [decode(v,depth+1) for v in value]
    if tag == 'h' and isinstance(value,list) and len(value)<=10000:
        result = {}
        for pair in value:
            if not isinstance(pair,list) or len(pair)!=2: raise ValueError('invalid pair')
            key=decode(pair[0],depth+1)
            if not isinstance(key,(str,int,float)): raise ValueError('invalid key')
            result[str(key)] = decode(pair[1],depth+1)
        return result
    raise ValueError('invalid snapshot')

def sanitize(snapshot):
    if not isinstance(snapshot,dict) or snapshot.get('format') != 1: return None
    try:
        value = decode(snapshot['snapshot'])
        if not isinstance(value,dict): return None
        # Never send match bearer tokens or network protocol internals to the browser.
        return {k:v for k,v in value.items() if not k.startswith('net_')}
    except (ValueError,KeyError,TypeError,IndexError,RecursionError): return None

def valid_session(raw):
    try:
        timestamp,nonce,signature = raw.split('.')
        if abs(time.time()-int(timestamp)) > 7*86400: return False
        expected = hmac.new(COOKIE_KEY,(timestamp+'.'+nonce).encode(),hashlib.sha256).hexdigest()
        return hmac.compare_digest(signature,expected)
    except (ValueError,TypeError): return False

def session():
    text = str(int(time.time()))+'.'+secrets.token_hex(16)
    return text+'.'+hmac.new(COOKIE_KEY,text.encode(),hashlib.sha256).hexdigest()

class Handler(BaseHTTPRequestHandler):
    def log_message(self,fmt,*args):
        # Never log credentials, cookies, query strings, or user records.
        print(self.address_string(), self.command, self.path.split('?')[0])
    def send(self,status,body=b'',content='application/json; charset=utf-8',headers=None):
        self.send_response(status); self.send_header('Content-Type',content); self.send_header('Content-Length',str(len(body)))
        self.send_header('Cache-Control','no-store'); self.send_header('X-Content-Type-Options','nosniff'); self.send_header('Referrer-Policy','no-referrer')
        self.send_header('Content-Security-Policy',"default-src 'self'; img-src 'self'; style-src 'self'; script-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'")
        for k,v in (headers or {}).items(): self.send_header(k,v)
        self.end_headers(); self.wfile.write(body)
    def json(self,status,data,headers=None): self.send(status,json.dumps(data,ensure_ascii=False).encode(),headers=headers)
    def logged_in(self):
        try:
            c=SimpleCookie(); c.load(self.headers.get('Cookie','')); return valid_session(c['snake_admin'].value) if 'snake_admin' in c else False
        except Exception: return False
    def cookie(self,value,age): return 'snake_admin='+value+'; HttpOnly; SameSite=Strict; Path=/; Max-Age='+str(age)+('; Secure' if COOKIE_SECURE else '')
    def static(self,path):
        p=path.resolve()
        if not p.is_relative_to(REPO) or not p.is_file(): return self.send(404,b'Not found', 'text/plain')
        self.send(200,p.read_bytes(),mimetypes.guess_type(p.name)[0] or 'application/octet-stream')
    def do_GET(self):
        route=self.path.split('?')[0]
        if route=='/': return self.static(ROOT/'landing/index.html')
        if route in ('/admin','/admin/'): return self.static(ROOT/'admin/index.html')
        if route in ('/admin/admin.js','/admin/admin.css'): return self.static(ROOT/route.lstrip('/'))
        if route.startswith('/assets/') and pathlib.PurePosixPath(route).name in ('site.css','main_menu.gif','RedMage-Regular.ttf'):
            return self.static(ROOT/'assets'/pathlib.PurePosixPath(route).name)
        if route.startswith('/game-assets/'):
            name=pathlib.PurePosixPath(route).name
            if name != route.removeprefix('/game-assets/') or not name.endswith('.png'): return self.send(404,b'Not found','text/plain')
            base=REPO/'mygame/sprites/nest'; sub='infographics' if name in ('Scale.png','Mouth.png','Heart.png') else 'cards'
            return self.static(base/sub/name)
        if route=='/download': return self.download()
        if route=='/api/session': return self.json(200,{'authenticated':self.logged_in()})
        if route=='/api/dashboard':
            if not self.logged_in(): return self.json(401,{'error':'Требуется вход'})
            if not SERVICE_KEY: return self.json(503,{'error':'Сервер не настроен: SUPABASE_SERVICE_ROLE_KEY'})
            try:
                req=urllib.request.Request(SUPABASE+'/rest/v1/rpc/snake_nest_admin_snapshot',data=b'{}',headers={'apikey':SERVICE_KEY,'Authorization':'Bearer '+SERVICE_KEY,'Content-Type':'application/json'})
                with urllib.request.urlopen(req,timeout=15) as r: data=json.load(r)
                for user in data['users']: user['state']=sanitize(user.get('state'))
                return self.json(200,data)
            except (URLError,ValueError,KeyError,TimeoutError,OSError): return self.json(502,{'error':'Не удалось получить данные Supabase'})
        return self.send(404,b'Not found','text/plain')
    def do_POST(self):
        route=self.path.split('?')[0]
        # Browser requests must be same-origin; prevents cross-site login/logout.
        origin=self.headers.get('Origin'); host=self.headers.get('Host','')
        if origin and origin not in ('https://'+host,'http://'+host): return self.json(403,{'error':'Origin denied'})
        if route=='/api/logout': return self.json(200,{'ok':True},{'Set-Cookie':self.cookie('',0)})
        if route!='/api/login': return self.json(404,{'error':'Not found'})
        if len(ADMIN_KEY)<32: return self.json(503,{'error':'Установите SNAKE_ADMIN_KEY (минимум 32 символа)'})
        now=time.time(); ip=self.client_address[0]; attempts=[t for t in FAILURES.get(ip,[]) if now-t<900]
        if len(attempts)>=10: return self.json(429,{'error':'Слишком много попыток. Подождите 15 минут.'})
        try:
            n=int(self.headers.get('Content-Length','0'))
            if n<=0 or n>2048: raise ValueError()
            data=json.loads(self.rfile.read(n)); key=data.get('key')
            if not isinstance(key,str): raise ValueError()
        except (ValueError,TypeError,AttributeError): return self.json(400,{'error':'Некорректный запрос'})
        if not hmac.compare_digest(key.encode(),ADMIN_KEY.encode()):
            attempts.append(now); FAILURES[ip]=attempts; return self.json(401,{'error':'Неверный ключ'})
        FAILURES.pop(ip,None)
        return self.json(200,{'ok':True},{'Set-Cookie':self.cookie(session(),7*86400)})
    def download(self):
        root=ROOT/'download'; files=[p for p in root.rglob('*') if p.is_file() and not p.is_symlink() and not any(x.is_symlink() for x in p.parents if x!=root.parent) and p.name!='.gitkeep' and '.git' not in p.relative_to(root).parts and not p.name.startswith(('snake_nest_sessions', 'snake_nest_progress_', 'snake_nest_playtime_')) and p.name not in ('.env', '.env.local')]
        if not files: return self.send(404,b'No release has been uploaded yet.','text/plain; charset=utf-8')
        with tempfile.TemporaryFile() as tmp:
            with zipfile.ZipFile(tmp,'w',zipfile.ZIP_DEFLATED,allowZip64=True) as z:
                for p in files:
                    if p.resolve().is_relative_to(root.resolve()): z.write(p,p.relative_to(root))
            size=tmp.tell(); tmp.seek(0)
            self.send_response(200); self.send_header('Content-Type','application/zip'); self.send_header('Content-Disposition','attachment; filename="snake-nest.zip"'); self.send_header('Content-Length',str(size)); self.send_header('Cache-Control','no-store'); self.end_headers()
            while chunk:=tmp.read(1024*256): self.wfile.write(chunk)

if __name__=='__main__':
    if not ADMIN_KEY or len(ADMIN_KEY)<32: print('Admin disabled: set SNAKE_ADMIN_KEY (32+ characters).')
    if not SERVICE_KEY: print('Dashboard data disabled: set SUPABASE_SERVICE_ROLE_KEY.')
    print('Serving Snake Nest on port',os.getenv('PORT','8000'))
    ThreadingHTTPServer(('0.0.0.0',int(os.getenv('PORT','8000'))),Handler).serve_forever()
