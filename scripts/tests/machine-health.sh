#!/bin/bash
# Deterministic tests for skills/build-item/scripts/machine_health.py — the one local rule behind the
# reminder at every prompt, the status line's Machine segment and `machine.py health`: whether this
# computer is enrolled in the session's organization and, on macOS and Linux, its supervisor
# installed, running and connected. Everything lives under a throwaway HOME; no network, no service.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export PYTHONDONTWRITEBYTECODE=1

python3 - "$ROOT" "$WORK" <<'PY' && ok "(1) every word: not enrolled (a key's organization, a credential with no secret), another person's enrollment (the session-start line too), waiting, Windows, Linux with no service manager or no user manager, no supervisor, the person's own service (stopped, not checking in, its key refused), just installed, stopped, connected, removed (and enrolled again, waiting), a renewed enrollment's grace, a stale check-in, a dropped connection, a new enrollment's grace; the reminder's lines name one command" || bad "(1) see above"
import json, os, sys, time
root, work = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "skills", "build-item", "scripts"))
import machine_health as mh

env = {"HOME": os.path.join(work, "u"), "XDG_CONFIG_HOME": os.path.join(work, "cfg"), "XDG_CACHE_HOME": os.path.join(work, "cache")}
os.environ["HOME"] = env["HOME"]
conf = os.path.join(env["XDG_CONFIG_HOME"], "devstride-plugin")
cache = os.path.join(env["XDG_CACHE_HOME"], "devstride-plugin")
now = time.time()
problems = []
def check(name, got, want):
    if got != want:
        problems.append("%s: got %r, want %r" % (name, got, want))
def write(path, values, mtime=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as handle:
        json.dump(values, handle)
    if mtime:
        os.utime(path, (mtime, mtime))
def enroll(org, slug, user="jane", at=None):
    write(os.path.join(conf, "machines", org + ".json"), {"apiKey": "k", "secret": "s", "organizationId": org,
                                                         "organizationSlug": slug, "username": user}, at or now - 3600)

word = lambda **kw: mh.state(env, now=now, **kw)
check("nothing", word()[0], "not-enrolled")
check("not enrolled names the command", word()[1]["fix"], mh.ENROLL)
write(os.path.join(conf, "enroll.pending.json"), {"startedAt": now - 30})
check("waiting", word()[0], "waiting")
write(os.path.join(conf, "enroll.pending.json"), {"startedAt": now - 700})
check("a lapsed approval", word()[0], "not-enrolled")
write(os.path.join(conf, "machines", "o-0.json"), {"apiKey": "k", "organizationId": "o-0"})
check("a credential with no secret is no enrollment", word()[0], "not-enrolled")
os.remove(os.path.join(conf, "machines", "o-0.json"))
enroll("o-1", "acme")
check("a key in another organization", word(key_org=lambda: ("o-9", "nine"))[0], "not-enrolled")
check("names that organization", word(key_org=lambda: ("o-9", "nine"))[1]["organization"], "nine")
write(os.path.join(cache, "session-org", "s1.json"), {"organizationId": "o-1", "organizationSlug": "acme", "username": "bob"})
check("another person's enrollment", word(sid="s1"), ("other-owner", {"organization": "acme", "owner": "jane", "user": "bob",
      "fix": "/devstride:machine unenroll --organization acme, then /devstride:machine enroll"}))
check("another person's enrollment names both and the fix", mh.line(*word(sid="s1")),
      "DevStride: this machine is enrolled in acme for jane, not for bob, the member this session is signed in as. "
      "Type /devstride:machine unenroll --organization acme, then /devstride:machine enroll.")
sys.path.insert(0, os.path.join(root, "hooks"))
import presence
check("the session-start line says the same", presence.other_person_line("acme", "jane", "bob"), mh.line(*word(sid="s1")))
check("another person's enrollment, the key's organization named", word(sid="s1", key_org=lambda: ("o-9", "nine"))[0], "other-owner")
write(os.path.join(cache, "session-org", "s1.json"), {"organizationId": "o-1", "organizationSlug": "acme", "username": "jane"})

real = mh.system
mh.system = lambda: "windows"
task = mh.service_path("windows", env)
declined = os.path.join(conf, "supervisor.declined.json")
check("Windows: no task definition", word(sid="s1"), ("no-supervisor", {"organization": "acme", "fix": mh.INSTALL}))
write(declined, {"refusedAt": now, "reason": "refused"})
check("Windows refused it: no reminder", word(sid="s1")[0], "ok")
write(declined, {"removedAt": now, "reason": "removed"})
check("Windows: the person removed it: reminded, as on macOS and Linux", word(sid="s1")[0], "no-supervisor")
os.remove(declined)
with open(task, "w", encoding="utf-16") as handle:
    handle.write('<?xml version="1.0" encoding="UTF-16"?>\n<!-- devstride-plugin supervisor: managed. -->\n<Task/>\n')
os.utime(task, (now - 3600, now - 3600))
check("a task definition in the one encoding is the plugin's own", mh.managed(task), True)
check("Windows: the plugin's task, its supervisor dead", word(sid="s1")[0], "supervisor-stopped")
with open(task, "w", encoding="utf-16") as handle:
    handle.write("<Task>my own</Task>\n")
os.utime(task, (now - 3600, now - 3600))
check("Windows: the person's own task is never judged stopped", word(sid="s1")[0], "ok")
os.remove(task)
def no_kill(*args):
    raise AssertionError("os.kill on Windows")
real_kill, os.kill = os.kill, no_kill
asked = []
real_windows_alive, mh.windows_alive = mh.windows_alive, lambda pid: asked.append(pid) or False
check("Windows liveness asks the system, never os.kill", (mh.alive(4242), asked), (False, [4242]))
os.kill, mh.windows_alive = real_kill, real_windows_alive
mh.system = lambda: "linux"
check("macOS and Windows always have a service manager", (mh.supervised("darwin", env), mh.supervised("windows", env)), (True, True))
check("Linux with stand-in service managers", mh.supervised("linux", dict(env, DEVSTRIDE_TEST_SERVICE_MANAGERS="1")), True)
check("Linux whose account has no user manager", mh.supervised("linux", dict(env, XDG_RUNTIME_DIR=os.path.join(work, "no-runtime"))), False)
real_supervised = mh.supervised
mh.supervised = lambda name, environ: False
check("Linux not run by systemd: enrollment only", word(sid="s1")[0], "ok")
mh.supervised = lambda name, environ: True
svc = mh.service_path("linux", env)
check("no supervisor", word(sid="s1"), ("no-supervisor", {"organization": "acme", "fix": mh.INSTALL}))
os.makedirs(os.path.dirname(svc), exist_ok=True)
open(svc, "w").write("my own service\n"); os.utime(svc, (now - 3600, now - 3600))
check("the person's own service, not running", word(sid="s1")[0], "ok")
open(svc, "w").write("# devstride-plugin supervisor: managed.\n")
check("just installed", word(sid="s1")[0], "ok")
os.utime(svc, (now - 3600, now - 3600))
check("stopped", word(sid="s1")[0], "supervisor-stopped")
status = os.path.join(cache, "supervisor", "status.json")
row = {"organizationId": "o-1", "organizationSlug": "acme", "state": "connected", "lastCheckIn": now - 30}
write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 400, "enrollments": [row]})
check("a status not rewritten for minutes", word(sid="s1")[0], "supervisor-stopped")
write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 5, "enrollments": [row]})
check("connected", word(sid="s1")[0], "ok")
row["state"] = "removed"; write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 5, "enrollments": [row]})
check("removed", word(sid="s1"), ("not-connected", {"organization": "acme", "fix": mh.ENROLL}))
write(os.path.join(conf, "enroll.pending.json"), {"startedAt": now - 30})
check("refused, and enrolled again: its approval waits", word(sid="s1")[0], "waiting")
os.remove(os.path.join(conf, "enroll.pending.json"))
enroll("o-1", "acme", at=now - 10)
check("enrolled again before the supervisor finds it", word(sid="s1")[0], "ok")
os.utime(os.path.join(conf, "machines", "o-1.json"), (now - 3600, now - 3600))
row.update(state="checking-in", lastCheckIn=now - 600); write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 5, "enrollments": [row]})
check("a stale check-in", word(sid="s1"), ("not-connected", {"organization": "acme", "fix": mh.INSTALL}))
open(svc, "w").write("my own service\n"); os.utime(svc, (now - 3600, now - 3600))
check("the person's own service, running but not checking in", word(sid="s1")[0], "ok")
row["state"] = "removed"; write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 5, "enrollments": [row]})
check("the person's own service, its key refused", word(sid="s1"), ("not-connected", {"organization": "acme", "fix": mh.ENROLL}))
row["state"] = "checking-in"; write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 5, "enrollments": [row]})
open(svc, "w").write("# devstride-plugin supervisor: managed.\n"); os.utime(svc, (now - 3600, now - 3600))
row["lastPong"] = now - 15; write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 5, "enrollments": [row]})
check("a connection that just dropped", word(sid="s1")[0], "ok")
del row["lastPong"]
row["lastCheckIn"] = now - 20; write(status, {"pid": os.getpid(), "startedAt": now - 3600, "updatedAt": now - 5, "enrollments": [row]})
check("a fresh check-in", word(sid="s1")[0], "ok")
enroll("o-2", "beta", at=now - 10)
check("a new enrollment the supervisor has not found yet", word()[0], "ok")
os.utime(os.path.join(conf, "machines", "o-2.json"), (now - 3600, now - 3600))
check("one it never found", word()[0], "not-connected")
mh.system, mh.supervised = real, real_supervised
for w in mh.UNHEALTHY:
    info = {"organization": "acme", "fix": mh.ENROLL if w == "not-enrolled" else mh.INSTALL}
    line = mh.line(w, info)
    if not (line and line.startswith("DevStride: ") and ("/devstride:machine" in line)):
        problems.append("line for %s: %r" % (w, line))
check("ok has no line", mh.line("ok", {}), None)
if problems:
    print("\n".join(problems))
    sys.exit(1)
PY

# (2) `machine.py health` prints the word, the reminder's words and the one command, with no network
OUT="$(HOME="$WORK/u2" XDG_CONFIG_HOME="$WORK/c2" XDG_CACHE_HOME="$WORK/k2" DEVSTRIDE_BASE_URL=http://127.0.0.1:9 \
  CLAUDE_CONFIG_DIR="$WORK/cl2" python3 "$ROOT/skills/machine/scripts/machine.py" health 2>&1)"
case "$OUT" in "MACHINE HEALTH: not-enrolled"*"SAYS: this machine is not enrolled"*"FIX: type /devstride:machine enroll"*)
  ok "(2) machine.py health: the word, what the reminder says, and the one command" ;;
  *) bad "(2) out=$OUT" ;; esac

# (3) enrolled in two organizations, one for another member: health judges the session's organization
# and lists every enrollment with its owner
C3="$WORK/c3/devstride-plugin"; K3="$WORK/k3/devstride-plugin"
mkdir -p "$C3/machines" "$K3/session-org"
printf '{"apiKey":"k","secret":"s","organizationId":"o-1","organizationSlug":"acme","username":"jane"}' > "$C3/machines/o-1.json"
printf '{"apiKey":"k","secret":"s","organizationId":"o-2","organizationSlug":"beta","username":"bob"}' > "$C3/machines/o-2.json"
printf '{"organizationId":"o-1","organizationSlug":"acme","username":"bob"}' > "$K3/session-org/s3.json"
OUT="$(HOME="$WORK/u3" XDG_CONFIG_HOME="$WORK/c3" APPDATA="$WORK/c3" XDG_CACHE_HOME="$WORK/k3" CLAUDE_CODE_SESSION_ID=s3 \
  DEVSTRIDE_BASE_URL=http://127.0.0.1:9 CLAUDE_CONFIG_DIR="$WORK/cl3" python3 "$ROOT/skills/machine/scripts/machine.py" health 2>&1)"
WANT="MACHINE HEALTH: other-owner (acme)
ENROLLED: acme (owner jane)
ENROLLED: beta (owner bob)
SAYS: this machine is enrolled in acme for jane, not for bob, the member this session is signed in as. Type /devstride:machine unenroll --organization acme, then /devstride:machine enroll.
FIX: type /devstride:machine unenroll --organization acme, then /devstride:machine enroll"
if [ "$OUT" = "$WANT" ]; then
  ok "(3) machine.py health: the session's organization enrolled for another member, and every enrollment listed"
else
  bad "(3) out=$OUT"
fi
exit "$FAIL"
