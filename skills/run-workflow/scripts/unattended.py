#!/usr/bin/env python3
"""Run one workflow with nobody at the terminal, and prove the headless controls it relies on.

  python3 -B unattended.py run --workflow <id> --item <item> [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
  python3 -B unattended.py run --workflow release [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
  python3 -B unattended.py rules --workflow <id> [--cwd <dir>]
  python3 -B unattended.py probe [--only <control>,<control>]

`rules` prints the allow and deny rules a launch of the built-in workflow in that folder would hand
Claude Code, and starts nothing. The contract is `skills/run-workflow/references/unattended.md`. This file also holds `check_block`,
the one rule for a workflow definition's `unattended` block, which `scripts/check-workflows.py`
loads by file path.
"""
import collections
import datetime
import importlib.util
import json
import os
import re
import shlex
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
    "Work only on what the first message names. Never ask a question and wait for the answer. "
    "When a tool call is refused, do not retry it and do not reach the same thing another way: "
    "say in one line what was refused and end your turn. "
    "When the run the first message opened has finished or stopped, do its own close-out and end your turn: "
    "do not pick another item, start a release or start another workflow. "
    "The tools and commands listed below run without asking, and so does whatever this repository's or this "
    "machine's own Claude Code settings allow, and the repository's own list (`unattended.allowedTools` in its "
    "`.claude/ds-config.json`); anything else is refused at once and ends this session. Run a "
    "command the repository's configuration names (its checks, its tests) exactly as written there, even when it "
    "is not listed: whether it may run is decided by those settings, not by you. Otherwise call a command exactly as listed: a script by its full path (never `cd` first), one "
    "command at a time (never joined with `&&`, `;` or a pipe, and never with a redirect to another file), and "
    "read a file with the Read tool and change one with the Edit or Write tool (a Markdown file in the checkout's "
    "`.claude/` folder or under its `skills/` or `rules/` with `python3 -B "
    "\"${{CLAUDE_PLUGIN_ROOT}}/skills/build-item/scripts/claude_store.py\" write <path under .claude> < \"{scratch}/<name>\"`; "
    "nothing else there is yours to change), never with a shell command "
    "(`cat`, `ls`, `sed`, `echo`, `cd`, `git grep` and their like are all refused). Run git in the working "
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


def rules_for(tools, scratch, denied=()):
    """The text appended to the session's system prompt: the rules, the list it may use, then the
    list it may never use, whatever any list or setting allows."""
    text = RULES.format(scratch=scratch).replace("${CLAUDE_PLUGIN_ROOT}", PLUGIN_ROOT)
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
}
NEVER_OPENED = "The session ended without its run reaching an end or a person"
NO_RECORD = "The session wrote no live-status record"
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


def pinned_block(workflow_id, item, cwd, sid, fresh):
    """(block, workflow) for the run this launch would carry on, given `fresh`, the block that would
    govern a new run. The session's entry resumes the session's own open run for the item, else
    adopts the newest unfinished one another session left here; that run keeps the definition it
    pinned when it started. Its block governs only when it is no looser than `fresh`: each of its
    allow rules is one of fresh's and each limit is no higher. A run's state is written by the step
    runner on whatever definition it was handed, so a looser pinned block (an older version, or one
    a session wrote itself) never widens what a later session may do; fresh governs then, and the
    answer says why. Found exactly as the step runner finds it, and read only: nothing is taken over."""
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
        return block, dict(workflow, pinned="looser", runId=state.get("runId"))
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
# What every unattended session needs whatever its workflow lists: the plugin's folder read, its
# scripts run by their own path, the step runner's wait (a step agent's stall timer, a 60-second
# retry) and a notice to the person.
RUNTIME_TOOLS = (PLUGIN_READ, "Bash(${CLAUDE_PLUGIN_ROOT}/*)", "Bash(\"${CLAUDE_PLUGIN_ROOT}/*)", "Bash(sleep *)",
                 "PushNotification")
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


NESTED = "this session itself runs with nobody at the terminal; it never starts another"


def command_run(argv):
    if os.environ.get("DEVSTRIDE_UNATTENDED") == "1":
        raise Refusal("nested", NESTED)
    request = parse_run(argv)
    builtin = builtin_definition(request["workflow"])
    program, claude_version = find_claude()
    name = NO_ITEM_NAME.get(request["workflow"]) or "%s %s" % (request["item"], builtin.get("name") or request["workflow"])
    env = child_environment(name)
    top = start_checks(request["cwd"], env)
    sid = request["sessionId"]
    block, workflow = pinned_block(request["workflow"], request["item"], request["cwd"], sid,
                                   resolve_block(builtin, request["item"], request["cwd"], env, top))
    tools = tool_list(block, repository_tools(top, request["cwd"]))
    denied = deny_list(request["cwd"], top)
    # The session's own folder for the files it hands a script as input (a here-document is refused).
    scratch = tempfile.mkdtemp(prefix="devstride-unattended-")
    session = headless().HeadlessSession(
        request["cwd"], session_id=sid, name=name, allowed_tools=tools, denied_tools=denied, max_turns=block["maxTurns"],
        max_budget_usd=block["maxBudgetUsd"], model=block.get("model"), effort=block.get("effort"), prompts="none",
        append_system_prompt=rules_for(tools, scratch, denied), plugin_dir=request["pluginDir"],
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
        stream = session.events(timeout=0.5)
        # The session's start hooks run before any message: nothing is sent until DevStride has
        # accepted its live status, so the item never reaches a session the Fleet cannot show.
        failed = check_reported(session, stream, sid, started, block)
        if not failed:
            # Claude Code says nothing more on a stream input until its first message arrives: send the
            # entry command, then check that the session came up as the launcher needs.
            session.send(ENTRY[request["workflow"]].format(item=request["item"]))
            failed = check_start(session, stream, started, block)
        if failed:
            session.end(now=True)
            reason = failed
        else:
            emit("started", sessionId=sid, name=name, pid=session.pid, claudeCode=claude_version,
                 signIn=(session.init or {}).get("apiKeySource"), workflow=workflow, allowedTools=tools,
                 deniedTools=denied, limits={key: block[key] for key in BLOCK_LIMITS}, model=block.get("model"),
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
    if not argv or argv[0] not in ("run", "rules", "probe"):
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        print("usage: unattended.py run --workflow <id> --item <item> | run --workflow release | "
              "rules --workflow <id> [--cwd <dir>] | probe [--only <controls>]", file=sys.stderr)
        return 2
    try:
        if argv[0] == "run":
            return command_run(argv[1:])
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
