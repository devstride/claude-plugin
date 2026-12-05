#!/bin/bash
# Tests for skills/doctor/scripts/committed-catalog.py — doctor's read of where a repository's
# committed .claude/settings.json tells Claude Code to get the plugin, and the tripwire that no
# shipped text tells anyone to add the GitHub catalog any more. Throwaway git repositories only;
# no network, and no Claude Code install is read or touched.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/doctor/scripts/committed-catalog.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CEILING_DIRECTORIES="$T"  # (5f) holds wherever TMPDIR is
CATALOG="https://api.devstride.com/v1/claude-plugin/marketplace.json"

# A repository whose committed .claude/settings.json is $2 (no file when $2 is empty).
repo() {
  local dir="$T/$1"; mkdir -p "$dir/.claude"
  git -C "$dir" init -q && git -C "$dir" config user.email t@example.com && git -C "$dir" config user.name t
  if [ -n "$2" ]; then printf '%s' "$2" > "$dir/.claude/settings.json"; git -C "$dir" add .claude/settings.json; fi
  git -C "$dir" commit -q --allow-empty -m init
  echo "$dir"
}
verdict() { python3 "$HELPER" --repo "$1" | head -1; }
has() { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1 — wanted '$3' in: $2" ;; esac; }

# (1) GitHub, the README's old team rollout: the exact replacement, autoUpdate on, other keys kept
R="$(repo gh '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}},"enabledPlugins":{"devstride@devstride":true}}')"
OUT="$(python3 "$HELPER" --repo "$R")"
[ "$(echo "$OUT" | head -1)" = "COMMITTED CATALOG: GITHUB" ] && ok "(1a) a committed GitHub entry is GITHUB" || bad "(1a) got: $OUT"
has "(1b) the replacement names DevStride's catalog with automatic updates on" "$OUT" "\"devstride\": {\"source\": {\"source\": \"url\", \"url\": \"$CATALOG\"}, \"autoUpdate\": true}"
has "(1c) it says why: fresh clones keep installing GitHub's copy" "$OUT" "every fresh clone, CI run and Claude Code on the web session"
has "(1d) it says doctor never edits the file" "$OUT" "doctor never edits a committed file"
[ "$(cat "$R/.claude/settings.json")" = '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}},"enabledPlugins":{"devstride@devstride":true}}' ] \
  && [ -z "$(git -C "$R" status --porcelain)" ] && ok "(1e) the committed file and the tree are untouched" || bad "(1e) the check changed something"

# (2) a GitHub entry pinned to a release tag → that release's own catalog; an entry's own autoUpdate is kept
R="$(repo pin '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin","ref":"devstride--v6.2.0"},"autoUpdate":false}}}')"
OUT="$(python3 "$HELPER" --repo "$R")"
has "(2a) pinned: the one-version catalog" "$OUT" '"url": "https://api.devstride.com/v1/claude-plugin/releases/6.2.0/marketplace.json"}, "autoUpdate": false}'
has "(2b) pinned: the pin is named" "$OUT" "(pinned to devstride--v6.2.0)"
case "$OUT" in *deprecated*) bad "(2c) a 6.2.0 tag was called deprecated" ;; *) ok "(2c) a 6.2.0 tag is not called deprecated" ;; esac
# (2d) a tag older than any release DevStride's catalog holds → the main catalog (no address for that
# release exists), and the version is named as ending
R="$(repo oldpin '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin","ref":"devstride--v5.8.0"}}}}')"
OUT="$(python3 "$HELPER" --repo "$R")"
has "(2d) an old tag: the main catalog" "$OUT" "\"devstride\": {\"source\": {\"source\": \"url\", \"url\": \"$CATALOG\"}, \"autoUpdate\": true}"
has "(2e) an old tag: the version is ending" "$OUT" "version 5.8.0 is deprecated and will be discontinued fully very soon"
case "$OUT" in *releases/*) bad "(2f) an address for 5.8.0 was named" ;; *) ok "(2f) no address for 5.8.0" ;; esac
# (2g) the replacement doctor gives a pinned entry, once committed, reads as DevStride's catalog
R="$(repo pinfixed '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"url","url":"https://api.devstride.com/v1/claude-plugin/releases/6.2.0/marketplace.json"},"autoUpdate":true}}}')"
[ "$(verdict "$R")" = "COMMITTED CATALOG: DEVSTRIDE" ] && ok "(2g) one release's catalog is DEVSTRIDE" || bad "(2g) got $(verdict "$R")"
R="$(repo pinfake '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"url","url":"https://api.devstride.com.example/v1/claude-plugin/releases/6.2.0/marketplace.json"}}}}')"
[ "$(verdict "$R")" = "COMMITTED CATALOG: OTHER" ] && ok "(2h) a release path on another host is OTHER" || bad "(2h) got $(verdict "$R")"

# (3) the git spelling of the same repository is GitHub too
R="$(repo git '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"git","url":"https://github.com/devstride/claude-plugin.git"}}}}')"
[ "$(verdict "$R")" = "COMMITTED CATALOG: GITHUB" ] && ok "(3) a git address of the repository is GITHUB" || bad "(3) got $(verdict "$R")"

# (4) DevStride's catalog passes; without autoUpdate it says how to turn it on
R="$(repo ds "{\"extraKnownMarketplaces\":{\"devstride\":{\"source\":{\"source\":\"url\",\"url\":\"$CATALOG\"},\"autoUpdate\":true}}}")"
OUT="$(python3 "$HELPER" --repo "$R")"
[ "$(echo "$OUT" | head -1)" = "COMMITTED CATALOG: DEVSTRIDE" ] && case "$OUT" in *autoUpdate*) bad "(4a) asked for autoUpdate already on" ;; *) ok "(4a) DevStride with automatic updates is DEVSTRIDE, nothing more" ;; esac || bad "(4a) got: $OUT"
R="$(repo ds2 "{\"extraKnownMarketplaces\":{\"devstride\":{\"source\":{\"source\":\"url\",\"url\":\"$CATALOG\"}}}}")"
has "(4b) DevStride without automatic updates says how to turn them on" "$(python3 "$HELPER" --repo "$R")" '"autoUpdate": true beside its source'

# (5) none, other, not committed, unreadable, no repository
R="$(repo none '{"enabledPlugins":{"devstride@devstride":true}}')"
[ "$(verdict "$R")" = "COMMITTED CATALOG: NONE" ] && ok "(5a) no declaration is NONE" || bad "(5a) got $(verdict "$R")"
R="$(repo nofile '')"
[ "$(verdict "$R")" = "COMMITTED CATALOG: NONE" ] && ok "(5b) no settings file is NONE" || bad "(5b) got $(verdict "$R")"
R="$(repo other '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"directory","path":"/x"}}}}')"
[ "$(verdict "$R")" = "COMMITTED CATALOG: OTHER" ] && ok "(5c) another source is OTHER" || bad "(5c) got $(verdict "$R")"
R="$(repo untracked '')"; printf '{}' > "$R/.claude/settings.json"
[ "$(verdict "$R")" = "COMMITTED CATALOG: NOT COMMITTED" ] && ok "(5d) an untracked file is NOT COMMITTED" || bad "(5d) got $(verdict "$R")"
R="$(repo broken '{not json')"
[ "$(verdict "$R")" = "COMMITTED CATALOG: UNREADABLE" ] && ok "(5e) a broken file is UNREADABLE" || bad "(5e) got $(verdict "$R")"
mkdir -p "$T/plain"
[ "$(verdict "$T/plain")" = "COMMITTED CATALOG: NO REPOSITORY" ] && ok "(5f) outside a repository" || bad "(5f) got $(verdict "$T/plain")"

# (6) the commit is what counts; a fix only in the working copy is named as not committed yet
R="$(repo fixed '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}}}')"
printf '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"url","url":"%s"}}}}' "$CATALOG" > "$R/.claude/settings.json"
OUT="$(python3 "$HELPER" --repo "$R")"
[ "$(echo "$OUT" | head -1)" = "COMMITTED CATALOG: GITHUB" ] && ok "(6a) an uncommitted fix still reads the commit" || bad "(6a) got: $OUT"
has "(6b) and says to commit it" "$OUT" "already has a different entry: commit it"

# (7) usage
python3 "$HELPER" --bogus >/dev/null 2>&1; [ $? = 2 ] && ok "(7) an unknown flag exits 2" || bad "(7) an unknown flag did not exit 2"

# (8) Tripwire: no shipped text tells anyone to add the GitHub catalog. The CHANGELOG (history) and
# these tests (fixtures of old installs) are exempt; code that RECOGNISES a GitHub install is not
# an instruction and never spells these shapes.
HITS="$(cd "$ROOT" && grep -rnIE \
  -e 'marketplace add +(https://github\.com/)?devstride/claude-plugin' \
  -e '"source" *: *"github" *, *"repo" *: *"devstride/claude-plugin"' \
  --exclude=CHANGELOG.md --exclude-dir=tests --exclude-dir=.git . 2>/dev/null)"
[ -z "$HITS" ] && ok "(8) no shipped text adds the GitHub catalog" || bad "(8) shipped text still adds the GitHub catalog:
$HITS"

[ "$FAIL" = 0 ] && echo "committed-catalog: PASS" || { echo "committed-catalog: FAIL"; exit 1; }
