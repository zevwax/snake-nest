#!/usr/bin/env python3
"""Static server for the published web build (the game host, e.g. sn.zevwax.com).

Usage:
    python3 web/serve_game.py [build-folder] [port]

The build folder is the unpacked dragonruby-publish html5 archive: the one
holding index.html, dragonruby-wasm.wasm and gamedata/. It defaults to
web/game-build/ next to this file, or $GAME_BUILD_ROOT, and the port to
$PORT or 8080 - put any HTTPS reverse proxy in front of it in production.

Every response carries the headers the engine cannot start without:

    Cross-Origin-Opener-Policy: same-origin
    Cross-Origin-Embedder-Policy: require-corp

otherwise the browser has no SharedArrayBuffer and the loader stops on the
"make sure the webserver set proper COOP/COEP headers" screen - on a phone
that is exactly the black page with the big X. index.html, manifest.json
and the service worker are served no-cache (the worker must be revalidated
or a stale one keeps a broken isolation alive; file names carry no hash,
so gamedata/ is no-cache too and the browser revalidates it against the
manifest by size and time). When the host waits behind nginx or Caddy
instead, web/game/nginx-game.snippet and web/game/_headers carry the same
headers for those stacks.
"""
import mimetypes, os, pathlib, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MIMES = {
    '.wasm': 'application/wasm',
    '.js': 'text/javascript; charset=utf-8',
    '.html': 'text/html; charset=utf-8',
    '.json': 'application/json; charset=utf-8',
    '.css': 'text/css; charset=utf-8',
    '.mp3': 'audio/mpeg',
    '.wav': 'audio/wav',
    '.ogg': 'audio/ogg',
    '.gif': 'image/gif',
    '.png': 'image/png',
    '.ttf': 'font/ttf',
}
ROOT = pathlib.Path(__file__).resolve().parent


def build_root(argv):
    if len(argv) > 1:
        return pathlib.Path(argv[1]).resolve()
    env = os.getenv('GAME_BUILD_ROOT', '')
    if env:
        return pathlib.Path(env).resolve()
    return (ROOT / 'game-build').resolve()


class Handler(BaseHTTPRequestHandler):
    root = ROOT / 'game-build'

    def log_message(self, fmt, *args):
        # Paths only: no query strings (they can carry tokens).
        print(self.address_string(), self.command, self.path.split('?')[0])

    def send_file(self, path):
        body = path.read_bytes()
        self.send_response(200)
        self.send_header('Content-Type', MIMES.get(path.suffix.lower()) or mimetypes.guess_type(path.name)[0] or 'application/octet-stream')
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        # Everything revalidates: file names carry no content hash, so a
        # cached index.html, manifest or worker from the previous build
        # would keep serving (or isolating) yesterday's game.
        self.send_header('Cache-Control', 'no-cache')
        self.end_headers()
        if self.command != 'HEAD':
            self.wfile.write(body)

    def send_text(self, status, text):
        body = text.encode()
        self.send_response(status)
        self.send_header('Content-Type', 'text/plain; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        self.end_headers()
        if self.command != 'HEAD':
            self.wfile.write(body)

    def handle_request(self):
        route = self.path.split('?')[0]
        if route in ('/', ''):
            route = '/index.html'
        # Percent-decode only the separators that matter for traversal:
        # unquote would also fold %2f, so resolve and check containment.
        candidate = (self.root / route.lstrip('/')).resolve()
        if not candidate.is_relative_to(self.root) or not candidate.is_file():
            return self.send_text(404, 'Not found')
        return self.send_file(candidate)

    def do_GET(self):
        self.handle_request()

    def do_HEAD(self):
        self.handle_request()


def make_server(root, port):
    handler = type('GameHandler', (Handler,), {'root': root})
    return ThreadingHTTPServer(('0.0.0.0', port), handler)


if __name__ == '__main__':
    root = build_root(sys.argv)
    port = int(sys.argv[2]) if len(sys.argv) > 2 else int(os.getenv('PORT', '8080'))
    if not (root / 'index.html').is_file():
        print('No index.html in', root, '- unpack the dragonruby-publish html5 build there first.')
        sys.exit(1)
    print('Serving the Snake Nest web build from', root, 'on port', port)
    make_server(root, port).serve_forever()
