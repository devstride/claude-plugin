#!/usr/bin/env bash
# Session-start version check for the devstride plugin.
#
# Contract (the invariants file, section R, holds the reasons):
#   - NEVER blocks a session and NEVER exits non-zero. Every network command runs under a hard
#     deadline (macOS has no `timeout`); timed-out process groups are killed, and every failure records
#     itself and stays quiet. A hook that hangs or errors on every session start is worse than
#     no check.
#   - SILENT when current or unreachable. It speaks only when there is something for the user
#     to do, and once when it moves this machine's plugin to DevStride — the token-minimal choice;
#     doctor reports the last record either way. Two lines are said at every session start on
#     purpose: with no Python 3, what to install (every other hook is silent then), and on
#     Windows, which shell the model runs the plugin's commands with.
#   - Reads the RUNNING version from the loaded copy ($CLAUDE_PLUGIN_ROOT), never from disk, and
#     identifies that install by installPath, never by a guessed id. Repository opt-in may
#     auto-update only a project/local install bound to THIS repository. Shared user installs hand
#     off to `/devstride:update`; managed installs stay with their administrator.
#   - Config comes from the REPOSITORY ROOT's .claude/ds-config.json (`plugin` block), not the
#     launch directory: updateCheck (true), autoUpdate (false when the block is absent; setup
#     writes true for safe project/local updates), pin (null).
#   - Repository-configured AUTOMATIC updates run only at session start. A direct
#     `/devstride:update` is separate user authority and stops for reload after changing disk.
#     A successful command or matching version is not enough: the canonical tag and installed
#     payload must match before reload is allowed.
#   - It also keeps the repository's `.claude/statusline.sh` a current LAUNCHER: the small file
#     that runs the status line of whichever plugin version a session has loaded, so a release
#     changes nothing in the repository. A full COPY of the status line from before the launcher
#     (the `ds-statusline: managed v<x.y.z>` marker) is replaced by it once; a launcher
#     (`ds-statusline-launcher: managed v<n>`) only when this plugin ships a newer launcher.
#     Only a file still carrying one of those markers is ever replaced, and a repo without a
#     status line never gets one created here — that needs consent, which is setup's and
#     doctor's job. A COMMITTED file is never rewritten when the checkout's upstream (or
#     origin/<baseBranch>) already carries the new one — the checkout is only behind, so it says
#     "pull" — nor on a detached HEAD or a base/production/protected branch, where a dirty tree
#     blocks tooling and nobody commits. The previous file goes to
#     <git-common-dir>/devstride/statusline.bak, never into the work tree.
#   - Recipe for "newest release": skills/doctor/references/version-currency.md — TAGS not
#     GitHub Releases; accept only the exact `devstride--v<semver>` prefix; compare numerically.
#   - The newest release comes from where this machine's registration points: the public
#     repository's tags, or DevStride's catalog (skills/build-item/scripts/plugin_source.py decides,
#     one local read). While the registration is GitHub it reads DevStride's on/off answer (kept 30
#     minutes), and the newest release comes from DevStride's catalog while that says on. Only then
#     is the registration moved, whatever the install's scope and whether or not the repository
#     turned on automatic updates (updateCheck false, or the variable below, stops it like any check):
#     `claude plugin marketplace add` from DevStride's address, its declaration kept in the person's
#     own Claude Code settings when they declare the catalog or the install is machine-wide, else in
#     the checkout's personal .claude/settings.local.json (`--scope local`, ignored through the
#     clone's own exclude file), with Claude Code's own updates for the catalog turned on. A move is
#     said once; one a yes would finish is asked at every start; one only the person or an
#     administrator can fix is said weekly, with the fix.
# DEVSTRIDE_PLUGIN_UPDATE_CHECK=0 disables only the plugin check; status-line refresh remains an
# independent repository opt-in.

HOOK_DIR=$(cd "$(dirname "$0")" && pwd)
# The Python 3 to run (on Windows not always `python3`). With none, every other hook of this plugin
# ends quietly, so this is the one place that says so: one line, at every session start.
if ! . "$HOOK_DIR/python.sh"; then
  echo "devstride plugin: Python 3 was not found on this computer, so in this session the plugin's live status on the Agent Fleet, a stop placed there and the merge guard are all off, and its skills cannot run their scripts. Tell the person now, in one sentence: install Python 3 (on Windows from python.org, not the Microsoft Store), then start Claude Code again."
  exit 0
fi
case "${OSTYPE:-}" in
  msys* | cygwin* | win32*)
    # Python on Windows ends each printed line with \r\n, and $(...) keeps the \r: drop it.
    python3() { ( set -o pipefail; command "$DEVSTRIDE_PY" "$@" | tr -d '\r' ); }
    # On Windows Claude often has two shells. Only Git Bash finds the plugin's python3 and reads
    # its skills' command lines as written, so the model is told at each session start which to use.
    echo "devstride plugin (Windows): run this plugin's skill commands (the python3, bash and sh lines its skills give) with the Bash tool, never with PowerShell, where python3 is not the plugin's Python."
    ;;
  *) python3() { command "$DEVSTRIDE_PY" "$@"; } ;;
esac
PORTABLE_DIR="$HOOK_DIR/../skills/build-item/scripts"

ROOT="${CLAUDE_PLUGIN_ROOT:-}"
[ -n "$ROOT" ] || exit 0
UPDATE_HELPER="$ROOT/skills/update/scripts/update-plugin.py"
LATEST_HELPER="$ROOT/skills/update/scripts/latest-version.sh"
STDIN_JSON=$(cat 2>/dev/null | head -c 4000)
CWD=$(printf '%s' "$STDIN_JSON" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("cwd",""))
except Exception: print("")' 2>/dev/null)
CWD="${CWD:-${CLAUDE_PROJECT_DIR:-$PWD}}"
# The repository root, so a session launched from packages/web still finds the repo's config.
REPO=$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null); REPO="${REPO:-$CWD}"

read -r CHECK AUTO SLAUTO FETCH PIN CONFIG_VALID SL_BASE SL_PROTECTED <<EOF
$(python3 -c 'import json,os,re,stat,sys
path=os.path.join(sys.argv[1],".claude","ds-config.json"); valid=True
if os.path.lexists(path):
  try:
    fd=os.open(path,os.O_RDONLY|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0)); info=os.fstat(fd)
    if not stat.S_ISREG(info.st_mode) or info.st_uid not in (getattr(os,"getuid",lambda:0)(),0) or info.st_nlink!=1 or info.st_size>1048576: raise ValueError()
    raw=b""
    while len(raw)<=1048576:
      chunk=os.read(fd,min(65536,1048577-len(raw)))
      if not chunk: break
      raw+=chunk
    os.close(fd)
    if len(raw)>1048576: raise ValueError()
    d=json.loads(raw)
  except Exception:
    try: os.close(fd)
    except Exception: pass
    d={}; valid=False
else: d={}
if not isinstance(d,dict): d={}; valid=False
p=d.get("plugin",{}); s=d.get("statusLine",{}); l=d.get("localEnvironment",{})
if not isinstance(p,dict): p={}; valid=False
if not isinstance(s,dict): s={}; valid=False
if l is None: l={}
if not isinstance(l,dict): l={}; valid=False
def flag(obj,key,default):
  global valid
  if key not in obj: return default
  if type(obj[key]) is not bool: valid=False; return False
  return obj[key]
pin=p.get("pin")
if pin is not None and (not isinstance(pin,str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",pin)):
  valid=False; pin=None
# Branch roles only steer the status-line refresh; a bad value is ignored, never "invalid config".
def name(v,glob=False):
  ok=isinstance(v,str) and ".." not in v and re.fullmatch(r"[A-Za-z0-9_*?\[][A-Za-z0-9._/*?\[\]-]{0,199}" if glob else r"[A-Za-z0-9_][A-Za-z0-9._/-]{0,199}",v)
  return v if ok else None
r=d.get("release") if isinstance(d.get("release"),dict) else {}
base=name(d.get("baseBranch")) or name(r.get("releaseSource")) or "develop"
held=[base,name(r.get("releaseSource")) or "develop",name(r.get("productionBranch")) or "master",name(d.get("hotfixBaseBranch")) or "master"]
pb=d.get("protectedBranches")
held+=[x for x in (name(v,True) for v in (pb if isinstance(pb,list) else [])) if x]
print("1" if flag(p,"updateCheck",True) else "0", "1" if flag(p,"autoUpdate",False) else "0",
      "1" if flag(s,"autoUpdate",True) else "0", "1" if flag(l,"fetchOnSessionStart",False) else "0",
      pin or "-", "1" if valid else "0", base, ",".join(dict.fromkeys(held)))' "$REPO" 2>/dev/null || echo "0 0 0 0 - 0 - -")
EOF
[ "$CONFIG_VALID" = "1" ] || { CHECK=1; AUTO=0; SLAUTO=0; FETCH=0; PIN="-"; }

newer() { python3 -c 'import sys
try: a,b=(tuple(map(int,v.split("."))) for v in sys.argv[1:]); raise SystemExit(0 if b>a else 1)
except Exception: raise SystemExit(1)' "$1" "$2"; } # newer A B: B > A

# --- the repository's status line -------------------------------------------
# `.claude/statusline.sh` is the LAUNCHER this plugin ships: it runs the status line of the plugin
# version each session has loaded, so nothing here changes per release. Two things still need a
# write, on the same session-start pass as the version check — a local file compare, no network:
# a full COPY of the status line, written before the launcher existed, moves to the launcher
# once; and a launcher moves to a newer launcher on the rare release that changes it. A launcher
# always outranks a copy, whatever the copy's version.
#
# Replaced ONLY while it still carries one of the two shipped markers; deleting that line is how
# an owner takes the file over for good. The previous file is kept as a backup so even a clobbered
# edit is recoverable, and this never CREATES a status line: a repo without one has not asked.
#
# A COMMITTED file is the repository's, so the work tree is left alone when (1) the upstream, or
# origin/<baseBranch> without one, already carries a marker at least the shipped one — the
# checkout is behind and a pull fixes it — or (2) HEAD is detached or on a base, production or
# protectedBranches branch: a dirty tree there blocks checkout tooling and nobody commits it. Local
# refs only: this never fetches. The backup lives in <git-common-dir>/devstride/, never the tree.
SL_RESULT="n/a"
SL_REPO="$REPO/.claude/statusline.sh"; SL_SHIPPED="$ROOT/skills/setup/references/statusline-launcher.sh"
if [ "$SLAUTO" = "1" ] && { [ -e "$SL_REPO" ] || [ -L "$SL_REPO" ]; } \
   && { [ -e "$SL_SHIPPED" ] || [ -L "$SL_SHIPPED" ]; }; then
  SL_RESULT=$(python3 - "$SL_REPO" "$SL_SHIPPED" "$REPO" "$SL_BASE" "$SL_PROTECTED" "$PORTABLE_DIR" <<'PY' 2>/dev/null || echo update-refused
import fnmatch, hashlib, os, re, secrets, stat, subprocess, sys
try:
    import fcntl
except ImportError:  # Windows
    fcntl = None

target, source, repo, base, protected = sys.argv[1:6]
limit = 1024 * 1024
RELATIVE = ".claude/statusline.sh"
GIT_ENV = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0", GIT_NO_LAZY_FETCH="1")
UID = os.geteuid() if hasattr(os, "geteuid") else 0   # Windows: every file reports owner 0
DIR_FD = os.open in os.supports_dir_fd                # Windows has no directory descriptors

def git(*args):
    # Local reads only, each bounded; any failure reads as "no answer".
    try:
        done = subprocess.run(["git", "-C", repo] + list(args), stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=GIT_ENV,
                              timeout=5)
        return done.returncode, done.stdout
    except Exception:
        return None, b""

def version(value):
    return tuple(map(int, value.split(".")))

def identity(value):
    return (value.st_dev, value.st_ino, value.st_mode, value.st_uid,
            value.st_size, value.st_mtime_ns, (getattr(value, "st_birthtime_ns", 0) if os.name == "nt" else value.st_ctime_ns), value.st_nlink)

def moved_identity(value):
    # A same-directory rename changes ctime on macOS. Everything else still identifies the
    # exact file we inspected, including its inode, contents-relevant metadata, and link count.
    return (value.st_dev, value.st_ino, value.st_mode, value.st_uid,
            value.st_size, value.st_mtime_ns, value.st_nlink)

def safe_parent(path, label):
    parent = os.path.dirname(path)
    before = os.lstat(parent)
    if stat.S_ISLNK(before.st_mode) or not stat.S_ISDIR(before.st_mode):
        raise ValueError(label + " parent is not a real directory")
    if before.st_uid != UID:
        raise ValueError(label + " parent has another owner")
    flags = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | getattr(os, "O_NOFOLLOW", 0)
    descriptor = os.open(parent, flags)
    if identity(before) != identity(os.fstat(descriptor)):
        os.close(descriptor); raise ValueError(label + " parent changed while opening")
    return descriptor

def safe_read(path, label):
    before = os.lstat(path)
    if stat.S_ISLNK(before.st_mode) or not stat.S_ISREG(before.st_mode):
        raise ValueError(label + " is not a regular non-symlink file")
    if before.st_uid != UID or before.st_nlink != 1:
        raise ValueError(label + " must be owner-owned with one hard link")
    if before.st_size > limit:
        raise ValueError(label + " is unexpectedly large")
    descriptor = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0))
    opened = os.fstat(descriptor)
    if identity(before) != identity(opened):
        os.close(descriptor); raise ValueError(label + " changed while opening")
    with os.fdopen(descriptor, "rb") as handle:
        data = handle.read(limit + 1); after = os.fstat(handle.fileno())
    if len(data) > limit or identity(opened) != identity(after):
        raise ValueError(label + " changed or exceeded its read limit")
    return data, before

def safe_read_at(directory_fd, name, label):
    before = os.stat(name, dir_fd=directory_fd, follow_symlinks=False)
    if stat.S_ISLNK(before.st_mode) or not stat.S_ISREG(before.st_mode):
        raise ValueError(label + " is not a regular non-symlink file")
    if before.st_uid != UID or before.st_nlink != 1 or before.st_size > limit:
        raise ValueError(label + " is unsafe or unexpectedly large")
    descriptor = os.open(name, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0), dir_fd=directory_fd)
    opened = os.fstat(descriptor)
    if identity(before) != identity(opened):
        os.close(descriptor); raise ValueError(label + " changed while opening")
    with os.fdopen(descriptor, "rb") as handle:
        data = handle.read(limit + 1); after = os.fstat(handle.fileno())
    if len(data) > limit or identity(opened) != identity(after):
        raise ValueError(label + " changed or exceeded its read limit")
    return data, after

def marker(data):
    """(rank, label) of a managed file, or None for one the owner has taken over. A launcher
    outranks every full copy: the copy's marker is the one older plugins wrote and still read,
    the launcher's is one they do not match, so they leave a launcher alone."""
    match = re.search(rb"^# ds-statusline-launcher: managed v([0-9]+(?:\.[0-9]+)*) .*$", data, re.M)
    if match:
        return (1,) + version(match.group(1).decode()), "launcher-" + match.group(1).decode()
    match = re.search(rb"^# ds-statusline: managed v([0-9]+(?:\.[0-9]+)*) .*$", data, re.M)
    if match:
        return (0,) + version(match.group(1).decode()), match.group(1).decode()
    return None

def temp_write(directory_fd, stem, data, mode):
    for _ in range(32):
        name = "." + stem + "." + secrets.token_hex(8)
        try:
            descriptor = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL |
                                 getattr(os, "O_NOFOLLOW", 0), mode, dir_fd=directory_fd)
            break
        except FileExistsError:
            continue
    else:
        raise OSError("could not allocate temporary status-line file")
    try:
        os.fchmod(descriptor, mode)
        with os.fdopen(descriptor, "wb") as handle:
            descriptor = -1; handle.write(data); handle.flush(); os.fsync(handle.fileno())
        return name
    finally:
        if descriptor >= 0: os.close(descriptor)

def link_no_replace(directory_fd, source_name, destination_name, destination_fd=None):
    # Unlike os.replace, link(2) fails when a last-second writer already owns the destination.
    os.link(source_name, destination_name, src_dir_fd=directory_fd,
            dst_dir_fd=directory_fd if destination_fd is None else destination_fd,
            follow_symlinks=False)

def backup_directory(common):
    # <git-common-dir>/devstride, created owner-only; never a symlink, never someone else's.
    parent = os.open(common, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
    try:
        if os.fstat(parent).st_uid != UID:
            raise ValueError("git directory has another owner")
        try:
            os.mkdir("devstride", 0o700, dir_fd=parent)
        except FileExistsError:
            pass
        before = os.stat("devstride", dir_fd=parent, follow_symlinks=False)
        if not stat.S_ISDIR(before.st_mode) or before.st_uid != UID:
            raise ValueError("backup directory is not a real owner-owned directory")
        descriptor = os.open("devstride", os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) |
                             getattr(os, "O_NOFOLLOW", 0), dir_fd=parent)
        if identity(before) != identity(os.fstat(descriptor)):
            os.close(descriptor); raise ValueError("backup directory changed while opening")
        return descriptor
    finally:
        os.close(parent)

def restore_no_replace(directory_fd, held_name, destination_name):
    try:
        link_no_replace(directory_fd, held_name, destination_name)
    except FileExistsError:
        return False
    os.unlink(held_name, dir_fd=directory_fd)
    return True

def move_into_hold(directory_fd, source_name, stem):
    held_name = temp_write(directory_fd, stem, b"", 0o600)
    try:
        os.replace(source_name, held_name, src_dir_fd=directory_fd, dst_dir_fd=directory_fd)
    except Exception:
        os.unlink(held_name, dir_fd=directory_fd)
        raise
    return held_name

def refresh_by_path(target, target_data, source_data, common):
    """The refresh where a directory cannot be opened (Windows), in the same order by path: the
    launcher staged beside the file, the inspected file copied to the backup, and the launcher
    moved in only while the file still holds what was inspected."""
    sys.dont_write_bytecode = True
    sys.path.insert(0, sys.argv[6])
    import portable  # its replace() retries while the status line itself has the file open
    folder = os.path.dirname(target)
    backup = target + ".bak"
    if common:
        backup_folder = os.path.join(common, "devstride")
        try:
            os.mkdir(backup_folder, 0o700)
        except FileExistsError:
            pass
        info = os.lstat(backup_folder)
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != UID:
            raise ValueError("backup directory is not a real owner-owned directory")
        backup = os.path.join(backup_folder, "statusline.bak")

    def stage(directory, stem, data):
        for _ in range(32):
            path = os.path.join(directory, "." + stem + "." + secrets.token_hex(8))
            try:
                descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0), 0o700)
                break
            except FileExistsError:
                continue
        else:
            raise OSError("could not allocate temporary status-line file")
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(data); handle.flush(); os.fsync(handle.fileno())
        return path

    staged = held = ""
    try:
        staged = stage(folder, os.path.basename(target), source_data)
        held = stage(os.path.dirname(backup), os.path.basename(backup), target_data)
        if safe_read(target, "repository status line")[0] != target_data:
            raise ValueError("repository status line changed before refresh")
        portable.replace(held, backup); held = ""
        portable.replace(staged, target); staged = ""
    finally:
        for path in (staged, held):
            if path:
                try: os.unlink(path)
                except OSError: pass

def decide(have, want):
    """(skip-result, git-common-dir, feature-branch) for a file behind the shipped launcher."""
    code, out = git("rev-parse", "--is-inside-work-tree")
    if code != 0 or out.strip() != b"true":
        return None, None, False          # not a repository: the backup stays beside the file
    code, out = git("symbolic-ref", "-q", "--short", "HEAD")
    branch = out.decode("utf-8", "replace").strip() if code == 0 else ""
    patterns = [value for value in protected.split(",") if value and value != "-"]
    held = not branch or any(fnmatch.fnmatchcase(branch, value) for value in patterns)
    if git("ls-files", "--error-unmatch", "--", RELATIVE)[0] == 0:
        refs = []
        if branch:
            code, out = git("rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}")
            upstream = out.decode("utf-8", "replace").strip() if code == 0 else ""
            if upstream and not upstream.startswith("-"):
                refs.append((upstream, upstream))
        if not refs and base and base != "-":
            refs.append(("refs/remotes/origin/" + base, "origin/" + base))
        for ref, label in refs:
            code, out = git("cat-file", "blob", ref + ":" + RELATIVE)
            there = marker(out[:limit]) if code == 0 else None
            if there and there[0] >= want[0]:
                return "on-upstream:%s:%s:%s" % (have[1], there[1], label), None, False
        if held:
            return "held:%s:%s" % (have[1], want[1]), None, False
    code, out = git("rev-parse", "--git-common-dir")
    common = out.decode("utf-8", "replace").strip() if code == 0 else ""
    if not common:
        raise ValueError("git directory not found")
    feature = not held and git("check-ignore", "-q", "--", RELATIVE)[0] == 1
    return None, os.path.join(repo, common), feature

try:
    target_data, target_stat = safe_read(target, "repository status line")
    source_data, source_stat = safe_read(source, "shipped status-line launcher")
    have, want = marker(target_data), marker(source_data)
    if not have:
        print("owner-managed")
    elif not want or want[0] <= have[0]:
        print("current")
    else:
        skipped, common, feature = decide(have, want)
        if skipped:
            print(skipped); raise SystemExit(0)
        if not DIR_FD:
            refresh_by_path(target, target_data, source_data, common)
            print("updated:" + have[1] + ":" + want[1] + (":commit" if feature else ":git" if common else ""))
            raise SystemExit(0)
        parent_fd = safe_parent(target, "repository status line")
        fcntl.flock(parent_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        target_name = os.path.basename(target)
        backup_fd = parent_fd; backup = target_name + ".bak"
        if common:
            try:
                backup_fd = backup_directory(common)
            except Exception:
                os.close(parent_fd); raise
            backup = "statusline.bak"
        backup_hold = target_hold = target_temp = ""
        backup_hold_expected = target_hold_expected = backup_committed = False
        try:
            bound_data, bound_stat = safe_read_at(
                parent_fd, target_name, "repository status line"
            )
            if bound_data != target_data or identity(bound_stat) != identity(target_stat):
                raise ValueError("repository status line changed before refresh")

            backup_data = backup_stat = None
            try:
                backup_data, backup_stat = safe_read_at(backup_fd, backup, "status-line backup")
            except FileNotFoundError:
                pass

            target_temp = temp_write(
                parent_fd, target_name, source_data,
                stat.S_IMODE(source_stat.st_mode) | 0o111
            )

            # Move a prior backup aside without destroying it. If its path changed after our
            # inspection, the moved file fails the identity check and is restored without
            # overwriting whatever another writer put there.
            if backup_stat is not None:
                backup_hold = move_into_hold(backup_fd, backup, backup + ".hold")
                moved_data, moved_stat = safe_read_at(backup_fd, backup_hold, "status-line backup")
                if moved_data != backup_data or moved_identity(moved_stat) != moved_identity(backup_stat):
                    if restore_no_replace(backup_fd, backup_hold, backup):
                        backup_hold = ""
                    raise ValueError("status-line backup changed before refresh")
                backup_hold_expected = True

            # First take the exact inspected target out of the destination path. From here on,
            # no-overwrite links mean a writer that lands in either final gap always wins.
            target_hold = move_into_hold(parent_fd, target_name, target_name + ".hold")
            held_data, held_stat = safe_read_at(parent_fd, target_hold, "repository status line")
            if held_data != target_data or moved_identity(held_stat) != moved_identity(target_stat):
                if restore_no_replace(parent_fd, target_hold, target_name):
                    target_hold = ""
                raise ValueError("repository status line changed while preparing refresh")
            target_hold_expected = True

            link_no_replace(parent_fd, target_hold, backup, backup_fd)
            backup_committed = True
            os.fsync(backup_fd)
            link_no_replace(parent_fd, target_temp, target_name)
            os.unlink(target_temp, dir_fd=parent_fd)
            target_temp = ""
            committed_data, committed_stat = safe_read_at(
                parent_fd, target_name, "refreshed repository status line"
            )
            if committed_data != source_data or not committed_stat.st_mode & 0o111:
                raise ValueError("repository status line changed while committing refresh")
            os.unlink(target_hold, dir_fd=parent_fd)
            target_hold = ""
            if backup_hold:
                os.unlink(backup_hold, dir_fd=backup_fd)
                backup_hold = ""
            os.fsync(parent_fd)
            if backup_fd != parent_fd: os.fsync(backup_fd)
        except Exception:
            if target_hold:
                if target_hold_expected and backup_committed:
                    os.unlink(target_hold, dir_fd=parent_fd)
                    target_hold = ""
                elif restore_no_replace(parent_fd, target_hold, target_name):
                    target_hold = ""
                elif target_hold_expected:
                    try:
                        link_no_replace(parent_fd, target_hold, backup, backup_fd)
                        os.unlink(target_hold, dir_fd=parent_fd)
                        target_hold = ""
                    except FileExistsError:
                        pass
            if backup_hold:
                if restore_no_replace(backup_fd, backup_hold, backup):
                    backup_hold = ""
                elif backup_hold_expected:
                    # Another writer now owns the backup; the superseded plugin backup can retire.
                    os.unlink(backup_hold, dir_fd=backup_fd)
                    backup_hold = ""
            os.fsync(parent_fd)
            if backup_fd != parent_fd: os.fsync(backup_fd)
            raise
        finally:
            for temporary in (target_temp,):
                if temporary:
                    try: os.unlink(temporary, dir_fd=parent_fd)
                    except FileNotFoundError: pass
            if backup_fd != parent_fd: os.close(backup_fd)
            os.close(parent_fd)
        print("updated:" + have[1] + ":" + want[1] + (":commit" if feature else ":git" if common else ""))
except SystemExit:
    raise
except Exception:
    print("update-refused")
PY
)
  # A label is a full copy's version ("3.48.0") or a launcher's ("launcher-1").
  SL_HAVE=$(printf '%s' "$SL_RESULT" | cut -d: -f2); SL_WANT=$(printf '%s' "$SL_RESULT" | cut -d: -f3)
  case "$SL_HAVE" in
    launcher-*) SL_DID="launcher updated ${SL_HAVE#launcher-} → ${SL_WANT#launcher-}" ;;
    *) SL_DID="the v$SL_HAVE copy is now a launcher that runs the status line of the plugin version each session has loaded, so plugin releases no longer change it" ;;
  esac
  case "$SL_RESULT" in
    updated:*:commit|updated:*:git)
      SL_NEXT=""; case "$SL_RESULT" in *:commit) SL_NEXT=" Commit it so every clone gets it." ;; esac
      SL_GITDIR=$(cd "$REPO" 2>/dev/null && cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd)
      SL_RESULT="updated:$SL_HAVE:$SL_WANT"
      echo "devstride status line: $SL_DID (.claude/statusline.sh; previous file kept as ${SL_GITDIR:-the git directory}/devstride/statusline.bak). Live now — no restart needed.$SL_NEXT"
      ;;
    updated:*)
      echo "devstride status line: $SL_DID (.claude/statusline.sh; previous kept as .bak). Live now — no restart needed."
      ;;
    on-upstream:*)
      echo "devstride status line: the launcher (v${SL_WANT#launcher-}) is already on $(printf '%s' "$SL_RESULT" | cut -d: -f4-); pull to get it."
      ;;
  esac
fi

# --- the repository's opt-in session-start fetch ---------------------------
# `localEnvironment.fetchOnSessionStart: true` narrows the stale-checkout window: a bounded
# `git fetch --prune origin`, then ONE line only when the current branch is behind its upstream.
# Same contract as everything above — never blocks, never exits non-zero, silent on failure and
# on "nothing to say". The deadline is a hard kill of the fetch's own process group (macOS has no
# `timeout`), terminal prompts are disabled so a credential helper cannot hang it, and it runs
# even when the plugin check is disabled — a fetch is a repository decision, not a plugin one.
if [ "$FETCH" = "1" ] && git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  FETCH_RESULT=$(python3 - "$REPO" "${DEVSTRIDE_SESSION_FETCH_TIMEOUT:-10}" "$PORTABLE_DIR" <<'PYFETCH' 2>/dev/null || echo fetch-failed
import os, subprocess, sys
repo, deadline = sys.argv[1], float(sys.argv[2])
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[3])
import portable
env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="/bin/false")
env.setdefault("GIT_SSH_COMMAND", "ssh -o BatchMode=yes")
def run(argv, timeout):
    process = subprocess.Popen(argv, cwd=repo, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, env=env, **portable.group())
    try:
        out, _ = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        portable.kill_tree(process)
        try: process.wait(timeout=2)
        except Exception: pass
        return None
    return process.returncode, out.decode("utf-8", "replace")
result = run(["git", "fetch", "--prune", "--quiet", "origin"], deadline)
if result is None or result[0] != 0:
    print("fetch-failed"); raise SystemExit(0)
result = run(["git", "rev-list", "--left-right", "--count", "HEAD...@{upstream}"], 5)
if result is None or result[0] != 0:
    print("fetched-no-upstream"); raise SystemExit(0)
parts = result[1].split()
behind = int(parts[1]) if len(parts) == 2 and parts[1].isdigit() else 0
print("behind %d" % behind if behind > 0 else "fetched-current")
PYFETCH
)
  case "$FETCH_RESULT" in
    behind\ *) echo "devstride: fetched origin — this branch is ${FETCH_RESULT#behind } commit(s) behind its upstream; pull before reasoning from the checkout." ;;
  esac
fi

# Plugin checks and the status-line launcher's upkeep have separate opt-outs. In particular, a
# repo that pins or disables plugin updates still has its managed status line moved to the launcher.
[ "${DEVSTRIDE_PLUGIN_UPDATE_CHECK:-1}" = "0" ] && exit 0
[ "$CHECK" = "0" ] && [ "$CONFIG_VALID" = "1" ] && exit 0

read -r RUNNING RUNTIME_VALID <<EOF
$(python3 -c 'import json,os,re,stat,sys
path=os.path.join(os.path.realpath(sys.argv[1]),".claude-plugin","plugin.json")
try:
  fd=os.open(path,os.O_RDONLY|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0)); info=os.fstat(fd)
  if not stat.S_ISREG(info.st_mode) or info.st_uid not in (getattr(os,"getuid",lambda:0)(),0) or info.st_nlink!=1 or info.st_size>1048576: raise ValueError()
  data=os.read(fd,1048577); os.close(fd); manifest=json.loads(data); version=manifest.get("version")
  if manifest.get("name")!="devstride" or not isinstance(version,str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",version): raise ValueError()
  print(version,"1")
except Exception:
  try: os.close(fd)
  except Exception: pass
  print("unknown","0")' "$ROOT" 2>/dev/null || echo "unknown 0")
EOF

CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}"
CACHE_DIR=$(python3 - "$CACHE_ROOT" <<'PY' 2>/dev/null
import os,stat,sys
root=os.path.realpath(sys.argv[1]); os.makedirs(root,mode=0o700,exist_ok=True)
root_info=os.lstat(root); uid=getattr(os,"getuid",lambda:0)()
if not stat.S_ISDIR(root_info.st_mode) or root_info.st_uid not in (uid,0): raise SystemExit(1)
if os.open not in os.supports_dir_fd:  # Windows: no directory descriptors, so by path
  path=os.path.join(root,"devstride-plugin")
  try: os.mkdir(path,0o700)
  except FileExistsError: pass
  info=os.lstat(path)
  if not stat.S_ISDIR(info.st_mode) or info.st_uid!=uid: raise SystemExit(1)
  print(path); raise SystemExit(0)
root_fd=os.open(root,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
try:
  try: os.mkdir("devstride-plugin",0o700,dir_fd=root_fd)
  except FileExistsError: pass
  info=os.stat("devstride-plugin",dir_fd=root_fd,follow_symlinks=False)
  if not stat.S_ISDIR(info.st_mode) or info.st_uid!=os.getuid(): raise SystemExit(1)
  os.chmod("devstride-plugin",0o700,dir_fd=root_fd,follow_symlinks=False)
  print(os.path.join(root,"devstride-plugin"))
finally: os.close(root_fd)
PY
)
NEWEST_CACHE="${CACHE_DIR:+$CACHE_DIR/newest.json}"          # shared: newest tag is not per-repo
KEY=$(printf '%s' "$REPO" | python3 -c 'import hashlib,sys; print(hashlib.sha1(sys.stdin.read().encode()).hexdigest()[:12])')
RECORD="${CACHE_DIR:+$CACHE_DIR/repo-$KEY.json}"              # per-repo: mode and result are
NOW=$(date +%s); TTL=21600                                    # 6h — a release is rare; a session start is not

state_write() { # atomic, owner-only, no symlink/hardlink following; races refuse instead of clobber
  [ -n "$1" ] || return 1
  python3 - "$1" "$2" <<'PY' 2>/dev/null
import json,os,secrets,stat,sys
path,payload=sys.argv[1],json.loads(sys.argv[2]); parent=os.path.realpath(os.path.dirname(path)); name=os.path.basename(path)
data=(json.dumps(payload,separators=(",",":"),sort_keys=True)+"\n").encode()
# Windows has no directory descriptors: there every name is joined to its directory instead.
AT=os.open in os.supports_dir_fd; directory=os.open(parent,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW) if AT else None
at=lambda n: (n,{"dir_fd":directory}) if AT else (os.path.join(parent,n),{})
temporary=".%s.%s.tmp"%(name,secrets.token_hex(8)); fd=None; original=None; uid=getattr(os,"getuid",lambda:0)()
try:
  try:
    original=os.stat(at(name)[0],follow_symlinks=False,**at(name)[1])
    if not stat.S_ISREG(original.st_mode) or original.st_uid!=uid or original.st_nlink!=1: raise ValueError()
  except FileNotFoundError: pass
  fd=os.open(at(temporary)[0],os.O_WRONLY|os.O_CREAT|os.O_EXCL|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0),0o600,**at(temporary)[1])
  os.write(fd,data); os.fsync(fd); os.close(fd); fd=None
  try: current=os.stat(at(name)[0],follow_symlinks=False,**at(name)[1])
  except FileNotFoundError: current=None
  identity=lambda s: None if s is None else (s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns,(getattr(s, "st_birthtime_ns", 0) if os.name == "nt" else s.st_ctime_ns),s.st_mode,s.st_uid,s.st_nlink)
  if identity(current)!=identity(original): raise ValueError()
  if AT: os.replace(temporary,name,src_dir_fd=directory,dst_dir_fd=directory); temporary=""; os.fsync(directory)
  else: os.replace(at(temporary)[0],at(name)[0]); temporary=""
finally:
  if fd is not None: os.close(fd)
  if temporary:
    try: os.unlink(at(temporary)[0],**at(temporary)[1])
    except FileNotFoundError: pass
  if AT: os.close(directory)
PY
}

if [ "$CONFIG_VALID" != "1" ]; then
  INVALID_PAYLOAD=$(python3 -c 'import json,sys,time
print(json.dumps({"checkedAt":int(time.time()),"repo":sys.argv[1],"running":sys.argv[2],"newest":None,
 "source":"cache","mode":"invalid","result":"invalid-config","install":None,
 "notifiedFor":"","statusLine":sys.argv[3]}))' "$REPO" "$RUNNING" "${SL_RESULT:-n/a}")
  state_write "$RECORD" "$INVALID_PAYLOAD" || true
  exit 0
fi
if [ "$RUNTIME_VALID" != "1" ]; then
  RUNTIME_PAYLOAD=$(python3 -c 'import json,sys,time
print(json.dumps({"checkedAt":int(time.time()),"repo":sys.argv[1],"running":None,"newest":None,
 "source":"cache","mode":"invalid","result":"invalid-runtime","install":None,
 "notifiedFor":"","statusLine":sys.argv[2]}))' "$REPO" "${SL_RESULT:-n/a}")
  state_write "$RECORD" "$RUNTIME_PAYLOAD" || true
  exit 0
fi

# --- where this machine's plugin comes from, and the move to DevStride ------------------------
# One local read (skills/build-item/scripts/plugin_source.py) says whether the registration is the
# GitHub source, a DevStride catalog, something else, or missing. Only on GitHub is DevStride's
# on/off answer read: one GET on the move target's own host, three seconds at most, nothing that
# identifies the machine, kept for 30 minutes in source-move.json. Only when it answers `on` is the
# updater asked to move the registration (the slow calls to Claude Code), judged exactly as a
# person's own /devstride:update would be. What it says is kept in the record's sourceMove.
SOURCE_HELPER="$ROOT/skills/build-item/scripts/plugin_source.py"
PLUGIN_SOURCE=$(python3 "$SOURCE_HELPER" classify --root "$ROOT" 2>/dev/null | tr -d '\r')
case "$PLUGIN_SOURCE" in github|devstride|other|missing) ;; *) PLUGIN_SOURCE="missing" ;; esac
SOURCE_MOVE_JSON=$(python3 - "$RECORD" <<'PY' 2>/dev/null
import json,os,stat,sys
try:
  fd=os.open(sys.argv[1],os.O_RDONLY|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0)); info=os.fstat(fd)
  if not stat.S_ISREG(info.st_mode) or info.st_uid!=getattr(os,"getuid",lambda:0)() or info.st_nlink!=1 or info.st_size>16384: raise ValueError()
  data=os.read(fd,16385); os.close(fd); value=json.loads(data).get("sourceMove")
  print(json.dumps(value if isinstance(value,dict) else {}))
except Exception:
  print("{}")
PY
)
EMPTY_JSON='{}'
SOURCE_MOVE_JSON="${SOURCE_MOVE_JSON:-$EMPTY_JSON}"
if [ "$PLUGIN_SOURCE" = "github" ]; then
  SWITCH_CACHE="${CACHE_DIR:+$CACHE_DIR/source-move.json}"
  SWITCH_TARGET=$(python3 "$SOURCE_HELPER" target 2>/dev/null | tr -d '\r')
  SWITCH=$(python3 - "$SWITCH_CACHE" "$SWITCH_TARGET" "$NOW" <<'PY' 2>/dev/null
import json,os,stat,sys
try:
  target=json.loads(sys.argv[2]).get("switch"); fd=os.open(sys.argv[1],os.O_RDONLY|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0)); info=os.fstat(fd)
  if not stat.S_ISREG(info.st_mode) or info.st_uid!=getattr(os,"getuid",lambda:0)() or info.st_nlink!=1 or info.st_size>4096: raise ValueError()
  value=json.loads(os.read(fd,4097)); os.close(fd); at=value.get("readAt")
  if value.get("switch")==target and value.get("move") in ("on","off") and type(at) is int and 0<=int(sys.argv[3])-at<1800: print(value["move"])
except Exception: pass
PY
)
  if [ -z "$SWITCH" ]; then
    SWITCH=$(python3 "$SOURCE_HELPER" switch --timeout 3 2>/dev/null | tr -d '\r')
    [ "$SWITCH" = "on" ] || SWITCH="off"
    SWITCH_PAYLOAD=$(python3 -c 'import json,sys,time; t=json.loads(sys.argv[1]).get("switch"); print(json.dumps({"switch":t,"move":sys.argv[2],"readAt":int(time.time())}))' "$SWITCH_TARGET" "$SWITCH" 2>/dev/null)
    [ -n "$SWITCH_PAYLOAD" ] && state_write "$SWITCH_CACHE" "$SWITCH_PAYLOAD"
  fi
  # A move that did not finish (held for a reason, or failed) is tried again only after 30 minutes,
  # so the slow calls to Claude Code do not run at every start; what it said is still said below.
  RECENT=$(python3 -c 'import json,sys
try:
  d=json.loads(sys.argv[1]); at=d.get("at")
  print("1" if d.get("result") not in (None,"moved","already") and type(at) is int and 0<=int(sys.argv[2])-at<1800 else "0")
except Exception: print("0")' "$SOURCE_MOVE_JSON" "$NOW" 2>/dev/null)
  MOVE="-"
  if [ "$SWITCH" = "on" ] && [ "$RECENT" != "1" ]; then
    MOVE=$(python3 "$UPDATE_HELPER" move-source --by session --switch on --root "$ROOT" --repo "$REPO" \
      --total-timeout 60 2>/dev/null)
  fi
  if [ "$SWITCH" = "on" ]; then
    # What the person hears (the updater words each outcome, skills/update/scripts/update-plugin.py
    # move_notice): a move that happened once (`told`); one a yes would finish at every session start
    # (`ask`); one only the person or their administrator can fix once a week (`fix`). The line is also
    # left `pending` for the first prompt (hooks/session-runtime.py), which asks or tells the person.
    SOURCE_MOVE_OUT=$(python3 - "$MOVE" "$SOURCE_MOVE_JSON" "$NOW" <<'PY' 2>/dev/null
import json,sys
raw,now=sys.argv[1],int(sys.argv[3]); WEEK=604800
try: prev=json.loads(sys.argv[2]) if sys.argv[2] else {}
except Exception: prev={}
prev=prev if isinstance(prev,dict) else {}
if raw=="-":   # not tried this start: what was last found still stands
  record=dict(prev)
else:
  try: d=json.loads(raw)
  except Exception: d={}
  d=d if isinstance(d,dict) else {}
  result=d.get("result") or "failed"; notice=d.get("notice")
  if result not in ("already","switch-off") and not isinstance(notice,dict):
    notice={"kind":"ask","key":"ask:no-answer","line":"devstride plugin: this machine still gets the devstride plugin from GitHub, and moving it to DevStride did not finish at this session start: the move gave no answer. Nothing was left half-done."}
  record={"result":result,"reason":d.get("reason") or (None if d.get("result") else d.get("code")),
          "notice":notice if isinstance(notice,dict) else None,"at":now}
notice=record.get("notice") if isinstance(record.get("notice"),dict) else {}
kind,key,line=notice.get("kind"),notice.get("key") or "",notice.get("line") or ""
notified=prev.get("notifiedFor") if isinstance(prev.get("notifiedFor"),str) else ""
said_at=prev.get("notifiedAt") if type(prev.get("notifiedAt")) is int else None
if not line or len(line)>2048 or kind not in ("told","ask","fix"): say=False
elif kind=="ask": say=True
elif kind=="fix": say=key!=notified or said_at is None or not 0<=now-said_at<WEEK
else: say=key!=notified
record["kind"]=kind if kind in ("told","ask","fix") else None
record["notifiedFor"]=key if say else notified
record["notifiedAt"]=now if say else said_at
record["pending"]=line if say else (prev.get("pending") if key and key==notified else None)
print(json.dumps(record,separators=(",",":")))
print(line if say else "")
PY
)
    SOURCE_MOVE_JSON=$(printf '%s\n' "$SOURCE_MOVE_OUT" | sed -n 1p)
    SOURCE_LINE=$(printf '%s\n' "$SOURCE_MOVE_OUT" | sed -n 2p)
    [ -n "$SOURCE_MOVE_JSON" ] || SOURCE_MOVE_JSON='{}'
    [ -n "$SOURCE_LINE" ] && echo "$SOURCE_LINE"
    PLUGIN_SOURCE=$(python3 "$SOURCE_HELPER" classify --root "$ROOT" 2>/dev/null | tr -d '\r')
    case "$PLUGIN_SOURCE" in github|devstride|other|missing) ;; *) PLUGIN_SOURCE="missing" ;; esac
  fi
fi

# Moved since, or DevStride's switch off: a question or fix left from an earlier start no longer
# applies, so it is neither repeated nor passed on. A move's own notice (`told`) stays to be said, and
# so does one about a registration that could not be read (neither source).
if [ "$PLUGIN_SOURCE" = "devstride" ] || { [ "$PLUGIN_SOURCE" = "github" ] && [ "${SWITCH:-}" != "on" ]; }; then
  SOURCE_MOVE_JSON=$(python3 -c 'import json,sys
d=json.loads(sys.argv[1])
if isinstance(d,dict) and d.get("kind") in ("ask","fix"): d.update(kind=None,pending=None,notice=None)
print(json.dumps(d if isinstance(d,dict) else {},separators=(",",":")))' "$SOURCE_MOVE_JSON" 2>/dev/null)
  [ -n "$SOURCE_MOVE_JSON" ] || SOURCE_MOVE_JSON='{}'
fi

NEWEST=""; SOURCE="cache"
TRUSTED_SOURCES=$(python3 -c 'import json,sys
sys.dont_write_bytecode=True; sys.path.insert(0,sys.argv[1]); import plugin_source
print(json.dumps(plugin_source.trusted_sources()))' "$ROOT/skills/build-item/scripts" 2>/dev/null)
[ -n "$TRUSTED_SOURCES" ] || TRUSTED_SOURCES='["https://github.com/devstride/claude-plugin"]'
if [ -n "$NEWEST_CACHE" ]; then
  NEWEST=$(python3 - "$NEWEST_CACHE" "$NOW" "$TTL" "$TRUSTED_SOURCES" <<'PY' 2>/dev/null
import json,os,re,stat,sys
path=sys.argv[1]
try:
  fd=os.open(path,os.O_RDONLY|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0)); info=os.fstat(fd)
  if not stat.S_ISREG(info.st_mode) or info.st_uid!=getattr(os,"getuid",lambda:0)() or info.st_nlink!=1 or info.st_size>4096: raise ValueError()
  data=os.read(fd,4097); os.close(fd); value=json.loads(data)
  fetched=value.get("fetchedAt"); newest=value.get("newest"); now=int(sys.argv[2]); ttl=int(sys.argv[3])
  trusted=value.get("schema")==2 and value.get("source") in json.loads(sys.argv[4])
  if trusted and type(fetched) is int and isinstance(newest,str) and re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",newest) and 0<=now-fetched<ttl: print(newest)
except Exception:
  try: os.close(fd)
  except Exception: pass
PY
)
fi
if [ -z "$NEWEST" ]; then
  SOURCE="network"
  # On GitHub the switch already read above is passed on, so the catalog is not asked for it twice.
  if [ "$PLUGIN_SOURCE" = "github" ] && [ -n "${SWITCH:-}" ]; then
    LATEST_JSON=$(bash "$LATEST_HELPER" --json --switch "$SWITCH" 2>/dev/null | tr -d '\r')
  else
    LATEST_JSON=$(bash "$LATEST_HELPER" --json 2>/dev/null | tr -d '\r')
  fi
  read -r NEWEST NEWEST_SOURCE <<EOF
$(printf '%s' "$LATEST_JSON" | python3 -c 'import json,re,sys
try:
  d=json.load(sys.stdin); v=d.get("version"); s=d.get("source") or "https://github.com/devstride/claude-plugin"
  if isinstance(v,str) and re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",v): print(v,s)
except Exception: pass' 2>/dev/null)
EOF
  if [ -n "$NEWEST" ]; then
    NEWEST_PAYLOAD=$(python3 -c 'import json,sys,time; print(json.dumps({"schema":2,"source":sys.argv[2],"newest":sys.argv[1],"fetchedAt":int(time.time())}))' "$NEWEST" "$NEWEST_SOURCE")
    state_write "$NEWEST_CACHE" "$NEWEST_PAYLOAD" || true
  fi
fi

PREV_NOTIFIED=$(python3 - "$RECORD" <<'PY' 2>/dev/null
import json,os,stat,sys
try:
  fd=os.open(sys.argv[1],os.O_RDONLY|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0)); info=os.fstat(fd)
  if not stat.S_ISREG(info.st_mode) or info.st_uid!=getattr(os,"getuid",lambda:0)() or info.st_nlink!=1 or info.st_size>16384: raise ValueError()
  data=os.read(fd,16385); os.close(fd); value=json.loads(data).get("notifiedFor","")
  if isinstance(value,str) and len(value)<=1024: print(value)
except Exception:
  try: os.close(fd)
  except Exception: pass
PY
)
MODE="notify"; [ "$AUTO" = "1" ] && MODE="auto-update"; [ "$PIN" != "-" ] && MODE="pinned"
RESULT=""; NOTIFIED=""
finish() { # writes the per-repo record once, then exits 0 — the single exit path after the checks
  RECORD_PAYLOAD=$(python3 -c 'import json,sys,time
try: move=json.loads(sys.argv[11])
except Exception: move={}
print(json.dumps({"checkedAt":int(time.time()),"repo":sys.argv[1],"running":sys.argv[2],"newest":sys.argv[3] or None,
 "source":sys.argv[4],"mode":sys.argv[5],"result":sys.argv[6],"install":sys.argv[7] or None,
 "notifiedFor":sys.argv[8],"statusLine":sys.argv[9],"pluginSource":sys.argv[10],
 "sourceMove":move if isinstance(move,dict) else {}}))' \
    "$REPO" "$RUNNING" "$NEWEST" "$SOURCE" "$MODE" "$RESULT" "${INSTALL:-}" "$NOTIFIED" "${SL_RESULT:-n/a}" \
    "${PLUGIN_SOURCE:-missing}" "${SOURCE_MOVE_JSON:-$EMPTY_JSON}")
  state_write "$RECORD" "$RECORD_PAYLOAD" || true
  exit 0
}
[ -z "$NEWEST" ] && { RESULT="unreachable"; finish; }          # offline: quiet; doctor shows it


# A machine following the stable channel or one release's catalog keeps the newer copy it already
# has until that catalog catches up (a move never downgrades): ahead of it is expected, said nowhere.
# The one exception to the rule below, which compares versions only: it does not prove where the copy came from.
CHANNEL_HELD=$(python3 -c 'import sys
sys.dont_write_bytecode=True; sys.path.insert(0,sys.argv[1]); import plugin_source
print(plugin_source.registered_channel() or "")' "$ROOT/skills/build-item/scripts" 2>/dev/null | tr -d '\r')
if { [ "$CHANNEL_HELD" = "stable" ] || [ "$CHANNEL_HELD" = "pinned" ]; } && [ "$PIN" = "-" ] \
   && newer "$NEWEST" "$RUNNING"; then
  RESULT="ahead-of-channel"; finish
fi

# A version beyond the newest signed-off tag is never "current," even when a repository pin
# happens to name it. The hook cannot prove where that code came from, so it must not bless it.
if newer "$NEWEST" "$RUNNING"; then
  if [ "$PIN" != "-" ]; then RESULT="pinned-ahead"; else RESULT="running-ahead"; fi
  echo "devstride plugin: this session runs $RUNNING, newer than the latest tagged release $NEWEST. Do not reload or update; run /devstride:doctor."
  finish
fi

if [ "$PIN" != "-" ]; then
  # A pin is a VERSION, compared, not a flag. Each distinct situation is said ONCE, not every start.
  if [ "$RUNNING" != "$PIN" ]; then
    RESULT="pin-drift"; NOTIFIED="drift:$PIN:$RUNNING"
    [ "$PREV_NOTIFIED" != "$NOTIFIED" ] && echo "devstride plugin: this repository pins $PIN, but this session runs $RUNNING."
  elif newer "$RUNNING" "$NEWEST"; then
    RESULT="behind-pinned"; NOTIFIED="pinned:$PIN:$NEWEST"
    [ "$PREV_NOTIFIED" != "$NOTIFIED" ] && echo "devstride plugin: pinned at $PIN (running it); newest release is $NEWEST."
  else
    RESULT="current"
  fi
  finish
fi

# Still on GitHub while DevStride serves the plugin, and the move is waiting on the person (asked at
# each start) or on a fix only they can make (said weekly): that notice is the one thing to do, so no
# update line competes with it. An update from GitHub here would only find GitHub's last version.
SOURCE_HELD=$(python3 -c 'import json,sys
try: print("1" if json.loads(sys.argv[1]).get("kind") in ("ask","fix") else "0")
except Exception: print("0")' "$SOURCE_MOVE_JSON" 2>/dev/null)
if [ "$PLUGIN_SOURCE" = "github" ] && [ "${SWITCH:-}" = "on" ] && [ "$SOURCE_HELD" = "1" ] && newer "$RUNNING" "$NEWEST"; then
  RESULT="source-held"; finish
fi

if [ "$RUNNING" = "$NEWEST" ]; then RESULT="current"; finish; fi
newer "$RUNNING" "$NEWEST" || { RESULT="invalid-runtime"; finish; }

# Behind. Resolve the exact loaded row through the same alias/scope/cache-lineage rules used by
# `/devstride:update`; neither path guesses an id or mutates duplicate/unbound installs.
INSPECT=$(python3 "$UPDATE_HELPER" inspect --root "$ROOT" --repo "$REPO" 2>/dev/null)
INSTALL=$(printf '%s' "$INSPECT" | python3 -c 'import json,sys
try:
  d=json.load(sys.stdin)
  if d.get("status") == "ok": print(d["id"], d["scope"], "1" if d.get("repoBound") else "0", d["diskVersion"], "1" if d.get("bindingExact") else "0", d.get("pin") or "-")
except Exception: pass' 2>/dev/null)

if [ -z "$INSTALL" ]; then
  RESULT="lookup-failed"
  echo "devstride plugin: $RUNNING running, $NEWEST available, but the active install is ambiguous or unsafe. Run /devstride:doctor; do not guess an update id or scope."
  finish
fi
read -r ID SCOPE REPO_BOUND DISK_VERSION BINDING_EXACT BOUND_PIN <<EOF
$INSTALL
EOF
INSTALL="$ID $SCOPE" # keep the doctor-facing record stable; the binding bit is internal only

# The checkout this copy is recorded in can pin it even though this checkout does not: say so once,
# rather than hand off to an update that the pin will refuse. Any pin holds the copy; its value only
# decides whether the copy is where the pin says (a hold) or somewhere else (drift).
if [ "$BOUND_PIN" != "-" ] && [ "$PIN" = "-" ]; then
  PIN_FILE=$(printf '%s' "$INSPECT" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["pinSources"][0]["path"])
except Exception: print("the owning checkout config")' 2>/dev/null)
  if [ "$BOUND_PIN" = "$RUNNING" ]; then
    RESULT="bound-checkout-pinned"; NOTIFIED="bound-pinned:$ID:$BOUND_PIN:$NEWEST"
    [ "$PREV_NOTIFIED" != "$NOTIFIED" ] && echo "devstride plugin: $RUNNING running, $NEWEST available, but $PIN_FILE pins $BOUND_PIN, so this plugin's updaters leave this copy of $ID alone. Remove that pin to let /devstride:update move it."
  else
    RESULT="bound-checkout-pin-drift"; NOTIFIED="bound-drift:$ID:$BOUND_PIN:$RUNNING"
    [ "$PREV_NOTIFIED" != "$NOTIFIED" ] && echo "devstride plugin: $PIN_FILE pins $BOUND_PIN, but this copy of $ID runs $RUNNING. Resolve that in the checkout that file belongs to."
  fi
  finish
fi

if [ "$DISK_VERSION" = "$NEWEST" ] \
   && { [ "$AUTO" != "1" ] || { [ "$SCOPE" != "project" ] && [ "$SCOPE" != "local" ]; } \
        || [ "$REPO_BOUND" != "1" ]; }; then
  RESULT="disk-current-unverified"
  if [ "$SCOPE" = "managed" ]; then
    echo "devstride plugin: disk claims $DISK_VERSION, but this session still runs $RUNNING and the tagged files have not been verified. Ask its administrator to verify the install; do not reload it yet."
  else
    echo "devstride plugin: disk claims $DISK_VERSION, but this session still runs $RUNNING and the tagged files have not been verified. Run /devstride:update; do not reload this copy yet."
  fi
  finish
fi
if newer "$NEWEST" "$DISK_VERSION" && { [ "$CHANNEL_HELD" = "stable" ] || [ "$CHANNEL_HELD" = "pinned" ]; }; then
  RESULT="ahead-of-channel"; finish
fi
if newer "$NEWEST" "$DISK_VERSION"; then
  RESULT="installed-ahead"
  echo "devstride plugin: disk reports $DISK_VERSION, newer than the latest tagged release $NEWEST. Run /devstride:update for the integrity check; do not reload this copy yet."
  finish
fi

if [ "$AUTO" = "1" ]; then
  if [ "$SCOPE" = "user" ] || [ "$SCOPE" = "managed" ]; then
    RESULT="shared-scope-auto-refused"; NOTIFIED="shared:$ID:$SCOPE:$RUNNING:$NEWEST"
    if [ "$PREV_NOTIFIED" != "$NOTIFIED" ]; then
      if [ "$SCOPE" = "managed" ]; then
        echo "devstride plugin: $RUNNING running, $NEWEST available. Repository auto-update cannot change managed install $ID. Its administrator must update and verify the tagged payload; then run /reload-plugins and confirm no DevStride load error, or restart."
      else
        echo "devstride plugin: $RUNNING running, $NEWEST available. Repository auto-update cannot change shared $SCOPE install $ID. Run /devstride:update to update and verify that exact install."
      fi
    fi
    finish
  fi
  # A copy recorded in ANOTHER checkout of this repository answers to that checkout's autoUpdate:
  # this checkout must not move it in the background.
  if [ "$REPO_BOUND" = "1" ] && [ "$BINDING_EXACT" != "1" ]; then
    RESULT="shared-checkout-auto-deferred"; NOTIFIED="shared-checkout:$ID:$SCOPE:$RUNNING:$NEWEST"
    [ "$PREV_NOTIFIED" != "$NOTIFIED" ] && echo "devstride plugin: $RUNNING running, $NEWEST available. This checkout shares the $ID copy recorded in another checkout of this repository, so repository auto-update runs only there. Run /devstride:update to update and verify it now."
    finish
  fi
  if [ "$REPO_BOUND" != "1" ] || { [ "$SCOPE" != "project" ] && [ "$SCOPE" != "local" ]; }; then
    RESULT="scope-binding-unverified"; NOTIFIED="unbound:$ID:$SCOPE:$RUNNING:$NEWEST"
    [ "$PREV_NOTIFIED" != "$NOTIFIED" ] && echo "devstride plugin: $RUNNING running, $NEWEST available. Repository auto-update cannot prove $ID ($SCOPE) belongs to this repository. Run /devstride:doctor; do not guess the scope."
    finish
  fi

  # The explicit updater is also the single release/source/install verifier. The repository opt-in
  # above supplies background authority only for this bound project/local row.
  # The helper owns the total deadline so it can kill its active child process group before
  # releasing the lock. An outer shell timeout could orphan a still-mutating CLI child.
  APPLY=$(python3 "$UPDATE_HELPER" apply --root "$ROOT" --repo "$REPO" \
    --total-timeout 120 2>/dev/null)
  VERIFIED=$(printf '%s' "$APPLY" | python3 -c 'import json,sys
try:
  d=json.load(sys.stdin); status=d.get("status")
  if status in ("updated","current") and d.get("safeToReload") is True and d.get("diskAfter") == d.get("targetVersion"):
    print(status,d["diskAfter"],d["targetVersion"],d["id"],d["scope"])
except Exception: pass' 2>/dev/null)
  if [ -n "$VERIFIED" ]; then
    read -r UPDATE_STATUS INSTALLED TARGET GOT_ID GOT_SCOPE <<EOF
$VERIFIED
EOF
    if [ "$GOT_ID" = "$ID" ] && [ "$GOT_SCOPE" = "$SCOPE" ] && newer "$RUNNING" "$TARGET"; then
      NEWEST="$TARGET"
      if [ "$UPDATE_STATUS" = "updated" ]; then
        RESULT="updated"
        echo "devstride plugin: updated on disk $RUNNING → $INSTALLED ($ID, $SCOPE). This session still runs $RUNNING — run /reload-plugins and confirm no DevStride load error; restart if reload fails."
      else
        RESULT="disk-current-verified"
        echo "devstride plugin: verified the $INSTALLED tagged copy already on disk ($ID, $SCOPE). This session still runs $RUNNING — run /reload-plugins and confirm no DevStride load error; restart if reload fails."
      fi
      finish
    fi
  fi
  APPLY_CODE=$(printf '%s' "$APPLY" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("code", ""))
except Exception: pass' 2>/dev/null)
  if [ "$APPLY_CODE" = "repository-channel" ]; then
    # This checkout wants another release channel than the machine's registration follows: said
    # once per channel pair, never a failure, and nothing moves the registration by itself.
    CHANNEL_LINE=$(printf '%s' "$APPLY" | python3 -c 'import json,sys
try:
  d=json.load(sys.stdin); print("%s|%s|%s" % (d.get("channel") or "", d.get("registeredChannel") or "", " ".join(str(d.get("channelNotice") or "").split())[:1000]))
except Exception: pass' 2>/dev/null)
    RESULT="channel-held"; NOTIFIED="channel:${CHANNEL_LINE%%|*}:$(printf '%s' "$CHANNEL_LINE" | cut -d'|' -f2)"
    [ "$PREV_NOTIFIED" != "$NOTIFIED" ] && [ -n "${CHANNEL_LINE##*|}" ] && echo "${CHANNEL_LINE##*|}"
    finish
  fi
  case "$APPLY_CODE" in
    update-verification-failed|post-update-inspection-failed|updated-wrong-install)
      RESULT="update-verification-failed" ;;
    *) RESULT="update-failed" ;;
  esac
  echo "devstride plugin: automatic update could not prove a tagged release was installed (this session runs $RUNNING). Run /devstride:update for the exact reason and safe retry."
  finish
fi

# The person chose "skip this version" for this release, or a newer one, on this computer
# (hooks/session-runtime.py skip): say nothing about it; a newer release is told as usual. An
# unreadable record counts as no skip.
SKIPPED=$(python3 - "${CACHE_DIR:+$CACHE_DIR/skipped.json}" "$NEWEST" <<'PY' 2>/dev/null
import json,os,re,stat,sys
try:
  fd=os.open(sys.argv[1],os.O_RDONLY|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_BINARY",0)); info=os.fstat(fd)
  if not stat.S_ISREG(info.st_mode) or info.st_uid!=getattr(os,"getuid",lambda:0)() or info.st_size>4096: raise ValueError()
  data=os.read(fd,4097); os.close(fd); value=json.loads(data); version=value.get("version")
  v=lambda x: tuple(int(p) for p in x.split("."))
  if type(value.get("schema")) is int and value["schema"]==1 and isinstance(version,str) and re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",version) and v(sys.argv[2])<=v(version): print("yes")
except Exception:
  try: os.close(fd)
  except Exception: pass
PY
)
if [ "$SKIPPED" = "yes" ]; then RESULT="skipped"; finish; fi

RESULT="behind"
echo "devstride plugin: $RUNNING running, $NEWEST available. Run /devstride:update; it will verify the exact tagged install before asking you to reload."
finish
