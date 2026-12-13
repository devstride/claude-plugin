#!/bin/bash
# Deterministic tests for hooks/session-gate.sh — a throwaway repository per case, no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; HOOK="$ROOT/hooks/session-gate.sh"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
unset DEVSTRIDE_SESSION_GATE
mkrepo() { local r="$WORK/$1"; mkdir -p "$r/.claude"; git -C "$r" init -q 2>/dev/null; printf '%s' "${2:-{\}}" > "$r/.claude/ds-config.json"; printf '%s' "$r"; }
# run REPO SESSION PROMPT → stdout+stderr; RC in $?
run() { printf '{"prompt":"%s","session_id":"%s","cwd":"%s","hook_event_name":"UserPromptSubmit"}' "$3" "$2" "$1" | bash "$HOOK" 2>&1; }
marker() { cat "$1/.git/devstride/session/$2.json" 2>/dev/null; }

R="$(mkrepo a)"
# (1) an authoring job then an execution job in one session → blocked, exit 2, plain-language reason
OUT="$(run "$R" s1 '/devstride:setup')"; RC1=$?
OUT2="$(run "$R" s1 '/devstride:build-item I123')"; RC2=$?
if [ $RC1 -eq 0 ] && [ -z "$OUT" ] && [ $RC2 -eq 2 ] && printf '%s' "$OUT2" | grep -q 'already ran /devstride:setup, an authoring job' \
   && printf '%s' "$OUT2" | grep -q -- 'Add --same-session to run it here anyway, or start it in a new session (/clear' \
   && printf '%s' "$OUT2" | grep -q 'checkout lease, is given up'; then
  ok "(1) setup then build-item → blocked; --same-session offered before /clear, which warns about leases"; else bad "(1) rc=$RC1/$RC2 out=$OUT|$OUT2"; fi
# (2) the blocked job was not recorded; --same-session lets it through and records it
if ! marker "$R" s1 | grep -q build-item; then ok "(2) a blocked job leaves no record"; else bad "(2) $(marker "$R" s1)"; fi
OUT="$(run "$R" s1 '/devstride:build-item I123 --same-session')"; RC=$?
if [ $RC -eq 0 ] && marker "$R" s1 | grep -q '"skill": "build-item"'; then ok "(2b) --same-session → allowed and recorded"; else bad "(2b) rc=$RC $OUT"; fi
# (3) a new session id (what /clear produces) starts clean
OUT="$(run "$R" s2 '/devstride:build-item I123')"; RC=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ]; then ok "(3) new session → allowed"; else bad "(3) rc=$RC $OUT"; fi
# (4) the same class repeats freely: build-item story after story, then pr, review, release
for p in '/devstride:build-item I124' '/devstride:pr' '/devstride:review 7' '/devstride:release' '/ds:push'; do
  OUT="$(run "$R" s2 "$p")"; RC=$?; [ $RC -eq 0 ] || bad "(4) $p rc=$RC $OUT"
done
[ "$(marker "$R" s2 | grep -o '"class": "execution"' | wc -l | tr -d ' ')" = 6 ] && ok "(4) six execution jobs in one session, none blocked" || bad "(4) $(marker "$R" s2)"
# (5) execution first, then authoring → blocked the other way round; the ds: alias counts
OUT="$(run "$R" s2 '/ds:plan I1')"; RC=$?
if [ $RC -eq 2 ] && printf '%s' "$OUT" | grep -q 'already ran /devstride:build-item, an execution job. /devstride:plan is an authoring job'; then ok "(5) execution then plan → blocked; /ds: alias recognised"; else bad "(5) rc=$RC $OUT"; fi
# (6) neutral skills never block and never arm: update, branch-feature, ultracode-build
OUT="$(run "$R" s3 '/devstride:update')"; OUT2="$(run "$R" s3 '/devstride:setup')"; RC=$?
OUT3="$(run "$R" s3 '/devstride:branch-feature x')"; RC3=$?
if [ $RC -eq 0 ] && [ $RC3 -eq 0 ]; then ok "(6) neutral skills (update, branch-feature) neither block nor arm"; else bad "(6) rc=$RC/$RC3 $OUT2 $OUT3"; fi
# (6b) doctor is neutral: the documented "doctor first, then build-item" runs in one session,
# and doctor after an execution job is not blocked either
OUT="$(run "$R" s6 '/devstride:doctor')"; RC=$?
OUT2="$(run "$R" s6 '/devstride:build-item I1')"; RC2=$?
OUT3="$(run "$R" s6 '/devstride:doctor ci')"; RC3=$?
if [ $RC -eq 0 ] && [ $RC2 -eq 0 ] && [ $RC3 -eq 0 ] && [ -z "$OUT$OUT2$OUT3" ] \
   && marker "$R" s6 | grep -q '"skill": "doctor", "class": "neutral"'; then
  ok "(6b) doctor → build-item → doctor in one session, never blocked; doctor recorded as neutral"
else bad "(6b) rc=$RC/$RC2/$RC3 $OUT $OUT2 $OUT3 $(marker "$R" s6)"; fi
# (7) ordinary prompts, even ones mentioning a command, are untouched
OUT="$(run "$R" s3 'what does /devstride:build-item do?')"; RC=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ] && ! marker "$R" s3 | grep -q build-item; then ok "(7) a prompt that merely mentions a command is ignored"; else bad "(7) rc=$RC $OUT"; fi
# (8) config opt-out: session.jobClassGate false → never blocks
R2="$(mkrepo b '{"session":{"jobClassGate":false}}')"
run "$R2" s1 '/devstride:setup' >/dev/null; OUT="$(run "$R2" s1 '/devstride:build-item I1')"; RC=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ]; then ok "(8) session.jobClassGate false → gate off"; else bad "(8) rc=$RC $OUT"; fi
# (9) environment opt-out
run "$R" s4 '/devstride:setup' >/dev/null; OUT="$(DEVSTRIDE_SESSION_GATE=0 run "$R" s4 '/devstride:build-item I1')"; RC=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ]; then ok "(9) DEVSTRIDE_SESSION_GATE=0 → gate off"; else bad "(9) rc=$RC $OUT"; fi
# (10) fails open: no session id, not a git repo, malformed JSON, unwritable .git
OUT="$(printf '{"prompt":"/devstride:build-item","cwd":"%s"}' "$R" | bash "$HOOK" 2>&1)"; RC=$?
[ $RC -eq 0 ] && [ -z "$OUT" ] && ok "(10a) no session id → allowed" || bad "(10a) rc=$RC $OUT"
OUT="$(printf '{"prompt":"/devstride:build-item","cwd":"%s","transcript_path":"/tmp/x/abc-123.jsonl"}' "$R" | bash "$HOOK" 2>&1)"; RC=$?
[ $RC -eq 0 ] && marker "$R" abc-123 | grep -q build-item && ok "(10b) session id derived from transcript_path" || bad "(10b) rc=$RC $OUT"
mkdir -p "$WORK/notgit"; OUT="$(run "$WORK/notgit" s1 '/devstride:setup')"; RC=$?
[ $RC -eq 0 ] && [ -z "$OUT" ] && ok "(10c) not a repository → allowed" || bad "(10c) rc=$RC $OUT"
OUT="$(printf 'not json' | bash "$HOOK" 2>&1)"; RC=$?
[ $RC -eq 0 ] && [ -z "$OUT" ] && ok "(10d) malformed payload → allowed" || bad "(10d) rc=$RC $OUT"
# A plain file where the marker directory belongs: unwritable for every user, root included (a
# read-only mode bit is not: root writes through it, as in a container).
R3="$(mkrepo c)"; : > "$R3/.git/devstride"
run "$R3" s1 '/devstride:setup' >/dev/null; OUT="$(run "$R3" s1 '/devstride:build-item I1')"; RC=$?
[ $RC -eq 0 ] && [ -z "$OUT" ] && ok "(10e) unwritable marker directory → allowed (nothing recorded, nothing blocked)" || bad "(10e) rc=$RC $OUT"
# (11) a worktree shares the main repository's session markers (git-common-dir)
git -C "$R" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init 2>/dev/null
git -C "$R" worktree add -q "$WORK/a-wt" -b wt 2>/dev/null
OUT="$(run "$WORK/a-wt" s2 '/devstride:plan I1')"; RC=$?
[ $RC -eq 2 ] && ok "(11) a worktree sees the main repository's session record" || bad "(11) rc=$RC $OUT"
# (12) stale markers are pruned on write
touch -t 202001010000 "$R/.git/devstride/session/s1.json"; run "$R" s5 '/devstride:push' >/dev/null
[ ! -f "$R/.git/devstride/session/s1.json" ] && [ -f "$R/.git/devstride/session/s5.json" ] && ok "(12) markers older than 7 days pruned" || bad "(12) $(ls "$R/.git/devstride/session")"
# (13) run-workflow drives work: an execution job, blocked after an authoring job and blocking one
OUT="$(run "$R" s7 '/devstride:run-workflow build I123')"; RC=$?
OUT2="$(run "$R" s7 '/devstride:plan I1')"; RC2=$?
run "$R" s8 '/devstride:setup' >/dev/null; OUT3="$(run "$R" s8 '/ds:run-workflow build')"; RC3=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ] && marker "$R" s7 | grep -q '"skill": "run-workflow", "class": "execution"' \
   && [ $RC2 -eq 2 ] && printf '%s' "$OUT2" | grep -q 'already ran /devstride:run-workflow, an execution job' \
   && [ $RC3 -eq 2 ] && printf '%s' "$OUT3" | grep -q '/devstride:run-workflow is an execution job'; then
  ok "(13) run-workflow is an execution job, both ways round"; else bad "(13) rc=$RC/$RC2/$RC3 $OUT|$OUT2|$OUT3"; fi
# (13b) research walks a plan's tasks: an execution job, blocked after an authoring job and blocking one
run "$R" s30 '/devstride:plan I1' >/dev/null; OUT="$(run "$R" s30 '/devstride:research I1')"; RC=$?
OUT2="$(run "$R" s31 '/devstride:research I1 --limit 2')"; RC2=$?
OUT3="$(run "$R" s31 '/devstride:plan I1')"; RC3=$?
if [ $RC -eq 2 ] && printf '%s' "$OUT" | grep -q '/devstride:research is an execution job' && [ $RC2 -eq 0 ] && [ -z "$OUT2" ] && marker "$R" s31 | grep -q '"skill": "research", "class": "execution"' \
   && [ $RC3 -eq 2 ] && printf '%s' "$OUT3" | grep -q 'already ran /devstride:research, an execution job'; then
  ok "(13b) research is an execution job, both ways round"; else bad "(13b) rc=$RC/$RC2/$RC3 $OUT|$OUT2|$OUT3"; fi
# (14) run-workflow is classified by its workflow: a hotfix is neutral (never blocked), a release is execution
run "$R" s9 '/devstride:plan I1' >/dev/null; OUT="$(run "$R" s9 '/devstride:run-workflow hotfix fix-login')"; RC=$?
run "$R" s10 '/devstride:plan I1' >/dev/null; OUT2="$(run "$R" s10 '/devstride:run-workflow release')"; RC2=$?
run "$R" s11 '/devstride:plan I1' >/dev/null; OUT3="$(run "$R" s11 '/devstride:branch-hotfix x')"; RC3=$?
OUT4="$(run "$R" s12 'please run-workflow hotfix later')"; RC4=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ] && marker "$R" s9 | grep -q '"skill": "run-workflow", "class": "neutral"' \
   && [ $RC2 -eq 2 ] && [ $RC3 -eq 0 ] && [ -z "$OUT3" ] && [ $RC4 -eq 0 ] && [ -z "$OUT4" ] && [ ! -f "$R/.git/devstride/session/s12.json" ]; then
  ok "(14) run-workflow hotfix is neutral, run-workflow release is execution, branch-hotfix stays neutral"; else bad "(14) rc=$RC/$RC2/$RC3/$RC4 $OUT|$OUT2|$OUT3|$OUT4"; fi
# (14b) run-workflow plan and rebalance are authoring jobs; build stays execution
run "$R" s20 '/devstride:build-item I123' >/dev/null; OUT="$(run "$R" s20 '/devstride:run-workflow plan I1')"; RC=$?
run "$R" s21 '/devstride:plan I1' >/dev/null; OUT2="$(run "$R" s21 '/devstride:run-workflow rebalance I1 standard')"; RC2=$?
OUT3="$(run "$R" s21 '/devstride:rebalance I1 standard')"; RC3=$?
OUT4="$(run "$R" s21 '/devstride:run-workflow build I123')"; RC4=$?
if [ $RC -eq 2 ] && printf '%s' "$OUT" | grep -q 'authoring' && [ $RC2 -eq 0 ] && [ -z "$OUT2" ] && [ $RC3 -eq 0 ] \
   && [ $RC4 -eq 2 ]; then
  ok "(14b) run-workflow plan and rebalance are authoring, build stays execution"; else bad "(14b) rc=$RC/$RC2/$RC3/$RC4 $OUT|$OUT2|$OUT4"; fi

# (15) the commands hooks.json runs: a hook file gone from the plugin folder ends quietly (exit 0, no
# output), and with its file there the gate still refuses a prompt of the other class.
hook_command() { python3 -c 'import json,sys
hooks=json.load(open(sys.argv[1]))["hooks"]
print(next(h["command"] for group in hooks[sys.argv[2]] for h in group["hooks"] if sys.argv[3] in h["command"]))' "$ROOT/hooks/hooks.json" "$1" "$2"; }
GATE_CMD="$(hook_command UserPromptSubmit session-gate.sh)"; CHECK_CMD="$(hook_command SessionStart version-check.sh)"
EMPTY="$WORK/no-hooks"; mkdir -p "$EMPTY/hooks"
OUT="$(printf '{"prompt":"/devstride:plan I1","session_id":"g1","cwd":"%s"}' "$R" | CLAUDE_PLUGIN_ROOT="$EMPTY" bash -c "$GATE_CMD" 2>&1)"; RC=$?
OUT2="$(printf '{"cwd":"%s"}' "$R" | CLAUDE_PLUGIN_ROOT="$EMPTY" bash -c "$CHECK_CMD" 2>&1)"; RC2=$?
run "$R" g2 '/devstride:build-item I1' >/dev/null
OUT3="$(printf '{"prompt":"/devstride:plan I1","session_id":"g2","cwd":"%s"}' "$R" | CLAUDE_PLUGIN_ROOT="$ROOT" bash -c "$GATE_CMD" 2>&1)"; RC3=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ] && [ $RC2 -eq 0 ] && [ -z "$OUT2" ] && [ $RC3 -eq 2 ] && printf '%s' "$OUT3" | grep -q 'authoring'; then
  ok "(15) a missing hook file ends quietly; the gate still refuses when its file is there"; else bad "(15) rc=$RC/$RC2/$RC3 $OUT|$OUT2|$OUT3"; fi
exit $FAIL
