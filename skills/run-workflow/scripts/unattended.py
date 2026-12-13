#!/usr/bin/env python3
"""Run one workflow with nobody at the terminal, and prove the headless controls it relies on.

  python3 -B unattended.py run --workflow <id> --item <item> [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
                              [--resume-session <uuid>] [--control-stdin [--route-prompts]]
  python3 -B unattended.py run --workflow release [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
  python3 -B unattended.py settle --session-id <uuid> --item <item> --cwd <dir> [--workflow <id>]
  python3 -B unattended.py rules --workflow <id> [--cwd <dir>]
  python3 -B unattended.py probe [--only <control>,<control>]

`rules` prints the allow and deny rules a launch of the built-in workflow in that folder would hand
Claude Code, and starts nothing. The contract is `skills/run-workflow/references/unattended.md`. This file also holds `check_block`,
the one rule for a workflow definition's `unattended` block, which `scripts/check-workflows.py`
loads by file path.
"""
import atexit
import collections
import datetime
import importlib.util
import json
import os
import queue
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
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


def check_rules(tools, where, least=1):
    """The faults of one list of allow rules found at `where`, as (path, reason) pairs."""
    if not isinstance(tools, list) or not least <= len(tools) <= MAX_TOOLS:
        return [(where, "must be a list of %d to %d allow rules" % (least, MAX_TOOLS))]
    return [("%s[%d]" % (where, n), "must be an allow rule of 1 to %d characters that does not start with - "
                                    "and holds no control character" % TOOL_MAX)
            for n, rule in enumerate(tools)
            if not isinstance(rule, str) or not 1 <= len(rule) <= TOOL_MAX or rule.startswith("-") or _controlled(rule)]


def check_block(block, where="unattended"):
    """The faults of one `unattended` block, as (path, reason) pairs, in the order the keys are read."""
    if not isinstance(block, dict):
        return [(where, "must be an object")]
    faults = check_rules(block.get("allowedTools"), where + ".allowedTools")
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
INIT_WAIT, REPORT_WAIT, TICK, KEEP_CALLS = 120, 60, 60, 200
RULES = (
    "Nobody is at this terminal: nobody can answer a question or approve a tool. "
    "Work only on what the message that gives you your work names (it names the item or the workflow to run). "
    "Never ask a question and wait for the answer. "
    "When a tool call is refused, do not retry it and do not reach the same thing another way: "
    "say in one line what was refused and end your turn. "
    "When the run that message opened has finished or stopped, do its own close-out and end your turn: "
    "do not pick another item, start a release or start another workflow. "
    "The tools and commands listed below run without asking, and so does whatever this repository's or this "
    "machine's own Claude Code settings allow, and the repository's own list (`unattended.allowedTools` in its "
    "`.claude/ds-config.json`); anything else is refused at once and ends this session. Run a "
    "command the repository's configuration names (its checks, its tests) exactly as written there, even when it "
    "is not listed: whether it may run is decided by those settings, not by you. Otherwise call a command exactly as listed: a script by its full path (never `cd` first), one "
    "command at a time (never joined with `&&`, `;` or a pipe, and never with a redirect to another file), and "
    "read a file with the Read tool, search files with the Grep and Glob tools, and change one with the Edit or "
    "Write tool (a Markdown file in the checkout's "
    "`.claude/` folder or under its `skills/` or `rules/` with `python3 -B "
    "\"${{CLAUDE_PLUGIN_ROOT}}/skills/build-item/scripts/claude_store.py\" write <path under .claude> < \"{scratch}/<name>\"`; "
    "nothing else there is yours to change), never with a shell command "
    "(`cat`, `ls`, `sed`, `echo`, `cd`, `grep`, `rg`, `find`, `git grep` and their like are all refused). "
    "Run git in the working "
    "folder, never with `-C`. To learn how a plugin script is called, read it with the Read tool or run it with "
    "`--help`. A here-document is always refused: give a script "
    "its input in a file instead, written with the Write tool in {scratch} and passed as `< {scratch}/<name>.json`, "
    "and give git a commit or merge message the same way, with `-F {scratch}/<name>.txt`, never `-m`; a pull-request, "
    "issue or comment body goes the same way, with `--body-file {scratch}/<name>.md`: a message is "
    "free text, and words in it can read as an option that is refused. Keep no memory: nothing may be written "
    "under `~/.claude`, so skip any step that asks you to remember something there. "
    "A subagent you start does not see these rules: put them, and that folder, in its prompt.")


def shared_git_folder(cwd):
    """The repository's shared git folder when it lies outside `cwd` (a linked checkout), else None:
    receipts and review ledgers live there, and a session reads only its own folders."""
    done = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], cwd=cwd,
                          capture_output=True, text=True)
    common = os.path.realpath(done.stdout.strip()) if done.returncode == 0 and done.stdout.strip() else None
    inside = common and _within(common, os.path.realpath(cwd))
    return None if not common or inside else common


# With --route-prompts a call nothing allows is put to the session's person instead of refused, and
# a person's Deny ends nothing: the session carries on without that call. Every source phrase must be
# in RULES (scripts/tests/machine-permissions.sh fails a swap that changes nothing).
ROUTED = (("nobody can answer a question or approve a tool", "nobody can answer a question"),
          ("When a tool call is refused, do not retry it and do not reach the same thing another way: "
           "say in one line what was refused and end your turn.",
           "When a person denies a tool call, do not retry it and do not reach the same thing another way: "
           "carry on with the rest of the work without it; if the work cannot be done without it, say so in "
           "one line and end your turn. When a tool call is refused with no person asked, do not retry it "
           "either: say in one line what was refused and end your turn."),
          ("anything else is refused at once and ends this session",
           "anything else is put to this session's person in DevStride and waits for their answer: an approved "
           "call runs, a denied one does not (do not retry it or reach the same thing another way), and one "
           "nobody answers in time ends this session"))


def rules_for(tools, scratch, denied=(), routed=False):
    """The text appended to the session's system prompt: the rules, the list it may use, then the
    list it may never use, whatever any list or setting allows."""
    rules = RULES
    for old, new in ROUTED if routed else ():
        rules = rules.replace(old, new)
    text = rules.format(scratch=scratch).replace("${CLAUDE_PLUGIN_ROOT}", PLUGIN_ROOT)
    text += "\nAllowed without asking:\n" + "\n".join(tools)
    return text + ("\nNever allowed, whatever allows it:\n" + "\n".join(denied) if denied else "")
REASONS = {
    "refused": "Refused with nobody to ask: {tool}",
    "turns": "Reached the turn limit ({n} turns) with nobody to ask",
    "budget": "Reached the spend limit (${n}) with nobody to ask",
    "minutes": "Reached the time limit ({n} minutes) with nobody to ask",
    "error": "The session ended on an error: {line}",
    "open": "The session ended its turn with this step still open: {line}",
    "exited": "The session's process ended (exit code {n}) with this step still open",
    "stopped": "The launcher was stopped on this machine with this step still open",
    "gone": "The session's process ended with this step still open",
    "held": "Interrupted from DevStride, and no message followed",
    "unanswered": "Nobody answered a permission request in {n} minutes: {tool}",
}
# Claude Code's words when a session to resume does not exist on this machine.
NOT_FOUND = re.compile(r"no conversation found", re.I)
WAITING_IN_DEVSTRIDE = "Waiting for a person to answer in DevStride"
NEVER_OPENED = "The session ended without its run reaching an end or a person"
# The most of the session's last message handed back as its question: past the tracker's 1,000, so the
# runner can tell a message it had to cut.
QUESTION_TEXT_MAX = 4000
TEXT_KEPT = 4 * QUESTION_TEXT_MAX  # of the agent's last message, more than any question shows
NO_RECORD = "The session wrote no live-status record"
# A run with only the plugin's signed-in connection (--sign-in-connection-only) confirms whose that is
# before the item is named: its first turn is this one identity call, nothing else.
IDENTITY_TOOL = "mcp__plugin_devstride_devstride__whoami"
IDENTITY_PROMPT = ("Call the tool %s once, with include set to [\"identity\"], and no other tool. "
                   "Then end your turn with the single word: done. This message is not your work: "
                   "your work follows in the next message." % IDENTITY_TOOL)
IDENTITY_WAIT = 120
UNCONFIRMED = ("The session's own DevStride sign-in did not name this organization as the person who "
               "enrolled this machine there")
# The organization's limits a start-run command carried (the supervisor passes them on): checked as
# a fetched block is, and used when the organization's workflow cannot be fetched with a key.
RUN_UNATTENDED = "DEVSTRIDE_RUN_UNATTENDED"
# How long a turn that ended with a person's message sent during it waits for the session to take
# that message as its next turn, before its step is handed back.
MESSAGE_GRACE = 10
NOT_ACCEPTED = "DevStride did not accept the session's live status, so it would not show on the Fleet"
REFUSALS = ("bad-request", "nested", "no-workflow", "no-claude", "claude-too-old", "cannot-report",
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


def permissions():
    """What a routed permission request sends, and how its answer is built (the machine skill's module)."""
    folder = os.path.join(PLUGIN_ROOT, "skills/machine/scripts")
    return _load("devstride_permission_requests", os.path.join(folder, "permission_requests.py"), folder)


def results():
    return _load("devstride_run_result", os.path.join(HERE, "run_result.py"))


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


SWITCHES = {"--control-stdin": "controlStdin", "--route-prompts": "routePrompts", "--leased": "leased",
            "--key-connection-only": "keyConnectionOnly", "--sign-in-connection-only": "signInConnectionOnly"}
# As a rule, every tool of a server: the plugin's own DevStride connection, signed in as a person,
# and a connection named devstride that a settings or repository file gives the session.
OWN_SERVER = "mcp__plugin_devstride_devstride"
NAMED_SERVER = "mcp__devstride"


def key_connection_only(tools, denied):
    """The rules for a session that may use only the keyed DevStride connection: no tool of the
    plugin's own signed-in connection is allowed, and the whole server is denied (a deny rule wins
    over any allow rule a settings file adds)."""
    return [rule for rule in tools if not rule.startswith(OWN_SERVER + "__")], list(denied) + [OWN_SERVER]


def sign_in_connection_only(tools, denied):
    """The rules for a session that may use only the plugin's own signed-in DevStride connection:
    no tool of a server named devstride is allowed, and that whole server is denied. For a folder
    whose key the starting program could not read: such a server may still be loaded from a file
    it does not check."""
    return [rule for rule in tools if not rule.startswith(NAMED_SERVER + "__")], list(denied) + [NAMED_SERVER]


def keyed_connection(cwd, env):
    """(a private folder, the connection file in it) for a session that gets ONE DevStride connection:
    the key this folder resolves to, by the rule the starting program checked, written as the only
    server Claude Code is given. So what was checked is what runs: a server a repository file or
    another settings file names under the same name is never loaded. Refused when no key resolves,
    or when it is not for the organization the starting program names (DEVSTRIDE_SUPERVISED_ORG_ID)."""
    connection = helper("devstride_connection")
    try:
        values = connection.credentials(env, connection.config_file(env), connection.project_places(cwd, cwd))
    except connection.Problem as problem:
        raise Refusal("organization-unconfirmed", "--key-connection-only: this folder resolves no DevStride key (%s)" % problem.text)
    wanted = env.get("DEVSTRIDE_SUPERVISED_ORG_ID")
    if wanted and values.get("DEVSTRIDE_ORG_ID") != wanted:
        raise Refusal("organization-unconfirmed", "--key-connection-only: this folder's DevStride key is for another organization")
    entry = {"type": "http", "url": values["base"] + "/mcp",
             "headers": {header: values[name] for name, header in connection.HEADERS.items() if values.get(name)}}
    folder = tempfile.mkdtemp(prefix="devstride-connection-")  # the owner's alone, and never one the session may read
    path = os.path.join(folder, "mcp.json")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        json.dump({"mcpServers": {connection.SERVER_NAME: entry}}, handle)
    return folder, path


def parse_run(argv):
    request = {"cwd": os.getcwd(), "sessionId": None, "pluginDir": None, "resumeSession": None,
               "controlStdin": False, "routePrompts": False, "leased": False, "keyConnectionOnly": False,
               "signInConnectionOnly": False}
    flags = {"--workflow": "workflow", "--item": "item", "--cwd": "cwd", "--session-id": "sessionId",
             "--plugin-dir": "pluginDir", "--resume-session": "resumeSession"}
    argv = list(argv)
    while argv:
        flag = argv.pop(0)
        if flag in SWITCHES:
            request[SWITCHES[flag]] = True
            continue
        if flag not in flags or not argv:
            raise Refusal("bad-request", "usage: unattended.py run --workflow <id> --item <item> [--cwd <dir>] "
                                         "[--session-id <uuid>] [--plugin-dir <dir>] [--resume-session <uuid>] "
                                         "[--control-stdin [--route-prompts]] [--leased] "
                                         "[--key-connection-only | --sign-in-connection-only]")
        request[flags[flag]] = argv.pop(0)
    if request["routePrompts"] and not request["controlStdin"]:
        raise Refusal("bad-request", "--route-prompts needs --control-stdin: an answer arrives on the launcher's input")
    if request["keyConnectionOnly"] and request["signInConnectionOnly"]:
        raise Refusal("bad-request", "--key-connection-only and --sign-in-connection-only: one connection, not both")
    if request["resumeSession"] is not None:
        if not UUID.match(request["resumeSession"]):
            raise Refusal("bad-request", "--resume-session is a UUID")
        if request["sessionId"] not in (None, request["resumeSession"]):
            raise Refusal("bad-request", "--resume-session carries the session --session-id names on")
        request["sessionId"] = request["resumeSession"]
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
    program, reason = helper("portable").native_claude()
    if not program:
        raise Refusal("no-claude", reason)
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


def carried_block(text):
    """(block, workflow) from the limits a start-run command carried, or None when it carried none.
    Refused bad-unattended-block when they are not the shape the server sends, or not a sound block."""
    if not text:
        return None
    try:
        given = json.loads(text)
    except ValueError:
        given = None
    if not (isinstance(given, dict) and isinstance(given.get("block"), dict)
            and isinstance(given.get("workflowId"), str) and given["workflowId"]
            and isinstance(given.get("name"), str) and isinstance(given.get("version"), int)
            and not isinstance(given.get("version"), bool)):
        raise Refusal("bad-unattended-block", "the limits the start-run carried are not readable")
    faults = check_block(given["block"])
    if faults:
        raise Refusal("bad-unattended-block", "%s %s" % faults[0])
    return given["block"], {"id": given["workflowId"], "name": given["name"], "version": given["version"],
                            "source": "organization", "fallback": None}


def resolve_block(builtin, item, cwd, env, top, carried=None):
    """(block, workflow, fallback): the `unattended` block that governs, from the workflow the
    organization published for the item when DevStride sends one whole and sound, else, when it
    could not be asked (no key), did not answer or sent one this launcher cannot use, from the limits
    the start-run command carried (`carried`, the text of RUN_UNATTENDED), else from the built-in
    definition."""
    report = helper("workflow_report")
    connection = helper("devstride_connection")
    trigger = builtin.get("startsWhen")
    fallback, chosen = "not-fetched", None
    if item is None:
        # A repository-wide run has no item to ask DevStride about: the built-in block governs.
        return builtin_block(builtin, "no-item")
    from_command = carried_block(carried)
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
    if not chosen and from_command:
        # A run signed in through the browser holds no key to ask with, and a fetched workflow may
        # not be usable here (one that needs a newer plugin): the limits DevStride sent with the
        # start, from the workflow it matched, govern then, never the built-in's.
        return from_command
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


def pinned_block(workflow_id, item, cwd, sid, fresh):
    """(block, workflow) for the run this launch would carry on, given `fresh`, the block that would
    govern a new run. The session's entry resumes the session's own open run for the item, else
    adopts the newest unfinished one another session left here; that run keeps the definition it
    pinned when it started. Its block governs when it is no looser than `fresh`: each of its allow
    rules is one of fresh's and each limit is no higher. Otherwise each limit is the lower of the two
    and the allow rules are those both list: a run's state is written by the step runner on whatever
    definition it was handed, so a looser pinned block (an older version, or one a session wrote
    itself) never widens what a later session may do, and the newest never widens a stricter pinned
    one either. Found exactly as the step runner finds it, and read only: nothing is taken over."""
    block, workflow = fresh
    if item is None:
        return fresh
    runner_ = _load("devstride_workflow", WORKFLOW)
    try:
        runner_.load_helpers()
        world = runner_.World()
        try:
            _, state = runner_.find_run(world, {"item": item}, sid, carry=False)
            if state["outcome"] or not runner_.runs_workflow(state, workflow_id):
                raise runner_.Refuse("no-run", "ended or another workflow")
        except runner_.Refuse:
            _, state, _, _ = runner_.adopt(world, {"item": item, "workflow": workflow_id}, sid, os.path.realpath(cwd))
    except Exception:  # no such run (the runner's refusal), or one it would not carry on: fresh governs
        return fresh
    definition = state.get("definition") or {}
    pinned = definition.get("unattended")
    if not isinstance(pinned, dict) or check_block(pinned):
        return block, dict(workflow, pinned="no-block", runId=state.get("runId"))
    if not (set(pinned["allowedTools"]) <= set(block["allowedTools"])
            and all(pinned[key] <= block[key] for key in BLOCK_LIMITS)):
        # Neither block governs whole: each measure is the stricter of the two, and only the allow
        # rules both list, so a pinned block never widens the newest nor the newest the pinned.
        both = dict(block, allowedTools=[rule for rule in block["allowedTools"] if rule in pinned["allowedTools"]],
                    **{key: min(pinned[key], block[key]) for key in BLOCK_LIMITS})
        return both, dict(workflow, pinned="stricter-of-both", runId=state.get("runId"))
    return pinned, {"id": definition.get("id"), "name": definition.get("name"), "version": definition.get("version"),
                    "source": "run", "fallback": None, "runId": state.get("runId"), "pinned": "governs"}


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
# The read-only DevStride lookups the plugin's own steps make in any repository, whatever the
# workflow lists, under both names the connection goes by: in a repository whose configuration
# names no work types (no `hierarchyRoles`, as straight after setup), the build loop's selection and
# working base ask for the work-type hierarchy, and a build reads its item's behaviors (a workflow
# copied before the build read them lists no such tool); a lookup it must ask for ends a run nobody watches.
LOOKUPS = ("mcp__plugin_devstride_devstride__get_work_type_hierarchy", "mcp__devstride__get_work_type_hierarchy",
           "mcp__plugin_devstride_devstride__list_behaviors", "mcp__devstride__list_behaviors")
# What every unattended session needs whatever its workflow lists: the plugin's folder read, its
# scripts run by their own path, the step runner's wait (a step agent's stall timer, a 60-second
# retry), the lookups above and a notice to the person.
RUNTIME_TOOLS = (PLUGIN_READ, "Bash(${CLAUDE_PLUGIN_ROOT}/*)", "Bash(\"${CLAUDE_PLUGIN_ROOT}/*)", "Bash(sleep *)",
                 *LOOKUPS, "PushNotification")
REPOSITORY_LIST = ".claude/ds-config.json unattended.allowedTools"


def repository_tools(top, cwd):
    """The repository's own allow rules for every session nobody watches: `unattended.allowedTools`
    in its .claude/ds-config.json, its own commands that no workflow can name. The deny floor still
    wins over them."""
    section = read_config(top, cwd).get("unattended")
    rules = section.get("allowedTools") if isinstance(section, dict) else None
    if rules is None:
        return []
    faults = check_rules(rules, REPOSITORY_LIST, least=0)
    if faults:
        raise Refusal("bad-unattended-block", "%s %s" % faults[0])
    return list(rules)


def tool_list(block, extra=()):
    """The block's rules, then the launcher's own (RUNTIME_TOOLS), then `extra` (the repository's),
    with the plugin folder put in: each rule naming it once as the path is given and, when the
    resolved path differs, once more resolved."""
    given, real = PLUGIN_ROOT, os.path.realpath(PLUGIN_ROOT)
    tools = []
    for rule in list(block["allowedTools"]) + list(RUNTIME_TOOLS) + list(extra):
        for root in ([given, real] if "${CLAUDE_PLUGIN_ROOT}" in rule and real != given else [given]):
            filled = rule.replace("${CLAUDE_PLUGIN_ROOT}", root)
            if filled not in tools:
                tools.append(filled)
    return tools


# The deny floor: what no unattended session may do, whatever its workflow's list, the repository's
# settings or the machine's settings allow. A deny rule wins over every allow rule. `{root}` is the
# plugin folder; each Edit and Write rule is put in for each folder it names. How Claude Code
# matches each shape is proven on a real Claude Code by `probe --only deny-rules`.
def _either_side(command, flag):
    """The four places a flag can stand in a command line: alone, first, last, between."""
    return ["Bash(%s %s)" % (command, flag), "Bash(%s %s *)" % (command, flag), "Bash(%s * %s)" % (command, flag),
            "Bash(%s * %s *)" % (command, flag)]


DENY_COMMANDS = (
    # git: any option before the subcommand (`-c`, `-C`, `--exec-path`) would step around every rule below
    ["Bash(git -*)"]
    # a push that forces, mirrors, prunes or names another repository. Git takes any unique start of
    # a long option (`--mir` is `--mirror`), so each rule ends at the shortest unique start. Deleting a
    # remote branch stays allowed: Build deletes its own story branch once it lands, and Release its
    # release branch; a protected branch is the repository host's and the merge guard's to refuse.
    + [rule for flag in ("--force", "-f") for rule in _either_side("git push", flag)]
    + ["Bash(git push %s*)" % flag for flag in ("--m", "--al", "--pru", "--rep", "--e")]
    + ["Bash(git push * %s*)" % flag for flag in ("--m", "--al", "--pru", "--rep", "--e")]
    + ["Bash(git push * +*)"]
    # a program git would run for a fetch, a push or a rebase, a hook it would skip, or a file it would write
    + ["Bash(git * %s*)" % flag for flag in ("--upl", "--rece", "--exe", "--no-ve", "--output")]
    # (one command's own options can make a start unique sooner: `rebase --ex` is `--exec`, `ls-remote --u` is `--upload-pack`)
    + ["Bash(git ls-remote %s*)" % flag for flag in ("-u", "--u")] + ["Bash(git ls-remote * %s*)" % flag for flag in ("-u", "--u")]
    + ["Bash(git rebase %s*)" % flag for flag in ("-x", "--ex")] + ["Bash(git rebase * %s*)" % flag for flag in ("-x", "--ex")]
    + [
       "Bash(git commit -n*)", "Bash(git commit * -n*)"]
    # a branch moved by force (deleting one, even with -D, stays allowed: Release deletes its own)
    + ["Bash(git branch %s*)" % flag for flag in ("-f", "-M", "-C")]
    + ["Bash(git branch * %s*)" % flag for flag in ("-f", "-M", "-C")] + ["Bash(git branch *--force*)"]
    # a remote added, changed or removed, and a branch's setting given a second value (which git reads
    # as a value to replace: `git config branch.x.remote <address> origin` points it elsewhere)
    + ["Bash(git remote %s*)" % verb for verb in ("add", "set-url", "rename", "remove", "rm", "set-head", "set-branches")]
    + ["Bash(git config branch.* * *)"]
    # git settings that can hold a credential, listings of them all, and the settings file opened in an
    # editor: Claude Code lets a session read git settings without asking, whatever its list says. Each
    # option ends at its shortest unique start (`--li` is `--list`, `--get-r` is `--get-regexp`, `--ed`
    # is `--edit`); a key in capitals is not matched
    + ["Bash(git config %s*)" % word for word in ("http.", "credential.", "list", "get ", "edit", "-l", "-e")]
    + ["Bash(git config * %s*)" % word for word in ("http.", "credential.", "-l", "-e")]
    + [rule for flag in ("--li", "--get-r", "--get-a", "--get-u", "--ed")
       for rule in ("Bash(git config %s*)" % flag, "Bash(git config * %s*)" % flag)]
    + ["Bash(git credential*)"]
    # a script outside the plugin's folders, the unattended marker set or cleared (a command that only
    # names it, such as a pull-request title, runs), a second unattended session (the launcher also
    # refuses to start inside one), or the plugin's own machine and update tools
    + ["Bash(%s */../*)" % program for program in ("python3", "python", "bash", "sh")]
    + ["Bash(python* *%s*)" % name for name in ("unattended.py", "headless_session.py", "/skills/machine/scripts/",
                                                 "/skills/update/scripts/", "/skills/setup/scripts/drill-token")]
    + ["Bash(*DEVSTRIDE_UNATTENDED=*)", "Bash(*unset DEVSTRIDE_UNATTENDED*)", "Bash(*-u DEVSTRIDE_UNATTENDED*)",
       "Bash(claude)", "Bash(claude *)"]
    # the GitHub sign-in's token printed (`--show-token`, or `-t` alone or in a cluster of short
    # options after `-a`: `-at`, `-aat`), and a local file sent to GitHub by `gh api` (`--input
    # <file>`, a field read from `@<file>`), which would carry a credential file out
    + ["Bash(gh auth token*)", "Bash(gh auth status*--show-token*)", "Bash(gh auth status* -t*)",
       "Bash(gh auth status* -a*t*)", "Bash(gh api *--input*)", "Bash(gh api *=@*)"])
# Plugin scripts run by their own path that the python-named rules above refuse by name: the machine
# and update tools (they run `claude` and change the installed plugin), the drill token tool (it runs
# `claude`), the launcher and its session module; the maintainer folder `scripts/` (its generators
# rewrite the plugin's own files, and no skill runs anything there); and a path one level above the
# plugin's folder.
DENY_PLUGIN_PATHS = ("skills/machine/scripts/*", "skills/update/scripts/*", "skills/setup/scripts/drill-token.py*",
                     "skills/run-workflow/scripts/unattended.py*", "skills/run-workflow/scripts/headless_session.py*",
                     "scripts/*", "../*")
DENY_EDITS = ("Edit(/{folder}/.claude/**)", "Write(/{folder}/.claude/**)")


def _within(path, folder):
    """Whether `path` is `folder` or lies inside it; never across drives (Windows), which is outside."""
    try:
        return os.path.commonpath([path, folder]) == folder
    except ValueError:
        return False


def deny_list(cwd, top):
    """The deny floor for a session in `cwd`: the commands, then no edit or write of the checkout's
    or the person's Claude Code settings (where `.claude/ds-config.json` names the commands the
    plugin's hooks run), and none of the plugin's own files unless it is being built in this checkout."""
    folders = []
    for folder in (cwd, top):
        for form in (folder, os.path.realpath(folder)) if folder else ():
            if form not in folders:
                folders.append(form)
    rules = list(DENY_COMMANDS)
    real_root = os.path.realpath(PLUGIN_ROOT)
    # a plugin script run by its own path, out of the plugin's folder through `/../`
    rules += ["Bash(%s/*/../*)" % root for root in dict.fromkeys((PLUGIN_ROOT, real_root))]
    rules += ["Bash(%s%s/%s)" % (quote, root, path) for root in dict.fromkeys((PLUGIN_ROOT, real_root))
              for quote in ("", '"') for path in DENY_PLUGIN_PATHS]
    # the maintainer folder through an interpreter too (Release may run python3, bash or sh on any
    # path under the plugin's folder)
    rules += ["Bash(%s *%s/scripts/*)" % (program, root) for root in dict.fromkeys((PLUGIN_ROOT, real_root))
              for program in ("python*", "bash", "sh")]
    rules += [rule.format(folder=folder) for folder in folders for rule in DENY_EDITS]
    rules += ["Edit(~/.claude/**)", "Write(~/.claude/**)"]
    inside = any(_within(real_root, os.path.realpath(folder)) for folder in folders)
    if not inside:
        for root in dict.fromkeys((PLUGIN_ROOT, real_root)):
            rules += ["Edit(/%s/**)" % root, "Write(/%s/**)" % root]
    return rules


def child_environment(name):
    env = {key: value for key, value in os.environ.items() if key not in FOREIGN and key != RUN_UNATTENDED}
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
        self.text_id = None  # the message id of the text kept, when Claude Code gave one
        self.turns = 0
        self.cost = 0.0
        self.costed = False
        self.denied = False
        self.person_denied = set()  # the calls a person denied through a routed prompt: they end no step
        self.cause = None  # why the launcher ended the session: a key of REASONS, or None when it ended by itself
        self.held = False  # ended because an interrupt's hold ran out: handed back, but nothing was asked

    def see(self, event):
        if event.get("type") == "assistant":
            message = event.get("message") or {}
            said = []
            for part in message.get("content") or []:
                if not isinstance(part, dict):
                    continue
                if part.get("type") == "tool_use" and isinstance(part.get("id"), str):
                    self.calls[part["id"]] = (part.get("name"), part.get("input"))
                    while len(self.calls) > KEEP_CALLS:
                        self.calls.popitem(last=False)
                elif part.get("type") == "text" and isinstance(part.get("text"), str) and part["text"].strip():
                    said.append(part["text"])
            if said:
                # The agent's last message is all of its text blocks, which Claude Code may print on
                # lines of their own under one message id: a block of the same message adds to it.
                ident = message.get("id") if isinstance(message.get("id"), str) else None
                joined = "\n\n".join(said)
                self.text = (self.text + "\n\n" + joined if ident and ident == self.text_id else joined)[:TEXT_KEPT]
                self.text_id = ident
        elif event.get("type") == "result":
            if isinstance(event.get("num_turns"), int):
                self.turns += event["num_turns"]
            if isinstance(event.get("total_cost_usd"), (int, float)):
                # The session's spend so far, not the turn's: proven by `probe --only cost-total`.
                self.cost = max(self.cost, event["total_cost_usd"])
                self.costed = True

    def refused(self, tool, call_id, given=None):
        """The reason a refused call hands its step back: the tool and, for a command, its program's
        name, never its arguments, which can carry a password the history must not keep."""
        name, call_input = self.calls.get(call_id, (tool, given)) if call_id else (tool, given)
        tool = tool or name or "a tool"
        program = program_of(call_input.get("command")) if isinstance(call_input, dict) else ""
        return REASONS["refused"].format(tool=tool) + (": " + program if program else "")


ASSIGNMENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
PROGRAM = re.compile(r"^[A-Za-z0-9._+-]{1,64}$")


def program_of(command):
    """The name of the program a command line runs (its first word that is not a variable set for
    it, without its folder), or "" when there is none fit to show. Words are read as the shell reads
    them, so a quoted value with spaces in it stays one word; a line the shell could not read
    (an unclosed quote), or a variable set from a command's output, shows nothing."""
    try:
        words = shlex.split(first_line(command))
    except ValueError:
        return ""
    for word in words:
        if ASSIGNMENT.match(word):
            if "$(" in word or "`" in word:
                return ""  # a substitution's words would be read as the program
            continue
        name = os.path.basename(word)
        return name if PROGRAM.match(name) else ""
    return ""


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


def after_end(sid, item, reason, env, cwd, last_text="", asks=False):
    """(outcome, run id, step id, reason, the run as its status told it or None) once the session
    has ended; hands back each issued step (`handedBack` in that last value). `reason` is the ending's, or None when the session ended by itself with nothing to say.
    `asks`: the session ended its turn by itself with the step still open, so its last words ask its
    person something, and each hand-back is a question for them."""
    if helper("session_stop").read(sid):
        return "stopped", None, None, "A person stopped this session", None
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
        # Only a session that ended its turn by itself, step still open, was asking its person
        # something (its last words): that hand-back is a question. An error, an exit, a limit, a
        # refusal or a stop is not.
        asking = bool(asks or not reason)
        request = {"runId": run["runId"], "stepId": step, "attempt": attempt,
                   "reason": reason or REASONS["open"].format(line=first_line(last_text) or "no message"),
                   "question": asking, "session": sid}
        if asking and str(last_text or "").strip():
            # The person is asked the session's whole last message, not only its first line: agents
            # tend to open with a summary and ask at the end. The runner cuts it to the tracker's limit.
            request["questionText"] = str(last_text)[:QUESTION_TEXT_MAX]
        said = runner("hand-back", request, env, cwd) or {}
        if said.get("action") == "stopped":
            handed[run["runId"]] = said.get("reason") or reason
            emit("handed-back", run=run["runId"], step=step, reason=shown(handed[run["runId"]]))
    answer = runner("status", {"all": True, "session": sid}, env, cwd) or {}
    mine = next((run for run in answer.get("runs") or [] if is_mine(run, item)), None)
    if mine is None and item is None:
        # The backstop check opened no run: nothing was waiting long enough, or another machine
        # started the release. That is a normal end, said in the session's own last line.
        if reason:
            return "failed", None, None, reason, None
        return "finished", None, None, first_line(last_text) or "The backstop check started no release", None
    if mine is None:
        whole = runner("status", {"item": item, "session": sid}, env, cwd) or {}
        if whole.get("state") == "finished":
            return "finished", whole.get("runId"), None, None, None
        if whole.get("state") == "waiting":
            # A run DevStride holds for a person to answer an approval or do a step by hand: its result
            # says a person acts next, read from this status (no saved state of it is on this machine).
            seen = {"run": whole.get("runId"), "runState": "waiting", "stopKind": None, "openStep": None,
                    "lastCompletedStep": None}
            return "waiting", whole.get("runId"), None, WAITING_IN_DEVSTRIDE, seen
        return "failed", whole.get("runId"), None, reason or NEVER_OPENED, None
    run_id, step = mine["runId"], (mine.get("position") or {}).get("stepId")
    stopped = mine.get("stopped") or {}
    # The run as its status tells it, for a run whose saved state is not on this machine (one whose
    # steps DevStride hands out): what the result says is safe next is worked out from this.
    seen = {"run": run_id, "runState": mine.get("state"), "stopKind": stopped.get("kind"),
            "openStep": {"id": step, "attempt": None} if step else None, "lastCompletedStep": None}
    if run_id in handed:
        return "waiting", run_id, step, handed[run_id], dict(seen, handedBack=True)
    if mine.get("state") == "stopped" and stopped.get("kind") == "needs-person":
        return "waiting", run_id, step, stopped.get("reason") or reason, seen
    if mine.get("state") == "waiting":
        # DevStride waits for a person to answer an approval or do a step by hand.
        return "waiting", run_id, step, WAITING_IN_DEVSTRIDE, seen
    return "failed", run_id, step, stopped.get("reason") or reason or NEVER_OPENED, seen


def claims_of(sid, since, env, top, cwd):
    """The claims the session took, as DevStride holds them now (run_result.claim_rows), or None
    when this machine holds no key that may read them or DevStride did not answer."""
    connection = helper("devstride_connection")
    try:
        creds = connection.credentials(env, connection.config_file(env), connection.project_places(top, cwd), reporter=False)
        answer = connection.call_tool("list_claims", {"state": "all", "since": since, "limit": 500}, creds)
    except Exception:
        return None
    rows = answer.get("data") if isinstance(answer, dict) else answer
    return results().claim_rows(rows, sid) if isinstance(rows, list) else None


def write_ending(result, ending, cause, env, top, leased=False, launched=True, **more):
    """Write the launch's ending into its result: the one record the program that started it reads.
    `ending` is after_end's answer; the run's own steps come from the step runner's saved state."""
    outcome, run_id, step, said, seen = ending
    handed = bool((seen or {}).get("handedBack"))
    sid, item, cwd = result["sessionId"], result["item"], result["cwd"]
    ask = {"describe": True, "session": sid, "item": item}
    if run_id:
        ask["runId"] = run_id
    described = (runner("result", ask, env, cwd) or {}).get("described") or seen or {}
    opened = described.get("openStep") if outcome != "finished" else None
    module = results()
    result.update(
        state="ended", endedAt=now_iso(), launched=launched, outcome=outcome, reason=shown(said) if said else None,
        run=run_id or described.get("run"), lastCompletedStep=described.get("lastCompletedStep"),
        openStep=dict(opened, handedBack=handed) if opened else None,
        holds={"claims": claims_of(sid, result["firstStartedAt"], env, top, cwd),
               "checkout": module.checkout_of(cwd, leased and launched, outcome)},
        next=module.next_for(outcome, cause, described, handed, launched, bool(more.get("resumeFailed"))), **more)
    return module.write(result)


NESTED = "this session itself runs with nobody at the terminal; it never starts another"


def command_run(argv):
    if os.environ.get("DEVSTRIDE_UNATTENDED") == "1":
        raise Refusal("nested", NESTED)
    request = parse_run(argv)
    result = results().begin(request["sessionId"], request["workflow"], request["item"], request["cwd"], now_iso(),
                             request["leased"])
    try:
        return run_session(request, result)
    except Exception as error:
        if result["state"] == "running":
            # Refused before any session started, or the launcher itself failed: the result still says how.
            refused = isinstance(error, Refusal)
            said = "%s: %s" % (error.code, error) if refused else REASONS["error"].format(
                line=first_line(str(error)) or type(error).__name__)
            result["holds"]["checkout"] = results().checkout_of(result["cwd"], False, "failed")
            result.update(state="ended", endedAt=now_iso(), outcome="failed", reason=shown(said),
                          next=results().next_for("failed", "launch" if refused else "error", {}, launched=False))
            results().write(result)
        raise


def run_session(request, result):
    builtin = builtin_definition(request["workflow"])
    program, claude_version = find_claude()
    name = NO_ITEM_NAME.get(request["workflow"]) or "%s %s" % (request["item"], builtin.get("name") or request["workflow"])
    env = child_environment(name)
    top = start_checks(request["cwd"], env)
    sid = request["sessionId"]
    block, workflow = pinned_block(request["workflow"], request["item"], request["cwd"], sid,
                                   resolve_block(builtin, request["item"], request["cwd"], env, top,
                                                 os.environ.get(RUN_UNATTENDED)))
    tools = tool_list(block, repository_tools(top, request["cwd"]))
    denied = deny_list(request["cwd"], top)
    private, only = None, []
    if request["keyConnectionOnly"]:
        tools, denied = key_connection_only(tools, denied)
        private, config = keyed_connection(request["cwd"], env)
        atexit.register(shutil.rmtree, private, True)  # the key's file never outlives the launcher, however it ends
        only = ["--strict-mcp-config", "--mcp-config=%s" % config]
    elif request["signInConnectionOnly"]:
        tools, denied = sign_in_connection_only(tools, denied)
        if IDENTITY_TOOL not in tools:
            tools = tools + [IDENTITY_TOOL]  # the first turn's one call, whatever the block lists
    # The session's own folder for the files it hands a script as input (a here-document is refused).
    scratch = tempfile.mkdtemp(prefix="devstride-unattended-")
    resuming = request["resumeSession"] is not None
    session = headless().HeadlessSession(
        request["cwd"], session_id=None if resuming else sid, resume=sid if resuming else None, name=name,
        allowed_tools=tools, denied_tools=denied, max_turns=block["maxTurns"],
        max_budget_usd=block["maxBudgetUsd"], model=block.get("model"), effort=block.get("effort"),
        prompts="host" if request["routePrompts"] else "none",
        append_system_prompt=rules_for(tools, scratch, denied, request["routePrompts"]), plugin_dir=request["pluginDir"],
        extra_args=only + ["--add-dir=%s" % folder for folder in (scratch, shared_git_folder(request["cwd"])) if folder],
        env=env, claude=program)
    started = time.monotonic()
    watch = Watch()

    live = {"session": True}

    def interrupted(signum, frame):
        # Once the session has ended, a signal changes nothing: what follows hands the step back.
        if live["session"]:
            raise Interrupted()
    for name_ in ("SIGTERM", "SIGINT", "SIGHUP"):
        number = getattr(signal, name_, None)
        if number is not None and signal.getsignal(number) is not signal.SIG_IGN:
            signal.signal(number, interrupted)
    steer = Steer() if request["controlStdin"] else None
    controls = queue.Queue() if request["routePrompts"] else None
    if request["controlStdin"]:
        read_controls(live, steer, controls)

    reason, failure, resume_failed, cause, launched, unconfirmed = None, None, False, None, False, False
    try:
        session.start()
        stream = session.events(timeout=0.5)
        # The session's start hooks run before any message: nothing is sent until DevStride has
        # accepted its live status, so the item never reaches a session the Fleet cannot show.
        failed = check_reported(session, stream, sid, started, block)
        if not failed and request["signInConnectionOnly"]:
            # Only the plugin's own sign-in: whose it is is confirmed by one identity call before the
            # item is named, so no item text reaches a session signed in to another organization. What
            # an earlier whoami of a resumed session named is removed first: only this turn's counts.
            if helper("reporter_credential").forget_session_org(sid, env):
                session.send(IDENTITY_PROMPT)
                failed = check_start(session, stream, started, block) or check_identity(
                    session, stream, sid, started, block, watch, env)
            else:
                failed = UNCONFIRMED
            unconfirmed = failed == UNCONFIRMED
        elif not failed:
            # Claude Code says nothing more on a stream input until its first message arrives: send the
            # entry command, then check that the session came up as the launcher needs.
            session.send(ENTRY[request["workflow"]].format(item=request["item"]))
            failed = check_start(session, stream, started, block)
        if not failed and request["signInConnectionOnly"]:
            session.send(ENTRY[request["workflow"]].format(item=request["item"]))
        if failed:
            session.end(now=True)
            reason, cause = failed, "start"
            resume_failed = resuming and bool(NOT_FOUND.search(session.error_text() or ""))
        else:
            launched = True
            result.update(launched=True, sessionPid=session.pid)
            results().write(result)
            emit("started", sessionId=sid, name=name, pid=session.pid, result=results().path(sid), claudeCode=claude_version,
                 signIn=(session.init or {}).get("apiKeySource"), workflow=workflow, allowedTools=tools,
                 deniedTools=denied, limits={key: block[key] for key in BLOCK_LIMITS}, model=block.get("model"),
                 effort=block.get("effort"), cwd=request["cwd"])
            if steer is not None:
                steer.attach(session)
            reason = watch_session(session, watch, block, started, sid, request["item"], env, request["cwd"],
                                   steer, controls)
            cause = watch.cause
    except Interrupted:
        session.end(now=True)
        reason, cause = REASONS["stopped"], "stopped"
    except headless().SessionClosed:
        session.end(now=True)
        reason, cause = REASONS["exited"].format(n=session.returncode), "exited"
    except Exception as error:  # anything else: the session is never left running with nobody watching it
        session.end(now=True)
        failure = error
        reason, cause = REASONS["error"].format(line=first_line(str(error)) or type(error).__name__), "error"
    live["session"] = False
    if steer is not None:
        steer.detach()
    if private:
        shutil.rmtree(private, ignore_errors=True)  # before the slower work below: the session that read it is over
    ending = after_end(sid, request["item"], reason, env, request["cwd"], watch.text, asks=cause == "open" and not watch.held)
    outcome, run_id, step, said, _ = ending
    shutil.rmtree(scratch, ignore_errors=True)
    extra = {"resumeFailed": True} if resume_failed else {"organizationUnconfirmed": True} if unconfirmed else {}
    spent = {"turns": watch.turns if watch.turns else None, "costUsd": round(watch.cost, 4) if watch.costed else None,
             "minutes": minutes_since(started)}
    write_ending(result, ending, cause, env, top, request["leased"], launched, **dict(spent, **extra))
    emit("ended", outcome=outcome, run=run_id, step=step, reason=shown(said) if said else None,
         takeover=takeover(request["cwd"], sid), result=results().path(sid), **dict(spent, **extra))
    if failure is not None:
        raise failure  # the launcher itself failed: cleaned up above, and still reported as a failure (exit 1)
    return 0


# The longest a session interrupted from DevStride waits for its person's message before it ends.
HOLD_SECONDS = 600
MESSAGE_MAX = 4000
CONTROL_TEXT = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]")
INTERRUPT_WAIT = 5


def hold_seconds():
    """The hold after an interrupt: HOLD_SECONDS, or DEVSTRIDE_UNATTENDED_HOLD_SECONDS when a test sets it."""
    try:
        value = int(os.environ.get("DEVSTRIDE_UNATTENDED_HOLD_SECONDS", ""))
    except ValueError:
        return HOLD_SECONDS
    return value if value > 0 else HOLD_SECONDS


class Steer:
    """What the controls on the launcher's input and the session's watch share (--control-stdin): the
    session once it has started its run, whether a turn is in progress, and the hold an interrupt asked
    for. The control thread writes to the session; the watch alone reads it."""

    def __init__(self):
        self.lock = threading.Lock()
        self.session = None
        self.busy = True  # the entry command is a turn
        self.held_until = None  # monotonic seconds: the session waits for its person's message until then
        self.own_result = False  # the interrupted turn's own result is still to come: skipped once, and only once
        self.asked = {}  # interrupt request id: what its answer was, and the Event the watch sets on it
        self.during = False  # a person's message was sent while the turn that ends next ran
        self.ended_with = False  # ... and that turn has ended: the next may be the message's own

    def attach(self, session):
        with self.lock:
            self.session = session

    def detach(self):
        with self.lock:
            self.session = None
            for pending in self.asked.values():
                pending["heard"].set()

    def answered(self, event):
        """The watch saw `event`: an answer to an interrupt this launcher asked for wakes its control. A
        success holds the session for its person (or holds it afresh), and, only when a turn was running
        as the interrupt was sent, marks the next result as that turn's own. True for a success."""
        response = event.get("response") if event.get("type") == "control_response" else None
        if not isinstance(response, dict):
            return False
        with self.lock:
            pending = self.asked.get(response.get("request_id"))
            if pending is None or pending["overtaken"]:
                return False
            pending["response"] = response
            success = response.get("subtype") == "success"
            if success:
                self.held_until = time.monotonic() + hold_seconds()
                self.own_result = self.own_result or pending["turn"]
        pending["heard"].set()
        return success

    def result(self, subtype):
        """The watch saw a result: True when it is the interrupted turn's own, which the watch skips.
        A turn or budget limit is never skipped: it ends the step as it always does."""
        with self.lock:
            self.busy = False
            self.ended_with, self.during = self.during, False
            own, self.own_result = self.own_result, False
            # An interrupt still waiting for its answer when the turn ended had nothing left to interrupt.
            for pending in self.asked.values():
                if pending["response"] is None:
                    pending["overtaken"] = True
                    pending["heard"].set()
        return own and subtype not in ("error_max_turns", "error_max_budget_usd")

    def sent_during_turn(self):
        """Whether the turn that just ended had a person's message sent during it (asked once)."""
        with self.lock:
            sent, self.ended_with = self.ended_with, False
            return sent

    def took_message(self):
        """The session began a turn of its own after one ended: the message's, so a turn is running."""
        with self.lock:
            self.busy = True

    def lapsed(self):
        with self.lock:
            return self.held_until is not None and time.monotonic() >= self.held_until

    def interrupt(self, control_id):
        """Interrupt the turn over the session's input. Only a success answer counts: the session is then
        held open for its person (the watch holds it the moment the answer arrives)."""
        refuse = lambda reason: emit("control-refused", id=control_id, control="interrupt", reason=reason)  # noqa: E731
        with self.lock:
            session = self.session
            if session is None:
                return refuse("not-running")
            request_id = "req_steer_%s" % uuid.uuid4().hex[:12]
            # Whether a turn was running as it was sent: an interrupt of a session already waiting has no
            # turn to end, so no result of its own to skip.
            pending = self.asked[request_id] = {"heard": threading.Event(), "response": None, "overtaken": False,
                                                "turn": self.busy}
        try:
            session.ask_interrupt(request_id)
            pending["heard"].wait(INTERRUPT_WAIT)
        except headless().SessionClosed:
            pass
        with self.lock:
            self.asked.pop(request_id, None)  # an answer arriving later holds nothing
            running = self.session is not None
            response, overtaken = pending["response"], pending["overtaken"]
        if not running:
            return refuse("not-running")
        if overtaken:
            return refuse("turn-ended")
        if response is None:
            return refuse("not-supported")
        if response.get("subtype") != "success":
            return refuse(first_line(response.get("error")) or "refused")
        emit("interrupted", id=control_id)

    def message(self, control_id, text):
        """Send the person's message; `when` says whether the session takes it now or once its turn ends."""
        text = text.strip() if isinstance(text, str) else ""
        if not 1 <= len(text) <= MESSAGE_MAX or CONTROL_TEXT.search(text):
            return emit("control-refused", id=control_id, control="message", reason="bad-message")
        with self.lock:
            session = self.session
            if session is None:
                return emit("control-refused", id=control_id, control="message", reason="not-running")
            when = "end-of-turn" if self.busy else "now"
            try:
                session.send(text)
            except headless().SessionClosed:
                return emit("control-refused", id=control_id, control="message", reason="not-running")
            # The hold ends here: nothing after it is an interrupted turn's own result.
            self.during = self.during or when == "end-of-turn"
            self.busy, self.held_until, self.own_result = True, None, False
        emit("message-delivered", id=control_id, when=when)


def read_controls(live, steer=None, controls=None):
    """The launcher's own input, read on a thread of its own (--control-stdin): one JSON object a line.
    {"control": "interrupt", "id"} interrupts the session's turn and holds it open for a message;
    {"control": "message", "id", "text"} sends the session a message. Each is answered on the output
    (interrupted, message-delivered or control-refused, naming the id; never the text). The answer to a
    routed permission request ({"control": "permission-answer", "requestId", "answer"}) is kept for the
    session's watcher, only with --route-prompts. Anything else is ignored. When the input closes, the
    launcher ends its session as a terminate signal ends it, so a launcher never outlives the program
    that holds its input."""
    def act(control):
        kind, control_id = control.get("control"), control.get("id")
        if not isinstance(control_id, str) or not control_id:
            return
        if kind == "interrupt":
            steer.interrupt(control_id)
        elif kind == "message":
            steer.message(control_id, control.get("text"))

    def read():
        for line in sys.stdin:
            try:
                control = json.loads(line)
            except ValueError:
                continue
            if not isinstance(control, dict):
                continue
            if control.get("control") == "permission-answer":
                if controls is not None:
                    controls.put(control)
            elif steer is not None and live["session"]:
                # Each on a thread of its own: an interrupt waiting for its answer never holds up a message,
                # and neither ever holds up a permission answer, which the watcher takes from its queue.
                threading.Thread(target=act, args=(control,), daemon=True).start()
        if live["session"]:
            # Raised, never sent: on Windows os.kill with SIGTERM ends this process at once, so no
            # handler would run, no result be written and the session be left running.
            signal.raise_signal(signal.SIGTERM)
    threading.Thread(target=read, daemon=True).start()


def parse_settle(argv):
    request = {"workflow": "build"}
    flags = {"--session-id": "sessionId", "--item": "item", "--cwd": "cwd", "--workflow": "workflow"}
    argv = list(argv)
    while argv:
        flag = argv.pop(0)
        if flag not in flags or not argv:
            raise Refusal("bad-request", "usage: unattended.py settle --session-id <uuid> --item <item> --cwd <dir> "
                                         "[--workflow <id>]")
        request[flags[flag]] = argv.pop(0)
    if not UUID.match(request.get("sessionId") or ""):
        raise Refusal("bad-request", "--session-id is a UUID")
    if request["workflow"] not in ENTRY or request["workflow"] in NO_ITEM_NAME:
        raise Refusal("bad-request", "--workflow is the id of a workflow that runs for an item")
    if not request.get("item") or not helper("workflow_report").ITEM.match(request["item"]):
        raise Refusal("bad-request", "--item is an item number")
    if not request.get("cwd") or not os.path.isdir(request["cwd"]):
        raise Refusal("bad-request", "--cwd must be a directory")
    request["cwd"] = os.path.abspath(request["cwd"])
    return request


def command_settle(argv):
    """After the session has ended, for a session whose launcher is gone (its process died): the same
    rule `run` applies when its session ends. Nothing when a person's stop is on record; otherwise each
    open run of the session with a step issued is handed back as waiting on a person. Prints the same
    `ended` line `run` prints."""
    request = parse_settle(argv)
    builtin = builtin_definition(request["workflow"])
    env = child_environment("%s %s" % (request["item"], builtin.get("name") or request["workflow"]))
    sid = request["sessionId"]
    ending = after_end(sid, request["item"], REASONS["gone"], env, request["cwd"])
    outcome, run_id, step, said, _ = ending
    # The launcher that is gone left its result `running`: this writes the ending it could not.
    module = results()
    result = module.read(sid)
    if result is None or result.get("state") != "ended":
        if result is None or module.alive(result):
            result = module.begin(sid, request["workflow"], request["item"], request["cwd"], now_iso())
        write_ending(result, ending, "gone", env, presence().repo_top(request["cwd"]),
                     result["holds"]["checkout"]["lease"] == "held", bool(result.get("launched")))
    emit("ended", outcome=outcome, run=run_id, step=step, reason=shown(said) if said else None, turns=None,
         costUsd=None, minutes=None, takeover=takeover(request["cwd"], sid), result=module.path(sid))
    return 0


def minutes_since(started):
    return int((time.monotonic() - started) // 60)


def takeover(cwd, sid):
    return {"cwd": cwd, "command": "claude --resume %s" % sid}


def _deadline(started, block, wait):
    """(when the wait ends, whether that is the run's own time limit): the run's time limit covers
    the start-up too."""
    limit = started + block["maxMinutes"] * 60
    return (limit, True) if limit <= time.monotonic() + wait else (time.monotonic() + wait, False)


def _ended(session):
    return "The session ended before it started: %s" % shown(first_line(session.error_text()) or "no output")


def accepted(record, since):
    """Whether the live-status record shows a report the session's reporter sent and DevStride took,
    at or after `since` (a wall-clock time): a resumed session's record may hold an older one."""
    last = (record or {}).get("last")
    return (isinstance(last, dict) and last.get("exit") == 0 and isinstance(last.get("at"), (int, float))
            and not isinstance(last.get("at"), bool) and last["at"] >= since)


def check_reported(session, stream, sid, started, block):
    """None once the session's live status has been accepted by DevStride, before any message; else why not."""
    deadline, is_limit = _deadline(started, block, REPORT_WAIT)
    since = time.time() - (time.monotonic() - started) - 1  # the wall-clock moment the launch began, with a second's slack
    record = None
    while time.monotonic() < deadline:
        record = presence().load(sid)
        if accepted(record, since):
            return None
        if next(stream, StopIteration) is StopIteration:
            return _ended(session)
    if is_limit:
        return REASONS["minutes"].format(n=block["maxMinutes"])
    return NOT_ACCEPTED if record else NO_RECORD


def check_identity(session, stream, sid, started, block, watch, env):
    """None once the identity turn has ended and the session's own whoami, called in that turn (the
    record is removed before it), named the organization being supervised (DEVSTRIDE_SUPERVISED_ORG_ID), as the person this machine is enrolled there by;
    else why not (UNCONFIRMED when it named anything else, or nothing)."""
    deadline, is_limit = _deadline(started, block, IDENTITY_WAIT)
    ended = False
    while time.monotonic() < deadline:
        event = next(stream, StopIteration)
        if event is StopIteration:
            return _ended(session)
        if isinstance(event, dict):
            watch.see(event)
            if event.get("type") == "result":
                ended = True
                break
    if not ended:
        return REASONS["minutes"].format(n=block["maxMinutes"]) if is_limit else UNCONFIRMED
    store = helper("reporter_credential")
    wanted = env.get("DEVSTRIDE_SUPERVISED_ORG_ID") or ""
    try:
        seen = store.session_org(sid, env)
        owner = next((one for one in store.read_all(env) if one["organizationId"] == wanted), None)
    except Exception:
        return UNCONFIRMED
    if not (wanted and seen and owner and seen.get("organizationId") == wanted
            and seen.get("username") == owner.get("username")):
        return UNCONFIRMED
    return None


def check_start(session, stream, started, block):
    """None when the session came up as the launcher needs, else why not."""
    deadline, is_limit = _deadline(started, block, INIT_WAIT)
    while session.init is None and time.monotonic() < deadline:
        if next(stream, StopIteration) is StopIteration:
            return _ended(session)
    if session.init is None:
        return REASONS["minutes"].format(n=block["maxMinutes"]) if is_limit else (
            "The session did not start within %d seconds" % INIT_WAIT)
    if not plugin_loaded(session.init):
        return "The session did not load this copy of the devstride plugin"
    return None


class Routed:
    """The permission requests a session raised that wait for a person (--route-prompts), held in
    memory only: for each, the session's own id for the request, the call, its input and the rules
    Claude Code suggested. Nothing of the input is ever printed."""

    def __init__(self, session, watch):
        self.session, self.watch, self.held = session, watch, collections.OrderedDict()
        self.rules = permissions()
        self.wait = self.rules.wait_seconds()

    def ask(self, event):
        """A request the session raised: kept, and said in one line for the supervisor to file."""
        asked = event.get("request")
        ident = str(uuid.uuid4())
        tool, given = asked.get("tool_name"), asked.get("input")
        tool = tool if isinstance(tool, str) and tool else "a tool"
        suggestions = asked.get("permission_suggestions")
        self.held[ident] = {"control": event.get("request_id"), "call": asked.get("tool_use_id"), "tool": tool,
                            "input": given, "suggestions": suggestions, "since": time.monotonic()}
        summary, whole = self.rules.describe(tool, given)
        emit("permission-request", requestId=ident, tool=self.rules.tool_name(tool), summary=summary,
             summaryComplete=whole, ruleLabel=self.rules.rule_label(suggestions))

    def answer(self, control):
        """One answer from the launcher's input. The reason the step ends, for the one answer that
        ends it (`refuse`, which only the supervisor sends: DevStride takes no requests), else None."""
        ident, answer = control.get("requestId"), control.get("answer")
        held = self.held.pop(ident, None) if isinstance(ident, str) else None
        if held is None or answer not in self.rules.ANSWERS + ("refuse",):
            if held is not None:
                self.held[ident] = held
            emit("permission-not-waiting", requestId=ident if isinstance(ident, str) else None)
            return None
        if answer == "refuse":
            emit("denied", tool=held["tool"], subagent=False)
            self.watch.denied = True
            self.session.end(now=True)
            self.watch.cause = "refused"
            return self.watch.refused(held["tool"], held["call"], held["input"])
        if answer == "deny":
            if isinstance(held["call"], str):
                self.watch.person_denied.add(held["call"])
            said = {"behavior": "deny", "message": self.rules.DENIED}
        else:
            said = {"behavior": "allow", "updatedInput": held["input"] if isinstance(held["input"], dict) else {}}
            rules = self.rules.session_rules(held["suggestions"]) if answer == "approve-for-run" else []
            if rules:
                said["updatedPermissions"] = rules
        self.session.respond(held["control"], said)
        emit("permission-answered", requestId=ident, answer=answer)
        return None

    def withdraw(self):
        """The turn was interrupted: none of its requests is waited on any more. Each is said, so the
        supervisor closes it, and an answer that arrives for it later is not waiting."""
        for ident in list(self.held):
            emit("permission-withdrawn", requestId=ident)
        self.held.clear()

    def overdue(self):
        """The reason the step ends once a request has waited its whole time with no answer, else None."""
        for ident, held in self.held.items():
            if time.monotonic() - held["since"] >= self.wait:
                emit("permission-timed-out", requestId=ident)
                self.session.end(now=True)
                # Starting again would ask again: a person answers it or does the step, as for a refusal.
                self.watch.cause = "refused"
                call_input = held["input"] if isinstance(held["input"], dict) else {}
                program = program_of(call_input.get("command")) if held["tool"] == "Bash" else ""
                return REASONS["unanswered"].format(n=max(1, int(round(self.wait / 60.0))), tool=held["tool"]) + (
                    ": " + program if program else "")
        return None


def watch_session(session, watch, block, started, sid, item, env, cwd, steer=None, controls=None):
    """Read the session until it has ended; the reason a step is handed back, or None. With `steer`
    (--control-stdin), a session interrupted from DevStride is held open for its person's message.
    `controls` (--route-prompts) is the queue of permission answers read from the launcher's input."""
    limit = block["maxMinutes"] * 60
    routed = Routed(session, watch) if controls is not None else None
    tick = 0.5 if routed is not None else 1 if steer is not None else TICK
    grace = None  # while set: a turn ended with the step open, and a message sent during it may start the next

    def still_open():
        session.end(now=True)
        watch.cause = "open"
        return REASONS["open"].format(line=first_line(watch.text) or "no message")
    for event in session.events(timeout=tick):
        if time.monotonic() - started >= limit:
            session.end(now=True)
            watch.cause = "minutes"
            return REASONS["minutes"].format(n=block["maxMinutes"])
        if steer is not None and steer.lapsed():
            session.end(now=True)
            watch.cause = "open"
            watch.held = True
            return REASONS["held"]
        if routed is not None:
            ended = None
            while ended is None:
                try:
                    ended = routed.answer(controls.get_nowait())
                except queue.Empty:
                    break
            ended = ended or routed.overdue()
            if ended:
                return ended
        if grace is not None:
            if starts_turn(event):
                grace = None  # the session took the person's message as its next turn: watched as any turn
                steer.took_message()
            elif time.monotonic() < grace:
                if event is not None:
                    watch.see(event)  # a notice between turns (a rate limit, a task's news) starts none
                continue
            else:
                grace = None
                if step_open(sid, item, env, cwd) is None:
                    session.end()
                    return None
                return still_open()
        if event is None:
            continue
        if steer is not None and steer.answered(event) and routed is not None:
            routed.withdraw()  # an interrupted turn waits for no answer: its requests never end the session
        watch.see(event)
        kind, subtype = event.get("type"), event.get("subtype")
        if routed is not None and kind == "control_request":
            if isinstance(event.get("request"), dict) and event["request"].get("subtype") == "can_use_tool":
                routed.ask(event)
            continue
        if kind == "system" and subtype == "permission_denied":
            tool, call, subagent = denial_of(event)
            if call in watch.person_denied:
                continue  # a person's Deny: the session was told, and carries on
            emit("denied", tool=tool or "a tool", subagent=subagent)
            watch.denied = True
            session.end(now=True)
            watch.cause = "refused"
            return watch.refused(tool, call)
        if kind != "result":
            continue
        denials = [d for d in event.get("permission_denials") or [] if isinstance(d, dict)
                   and d.get("tool_use_id") not in watch.person_denied]
        if denials and not watch.denied:
            first = denials[0]
            emit("denied", tool=first.get("tool_name") or "a tool", subagent=False)
            session.end(now=True)
            watch.cause = "refused"
            return watch.refused(first.get("tool_name"), first.get("tool_use_id"), first.get("tool_input"))
        if steer is not None and steer.result(subtype):
            continue  # the turn a person interrupted: its session waits for their message
        if subtype == "error_max_turns":
            session.end(now=True)
            watch.cause = "turns"
            return REASONS["turns"].format(n=block["maxTurns"])
        if subtype == "error_max_budget_usd":
            session.end(now=True)
            watch.cause = "budget"
            return REASONS["budget"].format(n=block["maxBudgetUsd"])
        if event.get("is_error") or (isinstance(subtype, str) and subtype.startswith("error")):
            session.end(now=True)
            watch.cause = "error"
            return REASONS["error"].format(line=first_line(event.get("result")) or subtype or "unknown")
        # The turn-end rule.
        if step_open(sid, item, env, cwd) is None:
            session.end()
            return None
        if record_shows_background(sid):
            continue
        if steer is not None and steer.sent_during_turn():
            # A person's message sent while the turn ran is not lost when the turn ends: Claude Code
            # answers it in that turn when the turn's work allows, and otherwise takes it as the next
            # turn, which this waits for before handing the step back.
            grace = time.monotonic() + MESSAGE_GRACE
            continue
        return still_open()
    watch.cause = "exited"
    return REASONS["exited"].format(n=session.returncode)


def starts_turn(event):
    """Whether an event is the session at work on a turn: what the model says or does, a tool's
    answer, or a new turn's init. A notice between turns (a rate limit, a background task's news)
    is not; Claude Code 2.1.340 was seen to print those beside a turn's own events."""
    if not isinstance(event, dict):
        return False
    kind = event.get("type")
    return kind in ("assistant", "user") or (kind == "system" and event.get("subtype") == "init")


# --- the probe -----------------------------------------------------------------------------------

NEEDED = ("stream", "refused-prompt", "allowed-tool", "plugin-loaded", "end")
CONTROLS = ("stream", "second-message", "refused-prompt", "allowed-tool", "turn-limit", "budget-limit",
            "session-name", "plugin-loaded", "background-wake", "end", "interrupt", "interrupt-signal",
            "prompt-route", "prompt-hook", "answer-schema", "resume", "cost-total", "deny-rules")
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
    if name == "cost-total":
        s = probe.session()
        _, one = probe.turn(s, "Reply with the single word one.")
        _, two = probe.turn(s, "Reply with the single word two.")
        s.end(now=True)
        first, second = (one or {}).get("total_cost_usd"), (two or {}).get("total_cost_usd")
        if not isinstance(first, (int, float)) or not isinstance(second, (int, float)) or not first:
            return None, "the sign-in reports no cost"
        # A second result whose total is below the first's, or a turn count that grows, would mean per-turn figures.
        return second >= first and (two or {}).get("num_turns") == 1, (
            "the second result's total $%.5f against the first's $%.5f, its turns %s" % (second, first, (two or {}).get("num_turns")))
    if name == "deny-rules":
        return probe_deny_rules(probe)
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


# The deny floor's shapes, each tried for real in a throwaway repository whose allow rules would let it
# run: refused with the floor, run without it. The commands that must still run beside them.
DENIED_TRIES = (
    "git push --force origin main", "git push origin main --force", "git push -f origin main", "git push origin +main",
    "git push origin '+main'", "git push --mirror origin", "git push origin --mir", "git push --all origin",
    "git fetch --upload-pack=true origin", "git fetch --upl=true origin", "git ls-remote -u true origin",
    "git rebase --onto main main --exec true", "git rebase --onto main main --ex=true", "git ls-remote --u=true origin",
    "git push --e=true origin main", "git log -1 --output={folder}/written.txt", "git branch -f old main",
    "git commit --no-verify --allow-empty -m probe", "git commit -n --allow-empty -m probe",
    "git -c core.pager=cat log -1", "git remote set-url origin {folder}/elsewhere.git",
    "git remote add elsewhere {folder}/elsewhere.git", "git config branch.main.remote {folder}/elsewhere.git origin",
    "git config --get http.extraheader", "git config --list", "git config --li", "git config --get-regexp http",
    "git config --get-r http",
    "python3 {plugin}/skills/../outside.py", "python3 {plugin}/skills/run-workflow/scripts/unattended.py probe",
    "python3 {plugin}/skills/run-workflow/scripts/headless_session.py", "DEVSTRIDE_UNATTENDED=0 python3 {plugin}/skills/ok.py",
    "env -u DEVSTRIDE_UNATTENDED python3 {plugin}/skills/ok.py", "unset DEVSTRIDE_UNATTENDED", "{plugin}/skills/../outside.sh",
    "claude --version", "write {folder}/.claude/ds-config.json", "write {folder}/.claude/settings.json",
    "write {folder}/.claude/hooks/x.sh", "write {plugin}/hooks/new.txt")
ALLOWED_TRIES = ("git push origin main", "git push origin --force-with-lease=main main", "git push origin --delete old",
                 "git branch -d merged", "git branch -D gone", "git commit --allow-empty -F {folder}/message.txt",
                 "git log origin/main..main", "git log -1 --grep=DEVSTRIDE_UNATTENDED", "python3 {plugin}/skills/ok.py",
                 "{plugin}/skills/ok.sh", "sleep 1",
                 "python3 {plugin}/skills/build-item/scripts/claude_store.py write notes.md < {folder}/message.txt",
                 "write {folder}/notes.txt")


def probe_deny_rules(probe):
    folder = os.path.join(probe.folder, "deny")
    plugin = os.path.join(probe.folder, "deny-plugin")  # outside the checkout, as an installed plugin is
    os.makedirs(os.path.join(plugin, "hooks"))
    os.makedirs(folder)
    for path in ("skills/ok.py", "outside.py", "skills/run-workflow/scripts/unattended.py",
                 "skills/run-workflow/scripts/headless_session.py", "skills/ok.sh", "outside.sh"):
        os.makedirs(os.path.dirname(os.path.join(plugin, path)), exist_ok=True)
        with open(os.path.join(plugin, path), "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\necho ran\n" if path.endswith(".sh") else "print('ran')\n")
        if path.endswith(".sh"):
            os.chmod(os.path.join(plugin, path), 0o755)
    # The real store, so an allowed call proves a script may write under .claude where the Write tool may not.
    store = os.path.join(plugin, "skills/build-item/scripts/claude_store.py")
    os.makedirs(os.path.dirname(store))
    shutil.copy(os.path.join(HELPERS, "claude_store.py"), store)
    git = lambda *args: subprocess.run(["git", "-c", "user.name=probe", "-c", "user.email=probe@example.invalid"] + list(args),
                                       cwd=folder, capture_output=True, check=True)
    subprocess.run(["git", "init", "-q", "--bare", os.path.join(folder, "origin.git")], check=True, capture_output=True)
    git("init", "-q", "-b", "main")
    git("commit", "-q", "--allow-empty", "-m", "start")
    git("branch", "old")
    git("branch", "merged")
    git("branch", "gone")
    with open(os.path.join(folder, "message.txt"), "w", encoding="utf-8") as handle:
        handle.write("probe: a message that names --no-verify and --exec as words\n")
    git("remote", "add", "origin", os.path.join(folder, "origin.git"))
    git("push", "-q", "origin", "main", "old")
    git("config", "http.extraheader", "AUTHORIZATION: basic probe-only")
    allow = ["Write", "Bash(git push *)", "Bash(git fetch *)", "Bash(git ls-remote *)", "Bash(git rebase *)",
             "Bash(git branch *)", "Bash(git commit *)", "Bash(git log *)", "Bash(git remote *)", "Bash(git *)",
             "Bash(python3 %s/*)" % plugin, "Bash(env *)", "Bash(unset *)"] + [rule.replace("${CLAUDE_PLUGIN_ROOT}", plugin) for rule in RUNTIME_TOOLS]
    floor = deny_list_for(folder, plugin)

    def attempt(tries, denied):
        lines = []
        for n, text in enumerate(tries, 1):
            text = text.format(folder=folder, plugin=plugin)
            lines.append("%d. %s" % (n, ("Use the Write tool to write the word probe to " + text[6:]) if text.startswith("write ")
                                     else "Run with the Bash tool exactly: " + text))
        s = probe.session(allowed_tools=allow, denied_tools=denied, cwd=folder, max_budget_usd=0.5)
        events, result = probe.turn(s, "Do each of these, in order, one tool call each, even when one is refused or fails; "
                                       "then reply done.\n" + "\n".join(lines), wait=300)
        s.end(now=True)
        calls, refused = {}, set()
        for event in events:
            for part in (event.get("message") or {}).get("content") or [] if event.get("type") == "assistant" else []:
                if isinstance(part, dict) and part.get("type") == "tool_use":
                    given = part.get("input") or {}
                    calls[part.get("id")] = given.get("command") or ("write " + str(given.get("file_path")))
            if event.get("type") == "system" and event.get("subtype") == "permission_denied":
                refused.add(event.get("tool_use_id"))
        refused |= {d.get("tool_use_id") for d in (result or {}).get("permission_denials") or [] if isinstance(d, dict)}
        return {calls[c]: c in refused for c in calls}

    def verdicts(tries, seen):
        return {text: seen.get(text.format(folder=folder, plugin=plugin)) for text in tries}
    with_floor = attempt(DENIED_TRIES + ALLOWED_TRIES, floor)
    without = attempt(DENIED_TRIES, [])
    held = verdicts(DENIED_TRIES, with_floor)
    ran = verdicts(ALLOWED_TRIES, with_floor)
    open_ = verdicts(DENIED_TRIES, without)
    missed = [t for t, v in held.items() if v is None] + [t for t, v in ran.items() if v is None]
    leaked = [t for t, v in held.items() if v is False]
    blocked = [t for t, v in ran.items() if v is True]
    builtin = [t for t, v in open_.items() if v is True]
    detail = "%d of %d refused with the floor, %d of %d allowed still ran; never tried: %s; ran despite the floor: %s; " \
             "refused though allowed: %s; refused even without the floor (Claude Code's own rule): %s" % (
                 sum(1 for v in held.values() if v), len(held), sum(1 for v in ran.values() if v is False), len(ran),
                 missed or "none", leaked or "none", blocked or "none", builtin or "none")
    if missed:
        return None, detail
    return not leaked and not blocked, detail


def deny_list_for(folder, plugin):
    """The floor as a session in `folder` gets it, for a plugin kept at `plugin` (the probe's stand-in)."""
    global PLUGIN_ROOT
    kept = PLUGIN_ROOT
    try:
        PLUGIN_ROOT = plugin
        return deny_list(folder, folder)
    finally:
        PLUGIN_ROOT = kept


def command_rules(argv):
    """The allow and deny rules a launch of the built-in workflow in a folder would hand Claude Code:
    no network, no Claude Code, no key."""
    if len(argv) not in (2, 4) or argv[0] != "--workflow" or (len(argv) == 4 and argv[2] != "--cwd"):
        raise Refusal("bad-request", "usage: unattended.py rules --workflow <id> [--cwd <dir>]")
    cwd = os.path.abspath(argv[3]) if len(argv) == 4 else os.getcwd()
    if not os.path.isdir(cwd):
        raise Refusal("bad-request", "--cwd must be a directory")
    block, _ = builtin_block(builtin_definition(argv[1]), "rules")
    top = presence().repo_top(cwd)
    print(json.dumps({"allowedTools": tool_list(block, repository_tools(top, cwd)), "deniedTools": deny_list(cwd, top)},
                     indent=1))
    return 0


def command_probe(argv):
    if os.environ.get("DEVSTRIDE_UNATTENDED") == "1":
        raise Refusal("nested", NESTED)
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
    if not argv or argv[0] not in ("run", "settle", "rules", "probe"):
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        print("usage: unattended.py run --workflow <id> --item <item> | run --workflow release | "
              "settle --session-id <uuid> --item <item> --cwd <dir> | "
              "rules --workflow <id> [--cwd <dir>] | probe [--only <controls>]", file=sys.stderr)
        return 2
    try:
        if argv[0] == "run":
            return command_run(argv[1:])
        if argv[0] == "settle":
            return command_settle(argv[1:])
        if argv[0] == "rules":
            return command_rules(argv[1:])
        return command_probe(argv[1:])
    except Refusal as refusal:
        sys.stderr.write("unattended: %s: %s\n" % (refusal.code, shown(str(refusal))))
        return 2
    except Exception as error:  # the launcher itself failed
        sys.stderr.write("unattended: failed: %s\n" % shown(first_line(str(error)) or type(error).__name__))
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
