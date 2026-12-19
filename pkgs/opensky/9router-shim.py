"""Loopback adapter between Opensky and 9Router (see pkgs/opensky).

9Router streams (SSE) any /chat/completions request that omits "stream",
where the OpenAI API defaults to a single JSON reply. Opensky's
"Connect your own server" test omits it and calls response.json(), so every
model failed with "didn't give a usable answer". This sets "stream": false
when absent and passes everything else through unchanged, including real
streams.

It also adds the 9Router bearer key (read per request from the sops secret)
when the client sends none, so Opensky can connect with an empty key field.

Usage: 9router-shim.py LISTEN_PORT UPSTREAM_URL KEY_FILE
"""

import http.client
import http.server
import json
import sys
import urllib.parse

LISTEN_PORT = int(sys.argv[1])
UPSTREAM = urllib.parse.urlsplit(sys.argv[2])
KEY_FILE = sys.argv[3]
HOP = {"connection", "keep-alive", "transfer-encoding", "te", "trailer", "upgrade",
       "proxy-authorization", "proxy-authenticate", "host", "content-length"}


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("%s %s\n" % (self.command, self.path))

    def forward(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        if (self.command == "POST" and self.path.rstrip("/").endswith("/chat/completions")
                and body):
            try:
                data = json.loads(body)
                if isinstance(data, dict) and "stream" not in data:
                    data["stream"] = False
                    body = json.dumps(data).encode()
            except ValueError:
                pass
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP}
        if not any(k.lower() == "authorization" for k in headers):
            with open(KEY_FILE) as f:
                headers["Authorization"] = "Bearer " + f.read().strip()
        if body:
            headers["Content-Length"] = str(len(body))
        conn = http.client.HTTPConnection(UPSTREAM.hostname, UPSTREAM.port or 80, timeout=300)
        path = UPSTREAM.path.rstrip("/") + self.path
        try:
            conn.request(self.command, path, body=body or None, headers=headers)
            resp = conn.getresponse()
        except OSError as e:
            msg = json.dumps({"error": {"message": "9Router unreachable: %s" % e}}).encode()
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            self.wfile.write(msg)
            return
        self.send_response(resp.status, resp.reason)
        for k, v in resp.getheaders():
            if k.lower() not in HOP:
                self.send_header(k, v)
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        try:
            while True:
                chunk = resp.read1(65536)
                if not chunk:
                    break
                self.wfile.write(b"%x\r\n%s\r\n" % (len(chunk), chunk))
                self.wfile.flush()
            self.wfile.write(b"0\r\n\r\n")
        except (BrokenPipeError, ConnectionResetError):
            pass
        finally:
            conn.close()

    do_GET = do_POST = forward


http.server.ThreadingHTTPServer(("127.0.0.1", LISTEN_PORT), Handler).serve_forever()
