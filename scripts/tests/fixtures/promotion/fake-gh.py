#!/usr/bin/env python3
"""A fake `gh` for scripts/tests/promotion-checks.sh and promote.sh, served from FAKE_GH_STATE.

`api <path>` answers the file api/<path, query dropped, "/" as "__">.json (with a `ref=<r>` in the
query, api/<that>@<r>.json instead when it exists, `null` there meaning HTTP 404; absent: HTTP 404; a
.err file of that name instead: that text on stderr and exit 1); a file holding
{"__seq__": [a, b, ...]} answers a, then b, ..., the last one again and again. `api --method <M>
<path>` (any method but GET) answers api/<M>__<path as above>.json the same way, and answers `{}`
when there is no such file. A branch's tip (`git/ref/heads/<b>`) is read from tip-<b, "/" as "__">. `run list` answers
runs.json; `workflow run` appends a run (id 99, in progress) for the commit it names, unless a
file no-run exists. `run view <id> --json status,...` answers in_progress on the first read and
then run-<id>.json, and on that answer copies tip-after-<b> over tip-<b>; `--json jobs` answers
jobs-<id>.json. Every call is appended to calls.log."""
import json, os, sys

STATE = os.environ["FAKE_GH_STATE"]
args = sys.argv[1:]
with open(os.path.join(STATE, "calls.log"), "a") as handle:
    handle.write(json.dumps(args) + "\n")


def load(name, default=None):
    path = os.path.join(STATE, name)
    return json.load(open(path)) if os.path.exists(path) else default


def answer(value):
    print(json.dumps(value)); sys.exit(0)


def served(key):
    found = load("api/" + key + ".json")
    if isinstance(found, dict) and isinstance(found.get("__seq__"), list):
        count_file = os.path.join(STATE, "api", key + ".count")
        count = int(open(count_file).read()) if os.path.exists(count_file) else 0
        open(count_file, "w").write(str(count + 1))
        found = found["__seq__"][min(count, len(found["__seq__"]) - 1)]
    return found


if args[:1] == ["api"]:
    method = "GET"
    rest = args[1:]
    if rest[:1] in (["--method"], ["-X"]):
        method, rest = rest[1], rest[2:]
    path = rest[0].split("?")[0]
    key = path.replace("/", "__") if method == "GET" else method + "__" + path.replace("/", "__")
    if method == "GET" and "/git/ref/heads/" in path:
        tip = os.path.join(STATE, "tip-" + path.split("/git/ref/heads/")[1].replace("/", "__"))
        if not os.path.exists(tip):
            sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
        answer({"object": {"sha": open(tip).read().strip()}})
    failure = os.path.join(STATE, "api", key + ".err")
    if os.path.exists(failure):
        sys.stderr.write(open(failure).read()); sys.exit(1)
    query = rest[0].split("?", 1)[1] if "?" in rest[0] else ""
    refs = [q[4:].replace("/", "__") for q in query.split("&") if q.startswith("ref=")]
    if method == "GET" and refs and os.path.exists(os.path.join(STATE, "api", key + "@" + refs[0] + ".json")):
        key = key + "@" + refs[0]
    found = served(key)
    if found is None:
        if method != "GET":
            answer({})
        sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
    answer(found)
if args[:2] == ["run", "list"]:
    answer(load("runs.json", []))
if args[:2] == ["workflow", "run"]:
    if os.path.exists(os.path.join(STATE, "no-run")):
        print("dispatched"); sys.exit(0)
    commit = [a.split("=", 1)[1] for a in args if a.startswith("commit=")][0]
    runs = load("runs.json", [])
    runs.insert(0, {"databaseId": 99, "displayTitle": "Promote x (%s)" % commit, "status": "in_progress",
                    "conclusion": "", "url": "https://example.test/runs/99", "headBranch": "develop"})
    json.dump(runs, open(os.path.join(STATE, "runs.json"), "w"))
    print("dispatched"); sys.exit(0)
if args[:2] == ["run", "view"]:
    run_id, fields = args[2], args[args.index("--json") + 1]
    if fields == "jobs":
        answer(load("jobs-%s.json" % run_id, {"jobs": []}))
    reads = os.path.join(STATE, "reads-" + run_id)
    count = int(open(reads).read()) if os.path.exists(reads) else 0
    open(reads, "w").write(str(count + 1))
    if count == 0:
        answer({"status": "in_progress", "conclusion": "", "url": "https://example.test/runs/%s" % run_id})
    for name in os.listdir(STATE):
        if name.startswith("tip-after-"):
            os.replace(os.path.join(STATE, name), os.path.join(STATE, "tip-" + name[len("tip-after-"):]))
    answer(load("run-%s.json" % run_id))
if args[:2] == ["repo", "view"]:
    print("o/r"); sys.exit(0)
sys.stderr.write("fake gh: unexpected call %s\n" % args); sys.exit(1)
