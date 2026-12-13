#!/usr/bin/env python3
"""A stand-in HTTP CONNECT proxy on 127.0.0.1, for scripts/tests/machine-supervisor-windows.sh:
standard library only.

  python3 fake-proxy.py <state dir>

Writes <state dir>/port, then serves until killed. Each CONNECT is answered by <state dir>/mode,
read at every request:
  plain (default)  200, then bytes are passed both ways to the address asked for
  basic-required   407 with Proxy-Authenticate: Basic unless the request carries the value in
                   <state dir>/expect-auth, then as plain
  ntlm-only        407 with Proxy-Authenticate: NTLM and Negotiate only
  refuse           502
  silent           reads the request and never answers
Every request is one line in <state dir>/events.log: `<epoch> connect <host:port> auth=<value or ->`.
"""
import os
import socket
import socketserver
import sys
import threading
import time

STATE = sys.argv[1]


def read(name, default=""):
    try:
        with open(os.path.join(STATE, name), encoding="utf-8") as handle:
            return handle.read().strip()
    except OSError:
        return default


def event(line):
    with open(os.path.join(STATE, "events.log"), "a", encoding="utf-8") as handle:
        handle.write("%.3f %s\n" % (time.time(), line))


def pipe(source, target):
    try:
        while True:
            chunk = source.recv(65536)
            if not chunk:
                break
            target.sendall(chunk)
    except OSError:
        pass
    for sock in (source, target):
        try:
            sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        data = b""
        while b"\r\n\r\n" not in data:
            chunk = self.request.recv(4096)
            if not chunk:
                return
            data += chunk
        lines = data.split(b"\r\n\r\n", 1)[0].decode("latin-1").split("\r\n")
        target = lines[0].split(" ")[1] if len(lines[0].split(" ")) > 1 else ""
        auth = next((line.split(":", 1)[1].strip() for line in lines[1:] if line.lower().startswith("proxy-authorization:")), "-")
        event("connect %s auth=%s" % (target, auth))
        mode = read("mode", "plain")
        if mode == "silent":
            time.sleep(60)
            return
        if mode == "refuse":
            self.request.sendall(b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n")
            return
        if mode == "ntlm-only":
            self.request.sendall(b"HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: NTLM\r\n"
                                 b"Proxy-Authenticate: Negotiate\r\nContent-Length: 0\r\n\r\n")
            return
        if mode == "basic-required" and auth != read("expect-auth"):
            self.request.sendall(b"HTTP/1.1 407 Proxy Authentication Required\r\n"
                                 b"Proxy-Authenticate: Basic realm=\"test\"\r\nContent-Length: 0\r\n\r\n")
            return
        host, _, port = target.rpartition(":")
        try:
            upstream = socket.create_connection((host, int(port)), timeout=5)
        except (OSError, ValueError):
            self.request.sendall(b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n")
            return
        upstream.settimeout(None)
        self.request.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n")
        other = threading.Thread(target=pipe, args=(upstream, self.request), daemon=True)
        other.start()
        pipe(self.request, upstream)
        other.join(5)


class Server(socketserver.ThreadingTCPServer):
    daemon_threads = True
    allow_reuse_address = True


server = Server(("127.0.0.1", 0), Handler)
with open(os.path.join(STATE, "port.tmp"), "w", encoding="utf-8") as handle:
    handle.write(str(server.server_address[1]))
os.replace(os.path.join(STATE, "port.tmp"), os.path.join(STATE, "port"))
server.serve_forever()
