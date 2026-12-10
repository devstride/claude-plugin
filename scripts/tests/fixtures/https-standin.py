#!/usr/bin/env python3
"""A stand-in HTTPS server for the plugin's own tests: serves files from a folder, on 127.0.0.1 only.

  https-standin.py <folder> <cert.pem> <key.pem> <port file> <request log>

GET <path> answers the file <folder>/<path>. Beside a file, `<name>.status` holds an HTTP status to
answer instead, `<name>.redirect` an address to redirect to, `<name>.delay` a number of seconds
to wait first, and `<name>.trickle` (empty) sends the body one byte every half second. Every request's path is
appended to the request log. The chosen port is written to the port file once listening.
"""
import http.server
import os
import socketserver
import ssl
import sys
import threading
import time

folder, cert, key, port_file, log_file = sys.argv[1:6]
folder = os.path.realpath(folder)
lock = threading.Lock()


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        with lock, open(log_file, "a", encoding="utf-8") as log:
            log.write(path + "\n")
        local = os.path.normpath(os.path.join(folder, path.lstrip("/")))
        if not (local + os.sep).startswith(folder + os.sep):
            self.send_response(404)
            self.end_headers()
            return
        if os.path.isfile(local + ".delay"):
            time.sleep(float(open(local + ".delay").read().strip() or "0"))
        if os.path.isfile(local + ".redirect"):
            self.send_response(302)
            self.send_header("Location", open(local + ".redirect").read().strip())
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if os.path.isfile(local + ".status"):
            self.send_response(int(open(local + ".status").read().strip()))
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if not os.path.isfile(local):
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        with open(local, "rb") as handle:
            body = handle.read()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if os.path.isfile(local + ".trickle"):  # one byte every half second
            for i in range(len(body)):
                self.wfile.write(body[i:i + 1]); self.wfile.flush(); time.sleep(0.5)
            return
        self.wfile.write(body)


class LoopbackServer(http.server.ThreadingHTTPServer):
    """Binds without the reverse lookup of its own address, which a slow resolver stretches past the
    caller's wait for the port file."""

    def server_bind(self):
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


server = LoopbackServer(("127.0.0.1", 0), Handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)
server.socket = context.wrap_socket(server.socket, server_side=True)
with open(port_file + ".part", "w") as handle:
    handle.write(str(server.server_address[1]))
os.replace(port_file + ".part", port_file)
server.serve_forever()
