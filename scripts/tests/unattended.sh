#!/bin/bash
# scripts/tests/unattended.sh — skills/run-workflow/scripts/unattended.py run, end to end, against a
# fake `claude` (scripts/tests/fixtures/fake-claude.py, which starts real step-runner runs as its own
# session) and a fake DevStride (scripts/tests/fixtures/clearance/fake-devstride.py). A throwaway
# HOME and cache: a maintainer's real key, sessions and runs are never read.
#
#   bash scripts/tests/unattended.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
cleanup() { [ -f "$WORK/pids" ] && while read -r p; do kill "$p" 2>/dev/null; done < "$WORK/pids"; rm -rf "$WORK"; }
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$WORK/bin" "$WORK/ds"
printf '[user]\n\tname = t\n\temail = t@t\n' > "$GIT_CONFIG_GLOBAL"
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL DEVSTRIDE_PRESENCE \
      DEVSTRIDE_SESSION CLAUDE_PID DEVSTRIDE_WORKFLOWS DEVSTRIDE_UNATTENDED CLAUDE_PLUGIN_ROOT CLAUDECODE
FAKE_DS_KEY=test-key FAKE_DS_SECRET=test-secret FAKE_DS_ORG=org-1 python3 "$ROOT/scripts/tests/fixtures/clearance/fake-devstride.py" "$WORK/ds" >/dev/null 2>&1 &
echo "$!" >> "$WORK/pids"; disown
n=0; until [ -s "$WORK/ds/port" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done
printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$ROOT/scripts/tests/fixtures/fake-claude.py" > "$WORK/bin/claude"
chmod +x "$WORK/bin/claude"

python3 - "$ROOT" "$WORK" <<'PY'
import hashlib, json, os, signal, subprocess, sys, time, uuid

ROOT, WORK = sys.argv[1], sys.argv[2]
LAUNCHER = os.path.join(ROOT, "skills/run-workflow/scripts/unattended.py")
DS = os.path.join(WORK, "ds")
URL = "http://127.0.0.1:%s" % open(os.path.join(DS, "port")).read().strip()
FAIL = []
made = [0]


def check(label, good, detail=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))
    if not good:
        FAIL.append(label)


def checkout():
    made[0] += 1
    path = os.path.join(WORK, "repo-%d" % made[0])
    os.makedirs(path)
    subprocess.run(["git", "init", "-q", path], check=True)
    return os.path.realpath(path)


def env(**change):
    base = dict(os.environ, PATH=os.path.join(WORK, "bin") + os.pathsep + os.environ["PATH"],
                DEVSTRIDE_API_KEY="test-key", DEVSTRIDE_API_SECRET="test-secret", DEVSTRIDE_ORG_ID="org-1",
                DEVSTRIDE_PLUGIN_TEST_URL=URL, FAKE_CLAUDE_LOG=os.path.join(WORK, "claude.log"),
                CLAUDE_CODE_SESSION_ID="outer-session", CLAUDE_PLUGIN_ROOT="/elsewhere", CLAUDECODE="1",
                DEVSTRIDE_SUPERVISED_ORG_ID="org-supervised")
    for key, value in change.items():
        if value is None:
            base.pop(key, None)
        else:
            base[key] = value
    return base


def script(document):
    made[0] += 1
    path = os.path.join(WORK, "script-%d.json" % made[0])
    json.dump(document, open(path, "w"))
    return path


def control(name, value):
    path = os.path.join(DS, name)
    if value is None:
        if os.path.exists(path):
            os.unlink(path)
    else:
        open(path, "w").write(value)


def launch(turns=None, args=None, launcher=LAUNCHER, cwd=None, document=None, target=("build", "I123"), **change):
    cwd = cwd or checkout()
    if os.path.exists(os.path.join(WORK, "claude.log")):
        os.unlink(os.path.join(WORK, "claude.log"))
    e = env(FAKE_CLAUDE_SCRIPT=script(document or {"turns": turns or []}), **change)
    argv = [sys.executable, "-B", launcher, "run", "--workflow", target[0]] + (["--item", target[1]] if target[1] else []) \
        + ["--cwd", cwd] + (args or [])
    done = subprocess.run(argv, capture_output=True, text=True, env=e, cwd=cwd, timeout=180)
    lines = [json.loads(line) for line in done.stdout.splitlines() if line.strip()]
    return done.returncode, lines, done.stderr, cwd


def claude_log():
    path = os.path.join(WORK, "claude.log")
    return [json.loads(line) for line in open(path)] if os.path.exists(path) else []


def by(lines, event):
    return [line for line in lines if line.get("event") == event]


def refused(result, code):
    rc, lines, err, _ = result
    return rc == 2 and lines == [] and len(err.strip().splitlines()) == 1 and err.startswith("unattended: %s: " % code)


# --- refusals: exit 2, one line on standard error, nothing on standard output --------------------
done = subprocess.run([sys.executable, "-B", LAUNCHER], capture_output=True, text=True)
check("no command prints usage and exits 2", done.returncode == 2 and "usage" in done.stderr and done.stdout == "", done)
for label, args, code in (("an item that is not an item number", ["--item", "123"], "bad-request"),
                          ("an unknown flag", ["--nope", "x"], "bad-request"),
                          ("a session id that is not a UUID", ["--session-id", "abc"], "bad-request"),
                          ("a working folder that does not exist", ["--cwd", os.path.join(WORK, "nowhere")], "bad-request")):
    result = launch(args=args)
    check("refused %s: %s" % (code, label), refused(result, code), result)
rc_lines = subprocess.run([sys.executable, "-B", LAUNCHER, "run", "--workflow", "plan", "--item", "I123"],
                          capture_output=True, text=True, env=env())
check("refused no-workflow: a workflow with no entry", rc_lines.returncode == 2 and rc_lines.stderr.startswith("unattended: no-workflow: "), rc_lines)
result = launch(target=("release", "I123"))
check("refused bad-request: a release takes no --item (it runs for the repository)",
      refused(result, "bad-request") and "takes no --item" in result[2], result)
check("refused no-claude: claude is not on the search path",
      refused(launch(PATH=os.path.dirname(sys.executable) + os.pathsep + "/usr/bin" + os.pathsep + "/bin"), "no-claude"))
check("refused claude-too-old: before the first version that refuses every prompt",
      refused(launch(FAKE_CLAUDE_VERSION="2.1.258"), "claude-too-old"))
result = launch(DEVSTRIDE_API_KEY=None, DEVSTRIDE_API_SECRET=None, DEVSTRIDE_ORG_ID=None)
check("refused cannot-report: no key, so nothing would show on the Fleet", refused(result, "cannot-report"), result)
result = launch(DEVSTRIDE_WORKFLOWS="0")
check("refused cannot-report: the run's history is switched off", refused(result, "cannot-report") and "history-off" in result[2], result)
result = launch(DEVSTRIDE_UNATTENDED="1")
check("refused nested: a session with nobody at the terminal never starts another", refused(result, "nested"), result)
done = subprocess.run([sys.executable, "-B", LAUNCHER, "probe"], capture_output=True, text=True, env=env(DEVSTRIDE_UNATTENDED="1"))
check("... nor runs the probe, which spends money", done.returncode == 2 and done.stderr.startswith("unattended: nested: "), done)
check("nothing started for any refusal", claude_log() == [] or all("--version" in entry["argv"] for entry in claude_log()), claude_log())

# The organization's workflow: governs when it is whole and sound, and must carry its own block.
build = json.load(open(os.path.join(ROOT, "workflows/build.json")))
canon = lambda d: hashlib.sha256(json.dumps(d, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()


def org_match(definition, **change):
    match = {"workflowId": "wf-ours", "name": "Our build", "version": 4, "startsWhen": "item-picked-up",
             "hash": canon(definition), "definition": definition}
    match.update(change)
    return json.dumps({"match": match})


ours = dict(build, unattended={"allowedTools": ["Edit", "Bash(npm test *)"], "maxTurns": 50, "maxBudgetUsd": 5, "maxMinutes": 60})
control("workflow-for-item", org_match({k: v for k, v in ours.items() if k != "unattended"}))
check("refused no-unattended-block: the organization's workflow has none, so the built-in's tools are never used",
      refused(launch(), "no-unattended-block"))
control("workflow-for-item", org_match(dict(ours, unattended=dict(ours["unattended"], allowedTools=["Edit", "-x"]))))
result = launch()
check("refused bad-unattended-block, naming the first faulty path", refused(result, "bad-unattended-block")
      and "unattended.allowedTools[1]" in result[2], result)

control("workflow-for-item", org_match(ours))
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {}}]])
started = (by(lines, "started") or [{}])[0]
RUNTIME = ["Read(/%s/**)" % ROOT, "Bash(%s/*)" % ROOT, "Bash(\"%s/*)" % ROOT, "Bash(sleep *)",
           "mcp__plugin_devstride_devstride__get_work_type_hierarchy", "mcp__devstride__get_work_type_hierarchy",
           "mcp__plugin_devstride_devstride__list_behaviors", "mcp__devstride__list_behaviors",
           "PushNotification"]
check("the organization's sound workflow governs: its name, version and tools, then the launcher's own (the plugin "
      "folder read, its scripts by their path, sleep, the work-type hierarchy and behaviors lookups, a notice)",
      started.get("workflow") == {"id": "wf-ours", "name": "Our build", "version": 4, "source": "organization", "fallback": None}
      and started.get("allowedTools") == ["Edit", "Bash(npm test *)"] + RUNTIME
      and started.get("limits") == {"maxTurns": 50, "maxBudgetUsd": 5, "maxMinutes": 60}, started)
asked = [json.loads(line) for line in open(os.path.join(DS, "workflow-for-item.jsonl"))][-1]
check("the workflow is asked for as a session asks: the item, its trigger, the definition included, no repository when there is none",
      asked == {"itemNumber": "I123", "trigger": "item-picked-up", "includeDefinition": True}, asked)
control("workflow-for-item", org_match(ours, hash="0" * 64))
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {}}]])
started = (by(lines, "started") or [{}])[0]
check("a workflow that fails its integrity check falls back to the built-in's block, saying why",
      (started.get("workflow") or {}).get("fallback") == "integrity" and (started.get("workflow") or {}).get("source") == "builtin", started)
control("workflow-for-item", None)

# --- the keyed connection alone -----------------------------------------------------------------
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {}}]], args=["--key-connection-only"],
                             DEVSTRIDE_SUPERVISED_ORG_ID="org-1")
started = (by(lines, "started") or [{}])[0]
OWN = "mcp__plugin_devstride_devstride"
check("--key-connection-only: no tool of the plugin's own signed-in connection is allowed, the keyed one's still are",
      rc == 0 and not any(rule.startswith(OWN) for rule in started.get("allowedTools") or [OWN])
      and "mcp__devstride__get_item" in started.get("allowedTools", []), (rc, started.get("allowedTools"), err))
check("... and that whole server is denied, last of the deny rules",
      (started.get("deniedTools") or [None])[-1] == OWN, (started.get("deniedTools") or [])[-3:])
log = claude_log()[-1]
given = [a.split("=", 1)[1] for a in log["argv"] if a.startswith("--mcp-config=")]
check("... and Claude Code is given one connection file and told to load no other server",
      "--strict-mcp-config" in log["argv"] and len(given) == 1, log["argv"])
check("... which holds the one server the folder's key resolves to: its address, key, secret and organization",
      log["mcpConfig"] == {"mcpServers": {"devstride": {"type": "http", "url": URL + "/mcp", "headers": {
          "x-devstride-api-key": "test-key", "x-devstride-api-secret": "test-secret",
          "x-devstride-organization-id": "org-1"}}}}, log["mcpConfig"])
check("... in a folder of its own, outside the session's folders, removed when the run ends",
      given and not os.path.exists(os.path.dirname(given[0]))
      and not any(a == "--add-dir=%s" % os.path.dirname(given[0]) for a in log["argv"]), given)
result = launch([[{"start": True}]], args=["--key-connection-only"])
check("refused organization-unconfirmed, no session started: the key is for another organization than the starting program names",
      refused(result, "organization-unconfirmed") and not claude_log(), result)
import importlib.util
spec = importlib.util.spec_from_file_location("unattended_under_test", LAUNCHER)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
bare = {"HOME": os.path.join(WORK, "no-home"), "CLAUDE_CONFIG_DIR": os.path.join(WORK, "no-config"),
        "DEVSTRIDE_PLUGIN_TEST_URL": URL, "DEVSTRIDE_SUPERVISED_ORG_ID": "org-1"}
try:
    module.keyed_connection(checkout(), bare)
    code = None
except module.Refusal as refusal:
    code = refusal.code
check("a folder that resolves no key at all is refused organization-unconfirmed, and no file is written", code == "organization-unconfirmed", code)
# A run DevStride holds for a person (an approval, a step done by hand) is not in the session's run
# list, only found by its item: the session ends waiting for that person, never failed.
saved = (module.runner, module.helper)
module.helper = lambda name: type("H", (), {"read": staticmethod(lambda sid: False)})()
module.runner = lambda command, request, env, cwd: (
    {"runs": []} if request.get("all") else {"runId": "r" * 32, "state": "waiting"})
ended = module.after_end("s-1", "I123", None, {}, checkout())
module.runner, module.helper = saved
check("a session that ends at a run DevStride holds for a person ends waiting, with that reason",
      ended[:2] == ("waiting", "r" * 32) and ended[3] == module.WAITING_IN_DEVSTRIDE, ended)
told = module.results().next_for("waiting", None, ended[4])
check("... and its result says a person acts next, never that no run was opened",
      (ended[4] or {}).get("runState") == "waiting" and (ended[4] or {}).get("run") == "r" * 32
      and told["action"] == "needs-person" and "No run was opened" not in told["reason"]
      and "DevStride" in told["reason"], (ended, told))
result = launch([[{"start": True}]], args=["--key-connection-only", "--sign-in-connection-only"])
check("refused bad-request: both connections asked for at once", refused(result, "bad-request"), result)
sys.path.insert(0, os.path.join(ROOT, "skills/build-item/scripts"))
import reporter_credential as store  # noqa: E402
store.write({"apiKey": "k-machine", "secret": "ab" * 32, "organizationId": "org-supervised", "organizationSlug": "sup",
             "username": "pat", "machine": "test-box", "machineId": "machine-1", "ownerHasOtherOrganizations": False,
             "checkedAt": 4102444800})
said = os.path.join(WORK, "messages.log")
WHO = lambda org="org-supervised", username="pat": [{"whoami": {"org": org, "username": username}}, {"text": "done"},  # noqa: E731
                                                    {"result": {}}]
if os.path.exists(said):
    os.unlink(said)
rc, lines, err, cwd = launch([WHO(), [{"start": True}, {"finish": True}, {"result": {}}]], args=["--sign-in-connection-only"],
                             FAKE_CLAUDE_MESSAGES=said)
started = (by(lines, "started") or [{}])[0]
log = claude_log()[-1]
check("--sign-in-connection-only: no tool of a server named devstride is allowed, the plugin's own still are, that server is denied",
      rc == 0 and not any(rule.startswith("mcp__devstride") for rule in started.get("allowedTools") or ["mcp__devstride"])
      and OWN + "__get_item" in started.get("allowedTools", []) and (started.get("deniedTools") or [None])[-1] == "mcp__devstride"
      and "--strict-mcp-config" not in log["argv"], (rc, started.get("deniedTools", [])[-2:], err))
sent = [json.loads(line) for line in open(said)] if os.path.exists(said) else []
check("... its first turn is one identity call, and the item is named only once that named this organization and "
      "the person who enrolled this machine there", len(sent) == 2 and "whoami" in sent[0] and "I123" not in sent[0]
      and sent[1] == "/devstride:build-item I123" and lines[-1].get("outcome") == "finished", (sent, lines[-1:]))
check("... the identity call is allowed whatever the workflow lists", OWN + "__whoami" in started.get("allowedTools", []))
appended = [a for a in log["argv"] if a.startswith("--append-system-prompt=")]
check("... the rules name the message that gives the work, never the first message, which here is the identity check",
      appended and "first message" not in appended[0] and "the message that gives you your work" in appended[0]
      and "When the run that message opened has finished" in appended[0], appended[:1])
check("... and the identity check says it is not the work, which follows in the next message",
      sent and "your work follows in the next message" in sent[0], sent[:1])
for label, who in (("another organization", WHO(org="org-other")), ("another person in this organization", WHO(username="bob")),
                   ("nothing at all", [{"text": "I cannot reach DevStride."}, {"result": {}}])):
    if os.path.exists(said):
        os.unlink(said)
    rc, lines, err, cwd = launch([who, [{"start": True}, {"finish": True}, {"result": {}}]],
                                 args=["--sign-in-connection-only"], FAKE_CLAUDE_MESSAGES=said)
    sent = [json.loads(line) for line in open(said)] if os.path.exists(said) else []
    ended = (by(lines, "ended") or [{}])[-1]
    check("--sign-in-connection-only, whoami naming %s: refused organization-unconfirmed before any item text is sent" % label,
          not by(lines, "started") and ended.get("organizationUnconfirmed") is True and len(sent) == 1
          and not any("I123" in text for text in sent), (sent, lines, err))
# A record an earlier whoami of the session left (a resumed session has one) never confirms it: only
# a whoami called in this identity turn does.
stale = str(uuid.uuid4())
store.note_session_org(stale, "org-supervised", "sup", "pat")
if os.path.exists(said):
    os.unlink(said)
rc, lines, err, cwd = launch([[{"text": "I cannot reach DevStride."}, {"result": {}}],
                              [{"start": True}, {"finish": True}, {"result": {}}]],
                             args=["--sign-in-connection-only", "--session-id", stale], FAKE_CLAUDE_MESSAGES=said)
sent = [json.loads(line) for line in open(said)] if os.path.exists(said) else []
ended = (by(lines, "ended") or [{}])[-1]
check("--sign-in-connection-only: what an earlier whoami of the session named does not confirm it; "
      "refused organization-unconfirmed with no item text sent",
      not by(lines, "started") and ended.get("organizationUnconfirmed") is True
      and not any("I123" in text for text in sent), (sent, lines, err))
# The organization's limits, carried by the start-run, govern a run that cannot ask for them (no key).
capped = {"workflowId": "wf-ours", "name": "Our build", "version": 4,
          "block": {"allowedTools": ["Edit"], "maxTurns": 50, "maxBudgetUsd": 3, "maxMinutes": 60}}
nokey = dict(DEVSTRIDE_API_KEY=None, DEVSTRIDE_API_SECRET=None, DEVSTRIDE_ORG_ID=None)
rc, lines, err, cwd = launch([WHO(), [{"start": True}, {"finish": True}, {"result": {}}]], args=["--sign-in-connection-only"],
                             DEVSTRIDE_RUN_UNATTENDED=json.dumps(capped), **nokey)
started = (by(lines, "started") or [{}])[0]
check("signed in with no key, the organization's limits the start-run carried govern: its workflow, its spend cap",
      started.get("workflow") == {"id": "wf-ours", "name": "Our build", "version": 4, "source": "organization", "fallback": None}
      and started.get("limits") == {"maxTurns": 50, "maxBudgetUsd": 3, "maxMinutes": 60}
      and started.get("allowedTools", [None])[0] == "Edit", (started, err))
check("... and the session itself is never handed them", "DEVSTRIDE_RUN_UNATTENDED" not in json.dumps(claude_log()[-1]))
rc, lines, err, cwd = launch([WHO(), [{"start": True}, {"finish": True}, {"result": {}}]], args=["--sign-in-connection-only"], **nokey)
started = (by(lines, "started") or [{}])[0]
check("... without them the built-in's block governs, as before", (started.get("workflow") or {}).get("source") == "builtin", started)
broken = dict(capped, block=dict(capped["block"], allowedTools=["Edit", "-x"]))
result = launch([WHO()], args=["--sign-in-connection-only"], DEVSTRIDE_RUN_UNATTENDED=json.dumps(broken), **nokey)
check("... and carried limits that are not a sound block are refused bad-unattended-block", refused(result, "bad-unattended-block"), result)
control("workflow-for-item", org_match(dict(ours, unattended=dict(ours["unattended"], maxBudgetUsd=4))))
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {}}]], DEVSTRIDE_RUN_UNATTENDED=json.dumps(capped))
started = (by(lines, "started") or [{}])[0]
check("with a key, the workflow DevStride sends now governs over what the start-run carried",
      (started.get("limits") or {}).get("maxBudgetUsd") == 4, started)
control("workflow-for-item", org_match(ours, hash="0" * 64))
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {}}]], DEVSTRIDE_RUN_UNATTENDED=json.dumps(capped))
started = (by(lines, "started") or [{}])[0]
check("a fetched workflow this launcher cannot use leaves the limits the start-run carried governing, never the built-in's",
      (started.get("workflow") or {}).get("source") == "organization"
      and started.get("limits") == {"maxTurns": 50, "maxBudgetUsd": 3, "maxMinutes": 60}, started)
control("workflow-for-item", None)
store.forget("org-supervised")
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {}}]])
started = (by(lines, "started") or [{}])[0]
log = claude_log()[-1]
check("with neither, both connections' tools are allowed, neither server is denied, and no connection file is given",
      OWN + "__get_item" in started.get("allowedTools", []) and OWN not in started.get("deniedTools", [])
      and "mcp__devstride" not in started.get("deniedTools", []) and "mcp__devstride__get_item" in started.get("allowedTools", [])
      and "--strict-mcp-config" not in log["argv"] and log["mcpConfig"] is None, started.get("deniedTools", [])[-2:])

# --- a run that finishes ------------------------------------------------------------------------
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {"num_turns": 7, "total_cost_usd": 1.5}}]])
events = [line["event"] for line in lines]
check("a finished run: started, then ended finished, exit 0", rc == 0 and events == ["started", "ended"]
      and lines[-1]["outcome"] == "finished" and lines[-1]["reason"] is None, (rc, lines, err))
started, ended = lines[0], lines[-1]
check("started names the session, the built-in workflow and why its block was used",
      started["name"] == "I123 Build" and started["workflow"]["source"] == "builtin" and started["workflow"]["fallback"] == "no-match"
      and started["workflow"]["version"] == build["version"] and started["signIn"] == "none" and started["cwd"] == cwd, started)
check("the plugin folder is put into every rule, and none still names it as a variable",
      not any("CLAUDE_PLUGIN_ROOT" in rule for rule in started["allowedTools"])
      and any(ROOT in rule for rule in started["allowedTools"]), started["allowedTools"][-5:])
check("ended carries the turns and cost seen, the minutes and the takeover command",
      ended["turns"] == 7 and ended["costUsd"] == 1.5 and ended["minutes"] == 0
      and ended["takeover"] == {"cwd": cwd, "command": "claude --resume %s" % started["sessionId"]}, ended)
check("every line has an event and a UTC time", all(line["at"].endswith("Z") for line in lines), lines)
log = claude_log()[-1]
argv = log["argv"]
check("Claude Code is started headless with every prompt refused",
      argv[:7] == ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--permission-prompts"]
      and "--permission-mode" in argv and argv[argv.index("--permission-mode") + 1] == "manual", argv[:12])
check("each value is --flag=value, and the allow rules come last",
      "--session-id=%s" % started["sessionId"] in argv and "--name=I123 Build" in argv and "--max-turns=%d" % build["unattended"]["maxTurns"] in argv
      and argv[argv.index("--allowedTools") + 1:] == started["allowedTools"], argv)
check("the appended rules name the message that gives the work (here the first), never the first message as such",
      any(a.startswith("--append-system-prompt=") and "the message that gives you your work" in a
          and "first message" not in a for a in argv), argv)
check("the appended rules say nobody is at the terminal and to start nothing else",
      any(a.startswith("--append-system-prompt=Nobody is at this terminal") and "do not pick another item" in a for a in argv), argv)
check("... and end with every allow rule the session was given, then every deny rule, one a line, so it can keep to them",
      any(a.startswith("--append-system-prompt=") and a.endswith("Allowed without asking:\n" + "\n".join(started["allowedTools"])
                                                                   + "\nNever allowed, whatever allows it:\n" + "\n".join(started["deniedTools"]))
          for a in argv), argv)
denied = started["deniedTools"]
check("the deny floor goes to Claude Code as deny rules, before the allow rules",
      argv[argv.index("--disallowedTools") + 1:argv.index("--allowedTools")] == denied, argv)
check("... it refuses a forced push, a skipped hook, a program or file git would run or write, a git option before the "
      "command, a script outside the plugin's folders and a second unattended session, each by the shortest start of its option",
      all(rule in denied for rule in ("Bash(git push * --force)", "Bash(git push * --force *)", "Bash(git push * -f *)",
                                      "Bash(git push * +*)", "Bash(git push * --m*)", "Bash(git push --pru*)", "Bash(git push * --e*)",
                                      "Bash(git rebase * --ex*)", "Bash(git ls-remote * --u*)",
                                      "Bash(git * --no-ve*)", "Bash(git * --upl*)", "Bash(git * --exe*)", "Bash(git * --output*)",
                                      "Bash(git -*)", "Bash(git rebase * -x*)", "Bash(git branch -f*)", "Bash(git commit * -n*)",
                                      "Bash(git config branch.* * *)", "Bash(git config * http.*)", "Bash(git config list*)",
                                      "Bash(git credential*)", "Bash(python3 */../*)", "Bash(python* *unattended.py*)",
                                      "Bash(*DEVSTRIDE_UNATTENDED=*)", "Bash(*unset DEVSTRIDE_UNATTENDED*)",
                                      "Bash(*-u DEVSTRIDE_UNATTENDED*)", "Bash(%s/*/../*)" % ROOT, "Bash(claude *)")), denied)
check("... the marker is refused only when set or cleared: a command that merely names it is not refused for that",
      "Bash(*DEVSTRIDE_UNATTENDED*)" not in denied, [r for r in denied if "UNATTENDED" in r])
check("... and no rule ends `:*`, which Claude Code reads as its older prefix form",
      not any(rule.endswith(":*)") for rule in denied), [r for r in denied if r.endswith(":*)")])
check("... and any edit or write of the checkout's Claude Code settings, the person's, or the installed plugin's own files",
      "Edit(/%s/.claude/**)" % cwd in denied and "Write(/%s/.claude/**)" % cwd in denied and "Write(~/.claude/**)" in denied
      and "Edit(/%s/**)" % ROOT in denied and "Write(/%s/**)" % ROOT in denied, denied)
check("... and never refuses what Build and Release run: a push to origin, a lease-checked push, deleting a branch here and on origin",
      not any(rule in denied for rule in ("Bash(git push origin *)", "Bash(git push *--force-with-lease*)",
                                          "Bash(git push * --delete *)", "Bash(git push * :**)", "Bash(git branch -d*)",
                                          "Bash(git branch -D*)")), denied)
scratch = next((a.split("=", 1)[1] for a in argv if a.startswith("--add-dir=")), "")
check("the session gets a folder of its own for the files it hands a script, named in its rules and removed at the end",
      os.path.basename(scratch).startswith("devstride-unattended-") and not os.path.exists(scratch)
      and any(a.startswith("--append-system-prompt=") and "< %s/" % scratch in a for a in argv), argv)
check("... and, in a plain checkout, no other folder", [a for a in argv if a.startswith("--add-dir=")] == ["--add-dir=" + scratch], argv)
main = checkout()
subprocess.run(["git", "-C", main, "-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-q",
                "--allow-empty", "-m", "init"], check=True)
linked = os.path.join(WORK, "linked-%d" % made[0])
subprocess.run(["git", "-C", main, "worktree", "add", "-q", linked, "-b", "linked"], check=True, capture_output=True)
launch([{"text": "Done."}], cwd=os.path.realpath(linked))
linked_argv = claude_log()[-1]["argv"]
check("a linked checkout's session may also read the repository's shared git folder, where receipts and ledgers live",
      "--add-dir=%s" % os.path.realpath(os.path.join(main, ".git")) in linked_argv, linked_argv)
check("the child's environment: names the session, marks it unattended, drops the outer session's markers, keeps the supervisor's",
      log["env"] == {"DEVSTRIDE_SESSION": "I123 Build", "DEVSTRIDE_UNATTENDED": "1", "CLAUDE_CODE_SESSION_ID": None,
                     "CLAUDE_PLUGIN_ROOT": None, "CLAUDECODE": None, "DEVSTRIDE_SUPERVISED_ORG_ID": "org-supervised"}, log["env"])

# --- a refusal ends the step and hands it back ------------------------------------------------
def handed_question():
    """What the newest run's handed-back step asks its person, as its step-answered event carries it
    (read from the run's outbox: this stand-in DevStride keeps no run history), or None."""
    folder = os.path.join(WORK, "cache", "devstride-plugin", "workflows")
    boxes = [os.path.join(folder, name) for name in os.listdir(folder) if name.endswith(".outbox.json")]
    events = json.load(open(max(boxes, key=os.path.getmtime)))["events"] if boxes else []
    answered = [event for event in events if event["type"] == "step-answered"
                and event["payload"].get("command", {}).get("name") == "hand-back"]
    return answered[-1]["payload"].get("question") if answered else "no hand-back"


def handed(turns, label, reason, denied=None, question=False, **extra):
    rc, lines, err, cwd = launch(turns, **extra)
    events = [line["event"] for line in lines]
    ended = lines[-1] if lines else {}
    want = ["started"] + (["denied"] if denied else []) + ["handed-back", "ended"]
    check(label, rc == 0 and events == want and ended.get("outcome") == "waiting" and ended.get("reason") == reason
          and ended.get("step") == "claim" and by(lines, "handed-back")[0]["reason"] == reason, (rc, lines, err))
    asked = handed_question()
    if isinstance(question, dict):
        check("... and the person is asked the session's last message: %s" % question["label"],
              isinstance(asked, dict) and asked.get("text") == question["text"] and asked.get("whole") is question["whole"],
              asked)
    else:
        check("... %s" % ("and the person is asked it as a question" if question else "and it is not filed as a question for the person"),
              (isinstance(asked, dict) and asked.get("text") == reason) if question else asked is None, asked)
    if denied:
        check("... the denied line names the tool only, never its input",
              by(lines, "denied")[0] == dict(by(lines, "denied")[0], tool="Bash", subagent=denied == "subagent")
              and "npm" not in json.dumps(by(lines, "denied")), by(lines, "denied"))
    return lines


lines = handed([[{"start": True}, {"deny": "NPM_TOKEN=x npm publish --otp 123456\nand more"}]],
               "a refused call ends the session now and hands the step back naming the tool and its program only",
               "Refused with nobody to ask: Bash: npm", denied="session")
check("... no argument of the refused command reaches the history", not any("123456" in json.dumps(line) or "NPM_TOKEN" in json.dumps(line)
                                                                           for line in lines), lines)
check("... the session was ended with a terminate signal", any(entry.get("terminated") for entry in claude_log()), claude_log())
lines = handed([[{"start": True}, {"deny": "AUTH=\"Bearer s3cretvalue\" curl https://example.test"}]],
               "a quoted value with spaces is read as the shell reads it: the program is named, never a word of the value",
               "Refused with nobody to ask: Bash: curl", denied="session")
check("... no word of the quoted value reaches the history", not any("s3cretvalue" in json.dumps(line) for line in lines), lines)
handed([[{"start": True}, {"deny": "TOKEN=\"s3cret unclosed curl x"}]],
       "a command the shell could not read names no program", "Refused with nobody to ask: Bash", denied="session")
handed([[{"start": True}, {"deny": "TOKEN=$( s3cretword ) curl x"}]],
       "a variable set from a command's output names no program: a word inside it is never shown",
       "Refused with nobody to ask: Bash", denied="session")
handed([[{"start": True}, {"deny": "git push --force", "subagent": True}]],
       "a subagent's refused call ends the step the same way", "Refused with nobody to ask: Bash: git", denied="subagent")
handed([[{"start": True}, {"deny-result": "/bin/rm -rf build"}]],
       "a refusal seen only in the result's list ends the step the same way", "Refused with nobody to ask: Bash: rm", denied="session")
handed([[{"start": True}, {"result": {"subtype": "error_max_turns", "is_error": True}}]],
       "the turn limit hands the step back", "Reached the turn limit (%d turns) with nobody to ask" % build["unattended"]["maxTurns"])
handed([[{"start": True}, {"result": {"subtype": "error_max_budget_usd", "is_error": True}}]],
       "the spend limit hands the step back", "Reached the spend limit ($%d) with nobody to ask" % build["unattended"]["maxBudgetUsd"])
handed([[{"start": True}, {"result": {"subtype": "error_during_execution", "is_error": True, "result": "Overloaded\nretry later"}}]],
       "an error result hands the step back with its first line", "The session ended on an error: Overloaded")
handed([[{"start": True}, {"text": "I could not find the spec.\nDetails follow."}, {"result": {}}]],
       "a turn that ends with the step still open hands it back with the first line of the last message",
       "The session ended its turn with this step still open: I could not find the spec.",
       question={"label": "all of it, its line breaks kept", "text": "I could not find the spec.\nDetails follow.",
                 "whole": True})
summary = "Built the parser and the tests pass.\n\nTwo ways to wire the importer remain.\n\nShould it read the v2 file format or the v1?"
handed([[{"start": True}, {"text": summary}, {"result": {}}]],
       "a session that opens with a summary and asks at the end hands its step back named by the first line",
       "The session ended its turn with this step still open: Built the parser and the tests pass.",
       question={"label": "its question at the end included", "text": summary, "whole": True})
handed([[{"start": True}, {"text": "Long report.\n" + "x" * 1500}, {"result": {}}]],
       "a last message longer than the tracker takes hands its step back the same way",
       "The session ended its turn with this step still open: Long report.",
       question={"label": "cut to 1,000 characters and marked not whole", "text": ("Long report.\n" + "x" * 1500)[:1000],
                 "whole": False})
handed([[{"start": True}, {"text": ["Built the parser.", "Should it read v2 or v1?"]}, {"result": {}}]],
       "a last message of several text blocks hands its step back named by its first line",
       "The session ended its turn with this step still open: Built the parser.",
       question={"label": "every text block of it", "text": "Built the parser.\n\nShould it read v2 or v1?", "whole": True})
handed([[{"start": True}, {"text": "An earlier message.", "message": "msg_1"}, {"text": "Built the parser.", "message": "msg_2"},
         {"text": "Should it read v2 or v1?", "message": "msg_2"}, {"result": {}}]],
       "a last message whose blocks Claude Code printed on lines of their own hands its step back the same way",
       "The session ended its turn with this step still open: Built the parser.",
       question={"label": "its blocks joined, an earlier message's left out",
                 "text": "Built the parser.\n\nShould it read v2 or v1?", "whole": True})
handed([[{"start": True}, {"exit": 3}]],
       "a process that ends by itself with the step open hands it back with its exit code",
       "The session's process ended (exit code 3) with this step still open")

rc, lines, err, cwd = launch([[{"start": True}, {"background": True}, {"result": {"total_cost_usd": 0.5}},
                               {"sleep": 1}, {"finish": True}, {"result": {"total_cost_usd": 0.75}}]])
check("a turn that left work running in the background keeps the session open until its next result",
      [line["event"] for line in lines] == ["started", "ended"] and lines[-1]["outcome"] == "finished", (lines, err))
check("... and the spend reported is the session's own total, which each result already carries, never a sum of them",
      lines[-1]["costUsd"] == 0.75, lines[-1])
rc, lines, err, cwd = launch([[{"result": {}}]])
check("a session that never opened its run ends as failed, with the fixed reason",
      lines[-1]["outcome"] == "failed" and lines[-1]["reason"] == "The session ended without its run reaching an end or a person"
      and not by(lines, "handed-back"), lines)
release = json.load(open(os.path.join(ROOT, "workflows/release.json")))
rc, lines, err, cwd = launch([[{"text": "SKIP the train holds nothing beyond develop\nNothing to release."}, {"result": {}}]],
                             target=("release", None))
started = lines[0] if lines else {}
check("a release session runs for the repository: named so, on the built-in block, with its entry command and its limits",
      started.get("name") == "Release backstop" and started.get("workflow", {}).get("fallback") == "no-item"
      and started.get("workflow", {}).get("version") == release["version"]
      and started.get("limits", {}).get("maxTurns") == release["unattended"]["maxTurns"], (lines, err))
argv = claude_log()[-1]["argv"] if claude_log() else []
check("... and Claude Code is started under that name", "--name=Release backstop" in argv, argv)
check("a release session whose check started no release ends finished, with no run, and its first line as the reason",
      lines[-1]["outcome"] == "finished" and lines[-1]["run"] is None and lines[-1]["step"] is None
      and lines[-1]["reason"] == "SKIP the train holds nothing beyond develop" and not by(lines, "handed-back"), lines)

# --- the start checks on the session itself ---------------------------------------------------
rc, lines, err, cwd = launch(document={"plugins": [{"name": "devstride", "path": "/somewhere/else"}], "turns": []})
check("a session that loaded another copy of the plugin ends as failed at its start line, saying so",
      rc == 0 and [line["event"] for line in lines] == ["ended"] and lines[0]["outcome"] == "failed"
      and "did not load this copy" in lines[0]["reason"] and len([e for e in claude_log() if "-p" in e.get("argv", [])]) == 1, (lines, err))
rc, lines, err, cwd = launch(document={"init": False})
check("a session that ends before it starts is failed, with its error line",
      [line["event"] for line in lines] == ["ended"] and lines[0]["outcome"] == "failed"
      and lines[0]["reason"] == "The session ended before it started: boom: no sign-in", (lines, err))

# --- the Fleet comes first: nothing is sent to a session DevStride has not accepted -------------------
sys.path.insert(0, os.path.join(ROOT, "skills/run-workflow/scripts"))
import unattended  # noqa: E402
import headless_session  # noqa: E402
build_block = dict(build["unattended"], maxMinutes=1)


def before_any_message(document, wait=1, started=None):
    os.environ.update(env(FAKE_CLAUDE_SCRIPT=script(document)))
    unattended.REPORT_WAIT = wait
    session = headless_session.HeadlessSession(checkout(), claude=os.path.join(WORK, "bin", "claude")).start()
    reason = unattended.check_reported(session, session.events(timeout=0.2), session.session_id,
                                       started if started is not None else time.monotonic(), build_block)
    session.end(now=True)
    return reason, session


reason, session = before_any_message({"turns": []})
check("a session whose live status DevStride accepted passes before any message is sent", reason is None and session.init is None, reason)
reason, session = before_any_message({"record": False, "turns": []})
check("a session that writes no live-status record fails before any message, saying so",
      reason == "The session wrote no live-status record" and session.init is None, reason)
reason, session = before_any_message({"accepted": False, "turns": []})
check("a session whose live status DevStride did not accept fails before any message, saying so",
      reason == "DevStride did not accept the session's live status, so it would not show on the Fleet" and session.init is None, reason)
check("an accepted report from before this launch (a resumed session's) does not count",
      not unattended.accepted({"last": {"exit": 0, "at": time.time() - 3600}}, time.time() - 5)
      and unattended.accepted({"last": {"exit": 0, "at": time.time()}}, time.time() - 5)
      and not unattended.accepted({"last": {"exit": 3, "at": time.time()}}, time.time() - 5), "accepted")
reason, session = before_any_message({"record": False, "turns": []}, wait=60, started=time.monotonic() - 59)
check("the run's time limit covers the start-up", reason == "Reached the time limit (1 minutes) with nobody to ask", reason)
unattended.REPORT_WAIT = 60

# --- a run carried on keeps the limits of the workflow it pinned -------------------------------------
# (Each carried-on run is the key's organization's, org-1, as a supervisor names it for a run that key bound.)
cwd = checkout()
fixtures = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json")))
pinned = dict(fixtures["definitions"]["claim-only"], id="build", name="Build",
              unattended={"allowedTools": ["Edit"], "maxTurns": 9, "maxBudgetUsd": 2, "maxMinutes": 30})
done = subprocess.run([sys.executable, "-B", os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py"), "start"],
                      input=json.dumps({"definition": pinned, "context": dict(fixtures["context"], cwd=cwd), "session": "left-session"}),
                      capture_output=True, text=True, env=env(), cwd=cwd)
rc, lines, err, _ = launch([[{"text": "Carried on."}, {"result": {}}]], cwd=cwd, DEVSTRIDE_SUPERVISED_ORG_ID="org-1")
started = (by(lines, "started") or [{}])[0]
check("a run another session left for the item governs with the stricter block its definition pinned, not the newest one",
      done.returncode == 0 and (started.get("workflow") or {}).get("source") == "run"
      and (started.get("workflow") or {}).get("pinned") == "governs"
      and started.get("limits") == {"maxTurns": 9, "maxBudgetUsd": 2, "maxMinutes": 30}
      and started.get("allowedTools", [])[0] == "Edit" and "Bash(git status)" not in started.get("allowedTools", []), (done.stderr, lines, err))


def pinned_run(block):
    cwd = checkout()
    definition = dict(pinned, unattended=block) if block is not None else {k: v for k, v in pinned.items() if k != "unattended"}
    opened = subprocess.run([sys.executable, "-B", os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py"), "start"],
                   input=json.dumps({"definition": definition, "context": dict(fixtures["context"], cwd=cwd),
                                     "session": "left-session-%d" % made[0]}),
                   capture_output=True, text=True, env=env(), cwd=cwd)
    rc, lines, err, _ = launch([[{"text": "Carried on."}, {"result": {}}]], cwd=cwd, DEVSTRIDE_SUPERVISED_ORG_ID="org-1")
    started = (by(lines, "started") or [{}])[0]
    return started, (opened.returncode, opened.stderr, started.get("workflow"), err)


newest = build["unattended"]
started, seen = pinned_run({"allowedTools": ["Edit", "Bash"], "maxTurns": 9, "maxBudgetUsd": 2, "maxMinutes": 30})
check("a pinned block with an allow rule the newest lacks never widens the session: only the rules both list, and each "
      "limit the lower of the two, saying so",
      (started.get("workflow") or {}).get("pinned") == "stricter-of-both" and (started.get("workflow") or {}).get("source") == "builtin"
      and "Bash" not in started.get("allowedTools", []) and started.get("allowedTools", [None])[0] == "Edit"
      and "Bash(git status)" not in started.get("allowedTools", [])
      and started.get("limits") == {key: min(value, newest[key]) for key, value in
                                    {"maxTurns": 9, "maxBudgetUsd": 2, "maxMinutes": 30}.items()}, seen)
started, seen = pinned_run({"allowedTools": ["Edit"], "maxTurns": 999999, "maxBudgetUsd": 1, "maxMinutes": 30})
check("... and one with a higher limit keeps its stricter ones: the newest's turns, the pinned spend and time",
      (started.get("workflow") or {}).get("pinned") == "stricter-of-both"
      and started.get("limits") == {"maxTurns": newest["maxTurns"], "maxBudgetUsd": min(1, newest["maxBudgetUsd"]),
                                    "maxMinutes": min(30, newest["maxMinutes"])}
      and started.get("allowedTools", [None])[0] == "Edit" and "Bash(git status)" not in started.get("allowedTools", []), seen)
started, seen = pinned_run(None)
check("a pinned definition with no block lets the newest block govern rather than refusing the launch",
      (started.get("workflow") or {}).get("pinned") == "no-block" and started.get("allowedTools"), seen)

# --- a person's stop on record leaves the session as the stop left it -----------------------------
sid = "3f8e1c52-6a0b-4d6e-9f43-0c1a2b3c4d5e"
sys.path.insert(0, os.path.join(ROOT, "skills/build-item/scripts"))
import session_stop  # noqa: E402
session_stop.write(sid, {"id": "stop-1", "by": "A person", "at": "2026-11-28T15:00:00Z", "reason": "Enough", "scope": "session"})
rc, lines, err, cwd = launch([[{"start": True}, {"deny": "npm publish"}]], args=["--session-id", sid])
check("a session a person stopped is recorded as stopped and nothing is handed back",
      lines[-1]["outcome"] == "stopped" and not by(lines, "handed-back") and lines[0]["sessionId"] == sid, lines)

# --- a signal to the launcher ------------------------------------------------------------------
cwd = checkout()
process = subprocess.Popen([sys.executable, "-B", LAUNCHER, "run", "--workflow", "build", "--item", "I123", "--cwd", cwd],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                           env=env(FAKE_CLAUDE_SCRIPT=script({"turns": [[{"start": True}, {"hang": True}]]})))
first = process.stdout.readline()
time.sleep(2)
process.send_signal(signal.SIGTERM)
rest, err = process.communicate(timeout=60)
lines = [json.loads(first)] + [json.loads(line) for line in rest.splitlines() if line.strip()]
check("a terminate signal ends the child, hands the step back and ends waiting",
      process.returncode == 0 and lines[-1]["outcome"] == "waiting"
      and lines[-1]["reason"] == "The launcher was stopped on this machine with this step still open", (lines, err))

# --- a launcher the machine's supervisor starts (--control-stdin, --resume-session, settle) -------
cwd = checkout()
process = subprocess.Popen([sys.executable, "-B", LAUNCHER, "run", "--workflow", "build", "--item", "I123", "--cwd", cwd,
                            "--control-stdin"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                           text=True, env=env(FAKE_CLAUDE_SCRIPT=script({"turns": [[{"start": True}, {"hang": True}]]})))
first = json.loads(process.stdout.readline())
process.stdin.write('{"control": "unknown"}\nnot json\n')
process.stdin.flush()
time.sleep(1)
check("a control line it does not know is read and ignored: the session runs on", process.poll() is None, first)
process.stdin.close()
process.stdin = None  # closed already: communicate() must not flush it (older Pythons raise on a closed pipe)
rest, err = process.communicate(timeout=60)
lines = [first] + [json.loads(line) for line in rest.splitlines() if line.strip()]
check("closing its input ends the session as a terminate signal does: the step handed back, ended waiting",
      process.returncode == 0 and by(lines, "handed-back") and lines[-1]["outcome"] == "waiting"
      and lines[-1]["reason"] == "The launcher was stopped on this machine with this step still open", (lines, err))
held_sid = first["sessionId"]
rc, lines, err, _ = launch([[{"start": True}, {"finish": True}, {"result": {}}]], cwd=cwd,
                           args=["--session-id", held_sid, "--resume-session", held_sid])
argv = claude_log()[-1]["argv"]
check("--resume-session carries the session on: Claude Code is started with --resume and no new session id",
      "--resume=%s" % held_sid in argv and not any(a.startswith("--session-id=") for a in argv)
      and by(lines, "started") and "resumeFailed" not in lines[-1], (argv[:12], lines[-1:]))
other = "11111111-2222-4333-8444-555555555555"
rc, lines, err, _ = launch(document={"resumable": False, "turns": []}, args=["--resume-session", other])
check("a session to carry on that Claude Code cannot find ends before it starts, saying resumeFailed",
      not by(lines, "started") and lines and lines[-1].get("resumeFailed") is True, (lines, err))
result = launch(args=["--session-id", held_sid, "--resume-session", other])
check("refused bad-request: --resume-session names another session than --session-id", refused(result, "bad-request"), result)
cwd = checkout()
process = subprocess.Popen([sys.executable, "-B", LAUNCHER, "run", "--workflow", "build", "--item", "I123", "--cwd", cwd],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                           env=env(FAKE_CLAUDE_SCRIPT=script({"turns": [[{"start": True}, {"hang": True}]]})))
first = json.loads(process.stdout.readline())
gone_sid = first["sessionId"]
time.sleep(2)  # the session takes its step
process.kill()
process.wait(timeout=30)
os.kill(first["pid"], signal.SIGKILL)
settle = subprocess.run([sys.executable, "-B", LAUNCHER, "settle", "--session-id", gone_sid, "--item", "I123", "--cwd", cwd],
                        capture_output=True, text=True, env=env(), cwd=cwd, timeout=120)
lines = [json.loads(line) for line in settle.stdout.splitlines() if line.strip()]
check("settle, for a session whose launcher is gone, hands its step back and ends waiting",
      settle.returncode == 0 and by(lines, "handed-back") and lines[-1]["outcome"] == "waiting"
      and lines[-1]["reason"] == "The session's process ended with this step still open", (lines, settle.stderr))
cwd = checkout()
process = subprocess.Popen([sys.executable, "-B", LAUNCHER, "run", "--workflow", "build", "--item", "I123", "--cwd", cwd],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                           env=env(FAKE_CLAUDE_SCRIPT=script({"turns": [[{"start": True}, {"hang": True}]]})))
first = json.loads(process.stdout.readline())
process.kill()
process.wait(timeout=30)
os.kill(first["pid"], signal.SIGKILL)
session_stop.write(first["sessionId"], {"id": "stop-2", "by": "A person", "at": "2026-11-28T15:00:00Z", "reason": None,
                                         "scope": "session"})
settle = subprocess.run([sys.executable, "-B", LAUNCHER, "settle", "--session-id", first["sessionId"], "--item", "I123",
                         "--cwd", cwd], capture_output=True, text=True, env=env(), cwd=cwd, timeout=120)
lines = [json.loads(line) for line in settle.stdout.splitlines() if line.strip()]
check("... and records nothing when a person's stop is on record: ended stopped, nothing handed back",
      lines and lines[-1]["outcome"] == "stopped" and not by(lines, "handed-back"), (lines, settle.stderr))

# --- the time limit, and both spellings of a linked plugin folder ----------------------------
link = os.path.join(WORK, "plugin-link")
os.symlink(ROOT, link)
rc, lines, err, cwd = launch([[{"start": True}, {"finish": True}, {"result": {}}]],
                             launcher=os.path.join(link, "skills/run-workflow/scripts/unattended.py"))
rules = (by(lines, "started") or [{}])[0].get("allowedTools") or []
check("a linked plugin folder gives each rule naming it twice: as given and resolved",
      any(link in rule for rule in rules) and any(ROOT in rule and link not in rule for rule in rules), rules[-6:])
floor = (by(lines, "started") or [{}])[0].get("deniedTools") or []
check("... and a plugin script reached through `/../` is refused under both spellings of the folder",
      "Bash(%s/*/../*)" % link in floor and "Bash(%s/*/../*)" % ROOT in floor, [r for r in floor if "/../" in r])
os.environ.update(env(FAKE_CLAUDE_SCRIPT=script({"turns": [[{"start": True}, {"sleep": 1}, {"result": {}}]]})))
session = headless_session.HeadlessSession(checkout(), claude=os.path.join(WORK, "bin", "claude")).start()
session.send("/devstride:build-item I123")
block = dict(build["unattended"], maxMinutes=1)
reason = unattended.watch_session(session, unattended.Watch(), block, time.monotonic() - 61, session.session_id, "I123",
                                  os.environ, session.cwd)
check("the time limit ends the session with its reason", reason == "Reached the time limit (1 minutes) with nobody to ask"
      and session.returncode is not None, reason)

real_commonpath = unattended.os.path.commonpath


def other_drive(paths):
    raise ValueError("Paths don't have the same drive")


unattended.os.path.commonpath = other_drive
try:
    rules = unattended.deny_list(checkout(), None)
    shared = unattended.shared_git_folder(checkout())
finally:
    unattended.os.path.commonpath = real_commonpath
check("a plugin on another drive than the checkout (Windows) is outside it: its files are protected, and nothing raises",
      any(rule.startswith("Write(/") and rule.endswith("/**)") and ".claude" not in rule for rule in rules), rules[-6:])
check("... and a shared git folder on another drive is a folder of its own, given to the session, never a crash",
      isinstance(shared, str) and shared.endswith(".git"), shared)

# --- the repository's own list: .claude/ds-config.json unattended.allowedTools -----------------------
def with_config(document):
    cwd = checkout()
    os.makedirs(os.path.join(cwd, ".claude"))
    json.dump(document, open(os.path.join(cwd, ".claude", "ds-config.json"), "w"))
    return cwd


ours_repo = ["Bash(make check *)", "mcp__devstride__list_members"]
cwd = with_config({"unattended": {"allowedTools": ours_repo}})
rc, lines, err, _ = launch([[{"start": True}, {"finish": True}, {"result": {}}]], cwd=cwd)
started = (by(lines, "started") or [{}])[0]
tools = started.get("allowedTools") or []
check("the repository's own list follows the workflow's rules and the launcher's own (each rule once)",
      rc == 0 and tools[-len(ours_repo):] == ours_repo and all(rule in tools[:-len(ours_repo)] for rule in RUNTIME)
      and tools.index("Bash(git status)") < tools.index("Bash(sleep *)") and len(set(tools)) == len(tools), (rc, tools[-10:], err))
argv = claude_log()[-1]["argv"] if claude_log() else []
check("... and goes to Claude Code with the rest, the deny floor unchanged before it",
      argv[argv.index("--allowedTools") + 1:] == tools and "Bash(git -*)" in started.get("deniedTools", []), argv[-6:])
done = subprocess.run([sys.executable, "-B", LAUNCHER, "rules", "--workflow", "build", "--cwd", cwd],
                      capture_output=True, text=True, env=env())
shown_rules = json.loads(done.stdout or "{}")
check("`rules` prints exactly the allow and deny rules `run` hands Claude Code, starting nothing",
      done.returncode == 0 and shown_rules == {"allowedTools": tools, "deniedTools": started.get("deniedTools")}, done)
done = subprocess.run([sys.executable, "-B", LAUNCHER, "rules", "--workflow", "release", "--cwd", cwd],
                      capture_output=True, text=True, env=env())
release_rules = json.loads(done.stdout or "{}").get("allowedTools") or []
check("... for Release too: its block, the launcher's own, then the repository's",
      done.returncode == 0 and release_rules[-len(ours_repo):] == ours_repo and "Bash(gh pr checkout *)" in release_rules, done)
for label, value, path in (("a rule that starts with -", ["Bash(x)", "-x"], "allowedTools[1]"),
                           ("a control character", ["Bash(x\ny)"], "allowedTools[0]"),
                           ("more than 200 rules", ["Bash(x %d)" % n for n in range(201)], "allowedTools"),
                           ("not a list", "Bash(x)", "allowedTools")):
    result = launch(cwd=with_config({"unattended": {"allowedTools": value}}))
    check("refused bad-unattended-block for the repository's list: %s" % label, refused(result, "bad-unattended-block")
          and (".claude/ds-config.json unattended.%s " % path) in result[2], result)
rc, lines, err, _ = launch([[{"start": True}, {"finish": True}, {"result": {}}]], cwd=with_config({"unattended": {}}))
check("an unattended section with no list adds nothing", rc == 0 and by(lines, "started")
      and by(lines, "started")[0]["allowedTools"][-1] == "PushNotification", (rc, err))
cwd = with_config({"unattended": {"allowedTools": ["Bash(make check *)"]}})
subprocess.run([sys.executable, "-B", os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py"), "start"],
               input=json.dumps({"definition": pinned, "context": dict(fixtures["context"], cwd=cwd), "session": "left-pinned"}),
               capture_output=True, text=True, env=env(), cwd=cwd)
rc, lines, err, _ = launch([[{"text": "Carried on."}, {"result": {}}]], cwd=cwd, DEVSTRIDE_SUPERVISED_ORG_ID="org-1")
started = (by(lines, "started") or [{}])[0]
check("a pinned block is still compared with the workflow's block alone, the repository's list added after",
      (started.get("workflow") or {}).get("pinned") == "governs"
      and started.get("allowedTools") == ["Edit"] + RUNTIME + ["Bash(make check *)"], (started.get("allowedTools"), err))

print("unattended: %s" % ("FAIL" if FAIL else "ok"))
sys.exit(1 if FAIL else 0)
PY
