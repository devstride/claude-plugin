#!/bin/bash
# Tests for skills/setup/references/ci-templates/promotion-checks.py — the checks the promotion
# workflow runs before, while and after it merges a release commit into the production branch: the
# source ref, first-parent ancestry with production holding nothing the commit lacks, the tested
# tree, the development deploy, the previous release's post-deploy check, the promotion pull
# request it opens, the checks it waits for and the merge's files. A real temporary git repository
# and a fake `gh` (fixtures/promotion/fake-gh.py).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; C="$ROOT/skills/setup/references/ci-templates/promotion-checks.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin"; printf '#!/bin/bash\nexec python3 "%s/scripts/tests/fixtures/promotion/fake-gh.py" "$@"\n' "$ROOT" > "$W/bin/gh"; chmod +x "$W/bin/gh"
export PATH="$W/bin:$PATH" PROMOTION_POLL_SECONDS=0 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test

# The history: B0, then a pull request's head X merged into develop as M (the same files as X);
# D1 on develop then X merged again as M2 (files X never had); a hotfix H on master off B0.
R="$W/repo"; git init -q -b develop "$R"; cd "$R" || exit 1
echo 1 > a; git add a; git commit -qm base; B0="$(git rev-parse HEAD)"
git checkout -qb feature; echo 2 > a; git commit -qam feature; X="$(git rev-parse HEAD)"
git checkout -q develop; git merge -q --no-ff feature -m "merge pr 7"; M="$(git rev-parse HEAD)"
git checkout -qb develop2 "$B0"; echo x > d; git add d; git commit -qm other; git merge -q --no-ff feature -m "merge pr 8"; M2="$(git rev-parse HEAD)"
git checkout -qb hot "$B0"; echo h > h; git add h; git commit -qm "hotfix: urgent"; H="$(git rev-parse HEAD)"
git checkout -q --detach "$M"
mkdir -p .claude
origin() { git update-ref refs/remotes/origin/develop "$1"; git update-ref refs/remotes/origin/master "$2"; }
fresh() { # fresh CONFIG-JSON — an empty fake-gh state and that config
  export FAKE_GH_STATE="$(mktemp -d "$W/s.XXXXXX")"; mkdir -p "$FAKE_GH_STATE/api"
  printf '%s' "$1" > .claude/ds-config.json
  export GITHUB_OUTPUT="$FAKE_GH_STATE/out" GITHUB_STEP_SUMMARY="$FAKE_GH_STATE/summary"; : > "$GITHUB_OUTPUT"
}
api() { printf '%s' "$2" > "$FAKE_GH_STATE/api/$(printf '%s' "$1" | sed 's|/|__|g').json"; }
run() { OUT="$(python3 "$C" "$@" 2>&1)"; RC=$?; }
CFG='{"release":{"productionBranch":"master","releaseSource":"develop"}}'

SH='{"release":{"productionBranch":"master","releaseSource":"develop","clearance":{"scope":"single-hop"},"promotion":{}}}'
fresh "$SH"; run source --ref refs/heads/feature
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION CHECK source: REFUSED the workflow ran from refs/heads/feature' \
  && printf '%s' "$OUT" | grep -q '^::error title=promotion::source: ' && ok "(1) a run from another branch is refused, with the annotation" || bad "(1) rc=$RC: $OUT"
fresh "$SH"; api repos/o/r/collaborators/ada/permission '{"permission":"admin","role_name":"admin"}'; run source --ref refs/heads/develop --repo o/r --actor ada
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION CHECK source: PASS running from develop, started by ada (admin)' && grep -q 'source: PASS' "$GITHUB_STEP_SUMMARY" \
  && ok "(2) a run from the release source an administrator started passes, into the job summary" || bad "(2) rc=$RC: $OUT"
fresh "$SH"; api repos/o/r/collaborators/mo/permission '{"permission":"write","role_name":"maintain"}'; run source --ref refs/heads/develop --repo o/r --actor mo
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q 'started by mo (maintain)' && ok "(2d) a maintainer may start it" || bad "(2d) rc=$RC: $OUT"
fresh "$SH"; api repos/o/r/collaborators/wes/permission '{"permission":"write","role_name":"write"}'; run source --ref refs/heads/develop --repo o/r --actor wes
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'REFUSED wes started the run with the write role on o/r; only the admin or maintain role may promote' \
  && ok "(2e) a run someone with only write access started is refused" || bad "(2e) rc=$RC: $OUT"
fresh "$SH"; run source --ref refs/heads/develop --repo o/r --actor ghost
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'REFUSED ghost started the run with the none role' && ok "(2f) an actor GitHub does not know as a collaborator is refused" || bad "(2f) rc=$RC: $OUT"
fresh "$SH"; printf 'gh: Server Error (HTTP 502)\n' > "$FAKE_GH_STATE/api/repos__o__r__collaborators__ada__permission.err"; run source --ref refs/heads/develop --repo o/r --actor ada
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'REFUSED GitHub could not answer repos/o/r/collaborators/ada/permission' && ok "(2g) a role GitHub cannot read is a refusal" || bad "(2g) rc=$RC: $OUT"
fresh "$SH"; run source --ref refs/heads/develop
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'REFUSED --repo and --actor' && ok "(2h) no actor named is a refusal" || bad "(2h) rc=$RC: $OUT"
fresh "${SH/single-hop/merge-and-deploy}"; run source --ref refs/heads/develop
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "scope is 'merge-and-deploy'; only a single-hop release is promoted" \
  && ok "(2b) a repository not releasing single-hop is refused" || bad "(2b) rc=$RC: $OUT"
fresh "${SH/,\"promotion\":{\}/}"; run source --ref refs/heads/develop
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'release.promotion is not set' && ok "(2c) no promotion block is refused" || bad "(2c) rc=$RC: $OUT"

fresh "$CFG"; origin "$M" "$B0"; run ancestry --commit "$M"
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION CHECK ancestry: PASS' && grep -qx 'production=master' "$GITHUB_OUTPUT" \
  && grep -qx 'token_secret=PROMOTION_TOKEN' "$GITHUB_OUTPUT" && grep -qx 'already=false' "$GITHUB_OUTPUT" && grep -qx 'environment=' "$GITHUB_OUTPUT" \
  && printf '%s' "$OUT" | grep -q 'is its ancestor, so merging it gives exactly its files' \
  && ok "(3) a first-parent commit production is an ancestor of passes, with its outputs" || bad "(3) rc=$RC: $OUT"
fresh "$CFG"; origin "$M" "$B0"; run ancestry --commit "$X"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "REFUSED ${X:0:12} is not on develop's first-parent history" \
  && ok "(4) a commit only reachable through a merged branch is refused" || bad "(4) rc=$RC: $OUT"
fresh "$CFG"; origin "$M" "$H"; run ancestry --commit "$M"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "REFUSED master holds changes ${M:0:12} does not: 1 commit(s) this release lacks (newest: ${H:0:7}.* hotfix: urgent); a hotfix must reach develop first" \
  && ok "(5) production holding a hotfix the release lacks is refused, naming it" || bad "(5) rc=$RC: $OUT"
fresh "$CFG"; origin "$M" "$M"; run ancestry --commit "$M"
[ "$RC" = 3 ] && printf '%s' "$OUT" | grep -q '^PROMOTION CHECK ancestry: ALREADY master already contains' && grep -qx 'already=true' "$GITHUB_OUTPUT" \
  && ok "(6) production already at the commit → 3 ALREADY (a safe retry)" || bad "(6) rc=$RC: $OUT"
fresh '{"release":{"productionBranch":"main","releaseSource":"staging","promotion":{"tokenSecret":"MERGE_TOKEN"}}}'
git update-ref refs/remotes/origin/staging "$M"; git update-ref refs/remotes/origin/main "$B0"; run ancestry --commit "$M"
[ "$RC" = 0 ] && grep -qx 'production=main' "$GITHUB_OUTPUT" && grep -qx 'token_secret=MERGE_TOKEN' "$GITHUB_OUTPUT" \
  && ok "(7) the branch names and the token's secret come from config" || bad "(7) rc=$RC: $OUT"
fresh '{"release":{"productionBranch":"master","releaseSource":"develop","promotion":{"environment":"production promotion"}}}'; origin "$M" "$B0"; run ancestry --commit "$M"
[ "$RC" = 0 ] && grep -qx 'environment=production promotion' "$GITHUB_OUTPUT" \
  && ok "(7b) release.promotion.environment names the environment the merging job runs in" || bad "(7b) rc=$RC: $OUT"
fresh '{"release":{"productionBranch":"master","releaseSource":"develop","promotion":{"environment":"x\\ny"}}}'; origin "$M" "$B0"; run ancestry --commit "$M"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'release.promotion.environment must name a GitHub environment' \
  && ok "(7c) an environment value that is no environment name is refused" || bad "(7c) rc=$RC: $OUT"
fresh "$CFG"; origin "$M" "$M"; git update-ref refs/remotes/origin/master "$(git commit-tree "$M^{tree}" -p "$M" -m 'hotfix on top')"; run ancestry --commit "$M"
[ "$RC" = 3 ] && printf '%s' "$OUT" | grep -q 'ALREADY master already contains' && ok "(6b) production already past the commit (a hotfix on top) → 3 ALREADY" || bad "(6b) rc=$RC: $OUT"
fresh "$CFG"; run ancestry --commit abc
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'full 40-character commit id' && ok "(8) a short commit id is refused" || bad "(8) rc=$RC: $OUT"
# An earlier promotion's merge on production (PM: B0 and M, with M's files) that the next release
# commit N lacks changes no file, so N still merges into production as exactly N's files.
PM="$(git commit-tree "$M^{tree}" -p "$B0" -p "$M" -m 'Promote M')"
N="$(echo n > "$W/n" && git hash-object -w "$W/n" >/dev/null && git commit-tree "$(printf '100644 blob %s\ta\n100644 blob %s\tn\n' "$(git rev-parse "$M:a")" "$(git hash-object -w "$W/n")" | git mktree)" -p "$M" -m 'merge pr 9')"
fresh "$CFG"; origin "$N" "$PM"; run ancestry --commit "$N"
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "master (at ${PM:0:12}) holds only earlier promotions' merges beyond it" && grep -qx 'already=false' "$GITHUB_OUTPUT" \
  && ok "(8b) production holding only an earlier promotion's merge the commit lacks passes" || bad "(8b) rc=$RC: $OUT"
HP="$(git commit-tree "$H^{tree}" -p "$PM" -m 'hotfix: on top of the promotion')"
fresh "$CFG"; origin "$N" "$HP"; run ancestry --commit "$N"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "REFUSED master holds changes ${N:0:12} does not: 1 commit(s) this release lacks (newest: ${HP:0:7} hotfix: on top of the promotion)" \
  && ok "(8c) a change on production beside an earlier promotion's merge is refused, naming it" || bad "(8c) rc=$RC: $OUT"
fresh "$CFG"; origin "$N" "$PM"; run ancestry --commit "$M"
[ "$RC" = 3 ] && grep -qx 'already=true' "$GITHUB_OUTPUT" && ok "(8d) a commit an earlier promotion merged → 3 ALREADY" || bad "(8d) rc=$RC: $OUT"
fresh '{"release":{"promotion":{"tokenSecret":"bad name"}}}'; origin "$M" "$B0"; run ancestry --commit "$M"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "tokenSecret must name an Actions secret" && ok "(8e) a token secret name no secret can have is refused" || bad "(8e) rc=$RC: $OUT"
git update-ref refs/remotes/origin/develop "$M"

DEV='{"release":{"productionBranch":"master","releaseSource":"develop","devDeployVerification":"bash '"$W"'/verify.sh","promotion":{"devDeployWaitMinutes":1}}}'
printf '#!/bin/bash\n[ "$RELEASE_COMMIT" = "%s" ] || exit 9\nn=$(cat "$FAKE_GH_STATE/n" 2>/dev/null || echo 0); echo $((n+1)) > "$FAKE_GH_STATE/n"\nseq=$(cat "$FAKE_GH_STATE/seq"); code=$(echo "$seq" | cut -d, -f$((n+1))); echo "said $code"; exit ${code:-2}\n' "$M" > "$W/verify.sh"
fresh "$DEV"; echo 2,2,0 > "$FAKE_GH_STATE/seq"; run dev-deploy --commit "$M"
[ "$RC" = 0 ] && [ "$(printf '%s' "$OUT" | grep -c '^waiting: said 2')" = 2 ] && printf '%s' "$OUT" | grep -q '^PROMOTION CHECK dev-deploy: PASS the development environment serves' \
  && ok "(9) not deployed yet is asked again until it is served" || bad "(9) rc=$RC: $OUT"
fresh "$DEV"; echo 1 > "$FAKE_GH_STATE/seq"; run dev-deploy --commit "$M"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'REFUSED the development deploy of .* failed (said 1)' && ok "(10) a failed development deploy is refused" || bad "(10) rc=$RC: $OUT"
fresh "${DEV/\"devDeployWaitMinutes\":1/\"devDeployWaitMinutes\":0}"; echo 2,2,2 > "$FAKE_GH_STATE/seq"; run dev-deploy --commit "$M"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'still does not serve .* after 0 minute(s)' && ok "(11) the wait ends in a refusal, never a pass" || bad "(11) rc=$RC: $OUT"
fresh "$DEV"; echo 5 > "$FAKE_GH_STATE/seq"; run dev-deploy --commit "$M"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'exited 5, outside its contract' && ok "(12) an exit outside the contract is refused" || bad "(12) rc=$RC: $OUT"
fresh "$CFG"; run dev-deploy --commit "$M"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'REFUSED release.devDeployVerification is not set' && ok "(13) no development check configured is refused" || bad "(13) rc=$RC: $OUT"

RULES='[{"type":"pull_request","ruleset_id":1},{"type":"required_status_checks","ruleset_id":1,"parameters":{"required_status_checks":[{"context":"tests"},{"context":"lint"},{"context":"release-tower"},{"context":"scan"}]}}]'
HEADREF=t/26-12-10/release-train-26-12-10
tested() { # tested PULLS-COMMIT CHECKRUNS STATUSES
  api "repos/o/r/commits/$1/pulls" '[{"number":7,"base":{"ref":"develop"},"merged_at":"2026-12-10T00:00:00Z","merge_commit_sha":"'$1'","head":{"sha":"'$X'","ref":"'$HEADREF'"}}]'
  api repos/o/r/rules/branches/master "$RULES"
  api "repos/o/r/commits/$X/check-runs" '{"check_runs":'"$2"'}'
  api "repos/o/r/commits/$X/status" '{"statuses":'"$3"'}'
  run tested --commit "$1" --repo o/r
}
GREEN='[{"id":1,"name":"tests","status":"completed","conclusion":"failure"},{"id":2,"name":"tests","status":"completed","conclusion":"success"},{"id":3,"name":"lint","status":"completed","conclusion":"success"}]'
fresh "$CFG"; origin "$M" "$B0"; tested "$M" "$GREEN" '[{"context":"scan","state":"success"}]'
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "PASS pull request #7 merged as ${M:0:12}; its head ${X:0:12} passed tests, lint, scan" \
  && ok "(14) every required check green on the head (newest run, or a status) passes; release-tower is not asked" || bad "(14) rc=$RC: $OUT"
fresh "$CFG"; tested "$M" '[{"id":3,"name":"tests","status":"completed","conclusion":"skipped"},{"id":4,"name":"lint","status":"in_progress"}]' '[]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'did not pass every check master requires: tests (skipped in a workflow run that did not succeed), lint (in_progress), scan (absent)' \
  && ok "(15) a skip with no workflow run to read, running and missing checks are refused, each named" || bad "(15) rc=$RC: $OUT"
SKIP='{"id":3,"name":"tests","status":"completed","conclusion":"skipped","check_suite":{"id":50}}'
fresh "$CFG"; api repos/o/r/check-suites/50 '{"status":"completed","conclusion":"success"}'; tested "$M" '['"$SKIP"',{"id":4,"name":"lint","status":"completed","conclusion":"success"}]' '[{"context":"scan","state":"success"}]'
[ "$RC" = 0 ] && ok "(15b) a check its succeeded workflow skipped passes beside ones that passed" || bad "(15b) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/check-suites/50 '{"status":"completed","conclusion":"failure"}'; tested "$M" '['"$SKIP"',{"id":4,"name":"lint","status":"completed","conclusion":"success"}]' '[{"context":"scan","state":"success"}]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'tests (skipped in a workflow run that did not succeed)' && ok "(15g) a check skipped in a workflow run that failed (a job it needs failed) is refused" || bad "(15g) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/check-suites/50 '{"status":"in_progress","conclusion":null}'; tested "$M" '['"$SKIP"',{"id":4,"name":"lint","status":"completed","conclusion":"success"}]' '[{"context":"scan","state":"success"}]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'tests (skipped in a workflow run still in_progress)' && ok "(15h) a check skipped in a workflow run still going is pending, never failed" || bad "(15h) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/check-suites/50 '{"status":"completed","conclusion":"success"}'; tested "$M" '['"$SKIP"',{"id":4,"name":"lint","status":"completed","conclusion":"neutral","check_suite":{"id":50}},{"id":5,"name":"scan","status":"completed","conclusion":"skipped","check_suite":{"id":50}}]' '[]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'passed none of the checks master requires' && ok "(15c) every check skipped is refused" || bad "(15c) rc=$RC: $OUT"
HEADREF=t/26-12-10/I1-feature; fresh "$CFG"; tested "$M" "$GREEN" '[{"context":"scan","state":"success"}]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'is not a release: only a release-train snapshot' && ok "(15d) a merged pull request that is not a release is refused" || bad "(15d) rc=$RC: $OUT"
HEADREF=t/26-12-10/sync-master-into-develop-2; fresh "$CFG"; tested "$M" "$GREEN" '[{"context":"scan","state":"success"}]'
[ "$RC" = 0 ] && ok "(15e) the sync of production into the source is a release commit too" || bad "(15e) rc=$RC: $OUT"
HEADREF=t/26-12-10/release-train-26-12-10
RULES0="$RULES"; RULES='[{"type":"pull_request","ruleset_id":1}]'; fresh "$CFG"; tested "$M" '[]' '[]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'require no status checks, so nothing proves' && ok "(15f) rules that require no check are refused" || bad "(15f) rc=$RC: $OUT"
RULES="$RULES0"
fresh "$CFG"; tested "$M" '[{"id":5,"name":"tests","status":"completed","conclusion":"success"},{"id":9,"name":"tests","status":"completed","conclusion":"failure"},{"id":3,"name":"lint","status":"completed","conclusion":"success"}]' '[{"context":"scan","state":"success"}]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'tests (failure)' && ok "(16) the newest run of a check decides" || bad "(16) rc=$RC: $OUT"
fresh "$CFG"; tested "$M" '[{"id":1,"name":"tests","status":"completed","conclusion":"failure"},{"id":3,"name":"lint","status":"completed","conclusion":"success"}]' '[{"context":"tests","state":"success"},{"context":"scan","state":"success"}]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'tests (failure)' && ok "(16b) a status never covers a check run that failed" || bad "(16b) rc=$RC: $OUT"
RULES='[{"type":"required_status_checks","ruleset_id":1,"parameters":{"required_status_checks":[{"context":"tests","integration_id":15368}]}}]'
fresh "$CFG"; tested "$M" '[{"id":7,"name":"tests","status":"completed","conclusion":"success","app":{"id":1}}]' '[{"context":"tests","state":"success"}]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'tests (absent from the app the rules name)' && ok "(16c) a check the rules pin to an app counts only from that app" || bad "(16c) rc=$RC: $OUT"
fresh "$CFG"; tested "$M" '[{"id":7,"name":"tests","status":"completed","conclusion":"success","app":{"id":15368}}]' '[]'
[ "$RC" = 0 ] && ok "(16d) the pinned app's own run passes" || bad "(16d) rc=$RC: $OUT"
RULES='[{"type":"pull_request","ruleset_id":1},{"type":"required_status_checks","ruleset_id":1,"parameters":{"required_status_checks":[{"context":"tests"},{"context":"lint"},{"context":"release-tower"},{"context":"scan"}]}}]'
fresh "$CFG"; git update-ref refs/remotes/origin/develop "$M2"; tested "$M2" "$GREEN" '[{"context":"scan","state":"success"}]'
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "does not hold the files pull request #7's head ${X:0:12} was tested with" \
  && ok "(17) a merge whose files differ from the tested head is refused" || bad "(17) rc=$RC: $OUT"
fresh "$CFG"; api "repos/o/r/commits/$M/pulls" '[]'; run tested --commit "$M" --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'is not the merge of a pull request into develop' && ok "(18) a commit no pull request merged is refused" || bad "(18) rc=$RC: $OUT"
fresh "$CFG"; run tested --commit "$M" --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'REFUSED GitHub could not answer' && ok "(19) GitHub unreadable is a refusal" || bad "(19) rc=$RC: $OUT"
printf '#!/bin/bash\n[ "$RELEASE_COMMIT" = "%s" ] && echo "tree reused" && exit 0; exit 1\n' "$M" > "$W/tested.sh"
TT='{"release":{"promotion":{"testedTreeScript":"bash '"$W"'/tested.sh"}}}'
pullof() { api "repos/o/r/commits/$M/pulls" '[{"number":7,"base":{"ref":"develop"},"merged_at":"2026-12-10T00:00:00Z","merge_commit_sha":"'$M'","head":{"sha":"'$X'","ref":"'$1'"}}]'; }
fresh "$TT"; pullof t/26-12-10/release-train-26-12-10; run tested --commit "$M" --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q 'PASS release.promotion.testedTreeScript proved .* tested (tree reused)' && ! grep -q 'check-runs\|rules/' "$FAKE_GH_STATE/calls.log" \
  && ok "(20) a configured tested-tree script decides once the release is found, and no check is read" || bad "(20) rc=$RC: $OUT"
fresh "$TT"; pullof t/26-12-10/I1-feature; run tested --commit "$M" --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'is not a release' && ok "(20b) ...but never for a merge that is not a release" || bad "(20b) rc=$RC: $OUT"

GATED='{"release":{"productionBranch":"master","releaseSource":"develop","clearance":{"scope":"merge-and-deploy"}}}'
pd() { api "repos/o/r/commits/$1/status" '{"statuses":[{"context":"release/post-deploy","state":"'$2'","description":"by a release"}]}'; }
nostatus() { api "repos/o/r/commits/$1/status" '{"statuses":[{"context":"other","state":"success"}]}'; }
fresh "$GATED"; origin "$M" "$H"; nostatus "$H"; pd "$B0" failure; run post-deploy --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "REFUSED the previous release's post-deploy check on ${B0:0:12} is failure" \
  && ok "(21) the newest post-deploy status below a hotfix tip decides: failure refuses" || bad "(21) rc=$RC: $OUT"
fresh "$GATED"; origin "$M" "$H"; nostatus "$H"; pd "$B0" failure; run post-deploy --repo o/r --override
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q 'is failure; overridden' && ok "(22) --override passes it, saying so" || bad "(22) rc=$RC: $OUT"
fresh "$GATED"; origin "$M" "$H"; nostatus "$H"; pd "$B0" pending; run post-deploy --repo o/r --override
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'is still pending; wait for it' && ok "(22b) --override never passes a check still pending" || bad "(22b) rc=$RC: $OUT"
fresh "$GATED"; origin "$M" "$H"; pd "$H" success; pd "$B0" failure; run post-deploy --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "post-deploy check on ${H:0:12} passed" && ok "(23) the newest status wins over an older failure" || bad "(23) rc=$RC: $OUT"
fresh "$GATED"; origin "$M" "$PM"; api "repos/o/r/commits/$PM/status" '{"statuses":[]}'; run post-deploy --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "REFUSED the previous release's post-deploy check on ${PM:0:12} is absent (the check never ran)" \
  && ok "(24) a promotion's merge whose check never ran holds the next one" || bad "(24) rc=$RC: $OUT"
fresh "$GATED"; origin "$M" "$H"; nostatus "$H"; api "repos/o/r/commits/$B0/status" '{"statuses":[]}'; run post-deploy --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q 'PASS no earlier release on master' \
  && ok "(24b) a production commit that is merely also on the source is no promotion" || bad "(24b) rc=$RC: $OUT"
fresh "$GATED"; ORPHAN="$(git commit-tree "$B0^{tree}" -m orphan)"; origin "$ORPHAN" "$H"; nostatus "$H"; nostatus "$B0"; run post-deploy --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q 'PASS no earlier release on master' && ok "(25) no earlier release at all passes, saying so" || bad "(25) rc=$RC: $OUT"

fresh "$CFG"; origin "$M" "$H"; nostatus "$H"; pd "$B0" failure; run post-deploy --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q 'PASS release.clearance.scope is release: no release posts' && [ ! -s "$FAKE_GH_STATE/calls.log" ] \
  && ok "(26) under the default scope no release posts the status, so it is not read" || bad "(26) rc=$RC: $OUT"

fresh "${GATED/merge-and-deploy/single-hop}"; origin "$M" "$H"; nostatus "$H"; pd "$B0" failure; run post-deploy --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "post-deploy check on ${B0:0:12} is failure" \
  && ok "(26b) scope single-hop is gated the same way" || bad "(26b) rc=$RC: $OUT"

fresh '{"release":{"clearance":{"scope":"merge_and_deploy"}}}'; run post-deploy --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "scope is 'merge_and_deploy'; it must be" && ok "(27) a mistyped scope is refused, never read as ungated" || bad "(27) rc=$RC: $OUT"


# open: the promotion ref and pull request, as the merging identity.
REF="promote/${M:0:12}"; REFK="promote__${M:0:12}"
PULL='{"number":501,"created_at":"2026-12-13T00:00:00Z","state":"open","head":{"sha":"'$M'","ref":"'$REF'"}}'
fresh "$CFG"; export GH_TOKEN=t; api repos/o/r/pulls '[]'; api POST/repos/o/r/pulls "$PULL"; run open --commit "$M" --repo o/r --release 26-12-13
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "^PROMOTION CHECK open: PASS pull request #501 ($REF, opened) promotes ${M:0:12} into master" && grep -qx 'pr=501' "$GITHUB_OUTPUT" \
  && grep -q '"--method", "POST", "repos/o/r/git/refs", "-f", "ref=refs/heads/'$REF'", "-f", "sha='$M'"' "$FAKE_GH_STATE/calls.log" \
  && grep -q '"--method", "POST", "repos/o/r/pulls", "-f", "title=Promote 26-12-13 to master", "-f", "head='$REF'", "-f", "base=master"' "$FAKE_GH_STATE/calls.log" \
  && ok "(28) open points promote/<commit> at the commit and opens its pull request into production" || bad "(28) rc=$RC: $OUT"
fresh "$CFG"; echo "$M" > "$FAKE_GH_STATE/tip-$REFK"; api repos/o/r/pulls "[$PULL]"; run open --commit "$M" --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "PASS pull request #501 ($REF, reused)" && ! grep -q '"POST"' "$FAKE_GH_STATE/calls.log" \
  && ok "(29) a second run reuses the ref and the open pull request" || bad "(29) rc=$RC: $OUT"
fresh "$CFG"; echo "$B0" > "$FAKE_GH_STATE/tip-$REFK"; run open --commit "$M" --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "the promotion ref $REF already points at ${B0:0:12}, not ${M:0:12}" && ok "(30) a promotion ref at another commit is refused" || bad "(30) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/pulls '[]'; api POST/repos/o/r/pulls '{"number":502,"head":{"sha":"'$B0'","ref":"'$REF'"}}'; run open --commit "$M" --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "pull request #502 from $REF is at ${B0:0:12}, not ${M:0:12}" && ok "(30b) a pull request whose head is not the commit is refused" || bad "(30b) rc=$RC: $OUT"
fresh "$CFG"; GH_TOKEN= run open --commit "$M" --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'the secret PROMOTION_TOKEN (release.promotion.tokenSecret) is empty or not set' && [ ! -s "$FAKE_GH_STATE/calls.log" ] \
  && ok "(31) no token in the secret is refused before anything is written" || bad "(31) rc=$RC: $OUT"

# checks: every check production requires, run on the pull request after it opened, then GitHub's merge state.
LATE='"started_at":"2026-12-13T01:00:00Z"'
# GitHub Actions runs of the promotion pull request's own workflow run (check suite 70, for the ref
# promote/<commit>, the only pull-request run of its workflow); suite 71 is the release source's push
# of the same commit, which GitHub's list of the promotion ref's pull-request runs never names.
GA='"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":70}'
# release-tower comes from its own pull_request_target workflow run (suite 74), as the shipped
# release-tower.yaml makes it.
GT='"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":74}'
GREENRUNS='{"check_runs":[{"id":11,"name":"tests","status":"completed","conclusion":"success",'$LATE','$GA'},{"id":12,"name":"lint","status":"completed","conclusion":"success",'$LATE','$GA'},{"id":13,"name":"release-tower","status":"completed","conclusion":"success",'$LATE','$GT'}]}'
SCAN='{"statuses":[{"context":"scan","state":"success","updated_at":"2026-12-13T01:00:00Z"}]}'
prstate() { api repos/o/r/pulls/501 '{"number":501,"created_at":"2026-12-13T00:00:00Z","state":"open","head":{"sha":"'$M'","ref":"'$REF'"},"mergeable_state":"'$1'"}'; }
PRRUNS() { # PRRUNS [WORKFLOW:SUITE:RUN ...] — the promotion ref's pull-request workflow runs, suite 70's always first
  local out='{"id":700,"workflow_id":1,"check_suite_id":70,"head_branch":"'$REF'"},{"id":740,"workflow_id":9,"check_suite_id":74,"head_branch":"'$REF'"}' one
  for one in "$@"; do out="$out"',{"id":'${one##*:}',"workflow_id":'${one%%:*}',"check_suite_id":'$(printf '%s' "$one" | cut -d: -f2)',"head_branch":"'$REF'"}'; done
  api repos/o/r/actions/runs '{"workflow_runs":['"$out"']}'; }
clear() { echo "$B0" > "$FAKE_GH_STATE/tip-master"; PRRUNS
  api repos/o/r/check-suites/70 '{"head_branch":"'$REF'","status":"completed","conclusion":"success"}'; api repos/o/r/check-suites/71 '{"head_branch":"develop","status":"completed","conclusion":"success"}'
  api "repos/o/r/compare/$M...$B0" '{"merge_base_commit":{"commit":{"tree":{"sha":"T0"}}}}'; api "repos/o/r/git/commits/$B0" '{"tree":{"sha":"T0"}}'
  printf 'gh: Branch not protected (HTTP 404)\n' > "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"; }
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; api "repos/o/r/commits/$M/status" "$SCAN"
api "repos/o/r/commits/$M/check-runs" '{"__seq__":[{"check_runs":[{"id":11,"name":"tests","status":"in_progress",'$LATE'}]},'"$GREENRUNS"']}'
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^waiting: tests (in_progress), lint (absent), release-tower (absent)' \
  && printf '%s' "$OUT" | grep -q 'PASS pull request #501 passed tests, lint, release-tower, scan; GitHub reads it clean, so it merges plainly' && grep -qx 'admin=false' "$GITHUB_OUTPUT" \
  && ok "(32) checks waits for every required check, release-tower included, then a clean pull request merges plainly" || bad "(32) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; api "repos/o/r/commits/$M/status" "$SCAN"
api "repos/o/r/commits/$M/check-runs" '{"check_runs":[{"id":9,"name":"tests","status":"completed","conclusion":"skipped","started_at":"2026-12-12T00:00:00Z"},{"id":12,"name":"lint","status":"completed","conclusion":"success",'$LATE'},{"id":13,"name":"release-tower","status":"completed","conclusion":"success",'$LATE'}]}'
PROMOTION_CHECKS_MINUTES=0 run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "pull request #501's checks have not all finished after 0 minute(s): tests (absent)" \
  && ok "(33) a run from before the pull request opened (the source's own push) never counts" || bad "(33) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; api "repos/o/r/commits/$M/status" "$SCAN"
api "repos/o/r/commits/$M/check-runs" '{"check_runs":[{"id":11,"name":"tests","status":"completed","conclusion":"failure",'$LATE'},{"id":12,"name":"lint","status":"in_progress",'$LATE'}]}'
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'pull request #501 did not pass every check master requires: tests (failure)' && ! printf '%s' "$OUT" | grep -q '^waiting' \
  && ok "(34) a failed check refuses at once" || bad "(34) rc=$RC: $OUT"
PUSHED='{"id":21,"name":"tests","status":"completed","conclusion":"success","started_at":"2026-12-13T02:00:00Z","app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":71}}'
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; api "repos/o/r/commits/$M/status" "$SCAN"
api "repos/o/r/commits/$M/check-runs" '{"check_runs":[{"id":11,"name":"tests","status":"in_progress",'$LATE','$GA'},'"$PUSHED"',{"id":12,"name":"lint","status":"completed","conclusion":"success",'$LATE','$GA'},{"id":13,"name":"release-tower","status":"completed","conclusion":"success",'$LATE','$GT'}]}'
PROMOTION_CHECKS_MINUTES=0 run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "pull request #501's checks have not all finished after 0 minute(s): tests (in_progress)" && ! grep -q 'admin=' "$GITHUB_OUTPUT" \
  && ok "(34b) a later run of the same commit for the release source's push never stands in for the pull request's own run" || bad "(34b) rc=$RC: $OUT"
# Two pull-request runs of one workflow on the promotion branch, an older (suite 72) and a newer
# (suite 73); a re-run in the older suite has the higher job id, but GitHub reads the newest run.
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; PRRUNS 2:72:720 2:73:730; api "repos/o/r/commits/$M/status" "$SCAN"
api repos/o/r/check-suites/72 '{"head_branch":"'$REF'","status":"completed","conclusion":"success"}'; api repos/o/r/check-suites/73 '{"head_branch":"'$REF'","status":"completed","conclusion":"failure"}'
api "repos/o/r/commits/$M/check-runs" '{"check_runs":[{"id":40,"name":"tests","status":"completed","conclusion":"success",'$LATE',"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":72}},{"id":30,"name":"tests","status":"completed","conclusion":"failure",'$LATE',"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":73}},{"id":12,"name":"lint","status":"completed","conclusion":"success",'$LATE','$GA'},{"id":13,"name":"release-tower","status":"completed","conclusion":"success",'$LATE','$GT'}]}'
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'pull request #501 did not pass every check master requires: tests (failure)' && ! grep -q 'admin=' "$GITHUB_OUTPUT" \
  && ok "(34e) the newest check suite on the promotion branch decides, never a higher job id in an older one" || bad "(34e) rc=$RC: $OUT"
# The newer run of that workflow (suite 73) has not created the required job yet while the older
# (suite 72) passed it: GitHub reads the job as expected, so it waits, never the older pass.
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate blocked; clear; PRRUNS 2:72:720 2:73:730; api "repos/o/r/commits/$M/status" "$SCAN"
api repos/o/r/check-suites/72 '{"head_branch":"'$REF'","status":"completed","conclusion":"success"}'; api repos/o/r/check-suites/73 '{"head_branch":"'$REF'","status":"in_progress","conclusion":null}'
api "repos/o/r/commits/$M/check-runs" '{"check_runs":[{"id":40,"name":"tests","status":"completed","conclusion":"success",'$LATE',"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":72}},{"id":41,"name":"setup","status":"completed","conclusion":"success",'$LATE',"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":73}},{"id":12,"name":"lint","status":"completed","conclusion":"success",'$LATE','$GA'},{"id":13,"name":"release-tower","status":"completed","conclusion":"success",'$LATE','$GT'}]}'
PROMOTION_CHECKS_MINUTES=0 run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "pull request #501's checks have not all finished after 0 minute(s): tests (the newest run of its workflow has not reported it)" && ! grep -q 'admin=' "$GITHUB_OUTPUT" \
  && ok "(34f) a newer run of the workflow that has not reported the required job yet waits, never an older run's pass" || bad "(34f) rc=$RC: $OUT"
# The same, with a green commit status of the required name: the status never stands in for a job
# the newest run of its workflow has not reported yet.
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate blocked; clear; PRRUNS 2:72:720 2:73:730; api "repos/o/r/commits/$M/status" '{"statuses":[{"context":"tests","state":"success","updated_at":"2026-12-13T03:00:00Z"}]}'
api repos/o/r/check-suites/72 '{"head_branch":"'$REF'","status":"completed","conclusion":"success"}'; api repos/o/r/check-suites/73 '{"head_branch":"'$REF'","status":"in_progress","conclusion":null}'
api "repos/o/r/commits/$M/check-runs" '{"check_runs":[{"id":40,"name":"tests","status":"completed","conclusion":"success",'$LATE',"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":72}},{"id":41,"name":"setup","status":"completed","conclusion":"success",'$LATE',"app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":73}},{"id":12,"name":"lint","status":"completed","conclusion":"success",'$LATE','$GA'},{"id":13,"name":"release-tower","status":"completed","conclusion":"success",'$LATE','$GT'}]}'
PROMOTION_CHECKS_MINUTES=0 run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "tests (the newest run of its workflow has not reported it)" && ! grep -q 'admin=' "$GITHUB_OUTPUT" \
  && ok "(34g) a green commit status never stands in for a job the newest run of its workflow has not reported" || bad "(34g) rc=$RC: $OUT"
grep 'actions/runs' "$FAKE_GH_STATE/calls.log" | grep -q 'branch=promote' && ! grep 'actions/runs' "$FAKE_GH_STATE/calls.log" | grep -q 'event=' \
  && ok "(34h) the newest run of every workflow on the promotion branch counts, whatever started it (release-tower is a pull_request_target run)" || bad "(34h) $(grep 'actions/runs' "$FAKE_GH_STATE/calls.log")"
# A job of a required name that ran only on another branch (the release source's push, suite 71)
# is no older run of the promotion's: the promotion's own green status of that name still passes.
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; api "repos/o/r/commits/$M/status" '{"statuses":[{"context":"scan","state":"success","updated_at":"2026-12-13T01:00:00Z"},{"context":"tests","state":"success","updated_at":"2026-12-13T03:00:00Z"}]}'
api "repos/o/r/commits/$M/check-runs" '{"check_runs":['"$PUSHED"',{"id":12,"name":"lint","status":"completed","conclusion":"success",'$LATE','$GA'},{"id":13,"name":"release-tower","status":"completed","conclusion":"success",'$LATE','$GT'}]}'
PROMOTION_CHECKS_MINUTES=0 run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 0 ] && ! printf '%s' "$OUT" | grep -q 'not reported it' \
  && ok "(34i) another branch's job never holds back the promotion's own status of that name" || bad "(34i) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"
api "repos/o/r/commits/$M/status" '{"statuses":[{"context":"tests","state":"failure","updated_at":"2026-12-13T01:00:00Z"},{"context":"scan","state":"success","updated_at":"2026-12-13T01:00:00Z"}]}'
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'did not pass every check master requires: tests (its commit status is failure)' \
  && ok "(34c) a commit status of a required name that failed fails it, beside a check run that passed" || bad "(34c) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate clean; clear; api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"
api "repos/o/r/commits/$M/status" '{"statuses":[{"context":"tests","state":"pending","updated_at":"2026-12-13T01:00:00Z"},{"context":"scan","state":"success","updated_at":"2026-12-13T01:00:00Z"}]}'
PROMOTION_CHECKS_MINUTES=0 run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'have not all finished after 0 minute(s): tests (its commit status is pending)' \
  && ok "(34d) a commit status of a required name still pending waits, beside a check run that passed" || bad "(34d) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate behind; clear; api "repos/o/r/commits/$M/status" "$SCAN"; api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "GitHub reads it behind (production holds only earlier promotions' merges beyond it, which change no file), so the identity merges it as an administrator" \
  && grep -qx 'admin=true' "$GITHUB_OUTPUT" && ok "(35) behind only by earlier promotions' merges → merged as an administrator" || bad "(35) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master '[{"type":"pull_request","ruleset_id":1,"parameters":{"required_approving_review_count":1}},{"type":"required_status_checks","ruleset_id":1,"parameters":{"required_status_checks":[{"context":"tests"}]}}]'
prstate blocked; clear; api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"; api "repos/o/r/commits/$M/status" '{"statuses":[]}'
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'pull request #501 is blocked and master requires an approval (ruleset id 1), which an administrator.s merge would skip' \
  && ! grep -q 'admin=' "$GITHUB_OUTPUT" && ok "(36) an approval the rules require is never skipped" || bad "(36) rc=$RC: $OUT"
# An administrator's merge passes only rules this script models; anything else is refused, named.
adminrefused() { # adminrefused LABEL RULES-JSON EXPECTED-TEXT [PROTECTION-JSON]
  fresh "$CFG"; api repos/o/r/rules/branches/master "$2"; prstate behind; clear; api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"; api "repos/o/r/commits/$M/status" '{"statuses":[]}'
  if [ -n "${4:-}" ]; then rm "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"; api repos/o/r/branches/master/protection "$4"; fi
  run checks --commit "$M" --pr 501 --repo o/r
  [ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "pull request #501 is behind and master requires $3, which an administrator.s merge would skip" \
    && ! grep -q 'admin=' "$GITHUB_OUTPUT" && ok "$1" || bad "$1 rc=$RC: $OUT"
}
TESTS='{"type":"required_status_checks","ruleset_id":1,"parameters":{"required_status_checks":[{"context":"tests"}]}}'
adminrefused "(36b) a rule it does not model (linear history) is never bypassed" '[{"type":"pull_request","ruleset_id":1},{"type":"required_linear_history","ruleset_id":4},'"$TESTS"']' 'the rule required_linear_history (ruleset id 4)'
adminrefused "(36c) a merge queue is never bypassed" '[{"type":"merge_queue","ruleset_id":5},'"$TESTS"']' 'the rule merge_queue (ruleset id 5)'
adminrefused "(36d) required conversation resolution is never bypassed" '[{"type":"pull_request","ruleset_id":1,"parameters":{"required_approving_review_count":0,"required_review_thread_resolution":true}},'"$TESTS"']' 'resolved conversations (ruleset id 1)'
adminrefused "(36e) a pull request rule that allows no merge commit is never bypassed" '[{"type":"pull_request","ruleset_id":1,"parameters":{"allowed_merge_methods":["squash"]}},'"$TESTS"']' 'a merge method other than a merge commit (ruleset id 1)'
adminrefused "(36f) code owner review is never bypassed" '[{"type":"pull_request","ruleset_id":1,"parameters":{"require_code_owner_review":true}},'"$TESTS"']' 'an approval (ruleset id 1)'
adminrefused "(36g) classic protection requiring reviews is never bypassed" "[$TESTS]" 'classic branch protection requiring reviews' '{"required_pull_request_reviews":{"required_approving_review_count":1}}'
adminrefused "(36h) classic protection requiring status checks is never bypassed" "[$TESTS]" 'classic branch protection requiring status checks' '{"required_status_checks":{"contexts":["tests"],"checks":[{"context":"tests"}]}}'
adminrefused "(36k) classic protection requiring linear history is never bypassed" "[$TESTS]" 'classic branch protection requiring linear history' '{"required_linear_history":{"enabled":true}}'
adminrefused "(36l) classic protection requiring resolved conversations is never bypassed" "[$TESTS]" 'classic branch protection requiring resolved conversations' '{"required_conversation_resolution":{"enabled":true}}'
fresh "$CFG"; api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":2},{"type":"deletion","ruleset_id":1},{"type":"non_fast_forward","ruleset_id":1},{"type":"creation","ruleset_id":3},{"type":"pull_request","ruleset_id":1,"parameters":{"allowed_merge_methods":["merge","squash","rebase"],"required_approving_review_count":0,"required_review_thread_resolution":false,"required_reviewers":[]}},{"type":"required_status_checks","ruleset_id":1,"parameters":{"strict_required_status_checks_policy":true,"required_status_checks":[{"context":"tests"}]}}]'
prstate blocked; clear; rm "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"
api repos/o/r/branches/master/protection '{"enforce_admins":{"enabled":false},"required_linear_history":{"enabled":false},"allow_force_pushes":{"enabled":false}}'
api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"; api "repos/o/r/commits/$M/status" '{"statuses":[]}'
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 0 ] && grep -qx 'admin=true' "$GITHUB_OUTPUT" && printf '%s' "$OUT" | grep -q 'GitHub reads it blocked (the rules let only a bypass merge), so the identity merges it as an administrator' \
  && ok "(36i) every rule modelled, and classic protection requiring neither reviews nor checks → merged as an administrator" || bad "(36i) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "[$TESTS]"; prstate behind; clear; rm "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"
api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"; api "repos/o/r/commits/$M/status" '{"statuses":[]}'
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'the classic branch protection of master cannot be read' && ! grep -q 'admin=' "$GITHUB_OUTPUT" \
  && ok "(36j) classic protection it cannot read refuses an administrator's merge" || bad "(36j) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate behind; clear; api "repos/o/r/git/commits/$B0" '{"tree":{"sha":"T9"}}'; api "repos/o/r/commits/$M/status" "$SCAN"; api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "master moved to ${B0:0:12}, which holds changes ${M:0:12} does not (a hotfix)" && ! grep -q 'admin=' "$GITHUB_OUTPUT" \
  && ok "(37) production moving on with a change of its own while the checks ran is refused" || bad "(37) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/rules/branches/master "$RULES"; prstate dirty; clear; api "repos/o/r/commits/$M/status" "$SCAN"; api "repos/o/r/commits/$M/check-runs" "$GREENRUNS"
run checks --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'cannot merge: GitHub reads it dirty' && ok "(38) a conflict is refused, never merged as an administrator" || bad "(38) rc=$RC: $OUT"

# merged: the merge commit holds exactly the checked files, and the ref goes.
MC=1111111111111111111111111111111111111111
fresh "$CFG"; api repos/o/r/pulls/501 '{"number":501,"merged":true,"merge_commit_sha":"'$MC'","head":{"sha":"'$M'"}}'
api "repos/o/r/git/commits/$MC" '{"tree":{"sha":"aaaaaaaaaaaaaaaa"}}'; api "repos/o/r/git/commits/$M" '{"tree":{"sha":"bbbbbbbbbbbbbbbb"}}'
run merged --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "master's merge commit $MC holds the files aaaaaaaaaaaa, not the files bbbbbbbbbbbb of the checked commit $M: production now differs from what was checked" \
  && ! grep -q '"DELETE"' "$FAKE_GH_STATE/calls.log" && ok "(39) a merge whose files differ from the checked commit is refused, naming both" || bad "(39) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/pulls/501 '{"number":501,"merged":true,"merge_commit_sha":"'$MC'","head":{"sha":"'$M'"}}'
api "repos/o/r/git/commits/$MC" '{"tree":{"sha":"aaaaaaaaaaaaaaaa"}}'; api "repos/o/r/git/commits/$M" '{"tree":{"sha":"aaaaaaaaaaaaaaaa"}}'
run merged --commit "$M" --pr 501 --repo o/r
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "PASS pull request #501 merged ${M:0:12} into master as $MC, with exactly its files; deleted $REF" && grep -qx "merge=$MC" "$GITHUB_OUTPUT" \
  && grep -q '"--method", "DELETE", "repos/o/r/git/refs/heads/'$REF'"' "$FAKE_GH_STATE/calls.log" && ok "(40) the same files pass, and the promotion ref is deleted" || bad "(40) rc=$RC: $OUT"
fresh "$CFG"; api repos/o/r/pulls/501 '{"number":501,"merged":false,"head":{"sha":"'$M'"}}'; run merged --commit "$M" --pr 501 --repo o/r
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'pull request #501 has not merged' && ok "(41) a pull request that did not merge is refused" || bad "(41) rc=$RC: $OUT"

[ "$FAIL" = 0 ] && echo "promotion-checks: all passed" || { echo "promotion-checks: FAILED"; exit 1; }
