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
import copy, importlib.util, json, os, re, subprocess, sys

ROOT, WORK = sys.argv[1], sys.argv[2]
FIX = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))
counter, failed, made = [0], [0], [0]
SID = "0f1e2d3c-aaaa-bbbb-cccc-0123456789ab"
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
                 folder=None, extra=None, clock=0):
        self.desk, self.cache, self.repo = desk, cache or fresh("cache"), repo or new_repo()
        self.claude = claude or fresh("claude")
        self.path = os.path.join(folder or record_folder(self.claude, self.repo), "%s.jsonl" % SID)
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
        answer = RUNNER.run_command(command, dict(request, session="s1", now="2026-03-04T%02d:%02d:%02d.000Z" % (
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
        with open(os.path.join(self.folder(), "s1.I123.json")) as handle:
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
              and run.state()["conversation"]["offset"] == os.path.getsize(run.path), run.state().get("conversation"))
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
exit $FAIL
