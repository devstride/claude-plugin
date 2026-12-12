#!/bin/bash
# Deterministic tests for enrolling this computer (skills/machine/scripts/machine.py, started by
# hooks/presence.py from the typed /devstride:machine line), the machine's own files
# (skills/build-item/scripts/reporter_credential.py) and the organization rule and API client
# (skills/build-item/scripts/devstride_connection.py). A fake DevStride server on 127.0.0.1 stands in
# (scripts/tests/fixtures/clearance/fake-devstride.py) and answers the machine routes as the real one
# does. A maintainer's real configuration, cache and key are never read: everything lives under a
# throwaway HOME, and no browser is opened (the tests-only address is set).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; HOOK="$ROOT/hooks/presence.py"; MACHINE="$ROOT/skills/machine/scripts/machine.py"
RP="$ROOT/hooks/presence-report.py"; FX="$ROOT/scripts/tests/fixtures/clearance"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"
cleanup() {
  for p in $(cat "$WORK/pids" 2>/dev/null); do kill "$p" 2>/dev/null; done
  pkill -f "$MACHINE enroll --wait" 2>/dev/null; pkill -f "$HOOK keeper" 2>/dev/null
  pkill -f "$MACHINE supervisor install" 2>/dev/null
  chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"
}
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1 DEVSTRIDE_MACHINE_NAME=test-box DEVSTRIDE_ENROLL_POLL=0.1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1; printf '[user]\n\tname = t\n\temail = t@t\n' > "$GIT_CONFIG_GLOBAL"
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$WORK/dir" "$WORK/bin"
# A supervisor install the hook starts (test 18) must never load or unload a real service: stand-ins for the
# service managers come first on PATH and only write down how they were called.
for c in launchctl systemctl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s"\nexit 0\n' "$c" "$WORK/service-calls.log" > "$WORK/bin/$c"; chmod 755 "$WORK/bin/$c"
done
export PATH="$WORK/bin:$PATH"
# Only with the stand-ins in place may an approved test enrollment set up its supervisor, and it waits
# for the (never written) status file a moment, not 15 seconds.
export DEVSTRIDE_TEST_SERVICE_MANAGERS=1 DEVSTRIDE_SUPERVISOR_INSTALL_WAIT=0.3
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL DEVSTRIDE_PRESENCE \
      DEVSTRIDE_SESSION CLAUDE_PID CLAUDE_CODE_SESSION_ID CLAUDE_CODE_ENTRYPOINT DEVSTRIDE_UNATTENDED \
      DEVSTRIDE_SUPERVISED_ORG_ID DEVSTRIDE_PLUGIN_TEST_APP_URL
for v in $(env | sed -n 's/^\(PRESENCE_[A-Z_]*\)=.*/\1/p'); do unset "$v"; done
CONF="$XDG_CONFIG_HOME/devstride-plugin"; CACHE="$XDG_CACHE_HOME/devstride-plugin"
ALL="$WORK/all-output.log"; : > "$ALL"
cd "$WORK/dir" || exit 1

DS="$WORK/ds"; mkdir -p "$DS"
python3 "$FX/fake-devstride.py" "$DS" >/dev/null 2>&1 & echo "$!" >> "$WORK/pids"; disown
n=0; until [ -s "$DS/port" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done
URL="http://127.0.0.1:$(cat "$DS/port")"; export DEVSTRIDE_PLUGIN_TEST_URL="$URL"
OWNER="$(sleep 600 >/dev/null 2>&1 & echo "$!")"; echo "$OWNER" >> "$WORK/pids"   # a stand-in Claude Code process
export CLAUDE_PID="$OWNER"

fire() { # fire EVENT SESSION [EXTRA-JSON] — the hook as Claude Code runs it; prints its stdout
  python3 -c 'import json,sys; p={"hook_event_name":sys.argv[1],"session_id":sys.argv[2],"cwd":sys.argv[3]}; p.update(json.loads(sys.argv[4] or "{}")); print(json.dumps(p))' \
    "$1" "$2" "$WORK/dir" "${3:-}" | python3 "$HOOK" hook 2>&1 | tee -a "$ALL"
}
typed() { fire UserPromptSubmit "$1" "$(python3 -c 'import json,sys; print(json.dumps({"prompt": sys.argv[1]}))' "$2")"; }
field() { python3 -c 'import json,sys; d=json.loads(sys.stdin.read() or "{}"); print(d.get("systemMessage","") if sys.argv[1]=="system" else (d.get("hookSpecificOutput") or {}).get("additionalContext",""))' "$1"; }
pending() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$CONF/enroll.pending.json" "$1" 2>/dev/null; }
mode() { python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.lstat(sys.argv[1]).st_mode)))' "$1" 2>/dev/null; }
until_gone() { local i=0; while [ -e "$1" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done; [ ! -e "$1" ]; }
until_there() { local i=0; while [ ! -e "$1" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done; [ -e "$1" ]; }
status() { OUT="$(python3 "$MACHINE" status "$@" 2>&1)"; RC=$?; printf '%s\n' "$OUT" >> "$ALL"; }
approve() { # approve FINGERPRINT UID [ORG SLUG USER] — the person approves in the browser
  python3 - "$DS/approved.json" "$@" <<'PY'
import json, sys
path, fp, uid = sys.argv[1:4]
org, slug, user = sys.argv[4:7] if len(sys.argv) >= 7 else ("org-acme", "acme", "alice")
json.dump({"fingerprint": fp, "machineUid": uid, "organizationId": org, "organizationSlug": slug, "organizationName": "Acme",
           "username": user, "machineName": "test-box", "ownerHasOtherOrganizations": False}, open(path, "w"))
PY
}
waiter() { pgrep -f "$MACHINE enroll --wait" | head -1; }
nokeepers() { pkill -f "$HOOK keeper" 2>/dev/null; true; }   # a session the hook put on the Fleet keeps a keeper; not needed here

# (1) the typed line, in a session a person is at: the hook starts the enrollment itself and says one line
OUT="$(typed s1 '/devstride:machine enroll')"
SYS="$(printf '%s' "$OUT" | field system)"; CTX="$(printf '%s' "$OUT" | field context)"
SECRET="$(pending secret)"; UID_="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["machineUid"])' "$CONF/machine.json" 2>/dev/null)"
FP="$(printf '%s' "$SECRET" | shasum -a 256 | cut -c1-64)"; CODE="$(printf '%s' "$FP" | cut -c1-6 | tr a-f A-F)"
LINK="$URL/oauth/enroll-machine?fingerprint=$FP&uid=$UID_&name=test-box&platform="
case "$SYS" in *"$LINK"*"approve it in your browser within 10 minutes"*"Check code $CODE"*) L=1 ;; *) L=0 ;; esac
if [ "$L" = 1 ] && [ "${#SECRET}" = 64 ] && [ "${#UID_}" -ge 16 ] && [ "$(printf '%s' "$OUT" | grep -c .)" = 1 ] \
   && case "$CTX" in *"already started enrolling this machine"*"$LINK"*"Check code $CODE"*"repeat that link and that check code in full"*"never say it has opened"*) true ;; *) false ;; esac \
   && [ "$(mode "$CONF/enroll.pending.json")" = 0o600 ] && [ "$(mode "$CONF/machine.json")" = 0o600 ] && [ "$(mode "$CONF")" = 0o700 ]; then
  ok "(1) typed enroll: one JSON line with the link (fingerprint, uid, name, platform, version), the check code and the 10 minutes; files owner-only"
else bad "(1) out=$OUT secret-length=${#SECRET} uid=$UID_ pending=$(mode "$CONF/enroll.pending.json") folder=$(mode "$CONF")"; fi

# (2) the secret goes nowhere but the pending file and the collect route: not the hook's words, not the
#     waiting process's command line or environment
WPID=""; i=0; while [ -z "$WPID" ] && [ $i -lt 50 ]; do WPID="$(waiter)"; sleep 0.1; i=$((i + 1)); done
ARGS="$(ps -o command= -p "$WPID" 2>/dev/null)"; ENVS="$(ps eww -o command= -p "$WPID" 2>/dev/null)"
i=0; while ! grep -q pending "$DS/enroll.jsonl" 2>/dev/null && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
if [ -n "$WPID" ] && [ -n "$SECRET" ] && case "$ARGS" in *"enroll --wait") true ;; *) false ;; esac \
   && ! printf '%s%s%s' "$OUT" "$ARGS" "$ENVS" | grep -q "$SECRET" && grep -q '"status": "pending"' "$DS/enroll.jsonl" \
   && ! grep -q "$SECRET" "$DS/enroll.jsonl" "$DS/machine-calls.log"; then
  ok "(2) the waiting process runs detached, asks the collect route (pending), and the secret is in no output, argument or environment"
else bad "(2) waiter=$WPID args=$ARGS enroll=$(cat "$DS/enroll.jsonl" 2>&1 | head -3)"; fi

# (3) status while it waits: no network, the link and code and minutes left, never the secret or a key
status
if [ "$RC" = 0 ] && printf '%s\n' "$OUT" | grep -qx 'MACHINE: test-box' && printf '%s\n' "$OUT" | grep -qx 'NOT ENROLLED' \
   && printf '%s\n' "$OUT" | grep -q "^WAITING: $URL/oauth/enroll-machine?.* (code $CODE, 10 minute(s) left)$" \
   && ! printf '%s' "$OUT" | grep -q "$SECRET"; then
  ok "(3) status while waiting: MACHINE, NOT ENROLLED and WAITING with the link, code and minutes left; no secret"
else bad "(3) rc=$RC out=$OUT"; fi

# (4) the person approves: the waiting process keeps the credential (owner-only, its secret the machine's own),
#     ends the pending file, and the next hook event shows the person the line, once
mkdir -p "$CONF/machines"; chmod 700 "$CONF/machines"
python3 -c 'import os,sys; fd=os.open(sys.argv[1], os.O_WRONLY|os.O_CREAT|os.O_TRUNC, 0o600); os.write(fd, b"{\"first\": 1, \"last\": 1}"); os.close(fd)' "$CONF/machines/org-acme.json.refusing"
approve "$FP" "$UID_"
until_gone "$CONF/enroll.pending.json"
CRED="$CONF/machines/org-acme.json"
GOT="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["secret"]==sys.argv[2], d["apiKey"], d["organizationSlug"], d["username"], d["machineId"], d["ownerHasOtherOrganizations"])' "$CRED" "$SECRET" 2>&1)"
until_there "$CACHE/machine-notice.json"  # left after the supervisor's install the approval also runs
O4="$(fire SessionStart s4)"; N1="$(printf '%s' "$O4" | field system)"; C1="$(printf '%s' "$O4" | field context)"
N2="$(fire SessionStart s4b | field system)"
if [ "$GOT" = "True mk-${FP:0:12} acme alice machine-${FP:0:8} False" ] && [ "$(mode "$CRED")" = 0o600 ] \
   && [ "$(mode "$CONF/machines")" = 0o700 ] && case "$N1" in "DevStride: this machine is now enrolled in Acme (acme) as test-box, for alice. Remove it any time on Agents → Fleet, or with /devstride:machine unenroll. DevStride: the supervisor is installed"*) true ;; *) false ;; esac \
   && [ "$C1" = "The DevStride plugin's hook just showed the person this line about an attempt to change this machine's enrollment or supervisor that had already ended, before anything the hook started now; it replaces whatever was said earlier about that attempt: $N1" ] && [ -z "$N2" ] && [ -z "$(waiter)" ] && [ ! -e "$CRED.refusing" ]; then
  ok "(4) approved: the credential is kept owner-only with the machine's own secret (an older key's refusals forgotten); the next start says so once, to the person and to Claude; the waiting process ended"
else bad "(4) got=$GOT cred=$(mode "$CRED") n1=$N1 c1=$C1 n2=$N2 waiter=$(waiter)"; fi

nokeepers
# (5) status after: ENROLLED with the owner, and --check asks the machine's own record with its own key
status
status --check; CHECK="$OUT"
if printf '%s\n' "$CHECK" | grep -qx 'ENROLLED: acme (owner alice)' && printf '%s\n' "$CHECK" | grep -qx 'CHECK: acme: DevStride knows this machine (test-box)' \
   && grep -q "\"GET\", \"path\": \"/v1/organizations/org-acme/agent-machines/self\", \"key\": \"mk-${FP:0:12}\"" "$DS/machine-calls.log" \
   && [ "$(python3 -c 'import json,sys,time; print(int(time.time()-json.load(open(sys.argv[1]))["checkedAt"]) < 60)' "$CRED")" = True ]; then
  ok "(5) status: ENROLLED: acme (owner alice); --check reads GET …/self with the machine's key and refreshes what it stored"
else bad "(5) out=$CHECK calls=$(cat "$DS/machine-calls.log")"; fi

# (5b) the owner changed their username: the next --check keeps the new one, so their sessions still match
python3 - "$DS/machine-keys.json" <<'PY'
import json, sys
keys = json.load(open(sys.argv[1]))
for value in keys.values():
    if value.get("username") == "alice":
        value["username"] = "alice.new"
json.dump(keys, open(sys.argv[1], "w"))
PY
status --check; RENAMED="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["username"])' "$CRED")"
python3 - "$DS/machine-keys.json" <<'PY'
import json, sys
keys = json.load(open(sys.argv[1]))
for value in keys.values():
    if value.get("username") == "alice.new":
        value["username"] = "alice"
json.dump(keys, open(sys.argv[1], "w"))
PY
status --check; BACK="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["username"])' "$CRED")"
if [ "$RENAMED" = alice.new ] && [ "$BACK" = alice ]; then ok "(5b) a changed username is kept at the next check, so the owner's sessions still match"
else bad "(5b) renamed=$RENAMED back=$BACK"; fi

# (6) a session reports with the machine's credential: machineUid and machineId ride along, under its own key
PR_ENV="PRESENCE_EVENT=start PRESENCE_STATE=starting PRESENCE_SESSION_ID=s6 PRESENCE_MACHINE=test-box"
env $PR_ENV python3 "$RP" >>"$ALL" 2>&1; RC=$?
LAST="$(tail -1 "$DS/presence.jsonl" 2>/dev/null)"
if [ "$RC" = 0 ] && printf '%s' "$LAST" | python3 -c 'import json,sys,hashlib; r=json.load(sys.stdin); assert r["machineUid"]==sys.argv[1] and r["machineId"]==sys.argv[2] and r["_keyDigest"]==hashlib.sha256(sys.argv[3].encode()).hexdigest(), r' "$UID_" "machine-${FP:0:8}" "mk-${FP:0:12}" 2>>"$ALL"; then
  ok "(6) the built-in reporter sends with the machine's own key, carrying machineUid and machineId"
else bad "(6) rc=$RC last=$LAST"; fi
CHECKOUT="$(python3 "$RP" check 2>&1 | head -1)"; IDENT="$(python3 "$RP" identity 2>&1)"
if [ "$CHECKOUT" = "AGENT CONNECTION: READY (enrolled machine, acme, owner alice)" ] && [ "$IDENT" = "KEY USER: alice" ]; then
  ok "(6b) check and identity name the enrolled machine's organization and owner, with no network"
else bad "(6b) check=$CHECKOUT identity=$IDENT"; fi

nokeepers
# (7) a mention in a sentence, a longer word, or a session nobody is at starts nothing
OUT_A="$(typed s7 'please run /devstride:machine enroll for me')$(typed s7 '/devstride:machine enrollment')"
OUT_B="$(DEVSTRIDE_UNATTENDED=1 typed s7b '/devstride:machine enroll')"
OUT_C="$(typed s7c '/devstride:machine enroll --help')$(typed s7c '/devstride:machine enroll-help')"
if ! printf '%s' "$OUT_A" | grep -q 'enroll this machine' && [ ! -e "$CONF/enroll.pending.json" ] \
   && [ "$(printf '%s' "$OUT_C" | grep -o 'DevStride: type /devstride:machine enroll on its own.' | wc -l | tr -d ' ')" = 2 ] \
   && [ "$(printf '%s' "$OUT_B" | field system)" = "DevStride: /devstride:machine needs a person at this session to approve it in a browser, and this session runs with nobody at it, so nothing was started." ] \
   && [ -z "$(waiter)" ]; then
  ok "(7) only the whole typed line starts it (anything after enroll is refused with a usage line), and in a session nobody is at nothing starts and the session is told so"
else bad "(7) a=$OUT_A b=$OUT_B c=$OUT_C pending=$(ls "$CONF")"; fi

nokeepers
# (8) an enrollment that expires, and one approved for another computer, leave no credential
rm -f "$DS/approved.json"; touch "$DS/collect-expired"
typed s8 '/devstride:machine enroll' >/dev/null; until_gone "$CONF/enroll.pending.json"
E1="$(fire SessionStart s8 | field system)"; rm -f "$DS/collect-expired"
typed s8 '/devstride:machine enroll' >/dev/null; S2="$(pending secret)"
approve "$(printf '%s' "$S2" | shasum -a 256 | cut -c1-64)" "another-computer-uid-0000" org-beta beta bob
until_gone "$CONF/enroll.pending.json"; E2="$(fire SessionStart s8b | field system)"
if [ "$E1" = "DevStride: the enrollment link expired before it was approved. Type /devstride:machine enroll to try again." ] \
   && [ "$E2" = "DevStride: this machine was not enrolled: This approval is for another computer." ] \
   && [ ! -e "$CONF/machines/org-beta.json" ] && [ -z "$(waiter)" ]; then
  ok "(8) expired and refused enrollments end, keep nothing, and say why at the next hook event"
else bad "(8) e1=$E1 e2=$E2 files=$(ls "$CONF/machines")"; fi

# (9) a wrong secret never collects anything: the stand-in, like the server, answers it as pending
WRONG="$(python3 - "$URL" <<'PY'
import json, sys, urllib.request
req = urllib.request.Request(sys.argv[1] + "/v1/agent-machines/enrollments/collect", method="POST",
                             data=json.dumps({"secret": "0" * 64, "machineUid": "x" * 20}).encode(), headers={"Content-Type": "application/json"})
print(json.load(urllib.request.urlopen(req))["data"]["status"])
PY
)"
[ "$WRONG" = pending ] && ok "(9) a secret nobody approved reads as pending" || bad "(9) got $WRONG"

# (10) a report the server says came from another computer: the credential is set aside, nothing recorded,
#      and the next start says the machine is not enrolled
nokeepers; sleep 1   # a start sent above has landed
cp "$CONF/machine.json" "$WORK/machine.json.keep"
python3 -c 'import json,sys; json.dump({"machineUid": "some-other-computer-01"}, open(sys.argv[1], "w"))' "$CONF/machine.json"
BEFORE="$(grep -c '"s10"' "$DS/presence.jsonl")"
env PRESENCE_EVENT=beat PRESENCE_STATE=working PRESENCE_SESSION_ID=s10 PRESENCE_MACHINE=test-box \
    PRESENCE_MACHINE_UID=some-other-computer-01 python3 "$RP" >>"$ALL" 2>&1; RC=$?
S10="$(fire SessionStart s10 | field system)"
if [ "$RC" = 4 ] && [ "$(grep -c '"s10"' "$DS/presence.jsonl")" = "$BEFORE" ] && [ -e "$CRED.refused" ] && [ ! -e "$CRED" ] \
   && [ "$S10" = "DevStride: this machine is not enrolled, so it is not on the Fleet as one of your machines. Type /devstride:machine enroll to enroll it." ]; then
  ok "(10) wrong-machine: the credential is set aside, nothing is recorded, and the next start says the machine is not enrolled"
else bad "(10) rc=$RC refused=$(ls "$CONF/machines") s10=$S10"; fi
mv "$CRED.refused" "$CRED"; cp "$WORK/machine.json.keep" "$CONF/machine.json"

nokeepers
# (11) unenroll, typed: the hook starts the removal, which calls DELETE with the machine's own key, removes
#      the credential, and the key is refused from then on
python3 -c 'import os,sys; fd=os.open(sys.argv[1], os.O_WRONLY|os.O_CREAT|os.O_TRUNC, 0o600); os.write(fd, b"{\"first\": 1, \"last\": 1}"); os.close(fd)' "$CONF/machines/org-acme.json.refusing"
OUT="$(typed s11 '/devstride:machine unenroll')"
until_gone "$CRED"; until_there "$CACHE/machine-notice.json"
U="$(fire SessionStart s11 | field system | head -1)"
SELF="$(python3 - "$URL" "mk-${FP:0:12}" "$SECRET" <<'PY'
import base64, sys, urllib.error, urllib.request
req = urllib.request.Request(sys.argv[1] + "/v1/organizations/org-acme/agent-machines/self",
                             headers={"Authorization": "Basic " + base64.b64encode(("%s:%s" % (sys.argv[2], sys.argv[3])).encode()).decode()})
try:
    urllib.request.urlopen(req); print("taken")
except urllib.error.HTTPError as error:
    print(error.code)
PY
)"
if [ "$(printf '%s' "$OUT" | field system)" = "DevStride: removing this machine from acme. Type /devstride:machine status to see it is done." ] \
   && grep -q "\"DELETE\", \"path\": \"/v1/organizations/org-acme/agent-machines/machine-${FP:0:8}\"" "$DS/machine-calls.log" \
   && case "$U" in "DevStride: this machine is no longer enrolled in acme. DevStride: this machine is not enrolled, so"*) true ;; *) false ;; esac \
   && [ "$SELF" = 401 ] && [ ! -e "$CONF/machines/org-acme.json.refusing" ]; then
  ok "(11) typed unenroll: DELETE …/agent-machines/<id> with its own key, the credential and any refusals noted for it removed, the key refused at once"
else bad "(11) out=$OUT u=$U self=$SELF calls=$(tail -2 "$DS/machine-calls.log")"; fi

nokeepers
# (12) an older plugin's single key: copied once into machines/<org>.json and left in place; a copy removed
#      later is not made again; unenroll learns the machine's id from …/self, removes it and the old file
LEGACY_SECRET="$(python3 -c 'import secrets; print(secrets.token_hex(32))')"
python3 - "$CONF/session-reporter.json" "$LEGACY_SECRET" "$DS/machine-keys.json" "$UID_" <<'PY'
import json, os, sys
fd = os.open(sys.argv[1], os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
os.write(fd, json.dumps({"apiKey": "legacy-key", "secret": sys.argv[2], "organizationId": "org-old", "organizationSlug": "oldco",
                         "username": "carol", "machine": "test-box"}).encode()); os.close(fd)
keys = json.load(open(sys.argv[3])) if os.path.exists(sys.argv[3]) else {}
keys["legacy-key"] = {"secret": sys.argv[2], "organizationId": "org-old", "organizationSlug": "oldco", "username": "carol",
                      "machineId": "machine-legacy", "machineUid": sys.argv[4], "name": "test-box"}
json.dump(keys, open(sys.argv[3], "w"))
PY
status; FIRST="$OUT"
rm -f "$CONF/machines/org-old.json"; status; SECOND="$OUT"
python3 -c 'import json,os,sys; os.unlink(sys.argv[1]+"/session-reporter.copied")' "$CONF"; status   # copy again for unenroll
UN="$(python3 "$MACHINE" unenroll 2>&1)"; URC=$?
if printf '%s\n' "$FIRST" | grep -qx 'ENROLLED: oldco (owner carol)' && printf '%s\n' "$SECOND" | grep -qx 'NOT ENROLLED' \
   && [ "$URC" = 0 ] && [ "$UN" = "DevStride: this machine is no longer enrolled in oldco." ] \
   && grep -q '"DELETE", "path": "/v1/organizations/org-old/agent-machines/machine-legacy", "key": "legacy-key"' "$DS/machine-calls.log" \
   && [ ! -e "$CONF/session-reporter.json" ] && [ ! -e "$CONF/machines/org-old.json" ]; then
  ok "(12) an older plugin's key is copied once and left; unenroll finds the machine's id, removes it and the old file"
else bad "(12) first=$FIRST second=$SECOND un=$UN rc=$URC files=$(ls "$CONF")"; fi

# (12a) an enrollment in another organization the first thing after an update: the older key is
#       copied before its file is removed, so both organizations stay enrolled
LEGACY_A="$(python3 - "$MACHINE" "$WORK/upgrade" <<'PY'
import importlib.util, json, os, sys
spec = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
env = {"XDG_CONFIG_HOME": sys.argv[2], "XDG_CACHE_HOME": sys.argv[2] + "/cache", "HOME": sys.argv[2]}
base = m.store.folder(env); os.makedirs(base, mode=0o700, exist_ok=True); os.chmod(sys.argv[2], 0o700)
def put(path, values):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600); os.write(fd, json.dumps(values).encode()); os.close(fd)
put(m.store.legacy_path(env), {"apiKey": "key-a", "secret": "a" * 64, "organizationId": "org-a", "organizationSlug": "alpha",
                               "username": "carol", "machine": "test-box"})
m.store.write({"apiKey": "key-b", "secret": "b" * 64, "organizationId": "org-b", "organizationSlug": "beta",
               "username": "carol", "machine": "test-box"}, env)
m.store.drop_legacy(env)
print(",".join(e["organizationSlug"] for e in m.store.read_all(env)) + "|" + str(os.path.exists(m.store.legacy_path(env))))
PY
)"
if [ "$LEGACY_A" = "alpha,beta|False" ]; then ok "(12a) an older key is copied before its file is removed, so enrolling another organization first keeps both"
else bad "(12a) got $LEGACY_A"; fi

# (12b) an unenroll DevStride refuses (removed there already, or the gateway refusing through a passing
#       failure): the key is removed here, and the line does not claim the machine is gone there
UREF="$(python3 - "$MACHINE" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
gone = []
m.store.read_all = lambda environ: [{"organizationId": "org-r", "organizationSlug": "refco", "machineId": "machine-r",
                                     "apiKey": "k", "secret": "s", "username": "u", "machine": "test-box"}]
m.store.forget = lambda org, environ: gone.append(org)
m.store.drop_legacy = lambda environ: None
m.creds_for = lambda enrollment, environ: {}
def refuse(*args, **kwargs):
    raise m.connection.Refused(403)
m.connection.call_api = refuse
line, code = m.unenroll_line(None, {})
print("%s|%s|%s" % (code, ",".join(gone), line))
PY
)"
if [ "$UREF" = "0|org-r|DevStride: refco no longer accepts this machine's key, so it is removed from this computer. If Agents → Fleet still lists it, remove it there." ]; then
  ok "(12b) a refused unenroll removes the key here and says to check Agents → Fleet, never that the machine is gone there"
else bad "(12b) got $UREF"; fi

# (13) the organization rule and the addresses, as functions
if python3 - "$ROOT" "$WORK/rule" <<'PY' >>"$ALL" 2>&1
import json, os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills", "build-item", "scripts"))
import devstride_connection as dc, reporter_credential as rc
base = sys.argv[2]
env = {"XDG_CONFIG_HOME": base + "/config", "XDG_CACHE_HOME": base + "/cache", "HOME": base}
def enroll(org, slug, user, others=False):
    rc.write({"apiKey": "k-" + org, "secret": "a" * 64, "organizationId": org, "organizationSlug": slug, "username": user,
              "machine": "test-box", "machineId": "m-" + org, "ownerHasOtherOrganizations": others}, env)
def src(e, session=None):
    try:
        c = dc.credentials(e, base + "/none.json", [], reporter=True, session=session)
        return (c["source"], c["DEVSTRIDE_ORG_ID"])
    except dc.Unresolved as error:
        return (error.word, error.slug)
    except dc.Missing:
        return ("no-key", None)
assert src(env) == ("no-key", None)
enroll("org-a", "alpha", "alice")
assert src(env) == ("machine", "org-a"), "one enrollment, an owner in no other organization: it"
enroll("org-a", "alpha", "alice", others=True)
assert src(env) == ("needs-organization", None), "an owner in other organizations: the session must say which"
enroll("org-b", "beta", "alice")
assert src(env) == ("needs-organization", None)
assert src(dict(env, DEVSTRIDE_SUPERVISED_ORG_ID="org-b")) == ("machine", "org-b"), "the supervisor's organization, when enrolled"
assert src(dict(env, DEVSTRIDE_SUPERVISED_ORG_ID="org-zzz")) == ("needs-organization", None), "ignored when not enrolled"
assert src(dict(env, DEVSTRIDE_SUPERVISED_ORG_ID="")) == ("needs-organization", None), "an empty one is ignored"
assert rc.note_session_org("s1", "org-b", "beta", "alice", env)
assert src(env, "s1") == ("machine", "org-b"), "the session's whoami names it"
assert src(dict(env, PRESENCE_SESSION_ID="s1")) == ("machine", "org-b"), "the session the environment names"
assert rc.note_session_org("s2", "org-c", "gamma", "alice", env)
assert src(env, "s2") == ("not-enrolled-here", "gamma")
assert rc.note_session_org("s3", "org-b", "beta", "dave", env)
assert src(env, "s3") == ("other-person", "beta"), "another person's session is not reported with this credential"
import subprocess
check = subprocess.run([sys.executable, os.path.join(sys.argv[1], "hooks", "presence-report.py"), "check"], cwd=base,
                       env=dict(env, APPDATA=env["XDG_CONFIG_HOME"], PRESENCE_SESSION_ID="s3", CLAUDE_CONFIG_DIR=base + "/claude",
                                PATH=os.environ.get("PATH", "")), capture_output=True, text=True).stdout.splitlines()
assert check[1] == "Fix: /devstride:machine unenroll --organization beta, then /devstride:machine enroll", check
key = dict(env, DEVSTRIDE_API_KEY="own-key", DEVSTRIDE_API_SECRET="own-secret", DEVSTRIDE_ORG_ID="org-b")
assert src(key) == ("machine", "org-b"), "a key's organization where the machine is enrolled: the machine's credential"
assert src(key, "s3") == ("environment", "org-b"), "another person: the key itself"
assert src(dict(key, DEVSTRIDE_ORG_ID="org-x")) == ("environment", "org-x"), "not enrolled there: the key itself"
assert dc.credentials(key, base + "/none.json", [])["source"] == "environment", "never a machine credential without reporter"
assert dc.readiness(env, base + "/none.json", [], reporter=True, session="s2") == "not-enrolled-here"
dev = ".".join(("devstride", "dev"))   # a stage's domain, built here so no stage host is written down
for api, app in (("https://api.devstride.com", "https://app.devstride.com"), ("https://api-dev." + dev, "https://app-dev." + dev),
                 ("https://api-some-stage." + dev, "https://app-some-stage." + dev)):
    assert dc.app_base(api, {}) == app, (api, dc.app_base(api, {}))
for wrong in ("https://evil.example/", "http://api.devstride.com", "https://api.devstride.com.evil.example"):
    try:
        dc.app_base(wrong, {}); raise SystemExit("accepted " + wrong)
    except dc.BadAddress:
        pass
assert dc.app_base("x", {"DEVSTRIDE_PLUGIN_TEST_URL": "http://127.0.0.1:9", "DEVSTRIDE_PLUGIN_TEST_APP_URL": "http://localhost:8081"}) == "http://localhost:8081"
for path in ("/mcp", "v1/x", "/v1/../mcp", "https://evil/v1/x"):
    try:
        dc.call_api("GET", path, creds=None, environ={"DEVSTRIDE_PLUGIN_TEST_URL": "http://127.0.0.1:9"}); raise SystemExit("sent " + path)
    except dc.Unavailable:
        pass
for name in ("machines/org-a.json", "machines/org-b.json"):
    assert oct(os.stat(os.path.join(base, "config", "devstride-plugin", name)).st_mode & 0o777) == "0o600", name
PY
then ok "(13) the organization rule (supervisor, key, single owner, whoami, another person), the app host and the API path rule"
else bad "(13) see:"; tail -5 "$ALL" | sed 's/^/    /'; fi

# (14) two enrollments and a browser sign-in: the start says why, the first DevStride skill asks for one
#      whoami (once), and its result, as a list of text blocks, is kept as the session's organization
python3 - "$ROOT" "$DS/machine-keys.json" "$UID_" <<'PY'
import json, os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills", "build-item", "scripts"))
import reporter_credential as rc
keys = json.load(open(sys.argv[2]))
for org, slug in (("org-one", "one"), ("org-two", "two")):
    rc.write({"apiKey": "k-" + org, "secret": "b" * 64, "organizationId": org, "organizationSlug": slug, "username": "alice",
              "machine": "test-box", "machineId": "m-" + org})
    keys["k-" + org] = {"secret": "b" * 64, "organizationId": org, "organizationSlug": slug, "username": "alice",
                        "machineId": "m-" + org, "machineUid": sys.argv[3], "name": "test-box"}
json.dump(keys, open(sys.argv[2], "w"))
PY
S="$(fire SessionStart s14 | field system)"
A1="$(typed s14 '/devstride:build-item' | field context)"; A2="$(typed s14 '/devstride:build-item' | field context)"
RESP='{"tool_name": "mcp__plugin_devstride_devstride__whoami", "tool_response": [{"type": "text", "text": "{\"data\": {\"organization\": {\"id\": \"org-two\", \"slug\": \"two\"}, \"identity\": {\"username\": \"alice\"}}}"}]}'
fire PostToolUse s14 "$RESP" >/dev/null
SEEN="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["organizationId"], d["username"])' "$CACHE/session-org/s14.json" 2>&1)"
NOW="$(python3 "$RP" check 2>&1 | head -1)"
NOW_S="$(PRESENCE_SESSION_ID=s14 python3 "$RP" check 2>&1 | head -1)"
if [ "$S" = "This session is not on the DevStride Fleet yet: it joins once its first DevStride skill shows which organization it works in." ] \
   && case "$A1" in *'call the DevStride tool `whoami` once'*) true ;; *) false ;; esac \
   && case "$A2" in *whoami*) false ;; *) true ;; esac \
   && [ "$SEEN" = "org-two alice" ] && [ "$(mode "$CACHE/session-org/s14.json")" = 0o600 ] \
   && case "$NOW" in "AGENT CONNECTION: NOT READY (this machine is enrolled in more than one organization"*) true ;; *) false ;; esac \
   && [ "$NOW_S" = "AGENT CONNECTION: READY (enrolled machine, two, owner alice)" ]; then
  ok "(14) the start says why; the first DevStride skill asks for one whoami, once; its result names the session's organization"
else bad "(14) s=$S a1=$A1 a2=$A2 seen=$SEEN now=$NOW now_s=$NOW_S"; fi

nokeepers
# (15) a whoami naming an organization this machine is not enrolled in says so at once
RESP='{"tool_name": "mcp__devstride__whoami", "tool_response": {"organization": {"id": "org-nine", "slug": "nine"}, "identity": {"username": "alice"}}}'
W="$(fire PostToolUse s15 "$RESP" | field system)"
[ "$W" = "DevStride: this machine is not enrolled in nine, so it is not on the Fleet as one of your machines. Type /devstride:machine enroll to enroll it." ] \
  && ok "(15) a whoami for an organization the machine is not enrolled in: the line names it" || bad "(15) w=$W"

nokeepers
# (16) machine.py enroll from somewhere that is not a terminal refuses; no argument is a usage line
python3 "$MACHINE" enroll </dev/null >"$WORK/e.out" 2>&1; ERC=$?
python3 "$MACHINE" </dev/null >"$WORK/u.out" 2>&1; NRC=$?
if [ "$ERC" = 2 ] && grep -q 'Type /devstride:machine enroll in Claude Code' "$WORK/e.out" && [ "$NRC" = 2 ] && grep -q '^usage:' "$WORK/u.out"; then
  ok "(16) enroll outside a terminal refuses and points at the typed line; no argument prints usage"
else bad "(16) enroll=$ERC $(cat "$WORK/e.out") none=$NRC"; fi

# (18) a typed /devstride:setup or /devstride:doctor looks after the machine, on a fresh computer of its own:
#      not enrolled here, it starts the enrollment (or says the one waiting); enrolled, it installs the supervisor
nokeepers; pkill -f "$MACHINE enroll --wait" 2>/dev/null
export HOME="$WORK/home18" XDG_CONFIG_HOME="$WORK/config18" XDG_CACHE_HOME="$WORK/cache18"; export APPDATA="$XDG_CONFIG_HOME"
mkdir -p "$HOME"; CONF="$XDG_CONFIG_HOME/devstride-plugin"; CACHE="$XDG_CACHE_HOME/devstride-plugin"
ENROLLS='approve it in your browser within 10 minutes'
started() { # started OUT: the person's line has the link and the check code of the pending enrollment, the model is told
  local sys ctx fp; sys="$(printf '%s' "$1" | field system)"; ctx="$(printf '%s' "$1" | field context)"
  fp="$(pending secret | tr -d '\n' | shasum -a 256 | cut -c1-64)"
  case "$sys" in *"$URL/oauth/enroll-machine?fingerprint=$fp&"*"$ENROLLS"*"Check code $(printf '%s' "$fp" | cut -c1-6 | tr a-f A-F)"*) ;; *) return 1 ;; esac
  case "$ctx" in *"already started enrolling the machine"*"$fp"*"Do not start the enrollment again"*) ;; *) return 1 ;; esac
}
O1="$(typed s18 '/devstride:doctor')"; I1="$(pending id)"; T1="$(pending secret)"
if [ -n "$I1" ] && started "$O1" && [ "$(printf '%s' "$O1" | grep -c .)" = 1 ]; then
  ok "(18a) typed /devstride:doctor on a machine not enrolled anywhere starts one enrollment: link and check code to the person, the model told it is started"
else bad "(18a) out=$O1 id=$I1"; fi
O3="$(typed s18 '/devstride:doctor agents')"; O3H="$(typed s18 'hello')"
case "$(printf '%s' "$O3" | field system)" in *"waiting for your approval"*"Check code"*) W=1 ;; *) W=0 ;; esac
case "$(printf '%s' "$O3H" | field system)" in *"waiting for your approval"*"Check code"*) WH=1 ;; *) WH=0 ;; esac
if [ "$W" = 1 ] && [ "$WH" = 1 ] && [ "$(pending id)" = "$I1" ] && case "$(printf '%s' "$O3" | field context)" in *"Do not start another"*) true ;; *) false ;; esac; then
  ok "(18b) a second typed doctor while it waits starts no other and says it is waiting, and so does the reminder at any typed prompt"
else bad "(18b) out=$O3 hello=$O3H id=$(pending id) was=$I1"; fi
rm -f "$CONF/enroll.pending.json"
O2="$(typed s18 '/devstride:setup connect')"; I2="$(pending id)"; T2="$(pending secret)"
if [ -n "$I2" ] && [ "$I2" != "$I1" ] && started "$O2"; then ok "(18c) typed /devstride:setup connect starts it the same way"
else bad "(18c) out=$O2 id=$I2"; fi
python3 - "$CONF/enroll.pending.json" <<'PY'
import json, os, sys, time
d = json.load(open(sys.argv[1])); d["startedAt"] = time.time() - 700
fd = os.open(sys.argv[1], os.O_WRONLY | os.O_TRUNC); os.write(fd, json.dumps(d).encode()); os.close(fd)
PY
O4="$(typed s18 '/devstride:doctor')"; I4="$(pending id)"; T4="$(pending secret)"
if [ -n "$I4" ] && [ "$I4" != "$I2" ] && started "$O4"; then
  ok "(18d) an approval left past its 10 minutes is started again at the next typed doctor"
else bad "(18d) out=$O4 id=$I4 was=$I2"; fi
rm -f "$CONF/enroll.pending.json"
O5="$(DEVSTRIDE_UNATTENDED=1 typed s18 '/devstride:doctor')"
O6="$(typed s18 'please run /devstride:doctor')$(typed s18 '/devstride:doctorx')$(typed s18 '/devstride:setup-later')"
REMINDS='"systemMessage": "DevStride: this machine is not enrolled, so it is not on the Fleet as one of your machines. Type /devstride:machine enroll'
if [ -z "$O5" ] && [ "$(printf '%s' "$O6" | grep -o "$REMINDS" | grep -c .)" = 3 ] && ! printf '%s' "$O6" | grep -q "$ENROLLS" \
   && [ ! -e "$CONF/enroll.pending.json" ]; then
  ok "(18e) a session nobody is at says nothing; a mention in a sentence and a longer word start nothing and get only the reminder"
else bad "(18e) unattended=$O5 mentions=$O6 pending=$(ls "$CONF" 2>&1)"; fi
O5B="$(DEVSTRIDE_PRESENCE=0 typed s18 '/devstride:doctor')"
if [ -z "$O5B" ] && [ ! -e "$CONF/enroll.pending.json" ]; then
  ok "(18i) with session reporting switched off for the machine, a typed doctor starts nothing and says nothing"
else bad "(18i) out=$O5B pending=$(ls "$CONF" 2>&1)"; fi
O7="$(typed s18 '/devstride:doctor')"; T7="$(pending secret)"
F7="$(printf '%s' "$T7" | shasum -a 256 | cut -c1-64)"; U7="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["machineUid"])' "$CONF/machine.json")"
: > "$WORK/service-calls.log"
approve "$F7" "$U7"; until_gone "$CONF/enroll.pending.json"; nokeepers
case "$(uname -s)" in
  Darwin) SVC="$HOME/Library/LaunchAgents/com.devstride.plugin.supervisor.plist"; CALL="launchctl bootstrap" ;;
  *) SVC="$XDG_CONFIG_HOME/systemd/user/devstride-plugin-supervisor.service"; CALL="systemctl --user enable --now" ;;
esac
until_there "$CACHE/machine-notice.json"
O8="$(typed s18b '/devstride:doctor')"; nokeepers
SYS8="$(printf '%s' "$O8" | field system)"
O9="$(typed s18b '/devstride:doctor')$(typed s18b 'hello')"; nokeepers
if [ -e "$CONF/machines/org-acme.json" ] && [ ! -e "$CONF/enroll.pending.json" ] && ! printf '%s' "$O8" | grep -q "$ENROLLS" \
   && case "$SYS8" in "DevStride: this machine is now enrolled in Acme (acme)"*"DevStride: the supervisor is installed"*) true ;; *) false ;; esac \
   && [ "$(grep -c "$CALL" "$WORK/service-calls.log")" = 1 ] && grep -q 'devstride-plugin supervisor: managed' "$SVC" && [ -z "$O9" ]; then
  ok "(18f) the approval of a typed doctor's enrollment installs the supervisor by itself (one line for both); no second typed command is needed and nothing more is said"
else bad "(18f) o8=$O8 o9=$O9 calls=$(cat "$WORK/service-calls.log") svc=$(ls "$(dirname "$SVC")" 2>&1)"; fi
# (18k) the plugin's own supervisor installed but not running: every prompt says so, and a typed doctor installs it again
python3 -c 'import os,sys,time; t=time.time()-3600; os.utime(sys.argv[1], (t, t))' "$SVC"; : > "$WORK/service-calls.log"
O14="$(typed s18b 'hello')$(typed s18b 'and again')"
O15="$(typed s18b '/devstride:setup')"; nokeepers
i=0; until grep -q "$CALL" "$WORK/service-calls.log" 2>/dev/null || [ $i -gt 100 ]; do sleep 0.1; i=$((i + 1)); done
pkill -f "$MACHINE supervisor install" 2>/dev/null
if [ "$(printf '%s' "$O14" | grep -o '"systemMessage": "DevStride: this machine.s supervisor is installed but not running, so it is not connected to DevStride. Type /devstride:machine supervisor install' | grep -c .)" = 2 ] \
   && case "$(printf '%s' "$O15" | field system)" in "DevStride: setting up the supervisor"*) true ;; *) false ;; esac \
   && case "$(printf '%s' "$O15" | field context)" in *"already started installing it"*) true ;; *) false ;; esac \
   && grep -q "$CALL" "$WORK/service-calls.log"; then
  ok "(18k) an installed supervisor that is not running is named at every prompt, and a typed setup installs it again"
else bad "(18k) o14=$O14 o15=$O15 calls=$(cat "$WORK/service-calls.log")"; fi
# (18l) the plugin's own supervisor running but not checking in for minutes: every prompt says so, and a typed
#       doctor installs it again
pkill -f "$MACHINE supervisor install" 2>/dev/null
mkdir -p "$CACHE/supervisor"
python3 - "$CONF/machines" "$CACHE/supervisor/status.json" "$SVC" "$$" <<'PY'
import glob, json, os, sys, time
now = time.time()
orgs = []
for path in glob.glob(os.path.join(sys.argv[1], "*.json")):
    orgs.append(json.load(open(path))["organizationId"]); os.utime(path, (now - 3600, now - 3600))
json.dump({"pid": int(sys.argv[4]), "startedAt": now - 3600, "updatedAt": now, "enrollments": [
    {"organizationId": org, "state": "checking-in", "lastCheckIn": now - 600} for org in orgs]}, open(sys.argv[2], "w"))
os.utime(sys.argv[3], (now - 3600, now - 3600))
PY
: > "$WORK/service-calls.log"; typed s18b 'take any notice the last install left' >/dev/null
O16="$(typed s18b 'hello')"; O17="$(typed s18b '/devstride:doctor')"; nokeepers
i=0; until grep -q "$CALL" "$WORK/service-calls.log" 2>/dev/null || [ $i -gt 100 ]; do sleep 0.1; i=$((i + 1)); done
pkill -f "$MACHINE supervisor install" 2>/dev/null
if case "$(printf '%s' "$O16" | field system)" in *"runs but has not checked in with DevStride"*"/devstride:machine supervisor install"*) true ;; *) false ;; esac \
   && case "$(printf '%s' "$O17" | field system)" in "DevStride: setting up the supervisor"*) true ;; *) false ;; esac \
   && grep -q "$CALL" "$WORK/service-calls.log"; then
  ok "(18l) a supervisor that runs but has not checked in for minutes is named at every prompt, and a typed doctor installs it again"
else bad "(18l) o16=$O16 o17=$O17 calls=$(cat "$WORK/service-calls.log")"; fi
rm -f "$CACHE/supervisor/status.json"
# (18h) a supervisor the person removed is never set up again by a typed doctor or setup, until they
# install it themselves, and every prompt still says so; a service file of their own is never touched
python3 "$MACHINE" supervisor remove >/dev/null 2>&1; : > "$WORK/service-calls.log"
O11="$(typed s18b '/devstride:doctor')$(typed s18b '/devstride:setup')$(typed s18b 'hello')"; nokeepers
D11="$([ -e "$CONF/supervisor.declined.json" ] && echo declined)"; S11="$([ -e "$SVC" ] && echo svc)"
rm -f "$CONF/supervisor.declined.json"; printf 'my own service\n' > "$SVC"
O12="$(typed s18b '/devstride:doctor')"; nokeepers
if [ "$(printf '%s' "$O11" | grep -o '"systemMessage": "DevStride: this machine has no supervisor, so it is connected to DevStride only while a session runs. Type /devstride:machine supervisor install' | grep -c .)" = 3 ] \
   && ! printf '%s' "$O11" | grep -q 'setting up the supervisor' && [ -z "$O12" ] && [ "$D11" = declined ] && [ -z "$S11" ] \
   && ! grep -q "$CALL" "$WORK/service-calls.log" && [ "$(cat "$SVC")" = "my own service" ]; then
  ok "(18h) a removed supervisor is not set up by a typed doctor or setup but is still named at every prompt; a service file of the person's own is never touched or named"
else bad "(18h) o11=$O11 o12=$O12 declined=$D11 svc=$S11 calls=$(cat "$WORK/service-calls.log")"; fi
rm -f "$SVC"
RESP='{"tool_name": "mcp__devstride__whoami", "tool_response": {"organization": {"id": "org-nine", "slug": "nine"}, "identity": {"username": "alice"}}}'
fire PostToolUse s18c "$RESP" >/dev/null
O10="$(typed s18c '/devstride:doctor')"; T10="$(pending secret)"; nokeepers
if [ -n "$(pending id)" ] && started "$O10"; then
  ok "(18g) enrolled elsewhere, in a session whose organization it is not enrolled in: a typed doctor starts the enrollment"
else bad "(18g) out=$O10"; fi
rm -f "$CONF/enroll.pending.json"; pkill -f "$MACHINE enroll --wait" 2>/dev/null
# (18j) a machine the person unenrolled is never enrolled again by a typed doctor or setup
python3 "$MACHINE" unenroll --organization acme >/dev/null 2>&1
O13="$(typed s18b '/devstride:doctor')$(typed s18b '/devstride:setup')"; nokeepers
if [ ! -e "$CONF/machines/org-acme.json" ] && [ -e "$CONF/enroll.declined.json" ] && [ ! -e "$CONF/enroll.pending.json" ] \
   && [ "$(printf '%s' "$O13" | grep -o "$REMINDS" | grep -c .)" = 2 ]; then
  ok "(18j) after the person's own unenroll, a typed doctor or setup starts no enrollment, and every prompt still says it is not enrolled"
else bad "(18j) out=$O13 files=$(ls "$CONF" 2>&1)"; fi
pkill -f "$MACHINE enroll --wait" 2>/dev/null

# (17) nothing anywhere printed a secret
for s in "$SECRET" "$S2" "$LEGACY_SECRET" "$T1" "$T2" "$T4" "$T7" "$T10"; do
  if [ -n "$s" ] && grep -q "$s" "$ALL" "$DS/calls.log" "$DS/enroll.jsonl" "$DS/machine-calls.log" 2>/dev/null; then bad "(17) a secret was printed"; fi
done
[ "$FAIL" = 0 ] && ok "(17) no output, log or call record holds a machine secret"
exit "$FAIL"
