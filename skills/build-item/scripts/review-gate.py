#!/usr/bin/env python3
"""May this landing go onto the release train? The one gate for a one-off's fast merge.

The single implementation of the rule in `skills/review-story/references/review-routes.md` ("A
larger or riskier fix gets its full review before it lands"): a train one-off lands when it is a
small fix (`routing.py small`, never a second copy of that rule), or when a LOCAL-FULL review
(`review` skill) settled on this same patch. `merge-story` runs `check` before every fast merge
onto the train; any other
tool that lands one-offs (a repository's own CLI) runs this file, never a copy. No network.

  check   stdin {"base", "head"?, "targetKind"?, "config"?, "receiptsDir"?,
                 "numstat"?, "tree"?, "mergeBase"?, "patchId"?}
          stdout {"verdict": "small"|"reviewed"|"not-applicable", "files", "lines", "riskFiles",
                  "reason", "mergeBody"}
  record  stdin {"base", "head"?, "cycles", "engines": [{"engine", "result", "reason"?}],
                 "findings": [{"id", "severity", "disposition", "note"?}], "config"?, "receiptsDir"?,
                 "tree"?, "mergeBase"?, "patchId"?} (tree, mergeBase and config together, with head, or all
                 from git)
          stdout {"receipt", "mergeBody"}
  round   stdin {"engines": [{"engine", "result", "reason"?}]}   (one review round, any path)
          stdout {"verdict": "ok", "returned": [...], "failed": [{"engine", "reason"}]}
  engine  stdin {"engine", "exitCode", "timedOut"?, "outputFile"}   (one CLI engine run)
          stdout {"engine", "result": "failed", "reason"} or {"engine", "result": "returned"}

`base` is the ref the one-off lands on (e.g. `origin/train/release`); `head` defaults to `HEAD`.
Run in the repository: the config (`.claude/ds-config.json`), the diff
(`git diff --numstat -z --no-renames <base>...<head>`), the head's tree and the merge base come
from git unless the request supplies `config`, `numstat`, `tree` and `mergeBase` (all four
together, with `head`: the fixtures' git-free mode, which may add `patchId`, the story's patch id,
since it has no git to compute one).

The story's patch id is `git patch-id --verbatim` (every byte counts, white space too) of `git diff
<mergeBase> <head>`, the files under `generated.paths` left out: a base merge rewrites generated
files, never the story's own change. `same_patch` is the one rule that carries a review to a later
head, and `train_receipts.py` applies the same function when the release reads the receipt back.

`check`:
- `targetKind` other than "train" (default "train") -> `not-applicable`: epic stories get their full
  review at the epic's release pull request.
- `releaseTrain.reviewEveryLanding` true -> every train landing needs the receipt below, small or
  not: the size rule only sizes the review (the reason says which), and the verdict is `reviewed`.
- `releaseTrain.smallFixes` not set -> `not-applicable`: the repository set no size rule.
- `small: true` -> `small`.
- else a receipt for this head whose tree and merge base match, and which is itself settled (the
  same rules `record` applies) -> `reviewed`.
- else, with no receipt for this head, a settled receipt over the same `base` for an earlier head
  that is an ancestor of this one and whose story patch id equals this head's (the train moved and
  was merged in, the change itself untouched) -> `reviewed`, carried forward: the `mergeBody` says
  so. The receipt's stored `patchId`, or, for one recorded without it, its own from git.
- else exit 2, one line naming the review to run. Never merge on a non-zero exit.

The receipt's first `mergeBody` line is the review's record in git: the landing's merge commit
carries it, and the release reads it back with `parse_receipt` (`release/scripts/train_receipts.py`),
so its wording changes only together with that parser.

**No result, no review.** An engine's `result` is `findings`, `no-findings` (its explicit verdict
that it found nothing) or `failed` with a one-line `reason`: a crash, kill, timeout, non-zero exit,
empty or unparseable output is not a result. `engine` decides the mechanical cases from the exit
status and the output file; output it passes as `returned` is read, and output that is not a review
is `failed` (unparseable). `round` exits 2 (FAILED) when no engine returned a result: nothing
settles, merges or counts as reviewed. A bare engine name says nothing about whether it returned,
so `record` refuses one, and `check` refuses a receipt written before results were kept (schema 1).

Each engine's result in `record` is its latest across the review, from the last cycle it ran: a
Claude-only follow-up cycle keeps the CLI engine's earlier result.

`record` (LOCAL-FULL, once it settled) writes the receipt `<receiptsDir>/<head>.json`; receiptsDir
defaults to `<git common dir>/devstride/reviews/local-full`, shared by every worktree of the
repository on this machine and never committed. It refuses a finding still open, a round with no
result, a `claude` review that did not return one (or, with `review.localCommand` set, no other
engine that did), or fewer than one cycle. A receipt is evidence for one head, tree and merge base,
and, through its `patchId`, for that same patch at a later head: a commit that changes the story's
patch needs a new review; a train merged in under an unchanged patch does not.

Exit 0 with an answer, 2 with one `review-gate: <reason>` line on stderr, 1 for anything else.
"""
import importlib.util
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROUTING = os.path.join(HERE, "routing.py")
CLOSED = ("fixed", "dismissed", "refuted", "deferred", "captured")
RESULTS = ("findings", "no-findings", "failed")
SCHEMA = 2
SHA = re.compile(r"^[0-9a-f]{40}([0-9a-f]{24})?$")


class Refuse(Exception):
    pass


def need(cond, reason):
    if not cond:
        raise Refuse(reason)


def text(value):
    return isinstance(value, str) and value.strip() != ""


def git(*args, stdin=None, raw=False):
    # Never git's literal-pathspec mode: the story's `:(top,literal)` paths would then match nothing.
    p = subprocess.run(["git", "--no-literal-pathspecs"] + list(args), capture_output=True, input=stdin)
    need(p.returncode == 0, "git %s failed: %s" % (" ".join(args[:3]), p.stderr.decode("utf-8", "replace").strip()[:200]))
    return p.stdout if raw else p.stdout.decode("utf-8", "surrogateescape")


def generated_paths(config):
    generated = config.get("generated")
    paths = generated.get("paths") if isinstance(generated, dict) else None
    need(paths is None or (isinstance(paths, list) and all(text(x) for x in paths)),
         "config: generated.paths must be a list of paths")
    return [x.strip("/") for x in paths or []]


def is_generated(path, patterns):
    """A path under `generated.paths`: an entry with `*` is a pattern (`routing.py`'s), any other
    entry the file itself or the folder holding it."""
    return any(routing_module().pattern_regex(p).match(path) if "*" in p else path == p or path.startswith(p + "/")
               for p in patterns)


LESSONS_FALLBACK = ".claude/ds-lessons.md"
PLAIN_PATH = re.compile(r"^[A-Za-z0-9._/-]{1,200}$")


def bookkeeping_paths(config):
    """The review's lessons store, which no check reads, so a change to it alone is no change to
    the reviewed patch: `lessonsDoc` (absent: .claude/ds-lessons.md; null: none). The step runner's
    `bookkeeping_paths` rule, kept equal to it by the runner's tests: a plain Markdown path inside the
    repository other than the config, else none."""
    path = config.get("lessonsDoc", LESSONS_FALLBACK) if isinstance(config, dict) else None
    if (not isinstance(path, str) or not PLAIN_PATH.match(path) or not path.endswith(".md")
            or path == ".claude/ds-config.json" or any(part in ("", ".", "..") for part in path.split("/"))):
        return ()
    return (path,)


def default_git(*args, stdin=None):
    return git(*args, stdin=stdin, raw=True)


DIFF = ("diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative", "--no-renames", "--src-prefix=a/",
        "--dst-prefix=b/", "--ignore-submodules=none", "--unified=3", "--diff-algorithm=myers", "--inter-hunk-context=0")


def story_patch_id(merge_base, head, config, run=default_git):
    """The story's own change as one id: `git patch-id --verbatim` (every byte counts, white space
    too) of `git diff <merge_base> <head>`, generated files and the lessons store (by exact name, so
    a directory named like it still counts) left out; None when nothing is left.
    `run(*args, stdin=None)` runs git and returns its stdout bytes (train_receipts passes its own)."""
    generated = generated_paths(config)
    bookkeeping = bookkeeping_paths(config)
    names = [n for n in run("diff", "--name-only", "-z", "--no-renames", "--no-relative", "--ignore-submodules=none", merge_base, head).decode(
        "utf-8", "surrogateescape").split("\0") if n and not is_generated(n, generated) and n not in bookkeeping]
    if not names:
        return None
    diff = run(*(DIFF + (merge_base, head, "--") + tuple(":(top,literal)" + n for n in names)))
    try:
        out = run("patch-id", "--verbatim", stdin=diff).decode("utf-8", "replace").split()
    except Refuse:
        raise Refuse("git patch-id --verbatim failed: a git too old to support --verbatim cannot carry a review")
    return out[0] if out else None


def same_patch(reviewed_head, reviewed_base, head, merge_base, config, run=default_git, reviewed_id=None):
    """The one rule for a review carried to a later head, used by `check` and by the release's
    `train_receipts.py`: the reviewed head is an ancestor of `head`, and the story's patch over each
    one's merge base is the same, byte for byte, generated files left out. `reviewed_id`, when
    given, is the reviewed side's id as `record` kept it."""
    try:
        run("merge-base", "--is-ancestor", reviewed_head, head)
    except Refuse:
        return False
    mine = story_patch_id(merge_base, head, config, run)
    return mine is not None and mine == (reviewed_id or story_patch_id(reviewed_base, reviewed_head, config, run))


_ROUTING = []


def routing_module():
    if _ROUTING:
        return _ROUTING[0]
    spec = importlib.util.spec_from_file_location("routing", ROUTING)
    routing = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(routing)

    def refuse(msg):
        raise Refuse(msg.replace("small: ", "", 1))
    routing.fail = refuse
    _ROUTING.append(routing)
    return routing


def small_rule(config, numstat):
    return routing_module().cmd_small({"config": config, "numstat": numstat})


def review_every_landing(config):
    """`releaseTrain.reviewEveryLanding` (the old `supportTrain` name read as routing reads it)."""
    value = routing_module().train_section(config).get("reviewEveryLanding")
    need(value is None or isinstance(value, bool), "config: releaseTrain.reviewEveryLanding must be true or false")
    return value is True


def subject(req, with_diff=True):
    need(isinstance(req, dict), "the request must be a JSON object")
    need(text(req.get("base")), "base is required: the ref the one-off lands on")
    keys = ("numstat", "tree", "mergeBase", "config") if with_diff else ("tree", "mergeBase", "config")
    pure = [k for k in keys if k in req]
    if pure:
        need(len(pure) == len(keys) and text(req.get("head")), "%s come together, with head" % ", ".join(keys))
        for key in ("head", "tree", "mergeBase"):
            need(SHA.match(req[key] or ""), "%s must be a full commit or tree id" % key)
        need(not with_diff or isinstance(req["numstat"], str), "numstat must be the text of git diff --numstat -z")
        need(req.get("patchId") is None or SHA.match(str(req["patchId"])), "patchId must be a full patch id")
        return req["head"], req["tree"], req["mergeBase"], req.get("numstat")
    need("patchId" not in req, "patchId comes only with the git-free fields: with git it is computed")
    head = git("rev-parse", "--verify", "%s^{commit}" % (req.get("head") or "HEAD")).strip()
    tree = git("rev-parse", "%s^{tree}" % head).strip()
    base = git("rev-parse", "--verify", "%s^{commit}" % req["base"]).strip()
    merge_base = git("merge-base", base, head).strip()
    numstat = git("diff", "--numstat", "-z", "--no-renames", "%s...%s" % (base, head)) if with_diff else None
    return head, tree, merge_base, numstat


def config_of(req):
    if "config" in req:
        need(isinstance(req["config"], dict), "config must be an object")
        return req["config"]
    root = git("rev-parse", "--show-toplevel").strip()
    path = os.path.join(root, ".claude", "ds-config.json")
    try:
        with open(path, encoding="utf-8") as f:
            config = json.load(f)
    except (OSError, ValueError) as err:
        raise Refuse("cannot read %s: %s" % (path, err))
    need(isinstance(config, dict), "%s is not a JSON object" % path)
    return config


def receipts_dir(req):
    if "receiptsDir" in req:
        need(text(req["receiptsDir"]), "receiptsDir must be a path")
        return req["receiptsDir"]
    common = git("rev-parse", "--path-format=absolute", "--git-common-dir").strip()
    return os.path.join(common, "devstride", "reviews", "local-full")


def one_line(value):
    return text(value) and "\n" not in value and "\r" not in value and len(value) <= 200


def engine_results(engines):
    """Each engine that ran and what it returned. Raises Refuse naming what is wrong."""
    need(isinstance(engines, list) and engines, "engines must list each engine that ran, with its result")
    clean, seen = [], set()
    for e in engines:
        need(isinstance(e, dict) and text(e.get("engine")),
             'each engine is {"engine", "result", "reason"?}: a bare name does not say whether it returned a result')
        name = e["engine"]
        need(name not in seen, "engine %s is listed twice" % name)
        seen.add(name)
        need(e.get("result") != "returned", "engine %s: `returned` (from `engine`) means read its output, then give "
             "findings, no-findings, or failed with reason unparseable" % name)
        need(e.get("result") in RESULTS, "engine %s: result must be %s" % (name, ", ".join(RESULTS)))
        reason = e.get("reason")
        if e["result"] == "failed":
            need(one_line(reason), "engine %s failed: give the reason in one line of at most 200 characters "
                 "(crashed, timed out, exited N, empty output, unparseable)" % name)
        else:
            need(reason is None or one_line(reason), "engine %s: reason must be one line of at most 200 characters" % name)
        clean.append({k: e[k] for k in ("engine", "result", "reason") if e.get(k) is not None})
    return clean


def returned(engines):
    return [e["engine"] for e in engines if e["result"] != "failed"]


def round_failed(engines):
    """The one wording of a round in which no engine returned a result."""
    return ("the review FAILED: no engine returned a result (%s). Nothing settles, merges or counts as reviewed: "
            "fix the engines and run the round again" % "; ".join("%s: %s" % (e["engine"], e["reason"]) for e in engines))


def settled(r, config):
    """The receipt's own claims: a settled LOCAL-FULL review. Raises Refuse naming what is wrong."""
    need(isinstance(r, dict) and r.get("mode") == "LOCAL-FULL", "not a LOCAL-FULL receipt")
    need(r.get("schema") == SCHEMA, "schema %r: it was recorded before each engine's result was kept, so it cannot "
         "show that any engine returned one" % r.get("schema"))
    cycles, findings = r.get("cycles"), r.get("findings")
    need(isinstance(cycles, int) and not isinstance(cycles, bool) and cycles >= 1, "cycles must be a whole number, at least 1")
    engines = engine_results(r.get("engines"))
    ok = returned(engines)
    if not ok:
        raise Refuse(round_failed(engines))
    need(any(e["engine"] == "claude" for e in engines), "engines must include claude: LOCAL-FULL always runs the Claude review")
    need("claude" in ok, "the claude review did not return a result (%s): a LOCAL-FULL without it is never recorded"
         % next(e.get("reason", "") for e in engines if e["engine"] == "claude"))
    review = config.get("review") if isinstance(config.get("review"), dict) else {}
    need(not text(review.get("localCommand")) or any(e != "claude" for e in ok),
         "engines must include a result from the configured CLI engine (review.localCommand): no engine but claude "
         "returned one, and a Claude-only LOCAL-FULL is never recorded")
    need(isinstance(findings, list), "findings must be a list (empty when there were none)")
    clean = []
    for f in findings:
        need(isinstance(f, dict) and text(f.get("id")) and text(f.get("severity")), "each finding needs an id and a severity")
        need(f.get("disposition") in CLOSED, "finding %s is %r: settle it first (%s)" % (f.get("id"), f.get("disposition"), ", ".join(CLOSED)))
        note = f.get("note")
        need(note is None or (isinstance(note, str) and "\n" not in note and len(note) <= 200), "finding %s: note must be one line of at most 200 characters" % f["id"])
        clean.append({k: f[k] for k in ("id", "severity", "disposition", "note") if f.get(k) is not None})
    need(clean or not any(e["result"] == "findings" for e in engines),
         "an engine returned findings but the findings list is empty: record each one with its disposition")
    r["engines"] = engines
    return clean


RECEIPT_LINE = re.compile(r"^Review: LOCAL-FULL at ([0-9a-f]{40}(?:[0-9a-f]{24})?) over (\S+) "
                          r"\(merge base ([0-9a-f]{12})\), ([0-9]+) cycle\(s\), engines: (.+)$", re.M)
ENGINE_LABEL = re.compile(r"([^\s,()]+) \((no findings|findings|failed: [^)]*)\)")


def parse_receipt(message):
    """The receipt `body` wrote into a merge commit's message, read back: {head, base, mergeBase,
    cycles, engines: [{engine, result}]}, or None when the message carries none. Only the first
    receipt line counts; a message is never searched for a second one."""
    m = RECEIPT_LINE.search(message or "")
    if not m:
        return None
    engines = [{"engine": e, "result": "failed" if r.startswith("failed") else r.replace(" ", "-")}
               for e, r in ENGINE_LABEL.findall(m.group(5))]
    return {"head": m.group(1), "base": m.group(2), "mergeBase": m.group(3), "cycles": int(m.group(4)),
            "engines": engines}


def label(e):
    return "%s (%s)" % (e["engine"], "failed: " + e["reason"] if e["result"] == "failed" else e["result"].replace("-", " "))


def body(receipt):
    lines = ["Review: LOCAL-FULL at %s over %s (merge base %s), %d cycle(s), engines: %s" % (
        receipt["head"], receipt["base"], receipt["mergeBase"][:12], receipt["cycles"], ", ".join(label(e) for e in receipt["engines"]))]
    for f in receipt["findings"]:
        lines.append("- %s %s %s%s" % (f["id"], f["severity"], f["disposition"], ": " + f["note"] if f.get("note") else ""))
    if not receipt["findings"]:
        lines.append("- no findings")
    return "\n".join(lines)


def check(req):
    head, tree, merge_base, numstat = subject(req)
    kind = req.get("targetKind", "train")
    need(text(kind), "targetKind must be a routing kind")
    if kind != "train":
        return {"verdict": "not-applicable", "files": 0, "lines": 0, "riskFiles": [],
                "reason": "a %s landing gets its full review at its release pull request" % kind, "mergeBody": ""}
    config = config_of(req)
    every = review_every_landing(config)
    # The lessons store is no part of the change's size either: a lesson noted after the review never
    # turns a small fix into one that needs a full review.
    skip = bookkeeping_paths(config)
    if numstat and numstat.endswith("\0"):  # a malformed one is left for the size rule to refuse
        numstat = "".join(row + "\0" for row in numstat.split("\0")
                          if row.strip("\n") and row.strip("\n").split("\t", 2)[-1] not in skip)
    small = small_rule(config, numstat)
    shape = {"files": small["files"], "lines": small["lines"], "riskFiles": small["riskFiles"]}
    unsized = small["reason"] == "releaseTrain.smallFixes is not set"
    if every:
        size = ("no size rule: review it at full depth" if unsized else
                "a small fix (%s): a sized review" % small["reason"] if small["small"] else
                "not a small fix (%s): a full review" % small["reason"])
    elif unsized:
        return dict(shape, verdict="not-applicable", reason="releaseTrain.smallFixes is not set: no size rule",
                    mergeBody="")
    elif small["small"]:
        return dict(shape, verdict="small", reason=small["reason"],
                    mergeBody="Review: small fix (%s), covered by the train's release review" % small["reason"])
    else:
        size = "not a small fix (%s)" % small["reason"]
    path = os.path.join(receipts_dir(req), head + ".json")
    try:
        with open(path, encoding="utf-8") as f:
            receipt = json.load(f)
    except OSError:
        receipt = None
    except ValueError:
        raise Refuse("the receipt %s is not JSON: delete it and review again" % path)
    run = "run /devstride:review local-full %s" % req["base"]
    if receipt is None:
        carried = carried_receipt(req, head, merge_base, config)
        if carried is not None:
            return dict(shape, verdict="reviewed",
                        reason="%s; LOCAL-FULL settled at %s, carried forward: the patch is unchanged" % (
                            size if every else small["reason"], carried["head"][:12]),
                        mergeBody=body(carried) + "\nReview carried forward from %s to %s: the story's patch is "
                        "unchanged since it was reviewed (git patch-id --verbatim, generated files left out)" % (
                            carried["head"], head))
        if every:
            raise Refuse("every train landing is reviewed before it lands (releaseTrain.reviewEveryLanding), and no "
                         "LOCAL-FULL review settled at %s or on this same patch; it is %s: %s" % (head[:12], size, run))
        raise Refuse("%s and no LOCAL-FULL review settled at %s or on this same patch: %s" % (size, head[:12], run))
    need(isinstance(receipt, dict) and receipt.get("head") == head, "the receipt %s names another head: %s" % (path, run))
    need(receipt.get("tree") == tree and receipt.get("mergeBase") == merge_base,
         "the LOCAL-FULL review at %s covered another diff (tree or merge base changed): %s" % (head[:12], run))
    try:
        settled(receipt, config)
    except Refuse as err:
        raise Refuse("the receipt %s is not a settled LOCAL-FULL review (%s): %s" % (path, err, run))
    return dict(shape, verdict="reviewed", reason="%s; LOCAL-FULL settled at %s" % (size if every else small["reason"], head[:12]),
                mergeBody=body(receipt))


def carried_receipt(req, head, merge_base, config):
    """A settled receipt over the same base for an earlier head that `same_patch` carries to this
    one, or None. The git-free mode, with no history to read, compares the stored ids alone."""
    pure = "tree" in req
    if pure and not req.get("patchId"):
        return None
    folder = receipts_dir(req)
    try:
        names = sorted(n for n in os.listdir(folder) if n.endswith(".json") and n != head + ".json")
    except OSError:
        return None
    for name in names:
        try:
            with open(os.path.join(folder, name), encoding="utf-8") as f:
                r = json.load(f)
        except (OSError, ValueError):
            continue
        if not (isinstance(r, dict) and r.get("base") == req["base"] and SHA.match(str(r.get("head")))
                and SHA.match(str(r.get("mergeBase")))):
            continue
        stored = r.get("patchId") if SHA.match(str(r.get("patchId"))) else None
        try:
            settled(r, config)
            carried = (stored == req["patchId"] if pure else
                       same_patch(r["head"], r["mergeBase"], head, merge_base, config, reviewed_id=stored))
        except Refuse:
            continue
        if carried:
            return r
    return None


def record(req):
    head, tree, merge_base, _ = subject(req, with_diff=False)
    config = config_of(req)
    receipt = {"schema": SCHEMA, "mode": "LOCAL-FULL", "base": req["base"], "head": head, "tree": tree, "mergeBase": merge_base,
               "cycles": req.get("cycles"), "engines": req.get("engines"), "findings": req.get("findings")}
    receipt["findings"] = settled(receipt, config)
    try:  # a git without --verbatim keeps no id: `check` then carries nothing, it never admits more
        patch = req.get("patchId") if "tree" in req else story_patch_id(merge_base, head, config)
    except Refuse:
        patch = None
    if patch:
        receipt["patchId"] = patch
    folder = receipts_dir(req)
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, head + ".json")
    with open(path + ".tmp", "w", encoding="utf-8") as f:
        json.dump(receipt, f, indent=1, ensure_ascii=False)
    os.replace(path + ".tmp", path)
    return {"receipt": path, "mergeBody": body(receipt)}


def round_(req):
    need(isinstance(req, dict), "the request must be a JSON object")
    engines = engine_results(req.get("engines"))
    ok = returned(engines)
    if not ok:
        raise Refuse(round_failed(engines))
    return {"verdict": "ok", "returned": ok,
            "failed": [{"engine": e["engine"], "reason": e["reason"]} for e in engines if e["result"] == "failed"]}


def engine(req):
    need(isinstance(req, dict) and text(req.get("engine")), "engine is required: the engine's name")
    name, code, path = req["engine"], req.get("exitCode"), req.get("outputFile")
    need(text(path), "outputFile is required: the file the engine's output went to")
    failed = lambda reason: {"engine": name, "result": "failed", "reason": reason}
    if req.get("timedOut") is True:
        return failed("timed out")
    if code is None:
        return failed("no exit status: it was killed or is still running")
    need(isinstance(code, int) and not isinstance(code, bool), "exitCode must be a whole number or null")
    if code != 0:
        return failed("exited %d" % code)
    try:
        with open(path, "rb") as f:
            output = f.read()
    except OSError as err:
        return failed("its output cannot be read: %s" % err.strerror)
    if not output.strip():
        return failed("empty output")
    return {"engine": name, "result": "returned"}


def main(argv):
    commands = {"check": check, "record": record, "round": round_, "engine": engine}
    if len(argv) != 2 or argv[1] not in commands:
        sys.stderr.write("review-gate: usage: review-gate.py check|record|round|engine < request.json\n")
        return 2
    try:
        request = json.loads(sys.stdin.read())
    except ValueError as err:
        sys.stderr.write("review-gate: the request is not JSON: %s\n" % err)
        return 2
    try:
        result = commands[argv[1]](request)
    except Refuse as err:
        sys.stderr.write("review-gate: %s\n" % str(err).replace("\n", " "))
        return 2
    sys.stdout.write(json.dumps(result, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Exception as err:  # never a traceback on the caller's screen
        sys.stderr.write("review-gate: internal error: %s\n" % err)
        sys.exit(1)
