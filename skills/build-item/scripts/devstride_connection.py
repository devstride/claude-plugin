#!/usr/bin/env python3
"""The one place this plugin finds a machine's DevStride API key, and the one way it calls DevStride
outside the model — standard library only, importable, no command line.

An agentic machine reports with one DevStride credential: the API key its DevStride connection
carries, or (for the session reporter only) the credential of the organization this machine is
enrolled in (reporter_credential.py, made by /devstride:machine enroll). The session reporter
(hooks/presence-report.py) and the release clearance provider (skills/release/scripts/clearance_core.py)
both resolve it here, in one order:

  1. the environment: DEVSTRIDE_API_KEY, DEVSTRIDE_API_SECRET, DEVSTRIDE_ORG_ID (and the optional
     DEVSTRIDE_ORG_SLUG and DEVSTRIDE_BASE_URL);
  2. each KEY=VALUE file the caller names (only the clearance provider names one), filling only the
     names the environment left unset;
  3. the key the connection itself carries: the server named `devstride` in Claude Code's
     configuration file, first under the session's own project (each place of `project_places`, in
     order), then at user level. Its address and its three required headers are taken together
     from that one entry, never mixed with another source.
  4. only for a caller that asks (`reporter=True`: the session reporter, its readiness check and the
     step runner's reports), the machine's own credential for the session's organization, chosen
     by the organization rule (machine_choice): a session the machine's supervisor started names
     its organization (DEVSTRIDE_SUPERVISED_ORG_ID, used only when it is one this machine is
     enrolled in); a key names its organization, and the machine's credential there is used in its
     place (the key itself when the machine is not enrolled there); a browser sign-in names none, so
     a single enrollment whose owner belongs to no other organization is used, and otherwise the
     organization and person the session's own whoami named (reporter_credential.session_org).
     DevStride refuses a machine key on every route but the presence report, the stop check and
     the machine's own record; the release clearance provider never asks for one.

The first step that yields a key, a secret and an organization id wins. Rules for every source: the
key goes only to an https://api(-<stage>).devstride.(com|dev) host, redirects are refused, every
call is bounded in time, and no secret is ever printed, logged, put in an error, placed on a
command line or added to a child's environment. Nothing here writes a file but the one-time copy of
an older plugin's reporting key (reporter_credential.py writes the machine's own files).

DEVSTRIDE_PLUGIN_TEST_URL (http://127.0.0.1:<port>) exists for the tests only: it replaces the
base address for a key from the environment, a credentials file or a machine credential, disables
proxies, and makes the ONLY usable connection entry one whose url is that address plus /mcp. A real
connection entry is never used while it is set, so the key such an entry carries can never be sent
to it. DEVSTRIDE_PLUGIN_TEST_APP_URL, also tests-only and of the same shape, is the web app's
address while it is set (else the tests-only address itself).

The network modules are imported only by `call_tool` and `call_api`: the presence hook imports this
file on every hook event to ask whether a key exists, and must not pay for them.
"""
import json
import os
import re
import stat

BASE_URL_RULE = re.compile(r"^https://api(-[a-z0-9-]+)?\.devstride\.(com|dev)\Z")
CREDENTIAL_NAMES = ("DEVSTRIDE_API_KEY", "DEVSTRIDE_API_SECRET", "DEVSTRIDE_ORG_ID", "DEVSTRIDE_ORG_SLUG", "DEVSTRIDE_BASE_URL")
REQUIRED = CREDENTIAL_NAMES[:3]
DEFAULT_BASE = "https://api.devstride.com"
TEST_ENV = "DEVSTRIDE_PLUGIN_TEST_URL"
TEST_URL_RULE = re.compile(r"^http://(127\.0\.0\.1|localhost):[0-9]+$")
SERVER_NAME = "devstride"
CONFIG_LIMIT = 16 * 1048576
HEADERS = {"DEVSTRIDE_API_KEY": "x-devstride-api-key", "DEVSTRIDE_API_SECRET": "x-devstride-api-secret",
           "DEVSTRIDE_ORG_ID": "x-devstride-organization-id", "DEVSTRIDE_ORG_SLUG": "x-devstride-organization-slug"}
# readiness words: where a complete key was found, or why none was
READY_WORDS = ("environment", "file", "connection-project", "connection-user", "machine")
# why a machine with credentials still cannot report a session (reporter only): it is enrolled, but
# the session's organization is not known yet, the session's whoami named an organization it is not
# enrolled in, or a person other than the credential's owner
UNRESOLVED_WORDS = ("needs-organization", "not-enrolled-here", "other-person")
TEST_APP_ENV = "DEVSTRIDE_PLUGIN_TEST_APP_URL"
SUPERVISED_ENV = "DEVSTRIDE_SUPERVISED_ORG_ID"
API_PATH_RULE = re.compile(r"^/v1/[A-Za-z0-9_.~/-]+\Z")


class Problem(Exception):
    """Every failure here: `text` is one secret-free line."""

    def __init__(self, text):
        super().__init__(text)
        self.text = text
        self.headers = None


class Missing(Problem):
    """No source yields a key, a secret and an organization id. `names` lists what is missing."""

    def __init__(self, names):
        super().__init__("DevStride credentials missing (%s)" % ", ".join(names))
        self.names = list(names)


class Unresolved(Missing):
    """Only for a reporter: the machine is enrolled, but not in a way that may report this session.
    `word` is one of UNRESOLVED_WORDS; `slug`, `owner` and `user` name what the person is told."""

    def __init__(self, word, slug=None, owner=None, user=None):
        super().__init__(REQUIRED)
        self.word, self.slug, self.owner, self.user = word, slug, owner, user


class UnsafeFile(Problem):
    """A file that holds a key cannot be read safely. `kind` is `credentials` or `config`; `reason`
    is one of the fixed words below."""

    REASONS = ("mode too open", "not yours", "a link", "too large", "unreadable")

    def __init__(self, kind, path, reason):
        super().__init__("%s file %s cannot be read safely: %s" % (kind, path, reason))
        self.kind, self.path, self.reason = kind, path, reason


class BadAddress(Problem):
    """The base address is not a DevStride API host (or the tests-only address is malformed)."""


class Absent(Problem):
    """The server answered "Unknown tool": it has no such tool yet."""


class Refused(Problem):
    """HTTP 401 or 403: the server will not take this key."""

    def __init__(self, code):
        super().__init__("HTTP %d" % code)
        self.code = code


class Unavailable(Problem):
    """Everything else: unreachable, a timeout, another HTTP status, or an answer that is an error.
    `detail` carries the server's own error text when it gave one (never a secret of ours)."""

    def __init__(self, text, detail=None, code=None, unreachable=False):
        super().__init__(text)
        self.detail, self.code, self.unreachable = detail, code, unreachable


def scrub(text, secrets=()):
    """The first line of `text`, with every secret replaced, cut to 300 characters."""
    first = (text or "").strip().splitlines()[0] if (text or "").strip() else ""
    for secret in secrets:
        if secret:
            first = first.replace(secret, "***")
    return first[:300]


def config_file(environ):
    """Claude Code's configuration file: where it keeps user-level and per-project MCP servers."""
    folder = environ.get("CLAUDE_CONFIG_DIR")
    return os.path.join(folder, ".claude.json") if folder else os.path.join(os.path.expanduser("~"), ".claude.json")


def main_checkout(top):
    """The main checkout of the repository `top` is a checkout of: `top` itself, or, for a linked
    worktree, the directory holding the shared .git. Claude Code keeps one project record per
    repository, the main checkout's. Read from the worktree's own pointer files; None on any doubt."""
    try:
        pointer = os.path.join(top, ".git")
        if os.path.isdir(pointer):
            return top
        line = small_text(pointer)
        if not line.startswith("gitdir:"):
            return None
        gitdir = line[7:].strip()
        gitdir = gitdir if os.path.isabs(gitdir) else os.path.join(top, gitdir)
        common = small_text(os.path.join(gitdir, "commondir"))
        if not common:
            return None
        common = os.path.realpath(common if os.path.isabs(common) else os.path.join(gitdir, common))
        return os.path.dirname(common) if os.path.basename(common) == ".git" else None
    except (OSError, ValueError):
        return None


def small_text(path, limit=4096):
    """The first bytes of a regular file, stripped; "" for anything else. Opened without blocking,
    so a pipe or a device in that place can never hang a hook."""
    import portable  # the one place the system differences live
    fd = os.open(path, portable.flags("O_RDONLY", "O_NONBLOCK"))
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            return ""
        return os.read(fd, limit).decode("utf-8", "replace").strip()
    finally:
        os.close(fd)


def project_places(top, directory):
    """The project keys to look under, in order: the repository's main checkout, the checkout's own
    root, then the session's directory (real path, then as given). Outside a repository `top` is None."""
    places = []
    for place in ([main_checkout(top), top] if top else []) + [os.path.realpath(directory) if directory else None, directory]:
        if isinstance(place, str) and place and place not in places:
            places.append(place)
    return places


def owned_file(kind, path, limit=None, root_ok=False):
    """Open a file that may hold a key: a regular file the user owns (or root, with `root_ok`), not a
    link, with no group or other permission bits, at most `limit` bytes. Returns its bytes, None when there is no
    such file, and raises UnsafeFile otherwise."""
    try:
        info = os.lstat(path)
    except OSError:
        return None
    if stat.S_ISLNK(info.st_mode):
        raise UnsafeFile(kind, path, "a link")
    import portable  # the one place the system differences live
    try:
        fd = os.open(path, portable.flags("O_RDONLY", "O_NONBLOCK", "O_NOFOLLOW"))
    except OSError:
        raise UnsafeFile(kind, path, "unreadable")
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode):
            raise UnsafeFile(kind, path, "a link")
        if info.st_uid != portable.uid() and not (root_ok and info.st_uid == 0):
            raise UnsafeFile(kind, path, "not yours")
        if not portable.private(info.st_mode):
            raise UnsafeFile(kind, path, "mode too open")
        if limit is not None and info.st_size > limit:
            raise UnsafeFile(kind, path, "too large")
        chunks, size = [], 0
        while True:
            chunk = os.read(fd, 1048576)
            if not chunk:
                break
            chunks.append(chunk)
            size += len(chunk)
            if limit is not None and size > limit:
                raise UnsafeFile(kind, path, "too large")
        return b"".join(chunks)
    except OSError:
        raise UnsafeFile(kind, path, "unreadable")
    finally:
        os.close(fd)


def test_url(environ):
    """The tests-only base address, None when unset; a malformed one is refused, never used."""
    value = environ.get(TEST_ENV)
    if not value:
        return None
    if not TEST_URL_RULE.match(value):
        raise BadAddress("%s must be http://127.0.0.1:<port>" % TEST_ENV)
    return value


def entry_values(entry, test):
    """The key a `devstride` server entry carries, as {name: value, "base": address}; None unless its
    url is a DevStride API address followed by /mcp and it holds literal, non-empty values for the
    key, the secret and the organization id (header names compared without regard to case). A value
    containing `${` references an environment variable, which step 1 already covered: not a key.
    With the tests-only address set, only an entry at that address counts."""
    if not isinstance(entry, dict) or not isinstance(entry.get("url"), str) or not isinstance(entry.get("headers"), dict):
        return None
    url = entry["url"]
    base = url[:-4] if url.endswith("/mcp") else None
    if not base or not (base == test if test else BASE_URL_RULE.match(base)):
        return None  # under the tests-only address a real entry is never used: its key stays home
    headers = {name.lower(): value for name, value in entry["headers"].items() if isinstance(name, str)}
    values = {}
    for name, header in HEADERS.items():
        value = headers.get(header)
        literal = isinstance(value, str) and value.strip() and "${" not in value
        if not literal and name in REQUIRED:
            return None
        values[name] = value.strip() if literal else ""
    values.update({"DEVSTRIDE_BASE_URL": base, "base": base})
    return values


_CONFIG = {}  # path -> (identity of the file read, its servers): a keeper re-reads only a changed file


def servers(config_path):
    """({project key: its devstride entry}, the user-level entry) from Claude Code's configuration
    file; ({}, None) when there is no file or it is not JSON. Raises UnsafeFile. Re-read only when
    the file's size, modification time or identity changed."""
    try:
        info = os.lstat(config_path)
        identity = (info.st_ino, info.st_size, info.st_mtime_ns, info.st_mode, info.st_uid)
    except OSError:
        _CONFIG.pop(config_path, None)
        return {}, None
    cached = _CONFIG.get(config_path)
    if cached and cached[0] == identity:
        if isinstance(cached[1], UnsafeFile):
            raise cached[1]
        return cached[1]
    try:
        raw = owned_file("config", config_path, CONFIG_LIMIT, root_ok=True)
    except UnsafeFile as error:
        _CONFIG[config_path] = (identity, error)
        raise
    found = ({}, None)
    try:
        data = json.loads(raw) if raw is not None else None
    except (ValueError, RecursionError):
        data = None
    if isinstance(data, dict):
        projects = data.get("projects") if isinstance(data.get("projects"), dict) else {}
        own = {}
        for place, project in projects.items():
            listed = project.get("mcpServers") if isinstance(project, dict) else None
            if isinstance(listed, dict) and SERVER_NAME in listed:
                own[place] = listed[SERVER_NAME]
        listed = data.get("mcpServers")
        found = (own, listed.get(SERVER_NAME) if isinstance(listed, dict) else None)
    try:
        after = os.lstat(config_path)
        same = identity == (after.st_ino, after.st_size, after.st_mtime_ns, after.st_mode, after.st_uid)
    except OSError:
        same = False
    if same:  # never remember what was read from a file that changed while it was read
        _CONFIG[config_path] = (identity, found)
    return found


def project_entry(own, place):
    """On Windows, the entry whose project key names `place` in another spelling: Claude Code writes a
    project key with forward slashes while a real path has backslashes, and Windows paths ignore case.
    None elsewhere, where a key must match exactly."""
    if os.name != "nt" or not isinstance(place, str):
        return None
    wanted = os.path.normcase(place)
    for key, entry in own.items():
        if isinstance(key, str) and os.path.normcase(key) == wanted:
            return entry
    return None


def connection_key(config_path, places, test=None):
    """(the values of the first usable `devstride` entry, "connection-project" | "connection-user"),
    or (None, "no-key"). An entry that fails a rule is skipped and the next place is tried."""
    own, user = servers(config_path)
    for place in places:
        values = entry_values(own.get(place, project_entry(own, place)), test)
        if values:
            return values, "connection-project"
    values = entry_values(user, test)
    return (values, "connection-user") if values else (None, "no-key")


def read_credentials_file(path, values):
    """Fill the names `values` leaves empty from a KEY=VALUE file (a leading `export ` and quotes
    tolerated, comments skipped). Returns whether it filled a required name."""
    raw = owned_file("credentials", path)
    if raw is None:
        return False
    filled = False
    for line in raw.decode("utf-8", "replace").splitlines():
        line = line.strip()
        if line.startswith("export "):
            line = line[7:].strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        name, _, value = line.partition("=")
        name, value = name.strip(), value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        if name in values and not values[name]:
            values[name] = value
            filled = filled or (name in REQUIRED and bool(value))
    return filled


def session_of(environ, session=None):
    """The session a reporter resolves for: the one named, else PRESENCE_SESSION_ID or
    CLAUDE_CODE_SESSION_ID; None when none is known."""
    return session or environ.get("PRESENCE_SESSION_ID") or environ.get("CLAUDE_CODE_SESSION_ID") or None


def machine_choice(environ, session, key=None):
    """The organization rule: (the enrollment a session reports with, or None to use `key` itself).
    Raises Missing when no enrollment and no key exist, Unresolved when an enrollment exists that may
    not report this session, and UnsafeFile for a machine file that cannot be read safely."""
    import reporter_credential  # imported only by a caller that asks for this source
    enrollments = reporter_credential.read_all(environ)
    by_org = dict((e["organizationId"], e) for e in enrollments)
    supervised = environ.get(SUPERVISED_ENV) or ""
    if supervised in by_org:
        return by_org[supervised]  # only ever one this machine is enrolled in; anything else is ignored
    seen = reporter_credential.session_org(session, environ) if session else None
    if key:
        here = by_org.get(key["DEVSTRIDE_ORG_ID"])
        if here and (not seen or seen["username"] == here["username"]):
            return here
        return None  # not enrolled there, or another person's machine: the key itself
    if not enrollments:
        raise Missing(REQUIRED)
    if seen:
        here = by_org.get(seen["organizationId"])
        if not here:
            raise Unresolved("not-enrolled-here", slug=seen["organizationSlug"])
        if here["username"] != seen["username"]:
            raise Unresolved("other-person", slug=here["organizationSlug"], owner=here["username"], user=seen["username"])
        return here
    if len(enrollments) == 1 and enrollments[0]["ownerHasOtherOrganizations"] is not True:
        return enrollments[0]  # one organization, one owner who belongs to no other: it cannot be wrong
    raise Unresolved("needs-organization")


def machine_values(enrollment, base):
    """A machine credential's values under the five names, with what a report and a message need."""
    return {"DEVSTRIDE_API_KEY": enrollment["apiKey"], "DEVSTRIDE_API_SECRET": enrollment["secret"],
            "DEVSTRIDE_ORG_ID": enrollment["organizationId"], "DEVSTRIDE_ORG_SLUG": enrollment["organizationSlug"],
            "DEVSTRIDE_BASE_URL": base or "", "machineId": enrollment["machineId"], "machineName": enrollment["machine"],
            "username": enrollment["username"]}


def credentials(environ, config_path, places, files=(), reporter=False, session=None):
    """The machine's DevStride key, by the one resolution order: {the five names, "base", "test",
    "source"}, and for a machine credential also "machineId", "machineName" and "username". Raises
    Missing (Unresolved for a reporter whose machine may not report this session), UnsafeFile or
    BadAddress; never returns a partial key. `reporter` adds the machine's own credential, chosen
    by the organization rule for `session` (else the session the environment names)."""
    try:
        test, bad_test = test_url(environ), None
    except BadAddress as error:
        test, bad_test = None, error
    values = {name: environ.get(name) or "" for name in CREDENTIAL_NAMES}
    source = "environment"
    for path in files:
        if isinstance(path, str) and path and not all(values.values()) and read_credentials_file(path, values):
            source = "file"
    key = None
    missing = [name for name in REQUIRED if not values[name]]
    if missing:
        try:
            entry, source = connection_key(config_path, places, test)
        except UnsafeFile as error:
            problem = Missing(missing)
            problem.unsafe = error
            raise problem
        if entry:
            key = {name: entry.get(name) or "" for name in CREDENTIAL_NAMES}
        elif not reporter:
            raise Missing(missing)
    else:
        key = values
    if reporter:
        try:
            chosen = machine_choice(environ, session_of(environ, session), key)
        except UnsafeFile as error:
            if not key:
                problem = Missing(REQUIRED)
                problem.unsafe = error
                raise problem
            chosen = None  # a key still reports; the machine's files are doctor's to explain
        if chosen:
            values = machine_values(chosen, (key or {}).get("DEVSTRIDE_BASE_URL") or environ.get("DEVSTRIDE_BASE_URL"))
            source = "machine"
    if source != "machine":
        values = dict(key)
    if bad_test:
        raise bad_test
    base = values["DEVSTRIDE_BASE_URL"] or DEFAULT_BASE
    if test:
        base = test
    elif not BASE_URL_RULE.match(base):
        raise BadAddress("DEVSTRIDE_BASE_URL must be https://api.devstride.com (or an api-<stage>.devstride.com/.dev host)")
    return dict(values, base=base, test=bool(test), source=source)


def readiness(environ, config_path, places, files=(), reporter=False, session=None):
    """One fixed word, never a value: `environment`, `file`, `connection-project`,
    `connection-user` or (with `reporter`) `machine` (where a complete key was found), else
    `unsafe-config` (Claude Code's configuration file, or a machine file, cannot be read safely),
    `bad-address` (a key, but an address that is not a DevStride API host), one of
    UNRESOLVED_WORDS (with `reporter`: enrolled, but not in a way that may report this session) or
    `no-key`."""
    try:
        return credentials(environ, config_path, places, files, reporter, session)["source"]
    except Unresolved as error:
        return error.word
    except Missing as error:
        return "unsafe-config" if getattr(error, "unsafe", None) is not None else "no-key"
    except BadAddress:
        return "bad-address"
    except Problem:
        return "no-key"


def unresolved(environ, config_path, places, reporter=True, session=None):
    """The Unresolved problem that keeps a reporter from this session (its word and names), else None."""
    try:
        credentials(environ, config_path, places, reporter=reporter, session=session)
    except Unresolved as error:
        return error
    except Problem:
        return None
    return None


def unsafe_reason(environ, config_path, places, reporter=False, session=None):
    """Why the configuration file (or, with `reporter`, a machine file) cannot be read safely (an
    UnsafeFile), else None."""
    try:
        credentials(environ, config_path, places, reporter=reporter, session=session)
    except Missing as error:
        return getattr(error, "unsafe", None)
    except Problem:
        return None
    return None


def ready(environ, config_path, places, files=()):
    """Whether this machine's DevStride connection carries a key."""
    return readiness(environ, config_path, places, files) in READY_WORDS


def unwrap(reply):
    """The data of a JSON-RPC tools/call answer (plain JSON or text/event-stream). Raises Absent for
    "Unknown tool", else Unavailable (its `detail` the server's error text when it gave one)."""
    message = None
    try:
        message = json.loads(reply)
    except ValueError:
        for line in reply.splitlines():
            if line.startswith("data:"):
                try:
                    candidate = json.loads(line[5:].strip())
                except ValueError:
                    continue
                if isinstance(candidate, dict) and ("result" in candidate or "error" in candidate):
                    message = candidate
    if not isinstance(message, dict):
        raise Unavailable("DevStride returned something that is not a JSON-RPC answer")
    if isinstance(message.get("error"), dict):
        raise answer_error(str(message["error"].get("message") or ""))
    result = message.get("result")
    content = result.get("content") if isinstance(result, dict) else None
    text = content[0].get("text") if isinstance(content, list) and content and isinstance(content[0], dict) else None
    if not isinstance(text, str):
        raise Unavailable("DevStride returned an answer with no content")
    if result.get("isError"):
        raise answer_error(text)
    try:
        data = json.loads(text)
    except ValueError:
        raise Unavailable("DevStride returned an answer that is not JSON")
    return data["data"] if isinstance(data, dict) and "data" in data else data


def answer_error(text):
    if "Unknown tool:" in (text or ""):
        return Absent(text)
    return Unavailable("DevStride returned an error", detail=text or "")


def _opener(test):
    """A URL opener that follows no redirect, and with the tests-only address uses no proxy."""
    import urllib.request

    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *args, **kwargs):
            return None

    return urllib.request.build_opener(*([NoRedirect()] + ([urllib.request.ProxyHandler({})] if test else [])))


def call_tool(name, arguments, creds, timeout=30, attempts=2):
    """POST one JSON-RPC tools/call to the hosted MCP address with the key's headers. Returns the
    answer's data. A network failure or an HTTP 5xx is tried again while attempts remain. Raises
    Refused (401, 403), Absent ("Unknown tool") or Unavailable; each carries the answer's `headers`
    when there was an answer."""
    headers = {"X-DevStride-Api-Key": creds["DEVSTRIDE_API_KEY"], "X-DevStride-Api-Secret": creds["DEVSTRIDE_API_SECRET"],
               "X-DevStride-Organization-Id": creds["DEVSTRIDE_ORG_ID"], "Content-Type": "application/json",
               "Accept": "application/json, text/event-stream"}
    if creds.get("DEVSTRIDE_ORG_SLUG"):
        headers["X-DevStride-Organization-Slug"] = creds["DEVSTRIDE_ORG_SLUG"]
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": arguments}}).encode()
    import http.client
    import urllib.error
    import urllib.request
    opener = _opener(creds.get("test"))
    reply, answer_headers = None, None
    for attempt in range(1, max(1, attempts) + 1):
        last = attempt >= max(1, attempts)
        try:
            request = urllib.request.Request(creds["base"] + "/mcp", data=body, headers=headers, method="POST")
            with opener.open(request, timeout=timeout) as response:
                reply, answer_headers = response.read().decode("utf-8", "replace"), response.headers
            break
        except urllib.error.HTTPError as error:
            if error.code in (401, 403):
                raise Refused(error.code)
            if error.code >= 500 and not last:
                continue
            raise Unavailable("DevStride answered HTTP %d" % error.code, code=error.code)
        except (urllib.error.URLError, OSError, http.client.HTTPException):
            if not last:
                continue
            raise Unavailable("DevStride could not be reached", unreachable=True)
        except ValueError:
            raise Unavailable("the DevStride address is not a valid URL")
    try:
        return unwrap(reply)
    except Problem as error:
        error.headers = answer_headers
        raise


def api_base(environ):
    """{"base", "test"}: where a call that carries no key yet goes, by the same address rule as a key:
    the tests-only address, else DEVSTRIDE_BASE_URL, else DevStride's own API. Raises BadAddress."""
    test = test_url(environ)
    if test:
        return {"base": test, "test": True}
    base = environ.get("DEVSTRIDE_BASE_URL") or DEFAULT_BASE
    if not BASE_URL_RULE.match(base):
        raise BadAddress("DEVSTRIDE_BASE_URL must be https://api.devstride.com (or an api-<stage>.devstride.com/.dev host)")
    return {"base": base, "test": False}


def app_base(base, environ):
    """The web app's address for an API address: the API host's first label with its `api` made
    `app` (https://api.devstride.com -> https://app.devstride.com, and a stage's api-<stage> host ->
    its app-<stage> host), the rule both names are built by. Under the tests-only address,
    DEVSTRIDE_PLUGIN_TEST_APP_URL when set, else the tests-only address itself. Raises BadAddress."""
    test = test_url(environ)
    if test:
        app = environ.get(TEST_APP_ENV) or test
        if not TEST_URL_RULE.match(app):
            raise BadAddress("%s must be http://127.0.0.1:<port>" % TEST_APP_ENV)
        return app
    if not BASE_URL_RULE.match(base or ""):
        raise BadAddress("not a DevStride API address")
    return "https://app" + base[len("https://api"):]


def call_api(method, path, body=None, creds=None, timeout=15, attempts=1, environ=None):
    """One call of a DevStride API route that is not a tool, the one way the plugin makes one. Built
    as call_tool builds its request: the same address rule, the tests-only address, redirects
    refused, every call bounded, a network failure or an HTTP 5xx tried again while attempts remain,
    and no secret in an error. The key travels as the API reads it, `Authorization: Basic` of the key
    and its secret; `creds` None is for the one public route, sent with no credential to the address
    `api_base` gives for `environ`. Returns the answer's `data`. Raises Refused (401, 403) or
    Unavailable (`detail` the server's own message when it gave one)."""
    import base64
    import http.client
    import urllib.error
    import urllib.request
    if method not in ("GET", "POST", "PUT", "DELETE") or not isinstance(path, str) or not API_PATH_RULE.match(path) or ".." in path:
        raise Unavailable("not a DevStride API route")
    target = creds if creds else api_base(os.environ if environ is None else environ)
    headers = {"Accept": "application/json"}
    if creds:
        pair = "%s:%s" % (creds["DEVSTRIDE_API_KEY"], creds["DEVSTRIDE_API_SECRET"])
        headers["Authorization"] = "Basic " + base64.b64encode(pair.encode("utf-8")).decode("ascii")
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    opener = _opener(target.get("test"))
    reply = None
    for attempt in range(1, max(1, attempts) + 1):
        last = attempt >= max(1, attempts)
        try:
            request = urllib.request.Request(target["base"] + path, data=data, headers=headers, method=method)
            with opener.open(request, timeout=timeout) as response:
                reply = response.read().decode("utf-8", "replace")
            break
        except urllib.error.HTTPError as error:
            if error.code in (401, 403):
                raise Refused(error.code)
            if error.code >= 500 and not last:
                continue
            raise Unavailable("DevStride answered HTTP %d" % error.code, detail=_message(error), code=error.code)
        except (urllib.error.URLError, OSError, http.client.HTTPException):
            if not last:
                continue
            raise Unavailable("DevStride could not be reached", unreachable=True)
        except ValueError:
            raise Unavailable("the DevStride address is not a valid URL")
    try:
        answer = json.loads(reply) if reply and reply.strip() else {}
    except ValueError:
        raise Unavailable("DevStride returned an answer that is not JSON")
    return answer["data"] if isinstance(answer, dict) and "data" in answer else answer


def _message(error):
    """The server's own one-line message from an HTTP error's body, or ""."""
    try:
        found = json.loads(error.read(65536).decode("utf-8", "replace"))
    except Exception:
        return ""
    text = found.get("message") if isinstance(found, dict) else None
    return scrub(text) if isinstance(text, str) else ""
