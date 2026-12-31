import http.client, importlib.util, pathlib, tempfile, threading, unittest
spec=importlib.util.spec_from_file_location('game_site',pathlib.Path(__file__).resolve().parents[1]/'serve_game.py'); game_site=importlib.util.module_from_spec(spec);spec.loader.exec_module(game_site)

class Tests(unittest.TestCase):
 @classmethod
 def setUpClass(cls):
  cls.tmp=tempfile.TemporaryDirectory()
  root=pathlib.Path(cls.tmp.name)
  (root/'index.html').write_text('<html>game</html>')
  (root/'dragonruby-wasm.wasm').write_bytes(b'\x00asm')
  (root/'dragonruby-serviceworker.js').write_text('// worker')
  (root/'manifest.json').write_text('{}')
  (root/'gamedata').mkdir()
  (root/'gamedata'/'app').mkdir()
  (root/'gamedata'/'app'/'main.rb').write_text('# game')
  cls.http=game_site.make_server(root,0); threading.Thread(target=cls.http.serve_forever,daemon=True).start(); cls.port=cls.http.server_port
 @classmethod
 def tearDownClass(cls):
  cls.http.shutdown();cls.http.server_close();cls.tmp.cleanup()
 def request(self,method,path):
  c=http.client.HTTPConnection('127.0.0.1',self.port,timeout=3)
  c.request(method,path);r=c.getresponse();out=(r.status,dict(r.getheaders()),r.read());c.close();return out
 def test_isolation_headers_on_every_response(self):
  # Without COOP/COEP there is no SharedArrayBuffer and the loader stops
  # on the black screen - including on the assets it loads through.
  for path in ('/','/index.html','/dragonruby-wasm.wasm','/dragonruby-serviceworker.js','/manifest.json','/gamedata/app/main.rb'):
   status,h,_=self.request('GET',path)
   self.assertEqual(status,200,path)
   self.assertEqual(h.get('Cross-Origin-Opener-Policy'),'same-origin',path)
   self.assertEqual(h.get('Cross-Origin-Embedder-Policy'),'require-corp',path)
   self.assertEqual(h.get('Cache-Control'),'no-cache',path)
 def test_wasm_mime_and_root_document(self):
  status,h,body=self.request('GET','/dragonruby-wasm.wasm')
  self.assertEqual(h.get('Content-Type'),'application/wasm')
  status,h,body=self.request('GET','/')
  self.assertEqual(body,b'<html>game</html>')
 def test_missing_and_traversal_are_404(self):
  self.assertEqual(self.request('GET','/nope.txt')[0],404)
  self.assertEqual(self.request('GET','/../serve_game.py')[0],404)
  self.assertEqual(self.request('GET','/gamedata/../../etc/passwd')[0],404)
 def test_head_has_headers_without_body(self):
  status,h,body=self.request('HEAD','/index.html')
  self.assertEqual(status,200);self.assertEqual(body,b'')
  self.assertIn('Content-Length',h)
if __name__=='__main__': unittest.main()
