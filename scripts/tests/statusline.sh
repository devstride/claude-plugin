#!/bin/bash
# Tests for skills/setup/references/statusline.sh — the shipped status line.
# Everything runs in throwaway git repos under a private TMPDIR, so no cache,
# no repo and no gh call from these tests can touch the machine's real state.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; SL="$ROOT/skills/setup/references/statusline.sh"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
# A redraw may start the background check of the newest release (19c); off everywhere but there,
# so no case reaches the network or the real plugin's catalog.
export DEVSTRIDE_PLUGIN_UPDATE_CHECK=0
# The Machine segment reads this computer's enrollment and supervisor: off everywhere but (25), which
# gives it a throwaway machine, so no case depends on the machine the tests run on.
export DEVSTRIDE_PRESENCE=0

# render CWD [JSON-EXTRAS] — run the status line and strip colour + OSC 8 so the
# assertions read as the text a user sees.
render() {
  local cwd="$1" extra="${2:-}"
  printf '{"workspace":{"current_dir":"%s"}%s}' "$cwd" "$extra" \
    | bash "$SL" 2>/dev/null \
    | perl -pe 's/\e\[[0-9;]*m//g; s/\e\]8;;[^\e]*\e\\//g'
}

mkrepo() { # mkrepo NAME [CONFIG-JSON] — a git repo with one commit (the config, as a real repository commits it), on branch main, clean
  local d="$WORK/$1"; mkdir -p "$d/.claude"
  git -C "$d" init -q -b main 2>/dev/null || { git -C "$d" init -q; git -C "$d" checkout -q -b main 2>/dev/null; }
  [ $# -ge 2 ] && printf '%s' "$2" > "$d/.claude/ds-config.json" && git -C "$d" add .claude/ds-config.json
  git -C "$d" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
  printf '%s' "$d"
}

# No label may be left dangling: a segment label followed by the separator or the
# end of a line means a segment rendered with nothing in it. This is the invariant
# the whole seg() mechanism exists to hold, so it is asserted on every case below.
no_dangling() { printf '%s\n' "$1" | perl -Mutf8 -CS -ne 'exit 1 if /\b(?:Model|Effort|Repo|Checkout|Branch|Plugin|Machine|Session|Stage|PR|Release):(?: ·|\s*$)/'; }

R="$(mkrepo plain '{}')"

# (1) the ordinary case: every segment that has a value, in order, separated by ·
O="$(render "$R" ',"model":{"display_name":"Opus 5"}')"
if [ "$O" = "Model: Opus 5 · Repo: plain · Checkout: main · Branch: main" ] && no_dangling "$O"; then
  ok "(1) full line: Model · Repo · Checkout · Branch, no Stage/PR/Effort to show"
else bad "(1) got: $O"; fi

# (2) a missing value drops its segment AND its separator — no leading " · "
O="$(render "$R")"
if [ "$O" = "Repo: plain · Checkout: main · Branch: main" ] && no_dangling "$O"; then
  ok "(2) no model in the payload → no Model segment and no orphan separator"
else bad "(2) got: $O"; fi

# (3) the regression this file exists for: a label is never printed empty (and the check itself
#     catches a dangling label mid-line and at the end)
O="$(render "$R" ',"model":{"display_name":""}')"
if no_dangling "$O" && ! printf '%s' "$O" | grep -q 'Model:' && ! no_dangling "Repo: x · Checkout: · Branch: y" && ! no_dangling "Repo: x · PR:"; then
  ok "(3) an empty display_name renders no 'Model:' label at all"
else bad "(3) got: $O"; fi

# (4) hiddenSegments suppresses a segment that WOULD have rendered
H="$(mkrepo hidden '{"statusLine":{"hiddenSegments":["checkout","model"]}}')"
O="$(render "$H" ',"model":{"display_name":"Opus 5"}')"
if [ "$O" = "Repo: hidden · Branch: main" ] && no_dangling "$O"; then
  ok "(4) hiddenSegments [checkout, model] → both gone, the rest still joined correctly"
else bad "(4) got: $O"; fi

# (5) an unknown key in hiddenSegments is inert, not fatal
O="$(render "$(mkrepo unknownkey '{"statusLine":{"hiddenSegments":["nosuchsegment"]}}')")"
if [ "$O" = "Repo: unknownkey · Checkout: main · Branch: main" ]; then
  ok "(5) an unrecognized hiddenSegments entry changes nothing"
else bad "(5) got: $O"; fi

# (6) not a git repo: the message, and nothing dangling before it
mkdir -p "$WORK/nogit"
O="$(render "$WORK/nogit" ',"model":{"display_name":"Opus 5"}')"
if [ "$O" = "Model: Opus 5 · —not a git repo—" ] && no_dangling "$O"; then
  ok "(6) outside a repo → Model · —not a git repo—"
else bad "(6) got: $O"; fi

# (7) detached HEAD renders the sha; the "(detached)" suffix never appears alone
D="$(mkrepo detached '{}')"; git -C "$D" checkout -q --detach HEAD
O="$(render "$D")"
if printf '%s' "$O" | grep -qE 'Branch: [0-9a-f]+ \(detached\)' && no_dangling "$O"; then
  ok "(7) detached HEAD → 'Branch: <sha> (detached)', never a bare '(detached)'"
else bad "(7) got: $O"; fi

# (8) stage.resolve drives the Stage segment; a resolve printing nothing shows none
S="$(mkrepo staged '{"stage":{"resolve":"echo my-stage","productionStages":["prod"]}}')"
O="$(render "$S")"
N="$(render "$(mkrepo unstaged '{"stage":{"resolve":"true"}}')")"
if printf '%s' "$O" | grep -q 'Stage: my-stage' && ! printf '%s' "$N" | grep -q 'Stage:' && no_dangling "$N"; then
  ok "(8) stage.resolve with output → Stage; resolve printing nothing → no Stage label"
else bad "(8) got: $O | $N"; fi

# (9) a production stage is still just one segment (the colour differs, stripped here)
O="$(render "$(mkrepo prodstage '{"stage":{"resolve":"echo prod","productionStages":["prod"]}}')")"
if printf '%s' "$O" | grep -q 'Stage: prod'; then
  ok "(9) a stage named in productionStages renders normally (red, stripped in test)"
else bad "(9) got: $O"; fi

# (10) the config is found from a SUBDIRECTORY, not just the repo root
mkdir -p "$H/packages/web"
O="$(render "$H/packages/web" ',"model":{"display_name":"Opus 5"}')"
if [ "$O" = "Repo: hidden · Branch: main" ]; then
  ok "(10) config resolved by walking up from packages/web — hiddenSegments still applied"
else bad "(10) got: $O"; fi

# (11) unparsable config is tolerated: a status line must never be what breaks
B="$(mkrepo broken 'not json at all')"
O="$(render "$B")"
if [ "$O" = "Repo: broken · Checkout: main · Branch: main" ]; then
  ok "(11) a corrupt ds-config.json degrades to the default segments, no error"
else bad "(11) got: $O"; fi

# (12) a linked worktree renders Checkout: <worktree> and names the REPO, not the worktree dir
git -C "$R" worktree add -q "$WORK/wt-feature" -b feature 2>/dev/null
O="$(render "$WORK/wt-feature")"
if printf '%s' "$O" | grep -q 'Repo: plain' && printf '%s' "$O" | grep -q 'Checkout: wt-feature'; then
  ok "(12) linked worktree → Repo stays 'plain', Checkout shows Checkout: wt-feature"
else bad "(12) got: $O"; fi

# (13) the PR segment comes from the cache, and a truncated cache line renders no
#      trailing empty state — the same dangling-label bug in the PR's own fields
#      The key is built from git's OWN toplevel, which on macOS resolves the
#      /var -> /private/var symlink; hashing $R would key a file nothing reads.
TOP=$(git -C "$R" rev-parse --show-toplevel)
key=$(printf '%s@%s' "$TOP" "main" | (md5 -q 2>/dev/null || shasum | cut -d' ' -f1))
printf '#412|open|https://example.test/pr/412' > "$TMPDIR/ds-statusline-pr-$key"
O="$(render "$R")"
printf '#412' > "$TMPDIR/ds-statusline-pr-$key"
O2="$(render "$R")"
if printf '%s' "$O" | grep -q 'PR: #412 open' && printf '%s' "$O2" | grep -q 'PR: #412' && no_dangling "$O2"; then
  ok "(13) PR from cache renders '#412 open'; a truncated line renders '#412' with no empty state"
else bad "(13) got: $O | $O2"; fi

# (14) this file runs from the plugin, through the launcher a repository commits: it carries no
#      managed marker of its own (the launcher does; scripts/tests/statusline-launcher.sh)
if ! grep -qE '^# ds-statusline(-launcher)?: managed' "$SL"; then
  ok "(14) the shipped status line carries no managed marker — only the launcher is ever copied"
else bad "(14) the full status line still carries a managed marker"; fi

# (15) nothing renders in ANSI bright black (90). Themes are free to set that
#      slot AT the background - most put comment text there - so a value in it
#      can come out invisible while its DIM label still renders, which reads as
#      a lookup that broke. The source check catches the paths this harness has
#      no fixture for (a draft PR, a low effort level); the render check catches
#      a colour reaching the terminal from anywhere at all.
RAW="$(printf '{"workspace":{"current_dir":"%s"}}' "$R" | bash "$SL" 2>/dev/null)"
if ! grep -q '\[90m' "$SL" && ! printf '%s' "$RAW" | grep -q $'\033\[90m'; then
  ok "(15) no segment uses ANSI bright black, which some themes render invisible"
else bad "(15) ANSI bright black (90) is back in the status line"; fi

# (16) the Release segment: a clearance provider's `status --short` line, served from the
#      cache like the PR segment; a stale clearance keeps its STALE marker; a null
#      release.clearance renders no Release label even with a cache file present
RL="$(mkrepo released '{"release":{"clearance":{"commands":{"status":"echo release/26-10-17 · alice · ci"}}}}')"
RTOP=$(git -C "$RL" rev-parse --show-toplevel)
rkey=$(printf '%s' "$RTOP" | (md5 -q 2>/dev/null || shasum | cut -d' ' -f1))
printf 'release/26-10-17 · alice · ci' > "$TMPDIR/ds-statusline-release-$rkey"
O="$(render "$RL")"
printf 'release/26-10-17 · alice · review · STALE' > "$TMPDIR/ds-statusline-release-$rkey"
O2="$(render "$RL")"
NL="$(mkrepo unreleased '{"release":{"clearance":null}}')"
nkey=$(printf '%s' "$(git -C "$NL" rev-parse --show-toplevel)" | (md5 -q 2>/dev/null || shasum | cut -d' ' -f1))
printf 'release/26-10-17 · alice · ci' > "$TMPDIR/ds-statusline-release-$nkey"
O3="$(render "$NL")"
if printf '%s' "$O" | grep -q 'Release: release/26-10-17 · alice · ci$' && printf '%s' "$O2" | grep -q 'Release: release/26-10-17 · alice · review · STALE$' \
   && ! printf '%s' "$O3" | grep -q 'Release:' && no_dangling "$O3"; then
  ok "(16) Release segment from the provider's short line; STALE kept; null clearance → no Release label"
else bad "(16) got: $O | $O2 | $O3"; fi

# (17) the built-in provider is found through DEVSTRIDE_CLEARANCE_PROVIDER and refreshed in the
#      background: an empty cache renders nothing, and the next render shows the line
GH="$(mkrepo ghclear '{"release":{"clearance":{"provider":"github"}}}')"
printf '#!/bin/bash\n[ "$1 $2" = "status --short" ] && echo "release/26-10-18 · bob · pr"\n' > "$WORK/fake-provider.sh"
O="$(DEVSTRIDE_CLEARANCE_PROVIDER="$WORK/fake-provider.sh" render "$GH")"
gkey=$(printf '%s' "$(git -C "$GH" rev-parse --show-toplevel)" | (md5 -q 2>/dev/null || shasum | cut -d' ' -f1))
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$TMPDIR/ds-statusline-release-$gkey" ] && break; sleep 0.3; done
O2="$(DEVSTRIDE_CLEARANCE_PROVIDER="$WORK/fake-provider.sh" render "$GH")"
if ! printf '%s' "$O" | grep -q 'Release:' && no_dangling "$O" && printf '%s' "$O2" | grep -q 'Release: release/26-10-18 · bob · pr$'; then
  ok "(17) provider github → resolved via DEVSTRIDE_CLEARANCE_PROVIDER, refreshed out of band, shown on the next render"
else bad "(17) got: $O | $O2"; fi

# (18) provider github with no provider anywhere → no segment, no error, nothing dangling
O="$(DEVSTRIDE_CLEARANCE_PROVIDER=/nonexistent CLAUDE_PLUGIN_ROOT=/nonexistent CLAUDE_CONFIG_DIR="$WORK/noclaude" render "$(mkrepo noprov '{"release":{"clearance":{"provider":"github"}}}')")"
if ! printf '%s' "$O" | grep -q 'Release:' && no_dangling "$O" && [ -n "$O" ]; then
  ok "(18) provider github with no installed provider → the segment is simply absent"
else bad "(18) got: $O"; fi

# (19) the Plugin segment: the session-runtime record against the install that applies here. Red
#      "A → B · /reload-plugins" when the installed copy is newer than the loaded one, yellow
#      "A (B out · /devstride:update)" when a newer release is published, the running version
#      (dim) when current, nothing when the session has no record, and hidden by hiddenSegments.
export XDG_CACHE_HOME="$WORK/xdg" CLAUDE_CONFIG_DIR="$WORK/claude"; mkdir -p "$CLAUDE_CONFIG_DIR/plugins"
PL="$(mkrepo pluginrepo '{}')"; PH="$(mkrepo pluginhidden '{"statusLine":{"hiddenSegments":["plugin"]}}')"
mkdir -p "$WORK/loaded/.claude-plugin"; printf '{"name":"devstride","version":"3.15.0"}' > "$WORK/loaded/.claude-plugin/plugin.json"
printf '{"session_id":"sl1","hook_event_name":"SessionStart"}' | CLAUDE_PLUGIN_ROOT="$WORK/loaded" python3 "$ROOT/hooks/session-runtime.py" record
printf '{"version":2,"plugins":{"devstride@devstride":[{"scope":"project","projectPath":"%s","installPath":"%s","version":"3.16.0"},{"scope":"project","projectPath":"%s","installPath":"%s","version":"3.16.0"}]}}' \
  "$PL" "$ROOT" "$PH" "$ROOT" > "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json"
O="$(render "$PL" ',"session_id":"sl1"')"; OH="$(render "$PH" ',"session_id":"sl1"')"; ON="$(render "$PL" ',"session_id":"nosuch"')"
printf '{"session_id":"sl1","hook_event_name":"UserPromptSubmit"}' | CLAUDE_PLUGIN_ROOT="$WORK/loaded" python3 "$ROOT/hooks/session-runtime.py" record
sed -i.bak 's/"version":"3.16.0"/"version":"3.15.0"/g' "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json"
python3 -c 'import json,time; print(json.dumps({"schema":2,"source":"https://github.com/devstride/claude-plugin","newest":"3.16.1","fetchedAt":int(time.time())}))' > "$XDG_CACHE_HOME/devstride-plugin/newest.json"
OU="$(render "$PL" ',"session_id":"sl1"')"
rm -f "$XDG_CACHE_HOME/devstride-plugin/newest.json"; OC="$(render "$PL" ',"session_id":"sl1"')"
if printf '%s' "$O" | grep -q 'Plugin: 3.15.0 → 3.16.0 · /reload-plugins' && ! printf '%s' "$OH" | grep -q 'Plugin:' \
   && ! printf '%s' "$ON" | grep -q 'Plugin:' && printf '%s' "$OU" | grep -q 'Plugin: 3.15.0 (3.16.1 out · /devstride:update)' \
   && printf '%s' "$OC" | grep -q '^Plugin: 3.15.0$' && no_dangling "$O" && no_dangling "$OU"; then
  ok "(19) Plugin segment: reload (red), update (yellow) and current (dim version) render on line 2; no record and hiddenSegments render none"
else bad "(19) got: $O | $OH | $ON | $OU | $OC"; fi
unset XDG_CACHE_HOME CLAUDE_CONFIG_DIR

# (19c) a redraw starts the background check of the newest release when its cache is five minutes
#       old, so a session nobody types in still learns of a release: one detached fetch through a
#       fixture plugin's fake catalog lookup (nothing reaches the network); a fresh cache, a
#       repository that pins the plugin, the check switched off, or a session that does not run
#       the plugin (no record) start none.
export XDG_CACHE_HOME="$WORK/xdg19c" CLAUDE_CONFIG_DIR="$WORK/claude19c"; mkdir -p "$CLAUDE_CONFIG_DIR/plugins"
FP="$WORK/fake19c"; mkdir -p "$FP/hooks" "$FP/skills/update/scripts" "$FP/skills/build-item/scripts"
cp "$ROOT/hooks/session-runtime.py" "$FP/hooks/"; cp "$ROOT/skills/build-item/scripts/portable.py" "$FP/skills/build-item/scripts/"
printf 'print("{\\"version\\": \\"3.17.0\\", \\"source\\": \\"https://github.com/devstride/claude-plugin\\"}")\n' > "$FP/skills/update/scripts/update-plugin.py"
NJ="$XDG_CACHE_HOME/devstride-plugin/newest.json"; NLOCK="$XDG_CACHE_HOME/devstride-plugin/newest.refresh"
aged() { mkdir -p "$(dirname "$NJ")"; chmod 700 "$(dirname "$NJ")"; python3 -c 'import json,sys,time; print(json.dumps({"schema":2,"source":"https://github.com/devstride/claude-plugin","newest":sys.argv[1],"fetchedAt":int(time.time())-int(sys.argv[2])}))' "$1" "$2" > "$NJ"; }
redraw() { DEVSTRIDE_PLUGIN_UPDATE_CHECK="${UC:-1}" CLAUDE_PLUGIN_ROOT="$FP" render "$1" ",\"session_id\":\"${SID19:-sl19c}\"" >/dev/null; }
mkdir -p "$WORK/loaded19c/.claude-plugin"; printf '{"name":"devstride","version":"3.15.0"}' > "$WORK/loaded19c/.claude-plugin/plugin.json"
printf '{"session_id":"sl19c","hook_event_name":"SessionStart"}' | CLAUDE_PLUGIN_ROOT="$WORK/loaded19c" python3 "$ROOT/hooks/session-runtime.py" record
P19="$(mkrepo refresh19c '{}')"; PIN19="$(mkrepo pinned19c '{"plugin":{"pin":"3.16.0"}}')"
aged 3.16.0 400; redraw "$P19"
F1=0; for _ in $(seq 1 30); do grep -q 3.17.0 "$NJ" 2>/dev/null && [ ! -e "$NLOCK" ] && { F1=1; break; }; sleep 0.1; done
aged 3.16.0 120; redraw "$P19"; sleep 1; grep -q 3.16.0 "$NJ" && F2=1 || F2=0
aged 3.16.0 400; redraw "$PIN19"; sleep 1; grep -q 3.16.0 "$NJ" && F3=1 || F3=0
UC=0 redraw "$P19"; sleep 1; grep -q 3.16.0 "$NJ" && F4=1 || F4=0
SID19=norecord19c redraw "$P19"; sleep 1; grep -q 3.16.0 "$NJ" && F5=1 || F5=0
if [ "$F1$F2$F3$F4$F5" = 11111 ] && [ ! -d "$FP/hooks/__pycache__" ] && [ ! -d "$FP/skills/build-item/scripts/__pycache__" ]; then
  ok "(19c) a redraw with a 5-minute-old release cache starts one background fetch; a fresh cache, a pinned repository, the check off or a session without the plugin start none"
else bad "(19c) stale=$F1 fresh=$F2 pinned=$F3 off=$F4 norecord=$F5"; fi
unset XDG_CACHE_HOME CLAUDE_CONFIG_DIR

# (20) two lines: where you are on line 1 (model, effort, repo, checkout, branch), what is in
#      flight on line 2 (plugin, stage, PR, release); line 2 is printed only when it has a value
O="$(render "$S" ',"model":{"display_name":"Opus 5"}')"
L1="$(printf '%s\n' "$O" | sed -n 1p)"; L2="$(printf '%s\n' "$O" | sed -n 2p)"; LN="$(printf '%s\n' "$O" | wc -l | tr -d ' ')"
ONE="$(render "$(mkrepo oneline '{}')")"
if [ "$LN" = 2 ] && [ "$L1" = "Model: Opus 5 · Repo: staged · Checkout: main · Branch: main" ] && [ "$L2" = "Stage: my-stage" ] \
   && [ "$(printf '%s\n' "$ONE" | wc -l | tr -d ' ')" = 1 ]; then
  ok "(20) line 1 = model · repo · checkout · branch; line 2 = stage; no line 2 when it would be empty"
else bad "(20) got [$O] / [$ONE]"; fi

# (21) the setting setup writes redraws every 30 seconds
if grep -qF '"refreshInterval": 30' "$ROOT/skills/setup/SKILL.md" && grep -qF '"refreshInterval": 30' "$ROOT/skills/doctor/references/repairs.md"; then
  ok "(21) setup and the doctor repair write statusLine.refreshInterval 30"
else bad "(21) refreshInterval 30 missing from the setup or doctor template"; fi

# (22) the Session segment: the repository's session.nameCommand when one is configured (even over
#      a payload session_name, which may be Claude Code's generated title), served from a cache under
#      $TMPDIR and refreshed in the background with the payload's session id exported; the payload's
#      session_name only without a command; nothing (and no dangling Session:) without either; hidden by
#      hiddenSegments; a failing command prints nothing; nothing written to the repository or the
#      working directory
SID=0b1c2d3e-0000-4000-8000-000000000001
N1="$(mkrepo sess1 '{}')"
A="$(render "$N1" ",\"session_id\":\"$SID\",\"session_name\":\"wt2-9f\"")"
B="$(render "$N1" ",\"session_id\":\"$SID\"")"
N2="$(mkrepo sess2 '{"session":{"nameCommand":"printf \"%s\\n%s\\n\" \"cmd-$CLAUDE_CODE_SESSION_ID\" extra; pwd > \"$TMPDIR/sess-pwd\""}}')"
BEFORE="$(git -C "$N2" status --porcelain --untracked-files=all)"
settled() { local n=0; until [ ! -d "$TMPDIR/ds-statusline-session-$1.lock" ] || [ $n -ge 50 ]; do sleep 0.1; n=$((n + 1)); done; }
C1="$(render "$N2" ",\"session_id\":\"$SID\"")"; settled "$SID"
C2="$(render "$N2" ",\"session_id\":\"$SID\"")"
CACHED="$(cat "$TMPDIR/ds-statusline-session-$SID" 2>/dev/null)"; RAN_IN="$(cat "$TMPDIR/sess-pwd" 2>/dev/null)"
P2="$(render "$N2" ",\"session_id\":\"$SID\",\"session_name\":\"Generated title\"")"; settled "$SID"
N3="$(mkrepo sess3 '{"session":{"nameCommand":"echo nope; exit 3"},"statusLine":{}}')"
SID3=0b1c2d3e-0000-4000-8000-000000000003
render "$N3" ",\"session_id\":\"$SID3\"" >/dev/null; settled "$SID3"; D="$(render "$N3" ",\"session_id\":\"$SID3\"")"
N4="$(mkrepo sess4 '{"statusLine":{"hiddenSegments":["session"]}}')"
E="$(render "$N4" ",\"session_id\":\"$SID\",\"session_name\":\"wt2-9f\"")"
F="$(render "$WORK" ",\"session_id\":\"$SID\",\"session_name\":\"$(printf 'x|y')\"")"
DIRTY="$(git -C "$N2" status --porcelain --untracked-files=all)"
if printf '%s' "$A" | grep -q 'Session: wt2-9f' && no_dangling "$A" && ! printf '%s' "$B" | grep -q 'Session:' && no_dangling "$B" \
   && printf '%s' "$C2" | grep -qE "Session: cmd-$SID( |\$)" && [ "$CACHED" = "cmd-$SID" ] && [ "$RAN_IN" = "$(cd "$N2" && pwd -P)" -o "$RAN_IN" = "$N2" ] \
   && printf '%s' "$P2" | grep -qE "Session: cmd-$SID( |\$)" && ! printf '%s' "$P2" | grep -q 'Generated' \
   && ! printf '%s' "$C1" | grep -q 'Session:' && no_dangling "$C1" && ! printf '%s' "$D" | grep -q 'Session:' && no_dangling "$D" \
   && ! printf '%s' "$E" | grep -q 'Session:' && printf '%s' "$F" | grep -q 'Session: x y' && [ "$DIRTY" = "$BEFORE" ]; then
  ok "(22) Session: nameCommand wins over a payload name (first line, session id exported, run from the repo, cached under TMPDIR); payload name only without a command; cold cache, none, failing or hidden → no segment; outside a repo too; repo left clean"
else bad "(22) a=$A | b=$B | c1=$C1 | c2=$C2 | cached=$CACHED | ran=$RAN_IN | p2=$P2 | d=$D | e=$E | f=$F | dirty=$DIRTY"; fi

# (22a) a nameCommand's cold cache shows nothing, never the payload's generated title in its place;
#       within the 10 s cache the same payload name refreshes nothing, and a changed payload name
#       (a /rename, or a title a hook set) refreshes at once; a symlink at the payload note is replaced, never followed
N7="$(mkrepo sess7 '{"session":{"nameCommand":"echo run >> \"$TMPDIR/n7-runs\"; cat name.txt"}}')"
printf 'first\n' > "$N7/name.txt"; SID7=0b1c2d3e-0000-4000-8000-000000000007
n7runs() { [ -f "$TMPDIR/n7-runs" ] && wc -l < "$TMPDIR/n7-runs" | tr -d ' ' || echo 0; }
printf 'victim' > "$TMPDIR/n7-victim"; ln -s "$TMPDIR/n7-victim" "$TMPDIR/ds-statusline-session-$SID7.payload"   # never followed
G0="$(render "$N7" ",\"session_id\":\"$SID7\",\"session_name\":\"Generated title\"")"; settled "$SID7"
G1="$(render "$N7" ",\"session_id\":\"$SID7\",\"session_name\":\"Generated title\"")"; settled "$SID7"; R1="$(n7runs)"
printf 'second\n' > "$N7/name.txt"
G2="$(render "$N7" ",\"session_id\":\"$SID7\",\"session_name\":\"Generated title\"")"; settled "$SID7"; R2="$(n7runs)"
G3="$(render "$N7" ",\"session_id\":\"$SID7\",\"session_name\":\"renamed\"")"; settled "$SID7"; R3="$(n7runs)"
G4="$(render "$N7" ",\"session_id\":\"$SID7\",\"session_name\":\"renamed\"")"
if ! printf '%s' "$G0" | grep -q 'Session:' && no_dangling "$G0" && printf '%s' "$G1" | grep -qE 'Session: first( |$)' \
   && [ "$R1" = 1 ] && [ "$R2" = 1 ] && printf '%s' "$G2" | grep -qE 'Session: first( |$)' && [ "$R3" = 2 ] \
   && printf '%s' "$G4" | grep -qE 'Session: second( |$)' && [ "$(cat "$TMPDIR/ds-statusline-session-$SID7.payload")" = renamed ] \
   && [ "$(python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)))' "$TMPDIR/ds-statusline-session-$SID7.payload")" = 0o600 ] \
   && [ "$(cat "$TMPDIR/n7-victim")" = victim ] && [ ! -L "$TMPDIR/ds-statusline-session-$SID7.payload" ] \
   && ! printf '%s%s%s' "$G1" "$G3" "$G4" | grep -qE 'Generated|Session: renamed'; then
  ok "(22a) Session: a cold nameCommand cache shows nothing; an unchanged payload name waits out the cache; a changed one refreshes at once; the payload name never shows"
else bad "(22a) g0=$G0 | g1=$G1 r1=$R1 | g2=$G2 r2=$R2 | g3=$G3 r3=$R3 | g4=$G4"; fi

# (22b) one refresh in flight per session: a nameCommand that hangs is not started again by a stale
#       redraw while its refresher lives; once it is gone, the next stale redraw runs it again, and a
#       lock left by a dead refresher is taken over; a hidden Session segment never runs the command.
#       Every process the case starts is stopped before it ends.
N5="$(mkrepo sess5 '{"session":{"nameCommand":"sh hang.sh"}}')"
printf 'echo $$ >> "$TMPDIR/hang-pids"; exec sleep 30\n' > "$N5/hang.sh"
N6="$(mkrepo sess6 '{"session":{"nameCommand":"sh ran.sh"},"statusLine":{"hiddenSegments":["session"]}}')"
printf 'echo ran > "$TMPDIR/hidden-ran"\n' > "$N6/ran.sh"
SID5=0b1c2d3e-0000-4000-8000-000000000005; SC5="$TMPDIR/ds-statusline-session-$SID5"
runs() { [ -f "$TMPDIR/hang-pids" ] && wc -l < "$TMPDIR/hang-pids" | tr -d ' ' || echo 0; }
until_runs() { local n=0; until [ "$(runs)" -ge "$1" ] || [ $n -ge 50 ]; do sleep 0.1; n=$((n + 1)); done; }
stale() { touch -t 202001010000 "$SC5"; }
render "$N6" ",\"session_id\":\"0b1c2d3e-0000-4000-8000-000000000006\"" >/dev/null
render "$N5" ",\"session_id\":\"$SID5\"" >/dev/null; until_runs 1
stale; render "$N5" ",\"session_id\":\"$SID5\"" >/dev/null; sleep 1; H1="$(runs)"
kill $(cat "$TMPDIR/hang-pids") 2>/dev/null; settled "$SID5"
stale; render "$N5" ",\"session_id\":\"$SID5\"" >/dev/null; until_runs 2; H2="$(runs)"
kill $(cat "$TMPDIR/hang-pids") 2>/dev/null; settled "$SID5"
sh -c 'exit 0' & DEAD=$!; wait "$DEAD"; mkdir "$SC5.lock"; echo "$DEAD" > "$SC5.lock/pid"
stale; render "$N5" ",\"session_id\":\"$SID5\"" >/dev/null; until_runs 3; H3="$(runs)"
kill $(cat "$TMPDIR/hang-pids") 2>/dev/null; settled "$SID5"
if [ "$H1" = 1 ] && [ "$H2" = 2 ] && [ "$H3" = 3 ] && [ ! -e "$TMPDIR/hidden-ran" ]; then
  ok "(22b) Session refresh: a hung nameCommand is never started twice; rerun once it is gone; a dead refresher's lock is taken over; hidden → never run"
else bad "(22b) h1=$H1 h2=$H2 h3=$H3 hidden-ran=$([ -e "$TMPDIR/hidden-ran" ] && echo yes || echo no)"; fi

# (23) the payload's live model and effort reach the session record through the plugin copy the
#      status line loads, and a redraw with the same values rewrites nothing
export XDG_CACHE_HOME="$WORK/xdg" CLAUDE_CONFIG_DIR="$WORK/claude"
REC="$XDG_CACHE_HOME/devstride-plugin/sessions/sl1.json"
LIVE=',"session_id":"sl1","model":{"id":"claude-opus-5","display_name":"Opus 5"},"effort":{"level":"xhigh"}'
render "$PL" "$LIVE" >/dev/null
SEEN="$(python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); print(r["model"]["id"], r["model"]["name"], r["effort"]["level"], r["running"])' "$REC" 2>&1)"
B0="$(python3 -c 'import os,sys; s=os.stat(sys.argv[1]); print(s.st_ino, s.st_mtime_ns)' "$REC")"
O="$(render "$PL" "$LIVE")"; B1="$(python3 -c 'import os,sys; s=os.stat(sys.argv[1]); print(s.st_ino, s.st_mtime_ns)' "$REC")"
VERDICT="$(python3 "$ROOT/hooks/session-runtime.py" models --role runner --session sl1 --repo "$PL" | python3 -c 'import json,sys; print(json.load(sys.stdin)["verdict"])')"
render "$PL" ',"session_id":"nosuch","model":{"id":"claude-opus-5"},"effort":{"level":"high"}' >/dev/null
if [ "$SEEN" = "claude-opus-5 Opus 5 xhigh 3.15.0" ] && [ "$B0" = "$B1" ] && [ "$VERDICT" = mismatch ] \
   && printf '%s' "$O" | grep -q 'Plugin: 3.15.0' && [ ! -e "$XDG_CACHE_HOME/devstride-plugin/sessions/nosuch.json" ]; then
  ok "(23) the status line notes the payload's model and effort in the session record; the same values → no rewrite; no record → none created"
else bad "(23) seen=$SEEN b0=$B0 b1=$B1 verdict=$VERDICT o=$O"; fi
unset XDG_CACHE_HOME CLAUDE_CONFIG_DIR

# (23b) right after /reload-plugins: the Plugin segment that read "3.15.0 → 3.16.0 · /reload-plugins"
#       shows the reloaded 3.16.0 on the next redraw, before any prompt rewrites the record
export XDG_CACHE_HOME="$WORK/xdg23b" CLAUDE_CONFIG_DIR="$WORK/claude23b"; mkdir -p "$CLAUDE_CONFIG_DIR/plugins"
RL23="$(mkrepo reload23 '{}')"; TR23="$WORK/transcript-23b.jsonl"; : > "$TR23"
LOADED23="$CLAUDE_CONFIG_DIR/plugins/cache/devstride/devstride/3.15.0"; mkdir -p "$LOADED23/.claude-plugin"   # an installed copy lives in the plugin cache
printf '{"name":"devstride","version":"3.15.0"}' > "$LOADED23/.claude-plugin/plugin.json"
printf '{"session_id":"sl23","hook_event_name":"SessionStart","transcript_path":"%s"}' "$TR23" | CLAUDE_PLUGIN_ROOT="$LOADED23" python3 "$ROOT/hooks/session-runtime.py" record
printf '{"version":2,"plugins":{"devstride@devstride":[{"scope":"project","projectPath":"%s","installPath":"%s","version":"3.16.0"}]}}' "$RL23" "$ROOT" > "$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json"
BEFORE23="$(render "$RL23" ',"session_id":"sl23"')"
python3 -c 'import datetime,time; print("{\"type\":\"system\",\"subtype\":\"local_command\",\"timestamp\":\"%s\",\"commandRun\":{\"command\":\"reload-plugins\",\"args\":\"\"}}" % datetime.datetime.fromtimestamp(time.time()+1, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z"))' >> "$TR23"
AFTER23="$(render "$RL23" ',"session_id":"sl23"')"
if printf '%s' "$BEFORE23" | grep -q 'Plugin: 3.15.0 → 3.16.0 · /reload-plugins' && printf '%s' "$AFTER23" | grep -q '^Plugin: 3.16.0$'; then
  ok "(23b) after /reload-plugins the Plugin segment shows the reloaded 3.16.0 at once, not the old version"
else bad "(23b) before=$BEFORE23 | after=$AFTER23"; fi
unset XDG_CACHE_HOME CLAUDE_CONFIG_DIR

# (24) the branch segment carries a yellow ✗ while the checkout has uncommitted changes (an untracked
#      file, a tracked edit, a staged change), none on a clean tree, none with the segment hidden;
#      drawing never takes git's index lock, and a lock another git command holds does not break it
X="$(mkrepo dirtymark '{}')"; XH="$(mkrepo dirtyhidden '{"statusLine":{"hiddenSegments":["branch"]}}')"
printf 'a\n' > "$X/tracked.txt"; git -C "$X" add tracked.txt; git -C "$X" -c user.email=t@t -c user.name=t commit -q -m tracked
CLEAN="$(render "$X")"
printf 'new\n' > "$X/untracked.txt"; UNTRACKED="$(render "$X")"; rm -f "$X/untracked.txt"
printf 'b\n' >> "$X/tracked.txt"; MODIFIED="$(render "$X")"
git -C "$X" add tracked.txt; STAGED="$(render "$X")"
mkdir -p "$X/sub"; FROMSUB="$(render "$X/sub")"
# every git status the bar runs is lock-free: a lock lives for milliseconds, so the source is the proof
LOCKFREE=yes; grep -E 'git( [^|]*)? status' "$SL" | grep -v '^ *#' | grep -qv -- '--no-optional-locks' && LOCKFREE=no
grep -q 'git --no-optional-locks status --porcelain' "$SL" || LOCKFREE=no
: > "$X/.git/index.lock"; LOCKED="$(render "$X")"; rm -f "$X/.git/index.lock"
printf 'new\n' > "$XH/untracked.txt"; HIDDEN="$(render "$XH")"
if [ "$CLEAN" = "Repo: dirtymark · Checkout: main · Branch: main" ] && [ "$UNTRACKED" = "Repo: dirtymark · Checkout: main · Branch: main ✗" ] \
   && [ "$MODIFIED" = "$UNTRACKED" ] && [ "$STAGED" = "$UNTRACKED" ] && [ "$FROMSUB" = "$UNTRACKED" ] \
   && [ "$LOCKED" = "$UNTRACKED" ] && [ "$LOCKFREE" = yes ] && [ "$HIDDEN" = "Repo: dirtyhidden · Checkout: main" ] \
   && no_dangling "$UNTRACKED" && no_dangling "$HIDDEN"; then
  ok "(24) branch ✗: none on a clean tree; shown for untracked, modified and staged files, from a subdirectory and beside a held index lock; hidden with the segment; every status call lock-free"
else bad "(24) clean=$CLEAN | untracked=$UNTRACKED | modified=$MODIFIED | staged=$STAGED | sub=$FROMSUB | locked=$LOCKED | lockfree=$LOCKFREE | hidden=$HIDDEN"; fi

# (25) the Machine segment: on line 2, yellow, with the one command, while this computer is not enrolled
#      or (macOS, Linux) its supervisor is missing; nothing once healthy, with the segment hidden, with
#      reporting switched off (the machine switch, a null presence block, a blank presence command: the
#      hook's own rule), or without a session (it reads only local files)
M="$WORK/m25"; mkdir -p "$M/userdir"
machine() { # machine CWD [EXTRA-ENV] — render as a session on a throwaway machine
  local cwd="$1"; shift
  env -u DEVSTRIDE_PRESENCE DEVSTRIDE_TEST_SERVICE_MANAGERS=1 CLAUDE_PLUGIN_ROOT="$ROOT" HOME="$M/userdir" XDG_CONFIG_HOME="$M/config" XDG_CACHE_HOME="$M/cache" APPDATA="$M/config" "$@" \
    bash -c 'printf "{\"session_id\":\"s25\",\"workspace\":{\"current_dir\":\"%s\"}}" "$1" | bash "$2" 2>/dev/null' _ "$cwd" "$SL" \
    | perl -pe 's/\e\[[0-9;]*m//g; s/\e\]8;;[^\e]*\e\\//g'
}
R25="$(mkrepo m25repo '{}')"; H25="$(mkrepo m25hidden '{"statusLine":{"hiddenSegments":["machine"]}}')"; N25="$(mkrepo m25null '{"presence":null}')"
B25="$(mkrepo m25blank '{"presence":{"command":""}}')"
NOTE="$(machine "$R25")"; HID="$(machine "$H25")"; NUL="$(machine "$N25")"; OFF="$(machine "$R25" DEVSTRIDE_PRESENCE=0)"; BLANK="$(machine "$B25")"
NOSESSION="$(env -u DEVSTRIDE_PRESENCE CLAUDE_PLUGIN_ROOT="$ROOT" HOME="$M/userdir" XDG_CONFIG_HOME="$M/config" XDG_CACHE_HOME="$M/cache" bash -c 'printf "{\"workspace\":{\"current_dir\":\"%s\"}}" "$1" | bash "$2" 2>/dev/null' _ "$R25" "$SL")"
mkdir -p "$M/config/devstride-plugin/machines"
printf '{"apiKey":"k","secret":"s","organizationId":"o-1","organizationSlug":"acme","username":"jane"}' > "$M/config/devstride-plugin/machines/o-1.json"
case "$(uname -s)" in
  Darwin) SVC="$M/userdir/Library/LaunchAgents/com.devstride.plugin.supervisor.plist" ;;
  Linux) SVC="$M/config/systemd/user/devstride-plugin-supervisor.service" ;;
  *) SVC="" ;;
esac
NOSUP="$(machine "$R25")"
[ -n "$SVC" ] && { mkdir -p "$(dirname "$SVC")"; printf 'devstride-plugin supervisor: managed\n' > "$SVC"; }
FRESH="$(machine "$R25")"
mkdir -p "$M/cache/devstride-plugin/session-org"
printf '{"organizationId":"o-1","organizationSlug":"acme","username":"bob"}' > "$M/cache/devstride-plugin/session-org/s25.json"
OTHER="$(machine "$R25")"
rm "$M/cache/devstride-plugin/session-org/s25.json"
if [ "$(printf '%s\n' "$NOTE" | sed -n 2p)" = "Machine: not enrolled · /devstride:machine enroll" ] && no_dangling "$NOTE" \
   && { [ -z "$SVC" ] || [ "$(printf '%s\n' "$NOSUP" | sed -n 2p)" = "Machine: no supervisor · /devstride:machine supervisor install" ]; } \
   && [ "$(printf '%s\n' "$OTHER" | sed -n 2p)" = "Machine: other owner · /devstride:machine unenroll --organization acme, then /devstride:machine enroll" ] \
   && [ "$(printf '%s\n' "$FRESH" | grep -c Machine)" = 0 ] && [ "$(printf '%s\n' "$HID$NUL$OFF$BLANK$NOSESSION" | grep -c Machine)" = 0 ]; then
  ok "(25) Machine segment: not enrolled, no supervisor, another member's enrollment, each with its command; nothing once installed, hidden, switched off, null, blank or without a session"
else bad "(25) note=$NOTE | nosup=$NOSUP | other=$OTHER | fresh=$FRESH | hidden=$HID | null=$NUL | off=$OFF | blank=$BLANK | nosession=$NOSESSION"; fi

exit $FAIL
