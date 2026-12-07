#!/bin/bash
# Tests for skills/build-item/scripts/launcher-hooks.py — an outside launcher's two hooks: with no
# `launcher` block nothing runs; the before-claim hook sees the actual next ticket on its input and
# may let it through or hold it, the run naming the rule that held it; a hook that fails, exits
# non-zero or runs past its limit holds the ticket and says so, never lets it through unseen; the
# after-landing hook is told about a landed ticket exactly once per merge commit, and a failing one
# never stops the loop; the command comes only from the repository's config; bad input exits 2
# with one line and no traceback. Real processes in a temporary git repository; no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/build-item/scripts/launcher-hooks.py"
FAIL=0; bad() { echo "  FAIL $1"; FAIL=1; }
export PYTHONDONTWRITEBYTECODE=1
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

OUT="$(python3 - "$HELPER" "$TMP" <<'PY'
import json, os, subprocess, sys
helper, tmp = sys.argv[1], sys.argv[2]
repo = os.path.join(tmp, "repo")
os.makedirs(os.path.join(repo, ".claude"))
subprocess.run(["git", "init", "-q", repo], check=True)
env = dict(os.environ, XDG_CACHE_HOME=os.path.join(tmp, "cache"), DEVSTRIDE_MACHINE_NAME="mac-one",
           CLAUDE_CODE_SESSION_ID="s-1")
seen = os.path.join(tmp, "seen.jsonl")

def check(name, ok, detail=""):
    print(("  ok   " if ok else "  FAIL ") + name + ("" if ok else "  -- %r" % (detail,)))

def config(block):
    with open(os.path.join(repo, ".claude", "ds-config.json"), "w") as handle:
        json.dump({} if block is None else {"launcher": block}, handle)

def run(which, request, cwd=repo):
    p = subprocess.run([sys.executable, helper, which], input=json.dumps(request), capture_output=True, text=True,
                       cwd=cwd, env=env)
    return p.returncode, p.stdout.splitlines(), p.stderr

record = "cat >> '%s'; echo >> '%s'" % (seen, seen)
calls = lambda: [json.loads(l) for l in open(seen) if l.strip()] if os.path.exists(seen) else []

config(None)
code, lines, _ = run("before", {"item": "I20102"})
check("(1) no launcher block: nothing runs", code == 0 and lines == ["LAUNCHER: NOT CONFIGURED"] and not calls(), lines)

config({"beforeClaim": record + "; echo checked capacity; echo 'LAUNCHER: ALLOW'"})
code, lines, _ = run("before", {"item": "I20102", "title": "Second", "root": "I20100", "releaseUnit": "I20101"})
got = calls()[-1] if calls() else {}
check("(2) the hook sees the actual next ticket before the claim, with who asks",
      got.get("event") == "before-claim" and got.get("item") == "I20102" and got.get("releaseUnit") == "I20101"
      and got.get("machine") == "mac-one" and got.get("session") == "s-1" and got.get("checkout") == "repo", got)
check("(3) an allowing hook lets it through, its output kept as evidence",
      lines[0] == "LAUNCHER: ALLOW" and "checked capacity" in lines, lines)

config({"beforeClaim": "echo 'LAUNCHER: HOLD this ticket needs the GPU machine'"})
code, lines, _ = run("before", {"item": "I20102"})
check("(4) a hold leaves the ticket unclaimed and names the rule",
      code == 0 and lines[0] == "LAUNCHER: HOLD this ticket needs the GPU machine", lines)

config({"beforeClaim": "true"})
check("(5) exit 0 with no verdict line allows", run("before", {"item": "I20102"})[1][0] == "LAUNCHER: ALLOW")

config({"beforeClaim": "echo 'LAUNCHER: ALLOW'; exit 3"})
code, lines, _ = run("before", {"item": "I20102"})
check("(6) a hook that exits non-zero holds, whatever it printed",
      lines[0] == "LAUNCHER: HOLD the launcher's before-claim hook failed: it exited 3", lines)

config({"beforeClaim": "sleep 30", "timeoutSeconds": 1})
code, lines, _ = run("before", {"item": "I20102"})
check("(7) a hook past its limit is stopped and holds", "past its 1 s limit" in lines[0] and lines[0].startswith("LAUNCHER: HOLD"), lines)

config({"afterLanding": record + "; echo recorded"})
req = {"item": "I20102", "target": "epic", "mergeCommit": "a" * 40, "outcome": "landed"}
first, second = run("after", req)[1], run("after", req)[1]
landed = [c for c in calls() if c.get("event") == "after-landing"]
check("(8) the after-landing hook is told once per merge commit",
      first[0] == "LAUNCHER: NOTIFIED" and second[0] == "LAUNCHER: ALREADY NOTIFIED" and len(landed) == 1
      and landed[0]["mergeCommit"] == "a" * 40 and landed[0]["target"] == "epic", (first, second, landed))
check("(9) the before-claim hook is not run by an after request and vice versa",
      run("before", {"item": "I20102"})[1] == ["LAUNCHER: NOT CONFIGURED"])

config({"afterLanding": "exit 4"})
code, lines, _ = run("after", dict(req, mergeCommit="b" * 40))
check("(10) a failing after-landing hook is reported and never stops the loop",
      code == 0 and lines[0] == "LAUNCHER: FAILED it exited 4", lines)
code, lines, _ = run("after", dict(req, mergeCommit="b" * 40))
check("(11) a failed notice is tried again on the next run", lines[0] == "LAUNCHER: FAILED it exited 4", lines)

config({"beforeClaim": record})
code, lines, _ = run("before", {"item": "I20102", "command": "touch %s" % os.path.join(tmp, "owned")})
check("(12) a command in the request is never run", not os.path.exists(os.path.join(tmp, "owned")), lines)

for block, text, which in (({"beforeClaim": ""}, {"item": "I20102"}, "before"),
                           ({"beforeClaim": "true", "timeoutSeconds": 0}, {"item": "I20102"}, "before"),
                           ({"beforeClaim": {"command": "true"}}, {"item": "I20102"}, "before"),
                           ({"beforeClaim": "true"}, {"item": "x; rm"}, "before"),
                           ({"afterLanding": "true"}, {"item": "I20102", "target": "e", "mergeCommit": "zz"}, "after")):
    config(block)
    code, lines, err = run(which, text)
    check("(13) bad config or input exits 2 with one line and no traceback",
          code == 2 and "Traceback" not in err and err.count("\n") == 1, (block, code, err))
PY
)"
printf '%s\n' "$OUT"
printf '%s\n' "$OUT" | grep -q "^  FAIL" && FAIL=1
[ "$(printf '%s\n' "$OUT" | grep -c '^  ok')" -ge 17 ] || bad "fewer than 17 checks passed"
exit "$FAIL"
