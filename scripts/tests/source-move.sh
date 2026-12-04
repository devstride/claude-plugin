#!/bin/bash
# Deterministic tests for the plugin's two sources (GitHub and DevStride's catalog) and the move
# between them: which registrations are trusted, an update read from a catalog and proved by its
# zip's checksum, when a move may run and what it writes, and what the session-start check says.
# Claude Code and git's network calls are stand-ins; the catalog is a stand-in HTTPS server on
# 127.0.0.1 with a certificate made here, trusted only by these processes (SSL_CERT_FILE).
set -u
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export PYTHONDONTWRITEBYTECODE=1   # cases load the plugin's modules: never leave compiled files in the tree
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/update/scripts/update-plugin.py"
CLASSIFIER="$ROOT/skills/build-item/scripts/plugin_source.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }

WORK="$(mktemp -d)"; WORK="$(cd "$WORK" && pwd -P)"
# The maintainer's own git ignore file (core.excludesFile's default) must not decide what is ignored.
export XDG_CONFIG_HOME="$WORK/xdg-config"
SERVER=""
trap '[ -n "$SERVER" ] && kill "$SERVER" 2>/dev/null; rm -rf "$WORK"' EXIT
REAL_GIT="$(command -v git)"; export REAL_GIT
unset DEVSTRIDE_BASE_URL DEVSTRIDE_PLUGIN_UPDATE_CHECK
mkdir -p "$WORK/bin" "$WORK/www/v1/claude-plugin" "$WORK/tls"

command -v openssl >/dev/null 2>&1 || { echo "  FAIL openssl is needed for the stand-in catalog"; exit 1; }
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=127.0.0.1 \
  -addext "subjectAltName=IP:127.0.0.1,DNS:localhost" \
  -keyout "$WORK/tls/key.pem" -out "$WORK/tls/cert.pem" >/dev/null 2>&1 \
  || { echo "  FAIL could not make the stand-in certificate"; exit 1; }
python3 "$ROOT/scripts/tests/fixtures/https-standin.py" "$WORK/www" "$WORK/tls/cert.pem" \
  "$WORK/tls/key.pem" "$WORK/port" "$WORK/requests" 2>/dev/null &
SERVER=$!; disown "$SERVER" 2>/dev/null
for _ in $(seq 1 50); do [ -s "$WORK/port" ] && break; sleep 0.1; done
PORT="$(cat "$WORK/port" 2>/dev/null)"
[ -n "$PORT" ] || { echo "  FAIL the stand-in catalog did not start"; exit 1; }
BASE="https://127.0.0.1:$PORT"; CATALOG="$BASE/v1/claude-plugin/marketplace.json"
PROD="https://api.devstride.com/v1/claude-plugin/marketplace.json"
STAGE_TLD=dev; STAGE="https://api-foo.devstride.$STAGE_TLD"   # a stage host, spelt so no stage name is written here
export SSL_CERT_FILE="$WORK/tls/cert.pem" DEVSTRIDE_PLUGIN_TEST_CATALOG_URL="$BASE"
switch() { printf '{"move":"%s"}' "$1" > "$WORK/www/v1/claude-plugin/source-move"; rm -f "$WORK/www/v1/claude-plugin/source-move.status"; }
switch off

cat > "$WORK/bin/git" <<'STUB'
#!/bin/bash
if [ "${1:-}" = "ls-remote" ]; then
  printf 'git:%s\n' "$*" >> "$SM_LOG"
  printf '1111111111111111111111111111111111111111\trefs/tags/devstride--v%s\n' "${SM_LATEST:-9.1.0}"
  exit 0
fi
exec "$REAL_GIT" "$@"
STUB
cat > "$WORK/bin/claude" <<'STUB'
#!/bin/bash
printf 'claude:%s\n' "$*" >> "$SM_LOG"
case "$*" in
  --version) echo "${SM_CLAUDE_VERSION:-2.1.330} (Claude Code)" ;;
  "plugin list --json") if [ -f "$SM_STATE/updated" ]; then cat "$SM_STATE/list-after.json"; else cat "$SM_STATE/list-before.json"; fi ;;
  "plugin marketplace list --json") cat "$SM_STATE/marketplaces.json" ;;
  "plugin marketplace update"*) : ;;
  "plugin marketplace add "*)
    [ "${SM_ADD_FAIL:-0}" = 1 ] && exit 1
    [ "${SM_ADD_FAIL:-0}" = late ] && trap 'exit 1' EXIT   # registers, then exits with an error
    # Claude Code adding the catalog from an address: the machine's registration follows it (F7).
    python3 - "$4" "$SM_STATE/marketplaces.json" "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json" <<'PY'
import json, sys
url = sys.argv[1]
json.dump([{"name": "devstride", "source": "url", "url": url, "installLocation": "/x"}], open(sys.argv[2], "w"))
json.dump({"devstride": {"source": {"source": "url", "url": url}, "installLocation": "/x"}}, open(sys.argv[3], "w"))
PY
    ;;
  "plugin update"*) : > "$SM_STATE/updated" ;;
  *) exit 2 ;;
esac
STUB
chmod +x "$WORK/bin/git" "$WORK/bin/claude"
export PATH="$WORK/bin:$PATH"

AUTO_ON='{"plugin":{"autoUpdate":true}}'
# mk NAME [SCOPE] [REGISTRATION: github|catalog|<url>] [CONFIG JSON]
mk() {
  CASE="$WORK/$1"; local scope="${2:-project}" reg="${3:-github}" config="${4:-$AUTO_ON}"
  REPO="$CASE/repo"; SM_STATE="$CASE/state"; SM_LOG="$CASE/calls"
  export CLAUDE_CONFIG_DIR="$CASE/claude" XDG_CACHE_HOME="$CASE/cache" XDG_RUNTIME_DIR="$CASE/runtime"
  PLUGIN="$CLAUDE_CONFIG_DIR/plugins/cache/devstride/devstride/9.1.0"
  AFTER="$CLAUDE_CONFIG_DIR/plugins/cache/devstride/devstride/9.2.0"
  mkdir -p "$REPO/.claude" "$SM_STATE" "$XDG_RUNTIME_DIR" "$PLUGIN/.claude-plugin" "$CLAUDE_CONFIG_DIR/plugins"
  "$REAL_GIT" -C "$REPO" init -q; REPO="$("$REAL_GIT" -C "$REPO" rev-parse --show-toplevel)"
  printf '.claude/settings.local.json\n' > "$REPO/.gitignore"
  printf '%s' "$config" > "$REPO/.claude/ds-config.json"
  printf '{"name":"devstride","version":"9.1.0"}' > "$PLUGIN/.claude-plugin/plugin.json"
  export CASE REPO SM_STATE SM_LOG PLUGIN AFTER
  : > "$SM_LOG"
  python3 - "$SM_STATE" "$PLUGIN" "$AFTER" "$REPO" "$scope" "$reg" "$CATALOG" "$CLAUDE_CONFIG_DIR" <<'PY'
import json, os, sys
state, plugin, after, repo, scope, reg, catalog, config = sys.argv[1:]
row = {"id": "devstride@devstride", "version": "9.1.0", "scope": scope, "enabled": True, "installPath": plugin}
if scope in ("project", "local"):
    row["projectPath"] = repo
json.dump([row], open(os.path.join(state, "list-before.json"), "w"))
json.dump([dict(row, version="9.2.0", installPath=after)], open(os.path.join(state, "list-after.json"), "w"))
if reg == "github":
    market, known = {"name": "devstride", "source": "github", "repo": "devstride/claude-plugin", "installLocation": "/m"}, {"source": "github", "repo": "devstride/claude-plugin"}
else:
    url = catalog if reg == "catalog" else reg
    market, known = {"name": "devstride", "source": "url", "url": url, "installLocation": "/m"}, {"source": "url", "url": url}
json.dump([market], open(os.path.join(state, "marketplaces.json"), "w"))
json.dump({"devstride": {"source": known, "installLocation": "/m"}}, open(os.path.join(config, "plugins", "known_marketplaces.json"), "w"))
record = {"scope": scope, "version": "9.1.0", "installPath": plugin}
if scope in ("project", "local"):
    record["projectPath"] = repo
json.dump({"version": 2, "plugins": {"devstride@devstride": [record]}}, open(os.path.join(config, "plugins", "installed_plugins.json"), "w"))
PY
}
helper() { CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" "$1" --root "$PLUGIN" --repo "$REPO" "${@:2}" 2>/dev/null; }
get() { printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
for k in sys.argv[1].split("."): d=d.get(k) if isinstance(d,dict) else None
print(d if not isinstance(d,(list,dict)) else json.dumps(d))' "$1" 2>/dev/null; }
never_removed() { ! grep -qE 'marketplace remove|plugin uninstall' "$SM_LOG"; }
declared() { python3 -c 'import json,sys
d=json.load(open(sys.argv[1])); print(json.dumps(d.get("extraKnownMarketplaces",{}).get("devstride"),sort_keys=True))' "$REPO/.claude/settings.local.json" 2>/dev/null; }

# --- which registrations are trusted ------------------------------------------------------------
mk t1 project "$PROD"; OUT="$(helper source)"
[ "$(get registration)" = devstride ] && ok "(1) a registration from production's catalog is trusted" || bad "(1) $OUT"
mk t2 project "$STAGE/v1/claude-plugin/marketplace.json"
OUT="$(DEVSTRIDE_BASE_URL=$STAGE helper source)"; A="$(get registration)"
mk t3 project "$PROD"; OUT="$(DEVSTRIDE_BASE_URL=$STAGE helper source)"; B="$(get registration)"
mk t4 project "https://api-foo.evil.dev/v1/claude-plugin/marketplace.json"
OUT="$(DEVSTRIDE_BASE_URL=https://api-foo.evil.dev helper source)"; C="$(get registration)"; CR="$(get reason)"
[ "$A/$B/$C/$CR" = "devstride/devstride/other/marketplace-other" ] \
  && ok "(2) a stage named by DEVSTRIDE_BASE_URL is trusted beside production; a host failing the rule is not" \
  || bad "(2) $A/$B/$C/$CR"
mk t5 project "http://127.0.0.1:$PORT/v1/claude-plugin/marketplace.json"
OUT="$(DEVSTRIDE_PLUGIN_TEST_CATALOG_URL="http://127.0.0.1:$PORT" helper source)"; D="$(get registration)"
mk t6 project catalog; OUT="$(helper source)"; E="$(get registration)"
OUT="$(DEVSTRIDE_PLUGIN_TEST_CATALOG_URL="https://example.com:$PORT" helper source)"; F="$(get registration)"
[ "$D/$E/$F" = "other/devstride/other" ] \
  && ok "(3) the tests-only catalog is trusted only as https on loopback with a port" || bad "(3) $D/$E/$F"
for word in github catalog "https://elsewhere.example/v1/claude-plugin/marketplace.json"; do
  mk "c-$(printf '%s' "$word" | tr -c 'a-z' x)" project "$word"
  CLASSES="${CLASSES:-}$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$CLASSIFIER" classify)/"
done
rm -f "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json"
CLASSES="$CLASSES$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$CLASSIFIER" classify)/$(python3 "$CLASSIFIER" classify --root "$ROOT")"
[ "$CLASSES" = "github/devstride/other/missing/other" ] \
  && ok "(4) the classifier: github, devstride, other, missing, and a working-folder session is other" || bad "(4) $CLASSES"

# --- an update read from the catalog, proved by the zip's checksum ----------------------------
# publish [MODE]: a zip of $AFTER named by the stand-in catalog. MODE: ok, wrong-sha, cut-short,
# unsafe, other-host.
publish() {
  mkdir -p "$AFTER/.claude-plugin" "$AFTER/skills/x"
  printf '{"name":"devstride","version":"9.2.0"}' > "$AFTER/.claude-plugin/plugin.json"
  printf 'echo new\n' > "$AFTER/skills/x/run.sh"; chmod 755 "$AFTER/skills/x/run.sh"
  python3 - "$AFTER" "$WORK/www" "$BASE" "${1:-ok}" <<'PY'
import hashlib, io, json, os, sys, zipfile
after, www, base, mode = sys.argv[1:]
buffer = io.BytesIO()
with zipfile.ZipFile(buffer, "w") as archive:
    for folder, _, files in os.walk(after):
        for name in sorted(files):
            full = os.path.join(folder, name); rel = os.path.relpath(full, after)
            info = zipfile.ZipInfo(rel); info.external_attr = (os.stat(full).st_mode & 0xFFFF) << 16
            archive.writestr(info, open(full, "rb").read())
    if mode == "unsafe":
        archive.writestr(zipfile.ZipInfo("../escape.txt"), b"x")
data = buffer.getvalue()
if mode == "cut-short":
    data = data[: len(data) // 2]
digest = hashlib.sha256(data).hexdigest()
if mode == "wrong-sha":
    digest = "0" * 64
os.makedirs(os.path.join(www, "v1/claude-plugin/releases/9.2.0"), exist_ok=True)
open(os.path.join(www, "v1/claude-plugin/releases/9.2.0/devstride.zip"), "wb").write(data)
host = base.replace("127.0.0.1", "localhost") if mode == "other-host" else base
if mode == "http-zip":
    host = base.replace("https://", "http://")
source = {"source": "archive", "url": host + "/v1/claude-plugin/releases/9.2.0/devstride.zip", "sha256": digest}
entries = [{"name": n, "version": "9.2.0", "source": source} for n in ("devstride", "ds")]
json.dump({"name": "devstride", "plugins": entries}, open(os.path.join(www, "v1/claude-plugin/marketplace.json"), "w"))
PY
}
mk u1 project catalog; publish ok; OUT="$(helper apply)"
if [ "$(get status)" = updated ] && [ "$(get safeToReload)" = True ] && [ "$(get diskAfter)" = 9.2.0 ] \
   && ! grep -q 'ls-remote' "$SM_LOG"; then
  ok "(5) a DevStride registration updates from the catalog and the zip verifies by its checksum"
else bad "(5) $OUT"; fi
mk u2 project catalog; publish ok; printf 'changed after install\n' >> "$AFTER/skills/x/run.sh"; OUT="$(helper apply)"
[ "$(get code)" = installed-payload-mismatch ] && ok "(6) an installed file that differs from the zip is caught" || bad "(6) $OUT"
for mode in wrong-sha:archive-checksum-mismatch cut-short:archive-invalid unsafe:archive-unsafe http-zip:marketplace-entry-unsupported; do
  mk "u-${mode%%:*}" project catalog; publish "${mode%%:*}"; OUT="$(helper apply)"
  if [ "$(get code)" = "${mode#*:}" ] && [ ! -f "$SM_STATE/updated" ]; then
    ok "(7) ${mode%%:*} → ${mode#*:}, nothing updated"
  else bad "(7) ${mode%%:*}: $OUT"; fi
done
mk u5 project catalog; publish other-host; OUT="$(helper apply)"
[ "$(get status)" = updated ] && ok "(7a) a zip on another https address verifies by its checksum, never by its host" || bad "(7a) $OUT"
# A zip may be answered by a redirect (its checksum decides); a catalog must answer from its own address.
mk u3 project catalog; publish ok; Z="$WORK/www/v1/claude-plugin/releases/9.2.0"
mkdir -p "$WORK/www/media"; mv "$Z/devstride.zip" "$WORK/www/media/devstride.zip"
printf '%s/media/devstride.zip' "$BASE" > "$Z/devstride.zip.redirect"; OUT="$(helper apply)"; RZ="$(get status)"
rm -f "$Z/devstride.zip.redirect"; mv "$WORK/www/media/devstride.zip" "$Z/devstride.zip"
mk u4 project catalog; publish ok; C="$WORK/www/v1/claude-plugin"
cp "$C/marketplace.json" "$WORK/www/media/marketplace.json"; printf '%s/media/marketplace.json' "$BASE" > "$C/marketplace.json.redirect"
OUT="$(helper apply)"; RC2="$(get code)"; rm -f "$C/marketplace.json.redirect"
[ "$RZ/$RC2" = "updated/catalog-unreachable" ] && ok "(7b) a zip behind a redirect verifies; a catalog behind one is refused" || bad "(7b) $RZ/$RC2"
# A body that trickles in cannot hold the call past its deadline (a socket timeout bounds each read only).
printf '%s' "$(printf 'x%.0s' $(seq 1 200))" > "$WORK/www/slow.txt"; : > "$WORK/www/slow.txt.trickle"
T0="$(date +%s)"; SLOW="$(python3 -B - "$HELPER" "$BASE/slow.txt" <<'PY' 2>&1
import importlib.util, sys
spec = importlib.util.spec_from_file_location("updater", sys.argv[1]); updater = importlib.util.module_from_spec(spec); spec.loader.exec_module(updater)
try:
    updater.fetch(sys.argv[2], limit=4096, label="catalog", timeout=2.0)
    print("fetched")
except updater.UpdateProblem as exc:
    print(exc.code)
PY
)"; T1="$(date +%s)"
[ "$SLOW" = catalog-unreachable ] && [ $((T1 - T0)) -le 6 ] && ok "(7c) a trickling answer is abandoned at the deadline" || bad "(7c) $SLOW in $((T1 - T0))s"
mk l1 project catalog; publish ok
L1="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" latest)"; L1S="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" latest --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["source"])')"
mk l2 project github; L2="$(SM_LATEST=9.0.5 python3 "$HELPER" latest)"
[ "$L1/$L1S/$L2" = "9.2.0/$CATALOG/9.0.5" ] && ok "(8) latest follows the registration: the catalog, else the tags" || bad "(8) $L1/$L1S/$L2"

# --- when a move may run, and what it writes ---------------------------------------------------
mk m1; printf '{"permissions":{"allow":["Bash(ls)"]},"extraKnownMarketplaces":{"other":{"source":{"source":"github","repo":"a/b"}}}}' \
  > "$REPO/.claude/settings.local.json"
OUT="$(helper source --by session)"
[ "$(get movable)" = True ] && [ "$(get registration)" = github ] && ok "(9) source: an eligible GitHub install is movable; nothing written" || bad "(9) $OUT"
switch on; : > "$WORK/requests"; OUT="$(helper move-source --by session)"
KEPT="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["permissions"]["allow"][0], sorted(d["extraKnownMarketplaces"]))' "$REPO/.claude/settings.local.json")"
if [ "$(get result)" = declared ] && [ "$(declared)" = "{\"source\": {\"source\": \"url\", \"url\": \"$CATALOG\"}}" ] \
   && [ "$KEPT" = "Bash(ls) ['devstride', 'other']" ] && never_removed && grep -q '^/v1/claude-plugin/source-move$' "$WORK/requests" \
   && ! grep -q 'marketplace add\|marketplace update' "$SM_LOG" && [ ! -e "$CLAUDE_CONFIG_DIR/settings.json" ]; then
  ok "(10) the move writes only the devstride declaration, keeps every other key, reads the switch from the target's host"
else bad "(10) $OUT kept=$KEPT declared=$(declared)"; fi
SUM1="$(cksum < "$REPO/.claude/settings.local.json")"; OUT="$(helper move-source --by session)"
[ "$(get wrote)" = unchanged ] && [ "$SUM1" = "$(cksum < "$REPO/.claude/settings.local.json")" ] && ok "(11) a second run changes nothing" || bad "(11) $OUT"
# Claude Code reads the local declaration at the next start; once registered from DevStride, nothing
python3 - "$SM_STATE/marketplaces.json" "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json" "$CATALOG" <<'PY'
import json, sys
json.dump([{"name": "devstride", "source": "url", "url": sys.argv[3], "installLocation": "/x"}], open(sys.argv[1], "w"))
json.dump({"devstride": {"source": {"source": "url", "url": sys.argv[3]}}}, open(sys.argv[2], "w"))
PY
: > "$WORK/requests"; OUT="$(helper move-source --by session)"
[ "$(get result)" = already ] && [ ! -s "$WORK/requests" ] && ok "(11b) a machine registered from DevStride is already moved: no switch read" || bad "(11b) $OUT"
mk m2; switch off; OUT="$(helper move-source --by session)"
[ "$(get result)" = switch-off ] && [ ! -e "$REPO/.claude/settings.local.json" ] && ok "(12) the switch off → nothing written" || bad "(12) $OUT"
switch on
mk m3; printf '{}' > "$REPO/.claude/settings.local.json"; "$REAL_GIT" -C "$REPO" add -f .claude/settings.local.json
OUT="$(helper move-source --by session)"; R3="$(get reason):$(get why)"
mk m4; ln -s "$CASE/elsewhere.json" "$REPO/.claude/settings.local.json"; printf '{}' > "$CASE/elsewhere.json"
OUT="$(helper move-source --by session)"; R4="$(get reason):$(get why)"
mk m5; printf '{not json' > "$REPO/.claude/settings.local.json"; OUT="$(helper move-source --by session)"; R5="$(get reason):$(get why)"
mk m6; rm "$REPO/.gitignore"; OUT="$(helper move-source --by session)"; R6="$(get reason):$(get why)"
if [ "$R3" = "settings-unsafe:it is not ignored by git" ] && [ "$R4" = "settings-unsafe:it is a link" ] \
   && [ "$R5" = "settings-unsafe:it is not valid JSON" ] && [ "$R6" = "settings-unsafe:it is not ignored by git" ]; then
  ok "(13) a tracked file, a link, bad JSON and an unignored file are refused, nothing written"
else bad "(13) $R3 | $R4 | $R5 | $R6"; fi
mk m7 user; OUT="$(helper move-source --by session)"; R7="$(get reason)"
OUT="$(helper move-source --by person)"; R7b="$(get result)"; grep -q "marketplace add $CATALOG" "$SM_LOG" && R7f=add || R7f=no-add
[ -e "$CLAUDE_CONFIG_DIR/settings.json" ] && R7f="$R7f+wrote"
mk m8 managed; OUT="$(helper move-source --by person)"; R8="$(get reason)"
[ "$R7/$R7b/$R7f/$R8" = "user-scope/moved/add/managed-install" ] \
  && ok "(14) a user install moves only when the person asks (the catalog added from DevStride); a managed one never" || bad "(14) $R7/$R7b/$R7f/$R8"
# (14b) the person's own settings declare the catalog: they decide (F3), so their entry changes and
# the catalog is added from DevStride's address in one step; the repository's local file is untouched
mk m8b; printf '{"theme":"dark","extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
OUT="$(helper move-source --by session)"
U="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["theme"], d["extraKnownMarketplaces"]["devstride"]["source"]["url"])' "$CLAUDE_CONFIG_DIR/settings.json" 2>/dev/null)"
if [ "$(get result)" = moved ] && [ "$U" = "dark $CATALOG" ] && grep -q "marketplace add $CATALOG" "$SM_LOG" \
   && [ ! -e "$REPO/.claude/settings.local.json" ] && never_removed; then
  ok "(14b) the person's own declaration is changed and the catalog added again from DevStride; nothing else written"
else bad "(14b) $OUT | $U"; fi
# (14c) the add fails: the person's own entry is put back, so their settings and the registration
# still agree and the plugin keeps loading (F3); a linked settings file is refused, said once
mk m8c; ORIG='{"theme":"dark","extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}}}'
printf '%s' "$ORIG" > "$CLAUDE_CONFIG_DIR/settings.json"; OUT="$(SM_ADD_FAIL=1 helper move-source --by session)"
BACK="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["devstride"]["source"]["source"])' "$CLAUDE_CONFIG_DIR/settings.json")"
mk m8d; printf '%s' "$ORIG" > "$CASE/dotfiles-settings.json"; ln -s "$CASE/dotfiles-settings.json" "$CLAUDE_CONFIG_DIR/settings.json"
OUT2="$(helper move-source --by session)"; R8d="$(printf '%s' "$OUT2" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["reason"], d["why"])')"
if [ "$(get result)/$(get wrote)/$BACK" = "failed/restored/github" ] && [ "$R8d" = "settings-unsafe it is a link" ] \
   && [ ! -e "$REPO/.claude/settings.local.json" ]; then
  ok "(14c) a failed add puts the person's entry back; a linked settings file that declares the catalog is refused"
else bad "(14c) $OUT | $BACK | $R8d"; fi
mk m8e; printf '%s' "$ORIG" > "$CLAUDE_CONFIG_DIR/settings.json"; OUT="$(SM_ADD_FAIL=late helper move-source --by session)"
NOW_URL="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["devstride"]["source"].get("url"))' "$CLAUDE_CONFIG_DIR/settings.json")"
mk m8f; printf '{"extraKnownMarketplaces":{"devstride":null}}' > "$CLAUDE_CONFIG_DIR/settings.json"; OUT2="$(SM_ADD_FAIL=1 helper move-source --by session)"
NULL_BACK="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["devstride"])' "$CLAUDE_CONFIG_DIR/settings.json")"
if [ "$(get result)" = moved ] && [ "$NOW_URL" = "$CATALOG" ] && [ "$NULL_BACK" = None ]; then
  ok "(14d) an add that registered and then failed counts as moved; an empty entry is put back as it was"
else bad "(14d) $OUT | $NOW_URL | $OUT2 | $NULL_BACK"; fi
mk m9 project github '{"plugin":{"autoUpdate":true,"pin":"9.1.0"}}'; OUT="$(helper move-source --by session)"; R9="$(get reason):$(get pinCatalog)"
mk m10; OUT="$(SM_CLAUDE_VERSION=2.1.100 helper move-source --by session)"; R10="$(get reason):$(get minimum)"
mk m11 project github '{"plugin":{"autoUpdate":false}}'; OUT="$(helper move-source --by session)"; R11="$(get reason)"
OUT="$(helper source --by person)"; R11b="$(get movable)"
if [ "$R9" = "repository-pinned:$BASE/v1/claude-plugin/releases/9.1.0/marketplace.json" ] && [ "$R10" = "claude-code-too-old:2.1.224" ] \
   && [ "$R11/$R11b" = "autoupdate-off/True" ]; then
  ok "(15) a pinned repository (its one-version address named), an old Claude Code and autoUpdate off are held"
else bad "(15) $R9 | $R10 | $R11/$R11b"; fi
mk m12; mkdir -p "$CASE/older-repo"; python3 - "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json" "$CASE/older-repo" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["plugins"]["ds@devstride"] = [{"scope": "project", "projectPath": sys.argv[2], "version": "5.0.0"}]
json.dump(d, open(sys.argv[1], "w"))
PY
OUT="$(helper move-source --by session)"
if [ "$(get reason)" = older-install-elsewhere ] && [ "$(get where)" = "[\"$CASE/older-repo\"]" ] && [ ! -e "$REPO/.claude/settings.local.json" ]; then
  ok "(16) an older install elsewhere on the machine holds the move, naming that repository"
else bad "(16) $OUT"; fi
mk m12b; python3 - "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json" "$CASE/deleted-repo" "$CASE/unmounted/repo" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["plugins"]["ds@devstride"] = [{"scope": "project", "projectPath": sys.argv[2], "version": "5.0.0"}]
json.dump(d, open(sys.argv[1], "w"))
PY
FIXTURE=$?; OUT="$(helper move-source --by session)"
python3 - "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json" "$CASE/unmounted/repo" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["plugins"]["ds@devstride"] = [{"scope": "project", "projectPath": sys.argv[2], "version": "5.0.0"}]
json.dump(d, open(sys.argv[1], "w"))
PY
FIXTURE2=$?; rm -f "$REPO/.claude/settings.local.json"; OUT2="$(helper move-source --by session)"
if [ "$FIXTURE/$FIXTURE2" = 0/0 ] && [ "$(get reason)" != older-install-elsewhere ] && [ "$(get result)" = declared ] \
   && [ "$(printf '%s' "$OUT2" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("reason"))')" = older-install-elsewhere ]; then
  ok "(16b) an older install recorded for a folder since deleted does not hold the move; one on a disk not mounted still does"
else bad "(16b) $FIXTURE/$FIXTURE2 | $OUT | $OUT2"; fi
for f in "$WORK"/m*/calls; do grep -qE 'marketplace remove|plugin uninstall' "$f" && bad "(17) a move ran $f"; done
ok "(17) no move ever removes a catalog or uninstalls"

# --- what the session-start check does and says -------------------------------------------------
# hk NAME [CONFIG]: an install of this working copy, loaded from Claude Code's plugin cache.
hk() {
  mk "$1" project github "${2:-$AUTO_ON}"
  rm -rf "$PLUGIN"; mkdir -p "$(dirname "$PLUGIN")"; cp -R "$ROOT" "$PLUGIN"
  python3 - "$PLUGIN/.claude-plugin/plugin.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["version"] = "9.1.0"; json.dump(d, open(sys.argv[1], "w"))
PY
  printf '{"name":"devstride","plugins":[{"name":"devstride","version":"9.1.0","source":{"source":"archive","url":"%s/v1/claude-plugin/releases/9.1.0/devstride.zip","sha256":"%064d"}}]}' \
    "$BASE" 0 > "$WORK/www/v1/claude-plugin/marketplace.json"
}
hook() { printf '{"cwd":"%s"}' "$REPO" | CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$PLUGIN/hooks/version-check.sh" 2>/dev/null; }
record() {
  KEY="$(printf '%s' "$REPO" | python3 -c 'import hashlib,sys; print(hashlib.sha1(sys.stdin.read().encode()).hexdigest()[:12])')"
  python3 -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."): d=d.get(k) if isinstance(d,dict) else None
print(d)' "$XDG_CACHE_HOME/devstride-plugin/repo-$KEY.json" "$1" 2>/dev/null
}
hk h1; switch off; OUT="$(hook)"; RC=$?
if [ $RC -eq 0 ] && [ -z "$OUT" ] && ! grep -qE 'claude:' "$SM_LOG" && [ ! -e "$REPO/.claude/settings.local.json" ] \
   && [ "$(record pluginSource)" = github ]; then
  ok "(18) switch off: nothing said, nothing written, no call to Claude Code"
else bad "(18) rc=$RC out=$OUT calls=$(cat "$SM_LOG")"; fi
hk h2; switch on; OUT="$(hook)"; OUT2="$(hook)"
python3 - "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json" "$CATALOG" <<'PY'
import json, sys  # Claude Code fetching the declaration at the next session start (F4)
json.dump({"devstride": {"source": {"source": "url", "url": sys.argv[2]}}}, open(sys.argv[1], "w"))
PY
: > "$WORK/requests"; OUT3="$(hook)"
if printf '%s' "$OUT" | grep -q 'gets the devstride plugin from DevStride instead of GitHub from its next session start' \
   && [ -z "$OUT2$OUT3" ] && ! grep -q source-move "$WORK/requests" && [ "$(record pluginSource)" = devstride ]; then
  ok "(19) switch on: an eligible install is moved and told once; a moved machine reads no switch"
else bad "(19) out=$OUT | $OUT2 | $OUT3 | $(cat "$WORK/requests")"; fi
hk h3 '{"plugin":{"autoUpdate":false}}'; switch on; rm -f "$XDG_CACHE_HOME/devstride-plugin/source-move.json"
OUT="$(hook)"; OUT2="$(hook)"
if printf '%s' "$OUT" | grep -q 'not turned on automatic plugin updates.*Run /devstride:update' && [ -z "$OUT2" ] \
   && [ "$(record sourceMove.reason)" = autoupdate-off ]; then
  ok "(20) a reason it cannot move is said once, not again at the next start"
else bad "(20) $OUT | $OUT2"; fi
P1="$(printf '{"session_id":"s1","cwd":"%s","prompt":"hello"}' "$REPO" | CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$PLUGIN/hooks/session-runtime.py" prompt)"
P2="$(printf '{"session_id":"s1","cwd":"%s","prompt":"again"}' "$REPO" | CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$PLUGIN/hooks/session-runtime.py" prompt)"
P3="$(printf '{"session_id":"s2","cwd":"%s","prompt":"/loop 5m x"}' "$REPO" | CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$PLUGIN/hooks/session-runtime.py" prompt)"
if printf '%s' "$P1" | grep -q 'automatic plugin updates.*Tell the user so in one short line' && ! printf '%s' "$P2$P3" | grep -q 'automatic plugin updates'; then
  ok "(21) the first prompt passes the reason on once; never again, never on a loop prompt"
else bad "(21) $P1 | $P2 | $P3"; fi
hk h4; printf '500' > "$WORK/www/v1/claude-plugin/source-move.status"; OUT="$(hook)"; RC=$?
hk h5; printf '{"move":"ON"}' > "$WORK/www/v1/claude-plugin/source-move"; OUT5="$(hook)"; RC5=$?
if [ $RC -eq 0 ] && [ $RC5 -eq 0 ] && [ -z "$OUT$OUT5" ] && ! grep -q 'claude:' "$WORK/h4/calls" "$WORK/h5/calls"; then
  ok "(22) an error or a malformed answer reads as off; the hook exits 0"
else bad "(22) $OUT | $OUT5"; fi
hk h6; switch on; rm -f "$XDG_CACHE_HOME/devstride-plugin/source-move.json"
printf '%s' '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
OUT="$(SM_ADD_FAIL=1 hook)"; N1="$(grep -c 'marketplace add' "$SM_LOG")"; C1="$(wc -l < "$SM_LOG")"
OUT2="$(SM_ADD_FAIL=1 hook)"; N2="$(grep -c 'marketplace add' "$SM_LOG")"; C2="$(wc -l < "$SM_LOG")"
KEY="$(printf '%s' "$REPO" | python3 -c 'import hashlib,sys; print(hashlib.sha1(sys.stdin.read().encode()).hexdigest()[:12])')"
python3 - "$XDG_CACHE_HOME/devstride-plugin/repo-$KEY.json" <<'PY'
import json, sys  # the failure recorded 31 minutes ago
d = json.load(open(sys.argv[1])); d["sourceMove"]["at"] -= 1860; json.dump(d, open(sys.argv[1], "w"))
PY
AGED=$?; OUT3="$(SM_ADD_FAIL=1 hook)"; N3="$(grep -c 'marketplace add' "$SM_LOG")"
if [ "$(record sourceMove.result)" = failed ] && [ "$N1/$N2/$N3" = 1/1/2 ] && [ "$C1" = "$C2" ] && [ "$AGED" = 0 ] && [ -z "$OUT$OUT2$OUT3" ]; then
  ok "(23) a move that failed is not tried again at a start within 30 minutes, and is tried again after"
else bad "(23) $(record sourceMove.result) | $N1/$N2/$N3 | $C1/$C2 | $AGED | $OUT | $OUT2 | $OUT3"; fi
switch off

exit "$FAIL"
