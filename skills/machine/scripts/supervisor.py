#!/usr/bin/env python3
"""skills/machine/scripts/supervisor.py — keep this computer connected to DevStride while it is on,
with no Claude session open: python3 and the standard library only.

One process per machine, one worker per enrollment (machines/<organization id>.json,
reporter_credential.py). Each worker:

  1. checks in (POST /v1/organizations/<org>/agent-machines/<machine>/check-in, with the machine's
     own key, through devstride_connection.call_api). HTTP 401 or 403 means the machine was removed
     (or DevStride's sign-in check failed for a while, which answers the same): the status file says
     `removed` and the worker asks again every half hour; the folder is looked at again every minute
     for a new enrollment, and a worker that ended is started again.
  2. with machine commands switched off for the organization, or no socket handed out: checks in
     again every `checkInSeconds` (and, with commands on, fetches after each check-in, step 7).
  3. with a socket: connects to its address with the one-time ticket, then sends {"type":"ping"}
     every `pingSeconds`. A pong updates the last-pong time; no pong for `deadAfterSeconds` means a
     dead socket (closed, then a new check-in); {"type":"gone"} means check in and connect again at
     once; {"type":"look"} (DevStride asking the machine to look for work) makes it fetch its
     commands (below).
  4. reconnects with a growing, jittered delay (1 second doubling to 60, each times a random factor
     between 0.5 and 1); every reconnect starts with a check-in, because a ticket works once.
  5. reconnects by itself at a random moment inside `reconnectAfterSeconds`, before the gateway's own
     two-hour limit.
  6. while connected, checks in every `connectedCheckInSeconds`, which is how it learns machine
     commands were switched off; it then closes the socket.
  7. fetches its commands (POST .../commands/fetch, again while the answer says there are more)
     after every look, every connect and every check-in while commands are on, on a thread of its
     own so the socket is never held up. Each command passes commands.py's checks (the signature
     under the machine key the check-in gave, kept in memory only and never written or logged; the
     expiry; the order; the type) and its handler runs at most once: the result is written to
     sequence-<machine record id>.json before it is posted to .../commands/<id>/result. A command
     handed out again after the supervisor died between acting and posting has its stored result
     posted, and runs no second time. A command never travels on the socket, so a socket that is
     down costs speed, never a command: the check-in every minute finds it too.

The intervals are the ones the check-in answers, so DevStride can retune them without a plugin
release. A socket address is used only when it is the gateway's own shape
(wss://<id>.execute-api.<region>.amazonaws.com/<stage>; under the tests-only address,
ws://127.0.0.1:<port>/<name>), and only the ticket is sent there. The machine's key goes only to the
DevStride API host. It reads no session's content, and starts a Claude process only for the release backstop (below).

The WebSocket client is this file's own (RFC 6455): a TLS socket with certificates verified, the
HTTP upgrade with a random Sec-WebSocket-Key and a check of Sec-WebSocket-Accept, masked client
frames, fragment reassembly, a pong for every protocol ping and the close handshake. Small on
purpose: short text messages, one connection per enrollment, reads bounded by a timeout. If the
socket fails, the check-in every minute is the fallback.

Files, in ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/supervisor/ (owner-only):
  status.json     schema, pid, version, root (the copy it runs from), startedAt, updatedAt and per
                  enrollment its organization's slug, the machine record's id, state (connected,
                  checking-in, off or removed), connectedSince, lastPong, lastCheckIn,
                  commandsEnabled, lastLook, lastCommand ({type, at, status, code}) and lastError;
                  rewritten whole every ten seconds and at
                  every change. Times are epoch seconds.
  supervisor.log  one line per event, capped at 1 MB and rotated once (supervisor.log.1).
  supervisor.lock held while it runs, so a second supervisor leaves at once.
  sequence-<machine record id>.json  the last command this machine acted on: its sequence, id and
                  result, so nothing runs twice.
No file holds a ticket, a key or a secret, and the log never prints one.

Every five minutes it also runs the release backstop's schedule (backstop-schedule.py tick,
beside it) on a thread of its own, for the repositories a person added on this machine
(`backstop-schedule.py add`): one unattended release session, and only when the backstop check says
landed work has waited too long and no release holds it (skills/release/references/backstop.md).
With no repository added it does nothing.

The other thing that starts a Claude process from here is a start-run command DevStride sent this
machine: runs.py starts the plugin's launcher for it, in a directory its owner set aside
(run_places.py), and nothing restarts one. At its start the supervisor settles what a supervisor that
is gone left running (runs.recover); on every pass of its loop it reads its children's logs and settles
the ones that ended (runs.tick); after each fetch it fails every acknowledged run DevStride names that
it holds nothing for; and once at its start and after every change it sends DevStride the names of the
repositories this machine may run (never a directory).

Once a minute it also asks the launcher (supervisor-launcher.py, beside this file) which plugin copy
it would start now; a different copy means the plugin was updated, so it leaves and the service
manager starts the new one. With runs going it waits: a new start-run answers machine-updating, its
children are served to their end, and it leaves when the last one has ended.

  run           what the launcher starts; runs until stopped.
  run --once    one check-in and one fetch of commands per enrollment, the status file written, then
                exit (for tests).

DEVSTRIDE_SUPERVISOR_SCAN (seconds between looks at the enrollment folder) and DEVSTRIDE_BACKSTOP_EVERY
(seconds between backstop rounds) exist for the tests only.
"""
import base64
import hashlib
import importlib.util
import json
import os
import random
import re
import socket
import struct
import sys
import threading
import time
import urllib.parse

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
SCRIPT = os.path.realpath(__file__)
HERE = os.path.dirname(SCRIPT)
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, os.path.join(PLUGIN_ROOT, "skills/build-item/scripts"))
sys.path.insert(0, HERE)
import commands  # noqa: E402  the commands this machine acts on, and their checks
import devstride_connection as connection  # noqa: E402  the one way the plugin calls DevStride
import portable  # noqa: E402  the calls that differ on Windows
import reporter_credential as store  # noqa: E402  the machine's own files
import runs  # noqa: E402  the runs started for DevStride: their children, records and results

FOLDER = "supervisor"
STATUS_NAME = "status.json"
LOG_NAME = "supervisor.log"
LOCK_NAME = "supervisor.lock"
LOG_LIMIT = 1048576
STATUS_EVERY = 10
MESSAGE_LIMIT = 65536
GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"  # RFC 6455, section 1.3
SOCKET_RULE = re.compile(r"^wss://[a-z0-9]+\.execute-api\.[a-z0-9-]+\.amazonaws\.com/[A-Za-z0-9_-]+$")
TEST_SOCKET_RULE = re.compile(r"^ws://127\.0\.0\.1:[0-9]+/[A-Za-z0-9_-]+$")
TICKET_RULE = re.compile(r"^[A-Za-z0-9_-]{16,256}$")
DEFAULTS = {"pingSeconds": 10, "deadAfterSeconds": 20, "checkInSeconds": 60, "connectedCheckInSeconds": 600,
            "reconnectAfterSeconds": [6000, 6900]}
STATES = ("connected", "checking-in", "off", "removed")
try:
    SCAN = max(0.1, float(os.environ.get("DEVSTRIDE_SUPERVISOR_SCAN") or 60))  # tests shorten it
except ValueError:
    SCAN = 60.0
try:
    BACKSTOP_EVERY = max(0.1, float(os.environ.get("DEVSTRIDE_BACKSTOP_EVERY") or 300))  # tests shorten it
except ValueError:
    BACKSTOP_EVERY = 300.0


def folder(environ=None):
    return os.path.join(store.cache_folder(environ), FOLDER)


def status_path(environ=None):
    return os.path.join(folder(environ), STATUS_NAME)


def log_path(environ=None):
    return os.path.join(folder(environ), LOG_NAME)


def private_folder(environ=None):
    store.private_folder(store.cache_folder(environ))
    return store.private_folder(folder(environ))


def plugin_version():
    try:
        with open(os.path.join(PLUGIN_ROOT, ".claude-plugin", "plugin.json"), encoding="utf-8") as handle:
            version = json.load(handle).get("version")
        return version if isinstance(version, str) and 0 < len(version) <= 32 else None
    except Exception:
        return None


def read_status(environ=None):
    """The status file's object, or None (none, unreadable or not this user's own)."""
    try:
        values = store.load(status_path(environ), "supervisor")
    except connection.Problem:
        return None
    return values if isinstance(values, dict) else None


# ── the log ──────────────────────────────────────────────────────────────────────────────────────

_LOG_LOCK = threading.Lock()


def log(line, environ=None):
    """One line in the log, never a ticket or a key: callers pass only their own words."""
    stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    data = ("%s %s\n" % (stamp, line.replace("\n", " ")[:500])).encode("utf-8", "replace")
    with _LOG_LOCK:
        try:
            target = log_path(environ)
            private_folder(environ)
            try:
                if os.lstat(target).st_size + len(data) > LOG_LIMIT:
                    portable.replace(target, target + ".1")  # rotated once: the older half is dropped
            except FileNotFoundError:
                pass
            fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_APPEND | portable.flags("O_NOFOLLOW"), 0o600)
            try:
                os.write(fd, data)
            finally:
                os.close(fd)
        except (OSError, store.Refused):
            pass


# ── the WebSocket client (RFC 6455) ──────────────────────────────────────────────────────────────

class SocketFailed(Exception):
    """A connection that could not be made or broke: `str(error)` is one value-free line, `refused`
    True when the gateway answered the upgrade with 401 or 403."""

    def __init__(self, text, refused=False, proxy=False):
        super().__init__(text)
        self.refused = refused
        self.proxy = proxy  # a proxy that cannot be passed: trying again sooner than a check-in cannot help


class Closed(SocketFailed):
    """The other side closed the connection."""


def accept_for(key):
    return base64.b64encode(hashlib.sha1((key + GUID).encode("ascii")).digest()).decode("ascii")


def mask(payload, key):
    return bytes(b ^ key[i % 4] for i, b in enumerate(payload))


def frame(opcode, payload, fin=True):
    """One client frame: masked, as RFC 6455 section 5.3 requires of every frame a client sends."""
    head = bytearray([(0x80 if fin else 0) | opcode])
    size = len(payload)
    if size < 126:
        head.append(0x80 | size)
    elif size < 65536:
        head.append(0x80 | 126)
        head += struct.pack("!H", size)
    else:
        head.append(0x80 | 127)
        head += struct.pack("!Q", size)
    key = os.urandom(4)
    return bytes(head) + key + mask(payload, key)


# ── the proxy (HTTP CONNECT) ─────────────────────────────────────────────────────────────────────

PROXY_BASIC = "the proxy asks for a user name and password; put them in HTTPS_PROXY"
PROXY_WINDOWS = ("this proxy wants a Windows sign-in (NTLM or Kerberos), which the supervisor cannot do; the computer "
                 "still checks in every minute and commands arrive within a minute")
PROXY_REFUSED = "the proxy refused the user name and password in HTTPS_PROXY"
PROXY_SCHEME = "the proxy address names a kind of proxy the supervisor cannot use: it needs an http:// proxy"
PROXY_UNREADABLE = "the proxy address could not be read"
PROXY_PAC = "this computer uses an automatic proxy configuration (a PAC file), which the supervisor cannot read"


def registry_proxies():
    """The Windows proxy setting, as urllib reads it ({} off Windows)."""
    import urllib.request
    try:
        return urllib.request.getproxies_registry() if os.name == "nt" else {}
    except Exception:
        return {}


def registry_bypass(host):
    """Whether the Windows proxy setting's own exceptions name this host (False off Windows)."""
    import urllib.request
    try:
        return bool(urllib.request.proxy_bypass_registry(host)) if os.name == "nt" else False
    except Exception:
        return False


def pac_set():
    """Whether Windows has an automatic proxy configuration address set (False off Windows)."""
    if os.name != "nt":
        return False
    try:
        import winreg
        key = winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Internet Settings")
        try:
            return bool(winreg.QueryValueEx(key, "AutoConfigURL")[0])
        finally:
            winreg.CloseKey(key)
    except OSError:
        return False


def proxy_for(url, environ):
    """(proxy host, proxy port, the Proxy-Authorization value or None) for the live connection's
    address, or None to connect directly. The proxy is the person's own: HTTPS_PROXY (or https_proxy)
    in this process's environment, else the Windows proxy setting; NO_PROXY and the setting's own
    exceptions are honoured. User and password come only from user:password@ in its address."""
    import urllib.request
    host = urllib.parse.urlsplit(url).hostname or ""
    value = environ.get("HTTPS_PROXY") or environ.get("https_proxy")
    from_registry = False
    if not value:
        value = registry_proxies().get("https")
        from_registry = bool(value)
    if not value:
        return None
    no_proxy = environ.get("NO_PROXY") or environ.get("no_proxy")
    if no_proxy and urllib.request.proxy_bypass_environment(host, {"no": no_proxy}):
        return None
    if from_registry and registry_bypass(host):
        return None
    parts = urllib.parse.urlsplit(value if "://" in value else "http://" + value)
    scheme = parts.scheme.lower()
    # Windows' own setting names an HTTP proxy, which Python 3.8 and 3.9 hand back as https://; only an
    # address someone wrote with another kind (https://, socks) is refused, before anything is sent.
    if scheme != "http" and not (from_registry and scheme == "https"):
        raise SocketFailed(PROXY_SCHEME, proxy=True)
    if not parts.hostname:
        return None
    try:
        port = parts.port or 80
    except ValueError:
        return None
    authorization = None
    if parts.username is not None:
        pair = "%s:%s" % (urllib.parse.unquote(parts.username), urllib.parse.unquote(parts.password or ""))
        authorization = "Basic " + base64.b64encode(pair.encode("utf-8")).decode("ascii")
    return parts.hostname, port, authorization


def wrap_tls(raw, host):
    import ssl
    return ssl.create_default_context().wrap_socket(raw, server_hostname=host)


def tunnel(raw, host, port, authorization, deadline):
    """Ask the proxy for a tunnel to host:port; returns once it answered 200. Never raises a value."""
    request = "CONNECT %s:%d HTTP/1.1\r\nHost: %s:%d\r\nProxy-Connection: keep-alive\r\n" % (host, port, host, port)
    if authorization:
        request += "Proxy-Authorization: %s\r\n" % authorization
    raw.sendall((request + "\r\n").encode("latin-1"))
    answer = b""
    while b"\r\n\r\n" not in answer:
        if len(answer) > 16384 or time.time() > deadline:
            raise SocketFailed("the proxy's answer was too long or too slow")
        try:
            chunk = raw.recv(4096)
        except socket.timeout:
            raise SocketFailed("the proxy's answer was too long or too slow")
        if not chunk:
            raise SocketFailed("the proxy closed the connection")
        answer += chunk
    lines = answer.split(b"\r\n\r\n", 1)[0].decode("latin-1").split("\r\n")
    status = lines[0].split(" ")
    code = int(status[1]) if len(status) > 1 and status[1].isdigit() else 0
    if code == 200:
        return
    schemes = set()
    for line in lines[1:]:
        name, _, value = line.partition(":")
        if name.strip().lower() == "proxy-authenticate" and value.strip():
            schemes.add(value.strip().split()[0].lower())
    if code == 407 and authorization:
        raise SocketFailed(PROXY_REFUSED, proxy=True)  # not sent again sooner than the next check-in
    if code == 407 and not authorization and "basic" in schemes:
        raise SocketFailed(PROXY_BASIC, proxy=True)
    if code == 407 and schemes and schemes <= {"ntlm", "negotiate", "kerberos"}:
        raise SocketFailed(PROXY_WINDOWS, proxy=True)
    raise SocketFailed("the proxy refused the connection (HTTP %d)" % code)


class WebSocket:
    """One client connection. `url` is ws:// or wss://; nothing of it is ever logged or raised. Through
    the person's own proxy (proxy_for), when one is set, by an HTTP CONNECT tunnel."""

    def __init__(self, url, timeout=10, environ=None):
        parts = urllib.parse.urlsplit(url)
        secure = parts.scheme == "wss"
        host, port = parts.hostname, parts.port or (443 if secure else 80)
        target = (parts.path or "/") + ("?" + parts.query if parts.query else "")
        self.buffer, self.fragments, self.opcode, self.closing = b"", [], None, False
        try:
            proxy = proxy_for(url, os.environ if environ is None else environ)
        except SocketFailed:
            raise
        except Exception:  # a malformed address: its text may hold the password, so it is never shown
            raise SocketFailed(PROXY_UNREADABLE, proxy=True)
        pac = " (%s)" % PROXY_PAC if proxy is None and pac_set() else ""
        try:
            raw = socket.create_connection(proxy[:2] if proxy else (host, port), timeout=timeout)
        except OSError:
            raise SocketFailed("the socket's host could not be reached" + pac)
        try:
            if proxy:
                raw.settimeout(timeout)
                tunnel(raw, host, port, proxy[2], time.time() + timeout)
            if secure:
                raw = wrap_tls(raw, host)
            self.sock = raw
            self.sock.settimeout(timeout)
            key = base64.b64encode(os.urandom(16)).decode("ascii")
            hostline = host if parts.port is None else "%s:%d" % (host, port)
            request = ("GET %s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                       "Sec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\nUser-Agent: devstride-plugin-supervisor\r\n\r\n"
                       % (target, hostline, key))
            self.sock.sendall(request.encode("ascii"))
            self.handshake(key, time.time() + timeout)
        except SocketFailed as error:
            self.drop(raw)
            if pac and not error.proxy and not error.refused:
                raise SocketFailed("%s%s" % (error, pac))
            raise
        except Exception as error:  # a TLS failure, a timeout, a reset: never the address
            self.drop(raw)
            raise SocketFailed("the connection failed (%s)%s" % (type(error).__name__, pac))

    def handshake(self, key, deadline):
        while b"\r\n\r\n" not in self.buffer:
            if len(self.buffer) > 16384 or time.time() > deadline:
                raise SocketFailed("the upgrade answer was too long or too slow")
            chunk = self.sock.recv(4096)
            if not chunk:
                raise SocketFailed("the connection closed during the upgrade")
            self.buffer += chunk
        head, self.buffer = self.buffer.split(b"\r\n\r\n", 1)
        lines = head.decode("latin-1").split("\r\n")
        status = lines[0].split(" ")
        code = int(status[1]) if len(status) > 1 and status[1].isdigit() else 0
        if code != 101:
            raise SocketFailed("the upgrade was answered HTTP %d" % code, refused=code in (401, 403))
        headers = {}
        for line in lines[1:]:
            name, _, value = line.partition(":")
            headers[name.strip().lower()] = value.strip()
        if headers.get("upgrade", "").lower() != "websocket" or "upgrade" not in headers.get("connection", "").lower():
            raise SocketFailed("the upgrade answer is not a WebSocket one")
        if headers.get("sec-websocket-accept") != accept_for(key):
            raise SocketFailed("the upgrade answer's Sec-WebSocket-Accept does not match")

    def send_text(self, text):
        self.send(0x1, text.encode("utf-8"))

    def send(self, opcode, payload):
        try:
            self.sock.sendall(frame(opcode, payload))
        except OSError as error:
            raise SocketFailed("the connection broke while sending (%s)" % type(error).__name__)

    def fill(self, needed, deadline):
        """Read until the buffer holds `needed` bytes; False at the deadline."""
        while len(self.buffer) < needed:
            left = deadline - time.time()
            if left <= 0:
                return False
            self.sock.settimeout(left)
            try:
                chunk = self.sock.recv(65536)
            except socket.timeout:
                return False
            except OSError as error:
                raise SocketFailed("the connection broke (%s)" % type(error).__name__)
            if not chunk:
                raise Closed("the connection was closed without a close frame")
            self.buffer += chunk
        return True

    def next_frame(self, deadline):
        """(fin, opcode, payload) of one whole frame, or None at the deadline. Nothing is taken from
        the buffer until the frame is whole, so a timeout mid-frame loses nothing."""
        if not self.fill(2, deadline):
            return None
        first, second = self.buffer[0], self.buffer[1]
        if second & 0x80:
            raise SocketFailed("the server sent a masked frame")  # RFC 6455 5.1: a server never masks
        size, at = second & 0x7F, 2
        if size == 126:
            if not self.fill(4, deadline):
                return None
            size, at = struct.unpack("!H", self.buffer[2:4])[0], 4
        elif size == 127:
            if not self.fill(10, deadline):
                return None
            size, at = struct.unpack("!Q", self.buffer[2:10])[0], 10
        if size > MESSAGE_LIMIT:
            raise SocketFailed("the server sent a frame larger than this client takes")
        if not self.fill(at + size, deadline):
            return None
        payload, self.buffer = self.buffer[at:at + size], self.buffer[at + size:]
        return bool(first & 0x80), first & 0x0F, payload

    def receive(self, timeout):
        """The next whole text message, or None when none arrived in `timeout` seconds. Answers a
        protocol ping with a pong, ignores pongs, answers a close and raises Closed."""
        deadline = time.time() + max(0.0, timeout)
        while True:
            got = self.next_frame(deadline)
            if got is None:
                return None
            fin, opcode, payload = got
            if opcode == 0x9:
                self.send(0xA, payload)  # RFC 6455 5.5.2: a pong carries the ping's own payload
            elif opcode == 0xA:
                continue
            elif opcode == 0x8:
                if not self.closing:
                    self.closing = True
                    try:
                        self.send(0x8, payload[:2])
                    except SocketFailed:
                        pass
                raise Closed("the server closed the connection")
            elif opcode in (0x1, 0x2) or (opcode == 0x0 and self.opcode is not None):
                if opcode != 0x0:
                    self.fragments, self.opcode = [], opcode
                self.fragments.append(payload)
                if sum(len(part) for part in self.fragments) > MESSAGE_LIMIT:
                    raise SocketFailed("the server sent a message larger than this client takes")
                if fin:
                    whole, kind = b"".join(self.fragments), self.opcode
                    self.fragments, self.opcode = [], None
                    if kind == 0x1:
                        return whole.decode("utf-8", "replace")
            else:
                raise SocketFailed("the server sent a frame this client does not know")

    def close(self, code=1000):
        """The close handshake: send a close frame, wait briefly for the server's, then drop."""
        if not self.closing:
            self.closing = True
            try:
                self.send(0x8, struct.pack("!H", code))
                deadline = time.time() + 1
                while time.time() < deadline:
                    got = self.next_frame(deadline)
                    if got is None or got[1] == 0x8:
                        break
            except SocketFailed:
                pass
        self.drop()

    def drop(self, raw=None):
        try:
            getattr(self, "sock", raw).close()  # before the upgrade, the bare connection it was given
        except Exception:
            pass


# ── one enrollment's worker ──────────────────────────────────────────────────────────────────────

def number(value, default, low=0.05, high=86400.0):
    if isinstance(value, (int, float)) and not isinstance(value, bool) and low <= value <= high:
        return float(value)
    return float(default)


def intervals_of(answer):
    given = answer.get("intervals") if isinstance(answer, dict) else None
    given = given if isinstance(given, dict) else {}
    found = {name: number(given.get(name), DEFAULTS[name]) for name in DEFAULTS if name != "reconnectAfterSeconds"}
    window = given.get("reconnectAfterSeconds")
    if (isinstance(window, list) and len(window) == 2 and all(isinstance(v, (int, float)) and not isinstance(v, bool)
                                                             and 0.05 <= v <= 86400 for v in window) and window[0] <= window[1]):
        found["reconnectAfterSeconds"] = [float(window[0]), float(window[1])]
    else:
        found["reconnectAfterSeconds"] = [float(v) for v in DEFAULTS["reconnectAfterSeconds"]]
    return found


def socket_address(answer, environ):
    """(the address with its ticket, the host for the log), or (None, why) when the answer hands out
    no usable socket."""
    given = answer.get("socket") if isinstance(answer, dict) else None
    if not isinstance(given, dict):
        return None, None
    url, ticket = given.get("url"), given.get("ticket")
    rule = TEST_SOCKET_RULE if environ.get(connection.TEST_ENV) else SOCKET_RULE
    if not isinstance(url, str) or not rule.match(url):
        return None, "the socket address DevStride handed out is not the gateway's own, so it was not used"
    if not isinstance(ticket, str) or not TICKET_RULE.match(ticket):
        return None, "the socket ticket DevStride handed out is malformed, so it was not used"
    return url + "?ticket=" + urllib.parse.quote(ticket, safe=""), None


# After DevStride refuses the machine's key, the worker asks again this often rather than stopping for
# good: the key may really be gone (one cheap request every half hour), or DevStride's sign-in check may
# have failed for a few minutes, which answers every key the same way.
REFUSED_RETRY_SECONDS = 1800


def backoff(attempt):
    """The delay before reconnect `attempt` (1, 2, …): 1 second doubling to 60, times 0.5 to 1."""
    # The exponent is capped: a long outage counts thousands of attempts, and 2.0 ** 1024 overflows.
    return min(60.0, 2.0 ** min(6, max(0, attempt - 1))) * random.uniform(0.5, 1.0)


class Worker(threading.Thread):
    def __init__(self, enrollment, supervisor):
        super().__init__(daemon=True)
        self.enrollment, self.supervisor, self.environ = enrollment, supervisor, supervisor.environ
        self.stopping = threading.Event()
        self.fetch_wanted = threading.Event()
        self.key = None  # the machine key from the last check-in: in memory only, never written or logged
        self.socket = None
        self.failures = 0
        self.info = {"organizationSlug": enrollment["organizationSlug"], "organizationId": enrollment["organizationId"],
                     "machineId": enrollment.get("machineId"), "state": "checking-in", "connectedSince": None,
                     "lastPong": None, "lastCheckIn": None, "commandsEnabled": None, "lastLook": None, "lastCommand": None, "lastError": None}

    # what the status file says about this enrollment
    def note(self, **values):
        self.info.update(values)
        self.supervisor.changed.set()

    def say(self, line):
        log("%s: %s" % (self.enrollment["organizationSlug"], line), self.environ)

    def stop(self):
        self.stopping.set()
        if self.socket:
            self.socket.close()

    def wait(self, seconds):
        """Sleep, or end early when the worker is stopped; True when it was stopped."""
        return self.stopping.wait(max(0.0, seconds))

    def creds(self):
        target = connection.api_base(self.environ)
        values = connection.machine_values(self.enrollment, target["base"])
        values.update(target, source="machine")
        return values

    def machine_id(self):
        if not self.enrollment.get("machineId"):
            path = "/v1/organizations/%s/agent-machines/self" % urllib.parse.quote(self.enrollment["organizationId"], safe="")
            answer = connection.call_api("GET", path, creds=self.creds(), timeout=10)
            if not isinstance(answer, dict) or not isinstance(answer.get("id"), str):
                raise connection.Unavailable("DevStride returned an answer this plugin does not know")
            self.enrollment = dict(self.enrollment, machineId=answer["id"])
            self.note(machineId=answer["id"])
        return self.enrollment["machineId"]

    def check_in(self):
        """The check-in's answer; raises connection.Refused or connection.Problem."""
        path = "/v1/organizations/%s/agent-machines/%s/check-in" % (
            urllib.parse.quote(self.enrollment["organizationId"], safe=""), urllib.parse.quote(self.machine_id(), safe=""))
        answer = connection.call_api("POST", path, {"pluginVersion": plugin_version()}, creds=self.creds(), timeout=15)
        if not isinstance(answer, dict):
            raise connection.Unavailable("DevStride returned an answer this plugin does not know")
        enabled = answer.get("commandsEnabled") is True
        key = answer.get("machineKey")
        self.key = key if enabled and isinstance(key, str) and commands.KEY.match(key) else None
        self.note(lastCheckIn=time.time(), commandsEnabled=enabled)
        if self.key:
            self.fetch_wanted.set()
        return answer

    # ── commands ────────────────────────────────────────────────────────────────────────────────
    def command_path(self, suffix):
        return "/v1/organizations/%s/agent-machines/%s/commands/%s" % (
            urllib.parse.quote(self.enrollment["organizationId"], safe=""),
            urllib.parse.quote(self.machine_id(), safe=""), suffix)

    def fetcher(self):
        """Fetch and act whenever asked to, until the worker stops; never raises."""
        while not self.stopping.is_set():
            if not self.fetch_wanted.wait(1.0):
                continue
            self.fetch_wanted.clear()
            try:
                self.fetch_commands()
            except Exception as error:  # never a value: the class name only
                self.say("fetching commands failed (%s)" % type(error).__name__)

    def fetch_commands(self):
        key = self.key
        if not key:
            return
        folder = private_folder(self.environ)
        for _ in range(10):  # at most 200 commands a round; the next look or check-in fetches the rest
            try:
                answer = connection.call_api("POST", self.command_path("fetch"), {}, creds=self.creds(), timeout=15)
            except connection.Problem as error:
                self.say("fetching commands failed: %s" % error.text)
                return
            given = answer.get("commands") if isinstance(answer, dict) else None
            if not isinstance(given, list):
                self.say("DevStride returned commands this plugin does not know")
                return
            for command in given:
                if self.stopping.is_set():
                    return
                if isinstance(command, dict):
                    self.act(command, key, folder)
            if answer.get("more") is not True:
                if self.supervisor.runs is not None:
                    self.supervisor.runs.settle_open(self.enrollment["organizationId"], self.machine_id(),
                                                     answer.get("openRuns"))
                return

    def act(self, command, key, folder):
        ident, kind = command.get("id"), command.get("type")
        if not isinstance(ident, str) or not re.match(r"^[A-Za-z0-9_-]{1,64}$", ident):
            self.say("a command without a usable id was ignored")
            return
        machine = self.machine_id()
        acted = commands.last_acted(store.load, folder, machine)
        status, code, handled = commands.run(command, key, acted, self.environ,
                                             context={"runs": self.supervisor.runs, "enrollment": self.enrollment})
        if handled:
            store.write_private(commands.sequence_path(folder, machine),
                                {"sequence": command["sequence"], "id": ident, "status": status, "code": code})
        label = kind if isinstance(kind, str) and re.match(r"^[a-z0-9-]{1,64}$", kind) else "unknown"
        if status == commands.DEFERRED:
            # Acknowledged; the supervisor's runs settle it when its child ends.
            self.note(lastCommand={"type": label, "at": time.time(), "status": "acknowledged", "code": None})
            return
        body = {"status": status, "code": code}
        if isinstance(command.get("sessionId"), str):
            body["sessionId"] = command["sessionId"]
        try:
            connection.call_api("POST", self.command_path(urllib.parse.quote(ident, safe="") + "/result"), body,
                                creds=self.creds(), timeout=15)
        except connection.Problem as error:
            self.say("command %s (%s) %s %s; posting the result failed: %s" % (ident, label, status, code, error.text))
            return
        commands.after_settled(command, (status, code), self.environ)
        self.say("command %s (%s) %s %s" % (ident, label, status, code))
        self.note(lastCommand={"type": label, "at": time.time(), "status": status, "code": code})

    def run(self):
        if not self.supervisor.once:
            threading.Thread(target=self.fetcher, daemon=True).start()
        try:
            self.loop()
        except Exception as error:  # never a value: the class name only
            self.say("stopped by an unexpected error (%s)" % type(error).__name__)
            self.note(lastError="unexpected error (%s)" % type(error).__name__, state="checking-in")
        finally:
            self.stop()  # its fetcher ends with it, so the worker started in its place is the only one

    def loop(self):
        while not self.stopping.is_set():
            try:
                answer = self.check_in()
            except connection.Refused:
                self.say("DevStride no longer takes this machine's key; it asks again in %d minutes"
                         % (REFUSED_RETRY_SECONDS // 60))
                self.note(state="removed", connectedSince=None, lastError="DevStride no longer takes this machine's key")
                if self.supervisor.once or self.wait(REFUSED_RETRY_SECONDS):
                    return
                continue
            except connection.Problem as error:
                self.failures += 1
                self.note(state="checking-in", connectedSince=None, lastError=error.text)
                self.say("check-in failed: %s" % error.text)
                if self.wait(backoff(self.failures)):
                    return
                continue
            if self.supervisor.once:
                self.note(state="off" if answer.get("commandsEnabled") is not True else "checking-in",
                          lastError=socket_address(answer, self.environ)[1])
                self.fetch_wanted.clear()
                self.fetch_commands()  # in this thread, so the one round finishes before the exit
                return
            intervals = intervals_of(answer)
            if answer.get("commandsEnabled") is not True:
                self.failures = 0
                self.note(state="off", connectedSince=None, lastError=None)
                if self.wait(intervals["checkInSeconds"]):
                    return
                continue
            address, why = socket_address(answer, self.environ)
            if not address:
                self.failures = 0
                if why:
                    self.say(why)
                self.note(state="checking-in", connectedSince=None, lastError=why)
                if self.wait(intervals["checkInSeconds"]):
                    return
                continue
            self.connected(address, intervals)

    def connected(self, address, intervals):
        """One socket, from connect to drop; on return the outer loop checks in again."""
        try:
            self.socket = WebSocket(address, timeout=min(10.0, max(1.0, intervals["deadAfterSeconds"])), environ=self.environ)
        except SocketFailed as error:
            self.failures += 1
            self.note(state="checking-in", connectedSince=None, lastError=str(error))
            self.say("the socket could not be opened: %s" % error)
            # A proxy that cannot be passed is not passed sooner: wait for the next check-in instead
            self.wait(intervals["checkInSeconds"] if error.proxy else min(backoff(self.failures), intervals["checkInSeconds"]))
            return
        now = time.time()
        sock = self.socket
        self.say("connected")
        self.note(state="connected", connectedSince=now, lastError=None)
        if self.key:
            self.fetch_wanted.set()  # anything sent while the socket was down
        alive, next_ping = now, now
        planned = now + random.uniform(*intervals["reconnectAfterSeconds"])
        next_check = now + intervals["connectedCheckInSeconds"]
        try:
            while not self.stopping.is_set():
                now = time.time()
                if now >= next_ping:
                    sock.send_text('{"type":"ping"}')
                    next_ping = now + intervals["pingSeconds"]
                if now - alive > intervals["deadAfterSeconds"]:
                    self.failures += 1
                    self.say("no pong for %.1f seconds: the socket is dead" % intervals["deadAfterSeconds"])
                    self.note(state="checking-in", connectedSince=None, lastError="no answer on the socket")
                    sock.close()
                    self.wait(backoff(self.failures))
                    return
                if now >= planned:
                    self.say("planned reconnect, before the gateway's own limit")
                    sock.close()
                    return
                if now >= next_check:
                    next_check = now + intervals["connectedCheckInSeconds"]
                    try:
                        answer = self.check_in()
                    except connection.Refused:
                        self.say("DevStride no longer takes this machine's key; it asks again in %d minutes"
                                 % (REFUSED_RETRY_SECONDS // 60))
                        self.note(state="removed", connectedSince=None, lastError="DevStride no longer takes this machine's key")
                        sock.close()
                        self.wait(REFUSED_RETRY_SECONDS)
                        return
                    except connection.Problem as error:
                        self.say("check-in failed while connected: %s" % error.text)
                        answer = None
                    if answer is not None and answer.get("commandsEnabled") is not True:
                        self.say("machine commands were switched off: the socket is closed")
                        self.note(state="off", connectedSince=None)
                        sock.close()
                        self.wait(intervals_of(answer)["checkInSeconds"])
                        return
                wake = min(next_ping, alive + intervals["deadAfterSeconds"] + 0.01, planned, next_check, now + 1.0)
                message = sock.receive(wake - time.time())
                if message is None:
                    continue
                try:
                    kind = json.loads(message).get("type")
                except (ValueError, AttributeError):
                    kind = None
                if kind == "pong":
                    alive = time.time()
                    self.failures = 0
                    self.note(lastPong=alive)
                elif kind == "gone":
                    self.say("DevStride no longer knows this connection: connecting again")
                    self.note(state="checking-in", connectedSince=None)
                    sock.close()
                    return
                elif kind == "look":
                    self.say("DevStride asked this machine to look for work")
                    self.note(lastLook=time.time())
                    self.fetch_wanted.set()
                elif kind == "error":
                    self.say("DevStride answered a message with an error")
                else:
                    self.say("an unknown message arrived on the socket and was ignored")
        except SocketFailed as error:
            if self.stopping.is_set():
                return
            self.failures += 1
            self.say("the socket dropped: %s" % error)
            self.note(state="checking-in", connectedSince=None, lastError=str(error))
            sock.drop()
            self.wait(backoff(self.failures))
        finally:
            self.socket = None
            if self.stopping.is_set():
                sock.close()


# ── the supervisor ───────────────────────────────────────────────────────────────────────────────

def schedule_module():
    """The release backstop's schedule (backstop-schedule.py, beside this file), loaded by path."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "backstop-schedule.py")
    spec = importlib.util.spec_from_file_location("devstride_backstop_schedule", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def backstop_round(environ):
    """One backstop round; logs only what a person would want to find: a session started, or a
    check that failed. A round that waits, skips or finds a session still running says nothing."""
    def say(line):
        if "started a release session" in line or ": ERROR" in line or "check failed" in line:
            log(line, environ)
    try:
        schedule_module().tick(environ, say=say)
    except Exception as error:
        log("BACKSTOP: the round failed: %s" % type(error).__name__, environ)


def launcher_module():
    """supervisor-launcher.py beside this file, loaded as a module (its name holds a dash)."""
    spec = importlib.util.spec_from_file_location("devstride_supervisor_launcher", os.path.join(HERE, "supervisor-launcher.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Supervisor:
    def __init__(self, environ, once=False):
        self.environ, self.once = environ, once
        self.workers = {}   # organization id -> (the key it runs with, its worker)
        self.changed = threading.Event()
        self.started = time.time()
        self.pid_started = portable.started(os.getpid())  # so supervisor remove never ends a reused process id
        self.note = None
        self.backstop = None  # the thread running the current backstop round
        # The runs started for DevStride; none for `run --once`, which leaves at once.
        self.runs = None if once else runs.Runs(environ, self.call, lambda line: log(line, environ))

    def call(self, org, method, path, body):
        """DevStride, with the machine credential of the enrollment in `org`."""
        held = self.workers.get(org)
        if not held:
            raise connection.Unavailable("this machine is no longer enrolled there")
        return connection.call_api(method, path, body, creds=held[1].creds(), timeout=15)

    def report_repositories(self):
        """To every enrollment, the repository names its runs could use, when they changed since last sent."""
        for org, (_, worker) in list(self.workers.items()):
            try:
                self.runs.report(org, worker.machine_id(), worker.enrollment)
            except Exception as error:  # never a value: the class name only
                log("the repositories were not sent (%s)" % type(error).__name__, self.environ)

    def scan(self):
        try:
            enrollments = store.read_all(self.environ)
            self.note = None if enrollments else "this machine is not enrolled in any organization"
        except connection.UnsafeFile as error:
            enrollments = []
            self.note = "the machine's files cannot be read safely (%s)" % error.reason
        seen = set()
        for enrollment in enrollments:
            org = enrollment["organizationId"]
            seen.add(org)
            running = self.workers.get(org)
            if running and running[0] == enrollment["apiKey"] and running[1].is_alive():
                continue  # the same enrollment, its worker still running (an ended one is started again)
            if running:
                running[1].stop()
            worker = Worker(enrollment, self)
            self.workers[org] = (enrollment["apiKey"], worker)
            worker.start()
        for org in list(self.workers):
            if org not in seen:
                self.workers.pop(org)[1].stop()
                self.changed.set()

    def write_status(self):
        rows = sorted((worker.info.copy() for _, worker in self.workers.values()),
                      key=lambda row: (row["organizationSlug"], row["organizationId"]))
        values = {"schema": 1, "pid": os.getpid(), "pidStarted": self.pid_started, "version": plugin_version(), "root": PLUGIN_ROOT,
                  "startedAt": self.started, "updatedAt": time.time(), "enrollments": rows, "note": self.note}
        try:
            store.write_private(os.path.join(private_folder(self.environ), STATUS_NAME), values)
        except (OSError, store.Refused):
            pass

    def moved(self):
        """Whether the launcher would now start a different plugin copy (the plugin was updated), or this
        copy is gone: Claude Code removes an old copy after an update, and the launcher's choice is read
        from a file in this copy, so a removed copy would otherwise never be left."""
        if not os.path.isfile(os.path.join(HERE, "supervisor-launcher.py")):
            return True
        try:
            chosen = launcher_module().choose(self.environ)
        except Exception:
            return False
        same = lambda path: os.path.normcase(os.path.realpath(path))  # noqa: E731  a drive letter's case never counts
        return bool(chosen) and same(chosen) != same(PLUGIN_ROOT)

    def run(self):
        self.scan()
        if self.once:
            for _, worker in self.workers.values():
                worker.join(30)
            self.write_status()
            for _, worker in sorted(self.workers.values(), key=lambda pair: pair[1].info["organizationSlug"]):
                print("CHECK-IN: %s: %s" % (worker.info["organizationSlug"], worker.info["state"]))
            if not self.workers:
                print("CHECK-IN: %s" % (self.note or "nothing to check in"))
            return 0
        log("started (plugin %s, pid %d)" % (plugin_version() or "unknown", os.getpid()), self.environ)
        stopping = threading.Event()
        try:
            import signal
            signal.signal(signal.SIGTERM, lambda *_: stopping.set())
        except (ImportError, ValueError, OSError, AttributeError):
            pass
        next_scan, next_status, next_backstop = time.time() + SCAN, 0.0, time.time() + BACKSTOP_EVERY
        next_report = 0.0
        self.runs.recover()
        try:
            while not stopping.is_set():
                now = time.time()
                if self.changed.is_set() or now >= next_status:
                    self.changed.clear()
                    self.write_status()
                    next_status = now + STATUS_EVERY
                self.runs.tick(now)
                if now >= next_report:
                    next_report = now + runs.REPORT_EVERY
                    self.report_repositories()
                if self.runs.updating and not self.runs.busy():
                    log("the plugin was updated and the last run has ended: leaving, so the service starts the new copy",
                        self.environ)
                    break
                if now >= next_scan:
                    next_scan = now + SCAN
                    self.scan()
                    if not self.runs.updating and self.moved():
                        if self.runs.busy():
                            self.runs.updating = True
                            log("the plugin was updated: waiting for its runs to end, taking no new one", self.environ)
                            continue
                        log("the plugin was updated: leaving, so the service starts the new copy", self.environ)
                        break
                if now >= next_backstop:
                    next_backstop = now + BACKSTOP_EVERY
                    if self.backstop is None or not self.backstop.is_alive():  # one round at a time
                        self.backstop = threading.Thread(target=backstop_round, args=(self.environ,), daemon=True)
                        self.backstop.start()
                stopping.wait(0.2)
        except KeyboardInterrupt:
            pass
        for _, worker in self.workers.values():
            worker.stop()
        for _, worker in self.workers.values():
            worker.join(3)
        log("stopped", self.environ)
        self.write_status()
        return 0


def take_lock(environ):
    """The held lock file's descriptor, or None when another supervisor holds it."""
    path = os.path.join(private_folder(environ), LOCK_NAME)
    fd = os.open(path, os.O_RDWR | os.O_CREAT | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        held = portable.lock(fd, False)
    except OSError:
        held = False
    if not held:
        os.close(fd)
        return None
    return fd


def main(argv):
    if argv not in (["run"], ["run", "--once"]):
        print("usage: supervisor.py run [--once]  (installed with /devstride:machine supervisor install)", file=sys.stderr)
        return 2
    environ = os.environ
    try:
        connection.api_base(environ)
    except connection.Problem as error:
        print("supervisor: %s" % error.text, file=sys.stderr)
        return 2
    try:
        fd = take_lock(environ)
    except (OSError, store.Refused) as error:
        print("supervisor: its folder cannot be written (%s)" % type(error).__name__, file=sys.stderr)
        return 2
    if fd is None:
        print("supervisor: another supervisor already runs on this machine", file=sys.stderr)
        return 0
    try:
        return Supervisor(environ, once=argv[1:] == ["--once"]).run()
    finally:
        os.close(fd)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
