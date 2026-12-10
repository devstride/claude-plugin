"""Runs DevStride hands out: the step runner's side of the step engine.

When an organization switches Plan, Rebalance or Build over, DevStride itself decides every step
and hands it to one session at a time. This file is what the runner does then, and only then:
every command becomes one call to DevStride's matching tool (start_workflow_run, next_workflow_step,
complete_workflow_step, heartbeat_workflow_step, resume_workflow_run), and the answers keep the
shapes the skills already read (`run`, `stopped`, `finished`, `need-facts`).

On the machine the runner still reads a step's answer (its verdict, result and proof, a credential
withheld) and works out what only the machine can see when DevStride asks for it (whether a proof
still binds to the checkout, whether a commit can be read, which config rule answers a step). It
never orders, rewinds, counts or decides a step of such a run.

What it keeps: an owner-only file per session and run with the run id, the workflow, the item, the
checkout, the current hold (its token, step and attempt) and at most one answer DevStride has not
acknowledged yet. Never the run's position: DevStride holds it. The file's name starts with a dot,
so nothing that reads the runner's own run files ever takes it for one, and it is pruned at seven
days with them.

When DevStride cannot be reached, a call is tried again inside the one command for up to 90
seconds; still unreachable, the answer is `devstride-unreachable` and the unsent answer is kept,
to be sent first by the next command. No step is ever started without a hold.

Loaded by workflow.py; every helper of the runner it uses is read from it (`runner`), never copied.
"""

import hashlib
import json
import os
import time

SWITCHABLE = ("plan", "rebalance", "build")
BACKOFF = (2, 4, 8, 16, 30, 30)  # seconds before each retry: 90 in all
TEST_BACKOFF_ENV = "DEVSTRIDE_PLUGIN_TEST_BACKOFF"  # honoured only beside the tests-only address
CALL_SECONDS = 20
PREFIX = ".engine."
ENGINES_FILE = ".engines.json"  # the last answer per organization and workflow: plugin or devstride
FACTS_ROUNDS = 5
UNREACHABLE_LINE = ("DevStride cannot be reached, so the run is waiting at %s; nothing has been lost, "
                    "and it carries on when DevStride answers")

# DevStride's refusals, as the runner's own refusal codes (exit 2, one line).
REFUSALS = {
    "RUN_OPEN": "run-open",
    "PLUGIN_TOO_OLD": "plugin-too-old",
    "CATALOG_REQUIRED": "catalog-required",
    "PLAN_SLOT_REQUIRED": "plan-slot-required",
    "SESSION_STOPPED": "stopped-by-director",
    "ORGANIZATION_STOPPED": "stopped-by-director",
    "ITEM_NOT_READABLE": "item-not-readable",
    "INVALID_DEFINITION": "invalid-definition",
    "STALE_HOLD": "stale-hold",
    "NOT_CURRENT_STEP": "not-current-step",
    "ATTEMPT_FINISHED": "attempt-finished",
    "RUN_FINISHED": "run-finished",
    "RUN_NOT_OWNER": "run-not-owner",
    "HOLD_LIVE": "hold-live",
    "NO_OPEN_RUN": "no-run",
    "NOT_AN_ENGINE_RUN": "not-an-engine-run",
}


class Unreachable(Exception):
    """DevStride did not answer within the command's 90 seconds."""


class NotEngine(Exception):
    """This command is not about a run DevStride hands out: the runner's own path takes it."""


def handle(runner, command, world, request, contracts):
    """The answer for a command about a run DevStride hands out, or raise NotEngine."""
    if command == "start":
        return start(runner, world, request, contracts)
    if command == "resume":
        return resume(runner, world, request, contracts)
    if command not in ("next", "done", "wait", "status", "hand-back"):
        raise NotEngine()
    path, state = find(runner, world, request)
    if state is None:
        raise NotEngine()
    # A command of the session, as the runner's own are: a conversation switch seen off holds for it,
    # read in the run's checkout.
    runner.see_switch(world, None, None, state.get("cwd"))
    if command == "hand-back":
        raise runner.Refuse("engine-run", "a run DevStride hands out is handed back by stopping its session; "
                            "its person picks it up again with resume")
    if command == "status":
        if request.get("all"):
            raise NotEngine()
        return status_of(state)
    if command == "wait":
        return wait(runner, world, request, path, state)
    if command == "done":
        return done(runner, world, request, contracts, path, state)
    return next_step(runner, world, request, contracts, path, state)


# --- the local file ---------------------------------------------------------------------------

def file_name(session, key):
    return "%s%s.%s.json" % (PREFIX, session, key)


def find(runner, world, request):
    """(path, state) of this session's run DevStride hands out: by item, by run id, else none."""
    session = runner.session_of(request, world)
    item, run_id = runner.item_of(request.get("item")), request.get("runId")
    folder = runner.state_dir(world, create=False)
    if folder is None:
        return None, None
    for key in [k for k in (item, run_id) if k]:
        path = os.path.join(folder, file_name(session, key))
        if os.path.lexists(path):
            return path, read(runner, world, path)
    if item is None and run_id is None:
        found = [name for name in sorted(os.listdir(folder)) if name.startswith(PREFIX + session + ".")]
        if len(found) == 1:
            path = os.path.join(folder, found[0])
            return path, read(runner, world, path)
    return None, None


def read(runner, world, path):
    try:
        fd = os.open(path, runner.os_flags("O_RDONLY", "O_NONBLOCK", "O_NOFOLLOW"))
    except OSError:
        raise runner.Refuse("state-unreadable", "the run's state file cannot be opened (a link is never followed)")
    try:
        import stat
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != world.uid or info.st_size > runner.STATE_MAX_BYTES:
            raise runner.Refuse("state-unreadable", "the run's state file is not a small regular file this user owns")
        state = json.loads(os.read(fd, runner.STATE_MAX_BYTES + 1).decode("utf-8"))
    except (OSError, ValueError, RecursionError):
        raise runner.Refuse("state-unreadable", "the run's state file is not readable JSON")
    finally:
        os.close(fd)
    if not (isinstance(state, dict) and state.get("engine") == "devstride" and isinstance(state.get("runId"), str)):
        raise runner.Refuse("state-unreadable", "the run's state file is not a run DevStride hands out")
    return state


def write(runner, world, state):
    folder = runner.state_dir(world, create=True)
    data = (json.dumps(state, separators=(",", ":"), sort_keys=True) + "\n").encode("utf-8")
    runner.write_file(folder, file_name(state["sessionId"], state["item"] or state["runId"]), data)


def forget(runner, world, state):
    folder = runner.state_dir(world, create=False)
    if folder:
        try:
            os.unlink(os.path.join(folder, file_name(state["sessionId"], state["item"] or state["runId"])))
        except OSError:
            pass


def remembered_engine(runner, world, organization, workflow):
    folder = runner.state_dir(world, create=False)
    try:
        with open(os.path.join(folder, ENGINES_FILE), encoding="utf-8") as handle:
            return json.load(handle).get("%s/%s" % (organization, workflow))
    except (OSError, TypeError, ValueError, AttributeError):
        return None


def remember_engine(runner, world, organization, workflow, engine):
    folder = runner.state_dir(world, create=True)
    try:
        with open(os.path.join(folder, ENGINES_FILE), encoding="utf-8") as handle:
            known = json.load(handle)
        known = known if isinstance(known, dict) else {}
    except (OSError, ValueError):
        known = {}
    known["%s/%s" % (organization, workflow)] = engine
    runner.write_file(folder, ENGINES_FILE, (json.dumps(known, sort_keys=True) + "\n").encode("utf-8"))


# --- calling DevStride ------------------------------------------------------------------------

def backoff(world):
    """The waits between tries: 90 seconds in all, or the tests' own beside the tests-only address."""
    test = world.env.get(TEST_BACKOFF_ENV)
    if test is not None and world.env.get("DEVSTRIDE_PLUGIN_TEST_URL"):
        try:
            return tuple(float(part) for part in test.split(",") if part.strip())
        except ValueError:
            return BACKOFF
    return BACKOFF


def call(runner, world, cwd, tool, arguments, patient=True):
    """One tool call to DevStride with this machine's key, tried again while DevStride cannot be
    reached (`patient`; else once). A refusal of the key, a tool DevStride does not offer, or an
    error DevStride answered with is never tried again."""
    try:
        module, key = world.key(cwd)
    except Exception:
        raise runner.Refuse("devstride-refused", "this machine has no DevStride key to carry the run on with")
    waits = (0,) + (backoff(world) if patient else ())
    for wait_seconds in waits:
        if wait_seconds:
            time.sleep(wait_seconds)
        try:
            return module.call_tool(tool, arguments, key, timeout=CALL_SECONDS, attempts=1)
        except module.Refused:
            raise runner.Refuse("devstride-refused", "DevStride would not take this machine's key")
        except module.Absent:
            raise runner.Refuse("devstride-absent", "this DevStride does not hand out steps yet (no %s)" % tool)
        except module.Unavailable as error:
            if error.unreachable or (error.code is not None and error.code >= 500) or error.detail is None:
                continue
            raise runner.Refuse("devstride-error", runner.shown(error.detail or str(error))[:300])
    raise Unreachable()


def base_facts(runner, world, cwd, contracts=None):
    """What the machine always says: HEAD and whether the checkout's config can be read."""
    facts = {}
    try:
        facts["head"] = world.head(cwd)
    except runner.GitFailed:
        facts["head"] = "unreadable"
    facts["config"] = {"state": "read" if repo_config(cwd, runner) is not None else "unreadable", "steps": {}}
    return facts


def repo_config(cwd, runner):
    try:
        with open(os.path.join(runner.checkout_top(cwd) or cwd, ".claude", "ds-config.json"), "rb") as handle:
            data = handle.read(runner.CONFIG_MAX_BYTES + 1)
        found = json.loads(data.decode("utf-8")) if len(data) <= runner.CONFIG_MAX_BYTES else None
        return found if isinstance(found, dict) else None
    except (OSError, ValueError, UnicodeDecodeError, RecursionError):
        return None


def work_out(runner, world, cwd, contracts, workflow, wanted, facts):
    """Add to `facts` each fact DevStride asked for, read from this checkout."""
    config = repo_config(cwd, runner)
    head = facts.get("head")
    for want in wanted or []:
        fact, step_id = want.get("fact") or "", want.get("stepId")
        if fact.startswith("observed.bindings.") and step_id:
            try:
                if head in (None, "unreadable"):
                    raise runner.GitFailed("HEAD cannot be read")
                bookkeeping = tuple(path for path in runner.bookkeeping_paths(config)
                                    if not world.is_directory(cwd, head, path))
                holds = runner.binding_holds(want.get("binding") or "none", want.get("proof"), world, cwd, head, bookkeeping)
                facts.setdefault("bindings", {})[step_id] = "holds" if holds else "stale"
            except runner.GitFailed:
                facts.setdefault("bindings", {})[step_id] = "unreadable"
        elif fact.startswith("observed.readable."):
            name = want.get("name")
            if isinstance(name, str) and name:
                facts.setdefault("readable", {})[name[:200]] = bool(world.readable(cwd, name))
        elif fact.startswith("observed.noChange.") and step_id:
            # A no-change verdict: whether the branch holds a change since its working base, read as
            # the runner's own no-change check reads it.
            base = want.get("base")
            try:
                if head in (None, "unreadable") or not isinstance(base, str):
                    raise runner.GitFailed("HEAD or the working base cannot be read")
                patch = world.patch_id(cwd, base, head)
                facts.setdefault("noChange", {})[step_id] = "none" if patch is None else "changed"
            except runner.GitFailed:
                facts.setdefault("noChange", {})[step_id] = "unreadable"
        elif fact.startswith("observed.config.steps.") and step_id:
            entry = contracts.get(want.get("contract") or "")
            rule = runner.config_skip(entry, config, want.get("payload") or {}, workflow) if entry else None
            facts["config"]["steps"][step_id] = entry["configSkip"].index(rule) if rule is not None else None
        elif fact == "observed.head":
            pass  # always sent
        elif fact == "observed.config":
            pass  # always sent
    return facts


def ask(runner, world, cwd, contracts, workflow, tool, arguments, extra_facts=None, patient=True):
    """A worker call, answering DevStride's questions about this checkout until it decides."""
    facts = base_facts(runner, world, cwd)
    if extra_facts:
        facts["conditionFacts"] = extra_facts
    for _ in range(FACTS_ROUNDS):
        answer = call(runner, world, cwd, tool, dict(arguments, facts=facts), patient=patient)
        if not isinstance(answer, dict):
            raise runner.Refuse("devstride-error", "DevStride answered with something that is not an object")
        if answer.get("outcome") != "FACTS_WANTED":
            return answer
        facts = work_out(runner, world, cwd, contracts, workflow, answer.get("wanted"), facts)
    raise runner.Refuse("devstride-error", "DevStride kept asking for facts this checkout gave it")


def refuse_for(runner, answer):
    outcome = answer.get("outcome")
    code = REFUSALS.get(outcome, "devstride-error")
    line = runner.shown(str(answer.get("message") or outcome))[:300]
    if outcome == "RUN_OPEN" and answer.get("openRunId"):
        line += "; resume run %s" % answer["openRunId"]
    if outcome == "HOLD_LIVE" and isinstance(answer.get("holder"), dict):
        holder = answer["holder"]
        line += " (session %s on %s, last report %s)" % (holder.get("sessionName") or holder.get("sessionId"),
                                                         holder.get("machine"), holder.get("lastReportAt"))
    if outcome == "PLUGIN_TOO_OLD" and answer.get("minimumPluginVersion"):
        line += " (/devstride:update, then /reload-plugins)"
    raise runner.Refuse(code, line)


def caller(runner, world, request, state=None):
    session = state["sessionId"] if state else runner.session_of(request, world)
    return {"sessionId": session, "machine": world.machine() or "unknown",
            "sessionName": world.env.get("DEVSTRIDE_SESSION") or None}


def adopt_answer(runner, world, state, answer):
    """Keep the hold DevStride gave, and hand the action back in the runner's own shape."""
    hold = answer.get("hold")
    action = answer.get("action") or {}
    state["hold"] = None if not isinstance(hold, dict) else {
        "token": hold.get("token"), "stepId": hold.get("stepId"), "attempt": hold.get("attempt"),
        "contract": ((action.get("step") or {}).get("contract") if action.get("action") == "run" else None)}
    state["pending"] = None
    if action.get("action") == "finished":
        forget(runner, world, state)
    else:
        write(runner, world, state)
    out = dict(action)
    out.setdefault("runId", state["runId"])
    out["engine"] = "devstride"
    if answer.get("decided"):
        out["decided"] = answer["decided"]
    return out


def unreachable(state, step_id):
    return {"action": "devstride-unreachable", "runId": state["runId"] if state else None, "engine": "devstride",
            "stepId": step_id, "say": UNREACHABLE_LINE % (step_id or "its start")}


def send_pending(runner, world, contracts, state):
    """The answer DevStride has not acknowledged, sent before anything else."""
    pending = state.get("pending")
    if not pending:
        return None
    answer = ask(runner, world, state["cwd"], contracts, state["workflowId"], "complete_workflow_step",
                 dict(pending, **caller(runner, world, None, state)))
    if answer.get("outcome") == "ok":
        return adopt_answer(runner, world, state, answer)
    state["pending"] = None
    write(runner, world, state)
    refuse_for(runner, answer)


# --- the commands -----------------------------------------------------------------------------

def start(runner, world, request, contracts):
    definition = request.get("definition")
    if definition is None and isinstance(request.get("definitionFile"), str):
        try:
            definition = runner.read_definition_file(request["definitionFile"])
        except runner.Refuse:
            raise NotEngine()
    workflow = definition.get("id") if isinstance(definition, dict) else None
    context = request.get("context")
    if (workflow not in SWITCHABLE or not isinstance(context, dict) or request.get("rehearsal") is True
            or request.get("beside") is True):
        raise NotEngine()
    replacing = request.get("replace") is True
    cwd = context.get("cwd", os.getcwd())
    if not isinstance(cwd, str) or not os.path.isdir(cwd):
        raise NotEngine()
    cwd = os.path.realpath(cwd)
    if runner.history_off(world, cwd):
        raise NotEngine()
    runner.see_switch(world, None, None, cwd)  # a command of the session, as handle's others are
    item = runner.item_of(context.get("item"))
    session = runner.session_of(request, world)
    folder = runner.state_dir(world, create=False)
    if folder and item and os.path.lexists(os.path.join(folder, runner.state_name(session, item, None))):
        raise NotEngine()  # a run this machine decides is already open for the item: its own path answers
    held_path = os.path.join(folder, file_name(session, item)) if folder and item else None
    held = read(runner, world, held_path) if held_path and os.path.lexists(held_path) else None
    if held is not None and not replacing:
        raise runner.Refuse("run-open", "this session already has a run DevStride hands out for %s; resume it" % item)
    try:
        organization = world.key(cwd)[1].get("DEVSTRIDE_ORG_ID")
    except Exception:
        raise NotEngine()  # no key on this machine: nothing to ask
    shared = dict((key, value) for key, value in context.items() if key != "cwd")
    shared["repository"] = runner.REPORT.read_repository(cwd)
    if workflow == "build":
        # Whether this repository takes plan slots at all (parallel-building.md: only with the
        # devstride claims provider); without them DevStride does not ask for one.
        claims = (repo_config(cwd, runner) or {}).get("claims")
        shared["planSlots"] = isinstance(claims, dict) and claims.get("provider") == "devstride"
    arguments = dict(caller(runner, world, request), workflowId=workflow, itemNumber=item, context=shared,
                     trigger=context.get("trigger", definition.get("startsWhen", "item-picked-up")),
                     pluginVersion=runner.CLAIMS.plugin_version(runner.PLUGIN_ROOT), catalogHash=runner.catalog_hash())
    # Patient only for a workflow this machine last heard DevStride hands out, or a replace of a run
    # it holds: every other start asks once, so a DevStride that is down never delays a run this
    # machine decides itself.
    patient = held is not None or remembered_engine(runner, world, organization, workflow) == "devstride"
    try:
        answer = ask(runner, world, cwd, contracts, workflow, "start_workflow_run", arguments, patient=patient)
        if answer.get("outcome") == "CATALOG_REQUIRED":
            # DevStride does not hold this plugin's step contracts yet (a newer or older plugin than the
            # server's own): sent once, as the runner's history does, then the same start again. Asking
            # for them says DevStride hands this workflow out, so from here the run is never decided on
            # the machine: a refused upload is said, and one that cannot be sent waits.
            patient = True
            remember_engine(runner, world, organization, workflow, "devstride")
            call(runner, world, cwd, runner.CATALOG_TOOL,
                 {"catalog": runner.CATALOG_DOCUMENT, "pluginVersion": arguments["pluginVersion"] or "0.0.0"},
                 patient=patient)
            answer = ask(runner, world, cwd, contracts, workflow, "start_workflow_run", arguments, patient=patient)
        if replacing and answer.get("outcome") == "RUN_OPEN" and answer.get("openRunId"):
            # replace: the open run DevStride holds ends as interrupted there, then the new one starts.
            patient = True  # DevStride holds a run for this item: never decided on the machine now
            closed = ask(runner, world, cwd, contracts, workflow, "resume_workflow_run",
                         dict(caller(runner, world, request), runId=answer["openRunId"], close=True,
                              pluginVersion=arguments["pluginVersion"]), patient=True)
            if closed.get("outcome") != "ok":
                refuse_for(runner, closed)
            if held is not None:
                forget(runner, world, held)
            answer = ask(runner, world, cwd, contracts, workflow, "start_workflow_run", arguments, patient=True)
    except Unreachable:
        if patient:
            return unreachable(None, None)
        raise NotEngine()
    except runner.Refuse as refusal:
        if refusal.code in ("devstride-absent", "devstride-refused", "devstride-error") and not patient:
            raise NotEngine()  # an older DevStride, or a key it will not take: decided here as before
        raise
    if answer.get("engine") == "plugin":
        remember_engine(runner, world, organization, workflow, "plugin")
        raise NotEngine()
    if answer.get("engine") != "devstride" and not patient:
        raise NotEngine()  # not an answer from a DevStride that hands steps out: decided here as before
    remember_engine(runner, world, organization, workflow, "devstride")
    if answer.get("outcome") != "ok":
        refuse_for(runner, answer)
    state = {"engine": "devstride", "runId": answer["runId"], "workflowId": workflow, "item": item,
             "sessionId": session, "cwd": cwd, "hold": None, "pending": None, "startedAt": world.now()}
    out = adopt_answer(runner, world, state, answer)
    out.update(definitionSource="devstride", notice=None)
    return out


def next_step(runner, world, request, contracts, path, state):
    try:
        sent = send_pending(runner, world, contracts, state)
        if sent is not None:
            return sent
        hold = state.get("hold") or {}
        answer = ask(runner, world, state["cwd"], contracts, state["workflowId"], "next_workflow_step",
                     dict(caller(runner, world, request, state), runId=state["runId"], holdToken=hold.get("token")),
                     extra_facts=runner.facts_of(request) or None)
    except Unreachable:
        return unreachable(state, (state.get("hold") or {}).get("stepId"))
    if answer.get("outcome") != "ok":
        refuse_for(runner, answer)
    return adopt_answer(runner, world, state, answer)


def read_answer(runner, entry, output):
    """A step's answer as the runner reads it: verdict, evidence, result and proof, secrets withheld."""
    parsed = runner.parse_verdict(entry, output) if isinstance(output, str) and entry else None
    digest = hashlib.sha256((output if isinstance(output, str) else "").encode("utf-8")).hexdigest()
    if parsed is None:
        return {"verdictLine": "No verdict", "value": None, "evidence": [], "result": None, "proof": None,
                "outputHash": digest}
    value, detail = parsed
    if runner.has_secret(detail):
        detail = runner.WITHHELD
    line = runner.REPORT.clean_verdict("%s: %s %s" % (entry["verdict"]["label"], value["value"], detail))
    lines, text = runner.split_output(output)
    result, proof, links, problem = runner.read_result(entry, text)
    # Scrubbed as the runner's own history is (event_value): a credential in a result, a proof or a
    # link never leaves the machine, nor is it kept in the run's file.
    answer = {"verdictLine": line, "value": value["value"],
              "evidence": runner.REPORT.clean_evidence([l for l in lines if not runner.has_secret(l)]),
              "links": runner.event_value(links or {}), "result": runner.event_value(result),
              "proof": runner.event_value(proof), "outputHash": digest}
    if problem:
        answer["resultUnreadable"] = runner.shown(problem)[:200]
    return answer


def done(runner, world, request, contracts, path, state):
    step_id, attempt = request.get("stepId"), request.get("attempt")
    if isinstance(attempt, bool) or not isinstance(attempt, int) or not isinstance(step_id, str):
        raise runner.Refuse("bad-request", "done names the step (stepId) and its attempt (a whole number)")
    hold = state.get("hold") or {}
    contract = hold.get("contract") if hold.get("stepId") == step_id else None
    entry = contracts.get(contract) if contract else None
    if entry is None:
        raise runner.Refuse("not-current-step", "DevStride handed this session no attempt %s of step %s" % (attempt, step_id))
    pending = {"runId": state["runId"], "holdToken": hold.get("token"), "stepId": step_id, "attempt": attempt,
               "answer": read_answer(runner, entry, request.get("output"))}
    state["pending"] = pending
    write(runner, world, state)  # kept before it is sent: a lost answer is sent again, never lost
    try:
        out = send_pending(runner, world, contracts, state)
    except Unreachable:
        return unreachable(state, step_id)
    out["recorded"] = {"stepId": step_id, "attempt": attempt, "verdict": pending["answer"]["verdictLine"]}
    return out


def wait(runner, world, request, path, state):
    step_id, attempt, reason = request.get("stepId"), request.get("attempt"), request.get("reason", "Waiting")
    hold = state.get("hold") or {}
    if hold.get("stepId") != step_id or hold.get("attempt") != attempt:
        raise runner.Refuse("not-current-step", "DevStride handed this session no attempt %s of step %s" % (attempt, step_id))
    if not isinstance(reason, str) or not runner.REPORT.clean_verdict(reason):
        raise runner.Refuse("bad-request", "reason is one line saying what the step waits for")
    reason = runner.WITHHELD if runner.has_secret(reason) else runner.REPORT.clean_verdict(reason)[:200]
    try:
        answer = call(runner, world, state["cwd"], "heartbeat_workflow_step",
                      dict(caller(runner, world, request, state), runId=state["runId"], holdToken=hold.get("token"),
                           waitReason=reason))
    except Unreachable:
        return unreachable(state, step_id)
    if answer.get("outcome") != "ok":
        refuse_for(runner, answer)
    return {"runId": state["runId"], "engine": "devstride", "waiting": {"stepId": step_id, "attempt": attempt, "reason": reason}}


def resume(runner, world, request, contracts):
    path, state = find(runner, world, request)
    wanted = request.get("workflow")
    if state is not None and isinstance(wanted, str) and wanted != state.get("workflowId"):
        # Each entry resumes only its own workflow's run, as the runner's own resume does: a Plan or a
        # Rebalance never walks this session's open Build on the same item, nor the other way round.
        raise runner.Refuse("other-workflow", "this session's open run for %s is the %s workflow, not %s; finish it "
                            "with its own entry, or close it" % (state.get("item") or state.get("runId"),
                                                                 state.get("workflowId"), wanted))
    session = runner.session_of(request, world)
    cwd = os.path.realpath(request.get("cwd", os.getcwd())) if isinstance(request.get("cwd", os.getcwd()), str) else None
    runner.see_switch(world, None, None, state.get("cwd") if state is not None else cwd)  # as handle's other commands
    patient = True
    if state is None:
        workflow = request.get("workflow")
        item, run_id = runner.item_of(request.get("item")), request.get("runId")
        if workflow not in SWITCHABLE or cwd is None or not os.path.isdir(cwd) or runner.history_off(world, cwd):
            raise NotEngine()
        folder = runner.state_dir(world, create=False)
        if folder and os.path.lexists(os.path.join(folder, runner.state_name(session, item, run_id))):
            raise NotEngine()  # this machine's own run: its own path carries it on
        try:
            organization = world.key(cwd)[1].get("DEVSTRIDE_ORG_ID")
        except Exception:
            raise NotEngine()  # no key on this machine: nothing to ask
        # Patient only for a workflow this machine last heard DevStride hands out: otherwise one
        # quick question, and anything but a run DevStride holds goes to the runner's own resume.
        patient = remembered_engine(runner, world, organization, workflow) == "devstride"
        state = {"engine": "devstride", "runId": run_id, "workflowId": workflow, "item": item, "sessionId": session,
                 "cwd": cwd, "hold": None, "pending": None, "startedAt": world.now()}
    else:
        try:
            sent = send_pending(runner, world, contracts, state)
        except Unreachable:
            return unreachable(state, (state.get("hold") or {}).get("stepId"))
        except runner.Refuse as refusal:
            if refusal.code != "stale-hold":
                raise
            sent = None  # another session took the run over: picked up again below
        if sent is not None and request.get("answer") is None and request.get("close") is not True:
            return sent
    answer_text = request.get("answer")
    said = runner.CONFIRM_ANSWER.match(answer_text) if isinstance(answer_text, str) else None
    arguments = dict(caller(runner, world, request, None), pluginVersion=runner.CLAIMS.plugin_version(runner.PLUGIN_ROOT))
    if isinstance(answer_text, str):
        arguments["answer"] = runner.event_answer(answer_text)  # withheld whole when it holds a credential
    if said:
        arguments["confirm"] = said.group(1).lower()
    if request.get("landed") is False:
        arguments["landed"] = False
    if request.get("close") is True:
        arguments["close"] = True
    if state.get("runId"):
        arguments["runId"] = state["runId"]
    else:
        arguments.update(workflowId=state["workflowId"], itemNumber=state["item"])
    try:
        answer = ask(runner, world, state["cwd"], contracts, state["workflowId"], "resume_workflow_run", arguments,
                     patient=patient)
    except Unreachable:
        if not patient:
            raise NotEngine()
        return unreachable(state, (state.get("hold") or {}).get("stepId"))
    except runner.Refuse as refusal:
        if refusal.code in ("devstride-absent", "devstride-refused", "devstride-error") and not patient:
            raise NotEngine()
        raise
    if answer.get("outcome") == "NO_OPEN_RUN" and not state.get("hold"):
        raise NotEngine()  # nothing DevStride holds for it: the runner's own resume says so
    if answer.get("engine") != "devstride" and not patient:
        raise NotEngine()  # not an answer from a DevStride that hands steps out
    if answer.get("outcome") != "ok":
        refuse_for(runner, answer)
    state["runId"] = answer.get("runId") or state["runId"]
    state["sessionId"] = session
    return adopt_answer(runner, world, state, answer)


def status_of(state):
    hold = state.get("hold") or {}
    position = {"stepId": hold.get("stepId"), "attempt": hold.get("attempt")} if hold.get("stepId") else None
    line = ("| Step | Attempt | Handed out by |\n|---|---|---|\n| %s | %s | DevStride |" % (
        hold.get("stepId") or "-", hold.get("attempt") or "-"))
    return {"runId": state["runId"], "engine": "devstride", "state": "running", "position": position,
            "pendingAnswer": bool(state.get("pending")), "parkedAt": None, "table": line,
            "history": {"events": 0, "unsent": 0, "stopped": None, "off": False}}
