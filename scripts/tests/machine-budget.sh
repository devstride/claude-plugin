#!/bin/bash
# Tests for skills/build-item/scripts/machine_budget.py — this machine's capacity budget: with no
# budget a command runs directly; a second heavy check waits, names the session holding the slot and
# runs once the first ends, while its waiting reason is kept for the session's live status; the
# session cap holds back a newer session and admits the oldest; a memory floor above free memory makes
# new work wait (DEVSTRIDE_BUDGET_FREE_MB stands in for free memory, for the tests only); a machine's
# own file wins key by key; status reports expectedWaitSeconds from recent durations; with
# DEVSTRIDE_BUDGET_POLL unset, waiters re-check every 2 s (a heavy check) and 60 s (a session), never
# many times a second. A throwaway HOME, cache and configuration folder; no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; MB="$ROOT/skills/build-item/scripts/machine_budget.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; WORK="$(cd "$WORK" && pwd)"
trap 'for p in $(cat "$WORK/pids" 2>/dev/null); do kill "$p" 2>/dev/null; done; rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1 DEVSTRIDE_BUDGET_POLL=0.1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1; : > "$GIT_CONFIG_GLOBAL"
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID DEVSTRIDE_SESSION DEVSTRIDE_BUDGET_FREE_MB CLAUDE_PID
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$WORK/repo/.claude"; git -C "$WORK/repo" init -q
cd "$WORK/repo" || exit 1
STATE="$XDG_CACHE_HOME/devstride-plugin/machine-budget"
# every command a test runs is one the config names as a check: run refuses any other (test 8)
FIRST="touch '$WORK/first.started'; until [ -e '$WORK/first.go' ]; do sleep 0.05; done; touch '$WORK/first.done'"
SECOND="test -e '$WORK/first.done' && echo second-after-first"
HOLD="touch '$WORK/hold.started'; until [ -e '$WORK/hold.go' ]; do sleep 0.05; done"
config() { python3 -c 'import json,sys; print(json.dumps({"machineBudget": json.loads(sys.argv[1]), "verify": {"checks": sys.argv[2:]}}))' \
  "$1" 'echo direct; exit 3' "$FIRST" "$SECOND" "$HOLD" 'echo ran' true > "$WORK/repo/.claude/ds-config.json"; }
field() { python3 -c 'import json,sys; v=json.load(sys.stdin); [v := v[int(k)] if isinstance(v, list) else v[k] for k in sys.argv[1].split(".")]; print(json.dumps(v))' "$1"; }
waitfor() { local n=0; until [ -e "$1" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done; }

config null
# (1) no budget: the command runs directly, its exit code is passed back, nothing is written
OUT="$(python3 "$MB" run --label t -- 'echo direct; exit 3' 2>&1)"; RC=$?
if [ "$RC" = 3 ] && [ "$OUT" = direct ] && [ ! -e "$STATE" ] && [ "$(python3 "$MB" status | field budget)" = null ] \
   && [ "$(python3 "$MB" admit)" = ok ]
then ok "(1) no budget: the command runs directly with its exit code, admit says ok, status has no budget, nothing written"
else bad "(1) no budget: rc=$RC out=$OUT"; fi

# (2) one heavy check at a time: the second waits, names the holder, keeps its reason, then runs
config '{"heavyChecks": 1}'
( DEVSTRIDE_SESSION=alpha CLAUDE_CODE_SESSION_ID=sess-a python3 "$MB" run --label first -- "$FIRST" \
    > "$WORK/first.out" 2>&1 & echo $! >> "$WORK/pids" )
waitfor "$WORK/first.started"
( DEVSTRIDE_SESSION=beta CLAUDE_CODE_SESSION_ID=sess-b python3 "$MB" run --label second -- "$SECOND" \
    > "$WORK/second.out" 2>&1; echo $? > "$WORK/second.rc" ) &
waitfor "$STATE/waiting/sess-b.json"; sleep 0.3
STATUS="$(python3 "$MB" status)"
REASON="$(CLAUDE_CODE_SESSION_ID=sess-b python3 "$MB" status | field thisSession.waiting)"
touch "$WORK/first.go"; waitfor "$WORK/second.rc"; wait
SAID="$(cat "$WORK/second.out")"
if [ "$(cat "$WORK/second.rc")" = 0 ] && printf '%s' "$SAID" | grep -q '^WAITING for a heavy-check slot: held by alpha (repo) since [0-9]\{1,2\}:[0-9][0-9] [AP]M ' \
   && printf '%s' "$SAID" | grep -q '^second-after-first$' && [ "$(printf '%s\n' "$SAID" | grep -c WAITING)" = 1 ] \
   && printf '%s' "$REASON" | grep -q '^"heavy-check slot held by alpha (repo) since ' \
   && [ "$(printf '%s' "$STATUS" | field running.0.session)" = '"alpha"' ] && [ "$(printf '%s' "$STATUS" | field running.0.label)" = '"first"' ] \
   && [ "$(printf '%s' "$STATUS" | field waiting.0.session)" = '"beta"' ] && [ ! -e "$STATE/waiting/sess-b.json" ] \
   && [ -z "$(ls "$STATE/queue")" ]
then ok "(2) heavyChecks 1: the second check waits, says once who holds the slot (name, checkout, local time with zone), keeps that reason for the Fleet, runs after the first, then clears its reason and its ticket"
else bad "(2) second heavy check: rc=$(cat "$WORK/second.rc" 2>/dev/null) said=[$SAID] reason=$REASON status=$STATUS"; fi

# (3) status: expectedWaitSeconds is 0 with a slot free, then the median duration while one runs
FREE="$(python3 "$MB" status | field expectedWaitSeconds)"
python3 -c 'import json,sys; json.dump([10, 30, 20], open(sys.argv[1], "w"))' "$STATE/durations.json"
( python3 "$MB" run -- "$HOLD" >/dev/null 2>&1 & echo $! >> "$WORK/pids" )
waitfor "$WORK/hold.started"
BUSY="$(python3 "$MB" status | field expectedWaitSeconds)"
touch "$WORK/hold.go"; sleep 0.5
KEPT="$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "$STATE/durations.json")"
if [ "$FREE" = 0 ] && [ "$BUSY" = 20 ] && [ "$KEPT" = 4 ]
then ok "(3) status: expectedWaitSeconds 0 with a slot free, the median recent duration (20) with the one slot taken; each run's duration is recorded"
else bad "(3) expected wait: free=$FREE busy=$BUSY kept=$KEPT"; fi

# (4) the session cap: the oldest live sessions are admitted, a newer one waits with the reason
config '{"maxSessions": 2}'
P="$XDG_CACHE_HOME/devstride-plugin/presence"; mkdir -p "$P"
record() { printf '{"schema":1,"state":"%s","ownerStarted":%s}\n' "$2" "$3" > "$P/$1.json"; }
keeper() { # keeper SESSION — a stand-in keeper holding the session's keeper lock, as the presence hook's does
  ( python3 -c 'import fcntl,os,sys,time; fd=os.open(sys.argv[1], os.O_RDWR|os.O_CREAT, 0o600); fcntl.flock(fd, fcntl.LOCK_EX); open(sys.argv[1]+".held","w").close(); time.sleep(60)' "$P/$1.keeper.lock" >/dev/null 2>&1 & echo $! >> "$WORK/pids" )
  waitfor "$P/$1.keeper.lock.held"; }
record s1 working 100; keeper s1; record s2 waiting 200; keeper s2; record s3 working 300; keeper s3
record gone working 50                       # no keeper holds its lock: not live
record over ended 60; keeper over            # ended: not live
OLD="$(CLAUDE_CODE_SESSION_ID=s1 python3 "$MB" admit)"; RC1=$?
NEW="$(CLAUDE_CODE_SESSION_ID=s3 python3 "$MB" admit)"; RC3=$?
OUTSIDE="$(python3 "$MB" admit)"
LIVE="$(python3 "$MB" status | field liveSessions)"
WAITED="$(CLAUDE_CODE_SESSION_ID=s3 python3 "$MB" admit --wait --max-minutes 0.005 2>"$WORK/admit.err")"; RCW=$?
if [ "$OLD:$RC1" = "ok:0" ] && [ "$NEW:$RC3" = "wait 3 agent sessions are running on this machine, its limit is 2:2" ] \
   && [ "$OUTSIDE" = "wait 4 agent sessions are running on this machine, its limit is 2" ] && [ "$LIVE" = 3 ] \
   && [ "$RCW" = 2 ] && [ "$(grep -c '^WAITING: 3 agent sessions' "$WORK/admit.err")" = 1 ] && [ ! -e "$STATE/waiting/s3.json" ]
then ok "(4) maxSessions 2: the two oldest live sessions are admitted, the third waits naming the count and the limit; ended or keeperless records are not counted; admit --wait says it once and gives up at its bound"
else bad "(4) session cap: old=$OLD:$RC1 new=$NEW:$RC3 outside=$OUTSIDE live=$LIVE waited=$WAITED:$RCW err=$(cat "$WORK/admit.err")"; fi

# (5) the memory floor: new work waits below it; a machine's own file wins key by key
config '{"minFreeMemoryMB": 100, "heavyChecks": 0, "maxSessions": 1001}'
LOW="$(DEVSTRIDE_BUDGET_FREE_MB=50 python3 "$MB" admit)"; RCL=$?
ENOUGH="$(DEVSTRIDE_BUDGET_FREE_MB=150 python3 "$MB" admit)"
RAN="$(DEVSTRIDE_BUDGET_FREE_MB=50 python3 "$MB" run --max-memory-wait 0.005 -- 'echo ran' 2>&1)"
mkdir -p "$XDG_CONFIG_HOME/devstride-plugin"; printf '{"minFreeMemoryMB": 10}\n' > "$XDG_CONFIG_HOME/devstride-plugin/machine-budget.json"
MINE="$(DEVSTRIDE_BUDGET_FREE_MB=50 python3 "$MB" admit)"
S="$(python3 "$MB" status)"
rm -f "$XDG_CONFIG_HOME/devstride-plugin/machine-budget.json"
if [ "$LOW:$RCL" = "wait free memory 50 MB is below this machine's floor of 100 MB:2" ] && [ "$ENOUGH" = ok ] \
   && printf '%s' "$RAN" | grep -q "^WAITING: free memory 50 MB is below this machine's floor of 100 MB$" \
   && printf '%s' "$RAN" | grep -q '^RUNNING ANYWAY: ' && printf '%s' "$RAN" | grep -q '^ran$' && [ "$MINE" = ok ] \
   && [ "$(printf '%s' "$S" | field source)" = '"repository+machine"' ] && [ "$(printf '%s' "$S" | field budget.minFreeMemoryMB)" = 10 ] \
   && [ "$(printf '%s' "$S" | field ignored)" = '["heavyChecks", "maxSessions"]' ]
then ok "(5) minFreeMemoryMB: below the floor admit waits and run waits (running anyway at its bound); a machine's own file wins key by key; an unusable value (below 1, or above the Fleet's 1000) is ignored and named"
else bad "(5) memory floor: low=$LOW:$RCL enough=$ENOUGH ran=[$RAN] mine=$MINE status=$S"; fi

# (6) bad input: one line, exit 64, no traceback
OUT="$(python3 "$MB" run --label x 2>&1)"; RC=$?
if [ "$RC" = 64 ] && ! printf '%s' "$OUT" | grep -q Traceback && [ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = 1 ]
then ok "(6) a run with no command: one usage line, exit 64"
else bad "(6) bad input: rc=$RC out=$OUT"; fi

# (7) the default intervals: with DEVSTRIDE_BUDGET_POLL unset a waiting run re-checks every 2 s and a
# waiting session every 60 s (each first sleep is recorded, then the wait is broken off)
INTERVALS="$(env -u DEVSTRIDE_BUDGET_POLL DEVSTRIDE_BUDGET_FREE_MB=50 python3 - "$MB" 2>"$WORK/intervals.err" <<'PY'
import os, sys, time
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(sys.argv[1]))
slept = []
class Stop(BaseException):
    pass
def sleep(seconds):
    slept.append(seconds)
    raise Stop()
time.sleep = sleep
import machine_budget as mb
for call in (lambda: mb.run(["--label", "x", "--", "true"]), lambda: mb.admit(["--wait"])):
    try:
        call()
    except Stop:
        pass
print("%r %r" % (mb.POLL, slept))
PY
)"
CLAMPED="$(DEVSTRIDE_BUDGET_POLL=0.01 python3 -c 'import os,sys; sys.dont_write_bytecode=True; sys.path.insert(0, os.path.dirname(sys.argv[1])); import machine_budget as mb; print(mb.POLL)' "$MB")"
if [ "$INTERVALS" = "0.0 [2.0, 60.0]" ] && [ "$CLAMPED" = 0.05 ]
then ok "(7) DEVSTRIDE_BUDGET_POLL unset: a waiting heavy check re-checks every 2 s and a waiting session every 60 s; a test value is floored at 0.05 s"
else bad "(7) default intervals: got [$INTERVALS] clamped=$CLAMPED err=$(cat "$WORK/intervals.err")"; fi

# (8) only a configured check runs: any other command, or a command split into several arguments, is
# refused with one line and exit 2 and never runs, with or without a budget (a pre-approved helper must
# never run an arbitrary command)
for B in null '{"heavyChecks": 1}'; do
  config "$B"
  OUT="$(python3 "$MB" run --label x -- "touch '$WORK/escaped'" 2>&1)"; RC=$?
  SPLIT="$(python3 "$MB" run -- touch "$WORK/escaped" 2>&1)"; RCS=$?
  if [ "$RC:$RCS" = "2:2" ] && [ ! -e "$WORK/escaped" ] && [ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = 1 ] \
     && printf '%s' "$OUT" | grep -q '^MACHINE BUDGET: refused: ' && ! printf '%s%s' "$OUT" "$SPLIT" | grep -q Traceback
  then ok "(8) budget $B: a command the config does not name as a check is refused (exit 2, one line) and never runs"
  else bad "(8) budget $B: rc=$RC:$RCS out=[$OUT] split=[$SPLIT] escaped=$([ -e "$WORK/escaped" ] && echo yes || echo no)"; fi
  rm -f "$WORK/escaped"
done

[ "$FAIL" = 0 ] && echo "machine-budget: all passed" || echo "machine-budget: FAILED"
exit "$FAIL"
