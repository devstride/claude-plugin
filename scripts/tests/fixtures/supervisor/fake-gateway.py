#!/usr/bin/env python3
"""A stand-in for DevStride's machine check-in route and its WebSocket gateway, for
scripts/tests/machine-supervisor.sh: standard library only, on 127.0.0.1.

  python3 fake-gateway.py <state dir>

Writes <state dir>/port, then serves until killed, on one port:
  POST /v1/organizations/<org>/agent-machines/<machine>/check-in
      answers as the real route does, by <state dir>/mode (read at every call):
        on (default)  commandsEnabled true, a socket {url: ws://127.0.0.1:<port>/test, ticket}
        off           commandsEnabled false, socket null
        nosocket      commandsEnabled true, socket null (a stage with no socket)
        badaddress    commandsEnabled true, a socket whose address is not the gateway's shape
        403           HTTP 403 (the machine was removed)
      intervals: <state dir>/intervals.json when there, else short test ones. Each ticket handed
      out is appended to <state dir>/tickets (so the test can look for it where it must not be).
      <state dir>/checkin-delay, when there, holds seconds to wait before the mode is read (a slow
      check-in, as on a busy runner).
      While commands are on it hands out MACHINE_KEY as the machine key.
  POST /v1/organizations/<org>/agent-machines/<machine>/commands/fetch
      the commands in <state dir>/commands.json not yet settled (or marked "again"), each signed as
      the real server signs: {id, sequence, type, payload (an object, sent as sorted compact text),
      expiresInSeconds (default 120), sessionId, badsig (signed with the wrong key)}.
      The answer's openRuns is <state dir>/open-runs.json when there, else [].
  POST /v1/organizations/<org>/agent-machines/<machine>/commands/<id>/acknowledge
      records it (`ack id=<id> session=<session>`); an acknowledged command is not served again.
      <state dir>/ack-mode `409` answers HTTP 409 instead.
  POST /v1/organizations/<org>/agent-machines/<machine>/commands/<id>/result
      records the result: one `result id=<id> status=<status> code=<code>` event.
  PUT /v1/organizations/<org>/agent-machines/<machine>/repositories
      records the list: `repositories <json list>`.
  POST /v1/organizations/<org>/claims/presence/stop
      records a machine's word that it heard a stop: `stopsync session=<id> acknowledged=<stop id>`.
  GET /test?ticket=<ticket> with Upgrade: websocket
      the gateway's side of RFC 6455. A ticket works once. By <state dir>/ws, read at each event:
        normal (default)  a pong for every ping
        silent            no answer at all
        gone              {"type":"gone"} for every ping (a ws-next file names the mode the next
                          connection starts in, switched to before the gone is sent)
        refuse            the upgrade answered HTTP 401
        badaccept         a 101 whose Sec-WebSocket-Accept is wrong
        fragment          a protocol ping before each pong, and each pong in two fragments
        look              {"type":"look"} pushed once after connecting, then pongs
        close             a close frame after the first pong
Every event is one line in <state dir>/events.log: `<epoch> <event> [details]`.
"""
import base64
import hashlib
import hmac
import json
import os
import secrets
import socket
import socketserver
import struct
import sys
import threading
import time

STATE = sys.argv[1]
GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
LOCK = threading.Lock()
TICKETS = set()
CONNECTS = [0]
SETTLED = set()
ACKED = set()
MACHINE_KEY = "cd" * 32


def signed(entry, org, machine):
    """One command as the real fetch answers it, signed with the machine key."""
    payload = json.dumps(entry.get("payload") or {}, sort_keys=True, separators=(",", ":"))
    command = {"id": entry["id"], "organizationId": org, "machineId": machine, "sequence": entry["sequence"],
               "type": entry["type"], "payload": payload,
               "expiresAt": int((time.time() + entry.get("expiresInSeconds", 120)) * 1000),
               "idempotencyKey": "test:" + entry["id"], "issuedBy": {"kind": "person", "userId": "u-1"},
               "sessionId": entry.get("sessionId"), "runId": None, "keyVersion": 1}
    canonical = "\n".join([command["id"], org, machine, str(command["sequence"]), command["type"],
                           str(command["expiresAt"]), hashlib.sha256(payload.encode()).hexdigest()])
    key = bytes.fromhex("ee" * 32 if entry.get("badsig") else MACHINE_KEY)
    command["signature"] = hmac.new(key, canonical.encode(), hashlib.sha256).hexdigest()
    return command
INTERVALS = {"pingSeconds": 0.2, "deadAfterSeconds": 0.6, "checkInSeconds": 0.4, "connectedCheckInSeconds": 1.5,
             "reconnectAfterSeconds": [30, 40]}


def setting(name, default):
    try:
        with open(os.path.join(STATE, name)) as handle:
            return handle.read().strip() or default
    except OSError:
        return default


def event(line):
    with LOCK:
        with open(os.path.join(STATE, "events.log"), "a") as handle:
            handle.write("%.3f %s\n" % (time.time(), line))


def reply(sock, code, body, extra=""):
    data = json.dumps(body).encode()
    sock.sendall(("HTTP/1.1 %d X\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n%s\r\n"
                  % (code, len(data), extra)).encode() + data)


def server_frame(opcode, payload, fin=True):
    head = bytes([(0x80 if fin else 0) | opcode])
    size = len(payload)
    head += bytes([size]) if size < 126 else bytes([126]) + struct.pack("!H", size)
    return head + payload


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        sock, buffer = self.request, b""
        sock.settimeout(30)
        while b"\r\n\r\n" not in buffer:
            chunk = sock.recv(4096)
            if not chunk:
                return
            buffer += chunk
        head, rest = buffer.split(b"\r\n\r\n", 1)
        lines = head.decode("latin-1").split("\r\n")
        method, target = lines[0].split(" ")[:2]
        headers = {}
        for line in lines[1:]:
            name, _, value = line.partition(":")
            headers[name.strip().lower()] = value.strip()
        if headers.get("upgrade", "").lower() == "websocket":
            return self.websocket(sock, target, headers, rest)
        size = int(headers.get("content-length") or 0)
        while len(rest) < size:
            rest += sock.recv(4096)
        auth = headers.get("authorization", "")
        key = base64.b64decode(auth[6:]).decode().split(":")[0] if auth.startswith("Basic ") else ""
        parts = target.split("/")
        if method == "POST" and len(parts) == 7 and parts[6] == "check-in":
            body = json.loads(rest or b"{}")
            event("checkin org=%s machine=%s key=%s version=%s" % (parts[3], parts[5], key, body.get("pluginVersion")))
            try:  # a slow check-in, as on a busy runner: <state dir>/checkin-delay seconds before the mode is read
                time.sleep(min(2.0, max(0.0, float(setting("checkin-delay", "0") or 0))))
            except ValueError:
                pass
            mode = setting("mode", "on")
            if mode == "403":
                return reply(sock, 403, {"message": "Forbidden"})
            try:
                with open(os.path.join(STATE, "intervals.json")) as handle:
                    intervals = json.load(handle)
            except (OSError, ValueError):
                intervals = INTERVALS
            sock_value = None
            if mode in ("on", "badaddress"):
                ticket = secrets.token_hex(32)
                with LOCK:
                    TICKETS.add(ticket)
                    with open(os.path.join(STATE, "tickets"), "a") as handle:
                        handle.write(ticket + "\n")
                url = "ws://127.0.0.1:%d/test" % self.server.server_address[1]
                sock_value = {"url": url if mode == "on" else "ws://elsewhere.example:80/test", "ticket": ticket}
            return reply(sock, 200, {"data": {"commandsEnabled": mode != "off", "socket": sock_value, "intervals": intervals,
                                              "machineKey": MACHINE_KEY if mode != "off" else None,
                                              "keyVersion": 1 if mode != "off" else None,
                                              "serverTime": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}})
        if method == "POST" and len(parts) == 8 and parts[6] == "commands" and parts[7] == "fetch":
            try:
                with open(os.path.join(STATE, "commands.json")) as handle:
                    entries = json.load(handle)
            except (OSError, ValueError):
                entries = []
            with LOCK:
                served = [signed(e, parts[3], parts[5]) for e in entries
                          if (e["id"] not in SETTLED and e["id"] not in ACKED) or e.get("again")]
            try:
                with open(os.path.join(STATE, "open-runs.json")) as handle:
                    open_runs = json.load(handle)
            except (OSError, ValueError):
                open_runs = []
            event("fetch n=%d" % len(served))
            return reply(sock, 200, {"data": {"commands": served, "more": False, "openRuns": open_runs}})
        if method == "POST" and len(parts) == 9 and parts[6] == "commands" and parts[8] == "acknowledge":
            body = json.loads(rest or b"{}")
            event("ack id=%s session=%s" % (parts[7], body.get("sessionId")))
            if setting("ack-mode", "") == "409":
                return reply(sock, 409, {"message": "This command has already ended"})
            with LOCK:
                ACKED.add(parts[7])
            return reply(sock, 200, {"data": {"id": parts[7], "status": "acknowledged", "sessionId": body.get("sessionId")}})
        if method == "PUT" and len(parts) == 7 and parts[6] == "repositories":
            body = json.loads(rest or b"{}")
            event("repositories %s" % json.dumps(body.get("repositories")))
            return reply(sock, 200, {"data": {"repositories": body.get("repositories")}})
        if method == "POST" and target.endswith("/claims/presence/stop"):
            body = json.loads(rest or b"{}")
            event("stopsync session=%s acknowledged=%s" % (body.get("sessionId"), body.get("acknowledged")))
            return reply(sock, 200, {"data": {"stop": None}})
        if method == "POST" and len(parts) == 9 and parts[6] == "commands" and parts[8] == "result":
            body = json.loads(rest or b"{}")
            with LOCK:
                SETTLED.add(parts[7])
            event("result id=%s status=%s code=%s session=%s" % (parts[7], body.get("status"), body.get("code"),
                                                                 body.get("sessionId")))
            return reply(sock, 200, {"data": {"id": parts[7], "status": body.get("status")}})
        if method == "GET" and target.endswith("/agent-machines/self"):
            return reply(sock, 200, {"data": {"id": "machine-1", "name": "test-box"}})
        reply(sock, 404, {"message": "Not found"})

    def websocket(self, sock, target, headers, rest):
        ticket = target.split("ticket=", 1)[1] if "ticket=" in target else ""
        with LOCK:
            known = ticket in TICKETS
            TICKETS.discard(ticket)
        mode = setting("ws", "normal")
        key = headers.get("sec-websocket-key", "")
        try:
            good_key = len(base64.b64decode(key, validate=True)) == 16
        except ValueError:
            good_key = False
        event("handshake %s" % ("ok" if good_key and headers.get("sec-websocket-version") == "13" else "bad"))
        if not known or mode == "refuse":
            event("connect refused (%s)" % ("ticket" if not known else "mode"))
            return reply(sock, 401, {"message": "Unauthorized"})
        accept = base64.b64encode(hashlib.sha1((key + GUID).encode()).digest()).decode()
        if mode == "badaccept":
            accept = base64.b64encode(b"x" * 20).decode()
        sock.sendall(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                      "Sec-WebSocket-Accept: %s\r\n\r\n" % accept).encode())
        with LOCK:
            CONNECTS[0] += 1
            number = CONNECTS[0]
        event("connect n=%d mode=%s" % (number, mode))
        if mode == "look":
            sock.sendall(server_frame(0x1, b'{"type":"look"}'))
            event("look-sent")
        self.buffer, pongs = rest, 0
        while True:
            got = self.read_frame(sock)
            if got is None:
                event("dropped n=%d" % number)
                return
            masked, opcode, payload = got
            if not masked:
                event("unmasked frame")
            if opcode == 0x8:
                event("client-close n=%d" % number)
                try:
                    sock.sendall(server_frame(0x8, payload[:2]))
                except OSError:
                    pass
                return
            if opcode == 0xA:
                event("protocol-pong %s" % ("ok" if payload == b"are you there" else "wrong"))
                continue
            if opcode == 0x1 and payload == b'{"type":"ping"}':
                mode = setting("ws", "normal")
                event("ping n=%d" % number)
                if mode == "silent":
                    continue
                if mode == "gone":
                    # The mode the next connection starts in is set before the gone goes out, so a
                    # reconnect can never arrive while the old mode is still in place.
                    following = setting("ws-next", "")
                    if following:
                        with open(os.path.join(STATE, "ws"), "w") as handle:
                            handle.write(following)
                        os.remove(os.path.join(STATE, "ws-next"))
                    sock.sendall(server_frame(0x1, b'{"type":"gone"}'))
                    event("gone-sent n=%d" % number)  # the connection told to go
                    continue
                pong = ('{"type":"pong","at":%d}' % int(time.time() * 1000)).encode()
                if mode == "fragment":
                    sock.sendall(server_frame(0x9, b"are you there"))
                    sock.sendall(server_frame(0x1, pong[:5], fin=False) + server_frame(0x0, pong[5:]))
                else:
                    sock.sendall(server_frame(0x1, pong))
                pongs += 1
                event("pong-sent")
                if mode == "close" and pongs == 1:
                    sock.sendall(server_frame(0x8, struct.pack("!H", 1000)))
                    event("server-close")
                    answered = self.read_frame(sock)
                    event("close-%s" % ("answered" if answered and answered[1] == 0x8 and answered[0] else "unanswered"))
                    return
            else:
                event("other message")
                sock.sendall(server_frame(0x1, b'{"type":"error"}'))

    def read_frame(self, sock):
        def need(count):
            while len(self.buffer) < count:
                try:
                    chunk = sock.recv(4096)
                except OSError:
                    return False
                if not chunk:
                    return False
                self.buffer += chunk
            return True
        if not need(2):
            return None
        first, second = self.buffer[0], self.buffer[1]
        size, at = second & 0x7F, 2
        if size == 126:
            if not need(4):
                return None
            size, at = struct.unpack("!H", self.buffer[2:4])[0], 4
        masked = bool(second & 0x80)
        if not need(at + (4 if masked else 0) + size):
            return None
        key = self.buffer[at:at + 4] if masked else b"\0\0\0\0"
        at += 4 if masked else 0
        payload = bytes(b ^ key[i % 4] for i, b in enumerate(self.buffer[at:at + size]))
        self.buffer = self.buffer[at + size:]
        return masked, first & 0x0F, payload


class Server(socketserver.ThreadingTCPServer):
    daemon_threads = True
    allow_reuse_address = True


server = Server(("127.0.0.1", 0), Handler)
with open(os.path.join(STATE, "port.part"), "w") as handle:
    handle.write(str(server.server_address[1]))
os.replace(os.path.join(STATE, "port.part"), os.path.join(STATE, "port"))
server.serve_forever()
