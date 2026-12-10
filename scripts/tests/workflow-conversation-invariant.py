#!/usr/bin/env python3
"""The run conversation's privacy contract, checked over every short sequence of events.

workflow.py keeps a run's conversation (what its agent was asked, said and ran) on this machine and
sends it to DevStride only as the contract below allows. This script drives the runner in this
process, against a stand-in DevStride that records every batch it is sent, a throwaway cache
folder, session records it writes itself and a clock it sets, through EVERY sequence of the
operations below up to a length. After each sequence it settles the machine the same way (switch
on, DevStride up and keeping conversations, a few more commands of the run, of another run and of
the run in the other session) and checks the contract against every batch the stand-in received
and accepted and every delivery report it was told. Every sequence starts from a run that has
already sent one batch.

The contract (I1 to I5 privacy and scope, I6 liveness). A command belongs to the Claude Code
sessions of its run's record and of the session it runs in:
  I1  nothing is sent while the conversation switch of the command sending it is off;
  I2  once any command of a session saw the switch off, nothing more of that session's record is
      ever sent, by any run, for a week at least, and nothing more of that command's open run, ever;
  I3  a switch seen off in one session never touches another session's conversation: all of it is
      sent, and it is never told incomplete or kept here;
  I4  once DevStride answered that it keeps no conversation for a run, nothing more of it is sent;
  I5  no delivery report of a run says complete when part of its conversation was kept on this
      machine, or, by the time it was told, skipped, dropped or not yet accepted (a marker or any
      batch it queued);
  I6  an ended run never seen kept here, of a session never stopped, whose organization keeps
      conversations, has every batch it queued accepted by DevStride once the switch is on and
      DevStride can be reached; one of the primary session that held its record from the first
      time it took it until it ended, whose history DevStride answered before it ended, and lived
      through no week, has every prompt it wrote accepted, whatever it was told; and one that ended by its own last step and lived through no week, with
      every prompt it held accepted, is then never left told incomplete or local-off.
The switch is either form the contract names: the variable in the command's environment, or
`workflows.conversation: false` in the run's repository config (the suite `config`).
Out of scope, as the contract says: a cache folder that cannot be written; a machine offline for
more than a week (so I3, I5 and I6 are not asked once a week passed with DevStride down, D then T);
a session's stop past a week (so I2 does not ask of the session's record what is sent after a week
passed since its stop, T; the run seen off stays local for good); a run idle for more than a week,
which the cache cleanup forgets whatever the switch (so I3 is not asked of a run that lived through
a week passing, T); a run that DevStride never answered for before it ended (an outage spanning
its whole life, D then R then E): its record is never read, so I6 does not ask that every
prompt it wrote was accepted, only that nothing it queued was left unsent.

The operations:
  W    the session's record gains one prompt with a unique marker
  OFF  ON   the conversation switch: DEVSTRIDE_WORKFLOW_CONVERSATION in the session's commands, or,
       in the suite `config`, the run's repository config (the other session's repository keeps it on)
  S    status of the run          SA  status of all the session's runs
  N    the run's next command (done; resume when it waits on a person; next once it has ended)
  E    the run is driven to its end (its final done)
  R    a start with replace for the same session and item: a new run
  H    a hand-back of the run's step with no session record (CLAUDE_CODE_SESSION_ID unset)
  K0 K1  DevStride's answers say it keeps no conversations / keeps them
  D  U   DevStride down / up
  T    a week and a day pass (every file of the cache ages), then a command that prunes (resume)
  B    a command of a second run of the same session and repository, for another item: its start,
       then its done (each sends what ended runs left behind)
  X    a command of a run in another session and another repository, whose switch stays on (its
       start, then its done), then its own session's record gains a marker
  M    the session's record gains a marker and a batch's worth more, then the run's next command,
       during which the stand-in DevStride turns the switch off just after it accepts a batch with
       another waiting behind it: between two batches of one upload

Reductions (each counted in the log, never silent): a toggle that changes nothing; a toggle flipped
back with no command between that could see it (any command for K and D, one of the switch's own
session for it); K and D placed before any W, ON or OFF next to them, and K before D (they commute);
a second W in a row; a status while the switch is on (it writes nothing); a command the runner
refuses, E on an ended run and SA while the second run is not open where S is also enumerated (each
the same as a sequence enumerated).

Run:  python3 scripts/tests/workflow-conversation-invariant.py [--quick] [--jobs N] [--suite NAME]
      [--depth N] [--json FILE] [--show N]
      python3 scripts/tests/workflow-conversation-invariant.py --sequence "B OFF W S ON B" [--suite config]
The full run takes about three minutes on eight processes; --quick, which the plugin's tests run,
under a minute. Exit 0 when no sequence breaks the contract, 1 when one does.
"""
import argparse
import collections
import importlib.util
import json
import multiprocessing
import os
import pickle
import re
import shutil
import subprocess
import sys
import tempfile
import time
import traceback
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SID = "0f1e2d3c-aaaa-bbbb-cccc-0123456789ab"
SID2 = "9a8b7c6d-dddd-eeee-ffff-0123456789ab"  # the other session (X)
AT = "2026-03-04T00:00:05.000Z"
BASE = datetime(2026, 3, 4, tzinfo=timezone.utc).timestamp()
LATER = 8 * 24 * 3600  # T: a week and a day
ITEMS = {"A": "I123", "B": "I456", "X": "I789"}
REMOTE, REMOTE2 = "https://example.com/acme/app.git", "https://example.com/acme/other.git"
MARKER = re.compile(r"MK[0-9]+-(?:on|off|x)")
OPS = ("W", "OFF", "ON", "S", "SA", "N", "E", "R", "H", "K0", "K1", "D", "U", "T", "B", "X", "M")
ENVIRONMENT = ("W", "OFF", "ON")
COMMUTING = ("K0", "K1", "D", "U")

# Each suite enumerates every sequence over its alphabet up to its length. --quick runs only the
# suites with a quick length, to that length (the plugin's tests run it): core reaches the length a
# second run's leak needs (B OFF S W ON B), finished the length an ended run's own send of a waiting
# queue needs (D W E U OFF N), scope and upload the other session and the switch turned off between
# two batches, and all's every short sequence holds each other suite's.
SUITES = collections.OrderedDict([
    ("core", {"ops": ("W", "OFF", "ON", "S", "N", "B"), "depth": 7, "quick": 6,
              "why": "the switch seen off by status, by the run's own command and by another run's command"}),
    ("switch", {"ops": ("W", "OFF", "ON", "S", "SA", "N", "B"), "depth": 5, "quick": None,
                "why": "the same with a status of all the session's runs"}),
    ("end", {"ops": ("W", "OFF", "ON", "S", "E", "B", "D", "U"), "depth": 6, "quick": None,
             "why": "a run ending with its queue waiting, the replay of ended runs, DevStride down"}),
    ("finished", {"ops": ("W", "OFF", "ON", "E", "N", "D", "U"), "depth": 6, "quick": 6,
                  "why": "an ended run's own later command (next) while its queue waits: the switch, DevStride down"}),
    ("replace", {"ops": ("W", "OFF", "ON", "S", "N", "R", "B"), "depth": 5, "quick": None,
                 "why": "a start that replaces the run, before or after the switch was seen off"}),
    ("keep", {"ops": ("W", "K0", "K1", "N", "H", "B", "D", "U"), "depth": 5, "quick": None,
              "why": "DevStride keeping no conversations, heard with and without a session record"}),
    ("prune", {"ops": ("W", "OFF", "ON", "S", "N", "T", "E", "B"), "depth": 5, "quick": None,
               "why": "a week idle, the cache cleanup, then a resume or another run's command"}),
    ("handback", {"ops": ("W", "OFF", "ON", "H", "N", "B"), "depth": 6, "quick": None,
                  "why": "a hand-back with no session record as the command that sees the switch off"}),
    ("scope", {"ops": ("W", "OFF", "ON", "S", "N", "B", "X"), "depth": 5, "quick": 4,
               "why": "a run of another session and repository, whose switch stays on, beside the switch seen off"}),
    ("upload", {"ops": ("W", "OFF", "ON", "M", "N", "B", "E"), "depth": 5, "quick": 4,
                "why": "the switch turned off during an upload, between two batches, then on again"}),
    ("config", {"ops": ("W", "OFF", "ON", "S", "SA", "N", "E", "H", "B", "M", "X"), "depth": 4, "quick": 3, "form": "config",
                "why": "the switch as the run's repository config: read per checkout, by every command and every batch"}),
    ("all", {"ops": OPS, "depth": 4, "quick": 3, "why": "every operation with every other, in short sequences"}),
])


class Skip(Exception):
    """This operation, here, gives a sequence already enumerated (or one out of scope): its reason."""


# --- the runner, loaded once per process -----------------------------------------------------------

def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def isolate(work):
    """No case may find this machine's DevStride key or reach DevStride."""
    home = os.path.join(work, "home")
    os.makedirs(home, exist_ok=True)
    os.environ.update(HOME=home, XDG_CONFIG_HOME=os.path.join(home, ".config"), DEVSTRIDE_PLUGIN_TEST_URL="http://127.0.0.1:9",
                      PYTHONDONTWRITEBYTECODE="1")
    for name in ("CLAUDE_CONFIG_DIR", "DEVSTRIDE_API_KEY", "DEVSTRIDE_API_SECRET", "DEVSTRIDE_ORG_ID", "DEVSTRIDE_ORG_SLUG",
                 "DEVSTRIDE_BASE_URL", "CLAUDE_CODE_SESSION_ID", "CODEX_THREAD_ID", "XDG_CACHE_HOME", "GIT_DIR", "GIT_WORK_TREE",
                 "DEVSTRIDE_WORKFLOWS", "DEVSTRIDE_WORKFLOW_CONVERSATION"):
        os.environ.pop(name, None)


def git(repo, *args, **kw):
    done = subprocess.run(["git", "-C", repo, "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false",
                           "-c", "core.hooksPath=/dev/null"] + list(args), capture_output=True, input=kw.get("stdin"))
    if done.returncode != 0:
        raise RuntimeError("git %s: %s" % (" ".join(args), done.stderr.decode()))
    return done.stdout


def new_repo(path, remote):
    """A small repository the runs work in. Nothing writes to it, so every git answer is kept."""
    os.makedirs(path)
    git(path, "init", "-q")
    git(path, "checkout", "-q", "-b", "main")
    with open(os.path.join(path, "readme.txt"), "w") as out:
        out.write("one\n")
    git(path, "add", "-A")
    git(path, "commit", "-q", "-m", "first")
    git(path, "symbolic-ref", "refs/remotes/origin/main", "refs/heads/main")
    git(path, "remote", "add", "origin", remote)  # a repository: ended runs of it are sent by any run of it
    git(path, "checkout", "-q", "-b", "feature")
    with open(os.path.join(path, "export.txt"), "w") as out:
        out.write("export\n")
    git(path, "add", "-A")
    git(path, "commit", "-q", "-m", "add the export")
    with open(os.path.join(path, ".git", "info", "exclude"), "a") as out:
        out.write(".claude/\n")  # the config switch (suite config) never changes a git answer
    return path


DIFF = ["diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative", "--src-prefix=a/", "--dst-prefix=b/",
        "--ignore-submodules=none", "--unified=3", "--no-renames", "--diff-algorithm=myers", "--inter-hunk-context=0"]


class Lab:
    """One process's runner, stand-in pieces and repository. The runner is sped up only where its
    answer cannot change: the step catalog is read once, a definition's hash is worked out once,
    and git and the repository's name are asked once per question, since nothing writes to the
    repository."""

    def __init__(self, work):
        self.work = work
        isolate(work)
        self.SC = load_module(os.path.join(HERE, "run_scenarios.py"), "run_scenarios_for_invariant")
        self.R = self.SC.load_runner(ROOT, "workflow_for_invariant")
        R = self.R
        contracts = R.load_catalog()
        R.load_catalog = lambda: contracts
        known, real_repository = {}, R.REPORT.read_repository

        def read_repository(folder="."):
            key = os.path.realpath(folder)
            if key not in known:
                known[key] = real_repository(folder)
            return known[key]
        R.REPORT.read_repository = read_repository
        hashed, real_hash = {}, R.REPORT.definition_hash

        def definition_hash(definition):
            key = json.dumps(definition, sort_keys=True)
            if key not in hashed:
                hashed[key] = real_hash(definition)
            return hashed[key]
        R.REPORT.definition_hash = definition_hash
        asked = {}

        def kept_git(cwd, *args, **options):
            key = (cwd, args, options.get("stdin"))
            if key not in asked:
                try:
                    asked[key] = (True, R.run_git(cwd, *args, **options))
                except R.GitFailed as error:
                    asked[key] = (False, error)
            good, value = asked[key]
            if good:
                return value
            raise value
        self.git = kept_git
        with open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8") as handle:
            self.fixtures = json.load(handle)
        self.catalog = R.catalog_hash()
        self.repo = new_repo(os.path.join(work, "repo"), REMOTE)
        self.repo2 = new_repo(os.path.join(work, "repo2"), REMOTE2)  # the other session's (X)
        diff = git(self.repo, *(DIFF + ["main...HEAD", "--"]))
        patch = git(self.repo, "patch-id", "--verbatim", stdin=diff).decode().split()
        facts = {"head": git(self.repo, "rev-parse", "HEAD").decode().strip(),
                 "tree": git(self.repo, "rev-parse", "HEAD^{tree}").decode().strip(), "patchId": patch[0] if patch else ""}
        self.outputs = {}
        for contract, text in self.fixtures["outputs"].items():
            for key, value in facts.items():
                text = text.replace("{%s}" % key, value)
            self.outputs[contract] = text


# --- the stand-in DevStride -----------------------------------------------------------------------

class Desk:
    """The run's history through the scenarios' tracker, whose answers say whether conversations are
    kept as this desk is set, and the conversation tool, which answers NOT_KEPT while they are not.
    Every conversation call is recorded, sent or not, with the switch as it stood for the command
    sending it. During M, the first batch it accepts with another waiting behind it turns the switch
    off."""

    def __init__(self, lab, machine):
        self.lab, self.m = lab, machine
        # A schema any event fits: the scenario tests hold every event to its own; here only their order counts.
        self.tracker = lab.SC.Tracker({"description": "any event"}, catalogs=[lab.catalog])
        self.keep, self.down, self.held = True, False, {}

    def state(self):
        t = self.tracker
        return pickle.dumps({"keep": self.keep, "down": self.down, "held": self.held, "runs": t.runs, "deliveries": t.deliveries,
                             "tdown": t.down, "catalogs": t.catalogs, "answers": t.answers}, pickle.HIGHEST_PROTOCOL)

    def restore(self, kept):
        kept = pickle.loads(kept)
        t = self.tracker
        self.keep, self.down, self.held = kept["keep"], kept["down"], kept["held"]
        t.runs, t.deliveries, t.down, t.catalogs, t.answers = kept["runs"], kept["deliveries"], kept["tdown"], kept["catalogs"], kept["answers"]
        t.calls, t.refusals = [], []

    def call(self, tool, arguments):
        R, SC, s = self.lab.R, self.lab.SC, self.m.s
        if tool == R.CONVERSATION_TOOL:
            s["counter"] += 1
            run = arguments.get("runId")
            texts = [entry.get("text", "") for entry in arguments.get("entries") or [] if isinstance(entry, dict)]
            s["uploads"].append({"seq": s["counter"], "run": run, "batch": arguments.get("batch"), "op": s["at_op"],
                                 "markers": [m for text in texts for m in MARKER.findall(text)], "off": s["cmd_off"],
                                 "down": self.down, "keep": self.keep, "taken": False})
            if self.down:
                raise SC.Refused("unreachable")
            if self.keep is False:
                self.m.not_kept(run)
                return {"outcome": "NOT_KEPT"}
            if not self.tracker.events(run):
                return {"outcome": "RUN_UNKNOWN"}
            held = self.held.setdefault(run, [])
            if arguments["batch"] <= len(held):
                return {"runId": run, "acceptedThrough": len(held), "state": "kept"}
            if arguments["batch"] != len(held) + 1:
                return {"outcome": "OUT_OF_ORDER", "expectedBatch": len(held) + 1}
            held.append(arguments["entries"])
            s["uploads"][-1]["taken"] = True
            if s["arm"] and self.m.waits_after(run, arguments["batch"]):
                self.m.turn_off_now()
            return {"runId": run, "acceptedThrough": len(held), "state": "kept"}
        try:
            answer = self.tracker.call(tool, arguments)
        finally:
            self.tracker.calls = []
        if tool == SC.RECORD_TOOL and isinstance(answer, dict) and "acceptedThrough" in answer:
            answer = dict(answer, keepConversation=self.keep)
            s["answered"].setdefault(arguments["runId"], s["counter"])  # DevStride said whether it keeps the run's conversation
            if self.keep is False:
                self.m.not_kept(arguments["runId"])
            run = self.tracker.runs.get(arguments["runId"])
            if run is not None:  # only the numbering is read again: the events and definition are not kept
                run["events"] = [{"clientSequence": e["clientSequence"], "type": e["type"]} for e in run["events"]]
                run["definition"] = None
        if tool == SC.DELIVERY_TOOL and isinstance(answer, dict) and isinstance(answer.get("delivery"), dict):
            conversation = answer["delivery"].get("conversation")
            if isinstance(conversation, dict):
                s["counter"] += 1
                s["reports"].setdefault(arguments["runId"], []).append({"seq": s["counter"], "status": conversation.get("status"),
                                                                        "op": s["at_op"]})
        return answer


# --- one machine, driven op by op -----------------------------------------------------------------

def fresh_state():
    return {"counter": 0, "clock": 0, "off": False, "cmd_off": False, "arm": False, "fired": None, "last_seen": None,
            "quiet": [], "markers": [], "uploads": [], "reports": {}, "observed": {}, "stopped": {}, "nk": {}, "ended": [],
            "runs": {}, "names": {}, "sessions": {}, "born": {}, "queued": {}, "weeks": [], "offline": False, "at_op": "setup",
            "ops": [], "replaced": [], "holds": [], "ended_at": {}, "answered": {}}


class Machine:
    def __init__(self, lab, work):
        self.lab, self.R = lab, lab.R
        self.work = work
        self.live = os.path.join(work, "live")
        self.cache, self.claude = os.path.join(self.live, "cache"), os.path.join(self.live, "claude")
        self.env = {"XDG_CACHE_HOME": self.cache, "CLAUDE_CONFIG_DIR": self.claude, "CLAUDE_CODE_SESSION_ID": SID}
        self.desk = Desk(lab, self)
        desk = self.desk

        class DeskWorld(lab.R.World):
            def send(self, tool, arguments, cwd=None, seconds=5):
                return desk.call(tool, json.loads(json.dumps(arguments)))

            def machine(self):
                return "test-machine"

            def organization(self, cwd):
                return None
        self.world = DeskWorld(env=self.env, git=lab.git, uid=os.getuid())
        self.s = fresh_state()
        self.saved = {}
        self.form = "env"  # the switch's form: the environment variable, or the run's repository config
        written, machine = lab.R.write_file, self

        def write_file(folder, name, data):
            """Every batch a conversation outbox ever held, by run, and when it was first held: each
            must reach DevStride (I6), and before the run is told complete (I5)."""
            written(folder, name, data)
            if name.endswith(machine.R.CONVERSATION_SUFFIX) and not name.startswith("."):
                box = json.loads(bytes(data).decode("utf-8"))
                held = machine.s["queued"].setdefault(box["runId"], {})
                for batch in box["batches"]:
                    held.setdefault(batch["batch"], machine.s["counter"])
        lab.R.write_file = write_file

    # files and the records
    def folder(self):
        return os.path.join(self.cache, "devstride-plugin", "workflows")

    def who(self, key):
        """The session, runner session and repository of a run: X's are the other session's."""
        return (SID2, "s2", self.lab.repo2) if key == "X" else (SID, "s1", self.lab.repo)

    def say(self, texts, session=SID):
        repo = self.lab.repo2 if session == SID2 else self.lab.repo
        path = os.path.join(self.claude, "projects", re.sub(r"[/.]", "-", os.path.realpath(repo)), "%s.jsonl" % session)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "a", encoding="utf-8") as out:
            for text in texts:
                entry = {"type": "user", "timestamp": AT, "sessionId": session, "message": {"role": "user", "content": text}}
                out.write(json.dumps(entry) + "\n")

    def mark(self, tag, session=SID, more=()):
        """The session's record gains a prompt with a unique marker (then `more`), owned by the open run that holds it."""
        s = self.s
        text = "MK%d-%s" % (len(s["markers"]) + 1, tag)
        self.say([text] + list(more), session)
        owner = self.owner(session)
        s["markers"].append({"text": text, "tag": tag, "session": session,
                             "owner": owner if owner is not None and owner not in s["ended"] else None})

    def owner(self, session):
        try:
            with open(os.path.join(self.folder(), self.R.owner_name(session)), encoding="utf-8") as handle:
                return json.load(handle).get("runId")
        except (OSError, ValueError):
            return None

    def waits_after(self, run_id, batch):
        """True when the run's conversation outbox holds a batch past this one."""
        try:
            with open(os.path.join(self.folder(), run_id + self.R.CONVERSATION_SUFFIX), encoding="utf-8") as handle:
                return any(held["batch"] > batch for held in json.load(handle)["batches"])
        except (OSError, ValueError, KeyError, TypeError):
            return False

    def turn_off_now(self):
        """M: the switch turned off while the command sends, just after a batch was accepted."""
        s = self.s
        s["arm"] = False
        s["counter"] += 1
        s["fired"] = s["counter"]
        self.set_switch(True)
        s["cmd_off"] = True

    def name(self, run_id):
        return self.s["names"].get(run_id, (run_id or "?")[:6])

    # snapshots: the files (with their times and modes), the desk and the bookkeeping, at one depth
    def snapshot(self, level):
        files = {}
        for top, dirs, names in os.walk(self.live):
            for name in dirs:
                files[os.path.relpath(os.path.join(top, name), self.live)] = None
            for name in names:
                path = os.path.join(top, name)
                info = os.lstat(path)
                with open(path, "rb") as handle:
                    files[os.path.relpath(path, self.live)] = (handle.read(), info.st_mtime_ns, info.st_mode & 0o7777)
        self.saved[level] = (files, pickle.dumps(self.s, pickle.HIGHEST_PROTOCOL), self.desk.state(), dict(self.env))

    def restore(self, level):
        files, state, desk, env = self.saved[level]
        for top, dirs, names in os.walk(self.live, topdown=False):
            for name in names:
                path = os.path.join(top, name)
                if files.get(os.path.relpath(path, self.live)) is None:
                    os.unlink(path)
            for name in dirs:
                path = os.path.join(top, name)
                if os.path.relpath(path, self.live) not in files:
                    shutil.rmtree(path)
        for rel in sorted(files):  # a folder sorts before what it holds
            path, entry = os.path.join(self.live, rel), files[rel]
            if entry is None:
                if not os.path.isdir(path):
                    os.makedirs(path)
                continue
            data, mtime, mode = entry
            try:
                info = os.lstat(path)
                with open(path, "rb") as handle:
                    same = info.st_mtime_ns == mtime and info.st_mode & 0o7777 == mode and handle.read() == data
            except OSError:
                same = False
            if not same:
                with open(path, "wb") as out:
                    out.write(data)
                os.chmod(path, mode)
                os.utime(path, ns=(mtime, mtime))
        self.s = pickle.loads(state)
        self.desk.restore(desk)
        self.env.clear()
        self.env.update(env)
        self.set_switch(self.s["off"])  # the repository config is outside the snapshot

    # the bookkeeping the checks read
    def not_kept(self, run_id):
        self.s["counter"] += 1
        self.s["nk"].setdefault(run_id, self.s["counter"])

    def is_open(self, key):
        run = self.s["runs"].get(key)
        return run is not None and run["id"] not in self.s["ended"]

    def command(self, key, command, request, targets, session=True):
        """One runner command of the session of run `key` (without its session id when `session` is
        false). `targets`: the open runs it is a command of. When the switch is off for it, as it
        begins or turned off by the stand-in while it sends (M), a command that is not refused saw it
        off: for its session and for these runs. The other session's switch stays on."""
        s = self.s
        s["counter"] += 1
        start = s["counter"]
        s["clock"] += 61  # past the minute a failed send waits: every command may send
        sid, runner, _ = self.who(key)
        request = dict(request, session=runner, now=self.R.stamp(BASE + s["clock"]))
        self.env.pop("CLAUDE_CODE_SESSION_ID", None)
        if session:
            self.env["CLAUDE_CODE_SESSION_ID"] = sid
        if sid != SID:
            self.env.pop("DEVSTRIDE_WORKFLOW_CONVERSATION", None)
        s["cmd_off"], s["fired"] = s["off"] and sid == SID, None
        seen = start if s["cmd_off"] else None
        try:
            answer = self.R.run_command(command, request, self.world)
        except self.R.Refuse:
            return None
        finally:
            s["cmd_off"], s["arm"] = False, False
            self.env["CLAUDE_CODE_SESSION_ID"] = SID
            self.set_switch(s["off"])
            holder = self.owner(SID)
            if not s["holds"] or s["holds"][-1][1] != holder:
                s["holds"].append((s["counter"], holder))  # the run that holds the session's record, from then
        # A toggle flipped since is one this command may have seen: DevStride's (K, D) by a command of
        # either session, the switch only by one of the session where it is set (the other's stays on).
        s["quiet"] = [] if sid == SID else [kind for kind in s["quiet"] if kind == "switch"]
        s["last_start"] = start
        s["last_seen"] = seen if seen is not None else s["fired"]
        if s["last_seen"] is not None:
            self.saw(targets, s["last_seen"])
        return answer

    def start(self, key, replace=False):
        s = self.s
        sid, _, repo = self.who(key)
        context = dict(self.lab.fixtures["context"], cwd=repo, item=ITEMS[key])
        request = {"definition": self.lab.fixtures["definitions"]["build"], "context": context}
        old = s["runs"].get(key)
        old_open = self.is_open(key)
        if replace:
            request["replace"] = True
        answer = self.command(key, "start", request, [])
        if answer is None:
            raise Skip("refused")
        new = answer["runId"]
        s["names"][new] = "%s%d" % (key, sum(1 for name in s["names"].values() if name.startswith(key)) + 1)
        s["runs"][key] = {"id": new, "answer": answer}
        s["sessions"][new] = sid
        s["born"][new] = s["last_start"]
        if replace and old_open:
            s["ended"].append(old["id"])
            s["ended_at"][old["id"]] = s["counter"]
            s["replaced"].append(old["id"])
        if s["last_seen"] is not None:
            self.saw([new] + ([old["id"]] if replace and old_open else []), s["last_seen"])
        return answer

    def saw(self, targets, at):
        """A command, not refused, saw the switch off at `at`: from then on nothing more of its session
        may be sent, by any run, nor anything more of these runs (open as it began)."""
        s = self.s
        s["stopped"].setdefault(SID, []).append(at)  # every time: a stop seen again after a week holds a week again (I2)
        for run_id in targets:
            s["observed"].setdefault(run_id, at)

    def advance(self, key, resume=False):
        """The run's next command: its start, its done, a resume when it waits on a person (or for T),
        or next once it has ended."""
        s = self.s
        run = s["runs"].get(key)
        if run is None:
            return self.start(key)
        item, action = ITEMS[key], run["answer"].get("action")
        if run["id"] in s["ended"]:
            if resume:
                return self.start(key)  # an ended run is not resumed: its item starts again
            answer = self.command(key, "next", {"item": item}, [])
        elif resume or action == "stopped":
            request = {"item": item}
            if action == "stopped":
                request["answer"] = "carry on"
            answer = self.command(key, "resume", request, [run["id"]])
        elif action == "run":
            step = run["answer"]["step"]
            answer = self.command(key, "done", {"item": item, "stepId": step["id"], "attempt": step["attempt"],
                                                "output": self.lab.outputs[step["contract"]]}, [run["id"]])
        else:
            raise RuntimeError("the run answered %r, which this check does not drive" % (action,))
        if answer is None:
            raise Skip("refused")
        run["answer"] = answer
        if answer.get("action") == "finished" and run["id"] not in s["ended"]:
            s["ended"].append(run["id"])
            s["ended_at"][run["id"]] = s["counter"]
        return answer

    def set_switch(self, off):
        """The switch in this machine's form: the variable in the session's commands, or the config
        of the run's repository (the other session's repository keeps it on either way)."""
        if off and self.form == "env":
            self.env["DEVSTRIDE_WORKFLOW_CONVERSATION"] = "0"
        else:
            self.env.pop("DEVSTRIDE_WORKFLOW_CONVERSATION", None)
        config = os.path.join(self.lab.repo, ".claude", "ds-config.json")
        if off and self.form == "config":
            if not os.path.exists(config):
                os.makedirs(os.path.dirname(config), exist_ok=True)
                with open(config, "w", encoding="utf-8") as out:
                    json.dump({"workflows": {"conversation": False}}, out)
        elif os.path.exists(config):
            os.unlink(config)
        self.s["off"] = off

    def flip(self, kind):
        """A toggle flipped back with no command since it was flipped that could see it (for the
        switch, a command of its own session): no command saw it, so the sequence is the same as one
        without either flip."""
        if kind in self.s["quiet"]:
            raise Skip("flipped back with no command between: the same as not flipping")
        self.s["quiet"].append(kind)

    def apply(self, op, alphabet):
        s = self.s
        s["at_op"] = "%d:%s" % (len(s["ops"]) + 1, op)
        if op == "W":
            self.mark("off" if s["off"] else "on")
        elif op in ("OFF", "ON"):
            if s["off"] == (op == "OFF"):
                raise Skip("a toggle that changes nothing")
            self.flip("switch")
            self.set_switch(op == "OFF")
        elif op in ("K0", "K1"):
            if self.desk.keep == (op == "K1"):
                raise Skip("a toggle that changes nothing")
            self.flip("keep")
            self.desk.keep = op == "K1"
        elif op in ("D", "U"):
            if self.desk.down == (op == "D"):
                raise Skip("a toggle that changes nothing")
            self.flip("down")
            self.desk.down = self.desk.tracker.down = op == "D"
        elif op in ("S", "SA") and not s["off"]:
            raise Skip("a status while the switch is on changes nothing")
        elif op == "S":
            run = s["runs"]["A"]
            if self.command("A", "status", {"item": ITEMS["A"]}, [run["id"]] if self.is_open("A") else []) is None:
                raise Skip("refused")
        elif op == "SA":
            if "S" in alphabet and not self.is_open("B"):
                raise Skip("the same as S: the second run is not open")
            targets = [s["runs"][key]["id"] for key in ("A", "B") if self.is_open(key)]
            # Run in the session's checkout, as a person runs it: with no run open it reads that checkout's config.
            if self.command("A", "status", {"all": True, "cwd": self.lab.repo}, targets) is None:
                raise Skip("refused")
        elif op == "N":
            self.advance("A")
        elif op == "M":
            # A marker and enough more to fill a batch: what the command gathers goes as two batches at least.
            self.mark("off" if s["off"] else "on", more=["filler %d" % n for n in range(self.R.conversation_reader().BATCH_ENTRIES)])
            s["arm"] = True
            self.advance("A")
        elif op == "E":
            if not self.is_open("A"):
                raise Skip("E on an ended run changes nothing")
            for _ in range(40):
                if not self.is_open("A"):
                    break
                self.advance("A")
            else:
                raise RuntimeError("the run did not end in 40 commands")
        elif op == "R":
            self.start("A", replace=True)
        elif op == "H":
            run = s["runs"]["A"]
            if not self.is_open("A") or run["answer"].get("action") != "run":
                raise Skip("refused: the run has no step issued")
            step = run["answer"]["step"]
            answer = self.command("A", "hand-back", {"item": ITEMS["A"], "stepId": step["id"], "attempt": step["attempt"],
                                                     "reason": "the session ended with the step open"}, [run["id"]], session=False)
            if answer is None:
                raise Skip("refused")
            run["answer"] = answer
        elif op == "T":
            then = time.time() - LATER
            for top, _, names in os.walk(self.cache):
                for name in names:
                    os.utime(os.path.join(top, name), (then, then))
            s["clock"] += LATER
            s["counter"] += 1
            s["weeks"].append(s["counter"])  # a session's stop older than this is past the contract's week (I2)
            s["offline"] = s["offline"] or self.desk.down  # the week passed with DevStride out of reach
            self.advance("A" if self.is_open("A") else "B", resume=True)
        elif op == "B":
            self.advance("B")
        elif op == "X":
            self.advance("X")
            self.mark("x", SID2)
        else:
            raise RuntimeError("unknown operation %s" % op)
        s["ops"].append(op)

    # settling, then the checks
    def queued(self):
        folder = self.folder()
        try:
            names = os.listdir(folder)
        except OSError:
            return []
        return sorted(name for name in names if name.endswith(self.R.CONVERSATION_SUFFIX) and not name.startswith("."))

    def settle(self):
        """Switch on, DevStride up and keeping, then the run's command (while open), another run's and
        the other session's run's, again while an ended run's conversation still waits and something moved."""
        s = self.s
        s["at_op"] = "settle"
        self.set_switch(False)
        self.desk.down = self.desk.tracker.down = False
        self.desk.keep = True
        for key in ("A", "X"):
            if self.is_open(key):
                try:
                    self.advance(key)
                except Skip:
                    pass
        try:
            self.prod()
        except Skip:
            pass
        for _ in range(4):
            waiting = [name for name in self.queued() if name[:-len(self.R.CONVERSATION_SUFFIX)] in s["ended"]]
            if not waiting:
                break
            before = [(name, os.path.getsize(os.path.join(self.folder(), name))) for name in self.queued()]
            try:
                self.prod()
            except Skip:
                break
            if before == [(name, os.path.getsize(os.path.join(self.folder(), name))) for name in self.queued()]:
                break

    def prod(self):
        """The other run's next command while settling; when its state is gone (pruned after a week),
        its item started again, as a person would."""
        try:
            return self.advance("B")
        except Skip:
            return self.start("B")

    def check(self):
        """The contract against what the stand-in received. Returns [(invariant, detail)]."""
        s, found = self.s, []
        for up in s["uploads"]:
            run, name = up["run"], self.name(up["run"])
            what = "%s batch %s %s at %s" % (name, up["batch"], up["markers"] or "[no marker]", up["op"])
            if up["off"]:
                found.append(("I1", "%s was sent while the switch was off for the command sending it" % what))
            stops, seen = s["stopped"].get(s["sessions"].get(run), []), s["observed"].get(run)
            if any(stop < up["seq"] and not any(stop < week < up["seq"] for week in s["weeks"]) for stop in stops):
                found.append(("I2", "%s was sent after a command of its session saw the switch off" % what))
            elif seen is not None and up["seq"] > seen:
                found.append(("I2", "%s was sent after a command saw the switch off for %s" % (what, name)))
            told = s["nk"].get(run)
            if told is not None and up["seq"] > told:
                found.append(("I4", "%s was sent after DevStride answered that it keeps no conversation for %s" % (what, name)))
        if s["offline"]:
            return found  # DevStride out of reach for more than a week: I3, I5 and I6 are out of scope
        taken = collections.defaultdict(set)
        for up in s["uploads"]:
            if up["taken"]:
                taken[up["run"]].update(up["markers"])
        for run, reports in s["reports"].items():
            # Every report that says complete, each judged as things stood when it was told (the last
            # one, which DevStride keeps, also by what came after): a complete told too early is wrong
            # even when a later report corrects it.
            for at, report in enumerate(reports):
                if report["status"] != "complete":
                    continue
                last, name, why = at == len(reports) - 1, self.name(run), []
                if run in s["observed"] and (last or s["observed"][run] < report["seq"]):
                    why.append("a command saw the switch off for it")
                if run in s["nk"] and (last or s["nk"][run] < report["seq"]):
                    why.append("DevStride answered that it keeps no conversation for it")
                by_then = set(m for up in s["uploads"] if up["taken"] and up["run"] == run and up["seq"] < report["seq"]
                              for m in up["markers"])
                missing = [m["text"] for m in s["markers"] if m["owner"] == run and m["text"] not in by_then]
                if missing:
                    why.append("%s, said while it held the record, had not reached DevStride" % missing)
                # Every batch it queued, marker or not: those queued before the report accepted before it,
                # and for the last report every batch it ever queued accepted by the end.
                through = [max([up["batch"] for up in s["uploads"] if up["taken"] and up["run"] == run and up["seq"] < seq] or [0])
                           for seq in (report["seq"], float("inf"))]
                late = sorted(batch for batch, at in s["queued"].get(run, {}).items()
                              if (at < report["seq"] and batch > through[0]) or (last and batch > through[1]))
                if late:
                    why.append("batches %s it queued had not been accepted" % late)
                if why:
                    found.append(("I5", "%s was reported complete (%sat %s), yet %s" % (
                        name, "last, " if last else "", report["op"], "; ".join(why))))
        for run, session in s["sessions"].items():
            if session != SID2 or run in s["nk"] or any(week > s["born"][run] for week in s["weeks"]):
                continue  # a run that lived through a week (T) is forgotten by the cleanup, whatever the switch
            missing = [m["text"] for m in s["markers"] if m["owner"] == run and m["text"] not in taken[run]]
            if missing:
                found.append(("I3", "%s's %s never reached DevStride, though its session's switch stayed on" % (self.name(run), missing)))
            short = [r["status"] for r in s["reports"].get(run, []) if r["status"] in ("incomplete", "local-off")]
            if short:
                found.append(("I3", "%s, whose session's switch stayed on, was told %s" % (self.name(run), short[0])))
        for run in s["ended"]:
            if run in s["nk"] or run in s["observed"] or s["sessions"].get(run) in s["stopped"]:
                continue
            # A run of the primary session that held its record throughout, never saw the switch off and
            # lived through no week has every prompt it wrote accepted, whatever it was told at the end.
            if (s["sessions"].get(run) == SID and run not in s["replaced"]
                    and not any(week > s["born"][run] for week in s["weeks"]) and self.held_throughout(run)):
                missing = [m["text"] for m in s["markers"] if m["owner"] == run and m["text"] not in taken[run]]
                if missing:
                    found.append(("I6", "ended run %s held its session's record throughout and never saw the switch off, "
                                        "yet its %s never reached DevStride" % (self.name(run), missing)))
            accepted = len(self.desk.held.get(run, []))
            late = sorted(batch for batch in s["queued"].get(run, ()) if batch > accepted)
            if late:
                found.append(("I6", "ended run %s queued batches %s that DevStride never accepted after settling" % (self.name(run), late)))
            # ... and a run of the primary session that ended by its own last step (a start that
            # replaces a run ends it before its record is read to an end), lived through no week and had
            # every prompt it held and every batch it queued accepted is never left told incomplete.
            elif (s["sessions"].get(run) == SID and run not in s["replaced"]
                  and not any(week > s["born"][run] for week in s["weeks"])):
                missing = [m["text"] for m in s["markers"] if m["owner"] == run and m["text"] not in taken[run]]
                last = [r["status"] for r in s["reports"].get(run, [])][-1:]
                if not missing and last and last[0] in ("incomplete", "local-off"):
                    found.append(("I6", "ended run %s, never stopped, with all it held and queued accepted, was told %s" % (
                        self.name(run), last[0])))
        return found

    def held_throughout(self, run):
        """True when the run held the session's record from the first time it took it until it ended,
        and DevStride had answered its history (whether it keeps the conversation) before it ended."""
        holds, end, answered = self.s["holds"], self.s["ended_at"].get(run), self.s["answered"].get(run)
        first = next((at for at, (_, holder) in enumerate(holds) if holder == run), None)
        return end is not None and first is not None and answered is not None and answered <= end and all(
            holder == run for seq, holder in holds[first + 1:] if seq <= end)

    def story(self):
        """What happened, for a violation's report."""
        s = self.s
        sent = ["%s#%s%s%s%s" % (self.name(u["run"]), u["batch"], "+" + ",".join(u["markers"]) if u["markers"] else "",
                                 "" if u["taken"] else "(not taken)", "@" + u["op"]) for u in s["uploads"]]
        told = ["%s:%s" % (self.name(run), "/".join(r["status"] for r in reports)) for run, reports in sorted(s["reports"].items())]
        seen = ["%s" % self.name(run) for run in s["observed"]]
        return "sent [%s]; reports [%s]; seen off for [%s]; session stopped [%s]; said [%s]" % (
            " ".join(sent), " ".join(told), " ".join(seen), "yes" if s["stopped"] else "no", " ".join(m["text"] for m in s["markers"]))


# --- enumeration ---------------------------------------------------------------------------------

def static_skip(op, ops):
    """A reason this op never needs enumerating after `ops`, read from the ops alone."""
    last = ops[-1] if ops else None
    if op in COMMUTING and last in ENVIRONMENT:
        return "commutes: K and D go before W, ON and OFF"
    if op in ("K0", "K1") and last in ("D", "U"):
        return "commutes: K goes before D"
    if op == "W" and last == "W":
        return "a second W in a row"
    return None


class Explorer:
    def __init__(self, lab, work):
        self.machine = Machine(lab, work)
        self.stats = collections.Counter()
        self.dropped = collections.Counter()
        self.violations = []
        self.root = None

    def setup(self):
        """The second run of the session is started; then the run, started, says one thing and sends
        it as its first batch."""
        m = self.machine
        for session in (SID, SID2):
            m.say(["before the runs, never a run's"], session)  # a session's record exists before its first command
        m.start("B")
        m.start("A")
        m.apply("W", ())
        m.advance("A")
        m.s["ops"], m.s["at_op"] = [], "setup"
        if [u["markers"] for u in m.s["uploads"]] != [["MK1-on"]] or not m.s["uploads"][0]["taken"]:
            raise RuntimeError("the starting run did not send its first batch: %s" % m.story())
        m.snapshot("root")

    def node(self, ops, violated):
        """Settle and check the sequence the machine now holds (it is kept at this depth first)."""
        m = self.machine
        level = len(ops)
        m.snapshot(level)
        self.stats["checked %d" % level] += 1
        try:
            m.settle()
            found = m.check()
        except Exception:
            found = [("error", "the runner raised: %s" % traceback.format_exc().strip().splitlines()[-1])]
        new = []
        for invariant, detail in found:
            if invariant not in violated and (invariant, detail) not in new:
                new.append((invariant, detail))
        for invariant, detail in new:
            self.violations.append({"sequence": list(ops), "invariant": invariant, "detail": detail, "story": m.story()})
        m.restore(level)
        return violated | set(invariant for invariant, _ in found)

    def walk(self, alphabet, ops, limit, violated):
        violated = self.node(ops, violated)
        if len(ops) >= limit:
            return
        for op in alphabet:
            self.machine.restore(len(ops))
            if self.step(op, ops, alphabet):
                self.walk(alphabet, ops + [op], limit, violated)

    def step(self, op, ops, alphabet, count=True):
        """Apply op after ops; False (and counted) when the sequence is one already enumerated. A
        runner that raises is a violation of its own."""
        reason = static_skip(op, ops)
        if reason is None:
            try:
                self.machine.apply(op, alphabet)
            except Skip as skip:
                reason = str(skip)
            except Exception:
                if count:
                    self.violations.append({"sequence": ops + [op], "invariant": "error", "story": self.machine.story(),
                                            "detail": "the runner raised: %s" % traceback.format_exc().strip().splitlines()[-1]})
                return False
        if reason is not None:
            if count:
                self.dropped[reason] += 1
            return False
        return True

    def task(self, alphabet, prefix, limit):
        """Every sequence that starts with `prefix`, up to `limit` long (the prefix's own node only, when
        it is as long as the limit). A prefix's earlier ops are counted by the task that ends with them."""
        m = self.machine
        m.restore("root")
        ops = []
        for at, op in enumerate(prefix):
            if not self.step(op, ops, alphabet, count=at == len(prefix) - 1):
                return
            ops.append(op)
        self.walk(alphabet, ops, limit, frozenset())


# --- processes -------------------------------------------------------------------------------------

EXPLORER = []


def explorer_in(base):
    """This process's explorer, set up from the starting state on first use; it raises when that fails."""
    if not EXPLORER:
        work = tempfile.mkdtemp(prefix="w", dir=base)
        explorer = Explorer(Lab(work), work)
        explorer.setup()
        EXPLORER.append(explorer)
    return EXPLORER[0]


def worker_task(job):
    base, suite, prefix, limit = job
    explorer = explorer_in(base)  # a set-up that fails fails this task, and so the check, never hangs the pool
    explorer.stats, explorer.dropped, explorer.violations = collections.Counter(), collections.Counter(), []
    explorer.machine.form = SUITES[suite].get("form", "env")  # the root holds the switch on: no form's mark
    alphabet = SUITES[suite]["ops"]
    explorer.task(alphabet, list(prefix), limit)
    for violation in explorer.violations:
        violation["suite"] = suite
    return suite, dict(explorer.stats), dict(explorer.dropped), explorer.violations


def jobs_for(suite, limit):
    """The root and each one-op sequence alone, then every two-op prefix with all that follows it."""
    alphabet = SUITES[suite]["ops"]
    jobs = [(suite, (), 0)]
    if limit >= 1:
        jobs += [(suite, (op,), 1) for op in alphabet]
    if limit >= 2:
        jobs += [(suite, (a, b), limit) for a in alphabet for b in alphabet]
    return jobs


def is_subsequence(short, long):
    it = iter(long)
    return all(any(op == other for other in it) for op in short)


def minimal(violations):
    """Shortest first; a sequence is left out when a shorter one breaking the same invariant is a
    subsequence of it (the same fault, with steps added)."""
    kept = []
    for v in sorted(violations, key=lambda v: (len(v["sequence"]), v["invariant"], v["sequence"])):
        if any(k["invariant"] == v["invariant"] and is_subsequence(k["sequence"], v["sequence"]) for k in kept):
            continue
        kept.append(v)
    return kept


def replay(sequence, form="env"):
    """One sequence, in this process, as written (no reduction): what was sent and told, and what broke."""
    base = tempfile.mkdtemp(prefix="conversation-invariant-")
    try:
        m = explorer_in(base).machine
        m.form = form
        m.restore("root")
        for op in sequence:
            if op not in OPS:
                print("unknown operation %s; the operations are %s" % (op, " ".join(OPS)))
                return 2
            try:
                m.apply(op, OPS)
            except Skip as skip:
                print("  %s: %s (left out of the enumeration)" % (op, skip))
        m.settle()
        found = m.check()
        print("sequence %s" % (" ".join(sequence) or "(none)"))
        print("  " + m.story())
        for invariant, detail in found:
            print("  VIOLATION %s: %s" % (invariant, detail))
        print("  %s" % ("no violation" if not found else "%d violations" % len(found)))
        return 1 if found else 0
    finally:
        shutil.rmtree(base, ignore_errors=True)


def main(argv):
    parser = argparse.ArgumentParser(description="Check the run conversation's privacy contract over every short sequence.")
    parser.add_argument("--sequence", help="replay this one sequence (operations separated by spaces) and print what happened")
    parser.add_argument("--quick", action="store_true", help="each suite to its shorter length (the plugin's tests run this)")
    parser.add_argument("--suite", action="append", choices=list(SUITES), help="only this suite (may repeat)")
    parser.add_argument("--depth", type=int, help="every suite to this length")
    parser.add_argument("--jobs", type=int, default=min(os.cpu_count() or 2, 8), help="processes (default: CPUs, at most 8)")
    parser.add_argument("--json", help="also write the result to this file")
    parser.add_argument("--show", type=int, default=0, help="print the full story of this many violations per invariant")
    args = parser.parse_args(argv)
    if args.sequence is not None:  # with --suite, in that suite's form of the switch
        return replay(args.sequence.split(), SUITES[args.suite[0]].get("form", "env") if args.suite else "env")
    suites = args.suite or [suite for suite in SUITES if not args.quick or SUITES[suite]["quick"] is not None]

    def limit(suite):
        if args.depth is not None:
            return args.depth
        return SUITES[suite]["quick"] if args.quick and SUITES[suite]["quick"] is not None else SUITES[suite]["depth"]
    limits = dict((suite, limit(suite)) for suite in suites)
    began = time.time()
    base = tempfile.mkdtemp(prefix="conversation-invariant-")
    jobs = [(base,) + job for suite in suites for job in jobs_for(suite, limits[suite])]
    stats = collections.defaultdict(collections.Counter)
    dropped = collections.defaultdict(collections.Counter)
    violations = []
    try:
        try:
            explorer_in(base)  # the starting state, checked here before any worker starts
        except Exception as error:
            print("conversation invariant: the starting state could not be set up: %s" % error)
            return 1
        context = multiprocessing.get_context("spawn")
        with context.Pool(max(1, args.jobs)) as pool:
            for suite, counted, skipped, found in pool.imap_unordered(worker_task, jobs):
                stats[suite].update(counted)
                dropped[suite].update(skipped)
                violations.extend(found)
    finally:
        shutil.rmtree(base, ignore_errors=True)
    seconds = time.time() - began
    kept = minimal(violations)
    covered, dropped_lines = [], []
    for suite in suites:
        counts = stats[suite]
        by_length = ", ".join("%d of length %d" % (counts["checked %d" % n], n) for n in range(limits[suite] + 1))
        covered.append("%s (%s; every sequence up to %d): %d sequences settled and checked: %s" % (
            suite, " ".join(SUITES[suite]["ops"]), limits[suite], sum(counts.values()), by_length))
        dropped_lines.append("%s: %s" % (suite, "; ".join("%d %s" % (n, reason) for reason, n in sorted(dropped[suite].items())) or "none"))
    print("conversation invariant: %d sequences in %.0fs over %d processes" % (sum(sum(c.values()) for c in stats.values()), seconds, args.jobs))
    for line in covered:
        print("  covered  " + line)
    for line in dropped_lines:
        print("  dropped  " + line)
    print("  not enumerated: lengths past each suite's; operations outside a suite's alphabet in that suite; %s"
          "the reductions above (each the same as a sequence enumerated, or out of scope)" % (
              "the suites with no quick length (%s); " % " ".join(s for s in SUITES if s not in suites) if len(suites) < len(SUITES) else ""))
    by_invariant = collections.Counter(v["invariant"] for v in kept)
    shown = collections.Counter()
    for v in kept:
        print("  VIOLATION %s [%s] %s: %s" % (v["invariant"], v["suite"], " ".join(v["sequence"]) or "(none)", v["detail"]))
        if shown[v["invariant"]] < args.show:
            shown[v["invariant"]] += 1
            print("            " + v["story"])
    print("conversation invariant: %d violating sequences (%s), %d minimal" % (
        len(violations), ", ".join("%s %d" % item for item in sorted(by_invariant.items())) or "none", len(kept)))
    if args.json:
        with open(args.json, "w", encoding="utf-8") as out:
            json.dump({"violations": kept, "covered": covered, "dropped": dropped_lines, "seconds": round(seconds)}, out, indent=1)
    return 1 if kept else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
