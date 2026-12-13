#!/bin/bash
# Tests for the research skill: skills/research/scripts/research-pick.py against every case in
# research-pick-fixtures.json, run from a temporary folder that is not inside a git repository with
# PATH stripped of git; its refusal contract (exit 2, one `research-pick:` line, never a traceback);
# mutations of the helper that each must turn the cases red; and the skill text, whose own steps
# name no configuration file to read and run no git command, whose step 6 stops on a held, failed or
# stopped run keeping its story claim, and which says once when it runs inside a git repository,
# each text check proven by a mutation that turns it red. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PY="$(command -v python3)" || { echo "  FAIL python3 is required"; exit 1; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/research-pick.XXXXXX")" && TMP="$(cd "$TMP" && pwd -P)" || { echo "  FAIL no temporary folder"; exit 1; }
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/work"
ln -s "$PY" "$TMP/bin/python3"
FAIL=0
OUT="$(cd "$TMP/work" && env -i HOME="$TMP" PATH="$TMP/bin" "$TMP/bin/python3" - "$ROOT" "$TMP" <<'PY'
import json, os, re, shutil, subprocess, sys

root, tmp = sys.argv[1], sys.argv[2]
helper = os.path.join(root, "skills/research/scripts/research-pick.py")
fixtures = os.path.join(root, "skills/research/scripts/research-pick-fixtures.json")
skill = os.path.join(root, "skills/research/SKILL.md")
loop = os.path.join(root, "skills/research/references/research-loop.md")
rule = os.path.join(root, "skills/build-item/references/next-unblocked.md")
build = os.path.join(root, "skills/build-item/SKILL.md")
work = os.path.join(tmp, "work")
env = {"PATH": os.path.join(tmp, "bin"), "HOME": tmp}


def say(good, name, detail=""):
    print(("ok   " if good else "FAIL ") + name + ("" if good or not detail else " -> " + detail))


# --- the place it runs: no repository, no git ---------------------------------------------------
say(shutil.which("git", path=env["PATH"]) is None, "git is not on the PATH the helper runs with")
here, found = work, None
while True:
    if os.path.exists(os.path.join(here, ".git")):
        found = here
        break
    parent = os.path.dirname(here)
    if parent == here:
        break
    here = parent
say(found is None, "the folder it runs in is inside no git repository", found or "")
say(os.getcwd() == os.path.realpath(work), "the helper runs from the temporary folder")


# --- every fixture case ------------------------------------------------------------------------
fx = json.load(open(fixtures))


def run(path, args, body):
    return subprocess.run([sys.executable, "-B", path] + args, input=body, capture_output=True, text=True,
                          cwd=work, env=env)


def failures(path):
    """The names of the fixture cases the helper at `path` gets wrong."""
    bad = []
    for case in fx["cases"]:
        p = run(path, ["decide"], json.dumps(case["request"]))
        try:
            out = json.loads(p.stdout)
        except ValueError:
            out = None
        good = p.returncode == 0 and isinstance(out, dict)
        if good and out.get("action") == "pick":
            good = isinstance(out.pop("message", None), str)
        if not (good and out == case["expect"]):
            bad.append(case["name"])
    return bad


bad = failures(helper)
for case in fx["cases"]:
    say(case["name"] not in bad, case["name"])
say(len(fx["cases"]) >= 25, "the fixtures hold every pick and stop case (%d)" % len(fx["cases"]))
actions = set(case["expect"]["action"] for case in fx["cases"])
say(actions == {"pick", "stop"}, "the fixtures cover both answers")
for case in fx["errors"]:
    p = run(helper, ["decide"], json.dumps(case["request"]))
    lines = p.stderr.strip().split("\n")
    say(p.returncode == 2 and p.stdout == "" and len(lines) == 1 and lines[0].startswith("research-pick: "),
        "refuses: " + case["name"], "rc=%d %r" % (p.returncode, p.stderr))
for label, args, body in (("not JSON", ["decide"], "{"), ("no subcommand", [], "{}"),
                          ("unknown subcommand", ["pick"], "{}"), ("a JSON array", ["decide"], "[]")):
    p = run(helper, args, body)
    say(p.returncode == 2 and p.stderr.startswith("research-pick: ") and "Traceback" not in p.stderr and p.stdout == "",
        "refuses: " + label)
first = run(helper, ["decide"], json.dumps(fx["cases"][0]["request"]))
say("I101" in json.loads(first.stdout).get("message", ""), "a pick's message names the task")


# --- mutations of the helper: each must turn named cases red -------------------------------------
source = open(helper).read()
MUTATIONS = (
    ("an In Review blocker counted as satisfied",
     'missing = [b for b in item.get("blockedBy", []) if not finished(by_number[b])]',
     'missing = [b for b in item.get("blockedBy", []) if not (finished(by_number[b]) or awaiting_review(by_number[b]))]',
     "a task In Review never unblocks the next"),
    ("a flagged status no longer clearing blockers",
     'return item["done"] or item["clearsBlockers"]', 'return item["done"]',
     "a status that clears blockers unblocks the next, and is never picked again"),
    ("awaiting review no longer passed over",
     'elif awaiting_review(item):\n            review.append(number)', 'elif False:\n            pass',
     "three tasks awaiting review are counted and named"),
    ("waiting on a person no longer passed over",
     'if waiting_for_person(item):\n            person.append(number)', 'if False:\n            pass',
     "a task waiting on a person is passed over for a free one"),
    ("deferred items no longer skipped",
     'item["number"] not in deferred]', 'True]', "a deferred task is skipped"),
    ("held items no longer skipped",
     'elif number in held:', 'elif False:', "a task another agent holds is skipped"),
    ("the [N] title number dropped from the order",
     '(0, title_number) if title_number is not None else (1, ())', '(1, ())',
     "the [N] title number is the last tie-break, read as a number"),
    ("start date before priority",
     'return ((0, priority) if priority is not None else (1, 0),\n            (0, start[:10]) if start else (1, ""),',
     'return ((0, start[:10]) if start else (1, ""),\n            (0, priority) if priority is not None else (1, 0),',
     "priority orders first"),
)
for name, old, new, expect_red in MUTATIONS:
    if source.count(old) != 1:
        say(False, "mutation applies: " + name, "its target text is not in the helper exactly once")
        continue
    path = os.path.join(tmp, "mutant.py")
    with open(path, "w") as handle:
        handle.write(source.replace(old, new))
    red = failures(path)
    say(expect_red in red, "mutation turns red: " + name, "still green: " + expect_red)


# --- the skill text: no configuration file, no git -----------------------------------------------
GIT = re.compile(r"\bgit (-C|add|branch|checkout|cherry-pick|commit|config|diff|fetch|log|ls-remote|merge|merge-base|"
                 r"pull|push|rebase|reset|restore|rev-parse|show|stash|status|switch|symbolic-ref|tag|worktree)\b")
CONFIG = re.compile(r"ds-config|\.claude/[A-Za-z]")
FORBIDDEN_STEPS = re.compile(r"/devstride:(build-item|branch-feature|merge-story|lease-checkout|pr|review|push|release)\b"
                             r"|\b(pool\.checkout|gh (pr|api|run|workflow))\b|\bmark_done\b")


def text_faults(text):
    """What is wrong with the skill text, or [] when nothing is. An empty or wrong text is a fault."""
    faults = []
    if len(text) < 2000 or "research-pick.py\" decide" not in text:
        faults.append("the text is not the research skill (too short, or it never runs the pick)")
    for pattern, what in ((CONFIG, "reads a configuration file"), (GIT, "runs a git command"),
                          (FORBIDDEN_STEPS, "uses a repository step")):
        hit = pattern.search(text)
        if hit:
            faults.append("%s: %r" % (what, hit.group(0)))
    return faults


texts = {}
for path in (skill, loop):
    texts[path] = open(path).read() if os.path.isfile(path) else ""
combined = "\n".join(texts[p] for p in (skill, loop))
faults = text_faults(combined)
say(not faults, "the skill's own steps name no configuration file to read and run no git command", "; ".join(faults))
say(all(len(t) > 1000 for t in texts.values()), "both skill files are present and not empty")
for label, extra in (("a config read", "\nRead `.claude/ds-config.json` for the claims block.\n"),
                     ("a git command", "\nThen `git fetch origin` to see what landed.\n"),
                     ("a pull request", "\nOpen it with `gh pr create`.\n"),
                     ("an empty text", None)):
    mutated = "" if extra is None else combined + extra
    say(bool(text_faults(mutated)), "the text check turns red on " + label)

front = re.match(r"^---\nname: (\S+)\ndescription: \"[^\"\n]+\"\n---\n", texts[skill])
say(bool(front) and front.group(1) == "research", "the skill's frontmatter names it research")
say(texts[skill].count("${CLAUDE_PLUGIN_ROOT}/skills/research/references/research-loop.md") >= 1
    and "../" not in texts[skill] + texts[loop], "the skill points at its reference by the plugin path")
say(re.search(r"^load: contract$", texts[loop], re.M) is not None
    and re.search(r"^## Cited by\n\n- `skills/research/SKILL\.md`", texts[loop], re.M) is not None,
    "the reference is a contract and names its citer")
for needle in ("--limit", "--workflow",
               "No workflow applies to this item. Add DevStride starters, then pick Research and report on the "
               "item's Agent workflow field, or pass --workflow \"Research and report\"",
               "or after a task given by number, stop; else back to step 1."):
    say(needle in " ".join(texts[skill].split()), "the skill says what it does at " + needle.split(".")[0])
flat_loop = " ".join(texts[loop].split())
for needle, what in (
        ("runs once: the loop stops after it", "a task given by number runs once, never again and again"),
        ("ignoring case and surrounding spaces (none or several → say so, stop)",
         "--workflow takes a workflow's name, resolved to its id"),
        ("**The source check runs in a fresh agent**, never where the document was drafted",
         "the sources are checked by a fresh agent, never the one that drafted the document"),
        ("`run_in_background: false`) given only the document (the draft step's `done` `output` if it "
         "holds the draft, else where it was saved) and `instructions.text` framed by "
         "`instruction`; its whole answer is the step's `done` `output`",
         "the fresh agent gets only the document, from the draft's reply when it is only there, and the step's text"),
        ("`completed` when the workflow ended, whether or not it handed the task to review",
         "a run handed to review finishes completed, the task's status telling which")):
    say(needle in flat_loop, "the reference says: " + what)
say("research-and-report" not in texts[skill] + texts[loop], "no text suggests the starter's code key, which no organization's copy has as its id")


def outcome_faults(text):
    """Step 6's structure: completed loops; held/failed/stopped stop and keep the claim; waiting releases it."""
    block = re.search(r"^6\. \*\*After the run\*\*, by its outcome:\n((?:   .*\n)+)", text, re.M)
    if not block:
        return ["step 6 is missing"]
    bullets = dict((m.group(1), " ".join(m.group(2).split()))
                   for m in re.finditer(r"^   - ([^:\n]+):((?:.*\n)(?:     .*\n)*)", block.group(1), re.M))
    review = next((b for k, b in bullets.items() if k.startswith("`completed`")), "")
    stop = next((b for k, b in bullets.items() if k.startswith("`held`, `failed`, `stopped`")), "")
    wait = next((b for k, b in bullets.items() if k == "`waiting-for-person`"), "")
    faults = []
    if not (review and review.rstrip().endswith("else back to step 1.")):
        faults.append("completed does not go back to step 1")
    if not (stop and stop.rstrip().endswith("would be picked again at once.") and "then stop." in stop
            and "keep the story claim" in stop and "back to step 1" not in stop and "release the story claim" not in stop):
        faults.append("held, failed or stopped does not stop keeping the story claim")
    if not (wait and "release the story claim" in wait and wait.rstrip().endswith("then stop.") and "back to step 1" not in wait):
        faults.append("waiting-for-person does not release the story claim and stop")
    return faults


say(not outcome_faults(texts[skill]), "step 6: completed loops, held/failed/stopped stop and keep the claim, "
    "waiting-for-person releases it and stops", "; ".join(outcome_faults(texts[skill])))
for label, old, new in (
        ("a held run going back to step 1", "keep\n     the story claim", "go back to step 1 and keep\n     the story claim"),
        ("a held run releasing its claim", "keep\n     the story claim", "release\n     the story claim"),
        ("a held run carrying on", "when the session ends, so no other agent runs the task again at once), then stop.",
         "when the session ends, so no other agent runs the task again at once), then take the next task."),
        ("waiting keeping its claim", "`waiting-for-person`: say `say`, release the story claim",
         "`waiting-for-person`: say `say`, keep the story claim"),
        ("completed stopping", "else back to step 1.", "else stop."),
        ("step 6 renamed", "6. **After the run**", "6. **Afterwards**")):
    mutated = texts[skill].replace(old, new)
    say(mutated != texts[skill] and bool(outcome_faults(mutated)), "the step 6 check turns red on " + label)
flat = " ".join(texts[skill].split())
say(re.search(r"\*\*When the current folder is inside a git repository\*\* \([^)]*\), say so once before the first "
              r"task, and carry on: never refuse\.", flat) is not None,
    "the skill says once when it runs inside a git repository, and never refuses")
say(re.search(r"\*\*When the current folder is inside a git repository\*\* \([^)]*\), say so once before the first "
              r"task, and carry on: never refuse\.", flat.replace("carry on: never refuse", "stop: refuse")) is None,
    "the git repository check turns red when the skill refuses there")


# --- the canonical rule names this caller, and build-item never chooses it ------------------------
def rule_faults(text):
    faults = []
    section = re.search(r"^## Callers with no repository\n\n(.+?)\n\n## ", text, re.M | re.S)
    body = " ".join(section.group(1).split()) if section else ""
    if not (body and "Done or a status that clears blockers" in body and "In Review holds up the next" in body
            and "research-pick.py" in body):
        faults.append("the paragraph Callers with no repository is missing or no longer says the rule")
    if not re.search(r"^- `research` SKILL\.md and `research/references/research-loop\.md` \(Callers with no repository\)$",
                     text, re.M):
        faults.append("its Cited by names no research skill")
    return faults


def build_faults(text):
    if len(text) < 1000:
        return ["build-item's text is missing"]
    return ["build-item names the research skill"] if re.search(r"devstride:research\b|skills/research/", text) else []


rule_text, build_text = open(rule).read(), open(build).read()
say(not rule_faults(rule_text), "next-unblocked.md says how a caller with no repository applies the rule and cites research",
    "; ".join(rule_faults(rule_text)))
say(not build_faults(build_text), "build-item never chooses the research skill")
for label, mutated in (("the heading renamed", rule_text.replace("## Callers with no repository", "## Callers without git")),
                       ("In Review allowed to unblock", rule_text.replace("In Review holds up the next", "In Review unblocks the next")),
                       ("the citation dropped", rule_text.replace("- `research` SKILL.md and", "- `other` SKILL.md and"))):
    say(mutated != rule_text and bool(rule_faults(mutated)), "the rule check turns red on " + label)
say(bool(build_faults(build_text + "\nThen run /devstride:research on the plan.\n")) and bool(build_faults("")),
    "the build-item check turns red when it names research or is empty")
PY
)"
echo "$OUT" | sed 's/^/  /'
echo "$OUT" | grep -q '^FAIL' && FAIL=1
[ "$(echo "$OUT" | grep -c '^ok')" -ge 70 ] || { echo "  FAIL too few checks ran"; FAIL=1; }
exit $FAIL
