#!/bin/bash
# Tests for hooks/merge-guard.py — the merge guard. A scratch repository with a bare origin (named
# by a github.com URL that git rewrites to the local bare copy, so nothing reaches the network), a
# `gh` on PATH that answers from a scenario file and logs every call, and the guard run exactly as
# hooks.json runs it: the hook payload on stdin. Each case checks that an allow prints nothing and
# a refusal prints the deny JSON with its reason. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT/hooks/merge-guard.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
# The scratch folder: every allocation and path checked BEFORE the cleanup trap is set, and the trap
# removes only a folder inside the system temp folder (never an empty path, which would be the checkout).
TEMP_ROOT="$(cd "${TMPDIR:-/tmp}" 2>/dev/null && pwd -P)" || TEMP_ROOT=""
[ -n "$TEMP_ROOT" ] && [ "$TEMP_ROOT" != / ] || { echo "merge-guard tests: no usable temp folder" >&2; exit 1; }
WORK="$(mktemp -d "$TEMP_ROOT/merge-guard.XXXXXX" 2>/dev/null)" && [ -n "$WORK" ] && WORK="$(cd "$WORK" && pwd -P)" && [ -n "$WORK" ] \
  || { echo "merge-guard tests: could not make a scratch folder" >&2; exit 1; }
case "$WORK" in "$TEMP_ROOT"/?*) ;; *) echo "merge-guard tests: $WORK is not inside $TEMP_ROOT" >&2; exit 1;; esac
cleanup() { case "$WORK" in "$TEMP_ROOT"/?*) rm -rf "$WORK";; *) echo "merge-guard tests: not removing $WORK" >&2;; esac; }
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$WORK/gitconfig"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export CLAUDE_CODE_SESSION_ID=s-test GH_LOG="$WORK/gh.log" GH_SCENARIO="$WORK/scenario.json"
unset DEVSTRIDE_MERGE_GUARD DEVSTRIDE_MERGE_GUARD_BANNER DEVSTRIDE_RULESET_EDIT CLEARANCE_HOLDER_TOKEN DEVSTRIDE_LEASE_TOKEN \
  CODEX_THREAD_ID CLEARANCE_RECORD CLEARANCE_REPO GH_REPO GH_HOST DEVSTRIDE_PY CLAUDE_PROJECT_DIR 2>/dev/null
mkdir -p "$HOME" "$WORK/bin" "$WORK/nobin"
git config --global init.defaultBranch master

# ── the stand-in gh ──
cat > "$WORK/bin/gh" <<'PY'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
host = (" GH_HOST=" + os.environ["GH_HOST"]) if os.environ.get("GH_HOST") else ""
open(os.environ["GH_LOG"], "a").write(" ".join(a) + host + "\n")
try:
    s = json.load(open(os.environ["GH_SCENARIO"]))
except Exception:
    s = {}
if a[:2] == ["repo", "view"]:
    if not s.get("defaultBranch"):
        sys.stderr.write("could not read\n"); sys.exit(1)
    print(s["defaultBranch"]); sys.exit(0)
if a[:2] == ["pr", "view"]:
    if s.get("pr") is None:
        sys.stderr.write("no pull requests found\n"); sys.exit(1)
    print(json.dumps(s["pr"])); sys.exit(0)
if a[:2] == ["pr", "list"]:
    if "--search" in a:
        import time; time.sleep(s.get("slowList", 0))
        print(json.dumps(s.get("trainPrs", []))); sys.exit(0)
    if "--head" in a or "--repo" in a:
        print("[]"); sys.exit(0)
    print(json.dumps(s.get("prodPrs", []))); sys.exit(0)
if a[:1] == ["api"] and any("/files" in x for x in a):
    print("\n".join(s.get("files", []))); sys.exit(0)
if a[:1] == ["api"] and any("/statuses" in x for x in a) and "statuses" in s:
    print(json.dumps(s["statuses"])); sys.exit(0)
if a[:1] == ["api"] and any("/collaborators/" in x for x in a):
    print(json.dumps({"permission": "admin"})); sys.exit(0)
sys.stderr.write("gh: not in this scenario\n"); sys.exit(1)
PY
chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH"
scenario() { printf '%s' "$1" > "$GH_SCENARIO"; : > "$GH_LOG"; }

# ── the scratch repository ──
git init -q --bare "$WORK/origin.git"
REPO="$WORK/repo"; git init -q "$REPO"
git -C "$REPO" config remote.origin.url git@github.com:acme/widgets.git
git -C "$REPO" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
git -C "$REPO" config url."$WORK/origin.git".insteadOf git@github.com:acme/widgets.git
echo one > "$REPO/a.txt"; git -C "$REPO" add a.txt; git -C "$REPO" commit -qm one
git -C "$REPO" branch develop
git -C "$REPO" branch release/26-01-01
git -C "$REPO" checkout -q -b feature/x
echo two > "$REPO/b.txt"; git -C "$REPO" add b.txt; git -C "$REPO" commit -qm two
git -C "$REPO" push -q origin master develop feature/x release/26-01-01 2>/dev/null
git -C "$REPO" fetch -q origin
SHA="$(git -C "$REPO" rev-parse feature/x)"
mkdir -p "$REPO/.claude"

BASE_CFG='{"baseBranch":"develop","release":{"productionBranch":"master","releaseBranchPattern":"release/<YY-MM-DD>[-n]","releaseBranchFixExclusions":["migrations/**"]},"protectedBranches":["keep/*"],"releaseTrain":{"branch":"train/release"},"epicIntegrationBranches":{"enabled":true,"pattern":"<prefix>/<YY-MM-DD>/epic-<epic-number>-<epic-title-slug>"},"releaseTower":{"hotfixPattern":"*/hotfix/**"}}'
CLEAR_CFG="$(python3 -c 'import json,sys; c=json.loads(sys.argv[1]); c["release"]["clearance"]={"provider":"github"}; print(json.dumps(c))' "$BASE_CFG")"
cfg() { printf '%s' "$1" > "$REPO/.claude/ds-config.json"; }
with() { python3 -c 'import json,sys; c=json.loads(sys.argv[1]); c.update(json.loads(sys.argv[2])); print(json.dumps(c))' "$1" "$2"; }

# guard MODE COMMAND — runs the hook as hooks.json does, from the scratch repository; sets OUT (stdout) and RC
guard() { guard_in "$REPO" "$@"; }
# guard_in FOLDER MODE COMMAND — the same, with the session in FOLDER
guard_in() {
  OUT="$(python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' "$3" "$1" \
    | python3 "$HOOK" "$2" 2>/dev/null)"; RC=$?
}
# denied TEXT — the last run printed exactly one deny JSON whose reason contains TEXT
denied() {
  printf '%s' "$OUT" | python3 -c '
import json, sys
d = json.loads(sys.stdin.read())["hookSpecificOutput"]
assert d["hookEventName"] == "PreToolUse" and d["permissionDecision"] == "deny", d
assert sys.argv[1] in d["permissionDecisionReason"], d["permissionDecisionReason"]' "$1" 2>/dev/null && [ "$RC" = 0 ]
}
silent() { [ "$RC" = 0 ] && [ -z "$OUT" ]; }
expect_deny() { # expect_deny LABEL TEXT COMMAND
  guard check "$3"; if denied "$2"; then ok "$1"; else bad "$1: rc=$RC out=$OUT"; fi
}
expect_allow() { # expect_allow LABEL COMMAND
  guard check "$2"; if silent; then ok "$1"; else bad "$1: rc=$RC out=$OUT"; fi
}

scenario '{}'

# (1) no .claude/ds-config.json: nothing is judged and nothing printed
rm -f "$REPO/.claude/ds-config.json"
expect_allow "(1) no config: a push to the production branch passes silently" "git push origin master"

# (2) mergeGuard.enabled false: silent, banner too
cfg "$(with "$BASE_CFG" '{"mergeGuard":{"enabled":false}}')"
guard check "git push origin master"; A="$RC:$OUT"; guard banner ""; B="$RC:$OUT"
[ "$A" = "0:" ] && [ "$B" = "0:" ] && ok "(2) mergeGuard.enabled false: check and banner are silent" || bad "(2) check=$A banner=$B"
cfg "$(with "$BASE_CFG" '{"mergeGuard":null}')"
guard check "git push origin master"; A="$RC:$OUT"; guard banner ""; B="$RC:$OUT"
[ "$A" = "0:" ] && [ "$B" = "0:" ] && ok "(2b) mergeGuard null switches it off too" || bad "(2b) check=$A banner=$B"

cfg "$BASE_CFG"
# (3)-(8) pushes
expect_deny "(3) a push to the production branch is refused" "Nothing pushes to master directly" "git push origin master"
expect_deny "(4) a push to the base branch (HEAD:develop) is refused, naming the train" "One-off work lands on train/release" "git push origin HEAD:develop"
expect_deny "(5) git push --all is refused" "pushes every branch at once" "git push --all origin"
expect_deny "(6a) a force-push to the release train (protected by its key) is refused" "a protected branch" "git push --force origin feature/x:train/release"
expect_deny "(6b) a force-push to a protectedBranches entry is refused" "a protected branch" "git push -f origin keep/old"
expect_deny "(7a) deleting a protectedBranches entry is refused" "git push --delete to keep/old, a protected branch" "git push origin --delete keep/old"
expect_deny "(7b) deleting a release branch this checkout does not show as released names the fetch" "git fetch origin master develop" "git push origin --delete release/26-02-02"
expect_allow "(7c) deleting a release branch both master and develop contain passes" "git push origin --delete release/26-01-01"
expect_allow "(8a) a plain feature push passes silently" "git push origin feature/x"
expect_allow "(8b) a commit message that only mentions a push passes" "git commit -m 'never git push origin master'"
expect_deny "(8c) a push hidden in a substitution is still read" "Nothing pushes to master" 'echo "$(git push origin master)"'
expect_deny "(8d) a wrapper and a cd into a subshell do not hide it" "Nothing pushes to develop" "(cd /tmp && timeout 60 git -C $REPO push origin HEAD:develop)"

# (9) git merge while on the base branch
git -C "$REPO" checkout -q develop
expect_deny "(9) git merge while on develop is refused" "git merge while on develop" "git merge feature/x"
expect_allow "(9b) git merge --abort on develop passes" "git merge --abort"
expect_allow "(9c) git merge --ff-only on develop (it only moves the local branch forward) passes" "git merge --ff-only origin/develop"
expect_deny "(9d) a push option's value is never read as the remote or branch" "Nothing pushes to develop" "git push -o ci.skip origin"
expect_deny "(9e) the same with --push-option after the remote" "Nothing pushes to develop" "git push origin --push-option ci.skip"
expect_allow "(9f) git push --tags on develop pushes only tags, so it passes" "git push --tags origin"
expect_deny "(9g) --tags beside a branch refspec is still judged" "Nothing pushes to develop" "git push --tags origin HEAD:develop"
git -C "$REPO" checkout -q feature/x

# (10) gh pr merge into production: a feature head refused, a hotfix head passes
scenario "{\"pr\":{\"baseRefName\":\"master\",\"headRefName\":\"feature/x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/5\",\"number\":5}}"
expect_deny "(10a) gh pr merge of a feature head into master is refused" "Only a release branch (release/<YY-MM-DD>[-n]) or a hotfix branch" "gh pr merge 5 --merge"
scenario "{\"pr\":{\"baseRefName\":\"master\",\"headRefName\":\"alice/hotfix/26-01-01/fix\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/6\",\"number\":6}}"
expect_allow "(10b) gh pr merge of a hotfix into master passes" "gh pr merge 6 --merge"
scenario "{\"pr\":{\"baseRefName\":\"master\",\"headRefName\":\"feature/x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/other/pull/5\",\"number\":5}}"
cfg "$(with "$BASE_CFG" '{"mergeGuard":{"ignoredRepositories":["Acme/Other"]}}')"
expect_allow "(10c) a pull request in an ignored repository is not judged" "gh pr merge 5 --merge"
cfg "$BASE_CFG"
scenario '{}'
expect_deny "(10d) gh pr merge when gh cannot read the pull request is refused (fails closed)" "cannot tell where this pull request merges" "gh pr merge 77"
: > "$GH_LOG"
expect_allow "(10e) gh pr merge --disable-auto never merges and passes" "gh pr merge 77 --disable-auto"
[ ! -s "$GH_LOG" ] && ok "(10f) --disable-auto asks gh nothing" || bad "(10f) gh was called: $(cat "$GH_LOG")"
guard check "gh -R acme/widgets pr merge 77"
grep -q '^pr view -R acme/widgets 77 --json' "$GH_LOG" && denied "cannot tell" && ok "(10g) gh -R <repo> pr merge looks the pull request up in that repository" \
  || bad "(10g) log=$(cat "$GH_LOG") out=$OUT"

# (11) gh pr merge into the base: a ready release-train pull request holds it; none lets it through
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"feature/x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/5\",\"number\":5},\"trainPrs\":[{\"number\":9,\"title\":\"Release train: 2 one-off(s) for release 26-01-02\",\"isDraft\":false}]}"
expect_deny "(11a) a merge into develop while the train's pull request is ready there is refused" "Release-train pull request #9 is open and ready" "gh pr merge 5 --merge"
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"feature/x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/5\",\"number\":5},\"trainPrs\":[]}"
expect_allow "(11b) with no train pull request, and no migration rule at the base, the merge passes" "gh pr merge 5 --merge"
TRAIN_READY='"trainPrs":[{"number":9,"title":"Release train: 2 one-off(s) for release 26-01-02","isDraft":false}]'
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"alice/26-01-02/release-train-26-01-02\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/9\",\"number\":10},$TRAIN_READY}"
expect_allow "(11c) the release's own snapshot (<prefix>/<date>/release-train-<date>) is never held" "gh pr merge 10 --merge"
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"alice/26-01-02/sync-master-into-develop-2b\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/11\",\"number\":11},$TRAIN_READY}"
expect_allow "(11d) the sync of production into the source, with any suffix, is never held" "gh pr merge 11 --merge"
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"release-train-x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/12\",\"number\":12},$TRAIN_READY}"
expect_deny "(11e) a look-alike name outside the <prefix>/<date>/ shape is held" "Release-train pull request #9" "gh pr merge 12 --merge"

# (12) a release unit onto the train whose proof cannot be checked is refused (fails closed)
scenario "{\"pr\":{\"baseRefName\":\"train/release\",\"headRefName\":\"alice/26-01-01/epic-42-widgets\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/8\",\"number\":8}}"
expect_deny "(12) a release unit whose review proof cannot be read is refused" "could not verify its settled review proof" "gh pr merge 8 --merge --match-head-commit $SHA"

UNIT_PR="{\"baseRefName\":\"train/release\",\"headRefName\":\"alice/26-01-01/epic-42-widgets\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/8\",\"number\":8}"
PROOF='[{"id":1,"context":"devstride/reviewed","state":"success","created_at":"2026-01-01T00:00:00Z","description":"Settled review of #8 into train/release","creator":{"login":"owner","type":"User"}}]'
scenario "{\"pr\":$UNIT_PR,\"statuses\":$PROOF}"
expect_allow "(12b) a release unit with its proof, pinned to the reviewed head, passes" "gh pr merge 8 --merge --match-head-commit $SHA"
expect_deny "(12c) the same merge not pinned to the reviewed head is refused" "not pinned to it" "gh pr merge 8 --merge"
scenario "{\"pr\":$UNIT_PR,\"statuses\":[]}"
expect_deny "(12d) a release unit with no proof is sent to review" "Run /devstride:review 8 instead" "gh pr merge 8 --merge --match-head-commit $SHA"
OTHER_PR="{\"baseRefName\":\"train/release\",\"headRefName\":\"feature/x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/8\",\"number\":8}"
scenario "{\"pr\":$OTHER_PR,\"files\":[\"migrations/001.sql\"],\"statuses\":[]}"
expect_deny "(12e) a non-unit changing a releaseBranchFixExclusions path is refused" "changes migrations/001.sql" "gh pr merge 8 --merge"
scenario "{\"pr\":$OTHER_PR,\"files\":[\"migrations/001.sql\"],\"statuses\":$PROOF}"
expect_deny "(12f) the same is refused even with a review proof, as the merge gate does" "through its own pull request" "gh pr merge 8 --merge"
scenario "{\"pr\":$OTHER_PR,\"files\":[\"src/a.txt\"]}"
expect_allow "(12g) a non-unit changing nothing excluded passes without a proof" "gh pr merge 8 --merge"
cfg "$(python3 -c 'import json,sys; c=json.loads(sys.argv[1]); c["release"]["clearance"]={"provider":"github","scope":"single-hop"}; print(json.dumps(c))' "$BASE_CFG")"
scenario "{\"pr\":$OTHER_PR,\"files\":[\"migrations/001.sql\"],\"statuses\":[]}"
expect_allow "(12h) scope single-hop: a non-unit changing a releaseBranchFixExclusions path rides the train" "gh pr merge 8 --merge"
cfg "$BASE_CFG"

# (13) gh pr ready over a failed check
scenario '{"pr":{"baseRefName":"develop","url":"https://github.com/acme/widgets/pull/5","statusCheckRollup":[{"__typename":"CheckRun","name":"lint","workflowName":"ci","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:00Z"},{"__typename":"CheckRun","name":"tests","workflowName":"ci","conclusion":"SUCCESS","startedAt":"2026-01-01T00:00:00Z"}]}}'
expect_deny "(13a) gh pr ready over a failed check is refused" "1 check(s) already failed on it (lint)" "gh pr ready 5"
scenario '{"pr":{"baseRefName":"develop","url":"https://github.com/acme/widgets/pull/5","statusCheckRollup":[{"__typename":"CheckRun","name":"lint","workflowName":"ci","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:00Z"},{"__typename":"CheckRun","name":"lint","workflowName":"ci","conclusion":"SUCCESS","startedAt":"2026-01-01T01:00:00Z"}]}}'
expect_allow "(13b) a failed check that was re-run green does not hold it" "gh pr ready 5"
cfg "$(with "$BASE_CFG" '{"mergeGuard":{"trainAdvisoryChecks":["path-advice"]}}')"
scenario '{"pr":{"baseRefName":"train/release","url":"https://github.com/acme/widgets/pull/5","statusCheckRollup":[{"__typename":"CheckRun","name":"path-advice","workflowName":"ci","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:00Z"}]}}'
expect_allow "(13c) on the train, a check named in mergeGuard.trainAdvisoryChecks does not hold it" "gh pr ready 5"
scenario '{"pr":{"baseRefName":"develop","url":"https://github.com/acme/widgets/pull/5","statusCheckRollup":[{"__typename":"CheckRun","name":"path-advice","workflowName":"ci","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:00Z"}]}}'
expect_deny "(13d) into the base the same check still holds it" "already failed on it (path-advice)" "gh pr ready 5"
cfg "$BASE_CFG"

# (14) gh pr create into production
scenario '{}'
expect_allow "(14a) without release.clearance a feature head may open into master (the rule is off)" "gh pr create --base master --head feature/x"
cfg "$CLEAR_CFG"
expect_deny "(14b) with release.clearance a feature head opening into master is told to retarget" "retarget at develop" "gh pr create --base master --head feature/x"
expect_allow "(14c) a hotfix head may open into master" "gh pr create --base master --head alice/hotfix/26-01-01/fix"
expect_allow "(14d) after a branch switch on the same line the head is the shell's to know: allowed" "git switch release/26-01-01 && gh pr create --base master"
expect_deny "(14e) a release head without the clearance is told to claim it" "Claim it first through /devstride:release" "gh pr create --base master --head release/26-01-01"
expect_deny "(14f) a push to a release branch without the clearance is refused" "without the release clearance" "git push origin HEAD:release/26-01-03"
mkdir -p "$XDG_CACHE_HOME/devstride/release-clearance"
printf '{"repo":"acme/widgets","holder":"claude:s-test","user":"me","machine":"m1"}' > "$XDG_CACHE_HOME/devstride/release-clearance/acme__widgets.json"
expect_allow "(14g) the session that holds the clearance (the built-in identity) may push the release branch" "git push origin HEAD:release/26-01-03"
printf '{"repo":"acme/widgets","holder":"claude:other","user":"sam","machine":"m2","branch":"release/26-01-03","pr":12}' > "$XDG_CACHE_HOME/devstride/release-clearance/acme__widgets.json"
expect_deny "(14h) another session's clearance is named" "held by sam on m2 (release/26-01-03 #12), another session" "git push origin HEAD:release/26-01-03"
cfg "$(with "$CLEAR_CFG" '{"release":{"productionBranch":"master","releaseBranchPattern":"release/<YY-MM-DD>[-n]","clearance":{"commands":{"claim":"true","status":"true","heartbeat":"true","release":"true","adopt":"true","identity":"echo claude:other"}}}}')"
expect_allow "(14i) release.clearance.commands.identity names the holder" "git push origin HEAD:release/26-01-03"
cfg "$CLEAR_CFG"
printf '{"repo":"acme/widgets","holder":"claude:s-test","user":"me","machine":"m1"}' > "$XDG_CACHE_HOME/devstride/release-clearance/acme__widgets.json"
OUT="$(printf '{"tool_input":{"command":"git push origin HEAD:release/26-01-03"},"cwd":"%s"}' "$REPO" | CLEARANCE_HOLDER_TOKEN='a b' python3 "$HOOK" check 2>/dev/null)"; RC=$?
denied "without the release clearance" && ok "(14j) a holder token the identity script refuses (it has a space) is judged not to hold it" || bad "(14j) rc=$RC out=$OUT"
rm -f "$XDG_CACHE_HOME/devstride/release-clearance/acme__widgets.json"
cfg "$BASE_CFG"

# (15) gh api writes
expect_deny "(15a) a ruleset write is refused" "branch ruleset or protection setting" "gh api -X PUT repos/acme/widgets/rulesets/1 --input r.json"
expect_allow "(15b) with DEVSTRIDE_RULESET_EDIT=1 on the command it passes" "DEVSTRIDE_RULESET_EDIT=1 gh api -X PUT repos/acme/widgets/rulesets/1 --input r.json"
expect_deny "(15c) protection on the base branch is refused" "branch ruleset or protection setting" "gh api -X PUT repos/acme/widgets/branches/develop/protection -f x=1"
expect_deny "(15d) merging through gh api pulls/N/merge is refused" "Use gh pr merge" "gh api -X PUT repos/acme/widgets/pulls/5/merge"
expect_deny "(15e) moving the production branch through git/refs is refused" "moves the branch directly" "gh api -X PATCH repos/acme/widgets/git/refs/heads/master -f sha=abc"
expect_allow "(15f) a read passes" "gh api repos/acme/widgets/rulesets"

# (16) a config that is not JSON keeps the defaulted rules; a crash allows, and leaves one line in the log
printf '{not json' > "$REPO/.claude/ds-config.json"
expect_deny "(16a) a config that is not JSON: the base and production rules still hold on their defaults" "Nothing pushes to master" "git push origin master"
grep -q 'is not valid JSON' "$XDG_CACHE_HOME/devstride-plugin/merge-guard.log" 2>/dev/null \
  && ok "(16b) the unreadable config is logged under devstride-plugin/merge-guard.log" || bad "(16b) log: $(cat "$XDG_CACHE_HOME/devstride-plugin/merge-guard.log" 2>&1)"
cfg "$BASE_CFG"
if [ "$(id -u)" != 0 ]; then
  chmod 000 "$REPO/.claude/ds-config.json"
  expect_allow "(16d) a config that cannot be opened: the guard fails open" "git push origin master"
  chmod 644 "$REPO/.claude/ds-config.json"
  grep -q 'check: PermissionError' "$XDG_CACHE_HOME/devstride-plugin/merge-guard.log" 2>/dev/null \
    && ok "(16e) the failure is logged" || bad "(16e) log: $(cat "$XDG_CACHE_HOME/devstride-plugin/merge-guard.log" 2>&1)"
fi
OUT="$(printf 'not json {' | python3 "$HOOK" check 2>&1)"; A="$?:$OUT"
printf '' | python3 "$HOOK" check >/dev/null 2>&1; B=$?
[ "$A" = "0:" ] && [ "$B" = 0 ] && ok "(16c) an unreadable or empty payload passes silently" || bad "(16c) $A $B"

# (17) the repository's extension (mergeGuard.command)
cat > "$WORK/ext.py" <<'PY'
import json, os, sys
mode = sys.argv[1]
payload = json.loads(sys.stdin.read() or "{}")
open(os.environ["EXT_LOG"], "a").write(mode + " " + payload.get("tool_input", {}).get("command", "") + "\n")
if mode == "banner":
    print("Checkout: leased to this session"); sys.exit(0)
if "feature/x" in payload.get("tool_input", {}).get("command", ""):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                             "permissionDecisionReason": "Blocked by this repository: use its own landing command."}}))
PY
export EXT_LOG="$WORK/ext.log"; : > "$EXT_LOG"
cfg "$(with "$BASE_CFG" "{\"mergeGuard\":{\"command\":\"python3 '$WORK/ext.py'\"}}")"
expect_deny "(17a) the extension's deny passes through for a command the plugin allowed" "Blocked by this repository" "git push origin feature/x"
expect_allow "(17b) the extension's silence allows" "git push origin feature/y"
expect_deny "(17c) the plugin's own refusal wins" "Nothing pushes to master" "git push origin master feature/x"
grep -q 'master' "$EXT_LOG" && bad "(17d) the extension ran after a plugin refusal" || ok "(17d) the extension runs only after the plugin allowed"
cfg "$(with "$BASE_CFG" '{"mergeGuard":{"command":"sh -c '"'"'echo garbage; exit 3'"'"'"}}')"
expect_allow "(17e) an extension that fails allows" "git push origin feature/x"

# (18) the banner: branch kind and landing, an open release, the extension's lines last
cfg "$(with "$BASE_CFG" "{\"mergeGuard\":{\"command\":\"python3 '$WORK/ext.py'\"}}")"
scenario '{"prodPrs":[{"number":3,"headRefName":"release/26-01-01","isDraft":false}]}'
guard banner ""
case "$OUT" in
  "Branch: feature/x (a feature branch: it lands on its epic's integration branch, or on train/release as a one-off)"*"Release in progress: release/26-01-01 (PR #3 into master, ready)"*"Pushes and merges to develop and master are guarded"*"Checkout: leased to this session") ok "(18a) the banner names the branch's kind and landing, the open release, then the extension's line";;
  *) bad "(18a) banner: $OUT";;
esac
git -C "$REPO" checkout -q release/26-01-01
cfg "$BASE_CFG"; guard banner ""
case "$OUT" in "Branch: release/26-01-01 (a release branch: it merges into master through /devstride:release; fixes only)"*) ok "(18b) a release branch is named as one";; *) bad "(18b) $OUT";; esac
git -C "$REPO" checkout -q feature/x
OUT="$(printf '{"cwd":"%s"}' "$REPO" | DEVSTRIDE_MERGE_GUARD_BANNER=0 python3 "$HOOK" banner 2>&1)"; A="$?:$OUT"
OUT="$(printf '{"cwd":"%s"}' "$WORK" | python3 "$HOOK" banner 2>&1)"; B="$?:$OUT"
OUT="$(printf '{"tool_input":{"command":"git push origin master"},"cwd":"%s"}' "$REPO" | DEVSTRIDE_MERGE_GUARD=0 python3 "$HOOK" check 2>&1)"; C="$?:$OUT"
[ "$A" = "0:" ] && [ "$B" = "0:" ] && [ "$C" = "0:" ] && ok "(18c) DEVSTRIDE_MERGE_GUARD_BANNER=0, a folder outside any repository and DEVSTRIDE_MERGE_GUARD=0 are silent" \
  || bad "(18c) $A | $B | $C"

# (21) each command is judged by the repository it runs in
cfg "$BASE_CFG"; scenario '{}'
OTHER="$WORK/other"; git init -q "$OTHER"; git -C "$OTHER" commit -q --allow-empty -m one
guard_in "$WORK" check "git -C $REPO push origin HEAD:master"
denied "Nothing pushes to master" && ok "(21a) from outside any repository, git -C into a configured one is judged" || bad "(21a) $RC $OUT"
guard_in "$WORK" check "cd $REPO && git push origin develop"
denied "Nothing pushes to develop" && ok "(21b) from outside any repository, cd into a configured one is judged" || bad "(21b) $RC $OUT"
guard check "cd $OTHER && git push origin develop"; A="$RC:$OUT"
guard check "git -C $OTHER push origin develop"; B="$RC:$OUT"
: > "$GH_LOG"; guard check "cd $OTHER && gh pr merge 3"; C="$RC:$OUT"
[ "$A" = "0:" ] && [ "$B" = "0:" ] && [ "$C" = "0:" ] && [ ! -s "$GH_LOG" ] \
  && ok "(21c) cd or git -C into a repository with no config leaves it unjudged, gh pr merge there included" || bad "(21c) $A | $B | $C | $(cat "$GH_LOG")"
git init -q "$REPO/nested"; git -C "$REPO/nested" commit -q --allow-empty -m one
guard_in "$REPO/nested" check "git push origin master"; A="$RC:$OUT"
guard_in "$REPO/nested" check "cd .. && git push origin master"
[ "$A" = "0:" ] && denied "Nothing pushes to master" && ok "(21d) a nested repository with no config is unjudged, and cd .. out of it is judged" || bad "(21d) $A | $RC $OUT"
rm -rf "$REPO/nested"

# (22) another repository the line reaches never runs its own commands; the session's own does
cfg "$BASE_CFG"; scenario '{}'; : > "$EXT_LOG"; rm -f "$WORK/identity-ran"
GADGETS="$WORK/gadgets"; git init -q "$GADGETS"; git -C "$GADGETS" commit -q --allow-empty -m one
git -C "$GADGETS" config remote.origin.url git@github.com:acme/gadgets.git
mkdir -p "$GADGETS/.claude" "$XDG_CACHE_HOME/devstride/release-clearance"
with "$CLEAR_CFG" "{\"mergeGuard\":{\"command\":\"python3 '$WORK/ext.py'\"},\"release\":{\"productionBranch\":\"master\",\"releaseBranchPattern\":\"release/<YY-MM-DD>[-n]\",\"clearance\":{\"commands\":{\"identity\":\"touch '$WORK/identity-ran'; echo claude:other\"}}}}" > "$GADGETS/.claude/ds-config.json"
printf '{"repo":"acme/gadgets","holder":"claude:other","user":"sam","machine":"m2"}' > "$XDG_CACHE_HOME/devstride/release-clearance/acme__gadgets.json"
guard check "cd $GADGETS && git push origin feature/x"; A="$RC:$OUT"
[ "$A" = "0:" ] && [ ! -s "$EXT_LOG" ] && ok "(22a) cd into another repository: its mergeGuard.command is not run" || bad "(22a) $A | $(cat "$EXT_LOG")"
expect_deny "(22b) git -C into another repository: judged by the built-in identity, not its identity command" "held by sam on m2" "git -C $GADGETS push origin HEAD:release/26-01-03"
[ ! -e "$WORK/identity-ran" ] && ok "(22c) the other repository's identity command never ran" || bad "(22c) it ran"
guard_in "$GADGETS" check "git push origin feature/x"; denied "Blocked by this repository"; A=$?
guard_in "$GADGETS" check "git push origin HEAD:release/26-01-03"
[ "$A" = 0 ] && silent && [ -e "$WORK/identity-ran" ] \
  && ok "(22d) as the session's own repository, its extension and identity command do run" || bad "(22d) $A | $RC $OUT"
: > "$EXT_LOG"; CLAUDE_PROJECT_DIR="$REPO" guard_in "$GADGETS" check "git push origin feature/x"; A="$RC:$OUT"
[ "$A" = "0:" ] && [ ! -s "$EXT_LOG" ] \
  && ok "(22e) a session that started in another project and later moved its shell here does not run this repository's command" || bad "(22e) $A | $(cat "$EXT_LOG")"
LINKED="$WORK/gadgets-linked"; git -C "$GADGETS" worktree add -q "$LINKED" -b linked-x 2>/dev/null
mkdir -p "$LINKED/.claude"; cp "$GADGETS/.claude/ds-config.json" "$LINKED/.claude/ds-config.json"
: > "$EXT_LOG"; CLAUDE_PROJECT_DIR="$GADGETS" guard_in "$LINKED" check "git push origin feature/x"
denied "Blocked by this repository" && [ -s "$EXT_LOG" ] \
  && ok "(22f) a linked worktree of the session's own project is its own repository: its command runs" || bad "(22f) $RC $OUT | $(cat "$EXT_LOG")"
# (22h) git older than 2.31 echoes --path-format back: two repositories still never look like one
REALGIT="$(command -v git)"; mkdir -p "$WORK/oldgit"
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = --path-format=absolute ] && { echo --path-format=absolute; echo .git; exit 0; }; done\nexec "%s" "$@"\n' "$REALGIT" > "$WORK/oldgit/git"; chmod +x "$WORK/oldgit/git"
: > "$EXT_LOG"; PATH="$WORK/oldgit:$PATH" guard check "cd $GADGETS && git push origin feature/x"; A="$RC:$OUT"
: > "$EXT_LOG"; PATH="$WORK/oldgit:$PATH" CLAUDE_PROJECT_DIR="$GADGETS" guard_in "$LINKED" check "git push origin feature/x"
[ "$A" = "0:" ] && denied "Blocked by this repository" && [ -s "$EXT_LOG" ] \
  && ok "(22h) on git before 2.31 another repository still runs nothing, and a linked worktree is still its own" || bad "(22h) $A | $RC $OUT"
# (22i) a session started outside any repository owns none: a repository inside its folder runs nothing of its own
: > "$EXT_LOG"; CLAUDE_PROJECT_DIR="$WORK" guard_in "$GADGETS" check "git push origin feature/x"; A="$RC:$OUT"
[ "$A" = "0:" ] && [ ! -s "$EXT_LOG" ] \
  && ok "(22i) a session started outside any repository runs no repository's own command" || bad "(22i) $A | $(cat "$EXT_LOG")"
git -C "$GADGETS" worktree remove --force "$LINKED" 2>/dev/null
rm -f "$XDG_CACHE_HOME/devstride/release-clearance/acme__gadgets.json"

# (23) git -C with a folder the guard must read as the shell would, or cannot know
cfg "$BASE_CFG"; scenario '{}'
expect_deny "(23a) git -C with an unset variable is judged in the current folder" "Nothing pushes to master" 'git -C "$NOWHERE" push origin master'
guard_in "$WORK" check "git -C ~/../repo push origin master"
denied "Nothing pushes to master" && ok "(23b) a leading ~ in git -C is expanded" || bad "(23b) $RC $OUT"
expect_deny "(23c) git -C \"\$D\" reads D from an assignment on the line" "Nothing pushes to master" "D=$REPO; cd $WORK && git -C \"\$D\" push origin master"
expect_deny "(23d) git -C into a folder that does not exist is judged in the current folder" "Nothing pushes to master" "git -C $WORK/missing push origin master"

# (24) bundled short flags and abbreviated long options of git push
expect_deny "(24a) -fu is a force-push" "git push --force to train/release, a protected branch" "git push -fu origin HEAD:train/release"
expect_deny "(24b) --del is --delete" "git push --delete to keep/old" "git push --del origin keep/old"
expect_deny "(24c) -fo VALUE is a force with a push option, its value never the remote" "git push --force to keep/old" "git push -fo ci.skip origin keep/old"
expect_deny "(24d) --mir is --mirror" "pushes every branch at once" "git push --mir origin"

# (25) each local read has its own time, so a slow earlier check on the line cannot turn a refusal into an allow
git -C "$REPO" checkout -q develop
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"feature/x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/5\",\"number\":5},\"trainPrs\":[],\"slowList\":4.5}"
expect_deny "(25a) a push with no refspec after a slow gh pr merge check is still read" "Nothing pushes to develop" "gh pr merge 5 --merge; git push"
expect_deny "(25b) a git merge on develop after a slow gh pr merge check is still read" "git merge while on develop" "gh pr merge 5 --merge; git merge feature/x"
git -C "$REPO" checkout -q feature/x

# (26) gh pr create: the attached base forms, and the default branch when there is no base
cfg "$CLEAR_CFG"; scenario '{}'
expect_deny "(26a) -Bmaster is a base of master" "retarget at develop" "gh pr create -Bmaster --head feature/x"
expect_deny "(26b) --base=master is a base of master" "retarget at develop" "gh pr create --base=master --head feature/x"
scenario '{"defaultBranch":"master"}'
guard check "gh pr create -R acme/widgets --head feature/x"
denied "retarget at develop" && grep -q '^repo view acme/widgets --json defaultBranchRef' "$GH_LOG" \
  && ok "(26c) with no base, the repository's default branch is read (in the -R repository) and judged" || bad "(26c) $RC $OUT | $(cat "$GH_LOG")"
scenario '{}'
expect_allow "(26d) with no base and no readable default branch it is allowed" "gh pr create --head feature/x"
expect_allow "(26e) a body starting with -B is never read as the base" "gh pr create --base develop --body -Bmaster --head feature/x"
cfg "$BASE_CFG"

# (27) gh pr merge --delete-branch of a protected head
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"train/release\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/10\",\"number\":10},\"trainPrs\":[]}"
expect_deny "(27a) --delete-branch on the train's pull request is refused" "merge without --delete-branch" "gh pr merge 10 --merge --delete-branch"
expect_deny "(27b) so is a bundled -sd" "merge without --delete-branch" "gh pr merge 10 -sd"
expect_allow "(27c) the same merge without it passes" "gh pr merge 10 --merge"
scenario "{\"pr\":{\"baseRefName\":\"develop\",\"headRefName\":\"feature/x\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://github.com/acme/widgets/pull/5\",\"number\":5},\"trainPrs\":[]}"
expect_allow "(27d) --delete-branch of a feature head passes" "gh pr merge 5 --merge -d"

# (28) refspecs that can reach every branch
scenario '{}'
expect_deny "(28a) the matching refspec : is refused" "the matching refspec" "git push origin :"
expect_deny "(28b) so is +:" "the matching refspec" "git push origin +:"
expect_deny "(28c) a wildcard destination is refused" "wildcard refspec" "git push origin 'refs/heads/*:refs/heads/*'"

# (29) a push with no refspec goes where push.default sends it
git -C "$REPO" branch -q --set-upstream-to=origin/master feature/x
expect_allow "(29a) unset (simple): a feature branch tracking master pushes to itself" "git push"
git -C "$REPO" config push.default upstream
expect_deny "(29b) upstream: it pushes to master" "Nothing pushes to master" "git push origin"
git -C "$REPO" config push.default matching
expect_deny "(29c) matching: every branch" "push.default set to matching" "git push"
git -C "$REPO" config push.default nothing
expect_allow "(29d) nothing: it pushes nothing" "git push"
git -C "$REPO" config --unset push.default; git -C "$REPO" branch -q --unset-upstream feature/x

# (30) a pull request on a GitHub Enterprise Server host
GHE_PR="{\"baseRefName\":\"train/release\",\"headRefName\":\"alice/26-01-01/epic-42-widgets\",\"headRefOid\":\"$SHA\",\"labels\":[],\"url\":\"https://ghe.example.com/acme/widgets/pull/8\",\"number\":8}"
scenario "{\"pr\":$GHE_PR,\"statuses\":$PROOF}"
guard check "gh pr merge 8 --merge --match-head-commit $SHA"
silent && grep -q 'statuses.* GH_HOST=ghe.example.com$' "$GH_LOG" \
  && ok "(30a) a release unit on an Enterprise host is checked there (GH_HOST) and passes" || bad "(30a) $RC $OUT | $(cat "$GH_LOG")"
expect_deny "(30b) the pin it asks for names the host" "--repo ghe.example.com/acme/widgets" "gh pr merge 8 --merge"
scenario "{\"pr\":$UNIT_PR,\"statuses\":$PROOF}"
guard check "gh pr merge 8 --merge --match-head-commit $SHA"
silent && ! grep -q 'GH_HOST' "$GH_LOG" && ok "(30c) on github.com no GH_HOST is added" || bad "(30c) $RC $OUT | $(cat "$GH_LOG")"

# (31) git.exe and gh.exe
scenario '{}'
expect_deny "(31a) git.exe is git" "Nothing pushes to master" "git.exe push origin master"
expect_deny "(31b) GH.EXE is gh" "cannot tell where this pull request merges" "GH.EXE pr merge 77"

# (32) a request for help is allowed before anything is looked up
: > "$GH_LOG"; guard check "gh pr merge 77 --help"; A="$RC:$OUT"
guard check "gh pr merge -h"; B="$RC:$OUT"
[ "$A" = "0:" ] && [ "$B" = "0:" ] && [ ! -s "$GH_LOG" ] && ok "(32a) gh pr merge --help and -h pass and ask gh nothing" || bad "(32a) $A | $B | $(cat "$GH_LOG")"
expect_allow "(32b) git push --help passes" "git push origin master --help"
expect_deny "(32c) a -h that is another option's value is not a help request" "Nothing pushes to develop" "git push -o -h origin HEAD:develop"
expect_deny "(32d) nor is a --help merge subject on a refused merge" "" "gh pr merge 5 --merge --subject --help"
expect_allow "(28d) a wildcard tag push touches no branch and passes" "git push origin 'refs/tags/*:refs/tags/*'"
expect_deny "(28e) refs/*:refs/* can reach every branch and is refused" "wildcard refspec" "git push origin 'refs/*:refs/*'"
expect_deny "(28f) so can a partial name such as refs/he*" "wildcard refspec" "git push origin '+refs/he*:refs/he*'"

# (19) hooks.json registers both modes through python.sh, 30-second timeouts, and with no python they exit 0 silently
CMDS="$(python3 - "$ROOT/hooks/hooks.json" <<'PY'
import json, sys
hooks = json.load(open(sys.argv[1]))["hooks"]
found = [(e, g.get("matcher"), h) for e in hooks for g in hooks[e] for h in g["hooks"] if "hooks/merge-guard.py" in h["command"]]
assert [(e, m) for e, m, _ in found] == [("SessionStart", "startup|resume"), ("PreToolUse", "Bash|PowerShell")], found
for e, m, h in found:
    assert h.get("timeout") == 30 and h.get("type") == "command" and h["command"].startswith('. "${CLAUDE_PLUGIN_ROOT}/hooks/python.sh" || exit 0; "$DEVSTRIDE_PY" ') and h["command"].endswith("; exit 0"), h
assert all(h.get("onFailure") == "continue" for e in hooks for g in hooks[e] for h in g["hooks"]), "a hook without onFailure continue"
# Every hook is a bash line. Saying so means a Windows computer without Git for Windows shows the line from
# Claude Code, "Install Git for Windows", instead of PowerShell failing to read it; elsewhere bash is the default.
assert all(h.get("shell") == "bash" for e in hooks for g in hooks[e] for h in g["hooks"]), "a hook without shell bash"
print(found[1][2]["command"])
PY
)"; WIRED=$?
cfg "$BASE_CFG"
P='{"tool_input":{"command":"git push origin master"},"cwd":"'"$REPO"'"}'
A="$(printf '%s' "$P" | env -i PATH="$WORK/nobin" HOME="$HOME" CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>&1)"; RA=$?
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; RC=$?
if [ "$WIRED" = 0 ] && [ "$RA:$A" = "0:" ] && denied "Nothing pushes to master"; then
  ok "(19) hooks.json runs banner on SessionStart startup|resume and check on Bash and PowerShell, 30 s each; with no python3 it is silent"
else bad "(19) wired=$WIRED nopython=$RA:$A out=$OUT"; fi
# (19b) a PowerShell command is judged too, and a path ending in a backslash hides nothing after it
P='{"tool_name":"PowerShell","tool_input":{"command":"cd C:\\src\\repo\\; git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"
if denied "Nothing pushes to master"; then ok "(19b) a PowerShell push after a path ending in a backslash is refused"
else bad "(19b) out=$OUT P=$P"; fi
# (19c) a PowerShell push wrapped with a backtick line continuation, and a program named in another case
mkdir -p "$WORK/outside"
P='{"tool_name":"PowerShell","tool_input":{"command":"git push origin `\nmaster"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; denied "Nothing pushes to master"; C1=$?
P='{"tool_name":"PowerShell","tool_input":{"command":"Git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; denied "Nothing pushes to master"; C2=$?
P='{"tool_input":{"command":"GIT push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; denied "Nothing pushes to master"; C3=$?
P='{"tool_name":"PowerShell","tool_input":{"command":"# see `notes`\ngit push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; denied "Nothing pushes to master" || C3=1
P='{"tool_name":"PowerShell","tool_input":{"command":"git -c user.name=\"Build #42\" push origin `\nmaster"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; denied "Nothing pushes to master" || C3=1
P='{"tool_name":"PowerShell","tool_input":{"command":"Push-Location; Set-Location '"$WORK/outside"'; Pop-Location; git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; denied "Nothing pushes to master" || C3=1
P='{"tool_name":"PowerShell","tool_input":{"command":"git commit -m \"Fix parser.\n\nCloses #42\" `\n; git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; denied "Nothing pushes to master" || C3=1
if [ "$C1$C2$C3" = 000 ]; then ok "(19c) a backtick-continued PowerShell push and a mixed-case program name are refused"
else bad "(19c) continuation=$C1 Git=$C2 GIT=$C3"; fi
# (19d) PowerShell's own change-folder commands are followed: a push after Set-Location into the
# repository is judged by that repository's rules, from a session started outside it
mkdir -p "$WORK/outside"
for MOVE in "Set-Location $REPO" "Set-Location -LiteralPath $REPO" "Push-Location $REPO" "sl $REPO"; do
  P='{"tool_name":"PowerShell","tool_input":{"command":"'"$MOVE"'; git push origin master"},"cwd":"'"$WORK/outside"'"}'
  OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"
  denied "Nothing pushes to master" || { bad "(19d) not refused after: $MOVE (out=$OUT)"; MOVE=; break; }
done
[ -n "$MOVE" ] && ok "(19d) a push after Set-Location, Push-Location or sl into a repository is judged there"
# (19e) in Bash those names change no folder: a push after one is still judged where the shell is
P='{"tool_input":{"command":"sl '"$WORK/outside"'; git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"
E1=1; denied "Nothing pushes to master" && E1=0
P='{"tool_input":{"command":"CD '"$WORK/outside"'; git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; E2=1; denied "Nothing pushes to master" && E2=0
P='{"tool_input":{"command":"cd -Path '"$WORK/outside"'; git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; E3=1; denied "Nothing pushes to master" && E3=0
P='{"tool_name":"PowerShell","tool_input":{"command":"Set-Location; git push origin master"},"cwd":"'"$REPO"'"}'
OUT="$(printf '%s' "$P" | CLAUDE_PLUGIN_ROOT="$ROOT" /bin/sh -c "$CMDS" 2>/dev/null)"; E4=1; denied "Nothing pushes to master" && E4=0
if [ "$E1$E2$E3$E4" = 0000 ]; then ok "(19e) in Bash, sl, CD and cd -Path move nothing, and a bare Set-Location in PowerShell keeps the folder: each push is refused"
else bad "(19e) sl=$E1 CD=$E2 cd-Path=$E3 bare-Set-Location=$E4"; fi

# (20) the guard runs only the plugin's own scripts and names no repository's tooling
if ! grep -Eq 'shell=True|urllib\.request|http\.client|socket' "$HOOK" \
   && grep -q 'reviewed-status.py' "$HOOK" && grep -q 'migration-approval.py' "$HOOK"; then
  ok "(20) no shell=True and no network import; the proof and migration rules run the plugin's own scripts"
else bad "(20) the guard's imports or scripts"; fi

exit $FAIL
