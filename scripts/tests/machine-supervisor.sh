#!/bin/bash
# Deterministic tests for the supervisor that keeps an enrolled computer connected to DevStride
# (skills/machine/scripts/supervisor.py), its launcher (supervisor-launcher.py) and the
# `machine.py supervisor` commands. A stand-in for the check-in route and the WebSocket gateway on
# 127.0.0.1 (scripts/tests/fixtures/supervisor/fake-gateway.py) hands out intervals in fractions of a
# second. Everything lives under a throwaway HOME; no service is ever loaded (install is only
# dry-run here) and a maintainer's real configuration, cache and keys are never read.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; SCRIPTS="$ROOT/skills/machine/scripts"
SUP="$SCRIPTS/supervisor.py"; LAUNCH="$SCRIPTS/supervisor-launcher.py"; MACHINE="$SCRIPTS/machine.py"
FX="$ROOT/scripts/tests/fixtures/supervisor"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; WORK="$(cd "$WORK" && pwd -P)"
cleanup() {
  for p in $(cat "$WORK/pids" 2>/dev/null); do kill "$p" 2>/dev/null; done
  chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"
}
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1 DEVSTRIDE_MACHINE_NAME=test-box DEVSTRIDE_SUPERVISOR_SCAN=0.5
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL DEVSTRIDE_PRESENCE \
      DEVSTRIDE_SUPERVISED_ORG_ID DEVSTRIDE_PLUGIN_TEST_APP_URL CLAUDE_PID DEVSTRIDE_UNATTENDED
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR"
CONF="$XDG_CONFIG_HOME/devstride-plugin"; STATE_DIR="$XDG_CACHE_HOME/devstride-plugin/supervisor"
STATUS="$STATE_DIR/status.json"; LOG="$STATE_DIR/supervisor.log"
GW="$WORK/gw"; mkdir -p "$GW"; EV="$GW/events.log"; : > "$EV"
PY="$(python3 -c 'import sys; print(sys.executable)')"

python3 "$FX/fake-gateway.py" "$GW" >/dev/null 2>&1 & echo "$!" >> "$WORK/pids"; disown
n=0; until [ -s "$GW/port" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done
export DEVSTRIDE_PLUGIN_TEST_URL="http://127.0.0.1:$(cat "$GW/port")"

KEY="mk-supervisor-test-key-0001"; SECRET="$(python3 -c 'print("ab" * 32)')"
python3 - "$ROOT" "$KEY" "$SECRET" <<'PY'
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills/build-item/scripts"))
import reporter_credential as store
store.write({"apiKey": sys.argv[2], "secret": sys.argv[3], "organizationId": "org-acme", "organizationSlug": "acme",
             "username": "alice", "machine": "test-box", "machineId": "machine-1", "ownerHasOtherOrganizations": False,
             "checkedAt": 4102444800})
PY

mode() { printf '%s' "$1" > "$GW/mode"; }
ws() { printf '%s' "$1" > "$GW/ws"; }
count() { grep -c "$1" "$EV" 2>/dev/null || true; }
st() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); r=(d.get("enrollments") or [{}])[0]; print(eval(sys.argv[2], {}, {"d": d, "r": r}))' "$STATUS" "$1" 2>/dev/null; }
until_st() { # until_st EXPRESSION [SECONDS]: the status file's first enrollment (r) or whole (d) satisfies it
  local i=0 limit=$(( ${2:-10} * 10 ))
  while [ $i -lt $limit ]; do [ "$(st "bool($1)")" = True ] && return 0; sleep 0.1; i=$((i + 1)); done; return 1
}
until_count() { # until_count PATTERN AT-LEAST [SECONDS]
  local i=0 limit=$(( ${3:-10} * 10 ))
  while [ $i -lt $limit ]; do [ "$(count "$1")" -ge "$2" ] && return 0; sleep 0.1; i=$((i + 1)); done; return 1
}
reconnect_into() { # reconnect_into MODE: make the server answer gone, so the next connection is made in MODE
  # The server switches to MODE itself before it sends the gone, so the reconnect never races this script.
  local g; g="$(count gone-sent)"; printf '%s' "$1" > "$GW/ws-next"; ws gone; until_count gone-sent $((g + 1)) 5
}
connected_again() { # connected_again: reconnect_into normal, then wait for the NEW socket: the server has seen a
  # connection numbered above the one the last gone went to (numbers, not log order: the new socket can be logged before
  # the gone), and the status file says connected. The status file alone is not enough: until the supervisor reads the
  # gone it still says connected from the socket being replaced, and a slow reconnect (a busy CI runner) then lets the
  # next step act before the new socket exists.
  reconnect_into normal || return 1
  local i=0
  until awk '/ gone-sent n=/{split($0, a, "n="); g = a[2] + 0} / connect n=/{split($0, a, "n="); if (a[2] + 0 > m) m = a[2] + 0}
             END{exit !(g && m > g)}' "$EV"; do
    [ $i -ge 50 ] && return 1; sleep 0.1; i=$((i + 1)); done
  until_st 'r["state"] == "connected"' 5
}

# (1) with no arguments each script prints its usage and exits non-zero
python3 "$SUP" >/dev/null 2>"$WORK/u1"; R1=$?; python3 "$LAUNCH" >/dev/null 2>"$WORK/u2"; R2=$?
if [ "$R1" = 2 ] && [ "$R2" = 2 ] && grep -q '^usage: supervisor.py run' "$WORK/u1" && grep -q '^usage: supervisor-launcher.py start' "$WORK/u2"; then
  ok "(1) supervisor.py and the launcher with no arguments print their usage and exit 2"
else bad "(1) rc=$R1/$R2 $(cat "$WORK/u1" "$WORK/u2")"; fi

# (2) run --once with machine commands off: one check-in with the machine's key and plugin version, no socket
mode off
OUT="$(python3 "$SUP" run --once 2>&1)"; RC=$?
VERSION="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$ROOT/.claude-plugin/plugin.json")"
if [ "$RC" = 0 ] && [ "$OUT" = "CHECK-IN: acme: off" ] && grep -q "checkin org=org-acme machine=machine-1 key=$KEY version=$VERSION" "$EV" \
   && [ "$(count connect)" = 0 ] && [ "$(st 'r["state"]')" = off ] && [ "$(st 'r["commandsEnabled"]')" = False ]; then
  ok "(2) run --once checks in once (the machine's own key, its plugin version) and opens no socket while commands are off"
else bad "(2) rc=$RC out=$OUT events=$(cat "$EV")"; fi

# (3) commands off, running: no socket, a check-in every checkInSeconds
python3 "$SUP" run >/dev/null 2>&1 & SPID=$!; echo "$SPID" >> "$WORK/pids"
until_count checkin 5 5; C1="$(count checkin)"
if [ "$C1" -ge 5 ] && [ "$(count 'connect ')" = 0 ] && until_st 'r["state"] == "off"' 3; then
  ok "(3) with machine commands off it keeps checking in on the interval handed out and never opens a socket"
else bad "(3) checkins=$C1 events=$(tail -5 "$EV")"; fi

# (4) commands on: check-in, connect with the ticket, ping and pong; the status file says connected
mode on; ws normal
if until_st 'r["state"] == "connected" and r["lastPong"] and r["connectedSince"]' 5 && until_count pong-sent 3 5 \
   && [ "$(count 'handshake ok')" -ge 1 ] && [ "$(count 'handshake bad')" = 0 ] && [ "$(count 'unmasked')" = 0 ]; then
  ok "(4) with commands on it connects with the ticket (handshake checked by the server), pings with masked frames, and the status file says connected"
else bad "(4) status=$(cat "$STATUS" 2>/dev/null) events=$(tail -8 "$EV")"; fi

# (5) status, no network: running, not installed as a service, and the connection's line
OUT="$(python3 "$MACHINE" supervisor status 2>&1)"
if printf '%s\n' "$OUT" | grep -q "^SUPERVISOR: running, not installed as a service (pid $SPID, plugin $VERSION)$" \
   && printf '%s\n' "$OUT" | grep -q '^CONNECTION: acme: connected, last pong [0-9]* s ago, last check-in [0-9]* s ago$'; then
  ok "(5) machine.py supervisor status reads the status file: running (pid, plugin) and acme connected with its last pong"
else bad "(5) $OUT"; fi

# (5b) a directory set aside for runs: the running supervisor sends the repository's name to DevStride (a PUT,
# through the plugin's one API call), and only to the organization its runs could work in
RUNDIR="$WORK/runs/widgets"; mkdir -p "$RUNDIR"; git init -q "$RUNDIR"
git -C "$RUNDIR" remote add origin https://github.com/acme/widgets.git
python3 - "$SCRIPTS" "$RUNDIR" <<'PY' >/dev/null
import sys
sys.path.insert(0, sys.argv[1])
import run_places
print(run_places.allow(sys.argv[2]))
PY
if until_count 'repositories \["github.com/acme/widgets"\]' 1 12; then
  ok "(5b) a directory set aside for runs reaches DevStride as its repository's name, with the PUT the route takes"
else bad "(5b) events=$(grep repositories "$EV") log=$(tail -3 "$LOG")"; fi

# (6) a second supervisor leaves at once
OUT="$(python3 "$SUP" run 2>&1)"; RC=$?
if [ "$RC" = 0 ] && [ "$OUT" = "supervisor: another supervisor already runs on this machine" ]; then
  ok "(6) a second supervisor finds the lock held and leaves at once"
else bad "(6) rc=$RC $OUT"; fi

# (7) the server stops answering: dead after deadAfterSeconds, then a new check-in and a new socket
C0="$(count 'connect n=')"; K0="$(count checkin)"; ws silent
if until_count 'connect n=' $((C0 + 1)) 8 && grep -q 'no pong for 0.6 seconds: the socket is dead' "$LOG" \
   && [ "$(count checkin)" -gt "$K0" ]; then
  ok "(7) no pong for deadAfterSeconds: the socket is declared dead, closed, and a new check-in opens a new one"
else bad "(7) connects=$(count 'connect n=') log=$(tail -3 "$LOG")"; fi
ws normal; until_st 'r["state"] == "connected"' 8

# (8) gone: reconnect at once, starting with a check-in
C0="$(count 'connect n=')"; K0="$(count checkin)"; ws gone
until_count gone-sent 1 5; ws normal
if until_count 'connect n=' $((C0 + 1)) 5 && grep -q 'DevStride no longer knows this connection' "$LOG" && [ "$(count checkin)" -gt "$K0" ] \
   && until_st 'r["state"] == "connected"' 5; then
  ok "(8) gone: it checks in again and reconnects at once"
else bad "(8) log=$(tail -3 "$LOG")"; fi

# (9) a protocol ping is answered with its own payload, and a fragmented pong is put back together
P0="$(st 'r["lastPong"]')"; ws fragment
if until_count 'protocol-pong ok' 2 5 && [ "$(count 'protocol-pong wrong')" = 0 ] && sleep 0.5 \
   && [ "$(st "r['lastPong'] > $P0")" = True ] && [ "$(st 'r["state"]')" = connected ]; then
  ok "(9) a protocol ping gets a pong with its payload, and a pong sent in two fragments counts as a pong"
else bad "(9) events=$(tail -5 "$EV")"; fi
ws normal

# (10) look is noted and logged, and makes the machine fetch its commands
reconnect_into look
until_count look-sent 1 6; F0="$(count 'fetch n=')"
if until_st 'r["lastLook"] is not None' 5 && grep -q 'asked this machine to look for work' "$LOG" && until_count 'fetch n=' $((F0 + 1)) 3; then
  ok "(10) a look from DevStride is noted in the status file, logged, and the machine fetches its commands"
else bad "(10) log=$(tail -3 "$LOG") events=$(tail -5 "$EV")"; fi
ws normal

# (11) the server closes: the close is answered and it connects again
reconnect_into close
if until_count close-answered 1 6 && C0="$(count 'connect n=')" && ws normal && until_count 'connect n=' $((C0 + 1)) 6; then
  ok "(11) a close from the server is answered with a close frame, then it connects again"
else bad "(11) events=$(tail -6 "$EV")"; fi
ws normal; until_st 'r["state"] == "connected"' 5

# (12) the planned reconnect lands inside its window
printf '{"pingSeconds":0.2,"deadAfterSeconds":0.6,"checkInSeconds":0.4,"connectedCheckInSeconds":30,"reconnectAfterSeconds":[1.0,1.4]}' > "$GW/intervals.json"
connected_again || bad "(12) the supervisor never opened a new socket after the gone"; C0="$(count 'connect n=')"
until_count 'connect n=' $((C0 + 2)) 10
GAPS="$(grep 'connect n=' "$EV" | tail -3 | awk 'NR>1{printf "%.2f ", $1-p} {p=$1}')"
if python3 -c 'import sys; g=[float(x) for x in sys.argv[1].split()]; assert len(g)==2 and all(0.95<=x<=1.9 for x in g), g' "$GAPS" 2>/dev/null \
   && grep -q 'planned reconnect' "$LOG"; then
  ok "(12) the planned reconnect happens at a moment inside reconnectAfterSeconds (gaps: $GAPS)"
else bad "(12) gaps=$GAPS log=$(tail -3 "$LOG")"; fi
rm -f "$GW/intervals.json"; connected_again || bad "(12) the supervisor never opened a new socket after the gone"

# (13) an upgrade answer whose Sec-WebSocket-Accept is wrong is refused
reconnect_into badaccept
if until_st '"Sec-WebSocket-Accept" in (r["lastError"] or "")' 6 && [ "$(st 'r["state"]')" = checking-in ]; then
  ok "(13) a 101 answer with the wrong Sec-WebSocket-Accept is refused: no socket, checking in"
else bad "(13) status=$(cat "$STATUS")"; fi

# (14) the gateway refuses the connection: it keeps checking in and the status says checking-in
ws refuse; K0="$(count checkin)"
if until_count 'connect refused' 2 8 && [ "$(count checkin)" -gt "$K0" ] && until_st 'r["state"] == "checking-in"' 3 \
   && until_st '"401" in (r["lastError"] or "")' 3; then
  ok "(14) a refused socket (HTTP 401 on the upgrade) leaves it checking in, and the status file says checking-in"
else bad "(14) status=$(cat "$STATUS")"; fi
ws normal; until_st 'r["state"] == "connected"' 8

# (15) a socket address that is not the gateway's shape is refused, and nothing connects to it
mode badaddress; reconnect_into normal; C0="$(count 'connect n=')"
if until_st '"not the gateway" in (r["lastError"] or "")' 6 && sleep 1 && [ "$(count 'connect n=')" = "$C0" ]; then
  ok "(15) a socket address that is not the gateway's own shape is not used"
else bad "(15) status=$(cat "$STATUS")"; fi
mode on; until_st 'r["state"] == "connected"' 8

# (16) machine commands switched off while connected: the socket closes at the next check-in. The reconnect's check-in is
# slowed (as on a busy runner, where the reconnect after the gone once came after the switch-off), so the test must wait
# for the new socket itself, never for a status file that still describes the old one. The slowing ends once the new
# socket is up: a check-in on the live socket blocks the supervisor's loop, and 0.4 s of it plus a ping gap would pass
# deadAfterSeconds and drop the socket before the switch-off is read.
printf '{"pingSeconds":0.2,"deadAfterSeconds":0.6,"checkInSeconds":0.4,"connectedCheckInSeconds":0.8,"reconnectAfterSeconds":[30,40]}' > "$GW/intervals.json"
printf 0.4 > "$GW/checkin-delay"; connected_again || bad "(16) the supervisor never opened a new socket after the gone"
rm -f "$GW/checkin-delay"; mode off
if until_st 'r["state"] == "off"' 5 && grep -q 'machine commands were switched off' "$LOG" && C0="$(count 'connect n=')" && sleep 1.5 \
   && [ "$(count 'connect n=')" = "$C0" ]; then
  ok "(16) switched off while connected: the next check-in learns it, the socket closes and none is opened again"
else bad "(16) status=$(cat "$STATUS") log=$(tail -3 "$LOG")"; fi
rm -f "$GW/intervals.json"

# (17) no ticket, key or secret is in the log, the status file, the process's arguments or environment
ARGS="$(ps -o command= -p "$SPID" 2>/dev/null)"; ENVS="$(ps eww -o command= -p "$SPID" 2>/dev/null)"
LEAK=""
for t in $(cat "$GW/tickets") "$KEY" "$SECRET" "$(python3 -c 'print("cd" * 32)')"; do
  grep -qF "$t" "$LOG" "$STATUS" && LEAK="$LEAK file:${t:0:6}"
  case "$ARGS$ENVS" in *"$t"*) LEAK="$LEAK proc:${t:0:6}" ;; esac
done
MODES="$(python3 -c 'import os,stat,sys; print(" ".join(oct(stat.S_IMODE(os.lstat(p).st_mode)) for p in sys.argv[1:]))' "$STATE_DIR" "$STATUS" "$LOG")"
if [ -z "$LEAK" ] && [ "$(wc -l < "$GW/tickets")" -ge 5 ] && [ "$MODES" = "0o700 0o600 0o600" ]; then
  ok "(17) no ticket, key, machine key or secret in the log, the status file, the arguments or the environment; the folder and files are owner-only"
else bad "(17) leak=$LEAK modes=$MODES"; fi

# (18) a 403 at check-in: the worker stops and the status file says removed
mode 403
if until_st 'r["state"] == "removed"' 5; then
  K0="$(count checkin)"; sleep 1.5
  if [ "$(count checkin)" = "$K0" ] && python3 "$MACHINE" supervisor status | grep -q "^CONNECTION: acme: removed, DevStride no longer takes this machine's key"; then
    ok "(18) a refused key (403) pauses the worker for half an hour: no more check-ins, and the status file says removed"
  else bad "(18) checkins kept coming: $K0 -> $(count checkin)"; fi
else bad "(18) status=$(cat "$STATUS")"; fi

# (19) SIGTERM ends it, after a last status write
kill "$SPID"; i=0; while kill -0 "$SPID" 2>/dev/null && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
if ! kill -0 "$SPID" 2>/dev/null && tail -1 "$LOG" | grep -q ' stopped$' && python3 "$MACHINE" supervisor status | grep -qx 'SUPERVISOR: not installed'; then
  ok "(19) SIGTERM stops it cleanly; status then reads not installed (and not running)"
else bad "(19) log=$(tail -2 "$LOG")"; fi

# (19b) the release backstop's round: with a repository added, the running supervisor runs the
# schedule's tick on its own thread and starts the session a START asks for (stand-in check and
# launcher, a short interval); the round's start is the one line it logs
git init -q "$WORK/bs-repo"; mkdir -p "$WORK/bs-repo/.claude"
printf '{"release": {"backstop": {"mode": "live"}}}\n' > "$WORK/bs-repo/.claude/ds-config.json"
printf '#!/bin/sh\necho %s\n' "'{\"verdict\": \"START\", \"reason\": \"r\", \"mode\": \"live\", \"claim\": {\"key\": \"acme/widgets@a\"}}'" > "$WORK/bs-check"
printf '#!/bin/sh\necho "$PWD" >> "%s/bs-launches"\n' "$WORK" > "$WORK/bs-launch"; chmod +x "$WORK/bs-check" "$WORK/bs-launch"
python3 "$ROOT/skills/machine/scripts/backstop-schedule.py" add "$WORK/bs-repo" >/dev/null
DEVSTRIDE_BACKSTOP_EVERY=0.3 DEVSTRIDE_BACKSTOP_CHECK="$WORK/bs-check" DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/bs-launch" \
  python3 "$SUP" run >/dev/null 2>&1 & SPID=$!; echo "$SPID" >> "$WORK/pids"
i=0; while [ ! -s "$WORK/bs-launches" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
sleep 1; kill "$SPID"; i=0; while kill -0 "$SPID" 2>/dev/null && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
python3 "$ROOT/skills/machine/scripts/backstop-schedule.py" remove "$WORK/bs-repo" >/dev/null
if [ "$(wc -l < "$WORK/bs-launches" 2>/dev/null | tr -d ' ')" = 1 ] && grep -q "BACKSTOP: .*bs-repo: started a release session" "$LOG"; then
  ok "(19b) the running supervisor runs the release backstop's round and starts one session for a START, logging it"
else bad "(19b) launches=$(cat "$WORK/bs-launches" 2>/dev/null) log=$(tail -3 "$LOG")"; fi

# (20) the pieces: backoff bounds, the gateway address rule, the intervals, the log cap
if OUT="$(python3 - "$SUP" "$WORK/logtest" <<'PY' 2>&1
import importlib.util, os, sys
os.environ["XDG_CACHE_HOME"] = sys.argv[2]
spec = importlib.util.spec_from_file_location("sup", sys.argv[1]); sup = importlib.util.module_from_spec(spec); spec.loader.exec_module(sup)
for attempt in list(range(1, 12)) + [1024, 1025, 100000]:
    top = min(60.0, 2.0 ** min(6, attempt - 1))
    for _ in range(200):
        d = sup.backoff(attempt)
        assert 0.5 * top <= d <= top, (attempt, d)
rule = sup.SOCKET_RULE
assert rule.match("wss://abc123.execute-api.us-east-1.amazonaws.com/prod")
for bad in ("ws://abc123.execute-api.us-east-1.amazonaws.com/prod", "wss://abc.execute-api.us-east-1.amazonaws.com.evil.test/prod",
            "wss://abc.example.com/prod", "wss://abc.execute-api.us-east-1.amazonaws.com/prod?x=1",
            "wss://abc.execute-api.us-east-1.amazonaws.com/a/b"):
    assert not rule.match(bad), bad
env = {}
assert sup.socket_address({"socket": {"url": "wss://abc.execute-api.us-east-1.amazonaws.com/prod", "ticket": "ab" * 32}}, env)[0] \
    == "wss://abc.execute-api.us-east-1.amazonaws.com/prod?ticket=" + "ab" * 32
assert sup.socket_address({"socket": {"url": "ws://127.0.0.1:1/test", "ticket": "ab" * 32}}, env)[0] is None, "the test address only under the tests-only URL"
assert sup.socket_address({"socket": {"url": "wss://abc.execute-api.us-east-1.amazonaws.com/prod", "ticket": "a&b"}}, env)[0] is None
i = sup.intervals_of({"intervals": {"pingSeconds": 0, "deadAfterSeconds": True, "checkInSeconds": 5, "reconnectAfterSeconds": [9, 3]}})
assert i == {"pingSeconds": 10, "deadAfterSeconds": 20, "checkInSeconds": 5, "connectedCheckInSeconds": 600,
             "reconnectAfterSeconds": [6000, 6900]}, i
for n in range(3000):
    sup.log("x" * 450, os.environ)
path = sup.log_path(os.environ)
assert os.path.getsize(path) <= sup.LOG_LIMIT and os.path.getsize(path + ".1") <= sup.LOG_LIMIT
assert sup.frame(1, b"hi")[1] & 0x80, "a client frame is masked"
PY
)"; then ok "(20) backoff stays inside 0.5–1 × (1 s doubling to 60), also after thousands of attempts; only the gateway's address shape is used; bad intervals fall back; the log is capped at 1 MB and rotated once"
else bad "(20) $OUT"; fi

# (21) the launcher: the newest trusted session record's copy, never a link or a file others may write,
#      else the copy recorded at install, else a wait and a log line
if OUT="$(python3 - "$LAUNCH" "$ROOT" "$WORK/launch" <<'PY' 2>&1
import importlib.util, json, os, sys, time
launch_file, root, base = sys.argv[1:4]
spec = importlib.util.spec_from_file_location("launch", launch_file); L = importlib.util.module_from_spec(spec); spec.loader.exec_module(L)
env = {"XDG_CACHE_HOME": os.path.join(base, "cache"), "XDG_CONFIG_HOME": os.path.join(base, "config"),
       "CLAUDE_CONFIG_DIR": os.path.join(base, "claude"), "DEVSTRIDE_SUPERVISOR_LAUNCH_WAIT": "0.05"}
def copy(name, cached=True):
    top = os.path.join(base, "claude", "plugins", "cache", "devstride", name) if cached else os.path.join(base, name)
    where = os.path.join(top, "skills", "machine", "scripts"); os.makedirs(where, exist_ok=True)
    open(os.path.join(where, "supervisor.py"), "w").close(); return top
older, newer, linked, loose = copy("older"), copy("newer"), copy("linked"), copy("loose")
installed, trial = copy("installed", cached=False), copy("trial", cached=False)
sessions = os.path.join(env["XDG_CACHE_HOME"], "devstride-plugin", "sessions"); os.makedirs(sessions, mode=0o700)
def record(name, root_, at, mode=0o600):
    path = os.path.join(sessions, name)
    with open(path, "w") as h: json.dump({"schema": 1, "root": root_, "at": at}, h)
    os.chmod(path, mode); return path
assert L.choose(env) is None
assert L.main(["start"], env) == 1
log = open(os.path.join(env["XDG_CACHE_HOME"], "devstride-plugin", "supervisor", "supervisor.log")).read()
assert "no plugin copy with a supervisor was found" in log, log
cfg = os.path.join(env["XDG_CONFIG_HOME"], "devstride-plugin"); os.makedirs(cfg, mode=0o700)
with open(os.path.join(cfg, "supervisor.json"), "w") as h: json.dump({"root": installed, "python": sys.executable}, h)
os.chmod(os.path.join(cfg, "supervisor.json"), 0o600)
assert L.choose(env) == installed, "the copy recorded at install when no record is usable"
record("a.json", older, 100); record("b.json", newer, 200)
record("c.json", "/nowhere/at/all", 900)
record("d.json", loose, 950, mode=0o666)
target = record("e.target", linked, 999); os.symlink(target, os.path.join(sessions, "e.json"))
assert L.choose(env) == newer, L.choose(env)
record("f.json", trial, 2000)
assert L.choose(env) == newer, "a --plugin-dir working copy never moves the service"
record("g.json", installed, 3000)
assert L.choose(env) == installed, "the copy recorded at install is followed though it is not in the cache"
os.chmod(sessions, 0o777)
assert L.choose(env) == installed, "a sessions folder others may write to is not read"
os.chmod(sessions, 0o700)
spec = importlib.util.spec_from_file_location("sup_moved", os.path.join(root, "skills", "machine", "scripts", "supervisor.py"))
S = importlib.util.module_from_spec(spec); spec.loader.exec_module(S)
me = S.Supervisor.__new__(S.Supervisor); me.environ = env
S.PLUGIN_ROOT = installed
assert me.moved() is False, "the copy the launcher chooses is not a move"
S.HERE = os.path.join(base, "removed", "skills", "machine", "scripts")
assert me.moved() is True, "a supervisor whose own copy was removed leaves, so the launcher starts the copy it chooses"
PY
)"; then ok "(21) the launcher picks the newest trusted record's installed copy (or the one recorded at install), ignores a working copy, a link, a file others may write and a copy with no supervisor, falls back to the installed copy, and waits with a log line when there is none; a supervisor whose own copy was removed leaves"
else bad "(21) $OUT"; fi

# (22) install --dry-run prints the LaunchAgent and the unit file exactly (the installer's search path
# included: the backstop the service runs starts git, gh and Claude Code), and writes nothing
L_PATH="$CONF/supervisor-launcher.py"
EXPECT_PLIST="WOULD WRITE: $HOME/Library/LaunchAgents/com.devstride.plugin.supervisor.plist
<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<!-- devstride-plugin supervisor: managed. Written by /devstride:machine supervisor install; /devstride:machine supervisor remove deletes it. -->
<plist version=\"1.0\">
<dict>
  <key>Label</key>
  <string>com.devstride.plugin.supervisor</string>
  <key>ProgramArguments</key>
  <array>
    <string>$PY</string>
    <string>$L_PATH</string>
    <string>start</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>XDG_CONFIG_HOME</key>
    <string>$XDG_CONFIG_HOME</string>
    <key>XDG_CACHE_HOME</key>
    <string>$XDG_CACHE_HOME</string>
    <key>CLAUDE_CONFIG_DIR</key>
    <string>$CLAUDE_CONFIG_DIR</string>
    <key>PATH</key>
    <string>$PATH</string>
  </dict>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>ThrottleInterval</key>
  <integer>10</integer>
  <key>ProcessType</key>
  <string>Background</string>
  <key>StandardOutPath</key>
  <string>/dev/null</string>
  <key>StandardErrorPath</key>
  <string>/dev/null</string>
</dict>
</plist>
END: $HOME/Library/LaunchAgents/com.devstride.plugin.supervisor.plist
WOULD RUN: launchctl bootout gui/$(id -u)/com.devstride.plugin.supervisor
WOULD RUN: launchctl bootstrap gui/$(id -u) $HOME/Library/LaunchAgents/com.devstride.plugin.supervisor.plist"
EXPECT_UNIT="WOULD WRITE: $XDG_CONFIG_HOME/systemd/user/devstride-plugin-supervisor.service
# devstride-plugin supervisor: managed. Written by /devstride:machine supervisor install; /devstride:machine supervisor remove deletes it.
[Unit]
Description=DevStride plugin supervisor (keeps this machine connected to DevStride)
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
ExecStart=\"$PY\" \"$L_PATH\" start
Restart=always
RestartSec=5
KillMode=process
Environment=\"XDG_CONFIG_HOME=$XDG_CONFIG_HOME\"
Environment=\"XDG_CACHE_HOME=$XDG_CACHE_HOME\"
Environment=\"CLAUDE_CONFIG_DIR=$CLAUDE_CONFIG_DIR\"
Environment=\"PATH=$PATH\"

[Install]
WantedBy=default.target
END: $XDG_CONFIG_HOME/systemd/user/devstride-plugin-supervisor.service
WOULD RUN: systemctl --user daemon-reload
WOULD RUN: systemctl --user enable --now devstride-plugin-supervisor.service
WOULD RUN: systemctl --user restart devstride-plugin-supervisor.service
TO STAY CONNECTED WITH NOBODY LOGGED IN, RUN YOURSELF: loginctl enable-linger $(python3 -c 'import getpass; print(getpass.getuser())')"
D1="$(python3 "$MACHINE" supervisor install --dry-run --platform darwin 2>&1)"; R1=$?
D2="$(python3 "$MACHINE" supervisor install --dry-run --platform linux 2>&1)"; R2=$?
HEAD="WOULD WRITE: $L_PATH (from $SCRIPTS/supervisor-launcher.py)
WOULD WRITE: $CONF/supervisor.json (root $ROOT, python $PY)"
if [ "$R1" = 0 ] && [ "$R2" = 0 ] && [ "$D1" = "$HEAD
$EXPECT_PLIST" ] && [ "$D2" = "$HEAD
$EXPECT_UNIT" ] && [ ! -e "$L_PATH" ] && [ ! -e "$CONF/supervisor.json" ] && [ ! -e "$HOME/Library" ] && [ ! -e "$XDG_CONFIG_HOME/systemd" ]; then
  ok "(22) install --dry-run prints the LaunchAgent and the systemd unit exactly, with the commands, and writes nothing"
else bad "(22) rc=$R1/$R2"; diff <(printf '%s\n' "$HEAD" "$EXPECT_PLIST") <(printf '%s\n' "$D1") | head -10; diff <(printf '%s\n' "$HEAD" "$EXPECT_UNIT") <(printf '%s\n' "$D2") | head -10; fi
if command -v plutil >/dev/null 2>&1; then
  printf '%s\n' "$D1" | sed -n '/^<?xml/,/^<\/plist>/p' > "$WORK/s.plist"
  if plutil -lint "$WORK/s.plist" >/dev/null; then ok "(22b) the LaunchAgent is a valid property list"; else bad "(22b) $(plutil -lint "$WORK/s.plist")"; fi
fi

# (22c) Windows: install --dry-run prints the task definition exactly, every command, the fallback
# entry and its start, writes nothing, and the definition is well-formed XML
PYW="$(dirname "$PY")\\pythonw.exe"
TN="DevStridePluginSupervisor-pat_1-$(python3 -c 'import hashlib; print(hashlib.sha256(b"pat 1").hexdigest()[:8])')"
EXPECT_WIN="WOULD WRITE: $L_PATH (from $SCRIPTS/supervisor-launcher.py)
WOULD WRITE: $CONF/supervisor.json (root $ROOT, python $PY)
WOULD RECORD ENVIRONMENT: CLAUDE_CONFIG_DIR=$CLAUDE_CONFIG_DIR
WOULD RECORD ENVIRONMENT: XDG_CACHE_HOME=$XDG_CACHE_HOME
WOULD RECORD ENVIRONMENT: XDG_CONFIG_HOME=$XDG_CONFIG_HOME
WOULD WRITE: $CONF/devstride-plugin-supervisor.task.xml
<?xml version=\"1.0\" encoding=\"UTF-16\"?>
<!-- devstride-plugin supervisor: managed. Written by /devstride:machine supervisor install; /devstride:machine supervisor remove deletes it. -->
<Task version=\"1.2\" xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">
  <RegistrationInfo>
    <Description>Keeps this computer connected to DevStride while you are signed in (the DevStride plugin's supervisor).</Description>
  </RegistrationInfo>
  <Triggers>
    <LogonTrigger>
      <Repetition><Interval>PT5M</Interval></Repetition>
      <Enabled>true</Enabled>
      <UserId>HOST\\pat 1</UserId>
    </LogonTrigger>
    <TimeTrigger>
      <Repetition><Interval>PT5M</Interval></Repetition>
      <StartBoundary>2000-01-01T00:00:00</StartBoundary>
      <Enabled>true</Enabled>
    </TimeTrigger>
  </Triggers>
  <Principals>
    <Principal id=\"Author\">
      <UserId>HOST\\pat 1</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>LeastPrivilege</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>true</Hidden>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
  </Settings>
  <Actions Context=\"Author\">
    <Exec>
      <Command>$PYW</Command>
      <Arguments>&quot;$L_PATH&quot; start</Arguments>
    </Exec>
  </Actions>
</Task>
END: $CONF/devstride-plugin-supervisor.task.xml
WOULD RUN: schtasks /End /TN $TN
WOULD RUN: schtasks /Create /TN $TN /XML $CONF/devstride-plugin-supervisor.task.xml /F
WOULD RUN: schtasks /Run /TN $TN
IF WINDOWS REFUSES THE TASK, WOULD RUN: reg add HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run /v DevStridePluginSupervisor /t REG_SZ /d \"$PYW\" \"$L_PATH\" start /f
IF WINDOWS REFUSES THE TASK, WOULD START (not from a terminal run as administrator): \"$PYW\" \"$L_PATH\" start"
D3="$(USERDOMAIN=HOST USERNAME='pat 1' python3 "$MACHINE" supervisor install --dry-run --platform windows 2>&1)"; R3=$?
if [ "$R3" = 0 ] && [ "$D3" = "$EXPECT_WIN" ] && [ ! -e "$CONF/devstride-plugin-supervisor.task.xml" ] && [ ! -e "$L_PATH" ] \
   && printf '%s\n' "$D3" | sed -n '/^<?xml/,/^<\/Task>/p' | sed 's/encoding="UTF-16"/encoding="UTF-8"/' | python3 -c 'import sys, xml.dom.minidom as m; m.parseString(sys.stdin.buffer.read())'; then
  ok "(22c) on Windows install --dry-run prints the task definition exactly (well-formed), its three commands and the fallback, and writes nothing"
else bad "(22c) rc=$R3"; diff <(printf '%s\n' "$EXPECT_WIN") <(printf '%s\n' "$D3") | head -12; fi

# (23) Windows is a supported system: no "not available" line; the hook's typed line and the remove guard
if OUT="$(python3 - "$MACHINE" "$ROOT/hooks/presence.py" "$WORK" <<'PY' 2>&1
import importlib.util, os, sys
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
machine = load("machine_t", sys.argv[1])
assert not hasattr(machine, "NOT_ON_WINDOWS") and "windows" in machine.SYSTEMS
assert machine.supervisor_install(system="plan9") == ("DevStride: the supervisor is not available on this system.", 0)
# remove touches nothing that lacks the managed marker
os.environ["HOME"] = os.path.join(sys.argv[3], "rm-home")
unit = machine.service_path("linux", os.environ)
os.makedirs(os.path.dirname(unit)); open(unit, "w").write("[Unit]\nmine\n")
line, code = machine.supervisor_remove(system="linux")
assert code == 2 and os.path.exists(unit) and "left as it is" in line, line
os.remove(unit)
assert machine.supervisor_remove(system="linux") == ("DevStride: the supervisor was not installed on this machine.", 0)
presence = load("presence_t", sys.argv[2])
rule = presence.MACHINE_COMMAND
for typed, word in (("/devstride:machine supervisor install", "supervisor install"), ("  /devstride:machine supervisor  remove", "supervisor  remove"),
                    ("/devstride:machine enroll", "enroll")):
    assert rule.match(typed) and rule.match(typed).group(1) == word, typed
for typed in ("/devstride:machine supervisor status", "please /devstride:machine supervisor install", "/devstride:machine supervisor installs",
              "/devstride:machine supervisor"):
    assert not rule.match(typed), typed
PY
)"; then ok "(23) Windows is supported and another system is told it is not; remove never deletes a file without the managed marker; the hook starts only a whole typed supervisor install or remove"
else bad "(23) $OUT"; fi

# (24) the hook, in a session nobody is at, starts nothing and says so
OUT="$(python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"UserPromptSubmit","session_id":"s24","cwd":sys.argv[1],"prompt":"/devstride:machine supervisor install"}))' "$WORK" \
  | DEVSTRIDE_UNATTENDED=1 python3 "$ROOT/hooks/presence.py" hook 2>&1)"
if printf '%s' "$OUT" | grep -q 'needs a person at this session, and this session runs with nobody at it, so nothing was started' \
   && [ ! -e "$CONF/supervisor.json" ]; then
  ok "(24) a typed supervisor install in a session nobody is at starts nothing and says so"
else bad "(24) $OUT"; fi

# (25) commands: each is checked before it acts, acts at most once, and every result is posted
mode on; ws normal
PRES="$XDG_CACHE_HOME/devstride-plugin/presence"; mkdir -p "$PRES"; chmod 700 "$PRES"; echo '{}' > "$PRES/sess-a.json"
cat > "$GW/commands.json" <<'JSON'
[{"id": "c1", "sequence": 1, "type": "stop-session", "sessionId": "sess-a",
  "payload": {"sessionId": "sess-a", "stopId": "stop-1", "by": "Pat Lee", "at": "2026-01-02T03:04:05.000Z", "reason": "wrong branch", "scope": "session"}},
 {"id": "c2", "sequence": 2, "type": "rename-session", "payload": {"sessionId": "sess-x", "name": "nobody", "at": "2026-01-02T03:04:05.000Z"}},
 {"id": "c3", "sequence": 3, "type": "rename-session", "sessionId": "sess-a", "payload": {"sessionId": "sess-a", "name": "release driver", "at": "2026-01-02T03:04:06.000Z"}},
 {"id": "c4", "sequence": 4, "type": "rename-session", "badsig": true, "payload": {"sessionId": "sess-a", "name": "forged", "at": "2026-01-02T03:04:07.000Z"}},
 {"id": "c5", "sequence": 5, "type": "rename-session", "expiresInSeconds": -5, "payload": {"sessionId": "sess-a", "name": "late", "at": "2026-01-02T03:04:08.000Z"}},
 {"id": "c6", "sequence": 6, "type": "not-a-command", "payload": {"x": 1}}]
JSON
python3 "$SUP" run --once >/dev/null 2>&1
STOPREC="$XDG_CACHE_HOME/devstride-plugin/stop/sess-a.json"; RENAMEREC="$XDG_CACHE_HOME/devstride-plugin/session-title/sess-a.request.json"
SEQ="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["sequence"], d["id"], d["status"], d["code"])' "$STATE_DIR/sequence-machine-1.json" 2>&1)"
if grep -q 'result id=c1 status=done code=kept session=sess-a' "$EV" && grep -q 'result id=c2 status=failed code=unknown-session' "$EV" \
   && grep -q 'result id=c3 status=done code=kept session=sess-a' "$EV" && grep -q 'result id=c4 status=failed code=bad-signature' "$EV" \
   && grep -q 'result id=c5 status=failed code=expired' "$EV" && grep -q 'result id=c6 status=failed code=unsupported-command' "$EV" \
   && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["id"] == "stop-1" and d["by"] == "Pat Lee" and d["reason"] == "wrong branch" and d["acknowledged"] is True, d' "$STOPREC" \
   && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["name"] == "release driver", d' "$RENAMEREC" \
   && [ "$SEQ" = "3 c3 done kept" ] && [ "$(stat -c %a "$STATE_DIR/sequence-machine-1.json" 2>/dev/null || stat -f %Lp "$STATE_DIR/sequence-machine-1.json")" = 600 ]; then
  ok "(25a) a stop and a rename for this machine's session are kept and settled done; another machine's session, a forged signature, a late command and an unknown type are each settled failed with their code, and nothing else runs"
else bad "(25a) seq=$SEQ events=$(grep result "$EV")"; fi
# handed out again after acting (the supervisor died before posting): the stored result is posted, nothing runs twice
rm -f "$RENAMEREC"
cat > "$GW/commands.json" <<'JSON'
[{"id": "c3", "sequence": 3, "type": "rename-session", "again": true, "sessionId": "sess-a", "payload": {"sessionId": "sess-a", "name": "release driver", "at": "2026-01-02T03:04:06.000Z"}},
 {"id": "c7", "sequence": 2, "type": "rename-session", "payload": {"sessionId": "sess-a", "name": "older", "at": "2026-01-02T03:04:09.000Z"}}]
JSON
R0="$(count 'result id=c3 status=done code=kept')"
python3 "$SUP" run --once >/dev/null 2>&1
if [ "$(count 'result id=c3 status=done code=kept')" = $((R0 + 1)) ] && [ ! -e "$RENAMEREC" ] && grep -q 'result id=c7 status=failed code=replayed' "$EV" \
   && [ "$(st 'r["lastCommand"]["type"], r["lastCommand"]["status"], r["lastCommand"]["code"]')" = "('rename-session', 'failed', 'replayed')" ] \
   && [ "$(python3 -c 'import sys,time; sys.path.insert(0, sys.argv[1]); import machine; print(machine.command_line({"organizationSlug": "acme", "lastCommand": {"type": "rename-session", "at": time.time() - 5, "status": "failed", "code": "replayed"}}, time.time()))' "$SCRIPTS")" = "COMMAND: acme: last command a rename, 5 s ago, not done (replayed)" ]; then
  ok "(25b) a command handed out again has its stored result posted and does not run again; an older sequence is refused as replayed; status names the last command"
else bad "(25b) events=$(grep result "$EV" | tail -3) status=$(cat "$STATUS")"; fi
rm -f "$GW/commands.json"

# (26) the signature rule's known answer, the same one the server's own test pins
if OUT="$(python3 - "$SCRIPTS" <<'PY' 2>&1
import hashlib, hmac, os, sys
sys.path[:0] = [sys.argv[1], os.path.join(sys.argv[1], "../../build-item/scripts")]
import commands
secret, machine = "0123456789abcdef" * 4, "5f0c2b2a-6d3e-4f6b-9a51-0c4e8f1d2a77"
key = hmac.new(secret.encode(), ("v1:" + machine).encode(), hashlib.sha256).hexdigest()
assert key == "ba74bf2ecb5777a65cd2c7bf74e1544849ab16f07237b90c0b06a6315d1f2adb", key
command = {"id": "cmd-1", "organizationId": "org-1", "machineId": machine, "sequence": 7, "type": "rename-session",
           "expiresAt": 1795896000000,
           "payload": '{"at":"2026-11-28T20:00:00.000Z","name":"release driver","sessionId":"s-1"}',
           "signature": "397017f3aa9218d5b1ea120a0c1020439283e1d127747c5bd4b85f4bd1099c35"}
assert commands.payload_digest(command["payload"]) == "ce369d4edcb6a418950d509c2cf065fcc925094ee49f68cf0d26653b4d07eb4c"
assert commands.signed(command, key)
for name, value in (("id", "cmd-2"), ("sequence", 8), ("expiresAt", 1795896000001), ("payload", "{}"), ("machineId", "other"),
                    ("sequence", True), ("expiresAt", "1795896000000"), ("signature", None)):
    assert not commands.signed(dict(command, **{name: value}), key), name
assert not commands.signed(command, "ab" * 32) and not commands.signed(command, "not-hex") and not commands.signed(command, None)
PY
)"; then ok "(26) the signature rule reproduces the server's known answer, and any changed field, a wrong key or a malformed field fails it"
else bad "(26) $OUT"; fi

exit "$FAIL"
