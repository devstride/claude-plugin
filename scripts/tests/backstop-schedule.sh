#!/bin/bash
# Tests for skills/machine/scripts/backstop-schedule.py — the release backstop on a clock. A stand-in
# check (DEVSTRIDE_BACKSTOP_CHECK) prints a prepared `backstop.py due --json` answer, and a stand-in
# launcher (DEVSTRIDE_BACKSTOP_LAUNCHER) records each start and waits on a file, so no Claude
# session, git remote or DevStride is ever used. A throwaway HOME, cache and config.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/machine/scripts/backstop-schedule.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'touch "$WORK/stop"; rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL
mkdir -p "$HOME"
for r in one two; do
  git init -q "$WORK/$r"; mkdir -p "$WORK/$r/.claude"
  printf '{"release": {"backstop": {"mode": "live", "maxWaitMinutes": 15}}}\n' > "$WORK/$r/.claude/ds-config.json"
done
ONE="$(cd "$WORK/one" && pwd -P)"; TWO="$(cd "$WORK/two" && pwd -P)"
cat > "$WORK/check.sh" <<EOF
#!/bin/bash
echo x >> "$WORK/checks"; f="$WORK/answer-\$(basename "\$PWD")"; [ -f "\$f" ] && cat "\$f" || echo '{"verdict": "SKIP", "reason": "the train holds nothing beyond develop"}'
EOF
cat > "$WORK/launch.sh" <<EOF
#!/bin/bash
echo "\$PWD" >> "$WORK/launches"; echo '{"event": "started"}'; while [ ! -e "$WORK/stop" ]; do sleep 0.1; done
echo "{\"event\": \"ended\", \"at\": \"\$(cat "$WORK/ended-at" 2>/dev/null || echo 2026-01-01T00:00:00.000Z)\", \"outcome\": \"finished\", \"reason\": \"The backstop check started no release\"}"
EOF
chmod +x "$WORK/check.sh" "$WORK/launch.sh"
export DEVSTRIDE_BACKSTOP_CHECK="$WORK/check.sh" DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/launch.sh"
answer() { printf '{"verdict": "%s", "reason": "r", "mode": "live", "claim": {"kind": "release-train", "key": "%s"}, "trainClaim": {"kind": "release-train", "key": "acme/widgets"}}\n' "$2" "$3" > "$WORK/answer-$1"; }
run() { python3 "$S" "$@" 2>&1; }
launches() { [ -f "$WORK/launches" ] && wc -l < "$WORK/launches" | tr -d ' ' || echo 0; }
field() { python3 -c "import json,sys; r=json.load(open('$XDG_CACHE_HOME/devstride-plugin/backstop/schedule.json'))['repositories']['$1']; print(eval(sys.argv[1]))" "$2"; }
finish() { touch "$WORK/stop"; for _ in $(seq 50); do pgrep -f "$WORK/launch.sh" >/dev/null || break; sleep 0.1; done; rm -f "$WORK/stop"; }

# --- add, list, remove ----------------------------------------------------------------------------
OUT="$(run list)"; [ "$OUT" = "BACKSTOP: no repository is checked on this machine" ] && ok "(1) nothing added: list says so" || bad "(1) $OUT"
OUT="$(run add "$WORK/one")"; case "$OUT" in "BACKSTOP: added $ONE; the supervisor checks it every 5 minutes"*"add a checkout nobody else works in") ok "(2) add names the repository's top folder" ;; *) bad "(2) $OUT" ;; esac
mkdir -p "$WORK/one/sub"; OUT="$(run add "$WORK/one/sub")"
case "$OUT" in *"already checked"*) ok "(3) adding a folder inside it again is the same repository" ;; *) bad "(3) $OUT" ;; esac
OUT="$(run add "$WORK")"; R=$?; [ $R = 2 ] && case "$OUT" in *"not inside a git repository"*) true ;; *) false ;; esac && ok "(4) a folder outside any repository is refused, exit 2" || bad "(4) $R $OUT"
printf '{"release": {"backstop": {"mode": "shadow"}}}\n' > "$WORK/two/.claude/ds-config.json"
OUT="$(run add "$WORK/two")"; case "$OUT" in *"release.backstop.mode is shadow, so no release starts"*) ok "(5) add warns when the repository's backstop is not live" ;; *) bad "(5) $OUT" ;; esac
mode() { python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode))[2:])' "$1"; }
MODE="$(mode "$XDG_CACHE_HOME/devstride-plugin/backstop/schedule.json")"; DMODE="$(mode "$XDG_CACHE_HOME/devstride-plugin/backstop")"
[ "$MODE" = 600 ] && [ "$DMODE" = 700 ] && ok "(6) the schedule is owner-only (file 600, folder 700)" || bad "(6) $MODE $DMODE"

# --- ticks ------------------------------------------------------------------------------------------
OUT="$(run tick)"; [ "$(launches)" = 0 ] && case "$OUT" in *"$ONE: SKIP"*"$TWO: SKIP"*) true ;; *) false ;; esac \
  && ok "(7) SKIP from the check starts nothing, and every repository is checked" || bad "(7) $(launches) $OUT"
answer one SHADOW "acme/widgets@a:shadow"; OUT="$(run tick)"
[ "$(launches)" = 0 ] && [ "$(field "$ONE" 'r["verdict"]')" = SHADOW ] && ok "(8) SHADOW is recorded and starts nothing" || bad "(8) $OUT"
answer one START "acme/widgets@a"; OUT="$(run tick)"
for _ in $(seq 1 50); do [ "$(launches)" -ge 1 ] && break; sleep 0.1; done  # the launched session records itself; a busy machine is slower than 0.3 s
[ "$(launches)" = 1 ] && [ "$(head -1 "$WORK/launches")" = "$ONE" ] && [ "$(field "$ONE" 'r["tries"]["count"]')" = 1 ] \
  && case "$OUT" in *"started a release session (process "*"for acme/widgets@a"*) true ;; *) false ;; esac \
  && ok "(9) START starts one session in the repository, and records it" || bad "(9) $(launches) $OUT"
C0="$(wc -l < "$WORK/checks" | tr -d " ")"; OUT="$(run tick)"; [ "$(launches)" = 1 ] && [ "$(wc -l < "$WORK/checks" | tr -d " ")" = "$((C0 + 1))" ] \
  && case "$OUT" in *"is still running"*) true ;; *) false ;; esac \
  && ok "(10) while that session runs, the next tick starts no second one (and runs the check only for the other repository)" || bad "(10) $OUT"
finish
OUT="$(run tick)"; [ "$(launches)" = 1 ] && case "$OUT" in *"waiting until"*"before another session for the same waiting work"*) true ;; *) false ;; esac \
  && ok "(11) the same waiting work right after the session ended waits out the window" || bad "(11) $OUT"
OUT="$(run list)"; case "$OUT" in *"ended: finished, The backstop check started no release"*) ok "(12) list shows how the last session ended" ;; *) bad "(12) $OUT" ;; esac
NEXT="$(field "$ONE" 'r["tries"]["nextAt"]')"; AT="$(field "$ONE" 'r["launch"]["at"]')"
python3 -c "import sys; d=float(sys.argv[1])-float(sys.argv[2]); sys.exit(0 if abs(d-900)<2 else 1)" "$NEXT" "$AT" \
  && ok "(13) the first wait is the backstop window (15 minutes)" || bad "(13) $NEXT - $AT"
LATER="$(python3 -c "import datetime,sys; print(datetime.datetime.fromtimestamp(float(sys.argv[1])+1, datetime.timezone.utc).isoformat())" "$NEXT")"
OUT="$(run tick --now "$LATER")"; sleep 0.3
[ "$(launches)" = 2 ] && [ "$(field "$ONE" 'r["tries"]["count"]')" = 2 ] \
  && python3 -c "import sys; d=float(sys.argv[1])-float(sys.argv[2]); sys.exit(0 if abs(d-1800)<2 else 1)" "$(field "$ONE" 'r["tries"]["nextAt"]')" "$(field "$ONE" 'r["launch"]["at"]')" \
  && ok "(14) past the window the same work gets one more session, and the next wait doubles" || bad "(14) $(launches) $OUT"
finish
printf '{"verdict": "HOLDS", "reason": "r", "mode": "shadow", "claim": {"kind": "release-train", "key": "acme/widgets@s:shadow"}}\n' > "$WORK/answer-one"
BEFORE="$(launches)"; OUT="$(run tick)"; sleep 0.3
[ "$(launches)" = "$BEFORE" ] && case "$OUT" in *"HOLDS in shadow mode: recorded, no session started"*) true ;; *) false ;; esac \
  && ok "(14b) shadow mode's HOLDS (a :shadow key) starts no session" || bad "(14b) $(launches) $OUT"
answer one HOLDS "acme/widgets@b"; OUT="$(run tick)"; sleep 0.3
[ "$(launches)" = 3 ] && [ "$(field "$ONE" 'r["tries"]["count"]')" = 1 ] && ok "(15) new waiting work (HOLDS, a new key) starts at once, counting afresh" || bad "(15) $(launches) $OUT"
finish
for n in $(seq 8); do answer one START "acme/widgets@c"; L="$(python3 -c "import time,datetime; print(datetime.datetime.fromtimestamp(time.time()+$n*20000, datetime.timezone.utc).isoformat())")"; run tick --now "$L" >/dev/null; sleep 0.3; finish; done
python3 -c "import sys; d=float(sys.argv[1])-float(sys.argv[2]); sys.exit(0 if abs(d-14400)<2 else 1)" "$(field "$ONE" 'r["tries"]["nextAt"]')" "$(field "$ONE" 'r["launch"]["at"]')" \
  && ok "(16) the wait stops doubling at 4 hours" || bad "(16) $(field "$ONE" 'r["tries"]')"
BEFORE="$(launches)"; L="$(python3 -c "import time,datetime; print(datetime.datetime.fromtimestamp(time.time()+400000, datetime.timezone.utc).isoformat())")"
OUT="$(run tick --now "$L")"
[ "$(launches)" = "$BEFORE" ] && [ "$(field "$ONE" 'r["tries"]["count"]')" = 6 ] && case "$OUT" in *"6 sessions started for this waiting work without releasing it"*) true ;; *) false ;; esac \
  && ok "(16b) after six sessions for the same waiting work it starts no more" || bad "(16b) $(launches) $OUT"
answer one START "acme/widgets@e"; run tick >/dev/null; sleep 0.3
LATE="$(python3 -c "import time,datetime; print(datetime.datetime.fromtimestamp(time.time()+3600, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.123Z'))")"
printf '%s' "$LATE" > "$WORK/ended-at"; finish
N1="$(launches)"; L="$(python3 -c "import time,datetime; print(datetime.datetime.fromtimestamp(time.time()+3600+300, datetime.timezone.utc).isoformat())")"
OUT="$(run tick --now "$L")"
[ "$(launches)" = "$N1" ] && case "$OUT" in *"waiting until"*) true ;; *) false ;; esac \
  && ok "(16c) the wait runs from when the last session ended, not when it started" || bad "(16c) $OUT"
rm -f "$WORK/ended-at"
far() { python3 -c "import time,datetime; print(datetime.datetime.fromtimestamp(time.time()+$1, datetime.timezone.utc).isoformat())"; }
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 1, "claim": {"kind": "release-train", "key": "acme/widgets@f"}}\n' > "$WORK/answer-one"
run tick >/dev/null; sleep 0.3; finish
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 2, "claim": {"kind": "release-train", "key": "acme/widgets@f"}}\n' > "$WORK/answer-one"
python3 - "$XDG_CACHE_HOME/devstride-plugin/backstop/schedule.json" "$ONE" <<'PY'
import json, sys
values = json.load(open(sys.argv[1])); values["repositories"][sys.argv[2]]["tries"]["count"] = 6
json.dump(values, open(sys.argv[1], "w"))
PY
BEFORE="$(launches)"; OUT="$(run tick --now "$(far 7200)")"; sleep 0.3
[ "$(launches)" = $((BEFORE + 1)) ] && [ "$(field "$ONE" 'r["tries"]["count"]')" = 1 ] \
  && ok "(16d) more work landing on the same waiting work starts the six again" || bad "(16d) $(launches) $OUT"
python3 -c "import time,datetime; print(datetime.datetime.fromtimestamp(time.time()+9000, datetime.timezone.utc).isoformat())" > "$WORK/ended-at"
finish; rm -f "$WORK/ended-at"  # it ran 30 minutes, past the wait it was launched with
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 3, "claim": {"kind": "release-train", "key": "acme/widgets@f"}}\n' > "$WORK/answer-one"
BEFORE="$(launches)"; OUT="$(run tick --now "$(far 9100)")"
[ "$(launches)" = "$BEFORE" ] && case "$OUT" in *"waiting until"*) true ;; *) false ;; esac \
  && ok "(16d2) a landing right after a long session ended starts no session before the wait from its end" || bad "(16d2) $(launches) $OUT"
printf '#!/bin/bash\necho "$PWD" >> "%s/launches"; echo "unattended: no-claude: the claude command is not on this PATH" >&2; exit 2\n' "$WORK" > "$WORK/refuse.sh"
chmod +x "$WORK/refuse.sh"
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 1, "claim": {"kind": "release-train", "key": "acme/widgets@g"}}\n' > "$WORK/answer-one"
PRIOR="$(launches)"; DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/refuse.sh" run tick >/dev/null
# the launcher runs in the background: wait for its line, not a fixed time (a loaded machine is slower)
for _ in $(seq 1 100); do [ "$(launches)" -gt "$PRIOR" ] && break; sleep 0.1; done; sleep 0.5
setcount() { python3 - "$XDG_CACHE_HOME/devstride-plugin/backstop/schedule.json" "$ONE" "$1" <<'PY'
import json, sys
values = json.load(open(sys.argv[1])); values["repositories"][sys.argv[2]]["tries"]["count"] = int(sys.argv[3])
json.dump(values, open(sys.argv[1], "w"))
PY
}
setcount 3  # two earlier sessions, then this refused launch
BEFORE="$(launches)"
DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/refuse.sh" run tick --now "$(far 60)" >/dev/null
C1="$(field "$ONE" 'r["tries"]["count"]')"
DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/refuse.sh" run tick --now "$(far 120)" >/dev/null
C2="$(field "$ONE" 'r["tries"]["count"]')"; LIST="$(run list)"
[ "$C1" = 2 ] && [ "$C2" = 2 ] && [ "$(launches)" = "$BEFORE" ] && case "$LIST" in *"started no session: unattended: no-claude"*) true ;; *) false ;; esac \
  && ok "(16e) a launcher that refused before Claude ran spends none of the six, exactly once, and list shows its line" || bad "(16e) $C1 $C2 $(launches)/$BEFORE $LIST"
OUT="$(DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/refuse.sh" run tick --now "$(far 100000)")"; sleep 0.5
[ "$(launches)" = $((BEFORE + 1)) ] && [ "$(field "$ONE" 'r["tries"]["count"]')" = 3 ] \
  && ok "(16e2) past its wait the refused work gets exactly one new launch" || bad "(16e2) $(launches) $OUT"
[ "$(field "$ONE" 'r["launch"]["waitMinutes"]')" = 120 ] \
  && ok "(16e3) a refusal still doubles the wait (third session after one refusal: 15 x 2^3 = 120 minutes)" || bad "(16e3) $(field "$ONE" 'r["launch"]')"
finish
export LAUNCHES="$WORK/launches"
cat > "$WORK/half-ended.sh" <<'SH'
#!/bin/bash
echo "$PWD" >> "$LAUNCHES"; echo '{"event": "ended", "outcome": "failed"}'
SH
cat > "$WORK/half-failed.sh" <<'SH'
#!/bin/bash
echo "$PWD" >> "$LAUNCHES"; echo "unattended: failed: cleanup broke" >&2; exit 1
SH
cat > "$WORK/vanish.sh" <<'SH'
#!/bin/bash
echo "$PWD" >> "$LAUNCHES"; echo '{"event": "started"}'
SH
chmod +x "$WORK/half-ended.sh" "$WORK/half-failed.sh" "$WORK/vanish.sh"
for KIND in ended failed; do
  printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 1, "claim": {"kind": "release-train", "key": "acme/widgets@%s"}}\n' "$KIND" > "$WORK/answer-one"
  DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/half-$KIND.sh" run tick --now "$(far 200000)" >/dev/null; sleep 0.5
  DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/half-$KIND.sh" run tick --now "$(far 200060)" >/dev/null
  [ "$(field "$ONE" 'r["tries"]["count"]')" = 1 ] \
    && ok "(16e-$KIND) a launch whose log holds '$KIND' (Claude may have run) stays counted" || bad "(16e-$KIND) $(field "$ONE" 'r["tries"]')"
done
python3 - "$ROOT/skills/run-workflow/scripts/unattended.py" "$S" <<'PY' && ok "(16e-codes) the backstop's refusal list is exactly the launcher's refusal codes" || bad "(16e-codes)"
import importlib.util, re, sys
codes = set(re.findall(r'Refusal\("([a-z-]+)"', open(sys.argv[1]).read()))
spec = importlib.util.spec_from_file_location("b", sys.argv[2]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
sys.exit(0 if codes and codes == set(m.REFUSALS) else 1)
PY
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 1, "claim": {"kind": "release-train", "key": "acme/widgets@i"}}\n' > "$WORK/answer-one"
DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/vanish.sh" run tick --now "$(far 210000)" >/dev/null; sleep 0.5
BEFORE="$(launches)"; OUT="$(run tick --now "$(far 213000)")"
[ "$(launches)" = "$BEFORE" ] && [ -n "$(field "$ONE" 'r["launch"].get("goneAt") or ""')" ] && case "$OUT" in *"waiting until"*) true ;; *) false ;; esac \
  && ok "(16i) a session gone with no word waits from the tick that found it gone" || bad "(16i) $(launches)/$BEFORE $OUT"
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 1, "claim": {"kind": "release-train", "key": "acme/widgets@j"}}\n' > "$WORK/answer-one"
DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/refuse.sh" run tick --now "$(far 220000)" >/dev/null; sleep 0.5
DEVSTRIDE_BACKSTOP_LAUNCHER="$WORK/refuse.sh" run tick --now "$(far 220060)" >/dev/null
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 2, "claim": {"kind": "release-train", "key": "acme/widgets@j"}}\n' > "$WORK/answer-one"
run tick --now "$(far 230000)" >/dev/null; sleep 0.3
[ "$(field "$ONE" 'r["launch"]["waitMinutes"]')" = 30 ] \
  && ok "(16j) a refusal still lengthens the wait after more work lands (15 x 2 = 30 minutes)" || bad "(16j) $(field "$ONE" 'r["launch"]') $(field "$ONE" 'r["tries"]')"
finish
run tick --now "$(far 240000)" >/dev/null; sleep 0.3
[ "$(field "$ONE" 'r["launch"]["waitMinutes"]')" = 30 ] && [ "$(field "$ONE" 'r["tries"]["count"]')" = 2 ] \
  && ok "(16k) once a session has run, refusals stop lengthening the wait (second session: 30 minutes)" || bad "(16k) $(field "$ONE" 'r["launch"]') $(field "$ONE" 'r["tries"]')"
finish
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 1, "claim": {"kind": "release-train", "key": "acme/widgets@h"}}\n' > "$WORK/answer-one"
run tick --now "$(far 300000)" >/dev/null; sleep 0.3; finish; setcount 3
run tick --now "$(far 301000)" >/dev/null; sleep 0.3
far 311800 > "$WORK/ended-at"; finish; rm -f "$WORK/ended-at"  # the fourth session ran three hours
printf '{"verdict": "START", "reason": "r", "mode": "live", "landings": 2, "claim": {"kind": "release-train", "key": "acme/widgets@h"}}\n' > "$WORK/answer-one"
BEFORE="$(launches)"; OUT="$(run tick --now "$(far 313000)")"
[ "$(launches)" = "$BEFORE" ] && case "$OUT" in *"waiting until"*) true ;; *) false ;; esac \
  && ok "(16d3) a session keeps the wait it was launched with after it ends, even when more work landed meanwhile" || bad "(16d3) $(launches) $OUT"
mkdir -p "$WORK/three"; git init -q "$WORK/three"; THREE="$(cd "$WORK/three" && pwd -P)"
run add "$WORK/three" >/dev/null; printf '{"verdict": "START", "reason": "r", "mode": "live", "claim": {"kind": "release-train", "key": "x@y"}}\n' > "$WORK/answer-three"
OUT="$(run tick --now "$(far 90000)")"; sleep 0.3
[ "$(field "$THREE" 'r["verdict"]')" = OFF ] && ! grep -qx "$THREE" "$WORK/launches" \
  && ok "(16f) a repository with no .claude/ds-config.json of its own is off: it never starts a session" || bad "(16f) $OUT"
finish; rm -rf "$WORK/three"; OUT="$(run remove "$WORK/three")"
[ "$OUT" = "BACKSTOP: removed $THREE" ] && ok "(16g) a folder that is gone can still be removed" || bad "(16g) $OUT"
OUT="$(python3 -c "import importlib.util,sys; s=importlib.util.spec_from_file_location('b', sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); print(m.window_minutes({'release': {'backstop': {'maxWaitMinutes': 15.0}}}), m.window_minutes({'release': {'backstop': {'maxWaitMinutes': True}}}))" "$S")"
[ "$OUT" = "15 120" ] && ok "(16h) a window written 15.0 is 15 minutes; a true/false is not a number" || bad "(16h) $OUT"

# --- one repository never stops another; the lock ------------------------------------------------
BEFORE="$(launches)"; rm -rf "$WORK/two/.git"; answer one START "acme/widgets@d"
OUT="$(run tick)"; sleep 0.3
[ "$(launches)" = $((BEFORE + 1)) ] && case "$OUT" in *"$TWO: no longer a repository's top folder"*) true ;; *) false ;; esac \
  && ok "(17) a repository that is gone is reported, and the others still run" || bad "(17) $OUT"
finish
python3 - "$XDG_CACHE_HOME/devstride-plugin/backstop/schedule.lock" "$S" <<'PY' && ok "(18) a tick while another holds the lock does nothing and says so" || bad "(18)"
import fcntl, os, subprocess, sys
fd = os.open(sys.argv[1], os.O_RDWR); fcntl.flock(fd, fcntl.LOCK_EX)
out = subprocess.run([sys.executable, sys.argv[2], "tick"], capture_output=True, text=True).stdout
sys.exit(0 if out.strip() == "BACKSTOP: another check is running" else 1)
PY
OUT="$(run remove "$WORK/one")"; [ "$OUT" = "BACKSTOP: removed $ONE" ] && ok "(19) remove" || bad "(19) $OUT"
OUT="$(run bogus)"; [ $? = 2 ] && ok "(20) an unknown command prints usage, exit 2" || bad "(20) $OUT"
exit $FAIL
