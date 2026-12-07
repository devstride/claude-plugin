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
  "plugin marketplace list --json")
    [ "${SM_LIST_HANG:-0}" = 1 ] && sleep 20
    [ "${SM_LIST_HANG_AFTER_ADD:-0}" = 1 ] && [ -f "$SM_STATE/added" ] && sleep 20
    cat "$SM_STATE/marketplaces.json" ;;
  "plugin marketplace update"*) : ;;
  "plugin marketplace add "*)
    # What the person's own settings declared at the moment of the add: the move removes its entry first.
    printf 'user-entry-at-add:%s\n' "$(python3 -c 'import json,sys
try: print(json.dumps(json.load(open(sys.argv[1])).get("extraKnownMarketplaces",{}).get("devstride")))
except Exception: print("no-file")' "$CLAUDE_CONFIG_DIR/settings.json")" >> "$SM_LOG"
    [ "${SM_ADD_FAIL:-0}" = 1 ] && exit 1
    [ "${SM_ADD_FAIL:-0}" = late ] && trap 'exit 1' EXIT   # registers, then exits with an error
    [ "${SM_ADD_FAIL:-0}" = silent ] && exit 0             # answers success, registers nothing
    # Claude Code adding the catalog from an address (F7): refused when the person's or the
    # administrator's settings declare the catalog with another source; otherwise it writes the
    # declaration into the scope's settings file (user by default) and the registration follows it.
    python3 - "$4" "${5:-}" "${6:-}" "$SM_STATE/marketplaces.json" "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json" \
      "$CLAUDE_CONFIG_DIR/settings.json" "${SM_MANAGED:-}" "$PWD" <<'PY' || exit 1
import json, os, sys
url, flag, scope, markets, known, user, managed, cwd = sys.argv[1:]
scope = scope if flag == "--scope" else "user"
want = {"source": "url", "url": url}
def entry(path):
    try:
        return json.load(open(path)).get("extraKnownMarketplaces", {}).get("devstride")
    except Exception:
        return None
for path in (user, managed):
    found = entry(path) if path else None
    if isinstance(found, dict) and found.get("source") != want:
        print('Cannot add marketplace "devstride": its source doesn\'t match its extraKnownMarketplaces entry in user or managed settings', file=sys.stderr)
        sys.exit(1)
target = user if scope == "user" else os.path.join(cwd, ".claude", "settings.local.json")
try:
    data = json.load(open(target))
except Exception:
    data = {}
data.setdefault("extraKnownMarketplaces", {})["devstride"] = {"source": want}
os.makedirs(os.path.dirname(target), exist_ok=True)
json.dump(data, open(target, "w"))
json.dump([{"name": "devstride", "source": "url", "url": url, "installLocation": "/x"}], open(markets, "w"))
json.dump({"devstride": {"source": want, "installLocation": "/x"}}, open(known, "w"))
PY
    : > "$SM_STATE/added"
    [ "${SM_ADD_BREAK_KNOWN:-0}" = 1 ] && printf 'not json' > "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json"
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
# (8b) still on GitHub while DevStride serves the plugin: the catalog answers, so a machine on GitHub's
# last version still hears of newer ones; the tags only when the catalog cannot be read
switch on; L3="$(SM_LATEST=9.0.5 python3 "$HELPER" latest --json)"
L4="$(SM_LATEST=9.0.5 python3 "$HELPER" latest --switch off)"
mv "$WORK/www/v1/claude-plugin/marketplace.json" "$WORK/www/v1/claude-plugin/marketplace.json.away"
L5="$(SM_LATEST=9.0.5 python3 "$HELPER" latest --switch on)"
mv "$WORK/www/v1/claude-plugin/marketplace.json.away" "$WORK/www/v1/claude-plugin/marketplace.json"; switch off
L3V="$(printf '%s' "$L3" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["version"], d["source"])')"
[ "$L3V/$L4/$L5" = "9.2.0 $CATALOG/9.0.5/9.0.5" ] \
  && ok "(8b) on GitHub with the switch on, the newest comes from DevStride's catalog; off or unreadable, from the tags" \
  || bad "(8b) $L3V/$L4/$L5"

# --- when a move may run, and what it writes ---------------------------------------------------
entry_of() { python3 -c 'import json,sys
try: print(json.dumps(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["devstride"],sort_keys=True))
except Exception: print("absent")' "$1"; }
WANT_LOCAL="{\"autoUpdate\": true, \"source\": {\"source\": \"url\", \"url\": \"$CATALOG\"}}"
mk m1; printf '{"permissions":{"allow":["Bash(ls)"]},"extraKnownMarketplaces":{"other":{"source":{"source":"github","repo":"a/b"}}}}' \
  > "$REPO/.claude/settings.local.json"
OUT="$(helper source --by session)"
[ "$(get movable)" = True ] && [ "$(get registration)" = github ] && ok "(9) source: an eligible GitHub install is movable; nothing written" || bad "(9) $OUT"
switch on; : > "$WORK/requests"; OUT="$(helper move-source --by session)"
KEPT="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["permissions"]["allow"][0], sorted(d["extraKnownMarketplaces"]))' "$REPO/.claude/settings.local.json")"
if [ "$(get result)" = moved ] && [ "$(get autoUpdate)" = True ] && [ "$(declared)" = "$WANT_LOCAL" ] \
   && [ "$KEPT" = "Bash(ls) ['devstride', 'other']" ] && never_removed && grep -q '^/v1/claude-plugin/source-move$' "$WORK/requests" \
   && grep -q "marketplace add $CATALOG --scope local" "$SM_LOG" && [ ! -e "$CLAUDE_CONFIG_DIR/settings.json" ] \
   && [ "$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$CLASSIFIER" classify)" = devstride ]; then
  ok "(10) a project install moves at once through the add (--scope local), with Claude Code's own updates on; every other key kept"
else bad "(10) $OUT kept=$KEPT declared=$(declared)"; fi
: > "$WORK/requests"; OUT="$(helper move-source --by session)"
[ "$(get result)" = already ] && [ ! -s "$WORK/requests" ] && ok "(11) a machine registered from DevStride is already moved: no switch read" || bad "(11) $OUT"
mk m2; switch off; OUT="$(helper move-source --by session)"
[ "$(get result)" = switch-off ] && [ ! -e "$REPO/.claude/settings.local.json" ] && ok "(12) the switch off → nothing written" || bad "(12) $OUT"
switch on
mk m3; printf '{}' > "$REPO/.claude/settings.local.json"; "$REAL_GIT" -C "$REPO" add -f .claude/settings.local.json
OUT="$(helper move-source --by session)"; R3="$(get reason):$(get why):$(get notice.kind)"
mk m4; ln -s "$CASE/elsewhere.json" "$REPO/.claude/settings.local.json"; printf '{}' > "$CASE/elsewhere.json"
OUT="$(helper move-source --by session)"; R4="$(get reason):$(get why)"; L4="$(get notice.line)"
mk m5; printf '{not json' > "$REPO/.claude/settings.local.json"; OUT="$(helper move-source --by session)"; R5="$(get reason):$(get why)"
if [ "$R3" = "settings-unsafe:it is tracked by git:fix" ] && [ "$R4" = "settings-unsafe:it is a link" ] \
   && [ "$R5" = "settings-unsafe:it is not valid JSON" ] && ! grep -q 'marketplace add' "$WORK"/m3/calls "$WORK"/m4/calls "$WORK"/m5/calls \
   && printf '%s' "$L4" | grep -q "remove the devstride entry under extraKnownMarketplaces in the file it points to, then run: claude plugin marketplace add $CATALOG --scope local"; then
  ok "(13) a tracked file, a link and bad JSON are refused with their exact fix, nothing written"
else bad "(13) $R3 | $R4 | $R5 | $L4"; fi
# (13b) a personal file git does not ignore is ignored through the clone's own exclude file, never a committed one
mk m6; rm "$REPO/.gitignore"; OUT="$(helper move-source --by session)"
EXCL="$("$REAL_GIT" -C "$REPO" rev-parse --git-path info/exclude)"; case "$EXCL" in /*) ;; *) EXCL="$REPO/$EXCL" ;; esac
if [ "$(get result)" = moved ] && grep -qx '/.claude/settings.local.json' "$EXCL" && [ ! -e "$REPO/.gitignore" ] \
   && [ -z "$("$REAL_GIT" -C "$REPO" status --porcelain --untracked-files=all -- .claude/settings.local.json)" ]; then
  ok "(13b) an unignored personal file is excluded through .git/info/exclude, and the move goes ahead"
else bad "(13b) $OUT | $(cat "$EXCL" 2>/dev/null)"; fi
mk m6b; printf '!/.claude/settings.local.json\n' > "$REPO/.gitignore"; OUT="$(helper move-source --by session)"; R6b="$(get result)/$(get reason)"
OUT="$(helper move-source --by session)"; R6c="$(get result)/$(get reason)"
EXCL="$("$REAL_GIT" -C "$REPO" rev-parse --git-path info/exclude)"; case "$EXCL" in /*) ;; *) EXCL="$REPO/$EXCL" ;; esac
if [ "$R6b/$R6c" = "failed/exclude-failed/failed/exclude-failed" ] && [ "$(get notice.kind)" = fix ] && [ "$(grep -cx '/.claude/settings.local.json' "$EXCL")" = 1 ] \
   && ! grep -q 'marketplace add' "$SM_LOG"; then
  ok "(13c) a project rule that un-ignores the personal file stops the move before any change, and is never appended twice"
else bad "(13c) $R6b/$R6c | $(cat "$EXCL")"; fi
# (14) a machine-wide install moves at session start (owner decision): the add at user scope; managed never
mk m7 user; OUT="$(helper move-source --by session)"; R7="$(get result)"
grep -q "marketplace add $CATALOG\$" "$SM_LOG" && R7f=add || R7f=no-add
R7e="$(entry_of "$CLAUDE_CONFIG_DIR/settings.json")"
mk m8 managed; OUT="$(helper move-source --by person)"; R8="$(get reason):$(get notice.kind)"
if [ "$R7/$R7f/$R8" = "moved/add/managed-install:fix" ] && [ "$R7e" = "$WANT_LOCAL" ] && [ ! -e "$REPO/.claude/settings.local.json" ]; then
  ok "(14) a machine-wide install moves at session start (added at user scope, updates on); a managed one never"
else bad "(14) $R7/$R7f/$R8 | $R7e"; fi
# (14b) the person's own settings declare the catalog: they decide (F3). Their entry is removed first,
# so a move stopped part-way leaves nothing naming either source; the add writes the declaration;
# their other keys come back, with Claude Code's own updates on
mk m8b; printf '{"theme":"dark","extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"},"autoUpdate":false,"note":"mine"}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
OUT="$(helper move-source --by session)"
U="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); e=d["extraKnownMarketplaces"]["devstride"]; print(d["theme"], e["source"]["url"], e["autoUpdate"], e["note"])' "$CLAUDE_CONFIG_DIR/settings.json" 2>/dev/null)"
if [ "$(get result)" = moved ] && [ "$U" = "dark $CATALOG True mine" ] && grep -qx 'user-entry-at-add:null' "$SM_LOG" \
   && grep -q "marketplace add $CATALOG\$" "$SM_LOG" && [ ! -e "$REPO/.claude/settings.local.json" ] && never_removed; then
  ok "(14b) the person's entry is removed, the catalog added from DevStride, their other keys merged back with updates on"
else bad "(14b) $OUT | $U | $(grep user-entry "$SM_LOG")"; fi
# (14c) the add fails: the person's own entry is put back, so the plugin keeps loading (F3); a linked
# settings file that declares the catalog is refused, with its exact fix
mk m8c; ORIG='{"theme":"dark","extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}}}'
printf '%s' "$ORIG" > "$CLAUDE_CONFIG_DIR/settings.json"; OUT="$(SM_ADD_FAIL=1 helper move-source --by session)"
BACK="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["devstride"]["source"]["source"])' "$CLAUDE_CONFIG_DIR/settings.json")"
R8c="$(get result)/$(get wrote)/$(get reason)/$(get notice.kind)"
mk m8d; printf '%s' "$ORIG" > "$CASE/dotfiles-settings.json"; ln -s "$CASE/dotfiles-settings.json" "$CLAUDE_CONFIG_DIR/settings.json"
OUT2="$(helper move-source --by session)"; R8d="$(printf '%s' "$OUT2" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["reason"], d["why"], d["notice"]["kind"])')"
if [ "$R8c/$BACK" = "failed/restored/marketplace-add-failed/ask/github" ] && [ "$R8d" = "settings-unsafe it is a link fix" ] \
   && [ ! -e "$REPO/.claude/settings.local.json" ]; then
  ok "(14c) a failed add puts the person's entry back and asks again; a linked settings file is refused with its fix"
else bad "(14c) $R8c/$BACK | $R8d"; fi
mk m8e; printf '%s' "$ORIG" > "$CLAUDE_CONFIG_DIR/settings.json"; OUT="$(SM_ADD_FAIL=late helper move-source --by session)"
NOW_URL="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["devstride"]["source"].get("url"))' "$CLAUDE_CONFIG_DIR/settings.json")"
mk m8f; printf '{"extraKnownMarketplaces":{"devstride":null}}' > "$CLAUDE_CONFIG_DIR/settings.json"; OUT2="$(SM_ADD_FAIL=1 helper move-source --by session)"
NULL_BACK="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["devstride"])' "$CLAUDE_CONFIG_DIR/settings.json")"
if [ "$(get result)" = moved ] && [ "$NOW_URL" = "$CATALOG" ] && [ "$NULL_BACK" = None ]; then
  ok "(14d) an add that registered and then failed counts as moved; an empty entry is put back as it was"
else bad "(14d) $OUT | $NOW_URL | $OUT2 | $NULL_BACK"; fi
# (14e) the administrator's managed settings name GitHub: Claude Code refuses the add (F7); never a
# false success, and the fix is said; (14f) an add that answers success but registers nothing is a failure
mk m8g; printf '%s' '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}}}' > "$CASE/managed.json"
OUT="$(SM_MANAGED="$CASE/managed.json" helper move-source --by session)"; R8g="$(get result)/$(get reason)/$(get notice.kind)"
L8g="$(get notice.line)"; E8g="$(entry_of "$REPO/.claude/settings.local.json")"
mk m8h; OUT2="$(SM_ADD_FAIL=silent helper move-source --by session)"
R8h="$(printf '%s' "$OUT2" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["result"], d["reason"], d["notice"]["kind"])')"
# (14g) the add ran but Claude Code's record cannot be read afterwards: never 'moved', never a GitHub
# entry put back beside an unknown registration, and the one command that finishes it is said
mk m8j; printf '%s' "$ORIG" > "$CLAUDE_CONFIG_DIR/settings.json"; OUT4="$(SM_ADD_BREAK_KNOWN=1 helper move-source --by session)"
R8j="$(printf '%s' "$OUT4" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["result"], d["reason"], d["notice"]["kind"], "marketplace add" in d["notice"]["line"])')"
E8j="$(entry_of "$CLAUDE_CONFIG_DIR/settings.json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["source"]["source"])')"
# (14f) the add switched the machine but Claude Code stops answering afterwards: still moved, never
# rolled back (a GitHub entry beside a DevStride registration would unload the plugin, F3)
mk m8i; printf '%s' "$ORIG" > "$CLAUDE_CONFIG_DIR/settings.json"
OUT3="$(SM_LIST_HANG_AFTER_ADD=1 helper move-source --by session --switch on --total-timeout 10)"
R8i="$(printf '%s' "$OUT3" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"])')/$(entry_of "$CLAUDE_CONFIG_DIR/settings.json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["source"]["source"])')"
if [ "$R8i" = "moved/url" ] && [ "$R8j/$E8j" = "failed registration-unknown fix True/url" ] && [ "$R8g" = "failed/managed-settings/fix" ] && [ "$E8g" = absent ] && printf '%s' "$L8g" | grep -q "administrator's managed settings" \
   && [ "$R8h" = "failed not-moved ask" ]; then
  ok "(14e) a refusal from managed settings is a failure with its fix, never 'moved'; a silent add that moves nothing asks again; a slow answer after a good add is still moved"
else bad "(14e) $R8i | $R8j/$E8j | $R8g | $E8g | $L8g | $R8h"; fi
# (14h) a catalog registered from GitHub pinned to one tag is left as it is, its pin named; one that
# cannot be identified points to doctor, never to an add
mk m8k; python3 - "$SM_STATE/marketplaces.json" <<'PY'
import json, sys
json.dump([{"name": "devstride", "source": "github", "repo": "devstride/claude-plugin", "ref": "devstride--v5.8.0", "installLocation": "/m"}], open(sys.argv[1], "w"))
PY
OUT="$(helper move-source --by session --switch on)"; L8k="$(get notice.line)"
mk m8l; printf '[]' > "$SM_STATE/marketplaces.json"; OUT="$(helper move-source --by session --switch on)"; L8l="$(get notice.line)"
if printf '%s' "$L8k" | grep -q 'pinned to devstride--v5.8.0' && printf '%s' "$L8l" | grep -q 'Run /devstride:doctor' \
   && ! printf '%s' "$L8l" | grep -q 'marketplace add'; then
  ok "(14h) a catalog pinned to a tag names its pin; one that cannot be identified points to doctor"
else bad "(14h) $L8k | $L8l"; fi
mk m9 project github '{"plugin":{"autoUpdate":true,"pin":"9.1.0"}}'; OUT="$(helper move-source --by session)"; R9="$(get reason):$(get pinCatalog)"
mk m10; OUT="$(SM_CLAUDE_VERSION=2.1.100 helper move-source --by session)"; R10="$(get reason):$(get minimum):$(get notice.kind)"
mk m11 project github '{"plugin":{"autoUpdate":false}}'; OUT="$(helper move-source --by session)"; R11="$(get result)"
mk m11b project github '{}'; OUT="$(helper move-source --by session)"; R11b="$(get result)"
if [ "$R9" = "repository-pinned:$BASE/v1/claude-plugin/releases/9.1.0/marketplace.json" ] && [ "$R10" = "claude-code-too-old:2.1.224:fix" ] \
   && [ "$R11/$R11b" = "moved/moved" ]; then
  ok "(15) a pinned repository and an old Claude Code are held; automatic updates off or no plugin block moves (owner decision)"
else bad "(15) $R9 | $R10 | $R11/$R11b"; fi
# (15a) a pin older than the catalog's oldest release (6.0.0) is held with the ending notice and its
# steps, never with an address for that version, which does not exist
mk m9b project github '{"plugin":{"autoUpdate":true,"pin":"5.8.0"}}'; OUT="$(helper move-source --by session)"
R9b="$(get reason):$(get retiredPin):$(get pinCatalog):$(get notice.kind)"; L9b="$(get notice.line)"
if [ "$R9b" = "repository-pinned:5.8.0:None:fix" ] && printf '%s' "$L9b" | grep -q 'Version 5.8.0 is deprecated and will be discontinued fully very soon' \
   && printf '%s' "$L9b" | grep -qF "cd '$REPO'; perl -pi -e" && printf '%s' "$L9b" | grep -qF 'Resolve-Path .claude\ds-config.json' \
   && ! printf '%s' "$L9b" | grep -qE 'releases/|marketplace add'; then
  ok "(15a) a 5.8.0 pin is held with the ending notice and the Mac/Linux and Windows steps, no address for 5.8.0"
else bad "(15a) $R9b | $L9b"; fi
# (15b) the claude command missing, or not answering, each has its own reason, never "another source"
mk m10b; PY3="$(command -v python3)"; mkdir -p "$CASE/nobin"; ln -s "$REAL_GIT" "$CASE/nobin/git"
OUT="$(PATH="$CASE/nobin:/usr/bin:/bin" CLAUDE_PLUGIN_ROOT="$PLUGIN" "$PY3" "$HELPER" move-source --by session --switch on --root "$PLUGIN" --repo "$REPO" 2>/dev/null)"
R10b="$(get result)/$(get reason)/$(get notice.kind)"; L10b="$(get notice.line)"
T0="$(date +%s)"; OUT="$(SM_LIST_HANG=1 helper move-source --by session --switch on --total-timeout 3)"; T1="$(date +%s)"
R10c="$(get result)/$(get reason)/$(get notice.kind)"
if [ "$R10b" = "held/claude-missing/fix" ] && printf '%s' "$L10b" | grep -q 'not on this machine.s PATH' \
   && [ "$R10c" = "held/claude-unresponsive/ask" ] && [ $((T1 - T0)) -le 10 ]; then
  ok "(15b) a missing claude command and one that does not answer each say so, not 'another source'"
else bad "(15b) $R10b | $L10b | $R10c in $((T1 - T0))s"; fi
mk m12; mkdir -p "$CASE/older-repo" "$CASE/bridge-repo"; python3 - "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json" "$CASE/older-repo" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["plugins"]["ds@devstride"] = [{"scope": "project", "projectPath": sys.argv[2], "version": "5.0.0"}]
json.dump(d, open(sys.argv[1], "w"))
PY
OUT="$(helper move-source --by session)"; L12="$(get notice.line)"
if [ "$(get reason)" = older-install-elsewhere ] && [ "$(get where)" = "[\"$CASE/older-repo\"]" ] && [ ! -e "$REPO/.claude/settings.local.json" ] \
   && printf '%s' "$L12" | grep -q "in $CASE/older-repo, run: claude plugin update ds@devstride --scope project"; then
  ok "(16) a copy before 6.0.0 elsewhere on the machine holds the move, naming that repository and the command to run there"
else bad "(16) $OUT"; fi
python3 - "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json" "$CASE/bridge-repo" <<'PY'
import json, sys  # a copy at 6.x elsewhere carries the move itself (F16): it holds nothing back
d = json.load(open(sys.argv[1])); d["plugins"]["ds@devstride"] = [{"scope": "project", "projectPath": sys.argv[2], "version": "6.1.0"}]
json.dump(d, open(sys.argv[1], "w"))
PY
OUT="$(helper move-source --by session)"
[ "$(get result)" = moved ] && ok "(16a) a copy at 6.0.0 or later elsewhere, though older than this one, does not hold the move" || bad "(16a) $OUT"
mk m12b; python3 - "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json" "$CASE/deleted-repo" "$CASE/unmounted/repo" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["plugins"]["ds@devstride"] = [{"scope": "project", "projectPath": sys.argv[2], "version": "5.0.0"}]
json.dump(d, open(sys.argv[1], "w"))
PY
FIXTURE=$?; OUT="$(helper move-source --by session)"
mk m12c; python3 - "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json" "$CASE/unmounted/repo" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["plugins"]["ds@devstride"] = [{"scope": "project", "projectPath": sys.argv[2], "version": "5.0.0"}]
json.dump(d, open(sys.argv[1], "w"))
PY
FIXTURE2=$?; OUT2="$(helper move-source --by session)"
if [ "$FIXTURE/$FIXTURE2" = 0/0 ] && [ "$(get reason)" != older-install-elsewhere ] && [ "$(get result)" = moved ] \
   && [ "$(printf '%s' "$OUT2" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("reason"))')" = older-install-elsewhere ]; then
  ok "(16b) an older install recorded for a folder since deleted does not hold the move; one on a disk not mounted still does"
else bad "(16b) $FIXTURE/$FIXTURE2 | $OUT | $OUT2"; fi
# (16c) a linked worktree of the repository the install is recorded in moves too, writing its own personal file
mk m13; "$REAL_GIT" -C "$REPO" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
"$REAL_GIT" -C "$REPO" worktree add -q "$CASE/linked" 2>/dev/null; LINKED="$(cd "$CASE/linked" && pwd -P)"
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" move-source --by person --root "$PLUGIN" --repo "$LINKED" 2>/dev/null)"
if [ "$(get result)" = moved ] && [ "$(entry_of "$LINKED/.claude/settings.local.json")" = "$WANT_LOCAL" ]; then
  ok "(16c) /devstride:update in a linked worktree of the install's repository moves the machine"
else bad "(16c) $OUT"; fi
for f in "$WORK"/m*/calls; do grep -qE 'marketplace remove|plugin uninstall' "$f" && bad "(17) a move ran $f"; done
ok "(17) no move ever removes a catalog or uninstalls"
# (17b) /devstride:update moves first, then updates from DevStride in the same run
mk m14 user; publish ok; OUT="$(helper apply --allow-source-move)"
if [ "$(get status)" = updated ] && [ "$(get sourceMove.result)" = moved ] && [ "$(get sourceMove.notice.kind)" = told ] && [ "$(get diskAfter)" = 9.2.0 ]; then
  ok "(17b) one yes (/devstride:update) moves a GitHub install and updates it from DevStride's catalog"
else bad "(17b) $OUT"; fi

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
prompt() { printf '{"session_id":"%s","cwd":"%s","prompt":"%s"}' "$1" "$REPO" "$2" \
  | CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$PLUGIN/hooks/session-runtime.py" prompt; }
age() {  # age(FIELD, SECONDS): the record's sourceMove FIELD moved that far into the past
  KEY="$(printf '%s' "$REPO" | python3 -c 'import hashlib,sys; print(hashlib.sha1(sys.stdin.read().encode()).hexdigest()[:12])')"
  python3 - "$XDG_CACHE_HOME/devstride-plugin/repo-$KEY.json" "$1" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["sourceMove"][sys.argv[2]] -= int(sys.argv[3]); json.dump(d, open(sys.argv[1], "w"))
PY
}
hk h2; switch on; OUT="$(hook)"; : > "$WORK/requests"; OUT2="$(hook)"; P1="$(prompt s1 hello)"; P2="$(prompt s1 again)"
if printf '%s' "$OUT" | grep -q 'now gets the devstride plugin from DevStride instead of GitHub, and Claude Code keeps it up to date by itself' \
   && printf '%s' "$OUT" | grep -q 'To go back to GitHub, .*claude plugin marketplace add devstride/claude-plugin --scope local' \
   && [ -z "$OUT2" ] && ! grep -q source-move "$WORK/requests" && [ "$(record pluginSource)" = devstride ] \
   && printf '%s' "$P1" | grep -q 'now gets the devstride plugin from DevStride.*Tell the user so' && [ -z "$P2" ]; then
  ok "(19) switch on: a project install is moved at session start and the person told once, with how to undo it"
else bad "(19) out=$OUT | $OUT2 | $P1 | $P2"; fi
hk h2b '{"plugin":{"autoUpdate":false}}'
python3 - "$SM_STATE" "$CLAUDE_CONFIG_DIR" "$PLUGIN" <<'PY'
import json, os, sys  # the same copy installed machine-wide, in a repository with automatic updates off
state, config, plugin = sys.argv[1:]
row = {"id": "devstride@devstride", "version": "9.1.0", "scope": "user", "enabled": True, "installPath": plugin}
json.dump([row], open(os.path.join(state, "list-before.json"), "w"))
json.dump({"version": 2, "plugins": {"devstride@devstride": [{"scope": "user", "version": "9.1.0", "installPath": plugin}]}},
          open(os.path.join(config, "plugins", "installed_plugins.json"), "w"))
PY
OUT="$(hook)"
if printf '%s' "$OUT" | grep -q 'now gets the devstride plugin from DevStride' && [ "$(record pluginSource)" = devstride ] \
   && grep -q "marketplace add $CATALOG\$" "$SM_LOG"; then
  ok "(19b) a machine-wide install in a repository with automatic updates off is moved at session start too"
else bad "(19b) $OUT"; fi
# (19c) a session outside any repository: the notice reaches the person at the first prompt too
hk h2c; python3 - "$SM_STATE" "$CLAUDE_CONFIG_DIR" "$PLUGIN" <<'PY'
import json, os, sys
state, config, plugin = sys.argv[1:]
row = {"id": "devstride@devstride", "version": "9.1.0", "scope": "user", "enabled": True, "installPath": plugin}
json.dump([row], open(os.path.join(state, "list-before.json"), "w"))
json.dump({"version": 2, "plugins": {"devstride@devstride": [{"scope": "user", "version": "9.1.0", "installPath": plugin}]}},
          open(os.path.join(config, "plugins", "installed_plugins.json"), "w"))
PY
PLAIN="$CASE/plain"; mkdir -p "$PLAIN"; PLAIN="$(cd "$PLAIN" && pwd -P)"
OUT="$(printf '{"cwd":"%s"}' "$PLAIN" | CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$PLUGIN/hooks/version-check.sh" 2>/dev/null)"
P1="$(printf '{"session_id":"s9","cwd":"%s","prompt":"hello"}' "$PLAIN" | CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$PLUGIN/hooks/session-runtime.py" prompt)"
if printf '%s' "$OUT" | grep -q 'now gets the devstride plugin from DevStride' && printf '%s' "$P1" | grep -q 'now gets the devstride plugin from DevStride.*Tell the user'; then
  ok "(19c) outside a repository, the move is made and the person told at the first prompt"
else bad "(19c) $OUT | $P1"; fi
hk h3 '{"plugin":{"autoUpdate":true,"pin":"9.1.0"}}'; switch on; rm -f "$XDG_CACHE_HOME/devstride-plugin/source-move.json"
OUT="$(hook)"; OUT2="$(hook)"; age notifiedAt 691200; OUT3="$(hook)"
if printf '%s' "$OUT" | grep -q 'pins version 9.1.0.*claude plugin marketplace add' && [ -z "$OUT2" ] && [ "$OUT3" = "$OUT" ] \
   && [ "$(record sourceMove.reason)" = repository-pinned ] && [ "$(record sourceMove.kind)" = fix ]; then
  ok "(20) a reason only the person can fix is said with its fix, not at the next start, and again a week later"
else bad "(20) $OUT | $OUT2 | $OUT3"; fi
P1="$(prompt s1 hello)"; P2="$(prompt s1 again)"; P3="$(prompt s2 '/loop 5m x')"
if printf '%s' "$P1" | grep -q 'pins version 9.1.0.*Tell the user so in one short line' && ! printf '%s' "$P2$P3" | grep -q 'pins version'; then
  ok "(21) the first prompt passes the fix on once; never again in that week, never on a loop prompt"
else bad "(21) $P1 | $P2 | $P3"; fi
# (21a) a 5.8.0 pin: the session start says the ending notice in full (longer than other lines), and
# every prompt after it repeats it, not only the first
hk h3a '{"plugin":{"autoUpdate":true,"pin":"5.8.0"}}'; switch on; rm -f "$XDG_CACHE_HOME/devstride-plugin/source-move.json"
OUT="$(hook)"; P1="$(prompt s1 hello)"; P2="$(prompt s1 again)"
if printf '%s' "$OUT" | grep -q 'Version 5.8.0 is deprecated.*3. Type /reload-plugins' && [ "$(record sourceMove.reason)" = repository-pinned ] \
   && [ -n "$P1" ] && [ "$P1" = "$P2" ] && printf '%s' "$P1" | grep -q 'Version 5.8.0 is deprecated.*every time' \
   && ! printf '%s' "$OUT$P1" | grep -q 'releases/'; then
  ok "(21a) a 5.8.0 pin: the session start gives the whole ending notice, and every prompt repeats it"
else bad "(21a) $OUT | $P1 | $P2"; fi
# (21b) held on GitHub while DevStride's catalog has a newer version: the move's notice is the one thing
# said; no update offer competes with it (it would only find GitHub's last version)
hk h3b; switch on; rm -f "$XDG_CACHE_HOME/devstride-plugin/source-move.json" "$XDG_CACHE_HOME/devstride-plugin/newest.json"
sed 's/"version":"9.1.0"/"version":"9.3.0"/' "$WORK/www/v1/claude-plugin/marketplace.json" > "$CASE/m.json" && cp "$CASE/m.json" "$WORK/www/v1/claude-plugin/marketplace.json"
OUT="$(SM_CLAUDE_VERSION=2.1.100 hook)"; P1="$(prompt s1 hello)"; P2="$(prompt s1 again)"
if printf '%s' "$OUT" | grep -q 'needs Claude Code 2.1.224 or newer' && ! printf '%s' "$OUT" | grep -q 'available' \
   && [ "$(record result)" = source-held ] && [ "$(record newest)" = 9.3.0 ] \
   && printf '%s' "$P1" | grep -q 'needs Claude Code' && [ -z "$P2" ]; then
  ok "(21b) held on GitHub with a newer version on DevStride: the fix is said, no update offered beside it"
else bad "(21b) $OUT | $(record result) $(record newest) | $P1 | $P2"; fi
# (21c) moved since (a yes in another session): the held fix no longer applies, and the update is offered again
python3 - "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json" "$CATALOG" <<'PY'
import json, sys
json.dump({"devstride": {"source": {"source": "url", "url": sys.argv[2]}}}, open(sys.argv[1], "w"))
PY
OUT="$(hook)"; P3="$(prompt s3 hello)"
if [ "$(record sourceMove.kind)" = None ] && [ "$(record pluginSource)" = devstride ] && ! printf '%s' "$OUT" | grep -q 'needs Claude Code' \
   && printf '%s' "$P3" | grep -q '9.3.0 is published'; then
  ok "(21c) once the machine has moved, a held notice is dropped and the update is offered again"
else bad "(21c) $OUT | $(record sourceMove.kind) $(record pluginSource) | $P3"; fi
rm -f "$XDG_CACHE_HOME/devstride-plugin/newest.json"
hk h4; printf '500' > "$WORK/www/v1/claude-plugin/source-move.status"; OUT="$(hook)"; RC=$?
hk h5; printf '{"move":"ON"}' > "$WORK/www/v1/claude-plugin/source-move"; OUT5="$(hook)"; RC5=$?
if [ $RC -eq 0 ] && [ $RC5 -eq 0 ] && [ -z "$OUT$OUT5" ] && ! grep -q 'claude:' "$WORK/h4/calls" "$WORK/h5/calls"; then
  ok "(22) an error or a malformed answer reads as off; the hook exits 0"
else bad "(22) $OUT | $OUT5"; fi
hk h6; switch on; rm -f "$XDG_CACHE_HOME/devstride-plugin/source-move.json"
printf '%s' '{"extraKnownMarketplaces":{"devstride":{"source":{"source":"github","repo":"devstride/claude-plugin"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
OUT="$(SM_ADD_FAIL=1 hook)"; N1="$(grep -c 'marketplace add' "$SM_LOG")"; C1="$(wc -l < "$SM_LOG")"
OUT2="$(SM_ADD_FAIL=1 hook)"; N2="$(grep -c 'marketplace add' "$SM_LOG")"; C2="$(wc -l < "$SM_LOG")"
P1="$(prompt s1 hello)"; age at 1860; AGED=$?; OUT3="$(SM_ADD_FAIL=1 hook)"; N3="$(grep -c 'marketplace add' "$SM_LOG")"
if [ "$(record sourceMove.result)" = failed ] && [ "$N1/$N2/$N3" = 1/1/2 ] && [ "$C1" = "$C2" ] && [ "$AGED" = 0 ] \
   && printf '%s' "$OUT" | grep -q 'did not finish' && [ "$OUT2" = "$OUT" ] && [ "$OUT3" = "$OUT" ] \
   && printf '%s' "$P1" | grep -q 'Ask the user once whether to move the plugin to DevStride and update it now: on yes, run /devstride:update'; then
  ok "(23) a failed move is asked about at every start, tried again only after 30 minutes, and a yes runs /devstride:update"
else bad "(23) $(record sourceMove.result) | $N1/$N2/$N3 | $C1/$C2 | $AGED | $OUT | $OUT2 | $OUT3 | $P1"; fi
# (23b) the move ran but Claude Code's record cannot be read afterwards: its fix is said and kept for the first prompt
hk h7; switch on; rm -f "$XDG_CACHE_HOME/devstride-plugin/source-move.json"
OUT="$(SM_ADD_BREAK_KNOWN=1 hook)"; P1="$(prompt s7 hello)"
if printf '%s' "$OUT" | grep -q 'could not confirm where Claude Code now gets it' && [ "$(record sourceMove.kind)" = fix ] \
   && printf '%s' "$P1" | grep -q 'could not confirm where Claude Code now gets it'; then
  ok "(23b) a move whose result cannot be read keeps its fix for the person, not cleared as moved"
else bad "(23b) $OUT | $(record sourceMove.kind) | $P1"; fi
switch off

# --- channels: latest, stable, or one release ---------------------------------------------------
STABLE_AT="$BASE/v1/claude-plugin/releases/stable/marketplace.json"
ONE_AT="$BASE/v1/claude-plugin/releases/9.1.0/marketplace.json"
CLASSES=""
for word in "$STABLE_AT" "$ONE_AT" "$BASE/v1/claude-plugin/releases/5.9.0/marketplace.json" \
    "$BASE/v1/claude-plugin/releases/9.1/marketplace.json" "https://elsewhere.example/v1/claude-plugin/releases/stable/marketplace.json"; do
  mk "ch-$(printf '%s' "$word" | tr -c 'a-z0-9' x | tail -c 40)" project "$word"
  CLASSES="$CLASSES$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$CLASSIFIER" classify)/"
done
[ "$CLASSES" = "devstride/devstride/other/other/other/" ] \
  && ok "(24) a trusted host's stable catalog and one release's catalog are DevStride's; an older, malformed or foreign one is not" \
  || bad "(24) $CLASSES"
# stable_publish: the stand-in serves the catalog it just published as the stable channel too
stable_publish() { publish ok; mkdir -p "$WORK/www/v1/claude-plugin/releases/stable"
  cp "$WORK/www/v1/claude-plugin/marketplace.json" "$WORK/www/v1/claude-plugin/releases/stable/marketplace.json"; }
STABLE_CFG='{"plugin":{"autoUpdate":true,"channel":"stable"}}'
mk ch1 project "$STABLE_AT" "$STABLE_CFG"; stable_publish; OUT="$(helper apply)"
L="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" latest --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["source"])')"
CH="$(cd "$REPO" && python3 "$CLASSIFIER" channel --repo "$REPO")"
if [ "$(get status)" = updated ] && [ "$L" = "$STABLE_AT" ] && [ "$CH" = '{"registered": "stable", "wanted": "stable"}' ]; then
  ok "(25) a stable registration in a repository on the stable channel updates from, and asks for news from, the stable catalog"
else bad "(25) $OUT | $L | $CH"; fi
mk ch2 project catalog "$STABLE_CFG"; stable_publish; OUT="$(helper apply)"
if [ "$(get code)" = repository-channel ] && [ "$(get registeredChannel)" = latest ] && [ ! -f "$SM_STATE/updated" ] \
   && ! grep -q 'marketplace add' "$SM_LOG" && never_removed && get channelNotice | grep -qF "claude plugin marketplace add $STABLE_AT"; then
  ok "(26) a repository wanting stable on a machine that follows latest holds, is told the one command, and nothing is moved"
else bad "(26) $OUT"; fi
mk ch3 project catalog '{"plugin":{"autoUpdate":true}}'; stable_publish
OUT="$(DEVSTRIDE_PLUGIN_CHANNEL=stable helper apply)"; A="$(get code)"
mk ch4 project catalog '{"plugin":{"autoUpdate":true,"channel":"latest"}}'; stable_publish
OUT="$(DEVSTRIDE_PLUGIN_CHANNEL=stable helper apply)"; B="$(get status)"
mk ch5 project catalog '{"plugin":{"autoUpdate":true,"channel":"weekly"}}'; stable_publish
OUT="$(helper apply)"; C="$(get status)"
[ "$A/$B/$C" = "repository-channel/updated/updated" ] \
  && ok "(27) the machine's DEVSTRIDE_PLUGIN_CHANNEL decides when the repository says nothing; the repository's word wins; an unknown word reads as latest" \
  || bad "(27) $A/$B/$C"
mk ch6 project github "$STABLE_CFG"; switch on; OUT="$(helper move-source)"; switch off
if [ "$(get result)" = moved ] && grep -qF "claude:plugin marketplace add $STABLE_AT" "$SM_LOG"; then
  ok "(28) a machine moving to DevStride from a repository on the stable channel moves to the stable catalog"
else bad "(28) $OUT"; fi

# (28b) at session start, a checkout on another channel than the machine is told so once, with the
# command that switches it, never "could not prove"; the update does not run
mk ch7 project catalog "$STABLE_CFG"; rm -rf "$PLUGIN"; mkdir -p "$(dirname "$PLUGIN")"; cp -R "$ROOT" "$PLUGIN"
python3 - "$PLUGIN/.claude-plugin/plugin.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["version"] = "9.1.0"; json.dump(d, open(sys.argv[1], "w"))
PY
publish ok; OUT="$(hook)"; OUT2="$(hook)"
if printf '%s' "$OUT" | grep -qF "claude plugin marketplace add $STABLE_AT" && ! printf '%s' "$OUT" | grep -q 'could not prove' \
   && [ -z "$OUT2" ] && [ ! -f "$SM_STATE/updated" ]; then
  ok "(28b) the session start says a channel hold once, with its switching command, and updates nothing"
else bad "(28b) $OUT | second: $OUT2"; fi

# (28c) a machine on the stable channel whose copy is newer than what stable serves keeps it: the
# session start says nothing, and the updater calls it current, offering no repair or downgrade
mk ch8 project "$STABLE_AT" "$STABLE_CFG"; rm -rf "$PLUGIN"; mkdir -p "$(dirname "$PLUGIN")"; cp -R "$ROOT" "$PLUGIN"
python3 - "$PLUGIN/.claude-plugin/plugin.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["version"] = "9.1.0"; json.dump(d, open(sys.argv[1], "w"))
PY
stable_publish; python3 - "$WORK/www" "$BASE" <<'PY'
import hashlib, io, json, os, sys, zipfile
www, base = sys.argv[1:]
buffer = io.BytesIO()  # an older release: 9.0.0, its own package, served as stable
with zipfile.ZipFile(buffer, "w") as archive:
    archive.writestr(".claude-plugin/plugin.json", json.dumps({"name": "devstride", "version": "9.0.0"}))
data = buffer.getvalue(); folder = os.path.join(www, "v1/claude-plugin/releases/9.0.0"); os.makedirs(folder, exist_ok=True)
open(os.path.join(folder, "devstride.zip"), "wb").write(data)
source = {"source": "archive", "url": base + "/v1/claude-plugin/releases/9.0.0/devstride.zip", "sha256": hashlib.sha256(data).hexdigest()}
entries = [{"name": n, "version": "9.0.0", "source": source} for n in ("devstride", "ds")]
json.dump({"name": "devstride", "plugins": entries}, open(os.path.join(www, "v1/claude-plugin/releases/stable/marketplace.json"), "w"))
PY
rm -f "$XDG_CACHE_HOME/devstride-plugin/newest.json"; OUT1="$(hook)"; OUT2="$(hook)"; R1="$(record result)"; OUT="$(helper apply)"
if [ -z "$OUT1$OUT2" ] && [ "$R1" = ahead-of-channel ] && [ "$(get status)" = current ] && [ "$(get code)" = ahead-of-channel ] \
   && [ "$(get repairCommands)" = '[]' ] && [ ! -f "$SM_STATE/updated" ]; then
  ok "(28c) a stable machine whose copy is newer than stable keeps it, silently, and the updater calls it current"
else bad "(28c) $OUT1 | $OUT2 | $R1 | $OUT"; fi

# (28d) a checkout that asks for no channel follows the machine's: a stable machine updates it
mk ch9 project "$STABLE_AT" '{"plugin":{"autoUpdate":true}}'; stable_publish; OUT="$(helper apply)"
[ "$(get status)" = updated ] && ok "(28d) a checkout asking for no channel follows the machine's, the stable one too" || bad "(28d) $OUT"
# (28e) a worktree that asks for nothing cannot take the owning checkout off its channel
mk ch10 project catalog "$STABLE_CFG"; stable_publish
"$REAL_GIT" -C "$REPO" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
"$REAL_GIT" -C "$REPO" worktree add -q "$CASE/wt" 2>/dev/null; printf '{"plugin":{"autoUpdate":true}}' > "$CASE/wt/.claude/ds-config.json" 2>/dev/null \
  || { mkdir -p "$CASE/wt/.claude"; printf '{"plugin":{"autoUpdate":true}}' > "$CASE/wt/.claude/ds-config.json"; }
OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply --root "$PLUGIN" --repo "$(cd "$CASE/wt" && pwd -P)" 2>/dev/null)"
if [ "$(get code)" = repository-channel ] && [ ! -f "$SM_STATE/updated" ]; then
  ok "(28e) from a worktree, the channel the owning checkout asks for still holds the update"
else bad "(28e) $OUT"; fi
# (28g) a worktree that asks for nothing moves the machine to the channel its owning checkout asks for
mk ch13 project github "$STABLE_CFG"
"$REAL_GIT" -C "$REPO" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
"$REAL_GIT" -C "$REPO" worktree add -q "$CASE/wt" 2>/dev/null; mkdir -p "$CASE/wt/.claude"; printf '{"plugin":{"autoUpdate":true}}' > "$CASE/wt/.claude/ds-config.json"
switch on; OUT="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" move-source --root "$PLUGIN" --repo "$(cd "$CASE/wt" && pwd -P)" 2>/dev/null)"; switch off
if [ "$(get result)" = moved ] && [ "$(get target)" = "$STABLE_AT" ] && grep -qF "claude:plugin marketplace add $STABLE_AT" "$SM_LOG"; then
  ok "(28g) from a worktree, a move registers the channel the owning checkout asks for"
else bad "(28g) $OUT"; fi
# (28f) the newest-version cache is read only for the catalog this machine is registered to
mk ch11 project "$STABLE_AT" "$STABLE_CFG"
T="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 -c 'import json,sys; sys.path.insert(0,sys.argv[1]); import plugin_source; print(json.dumps(plugin_source.trusted_sources()))' "$(dirname "$CLASSIFIER")")"
mk ch12 project github "$STABLE_CFG"
G="$(CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 -c 'import json,sys; sys.path.insert(0,sys.argv[1]); import plugin_source; print(json.dumps(plugin_source.trusted_sources()))' "$(dirname "$CLASSIFIER")")"
if [ "$T" = "[\"$STABLE_AT\"]" ] && printf '%s' "$G" | grep -qF '"https://github.com/devstride/claude-plugin"' && printf '%s' "$G" | grep -qF "\"$CATALOG\""; then
  ok "(28f) a stable machine reads only the stable catalog's cached answer; a GitHub machine waiting to move still reads DevStride's"
else bad "(28f) $T | $G"; fi

# --- every project install on the machine, between runs -----------------------------------------
allp() { CLAUDE_PLUGIN_ROOT="$PLUGIN" python3 "$HELPER" apply-all 2>/dev/null; }
first() { printf '%s' "$OUT" | python3 -c 'import json,sys; d=json.load(sys.stdin)["installs"]; print(d[0].get(sys.argv[1]) if d else "none")' "$1"; }
mk a1 project catalog; publish ok; OUT="$(allp)"
if [ "$(first status)" = updated ] && [ "$(first diskAfter)" = 9.2.0 ] && [ "$(first projectPath)" = "$REPO" ] \
   && grep -q "claude:plugin update devstride@devstride --scope project" "$SM_LOG"; then
  ok "(29) apply-all updates each project install in its own checkout"
else bad "(29) $OUT"; fi
# run_state NAME OUTCOME AGE-SECONDS: a step runner's state file for a run in $REPO
run_state() { mkdir -p "$XDG_CACHE_HOME/devstride-plugin/workflows"
  python3 - "$XDG_CACHE_HOME/devstride-plugin/workflows/$1.json" "$REPO" "$2" "$3" <<'PY'
import json, os, sys, time
path, repo, outcome, age = sys.argv[1:]
json.dump({"context": {"cwd": repo}, "outcome": outcome or None}, open(path, "w"))
then = time.time() - int(age); os.utime(path, (then, then))
PY
}
mk a2 project catalog; publish ok; mkdir -p "$REPO/sub"; run_state s1.I1 "" 60
sed -i.bak "s|\"cwd\": \"$REPO\"|\"cwd\": \"$REPO/sub\"|" "$XDG_CACHE_HOME/devstride-plugin/workflows/s1.I1.json"
OUT="$(allp)"; A="$(first status)/$(first code)"; [ -f "$SM_STATE/updated" ] && A="$A/updated"
mk a3 project catalog; publish ok; run_state s1.I1 landed 60; run_state s2.I2 "" 200000; OUT="$(allp)"; B="$(first status)"
[ "$A/$B" = "skipped/run-in-progress/updated" ] \
  && ok "(30) a checkout with a workflow run under way is left alone; a finished run, or one untouched for a day, does not hold it" \
  || bad "(30) $A/$B"
mk a4 project catalog '{"plugin":{"autoUpdate":true,"pin":"9.1.0"}}'; publish ok; OUT="$(allp)"; A="$(first code)"
mk a5 project catalog "$STABLE_CFG"; publish ok; OUT="$(allp)"; B="$(first code)"
if [ "$A/$B" = "repository-pinned/repository-channel" ] && [ ! -f "$SM_STATE/updated" ] && ! grep -q 'marketplace add' "$SM_LOG" \
   && [ "$(python3 "$CLASSIFIER" channel)" = '{"registered": "latest", "wanted": "latest"}' ]; then
  ok "(31) apply-all reports a pinned checkout and one on another channel without moving the machine's registration"
else bad "(31) $A/$B"; fi
mk a6 user catalog; publish ok; OUT="$(allp)"
[ "$(first status)" = none ] && [ ! -f "$SM_STATE/updated" ] \
  && ok "(32) apply-all leaves a machine-wide install to the session that runs it" || bad "(32) $OUT"

exit "$FAIL"
