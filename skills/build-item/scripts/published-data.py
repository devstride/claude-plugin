#!/usr/bin/env python3
"""May this change to published data land? The published-data gate merge-story runs before every merge.

A repository declares, in `.claude/ds-config.json` `publishedData`, the files its consumers read
(an API's schema, a site's data, an export): each declaration names its `paths`, the `test`
command that proves what consumers see, what that test `proves` (for the person who reads the
notice), and the DevStride user who `owner`s it. A change touching any declared path lands only
once that test passed on the commit that lands AND a notice to the owner was recorded on the item.
A recorded, blocking step, never a judged comment (`skills/merge-story/references/published-data.md`).

  gate    stdin {"base", "head"?, "config"?, "paths"?, "receiptsDir"?, "results"?}
          stdout {"verdict": "none"|"passed"|"failed", "head", "touched": [{"name", "paths",
                  "owner", "proves", "test", "passed", "exitCode", "outputTail"}]}
          Runs each touched declaration's test in the repository's top folder (from the config,
          never from the request) and keeps the result for this head. `results` ({name: exit code})
          stands in for running them: the fixtures' mode, never the loop's. With `config` and
          `paths` in the request, `results` is required: a test the request carries never runs.
  record  stdin {"base", "head"?, "config"?, "paths"?, "receiptsDir"?,
                 "notices": [{"name", "commentId", "owner"}]}
          stdout {"verdict": "clear", "mergeBody": [...]}; exit 2 naming what is missing: a touched
          declaration whose test has not passed on this head, or whose notice is not recorded.

Paths match anchored: a declared path ending in `/` is a folder and matches every file under it;
any other declared path matches that one file exactly. Never a bare substring, never a pattern.
Exit 0 answered, 2 refused (one line on stderr). No network.
"""
import json
import os
import re
import subprocess
import sys

TEST_TIMEOUT = 1800
TAIL = 600
NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9 ._-]{0,79}$")
GLOB = re.compile(r"[*?\[\]]")


class Refusal(Exception):
    pass


def git(cwd, *args):
    done = subprocess.run(["git"] + list(args), cwd=cwd, capture_output=True, text=True)
    if done.returncode != 0:
        raise Refusal("git %s failed: %s" % (args[0], done.stderr.strip().splitlines()[-1:] or ["no output"]))
    return done.stdout


def top_folder():
    return git(os.getcwd(), "rev-parse", "--show-toplevel").strip()


def declarations(config):
    """The repository's declarations, each checked; any fault refuses (a gate never guesses)."""
    entries = (config or {}).get("publishedData")
    if entries is None:
        return []
    if not isinstance(entries, list):
        raise Refusal("publishedData must be a list")
    seen, kept = set(), []
    for index, entry in enumerate(entries):
        where = "publishedData[%d]" % index
        if not isinstance(entry, dict):
            raise Refusal("%s must be an object" % where)
        name = entry.get("name")
        if not isinstance(name, str) or not NAME.match(name):
            raise Refusal("%s.name must be 1 to 80 letters, digits, spaces, dots, hyphens or underscores" % where)
        if name in seen:
            raise Refusal("%s.name %s is used twice" % (where, json.dumps(name)))
        seen.add(name)
        paths = entry.get("paths")
        if not isinstance(paths, list) or not paths:
            raise Refusal("%s.paths must list at least one path" % where)
        for path in paths:
            if (not isinstance(path, str) or not path or path.startswith("/") or "\\" in path or GLOB.search(path)
                    or any(part in ("", ".", "..") for part in path.rstrip("/").split("/"))):
                raise Refusal("%s.paths: %s is not a repository-relative file or folder (a folder ends in /; no patterns)"
                              % (where, json.dumps(path)))
        for key in ("test", "proves", "owner"):
            if not isinstance(entry.get(key), str) or not entry[key].strip():
                raise Refusal("%s.%s must be a non-empty string" % (where, key))
        kept.append({"name": name, "paths": list(paths), "test": entry["test"], "proves": entry["proves"].strip(),
                     "owner": entry["owner"].strip()})
    return kept


def matches(declared, path):
    return path.startswith(declared) if declared.endswith("/") else path == declared


def touched_by(decls, paths):
    found = []
    for decl in decls:
        hit = sorted(set(path for path in paths for declared in decl["paths"] if matches(declared, path)))
        if hit:
            found.append(dict(decl, touchedPaths=hit))
    return found


def inputs(request):
    if not isinstance(request.get("base"), str) or not request["base"]:
        raise Refusal("base is required: the ref the change lands on")
    head = request.get("head") or "HEAD"
    git_free = "config" in request and "paths" in request
    if git_free:
        config, paths = request["config"], request["paths"]
        if not isinstance(paths, list) or not all(isinstance(p, str) for p in paths):
            raise Refusal("paths must be a list of file paths")
        if not isinstance(head, str) or head == "HEAD":
            raise Refusal("head is required with config and paths")
        top = None
    else:
        top = top_folder()
        try:
            with open(os.path.join(top, ".claude", "ds-config.json"), encoding="utf-8") as handle:
                config = json.load(handle)
        except FileNotFoundError:
            config = {}
        except ValueError:
            raise Refusal(".claude/ds-config.json is not JSON")
        head = git(top, "rev-parse", "--verify", head + "^{commit}").strip()
        paths = [line for line in git(top, "diff", "--name-only", "--no-renames", "%s...%s" % (request["base"], head)).splitlines() if line]
    return top, head, declarations(config), paths


def receipts_dir(request, top):
    folder = request.get("receiptsDir")
    if not folder:
        if top is None:
            raise Refusal("receiptsDir is required with config and paths")
        common = git(top, "rev-parse", "--git-common-dir").strip()
        folder = os.path.join(top if not os.path.isabs(common) else "", common, "devstride", "published-data")
    os.makedirs(folder, exist_ok=True)
    return folder


def receipt_path(folder, head):
    if not re.match(r"^[0-9a-f]{7,64}$", head):
        raise Refusal("head must be a commit id")
    return os.path.join(folder, "%s.json" % head)


def run_test(top, command):
    try:
        done = subprocess.run(["bash", "-c", command], cwd=top, capture_output=True, text=True, timeout=TEST_TIMEOUT)
        return done.returncode, (done.stdout + done.stderr)[-TAIL:]
    except subprocess.TimeoutExpired:
        return 124, "the test ran past %d seconds" % TEST_TIMEOUT


def command_gate(request):
    top, head, decls, paths = inputs(request)
    touched = touched_by(decls, paths)
    given = request.get("results")
    if given is not None and not isinstance(given, dict):
        raise Refusal("results must map a declaration's name to its test's exit code")
    if touched and given is None and top is None:
        # config and paths in the request are the fixtures' mode: a test command the request
        # carries is never run, only one the repository's own config declares.
        raise Refusal("config and paths given: results is required, since a test is run only from the repository's own config")
    rows = []
    for decl in touched:
        if given is not None:
            code, tail = given.get(decl["name"], 1), ""
        else:
            code, tail = run_test(top, decl["test"])
        rows.append({"name": decl["name"], "paths": decl["touchedPaths"], "owner": decl["owner"], "proves": decl["proves"],
                     "test": decl["test"], "passed": code == 0, "exitCode": code, "outputTail": tail})
    if touched:
        with open(receipt_path(receipts_dir(request, top), head), "w", encoding="utf-8") as handle:
            json.dump({"head": head, "results": [{"name": r["name"], "test": r["test"], "passed": r["passed"]} for r in rows]}, handle)
    verdict = "none" if not rows else ("passed" if all(r["passed"] for r in rows) else "failed")
    return {"verdict": verdict, "head": head, "touched": rows}


def command_record(request):
    top, head, decls, paths = inputs(request)
    touched = touched_by(decls, paths)
    if not touched:
        return {"verdict": "clear", "mergeBody": []}
    notices = request.get("notices")
    if not isinstance(notices, list):
        raise Refusal("notices must list the notice recorded for each touched declaration")
    try:
        with open(receipt_path(receipts_dir(request, top), head), encoding="utf-8") as handle:
            receipt = json.load(handle)
    except (OSError, ValueError):
        receipt = {}
    passed = dict((r.get("name"), r) for r in receipt.get("results", []) if isinstance(r, dict) and r.get("passed") is True)
    by_name = dict((n.get("name"), n) for n in notices if isinstance(n, dict))
    missing, body = [], []
    for decl in touched:
        result = passed.get(decl["name"])
        if not result or result.get("test") != decl["test"]:
            missing.append("%s: its test has not passed on %s" % (decl["name"], head[:12]))
            continue
        notice = by_name.get(decl["name"])
        if (not notice or not isinstance(notice.get("commentId"), str) or not notice["commentId"].strip()
                or notice.get("owner") != decl["owner"]):
            missing.append("%s: no notice to %s is recorded" % (decl["name"], decl["owner"]))
            continue
        body.append("Published data %s: test passed on %s; %s notified (comment %s)."
                    % (decl["name"], head[:12], decl["owner"], notice["commentId"].strip()))
    if missing:
        raise Refusal("published data not cleared: " + "; ".join(missing))
    return {"verdict": "clear", "mergeBody": body}


def main(argv):
    if len(argv) != 2 or argv[1] not in ("gate", "record"):
        sys.stderr.write("published-data: usage: published-data.py gate|record < request.json\n")
        return 2
    try:
        try:
            request = json.loads(sys.stdin.read())
        except ValueError:
            raise Refusal("the request is not JSON")
        if not isinstance(request, dict):
            raise Refusal("the request must be an object")
        answer = command_gate(request) if argv[1] == "gate" else command_record(request)
    except Refusal as refusal:
        sys.stderr.write("published-data: %s\n" % refusal)
        return 2
    sys.stdout.write(json.dumps(answer) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
