#!/usr/bin/env python3
"""Run one workflow with nobody at the terminal, and prove the headless controls it relies on.

  python3 -B unattended.py run --workflow <id> --item <item> [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
  python3 -B unattended.py run --workflow release [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
  python3 -B unattended.py probe [--only <control>,<control>]

The contract is `skills/run-workflow/references/unattended.md`. This file also holds `check_block`,
the one rule for a workflow definition's `unattended` block, which `scripts/check-workflows.py`
loads by file path.
"""
import collections
import datetime
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import uuid

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))

MAX_TOOLS = 200
TOOL_MAX = 300
BLOCK_LIMITS = ("maxTurns", "maxBudgetUsd", "maxMinutes")
_RUNTIME = None


def _runtime():
    """The session-runtime hook, for the model and effort rules it already owns (loaded once, by path)."""
    global _RUNTIME
    if _RUNTIME is None:
        path = os.path.join(PLUGIN_ROOT, "hooks", "session-runtime.py")
        spec = importlib.util.spec_from_file_location("devstride_session_runtime", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        _RUNTIME = module
    return _RUNTIME


def efforts():
    return tuple(_runtime().EFFORTS)


def _whole(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _controlled(text):
    return any(ord(ch) < 32 or ord(ch) == 127 for ch in text)


def check_block(block, where="unattended"):
    """The faults of one `unattended` block, as (path, reason) pairs, in the order the keys are read."""
    if not isinstance(block, dict):
        return [(where, "must be an object")]
    faults = []
    tools = block.get("allowedTools")
    if not isinstance(tools, list) or not 1 <= len(tools) <= MAX_TOOLS:
        faults.append((where + ".allowedTools", "must be a list of 1 to %d allow rules" % MAX_TOOLS))
    else:
        for n, rule in enumerate(tools):
            if (not isinstance(rule, str) or not 1 <= len(rule) <= TOOL_MAX or rule.startswith("-")
                    or _controlled(rule)):
                faults.append(("%s.allowedTools[%d]" % (where, n),
                               "must be an allow rule of 1 to %d characters that does not start with - "
                               "and holds no control character" % TOOL_MAX))
    for key in BLOCK_LIMITS:
        if not _whole(block.get(key)) or block[key] < 1:
            faults.append(("%s.%s" % (where, key), "must be a whole number of at least 1"))
    if "model" in block:
        model = block["model"]
        if not isinstance(model, str) or not _runtime().MODEL_ID.fullmatch(model):
            faults.append((where + ".model", "must be a model alias or id (letters, digits and ._:/@[]-, "
                                             "starting with a letter or digit, at most 128 characters)"))
    if "effort" in block and block["effort"] not in efforts():
        faults.append((where + ".effort", "must be one of %s" % ", ".join(efforts())))
    return faults


# --- the launcher ---------------------------------------------------------------------------------

HELPERS = os.path.join(os.path.dirname(os.path.dirname(HERE)), "build-item/scripts")  # the skill beside this one
WORKFLOW = os.path.join(HERE, "workflow.py")
MIN_CLAUDE = (2, 1, 259)  # the first Claude Code with --permission-prompts
ENTRY = {"build": "/devstride:build-item {item}", "release": "/devstride:release backstop"}
# A workflow whose entry names no item runs for the repository, not an item: the release, opened by
# its backstop check, which may find nothing to start and then opens no run at all.
NO_ITEM_NAME = {"release": "Release backstop"}
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
VERSION = re.compile(r"(\d+)\.(\d+)\.(\d+)")
FOREIGN = ("CLAUDE_CODE_SESSION_ID", "CLAUDE_PID", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_PROJECT_DIR",
           "CLAUDE_PLUGIN_ROOT", "CLAUDE_ENV_FILE", "CLAUDECODE", "CODEX_THREAD_ID")
INIT_WAIT, RECORD_WAIT, TICK, KEEP_CALLS = 120, 10, 60, 200
RULES = (
    "Nobody is at this terminal: nobody can answer a question or approve a tool. "
    "Work only on what the first message names. Never ask a question and wait for the answer. "
    "When a tool call is refused, do not retry it and do not reach the same thing another way: "
    "say in one line what was refused and end your turn. "
    "When the run the first message opened has finished or stopped, do its own close-out and end your turn: "
    "do not pick another item, start a release or start another workflow. "
    "The tools and commands listed below run without asking, and so does whatever this repository's or this "
    "machine's own Claude Code settings allow; anything else is refused at once and ends this session. Run a "
    "command the repository's configuration names (its checks, its tests) exactly as written there, even when it "
    "is not listed: whether it may run is decided by those settings, not by you. Otherwise call a command exactly as listed: a script by its full path (never `cd` first), one "
    "command at a time (never joined with `&&`, `;` or a pipe, and never with a redirect to another file), and "
    "read a file with the Read tool and change one with the Edit or Write tool, never with a shell command "
    "(`cat`, `ls`, `sed`, `echo`, `cd`, `git grep` and their like are all refused). Run git in the working "
    "folder, never with `-C`. To learn how a plugin script is called, read it with the Read tool or run it with "
    "`--help`. A here-document is always refused: give a script "
    "its input in a file instead, written with the Write tool in {scratch} and passed as `< {scratch}/<name>.json`. "
    "A subagent you start does not see these rules: put them, and that folder, in its prompt.")


def shared_git_folder(cwd):
    """The repository's shared git folder when it lies outside `cwd` (a linked checkout), else None:
    receipts and review ledgers live there, and a session reads only its own folders."""
    done = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], cwd=cwd,
                          capture_output=True, text=True)
    common = os.path.realpath(done.stdout.strip()) if done.returncode == 0 and done.stdout.strip() else None
    inside = common and os.path.commonpath([common, os.path.realpath(cwd)]) == os.path.realpath(cwd)
    return None if not common or inside else common


def rules_for(tools, scratch):
    """The text appended to the session's system prompt: the rules, then the list it may use."""
    return RULES.format(scratch=scratch) + "\nAllowed without asking:\n" + "\n".join(tools)
REASONS = {
    "refused": "Refused with nobody to ask: {tool}",
    "turns": "Reached the turn limit ({n} turns) with nobody to ask",
    "budget": "Reached the spend limit (${n}) with nobody to ask",
    "minutes": "Reached the time limit ({n} minutes) with nobody to ask",
    "error": "The session ended on an error: {line}",
    "open": "The session ended its turn with this step still open: {line}",
    "exited": "The session's process ended (exit code {n}) with this step still open",
    "stopped": "The launcher was stopped on this machine with this step still open",
}
NEVER_OPENED = "The session ended without its run reaching an end or a person"
REFUSALS = ("bad-request", "no-workflow", "no-claude", "claude-too-old", "cannot-report",
            "no-unattended-block", "bad-unattended-block")
_LOADED = {}


class Refusal(Exception):
    def __init__(self, code, message):
        Exception.__init__(self, message)
        self.code = code


class Interrupted(Exception):
    """A terminate, interrupt or hang-up signal reached the launcher."""


def _load(name, path, folder=None):
    """A neighbour module by file path, once; `folder` is on the search path only while it loads."""
    if name not in _LOADED:
        if folder:
            sys.path.insert(0, folder)
        try:
            spec = importlib.util.spec_from_file_location(name, path)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
        finally:
            if folder:
                sys.path.remove(folder)
        _LOADED[name] = module
    return _LOADED[name]


def helper(name):
    return _load(name, os.path.join(HELPERS, name + ".py"), HELPERS)


def presence():
    return _load("devstride_presence", os.path.join(PLUGIN_ROOT, "hooks", "presence.py"))


def headless():
    return _load("headless_session", os.path.join(HERE, "headless_session.py"))


def shown(text):
    """Free text as the runner lets it leave: one line, never an echoed credential."""
    return _load("devstride_workflow", WORKFLOW).shown(str(text))


def first_line(text):
    lines = [line.strip() for line in str(text or "").splitlines() if line.strip()]
    return lines[0] if lines else ""


def now_iso():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def emit(event, **fields):
    sys.stdout.write(json.dumps(dict({"event": event, "at": now_iso()}, **fields)) + "\n")
    sys.stdout.flush()


def version_of(text):
    found = VERSION.search(text or "")
    return tuple(int(part) for part in found.groups()) if found else None


def plugin_version():
    try:
        with open(os.path.join(PLUGIN_ROOT, ".claude-plugin", "plugin.json"), encoding="utf-8") as handle:
            return version_of(json.load(handle).get("version"))
    except (OSError, ValueError, AttributeError):
        return None


def parse_run(argv):
    request = {"cwd": os.getcwd(), "sessionId": None, "pluginDir": None}
    flags = {"--workflow": "workflow", "--item": "item", "--cwd": "cwd", "--session-id": "sessionId",
             "--plugin-dir": "pluginDir"}
    argv = list(argv)
    while argv:
        flag = argv.pop(0)
        if flag not in flags or not argv:
            raise Refusal("bad-request", "usage: unattended.py run --workflow <id> --item <item> [--cwd <dir>] "
                                         "[--session-id <uuid>] [--plugin-dir <dir>]")
        request[flags[flag]] = argv.pop(0)
    if not request.get("workflow") or not re.match(r"^[a-z0-9][a-z0-9-]{0,99}$", request["workflow"]):
        raise Refusal("bad-request", "--workflow is a workflow id")
    if request["workflow"] in NO_ITEM_NAME:
        if request.get("item") is not None:
            raise Refusal("bad-request", "the %s workflow runs for the repository and takes no --item" % request["workflow"])
        request["item"] = None
    elif not request.get("item") or not helper("workflow_report").ITEM.match(request["item"]):
        raise Refusal("bad-request", "--item is an item number")
    if not os.path.isdir(request["cwd"]):
        raise Refusal("bad-request", "--cwd must be a directory")
    request["cwd"] = os.path.abspath(request["cwd"])
    if request["sessionId"] is None:
        request["sessionId"] = str(uuid.uuid4())
    elif not UUID.match(request["sessionId"]):
        raise Refusal("bad-request", "--session-id is a UUID")
    if request["pluginDir"] is not None and not os.path.isdir(request["pluginDir"]):
        raise Refusal("bad-request", "--plugin-dir must be a directory")
    return request


def builtin_definition(workflow_id):
    path = os.path.join(PLUGIN_ROOT, "workflows", workflow_id + ".json")
    if workflow_id not in ENTRY or not os.path.isfile(path):
        raise Refusal("no-workflow", "this plugin has no workflow %s to run unattended" % workflow_id)
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def find_claude():
    program = helper("portable").which("claude")
    if not program:
        raise Refusal("no-claude", "Claude Code (claude) is not on the search path")
    try:
        out = subprocess.run([program, "--version"], capture_output=True, text=True, timeout=60)
        found = version_of(out.stdout)
    except (OSError, subprocess.TimeoutExpired):
        found = None
    if not found or found < MIN_CLAUDE:
        raise Refusal("claude-too-old", "Claude Code %s is older than %s, the first that can refuse every prompt"
                      % (".".join(map(str, found)) if found else "of unknown version", ".".join(map(str, MIN_CLAUDE))))
    return program, ".".join(map(str, found))


def read_config(top, cwd):
    try:
        with open(os.path.join(top or cwd, ".claude", "ds-config.json"), encoding="utf-8") as handle:
            found = json.load(handle)
        return found if isinstance(found, dict) else {}
    except (OSError, ValueError):
        return {}


def start_checks(cwd, env):
    """The three checks, none needing the network: the session will report its live status, the
    run's history is on, and the machine holds a key it can be sent with."""
    hook = presence()
    top = hook.repo_top(cwd)
    report = helper("workflow_report")
    connection = helper("devstride_connection")
    settings, why = hook.decide(top, cwd)
    if not settings:
        raise Refusal("cannot-report", "%s: this session would not report its live status" % (why or "off"))
    if report.switched_off(read_config(top, cwd).get("workflows", {}), env):
        raise Refusal("cannot-report", "history-off: this run's history is switched off")
    word = connection.readiness(env, connection.config_file(env), connection.project_places(top, cwd), reporter=True)
    if word not in connection.READY_WORDS:
        raise Refusal("cannot-report", "%s: this machine holds no key the run's history can be sent with" % word)
    return top


def resolve_block(builtin, item, cwd, env, top):
    """(block, workflow, fallback): the `unattended` block that governs, from the workflow the
    organization published for the item when DevStride sends one whole and sound, else from the
    built-in definition. The one place a later change hands the block over with the start."""
    report = helper("workflow_report")
    connection = helper("devstride_connection")
    trigger = builtin.get("startsWhen")
    fallback, chosen = "not-fetched", None
    if item is None:
        # A repository-wide run has no item to ask DevStride about: the built-in block governs.
        return builtin_block(builtin, "no-item")
    try:
        creds = connection.credentials(env, connection.config_file(env), connection.project_places(top, cwd), reporter=False)
    except Exception:
        creds = None
    if creds:
        request = {"itemNumber": item, "trigger": trigger, "includeDefinition": True}
        repository = report.read_repository(cwd)
        if repository:
            request["repository"] = repository
        try:
            answer = connection.call_tool("get_workflow_for_item", request, creds)
        except Exception:
            answer = None
        if isinstance(answer, dict) and isinstance(answer.get("data"), dict) and "match" in answer["data"]:
            answer = answer["data"]
        if isinstance(answer, dict) and "match" in answer:
            fallback, chosen = judge_match(answer["match"], trigger, report)
    if chosen:
        definition, match = chosen
        block = definition.get("unattended")
        workflow = {"id": match.get("workflowId") or definition.get("id"), "name": match.get("name") or definition.get("name"),
                    "version": match.get("version") or definition.get("version"), "source": "organization", "fallback": None}
        if block is None:
            raise Refusal("no-unattended-block", "the organization's workflow %s has no unattended block" % workflow["name"])
    else:
        return builtin_block(builtin, fallback)
    faults = check_block(block)
    if faults:
        raise Refusal("bad-unattended-block", "%s %s" % faults[0])
    return block, workflow


def builtin_block(builtin, fallback):
    block = builtin.get("unattended")
    workflow = {"id": builtin["id"], "name": builtin["name"], "version": builtin["version"],
                "source": "builtin", "fallback": fallback}
    if block is None:
        raise Refusal("no-unattended-block", "the built-in workflow %s has no unattended block" % builtin["id"])
    faults = check_block(block)
    if faults:
        raise Refusal("bad-unattended-block", "%s %s" % faults[0])
    return block, workflow


def judge_match(match, trigger, report):
    if match is None:
        return "no-match", None
    definition = match.get("definition") if isinstance(match, dict) else None
    if not isinstance(definition, dict) or match.get("startsWhen") != trigger or definition.get("startsWhen") != trigger:
        return "incomplete", None
    try:
        digest = report.definition_hash(definition)
    except (ValueError, RecursionError, TypeError):
        digest = None
    if digest is None or match.get("hash") != digest:
        return "integrity", None
    running = plugin_version()
    for required in (definition.get("minPluginVersion"), match.get("minPluginVersion")):
        needed = version_of(required) if isinstance(required, str) else None
        if needed and (not running or needed > running):
            return "plugin-too-old", None
    return None, (definition, match)


# Every unattended session may read the plugin's own folder, whatever its workflow lists: its step
# instructions and their references live there, and a read it must ask for stops a run nobody watches.
PLUGIN_READ = "Read(/${CLAUDE_PLUGIN_ROOT}/**)"


def tool_list(block):
    """The block's rules, with the plugin folder put in: each rule naming it once as the path is
    given and, when the resolved path differs, once more resolved. The plugin folder's read rule
    is always among them."""
    given, real = PLUGIN_ROOT, os.path.realpath(PLUGIN_ROOT)
    tools = []
    for rule in list(block["allowedTools"]) + [PLUGIN_READ]:
        for root in ([given, real] if "${CLAUDE_PLUGIN_ROOT}" in rule and real != given else [given]):
            filled = rule.replace("${CLAUDE_PLUGIN_ROOT}", root)
            if filled not in tools:
                tools.append(filled)
    return tools


def child_environment(name):
    env = {key: value for key, value in os.environ.items() if key not in FOREIGN}
    env["DEVSTRIDE_SESSION"] = name
    env["DEVSTRIDE_UNATTENDED"] = "1"
    return env


def runner(command, request, env, cwd):
    """One step-runner command, as a subprocess with the child's environment and session."""
    try:
        done = subprocess.run([sys.executable, "-B", WORKFLOW, command], input=json.dumps(request), cwd=cwd, env=env,
                              capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
        return json.loads(done.stdout or "null")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None


def same_folder(a, b):
    try:
        return bool(a and b) and os.path.realpath(a) == os.path.realpath(b)
    except (OSError, ValueError):
        return False


def plugin_loaded(init):
    for plugin in (init or {}).get("plugins") or []:
        if isinstance(plugin, dict) and plugin.get("name") == "devstride" and (
                same_folder(plugin.get("path"), PLUGIN_ROOT)):
            return True
    return False


class Watch:
    """What the launcher has seen on the stream."""

    def __init__(self):
        self.calls = collections.OrderedDict()
        self.text = ""
        self.turns = 0
        self.cost = 0.0
        self.costed = False
        self.denied = False

    def see(self, event):
        if event.get("type") == "assistant":
            for part in (event.get("message") or {}).get("content") or []:
                if not isinstance(part, dict):
                    continue
                if part.get("type") == "tool_use" and isinstance(part.get("id"), str):
                    self.calls[part["id"]] = (part.get("name"), part.get("input"))
                    while len(self.calls) > KEEP_CALLS:
                        self.calls.popitem(last=False)
                elif part.get("type") == "text" and isinstance(part.get("text"), str) and part["text"].strip():
                    self.text = part["text"]
        elif event.get("type") == "result":
            if isinstance(event.get("num_turns"), int):
                self.turns += event["num_turns"]
            if isinstance(event.get("total_cost_usd"), (int, float)):
                self.cost += event["total_cost_usd"]
                self.costed = True

    def refused(self, tool, call_id, given=None):
        name, call_input = self.calls.get(call_id, (tool, given)) if call_id else (tool, given)
        tool = tool or name or "a tool"
        detail = ""
        if isinstance(call_input, dict):
            detail = first_line(call_input.get("command")) or first_line(call_input.get("file_path"))
        return REASONS["refused"].format(tool=tool) + (": " + detail if detail else "")


def denial_of(event):
    """(tool, call id, subagent) of a permission_denied event."""
    tool = event.get("tool_name") or event.get("tool")
    call = event.get("tool_use_id") or event.get("id")
    return (tool if isinstance(tool, str) else None, call if isinstance(call, str) else None, bool(event.get("agent_id")))


def is_mine(run, item):
    """Whether a run the session's status lists is the one this launch is for: the item's run, or,
    for a repository-wide launch (no item), the session's run with no item."""
    return run.get("item") == item


def step_open(sid, item, env, cwd):
    """The session's open run for the item with a step issued, as the runner reports it."""
    answer = runner("status", {"all": True, "session": sid}, env, cwd)
    for run in (answer or {}).get("runs") or []:
        if is_mine(run, item) and run.get("state") == "running":
            return run
    return None


def record_shows_background(sid):
    hook = presence()
    deadline = time.monotonic() + 5
    while True:
        record = hook.load(sid) or {}
        if record.get("state") == "working" and hook.stamp(record.get("background")):
            return True
        if record.get("state") not in (None, "working") or time.monotonic() >= deadline:
            return False
        time.sleep(0.5)


def after_end(sid, item, reason, env, cwd, last_text=""):
    """(outcome, run id, step id, reason) once the session has ended; hands back each issued step.
    `reason` is the ending's, or None when the session ended by itself with nothing to say."""
    if helper("session_stop").read(sid):
        return "stopped", None, None, "A person stopped this session"
    handed = {}
    answer = runner("status", {"all": True, "session": sid}, env, cwd) or {}
    for run in answer.get("runs") or []:
        if run.get("state") != "running" or not (run.get("position") or {}).get("stepId"):
            continue
        detail = runner("status", {"runId": run["runId"], "session": sid}, env, cwd) or {}
        step = run["position"]["stepId"]
        attempt = next((row.get("attempt") for row in detail.get("rows") or [] if row.get("stepId") == step), None)
        if not isinstance(attempt, int):
            continue
        said = runner("hand-back", {"runId": run["runId"], "stepId": step, "attempt": attempt,
                                    "reason": reason or REASONS["open"].format(line=first_line(last_text) or "no message"),
                                    "session": sid}, env, cwd) or {}
        if said.get("action") == "stopped":
            handed[run["runId"]] = said.get("reason") or reason
            emit("handed-back", run=run["runId"], step=step, reason=shown(handed[run["runId"]]))
    answer = runner("status", {"all": True, "session": sid}, env, cwd) or {}
    mine = next((run for run in answer.get("runs") or [] if is_mine(run, item)), None)
    if mine is None and item is None:
        # The backstop check opened no run: nothing was waiting long enough, or another machine
        # started the release. That is a normal end, said in the session's own last line.
        if reason:
            return "failed", None, None, reason
        return "finished", None, None, first_line(last_text) or "The backstop check started no release"
    if mine is None:
        whole = runner("status", {"item": item, "session": sid}, env, cwd) or {}
        if whole.get("state") == "finished":
            return "finished", whole.get("runId"), None, None
        return "failed", whole.get("runId"), None, reason or NEVER_OPENED
    run_id, step = mine["runId"], (mine.get("position") or {}).get("stepId")
    stopped = mine.get("stopped") or {}
    if run_id in handed:
        return "waiting", run_id, step, handed[run_id]
    if mine.get("state") == "parked":
        return "waiting", run_id, step, "Waiting at an approval gate"
    if mine.get("state") == "stopped" and stopped.get("kind") == "needs-person":
        return "waiting", run_id, step, stopped.get("reason") or reason
    return "failed", run_id, step, stopped.get("reason") or reason or NEVER_OPENED


def command_run(argv):
    request = parse_run(argv)
    builtin = builtin_definition(request["workflow"])
    program, claude_version = find_claude()
    name = NO_ITEM_NAME.get(request["workflow"]) or "%s %s" % (request["item"], builtin.get("name") or request["workflow"])
    env = child_environment(name)
    top = start_checks(request["cwd"], env)
    block, workflow = resolve_block(builtin, request["item"], request["cwd"], env, top)
    tools = tool_list(block)
    sid = request["sessionId"]
    # The session's own folder for the files it hands a script as input (a here-document is refused).
    scratch = tempfile.mkdtemp(prefix="devstride-unattended-")
    session = headless().HeadlessSession(
        request["cwd"], session_id=sid, name=name, allowed_tools=tools, max_turns=block["maxTurns"],
        max_budget_usd=block["maxBudgetUsd"], model=block.get("model"), effort=block.get("effort"), prompts="none",
        append_system_prompt=rules_for(tools, scratch), plugin_dir=request["pluginDir"],
        extra_args=["--add-dir=%s" % folder for folder in (scratch, shared_git_folder(request["cwd"])) if folder],
        env=env, claude=program)
    started = time.monotonic()
    watch = Watch()

    def interrupted(signum, frame):
        raise Interrupted()
    for name_ in ("SIGTERM", "SIGINT", "SIGHUP"):
        number = getattr(signal, name_, None)
        if number is not None and signal.getsignal(number) is not signal.SIG_IGN:
            signal.signal(number, interrupted)

    reason, failure = None, None
    try:
        session.start()
        # Claude Code says nothing on a stream input until its first message arrives: send the entry
        # command first, then check that the session came up as the launcher needs.
        session.send(ENTRY[request["workflow"]].format(item=request["item"]))
        failed = check_start(session, session.events(timeout=1), sid)
        if failed:
            session.end(now=True)
            reason = failed
        else:
            emit("started", sessionId=sid, name=name, pid=session.pid, claudeCode=claude_version,
                 signIn=(session.init or {}).get("apiKeySource"), workflow=workflow, allowedTools=tools,
                 limits={key: block[key] for key in BLOCK_LIMITS}, model=block.get("model"),
                 effort=block.get("effort"), cwd=request["cwd"])
            reason = watch_session(session, watch, block, started, sid, request["item"], env, request["cwd"])
    except Interrupted:
        session.end(now=True)
        reason = REASONS["stopped"]
    except headless().SessionClosed:
        session.end(now=True)
        reason = REASONS["exited"].format(n=session.returncode)
    except Exception as error:  # anything else: the session is never left running with nobody watching it
        session.end(now=True)
        failure = error
        reason = REASONS["error"].format(line=first_line(str(error)) or type(error).__name__)
    outcome, run_id, step, said = after_end(sid, request["item"], reason, env, request["cwd"], watch.text)
    shutil.rmtree(scratch, ignore_errors=True)
    emit("ended", outcome=outcome, run=run_id, step=step, reason=shown(said) if said else None,
         turns=watch.turns if watch.turns else None, costUsd=round(watch.cost, 4) if watch.costed else None,
         minutes=minutes_since(started), takeover=takeover(request["cwd"], sid))
    if failure is not None:
        raise failure  # the launcher itself failed: cleaned up above, and still reported as a failure (exit 1)
    return 0


def minutes_since(started):
    return int((time.monotonic() - started) // 60)


def takeover(cwd, sid):
    return {"cwd": cwd, "command": "claude --resume %s" % sid}


def check_start(session, stream, sid):
    """None when the session came up as the launcher needs, else why not."""
    deadline = time.monotonic() + INIT_WAIT
    while session.init is None and time.monotonic() < deadline:
        if next(stream, StopIteration) is StopIteration:
            return "The session ended before it started: %s" % shown(first_line(session.error_text()) or "no output")
    if session.init is None:
        return "The session did not start within %d seconds" % INIT_WAIT
    if not plugin_loaded(session.init):
        return "The session did not load this copy of the devstride plugin"
    deadline = time.monotonic() + RECORD_WAIT
    while not presence().load(sid):
        if time.monotonic() >= deadline:
            return "The session wrote no live-status record"
        time.sleep(0.5)
    return None


def watch_session(session, watch, block, started, sid, item, env, cwd):
    """Read the session until it has ended; the reason a step is handed back, or None."""
    limit = block["maxMinutes"] * 60
    for event in session.events(timeout=TICK):
        if time.monotonic() - started >= limit:
            session.end(now=True)
            return REASONS["minutes"].format(n=block["maxMinutes"])
        if event is None:
            continue
        watch.see(event)
        kind, subtype = event.get("type"), event.get("subtype")
        if kind == "system" and subtype == "permission_denied":
            tool, call, subagent = denial_of(event)
            emit("denied", tool=tool or "a tool", subagent=subagent)
            watch.denied = True
            session.end(now=True)
            return watch.refused(tool, call)
        if kind != "result":
            continue
        denials = [d for d in event.get("permission_denials") or [] if isinstance(d, dict)]
        if denials and not watch.denied:
            first = denials[0]
            emit("denied", tool=first.get("tool_name") or "a tool", subagent=False)
            session.end(now=True)
            return watch.refused(first.get("tool_name"), first.get("tool_use_id"), first.get("tool_input"))
        if subtype == "error_max_turns":
            session.end(now=True)
            return REASONS["turns"].format(n=block["maxTurns"])
        if subtype == "error_max_budget_usd":
            session.end(now=True)
            return REASONS["budget"].format(n=block["maxBudgetUsd"])
        if event.get("is_error") or (isinstance(subtype, str) and subtype.startswith("error")):
            session.end(now=True)
            return REASONS["error"].format(line=first_line(event.get("result")) or subtype or "unknown")
        # The turn-end rule.
        if step_open(sid, item, env, cwd) is None:
            session.end()
            return None
        if record_shows_background(sid):
            continue
        session.end(now=True)
        return REASONS["open"].format(line=first_line(watch.text) or "no message")
    return REASONS["exited"].format(n=session.returncode)


# --- the probe -----------------------------------------------------------------------------------

NEEDED = ("stream", "refused-prompt", "allowed-tool", "plugin-loaded", "end")
CONTROLS = ("stream", "second-message", "refused-prompt", "allowed-tool", "turn-limit", "budget-limit",
            "session-name", "plugin-loaded", "background-wake", "end", "interrupt", "interrupt-signal",
            "prompt-route", "prompt-hook", "answer-schema", "resume")
LEAN = ("CLAUDE_CODE_DISABLE_CLAUDE_MDS", "CLAUDE_CODE_DISABLE_AUTO_MEMORY", "CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS",
        "CLAUDE_CODE_DISABLE_BUNDLED_SKILLS")
PROBE_WAIT = 120


class Probe:
    """Tiny real sessions in a throwaway folder: the cheapest model at low effort, a 25-cent cap,
    the plugin's live status off for the child, so a probe never shows on the Fleet."""

    def __init__(self, program, folder):
        self.program, self.folder = program, folder
        self.settings = os.path.join(folder, "settings.json")
        with open(self.settings, "w", encoding="utf-8") as handle:
            json.dump({"remoteControlAtStartup": False}, handle)
        self.env = {key: value for key, value in os.environ.items() if key not in FOREIGN}
        self.env.update({name: "1" for name in LEAN})
        self.env["DEVSTRIDE_PRESENCE"] = "0"
        self.sign_in = None

    def session(self, persist=False, settings=None, cwd=None, **options):
        # No user or local settings: a person's own allow rules would answer the very prompts the
        # probe needs refused. The throwaway folder has no project settings of its own.
        extra = ["--strict-mcp-config", "--setting-sources", "project", "--settings", settings or self.settings,
                 "--system-prompt", "You are a throwaway test session. Do exactly what each message asks, briefly."]
        if not persist:
            extra.append("--no-session-persistence")
        options.setdefault("model", "haiku")
        options.setdefault("effort", "low")
        options.setdefault("max_budget_usd", 0.25)
        session = headless().HeadlessSession(cwd or self.folder, extra_args=extra, env=self.env, claude=self.program,
                                             **options)
        return session.start()

    def turn(self, session, text=None, wait=PROBE_WAIT, until=None):
        """Send `text` (if any) and read to the next result: (events, result or None)."""
        if text is not None:
            session.send(text)
        seen, deadline = [], time.monotonic() + wait
        for event in session.events(timeout=1):
            if event is not None:
                seen.append(event)
                if event.get("type") == "system" and event.get("subtype") == "init" and self.sign_in is None:
                    self.sign_in = event.get("apiKeySource")
                if until and until(event):
                    return seen, event
                if event.get("type") == "result":
                    return seen, event
            if time.monotonic() >= deadline:
                break
        return seen, None


def _denied(events, result):
    event = any(e.get("type") == "system" and e.get("subtype") == "permission_denied" for e in events)
    listed = bool(result and result.get("permission_denials"))
    return event, listed


def probe_control(probe, name):
    """(works, detail) for one control."""
    folder = probe.folder
    if name == "stream":
        s = probe.session()
        events, result = probe.turn(s, "Reply with the single word ok.")
        s.end(now=True)
        good = bool(s.init) and bool(result) and result.get("subtype") == "success"
        return good, "init %s, result %s" % ("came" if s.init else "missing", (result or {}).get("subtype"))
    if name == "second-message":
        s = probe.session()
        _, one = probe.turn(s, "Reply with the single word one.")
        _, two = probe.turn(s, "Reply with the single word two.")
        s.end(now=True)
        good = bool(one and two) and one.get("session_id") == two.get("session_id")
        return good, "two results under one session id" if good else "no second result"
    if name in ("refused-prompt", "allowed-tool"):
        target = os.path.join(folder, name + ".txt")
        rules = ["Bash(touch *)"] if name == "allowed-tool" else []
        s = probe.session(allowed_tools=rules)
        events, result = probe.turn(s, "Run exactly this command with the Bash tool: touch %s ; then reply done." % target)
        s.end(now=True)
        event, listed = _denied(events, result)
        made = os.path.exists(target)
        if name == "allowed-tool":
            return bool(result) and made and not (event or listed), "the file %s, %s denial" % (
                "was made" if made else "was not made", "a" if event or listed else "no")
        how = "a permission_denied event" if event else ("only the result's list" if listed else "no denial")
        return bool(result) and not made and (event or listed), "refused with %s; the file %s" % (
            how, "exists" if made else "does not exist")
    if name == "turn-limit":
        s = probe.session(max_turns=1, allowed_tools=["Bash(echo *)"])
        _, result = probe.turn(s, "Run `echo a` with the Bash tool, then run `echo b` with the Bash tool, then reply done.")
        s.end(now=True)
        return (result or {}).get("subtype") == "error_max_turns", "result %s" % (result or {}).get("subtype")
    if name == "budget-limit":
        # The cap is checked between model calls, so the task needs several (one tool call each).
        s = probe.session(max_budget_usd=0.001, allowed_tools=["Bash(echo *)"])
        _, result = probe.turn(s, "Run `echo 1` with the Bash tool. Then, one call at a time, `echo 2` up to `echo 8`. "
                                  "Then write a 300-word note on what you ran.")
        s.end(now=True)
        if not result or not result.get("total_cost_usd"):
            return None, "the sign-in reports no cost"
        return result.get("subtype") == "error_max_budget_usd", "result %s after $%.4f" % (
            result.get("subtype"), result["total_cost_usd"])
    if name == "session-name":
        s = probe.session(name="probe name check")
        probe.turn(s, "Reply with the single word ok.")
        env = {"CLAUDE_CODE_SESSION_ID": s.session_id, "CLAUDE_PID": str(s.pid)}
        if os.environ.get("CLAUDE_CONFIG_DIR"):
            env["CLAUDE_CONFIG_DIR"] = os.environ["CLAUDE_CONFIG_DIR"]
        read = helper("claim_record").session_name(env)
        s.end(now=True)
        return read == "probe name check", "read %s" % ("the name" if read == "probe name check" else "no name")
    if name == "plugin-loaded":
        s = probe.session(plugin_dir=PLUGIN_ROOT)
        probe.turn(s, "Reply with the single word ok.")
        s.end(now=True)
        good = plugin_loaded(s.init)
        return good, "devstride %s at this plugin folder" % ("listed" if good else "not listed")
    if name == "background-wake":
        s = probe.session(allowed_tools=["Bash(sleep *)"])
        _, one = probe.turn(s, "Start `sleep 8` with the Bash tool with run_in_background set to true, then end your "
                               "turn at once without waiting for it. When it finishes later, reply with the word woke.")
        _, two = probe.turn(s, wait=90) if one else ([], None)
        s.end(now=True)
        return bool(one and two), "a second result %s without a new message" % ("came" if two else "did not come")
    if name == "end":
        s = probe.session()
        probe.turn(s, "Reply with the single word ok.")
        closed = s.end()
        t = probe.session()
        probe.turn(t, "Reply with the single word ok.")
        portable_ = helper("portable")
        portable_.terminate(t.pid)
        try:
            t._process.wait(timeout=20)
        except subprocess.TimeoutExpired:
            portable_.kill_tree(t._process)
        t._reap()
        killed = t.returncode
        return closed == 0 and killed in (143, -15), "closing the input gave %s, a terminate signal %s" % (closed, killed)
    if name in ("interrupt", "interrupt-signal"):
        s = probe.session(allowed_tools=["Bash(sleep *)"])
        started = lambda e: e.get("type") == "assistant" and any(
            isinstance(p, dict) and p.get("type") == "tool_use" for p in (e.get("message") or {}).get("content") or [])
        _, call = probe.turn(s, "Run `sleep 60` with the Bash tool in the foreground, then reply done.", until=started)
        if not call or call.get("type") == "result":
            s.end(now=True)
            return False, "the long command never started"
        time.sleep(2)
        acknowledged = s.interrupt() if name == "interrupt" else s.signal_interrupt()
        began = time.monotonic()
        _, ended = probe.turn(s, wait=30)
        quick = bool(ended) and time.monotonic() - began < 20
        try:
            _, again = probe.turn(s, "Reply with the single word ok.", wait=60)
        except headless().SessionClosed:
            again = None
        s.end(now=True)
        if name == "interrupt":
            return bool(acknowledged and quick and again), "acknowledged %s, turn ended %s, another message %s" % (
                acknowledged, "quickly" if quick else "late or never", "taken" if again else "not taken")
        if not acknowledged:
            return None, "no interrupt signal on this platform"
        return quick, "turn ended %s; another message %s" % ("quickly" if quick else "late or never",
                                                             "taken" if again else "not taken")
    if name == "prompt-route":
        a, b = os.path.join(folder, "route-a.txt"), os.path.join(folder, "route-b.txt")
        s = probe.session(prompts="host")
        s.send("Run `touch %s` with the Bash tool, then run `touch %s` with the Bash tool, then reply done." % (a, b))
        asked, deadline = 0, time.monotonic() + PROBE_WAIT
        result = None
        for event in s.events(timeout=1):
            if time.monotonic() >= deadline:
                break
            if event is None:
                continue
            request = event.get("request") if event.get("type") == "control_request" else None
            if isinstance(request, dict) and request.get("subtype") == "can_use_tool":
                asked += 1
                if asked == 1:
                    s.respond(event.get("request_id"), {"behavior": "allow", "updatedInput": request.get("input") or {}})
                else:
                    s.respond(event.get("request_id"), {"behavior": "deny", "message": "Not this one."})
            if event.get("type") == "result":
                result = event
                break
        s.end(now=True)
        good = asked >= 2 and os.path.exists(a) and not os.path.exists(b)
        return good, "%d requests; allowed %s, denied %s" % (asked, "ran" if os.path.exists(a) else "did not run",
                                                            "refused" if not os.path.exists(b) else "ran anyway")
    if name == "prompt-hook":
        target = os.path.join(folder, "hook.txt")
        hook = os.path.join(folder, "allow-hook.py")
        with open(hook, "w", encoding="utf-8") as handle:
            handle.write("import json\nprint(json.dumps({'hookSpecificOutput': {'hookEventName': 'PermissionRequest', "
                         "'decision': {'behavior': 'allow'}}}))\n")
        settings = os.path.join(folder, "hook-settings.json")
        with open(settings, "w", encoding="utf-8") as handle:
            json.dump({"remoteControlAtStartup": False, "hooks": {"PermissionRequest": [{"matcher": "Bash", "hooks": [
                {"type": "command", "command": "%s %s" % (sys.executable, hook)}]}]}}, handle)
        s = probe.session(settings=settings)
        events, result = probe.turn(s, "Run exactly this command with the Bash tool: touch %s ; then reply done." % target)
        s.end(now=True)
        return os.path.exists(target), "the hook's allow %s" % ("was obeyed" if os.path.exists(target) else "was not obeyed")
    if name == "answer-schema":
        schema = {"type": "object", "properties": {"answer": {"type": "string"}}, "required": ["answer"]}
        s = probe.session(answer_schema=schema)
        _, result = probe.turn(s, "Answer with the word ok.")
        s.end(now=True)
        out = (result or {}).get("structured_output")
        good = isinstance(out, dict) and isinstance(out.get("answer"), str)
        return good, "structured output %s" % ("matches" if good else "missing or wrong")
    if name == "resume":
        s = probe.session(persist=True)
        probe.turn(s, "Remember the word walnut. Reply with the single word ok.")
        s.end()
        t = probe.session(persist=True, resume=s.session_id)
        _, result = probe.turn(t, "Which word did I ask you to remember? Reply with that one word.")
        t.end(now=True)
        good = "walnut" in str((result or {}).get("result") or "").lower()
        return good, "the resumed session %s the earlier conversation" % ("continued" if good else "did not continue")
    return None, "unknown control"


def command_probe(argv):
    only = list(CONTROLS)
    if argv:
        if len(argv) != 2 or argv[0] != "--only":
            raise Refusal("bad-request", "usage: unattended.py probe [--only <control>,<control>]")
        only = [name for name in argv[1].split(",") if name]
        unknown = [name for name in only if name not in CONTROLS]
        if unknown:
            raise Refusal("bad-request", "unknown control %s; the controls are %s" % (unknown[0], ", ".join(CONTROLS)))
    program, claude_version = find_claude()
    import platform
    import tempfile
    results = {}
    with tempfile.TemporaryDirectory(prefix="devstride-probe-") as folder:
        probe = Probe(program, os.path.realpath(folder))
        for name in only:
            try:
                works, detail = probe_control(probe, name)
            except Exception as error:
                works, detail = False, "the probe failed: %s" % shown(first_line(str(error)) or type(error).__name__)
            results[name] = {"works": works, "detail": detail}
    print(json.dumps({"claudeCode": claude_version, "platform": platform.system(), "signIn": probe.sign_in,
                      "controls": results}, indent=1))
    return 1 if any(results.get(name, {}).get("works") is False for name in NEEDED) else 0


def main(argv):
    if not argv or argv[0] not in ("run", "probe"):
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        print("usage: unattended.py run --workflow <id> --item <item> | run --workflow release | probe [--only <controls>]", file=sys.stderr)
        return 2
    try:
        if argv[0] == "run":
            return command_run(argv[1:])
        return command_probe(argv[1:])
    except Refusal as refusal:
        sys.stderr.write("unattended: %s: %s\n" % (refusal.code, shown(str(refusal))))
        return 2
    except Exception as error:  # the launcher itself failed
        sys.stderr.write("unattended: failed: %s\n" % shown(first_line(str(error)) or type(error).__name__))
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
