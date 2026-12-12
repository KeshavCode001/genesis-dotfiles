"""Serve only the generated Matugen stylesheet to the local browser."""
import hashlib
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
palette = cache / "43pr/vivaldi-live.css"


class PaletteHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.split("?", 1)[0] != "/palette.css":
            self.send_error(404)
            return
        try:
            contents = palette.read_bytes()
        except FileNotFoundError:
            self.send_error(404)
            return
        tag = '"' + hashlib.sha256(contents).hexdigest() + '"'
        unchanged = self.headers.get("If-None-Match") == tag
        self.send_response(304 if unchanged else 200)
        self.send_header("Content-Type", "text/css; charset=utf-8")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("ETag", tag)
        self.end_headers()
        if not unchanged:
            self.wfile.write(contents)

    def log_message(self, *_):
        pass


HTTPServer(("127.0.0.1", 41973), PaletteHandler).serve_forever()
