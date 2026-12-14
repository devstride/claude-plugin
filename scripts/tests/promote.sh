#!/bin/bash
# Tests for skills/release/scripts/promote.sh — dispatching the promotion workflow for a release
# commit, waiting for its run and reporting PROMOTED (naming the promotion pull request and its
# merge commit), REFUSED (with the workflow's own reason), RUNNING or UNKNOWN; `production`, which
# says whether production holds anything the commit lacks; and `doctor`, which names what the
# promotion still needs. A fake `gh` (fixtures/promotion/fake-gh.py); no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; P="$ROOT/skills/release/scripts/promote.sh"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin"; printf '#!/bin/bash\nexec python3 "%s/scripts/tests/fixtures/promotion/fake-gh.py" "$@"\n' "$ROOT" > "$W/bin/gh"; chmod +x "$W/bin/gh"
export PATH="$W/bin:$PATH" PROMOTE_REPO=o/r PROMOTE_POLL_SECONDS=0 PROMOTE_FIND_SECONDS=0
C=cccccccccccccccccccccccccccccccccccccccc; O=0000000000000000000000000000000000000000
CFG='{"release":{"productionBranch":"master","releaseSource":"develop","promotion":{"workflow":"promote-production.yaml","tokenSecret":"ACTIONS_TOKEN","devDeployWaitMinutes":1}}}'
MC=1111111111111111111111111111111111111111
PR501='{"number":501,"base":{"ref":"master"},"merged_at":"x","merge_commit_sha":"'$MC'","head":{"ref":"promote/'${C:0:12}'","sha":"'$C'"}}'
merged() { # merged — the promotion pull request #501 that merged $C into master as $MC. As on GitHub,
  # the pull requests read by the commit name only the release's own pull request into develop (the
  # one that brought it to the default branch); the promotion's is found only by its head ref.
  api "repos/o/r/commits/$C/pulls" '[{"number":7,"base":{"ref":"develop"},"merged_at":"x","merge_commit_sha":"'$C'","head":{"sha":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"}}]'
  api repos/o/r/pulls "[$PR501]"
  api "repos/o/r/git/commits/$MC" '{"tree":{"sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}'; api "repos/o/r/git/commits/$C" '{"tree":{"sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}'
}
fresh() { # fresh CONFIG-JSON
  export FAKE_GH_STATE="$(mktemp -d "$W/s.XXXXXX")"; mkdir -p "$FAKE_GH_STATE/api" "$FAKE_GH_STATE/repo/.claude" "$FAKE_GH_STATE/repo/sub"
  printf '%s' "$1" > "$FAKE_GH_STATE/repo/.claude/ds-config.json"; cd "$FAKE_GH_STATE/repo/sub" || exit 1
  echo "$O" > "$FAKE_GH_STATE/tip-master"
}
put() { printf '%s' "$2" > "$FAKE_GH_STATE/$1"; }
api() { printf '%s' "$2" > "$FAKE_GH_STATE/api/$(printf '%s' "$1" | sed 's|/|__|g').json"; }
run() { OUT="$(bash "$P" "$@" 2>&1)"; RC=$?; }
calls() { grep -c "$1" "$FAKE_GH_STATE/calls.log" 2>/dev/null || true; }

fresh '{"release":{}}'; run "$C"
[ "$RC" = 1 ] && [ "$OUT" = "PROMOTION: REFUSED release.promotion is not configured: this repository has no promotion workflow" ] \
  && ok "(1) no release.promotion → REFUSED, not configured" || bad "(1) rc=$RC: $OUT"
fresh "$CFG"; run abc
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q 'full 40-character commit id' && ok "(2) a short commit id is refused" || bad "(2) rc=$RC: $OUT"
fresh "$CFG"; echo "$MC" > "$FAKE_GH_STATE/tip-master"; api "repos/o/r/compare/$C...$MC" '{"status":"ahead"}'; merged; run "$C"
[ "$RC" = 0 ] && [ "$OUT" = "PROMOTION: PROMOTED master holds ${C:0:12} through pull request #501, merge commit $MC" ] && [ "$(calls '"workflow", "run"')" = 0 ] \
  && ok "(3) production already holding the commit → PROMOTED, naming the promotion pull request and its merge commit; nothing dispatched" || bad "(3) rc=$RC: $OUT"
[ "$(grep -c '"api", "repos/o/r/pulls?state=closed&base=master&head=o:promote/'${C:0:12}'&per_page=100"' "$FAKE_GH_STATE/calls.log")" = 1 ] \
  && ok "(3a) the promotion pull request is found by its head ref, promote/<12 of the commit>, closed, into production; never by the commit's own pull requests" \
  || bad "(3a) $(cat "$FAKE_GH_STATE/calls.log")"
fresh "$CFG"; echo "$MC" > "$FAKE_GH_STATE/tip-master"; api "repos/o/r/compare/$C...$MC" '{"status":"ahead"}'; merged; api repos/o/r/pulls '[]'; run "$C"
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q "^PROMOTION: UNKNOWN master holds ${C:0:12}, but no merged promotion pull request from promote/${C:0:12} has it as its head" \
  && ok "(3b) production holding the commit with no promotion pull request to name (the commit's own pull request into develop is no promotion) → UNKNOWN, never PROMOTED" || bad "(3b) rc=$RC: $OUT"
fresh "$CFG"; echo "$MC" > "$FAKE_GH_STATE/tip-master"; api "repos/o/r/compare/$C...$MC" '{"status":"ahead"}'; merged
api repos/o/r/pulls '[{"number":500,"base":{"ref":"master"},"merged_at":null,"merge_commit_sha":"'$MC'","head":{"ref":"promote/'${C:0:12}'","sha":"'$C'"}}]'; run "$C"
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q "^PROMOTION: UNKNOWN master holds ${C:0:12}, but no merged promotion pull request" \
  && ok "(3c) a promotion pull request closed without merging is never named → UNKNOWN" || bad "(3c) rc=$RC: $OUT"
fresh "$CFG"; echo "$MC" > "$FAKE_GH_STATE/tip-master"; api "repos/o/r/compare/$C...$MC" '{"status":"ahead"}'; merged; rm "$FAKE_GH_STATE/api/repos__o__r__pulls.json"; run "$C"
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q "^PROMOTION: UNKNOWN master holds ${C:0:12}, but its promotion pull request (from promote/${C:0:12}) cannot be read" \
  && ok "(3d) the pull requests it cannot read → UNKNOWN" || bad "(3d) rc=$RC: $OUT"
fresh "$CFG"; echo "$MC" > "$FAKE_GH_STATE/tip-master"; api "repos/o/r/compare/$C...$MC" '{"status":"ahead"}'; merged; api "repos/o/r/git/commits/$MC" '{"tree":{"sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}'; run "$C"
[ "$RC" = 1 ] && [ "$OUT" = "PROMOTION: REFUSED master's merge commit $MC (pull request #501) holds the files bbbbbbbbbbbb, not the files aaaaaaaaaaaa of the release commit ${C:0:12}: production differs from what was checked; revert the merge" ] \
  && [ "$(calls '"workflow", "run"')" = 0 ] && ok "(3e) a promotion whose merge commit holds other files than the release commit (its check after the merge refused) → REFUSED on a retry, never PROMOTED" || bad "(3e) rc=$RC: $OUT"
fresh "$CFG"; echo "$MC" > "$FAKE_GH_STATE/tip-master"; api "repos/o/r/compare/$C...$MC" '{"status":"ahead"}'; merged; rm "$FAKE_GH_STATE/api/repos__o__r__git__commits__$MC.json"; run "$C"
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q "^PROMOTION: UNKNOWN master holds ${C:0:12} through pull request #501, but the files of its merge commit $MC cannot be read" \
  && ok "(3f) a merge commit whose files cannot be read → UNKNOWN" || bad "(3f) rc=$RC: $OUT"
fresh "$CFG"; put run-99.json '{"status":"completed","conclusion":"success","url":"https://example.test/runs/99"}'; put tip-after-master "$C"; merged
run "$C" --release 26-12-10
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "^PROMOTION: PROMOTED master holds ${C:0:12} through pull request #501, merge commit $MC (https://example.test/runs/99)$" \
  && grep -q '"workflow", "run", "promote-production.yaml", "--repo", "o/r", "--ref", "develop", "-f", "commit='$C'", "-f", "release=26-12-10"\]' "$FAKE_GH_STATE/calls.log" \
  && ok "(4) dispatches from the release source, waits, and reports PROMOTED once production moved" || bad "(4) rc=$RC: $OUT"
fresh "$CFG"; put run-99.json '{"status":"completed","conclusion":"failure","url":"https://example.test/runs/99"}'
put jobs-99.json '{"jobs":[{"databaseId":501,"name":"Check the release commit","conclusion":"failure"}]}'
api repos/o/r/check-runs/501/annotations '[{"title":"promotion","message":"ancestry: not a fast-forward of master"},{"title":"other","message":"x"}]'
run "$C"
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION: REFUSED ancestry: not a fast-forward of master (https://example.test/runs/99)" ] \
  && ok "(5) a refusal carries the workflow's own reason and the run's link" || bad "(5) rc=$RC: $OUT"
fresh "$CFG"; put runs.json '[{"databaseId":42,"displayTitle":"Promote r ('$C')","headBranch":"develop","status":"in_progress","conclusion":"","url":"https://example.test/runs/42"}]'
put run-42.json '{"status":"completed","conclusion":"success","url":"https://example.test/runs/42"}'; put tip-after-master "$C"; merged; run "$C"
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^Waiting on the promotion run already in progress' && [ "$(calls '"workflow", "run"')" = 0 ] \
  && ok "(6) a run already in progress for the commit is waited on, never dispatched twice" || bad "(6) rc=$RC: $OUT"
fresh "$CFG"; put run-99.json '{"status":"completed","conclusion":"success","url":"u"}'; put tip-after-master "$C"; merged; run "$C" --override-post-deploy
[ "$RC" = 0 ] && [ "$(calls 'override_post_deploy=true')" = 1 ] && ok "(7) --override-post-deploy is passed to the workflow" || bad "(7) rc=$RC: $OUT"
fresh "$CFG"; touch "$FAKE_GH_STATE/no-run"; run "$C"
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q '^PROMOTION: UNKNOWN promote-production.yaml was started .* but its run has not appeared' \
  && ok "(8) a dispatched run that never appears → UNKNOWN, exit 2" || bad "(8) rc=$RC: $OUT"
fresh "$CFG"; put run-99.json '{"status":"completed","conclusion":"success","url":"u"}'; run "$C"
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q '^PROMOTION: UNKNOWN the run passed but master does not hold' && ok "(9) a green run that did not move production is never PROMOTED" || bad "(9) rc=$RC: $OUT"
fresh "${CFG/\"devDeployWaitMinutes\":1/\"devDeployWaitMinutes\":0}"; put run-99.json '{"status":"in_progress","conclusion":"","url":"u"}'; PROMOTE_MARGIN_MINUTES=0 run "$C"
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q '^PROMOTION: RUNNING' && ok "(10) a run still going at the end of the wait → RUNNING, exit 2" || bad "(10) rc=$RC: $OUT"

ready() {
  api repos/o/r '{"default_branch":"develop"}'
  api repos/o/r/contents/.github/workflows/promote-production.yaml '{"type":"file"}'
  api repos/o/r/contents/.github/scripts/promotion-checks.py '{"type":"file"}'
  api repos/o/r/actions/secrets/ACTIONS_TOKEN '{"name":"ACTIONS_TOKEN"}'
  api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":12},{"type":"deletion","ruleset_id":11},{"type":"pull_request","ruleset_id":11},{"type":"required_status_checks","ruleset_id":11,"parameters":{"strict_required_status_checks_policy":true,"required_status_checks":[{"context":"tests"}]}}]'
  api repos/o/r/rulesets/11 '{"name":"master","bypass_actors":[{"actor_type":"RepositoryRole","actor_id":5,"bypass_mode":"pull_request"}]}'
  api repos/o/r/rulesets/12 '{"name":"approvers","bypass_actors":[{"actor_type":"OrganizationAdmin","actor_id":null,"bypass_mode":"pull_request"}]}'
  printf 'gh: Branch not protected (HTTP 404)\n' > "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"
  api user '{"login":"rel"}'
  api repos/o/r/collaborators/rel/permission '{"permission":"write","role_name":"maintain"}'
}
fresh "$CFG"; ready; run doctor
[ "$RC" = 0 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: READY" ] && [ "$(printf '%s' "$OUT" | grep -c '^PROMOTION READY: ')" = 12 ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the secret ACTIONS_TOKEN (release.promotion.tokenSecret) is a repository secret' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: master requires a pull request, so nothing pushes it directly' \
  && printf '%s' "$OUT" | grep -q "^PROMOTION READY: master's rules require the checks tests, which the promotion waits for on its pull request" \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: promote-production.yaml can be dispatched: it is on the default branch develop' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the ruleset master (id 11) lets an administrator merge a pull request past its up to date rule' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the ruleset approvers (id 12) lets an administrator merge a pull request past its update rule' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the ruleset approvers (id 12) lets no administrator bypass it outside a pull request' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: master has no classic branch protection that requires reviews, checks, linear history or resolved conversations' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: rel, the gh identity that dispatches promotions, has maintain on o/r' \
  && printf '%s' "$OUT" | grep -q "^PROMOTION WARNING: release.promotion.environment is not set, so the secret ACTIONS_TOKEN reaches every branch's workflows: anyone who can push a workflow to a branch can merge into master" \
  && ! printf '%s' "$OUT" | grep -qi 'deploy key' \
  && ok "(11) doctor: the files, the token's secret, a required pull request, an administrator's merge for pull requests only and no classic protection → READY, one line per requirement; no environment → a WARNING, never a GAP" || bad "(11) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__actions__secrets__ACTIONS_TOKEN.json"; api repos/o/r/actions/organization-secrets '{"secrets":[{"name":"ACTIONS_TOKEN"}]}'; run doctor
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the secret ACTIONS_TOKEN (release.promotion.tokenSecret) reaches this repository from the organization' \
  && ok "(11b) doctor: an organization secret that reaches the repository is READY" || bad "(11b) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__actions__secrets__ACTIONS_TOKEN.json"
api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":12},{"type":"deletion","ruleset_id":11}]'
api repos/o/r/rulesets/12 '{"name":"approvers","bypass_actors":[{"actor_type":"Team","actor_id":3,"bypass_mode":"always"},{"actor_type":"RepositoryRole","actor_id":2,"bypass_mode":"pull_request"}]}'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 4" ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: no secret ACTIONS_TOKEN (release.promotion.tokenSecret) reaches this repository' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: master requires no pull request' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the ruleset approvers (id 12) lets no administrator merge a pull request past its update rule, so the identity in ACTIONS_TOKEN cannot merge' \
  && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: master's rules require no named status check, so a promotion has nothing to wait for on its pull request and refuses" \
  && ok "(12) doctor: a missing secret, no required pull request, no required check and no administrator's bypass are each a GAP" || bad "(12) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r/rulesets/12 '{"name":"approvers","bypass_actors":[{"actor_type":"OrganizationAdmin","actor_id":null,"bypass_mode":"always"}]}'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 2" ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the ruleset approvers (id 12) lets an administrator bypass it always, not only for a pull request, so the identity in ACTIONS_TOKEN could push or force-push master directly' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the ruleset approvers (id 12) lets no administrator merge a pull request past its update rule' \
  && ok "(12b) doctor: an administrator's bypass in mode always is a GAP, never the merge it needs" || bad "(12b) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r/rulesets/11 '{"name":"master","bypass_actors":[{"actor_type":"RepositoryRole","actor_id":5,"bypass_mode":"pull_request"},{"actor_type":"OrganizationAdmin","actor_id":null,"bypass_mode":"always"}]}'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 1" ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the ruleset master (id 11) lets an administrator bypass it always' \
  && ok "(12c) doctor: an always bypass beside a pull-request one is still a GAP" || bad "(12c) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"
api repos/o/r/branches/master/protection '{"required_pull_request_reviews":{"required_approving_review_count":1},"required_status_checks":{"contexts":["tests"],"checks":[{"context":"tests"}]}}'; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: master uses classic branch protection that requires reviews and status checks; use a ruleset' \
  && ok "(12d) doctor: classic branch protection that requires reviews or checks is a GAP" || bad "(12d) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"
api repos/o/r/branches/master/protection '{"required_signatures":{"enabled":false},"enforce_admins":{"enabled":false},"allow_force_pushes":{"enabled":false},"allow_deletions":{"enabled":false}}'; run doctor
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION READY: master has no classic branch protection that requires reviews, checks, linear history or resolved conversations' \
  && ok "(12e) doctor: classic protection that requires neither reviews nor checks is READY" || bad "(12e) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the classic branch protection of master cannot be read' \
  && ok "(12f) doctor: classic protection it cannot read is a GAP, never READY" || bad "(12f) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__branches__master__protection.err"
api repos/o/r/branches/master/protection '{"required_linear_history":{"enabled":true},"required_conversation_resolution":{"enabled":true}}'; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: master uses classic branch protection that requires linear history and resolved conversations' \
  && ok "(12l) doctor: classic protection that requires linear history or resolved conversations is a GAP, as the workflow refuses it" || bad "(12l) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":12},{"type":"pull_request","ruleset_id":11},{"type":"required_status_checks","ruleset_id":11,"parameters":{"strict_required_status_checks_policy":true,"required_status_checks":[]}}]'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 1" ] \
  && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: master's rules require no named status check, so a promotion has nothing to wait for on its pull request and refuses" \
  && ok "(12m) doctor: production requiring no named check is a GAP, since the promotion refuses an empty set" || bad "(12m) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":12},{"type":"pull_request","ruleset_id":11},{"type":"required_status_checks","ruleset_id":11,"parameters":{"strict_required_status_checks_policy":true,"required_status_checks":[{"context":"release-tower"}]}}]'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 1" ] \
  && printf '%s' "$OUT" | grep -q "^PROMOTION READY: master's rules require the checks release-tower" \
  && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: master's rules require only release-tower, which the tested check does not read on the release's own pull request, and release.promotion.testedTreeScript is not set" \
  && ok "(12n) doctor: the tower check alone is a check to wait for, but with no testedTreeScript the tested check refuses, so a GAP" || bad "(12n) rc=$RC: $OUT"
fresh "${CFG/\"devDeployWaitMinutes\":1/\"devDeployWaitMinutes\":1,\"testedTreeScript\":\"true\"}"; ready; api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":12},{"type":"pull_request","ruleset_id":11},{"type":"required_status_checks","ruleset_id":11,"parameters":{"strict_required_status_checks_policy":true,"required_status_checks":[{"context":"release-tower"}]}}]'; run doctor
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q "^PROMOTION READY: master's rules require only release-tower, and release.promotion.testedTreeScript proves the release tested" \
  && ok "(12n2) doctor: the tower check alone with testedTreeScript set is READY" || bad "(12n2) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r/collaborators/rel/permission '{"permission":"write","role_name":"write"}'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 1" ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: rel, the gh identity that dispatches promotions, has write on o/r, and the promotion workflow goes on only for someone with admin or maintain' \
  && ok "(12r) doctor: a dispatching identity with only write is a GAP" || bad "(12r) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r/collaborators/rel/permission '{"permission":"admin"}'; run doctor
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION READY: rel, the gh identity that dispatches promotions, has admin on o/r' \
  && ok "(12s) doctor: an administrator read from the legacy permission field is READY" || bad "(12s) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__collaborators__rel__permission.json"; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the role of rel, the gh identity that dispatches promotions, on o/r cannot be read' \
  && ok "(12t) doctor: a role it cannot read is a GAP naming it" || bad "(12t) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r '{"default_branch":"main"}'; api "repos/o/r/contents/.github/workflows/promote-production.yaml@main" 'null'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 1" ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: promote-production.yaml cannot be dispatched yet: it is not on the default branch main and has never run, and GitHub dispatches a workflow only then; land the workflow and .github/scripts/promotion-checks.py on main first' \
  && grep -q 'contents/.github/workflows/promote-production.yaml?ref=main' "$FAKE_GH_STATE/calls.log" \
  && ok "(12o) doctor: a promotion workflow neither on the default branch nor ever run is a GAP, since GitHub cannot dispatch it" || bad "(12o) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r '{"default_branch":"main"}'; api "repos/o/r/contents/.github/workflows/promote-production.yaml@main" 'null'
api repos/o/r/actions/workflows/promote-production.yaml/runs '{"total_count":3}'; run doctor
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION READY: promote-production.yaml can be dispatched: it has run before' \
  && ok "(12p) doctor: a workflow that has run before can be dispatched from the release source" || bad "(12p) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r '{"default_branch":"main"}'; run doctor
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION READY: promote-production.yaml can be dispatched: it is on the default branch main' \
  && ok "(12q) doctor: a workflow on the default branch can be dispatched" || bad "(12q) rc=$RC: $OUT"
fresh "$CFG"; ready
api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":12},{"type":"deletion","ruleset_id":11},{"type":"pull_request","ruleset_id":11,"parameters":{"required_approving_review_count":1,"required_review_thread_resolution":true,"allowed_merge_methods":["squash"]}},{"type":"required_status_checks","ruleset_id":11,"parameters":{"strict_required_status_checks_policy":true,"required_status_checks":[{"context":"tests"}]}}]'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 3" ] \
  && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: master's pull request rule requires an approval (ruleset id 11), which the promotion's administrator merge never skips" \
  && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: master's pull request rule requires resolved conversations (ruleset id 11)" \
  && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: master's pull request rule requires a merge method other than a merge commit (ruleset id 11)" \
  && ok "(12g) doctor: each pull request setting the promotion's administrator merge refuses is a GAP, by the workflow's own rule" || bad "(12g) rc=$RC: $OUT"
for setting in '"require_code_owner_review":true' '"require_last_push_approval":true' '"required_reviewers":[{"reviewer":{"id":1}}]'; do
  fresh "$CFG"; ready
  api repos/o/r/rules/branches/master '[{"type":"update","ruleset_id":12},{"type":"pull_request","ruleset_id":11,"parameters":{'"$setting"'}},{"type":"required_status_checks","ruleset_id":11,"parameters":{"strict_required_status_checks_policy":true}}]'; run doctor
  [ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: master's pull request rule requires an approval (ruleset id 11)" \
    && ok "(12h) doctor: $setting is a GAP" || bad "(12h) $setting rc=$RC: $OUT"
done
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
tower() { # tower SCOPE CHECKER-TEXT — master is the default branch, holding that config and checker
  api repos/o/r '{"default_branch":"master"}'
  api repos/o/r/contents/.claude/ds-config.json '{"encoding":"base64","content":"'"$(b64 '{"release":{"clearance":{"scope":"'"$1"'"}}}')"'"}'
  api repos/o/r/contents/.github/scripts/release-tower-check.mjs '{"encoding":"base64","content":"'"$(b64 "$2")"'"}'
}
fresh "$CFG"; ready; tower merge-and-deploy 'const HOTFIX = 1;'; run doctor
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION WARNING: master is the default branch, so the release-tower check reads master.s own copies, and its .claude/ds-config.json has release.clearance.scope "merge-and-deploy", not single-hop and its .github/scripts/release-tower-check.mjs has no rule for promote/ branches: it refuses the first promotion pull request' \
  && printf '%s' "$OUT" | grep -q 'the owner adds the release-tower override label (releaseTower.overrideLabel) to that open pull request, then the promotion is dispatched again, which reuses it' \
  && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: READY" ] \
  && ok "(12i) doctor: production as the default branch without the single-hop config and checker is a WARNING with the way through, never a GAP" || bad "(12i) rc=$RC: $OUT"
fresh "$CFG"; ready; tower single-hop 'const PROMOTION_HEAD = /^promote\/([0-9a-f]{12})$/;'; run doctor
[ "$RC" = 0 ] && ! printf '%s' "$OUT" | grep -q 'is the default branch' && ok "(12j) doctor: production already holding them is no warning" || bad "(12j) rc=$RC: $OUT"
fresh "$CFG"; ready; tower merge-and-deploy 'x'; api repos/o/r '{"default_branch":"develop"}'; run doctor
[ "$RC" = 0 ] && ! printf '%s' "$OUT" | grep -q 'is the default branch' && ok "(12k) doctor: a default branch other than production is no warning" || bad "(12k) rc=$RC: $OUT"

# The optional fence: release.promotion.environment.
ECFG='{"release":{"productionBranch":"master","releaseSource":"develop","promotion":{"workflow":"promote-production.yaml","tokenSecret":"ACTIONS_TOKEN","environment":"promotion","devDeployWaitMinutes":1}}}'
fenced() {
  ready; rm "$FAKE_GH_STATE/api/repos__o__r__actions__secrets__ACTIONS_TOKEN.json"
  api repos/o/r/environments/promotion '{"name":"promotion","deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
  api repos/o/r/environments/promotion/deployment-branch-policies '{"total_count":1,"branch_policies":[{"name":"develop","type":"branch"}]}'
  api repos/o/r/environments/promotion/secrets/ACTIONS_TOKEN '{"name":"ACTIONS_TOKEN"}'
}
fresh "$ECFG"; fenced; run doctor
[ "$RC" = 0 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: READY" ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the environment promotion (release.promotion.environment) exists' \
  && printf '%s' "$OUT" | grep -q "^PROMOTION READY: the environment promotion admits only the branch develop, so no other branch's copy of the workflow reads the token" \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the secret ACTIONS_TOKEN (release.promotion.tokenSecret) is held in the environment promotion' \
  && printf '%s' "$OUT" | grep -q '^PROMOTION READY: the secret ACTIONS_TOKEN is not also a repository or organization secret' \
  && ! printf '%s' "$OUT" | grep -q '^PROMOTION WARNING' \
  && ok "(16) doctor: an environment that admits only the release source and holds the token, with no copy elsewhere → READY, no warning" || bad "(16) rc=$RC: $OUT"
fresh "$ECFG"; fenced; api repos/o/r/environments/promotion '{"name":"promotion","deployment_branch_policy":null}'; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the environment promotion admits every branch, not only the branch develop' \
  && ok "(16b) doctor: an environment open to every branch is a GAP" || bad "(16b) rc=$RC: $OUT"
fresh "$ECFG"; fenced; api repos/o/r/environments/promotion '{"name":"promotion","deployment_branch_policy":{"protected_branches":true,"custom_branch_policies":false}}'; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the environment promotion admits every protected branch, not only the branch develop' \
  && ok "(16c) doctor: an environment open to every protected branch is a GAP" || bad "(16c) rc=$RC: $OUT"
fresh "$ECFG"; fenced; api repos/o/r/environments/promotion/deployment-branch-policies '{"branch_policies":[{"name":"develop","type":"branch"},{"name":"feature/*","type":"branch"}]}'; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the environment promotion admits branch develop, branch feature/\*, not only the branch develop' \
  && ok "(16d) doctor: an environment admitting another branch pattern too is a GAP" || bad "(16d) rc=$RC: $OUT"
fresh "$ECFG"; fenced; rm "$FAKE_GH_STATE/api/repos__o__r__environments__promotion__secrets__ACTIONS_TOKEN.json"; api repos/o/r/actions/secrets/ACTIONS_TOKEN '{"name":"ACTIONS_TOKEN"}'; run doctor
[ "$RC" = 1 ] && [ "$(printf '%s' "$OUT" | tail -1)" = "PROMOTION DOCTOR: GAPS 2" ] \
  && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the environment promotion holds no secret ACTIONS_TOKEN' \
  && printf '%s' "$OUT" | grep -q "^PROMOTION GAP: the secret ACTIONS_TOKEN is also a repository secret, which every branch's workflows read, so the environment fences nothing" \
  && ok "(16e) doctor: the token missing from the environment, or also a repository secret, is a GAP each" || bad "(16e) rc=$RC: $OUT"
fresh "$ECFG"; fenced; rm "$FAKE_GH_STATE/api/repos__o__r__environments__promotion.json"; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the environment promotion (release.promotion.environment) does not exist' \
  && ok "(16f) doctor: a named environment that does not exist is a GAP" || bad "(16f) rc=$RC: $OUT"
fresh "$CFG"; ready; api repos/o/r/rulesets/12 '{"name":"approvers"}'; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the ruleset id 12 cannot be read with its bypass list' \
  && ok "(13e) doctor: a ruleset it cannot read is a GAP, never READY" || bad "(13e) rc=$RC: $OUT"
fresh "$CFG"; ready; rm "$FAKE_GH_STATE/api/repos__o__r__rules__branches__master.json"; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: the rules on master cannot be read' && ok "(13f) doctor: rules it cannot read are a GAP" || bad "(13f) rc=$RC: $OUT"
fresh '{}'; run doctor
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q '^PROMOTION GAP: release.promotion is not configured' && ok "(13) doctor without release.promotion → one GAP" || bad "(13) rc=$RC: $OUT"

# production <commit>: does production hold anything the commit lacks? Read from a local repository.
pg() { # pg — a repository: base B, a release R on develop, production promoted R as merge PM, then N on develop
  fresh "$CFG"; G="$FAKE_GH_STATE/repo"; cd "$G" || exit 1
  git init -q -b develop . && git config user.email t@example.test && git config user.name t
  echo 1 > a && git add a && git commit -qm base && B="$(git rev-parse HEAD)"
  echo 2 > a && git commit -qam release && R="$(git rev-parse HEAD)"
  git checkout -q -b prod "$B" && git merge -q --no-ff develop -m "Promote R" && PM="$(git rev-parse HEAD)"
  git checkout -q develop && echo 3 > b && git add b && git commit -qm next && N="$(git rev-parse HEAD)"
  git update-ref refs/remotes/origin/master "$PM"
}
export PROMOTE_NO_FETCH=1
pg; run production "$N"
[ "$RC" = 0 ] && [ "$OUT" = "PRODUCTION: CLEAR $PM (master holds nothing ${N:0:12} lacks)" ] && ok "(P1) production holding only an earlier promotion's merge → CLEAR" || bad "(P1) rc=$RC: $OUT"
pg; run production "$R"
[ "$RC" = 3 ] && printf '%s' "$OUT" | grep -q "^PRODUCTION: HOLDS $PM" && ok "(P2) a commit production already holds → HOLDS (3)" || bad "(P2) rc=$RC: $OUT"
pg; git checkout -q prod && echo h > h && git add h && git commit -qm "hotfix: urgent" && HF="$(git rev-parse HEAD)" && git update-ref refs/remotes/origin/master "$HF" && git checkout -q develop; run production "$N"
[ "$RC" = 1 ] && printf '%s' "$OUT" | grep -q "^PRODUCTION: AHEAD $HF ${HF:0:7} hotfix: urgent (master holds 1 commit(s) ${N:0:12} lacks)" && ok "(P3) a hotfix production holds and the commit lacks → AHEAD, naming it" || bad "(P3) rc=$RC: $OUT"
pg; run production abc
[ "$RC" = 2 ] && printf '%s' "$OUT" | grep -q '^PRODUCTION: UNKNOWN the commit must be a full' && ok "(P4) a short commit id → UNKNOWN" || bad "(P4) rc=$RC: $OUT"
unset PROMOTE_NO_FETCH

fresh "$CFG"; echo dddddddddddddddddddddddddddddddddddddddd > "$FAKE_GH_STATE/tip-master"; api "repos/o/r/compare/$C...dddddddddddddddddddddddddddddddddddddddd" '{"status":"ahead"}'; merged; run "$C"
[ "$RC" = 0 ] && printf '%s' "$OUT" | grep -q '^PROMOTION: PROMOTED' && [ "$(calls '"workflow", "run"')" = 0 ] \
  && ok "(14) production already past the commit (a hotfix on top) → PROMOTED, nothing dispatched" || bad "(14) rc=$RC: $OUT"
fresh "$CFG"; D=dddddddddddddddddddddddddddddddddddddddd
put runs.json '[{"databaseId":42,"displayTitle":"Promote '$C' ('$D')","headBranch":"develop","status":"in_progress","conclusion":"","url":"u42"},{"databaseId":43,"displayTitle":"Promote r ('$C')","headBranch":"feature","status":"in_progress","conclusion":"","url":"u43"}]'
put run-99.json '{"status":"completed","conclusion":"success","url":"u"}'; put tip-after-master "$C"; merged; run "$C"
[ "$RC" = 0 ] && [ "$(calls '"workflow", "run"')" = 1 ] && ! printf '%s' "$OUT" | grep -q 'already in progress' \
  && ok "(15) a run naming the commit elsewhere in its title, or on another branch, is not this commit's run" || bad "(15) rc=$RC: $OUT"

[ "$FAIL" = 0 ] && echo "promote: all passed" || { echo "promote: FAILED"; exit 1; }
