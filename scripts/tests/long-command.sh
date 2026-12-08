#!/bin/bash
# scripts/tests/long-command.sh — skills/run-workflow/scripts/long_command.py: the one way a step
# runs a long check and waits for it. A command is started once, waited on by its own supervisor's
# lock (never by a search of the process list), bounded by a limit, and stopped on request; the
# same request attaches. Every command here is a `sleep` or an `echo` in a throwaway repository.
#
#   bash scripts/tests/long-command.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
H="$ROOT/skills/run-workflow/scripts/long_command.py"
WORK="$(mktemp -d)" || exit 1
[ -n "$WORK" ] && [ -d "$WORK" ] || exit 1
WORK="$(cd "$WORK" && pwd -P)" || exit 1
case "$WORK" in /*/*) ;; *) echo "FAIL long-command.sh (no temporary directory)"; exit 1 ;; esac
export XDG_CACHE_HOME="$WORK/cache" PYTHONDONTWRITEBYTECODE=1
FAILS=0
ok() { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; FAILS=$((FAILS + 1)); }
cleanup() {
  for f in "$WORK"/*.json; do [ -e "$f" ] && python3 -B "$H" stop < "$f" >/dev/null 2>&1; done
  rm -rf "$WORK"
}
trap cleanup EXIT

REPO="$WORK/repo"; mkdir -p "$REPO/.claude"; git -C "$REPO" init -q
cat > "$REPO/.claude/ds-config.json" <<'JSON'
{"verify": {"typecheck": "echo checked; exit 0", "test": "sleep 60", "slow": "sleep 2; echo done-slow", "slower": "sleep 4; echo done-slow",
            "red": "echo broken; exit 7", "tree": "sh -c 'sleep 60' & sleep 60", "list": ["sleep 61"],
            "_readme": "sleep 62"},
 "preShipChecks": [{"name": "p", "command": "echo pre-ship"}], "_note": "echo prose"}
JSON
cd "$REPO" || exit 1
req() { printf '%s' "$2" > "$WORK/$1.json"; }
run() { OUT="$(python3 -B "$H" run < "$WORK/$1.json" 2>&1)"; RC=$?; }
stop() { OUT="$(python3 -B "$H" stop < "$WORK/$1.json" 2>&1)"; RC=$?; }
first() { printf '%s' "$OUT" | head -1; }
# the process id of the command started last (the newest record, never the largest id)
child() { python3 -c 'import json,glob,os,sys; ps=sorted(glob.glob(sys.argv[1] + "/devstride-plugin/long-commands/*.child"), key=os.path.getmtime); print(json.load(open(ps[-1])).get("pid", 0) if ps else 0)' "$XDG_CACHE_HOME"; }
# kill one process by its id, never a group: an id of 0 or 1 (no record found) is refused
killpid() { case "$1" in ''|0|1|*[!0-9]*) return 1 ;; esac; kill -9 "$1" 2>/dev/null; }
logof() { OUT="$(python3 -B "$H" log < "$WORK/$1.json" 2>&1)"; RC=$?; }

# (1) a short command: its own status and the end of its log, the verdict first and last
req quick '{"command": "echo checked; exit 0", "runId": "r1", "stepId": "s", "attempt": 1, "waitSeconds": 20}'
run quick
if [ "$RC" -eq 0 ] && first | grep -q '^EXITED 0 after' && printf '%s' "$OUT" | grep -q '^checked$' \
   && [ "$(printf '%s' "$OUT" | tail -1 | cut -c1-8)" = "EXITED 0" ]; then ok "(1) a short command answers EXITED 0 with the end of its log"
else bad "(1) rc=$RC out=$OUT"; fi

# (2) a failing command: its own status, exit 1
req red '{"command": "echo broken; exit 7", "runId": "r1", "waitSeconds": 20}'
run red
if [ "$RC" -eq 1 ] && first | grep -q '^EXITED 7 after' && printf '%s' "$OUT" | grep -q '^broken$'; then ok "(2) a failing command answers EXITED with its own status"
else bad "(2) rc=$RC out=$OUT"; fi

# (3) still running: RUNNING, exit 3, and nothing of the log that could be read as a result; the
#     same request attaches and is never started twice; once it ends, the next call gives the result
req slow '{"command": "sleep 2; echo done-slow", "runId": "r1", "waitSeconds": 1}'
run slow; A="$RC"; LA="$(first)"; NA="$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
TRIES=0; while [ "$RC" -eq 3 ] && [ "$TRIES" -lt 10 ]; do run slow; TRIES=$((TRIES + 1)); done
LOG="$(printf '%s\n' "$OUT" | sed -n 's/^log: //p')"; RAN="$(grep -c '^done-slow$' "$LOG" 2>/dev/null)"
if [ "$A" -eq 3 ] && printf '%s' "$LA" | grep -q '^RUNNING .*NOT FINISHED' && [ "$NA" = 1 ] && [ "$RC" -eq 0 ] \
   && first | grep -q '^EXITED 0' && ! first | grep -q 'recorded earlier' && [ "$RAN" = 1 ]; then
  ok "(3) a running command answers RUNNING (exit 3, one line); the same request attaches, never starting it twice; its end is then EXITED"
else bad "(3) first=$A line=$LA lines=$NA last=$RC ran=$RAN out=$OUT"; fi

# (4) a finished result is replayed for the same step and tree, and says so; another tree runs again
run slow
REPLAY="$(first)"
req slow2 '{"command": "sleep 2; echo done-slow", "runId": "r1", "tree": "abc", "waitSeconds": 1}'
run slow2
if printf '%s' "$REPLAY" | grep -q 'recorded earlier; not run again' && [ "$RC" -eq 3 ]; then ok "(4) the same step and tree replays its result and says so; a changed tree runs again"
else bad "(4) replay=$REPLAY other=$RC"; fi

# (5) fresh runs a finished command again; outside a workflow run a finished result is never replayed
req fresh '{"command": "echo checked; exit 0", "runId": "r1", "stepId": "s", "attempt": 1, "waitSeconds": 20, "fresh": true}'
run fresh; F="$(first)"
req norun '{"command": "echo checked; exit 0", "waitSeconds": 20}'
run norun; run norun
if printf '%s' "$F" | grep -q '^EXITED 0' && ! printf '%s' "$F" | grep -q 'recorded earlier' && ! first | grep -q 'recorded earlier'; then
  ok "(5) fresh runs it again; with no run id a finished result is never replayed"
else bad "(5) fresh=$F norun=$(first)"; fi

# (6) only a command the config names as a check runs: prose, notes and anything else are refused
N=0
for c in 'echo prose' 'sleep 62' 'rm -rf /tmp/nothing' 'echo checked'; do
  req refuse "$(python3 -c 'import json,sys; print(json.dumps({"command": sys.argv[1], "waitSeconds": 5}))' "$c")"
  run refuse; [ "$RC" -eq 2 ] && first | grep -q '^ERROR: this command is not one the repository' && N=$((N + 1))
done
req list '{"command": "sleep 61", "runId": "r1", "waitSeconds": 1}'; run list; L="$RC"; stop list
req pre '{"command": "echo pre-ship", "waitSeconds": 20}'; run pre
if [ "$N" = 4 ] && [ "$L" -eq 3 ] && [ "$RC" -eq 0 ]; then ok "(6) only verify values and pre-ship commands run; notes, prose and other commands are refused"
else bad "(6) refused=$N list=$L preship=$RC"; fi

# (7) the command is killed from outside: the wait ends by itself with its status, and another
#     process whose command line holds the same text does not keep it alive
req killed '{"command": "sleep 60", "runId": "r1", "waitSeconds": 1}'
run killed; PID="$(child)"
# two bystanders, one of them named exactly like the command
{ bash -c 'exec -a "sleep 60" sleep 45' & DECOY=$!; ( sleep 45 ) & DECOY2=$!; disown -a; } 2>/dev/null
sleep 0.3; LOOKALIKE=no; kill -0 "$DECOY" 2>/dev/null && ps -o command= -p "$DECOY" | grep -q '^sleep 60' && LOOKALIKE=yes
killpid "$PID"
req killed '{"command": "sleep 60", "runId": "r1", "waitSeconds": 20}'
START=$(date +%s); run killed; TOOK=$(( $(date +%s) - START ))
kill "$DECOY" "$DECOY2" 2>/dev/null
if [ "$RC" -eq 1 ] && first | grep -q '^EXITED 137 after' && [ "$TOOK" -lt 10 ] && [ "$LOOKALIKE" = yes ]; then ok "(7) a command killed from outside ends the wait at once, whatever else on the machine looks like it"
else bad "(7) rc=$RC took=${TOOK}s lookalike=$LOOKALIKE out=$OUT"; fi

# (8) the supervisor vanishes: the wait answers GONE and stops what the command left running
req gone '{"command": "sleep 60", "runId": "r2", "waitSeconds": 1}'
run gone; PID="$(child)"
SUP="$(ps -o ppid= -p "$PID" | tr -d ' ')"
killpid "$SUP"
req gone '{"command": "sleep 60", "runId": "r2", "waitSeconds": 20}'
run gone; sleep 1
if [ "$RC" -eq 1 ] && first | grep -q '^GONE' && ! kill -0 "$PID" 2>/dev/null; then ok "(8) a vanished supervisor answers GONE, and the command it left is stopped"
else bad "(8) rc=$RC alive=$(kill -0 "$PID" 2>/dev/null && echo yes || echo no) out=$OUT"; fi

# (9) the limit passes: DEADLINE, and the command is stopped
req limit '{"command": "sleep 60", "runId": "r3", "waitSeconds": 1, "deadlineSeconds": 2}'
run limit; PID="$(child)"
req limit '{"command": "sleep 60", "runId": "r3", "waitSeconds": 20, "deadlineSeconds": 2}'
run limit; sleep 1
if [ "$RC" -eq 1 ] && first | grep -q '^DEADLINE after' && ! kill -0 "$PID" 2>/dev/null; then ok "(9) past its limit the command is stopped and the answer is DEADLINE"
else bad "(9) rc=$RC out=$OUT"; fi

# (10) stop ends the command and everything it started, only that command, and is safe to repeat
req tree '{"command": "sh -c '"'"'sleep 60'"'"' & sleep 60", "runId": "r4", "waitSeconds": 1}'
req other '{"command": "sleep 60", "runId": "r4", "waitSeconds": 1}'
run tree; PID="$(child)"; run other
KIDS="$(pgrep -g "$PID" 2>/dev/null | wc -l | tr -d ' ')"
stop tree; S1="$(first)"; stop tree; S2="$(first)"; sleep 1
LEFT="$(pgrep -g "$PID" 2>/dev/null | wc -l | tr -d ' ')"
run tree; T="$(first)"; run other; O="$RC"; stop other
if [ "$KIDS" -ge 2 ] && [ "$S1" = "STOPPED 1" ] && printf '%s' "$S2" | grep -q '^STOPPED 0' && [ "$LEFT" = 0 ] \
   && printf '%s' "$T" | grep -q '^STOPPED' && [ "$O" -eq 3 ]; then ok "(10) stop ends that command and what it started, leaves another running, and repeats safely"
else bad "(10) kids=$KIDS s1=$S1 s2=$S2 left=$LEFT after=$T other=$O"; fi

# (13) outside a workflow run, a result that arrived between two calls is given once, and the
#      command is not started again to get it; the call after that runs it afresh
req gap '{"command": "sleep 2; echo done-slow", "waitSeconds": 1}'
run gap; A="$RC"; sleep 3; run gap; B="$RC"; LB="$(first)"
LOG="$(printf '%s\n' "$OUT" | sed -n 's/^log: //p')"; RAN="$(grep -c '^done-slow$' "$LOG" 2>/dev/null)"
run gap; C="$RC"; stop gap
if [ "$A" -eq 3 ] && [ "$B" -eq 0 ] && printf '%s' "$LB" | grep -q '^EXITED 0' && [ "$RAN" = 1 ] && [ "$C" -eq 3 ]; then
  ok "(13) with no run id, a result that arrived between two calls is given once, never rerun to get it"
else bad "(13) first=$A second=$B line=$LB ran=$RAN third=$C"; fi

# (14) stop also ends what ignores a polite request; a command that ends leaves nothing it started
python3 - "$REPO/.claude/ds-config.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
c["verify"]["stubborn"] = "sh -c 'trap \"\" TERM; sleep 60' & sleep 60"
c["verify"]["leaves"] = "sh -c 'sleep 60' & echo started"
c["verify"]["loud"] = "i=0; while [ $i -lt 300 ]; do echo line-$i; i=$((i+1)); done; exit 4"
json.dump(c, open(sys.argv[1], "w"))
PY
req stubborn "$(python3 -c 'import json; print(json.dumps({"command": "sh -c '"'"'trap \"\" TERM; sleep 60'"'"' & sleep 60", "runId": "r5", "waitSeconds": 1}))')"
run stubborn; PID="$(child)"; stop stubborn; sleep 1
LEFT="$(pgrep -g "$PID" 2>/dev/null | wc -l | tr -d ' ')"
req leaves "$(python3 -c 'import json; print(json.dumps({"command": "sh -c '"'"'sleep 60'"'"' & echo started", "runId": "r5", "waitSeconds": 20}))')"
run leaves; PID2="$(child)"; sleep 1
LEFT2="$(pgrep -g "$PID2" 2>/dev/null | wc -l | tr -d ' ')"
if [ "$LEFT" = 0 ] && [ "$RC" -eq 0 ] && [ "$LEFT2" = 0 ]; then ok "(14) stop ends a process that ignores a polite request, and a finished command leaves nothing it started"
else bad "(14) stubborn-left=$LEFT rc=$RC leaves-left=$LEFT2"; fi

# (15) a command nobody waits on is stopped by its own supervisor, and says so to a later caller
req idle '{"command": "sleep 60", "runId": "r6", "waitSeconds": 1}'
LONG_COMMAND_IDLE_SECONDS=2 python3 -B "$H" run < "$WORK/idle.json" >/dev/null 2>&1; PID="$(child)"
sleep 5; ALIVE=no; kill -0 "$PID" 2>/dev/null && ALIVE=yes
run idle
if [ "$ALIVE" = no ] && [ "$RC" -eq 1 ] && first | grep -q '^STOPPED — nobody waited'; then ok "(15) a command nobody waits on is stopped by itself and answers STOPPED"
else bad "(15) alive=$ALIVE rc=$RC out=$(first)"; fi

# (16) log gives more of the log than a verdict does, through the helper
req loud "$(python3 -c 'import json; print(json.dumps({"command": "i=0; while [ $i -lt 300 ]; do echo line-$i; i=$((i+1)); done; exit 4", "runId": "r7", "waitSeconds": 20}))')"
run loud; SHORT="$(printf '%s\n' "$OUT" | grep -c '^line-')"
req loudlog "$(python3 -c 'import json; print(json.dumps({"command": "i=0; while [ $i -lt 300 ]; do echo line-$i; i=$((i+1)); done; exit 4", "runId": "r7", "lines": 250}))')"
logof loudlog; LONG="$(printf '%s\n' "$OUT" | grep -c '^line-')"
if [ "$SHORT" = 40 ] && [ "$LONG" = 250 ] && [ "$RC" -eq 0 ]; then ok "(16) log returns as many lines as asked, where the verdict carries the last forty"
else bad "(16) short=$SHORT long=$LONG rc=$RC"; fi

# (17) fresh may stay in the request while the line is repeated: it attaches to a running command,
#      gives a result nobody has had yet, and only then runs again
req again '{"command": "sleep 4; echo done-slow", "runId": "r8", "waitSeconds": 1, "fresh": true}'
run again; A="$RC"; run again; [ "$RC" -eq 3 ] || A="second call $RC"
TRIES=0; while [ "$RC" -eq 3 ] && [ "$TRIES" -lt 10 ]; do sleep 1; run again; TRIES=$((TRIES + 1)); done
C="$RC"; LC="$(first)"; LOG="$(printf '%s\n' "$OUT" | sed -n 's/^log: //p')"; RAN="$(grep -c '^done-slow$' "$LOG" 2>/dev/null)"
run again; D="$RC"; stop again
if [ "$A" = 3 ] && [ "$C" -eq 0 ] && printf '%s' "$LC" | grep -q '^EXITED 0' && [ "$RAN" = 1 ] && [ "$D" -eq 3 ]; then
  ok "(17) with fresh left in the request, a running command is attached to and its result is given once before it runs again"
else bad "(17) first=$A result=$C line=$LC ran=$RAN after=$D"; fi

# (18) stop gives a command time to clean up before ending what is left of it: in the leading
#      shell, and in a process the leading shell started (the shape of a real test command)
python3 - "$REPO/.claude/ds-config.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
c["verify"]["tidy"] = "trap 'sleep 2; echo cleaned > cleaned.txt; exit 0' TERM; sleep 60 & wait"
c["verify"]["tidychild"] = "cd . && bash -c 'trap \"sleep 2; echo cleaned > cleaned-child.txt; exit 0\" TERM; sleep 60 & wait'"
json.dump(c, open(sys.argv[1], "w"))
PY
rm -f "$REPO/cleaned.txt" "$REPO/cleaned-child.txt"
req tidy "$(python3 - "$REPO/.claude/ds-config.json" <<'PY'
import json, sys
print(json.dumps({"command": json.load(open(sys.argv[1]))["verify"]["tidy"], "runId": "r9", "waitSeconds": 1}))
PY
)"
req tidychild "$(python3 - "$REPO/.claude/ds-config.json" <<'PY'
import json, sys
print(json.dumps({"command": json.load(open(sys.argv[1]))["verify"]["tidychild"], "runId": "r9", "waitSeconds": 1}))
PY
)"
run tidy; T0="$(date +%s)"; stop tidy
KT="$(python3 - "$H" "$REPO" "$WORK/tidy.json" <<'PY'
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("lc", sys.argv[1]); lc = importlib.util.module_from_spec(spec); spec.loader.exec_module(lc)
print(lc.key_of(json.load(open(sys.argv[3])), sys.argv[2]))
PY
)"
while ps -eo command | grep -q "[l]ong_command.py _supervise $KT" && [ $(( $(date +%s) - T0 )) -lt 12 ]; do sleep 0.2; done
SUPGONE=$(( $(date +%s) - T0 ))
run tidychild; PID="$(child)"; stop tidychild; sleep 4
LEFT="$(pgrep -g "$PID" 2>/dev/null | wc -l | tr -d ' ')"
if [ -f "$REPO/cleaned.txt" ] && [ -f "$REPO/cleaned-child.txt" ] && [ "$LEFT" = 0 ] && [ "$SUPGONE" -le 5 ]; then ok "(18) a stopped command and what it started get their few seconds to clean up, and nothing is left"
else bad "(18) leader=$([ -f "$REPO/cleaned.txt" ] && echo cleaned || echo cut) child=$([ -f "$REPO/cleaned-child.txt" ] && echo cleaned || echo cut) left=$LEFT supervisor-gone-after=${SUPGONE}s"; fi

# (19) the supervisor runs nothing the config does not name, whatever record it is pointed at, and
#      a key that is not one of the helper's own is refused
STATE="$XDG_CACHE_HOME/devstride-plugin/long-commands"
FAKE="00000000000000000000000000000abc"
printf '{"command": "echo forged > forged.txt", "top": "%s", "deadlineSeconds": 60, "startedAt": 0}' "$REPO" > "$STATE/$FAKE.json"
python3 -B "$H" _supervise "$FAKE" >/dev/null 2>&1; F1=$?
python3 -B "$H" _supervise "../../etc/passwd" >/dev/null 2>&1; F2=$?
python3 -B "$H" _supervise "$WORK" "$FAKE" >/dev/null 2>&1; F3=$?
if [ ! -e "$REPO/forged.txt" ] && [ "$F1" -eq 2 ] && [ "$F2" -eq 2 ] && [ "$F3" -ne 0 ]; then ok "(19) the supervisor refuses a command the config does not name and a key that is not its own"
else bad "(19) forged=$([ -e "$REPO/forged.txt" ] && echo ran || echo no) rc=$F1/$F2/$F3"; fi
rm -f "$STATE/$FAKE".*

# (20) a supervisor that never started is reported gone, not running for ever
GHOST="11111111111111111111111111111abc"
req ghost '{"command": "sleep 60", "runId": "ghost", "waitSeconds": 3}'
KEYG="$(python3 - "$H" "$REPO" <<'PY'
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("lc", sys.argv[1]); lc = importlib.util.module_from_spec(spec); spec.loader.exec_module(lc)
print(lc.key_of({"command": "sleep 60", "runId": "ghost"}, sys.argv[2]))
PY
)"
printf '{"command": "sleep 60", "top": "%s", "deadlineSeconds": 60, "startedAt": 1}' "$REPO" > "$STATE/$KEYG.json"
run ghost
if [ "$RC" -eq 1 ] && first | grep -q '^GONE'; then ok "(20) a record whose supervisor never started answers GONE"
else bad "(20) rc=$RC out=$(first)"; fi

# (21) a check written for bash runs under bash: a failing test inside [[ ]] stays a failure
python3 - "$REPO/.claude/ds-config.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
c["verify"]["bashism"] = "if [[ -n \"x\" ]]; then exit 5; fi; exit 0"
json.dump(c, open(sys.argv[1], "w"))
PY
req bashism "$(python3 -c 'import json; print(json.dumps({"command": "if [[ -n \"x\" ]]; then exit 5; fi; exit 0", "runId": "r10", "waitSeconds": 20}))')"
run bashism
PICK="$(python3 - "$H" <<'PY'
import importlib.util, shutil, sys
spec = importlib.util.spec_from_file_location("lc", sys.argv[1]); lc = importlib.util.module_from_spec(spec); spec.loader.exec_module(lc)
print("bash" if lc.shell_line("true")[0] == shutil.which("bash") else "other")
PY
)"
if [ "$RC" -eq 1 ] && [ "$PICK" = bash ] && first | grep -q '^EXITED 5'; then ok "(21) a check written with bash syntax keeps its meaning"
else bad "(21) rc=$RC out=$(first)"; fi

# (22) with a machine budget the runner is given the configured command itself and runs it through
#      the budget: it is not refused, it takes a heavy-check slot, and the slot records its duration
REPO2="$WORK/budgeted"; mkdir -p "$REPO2/.claude"; git -C "$REPO2" init -q
printf '{"verify": {"test": "echo budgeted"}, "machineBudget": {"heavyChecks": 1}}\n' > "$REPO2/.claude/ds-config.json"
req budgeted '{"command": "echo budgeted", "waitSeconds": 20}'
OUT="$(cd "$REPO2" && XDG_CONFIG_HOME="$WORK/config" python3 -B "$H" run < "$WORK/budgeted.json" 2>&1)"; RC=$?
if [ "$RC" -eq 0 ] && first | grep -q '^EXITED 0' && printf '%s' "$OUT" | grep -q '^budgeted$' \
   && [ -s "$XDG_CACHE_HOME/devstride-plugin/machine-budget/durations.json" ]; then
  ok "(22) with a machine budget the configured command runs through the budget's heavy-check slot"
else bad "(22) rc=$RC durations=$(cat "$XDG_CACHE_HOME/devstride-plugin/machine-budget/durations.json" 2>/dev/null) out=$OUT"; fi

# (23) a release's class and commit travel in the request, never typed in front of the line: the
#      command gets them as RELEASE_CLASS and RELEASE_COMMIT, a bad value is refused before anything
#      runs, the release's three deploy checks run, and two commits are two runs
python3 - "$REPO/.claude/ds-config.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
c["release"] = {"devDeployVerification": "echo dev-$RELEASE_COMMIT", "deployApproval": "echo approve-$RELEASE_COMMIT",
                "deployVerification": "echo serves-$RELEASE_COMMIT-$RELEASE_CLASS", "notes": "echo not-a-check"}
c["preShipChecks"].append({"name": "cls", "command": "echo class-$RELEASE_CLASS-$RELEASE_COMMIT"})
json.dump(c, open(sys.argv[1], "w"))
PY
req cls '{"command": "echo class-$RELEASE_CLASS-$RELEASE_COMMIT", "runId": "r11", "waitSeconds": 20, "releaseClass": "light", "releaseCommit": "abc1234"}'
run cls; C1="$RC"; O1="$OUT"
N=0
for c in devDeployVerification:dev deployApproval:approve deployVerification:serves; do
  key="${c%%:*}"; word="${c##*:}"
  cmd="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["release"][sys.argv[2]])' "$REPO/.claude/ds-config.json" "$key")"
  req deploy "$(python3 -c 'import json,sys; print(json.dumps({"command": sys.argv[1], "runId": "r11", "waitSeconds": 20, "releaseCommit": "def5678", "releaseClass": "full"}))' "$cmd")"
  run deploy; [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q "^$word-def5678" && N=$((N + 1))
done
req notes '{"command": "echo not-a-check", "waitSeconds": 5}'; run notes; NOTES="$RC"
BADS=0
for body in '"releaseClass": "medium"' '"releaseClass": 1' '"releaseCommit": "main"' '"releaseCommit": "ABC1234"' '"releaseCommit": "abc; rm -rf x"'; do
  req bad "{\"command\": \"echo class-\$RELEASE_CLASS-\$RELEASE_COMMIT\", \"runId\": \"r12\", \"waitSeconds\": 5, $body}"
  run bad; [ "$RC" -eq 2 ] && first | grep -q '^ERROR: release' && BADS=$((BADS + 1))
done
KEYS="$(python3 - "$H" "$REPO" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("lc", sys.argv[1]); lc = importlib.util.module_from_spec(spec); spec.loader.exec_module(lc)
one = {"command": "echo x", "runId": "r", "releaseCommit": "abc1234"}
import hashlib
plain = {"command": "make check", "runId": "r1", "stepId": "checks", "attempt": 1, "tree": "abc"}
before = hashlib.sha256("\0".join([sys.argv[2], "r1", "checks", "1", "abc", "make check"]).encode()).hexdigest()[:32]
stable = lc.key_of(plain, sys.argv[2]) == before
sha256 = bool(lc.COMMIT.match("0123456789abcdef" * 4)) and not lc.COMMIT.match("0" * 50)
print("differ" if stable and sha256 and lc.key_of(one, sys.argv[2]) != lc.key_of(dict(one, releaseCommit="abc1235"), sys.argv[2]) else "same")
PY
)"
req cls2 '{"command": "echo class-$RELEASE_CLASS-$RELEASE_COMMIT", "runId": "r11", "waitSeconds": 20, "releaseClass": "light", "releaseCommit": "abc9999"}'
run cls2
if [ "$C1" -eq 0 ] && printf '%s' "$O1" | grep -q '^class-light-abc1234$' && [ "$N" = 3 ] && [ "$NOTES" -eq 2 ] && [ "$BADS" = 5 ] \
   && [ "$KEYS" = differ ] && [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '^class-light-abc9999$' \
   && ! printf '%s' "$OUT" | grep -q 'recorded earlier'; then
  ok "(23) releaseClass and releaseCommit reach the command, bad values are refused, the deploy checks run, two commits are two runs, a request without them keys as before, a 64-digit commit id is taken"
else bad "(23) cls=$C1 deploy=$N notes=$NOTES bads=$BADS keys=$KEYS second=$RC out=$OUT first=$O1"; fi

# (11) nothing is left behind: no supervisor and no command of this test still runs
for f in "$WORK"/*.json; do python3 -B "$H" stop < "$f" >/dev/null 2>&1; done
sleep 1
# only this test's own supervisors: the checks themselves may be running through this helper
LEFT=0
for f in "$XDG_CACHE_HOME/devstride-plugin/long-commands"/*.json; do
  [ -e "$f" ] || continue
  K="$(basename "$f" .json)"
  N="$(ps -eo command | grep -c "[l]ong_command.py _supervise $K")"; LEFT=$((LEFT + N))
done
if [ "$LEFT" = 0 ]; then ok "(11) once every command is stopped or finished, no supervisor is left running"
else bad "(11) supervisors left: $LEFT"; fi

# (12) usage without a traceback; a request that is not JSON or names no command is refused
U="$(python3 -B "$H" 2>&1)"; UR=$?
B="$(printf 'not json' | python3 -B "$H" run 2>&1)"; BR=$?
E="$(printf '{}' | python3 -B "$H" run 2>&1)"; ER=$?
if [ "$UR" -eq 0 ] && printf '%s' "$U" | grep -q '^usage:' && [ "$BR" -eq 2 ] && [ "$ER" -eq 2 ] \
   && ! printf '%s%s%s' "$U" "$B" "$E" | grep -q Traceback; then ok "(12) usage and bad requests answer in one line, never a traceback"
else bad "(12) usage=$UR bad=$BR empty=$ER"; fi

[ "$FAILS" -eq 0 ] && echo "PASS long-command.sh" || echo "FAIL long-command.sh ($FAILS)"
exit "$FAILS"
