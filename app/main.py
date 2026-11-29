import json, os
from http.server import BaseHTTPRequestHandler, HTTPServer

VERSION = os.getenv("APP_VERSION", "dev")
ENV = os.getenv("APP_ENV", "local")
GREETING = os.getenv("GREETING", "hello from drift-guard")
FEATURE_NEW_BANNER = os.getenv("FEATURE_NEW_BANNER", "false").lower() == "true"

class H(BaseHTTPRequestHandler):
    def _send(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/healthz":
            self._send(200, {"status": "ok"})
        elif self.path == "/version":
            self._send(200, {"version": VERSION, "env": ENV})
        elif self.path == "/":
            self._send(200, {"message": GREETING, "env": ENV,
                             "feature_new_banner": FEATURE_NEW_BANNER})
        else:
            self._send(404, {"error": "not found"})

    def log_message(self, *a):
        pass

if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8080), H).serve_forever()
