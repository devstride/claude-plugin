#!/bin/bash
# Tests for the run's conversation: skills/run-workflow/scripts/run_conversation.py, which reads the
# agent's own Claude Code session record, and the step runner (workflow.py), which scrubs what it
# read, keeps it in an owner-only outbox and sends it to DevStride after the run's history, only
# when DevStride's answer to that history said the organization keeps conversations. Everything
# happens in a throwaway directory: its own cache and Claude Code folders, small git repositories,
# and a stand-in DevStride in this process. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
# No test may find this machine's DevStride key or reach DevStride: a home folder of its own, no key
# in the environment, and the one address a call could go to set to a port nothing listens on.
export HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config" DEVSTRIDE_PLUGIN_TEST_URL="http://127.0.0.1:9"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL
export PYTHONDONTWRITEBYTECODE=1
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID XDG_CACHE_HOME GIT_DIR GIT_WORK_TREE DEVSTRIDE_WORKFLOWS

cat > "$WORK/cases.py" <<'PY'
import copy, importlib.util, json, os, re, subprocess, sys, time

ROOT, WORK = sys.argv[1], sys.argv[2]
FIX = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))
counter, failed, made = [0], [0], [0]
SID = "0f1e2d3c-aaaa-bbbb-cccc-0123456789ab"
SID2 = "9a8b7c6d-dddd-eeee-ffff-0123456789ab"  # another Claude Code session
AT = "2026-03-04T00:00:05.000Z"
CONVERSATION_LINE = ("This run's conversation is not reaching DevStride yet; the run carries on, and it is sent "
                     "once DevStride can be reached.")


def check(label, good, detail=""):
    counter[0] += 1
    if not good:
        failed[0] += 1
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(ROOT, path))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


SC = load("scripts/tests/run_scenarios.py", "run_scenarios")
RUNNER = SC.load_runner(ROOT, "workflow_under_test")
SCHEMA = SC.read_json(SC.SCHEMA)
CATALOG = RUNNER.catalog_hash()


def fresh(name):
    made[0] += 1
    path = os.path.join(WORK, "%s-%d" % (name, made[0]))
    os.makedirs(path)
    return path


def git(repo, *args, **kw):
    done = subprocess.run(["git", "-C", repo, "-c", "user.name=Test", "-c", "user.email=test@example.com",
                           "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"] + list(args),
                          capture_output=True, input=kw.get("stdin"))
    if done.returncode != 0:
        raise RuntimeError("git %s: %s" % (" ".join(args), done.stderr.decode()))
    return done.stdout


def new_repo():
    repo = fresh("repo")
    git(repo, "init", "-q")
    git(repo, "checkout", "-q", "-b", "main")
    for name, text, message in (("readme.txt", "one\n", "first"),):
        open(os.path.join(repo, name), "w").write(text)
        git(repo, "add", "-A")
        git(repo, "commit", "-q", "-m", message)
    git(repo, "symbolic-ref", "refs/remotes/origin/main", "refs/heads/main")
    git(repo, "checkout", "-q", "-b", "feature")
    open(os.path.join(repo, "export.txt"), "w").write("export\n")
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", "add the export")
    return repo


DIFF = ["diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative", "--src-prefix=a/", "--dst-prefix=b/",
        "--ignore-submodules=none", "--unified=3", "--no-renames", "--diff-algorithm=myers", "--inter-hunk-context=0"]


def canned(contract, repo):
    diff = git(repo, *(DIFF + ["main...HEAD", "--"]))
    patch = git(repo, "patch-id", "--verbatim", stdin=diff).decode().split()
    facts = {"head": git(repo, "rev-parse", "HEAD").decode().strip(), "tree": git(repo, "rev-parse", "HEAD^{tree}").decode().strip(),
             "patchId": patch[0] if patch else ""}
    text = FIX["outputs"][contract]
    for key, value in facts.items():
        text = text.replace("{%s}" % key, value)
    return text


class Desk:
    """A stand-in DevStride: the run's history through the scenarios' tracker, whose answers say
    `keepConversation` as this desk is set (None: an older server that says nothing), and the
    conversation tool, answering as the contract says and refusing what it would refuse."""

    def __init__(self, keep=True):
        self.tracker = SC.Tracker(SCHEMA, catalogs=[CATALOG])
        self.keep, self.held, self.sent, self.script, self.down, self.refusals = keep, {}, [], [], False, []

    def call(self, tool, arguments):
        if tool != RUNNER.CONVERSATION_TOOL:
            answer = self.tracker.call(tool, arguments)
            if tool == SC.RECORD_TOOL and "acceptedThrough" in answer and self.keep is not None:
                answer = dict(answer, keepConversation=self.keep)
            return answer
        self.sent.append(copy.deepcopy(arguments))
        if self.down:
            raise SC.Refused("unreachable")
        if self.script:
            return self.script.pop(0)
        fault = self.fault(arguments)
        if fault:
            self.refusals.append(fault)
            raise SC.Refused(fault)
        if not self.tracker.events(arguments["runId"]):
            return {"outcome": "RUN_UNKNOWN"}
        run = self.held.setdefault(arguments["runId"], [])
        if arguments["batch"] <= len(run):
            return {"runId": arguments["runId"], "acceptedThrough": len(run), "state": "kept"}
        if arguments["batch"] != len(run) + 1:
            return {"outcome": "OUT_OF_ORDER", "expectedBatch": len(run) + 1}
        run.append(arguments["entries"])
        return {"runId": arguments["runId"], "acceptedThrough": len(run), "state": "kept"}

    @staticmethod
    def fault(arguments):
        if sorted(arguments) != ["batch", "entries", "runId"] or not isinstance(arguments["batch"], int) or arguments["batch"] < 1:
            return "the call is {runId, batch, entries}"
        entries = arguments["entries"]
        if not isinstance(entries, list) or not 1 <= len(entries) <= 200 or len(json.dumps(entries)) > 256 * 1024:
            return "a batch is 1 to 200 entries and at most 256 KB"
        for entry in entries:
            keys = ["at", "kind", "text"] + (["tool"] if entry.get("kind") == "tool" else [])
            if (sorted(entry) != keys or entry["kind"] not in ("prompt", "reply", "tool") or not isinstance(entry["text"], str)
                    or len(entry["text"]) > 16000 or not RUNNER.EVENT_TIME.match(entry["at"])
                    or (entry["kind"] == "tool" and not 1 <= len(entry["tool"]) <= 200)):
                return "an entry the contract does not allow: %r" % (entry,)
        return None

    def entries(self, run_id):
        return [entry for batch in self.held.get(run_id, []) for entry in batch]

    def numbers(self):
        return [arguments["batch"] for arguments in self.sent]


def world_for(desk, cache, claude, session=SID, extra=None):
    class DeskWorld(RUNNER.World):
        def send(self, tool, arguments, cwd=None, seconds=5):
            return desk.call(tool, json.loads(json.dumps(arguments)))

        def machine(self):
            return "test-machine"

        def organization(self, cwd):
            return None

    env = dict(extra or {}, XDG_CACHE_HOME=cache, CLAUDE_CONFIG_DIR=claude)
    if session:
        env["CLAUDE_CODE_SESSION_ID"] = session
    return DeskWorld(env=env, uid=os.getuid())


def record_folder(claude, repo):
    return os.path.join(claude, "projects", re.sub(r"[/.]", "-", os.path.realpath(repo)))


def line(kind, content, **more):
    entry = {"type": kind, "timestamp": AT, "sessionId": SID, "message": {"role": kind, "content": content}}
    entry.update(more)
    return json.dumps(entry) + "\n"


class Run:
    """A Build run driven in this process against a desk, its agent's record written as it goes."""

    def __init__(self, desk, before=("before the run, never the run's",), session=SID, cache=None, repo=None, claude=None,
                 folder=None, extra=None, clock=0, runner="s1"):
        self.desk, self.cache, self.repo, self.runner = desk, cache or fresh("cache"), repo or new_repo(), runner
        self.claude = claude or fresh("claude")
        self.path = os.path.join(folder or record_folder(self.claude, self.repo), "%s.jsonl" % (session or SID))
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        self.write("".join(line("user", text) for text in before))
        self.world = world_for(desk, self.cache, self.claude, session, extra)
        self.clock, self.said = clock, []
        self.answer = self.call("start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=self.repo)})
        self.run_id = self.answer["runId"]

    def write(self, text):
        with open(self.path, "a", encoding="utf-8") as out:
            out.write(text)

    def call(self, command, request, after=1):
        self.clock += after
        answer = RUNNER.run_command(command, dict(request, session=self.runner, now="2026-03-04T%02d:%02d:%02d.000Z" % (
            self.clock // 3600, self.clock // 60 % 60, self.clock % 60)), self.world)
        if answer.get("say"):
            self.said.append(answer["say"])
        return answer

    def done(self, after=1):
        step = self.answer["step"]
        self.answer = self.call("done", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"],
                                         "output": canned(step["contract"], self.repo)}, after)
        return self.answer

    def to_end(self):
        while self.answer["action"] == "run":
            self.done()
        return self.answer

    def folder(self):
        return os.path.join(self.cache, "devstride-plugin", "workflows")

    def state(self):
        with open(os.path.join(self.folder(), "%s.I123.json" % self.runner)) as handle:
            return json.load(handle)

    def box(self, run_id=None):
        path = os.path.join(self.folder(), (run_id or self.run_id) + ".conversation.json")
        if not os.path.exists(path):
            return None
        with open(path) as handle:
            return json.load(handle)

    def pending(self, run_id=None):
        box = self.box(run_id)
        return [batch["batch"] for batch in box["batches"]] if box else []


def is_run(answer, step_id=None):
    return answer.get("action") == "run" and (step_id is None or answer["step"]["id"] == step_id)


USERS = "/" + "Users"  # spelled in two parts: this file ships, and names no real home folder
TOKEN = "ghp_" + "a1B2" * 9
FINISHED = line("assistant", [{"type": "text", "text": "finished later"}])
HALF = (FINISHED[:40], FINISHED[40:])  # a line Claude Code is still writing, then the rest of it


def section_reader():
    reader = RUNNER.conversation_reader()
    lines = [line("user", "please build the export").encode(),
             line("user", [{"type": "tool_result", "tool_use_id": "t1", "content": "TOOL OUTPUT ONE"}]).encode(),
             line("user", "a caveat Claude Code adds", isMeta=True).encode(),
             line("assistant", [{"type": "thinking", "thinking": "PRIVATE THINKING"}, {"type": "text", "text": "I will run the tests"},
                                {"type": "tool_use", "id": "t2", "name": "Bash", "input": {"command": "npm test"}}]).encode(),
             line("assistant", [{"type": "text", "text": "HELPER AGENT TEXT"}], isSidechain=True).encode(),
             line("user", [{"type": "text", "text": "and keep the old format"}, {"type": "tool_result", "content": [{"type": "text", "text": "TOOL OUTPUT TWO"}]}]).encode(),
             line("user", "<local-command-stdout>SHELL OUTPUT</local-command-stdout>").encode(),
             line("user", "<task-notification><result>HELPER REPORT</result></task-notification>").encode(),
             line("user", "This session is being continued. COMPACTION RETELLING", isCompactSummary=True).encode(),
             line("user", "TRANSCRIPT ONLY", isVisibleInTranscriptOnly=True).encode(),
             json.dumps({"type": "summary", "summary": "BOOKKEEPING"}).encode(), b"not json at all"]
    found = reader.entries(lines)
    check("the reader keeps prompts, replies and tool calls with their input, in order",
          found == [{"kind": "prompt", "at": AT, "text": "please build the export"}, {"kind": "reply", "at": AT, "text": "I will run the tests"},
                    {"kind": "tool", "at": AT, "tool": "Bash", "input": {"command": "npm test"}},
                    {"kind": "prompt", "at": AT, "text": "and keep the old format"}], found)
    text = json.dumps(found)
    check("... and drops tool output, thinking, a helper agent's lines, meta lines, shell output and bookkeeping",
          not any(word in text for word in ("TOOL OUTPUT", "PRIVATE THINKING", "HELPER AGENT", "caveat", "SHELL OUTPUT", "BOOKKEEPING",
                                            "HELPER REPORT", "COMPACTION", "TRANSCRIPT ONLY")), text)
    secret = "hunter2" + "xyz9"
    tool = RUNNER.conversation_entry({"kind": "tool", "at": AT, "tool": "Write", "input": {
        "command": 'export DB_PASSWORD="' + secret + '"\ncd ' + USERS + '/someone/app',
        "content": "A=1\nAPI_KEY=" + secret + "\nDB_PASSWORD=" + secret,
        "nested": [{"body": '{"password": "' + secret + '"}'}]}})
    check("a credential inside a tool's input is withheld when quoted or on a later line, and a home folder after a newline shortened",
          secret not in tool["text"] and "/someone" not in tool["text"], tool["text"])
    curl = [RUNNER.conversation_entry({"kind": "tool", "at": AT, "tool": "Bash", "input": {"command": command % secret}})["text"]
            for command in ("curl --user alice:%s https://api.example.com/v1", "curl -u alice:%s https://api.example.com/v1",
                            "curl --user=alice:%s https://api.example.com/v1", "curl -su 'alice:%s' https://api.example.com/v1")]
    check("a password given to curl's user option is withheld, and the name and the rest of the command kept",
          curl == ['{"command":"curl --user alice:[withheld] https://api.example.com/v1"}', '{"command":"curl -u alice:[withheld] https://api.example.com/v1"}',
                   '{"command":"curl --user=alice:[withheld] https://api.example.com/v1"}', '{"command":"curl -su \'alice:[withheld]\' https://api.example.com/v1"}'], curl)
    ordinary = ["git push -u origin main", "sort -u names:list.txt", "docker run -u 1000:1000 node:22", "curl -u alice:$TOKEN https://api.example.com/v1",
                "curl -s https://example.com/list | sort -u a:b"]
    shown = [RUNNER.conversation_text(text, 1000) for text in ordinary]
    check("... while another command's -u, and a variable given to curl, are kept as written", shown == ordinary, shown)
    texts = ['curl -H "Content-Type: application/json; charset=utf-8" -u alice:%s https://api.example.com/v1' % secret,
             "curl -s \\\n  -u alice:%s \\\n  https://api.example.com/v1" % secret, "curl -u $API_USER:%s https://api.example.com/v1" % secret]
    shown = [RUNNER.conversation_text(text, 1000) for text in texts]
    check("... a header's ; or a line a backslash continues does not part curl from its user option, nor does a variable name hide the secret",
          shown == [text.replace(secret, "[withheld]") for text in texts], shown)
    step = RUNNER.SCAN_WINDOW - RUNNER.SCAN_OVERLAP
    kept = [n for n in range(step - 40, step + 40)
            if secret in RUNNER.conversation_text("x" * n + " curl -u alice:" + secret + " https://x " + "y" * 5000, RUNNER.CONVERSATION_TEXT_MAX)]
    check("... and a user option that starts in one scan window with its secret in the next is withheld at every offset", not kept, kept[:5])
    texts = ['curl -A "curl/8.4.0" -H "Accept: text/html; q=0.9" -u alice:%s https://api.example.com/v1' % secret,
             'curl -u "alice:%s and more words" https://api.example.com/v1' % secret]
    shown = [RUNNER.conversation_text(text, 1000) for text in texts]
    check("... a word curl inside a quoted argument does not hide the command's start, and a quoted pair is withheld to its closing quote",
          shown == [texts[0].replace(secret, "[withheld]"), 'curl -u "alice:[withheld]" https://api.example.com/v1'], shown)
    stamp = 'curl -d "ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)" https://api.example.com/v1'
    check("... and another command's -u inside a curl argument is kept", RUNNER.conversation_text(stamp, 1000) == stamp)
    entries = [RUNNER.conversation_entry({"kind": "tool", "tool": "Bash", "input": {"command": command % secret}})["text"]
               for command in ('curl -u alice:"%s" https://api.example.com/v1', "curl -u alice:%s\nmake test",
                               'curl -s https://example.com\ndocker run -u "1000:1000" node:22 %s',
                               'curl --data "cmd=docker run -u 1000:1000" https://example.com %s')]
    check("... and a tool call's saved input stays whole JSON, its quotes and later lines kept",
          [json.loads(text)["command"] for text in entries] == ['curl -u alice:"[withheld]" https://api.example.com/v1', "curl -u alice:[withheld]\nmake test",
                                                                'curl -s https://example.com\ndocker run -u "1000:1000" node:22 %s' % secret,
                                                                'curl --data "cmd=docker run -u 1000:1000" https://example.com %s' % secret], entries)
    shown = RUNNER.conversation_text("I tried curl but it didn't like -u alice:%s" % secret, 1000)
    check("... and an apostrophe in a word is not an open quote", shown == "I tried curl but it didn't like -u alice:[withheld]", shown)
    shown = RUNNER.conversation_text('curl -u "$TOKEN_USER:%s horse battery staple" https://x' % secret, 1000)
    check("... and a curl secret another rule overlaps is withheld whole", shown == 'curl -u "$TOKEN_USER:[withheld]" https://x', shown)
    keyed = RUNNER.conversation_entry({"kind": "tool", "tool": "Bash", "input": {"commands": {"curl -u alice:%s https://x" % secret: True}}})["text"]
    check("... and a tool call's input keys are scrubbed too", secret not in keyed and "alice:[withheld]" in keyed, keyed)
    batches = reader.batches([{"kind": "prompt", "at": AT, "text": "x"}] * 450, 3)
    check("entries go in numbered batches of at most 200", [(b["batch"], len(b["entries"])) for b in batches] == [(3, 200), (4, 200), (5, 50)])
    big = reader.batches([{"kind": "reply", "at": AT, "text": "y" * 16000}] * 40, 1)
    check("... and at most 256 KB each", all(len(json.dumps(b["entries"])) <= 256 * 1024 for b in big) and sum(len(b["entries"]) for b in big) == 40, len(big))
    # where the record is found, and how it is opened
    claude, repo = fresh("claude"), new_repo()
    other = os.path.join(claude, "projects", "-somewhere-else")
    os.makedirs(other)
    open(os.path.join(other, SID + ".jsonl"), "w").write(line("user", "hi"))
    env = {"CLAUDE_CONFIG_DIR": claude}
    check("a record not under the working directory's folder is found in another projects folder",
          reader.record_path(env, SID, [repo]) == os.path.join(other, SID + ".jsonl"))
    own = record_folder(claude, repo)
    os.makedirs(own)
    open(os.path.join(own, SID + ".jsonl"), "w").write(line("user", "hi"))
    check("... and the working directory's own folder comes first", reader.record_path(env, SID, [repo]) == os.path.join(own, SID + ".jsonl"))
    check("a session id that is not one names no record", reader.record_path(env, "../" + SID, [repo]) is None and reader.record_path(env, None, [repo]) is None)
    link = os.path.join(claude, "link.jsonl")
    os.symlink(os.path.join(own, SID + ".jsonl"), link)
    check("a record is never read through a link, nor one another user owns",
          reader.read_lines(link, os.getuid(), 0, False) is None and reader.read_lines(os.path.join(own, SID + ".jsonl"), os.getuid() + 1, 0, False) is None)
    path = os.path.join(own, SID + ".jsonl")
    open(path, "w").write(line("user", "one") + '{"type": "user", "partial')
    lines, offset, skip, more = reader.read_lines(path, os.getuid(), 0, False)
    check("only whole lines are read: a line still being written waits", len(lines) == 1 and offset == len(line("user", "one")) and not skip)
    open(path, "w").write("z" * 5000 + "\n" + line("user", "after the long line"))
    first = reader.read_lines(path, os.getuid(), 0, False, limit=1000)
    second = reader.read_lines(path, os.getuid(), first[1], first[2], limit=1000)
    rest = second
    while rest[2] or rest[3]:
        rest = reader.read_lines(path, os.getuid(), rest[1], rest[2], limit=1000)
    check("a line longer than one read is passed over, and the lines after it are read",
          first[0] == [] and first[2] is True and [json.loads(l)["message"]["content"] for l in rest[0]] == ["after the long line"], (first[1:], rest[1:]))


def section_runs():
    # the main path: kept, scrubbed, in order, from where the run started
    desk = Desk()
    run = Run(desk)
    start_size = os.path.getsize(run.path)
    talk = run.state()["conversation"]
    check("the run's part of the record starts where the record stood when the run started",
          talk["offset"] == start_size and talk["session"] == SID and run.state()["conversationKeep"] is True and desk.sent == [], talk)
    run.write(line("user", "please build the export")
              + line("user", [{"type": "tool_result", "content": "TOOL OUTPUT ONE"}])
              + line("user", "a caveat", isMeta=True)
              + line("assistant", [{"type": "thinking", "thinking": "PRIVATE THINKING"}, {"type": "text", "text": "I will run the tests"},
                                   {"type": "tool_use", "name": "Bash", "input": {"command": "npm test", "api_key": "abcdefgh1234"}}])
              + line("assistant", [{"type": "text", "text": "HELPER AGENT TEXT"}], isSidechain=True)
              + line("assistant", [{"type": "text", "text": "pushed with " + TOKEN + " as jane@example.com from " + USERS + "/jane/app"}])
              + line("assistant", [{"type": "text", "text": "x" * 20000}])
              + HALF[0])
    answer = run.done()
    got = desk.entries(run.run_id)
    check("a step's command sends what was said since, in one batch, after the run's history",
          is_run(answer) and desk.numbers() == [1] and [e["kind"] for e in got] == ["prompt", "reply", "tool", "reply", "reply"]
          and got[0]["text"] == "please build the export" and got[2]["tool"] == "Bash" and desk.refusals == [], (desk.numbers(), got, desk.refusals))
    text = json.dumps(got)
    check("tool output, thinking, meta and a helper agent's lines are never sent, nor what came before the run",
          not any(word in text for word in ("TOOL OUTPUT", "PRIVATE THINKING", "caveat", "HELPER AGENT", "before the run")), text)
    check("credentials and e-mail addresses are withheld and a home folder is written as ~, before anything is sent",
          TOKEN not in text and "abcdefgh1234" not in text and "jane@example.com" not in text and USERS not in text
          and got[3]["text"] == "pushed with [withheld] as [withheld] from ~/app" and got[2]["text"] == '{"command":"npm test","api_key":"[withheld]"}', got[2:4])
    check("a long text is cut to 16,000 characters, ending in [cut]", len(got[4]["text"]) == 16000 and got[4]["text"].endswith(" [cut]"))
    check("what was sent is not kept on the machine", run.box() is None and run.said == [])
    run.write(HALF[1] + line("user", "and keep the old format"))
    run.done()
    check("a line finished later is read whole at the next command, as the next batch",
          desk.numbers() == [1, 2] and [e["text"] for e in desk.held[run.run_id][1]] == ["finished later", "and keep the old format"], desk.numbers())
    run.write("".join(line("user", "note %d" % n) for n in range(450)))
    run.done()
    check("many entries go as batches of at most 200, in order, in one command", desk.numbers() == [1, 2, 3, 4, 5]
          and [len(batch) for batch in desk.held[run.run_id]][2:] == [200, 200, 50], desk.numbers())

    # not kept: the answer says false, or says nothing
    for keep, label in ((False, "says the conversation is not kept"), (None, "says nothing about it (an older DevStride)")):
        desk = Desk(keep=keep)
        run = Run(desk)
        run.write(line("user", "secret plans") + line("assistant", [{"type": "text", "text": "ok"}]))
        run.done()
        run.done()
        check("nothing of the conversation is sent or kept when the history's answer " + label,
              desk.sent == [] and run.box() is None and run.state()["conversationKeep"] is False
              and run.state()["conversation"]["stopped"] == "not-kept", run.state().get("conversation"))
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "first"))
    run.done()
    desk.keep, desk.down = False, False
    run.write(line("user", "second"))
    run.done(after=61)
    check("an answer that turns keeping off drops what waits, and sends nothing more",
          run.box() is None and desk.held.get(run.run_id) is None and run.state()["conversationKeep"] is False, run.pending())

    # a failed send: kept, retried later in order, never stopping a step
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "one"))
    first = run.done()
    check("a send that fails keeps the batch, says one line, and the step is handed out all the same",
          is_run(first) and run.pending() == [1] and run.said == [CONVERSATION_LINE] and run.state()["conversation"]["sendAfter"], run.said)
    run.write(line("user", "two"))
    run.done(after=1)
    run.write(line("user", "three"))
    run.done(after=1)
    check("for the next minute nothing is tried, and the outbox keeps growing in order, without a second line",
          desk.numbers() == [1] and run.pending() == [1, 2, 3] and run.said == [CONVERSATION_LINE], (desk.numbers(), run.pending()))
    desk.down = False
    run.done(after=61)
    check("once DevStride is back, the batches go in order and the outbox is gone",
          desk.numbers() == [1, 1, 2, 3] and [[e["text"] for e in b] for b in desk.held[run.run_id]] == [["one"], ["two"], ["three"]]
          and run.box() is None and "sendAfter" not in run.state()["conversation"], (desk.numbers(), run.pending()))

    # DevStride does not hold the run yet: kept for later, no line
    desk = Desk()
    run = Run(desk)
    desk.script = [{"outcome": "RUN_UNKNOWN"}]
    run.write(line("user", "early"))
    run.done()
    check("a run DevStride does not hold yet keeps its batch for the next command, with no line", run.pending() == [1] and run.said == [])
    run.done()
    check("... which sends it", run.box() is None and desk.entries(run.run_id)[0]["text"] == "early")

    # cut and not kept: the run's sending stops
    for answer, word in (({"runId": "x", "acceptedThrough": 1, "state": "cut"}, "cut"), ({"outcome": "NOT_KEPT"}, "not-kept")):
        desk = Desk()
        run = Run(desk)
        desk.down = True
        run.write(line("user", "a"))
        run.done()
        run.write(line("user", "b"))
        run.done()
        desk.down, desk.script = False, [answer]
        run.done(after=61)
        sent = len(desk.sent)
        run.write(line("user", "c"))
        run.done()
        run.done()
        check("an answer of %s stops the run's sending and drops what waits" % word,
              run.state()["conversation"]["stopped"] == word and run.box() is None and len(desk.sent) == sent and sent == 2, (run.state()["conversation"], desk.numbers()))

    # out of order: resent from the batch DevStride expects
    desk = Desk()
    run = Run(desk)
    desk.down = True
    for text in ("one", "two", "three"):
        run.write(line("user", text))
        run.done()
    desk.down = False
    desk.held[run.run_id] = [[{"kind": "prompt", "at": AT, "text": "one"}]]
    desk.script = [{"outcome": "OUT_OF_ORDER", "expectedBatch": 2}]
    run.done(after=61)
    check("an answer that expects a later batch drops what DevStride holds and sends from the batch it expects",
          desk.numbers() == [1, 1, 2, 3] and [[e["text"] for e in b] for b in desk.held[run.run_id]] == [["one"], ["two"], ["three"]]
          and run.box() is None, (desk.numbers(), run.pending()))

    # a finished run: flushed to the end, sent later by another run
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "during the run"))
    final = run.to_end()
    run.write(line("assistant", [{"type": "text", "text": "after the end"}]))
    box = run.box()
    check("a finished run's conversation is kept to the end of the record, and its outbox says the run ended",
          final["action"] == "finished" and box["ended"] is True and box["batches"][0]["entries"][0]["text"] == "during the run", box and box.get("ended"))
    desk.down = False
    later = Run(desk, cache=run.cache, repo=run.repo, claude=run.claude, clock=1000)
    check("a later run that reaches DevStride sends the ended run's conversation too, and its outbox goes",
          [e["text"] for e in desk.entries(run.run_id)] == ["during the run"] and run.box() is None, desk.entries(run.run_id))
    # an ended run's outbox that cannot be rewritten never fails another run's command
    desk = Desk()
    ended = Run(desk)
    desk.down = True
    ended.write(line("user", "queued by the ended run"))
    ended.to_end()
    second = Run(desk, cache=ended.cache, repo=ended.repo, claude=ended.claude, clock=ended.clock + 120)
    second.write(line("user", "queued by the run after it"))
    second.to_end()
    desk.down = False
    for one, when in ((ended, time.time() - 20), (second, time.time() - 10)):  # the stuck one is the oldest; neither tried before
        box = one.box(one.run_id)
        box.pop("failedSince", None)
        RUNNER.write_file(one.folder(), one.run_id + RUNNER.CONVERSATION_SUFFIX, RUNNER.outbox_data(box))
        os.utime(os.path.join(one.folder(), one.run_id + RUNNER.CONVERSATION_SUFFIX), (when, when))
    real_drop = RUNNER.drop_held

    def stuck(world, folder, name, run_id, through):
        if run_id == ended.run_id:
            raise OSError("a read-only file")
        return real_drop(world, folder, name, run_id, through)

    RUNNER.drop_held = stuck
    try:
        later = Run(desk, cache=ended.cache, repo=ended.repo, claude=ended.claude, clock=second.clock + 120)
        later.done(after=61)
        good, detail = is_run(later.answer) and later.state()["runId"] == later.run_id, later.answer
    except OSError as error:
        good, detail = False, error
    finally:
        RUNNER.drop_held = real_drop
    check("another run's conversation outbox that cannot be rewritten never fails this command, and what it held still went",
          good and [e["text"] for e in desk.entries(ended.run_id)] == ["queued by the ended run"], detail)
    check("... and it never holds back the next ended run's conversation",
          [e["text"] for e in desk.entries(second.run_id)] == ["queued by the run after it"] and second.box(second.run_id) is None,
          (desk.entries(second.run_id), second.pending(second.run_id)))
    # an ended run DevStride does not hold yet waits its turn: the next ended run's conversation still goes
    desk = Desk()
    unheld = Run(desk)
    desk.down = True
    unheld.write(line("user", "queued by a run DevStride does not hold"))
    unheld.to_end()
    second = Run(desk, cache=unheld.cache, repo=unheld.repo, claude=unheld.claude, clock=unheld.clock + 120)
    second.write(line("user", "queued by the run after it"))
    second.to_end()
    desk.down = False
    for one, when in ((unheld, time.time() - 20), (second, time.time() - 10)):  # the unheld one is the oldest; neither tried before
        box = one.box(one.run_id)
        box.pop("failedSince", None)
        RUNNER.write_file(one.folder(), one.run_id + RUNNER.CONVERSATION_SUFFIX, RUNNER.outbox_data(box))
        os.utime(os.path.join(one.folder(), one.run_id + RUNNER.CONVERSATION_SUFFIX), (when, when))
    real_call = desk.call

    def unknown(tool, arguments):
        if tool == RUNNER.CONVERSATION_TOOL and arguments["runId"] == unheld.run_id:
            desk.sent.append(copy.deepcopy(arguments))
            return {"outcome": "RUN_UNKNOWN"}
        return real_call(tool, arguments)
    desk.call = unknown
    try:
        Run(desk, cache=unheld.cache, repo=unheld.repo, claude=unheld.claude, clock=second.clock + 120)
    finally:
        desk.call = real_call
    check("an ended run DevStride does not hold yet never holds back the next ended run's conversation, and when it was first not taken is kept",
          [e["text"] for e in desk.entries(second.run_id)] == ["queued by the run after it"] and second.box(second.run_id) is None
          and unheld.box(unheld.run_id) is not None and RUNNER.epoch_of(unheld.box(unheld.run_id).get("failedSince")) is not None,
          (desk.entries(second.run_id), unheld.box(unheld.run_id)))

    # an ended run's queue tried by several commands that send nothing of their own (next on another
    # ended run) while DevStride is down for minutes is still sent once it is back
    desk = Desk()
    queued = Run(desk)
    queued.write(line("user", "one"))
    queued.done()
    answer = queued.call("start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=queued.repo, item="I456")}, after=61)
    while answer["action"] == "run":
        step = answer["step"]
        answer = queued.call("done", {"item": "I456", "stepId": step["id"], "attempt": step["attempt"],
                                      "output": canned(step["contract"], queued.repo)}, after=61)
    queued.done(after=61)  # the record is this run's again
    desk.down = True
    queued.write(line("user", "QUEUED WHILE DOWN"))
    queued.to_end()
    for _ in range(5):
        queued.call("next", {"item": "I456"}, after=61)
    desk.down = False
    queued.call("next", {"item": "I456"}, after=61)
    check("an ended run's queue tried by a few commands while DevStride is down is sent once it is back",
          [e["text"] for e in desk.entries(queued.run_id)] == ["one", "QUEUED WHILE DOWN"] and queued.box() is None,
          (desk.entries(queued.run_id), queued.box()))
    # a finished run never reads on: what the session says next belongs to its next item
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "during the run"))
    run.to_end()
    run.write(line("user", "WORK ON ANOTHER ITEM"))
    again = run.call("next", {"item": "I123"})
    texts = [e["text"] for e in desk.entries(run.run_id)]
    check("a finished run asked again reads nothing more of the record, so a later item's words are never sent as its own",
          again["action"] == "finished" and "during the run" in texts and "WORK ON ANOTHER ITEM" not in json.dumps(texts)
          and isinstance(run.state()["conversation"].get("until"), int), texts)

    # ... nor when it ended where DevStride could not be reached
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "during the run"))
    run.to_end()
    run.write(line("user", "SAID AFTER THE END"))
    desk.down = False
    run.call("next", {"item": "I123"}, after=120)  # past the minute a failed send waits
    texts = [e["text"] for e in desk.entries(run.run_id)]
    check("a run that ended offline sends only what was said before its end, once DevStride is back",
          texts == ["during the run"], texts)

    # ... nor when history was off as it ended
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "during the run"))
    run.done()
    run.world.env["DEVSTRIDE_WORKFLOWS"] = "0"
    run.to_end()
    run.write(line("user", "SAID WHILE SWITCHED OFF"))
    del run.world.env["DEVSTRIDE_WORKFLOWS"]
    run.call("next", {"item": "I123"})
    texts = [e["text"] for e in desk.entries(run.run_id)]
    check("a run that ended with history switched off never sends what was said from then on",
          "during the run" in texts and "SAID WHILE SWITCHED OFF" not in json.dumps(texts), texts)

    # ... nor when an older runner ended it and the end was never kept: read no further
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "during the run"))
    run.to_end()
    kept_end = run.state()["conversation"].get("until")
    held = run.state()
    held["conversation"].pop("until", None)
    held["conversation"]["final"] = True
    with open(os.path.join(run.folder(), "s1.I123.json"), "w") as out:
        json.dump(held, out)
    RUNNER.ENDED_HERE.discard(run.run_id)  # as a later process sees it
    run.write(line("user", "SAID AFTER AN OLDER END"))
    run.call("next", {"item": "I123"}, after=120)
    texts = [e["text"] for e in desk.entries(run.run_id)]
    check("the end is kept with the state that ends the run; a run ended without one is read no further",
          isinstance(kept_end, int) and "SAID AFTER AN OLDER END" not in json.dumps(texts), (kept_end, texts))

    # two runs of one session: the record belongs to the run whose command came last
    first, second = Run(Desk()), Run(Desk())
    folder = fresh("owner")
    record = first.path
    world, off = first.world, world_for(Desk(), first.cache, first.claude, extra={"DEVSTRIDE_WORKFLOWS": "0"})
    one = {"runId": first.run_id, "context": {"cwd": first.repo}}
    two = {"runId": second.run_id, "context": {"cwd": first.repo}}

    def place(state, where=None):
        RUNNER.place_in_record(where or world, folder, state)
        return state["conversation"]

    started = place(one)["offset"]
    first.write(line("user", "said for the second run"))
    taken = place(two)["offset"]
    first.write(line("user", "said for the second run again"))
    own = place(two)["offset"]
    back = place(one)["offset"]
    check("a run whose command follows another run's reads nothing said since, and a run's own next command reads on",
          started < taken == own and back == os.path.getsize(record), (started, taken, own, back))
    place(two, off)
    first.write(line("user", "said while history was off"))
    check("a run with history off still commands last: the other run skips what was said for it, and it starts afresh",
          place(one)["offset"] == os.path.getsize(record) and two["conversation"]["offset"] is None, two["conversation"])
    ended = {"runId": second.run_id, "context": {"cwd": first.repo}, "outcome": "completed",
             "conversation": {"session": SID, "offset": 5, "skip": False}}
    RUNNER.ENDED_HERE.discard(second.run_id)
    RUNNER.place_in_record(world, folder, ended)
    check("a run that ended at an earlier command with no end kept reads nothing more and commands nothing",
          ended["conversation"]["until"] == 0
          and ended["conversation"]["offset"] == 0, ended["conversation"])
    # no owner file (aged out), or a record that cannot be measured: nothing earlier is provably its
    os.unlink(os.path.join(folder, RUNNER.owner_name(SID)))
    first.write(line("user", "said before the owner file went"))
    check("with the owner file gone a run starts afresh where the record stands",
          place(one)["offset"] == os.path.getsize(record), one["conversation"])
    first.write(line("user", "said for the first run"))
    blind = world_for(Desk(), first.cache, fresh("elsewhere"))
    place(two, blind)
    check("a run that cannot measure the record still takes it over, and reads nothing yet",
          two["conversation"]["offset"] is None and place(one)["offset"] == os.path.getsize(record), (two["conversation"], one["conversation"]))
    # the owner written before the state: a run whose state was not written skips to where it took over
    first.write(line("user", "said for the second run, once more"))
    place(two)
    taken_at = RUNNER.read_conversation(os.path.join(folder, RUNNER.owner_name(SID)), world)["since"]
    stale = {"runId": second.run_id, "context": {"cwd": first.repo},
             "conversation": {"session": SID, "offset": 0, "skip": False}}
    check("a run named the owner whose state still holds an earlier place reads from where it took over",
          place(stale)["offset"] == taken_at, (stale["conversation"], taken_at))
    moved = {"runId": first.run_id, "context": {"cwd": first.repo}, "conversation": {"session": "another", "offset": 3}}
    check("a run taken up in another session starts where that session's record stands",
          place(moved)["offset"] == os.path.getsize(record) and moved["conversation"]["session"] == SID, moved["conversation"])

    # never stops a step
    desk = Desk()
    run = Run(desk)
    real = RUNNER.conversation_reader

    def broken():
        raise RuntimeError("a reader that fails")

    RUNNER.conversation_reader = broken
    try:
        run.write(line("user", "x"))
        answer = run.done()
    finally:
        RUNNER.conversation_reader = real
    check("a failure anywhere in the conversation is swallowed: the step is handed out, with one line",
          is_run(answer) and run.said == [CONVERSATION_LINE], run.said)

    # switched off, another agent, no record
    desk = Desk()
    reads = []
    RUNNER.conversation_reader = lambda: reads.append(1) or real()
    try:
        run = Run(desk, extra={"DEVSTRIDE_WORKFLOWS": "0"})
        run.write(line("user", "x"))
        run.done()
    finally:
        RUNNER.conversation_reader = real
    check("with history switched off, the record is never read and nothing is sent", reads == [] and desk.sent == [] and run.box() is None)

    # this machine's own switch: the conversation stays here, the steps still report
    def with_config(config):
        repo = new_repo()
        os.makedirs(os.path.join(repo, ".claude"))
        with open(os.path.join(repo, ".claude", "ds-config.json"), "w") as out:
            json.dump(config, out)
        return repo
    reports = lambda desk, run: [report.get("conversation") for report in desk.tracker.deliveries.get(run.run_id, [])]
    for label, kwargs in (("the repository's `workflows.conversation` set to false", {"repo": with_config({"workflows": {"conversation": False}})}),
                          ("the machine variable DEVSTRIDE_WORKFLOW_CONVERSATION=0", {"extra": {"DEVSTRIDE_WORKFLOW_CONVERSATION": "0"}})):
        desk = Desk()
        run = Run(desk, **kwargs)
        run.write(line("user", "kept on this machine") + line("assistant", [{"type": "text", "text": "ok"}]))
        run.done()
        run.write(line("user", "this too"))
        run.done()
        status = run.call("status", {"item": "I123"})
        check("with %s, no conversation batch is sent or kept, while the run's steps still report" % label,
              desk.sent == [] and run.box() is None and len(desk.tracker.events(run.run_id)) == run.state()["eventSeq"] >= 3
              and run.state()["conversationKeep"] is True and RUNNER.session_stopped(run.folder(), SID),
              (desk.sent, run.state().get("conversation")))
        check("... DevStride is told once that this machine keeps the conversation, and status says so",
              reports(desk, run) == [{"status": "local-off"}] and status["conversation"] == {"status": "local-off", "waiting": 0}
              and status["history"]["off"] is False and run.said == [], (reports(desk, run), status["conversation"]))
    desk = Desk(keep=False)
    run = Run(desk, repo=with_config({"workflows": {"conversation": True}}), extra={"DEVSTRIDE_WORKFLOW_CONVERSATION": "1"})
    run.write(line("user", "never sent"))
    run.done()
    run.done()
    check("the switch only narrows: set on, it sends nothing an organization that keeps no conversations would not take",
          desk.sent == [] and run.box() is None and reports(desk, run) == []
          and run.call("status", {"item": "I123"})["conversation"] == {"status": "not-kept", "waiting": 0}, desk.sent)
    # the switch set off, then on again: the rest of the run stays here, and it applies from the next run
    desk = Desk()
    run = Run(desk, extra={"DEVSTRIDE_WORKFLOW_CONVERSATION": "0"})
    run.write(line("user", "SAID BEFORE THE OFF COMMAND"))
    run.done()
    run.write(line("user", "SAID WHILE OFF"))
    run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "1"
    run.done()
    run.write(line("user", "SAID ONCE IT WAS ON"))
    run.done()
    run.to_end()
    check("with the switch set on again, nothing more of that run is sent, and it stays local-off, never complete",
          desk.sent == [] and reports(desk, run) == [{"status": "local-off"}]
          and run.call("status", {"item": "I123"})["conversation"]["status"] == "local-off", (desk.numbers(), reports(desk, run)))
    following = Run(desk, cache=run.cache, repo=run.repo, claude=run.claude, clock=run.clock + 120)
    following.write(line("user", "SAID IN THE NEXT RUN OF THE SESSION"))
    following.to_end()
    check("... the next run of that session sends nothing either, and is never told complete",
          desk.sent == [] and {"status": "complete"} not in reports(desk, following), (desk.numbers(), reports(desk, following)))
    fresh_session = Run(desk, session=SID2, cache=run.cache, repo=run.repo, claude=run.claude, clock=following.clock + 120)
    fresh_session.write(line("user", "said in a new session"))
    fresh_session.to_end()
    check("... and a run of a new session sends its conversation again, whole",
          [e["text"] for e in desk.entries(fresh_session.run_id)] == ["said in a new session"]
          and reports(desk, fresh_session)[-1:] == [{"status": "complete"}] and desk.entries(run.run_id) == [],
          (desk.numbers(), reports(desk, fresh_session)))
    # only `status` saw the switch off: what was said meanwhile, and after, is never sent
    for label, first in (("after DevStride took part of it", "one"), ("before anything was sent", None)):
        desk = Desk()
        run = Run(desk)
        if first:
            run.write(line("user", first))
            run.done()
        run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
        run.write(line("user", "SAID WHILE OFF"))
        seen = run.call("status", {"item": "I123"})["conversation"]["status"]
        run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "1"
        run.write(line("user", "SAID ONCE IT WAS ON"))
        run.done()
        run.to_end()
        texts = json.dumps([e["text"] for e in desk.entries(run.run_id)])
        check("with the switch seen off only by status %s, nothing said then or later in the run is sent, and it is told %s"
              % (label, "incomplete" if first else "local-off"),
              seen == "local-off" and "SAID" not in texts and desk.numbers() == ([1] if first else [])
              and reports(desk, run)[-1:] == [{"status": "incomplete" if first else "local-off"}],
              (seen, texts, desk.numbers(), reports(desk, run)))
    # `status` never writes the run's state: what it keeps is a file of the run's own, made once
    marker = lambda run: os.path.join(run.folder(), run.run_id + RUNNER.LOCAL_SUFFIX)
    as_status = lambda run, request, **env: RUNNER.run_command("status", dict(request, session="s1"), world_for(
        run.desk, run.cache, run.claude, extra=dict({"DEVSTRIDE_WORKFLOW_CONVERSATION": "0"}, **env)))
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    with open(os.path.join(run.folder(), "s1.I123.json"), "rb") as handle:
        before = handle.read()
    as_status(run, {"item": "I123"})
    with open(os.path.join(run.folder(), "s1.I123.json"), "rb") as handle:
        after = handle.read()
    check("status with the switch set leaves the run's state as it was, and marks the run in a file of its own",
          before == after and os.path.isfile(marker(run)), (before == after, os.path.exists(marker(run))))
    # ... so a status beside a done, made while the done waits on DevStride, still holds for the rest of the run
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    run.write(line("user", "SAID WHILE OFF"))
    real_call, beside = desk.call, []

    def status_beside(tool, arguments):
        if tool == SC.RECORD_TOOL and not beside:
            beside.append(as_status(run, {"item": "I123"})["conversation"]["status"])
        return real_call(tool, arguments)
    desk.call = status_beside
    run.done()
    desk.call = real_call
    run.write(line("user", "SAID ONCE IT WAS ON"))
    run.done()
    run.to_end()
    texts = json.dumps([e["text"] for e in desk.entries(run.run_id)])
    check("a status made while a done of the run waits on DevStride keeps the rest of the run here: that done sends none of it, nor any later one",
          beside == ["local-off"] and "SAID" not in texts and desk.numbers() == [1] and reports(desk, run)[-1:] == [{"status": "incomplete"}],
          (beside, texts, desk.numbers(), reports(desk, run)))
    # ... and every status holds: one listing the session's runs, and one made with history switched off too
    for label, request, env in (("a status listing the session's open runs", {"all": True}, {}),
                                ("a status with history switched off as well", {"item": "I123"}, {"DEVSTRIDE_WORKFLOWS": "0"})):
        desk = Desk()
        run = Run(desk)
        run.write(line("user", "one"))
        run.done()
        run.write(line("user", "SAID WHILE OFF"))
        as_status(run, request, **env)
        run.write(line("user", "SAID ONCE IT WAS ON"))
        run.done()
        run.to_end()
        texts = json.dumps([e["text"] for e in desk.entries(run.run_id)])
        check("%s keeps the rest of the run here as well" % label,
              "SAID" not in texts and desk.numbers() == [1] and reports(desk, run)[-1:] == [{"status": "incomplete"}],
              (texts, desk.numbers(), reports(desk, run)))
    # once a command of the session finds the switch off, nothing more of the session's record is sent
    # by any run of it, even what is said once the switch is on again (B OFF S W ON B)
    for label in ("a status", "a hand-back with no session record"):
        desk = Desk()
        run = Run(desk)
        answer = run.call("start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=run.repo, item="I456")})
        other = answer["runId"]
        run.write(line("user", "one"))
        step = answer["step"]
        answer = run.call("done", {"item": "I456", "stepId": step["id"], "attempt": step["attempt"],
                                   "output": canned(step["contract"], run.repo)}, after=61)
        if label == "a status":
            as_status(run, {"item": "I123"})
        else:
            run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
            session = run.world.env.pop("CLAUDE_CODE_SESSION_ID")
            run.call("hand-back", {"item": "I123", "stepId": run.answer["step"]["id"], "attempt": run.answer["step"]["attempt"],
                                   "reason": "the session ended with the step open"})
            run.world.env.pop("DEVSTRIDE_WORKFLOW_CONVERSATION")
            run.world.env["CLAUDE_CODE_SESSION_ID"] = session
        run.write(line("user", "SAID ONCE IT WAS ON AGAIN"))
        while answer["action"] == "run":
            step = answer["step"]
            answer = run.call("done", {"item": "I456", "stepId": step["id"], "attempt": step["attempt"],
                                       "output": canned(step["contract"], run.repo)}, after=61)
        told = [report.get("conversation") for report in desk.tracker.deliveries.get(other, [])]
        check("once %s of another run of the session finds the switch off, nothing more of the session is sent, even once it is on again" % label,
              [e["text"] for e in desk.entries(other)] == ["one"] and told[-1:] == [{"status": "incomplete"}],
              (desk.entries(other), told))
    # the switch turned off during an upload, between two batches: the check before the next batch
    # stops the session and keeps the run here for good, so nothing more goes once it is on again
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "queued first"))
    run.done()
    desk.down = False
    run.write(line("user", "QUEUED SECOND"))
    real_call = desk.call

    def off_after_first(tool, arguments):
        answer = real_call(tool, arguments)
        if tool == RUNNER.CONVERSATION_TOOL and arguments["batch"] == 1:
            run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
        return answer
    desk.call = off_after_first
    run.done(after=61)
    desk.call = real_call
    run.world.env.pop("DEVSTRIDE_WORKFLOW_CONVERSATION")
    run.write(line("user", "SAID ONCE IT WAS ON AGAIN"))
    run.to_end()
    check("the switch turned off between two batches of an upload stops the session there: nothing more goes once it is on again",
          [e["text"] for e in desk.entries(run.run_id)] == ["queued first"] and desk.numbers().count(2) == 0
          and os.path.isfile(marker(run)) and RUNNER.session_stopped(run.folder(), SID)
          and reports(desk, run)[-1:] == [{"status": "incomplete"}], (desk.entries(run.run_id), desk.numbers(), reports(desk, run)))
    # a switch found off in one session and repository never touches another session's conversation
    desk = Desk()
    other = Run(desk, session=SID2, runner="s2")
    other.write(line("user", "other one"))
    other.done()
    other.write(line("user", "other said before the first session's status"))
    run = Run(desk, cache=other.cache, claude=other.claude, clock=other.clock)
    as_status(run, {"item": "I123"})
    other.write(line("user", "other said after it"))
    other.to_end()
    check("a switch found off by a command of one session and repository leaves another session's conversation whole",
          [e["text"] for e in desk.entries(other.run_id)] == ["other one", "other said before the first session's status", "other said after it"]
          and reports(desk, other)[-1:] == [{"status": "complete"}] and not RUNNER.session_stopped(other.folder(), SID2),
          (desk.entries(other.run_id), reports(desk, other)))

    def take_up(run, request):
        """A new session, its switch on, takes the run up (resume): from here on the run is that session's."""
        run.world, run.runner = world_for(run.desk, run.cache, run.claude, session=SID2), "s2"
        run.path = os.path.join(record_folder(run.claude, run.repo), SID2 + ".jsonl")
        run.write(line("user", "said in the new session before it took the run up"))
        run.answer = run.call("resume", dict(request, cwd=run.repo), after=61)
    # a run taken up by a new session after its old session stopped with a batch still queued: that
    # batch is never sent, and what the new session says goes, in order, where the batch would have
    for label, stop_first in (("its old session stopped by another run's command", True), ("its old session stopped once it was taken up", False)):
        desk = Desk()
        run = Run(desk)
        run.write(line("user", "one"))
        run.done()
        desk.down = True
        run.write(line("user", "SAID IN THE OLD SESSION"))
        run.done()
        old = run.world
        if not stop_first:
            take_up(run, {"item": "I123"})
            run.write(line("user", "said in the new session"))
            run.done(after=61)
        desk.down = False
        old.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
        RUNNER.run_command("start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=run.repo, item="I456"),
                                     "session": "s1", "now": "2026-03-04T01:00:00.000Z"}, old)
        if stop_first:
            take_up(run, {"item": "I123"})
            run.write(line("user", "said in the new session"))
            run.done(after=61)
        run.write(line("user", "said in the new session again"))
        run.done(after=61)
        run.to_end()
        check("a run taken up by a new session, %s with a batch queued, sends none of that batch and all the new session says"
              % label, [e["text"] for e in desk.entries(run.run_id)] == ["one", "said in the new session", "said in the new session again"]
              and reports(desk, run)[-1:] == [{"status": "incomplete"}], (desk.entries(run.run_id), desk.numbers(), reports(desk, run)))
    # a run handed back with no session record and taken up by a new session: what its old session
    # said after the run last read it is never read, so the run is told incomplete; with nothing said, complete
    for said in ("SAID FOR THE STEP IN THE OLD SESSION", None):
        desk = Desk()
        run = Run(desk)
        run.write(line("user", "one"))
        run.done()
        if said:
            run.write(line("user", said))
        session = run.world.env.pop("CLAUDE_CODE_SESSION_ID")
        run.call("hand-back", {"item": "I123", "stepId": run.answer["step"]["id"], "attempt": run.answer["step"]["attempt"],
                               "reason": "the session ended with the step open"})
        run.world.env["CLAUDE_CODE_SESSION_ID"] = session
        take_up(run, {"runId": run.run_id})
        run.write(line("user", "said in the new session"))
        run.to_end()
        check("a run taken up by a new session %s" % ("after its old session said more is told incomplete, never complete" if said
                                                      else "with nothing left unread in its old session is complete"),
              [e["text"] for e in desk.entries(run.run_id)] == ["one", "said in the new session"]
              and reports(desk, run)[-1:] == [{"status": "incomplete" if said else "complete"}], (desk.entries(run.run_id), reports(desk, run)))
    # an ended run's queue waits while its own checkout's switch is off, though another checkout of the
    # same repository sends what ended runs left behind; once it is on again, it goes
    desk = Desk()
    main = new_repo()
    git(main, "remote", "add", "origin", "https://example.com/acme/app.git")
    beside = os.path.join(fresh("checkout"), "beside")
    git(main, "worktree", "add", "-q", "-b", "beside", beside)
    run = Run(desk, repo=beside)
    run.write(line("user", "one"))
    run.done()
    desk.down = True
    run.write(line("user", "QUEUED IN THE OTHER CHECKOUT"))
    run.to_end()
    desk.down = False
    config = os.path.join(beside, ".claude", "ds-config.json")
    os.makedirs(os.path.dirname(config))
    with open(config, "w") as out:
        json.dump({"workflows": {"conversation": False}}, out)
    other = Run(desk, session=SID2, runner="s2", cache=run.cache, repo=main, claude=run.claude, clock=run.clock + 120)
    other.done(after=61)
    other.done(after=61)
    held = [e["text"] for e in desk.entries(run.run_id)]
    os.unlink(config)
    other.done(after=61)
    check("an ended run's queue is never sent from another checkout while its own checkout's switch is off, and goes once it is on",
          held == ["one"] and [e["text"] for e in desk.entries(run.run_id)] == ["one", "QUEUED IN THE OTHER CHECKOUT"],
          (held, desk.entries(run.run_id)))
    # a run kept here whose queue could not be removed: no other run ever sends what it held
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "QUEUED BEFORE THE SWITCH"))
    run.done()
    queue = os.path.join(run.folder(), run.run_id + RUNNER.CONVERSATION_SUFFIX)
    real_unlink = os.unlink

    def stuck(path, *args, **kwargs):
        if path == queue:
            raise OSError("a read-only file")
        return real_unlink(path, *args, **kwargs)
    os.unlink = stuck
    try:
        as_status(run, {"item": "I123"})
    finally:
        os.unlink = real_unlink
    desk.down, tried = False, len(desk.sent)
    replaced = run.run_id
    run.answer = run.call("start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=run.repo),
                                    "replace": True}, after=61)
    run.done(after=61)
    check("a run kept on this machine whose queue was left behind, ended by a new start, is never sent by a later run, and its queue goes",
          run.answer["runId"] != replaced and desk.entries(replaced) == [] and not os.path.exists(queue)
          and replaced not in [arguments["runId"] for arguments in desk.sent[tried:]], (desk.entries(replaced), os.path.exists(queue)))
    # a status of a run that had ended stops its session too: what it queued is never sent
    desk = Desk()
    first = Run(desk)
    desk.down = True
    first.write(line("user", "SAID BEFORE THE END"))
    first.to_end()
    seen = as_status(first, {"item": "I123"})["conversation"]
    desk.down = False
    later = Run(desk, cache=first.cache, repo=first.repo, claude=first.claude, clock=first.clock + 120)
    later.done(after=61)
    later.done(after=61)
    check("a status with the switch off of a run that had ended marks no run, yet what it queued is never sent, nor told complete",
          seen["status"] == "local-off" and not os.path.exists(marker(first)) and first.box(first.run_id) is None
          and desk.entries(first.run_id) == [] and {"status": "complete"} not in reports(desk, first),
          (seen, desk.entries(first.run_id), reports(desk, first)))
    # the switch set off after DevStride took part of the conversation: incomplete, not "none sent"
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
    run.write(line("user", "two"))
    run.done()
    check("a conversation kept on this machine alone after DevStride took part of it is told incomplete, and status still says local-off",
          desk.numbers() == [1] and reports(desk, run) == [{"status": "queued"}, {"status": "incomplete"}]
          and run.call("status", {"item": "I123"})["conversation"]["status"] == "local-off", (desk.numbers(), reports(desk, run)))
    # keeping stopped after the run was told more is to come: incomplete, never left arriving
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    desk.keep = False
    run.write(line("user", "two"))
    run.done()
    run.to_end()
    check("a run told its conversation was arriving whose keeping stopped since is told incomplete, and status says not-kept",
          reports(desk, run)[:1] == [{"status": "queued"}] and reports(desk, run)[-1:] == [{"status": "incomplete"}]
          and run.call("status", {"item": "I123"})["conversation"]["status"] == "not-kept", reports(desk, run))
    # keeping stopped after DevStride took part of it, with no report yet: incomplete, never nothing
    desk = Desk()
    real_call = desk.call

    def no_reports(tool, arguments):
        if tool == SC.DELIVERY_TOOL:
            raise SC.Refused("unreachable")
        return real_call(tool, arguments)
    desk.call = no_reports
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    desk.call, desk.keep = real_call, False
    run.write(line("user", "two"))
    run.done(after=61)
    run.to_end()
    check("a run whose keeping stopped after DevStride took part of it, before any report went, is told incomplete",
          desk.numbers() == [1] and reports(desk, run)[-1:] == [{"status": "incomplete"}], (desk.numbers(), reports(desk, run)))
    # keeping stopped, then started again: nothing more of the run is sent, and it applies from the next run
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    desk.keep = False
    run.write(line("user", "SAID WHILE NOT KEPT"))
    run.done()
    desk.keep = True
    run.write(line("user", "SAID ONCE KEPT AGAIN"))
    run.done()
    run.to_end()
    check("a run whose keeping stopped and started again sends nothing more of its conversation, and is told incomplete, never complete",
          [e["text"] for e in desk.entries(run.run_id)] == ["one"] and reports(desk, run)[-1:] == [{"status": "incomplete"}]
          and {"status": "complete"} not in reports(desk, run) and run.call("status", {"item": "I123"})["conversation"]["status"] == "not-kept",
          (desk.entries(run.run_id), reports(desk, run)))
    following = Run(desk, cache=run.cache, repo=run.repo, claude=run.claude, clock=run.clock + 120)
    following.write(line("user", "said in the next run"))
    following.to_end()
    check("... and the next run's conversation is sent", [e["text"] for e in desk.entries(following.run_id)] == ["said in the next run"],
          desk.entries(following.run_id))
    # ... the same when a batch waiting on this machine was dropped as keeping stopped, and nothing more was said
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    desk.down = True
    run.write(line("user", "DROPPED AS KEEPING STOPPED"))
    run.done()
    desk.down, desk.keep = False, False
    run.done(after=61)
    desk.keep = True
    run.done(after=61)
    run.to_end()
    check("a run whose waiting batch was dropped as keeping stopped, kept again later, is told incomplete, never complete",
          [e["text"] for e in desk.entries(run.run_id)] == ["one"] and reports(desk, run)[-1:] == [{"status": "incomplete"}]
          and {"status": "complete"} not in reports(desk, run), (desk.entries(run.run_id), reports(desk, run)))
    # the record out of reach for a command, then back: what was said meanwhile is never read, and the run is not whole
    for label, away in (("gone for one command", "gone"), ("replaced by a shorter one", "shorter")):
        desk = Desk()
        run = Run(desk)
        run.write(line("user", "one"))
        run.done()
        if away == "gone":
            os.rename(run.path, run.path + ".away")
            run.done()
            with open(run.path + ".away", "a") as out:
                out.write(line("user", "SAID WHILE IT WAS AWAY"))
            os.rename(run.path + ".away", run.path)
        else:
            with open(run.path, "w") as out:
                out.write(line("user", "SAID IN THE NEW RECORD"))
        run.done()
        run.to_end()
        check("a run whose record was %s ends incomplete, never complete" % label,
              reports(desk, run)[-1:] == [{"status": "incomplete"}] and {"status": "complete"} not in reports(desk, run)
              and run.call("status", {"item": "I123"})["conversation"]["status"] == "incomplete", (desk.numbers(), reports(desk, run)))
    # ... and what is said in the shorter record from then on is read: its new start is where the run took it over
    desk = Desk()
    run = Run(desk, before=("x" * 3000,))
    run.write(line("user", "one"))
    run.done()
    with open(run.path, "w") as out:
        out.write(line("user", "the new record"))
    run.done()
    run.write(line("user", "SAID IN THE NEW RECORD LATER"))
    run.done()
    texts = [e["text"] for e in desk.entries(run.run_id)]
    check("a run whose record was replaced by a shorter one reads on from its new start, never past what is said there",
          texts == ["one", "SAID IN THE NEW RECORD LATER"], texts)
    # a place given up unread in the same session: the owner file gone, or the record not placed for a command
    for label in ("whose owner file went while it was open", "whose record could not be placed for one command"):
        desk = Desk()
        run = Run(desk)
        run.write(line("user", "one"))
        run.done()
        run.write(line("user", "AN UNREAD PROMPT"))
        if "owner" in label:
            os.unlink(os.path.join(run.folder(), RUNNER.owner_name(SID)))
            run.done()
        else:
            RUNNER.conversation_reader = broken
            try:
                run.done()
            finally:
                RUNNER.conversation_reader = real
        run.to_end()
        check("a run %s ends incomplete, never complete" % label,
              reports(desk, run)[-1:] == [{"status": "incomplete"}] and {"status": "complete"} not in reports(desk, run)
              and "AN UNREAD PROMPT" not in json.dumps(desk.entries(run.run_id)), (desk.numbers(), reports(desk, run)))
    # a finished run's own command with the switch off stops its session: what it queued is never sent
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "SAID BEFORE THE END"))
    run.to_end()
    desk.down = False
    run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
    run.call("next", {"item": "I123"}, after=120)
    held = desk.entries(run.run_id)
    run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "1"
    run.call("next", {"item": "I123"}, after=120)
    check("a finished run's own command with the machine's switch off sends nothing it queued, then or once the switch is on",
          held == [] and desk.entries(run.run_id) == [] and run.box() is None
          and {"status": "complete"} not in reports(desk, run), (held, desk.entries(run.run_id), reports(desk, run)))
    # a run kept here, idle for a week, then resumed: the cleanup leaves its mark while the run is left
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    as_status(run, {"item": "I123"})
    run.write(line("user", "SAID WHILE OFF"))
    week = time.time() - 8 * 24 * 3600
    for name in os.listdir(run.folder()):
        os.utime(os.path.join(run.folder(), name), (week, week))
    run.answer = run.call("resume", {"item": "I123"}, after=61)
    run.write(line("user", "SAID AFTER THE RESUME"))
    run.to_end()
    texts = json.dumps([e["text"] for e in desk.entries(run.run_id)])
    check("a run kept here, idle for a week and then resumed under its own id, keeps its mark through the cleanup and sends nothing more",
          os.path.isfile(marker(run)) and "SAID" not in texts and desk.numbers() == [1] and reports(desk, run)[-1:] == [{"status": "incomplete"}],
          (os.path.exists(marker(run)), texts, desk.numbers(), reports(desk, run)))
    # a start that replaces an open run, and is the first command to find the switch set: the replaced run is kept here too
    desk = Desk()
    run = Run(desk)
    desk.down = True
    run.write(line("user", "QUEUED BEFORE THE SWITCH"))
    run.done()
    replaced, queue, tried = run.run_id, os.path.join(run.folder(), run.run_id + RUNNER.CONVERSATION_SUFFIX), len(desk.sent)
    run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
    run.answer = run.call("start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=run.repo),
                                    "replace": True}, after=61)
    marked = os.path.isfile(os.path.join(run.folder(), replaced + RUNNER.LOCAL_SUFFIX))
    run.world.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "1"
    desk.down, run.run_id = False, run.answer["runId"]
    run.to_end()
    Run(desk, cache=run.cache, repo=run.repo, claude=run.claude, clock=run.clock + 120).done(after=61)
    check("a start that replaces an open run, the first command to find the switch set, keeps the replaced run's conversation here: its queue is never sent",
          marked and desk.entries(replaced) == [] and not os.path.exists(queue)
          and replaced not in [arguments["runId"] for arguments in desk.sent[tried:]], (marked, desk.entries(replaced), os.path.exists(queue)))
    # DevStride's answer that it keeps no conversation, heard by a command with no session record (a launcher's hand-back)
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    desk.keep = False
    run.write(line("user", "SAID AFTER KEEPING STOPPED"))
    session = run.world.env.pop("CLAUDE_CODE_SESSION_ID")
    run.call("hand-back", {"item": "I123", "stepId": run.answer["step"]["id"], "attempt": run.answer["step"]["attempt"],
                           "reason": "the session ended with the step open"})
    run.world.env["CLAUDE_CODE_SESSION_ID"] = session
    stopped = run.state()["conversation"].get("stopped")
    desk.keep = True
    run.answer = run.call("resume", {"item": "I123", "answer": "carry on"}, after=61)
    run.write(line("user", "SAID ONCE KEPT AGAIN"))
    run.to_end()
    check("an answer that the conversation is not kept, heard by a command with no session record, stops the run's conversation for good",
          stopped == "not-kept" and [e["text"] for e in desk.entries(run.run_id)] == ["one"]
          and reports(desk, run)[-1:] == [{"status": "incomplete"}], (stopped, desk.entries(run.run_id), reports(desk, run)))
    # ... and heard while another run sends an ended run's history: that run's waiting conversation goes unsent
    desk = Desk()
    early = Run(desk)
    real_call = desk.call

    def no_history(tool, arguments):
        if tool == SC.RECORD_TOOL:
            raise SC.Refused("unreachable")
        return real_call(tool, arguments)
    desk.call, desk.down = no_history, True
    early.write(line("user", "QUEUED BY A RUN WHOSE HISTORY WAITS"))
    early.to_end()
    desk.call, desk.keep = real_call, False
    later = Run(desk, cache=early.cache, repo=early.repo, claude=early.claude, clock=early.clock + 120)
    desk.down, desk.keep = False, True
    later.done(after=61)
    check("an ended run whose history's answer says its conversation is not kept never sends what it queued, once keeping is back",
          desk.entries(early.run_id) == [] and early.box(early.run_id) is None and desk.tracker.events(early.run_id),
          (desk.entries(early.run_id), early.pending(early.run_id)))
    # one run whose conversation is not kept for good never strands what ended runs left behind
    desk = Desk()
    ended = Run(desk)
    desk.down = True
    ended.write(line("user", "queued by the ended run"))
    ended.to_end()
    desk.keep = False
    stopped = Run(desk, cache=ended.cache, repo=ended.repo, claude=ended.claude, clock=ended.clock + 120)
    desk.down, desk.keep = False, True
    stopped.write(line("user", "SAID IN THE RUN THAT IS NOT KEPT"))
    stopped.done(after=61)
    check("a run whose conversation is not kept for good still sends what ended runs left behind, once DevStride keeps conversations again",
          stopped.state()["conversation"]["stopped"] == "not-kept" and [e["text"] for e in desk.entries(ended.run_id)] == ["queued by the ended run"]
          and ended.box(ended.run_id) is None and desk.entries(stopped.run_id) == [],
          (stopped.state()["conversation"].get("stopped"), desk.entries(ended.run_id), desk.entries(stopped.run_id)))

    # the conversation's delivery status, on this machine and as DevStride is told
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    check("a run whose conversation is going is queued: more is to come",
          reports(desk, run) == [{"status": "queued"}] and run.call("status", {"item": "I123"})["conversation"] == {"status": "queued", "waiting": 0},
          reports(desk, run))
    desk.down = True
    run.write(line("user", "two"))
    run.done(after=61)
    waiting = run.call("status", {"item": "I123"})["conversation"]
    desk.down = False
    run.done(after=61)
    run.to_end()
    check("batches that wait are counted on the machine, and a run that ended with all of it sent is complete",
          waiting == {"status": "queued", "waiting": 1} and run.answer["action"] == "finished" and run.box() is None
          and reports(desk, run) == [{"status": "queued"}, {"status": "complete"}]
          and run.call("status", {"item": "I123"})["conversation"] == {"status": "complete", "waiting": 0}, (waiting, reports(desk, run)))
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    desk.script = [{"runId": run.run_id, "acceptedThrough": 1, "state": "cut"}]
    run.write(line("user", "two"))
    run.done()
    check("a conversation DevStride cut at its size limit is incomplete, on the machine and as DevStride is told",
          run.state()["conversation"]["stopped"] == "cut" and reports(desk, run) == [{"status": "queued"}, {"status": "incomplete"}]
          and run.call("status", {"item": "I123"})["conversation"] == {"status": "incomplete", "waiting": 0}, reports(desk, run))
    desk = Desk()
    first = Run(desk)
    desk.down = True
    first.write(line("user", "said before the end"))
    first.to_end()
    desk.down = False
    later = Run(desk, cache=first.cache, repo=first.repo, claude=first.claude, clock=first.clock + 120)
    later.done(after=61)
    later.done(after=61)
    check("a run that ended with part of its conversation unsent is told complete once a later run has sent the rest",
          first.box(first.run_id) is None and reports(desk, first)[-1:] == [{"status": "complete"}], reports(desk, first))

    # a run whose conversation outgrew this machine's file stays incomplete, whoever sends what it held
    limit = RUNNER.CONVERSATION_OUTBOX_MAX
    desk = Desk()
    big = Run(desk)
    desk.down = True
    try:
        RUNNER.CONVERSATION_OUTBOX_MAX = 600
        big.write(line("user", "small"))
        big.done()
        queued = big.pending()
        big.write("".join(line("user", "a long request " * 20) for _ in range(6)))
        big.done()
    finally:
        RUNNER.CONVERSATION_OUTBOX_MAX = limit
    check("a conversation that outgrew its file on this machine is marked so, and keeps what it holds",
          queued == [1] and big.state()["conversation"]["stopped"] == "outbox-full" and big.pending() == [1],
          (queued, big.pending(), big.state()["conversation"]))
    big.to_end()
    held = big.pending()
    desk.down = False
    after = Run(desk, cache=big.cache, repo=big.repo, claude=big.claude, clock=big.clock + 120)
    after.done(after=61)
    after.done(after=61)
    after.done(after=61)
    check("... a later run sends what it held, and it is told incomplete, never complete",
          held == [1] and [e["text"] for e in desk.entries(big.run_id)] == ["small"] and big.box(big.run_id) is None
          and reports(desk, big)[-1:] == [{"status": "incomplete"}] and {"status": "complete"} not in reports(desk, big),
          (held, desk.entries(big.run_id), reports(desk, big)))

    # the local switch also holds back what ended runs queued before it was set
    desk = Desk()
    queued = Run(desk)
    desk.down = True
    queued.write(line("user", "queued before the switch"))
    queued.to_end()
    desk.down = False
    tried = len(desk.sent)
    quiet = Run(desk, cache=queued.cache, repo=queued.repo, claude=queued.claude, clock=queued.clock + 120,
                extra={"DEVSTRIDE_WORKFLOW_CONVERSATION": "0"})
    quiet.done(after=61)
    quiet.done(after=61)
    check("with the machine's switch off, an ended run's queued conversation of the session is not sent either, and goes",
          len(desk.sent) == tried and desk.held.get(queued.run_id) is None and queued.box(queued.run_id) is None,
          desk.numbers())
    # batches plugin 7.8.0 queued name no session: whose they are cannot be told, so they stay on
    # this machine, even while the run's own session's conversation is still on
    def untag(run, run_id):
        path = os.path.join(run.folder(), run_id + RUNNER.CONVERSATION_SUFFIX)
        with open(path) as handle:
            box = json.load(handle)
        for batch in box["batches"]:
            batch.pop("session", None)
        with open(path, "w") as out:
            json.dump(box, out)
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    desk.down = True
    run.write(line("user", "QUEUED BY AN OLDER RUNNER"))
    run.done()
    untag(run, run.run_id)
    desk.down = False
    run.done(after=3600)
    run.write(line("user", "three"))
    run.done()
    run.to_end()
    check("a batch an older runner queued with no session is never sent, even with its session's conversation on, and the run is told incomplete",
          [e["text"] for e in desk.entries(run.run_id)] == ["one", "three"] and run.box() is None
          and reports(desk, run)[-1:] == [{"status": "incomplete"}], (desk.entries(run.run_id), reports(desk, run)))
    desk = Desk()
    first = Run(desk)
    desk.down = True
    first.write(line("user", "QUEUED BY AN OLDER RUNNER, ITS RUN'S STATE GONE"))
    first.to_end()
    untag(first, first.run_id)
    desk.down = False
    later = Run(desk, cache=first.cache, repo=first.repo, claude=first.claude, clock=first.clock + 120)  # its state takes first's place
    later.done(after=61)
    later.done(after=61)
    check("... nor when a later run sends what an ended run left, its state gone: the run is told incomplete",
          desk.entries(first.run_id) == [] and first.box(first.run_id) is None and reports(desk, first)[-1:] == [{"status": "incomplete"}],
          (desk.entries(first.run_id), reports(desk, first)))
    # a stopped session's batch DevStride stored though its answer was lost: the next session's batch
    # never takes its number, so it is never answered as held and dropped unsent
    desk = Desk()
    run = Run(desk)
    run.write(line("user", "one"))
    run.done()
    real_call = desk.call

    def stored_then_lost(tool, arguments):
        answer = real_call(tool, arguments)
        if tool == RUNNER.CONVERSATION_TOOL and arguments["batch"] == 2:
            raise SC.Refused("the answer was lost on its way back")
        return answer
    desk.call = stored_then_lost
    run.write(line("user", "SAID IN THE OLD SESSION"))
    run.done()
    desk.call = real_call
    old = run.world
    old.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
    RUNNER.run_command("start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=run.repo, item="I456"),
                                 "session": "s1", "now": "2026-03-04T01:00:00.000Z"}, old)
    take_up(run, {"item": "I123"})
    run.write(line("user", "said in the new session"))
    run.done(after=61)
    run.to_end()
    check("a stopped session's batch DevStride took though its answer was lost never lends its number: what the new session says still goes",
          [e["text"] for e in desk.entries(run.run_id)] == ["one", "SAID IN THE OLD SESSION", "said in the new session"]
          and run.box() is None, (desk.entries(run.run_id), desk.numbers()))
    # an ended run's queue is never sent from another checkout while history is off in its own
    desk = Desk()
    main = new_repo()
    git(main, "remote", "add", "origin", "https://example.com/acme/app.git")
    beside = os.path.join(fresh("checkout"), "beside")
    git(main, "worktree", "add", "-q", "-b", "beside", beside)
    run = Run(desk, repo=beside)
    run.write(line("user", "one"))
    run.done()
    desk.down = True
    run.write(line("user", "QUEUED WHERE HISTORY IS NOW OFF"))
    run.to_end()
    desk.down = False
    config = os.path.join(beside, ".claude", "ds-config.json")
    os.makedirs(os.path.dirname(config))
    with open(config, "w") as out:
        json.dump({"workflows": None}, out)
    other = Run(desk, session=SID2, runner="s2", cache=run.cache, repo=main, claude=run.claude, clock=run.clock + 120)
    other.done(after=61)
    other.done(after=61)
    check("an ended run's queue is never sent from another checkout while history is switched off in its own",
          [e["text"] for e in desk.entries(run.run_id)] == ["one"] and run.pending() != [], (desk.entries(run.run_id), run.pending()))
    # a run DevStride hands out: its status is a command of the session too, read in the run's checkout
    desk = Desk()
    repo = with_config({"workflows": {"conversation": False}})
    world = world_for(desk, fresh("cache"), fresh("claude"))
    folder = RUNNER.state_dir(world, create=True)
    path = os.path.join(folder, ".engine.s1.I123.json")
    with open(os.open(path, os.O_WRONLY | os.O_CREAT, 0o600), "w") as out:
        json.dump({"engine": "devstride", "runId": "run-handed-out", "workflowId": "build", "item": "I123", "sessionId": "s1",
                   "cwd": repo, "hold": None, "pending": None, "startedAt": AT}, out)
    answer = RUNNER.run_command("status", {"item": "I123", "session": "s1"}, world)
    check("a named status of a run DevStride hands out, with the switch off in that run's checkout, stops the session",
          answer.get("engine") == "devstride" and RUNNER.session_stopped(folder, SID), answer)
    # ... and so are its start and its resume, which return what DevStride answers
    class HandsOut:
        class Refused(Exception):
            pass

        class Absent(Exception):
            pass

        class Unavailable(Exception):
            pass

        @staticmethod
        def call_tool(tool, arguments, key, timeout=None, attempts=None):
            return {"outcome": "ok", "engine": "devstride", "runId": "run-handed-out",
                    "action": {"action": "run", "step": {"id": "s", "contract": "c"}}}
    for command in ("start", "resume"):
        world = world_for(Desk(), fresh("cache"), fresh("claude"))
        world.key = lambda cwd: (HandsOut, {"DEVSTRIDE_ORG_ID": "org"})
        folder = RUNNER.state_dir(world, create=True)
        if command == "resume":
            with open(os.open(os.path.join(folder, ".engine.s1.I123.json"), os.O_WRONLY | os.O_CREAT, 0o600), "w") as out:
                json.dump({"engine": "devstride", "runId": "run-handed-out", "workflowId": "build", "item": "I123",
                           "sessionId": "s1", "cwd": repo, "hold": None, "pending": None, "startedAt": AT}, out)
            request = {"item": "I123", "session": "s1", "cwd": repo}
        else:
            request = {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=repo, item="I123"), "session": "s1"}
        answer = RUNNER.run_command(command, request, world)
        check("a %s of a run DevStride hands out, with the switch off in that run's checkout, stops the session" % command,
              answer.get("engine") == "devstride" and RUNNER.session_stopped(folder, SID), answer)
    # a stop seen again after a week is kept a week from then
    world = world_for(Desk(), fresh("cache"), fresh("claude"), extra={"DEVSTRIDE_WORKFLOW_CONVERSATION": "0"})
    folder = RUNNER.state_dir(world, create=True)
    RUNNER.see_switch(world, folder, None, folder)
    stop = os.path.join(folder, RUNNER.stop_name(SID))
    then = time.time() - 8 * 24 * 3600
    os.utime(stop, (then, then))
    RUNNER.see_switch(world, folder, None, folder)
    RUNNER.prune(folder, world)
    check("a session's stop seen again a week later is kept a week from then, never pruned by its first time", os.path.exists(stop))
    desk = Desk()
    run = Run(desk, session=None)
    run.write(line("user", "x"))
    run.done()
    check("an agent with no Claude Code session sends nothing", desk.sent == [] and "conversation" not in run.state())
    desk = Desk()
    run = Run(desk, folder=fresh("elsewhere"))
    run.write(line("user", "x"))
    run.done()
    check("a session whose record cannot be found sends nothing", desk.sent == [] and run.box() is None)


def section_static():
    import ast
    source = open(os.path.join(ROOT, "skills/run-workflow/scripts/run_conversation.py"), encoding="utf-8").read()
    tree = ast.parse(source, feature_version=(3, 8))
    imported = sorted(set(a.name.split(".")[0] for n in ast.walk(tree) if isinstance(n, ast.Import) for a in n.names)
                      | set((n.module or "").split(".")[0] for n in ast.walk(tree) if isinstance(n, ast.ImportFrom)))
    check("the reader is valid Python 3.8, imports the standard library only and nothing of the network",
          imported == ["json", "os", "re", "stat"] and "open(" not in source.replace("os.open(", "").replace("open_record(", ""), imported)


section_reader()
section_runs()
section_static()
print("ran %d" % counter[0])
sys.exit(1 if failed[0] else 0)
PY

out="$(python3 -B "$WORK/cases.py" "$ROOT" "$WORK" 2>&1)"; rc=$?
printf '%s\n' "$out" | grep -v '^ran [0-9]*$' | sed 's/^/  /'
n="$(printf '%s\n' "$out" | sed -n 's/^ran \([0-9]*\)$/\1/p')"
if [ $rc -ne 0 ] || [ -z "$n" ]; then bad "conversation: a case failed or the cases did not finish (exit $rc)"
elif [ "$n" -lt 35 ]; then bad "conversation: only $n cases ran, expected at least 35"
else ok "(conversation: all $n cases passed)"; fi

# The contract check itself, on a copy of the plugin whose runner is broken on purpose: a batch an
# ended run left behind that goes unsent is a violation, never a replay; and a starting state that
# cannot be set up fails the check at once, never leaves its workers waiting.
cp -R "$ROOT" "$WORK/broken"
BROKEN="$WORK/broken/skills/run-workflow/scripts/workflow.py"
python3 - "$BROKEN" <<'PY'
import sys
text = open(sys.argv[1]).read()
old = "    word, through, calls = deliver_conversation(world, folder, state, box, deadline, left[0])\n"
assert text.count(old) == 1, "the runner's send of what ended runs left behind moved: update this test"
open(sys.argv[1], "w").write(text.replace(old, '    word, through, calls = "local", 0, 0  # broken: never sent\n'))
PY
out="$(python3 -B "$WORK/broken/scripts/tests/workflow-conversation-invariant.py" --sequence "W D E U" 2>&1)"
if printf '%s\n' "$out" | grep -q 'VIOLATION I6: ended run A1 queued batches'; then
  ok "the contract check counts a queued batch that went unsent as a violation, not as sent"
else bad "the contract check let a queued batch go unsent: $out"; fi
python3 - "$BROKEN" <<'PY'
import sys
text = open(sys.argv[1]).read()
old = '    return "complete" if whole else "incomplete"\n'
assert text.count(old) == 1, "the runner's last word on a run's conversation moved: update this test"
open(sys.argv[1], "w").write(text.replace(old, '    return "incomplete"  # broken: never complete\n'))
PY
out="$(python3 -B "$WORK/broken/scripts/tests/workflow-conversation-invariant.py" --sequence "E" 2>&1)"
if printf '%s\n' "$out" | grep -q 'VIOLATION I6: ended run A1, never stopped, with all it held and queued accepted, was told incomplete'; then
  ok "the contract check counts a whole run told incomplete as a violation"
else bad "the contract check let a whole run be told incomplete: $out"; fi
sed -i.bak 's/^CONVERSATION_SEND_MAX = 4 /CONVERSATION_SEND_MAX = 0 /' "$BROKEN"
out="$(python3 - "$WORK/broken/scripts/tests/workflow-conversation-invariant.py" <<'PY'
import subprocess, sys
try:
    done = subprocess.run([sys.executable, "-B", sys.argv[1], "--quick", "--jobs", "2"], capture_output=True, text=True, timeout=120)
    print("exit %d: %s" % (done.returncode, done.stdout.strip()))
except subprocess.TimeoutExpired:
    print("still running after two minutes")
PY
)"
if printf '%s\n' "$out" | grep -q '^exit 1: conversation invariant: the starting state could not be set up'; then
  ok "the contract check fails at once when its starting run cannot send its first batch"
else bad "the contract check did not fail at once on a starting state it cannot set up: $out"; fi
# A run that held its record throughout and never saw the switch off: a prompt skipped before it was
# queued is a violation, even when the run is then told incomplete.
cp -R "$ROOT" "$WORK/skipped"
python3 - "$WORK/skipped/skills/run-workflow/scripts/workflow.py" <<'PY'
import sys
text = open(sys.argv[1]).read()
old = "            found += [conversation_entry(raw) for raw in reader.entries(lines)]\n"
assert text.count(old) == 1, "the runner's read of a session's record moved: update this test"
open(sys.argv[1], "w").write(text.replace(old, (
    "            if talk.get(\"batch\") == 2:  # broken: what is said after the first upload is skipped, the run told incomplete\n"
    "                talk[\"gap\"] = True\n"
    "            else:\n    " + old)))
PY
out="$(python3 -B "$WORK/skipped/scripts/tests/workflow-conversation-invariant.py" --sequence "W E" 2>&1)"
if printf '%s\n' "$out" | grep -q "VIOLATION I6: ended run A1 held its session's record throughout and never saw the switch off, yet its \['MK2-on'\] never reached DevStride" \
    && printf '%s\n' "$out" | grep -q 'A1:queued/incomplete'; then
  ok "the contract check counts a prompt skipped before it was queued as a violation, though the run was told incomplete"
else bad "the contract check let a run that held its record throughout skip a prompt: $out"; fi

# The privacy contract over every short sequence of the switch, status, the run's and another run's
# commands, its end, a replacing start, DevStride's answers, the cache cleanup, a hand-back, a run of
# another session, the switch turned off during an upload and the switch as the repository's config
# (workflow-conversation-invariant.py; run it without --quick for the longer sequences).
out="$(python3 -B "$ROOT/scripts/tests/workflow-conversation-invariant.py" --quick --jobs 4 2>&1)"; rc=$?
printf '%s\n' "$out" | sed 's/^/  /'
if [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q '^conversation invariant: 0 violating sequences'; then
  ok "(conversation invariant: no sequence breaks the contract)"
else bad "conversation invariant: a sequence breaks the contract, or the check did not finish (exit $rc)"; fi
exit $FAIL
