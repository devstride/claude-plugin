#!/bin/bash
# Deterministic tests for hooks/session-title.py — an unnamed session is named through Claude
# Code's own title: by the repository's session.titleCommand, else after the item it is on. Each case runs against a private cache and
# throwaway repositories; the stand-in "repository command" records its environment and stdin, and
# prints whatever title (and second line) the case asks for.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; HOOK="$ROOT/hooks/session-title.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT
export XDG_CACHE_HOME="$WORK/cache"
unset SESSION_TITLE SESSION_TITLE_OWNED CLAUDE_CODE_SESSION_ID SESSION_ITEM SESSION_ITEM_TITLE
RECORDS="$XDG_CACHE_HOME/devstride-plugin/session-title"
SAID="$WORK/said"; mkdir -p "$SAID"

# The repository's command: records what it was given, then prints $SAID/title and $SAID/second.
TC="$WORK/bin/tc.py"; mkdir -p "$WORK/bin"
cat > "$TC" <<'PY'
import json, os, sys
said = os.environ["TC_SAID"]
data = sys.stdin.buffer.read()
with open(os.path.join(said, "env.json"), "w") as f:
    json.dump({"sid": os.environ.get("CLAUDE_CODE_SESSION_ID"), "title": os.environ.get("SESSION_TITLE"),
               "owned": os.environ.get("SESSION_TITLE_OWNED"), "item": os.environ.get("SESSION_ITEM"),
               "itemTitle": os.environ.get("SESSION_ITEM_TITLE"), "cwd": os.getcwd(), "stdin": len(data),
               "head": data[:16].decode("utf-8", "replace")}, f)
sys.stderr.write("noise on stderr\n")
def read(name):
    try:
        return open(os.path.join(said, name)).read()
    except OSError:
        return ""
sys.stdout.write(read("title"))
if read("second"):
    sys.stdout.write("\n" + read("second"))
PY
export TC_SAID="$SAID"
say() { printf '%s' "$1" > "$SAID/title"; printf '%s' "${2:-}" > "$SAID/second"; rm -f "$SAID/env.json"; }
said() { python3 -c 'import json,sys; v = json.load(open(sys.argv[1])).get(sys.argv[2]); print("" if v is None else v)' "$SAID/env.json" "$1" 2>/dev/null; }

mkrepo() { # mkrepo NAME CONFIG-JSON
  local d="$WORK/$1"; mkdir -p "$d/.claude" "$d/sub/dir"; git -C "$d" init -q -b main 2>/dev/null
  printf '%s' "$2" > "$d/.claude/ds-config.json"
  git -C "$d" add -A; git -C "$d" -c user.email=t@t -c user.name=t commit -q -m init; printf '%s' "$d"
}
R="$(mkrepo repo "{\"session\":{\"titleCommand\":\"python3 '$TC'\"}}")"
PLAIN="$(mkrepo plain '{"session":{"nameCommand":"echo x"}}')"
BLANK="$(mkrepo blank '{"session":{"titleCommand":"  "}}')"

# fire EVENT SID CWD [EXTRA-JSON] — run the hook; its stdout lands in $OUT, its exit code in $RC
fire() {
  OUT="$(printf '{"hook_event_name":"%s","session_id":"%s","cwd":"%s"%s}' "$1" "$2" "$3" "${4:-}" \
    | python3 "$HOOK" hook)"; RC=$?
}
title_of() { printf '%s' "$OUT" | python3 -c 'import json,sys
d = json.loads(sys.stdin.read() or "null")
h = d["hookSpecificOutput"]
print(h["hookEventName"], h["sessionTitle"], sep="|")' 2>/dev/null; }

# (1) no titleCommand (absent or blank) and no item to name the session after (no kept item, a
#     branch and a prompt naming none) → no command runs, nothing printed, nothing written
say "never"
fire UserPromptSubmit s1 "$PLAIN" ',"prompt":"hi"'; A="$OUT$RC"
fire SessionStart s1 "$BLANK" ',"source":"startup"'; B="$OUT$RC"
fire UserPromptSubmit s1 "$WORK" ',"prompt":"hi"'; C="$OUT$RC"
if [ "$A" = 0 ] && [ "$B" = 0 ] && [ "$C" = 0 ] && [ ! -e "$SAID/env.json" ] && [ ! -e "$XDG_CACHE_HOME" ]; then
  ok "(1) no titleCommand, a blank one, or no repository, and no item to name the session after → no command runs, nothing is printed or written"
else bad "(1) a=$A b=$B c=$C ran=$([ -e "$SAID/env.json" ] && echo yes) cache=$(ls -R "$XDG_CACHE_HOME" 2>/dev/null)"; fi

# (2) an unnamed session → sessionTitle for UserPromptSubmit and SessionStart startup/resume/fork,
#     with the event's own name; clear and compact run nothing
say "Widget work"
fire UserPromptSubmit s2 "$R" ',"prompt":"build it"'; U="$(title_of)"
fire SessionStart s2b "$R" ',"source":"startup"'; S1="$(title_of)"
fire SessionStart s2c "$R" ',"source":"resume"'; S2="$(title_of)"
fire SessionStart s2d "$R" ',"source":"fork"'; S3="$(title_of)"
say "Widget work"; fire SessionStart s2e "$R" ',"source":"clear"'; X1="$OUT$RC"
fire SessionStart s2e "$R" ',"source":"compact"'; X2="$OUT$RC"
if [ "$U" = "UserPromptSubmit|Widget work" ] && [ "$S1" = "SessionStart|Widget work" ] && [ "$S2" = "SessionStart|Widget work" ] \
   && [ "$S3" = "SessionStart|Widget work" ] && [ "$X1" = 0 ] && [ "$X2" = 0 ] && [ ! -e "$SAID/env.json" ]; then
  ok "(2) unnamed → sessionTitle for UserPromptSubmit and SessionStart startup/resume/fork; clear/compact run nothing"
else bad "(2) u=$U s1=$S1 s2=$S2 s3=$S3 x1=$X1 x2=$X2"; fi

# (3) the environment: session id, the custom title, ownership; run from the config root even from a
#     subdirectory; the prompt on stdin; SessionStart sends an empty stdin; stderr and extra output dropped
say "Env check"
fire UserPromptSubmit s3 "$R/sub/dir" ',"prompt":"hello prompt"'; E1="$(said sid)|$(said title)|$(said owned)|$(said head)|$(said stdin)"
CWD3="$(said cwd)"
fire SessionStart s3 "$R/sub/dir" ',"source":"resume","session_title":"Env check"'; E2="$(said title)|$(said owned)|$(said stdin)|$OUT"
if [ "$E1" = "s3|||hello prompt|12" ] && [ "$CWD3" = "$(cd "$R" && pwd -P)" -o "$CWD3" = "$R" ] && [ "$E2" = "Env check|1|0|" ]; then
  ok "(3) CLAUDE_CODE_SESSION_ID, SESSION_TITLE, SESSION_TITLE_OWNED=1 for its own title; config root; prompt on stdin; SessionStart stdin empty"
else bad "(3) e1=$E1 cwd=$CWD3 e2=$E2"; fi

# (4) a custom title the hook did not set is never touched, and is not OWNED; a title equal to the
#     hook's own is replaced; the same title prints nothing
say "Auto name"
fire UserPromptSubmit s4 "$R" ',"prompt":"x","session_title":"Person name"'; P1="$OUT|$(said owned)"
fire UserPromptSubmit s4 "$R" ',"prompt":"x"'; P2="$(title_of)"
say "Auto name two"
fire UserPromptSubmit s4 "$R" ',"prompt":"x","session_title":"Auto name"'; P3="$(title_of)|$(said owned)"
fire UserPromptSubmit s4 "$R" ',"prompt":"x","session_title":"Auto name two"'; P4="$OUT$RC"
fire UserPromptSubmit s4 "$R" ',"prompt":"x","session_title":"Person renamed"'; P5="$OUT|$(said owned)"
if [ "$P1" = "|" ] && [ "$P2" = "UserPromptSubmit|Auto name" ] && [ "$P3" = "UserPromptSubmit|Auto name two|1" ] \
   && [ "$P4" = 0 ] && [ "$P5" = "|" ]; then
  ok "(4) a person's title is never replaced; the hook's own title is; the same title prints nothing"
else bad "(4) p1=$P1 p2=$P2 p3=$P3 p4=$P4 p5=$P5"; fi

# (5) `replace` applies over a person's title, and the title it set is then a person's (not OWNED)
say "Asked for" replace
fire UserPromptSubmit s5 "$R" ',"prompt":"x","session_title":"Person name"'; Q1="$(title_of)"
say "Auto again"
fire UserPromptSubmit s5 "$R" ',"prompt":"x","session_title":"Asked for"'; Q2="$OUT|$(said owned)"
say "Asked again" "  replace  "
fire UserPromptSubmit s5 "$R" ',"prompt":"x","session_title":"Asked for"'; Q3="$(title_of)"
say "Not asked" "replaced"
fire UserPromptSubmit s5 "$R" ',"prompt":"x","session_title":"Asked again"'; Q4="$OUT"
if [ "$Q1" = "UserPromptSubmit|Asked for" ] && [ "$Q2" = "|" ] && [ "$Q3" = "UserPromptSubmit|Asked again" ] && [ -z "$Q4" ]; then
  ok "(5) line 2 'replace' applies over a person's title and is never OWNED; any other second line is not replace"
else bad "(5) q1=$Q1 q2=$Q2 q3=$Q3 q4=$Q4"; fi

# (5b) a person's rename disowns the hook's title, even when they later name it back to the same
#      text; `replace` on the title the session already has makes it a person's without printing
say "Hook name"; fire UserPromptSubmit s5b "$R" ',"prompt":"x"'; V1="$(title_of)"
say "Other auto"; fire UserPromptSubmit s5b "$R" ',"prompt":"x","session_title":"Person B"'; V2="$OUT"
fire UserPromptSubmit s5b "$R" ',"prompt":"x","session_title":"Hook name"'; V3="$OUT|$(said owned)"
say "Pinned"; fire UserPromptSubmit s5c "$R" ',"prompt":"x"'; V4="$(title_of)"
say "Pinned" replace; fire UserPromptSubmit s5c "$R" ',"prompt":"x","session_title":"Pinned"'; V5="$OUT"
say "Auto later"; fire UserPromptSubmit s5c "$R" ',"prompt":"x","session_title":"Pinned"'; V6="$OUT|$(said owned)"
if [ "$V1" = "UserPromptSubmit|Hook name" ] && [ -z "$V2" ] && [ "$V3" = "|" ] && [ "$V4" = "UserPromptSubmit|Pinned" ] \
   && [ -z "$V5" ] && [ "$V6" = "|" ]; then
  ok "(5b) a rename seen at a prompt disowns the hook's title for good; 'replace' on the same title pins it as a person's"
else bad "(5b) v1=$V1 v2=$V2 v3=$V3 v4=$V4 v5=$V5 v6=$V6"; fi

# (6) cleaning: control characters and | become spaces, whitespace collapses, 64 characters at most;
#     a title that cleans to nothing, or empty output, prints nothing
say "$(printf 'a|b\tc   d')"; fire UserPromptSubmit s6 "$R" ',"prompt":"x"'; K1="$(title_of)"
LONG="$(python3 -c 'print("w" * 200, end="")')"; say "$LONG"; fire UserPromptSubmit s6b "$R" ',"prompt":"x"'; K2="$(title_of)"
say " | "; fire UserPromptSubmit s6c "$R" ',"prompt":"x"'; K3="$OUT$RC"
say ""; fire UserPromptSubmit s6d "$R" ',"prompt":"x"'; K4="$OUT$RC"
if [ "$K1" = "UserPromptSubmit|a b c d" ] && [ "$K2" = "UserPromptSubmit|$(python3 -c 'print("w" * 64, end="")')" ] \
   && [ "$K3" = 0 ] && [ "$K4" = 0 ]; then
  ok "(6) the title is cleaned (|, tab, runs of spaces) and cut to 64; an empty or blank title prints nothing"
else bad "(6) k1=$K1 k2=$K2 k3=$K3 k4=$K4"; fi

# (7) the prompt on stdin is capped at 8 KB, never inside a character
BIG="$(python3 -c 'print("é" * 9000, end="")')"
say "Big"; fire UserPromptSubmit s7 "$R" ",\"prompt\":\"$BIG\""; N="$(said stdin)"
if [ "$N" = 8192 ] && [ "$(title_of)" = "UserPromptSubmit|Big" ]; then
  ok "(7) an 18 KB prompt reaches the command as 8192 bytes of whole characters"
else bad "(7) stdin=$N out=$OUT"; fi

# (8) a failing command, a hanging one, or a command that ignores stdin and exits non-zero → no
#     output, exit 0, within the 3 s limit; the hung command's process group is killed
F1="$(mkrepo fail '{"session":{"titleCommand":"echo Some title; exit 3"}}')"
fire UserPromptSubmit s8 "$F1" ',"prompt":"x"'; H1="$OUT$RC"
F2="$(mkrepo hang "{\"session\":{\"titleCommand\":\"echo Late; echo \$\$ > '$WORK/hang.pid'; sleep 30\"}}")"
T0=$(date +%s); fire UserPromptSubmit s8 "$F2" ',"prompt":"x"'; T1=$(date +%s); H2="$OUT$RC"
HP="$(cat "$WORK/hang.pid" 2>/dev/null)"; sleep 0.3
if [ "$H1" = 0 ] && [ "$H2" = 0 ] && [ $((T1 - T0)) -le 5 ] && [ -n "$HP" ] && ! kill -0 "$HP" 2>/dev/null; then
  ok "(8) failing or hanging command → nothing printed, exit 0, within $((T1 - T0)) s; the hung command is killed"
else bad "(8) h1=$H1 h2=$H2 took=$((T1 - T0)) pid=$HP alive=$(kill -0 "$HP" 2>/dev/null && echo yes)"; kill "$HP" 2>/dev/null; fi

# (8b) a command that floods its output is stopped once past the limit, not read to the end
F3="$(mkrepo flood "{\"session\":{\"titleCommand\":\"echo \$\$ > '$WORK/flood.pid'; exec yes Flood\"}}")"
T0=$(date +%s); fire UserPromptSubmit s8b "$F3" ',"prompt":"x"'; T1=$(date +%s); H3="$OUT$RC"
FP="$(cat "$WORK/flood.pid" 2>/dev/null)"; sleep 0.3
if [ "$H3" = 0 ] && [ $((T1 - T0)) -le 2 ] && [ -n "$FP" ] && ! kill -0 "$FP" 2>/dev/null; then
  ok "(8b) a command flooding its output → nothing printed, stopped at once, killed"
else bad "(8b) h3=$H3 took=$((T1 - T0)) alive=$(kill -0 "$FP" 2>/dev/null && echo yes)"; kill "$FP" 2>/dev/null; fi

# (9) bad payloads (not JSON, no or unsafe session id, another event) → nothing, exit 0
say "Nope"
printf 'not json' | python3 "$HOOK" hook >"$WORK/o9" 2>&1; Z1="$?$(cat "$WORK/o9")"
fire UserPromptSubmit "../escape" "$R" ',"prompt":"x"'; Z2="$OUT$RC"
fire Stop s9 "$R"; Z3="$OUT$RC"
python3 "$HOOK" other </dev/null >"$WORK/o9" 2>&1; Z4="$?$(cat "$WORK/o9")"
if [ "$Z1" = 0 ] && [ "$Z2" = 0 ] && [ "$Z3" = 0 ] && [ "$Z4" = 0 ] && [ ! -e "$SAID/env.json" ]; then
  ok "(9) not JSON, an unsafe session id, another event, another mode → nothing runs, nothing printed"
else bad "(9) z1=$Z1 z2=$Z2 z3=$Z3 z4=$Z4"; fi

# (10) a record that cannot be written means no title is printed (it could never be told apart later)
chmod 500 "$RECORDS"
say "Unrecorded"; fire UserPromptSubmit s10 "$R" ',"prompt":"x"'; W1="$OUT$RC"
chmod 700 "$RECORDS"
if [ "$W1" = 0 ]; then ok "(10) an unwritable record → no title printed, exit 0"; else bad "(10) w1=$W1"; fi

# (11) records: owner-only under XDG_CACHE_HOME only; another session's record older than 7 days is
#      pruned at a new session's start, a fresh one, the session's own, one whose session still runs
#      the hook (its title unchanged) and a file the hook does not name are kept; the repository and
#      the plugin directory stay clean (no compiled files)
MODE="$(python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)), oct(stat.S_IMODE(os.stat(sys.argv[2]).st_mode)))' "$RECORDS" "$RECORDS/s2.json")"
printf '{"title":"old","own":true}' > "$RECORDS/gone.json"; touch -t 202001010000 "$RECORDS/gone.json"
printf '{"title":"old","own":true}' > "$RECORDS/s11.json"; touch -t 202001010000 "$RECORDS/s11.json"
printf 'keep' > "$RECORDS/notes.txt"; touch -t 202001010000 "$RECORDS/notes.txt"   # not a file the hook names
touch -t 202001010000 "$RECORDS/s4.json"; say "Auto name two"
fire UserPromptSubmit s4 "$R" ',"prompt":"x","session_title":"Auto name two"'
say "Fresh"; fire SessionStart s11 "$R" ',"source":"startup"'
if [ "$MODE" = "0o700 0o600" ] && [ ! -e "$RECORDS/gone.json" ] && [ -e "$RECORDS/s11.json" ] && [ -e "$RECORDS/s4.json" ] \
   && [ -e "$RECORDS/notes.txt" ] \
   && [ -z "$(git -C "$R" status --porcelain --untracked-files=all)" ] && [ ! -e "$ROOT/hooks/__pycache__" ] \
   && [ "$(title_of)" = "SessionStart|Fresh" ]; then
  ok "(11) records owner-only under XDG_CACHE_HOME; a stale record of another session pruned at start, one still in use and a file it does not name kept; repository and plugin clean"
else bad "(11) mode=$MODE gone=$([ -e "$RECORDS/gone.json" ] && echo kept) repo=$(git -C "$R" status --porcelain) out=$OUT"; fi

# (12) the hook is wired for UserPromptSubmit and for SessionStart startup|resume|fork, bounded and
#      guarded so a missing python3 fails open
WIRED="$(python3 - "$ROOT/hooks/hooks.json" <<'PY'
import json, sys
hooks = json.load(open(sys.argv[1]))["hooks"]
found = []
for event, groups in hooks.items():
    for group in groups:
        for h in group["hooks"]:
            if "hooks/session-title.py" in h["command"]:
                ok = h["command"].startswith('. "${CLAUDE_PLUGIN_ROOT}/hooks/python.sh" && "$DEVSTRIDE_PY" ') and h["command"].endswith("; exit 0") \
                    and h.get("timeout") == 5
                found.append("%s:%s:%s" % (event, group.get("matcher", "*"), ok))
print(" ".join(sorted(found)))
PY
)"
[ "$WIRED" = "SessionStart:startup|resume|fork:True UserPromptSubmit:*:True" ] \
  && ok "(12) hooks.json runs it on UserPromptSubmit and SessionStart startup|resume|fork, guarded and bounded" \
  || bad "(12) wired: $WIRED"

# (13) a rename asked for on the Agent Fleet, kept by the built-in reporter: applied with or without
#      a titleCommand, inside a repository or not, over any title; the command is not run meanwhile;
#      a link, a bad record or a bad time is ignored
asked() { # asked SID JSON — the reporter's kept request for SID, as session_rename.py writes it
  mkdir -p "$RECORDS"; chmod 700 "$RECORDS"; printf '%s' "$2" > "$RECORDS/$1.request.json"; chmod 600 "$RECORDS/$1.request.json"
}
OUTSIDE="$WORK/outside"; mkdir -p "$OUTSIDE"
asked r1 '{"name":"Asked  for","at":"2026-11-24T10:00:00.000Z"}'
fire UserPromptSubmit r1 "$PLAIN" ',"prompt":"x","session_title":"Mine"'; A="$(title_of)"
OWN="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["own"])' "$RECORDS/r1.json" 2>/dev/null)"
fire UserPromptSubmit r1 "$PLAIN" ',"prompt":"x","session_title":"Asked for"'; B="$OUT"
fire UserPromptSubmit r1 "$PLAIN" ',"prompt":"x","session_title":"Typed later"'; B2="$OUT"
asked r1 '{"name":"Asked again","at":"2026-11-24T11:00:00.000Z"}'
fire UserPromptSubmit r1 "$PLAIN" ',"prompt":"x","session_title":"Typed later"'; B3="$(title_of)"
asked r2 '{"name":"From the fleet","at":"t2"}'; say "Command title" replace
fire UserPromptSubmit r2 "$R" ',"prompt":"x"'; C="$(title_of)"; CRAN="$([ -e "$SAID/env.json" ] && echo ran || echo idle)"
say "Command title"; fire UserPromptSubmit r2 "$R" ',"prompt":"x","session_title":"From the fleet"'; C2="$OUT"; CRAN2="$([ -e "$SAID/env.json" ] && echo ran || echo idle)"
asked r8 '{"name":"Already so","at":"t8"}'; fire UserPromptSubmit r8 "$OUTSIDE" ',"prompt":"x","session_title":"Already so"'; J="$OUT"
JOWN="$(python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); print(r["own"], r["applied"])' "$RECORDS/r8.json" 2>/dev/null)"
asked r3 '{"name":"Nowhere","at":"t3"}'; fire SessionStart r3 "$OUTSIDE" ',"source":"resume"'; D="$(title_of)"
fire SessionStart r3 "$OUTSIDE" ',"source":"clear"'; E="$OUT"
ln -s "$RECORDS/r3.request.json" "$RECORDS/r4.request.json"; fire UserPromptSubmit r4 "$OUTSIDE" ',"prompt":"x"'; F="$OUT"
asked r5 '{"name":"No time"}'; fire UserPromptSubmit r5 "$OUTSIDE" ',"prompt":"x"'; G="$OUT"
asked r6 'not json'; fire UserPromptSubmit r6 "$OUTSIDE" ',"prompt":"x"'; H="$OUT"
asked r7 '{"name":"a|b\u0007c","at":"t7"}'; fire UserPromptSubmit r7 "$OUTSIDE" ',"prompt":"x"'; I="$(title_of)"
if [ "$A" = "UserPromptSubmit|Asked for" ] && [ "$OWN" = "False" ] && [ -z "$B" ] && [ -z "$B2" ] && [ "$B3" = "UserPromptSubmit|Asked again" ] \
   && [ "$C" = "UserPromptSubmit|From the fleet" ] && [ "$CRAN" = idle ] && [ -z "$C2" ] && [ "$CRAN2" = ran ] \
   && [ "$D" = "SessionStart|Nowhere" ] && [ -z "$E" ] && [ -z "$F" ] && [ -z "$G" ] && [ -z "$H" ] \
   && [ "$I" = "UserPromptSubmit|a b c" ] && [ -z "$J" ] && [ "$JOWN" = "False t8" ]; then
  ok "(13) a Fleet rename the reporter kept is applied once over a person's title, with no titleCommand, in a repository with one (whose command runs again after it) and outside any; never the hook's own, even when the title already matched; a /rename typed after it is kept, a newer request applies; a link, a record without a time and one that is not JSON ignored; the name cleaned"
else bad "(13) a=$A own=$OWN b=$B b2=$B2 b3=$B3 c=$C ran=$CRAN c2=$C2 ran2=$CRAN2 d=$D e=$E f=$F g=$G h=$H i=$I j=$J jown=$JOWN"; fi

# (14) the session's item (skills/build-item/scripts/session_item.py) reaches the command as SESSION_ITEM,
# with SESSION_ITEM_TITLE once the reporter read it; another session's item never does
SI="$ROOT/skills/build-item/scripts/session_item.py"
say ""
fire UserPromptSubmit s14 "$R" ',"prompt":"hi"'; A="$(said item)|$(said itemTitle)"
CLAUDE_CODE_SESSION_ID=s14 python3 "$SI" record "I20100 a purpose" >/dev/null
fire UserPromptSubmit s14 "$R" ',"prompt":"hi"'; B="$(said item)|$(said itemTitle)"
python3 - "$ROOT" <<'PY'
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills", "build-item", "scripts"))
import session_item
session_item.write("s14", "I20100", "Attachment storage", title_read=True)
PY
fire UserPromptSubmit s14 "$R" ',"prompt":"hi"'; C="$(said item)|$(said itemTitle)"
fire UserPromptSubmit s15 "$R" ',"prompt":"hi"'; D="$(said item)|$(said itemTitle)"
SESSION_ITEM=I9 SESSION_ITEM_TITLE=x fire UserPromptSubmit s15 "$R" ',"prompt":"hi"'; E="$(said item)|$(said itemTitle)"
if [ "$A" = "|" ] && [ "$B" = "I20100|" ] && [ "$C" = "I20100|Attachment storage" ] && [ "$D" = "|" ] && [ "$E" = "|" ]; then
  ok "(14) the command is given the session's own kept item as SESSION_ITEM, with SESSION_ITEM_TITLE once read; another session's item, or one inherited from the hook's own environment, never reaches it"
else bad "(14) a=$A b=$B c=$C d=$D e=$E"; fi

# ---- the built-in title: no titleCommand, the hook names the session after its item ----
AUTO="$(mkrepo auto '{"session":{}}')"
OFF="$(mkrepo off '{"session":{"autoTitle":false}}')"
AUTOB="$(mkrepo autob '{}')"; git -C "$AUTOB" checkout -q -b jane/03-14-26/I20101-attachment-storage
name_of() { title_of | cut -d'|' -f2-; }
keep() { # keep SID ITEM [TITLE] — the record the lease and claim steps and the reporter write
  python3 - "$ROOT" "$@" <<'PY'
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills", "build-item", "scripts"))
import session_item
session_item.write(sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else None, title_read=len(sys.argv) > 4)
PY
}
forget() { rm -f "$XDG_CACHE_HOME/devstride-plugin/session-item/$1.json"; }

# (15) the item kept for the session names it: the number alone, then with its title once known
keep b15 I20100
fire UserPromptSubmit b15 "$AUTO" ',"prompt":"hi"'; A="$(title_of)"
keep b15 I20100 "[3.1] Attachment storage for large uploads, with resumable chunks"
fire UserPromptSubmit b15 "$AUTO" ',"prompt":"hi","session_title":"I20100"'; B="$(name_of)"
keep b15r I20100 "Storage:"
fire SessionStart b15r "$AUTO" ',"source":"resume"'; C="$(title_of)"
keep b15s I20100 "A-title-of-one-word-far-too-long-to-fit-in-the-room-there-is"
fire SessionStart b15s "$AUTO/sub/dir" ',"source":"startup"'; D="$(name_of)"
if [ "$A" = "UserPromptSubmit|I20100" ] && [ "$B" = "I20100 Attachment storage for large" ] && [ "$C" = "SessionStart|I20100 Storage" ] \
  && [ "$D" = "I20100" ]; then
  ok "(15) no titleCommand → the session's kept item names it: the number alone, then number and title, numbering dropped, whole words within 40 characters, no trailing punctuation; at a prompt, a resume and a start below the config root"
else bad "(15) a=$A b=$B c=$C d=$D"; fi

# (16) with no kept item, the item the checkout's branch names
fire UserPromptSubmit b16 "$AUTOB" ',"prompt":"hi"'; A="$(name_of)"
fire UserPromptSubmit b16m "$AUTO" ',"prompt":"hi"'; B="$OUT$RC"
if [ "$A" = "I20101" ] && [ "$B" = 0 ]; then ok "(16) no kept item → the item the branch names; a branch naming none gives nothing"
else bad "(16) a=$A b=$B"; fi

# (17) with neither, the ONE item a prompt names; several, none, or a number inside a word name nothing
fire UserPromptSubmit b17 "$AUTO" ',"prompt":"please look at I20102 today"'; A="$(name_of)"
fire UserPromptSubmit b17b "$AUTO" ',"prompt":"compare I20102 with I20103"'; B="$OUT$RC"
fire UserPromptSubmit b17c "$AUTO" ',"prompt":"ELI5 this for me, about XI20102x"'; C="$OUT$RC"
fire SessionStart b17d "$AUTO" ',"source":"startup"'; D="$OUT$RC"
if [ "$A" = "I20102" ] && [ "$B" = 0 ] && [ "$C" = 0 ] && [ "$D" = 0 ]; then
  ok "(17) no kept item and no branch item → the one item the prompt names; several, none, or a number inside another word name nothing"
else bad "(17) a=$A b=$B c=$C d=$D"; fi

# (18) a person's name is never replaced, and nothing is worked out or recorded for it; the hook's
#      own title follows the session to another item, until a person renames the session
keep b18p I20100 "Attachment storage"
fire UserPromptSubmit b18p "$AUTO" ',"prompt":"I20103","session_title":"My own name"'; A="$OUT$RC"
[ -e "$RECORDS/b18p.json" ] && A="$A recorded"
keep b18 I20100 "Attachment storage"
fire UserPromptSubmit b18 "$AUTO" ',"prompt":"hi"'; B="$(name_of)"
keep b18 I20104 "Another item"
fire UserPromptSubmit b18 "$AUTO" ',"prompt":"hi","session_title":"I20100 Attachment storage"'; C="$(name_of)"
fire UserPromptSubmit b18 "$AUTO" ',"prompt":"hi","session_title":"Renamed by a person"'; D="$OUT$RC"
fire UserPromptSubmit b18 "$AUTO" ',"prompt":"hi","session_title":"I20104 Another item"'; E="$OUT$RC"
keep b18 I20110 "A third item"
fire UserPromptSubmit b18 "$AUTO" ',"prompt":"hi","session_title":"I20104 Another item"'; F="$OUT$RC"
if [ "$A" = 0 ] && [ "$B" = "I20100 Attachment storage" ] && [ "$C" = "I20104 Another item" ] && [ "$D" = 0 ] && [ "$E" = 0 ] && [ "$F" = 0 ]; then
  ok "(18) a name a person gave is never replaced and nothing is recorded for it; the hook's own title moves with the session's item; once a person renamed the session, never again, even named back"
else bad "(18) a=$A b=$B c=$C d=$D e=$E f=$F"; fi

# (19) a repository's own titleCommand still decides: the built-in title is never worked out beside it
keep b19 I20100 "Attachment storage"
say "From the command"; fire UserPromptSubmit b19 "$R" ',"prompt":"I20103"'; A="$(name_of)|$(said item)"
say ""; fire UserPromptSubmit b19b "$R" ',"prompt":"I20103"'; B="$OUT$RC|$([ -e "$SAID/env.json" ] && echo ran)"
if [ "$A" = "From the command|I20100" ] && [ "$B" = "0|ran" ]; then
  ok "(19) with a titleCommand the command's title is used, and a command that prints none leaves the session unnamed: no built-in title beside it"
else bad "(19) a=$A b=$B"; fi

# (20) session.autoTitle false → the hook names nothing on its own and writes nothing
keep b20 I20100 "Attachment storage"
fire UserPromptSubmit b20 "$OFF" ',"prompt":"I20103"'; A="$OUT$RC"
fire SessionStart b20 "$OFF" ',"source":"startup"'; B="$OUT$RC"
if [ "$A" = 0 ] && [ "$B" = 0 ] && [ ! -e "$RECORDS/b20.json" ]; then
  ok "(20) session.autoTitle false and no titleCommand → nothing printed, nothing recorded"
else bad "(20) a=$A b=$B rec=$(ls "$RECORDS" 2>/dev/null | grep b20)"; fi

# (21) outside a repository that has the config, nothing: a kept item and a prompt naming one change nothing
keep b21 I20100 "Attachment storage"
fire UserPromptSubmit b21 "$WORK" ',"prompt":"I20103"'; A="$OUT$RC"
if [ "$A" = 0 ] && [ ! -e "$RECORDS/b21.json" ]; then ok "(21) no config at or above the session's directory → nothing printed, nothing recorded"
else bad "(21) a=$A"; fi

# (22) a branch whose item ANOTHER session keeps does not name this one; the prompt still can; once
#      that session's record is gone, the branch names it
keep b22a I20101
fire UserPromptSubmit b22b "$AUTOB" ',"prompt":"hi"'; A="$OUT$RC"
fire UserPromptSubmit b22c "$AUTOB" ',"prompt":"now I20103"'; B="$(name_of)"
fire UserPromptSubmit b22a "$AUTOB" ',"prompt":"hi"'; C="$(name_of)"
forget b22a
fire UserPromptSubmit b22b "$AUTOB" ',"prompt":"hi"'; D="$(name_of)"
if [ "$A" = 0 ] && [ "$B" = "I20103" ] && [ "$C" = "I20101" ] && [ "$D" = "I20101" ]; then
  ok "(22) a second session in a checkout is not named after the item another session keeps for that branch; its prompt still names it; the keeping session is named by its own kept item, and once that record is gone the branch names anyone"
else bad "(22) a=$A b=$B c=$C d=$D"; fi

# (23) one reading of a branch name, shared with the session's live status
R23="$(python3 - "$ROOT" <<'PY'
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills", "build-item", "scripts"))
import session_item as s
print("|".join(s.branch_item(b) for b in ("jane/03-14-26/I20100-attachment-storage", "I20100", "fix/ELI5-wording", "main", "x_I20102.y")), s.branch_item(None), sep="|")
PY
)"
# the hook reads a branch as a branch, not as free text: `+I20101` is no segment, though a prompt saying it names the item
PLUS="$(mkrepo plus '{}')"; git -C "$PLUS" checkout -q -b feature/change+I20101
fire UserPromptSubmit b23 "$PLUS" ',"prompt":"hi"'; P23="$OUT$RC"
fire UserPromptSubmit b23p "$AUTO" ',"prompt":"feature/change+I20101"'; Q23="$(name_of)"
if [ "$R23" = "I20100|I20100|||I20102|" ] && [ "$P23" = 0 ] && [ "$Q23" = "I20101" ] \
  && grep -q 'return session_item.branch_item(branch or "")' "$ROOT/hooks/presence.py" \
  && grep -q 'session_item.branch_item(branch or "")' "$ROOT/skills/build-item/scripts/machine_budget.py" \
  && ! grep -q 'I\[0-9\]+' "$ROOT/hooks/presence.py" "$HOOK" "$ROOT/skills/build-item/scripts/machine_budget.py"; then
  ok "(23) a branch names an item only as one whole segment, never inside a word, and the hook reads a branch that way (a prompt with the same text does name it); the live status and the machine budget read it through the same function, with no second pattern"
else bad "(23) $R23 plus=$P23 prompt=$Q23"; fi

# (24) an item's title cannot carry control characters or direction overrides into the session's name
keep b24 I20100 "$(printf 'Safe \342\200\256name\302\233 here')"
fire UserPromptSubmit b24 "$AUTO" ',"prompt":"hi"'; A="$(name_of)"
if [ "$A" = "I20100 Safe name here" ]; then ok "(24) a right-to-left override and a C1 control character in an item's title are dropped from the name"
else bad "(24) a=$A raw=$OUT"; fi

# (25) the order of sources: the kept item over the branch's, the branch's over the prompt's
keep b25 I20100
fire UserPromptSubmit b25 "$AUTOB" ',"prompt":"look at I20102"'; A="$(name_of)"
forget b25
fire UserPromptSubmit b25 "$AUTOB" ',"prompt":"look at I20102","session_title":"I20100"'; B="$(name_of)"
if [ "$A" = "I20100" ] && [ "$B" = "I20101" ]; then ok "(25) with a kept item, a branch item and a prompt item all different, the kept one names the session; without it the branch's does, never the prompt's"
else bad "(25) a=$A b=$B"; fi

# (26) a prompt's item needs a boundary on BOTH sides, and the same item named twice is one item
fire UserPromptSubmit b26 "$AUTO" ',"prompt":"see I20102x, xI20102 and 3I20102"'; A="$OUT$RC"
fire UserPromptSubmit b26b "$AUTO" ',"prompt":"I20102 again: I20102."'; B="$(name_of)"
if [ "$A" = 0 ] && [ "$B" = "I20102" ]; then ok "(26) an item number with a letter or digit on either side names nothing; one item named twice names it"
else bad "(26) a=$A b=$B"; fi

# (27) the 40-character limit exactly: a title that fits to the last character is kept whole, one
#      character more drops the last word; several numbering prefixes go; every trailing mark goes
keep b27 I20100 "aaaaaaaaaa bbbbbbbbbb ccccccccccc"
fire UserPromptSubmit b27 "$AUTO" ',"prompt":"hi"'; A="$(name_of)"
keep b27b I20100 "aaaaaaaaaa bbbbbbbbbb cccccccccccc"
fire UserPromptSubmit b27b "$AUTO" ',"prompt":"hi"'; B="$(name_of)"
keep b27c I20100 "[R17] [49.7] Wrap up, then ship."
fire UserPromptSubmit b27c "$AUTO" ',"prompt":"hi"'; C="$(name_of)"
keep b27d I20100 "$(printf 'Scope, \342\200\223 \342\200\224 -')"
fire UserPromptSubmit b27d "$AUTO" ',"prompt":"hi"'; D="$(name_of)"
if [ "$A" = "I20100 aaaaaaaaaa bbbbbbbbbb ccccccccccc" ] && [ "${#A}" = 40 ] && [ "$B" = "I20100 aaaaaaaaaa bbbbbbbbbb" ] \
  && [ "$C" = "I20100 Wrap up, then ship" ] && [ "$D" = "I20100 Scope" ]; then
  ok "(27) a 40-character name is kept whole and a 41st character drops the last word; every leading numbering prefix is dropped; a trailing period, comma, hyphen, en dash or em dash is dropped, an inner comma kept"
else bad "(27) a=$A (${#A}) b=$B c=$C d=$D"; fi

# (28) a config that is there but cannot be read (not JSON) leaves the name alone: it may hold the
#      switch, or a command
BROKEN="$(mkrepo broken '<<<<<<< HEAD {"session":{"autoTitle":false}}')"
keep b28 I20100 "Attachment storage"
fire UserPromptSubmit b28 "$BROKEN" ',"prompt":"I20103"'; A="$OUT$RC"
if [ "$A" = 0 ] && [ ! -e "$RECORDS/b28.json" ]; then ok "(28) a config that cannot be read → nothing printed, nothing recorded"
else bad "(28) a=$A"; fi

# (29) another session's kept record older than 7 days no longer holds the item: the branch names the session
keep b29a I20101
touch -t 202001010000 "$XDG_CACHE_HOME/devstride-plugin/session-item/b29a.json"
fire UserPromptSubmit b29b "$AUTOB" ',"prompt":"hi"'; A="$(name_of)"
if [ "$A" = "I20101" ]; then ok "(29) a kept record untouched for more than 7 days holds nothing: the branch's item names a later session"
else bad "(29) a=$A"; fi

exit $FAIL
