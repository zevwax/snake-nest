import http.client, importlib.util, io, json, os, pathlib, threading, unittest, unittest.mock, zipfile
os.environ['SNAKE_ADMIN_KEY']='test-key-for-automated-testing-1234567890'
os.environ['SUPABASE_SERVICE_ROLE_KEY']='test-service-secret'
os.environ['COOKIE_SECURE']='false'
spec=importlib.util.spec_from_file_location('site',pathlib.Path(__file__).resolve().parents[1]/'server.py'); site=importlib.util.module_from_spec(spec);spec.loader.exec_module(site)

class Tests(unittest.TestCase):
 @classmethod
 def setUpClass(cls):
  cls.http=site.ThreadingHTTPServer(('127.0.0.1',0),site.Handler); threading.Thread(target=cls.http.serve_forever,daemon=True).start(); cls.port=cls.http.server_port
 @classmethod
 def tearDownClass(cls): cls.http.shutdown();cls.http.server_close()
 def request(self,method,path,body=None,cookie=None):
  c=http.client.HTTPConnection('127.0.0.1',self.port,timeout=3); headers={}
  if body is not None: headers['Content-Type']='application/json';body=json.dumps(body)
  if cookie:headers['Cookie']=cookie
  c.request(method,path,body,headers);r=c.getresponse();out=(r.status,dict(r.getheaders()),r.read());c.close();return out
 def test_login_and_cookie(self):
  self.assertEqual(self.request('GET','/api/dashboard')[0],401)
  self.assertEqual(self.request('POST','/api/login',{'key':'bad'})[0],401)
  status,h,_=self.request('POST','/api/login',{'key':os.environ['SNAKE_ADMIN_KEY']});self.assertEqual(status,200);cookie=h['Set-Cookie'].split(';')[0];self.assertIn('HttpOnly',h['Set-Cookie']);self.assertNotIn(os.environ['SNAKE_ADMIN_KEY'],cookie)
  self.assertTrue(json.loads(self.request('GET','/api/session',cookie=cookie)[2])['authenticated'])
  status,_,_=self.request('GET','/api/dashboard',cookie=cookie+'tampered');self.assertEqual(status,401)
 def test_dashboard_filters_network_tokens(self):
  _,h,_=self.request('POST','/api/login',{'key':os.environ['SNAKE_ADMIN_KEY']});cookie=h['Set-Cookie'].split(';')[0]
  response={'users':[{'username':'snake','state':{'format':1,'snapshot':['h',[[['y','net_token'],['s','secret-token']],[['y','foils'],['a',[['s','snake']]]]]]}}],'daily':[],'median':{},'release':{}}
  with unittest.mock.patch.object(site.urllib.request,'urlopen',return_value=io.BytesIO(json.dumps(response).encode())):
   status,_,body=self.request('GET','/api/dashboard',cookie=cookie)
  self.assertEqual(status,200);self.assertNotIn(b'secret-token',body);self.assertEqual(json.loads(body)['users'][0]['state']['foils'],['snake'])
 def test_download_archive(self):
  path=site.ROOT/'download'/'test-release.txt';path.write_text('test')
  try:
   status,_,body=self.request('GET','/download');self.assertEqual(status,200)
   with zipfile.ZipFile(io.BytesIO(body)) as z:self.assertEqual(z.read('test-release.txt'),b'test')
  finally:path.unlink()
 def test_landing_and_missing_asset(self):
  self.assertEqual(self.request('GET','/')[0],200);self.assertEqual(self.request('GET','/game-assets/../server.py')[0],404)
if __name__=='__main__': unittest.main()
