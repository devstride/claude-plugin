#!/bin/bash
# scripts/tests/behaviors-build.sh — the build agent builds to an item's behaviors: the rules it
# reads, where it reads them, and the tools the Build workflow hands an unattended session for
# them. Each entry names what goes wrong without it. White space and bold markers are collapsed
# before matching.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
export PYTHONDONTWRITEBYTECODE=1
python3 - "$ROOT" <<'PY'
import json, os, re, sys

ROOT = sys.argv[1]
flat = lambda text: re.sub(r"\s+", " ", text.replace("**", ""))
raw = lambda path: open(os.path.join(ROOT, path), encoding="utf-8").read()
REF, UB = "skills/ultracode-build/references/behaviors.md", "skills/ultracode-build/SKILL.md"
problems, passed = [], [0]


def check(name, ok, detail=""):
    if ok:
        passed[0] += 1
    else:
        problems.append("%s%s" % (name, (" -> %s" % (detail,)) if detail != "" else ""))


# (1) The reference: a contract file the build agent reads whole, ending with who cites it.
text = raw(REF)
check("(1) behaviors.md opens with its load: contract frontmatter", text.startswith("---\nload: contract\n---\n"))
sections = re.findall(r"^## (.+)$", text, re.M)
check("(1) behaviors.md ends with its Cited by section", sections[-1:] == ["Cited by"], sections)
check("(1) ... which names ultracode-build", "`skills/ultracode-build/SKILL.md`" in text.split("## Cited by", 1)[-1])

# (2) The build engine reads it, in full, after listing the item's behaviors; tests follow it.
body = flat(raw(UB))
check("(2) ultracode-build lists the item's behaviors and reads behaviors.md in full",
      "Call `list_behaviors` for the item." in body
      and "read `${CLAUDE_PLUGIN_ROOT}/skills/ultracode-build/references/behaviors.md` in full" in body)
check("(2) ... and names its tests as behaviors.md says", "Tests are named as `behaviors.md` says." in body)

# (3) The rules, each in the reference (home, text, what goes wrong without it).
ref = flat(text)
MUST = [
    ("the item number, a dot and its sequence (`I20130.1`)", "keys are made up or retyped in another shape"),
    ("ends with that key in square brackets", "a test carries the key where no report reads it"),
    ("End the test's reported name with the key in square brackets, one space after the name",
     "the key sits in a describe block or a comment, and no CI result names it"),
    ("lists every key in one bracket, separated by a comma and a space: `[I20130.1, I20130.2]`",
     "a test proving two behaviors is duplicated, or names one of them"),
    ("Never update or delete a behavior.", "an agent rewrites what a person wrote"),
    ("one per key outcome, scaled to the work, no fixed number",
     "every item gets the same three behaviors, or one behavior per line of code"),
    ("An item whose description is empty or does not say what should happen gets none",
     "behaviors are invented for an item nobody described"),
    ("call `create_behavior` only when the session lists it among its allowed tools, because a refused call ends an unattended session",
     "an unattended build dies on a permission prompt nobody answers"),
    ("say \"this DevStride does not offer behaviors yet\" once in the recap and build as before",
     "a build against an older DevStride stops, or retries a tool that is not there"),
    ("never retry in a loop, never stop", "a refused write stalls the build"),
    ("no empty or fake test is written to carry its key", "a key is reported covered by a test that proves nothing"),
    ("The result block does not change.", "the build contract's result grows a key every reader must learn"),
]
for needle, why in MUST:
    check("(3) behaviors.md says %r (%s)" % (needle, why), flat(needle) in ref)

# (4) The Build workflow hands an unattended session exactly the behavior tools it needs.
build = json.loads(raw("workflows/build.json"))
tools = build["unattended"]["allowedTools"]
for name in ("list_behaviors", "create_behavior"):
    for server in ("mcp__plugin_devstride_devstride__", "mcp__devstride__"):
        check("(4) Build allows %s%s" % (server, name), tools.count(server + name) == 1, tools.count(server + name))
whole = [rule for rule in tools if rule.startswith("mcp__") and ("__" not in rule[5:] or rule.endswith("*"))]
check("(4) Build never allows a whole connection, so every behavior write is named", not whole, whole)
check("(4) Build never allows updating or deleting a behavior",
      not [rule for rule in tools if re.search(r"__(update|delete)_behavior$", rule)])
check("(4) Build's tool rules stay at most 200", len(tools) <= 200, len(tools))

# (5) The build contract's result is unchanged by any of this.
catalog = json.loads(raw("schemas/step-contracts.json"))
result = catalog["contracts"]["build@1"]["result"]
check("(5) build@1's result keys are unchanged",
      result["required"] == ["deferrals", "deviations", "newWork", "dismissed", "scopeLine", "head"]
      and sorted(result["types"]) == sorted(["deferrals", "deviations", "newWork", "dismissed", "scopeLine", "head",
                                             "conclusion", "evidence", "checks"]), result)

for problem in problems:
    print("  FAIL %s" % problem)
if not problems:
    print("  ok   %d checks: the build agent builds to an item's behaviors" % passed[0])
sys.exit(1 if problems else 0)
PY
