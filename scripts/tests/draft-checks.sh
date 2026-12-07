#!/bin/bash
# Tests for skills/review/scripts/draft-checks.py — the one read of the checks that run while a pull
# request is a draft — with a `gh` stub on PATH. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; TOOL="$ROOT/skills/review/scripts/draft-checks.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/bin"
# gh stub: `pr view` answers $PR_JSON (default an open draft at head abc1234def); `api` prints the
# check runs in $RUNS, or for the combined status the statuses in $STATUSES (one JSON object per
# line), as `gh api --paginate --jq` would. GH_FAIL=view|api|status fails that call.
cat > "$WORK/bin/gh" <<'STUB'
#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
if a[:2] == ["pr", "view"]:
    if os.environ.get("GH_FAIL") == "view":
        sys.stderr.write("gh: HTTP 502\n"); sys.exit(1)
    print(os.environ.get("PR_JSON", '{"isDraft": true, "headRefOid": "abc1234def", "state": "OPEN"}')); sys.exit(0)
if a[0] == "api":
    path = a[2] if a[1] == "--paginate" else ""
    if "--jq" not in a or not path.startswith("repos/{owner}/{repo}/commits/abc1234def/"):
        sys.stderr.write("gh stub: unexpected %r\n" % a); sys.exit(1)
    if "/check-runs" in path:
        if "filter=all" not in path:  # every attempt, never only the latest
            sys.stderr.write("gh stub: check runs read without filter=all: %r\n" % a); sys.exit(1)
        if os.environ.get("GH_FAIL") == "api":
            sys.stderr.write("gh: HTTP 403 rate limited\n"); sys.exit(1)
        sys.stdout.write(os.environ.get("RUNS", "")); sys.exit(0)
    if "/status?" in path:
        if os.environ.get("GH_FAIL") == "status":
            sys.stderr.write("gh: HTTP 502\n"); sys.exit(1)
        sys.stdout.write(os.environ.get("STATUSES", "")); sys.exit(0)
sys.stderr.write("gh stub: unexpected %r\n" % a); sys.exit(1)
STUB
chmod +x "$WORK/bin/gh"; export PATH="$WORK/bin:$PATH"
t() { OUT="$(python3 "$TOOL" "$@" 2>&1)"; RC=$?; }
run() { printf '{"id": %s, "name": "%s", "status": "%s", "conclusion": %s, "started_at": "%s", "html_url": "https://example.com/r/%s", "output": {"title": "%s"}, "app": {"slug": "%s"}, "check_suite": {"id": %s}}\n' "$1" "$2" "$3" "$4" "$5" "$1" "${6:-}" "${APP:-github-actions}" "${SUITE:-500}"; }
status() { printf '{"context": "%s", "state": "%s", "description": "%s", "target_url": "https://example.com/s/%s"}\n' "$1" "$2" "${3:-}" "$1"; }

RUNS="$(run 1 licence completed '"success"' 2026-12-01T10:00:00Z; run 2 secret-scan completed '"success"' 2026-12-01T10:00:00Z; run 3 lint completed '"skipped"' 2026-12-01T10:00:00Z; run 4 sast in_progress null 2026-12-01T10:00:00Z)" t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: CLEAN at abc1234: 2 passed, 1 still running (not waited for), 1 held for the ready flip" ] && ok "(1) passed, running and held checks: CLEAN, the running one not waited for" || bad "(1) $RC $OUT"

RUNS="$(run 1 licence completed '"failure"' 2026-12-01T10:00:00Z "1 dependency has a licence not on the allow list"; run 2 secret-scan completed '"success"' 2026-12-01T10:00:00Z; run 3 sast completed '"timed_out"' 2026-12-01T10:00:00Z)" t 7
[ "$RC" = 1 ] && [ "$OUT" = "DRAFT CHECKS: FAILED 2 at abc1234: licence [1 dependency has a licence not on the allow list] https://example.com/r/1; sast https://example.com/r/3" ] && ok "(2) a failure and a timeout are both FAILED, each with its title and link" || bad "(2) $RC $OUT"

RUNS="$(run 1 licence completed '"failure"' 2026-12-01T10:00:00Z; run 5 licence completed '"success"' 2026-12-01T10:05:00Z)" t 7
[ "$RC" = 0 ] && [[ "$OUT" == "DRAFT CHECKS: CLEAN at abc1234: 1 passed"* ]] && ok "(3) only the newest run of a check counts: a rerun that passed clears it" || bad "(3) $RC $OUT"

RUNS="$(run 1 scan completed '"failure"' 2026-12-01T10:00:00Z; run 2 scan completed '"skipped"' 2026-12-01T10:05:00Z)" t 7
[ "$RC" = 1 ] && [[ "$OUT" == "DRAFT CHECKS: FAILED 1 at abc1234: scan"* ]] && ok "(3b) a later held run of a same-named job never hides a failure" || bad "(3b) $RC $OUT"

RUNS="$(run 1 lint completed '"skipped"' 2026-12-01T10:00:00Z; run 2 build completed '"stale"' 2026-12-01T10:00:00Z)" t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: NONE at abc1234: no check runs on a draft here" ] && ok "(4) only held runs: NONE, never FAILED" || bad "(4) $RC $OUT"

RUNS="$(run 1 secret-scan completed '"cancelled"' 2026-12-01T10:00:00Z; run 2 lint completed '"skipped"' 2026-12-01T10:00:00Z)" t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: CLEAN at abc1234: 0 passed, 0 still running (not waited for), 1 cancelled (not completed), 1 held for the ready flip" ] && ok "(4b) a cancelled run is named as not completed, never as held" || bad "(4b) $RC $OUT"

RUNS="" t 7
[ "$RC" = 0 ] && [[ "$OUT" == "DRAFT CHECKS: NONE at abc1234"* ]] && ok "(5) no check runs at all: NONE" || bad "(5) $RC $OUT"

PR_JSON='{"isDraft": false, "headRefOid": "abc1234def", "state": "OPEN"}' RUNS="$(run 1 licence completed '"failure"' 2026-12-01T10:00:00Z)" t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: NOT A DRAFT #7 (step 7 settles its checks)" ] && ok "(6) a pull request already marked ready is left to step 7's settle" || bad "(6) $RC $OUT"

PR_JSON='{"isDraft": true, "headRefOid": "abc1234def", "state": "CLOSED"}' t 7
[ "$RC" = 0 ] && [[ "$OUT" == "DRAFT CHECKS: NOT A DRAFT #7"* ]] && ok "(7) a closed pull request is not read" || bad "(7) $RC $OUT"

GH_FAIL=view t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: UNREADABLE pull request #7: gh: HTTP 502 (step 7 settles them)" ] && ok "(8) an unreadable pull request fails open" || bad "(8) $RC $OUT"

GH_FAIL=api t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: UNREADABLE check runs: gh: HTTP 403 rate limited on abc1234 (step 7 settles them)" ] && ok "(9) unreadable check runs fail open" || bad "(9) $RC $OUT"

GH_FAIL=status RUNS="$(run 1 licence completed '"success"' 2026-12-01T10:00:00Z)" t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: UNREADABLE commit statuses: gh: HTTP 502 on abc1234 (step 7 settles them)" ] && ok "(9a) unreadable commit statuses fail open too" || bad "(9a) $RC $OUT"

GH_FAIL=status RUNS="$(run 1 licence completed '"failure"' 2026-12-01T10:00:00Z)" t 7
[ "$RC" = 1 ] && [ "$OUT" = "DRAFT CHECKS: FAILED 1 at abc1234: licence https://example.com/r/1 (unreadable, commit statuses: gh: HTTP 502)" ] && ok "(9f) a failed check run is FAILED even when the statuses cannot be read" || bad "(9f) $RC $OUT"

GH_FAIL=api STATUSES="$(status licence/scan failure)" t 7
[ "$RC" = 1 ] && [[ "$OUT" == "DRAFT CHECKS: FAILED 1 at abc1234: licence/scan https://example.com/s/licence/scan (unreadable, check runs: gh: HTTP 403"* ]] && ok "(9g) a failed status is FAILED even when the check runs cannot be read" || bad "(9g) $RC $OUT"

RUNS="$(SUITE=501 run 1 scan completed '"failure"' 2026-12-01T10:00:00Z; SUITE=502 run 2 scan completed '"success"' 2026-12-01T10:05:00Z)" t 7
[ "$RC" = 1 ] && [ "$OUT" = "DRAFT CHECKS: FAILED 1 at abc1234: scan https://example.com/r/1" ] && ok "(9h) another workflow's passing job of the same name never hides a failure" || bad "(9h) $RC $OUT"

RUNS="$(APP=github-actions run 1 scan completed '"failure"' 2026-12-01T10:00:00Z; APP=other-scanner run 2 scan completed '"success"' 2026-12-01T10:05:00Z)" t 7
[ "$RC" = 1 ] && [ "$OUT" = "DRAFT CHECKS: FAILED 1 at abc1234: scan https://example.com/r/1" ] && ok "(9c) another app's passing check of the same name never hides a failure" || bad "(9c) $RC $OUT"

RUNS="$(run 1 lint completed '"skipped"' 2026-12-01T10:00:00Z)" STATUSES="$(status licence/scan failure 'GPL-3.0 found'; status ci/other success)" t 7
[ "$RC" = 1 ] && [ "$OUT" = "DRAFT CHECKS: FAILED 1 at abc1234: licence/scan [GPL-3.0 found] https://example.com/s/licence/scan" ] && ok "(9d) a failing commit status is FAILED, with its description and link" || bad "(9d) $RC $OUT"

STATUSES="$(status ext/scan pending; status ext/licence success)" t 7
[ "$RC" = 0 ] && [ "$OUT" = "DRAFT CHECKS: CLEAN at abc1234: 1 passed, 1 still running (not waited for), 0 held for the ready flip" ] && ok "(9e) a pending status is still running, a successful one passed" || bad "(9e) $RC $OUT"

mkdir "$WORK/nogh"; ln -s "$(command -v python3)" "$WORK/nogh/python3"
PATH="$WORK/nogh" t 7
[ "$RC" = 0 ] && [[ "$OUT" == "DRAFT CHECKS: UNREADABLE"* ]] && ok "(9b) no gh at all fails open, never as FAILED" || bad "(9b) $RC $OUT"

t; [ "$RC" = 2 ] && ok "(10) no argument: usage, exit 2" || bad "(10) $RC $OUT"
t abc; [ "$RC" = 2 ] && ok "(11) a non-number: usage, exit 2" || bad "(11) $RC $OUT"

[ "$FAIL" = 0 ] && echo "draft-checks: all passed" || { echo "draft-checks: FAILED"; exit 1; }
