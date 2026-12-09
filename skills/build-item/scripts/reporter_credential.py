#!/usr/bin/env python3
"""This machine's own files: its id, the credential of each organization it is enrolled in, an
enrollment still waiting, and what each session's own DevStride connection said it is — standard
library only, no network, importable, no command line (skills/machine/scripts/machine.py is the
command; skills/setup/references/session-presence.md the contract).

A person enrolls a computer once per organization with /devstride:machine enroll: the presence hook
makes a 32-byte secret here, the person approves the link in their browser, and the machine collects
its key. The key's secret IS that secret: the link carries only its SHA-256, and the secret itself
goes nowhere but these files and DevStride's API host (the collect call and every report). The files, in the plugin's configuration folder ($XDG_CONFIG_HOME/devstride-plugin/,
else ~/.config/devstride-plugin/, or %APPDATA%\\devstride-plugin\\ on Windows):

  machine.json               {"machineUid"}: the id the computer made for itself, made once, never
                             changed (machine_uid).
  machines/<org id>.json     one per enrollment: apiKey, secret, organizationId, organizationSlug,
                             username (the person who approved it), machine (its name), machineId
                             (the record's id), ownerHasOtherOrganizations, and checkedAt once a
                             GET …/self refreshed it.
  machines/<org id>.json.refusing   when the gateway first and last refused that credential with no
                             reason (an unknown key and a passing outage look the same there); removed
                             at the next success or unenroll; the credential is set aside once it has
                             lasted 15 minutes.
  enroll.pending.json        the secret, start time and id of an enrollment still waiting; removed
                             when it ends.
  session-reporter.json      an older plugin's single reporting key: copied once into
                             machines/<its organization id>.json (marked by session-reporter.copied)
                             and left in place, because sessions that loaded an older plugin still
                             read it; removed at the machine's next enroll or unenroll.

Every file is owner-only (0600 in a 0700 folder; Windows guards it with the user profile's own access
list), written through a temporary file and replaced whole, and read only through
devstride_connection.owned_file, so a link, a file another user owns or one with group or other
permission bits is refused; on macOS and Linux so is a file in a folder that is a link, that another
user owns or that others may write to, and a folder that is a link or another user's is named even
when no file can be seen in it (private_folder closes a folder of the user's own to 0700 whenever group
or other users have any access to it). The release clearance provider never reads any of it: a machine
key is refused on every route but the presence report, the stop check and the machine's own record.

In the cache folder (${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/), also owner-only:
  session-org/<session>.json the organization and username a session's own whoami named.
  machine-notice.json        the line the next hook event shows the person (an enrollment's end).
"""
import hashlib
import json
import os
import re
import secrets
import stat
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import claim_record  # noqa: E402  the one machine naming every claim uses
import devstride_connection  # noqa: E402  the one safe way a file holding a key is opened
import portable  # noqa: E402  the calls that differ on Windows

LEGACY_NAME = "session-reporter.json"
LEGACY_COPIED = "session-reporter.copied"
MACHINE_FILE = "machine.json"
MACHINES = "machines"
PENDING_NAME = "enroll.pending.json"
NOTICE_NAME = "machine-notice.json"
FILE_LIMIT = 65536
MACHINE_MAX = 100
MACHINE_RULE = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?\Z")
SECRET_RULE = re.compile(r"^[0-9a-f]{64}\Z")
UID_RULE = re.compile(r"^[A-Za-z0-9_-]{16,64}\Z")
ORG_RULE = re.compile(r"^[A-Za-z0-9_-]{1,64}\Z")
SESSION_RULE = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}\Z")
VALUE_RULE = re.compile(r"^[^\x00-\x1f\x7f]{1,200}\Z")
FIELDS = ("apiKey", "secret", "organizationId", "organizationSlug", "username", "machine")
ENROLL_SECONDS = 600     # an enrollment waits ten minutes for its approval, as the server's does
CHECK_EVERY = 86400      # ownerHasOtherOrganizations is refreshed once a day
REFUSAL_GRACE = 900      # the gateway keeps an answer five minutes; refused this long, the key is gone
REFUSAL_GAP = 4500       # a quiet gap longer than a repository's longest report interval starts again


class Refused(Exception):
    """A refusal: `str(error)` is one value-free line."""


def folder(environ=None):
    environ = os.environ if environ is None else environ
    if portable.IS_WINDOWS and environ.get("APPDATA"):
        return os.path.join(environ["APPDATA"], "devstride-plugin")
    base = environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "devstride-plugin")


def cache_folder(environ=None):
    environ = os.environ if environ is None else environ
    return os.path.join(environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache"), "devstride-plugin")


def machines_folder(environ=None):
    return os.path.join(folder(environ), MACHINES)


def credential_path(organization_id, environ=None):
    if not isinstance(organization_id, str) or not ORG_RULE.match(organization_id):
        raise Refused("an organization id this plugin cannot keep a file for")
    return os.path.join(machines_folder(environ), organization_id + ".json")


def legacy_path(environ=None):
    return os.path.join(folder(environ), LEGACY_NAME)


def pending_path(environ=None):
    return os.path.join(folder(environ), PENDING_NAME)


def fingerprint(secret):
    """The lowercase hex SHA-256 of the secret exactly as it is sent in the request header."""
    return hashlib.sha256(secret.encode("utf-8")).hexdigest()


def check_code(digest):
    """The six characters shown in the terminal and on the approval page."""
    return digest[:6].upper()


def machine(environ=None):
    """The machine's name as claims spell it, cut to the length this plugin sends."""
    return re.sub(r"-+$", "", claim_record.machine_name(environ)[:MACHINE_MAX])


def private_folder(where):
    """A folder of the plugin's, made owner-only: one the user owns that group or other users have any
    access to (a umask of 002 or 022, a hand-made folder) is closed to 0700 before anything is
    written in it, so no other user can replace a credential or list the folder. Windows has no mode
    bits: the user profile's own access list guards it there."""
    os.makedirs(where, mode=0o700, exist_ok=True)
    info = os.lstat(where)
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != portable.uid():
        raise Refused("the plugin's folder %s is not a folder you own" % where)
    if not portable.IS_WINDOWS and info.st_mode & 0o077:
        os.chmod(where, 0o700)
    return where


def foreign_folder(where):
    """Why the folder itself cannot be trusted, else None: on macOS and Linux a folder that is a link,
    or one another user owns (which may not even let the user see whether a credential is in it, so it
    must never read as having none). Never on Windows, nor for a folder that is not there."""
    if portable.IS_WINDOWS:
        return None
    try:
        info = os.lstat(where)
    except OSError:
        return None
    if stat.S_ISLNK(info.st_mode):
        return "folder is a link"
    if info.st_uid != portable.uid():
        return "folder not yours"
    return None


def unsafe_folder(where):
    """Why a file in `where` cannot be trusted because of its folder, else None: on macOS and Linux a
    folder that is a link or another user's (foreign_folder), or one that group or other users may
    write to, lets someone else replace the file. A folder others may only read is accepted: the file
    in it is owner-only, so they can see its name and nothing more. Never on Windows (no mode bits; the
    profile's access list guards it), nor for a folder that is not there."""
    why = foreign_folder(where)
    if why or portable.IS_WINDOWS:
        return why
    try:
        info = os.stat(where)
    except OSError:
        return None
    if info.st_mode & 0o022:
        return "folder open to others"
    return None


def folders_of(target):
    """The folders a file's safety rests on: its own, and for a credential under machines/ the
    plugin's folder above it as well."""
    where = os.path.dirname(target)
    return [where, os.path.dirname(where)] if os.path.basename(where) == MACHINES else [where]


def write_private(target, values):
    """Write `values` as JSON to `target`, owner-only, through a new temporary file replaced whole."""
    temporary = "%s.%s.tmp" % (target, secrets.token_hex(4))
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        os.write(fd, json.dumps(values, sort_keys=True).encode("utf-8"))
        os.fsync(fd)
    finally:
        os.close(fd)
    try:
        portable.replace(temporary, target)
    except OSError:
        os.unlink(temporary)
        raise


def load(target, kind):
    """The JSON object in an owner-only file, or None when there is no such file. Raises
    devstride_connection.UnsafeFile for a file that cannot be read safely, and for a folder that is a
    link or another user's, checked BEFORE the file: such a folder may hide the file, and a credential
    read as absent would tell the person to enroll a machine that is enrolled."""
    places = folders_of(target)
    for where in places:  # a folder's own reason names the folder
        why = foreign_folder(where)
        if why:
            raise devstride_connection.UnsafeFile(kind, where, why)
    raw = devstride_connection.owned_file(kind, target, FILE_LIMIT)
    if raw is None:
        return None
    for where in places:
        why = unsafe_folder(where)
        if why:
            raise devstride_connection.UnsafeFile(kind, where, why)
    try:
        values = json.loads(raw.decode("utf-8"))
    except ValueError:
        return None
    return values if isinstance(values, dict) else None


FOLDER_REASONS = ("folder is a link", "folder not yours", "folder open to others")


def fix_for(error):
    """The fix for a machine file that cannot be read safely (an UnsafeFile from here): a file or a
    folder too open is tightened; a link, or a file or folder another user owns, is removed (never
    changed through a link: for a linked folder, the link itself), then the machine enrolled again."""
    if error.reason == "mode too open":
        return "chmod 600 %s" % error.path
    if error.reason == "folder open to others":
        return "chmod 700 %s" % error.path
    return "remove %s, then type /devstride:machine enroll" % error.path


def remove(target):
    try:
        os.unlink(target)
        return True
    except OSError:
        return False


# ── the machine's own id ─────────────────────────────────────────────────────────────────────────

def machine_uid(environ=None, create=False):
    """The id this computer made for itself, or None when it has none yet. With `create`, one is made
    when missing (once: a second process making one at the same moment keeps the first one written).
    Raises devstride_connection.UnsafeFile, and with `create` Refused or OSError."""
    target = os.path.join(folder(environ), MACHINE_FILE)
    values = load(target, "machine")
    uid = values.get("machineUid") if isinstance(values, dict) else None
    if isinstance(uid, str) and UID_RULE.match(uid):
        return uid
    if not create:
        return None
    private_folder(folder(environ))
    made = secrets.token_urlsafe(24)  # 32 characters of [A-Za-z0-9_-]
    temporary = "%s.%s.tmp" % (target, secrets.token_hex(4))
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        os.write(fd, json.dumps({"machineUid": made}).encode("utf-8"))
        os.fsync(fd)
    finally:
        os.close(fd)
    try:
        if values is None:
            try:
                os.link(temporary, target)  # never replaces one another process wrote first
            except FileExistsError:
                pass
        else:
            portable.replace(temporary, target)  # a file that names no usable id is replaced
            temporary = None
    finally:
        if temporary:
            remove(temporary)
    again = load(target, "machine")
    uid = again.get("machineUid") if isinstance(again, dict) else None
    if not (isinstance(uid, str) and UID_RULE.match(uid)):
        raise Refused("this machine's id could not be kept")
    return uid


# ── the enrollments ──────────────────────────────────────────────────────────────────────────────

def valid(values):
    """The enrollment in `values`, cleaned, or None when it is incomplete or malformed."""
    if not isinstance(values, dict) or not all(isinstance(values.get(n), str) and VALUE_RULE.match(values[n]) for n in FIELDS):
        return None
    if not SECRET_RULE.match(values["secret"]) or not ORG_RULE.match(values["organizationId"]):
        return None
    found = {name: values[name] for name in FIELDS}
    machine_id = values.get("machineId")
    found["machineId"] = machine_id if isinstance(machine_id, str) and VALUE_RULE.match(machine_id) and len(machine_id) <= 64 else None
    other = values.get("ownerHasOtherOrganizations")
    found["ownerHasOtherOrganizations"] = other if isinstance(other, bool) else None
    name = values.get("organizationName")
    found["organizationName"] = name if isinstance(name, str) and VALUE_RULE.match(name) else None
    checked = values.get("checkedAt")
    found["checkedAt"] = checked if isinstance(checked, (int, float)) and not isinstance(checked, bool) else 0
    return found


def copy_legacy(environ=None):
    """Copy an older plugin's single reporting key into machines/<its organization id>.json, once:
    the marker beside it says it was, so a copy set aside later is not copied again. The original is
    left where it is for sessions that loaded an older plugin."""
    base = folder(environ)
    if os.path.lexists(os.path.join(base, LEGACY_COPIED)):
        return
    legacy = valid(load(legacy_path(environ), "reporter"))
    if not legacy:
        return
    target = credential_path(legacy["organizationId"], environ)
    private_folder(machines_folder(environ))
    if not os.path.lexists(target):
        write_private(target, dict((name, legacy[name]) for name in FIELDS))
    write_private(os.path.join(base, LEGACY_COPIED), {"copiedAt": int(time.time())})


def read_all(environ=None, strict=False):
    """Every enrollment this machine holds, ordered by organization slug. Raises
    devstride_connection.UnsafeFile for a file or folder that cannot be read safely. With `strict`,
    a folder that is there but cannot be listed raises OSError instead of reading as none: for a
    caller that acts on an organization being absent."""
    try:
        copy_legacy(environ)
    except (Refused, OSError, devstride_connection.Problem):
        pass  # an older key that cannot be copied safely is left; what is there is still read
    where = machines_folder(environ)
    for place in (folder(environ), where):
        why = foreign_folder(place)
        if why:
            raise devstride_connection.UnsafeFile("machine", place, why)
    try:
        names = sorted(os.listdir(where))
    except FileNotFoundError:
        return []
    except OSError:
        if strict:
            raise
        return []
    found = []
    for name in names:
        if not name.endswith(".json") or name.startswith(".") or not ORG_RULE.match(name[:-5]):
            continue
        values = valid(load(os.path.join(where, name), "machine"))
        if values and values["organizationId"] == name[:-5]:
            found.append(values)
    return sorted(found, key=lambda e: (e["organizationSlug"], e["organizationId"]))


def read(organization_id, environ=None):
    """The enrollment for one organization, or None. Raises devstride_connection.UnsafeFile."""
    for enrollment in read_all(environ):
        if enrollment["organizationId"] == organization_id:
            return enrollment
    return None


def write(values, environ=None):
    """Keep one enrollment (an `enrolled` answer with the machine's own secret), owner-only."""
    if not valid(values):
        raise Refused("the enrollment's answer is missing a field or holds a malformed one")
    private_folder(folder(environ))
    target = credential_path(values["organizationId"], environ)
    private_folder(machines_folder(environ))
    keep = dict((name, values[name]) for name in FIELDS)
    for name in ("machineId", "ownerHasOtherOrganizations", "organizationName", "checkedAt"):
        if values.get(name) is not None:
            keep[name] = values[name]
    write_private(target, keep)


def forget(organization_id, environ=None):
    """Remove one enrollment's credential, and any refusals noted for it; True when one was removed."""
    target = credential_path(organization_id, environ)
    remove(target + ".refusing")
    return remove(target)


def set_aside(organization_id, environ=None):
    """Move a refused credential out of the way (DevStride no longer takes it, or it was reported for
    another computer than its record's), so the machine reads as not enrolled there: the session-start
    line says so. Kept beside the original, owner-only, for a person to look at; True when one was
    moved."""
    try:
        target = credential_path(organization_id, environ)
        os.replace(target, target + ".refused")
        remove(target + ".refusing")
        return True
    except (OSError, Refused):
        return False


def refusal_lasted(organization_id, environ=None, now=None):
    """Note one bare refusal of this credential; True once such refusals have gone on for REFUSAL_GRACE
    with no gap longer than REFUSAL_GAP (a success clears them). The gateway refuses an unknown key and a passing database failure alike, and
    keeps that answer five minutes, so one refusal alone never sets a credential aside."""
    now = time.time() if now is None else now
    try:
        target = credential_path(organization_id, environ) + ".refusing"
    except Refused:
        return False
    try:
        values = load(target, "refusal") or {}
        first, last = float(values["first"]), float(values["last"])
    except (KeyError, TypeError, ValueError, devstride_connection.Problem):
        first = last = None
    if first is None or now - last > REFUSAL_GAP or now < first:
        first = now
    try:
        write_private(target, {"first": first, "last": now})
    except OSError:
        return False
    return now - first >= REFUSAL_GRACE


def refusal_cleared(organization_id, environ=None):
    """Forget the refusals noted for this credential (it was taken again)."""
    try:
        remove(credential_path(organization_id, environ) + ".refusing")
    except Refused:
        pass


def drop_legacy(environ=None):
    """Remove an older plugin's reporting key file, at the machine's next enroll or unenroll; copied
    first when it never was (an enrollment in another organization the first thing after an update),
    and kept when it cannot be."""
    try:
        copy_legacy(environ)
    except (Refused, OSError, devstride_connection.Problem):
        return
    remove(legacy_path(environ))


def refresh_due(enrollment, now=None):
    """Whether this enrollment's stored answer is a day old (or was never checked)."""
    return (now or time.time()) - (enrollment.get("checkedAt") or 0) >= CHECK_EVERY


# ── an enrollment still waiting ──────────────────────────────────────────────────────────────────

def read_pending(environ=None):
    """The waiting enrollment {secret, startedAt, id, machineUid, machine}, or None (none, malformed,
    or older than ten minutes). Raises devstride_connection.UnsafeFile."""
    values = load(pending_path(environ), "enrollment")
    if not isinstance(values, dict):
        return None
    secret, started, ident = values.get("secret"), values.get("startedAt"), values.get("id")
    uid, name = values.get("machineUid"), values.get("machine")
    if not (isinstance(secret, str) and SECRET_RULE.match(secret) and isinstance(started, (int, float))
            and not isinstance(started, bool) and isinstance(ident, str) and re.match(r"^[0-9a-f]{16}\Z", ident)
            and isinstance(uid, str) and UID_RULE.match(uid) and isinstance(name, str) and MACHINE_RULE.match(name)):
        return None
    if time.time() - started > ENROLL_SECONDS:
        return None
    return {"secret": secret, "startedAt": started, "id": ident, "machineUid": uid, "machine": name}


def start_pending(environ=None):
    """Begin an enrollment: the machine's id (made if it has none), a new 32-byte secret, kept in the
    pending file; returns {fingerprint, machineUid, machine, id, startedAt}. The secret never leaves
    this function's file."""
    name = machine(environ)
    if not MACHINE_RULE.match(name):
        raise Refused("this machine has no usable name: set DEVSTRIDE_MACHINE_NAME")
    uid = machine_uid(environ, create=True)
    secret = secrets.token_bytes(32).hex()
    pending = {"secret": secret, "startedAt": round(time.time(), 3), "id": secrets.token_hex(8), "machineUid": uid,
               "machine": name}
    write_private(os.path.join(private_folder(folder(environ)), PENDING_NAME), pending)
    return {"fingerprint": fingerprint(secret), "machineUid": uid, "machine": name, "id": pending["id"],
            "startedAt": pending["startedAt"]}


def end_pending(ident=None, environ=None):
    """Remove the waiting enrollment; with `ident`, only when it is still that one."""
    if ident is not None:
        try:
            current = read_pending(environ)
        except devstride_connection.Problem:
            return
        if not current or current["id"] != ident:
            return
    remove(pending_path(environ))


# ── what a session's own connection said, and the line for the person ────────────────────────────

def session_org_path(session, environ=None):
    return os.path.join(cache_folder(environ), "session-org", session + ".json")


def note_session_org(session, organization_id, slug, username, environ=None):
    """Keep what a session's own whoami named; False when it could not be kept."""
    if not (isinstance(session, str) and SESSION_RULE.match(session)):
        return False
    values = {"organizationId": organization_id, "organizationSlug": slug, "username": username, "at": int(time.time())}
    if not all(isinstance(values[n], str) and VALUE_RULE.match(values[n]) for n in ("organizationId", "organizationSlug", "username")):
        return False
    try:
        where = private_folder(os.path.join(private_folder(cache_folder(environ)), "session-org"))
        write_private(os.path.join(where, session + ".json"), values)
        return True
    except (OSError, Refused):
        return False


def session_org(session, environ=None):
    """{organizationId, organizationSlug, username} a session's own whoami named, or None."""
    if not (isinstance(session, str) and SESSION_RULE.match(session)):
        return None
    try:
        values = load(session_org_path(session, environ), "session")
    except devstride_connection.Problem:
        return None
    if not isinstance(values, dict) or not all(isinstance(values.get(n), str) and VALUE_RULE.match(values[n])
                                               for n in ("organizationId", "organizationSlug", "username")):
        return None
    return {n: values[n] for n in ("organizationId", "organizationSlug", "username")}


def forget_session_org(session, environ=None):
    """Remove what a session's whoami named, so the next one read is from a later call; False when
    it could not be removed."""
    if not (isinstance(session, str) and SESSION_RULE.match(session)):
        return False
    try:
        os.unlink(session_org_path(session, environ))
    except FileNotFoundError:
        pass
    except OSError:
        return False
    return True


def asked_path(session, environ=None):
    return os.path.join(cache_folder(environ), "session-org", session + ".asked")


def ask_once(session, environ=None):
    """Whether this is the first time this session is asked for its organization; marks it asked."""
    if not (isinstance(session, str) and SESSION_RULE.match(session)):
        return False
    try:
        where = private_folder(os.path.join(private_folder(cache_folder(environ)), "session-org"))
        fd = os.open(os.path.join(where, session + ".asked"), os.O_WRONLY | os.O_CREAT | os.O_EXCL | portable.flags("O_NOFOLLOW"), 0o600)
        os.close(fd)
        return True
    except (OSError, Refused):
        return False


def leave_notice(line, environ=None):
    """Keep one line for the next hook event to show the person (it replaces an older one)."""
    try:
        where = private_folder(cache_folder(environ))
        write_private(os.path.join(where, NOTICE_NAME), {"line": line, "at": int(time.time())})
    except (OSError, Refused):
        pass


def take_notice(environ=None):
    """The line kept for the person, removed as it is read; None when there is none."""
    target = os.path.join(cache_folder(environ), NOTICE_NAME)
    if not os.path.lexists(target):
        return None
    try:
        values = load(target, "notice")
    except devstride_connection.Problem:
        values = None
    remove(target)
    line = values.get("line") if isinstance(values, dict) else None
    return line if isinstance(line, str) and line.strip() and len(line) <= 1000 else None
