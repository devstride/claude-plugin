"""skills/machine/scripts/permission_requests.py — an agent's permission request, as it leaves this
machine for DevStride and as its answer comes back: python3 and the standard library only.

Shared by the hook (hooks/permission-request.py, a session a person started at a terminal), the
launcher (skills/run-workflow/scripts/unattended.py, a session with nobody at it) and the supervisor
(runs.py, commands.py).

What leaves the machine for one request, and nothing else (never a file's content, the working
directory or the transcript):
  describe(tool, input)    (summary, whole). The summary: Bash: the command, after "outside the
                           sandbox: " when the call asks to leave it, and with the names of any other
                           argument after it. Write: the file's path and how many characters it would
                           write. Edit: the path and how many characters it replaces with how many.
                           NotebookEdit: the path, the edit and the cell. Read: the path. WebFetch:
                           the address. WebSearch: the query. Any other tool: its arguments and their
                           values, as JSON (DevStride shows these only to the session's person). The
                           text is kept exactly as written but for: a line break shown as " \u21b5 ",
                           a tab as " \u21e5 ", the ends trimmed, a home folder written as ~, and
                           [withheld] in place of the whole when anything looks like a credential (the
                           step runner's rules and the inline shapes below); cut to 4,000 UTF-16 units
                           (DevStride's count), never inside a character. `whole` is True only when
                           nothing was cut or withheld, no argument went unshown and the text holds no
                           character that is not drawn as what it is (a control or format character,
                           white space other than a space, a tab or a line break, a blank filler):
                           only then may a person approve it in DevStride. For a file tool the path
                           is what a person approves, as Claude Code's own rules for those tools are
                           paths, so a file's content never leaves the machine and its path shown
                           whole counts as whole. Only the first 8,000 characters are read, which bounds
                           the rules' cost; a longer input is cut, so never whole.
  rule_label(suggestions)  the rule "for the rest of this run" would add: the first of Claude Code's
                           own suggestions that adds allow rules, written as Claude Code writes a rule
                           (Bash(npm run test *)), cleaned the same way, cut to 200 characters. None
                           when it suggested no such rule; a change of permission mode or an added
                           directory is never offered.
  session_rules(suggestions)  those same suggestions, each with its destination set to `session`
                           (kept in memory by Claude Code, gone when the session ends), for the answer.

The answer record, for a session answered through the hook:
${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/permission/<session id>.<request id>.json, owner-only,
{"requestId", "answer", "at"}. The supervisor writes it (write_answer), the waiting hook takes it
(take_answer: reads it and removes it), and one nobody took is removed (remove_answer). A record
another user could have written, or that names another request, is never believed.

Filing and closing go over HTTPS with the machine's own credential (file_request, close_request).
"""
import importlib.util
import json
import os
import re
import sys
import time
import unicodedata
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, os.path.join(PLUGIN_ROOT, "skills/build-item/scripts"))
import devstride_connection as connection  # noqa: E402
import reporter_credential as store  # noqa: E402

FOLDER = "permission"
SUMMARY_MAX, LABEL_MAX, TOOL_MAX = 4000, 200, 100
WITHHELD = "[withheld]"
REQUEST = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
ANSWERS = ("approve", "approve-for-run", "deny")
CLOSE_REASONS = ("answered-at-terminal", "timed-out", "session-ended")
PATH_TOOLS = {"Edit": "file_path", "Write": "file_path", "Read": "file_path", "NotebookEdit": "notebook_path"}
WAIT_SECONDS = 1800   # how long a request waits for a person
CALL_TIMEOUT = 15     # one call to DevStride, at most
# Credentials a shell command carries inline that the step runner's rules do not catch: a password
# glued to a client's flag, a cookie or authorization header, a webhook or bot address, a link whose
# query carries a signature, a token or a key. Each is anchored to the program, flag or address part
# that takes the credential, so `grep -p`, `git checkout -b` and an ordinary link stay text. DevStride
# applies the same shapes again. Only ever widened.
INLINE_SECRETS = [re.compile(pattern, flags) for pattern, flags in (
    (r"(?<![\w.-])(?:mysql|mysqldump|mysqladmin|mariadb|mariadb-dump)\b[^\n;|&]*?(?<!\S)-p(?=\S)", 0),
    (r"(?<![\w.-])sshpass\b[^\n;|&]*?(?<!\S)-p\s*\S", 0),
    (r"(?<![\w.-])docker\s+login\b[^\n;|&]*?(?<!\S)-p\s*\S", 0),
    (r"(?<![\w.-])redis-cli\b[^\n;|&]*?(?<!\S)-a\s*\S", 0),
    (r"(?<![\w.-])aws\s+configure\s+set\s+(?:\S+\.)?(?:aws_secret_access_key|aws_session_token)\s+\S", re.I),
    (r"(?<!\S)(?:-H|--header)(?:\s*|=)[\"']?(?:cookie|authorization|proxy-authorization)\s*:\s*\S", re.I),
    (r"(?<![\w.-])curl\b[^\n;|&]*?(?<!\S)-b\s*[\"']?[^\s\"'=;]+=", 0),
    (r"(?<!\S)--cookie(?:\s+|=)[\"']?[^\s\"'=;]+=", re.I),
    (r"\bhooks\.slack\.com/(?:services|workflows|triggers)/\S", re.I),
    (r"\bdiscord(?:app)?\.com/api/webhooks/\S", re.I),
    (r"/bot\d+:[A-Za-z0-9_-]{8}", 0),
    (r"[?&](?:[A-Za-z0-9_.-]*token|sig|signature|x-amz-signature|x-amz-credential|x-amz-security-token"
     r"|x-goog-signature|x-goog-credential|api_?key|key)=[^&\s\"'#]", re.I),
    (r"(?<![\w$])[A-Za-z_][A-Za-z0-9_]*(?:PWD|PASSWORD|PASSWD|SECRET|TOKEN)=[^\s;|&]", re.I),
    (r"(?<!\S)-pass\s+[\"']?pass:\S", 0),
    (r"(?<!\S)--pass(?:=|\s+)\S", 0),
    (r"(?<![\w.-])ldap(?:search|modify|add|delete|passwd|whoami|compare|modrdn|exop|url)\b[^\n;|&]*?(?<!\S)-w\s*\S", 0),
    (r"(?<![\w.-])(?:sqlcmd|zip|unzip|7z|7za|7zr)\b[^\n;|&]*?(?<!\S)-P\s*\S", 0),
    (r"(?<![\w.-])(?:7z|7za|7zr)\b[^\n;|&]*?(?<!\S)-p(?=\S)", 0),
    (r"(?<![\w.-])smbclient\b[^\n;|&]*?(?<!\S)(?:-U|--user)(?:\s+|=)?[\"']?[^\s%\"']*%\S", 0),
)]
READ_MAX = 8000       # the most of an input the rules read: twice what can be shown; a longer one is cut
MARKS = {"\n": " \u21b5 ", "\t": " \u21e5 "}   # a line break and a tab, shown
FILLERS = frozenset("\u3164\uffa0\u115f\u1160\u2800\u180e")
BASH_SHOWN = ("command", "description", "timeout", "run_in_background")
NOTEBOOK_EDITS = {"replace": "replaces %s", "insert": "inserts a cell after %s", "delete": "deletes %s"}
DENIED = ("A person denied this in DevStride. Do not retry it, and do not reach the same thing another way. "
          "Carry on with the rest of the work, or say plainly what could not be done.")
_WORKFLOW = None


def wait_seconds(environ=None):
    """How long a request waits for a person: 30 minutes. DEVSTRIDE_PERMISSION_WAIT (seconds) exists
    for the tests only."""
    try:
        return max(0.1, float((os.environ if environ is None else environ).get("DEVSTRIDE_PERMISSION_WAIT") or WAIT_SECONDS))
    except ValueError:
        return float(WAIT_SECONDS)


def _workflow():
    """The step runner, for the cleaning rules it already owns (loaded once, by path)."""
    global _WORKFLOW
    if _WORKFLOW is None:
        path = os.path.join(PLUGIN_ROOT, "skills/run-workflow/scripts/workflow.py")
        spec = importlib.util.spec_from_file_location("devstride_workflow", path)
        module = importlib.util.module_from_spec(spec)
        sys.modules.setdefault("devstride_workflow", module)
        spec.loader.exec_module(module)
        _WORKFLOW = module
    return _WORKFLOW


def has_secret(text):
    return _workflow().has_secret(text) or any(pattern.search(text) for pattern in INLINE_SECRETS)


def hidden(char):
    """True for a character not drawn as what it is: a control or format character, white space
    other than a space, a tab or a line break, or a blank filler."""
    if char in " \t\n":
        return False
    return char in FILLERS or unicodedata.category(char) in ("Cc", "Cf", "Cs", "Zs", "Zl", "Zp")


def units(text):
    """The text's length as DevStride counts it: UTF-16 code units."""
    return sum(2 if ord(char) > 0xFFFF else 1 for char in text)


def cut(text, limit):
    """At most `limit` UTF-16 units of the text, never half a character."""
    kept, used = [], 0
    for char in text:
        used += 2 if ord(char) > 0xFFFF else 1
        if used > limit:
            break
        kept.append(char)
    return "".join(kept)


def own_home(text, home=None):
    """`text` with this account's home folder, where it starts a path, written as ~."""
    home = (os.path.expanduser("~") if home is None else home).rstrip("/\\")
    if len(home) < 2 or home == "~":
        return text
    return re.sub(r"(?<![\w.~-])" + re.escape(home) + r"(?=$|[/\\\s'\"`:;|&)])", "~", text)


def clean(text, limit):
    """(one line, whole): the text as written but for a line break and a tab shown as visible
    marks, the ends trimmed and this account's own home folder written as ~ (another account's home
    stays as written: ~ would name the wrong folder to the person answering); never an echoed credential; cut to
    `limit` UTF-16 units. `whole` is False when anything was cut or withheld, or when the text holds
    a character not drawn as what it is (shown as a space, so it cannot pass for anything)."""
    text = str(text)
    longer = len(text) > READ_MAX
    text = text[:READ_MAX].strip(" \t\n")
    if not text:
        return "", False
    marked = "".join(MARKS.get(char) or (" " if hidden(char) else char) for char in text)
    if has_secret(text) or has_secret(marked):
        return WITHHELD, False
    shown = own_home(marked)
    whole = not longer and units(shown) <= limit and not any(hidden(char) for char in text)
    return cut(shown, limit), whole


def tool_name(tool):
    """The tool's name as it may be sent: no white space, at most 100 characters."""
    name = "".join(str(tool or "").split())[:TOOL_MAX]
    return name or "tool"


def _size(value):
    return "{:,}".format(len(value)) if isinstance(value, str) else "?"


def describe(tool, tool_input):
    """(summary, whole): what the tool is asked to do, in the shape the docstring gives."""
    given = tool_input if isinstance(tool_input, dict) else {}
    before, after, unshown = "", "", False
    if tool == "Bash":
        said = given.get("command")
        if given.get("dangerouslyDisableSandbox") is True:
            before = "outside the sandbox: "
        others = sorted(str(name) for name, value in given.items() if name not in BASH_SHOWN
                        and not (name == "dangerouslyDisableSandbox" and isinstance(value, bool)))
        if others:
            after, unshown = " (also: %s)" % ", ".join(others), True
    elif tool == "NotebookEdit":
        said = given.get("notebook_path")
        mode, cell = given.get("edit_mode") or "replace", given.get("cell_id")
        name = ("cell %s" % cell) if isinstance(cell, str) and cell else None
        if mode not in NOTEBOOK_EDITS:
            after, unshown = " (edit mode %s)" % mode, True
        elif mode == "insert" and not name:
            after = " (inserts a cell at the start)"
        else:
            after = " (%s)" % (NOTEBOOK_EDITS[mode] % (name or "a cell"))
    elif tool in PATH_TOOLS:
        said = given.get(PATH_TOOLS[tool])
        if tool == "Write":
            after = " (writes %s characters)" % _size(given.get("content"))
        elif tool == "Edit":
            after = " (replaces %s characters with %s%s)" % (
                _size(given.get("old_string")), _size(given.get("new_string")),
                ", every occurrence" if given.get("replace_all") is True else "")
    elif tool == "WebFetch":
        said = given.get("url")
    elif tool == "WebSearch":
        said = given.get("query")
    else:
        try:
            said = json.dumps(given, sort_keys=True, ensure_ascii=False, separators=(", ", ": "))
        except (TypeError, ValueError):
            said = None
    if not isinstance(said, str) or not said.strip(" \t\n"):
        return "no detail", False
    line, whole = clean(before + said + after, SUMMARY_MAX)
    return line, whole and not unshown


def _allow_rules(suggestions):
    return [one for one in suggestions or [] if isinstance(one, dict) and one.get("type") == "addRules"
            and one.get("behavior") == "allow" and isinstance(one.get("rules"), list) and one["rules"]
            and all(isinstance(rule, dict) and isinstance(rule.get("toolName"), str) for rule in one["rules"])]


def rule_text(rule):
    content = rule.get("ruleContent")
    return "%s(%s)" % (rule["toolName"], content) if isinstance(content, str) and content else rule["toolName"]


def rule_label(suggestions):
    rules = [rule_text(rule) for one in _allow_rules(suggestions) for rule in one["rules"]]
    label, whole = clean(", ".join(rules), LABEL_MAX) if rules else ("", False)
    # A rule that cannot be shown in full is never offered: a person approves only what they can read.
    return label if label and whole else None


def session_rules(suggestions):
    return [dict(one, destination="session") for one in _allow_rules(suggestions)]


# ── the answer record ────────────────────────────────────────────────────────────────────────────

def folder(environ=None):
    return os.path.join(store.cache_folder(environ), FOLDER)


def answer_path(session, request, environ=None):
    if not (isinstance(session, str) and store.SESSION_RULE.match(session)) or not REQUEST.match(request or ""):
        raise ValueError("not a session and a request id")
    return os.path.join(folder(environ), "%s.%s.json" % (session, request))


def write_answer(session, request, answer, environ=None):
    if answer not in ANSWERS:
        raise ValueError("not an answer")
    store.private_folder(store.cache_folder(environ))
    store.private_folder(folder(environ))
    store.write_private(answer_path(session, request, environ), {"requestId": request, "answer": answer, "at": time.time()})


def take_answer(session, request, environ=None):
    """The answer in the record, which is then removed; None when there is none to believe."""
    try:
        path = answer_path(session, request, environ)
        values = store.load(path, "permission answer")
    except (ValueError, connection.Problem):
        return None
    if not isinstance(values, dict) or values.get("requestId") != request or values.get("answer") not in ANSWERS:
        return None
    return values["answer"] if store.remove(path) else None


def answer_waits(session, request, environ=None):
    try:
        return os.path.lexists(answer_path(session, request, environ))
    except ValueError:
        return False


def remove_answer(session, request, environ=None):
    try:
        return store.remove(answer_path(session, request, environ))
    except ValueError:
        return False


# ── DevStride ────────────────────────────────────────────────────────────────────────────────────

def requests_path(org, machine, suffix=""):
    return "/v1/organizations/%s/agent-machines/%s/permission-requests%s" % (
        urllib.parse.quote(org, safe=""), urllib.parse.quote(machine, safe=""), suffix)


def file_request(call, org, machine, request, session, kind, tool, summary, whole, label=None):
    """File one request (again is harmless). ("filed", status), ("off", None) when machine commands
    are off for the organization (never tried again), or ("failed", None) to try again.
    `call(method, path, body)` calls DevStride with the machine's credential."""
    body = {"requestId": request, "sessionId": session, "sessionKind": kind, "toolName": tool_name(tool),
            "summary": summary or "no detail", "summaryComplete": bool(summary) and whole is True}
    if label:
        body["ruleLabel"] = label
    try:
        answer = call("POST", requests_path(org, machine), body)
    except connection.Problem as error:
        return ("off", None) if getattr(error, "code", None) == 409 else ("failed", None)
    return "filed", (answer.get("status") if isinstance(answer, dict) else None)


def close_request(call, org, machine, request, reason):
    """Close one request; True when DevStride took it."""
    if reason not in CLOSE_REASONS:
        return False
    try:
        call("POST", requests_path(org, machine, "/%s/close" % urllib.parse.quote(request, safe="")), {"reason": reason})
        return True
    except connection.Problem:
        return False


def machine_call(enrollment, environ=None):
    """`call(method, path, body)` with one enrollment's machine credential."""
    target = connection.api_base(os.environ if environ is None else environ)
    values = connection.machine_values(enrollment, target["base"])
    values.update(target, source="machine")
    return lambda method, path, body: connection.call_api(method, path, body, creds=values, timeout=CALL_TIMEOUT)


def enrollment_for(session, environ=None, cwd=None, top=None):
    """The enrollment a session's requests are filed with: the one the session's own DevStride
    connection resolves to by the reporter's rule (its connection for `cwd`, then the machine's own
    credential for that organization), and only when that resolution is the machine's own credential.
    A session whose connection is a key for an organization this machine is not enrolled in, or is
    another person's, files nothing: its request would land in the wrong organization. None otherwise."""
    env = os.environ if environ is None else environ
    try:
        places = connection.project_places(top, cwd) if isinstance(cwd, str) and cwd else []
        values = connection.credentials(env, connection.config_file(env), places, reporter=True, session=session)
    except Exception:
        return None
    if values.get("source") != "machine":
        return None
    try:
        enrollments = store.read_all(environ)
    except connection.Problem:
        return None
    return next((one for one in enrollments if one["organizationId"] == values.get("DEVSTRIDE_ORG_ID")
                 and one.get("machineId") == values.get("machineId")), None)
