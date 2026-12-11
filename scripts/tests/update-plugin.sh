#!/bin/bash
# Deterministic tests for `/devstride:update`; every Claude/network call is stubbed.
set -u
# The maintainer's own git config (diff.renames and the like) must not decide these results.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/update/scripts/update-plugin.py"
FAIL=0
ok() { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; FAIL=1; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
# Claude Code's own folder is a scratch one: the source classifier reads it, never the person's.
export CLAUDE_CONFIG_DIR="$WORK/claude-config"; mkdir -p "$CLAUDE_CONFIG_DIR/plugins"
REAL_GIT="$(command -v git)"; export REAL_GIT
mkdir -p "$WORK/bin"

cat > "$WORK/bin/git" <<'STUB'
#!/bin/bash
if [ "${1:-}" = "ls-remote" ]; then
  printf 'git:%s\n' "$*" >> "$UP_LOG"
  [ "${UP_LATEST:-}" = "unreachable" ] && exit 1
  printf 'deadbeef\trefs/tags/999.0.0\n'
  printf 'deadbeef\trefs/tags/not-devstride--v999.0.0\n'
  printf '1111111111111111111111111111111111111111\trefs/tags/devstride--v%s\n' "$UP_LATEST"
  printf '%s\trefs/tags/devstride--v%s^{}\n' "$UP_RELEASE_COMMIT" "$UP_LATEST"
  if [ "${UP_MODE:-ok}" = "pin-race" ]; then
    printf '{"plugin":{"pin":"3.0.0"}}' > "$REPO/.claude/ds-config.json"
  fi
  exit 0
fi
exec "$REAL_GIT" "$@"
STUB

cat > "$WORK/bin/claude" <<'STUB'
#!/bin/bash
printf 'keep=%s pwd=%s claude:%s\n' \
  "${CLAUDE_CODE_PLUGIN_KEEP_MARKETPLACE_ON_FAILURE:-}" "$PWD" "$*" >> "$UP_LOG"
if [ "${1:-}" = "plugin" ] && [ "${2:-}" = "list" ]; then
  count=0; [ ! -f "$UP_STATE/list-count" ] || count="$(cat "$UP_STATE/list-count")"
  count=$((count + 1)); printf '%s' "$count" > "$UP_STATE/list-count"
  if [ "${UP_MODE:-ok}" = "swap-before-update" ] && [ "$count" -eq 4 ]; then
    printf 'changed after attestation\n' > "$MARKET/race.txt"
    "$REAL_GIT" -C "$MARKET" add race.txt
    "$REAL_GIT" -C "$MARKET" commit -qm race
  fi
  if [ "${UP_MODE:-ok}" = "swap-inert-before-update" ] && [ "$count" -eq 4 ]; then
    printf 'docs moved after attestation\n' > "$MARKET/README.md"
    "$REAL_GIT" -C "$MARKET" commit -qam docs-race
  fi
  if [ -f "$UP_STATE/updated" ]; then cat "$UP_STATE/list-after.json"
  else cat "$UP_STATE/list-before.json"
  fi
elif [ "${1:-}" = "plugin" ] && [ "${2:-}" = "marketplace" ] && [ "${3:-}" = "list" ]; then
  cat "$UP_STATE/marketplaces.json"
elif [ "${1:-}" = "plugin" ] && [ "${2:-}" = "marketplace" ] && [ "${3:-}" = "update" ]; then
  [ "${UP_MODE:-ok}" = "marketplace-fail" ] && exit 1
  if [ "${UP_MODE:-ok}" = "large-output" ]; then
    python3 -c 'import sys; sys.stdout.write("x"*(1024*1024+65536))'
  fi
  if [ "${UP_MODE:-ok}" = "hold" ]; then
    : > "$UP_STATE/holding"
    sleep 2
  fi
  if [ "${UP_MODE:-ok}" = "deadline-child" ]; then
    (sleep 2; : > "$UP_STATE/orphan-child") &
    sleep 5
  fi
  exit 0
elif [ "${1:-}" = "plugin" ] && [ "${2:-}" = "update" ]; then
  [ "${UP_MODE:-ok}" = "update-fail" ] && exit 1
  [ "${UP_MODE:-ok}" = "no-change" ] || : > "$UP_STATE/updated"
  exit 0
else
  exit 2
fi
STUB
chmod +x "$WORK/bin/git" "$WORK/bin/claude"
export PATH="$WORK/bin:$PATH"

# setup_case NAME ENTRY SCOPE DISK_BEFORE TARGET DISK_AFTER [BOUND] [PIN] [STALE_RUNTIME]
setup_case() {
  CASE_DIR="$WORK/$1"; ENTRY="$2"; SCOPE="$3"; BEFORE="$4"; TARGET="$5"; AFTER="$6"
  BOUND="${7:-1}"; PIN="${8:--}"; STALE="${9:-0}"
  REPO="$CASE_DIR/repo"; LINEAGE="$CASE_DIR/cache/devstride/$ENTRY"
  PLUGIN="$LINEAGE/3.0.0"; MARKET="$CASE_DIR/market"; UP_STATE="$CASE_DIR/state"
  UP_LOG="$CASE_DIR/calls"; UP_LATEST="$TARGET"; UP_MODE=ok; XDG_RUNTIME_DIR="$CASE_DIR/runtime"
  export CASE_DIR REPO LINEAGE PLUGIN MARKET UP_STATE UP_LOG UP_LATEST UP_MODE XDG_RUNTIME_DIR
  mkdir -p "$REPO/.claude" "$PLUGIN/.claude-plugin" "$MARKET/.claude-plugin" "$UP_STATE" "$XDG_RUNTIME_DIR"
  "$REAL_GIT" -C "$REPO" init -q
  REPO="$($REAL_GIT -C "$REPO" rev-parse --show-toplevel)"; export REPO
  printf '{"name":"devstride","version":"3.0.0"}' > "$PLUGIN/.claude-plugin/plugin.json"
  python3 - "$REPO/.claude/ds-config.json" "$PIN" <<'PY'
import json, sys
pin = None if sys.argv[2] == "-" else sys.argv[2]
with open(sys.argv[1], "w") as handle:
    json.dump({"plugin": {"pin": pin}}, handle)
PY
  python3 - "$UP_STATE/list-before.json" "$UP_STATE/list-after.json" \
    "$PLUGIN" "$LINEAGE" "$REPO" "$ENTRY" "$SCOPE" "$BEFORE" "$AFTER" "$BOUND" "$STALE" <<'PY'
import json, os, sys
before_file, after_file, root, lineage, repo, entry, scope, before, after, bound, stale = sys.argv[1:]
plugin_id = entry + "@devstride"
row = {"id": plugin_id, "version": before, "scope": scope, "enabled": True,
       "installPath": os.path.join(lineage, before) if stale == "1" else root}
if scope in ("project", "local"):
    row["projectPath"] = repo if bound == "1" else os.path.join(os.path.dirname(repo), "other")
with open(before_file, "w") as handle: json.dump([row], handle)
updated = dict(row, version=after, installPath=os.path.join(lineage, after))
with open(after_file, "w") as handle: json.dump([updated], handle)
PY
  python3 - "$MARKET/.claude-plugin/marketplace.json" "$MARKET/.claude-plugin/plugin.json" \
    "$UP_STATE/marketplaces.json" "$ENTRY" "$TARGET" "$MARKET" <<'PY'
import json, sys
catalog, manifest, rows, entry, target, market = sys.argv[1:]
with open(catalog, "w") as handle:
    json.dump({"plugins": [{"name": "devstride", "source": "./"},
                            {"name": "ds", "source": "./"}]}, handle)
with open(manifest, "w") as handle:
    json.dump({"name": "devstride", "version": target}, handle)
with open(rows, "w") as handle:
    json.dump([{"name": "devstride", "source": "github",
                "repo": "devstride/claude-plugin", "installLocation": market}], handle)
PY
  mkdir -p "$MARKET/skills/update/scripts"
  cp "$ROOT/skills/update/scripts/update-plugin.py" "$MARKET/skills/update/scripts/update-plugin.py"
  cp "$ROOT/skills/update/scripts/latest-version.sh" "$MARKET/skills/update/scripts/latest-version.sh"
  # A real release tree carries maintainer files; the payload proof must be seen skipping them.
  printf 'readme at release\n' > "$MARKET/README.md"
  mkdir -p "$MARKET/scripts"; printf 'echo tool\n' > "$MARKET/scripts/tool.sh"
  "$REAL_GIT" -C "$MARKET" init -q
  "$REAL_GIT" -C "$MARKET" config user.name test
  "$REAL_GIT" -C "$MARKET" config user.email test@example.com
  "$REAL_GIT" -C "$MARKET" add .
  "$REAL_GIT" -C "$MARKET" commit -qm fixture
  UP_RELEASE_COMMIT="$("$REAL_GIT" -C "$MARKET" rev-parse HEAD)"; export UP_RELEASE_COMMIT
  python3 - "$LINEAGE" "$PLUGIN" "$AFTER" <<'PY'
import json, os, sys
lineage, loaded, after = sys.argv[1:]
target = os.path.join(lineage, after)
os.makedirs(os.path.join(target, ".claude-plugin"), exist_ok=True)
with open(os.path.join(target, ".claude-plugin", "plugin.json"), "w") as handle:
    json.dump({"name": "devstride", "version": after}, handle)
PY
  cp "$MARKET/.claude-plugin/marketplace.json" "$LINEAGE/$AFTER/.claude-plugin/marketplace.json"
  mkdir -p "$LINEAGE/$AFTER/skills/update/scripts"
  cp "$ROOT/skills/update/scripts/update-plugin.py" "$LINEAGE/$AFTER/skills/update/scripts/update-plugin.py"
  cp "$ROOT/skills/update/scripts/latest-version.sh" "$LINEAGE/$AFTER/skills/update/scripts/latest-version.sh"
  cp "$MARKET/README.md" "$LINEAGE/$AFTER/README.md"
  mkdir -p "$LINEAGE/$AFTER/scripts"; cp "$MARKET/scripts/tool.sh" "$LINEAGE/$AFTER/scripts/tool.sh"
}

run_apply() {
  CLAUDE_PLUGIN_ROOT="$PLUGIN" CLAUDE_PROJECT_DIR="$REPO" \
    python3 "$HELPER" apply --root "$PLUGIN" --repo "$REPO" 2>/dev/null
}
run_apply_timed() {
  CLAUDE_PLUGIN_ROOT="$PLUGIN" CLAUDE_PROJECT_DIR="$REPO" \
    python3 "$HELPER" apply --root "$PLUGIN" --repo "$REPO" --total-timeout 1 2>/dev/null
}
field() { printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1], ""))' "$1"; }
called() { grep -q -- "$1" "$UP_LOG" 2>/dev/null; }
not_called() { ! called "$1"; }

# 1. Explicit user invocation updates the exact id/scope and verifies the new disk row.
setup_case user devstride user 3.0.0 3.1.0 3.1.0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] && [ "$(field diskAfter)" = 3.1.0 ] \
   && [ "$(field reloadRequired)" = True ] \
   && [ "$(field safeToReload)" = True ] \
   && called 'claude:plugin marketplace update devstride' \
   && called 'claude:plugin update devstride@devstride --scope user' \
   && called 'keep=1 .*claude:plugin marketplace update' \
   && not_called '--yes'; then
  ok "(1) user install → exact refresh/update/post-verification, then reload"
else bad "(1) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 2. The ds alias remains the selected installed id; it is never rewritten to devstride@.
setup_case alias ds user 3.0.0 3.1.0 3.1.0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field id)" = ds@devstride ] \
   && called 'claude:plugin update ds@devstride --scope user' \
   && not_called 'plugin update devstride@devstride'; then
  ok "(2) ds alias → update the alias actually installed"
else bad "(2) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 3. Force refresh still checks the marketplace when already current, but skips install mutation.
setup_case current devstride user 3.0.0 3.0.0 3.0.0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = current ] \
   && [ "$(field reloadRequired)" = False ] && called 'marketplace update devstride' \
   && not_called 'claude:plugin update'; then
  ok "(3) already current → refreshed and verified without rewriting the install"
else bad "(3) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 4. When another process already advanced disk, cache lineage identifies the old loaded copy.
setup_case stale-runtime devstride user 3.1.0 3.1.0 3.1.0 1 - 1
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = current ] \
   && [ "$(field runningVersion)" = 3.0.0 ] && [ "$(field diskAfter)" = 3.1.0 ] \
   && [ "$(field reloadRequired)" = True ]; then
  ok "(4) stale runtime path → disk-current result still requires reload"
else bad "(4) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 5. A project install is updated only when its projectPath is this repository.
setup_case project devstride project 3.0.0 3.1.0 3.1.0 1
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field scope)" = project ] \
   && called "pwd=$REPO claude:plugin update devstride@devstride --scope project"; then
  ok "(5) bound project install → exact repository and explicit scope"
else bad "(5) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 6. A project/local label without an exact repository binding grants no mutation authority.
setup_case unbound devstride project 3.0.0 3.1.0 3.1.0 0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = project-install-unbound ] \
   && not_called 'marketplace update' && not_called 'plugin update'; then
  ok "(6) unbound project install → blocked before mutation"
else bad "(6) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 7. Managed installation updates stay with the administrator.
setup_case managed devstride managed 3.0.0 3.1.0 3.1.0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = managed-install ] \
   && not_called 'marketplace update' && not_called 'plugin update'; then
  ok "(7) managed install → report-only administrator boundary"
else bad "(7) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 7b. CLI JSON booleans are authority fields, not truthy strings.
setup_case malformed-enabled devstride user 3.0.0 3.1.0 3.1.0
python3 - "$UP_STATE/list-before.json" <<'PY'
import json,sys
rows=json.load(open(sys.argv[1])); rows[0]["enabled"]="false"; json.dump(rows,open(sys.argv[1],"w"))
PY
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = installed-row-invalid ] \
   && not_called 'marketplace update' && not_called 'plugin update'; then
  ok "(7b) malformed enabled field → fail closed before mutation"
else bad "(7b) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 8. A repository version pin remains authoritative even under the explicit update command.
setup_case pinned devstride user 3.0.0 3.1.0 3.1.0 1 3.0.0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = repository-pinned ] \
   && [ "$(field pin)" = 3.0.0 ] && not_called 'marketplace update' && [ "$(field retiredPin)" = 3.0.0 ] \
   && printf '%s' "$(field pinNotice)" | grep -q 'Version 3.0.0 is deprecated and will be discontinued fully very soon.*run /devstride:update' \
   && ! printf '%s' "$OUT" | grep -q 'releases/'; then
  ok "(8) repository pin → never silently overridden; one older than 6.0.0 carries the ending notice, no address for it"
else bad "(8) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi
# 8a. A pin DevStride's catalog holds (6.0.0 and later) stops as before, with no ending notice.
setup_case pinned6 devstride user 3.0.0 3.1.0 3.1.0 1 6.0.0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = repository-pinned ] && [ "$(field pin)" = 6.0.0 ] \
   && [ -z "$(field retiredPin)$(field pinNotice)" ] && not_called 'marketplace update'; then
  ok "(8a) a 6.0.0 pin stops the update as before, with no ending notice"
else bad "(8a) rc=$RC out=$OUT"; fi

# 9. Marketplace ref pins are a separate deliberate stop; never remove/re-add them.
setup_case market-pin devstride user 3.0.0 3.1.0 3.1.0
python3 - "$UP_STATE/marketplaces.json" <<'PY'
import json, sys
rows=json.load(open(sys.argv[1])); rows[0]["ref"]="devstride--v3.0.0"
json.dump(rows, open(sys.argv[1], "w"))
PY
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-pinned ] \
   && not_called 'marketplace update' && not_called 'marketplace remove'; then
  ok "(9) marketplace pin → blocked without destructive unpinning"
else bad "(9) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 10. Installing both aliases is ambiguous; the command updates neither.
setup_case duplicate devstride user 3.0.0 3.1.0 3.1.0
python3 - "$UP_STATE/list-before.json" <<'PY'
import json, os, sys
rows=json.load(open(sys.argv[1])); other=dict(rows[0], id="ds@devstride",
    installPath=os.path.join(os.path.dirname(rows[0]["installPath"]), "ds", "3.0.0"))
rows.append(other); json.dump(rows, open(sys.argv[1], "w"))
PY
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = multiple-applicable-installs ] \
   && not_called 'marketplace update'; then
  ok "(10) duplicate aliases/scopes → blocked instead of guessing"
else bad "(10) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 11. A missing marketplace is a setup/trust issue, not permission to add one.
setup_case missing-market devstride user 3.0.0 3.1.0 3.1.0
printf '[]' > "$UP_STATE/marketplaces.json"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-missing ] \
   && not_called 'marketplace update' && not_called 'marketplace add'; then
  ok "(11) missing marketplace → blocked without adding trust"
else bad "(11) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 12. Offline/auth/policy refresh failure preserves cache and never attempts plugin update.
setup_case refresh-fail devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=marketplace-fail; export UP_MODE
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = marketplace-refresh-failed ] \
   && called 'keep=1 .*marketplace update devstride' && not_called 'claude:plugin update'; then
  ok "(12) refresh failure → old cache preserved, installed copy untouched"
else bad "(12) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 13. Exit zero is not proof: unchanged disk below target is a verification failure.
setup_case no-change devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=no-change; export UP_MODE
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = update-verification-failed ] \
   && [ "$(field diskAfter)" = 3.0.0 ]; then
  ok "(13) successful CLI with old disk → failure, never a false update"
else bad "(13) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 14. Main ahead of its public tag is not a release and must not install.
setup_case untagged devstride user 3.0.0 3.1.0 3.1.0
UP_LATEST=3.0.0; export UP_LATEST
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-release-mismatch ] \
   && [ "$(field publishedVersion)" = 3.0.0 ] && not_called 'claude:plugin update'; then
  ok "(14) marketplace ahead of its tag → untagged code is not installed"
else bad "(14) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15. A same-version checkout on an untagged commit is not a published release.
setup_case untagged-head devstride user 3.0.0 3.1.0 3.1.0
printf 'post-tag code\n' > "$MARKET/post-tag.txt"
"$REAL_GIT" -C "$MARKET" add post-tag.txt
"$REAL_GIT" -C "$MARKET" commit -qm post-tag
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-untagged ] \
   && [ "$(field shippedChanges)" = "['post-tag.txt']" ] && [ "$(field descendsFromRelease)" = True ] \
   && not_called 'claude:plugin update'; then
  ok "(15) same manifest version on later commit with a shipped change → blocked, the path named"
else bad "(15) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15b. A commit after the tag that touches only inert maintainer files still serves that release,
# and the inert copies Claude takes from that later commit do not fail the payload proof.
setup_case inert-after devstride user 3.0.0 3.1.0 3.1.0
printf 'docs\n' > "$MARKET/README.md"; printf 'echo tool v2\n' > "$MARKET/scripts/tool.sh"
"$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -qm docs
printf 'docs\n' > "$LINEAGE/3.1.0/README.md"; printf 'echo tool v2\n' > "$LINEAGE/3.1.0/scripts/tool.sh"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] && [ "$(field safeToReload)" = True ] \
   && called 'claude:plugin update devstride@devstride --scope user'; then
  ok "(15b) docs/tooling-only commit after the tag → the release installs and verifies"
else bad "(15b) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15c. An install already at the release is not called broken because main moved on in docs only.
setup_case inert-current devstride user 3.0.0 3.0.0 3.0.0
printf 'notes\n' > "$MARKET/CHANGELOG.md"
"$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -qm changelog
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = current ] && [ "$(field safeToReload)" = True ] \
   && [ "$(field repairRequired)" = False ] && not_called 'claude:plugin update'; then
  ok "(15c) current install + docs-only commit after the tag → current, no false repair"
else bad "(15c) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15d. A docs-only difference on a history that does not contain the tag is not the release.
setup_case inert-rewritten devstride user 3.0.0 3.1.0 3.1.0
"$REAL_GIT" -C "$MARKET" checkout -q --orphan rewritten
printf 'docs\n' > "$MARKET/README.md"
"$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -qm rewritten
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-untagged ] \
   && [ "$(field descendsFromRelease)" = False ] && not_called 'claude:plugin update'; then
  ok "(15d) docs-only change on a history without the tag → blocked"
else bad "(15d) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15e. A shipped change beside docs is still a shipped change, and only it is named.
setup_case mixed-after devstride user 3.0.0 3.1.0 3.1.0
printf 'docs\n' > "$MARKET/README.md"; printf 'new skill text\n' > "$MARKET/skills/update/NOTE.md"
"$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -qm mixed
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-untagged ] \
   && [ "$(field shippedChanges)" = "['skills/update/NOTE.md']" ] && not_called 'claude:plugin update'; then
  ok "(15e) shipped file beside docs → blocked, names only the shipped path"
else bad "(15e) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15f. Moving a shipped file into an inert directory removes it from the release: still shipped.
setup_case moved-inert devstride user 3.0.0 3.1.0 3.1.0
"$REAL_GIT" -C "$MARKET" config diff.renames true   # the helper must not depend on rename detection being off
"$REAL_GIT" -C "$MARKET" mv skills/update/scripts/latest-version.sh scripts/latest-version.sh
"$REAL_GIT" -C "$MARKET" commit -qm move
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-untagged ] \
   && [ "$(field shippedChanges)" = "['skills/update/scripts/latest-version.sh']" ] \
   && not_called 'claude:plugin update'; then
  ok "(15f) shipped file moved into scripts/ → blocked, the removed path is named"
else bad "(15f) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15g. Claude Code clones a marketplace with --depth 1: a copy cloned at a docs-only commit after
# the tag lacks the release commit. The helper deepens it once and the release installs.
setup_case shallow devstride user 3.0.0 3.1.0 3.1.0
printf 'docs\n' > "$MARKET/README.md"; "$REAL_GIT" -C "$MARKET" commit -qam docs
"$REAL_GIT" clone -q --depth 1 "file://$MARKET" "$CASE_DIR/shallow" 2>/dev/null
python3 - "$UP_STATE/marketplaces.json" "$CASE_DIR/shallow" <<'PY'
import json, sys
rows = json.load(open(sys.argv[1])); rows[0]["installLocation"] = sys.argv[2]; json.dump(rows, open(sys.argv[1], "w"))
PY
BEFORE_SHALLOW="$("$REAL_GIT" -C "$CASE_DIR/shallow" rev-parse --is-shallow-repository)"
OUT="$(run_apply)"; RC=$?
if [ "$BEFORE_SHALLOW" = true ] && [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] \
   && [ "$("$REAL_GIT" -C "$CASE_DIR/shallow" rev-parse --is-shallow-repository)" = false ] \
   && called 'claude:plugin update devstride@devstride --scope user'; then
  ok "(15g) depth-1 marketplace copy after a docs-only commit → deepened once, release installs"
else bad "(15g) shallow=$BEFORE_SHALLOW rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15h. A shallow copy that cannot be deepened says so, instead of claiming rewritten history.
setup_case shallow-offline devstride user 3.0.0 3.1.0 3.1.0
printf 'docs\n' > "$MARKET/README.md"; "$REAL_GIT" -C "$MARKET" commit -qam docs
"$REAL_GIT" clone -q --depth 1 "file://$MARKET" "$CASE_DIR/shallow" 2>/dev/null
"$REAL_GIT" -C "$CASE_DIR/shallow" remote set-url origin "file://$CASE_DIR/nowhere"
python3 - "$UP_STATE/marketplaces.json" "$CASE_DIR/shallow" <<'PY'
import json, sys
rows = json.load(open(sys.argv[1])); rows[0]["installLocation"] = sys.argv[2]; json.dump(rows, open(sys.argv[1], "w"))
PY
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = marketplace-deepen-failed ] && not_called 'claude:plugin update'; then
  ok "(15h) shallow copy that cannot be deepened → marketplace-deepen-failed, no mutation"
else bad "(15h) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15i. A path counts as inert only when the RELEASE lists it too: a release that narrows the list
# is honoured by this helper, so a later scripts/ change blocks.
setup_case narrowed devstride user 3.0.0 3.1.0 3.1.0
python3 - "$MARKET/skills/update/scripts/update-plugin.py" <<'PY'
import re, sys; p = sys.argv[1]; s = open(p).read(); open(p, "w").write(re.sub(r"INERT_DIRS = \([^)]*\)", "INERT_DIRS = ()", s, count=1))
PY
cp "$MARKET/skills/update/scripts/update-plugin.py" "$LINEAGE/3.1.0/skills/update/scripts/update-plugin.py"
"$REAL_GIT" -C "$MARKET" commit -qa --amend -m narrowed
UP_RELEASE_COMMIT="$("$REAL_GIT" -C "$MARKET" rev-parse HEAD)"; export UP_RELEASE_COMMIT
printf 'echo changed\n' > "$MARKET/scripts/tool.sh"; "$REAL_GIT" -C "$MARKET" commit -qam tool
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-untagged ] \
   && [ "$(field shippedChanges)" = "['scripts/tool.sh']" ] && not_called 'claude:plugin update'; then
  ok "(15i) release narrows the inert list → the running helper honours it, scripts/ change blocks"
else bad "(15i) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15i2. The maintainer folders and CLAUDE.md are inert too: a commit after the tag that touches only
# .github/, .claude/ and CLAUDE.md still serves that release.
setup_case maint-after devstride user 3.0.0 3.1.0 3.1.0
mkdir -p "$MARKET/.github/workflows" "$MARKET/.claude"
printf 'name: x\n' > "$MARKET/.github/workflows/x.yml"; printf '{}\n' > "$MARKET/.claude/ds-config.json"
printf '@AGENTS.md\n' > "$MARKET/CLAUDE.md"
"$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -qm maintainer
mkdir -p "$LINEAGE/3.1.0/.github/workflows" "$LINEAGE/3.1.0/.claude"
cp "$MARKET/.github/workflows/x.yml" "$LINEAGE/3.1.0/.github/workflows/x.yml"
cp "$MARKET/.claude/ds-config.json" "$LINEAGE/3.1.0/.claude/ds-config.json"; cp "$MARKET/CLAUDE.md" "$LINEAGE/3.1.0/CLAUDE.md"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] \
   && called 'claude:plugin update devstride@devstride --scope user'; then
  ok "(15i2) .github/, .claude/ and CLAUDE.md after the tag → the release installs"
else bad "(15i2) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15i3. A release older than the widening lists only scripts/: a later .github/ change still blocks.
setup_case maint-older devstride user 3.0.0 3.1.0 3.1.0
python3 - "$MARKET/skills/update/scripts/update-plugin.py" <<'PY'
import re, sys; p = sys.argv[1]; s = open(p).read()
s = re.sub(r"INERT_DIRS = \([^)]*\)", 'INERT_DIRS = ("scripts/",)', s, count=1)
open(p, "w").write(s.replace('"CHANGELOG.md", "CLAUDE.md",', '"CHANGELOG.md",'))
PY
cp "$MARKET/skills/update/scripts/update-plugin.py" "$LINEAGE/3.1.0/skills/update/scripts/update-plugin.py"
"$REAL_GIT" -C "$MARKET" commit -qa --amend -m older
UP_RELEASE_COMMIT="$("$REAL_GIT" -C "$MARKET" rev-parse HEAD)"; export UP_RELEASE_COMMIT
mkdir -p "$MARKET/.github"; printf 'x\n' > "$MARKET/.github/a.yml"
"$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -qm github
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-untagged ] \
   && [ "$(field shippedChanges)" = "['.github/a.yml']" ] && not_called 'claude:plugin update'; then
  ok "(15i3) release listing only scripts/ → a later .github/ change blocks"
else bad "(15i3) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 15j. A shipped link may point only at a shipped regular file of the same release. Into scripts/,
# at the tree root, at a letter-case variant, or at another link: the release is refused.
for spec in "tool-link:../../scripts/tool.sh" "root-link:../.." "case-link:../../SCRIPTS/tool.sh" "chain-link:plain-link"; do
  name="${spec%%:*}"; target="${spec#*:}"
  setup_case "linked-$name" devstride user 3.0.0 3.1.0 3.1.0
  ln -s scripts/latest-version.sh "$MARKET/skills/update/plain-link"
  ln -s "$target" "$MARKET/skills/update/$name"
  "$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -q --amend -m linked
  UP_RELEASE_COMMIT="$("$REAL_GIT" -C "$MARKET" rev-parse HEAD)"; export UP_RELEASE_COMMIT
  OUT="$(run_apply)"; RC=$?
  if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-tree-invalid ] \
     && [ "$(field path)" = "skills/update/$name" ] && not_called 'claude:plugin update'; then
    ok "(15j) shipped symlink $name → $target → release refused, no mutation"
  else bad "(15j) $name rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi
done
setup_case linked-file devstride user 3.0.0 3.1.0 3.1.0
ln -s scripts/latest-version.sh "$MARKET/skills/update/plain-link"
ln -s scripts/latest-version.sh "$LINEAGE/3.1.0/skills/update/plain-link"
"$REAL_GIT" -C "$MARKET" add -A; "$REAL_GIT" -C "$MARKET" commit -q --amend -m linked
UP_RELEASE_COMMIT="$("$REAL_GIT" -C "$MARKET" rev-parse HEAD)"; export UP_RELEASE_COMMIT
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ]; then
  ok "(15j) a link to a shipped regular file → allowed and verified"
else bad "(15j) plain-link rc=$RC out=$OUT"; fi

# 15k. A leftover .git/shallow.lock (a deepen killed without cleanup) is named, never hidden.
setup_case shallow-lock devstride user 3.0.0 3.1.0 3.1.0
printf 'docs\n' > "$MARKET/README.md"; "$REAL_GIT" -C "$MARKET" commit -qam docs
"$REAL_GIT" clone -q --depth 1 "file://$MARKET" "$CASE_DIR/shallow" 2>/dev/null
python3 - "$UP_STATE/marketplaces.json" "$CASE_DIR/shallow" <<'PY'
import json, sys
rows = json.load(open(sys.argv[1])); rows[0]["installLocation"] = sys.argv[2]; json.dump(rows, open(sys.argv[1], "w"))
PY
: > "$CASE_DIR/shallow/.git/shallow.lock"
OUT="$(run_apply)"; RC=$?
case "$(field path)" in *"/shallow/.git/shallow.lock") LOCK_NAMED=1 ;; *) LOCK_NAMED=0 ;; esac
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-shallow-lock ] && [ "$LOCK_NAMED" = 1 ] \
   && [ -e "$CASE_DIR/shallow/.git/shallow.lock" ] && [ "$(field retryCommand)" = None ] \
   && not_called 'claude:plugin update'; then
  ok "(15k) leftover shallow.lock → named, left for the owner, no retry offered, no mutation"
else bad "(15k) rc=$RC out=$OUT"; fi

# 16. The marketplace name alone grants no trust; its source must be the official repository.
setup_case wrong-source devstride user 3.0.0 3.1.0 3.1.0
python3 - "$UP_STATE/marketplaces.json" <<'PY'
import json, sys
rows=json.load(open(sys.argv[1])); rows[0]["repo"]="someone-else/claude-plugin"
json.dump(rows, open(sys.argv[1], "w"))
PY
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-untrusted ] \
   && not_called 'marketplace update' && not_called 'claude:plugin update'; then
  ok "(16) matching marketplace name/version from another source → blocked"
else bad "(16) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 17. Local changes in the marketplace checkout cannot become an accidental release.
setup_case dirty-market devstride user 3.0.0 3.1.0 3.1.0
printf 'not committed\n' > "$MARKET/dirty.txt"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-dirty ] \
   && not_called 'claude:plugin update'; then
  ok "(17) dirty marketplace checkout → blocked before install mutation"
else bad "(17) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 18. Re-attestation immediately before mutation catches a checkout swapped after the first proof.
setup_case checkout-race devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=swap-before-update; export UP_MODE
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-checkout-untagged ] \
   && not_called 'claude:plugin update'; then
  ok "(18) checkout changed after attestation → second proof blocks update"
else bad "(18) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 18b. HEAD moving to ANOTHER docs-only commit between the proof and the mutation still passes the
# re-attestation itself; the same-HEAD check is what stops it.
setup_case checkout-inert-race devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=swap-inert-before-update; export UP_MODE
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = marketplace-changed-during-update ] \
   && not_called 'claude:plugin update'; then
  ok "(18b) docs-only commit lands after attestation → same-HEAD check blocks update"
else bad "(18b) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 19. A CLI row is not disk proof: the selected cache path must contain a matching safe manifest.
setup_case missing-payload devstride user 3.0.0 3.1.0 3.1.0
rm "$LINEAGE/3.1.0/.claude-plugin/plugin.json"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = post-update-inspection-failed ] \
   && [ "$(field safeToReload)" = False ] && [ "$(field manualInspectionRequired)" = True ] \
   && [ "$(field repairRequired)" = False ]; then
  ok "(19) list row pointing at missing installed manifest → verification failure"
else bad "(19) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 20. A cache manifest with a different version cannot satisfy post-verification.
setup_case wrong-payload devstride user 3.0.0 3.1.0 3.1.0
printf '{"name":"devstride","version":"3.0.0"}' > "$LINEAGE/3.1.0/.claude-plugin/plugin.json"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = post-update-inspection-failed ]; then
  ok "(20) list version and installed manifest disagree → verification failure"
else bad "(20) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 21. A linked manifest cannot redirect verification outside the selected cache directory.
setup_case linked-payload devstride user 3.0.0 3.1.0 3.1.0
rm "$LINEAGE/3.1.0/.claude-plugin/plugin.json"
ln -s "$PLUGIN/.claude-plugin/plugin.json" "$LINEAGE/3.1.0/.claude-plugin/plugin.json"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = post-update-inspection-failed ]; then
  ok "(21) symlinked installed manifest → verification failure"
else bad "(21) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 22. Disk ahead of the newest tag is an anomaly, not an acceptable current install.
setup_case ahead-before devstride user 3.2.0 3.1.0 3.2.0 1 - 1
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = installed-ahead-of-release ] \
   && not_called 'claude:plugin update'; then
  ok "(22) installed version newer than newest tag → blocked as unverified"
else bad "(22) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 23. A post-update row newer than the target is not accepted as 'close enough'.
setup_case ahead-after devstride user 3.0.0 3.1.0 3.2.0
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = update-verification-failed ] \
   && [ "$(field diskAfter)" = 3.2.0 ]; then
  ok "(23) post-update disk differs from exact tag target → verification failure"
else bad "(23) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 23b. Matching version text is insufficient when the installed payload differs from the tag.
setup_case tampered-payload devstride user 3.0.0 3.1.0 3.1.0
printf '\n# changed payload\n' >> "$LINEAGE/3.1.0/skills/update/scripts/latest-version.sh"
OUT="$(run_apply)"; RC=$?
SECOND="$(run_apply)"; SECOND_RC=$?
SECOND_CODE="$(printf '%s' "$SECOND" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("code"))')"
SECOND_SAFE="$(printf '%s' "$SECOND" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("safeToReload"))')"
if [ "$RC" -eq 4 ] && [ "$(field code)" = installed-payload-mismatch ] \
   && [ "$(field safeToReload)" = False ] && [ "$(field repairRequired)" = True ] \
   && [ "$(field retryCommand)" = None ] && [ "$SECOND_RC" -eq 4 ] \
   && [ "$SECOND_CODE" = installed-payload-mismatch ] && [ "$SECOND_SAFE" = False ]; then
  ok "(23b) changed payload → first and repeated runs refuse reload and require repair"
else bad "(23b) rc=$RC out=$OUT second=$SECOND calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 23c. A pin added during the update window is observed before mutation.
setup_case pin-race devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=pin-race; export UP_MODE
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = install-changed-during-update ] \
   && not_called 'claude:plugin update'; then
  ok "(23c) repository pin added mid-run → update stops before mutation"
else bad "(23c) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 23d. Claude's narrowly shaped live-session markers are allowed, but links or arbitrary content
# cannot hide from the tagged-payload comparison.
setup_case live-marker devstride user 3.0.0 3.0.0 3.0.0
mkdir -p "$PLUGIN/.in_use"
printf '{"pid":123,"procStart":"Sat Aug 29 14:11:39 2026"}' > "$PLUGIN/.in_use/123"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = current ] \
   && [ "$(field safeToReload)" = True ]; then
  ok "(23d) valid Claude live-session marker → ignored without hiding payload"
else bad "(23d) rc=$RC out=$OUT"; fi

# 23d2. On Windows Claude Code writes the start time as procStartFt (seen on Windows Server 2025 with
# Claude Code 2.1.345); a marker with both keys, or another key, is still refused.
setup_case windows-marker devstride user 3.0.0 3.0.0 3.0.0
mkdir -p "$PLUGIN/.in_use"
printf '{"pid":772,"procStartFt":"134414281548570710"}' > "$PLUGIN/.in_use/772"
OUT="$(run_apply)"; RC=$?
setup_case both-keys-marker devstride user 3.0.0 3.0.0 3.0.0
mkdir -p "$PLUGIN/.in_use"
printf '{"pid":772,"procStart":"x","procStartFt":"1"}' > "$PLUGIN/.in_use/772"
SECOND="$(run_apply)"; SECOND_RC=$?
SECOND_CODE="$(printf '%s' "$SECOND" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("code"))')"
if [ "$RC" -eq 0 ] && [ "$(field status)" = current ] && [ "$(field safeToReload)" = True ] \
   && [ "$SECOND_RC" -eq 4 ] && [ "$SECOND_CODE" = installed-payload-unsafe ]; then
  ok "(23d2) Claude's Windows live-session marker (procStartFt) → ignored; one with both keys → refused"
else bad "(23d2) rc=$RC out=$OUT second=$SECOND_RC $SECOND"; fi

setup_case linked-marker devstride user 3.0.0 3.0.0 3.0.0
mkdir "$CASE_DIR/outside-marker"; ln -s "$CASE_DIR/outside-marker" "$PLUGIN/.in_use"
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = installed-payload-unsafe ] \
   && [ "$(field safeToReload)" = False ]; then
  ok "(23e) linked live-session directory → integrity failure, no reload"
else bad "(23e) rc=$RC out=$OUT"; fi

# 23f. Python's compiled-copy cache written into the install (a 3.17.0 status line imported
# hooks/session-runtime.py on every refresh) is not payload; any other extra file still is.
setup_case pycache devstride user 3.0.0 3.0.0 3.0.0
mkdir -p "$PLUGIN/hooks/__pycache__" "$PLUGIN/skills/__pycache__"
printf 'bytecode' > "$PLUGIN/hooks/__pycache__/session-runtime.cpython-312.pyc"
printf 'bytecode' > "$PLUGIN/skills/__pycache__/other.cpython-313.pyc"
OUT="$(run_apply)"; RC=$?
setup_case pycache-plus-extra devstride user 3.0.0 3.0.0 3.0.0
mkdir -p "$PLUGIN/hooks/__pycache__"
printf 'bytecode' > "$PLUGIN/hooks/__pycache__/session-runtime.cpython-312.pyc"
printf 'extra' > "$PLUGIN/hooks/planted.sh"
SECOND="$(run_apply)"; SECOND_RC=$?
setup_case pycache-not-only-bytecode devstride user 3.0.0 3.0.0 3.0.0
mkdir -p "$PLUGIN/hooks/__pycache__"
printf 'x' > "$PLUGIN/hooks/__pycache__/session-runtime.cpython-312.pyc"
printf 'x' > "$PLUGIN/hooks/__pycache__/payload.sh"
THIRD="$(run_apply)"; THIRD_RC=$?
THIRD_CODE="$(printf '%s' "$THIRD" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("code"))')"
SECOND_CODE="$(printf '%s' "$SECOND" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("code"))')"
if [ "$RC" -eq 0 ] && [ "$(field status)" = current ] \
   && [ "$SECOND_RC" -eq 4 ] && [ "$SECOND_CODE" = installed-payload-mismatch ] \
   && [ "$THIRD_RC" -eq 4 ] && [ "$THIRD_CODE" = installed-payload-mismatch ]; then
  ok "(23f) Python cache folders in the install are ignored; a planted file, in one or beside it, still fails"
else bad "(23f) rc=$RC out=$OUT second_rc=$SECOND_RC second=$SECOND third_rc=$THIRD_RC third=$THIRD"; fi

# 24. Command output is killed at its hard cap instead of filling memory or temporary storage.
setup_case output-cap devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=large-output; export UP_MODE
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = command-output-too-large ] \
   && not_called 'claude:plugin update'; then
  ok "(24) noisy marketplace command → bounded failure before plugin update"
else bad "(24) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 25. Two update processes for the same install cannot refresh/install concurrently.
setup_case lock devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=hold; export UP_MODE
run_apply > "$UP_STATE/first.out" 2>/dev/null & FIRST_PID=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -f "$UP_STATE/holding" ] && break; sleep 0.1; done
OUT="$(run_apply)"; RC=$?
wait "$FIRST_PID"; FIRST_RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = update-in-progress ] && [ "$FIRST_RC" -eq 0 ]; then
  ok "(25) concurrent updater → one lock holder, second process stops"
else bad "(25) rc=$RC first=$FIRST_RC out=$OUT"; fi

# 25b. The helper owns its whole-run deadline, so it kills a mutating CLI process group before
# releasing the lock; an outer hook timeout must never strand an orphan mutation.
setup_case total-deadline devstride user 3.0.0 3.1.0 3.1.0
UP_MODE=deadline-child; export UP_MODE
OUT="$(run_apply_timed)"; RC=$?
sleep 2.2
if [ "$RC" -eq 4 ] && { [ "$(field code)" = command-timeout ] \
      || [ "$(field code)" = update-deadline-exceeded ]; } \
   && [ ! -e "$UP_STATE/orphan-child" ] && not_called 'claude:plugin update'; then
  ok "(25b) whole-run deadline → active CLI descendants killed before unlock"
else bad "(25b) rc=$RC out=$OUT orphan=$([ -e "$UP_STATE/orphan-child" ] && echo yes || echo no)"; fi

# 26. Static command contract: user-only, plain output, shared resolver, no silent mid-loop switch.
if grep -qF 'disable-model-invocation: true' "$ROOT/skills/update/SKILL.md" \
   && grep -qF -- 'apply --root "${CLAUDE_PLUGIN_ROOT}"' "$ROOT/skills/update/SKILL.md" \
   && grep -qF 'plain-language-output.md' "$ROOT/skills/update/SKILL.md" \
   && grep -qF 'Run `/reload-plugins`' "$ROOT/skills/update/SKILL.md" \
   && grep -qF 'safeToReload' "$ROOT/skills/update/SKILL.md" \
   && grep -qF 'do not reload or invoke' "$ROOT/skills/update/SKILL.md" \
   && grep -qF 'UPDATE_HELPER=' "$ROOT/hooks/version-check.sh" \
   && grep -qF -- '--total-timeout 120' "$ROOT/hooks/version-check.sh" \
   && ! grep -R -qF -- '--yes' "$ROOT/skills/update" "$ROOT/hooks/version-check.sh" \
   && ! grep -R -qF 'marketplace remove' "$ROOT/skills/update"; then
  ok "(26) skill is explicit-only, plain, shared with hook, and stops for reload"
else bad "(26) static update contract drifted"; fi

# 27. A skill's shell gets no CLAUDE_PLUGIN_ROOT: with neither it nor --root the helper uses the
# copy that holds it, which is the loaded copy when a skill runs it by full path.
setup_case own-root devstride user 3.0.0 3.1.0 3.1.0
mkdir -p "$PLUGIN/skills/update/scripts" "$PLUGIN/skills/build-item/scripts"
cp "$HELPER" "$PLUGIN/skills/update/scripts/update-plugin.py"
cp "$ROOT/skills/build-item/scripts/plugin_source.py" "$PLUGIN/skills/build-item/scripts/plugin_source.py"
OUT="$(cd "$REPO" && env -u CLAUDE_PLUGIN_ROOT -u CLAUDE_PROJECT_DIR \
  python3 "$PLUGIN/skills/update/scripts/update-plugin.py" apply 2>/dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] \
   && called 'claude:plugin update devstride@devstride --scope user'; then
  ok "(27) no CLAUDE_PLUGIN_ROOT and no --root → the helper's own copy is the loaded copy"
else bad "(27) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 29. A linked worktree of the bound repository is that repository for a project or local install,
# as Claude Code applies it: the update proceeds and runs in the checkout the install is recorded in.
setup_case worktree devstride project 3.0.0 3.1.0 3.1.0 1
"$REAL_GIT" -C "$REPO" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base
"$REAL_GIT" -C "$REPO" worktree add -q "$CASE_DIR/wt" 2>/dev/null
WT="$("$REAL_GIT" -C "$CASE_DIR/wt" rev-parse --show-toplevel)"
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply --root "$PLUGIN" --repo "$WT" 2>/dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] \
   && called "pwd=$REPO claude:plugin update devstride@devstride --scope project"; then
  ok "(29) project install from a linked worktree → bound, updated in the bound checkout"
else bad "(29) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi
setup_case worktree-local devstride local 3.0.0 3.1.0 3.1.0 1
"$REAL_GIT" -C "$REPO" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base
"$REAL_GIT" -C "$REPO" worktree add -q "$CASE_DIR/wt" 2>/dev/null
WT="$("$REAL_GIT" -C "$CASE_DIR/wt" rev-parse --show-toplevel)"
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply --root "$PLUGIN" --repo "$WT" 2>/dev/null)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] \
   && called "pwd=$REPO claude:plugin update devstride@devstride --scope local"; then
  ok "(29b) local install from a linked worktree → bound as Claude Code binds it, updated in its checkout"
else bad "(29b) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 28. The inert list is only safe while nothing a session runs reads those paths. Scan every shipped
# file for the ways a path is built — ${ROOT}/x, quoted literals in code, ../ traversal — check
# shipped symlinks, and keep the list clear of folders Claude Code loads on its own. `.claude` and
# `.github` are also the names of the CONSUMING repository's own folders, which shipped code reads
# on purpose (its ds-config.json, its status line), so for those two only a read anchored on the
# plugin root (a ${ROOT}/ path, or a quoted literal on a line that names the plugin root,
# ROOT or __file__) or reached by ../ traversal counts; a quoted literal joined onto a repository
# path does not. A name ends at /, at the end, or at a character that cannot continue it, so
# `.claude-plugin` is not `.claude`.
runtime_refs() {  # runtime_refs ROOT HELPER — prints each hit; empty output means clean
python3 - "$1" "$2" <<'PY'
import importlib.util, os, re, subprocess, sys
root, helper = sys.argv[1:]
spec = importlib.util.spec_from_file_location("h", helper); h = importlib.util.module_from_spec(spec); spec.loader.exec_module(h)
names = sorted(h.INERT_FILES) + [d.rstrip("/") for d in h.INERT_DIRS]
if not names:
    print("inert list unreadable"); sys.exit()
alt = "|".join(re.escape(n) for n in names)
project = {".claude", ".github"}  # also folders of the consuming repository
quoted_alt = "|".join(re.escape(n) for n in names if n not in project) or "(?!)"
end = r"(?=/|[^\w.-]|$)"
rooted = re.compile(r"(PLUGIN_ROOT|ROOT)(:-[^}]*)?\}?\"?/(" + alt + r")" + end)
quoted = re.compile(r"[\"'](" + quoted_alt + r")[\"'/]")
traversal = re.compile(r"(\.\./)+(" + alt + r")" + end)
# The same two names joined onto the plugin's own location in code (Path(ROOT, ".claude"),
# os.path.join(os.environ["CLAUDE_PLUGIN_ROOT"], ".github"), Path(__file__).parents[2] / ".claude").
own = re.compile(r"PLUGIN_ROOT|plugin_root|\bROOT\b|__file__|own_root")
project_quoted = re.compile(r"[\"'](" + "|".join(re.escape(n) for n in sorted(project)) + r")[\"'/]")
auto = {"commands", "skills", "agents", "hooks", "output-styles", "themes", "monitors", "workflows",
        "bin", ".mcp.json", ".lsp.json", "settings.json", ".claude-plugin"}
hits = ["inert name is an auto-loaded component: " + n for n in names if n in auto]
top = subprocess.run(["git", "-C", root, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
files = []
if top.returncode == 0 and os.path.realpath(top.stdout.strip()) == os.path.realpath(root):
    for line in subprocess.run(["git", "-C", root, "ls-files", "-s"], capture_output=True, text=True).stdout.splitlines():
        meta, path = line.split("\t", 1)
        files.append((meta.split()[0], path))
if not files:  # not a checkout of its own (an export, a tarball): walk the files instead
    for d, dirs, fs in os.walk(root):
        dirs[:] = [x for x in dirs if x not in (".git", ".claude")]  # local state, never shipped
        for x in dirs + fs:
            full = os.path.join(d, x)
            if os.path.islink(full) or os.path.isfile(full):
                files.append(("120000" if os.path.islink(full) else "100644", os.path.relpath(full, root)))
if not files:
    print("no shipped files found to scan"); sys.exit()
for mode, path in files:
    if h.is_inert(path):
        continue
    full = os.path.join(root, path)
    if mode == "120000":
        target = os.readlink(full)
        resolved = os.path.normpath(os.path.join(os.path.dirname(path), target))
        if os.path.isabs(target) or resolved.startswith("..") or h.is_inert(resolved) or h.is_inert(resolved + "/"):
            hits.append(f"{path}: symlink to {resolved}")
        continue
    try:
        text = open(full, encoding="utf-8").read()
    except (UnicodeDecodeError, OSError):
        continue
    if path == "skills/update/scripts/update-plugin.py":
        text = re.sub(r"INERT_FILES = frozenset\((.|\n)*?\)\nINERT_DIRS = \([^)]*\)", "", text)
    if path == "skills/run-workflow/scripts/unattended.py":
        # the launcher's deny floor names the maintainer folder only to refuse running it; nothing reads it
        text = re.sub(r"DENY_PLUGIN_PATHS = \([^)]*\)", "", text)
    code = path.endswith((".sh", ".py", ".json"))
    for n, ln in enumerate(text.splitlines(), 1):
        if rooted.search(ln) or (code and (quoted.search(ln) or traversal.search(ln)
                                           or (own.search(ln) and project_quoted.search(ln)))):
            hits.append(f"{path}:{n}: {ln.strip()[:120]}")
print("\n".join(hits))
PY
}
RUNTIME_REFS="$(runtime_refs "$ROOT" "$HELPER")"
if [ -z "$RUNTIME_REFS" ]; then
  ok "(28) no shipped file, symlink or auto-loaded folder reaches an inert path"
else bad "(28) inert path reachable at runtime: $RUNTIME_REFS"; fi

# 28b. Outside a git checkout the scan walks the files, and still finds a planted read.
NOGIT="$WORK/nogit"; mkdir -p "$NOGIT"; (cd "$ROOT" && tar --exclude=.git --exclude=.claude -cf - .) | (cd "$NOGIT" && tar -xf -)
CLEAN="$(runtime_refs "$NOGIT" "$NOGIT/skills/update/scripts/update-plugin.py")"
printf '\n_NOTES = Path(ROOT, "README.md")\n' >> "$NOGIT/skills/doctor/scripts/statusline-override.py"
PLANTED="$(runtime_refs "$NOGIT" "$NOGIT/skills/update/scripts/update-plugin.py")"
if [ -z "$CLEAN" ] && printf '%s' "$PLANTED" | grep -q "statusline-override.py"; then
  ok "(28b) without .git the scan walks the files: clean tree clean, planted read found"
else bad "(28b) clean=[$CLEAN] planted=[$PLANTED]"; fi

# 28c. A read of the plugin's own .claude/ or .github/ is still caught; the consuming repository's
# .claude/ joined onto its path, and `.claude-plugin`, are not.
NOGIT2="$WORK/nogit2"; mkdir -p "$NOGIT2"; (cd "$ROOT" && tar --exclude=.git --exclude=.claude -cf - .) | (cd "$NOGIT2" && tar -xf -)
printf '\nCFG="$(cat "${CLAUDE_PLUGIN_ROOT}/.claude/ds-config.json")"\n' >> "$NOGIT2/hooks/session-gate.sh"
printf '\nW="$(cat "${CLAUDE_PLUGIN_ROOT:-x}/.github/workflows/a.yml")"\n' >> "$NOGIT2/hooks/version-check.sh"
printf '\n_CFG = os.path.join(repo, ".claude", "ds-config.json")\n_M = "$CLAUDE_PLUGIN_ROOT/.claude-plugin/plugin.json"\n' \
  >> "$NOGIT2/skills/doctor/scripts/statusline-override.py"
printf '\n_A = os.path.join(os.environ["CLAUDE_PLUGIN_ROOT"], ".github", "x.yml")\n_B = Path(__file__).resolve().parents[3] / ".claude" / "c.json"\n' \
  >> "$NOGIT2/hooks/session-runtime.py"
PLANTED2="$(runtime_refs "$NOGIT2" "$NOGIT2/skills/update/scripts/update-plugin.py")"
if printf '%s' "$PLANTED2" | grep -q "session-gate.sh:.*\.claude/ds-config" \
   && printf '%s' "$PLANTED2" | grep -q "version-check.sh:.*\.github/workflows" \
   && printf '%s' "$PLANTED2" | grep -q "session-runtime.py:.*CLAUDE_PLUGIN_ROOT.*\.github" \
   && printf '%s' "$PLANTED2" | grep -q "session-runtime.py:.*__file__.*\.claude" \
   && ! printf '%s' "$PLANTED2" | grep -q "statusline-override.py"; then
  ok "(28c) the plugin's own .claude/ and .github/ are caught; a repository's .claude/ and .claude-plugin are not"
else bad "(28c) planted=[$PLANTED2]"; fi

# 30. A timed-out command gets SIGTERM before SIGKILL, so git can remove its own lock files.
MARKER="$WORK/term-marker"
T30="$(python3 - "$HELPER" "$MARKER" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("h", sys.argv[1]); h = importlib.util.module_from_spec(spec); spec.loader.exec_module(h)
try:
    h.run_command(["bash", "-c", 'trap "touch %s; exit 0" TERM; sleep 30 & wait' % sys.argv[2]], cwd="/", timeout=1)
    print("no-timeout")
except h.UpdateProblem as exc:
    print(exc.code)
PY
)"
if [ "$T30" = command-timeout ] && [ -e "$MARKER" ]; then
  ok "(30) timed-out command → SIGTERM delivered first (its cleanup ran), then the group is killed"
else bad "(30) result=$T30 marker=$([ -e "$MARKER" ] && echo yes || echo no)"; fi

# 31. Another repository's project install of the same version shares the cache folder; it no
# longer blocks this repository's update.
setup_case two-repos devstride project 3.0.0 3.1.0 3.1.0 1
OTHER="$CASE_DIR/other-repo"; mkdir -p "$OTHER"; "$REAL_GIT" -C "$OTHER" init -q
python3 - "$UP_STATE/list-before.json" "$UP_STATE/list-after.json" "$OTHER" "$PLUGIN" <<'PY'
import json, sys
before, after, other, root = sys.argv[1:]
row = {"id": "devstride@devstride", "version": "3.0.0", "scope": "project", "enabled": True, "installPath": root, "projectPath": other}
for f in (before, after):
    rows = json.load(open(f)); rows.append(dict(row)); json.dump(rows, open(f, "w"))
PY
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] \
   && called "pwd=$REPO claude:plugin update devstride@devstride --scope project"; then
  ok "(31) another repository's project install at the same version → this one still updates"
else bad "(31) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# worktree_case NAME [PIN] — a project install bound to REPO, plus a linked worktree WT.
worktree_case() {
  setup_case "$1" devstride project 3.0.0 3.1.0 3.1.0 1 "${2:--}"
  "$REAL_GIT" -C "$REPO" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base
  "$REAL_GIT" -C "$REPO" worktree add -q "$CASE_DIR/wt" 2>/dev/null
  WT="$("$REAL_GIT" -C "$CASE_DIR/wt" rev-parse --show-toplevel)"; export WT
}
# 32. A checkout and its worktree each with a project install: Claude Code may load either, so the
# helper stops, naming both folders, instead of guessing.
worktree_case wt-own
python3 - "$UP_STATE/list-before.json" "$UP_STATE/list-after.json" "$REPO" "$WT" "$PLUGIN" "$LINEAGE" <<'PY'
import json, os, sys
before, after, repo, wt, root, lineage = sys.argv[1:]
mk = lambda project, version, path: {"id": "devstride@devstride", "version": version, "scope": "project", "enabled": True, "installPath": path, "projectPath": project}
json.dump([mk(repo, "3.0.0", root), mk(wt, "3.0.0", root)], open(before, "w"))
json.dump([mk(repo, "3.0.0", root), mk(wt, "3.1.0", os.path.join(lineage, "3.1.0"))], open(after, "w"))
PY
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply --root "$PLUGIN" --repo "$WT" 2>/dev/null)"; RC=$?
CANDIDATES="$(field candidates)"
if [ "$RC" -eq 3 ] && [ "$(field code)" = multiple-applicable-installs ] \
   && printf '%s' "$CANDIDATES" | grep -qF "$REPO)" && printf '%s' "$CANDIDATES" | grep -qF "$WT)" \
   && not_called 'claude:plugin update'; then
  ok "(32) a checkout and its worktree each with a project install → stopped, both folders named"
else bad "(32) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 33. An install made from a linked worktree is bound in the main checkout too (either direction).
worktree_case wt-made
python3 - "$UP_STATE/list-before.json" "$UP_STATE/list-after.json" "$WT" <<'PY'
import json, sys
for f in sys.argv[1:3]:
    rows = json.load(open(f)); rows[0]["projectPath"] = sys.argv[3]; json.dump(rows, open(f, "w"))
PY
OUT="$(run_apply)"; RC=$?
if [ "$RC" -eq 0 ] && [ "$(field status)" = updated ] \
   && called "pwd=$WT claude:plugin update devstride@devstride --scope project"; then
  ok "(33) install made in a worktree, updated from the main checkout → bound, runs in the worktree"
else bad "(33) rc=$RC out=$OUT calls=$(cat "$UP_LOG" 2>/dev/null)"; fi

# 34. The checkout a copy is bound to pins it even when the update runs from a worktree whose own
# (uncommitted-config) checkout sets no pin.
worktree_case wt-pin 3.0.0
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply --root "$PLUGIN" --repo "$WT" 2>/dev/null)"; RC=$?
if [ ! -e "$WT/.claude/ds-config.json" ] && [ "$RC" -eq 3 ] && [ "$(field code)" = repository-pinned ] \
   && printf '%s' "$(field pinSources)" | grep -qF "$REPO/.claude/ds-config.json" \
   && [ "$(field pinFolder)" = "$REPO" ] && printf '%s' "$(field pinNotice)" | grep -qF "cd '$REPO';" \
   && not_called 'marketplace update'; then
  ok "(34) main checkout pins, update from a worktree → still pinned"
else bad "(34) rc=$RC out=$OUT"; fi

# 35. A repair offered from a worktree runs in the checkout the install is recorded in.
worktree_case wt-repair
printf '\n# changed payload\n' >> "$LINEAGE/3.1.0/skills/update/scripts/latest-version.sh"
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply --root "$PLUGIN" --repo "$WT" 2>/dev/null)"; RC=$?
if [ "$RC" -eq 4 ] && [ "$(field code)" = installed-payload-mismatch ] && [ "$(field projectPath)" = "$REPO" ] \
   && printf '%s' "$(field repairCommands)" | grep -qF "(cd $REPO && claude plugin uninstall devstride@devstride --scope project --keep-data)"; then
  ok "(35) repair offered from a worktree → its commands run in the checkout the install is recorded in"
else bad "(35) rc=$RC out=$OUT"; fi

# 36. A deepen that runs out of time is a failed deepen, not a bare command-timeout.
setup_case deepen-timeout devstride user 3.0.0 3.1.0 3.1.0
printf 'docs\n' > "$MARKET/README.md"; "$REAL_GIT" -C "$MARKET" commit -qam docs
"$REAL_GIT" clone -q --depth 1 "file://$MARKET" "$CASE_DIR/shallow" 2>/dev/null
T36="$(python3 - "$HELPER" "$CASE_DIR/shallow" "$UP_RELEASE_COMMIT" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("h", sys.argv[1]); h = importlib.util.module_from_spec(spec); spec.loader.exec_module(h)
real_git_code = h.git_code
def stalled(location, args, cwd, timeout=10):
    if "--unshallow" in args:
        raise h.UpdateProblem("command-timeout", status="failed", command=["git", "-C", location])
    return real_git_code(location, args, cwd, timeout)
h.git_code = stalled
try:
    h.ensure_release_history(h.real(sys.argv[2]), sys.argv[3], "/")
    print("no-error")
except h.UpdateProblem as exc:
    print(exc.code, exc.fields.get("reason"))
PY
)"
if [ "$T36" = "marketplace-deepen-failed timeout" ]; then
  ok "(36) deepen out of time → marketplace-deepen-failed (reason timeout)"
else bad "(36) got [$T36]"; fi

# 37. A malformed config in the checkout the copy is recorded in names that file.
worktree_case wt-badcfg
printf '{not json' > "$REPO/.claude/ds-config.json"
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply --root "$PLUGIN" --repo "$WT" 2>/dev/null)"; RC=$?
if [ "$RC" -eq 3 ] && [ "$(field code)" = repository-config-invalid ] \
   && [ "$(field path)" = "$REPO/.claude/ds-config.json" ] && not_called 'marketplace update'; then
  ok "(37) malformed config in the owning checkout → the result names that file"
else bad "(37) rc=$RC out=$OUT"; fi

exit "$FAIL"
