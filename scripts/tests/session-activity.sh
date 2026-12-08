#!/bin/bash
# Deterministic tests for what a session did, as its status reports carry it: the notes the presence
# hook keeps (skills/build-item/scripts/session_activity.py), the built-in reporter that sends them
# (hooks/presence-report.py) and the hook that writes them (hooks/presence.py). A fake DevStride
# server on 127.0.0.1 stands in (scripts/tests/fixtures/clearance/fake-devstride.py). A maintainer's
# real configuration and key are never read: a throwaway HOME and cache, and only throwaway keys.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; RP="$ROOT/hooks/presence-report.py"; HOOK="$ROOT/hooks/presence.py"
FX="$ROOT/scripts/tests/fixtures/clearance"; SCRIPTS="$ROOT/skills/build-item/scripts"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"
trap 'for p in $(cat "$WORK/pids" 2>/dev/null); do kill "$p" 2>/dev/null; done
  for sid in $(ls "$WORK/cache/devstride-plugin/presence" 2>/dev/null | sed -n "s/\\.json\$//p"); do pkill -f "presence.py keeper $sid\$" 2>/dev/null; done
  chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$WORK/dir"
export APPDATA="$XDG_CONFIG_HOME"
export PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1; printf '[user]\n\tname = t\n\temail = t@t\n' > "$GIT_CONFIG_GLOBAL"
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL DEVSTRIDE_PRESENCE \
      DEVSTRIDE_PLUGIN_TEST_URL DEVSTRIDE_SESSION CLAUDE_PID CLAUDE_CODE_SESSION_ID DEVSTRIDE_MACHINE_NAME
for v in $(env | sed -n 's/^\(PRESENCE_[A-Z_]*\)=.*/\1/p'); do unset "$v"; done
KEY=test-key-7f3a; SECRET=test-secret-91bc; ORG=org-55e0   # throwaway values
NOTES="$XDG_CACHE_HOME/devstride-plugin/session-activity"
cd "$WORK/dir" || exit 1

server() { # server — start the fake server (in a subshell, so its pid goes in a file); prints its state directory
  local d="$WORK/ds" n=0; mkdir -p "$d"
  FAKE_DS_KEY="$KEY" FAKE_DS_SECRET="$SECRET" FAKE_DS_ORG="$ORG" python3 "$FX/fake-devstride.py" "$d" >/dev/null 2>&1 &
  echo "$!" >> "$WORK/pids"; until [ -s "$d/port" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done; printf '%s' "$d"
}
DS="$(server)"; URL="http://127.0.0.1:$(cat "$DS/port")"
export DEVSTRIDE_API_KEY="$KEY" DEVSTRIDE_API_SECRET="$SECRET" DEVSTRIDE_ORG_ID="$ORG"
report() { # report EVENT SESSION — one report against the fake server; RC is the reporter's exit code
  env DEVSTRIDE_PLUGIN_TEST_URL="$URL" PRESENCE_EVENT="$1" PRESENCE_SESSION_ID="$2" PRESENCE_STATE=working \
      PRESENCE_MACHINE=m9 python3 "$RP" >/dev/null 2>&1; RC=$?
}
sa() { python3 - "$SCRIPTS" "$@"; }   # sa <<'PY' … — python with session_activity importable; sys.argv[1] is its folder
last() { # last FIELD — that key of the last report the server took, as JSON (`-` when absent)
  tail -1 "$DS/presence.jsonl" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(json.dumps(r.get(sys.argv[1], "-"), sort_keys=True))' "$1"
}
noted() { [ -f "$NOTES/$1.jsonl" ] && wc -l < "$NOTES/$1.jsonl" | tr -d ' ' || echo 0; }
note() { # note SESSION EVENT TOOL-NAME TOOL-INPUT-JSON [TOP] — one hook event's note, as the hook makes it
  sa "$1" "$2" "${3:-}" "${4:-}" "${5:-}" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1])
import session_activity
payload = {"tool_name": sys.argv[4], "tool_input": json.loads(sys.argv[5] or "{}")} if sys.argv[4] else {}
session_activity.note(sys.argv[2], sys.argv[3], payload, sys.argv[6] or None)
PY
}

# (1) what an entry may hold: the fixed rules, one tool at a time
mkdir -p "$WORK/repo/src" "$WORK/elsewhere"; : > "$WORK/repo/src/app.ts"; : > "$WORK/elsewhere/secret-plan.md"
if sa "$WORK/repo" "$WORK/elsewhere" <<'PY'
import os, sys
sys.path.insert(0, sys.argv[1])
import session_activity as a
top, away = sys.argv[2], sys.argv[3]
d = lambda tool, given: a.describe(tool, given, top)
assert d("Bash", {"command": "curl -u me:hunter2 https://x.example", "description": "Fetch the page"}) == "Fetch the page"
assert d("Bash", {"command": "rm -rf build"}) is None, "a command with no description says nothing"
assert d("Read", {"file_path": os.path.join(top, "src", "app.ts")}) == "src/app.ts"
assert d("Edit", {"file_path": os.path.join(top, "src", "app.ts"), "old_string": "a", "new_string": "b"}) == "src/app.ts"
assert d("Write", {"file_path": os.path.join(away, "secret-plan.md"), "content": "the plan"}) == "secret-plan.md"
assert d("Read", {"file_path": os.path.join(top, "..", "elsewhere", "secret-plan.md")}) == "secret-plan.md"
assert d("NotebookEdit", {"notebook_path": os.path.join(top, "notes.ipynb"), "new_source": "x"}) == "notes.ipynb"
assert a.describe("Read", {"file_path": "/somewhere/deep/file.txt"}, None) == "file.txt", "no checkout: the name alone"
assert d("Skill", {"skill": "devstride:review", "args": "secret words"}) == "devstride:review"
assert d("Agent", {"description": "Search the docs", "prompt": "the whole prompt"}) == "Search the docs"
assert d("Task", {"description": "Run the checks", "prompt": "p"}) == "Run the checks"
assert d("WebFetch", {"url": "https://user:pw@Docs.Example.com:8443/a/b?token=abc", "prompt": "p"}) == "docs.example.com"
assert d("WebFetch", {"url": "not an address"}) is None and d("WebFetch", {"url": "docs.example.com/a"}) is None
assert d("WebFetch", {"url": "https://user:p@ss:w0rd@Docs.Example.com/a?b=c@d"}) == "docs.example.com", "an @ in the password"
assert d("WebFetch", {"url": "http://[::1]:8080/x"}) == "[::1]"
for tool in ("Grep", "Glob", "WebSearch", "mcp__devstride__get_item", "SomethingNew"):
    assert d(tool, {"pattern": "x", "query": "q", "description": "d", "file_path": "/a/b"}) is None, tool
assert d("Bash", {"description": "a\tb\nc" + "x" * 400}) == ("a b c" + "x" * 400)[:160]
assert len(d("Bash", {"description": "\U0001F600" * 200}).encode("utf-16-le")) // 2 == 160, "cut by UTF-16 units, no half pair"
assert d("Bash", {"description": 7}) is None and d("Bash", None) is None
# a path a description names: outside the checkout the file's name alone, inside it from the checkout
said = lambda text: d("Bash", {"description": text})
plan = os.path.join(away, "secret-plan.md")
assert said("Check %s permissions" % plan) == "Check secret-plan.md permissions"
assert said("Compare %s with %s" % (os.path.join(top, "src", "app.ts"), plan)) == "Compare src/app.ts with secret-plan.md"
assert said("Set key=%s (see file://%s)." % (plan, plan)) == "Set key=secret-plan.md (see secret-plan.md)."
assert said("Path:%s, then %s %s" % (plan, away, plan)) == "Path:secret-plan.md, then elsewhere secret-plan.md"
# written with spaces: quoted, escaped or bare, the whole path is one path
spaced = os.path.join(away, "My Clients", "Acme Corp")
os.makedirs(spaced); open(os.path.join(spaced, "plan final.md"), "w").close()
assert said("List %s then stop" % spaced) == "List Acme Corp then stop"
assert said('Open "%s/plan final.md" now' % spaced) == 'Open "plan final.md" now'
assert said("Open %s now" % os.path.join(spaced, "plan final.md").replace(" ", "\\ ")) == "Open plan final.md now"
# nothing of it on this machine: read to the last word that holds a separator, so no folder is left
assert said("List ~/No Such Folder Here/Deep Place/x.md again") == "List x.md again"
assert said("Archive ~/no-such-dir/Board of Directors Meeting Notes/Personnel/budget.xlsx") == "Archive budget.xlsx"
assert said("Copy $HOME/no-such-plans/q3.md to ${HOME}/no-such-out/q3.md") == "Copy q3.md to q3.md"
assert said("Diff ../other-repo/notes/a.md against ./../../clients/acme") == "Diff a.md against acme"
assert said("Read ../sibling/app/(admin)/billing/page.tsx") == "Read page.tsx"
assert said("Open C:\\Users\\Bob Smith\\Clients\\Acme\\plan.docx now") == "Open plan.docx now"
# from the root it is a path whether or not this machine has its first folder
assert said("Inspect /no-such-root/customers/Acme/settings.yaml") == "Inspect settings.yaml"
kept = "Fetch https://docs.example.com/a/b/c#/x/y, call GET /v1/items/123, run /devstride:review and/or the 3/4 split of src/components/a.vue for $5/month"
assert said(kept) == kept, "a web address, a request's route, a command name and a path written from the checkout stay"
for route in ("Verify GET /users/42/settings returns 200", "Check the endpoint (GET /teams/7/settings)"):
    assert said(route) == route, "a request's route is never read as a path"
assert said("POST ~/no-such-dir/Acme/customer.json to staging") == "POST customer.json to staging", "a verb exempts a route only"
assert said("POST /tmp/no-such-dir/Acme/payload to staging") == "POST payload to staging", "a folder every computer has is no route"
assert said("Diff HEAD ~/no-such-dir/Clients/Acme/minutes.md") == "Diff HEAD minutes.md"
# the name is the one the description wrote: a variable is never read out
os.environ["DS_TEST_INVITE"], os.environ["DS_TEST_SHARE"] = "example-fixture-id", "//fileserver/Team"
assert said("Check the /invite/$DS_TEST_INVITE route") == "Check the $DS_TEST_INVITE route"
assert said("Read $HOME\\Documents\\Clients\\Acme\\report.pdf") == "Read report.pdf"
assert said("Read %USERPROFILE%\\Documents\\Clients\\Acme\\report.pdf") == "Read report.pdf"
assert said("Open $env:USERPROFILE\\Documents\\Accounts\\Acme\\payroll.csv") == "Open payroll.csv"
assert said("Read ~/x/y ${\ud800}/z") is not None, "never raises"
# a folder named with a bracket straight after the root, and a path written to its closing slash
assert said("Read /app/(admin)/customers/Acme/page.tsx") == "Read page.tsx"
assert said("Remove ~/no-such-dir/old/ then check origin/develop") == "Remove old then check origin/develop"
assert said("Remove ~/no-such-dir/Application\\ Support/Acme/cache") == "Remove cache", "escaped spaces, and gone"
assert said("Check ~/no-such-dir/old and/or 3/4 of the w/o cases") == "Check old and/or 3/4 of the w/o cases", "words of a sentence"
# no variable is read, even one that names a folder of the checkout
os.environ["DS_TEST_INSIDE"] = os.path.join(top, "src")
assert said("Read $DS_TEST_INSIDE/app.ts") == "Read app.ts"
# every way of writing where a path starts, with a folder named in brackets straight after it
assert said("Inspect D:\\[Archive]\\Clients\\Acme\\report.pdf") == "Inspect report.pdf"
assert said("Inspect $HOME/[Archive]/Clients/Acme/report.pdf") == "Inspect report.pdf"
assert said("Read $Env:USERPROFILE\\Documents\\Clients\\Acme\\report.pdf") == "Read report.pdf"
assert said("Inspect %ProgramFiles(x86)%\\Vendor\\Acme\\config.ini") == "Inspect config.ini"
# the whole of a path's own word is the path, and a path in quotes runs to the closing quote
assert said("Remove ~/no-such-dir/Acme/[Content_Types].xml") == "Remove [Content_Types].xml"
assert said('Read "~/no-such-dir/St. Louis County/Personnel/budget.xlsx"') == 'Read "budget.xlsx"'
assert said("Read ~/no-such-dir/St. Louis County/Personnel/budget.xlsx") == "Read budget.xlsx"
assert said("Read '~/no-such-dir/O'Brien & Sons/x.md' again") == "Read 'x.md' again"
# a route ends like a sentence, is written in quotes, or is in truth a path written with a space
assert said("POST /exports/Acme/customer.json.") == "POST customer.json."
assert said("POST /workspace/Customer Exports/Acme/customer.json to staging") == "POST customer.json to staging"
route = "Check the endpoint (GET `/users/42/settings`)"
assert said(route) == route
assert said("POST /workspace/Acme Co. Legal/budget v2.xlsx before the audit") == "POST budget v2.xlsx before the audit"
assert said('GET "/workspace/(admin)/LICENSE" now') == 'GET "LICENSE" now', "a route holds no bracket"
assert said("Diff HEAD /workspace/Acme/LICENSE now") == "Diff HEAD LICENSE now", "HEAD is also a commit's name"
assert said("POST /workspace/Acme/customer export.json to staging") == "POST customer export.json to staging"
# a folder that is there may share only the first word of the one that was meant
os.makedirs(os.path.join(away, "OneDrive"))
os.makedirs(os.path.join(away, "OneDrive - Contoso", "Clients", "Beta"))
assert said("Remove %s/OneDrive - Contoso/Clients/Beta/report.xlsx" % away) == "Remove report.xlsx"
# in quotes, even the first folder may be named with a space
assert said('Inspect "/Shared Projects/Acme/report.pdf"') == 'Inspect "report.pdf"'
# a folder of the checkout named in another script is still the checkout's own path
for inside in ("Update docs/日本語/admin/index.md", "Update docs/日本語/billing/index.md"):
    assert said(inside) == inside
assert said("查看/no-such-root/Clients/Acme/report.pdf的内容") == "查看report.pdf的内容"
# a share written as an address, and a variable written the PowerShell way inside braces
assert said("Mount smb://fileserver/Clients/Acme") == "Mount Acme"
assert said("Read ${env:USERPROFILE}\\Documents\\Clients\\Acme\\report.pdf") == "Read report.pdf"
assert said("Print //fileserver/Projects/Client\\ B/report.pdf twice") == "Print report.pdf twice"
assert d("Agent", {"description": "Summarise %s" % plan}) == "Summarise secret-plan.md"
# a network share, with either slash and as a file address; its server is never asked
looks, lexists, realpath = [], os.path.lexists, os.path.realpath
os.path.lexists = lambda path: looks.append(path) or lexists(path)
os.path.realpath = lambda path, **more: looks.append(path) or realpath(path, **more)
try:
    assert said("Print \\\\fileserver\\Projects\\Client B\\report.pdf twice") == "Print report.pdf twice"
    assert said("Find \\\\fileserver\\Planning\\budget.pdf for the staffing review") == "Find budget.pdf for the staffing review"
    assert said("Print //fileserver/Projects/ClientB/report.pdf twice") == "Print report.pdf twice"
    assert said("Read file://fileserver/Clients/Acme/report.pdf") == "Read report.pdf"
    assert said("Read $DS_TEST_SHARE/Clients/Acme/report.pdf before lunch") == "Read report.pdf before lunch"
    assert not [look for look in looks if "fileserver" in look], looks
    # nor does another account's home folder ask the computer who that is
    try:
        import pwd
    except ImportError:   # a computer with no such directory
        pwd = type("none", (), {"getpwnam": staticmethod(lambda name: None)})
    asked, getpwnam = [], pwd.getpwnam
    pwd.getpwnam = lambda name: asked.append(name) or getpwnam(name)
    try:
        assert said("Inspect ~deploy/logs/worker.log before the daily job") == "Inspect worker.log before the daily job"
        assert said("Read ~\\Documents\\Clients\\Acme\\report.pdf before the audit") == "Read report.pdf before the audit"
    finally:
        pwd.getpwnam = getpwnam
    assert not asked, asked
    # and the disk is looked at a bounded number of times for one description
    del looks[:]
    said("Tail " + " ".join("~/no-such-dir/u%d/logs" % n for n in range(40)))
    assert 0 < len(looks) <= a.LOOKUPS + 1, len(looks)   # and the checkout itself, once
    del looks[:]
    said("Tail " + " ".join(os.path.join(top, "src", "app.ts") for n in range(40)))
    assert 0 < len(looks) <= a.LOOKUPS + a.RESOLVED + 1, len(looks)   # resolving a checkout path is counted
    # a path under the checkout keeps its folders however many words follow it
    os.makedirs(os.path.join(top, "src", "deep"))
    tail = "Check %s plus %s" % (os.path.join(top, "src", "deep"), " ".join("word%d" % n for n in range(20)))
    assert said(tail).startswith("Check src/deep plus word0"), said(tail)
    # as a Windows shell writes a drive: the disk is asked about the drive
    del looks[:]
    windows, a.WINDOWS = a.WINDOWS, True
    try:
        assert said("List /d/Clients/Acme/contract.docx") == "List contract.docx"
        assert said("Copy /d/Projects/Acme Merger/term sheet.pdf into docs/") == "Copy term sheet.pdf into docs/"
    finally:
        a.WINDOWS = windows
    assert [look for look in looks if look.startswith("d:/Clients")], looks
finally:
    os.path.lexists, os.path.realpath = lexists, realpath
address = "Open https://d.example/a?next=/guides/start#/x/y and https://d.example/b?f=%s" % plan
assert said(address) == a.clip(address), "nothing inside a web address is rewritten"
routed = os.path.join(top, "app", "(admin)", "settings", "page.tsx")
assert d("Read", {"file_path": routed}) == "app/(admin)/settings/page.tsx", "a file tool's path is not read as prose"
assert said("Edit app/(admin)/settings/page.tsx") == "Edit app/(admin)/settings/page.tsx"
assert a.describe("Task", {"description": "Read %s" % plan}, None) == "Read secret-plan.md", "no checkout: the name alone"
# the words after a path stay the description's own
assert said("Delete ~/no-such-dir/x.lock then check origin/develop") == "Delete x.lock then check origin/develop"
assert said("Compare ~/no-such-dir/baseline.json with src/app.ts") == "Compare baseline.json with src/app.ts"
assert said("Remove ~/no-such-dir/old and rebuild src/app.ts") == "Remove old and rebuild src/app.ts", "a path of the checkout is its own"
assert said("Saved to %s. Then diff src/app.ts" % plan) == "Saved to secret-plan.md. Then diff src/app.ts"
assert said("Read %s: compare to src/app.ts" % plan) == "Read secret-plan.md: compare to src/app.ts"
assert said("Wrote ~/no-such-dir/a.md. Compare src/app.ts") == "Wrote a.md. Compare src/app.ts"
# a folder's name may hold a comma, a quote or a bracket
for folder in ("O'Brien & Sons", "Acme, Inc", "app/(admin)/[id]"):
    os.makedirs(os.path.join(away, folder)); open(os.path.join(away, folder, "term.md"), "w").close()
    assert said("Open %s/%s/term.md now" % (away, folder)) == "Open term.md now", folder
# a folder that is there, a folder named with a bracket after it, and a file that is gone
os.makedirs(os.path.join(away, "other-app", "(dashboard)"))
assert said("Remove %s/other-app/(dashboard)/settings/page.tsx" % away) == "Remove page.tsx"
# a folder's name may end like a sentence or run to many words
assert said("Open ~/no-such-dir/Smith & Co. Legal/Contracts/nda.pdf") == "Open nda.pdf"
assert said("Read ~/no-such-dir/Finance and Audit Committee/Executive Compensation/Board Pay/budget.xlsx now") == "Read budget.xlsx now"
assert said("Open file:///D:/Clients/Acme/plan.html") == "Open plan.html"
assert said("x" * 3000 + " " + plan) == "x" * 160, "a long description is read for paths only as far as it could be kept"
# a description the cut would split inside a credential: withheld whole, never half kept
split = "Push the build to " + "a" * 118 + " https://deploy:s3cretPassw0rdValue1234567890@git.example.com/repo.git now"
assert "s3cret" in split[:160] and "@" not in split[:160], "the fixture's cut falls inside the password"
for tool in ("Bash", "Agent", "Task"):
    got = d(tool, {"description": split})
    assert got and "s3cret" not in got and "[withheld]" in got and len(got.encode("utf-16-le")) // 2 <= 160, got
late = "Check " + "b" * 170 + " jane.doe@example.com"
assert d("Bash", {"description": late}) == late[:160], "a long description with nothing to withhold in reach of the cut is only cut"
unloadable, a.scrubber = a.scrubber, lambda: None
assert d("Bash", {"description": split}) is None and d("Bash", {"description": "Run it"}) == "Run it", "no rule, no long text"
a.scrubber = unloadable
e = a.entry_of("tool", {"tool_name": "Bash", "tool_input": {"description": "Run it", "command": "x"}, "tool_response": "OUTPUT"}, top, 1700000000000.7)
assert e == {"at": 1700000000000, "kind": "tool", "tool": "Bash", "text": "Run it"}, e
assert a.entry_of("tool", {"tool_name": "bad name!"}, top, 1) is None and a.entry_of("tool", {}, top, 1) is None
assert a.entry_of("prompt", {"prompt": "the person's words"}, top, 5) == {"at": 5, "kind": "prompt"}
assert a.entry_of("turn-end", {"last_assistant_message": "the reply"}, top, 6) == {"at": 6, "kind": "turn-end"}
assert a.collapsed([{"at": 1, "kind": "tool", "tool": "Grep"}, {"at": 2, "kind": "tool", "tool": "Grep"},
                    {"at": 3, "kind": "tool", "tool": "Read", "text": "a"}, {"at": 4, "kind": "tool", "tool": "Read", "text": "b"},
                    {"at": 5, "kind": "tool", "tool": "Grep"}]) == [
    {"at": 2, "kind": "tool", "tool": "Grep", "count": 2}, {"at": 3, "kind": "tool", "tool": "Read", "text": "a"},
    {"at": 4, "kind": "tool", "tool": "Read", "text": "b"}, {"at": 5, "kind": "tool", "tool": "Grep"}]
PY
then ok "(1) an entry holds a command's own description and never the command, a file's path inside the checkout and its name alone outside it, a skill's name, a helper's description, an address's host, and for every other tool its name alone; a prompt and a turn's end hold no text; identical entries in a row become one with a count"
else bad "(1) the fixed rules"; fi

# (2) nothing is noted until DevStride says it keeps the session's activity, and an older server never switches it on
note a1 PostToolUse Bash '{"description":"Run the tests","command":"npm test"}' "$WORK/repo"; A="$(noted a1)"
report start a1; B="$RC:$(last activity):$([ -e "$NOTES/a1.on" ] && echo on || echo off)"
printf false > "$DS/record-activity"; report beat a1; C="$RC:$([ -e "$NOTES/a1.on" ] && echo on || echo off)"
note a1 PostToolUse Bash '{"description":"Run the tests"}' "$WORK/repo"; D="$(noted a1)"
if [ "$A" = 0 ] && [ "$B" = '0:"-":off' ] && [ "$C" = "0:off" ] && [ "$D" = 0 ]; then
  ok "(2) a session notes nothing before DevStride answers that it keeps its activity; an answer without recordActivity (an older server) and one saying false both leave noting off"
else bad "(2) a=$A b=$B c=$C d=$D"; fi

# (3) switched on: the notes ride on the next report, scrubbed, and are removed once it is recorded
printf true > "$DS/record-activity"; report beat a1; A="$RC:$([ -e "$NOTES/a1.on" ] && echo on || echo off):$(last activity)"
note a1 UserPromptSubmit
note a1 PostToolUse Bash '{"description":"Call the API with ghp_abcdefghijklmnopqrstuvwxyz0123456789","command":"curl"}' "$WORK/repo"
note a1 PostToolUse Read "{\"file_path\":\"$WORK/repo/src/app.ts\"}" "$WORK/repo"
note a1 PostToolUse Grep '{"pattern":"needle"}' "$WORK/repo"
note a1 PostToolUseFailure Grep '{"pattern":"other needle"}' "$WORK/repo"
note a1 PostToolUse Agent '{"description":"Mail jane.doe@example.com the result","prompt":"p"}' "$WORK/repo"
note a1 Stop
B="$(noted a1)"; report beat a1; C="$RC:$(noted a1)"
SHAPE="$(tail -1 "$DS/presence.jsonl" | python3 -c '
import json, sys
acts = json.load(sys.stdin)["activity"]
assert all(set(e) <= {"at", "kind", "tool", "text", "count"} for e in acts)
assert [e["at"] for e in acts] == sorted(e["at"] for e in acts)
print("|".join("%s/%s/%s/%s" % (e["kind"], e.get("tool", "-"), e.get("text", "-"), e.get("count", "-")) for e in acts))')"; S=$?
report beat a1; D="$RC:$(last activity)"
WANT='prompt/-/-/-|tool/Bash/Call the API with [withheld]/-|tool/Read/src/app.ts/-|tool/Grep/-/2|tool/Agent/Mail [withheld] the result/-|turn-end/-/-/-'
if [ "$A" = '0:on:"-"' ] && [ "$B" = 7 ] && [ "$C" = "0:0" ] && [ "$S" = 0 ] && [ "$SHAPE" = "$WANT" ] && [ "$D" = '0:"-"' ] \
   && ! grep -qF -e ghp_abcdefghijklmnopqrstuvwxyz0123456789 -e jane.doe@example.com -e needle -e "$WORK" "$DS/presence.jsonl"; then
  ok "(3) once switched on, a prompt, each tool call and the turn's end ride on the next report in order, a token and an e-mail address withheld, no search pattern and no path outside the checkout; recorded notes are removed and never sent twice"
else bad "(3) a=$A b=$B c=$C d=$D checks=$S shape=$SHAPE"; fi

# (4) a report that does not arrive keeps its notes; one DevStride answers with an error drops them
note a1 PostToolUse Skill '{"skill":"devstride:review"}' "$WORK/repo"
printf http500 > "$DS/mode"; report beat a1; A="$RC:$(noted a1)"; rm -f "$DS/mode"
printf stale > "$DS/presence-outcome"; report beat a1; B="$RC:$(noted a1)"; rm -f "$DS/presence-outcome"
report beat a1; C="$RC:$(noted a1):$(last activity | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["text"])')"
note a1 PostToolUse Skill '{"skill":"devstride:pr"}' "$WORK/repo"
printf '1|DevStride 400 Bad Request: activity' > "$DS/tool-error-times"; report beat a1; D="$RC:$(noted a1)"; rm -f "$DS/tool-error-times"
if [ "$A" = "4:1" ] && [ "$B" = "0:1" ] && [ "$C" = "0:0:devstride:review" ] && [ "$D" = "4:0" ]; then
  ok "(4) a report that fails on its way, or that DevStride calls stale, keeps its notes for the next one; a report DevStride answers with an error drops the notes it carried"
else bad "(4) a=$A b=$B c=$C d=$D"; fi

# (5) at most 60 entries a report, the newest; what was noted while a report was on its way stays
report beat a2   # DevStride answers that it keeps this session's activity
sa a2 <<'PY'
import json, os, sys
sys.path.insert(0, sys.argv[1])
import session_activity as a
assert a.recording(sys.argv[2])
with open(a.path(sys.argv[2], ".jsonl"), "w") as handle:
    for n in range(150):
        handle.write(json.dumps({"at": 1700000000000 + n, "kind": "tool", "tool": "Read", "text": "file-%d.ts" % n}) + "\n")
    handle.write("not json\n" + json.dumps({"at": 5, "kind": "reply", "text": "never sent"}) + "\n")
entries, lines = a.take(sys.argv[2])
assert len(entries) == 60 and lines == 152 and entries[0]["text"] == "file-90.ts" and entries[-1]["text"] == "file-149.ts", (len(entries), lines)
with open(a.path(sys.argv[2], ".jsonl"), "a") as handle:   # noted while the report was on its way
    handle.write(json.dumps({"at": 1700000000999, "kind": "turn-end"}) + "\n")
a.sent(sys.argv[2], lines)
assert a.take(sys.argv[2]) == ([{"at": 1700000000999, "kind": "turn-end"}], 1)
big = {"tool_name": "Bash", "tool_input": {"description": "x" * 160}}
for n in range(3000):
    a.note(sys.argv[2], "PostToolUse", big, None, now=1700000001 + n)
assert os.path.getsize(a.path(sys.argv[2], ".jsonl")) <= a.BUFFER_MAX, "the notes file is bounded"
entries, lines = a.take(sys.argv[2])
assert len(entries) == 2 and entries[1]["count"] == lines - 1, (len(entries), lines)
PY
A=$?; printf true > "$DS/record-activity"; report beat a2
B="$RC:$(noted a2):$(last activity | python3 -c 'import json,sys; e=json.load(sys.stdin); print(len(e), e[-1]["count"] > 1000)')"
if [ "$A" = 0 ] && [ "$B" = "0:0:2 True" ]; then
  ok "(5) a report carries the newest 60 entries and drops older ones; notes written while it was on its way stay for the next; a line this plugin did not write is never sent; the notes file stops growing at its limit"
else bad "(5) a=$A b=$B"; fi

# (6) noting stops, and what was noted goes, when DevStride stops keeping it, when the session is another member's, and at its end
note a2 PostToolUse Grep '{}'; printf false > "$DS/record-activity"; report beat a2
A="$RC:$(ls "$NOTES" | grep -c '^a2\.'):$(last activity | python3 -c 'import json,sys; print("/".join("%s %s" % (e["kind"], e["tool"]) for e in json.load(sys.stdin)))')"
printf true > "$DS/record-activity"; report beat a3; note a3 PostToolUse Grep '{}'
printf not-owner > "$DS/presence-outcome"; report beat a3; B="$RC:$(ls "$NOTES" | grep -c '^a3\.')"; rm -f "$DS/presence-outcome"
report beat a4; note a4 PostToolUse Grep '{}'; note a4 Stop; report end a4
C="$RC:$(ls "$NOTES" | grep -c '^a4\.'):$(last event):$(last activity | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')"
if [ "$A" = "0:0:tool Grep" ] \
   && [ "$B" = "0:0" ] && [ "$C" = '0:0:"end":2' ]; then
  ok "(6) an answer that DevStride keeps none, an answer that the session is another member's, and the session's end each switch noting off and remove the notes; an end carries the last of them"
else bad "(6) a=$A b=$B c=$C"; fi

# (7) the hook itself: a tool call that finished and a turn that ended are noted with no report sent,
# and a session whose activity is not kept notes nothing
mkdir -p "$WORK/hookrepo/.claude"; git -C "$WORK/hookrepo" init -q -b main 2>/dev/null
printf '{"presence":{"command":"true","intervalMinutes":5}}' > "$WORK/hookrepo/.claude/ds-config.json"
TOP="$(cd "$WORK/hookrepo" && pwd -P)"; : > "$TOP/readme.md"
seed() { # seed SESSION — a record as a session that already reported has, sent a moment ago
  python3 - "$XDG_CACHE_HOME/devstride-plugin/presence" "$1" "$TOP" <<'PY'
import json, os, sys, time
os.makedirs(sys.argv[1], mode=0o700, exist_ok=True)
record = {"schema": 1, "top": sys.argv[3], "dir": sys.argv[3], "state": "working", "reported": "working",
          "sent": time.time(), "owner": 0, "id": "abc123abc123", "mode": "command"}
json.dump(record, open(os.path.join(sys.argv[1], sys.argv[2] + ".json"), "w"))
PY
}
fire() { # fire EVENT SESSION EXTRA-JSON — the hook as Claude Code runs it; prints what it printed
  python3 -c 'import json,sys; p={"hook_event_name":sys.argv[1],"session_id":sys.argv[2],"cwd":sys.argv[3]}; p.update(json.loads(sys.argv[4] or "{}")); print(json.dumps(p))' \
    "$1" "$2" "$TOP" "${3:-}" | python3 "$HOOK" hook
}
seed h1; seed h2
sa h1 <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
O1="$(fire PostToolUse h1 "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$TOP/readme.md\"},\"tool_response\":\"FILE BODY\"}")"
O2="$(fire PostToolUseFailure h1 '{"tool_name":"Bash","tool_input":{"command":"exit 3","description":"Check the build"},"error":"FAILED OUTPUT"}')"
O3="$(fire Stop h1 '{"last_assistant_message":"THE REPLY"}')"
fire PostToolUse h2 '{"tool_name":"Bash","tool_input":{"description":"Not kept"}}' >/dev/null
GOT="$(python3 -c '
import json, sys
print("|".join("%s/%s/%s" % (e["kind"], e.get("tool", "-"), e.get("text", "-")) for e in map(json.loads, open(sys.argv[1]))))' "$NOTES/h1.jsonl" 2>/dev/null)"
# a description the 160-character cut would split inside a password: the hook itself withholds it before it is kept
LONG="Push the build to $(printf 'a%.0s' $(seq 118)) https://deploy:s3cretPassw0rdValue1234567890@git.example.com/repo.git now"
O4="$(fire PostToolUse h1 "{\"tool_name\":\"Bash\",\"tool_input\":{\"description\":\"$LONG\"}}")"
if [ -z "$O1$O2$O3$O4" ] && [ "$GOT" = "tool/Read/readme.md|tool/Bash/Check the build|turn-end/-/-" ] && [ "$(noted h2)" = 0 ] \
   && [ "$(noted h1)" = 4 ] && [ "$(tail -1 "$NOTES/h1.jsonl" | grep -c 'Push the build to a.*\[withheld\]')" = 1 ] \
   && ! grep -rqF -e "FILE BODY" -e "FAILED OUTPUT" -e "THE REPLY" -e "exit 3" -e s3cret "$NOTES"; then
  ok "(7) the hook notes a tool call that finished or failed and a turn that ended, prints nothing, and keeps no output, reply or command, nor half of a password a long description's cut would split; a session whose activity is not kept notes nothing"
else bad "(7) out=[$O1$O2$O3$O4] got=$GOT h1=$(noted h1) h2=$(noted h2)"; fi

# (8) the notes are owner-only files in an owner-only directory, and old ones are pruned at a new session's start
MODES="$(python3 -c '
import os, stat, sys
d = sys.argv[1]
print(oct(stat.S_IMODE(os.stat(d).st_mode)), " ".join(sorted(set(oct(stat.S_IMODE(os.stat(os.path.join(d, n)).st_mode)) for n in os.listdir(d)))))' "$NOTES")"
sa "$NOTES" <<'PY'
import os, sys, time
sys.path.insert(0, sys.argv[1])
import session_activity as a
for sid in ("old1", "mine"):
    a.switch_on(sid)
    for suffix in (".on",):
        os.utime(a.path(sid, suffix), (time.time() - 8 * 86400,) * 2)
a.prune(keep="mine")
assert not os.path.exists(a.path("old1", ".on")) and os.path.exists(a.path("mine", ".on"))
assert a.recording("../x") is False and a.take("../x") == ([], 0)
PY
A=$?
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) MODES="0o700 0o600" ;; esac   # Windows reports no mode bits
if [ "$MODES" = "0o700 0o600" ] && [ "$A" = 0 ]; then
  ok "(8) the notes are owner-only files in an owner-only directory; another session's files untouched for 7 days are pruned, this session's are kept; a session id that is not one names no file"
else bad "(8) modes=$MODES a=$A"; fi

# (9) noting belongs to the organization whose answer switched it on: a report made with another
# organization's key removes the notes unsent, and carries none until that organization answers for itself
printf true > "$DS/record-activity"; report beat b1
note b1 PostToolUse Skill '{"skill":"devstride:first-organization"}' "$WORK/repo"; A="$(noted b1)"
SENT="$(wc -l < "$DS/presence.jsonl" | tr -d ' ')"
DEVSTRIDE_ORG_ID=org-other report beat b1   # the session now reports with another organization's key
B="$RC:$(ls "$NOTES" | grep -c '^b1\.'):$(($(wc -l < "$DS/presence.jsonl" | tr -d ' ') - SENT))"
sa b2 <<'PY'   # the same on a report that arrives: noting switched on by another organization's answer
import sys
sys.path.insert(0, sys.argv[1])
import session_activity as a
a.switch_on(sys.argv[2], "another-organization")
assert a.granted_by(sys.argv[2]) == "another-organization" and a.granted_by("b9") == ""
PY
C="$?"; note b2 PostToolUse Skill '{"skill":"devstride:first-organization"}' "$WORK/repo"; C="$C:$(noted b2)"
report beat b2; D="$RC:$(last activity):$(noted b2):$([ -e "$NOTES/b2.on" ] && echo on || echo off)"
note b2 PostToolUse Skill '{"skill":"devstride:second-organization"}' "$WORK/repo"; report beat b2
E="$RC:$(last activity | python3 -c 'import json,sys; print("/".join(e["text"] for e in json.load(sys.stdin)))')"
if [ "$A" = 1 ] && [ "$B" = "3:0:0" ] && [ "$C" = "0:1" ] && [ "$D" = '0:"-":0:on' ] && [ "$E" = "0:devstride:second-organization" ] \
   && ! grep -qF devstride:first-organization "$DS/presence.jsonl"; then
  ok "(9) notes taken while one organization keeps a session's activity are removed unsent when the session reports with another organization's key, refused or recorded; that report carries none, and the next carries only what was noted after the new organization's own answer"
else bad "(9) a=$A b=$B c=$C d=$D e=$E"; fi

# (10) an end removes the notes even when its report does not run, and a session a repository's own command reports keeps none
python3 - "$XDG_CACHE_HOME/devstride-plugin/presence" "$TOP" "$WORK/dir" <<'PY'
import json, os, sys, time
folder, top, plain = sys.argv[1:4]
for sid, extra in (("e1", {"top": None, "dir": plain, "mode": "builtin", "quiet": time.time() + 600}),   # the server refused a moment ago
                   ("e2", {"top": top, "dir": top, "mode": "command"})):
    record = dict({"schema": 1, "state": "working", "reported": "working", "sent": time.time(), "owner": 0, "id": "abc123abc123"}, **extra)
    json.dump(record, open(os.path.join(folder, sid + ".json"), "w"))
PY
for s in e1 e2; do
  sa "$s" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
  note "$s" PostToolUse Grep '{}'
done
A="$(noted e1):$(noted e2)"; SENT="$(wc -l < "$DS/presence.jsonl" | tr -d ' ')"
python3 "$HOOK" send end ended e1 abc123abc123 1 1700000000000; python3 "$HOOK" send beat working e2 abc123abc123 1 1700000000000
B="$(ls "$NOTES" | grep -c '^e[12]\.'):$(($(wc -l < "$DS/presence.jsonl" | tr -d ' ') - SENT))"
note e2 PostToolUse Grep '{}'; C="$(noted e2)"
if [ "$A" = "1:1" ] && [ "$B" = "0:0" ] && [ "$C" = 0 ]; then
  ok "(10) a session's end removes its notes and switches noting off though its last report was not sent; a report a repository's own command makes does the same, so such a session notes nothing"
else bad "(10) a=$A b=$B c=$C"; fi

# (11) a notes file or directory that was already there, open to other users, is made owner-only again
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) ok "(11) skipped: Windows reports no mode bits" ;;
  *)
    sa p1 <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
    : > "$NOTES/p1.jsonl"; chmod 644 "$NOTES/p1.jsonl"; note p1 PostToolUse Grep '{}'
    A="$(noted p1):$(python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)))' "$NOTES/p1.jsonl")"
    chmod 755 "$NOTES"
    sa p2 <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
    B="$(python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)))' "$NOTES")"
    if [ "$A" = "1:0o600" ] && [ "$B" = "0o700" ]; then
      ok "(11) a notes file left readable by other users is owner-only again at the next note, and a notes directory at the next switch on"
    else bad "(11) a=$A b=$B"; fi ;;
esac

# (12) no file the notes left and no report body holds the key, the secret or the organization id
if ! grep -rqF -e "$KEY" -e "$SECRET" -e "$ORG" "$XDG_CACHE_HOME" 2>/dev/null && ! grep -qF -e "$SECRET" -e "$ORG" "$DS/presence.jsonl"; then
  ok "(12) no notes file and no report body holds the key, the secret or the organization id"
else bad "(12) a secret leaked"; fi

# (13) where reporting is switched off the hook notes nothing, though the session still shows under the
# place it came from; and a file path too long to send whole has an address withheld before it is cut
mkdir -p "$WORK/offrepo/.claude"; git -C "$WORK/offrepo" init -q -b main 2>/dev/null
printf '{"presence":null}' > "$WORK/offrepo/.claude/ds-config.json"
OFF="$(cd "$WORK/offrepo" && pwd -P)"; : > "$OFF/private-plan.md"
seed h3
sa h3 <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PostToolUse","session_id":"h3","cwd":sys.argv[1],"tool_name":"Read","tool_input":{"file_path":sys.argv[1]+"/private-plan.md"}}))' \
  "$OFF" | python3 "$HOOK" hook >/dev/null
A="$(noted h3)"
fire PostToolUse h3 "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$TOP/readme.md\"}}" >/dev/null
B="$(noted h3)"
C="$(sa "$TOP" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity as a
top = sys.argv[2]
path = top + "/" + "d" * 140 + "/jane@customer-example.com/notes.md"   # the cut falls inside the address
text = a.describe("Read", {"file_path": path}, top) or ""
print("clean" if "jane@" not in text and len(text) <= a.TEXT_MAX and text.startswith("ddd") else "LEAK " + text)
PY
)"
if [ "$A" = 0 ] && [ "$B" = 1 ] && ! grep -rqF "private-plan" "$NOTES" && [ "$C" = clean ]; then
  ok "(13) a tool call in a place where reporting is switched off is not noted, and one back where it is on is; a long file path has an e-mail address withheld before it is cut"
else bad "(13) off=$A on=$B path=$C"; fi

# (14) a session that moves to another repository leaves its notes behind: what was noted in the first,
# and the note the move's own event made, are removed, and nothing more is noted until DevStride answers again
mkdir -p "$WORK/hookrepo2/.claude"; git -C "$WORK/hookrepo2" init -q -b main 2>/dev/null
printf '{"presence":{"command":"true","intervalMinutes":5}}' > "$WORK/hookrepo2/.claude/ds-config.json"
TOP2="$(cd "$WORK/hookrepo2" && pwd -P)"; : > "$TOP2/other.md"
seed h4
sa h4 <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
fire PostToolUse h4 "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$TOP/readme.md\"}}" >/dev/null
A="$(noted h4)"
there() { # there TOOL-INPUT-JSON — a tool call of h4 that finished in the second repository
  python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PostToolUse","session_id":"h4","cwd":sys.argv[1],"tool_name":"Read","tool_input":json.loads(sys.argv[2])}))' \
    "$TOP2" "$1" | python3 "$HOOK" hook >/dev/null
}
there "{\"file_path\":\"$TOP2/other.md\"}"
B="$(ls "$NOTES" | grep -c '^h4\.')"
there "{\"file_path\":\"$TOP2/other.md\"}"; C="$(noted h4)"
if [ "$A" = 1 ] && [ "$B" = 0 ] && [ "$C" = 0 ]; then
  ok "(14) a session that moves to another repository has its notes removed, the move's own included, and notes nothing more until DevStride answers again"
else bad "(14) first=$A after-move=$B later=$C"; fi

# (15) outside any repository each directory may be connected to another organization: a session that
# works in a second one and comes back takes no note from either until DevStride answers again
PLAIN="$WORK/plain"; mkdir -p "$PLAIN/a" "$PLAIN/b"; PA="$(cd "$PLAIN/a" && pwd -P)"; PB="$(cd "$PLAIN/b" && pwd -P)"
: > "$PA/one.md"; : > "$PB/two.md"
plain() { # plain SESSION DIRECTORY FILE [CLAUDE_PID] — a Read of that session that finished in that directory
  python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PostToolUse","session_id":sys.argv[1],"cwd":sys.argv[2],"tool_name":"Read","tool_input":{"file_path":sys.argv[3]}}))' \
    "$1" "$2" "$3" | env ${4:+CLAUDE_PID="$4"} python3 "$HOOK" hook >/dev/null
}
record() { # record SESSION DIRECTORY OWNER-PID — a record as a session outside a repository has, sent a moment ago
  python3 - "$XDG_CACHE_HOME/devstride-plugin/presence" "$1" "$2" "$3" <<'PY'
import json, os, sys, time
os.makedirs(sys.argv[1], mode=0o700, exist_ok=True)
record = {"schema": 1, "top": None, "dir": sys.argv[3], "state": "working", "reported": "working",
          "sent": time.time(), "owner": int(sys.argv[4]), "id": "abc123abc123", "mode": "builtin"}
json.dump(record, open(os.path.join(sys.argv[1], sys.argv[2] + ".json"), "w"))
PY
}
on() { sa "$1" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
}
record h5 "$PA" 0; on h5
plain h5 "$PA" "$PA/one.md"; A="$(noted h5)"
plain h5 "$PB" "$PB/two.md"; B="$(ls "$NOTES" | grep -c '^h5\.')"
plain h5 "$PA" "$PA/one.md"; C="$(noted h5)"
if [ "$A" = 1 ] && [ "$B" = 0 ] && [ "$C" = 0 ]; then
  ok "(15) outside a repository, a session that moves to another directory has its notes removed and notes nothing more until DevStride answers again"
else bad "(15) first=$A after-move=$B back=$C"; fi

# (16) a tool call that finishes in a process the session has left behind (it was resumed in another
# one, which is still running) is not noted; the same call from the process that holds the session is
sleep 60 & HOLDER=$!; echo "$HOLDER" >> "$WORK/pids"
record h6 "$PA" "$HOLDER"; on h6
plain h6 "$PA" "$PA/one.md" 1; A="$(noted h6)"
plain h6 "$PA" "$PA/one.md" "$HOLDER"; B="$(noted h6)"
kill "$HOLDER" 2>/dev/null; wait "$HOLDER" 2>/dev/null
if [ "$A" = 0 ] && [ "$B" = 1 ]; then
  ok "(16) a tool call from a process the session has left behind is not noted; one from the process that holds it is"
else bad "(16) left-behind=$A holder=$B"; fi

# (17) a place that reports to another organization than the one whose answer switched noting on (a
# directory with a connection of its own, inside the same repository; stood in for here by the
# organization in the environment) takes no note, and the hook leaves what was noted before alone
seed h7
sa h7 <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import session_activity
session_activity.switch_on(sys.argv[2], session_activity.holder_of("org-55e0"))
PY
READ="{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$TOP/readme.md\"}}"
fire PostToolUse h7 "$READ" >/dev/null; A="$(noted h7)"
DEVSTRIDE_ORG_ID=org-other fire PostToolUse h7 "$READ" >/dev/null; B="$(noted h7)"
fire PostToolUse h7 "$READ" >/dev/null; C="$(noted h7)"
if [ "$A" = 1 ] && [ "$B" = 1 ] && [ "$C" = 2 ]; then
  ok "(17) a tool call in a place that reports to another organization is not noted; one in a place of the organization that keeps the notes is"
else bad "(17) first=$A other-organization=$B back=$C"; fi

exit $FAIL
