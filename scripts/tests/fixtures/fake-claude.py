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

"accepted": false writes a record whose report DevStride refused (exit 3). "resumable": false makes a
--resume fail as Claude Code does for a session it cannot find (its words on standard error, exit 1).

Each message takes the next turn; a message with no turn left gets one plain `result`. Actions:
  {"start": true}       start a one-step run (the fixtures' claim-only workflow) for the item the
                        message names, as this session, and take its step
  {"finish": true}      answer that step, so the run finishes
  {"deny": "<command>", "subagent": bool?}   a Bash call, then a permission_denied event
  {"deny-result": "<command>"}               a Bash call, then a result listing its denial
  {"ask": "<command>", "id": "toolu_..."?, "suggest": [...]?}   a Bash call, then a routed permission
                        request (control_request can_use_tool), held until the launcher's
                        control_response for it arrives, which is written to FAKE_CLAUDE_LOG as
                        {"answered": ...}; a deny is listed in the turn's next result, as Claude Code does.
                        With "on-interrupt": "end", an interrupt while it waits is answered success and
                        ends the turn (error_during_execution) instead; otherwise it is ignored
  {"whoami": {"org", "slug", "username"}}   a call of the plugin's own whoami that named them, kept as the
                        plugin's PostToolUse hook keeps a session's whoami
  {"text": "..."}       an assistant message (a list: one message of several text blocks; with
                        "message": its id, as Claude Code gives each block of one message its own line)
                        {"raw": "..."}  a line as it is (not JSON)
  {"result": {...}}     a result (default subtype success, 2 turns, $0.25), fields merged in
  {"background": true}  the record says a turn left work running in the background
  {"sleep": n}          {"hang": true} (until a signal)   {"exit": n}
  {"until-interrupt": true}  read the input until a control_request interrupt arrives, acknowledge it,
                        then end the turn as Claude Code does: a result with subtype error_during_execution
                        ("then": fields merged into that result). "answer": "error" answers the interrupt
                        with an error and ends nothing; "answer": "none" ends the turn with no answer at all
With FAKE_CLAUDE_MESSAGES set, each user message's text is appended to that file, one JSON string a line.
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
    given = [a.split("=", 1)[1] for a in args if a.startswith("--mcp-config=")]
    log({"argv": args, "mcpConfig": json.load(open(given[0])) if given else None, "env": {name: os.environ.get(name) for name in (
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
    if script.get("resumable", True) is False and value(args, "--resume"):
        sys.stderr.write("No conversation found with session ID: %s\n" % sid)
        return 1
    hook = presence()
    if script.get("record", True):
        hook.save(sid, {"schema": 1, "state": "working", "background": 0, "sent": 0, "owner": 0,
                        "last": {"event": "start", "exit": 0 if script.get("accepted", True) else 3, "at": time.time()}})
    fixtures = json.load(open(os.path.join(PLUGIN, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))
    step = {}
    greeted = False
    denials = []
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
        if os.environ.get("FAKE_CLAUDE_MESSAGES"):
            with open(os.environ["FAKE_CLAUDE_MESSAGES"], "a", encoding="utf-8") as handle:
                handle.write(json.dumps(text) + "\n")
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
            if "ask" in action:
                call = action.get("id") or "toolu_ask"
                given = {"command": action["ask"]}
                out({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": call, "name": "Bash", "input": given}]}})
                asked = "ask-%s" % call
                out({"type": "control_request", "request_id": asked, "request": {
                    "subtype": "can_use_tool", "tool_name": "Bash", "input": given, "tool_use_id": call,
                    "permission_suggestions": action.get("suggest") or []}})
                for reply in sys.stdin:
                    try:
                        reply = json.loads(reply)
                    except ValueError:
                        continue
                    response = reply.get("response") or {}
                    if (reply.get("type") == "control_request" and action.get("on-interrupt") == "end"
                            and (reply.get("request") or {}).get("subtype") == "interrupt"):
                        log({"interrupted": asked})
                        out({"type": "control_response",
                             "response": {"subtype": "success", "request_id": reply.get("request_id")}})
                        out({"type": "result", "subtype": "error_during_execution", "is_error": True, "num_turns": 1,
                             "total_cost_usd": 0.1, "session_id": sid, "permission_denials": []})
                        break
                    if reply.get("type") == "control_response" and response.get("request_id") == asked:
                        log({"answered": response.get("response")})
                        if (response.get("response") or {}).get("behavior") == "deny":
                            denials.append({"tool_name": "Bash", "tool_use_id": call, "tool_input": given})
                        break
            if "whoami" in action:
                named = action["whoami"]
                out({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": "toolu_who",
                                                                   "name": "mcp__plugin_devstride_devstride__whoami",
                                                                   "input": {"include": ["identity"]}}]}})
                sys.path.insert(0, os.path.join(PLUGIN, "skills/build-item/scripts"))
                import reporter_credential
                reporter_credential.note_session_org(sid, named["org"], named.get("slug") or "acme", named["username"])
            if "raw" in action:
                sys.stdout.write(action["raw"] + "\n")
                sys.stdout.flush()
            if "text" in action:
                said = action["text"] if isinstance(action["text"], list) else [action["text"]]
                message = {"content": [{"type": "text", "text": text} for text in said]}
                if action.get("message"):
                    message["id"] = action["message"]
                out({"type": "assistant", "message": message})
            if action.get("background"):
                record = hook.load(sid) or {"schema": 1}
                record.update(state="working", background=int(time.time() * 1000))
                hook.save(sid, record)
            if action.get("until-interrupt"):
                answer = action.get("answer", "success")
                for waiting in sys.stdin:
                    request = json.loads(waiting)
                    if request.get("type") == "control_request":
                        if answer == "error":
                            out({"type": "control_response", "response": {
                                "subtype": "error", "request_id": request.get("request_id"),
                                "error": "No turn to interrupt"}})
                            break
                        if answer == "success":
                            out({"type": "control_response",
                                 "response": {"subtype": "success", "request_id": request.get("request_id")}})
                        out(dict({"type": "result", "subtype": "error_during_execution", "is_error": True,
                                  "num_turns": 1, "total_cost_usd": 0.1, "session_id": sid, "permission_denials": []},
                                 **action.get("then", {})))
                        break
            if "sleep" in action:
                time.sleep(action["sleep"])
            if action.get("hang"):
                while True:
                    time.sleep(1)
            if "exit" in action:
                return action["exit"]
            if "result" in action:
                out(dict({"type": "result", "subtype": "success", "is_error": False, "num_turns": 2, "total_cost_usd": 0.25,
                          "session_id": sid, "permission_denials": denials, "result": "done"}, **action["result"]))
                denials = []
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
