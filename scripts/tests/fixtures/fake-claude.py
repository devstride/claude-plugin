#!/usr/bin/env python3
"""A fake `claude` for scripts/tests/headless-session.sh and unattended.sh: the headless stream
protocol only, driven by a script, never a model.

  fake-claude.py --version                 prints FAKE_CLAUDE_VERSION (default 2.1.332)
  fake-claude.py -p ... (stream-json)      a session

Every start appends one JSON line to FAKE_CLAUDE_LOG: the arguments and the few variables the
launcher sets or removes. Then (with "init": false, it writes an error line and exits 5 instead)
it writes the session's live-status record through the plugin's own presence hook, with a report
DevStride accepted, before any message (as the plugin's start hook does: start hooks run before a
stream input's first message), then reads one message a line from its input, and says nothing until
the first arrives, as Claude Code does: then it prints an `init` event (session id, version,
`apiKeySource` none, and `plugins`: devstride at --plugin-dir, else at FAKE_CLAUDE_PLUGIN).
FAKE_CLAUDE_SCRIPT names a JSON file:

  {"init": true, "record": true, "accepted": true, "plugins": [...]?, "turns": [[action, ...], ...]}

"accepted": false writes a record whose report DevStride refused (exit 3).

Each message takes the next turn; a message with no turn left gets one plain `result`. Actions:
  {"start": true}       start a one-step run (the fixtures' claim-only workflow) for the item the
                        message names, as this session, and take its step
  {"finish": true}      answer that step, so the run finishes
  {"deny": "<command>", "subagent": bool?}   a Bash call, then a permission_denied event
  {"deny-result": "<command>"}               a Bash call, then a result listing its denial
  {"text": "..."}       an assistant message      {"raw": "..."}  a line as it is (not JSON)
  {"result": {...}}     a result (default subtype success, 2 turns, $0.25), fields merged in
  {"background": true}  the record says a turn left work running in the background
  {"sleep": n}          {"hang": true} (until a signal)   {"exit": n}
A terminate signal ends it with 143 after writing `terminated` to FAKE_CLAUDE_LOG; closing the
input ends it with 0. A control_request interrupt is acknowledged.
"""
import importlib.util
import json
import os
import re
import signal
import subprocess
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN = os.environ.get("FAKE_CLAUDE_PLUGIN") or os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
LOG = os.environ.get("FAKE_CLAUDE_LOG")


def log(entry):
    if LOG:
        with open(LOG, "a", encoding="utf-8") as handle:
            handle.write(json.dumps(entry) + "\n")


def out(event):
    sys.stdout.write(json.dumps(event) + "\n")
    sys.stdout.flush()


def value(args, flag):
    for arg in args:
        if arg.startswith(flag + "="):
            return arg[len(flag) + 1:]
    return None


def presence():
    spec = importlib.util.spec_from_file_location("fake_presence", os.path.join(PLUGIN, "hooks", "presence.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def runner(command, request):
    done = subprocess.run([sys.executable, "-B", os.path.join(PLUGIN, "skills/run-workflow/scripts/workflow.py"), command],
                          input=json.dumps(request), capture_output=True, text=True)
    return json.loads(done.stdout or "null")


def main(args):
    if "--version" in args:
        print("%s (Claude Code)" % (os.environ.get("FAKE_CLAUDE_VERSION") or "2.1.332"))
        return 0
    sid = value(args, "--session-id") or value(args, "--resume")
    log({"argv": args, "env": {name: os.environ.get(name) for name in (
        "DEVSTRIDE_SESSION", "DEVSTRIDE_UNATTENDED", "CLAUDE_CODE_SESSION_ID", "CLAUDE_PLUGIN_ROOT", "CLAUDECODE",
        "DEVSTRIDE_SUPERVISED_ORG_ID")}})

    def terminated(signum, frame):
        log({"terminated": True})
        sys.exit(143)
    signal.signal(signal.SIGTERM, terminated)
    script = {}
    if os.environ.get("FAKE_CLAUDE_SCRIPT"):
        with open(os.environ["FAKE_CLAUDE_SCRIPT"], encoding="utf-8") as handle:
            script = json.load(handle)
    turns = list(script.get("turns") or [])
    folder = value(args, "--plugin-dir") or PLUGIN
    if script.get("init", True) is False:
        sys.stderr.write("boom: no sign-in\n")
        return 5
    hook = presence()
    if script.get("record", True):
        hook.save(sid, {"schema": 1, "state": "working", "background": 0, "sent": 0, "owner": 0,
                        "last": {"event": "start", "exit": 0 if script.get("accepted", True) else 3, "at": time.time()}})
    fixtures = json.load(open(os.path.join(PLUGIN, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))
    step = {}
    greeted = False
    for line in sys.stdin:
        if not greeted:
            greeted = True
            if script.get("init", True):
                out({"type": "system", "subtype": "init", "session_id": sid, "claude_code_version": "2.1.332",
                     "apiKeySource": "none", "plugins": script.get("plugins") or [{"name": "devstride", "path": folder}]})
        try:
            message = json.loads(line)
        except ValueError:
            continue
        if message.get("type") == "control_request":
            out({"type": "control_response", "response": {"subtype": "success", "request_id": message.get("request_id")}})
            continue
        text = str((message.get("message") or {}).get("content") or "")
        turn = turns.pop(0) if turns else [{"result": {}}]
        for action in turn:
            if action.get("start"):
                item = (re.findall(r"I[0-9]+", text) or ["I123"])[0]
                context = dict(fixtures["context"], item=item, cwd=os.getcwd())
                runner("start", {"definition": fixtures["definitions"]["claim-only"], "context": context, "session": sid})
                step = (runner("next", {"item": item, "session": sid}) or {}).get("step") or {}
                step["item"] = item
            if action.get("finish"):
                runner("done", {"item": step["item"], "stepId": step["id"], "attempt": step["attempt"], "session": sid,
                                "output": fixtures["outputs"]["claim@1"]})
            if "deny" in action or "deny-result" in action:
                command = action.get("deny") or action.get("deny-result")
                out({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": "toolu_9", "name": "Bash",
                                                                   "input": {"command": command}}]}})
                if "deny" in action:
                    denied = {"type": "system", "subtype": "permission_denied", "tool_name": "Bash", "tool_use_id": "toolu_9"}
                    if action.get("subagent"):
                        denied["agent_id"] = "agent-1"
                    out(denied)
                else:
                    out({"type": "result", "subtype": "success", "is_error": False, "num_turns": 2, "total_cost_usd": 0.25,
                         "session_id": sid, "permission_denials": [{"tool_name": "Bash", "tool_use_id": "toolu_9",
                                                                    "tool_input": {"command": command}}]})
            if "raw" in action:
                sys.stdout.write(action["raw"] + "\n")
                sys.stdout.flush()
            if "text" in action:
                out({"type": "assistant", "message": {"content": [{"type": "text", "text": action["text"]}]}})
            if action.get("background"):
                record = hook.load(sid) or {"schema": 1}
                record.update(state="working", background=int(time.time() * 1000))
                hook.save(sid, record)
            if "sleep" in action:
                time.sleep(action["sleep"])
            if action.get("hang"):
                while True:
                    time.sleep(1)
            if "exit" in action:
                return action["exit"]
            if "result" in action:
                out(dict({"type": "result", "subtype": "success", "is_error": False, "num_turns": 2, "total_cost_usd": 0.25,
                          "session_id": sid, "permission_denials": [], "result": "done"}, **action["result"]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
