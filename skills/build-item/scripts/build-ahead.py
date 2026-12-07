#!/usr/bin/env python3
"""Building a story ahead on a sibling's branch — standard library only; git is the only command run.

When nothing else is free, the build loop may take a story whose one unsatisfied blocker is a
sibling under the same release unit that another agent is building right now, and build on that
sibling's pushed branch. The rules are in `skills/build-item/references/build-ahead.md`.

  pick    stdin {"candidates": [{"item", "releaseUnit", "blockers": [{"item", "releaseUnit",
                 "satisfied": bool}]}] in rule order, "rows": [live story claim rows], "me",
                 "heads": ["<branch pushed on origin>", ...], "now"?, "tz"?}
          -> {"pick": {"item", "blocker", "branch", "by"} | null, "message": "..."}
          The first candidate that another holder does not hold, whose ONLY unsatisfied blocker is
          under the same release unit, held by another holder's live story claim whose recorded
          branch is in `heads`, and which is not itself built ahead (one level deep).
  mark    --branch <story branch> --on <blocker item> --from <blocker branch> --base <working base>
          records, in this checkout's git config, that the story branch was cut from the blocker's
          branch at its current origin tip, and the tip of origin/<base> it saw then
          -> "BUILD-AHEAD: MARKED <item> <commit>". A blocker branch already contained in
          origin/<base> (a branch just pushed at the integration tip, before any of its work) is
          refused, exit 2, nothing recorded: its tip would read as landed at once.
  status  --branch <story branch> --base <working base>
          -> "BUILD-AHEAD: NONE" | "BUILD-AHEAD: LANDED <item> <commit>" |
             "BUILD-AHEAD: WAITING <item> <from branch>"
          LANDED: the commit the story was cut from is on origin/<base> now AND was not on the base
          tip recorded at mark time, so the blocker has landed. A commit the recorded base already
          held (or a mark with no recorded base) is never LANDED: it stays WAITING.
  wait    --branch <story branch> --base <working base> [--minutes N] [--every S]
          fetches and asks `status` every S seconds (default 60) for up to N minutes (default 30,
          at most 240), and prints the last answer.

`claim_record.py` reads the mark into the story claim's payload as `buildAhead`, so other agents see
it and `pick` never builds on a story that is itself built ahead. Bad input exits 2 with one line
on stderr and no traceback; a git failure exits 1.
"""
import importlib.util
import json
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ON, FROM, AT, BASE = ("devstrideBuildAheadOn", "devstrideBuildAheadFrom", "devstrideBuildAheadAt",
                      "devstrideBuildAheadBase")


def load(name):
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


slots = load("plan-slot")
Refused = slots.Refused


def git(*args, check=True):
    out = subprocess.run(["git"] + list(args), capture_output=True, text=True, encoding="utf-8", errors="replace",
                         timeout=120)
    if check and out.returncode != 0:
        raise RuntimeError("git %s: %s" % (args[0], (out.stderr.strip().splitlines() or ["failed"])[-1]))
    return out


def pick(request):
    candidates = request.get("candidates")
    if not isinstance(candidates, list) or not all(isinstance(c, dict) and isinstance(c.get("item"), str)
                                                   for c in candidates):
        raise Refused("candidates must be a list of {item, releaseUnit, blockers}")
    heads = request.get("heads")
    if not isinstance(heads, list) or not all(isinstance(h, str) for h in heads):
        raise Refused("heads must be a list of branch names")
    rows, me, now, tz = slots.rows_of(request), slots.a_digest(request.get("me")), slots.clock(request), request.get("tz")
    held = {}
    for row in rows:
        if row.get("kind", "story") == "story" and slots.live(row, now) and row.get("holderDigest") != me:
            held.setdefault(row.get("key"), row)
    why = []
    for candidate in candidates:
        item, unit = candidate["item"], candidate.get("releaseUnit")
        blockers = candidate.get("blockers")
        if item in held or not isinstance(blockers, list) or not all(isinstance(b, dict) for b in blockers):
            continue
        open_ = [b for b in blockers if b.get("satisfied") is not True]
        if len(open_) != 1:
            why.append("%s has %d blockers not landed" % (item, len(open_)) if open_ else "%s is not blocked" % item)
            continue
        blocker = open_[0]
        row = held.get(blocker.get("item"))
        payload = (row or {}).get("payload") or {}
        if not unit or blocker.get("releaseUnit") != unit:
            why.append("%s waits on %s under another release unit" % (item, blocker.get("item")))
        elif row is None:
            why.append("%s waits on %s, which no other agent is building" % (item, blocker.get("item")))
        elif payload.get("buildAhead"):
            why.append("%s waits on %s, itself built ahead (one level only)" % (item, blocker.get("item")))
        elif payload.get("branch") not in heads:
            why.append("%s waits on %s, whose branch is not pushed yet" % (item, blocker.get("item")))
        else:
            return {"pick": {"item": item, "blocker": blocker["item"], "branch": payload["branch"],
                             "by": slots.who(row, tz)},
                    "message": "Building %s ahead on %s's branch %s (%s)." % (item, blocker["item"], payload["branch"],
                                                                             slots.who(row, tz))}
    return {"pick": None, "message": "Nothing to build ahead: %s." % ("; ".join(why) or "no candidate")}


def option(argv, name, default=None):
    if name in argv:
        index = argv.index(name)
        if index + 1 < len(argv):
            return argv[index + 1]
        raise Refused("%s needs a value" % name)
    if default is None:
        raise Refused("missing %s" % name)
    return default


def contains(commit, ref):
    """True when `ref` contains `commit`, False when it does not, None when git cannot tell."""
    code = git("merge-base", "--is-ancestor", commit, ref, check=False).returncode
    return True if code == 0 else False if code == 1 else None


def mark(argv):
    branch, item, source = option(argv, "--branch"), option(argv, "--on"), option(argv, "--from")
    base = option(argv, "--base")
    commit = git("rev-parse", "--verify", "origin/%s^{commit}" % source).stdout.strip()
    base_at = git("rev-parse", "--verify", "origin/%s^{commit}" % base).stdout.strip()
    held = contains(commit, base_at)
    if held is None:
        raise RuntimeError("git merge-base: cannot compare origin/%s with origin/%s" % (source, base))
    if held:
        raise Refused("nothing to build on yet: the blocker's branch holds nothing beyond the base")
    for key, value in ((ON, item), (FROM, source), (AT, commit), (BASE, base_at)):
        git("config", "branch.%s.%s" % (branch, key), value)
    return "BUILD-AHEAD: MARKED %s %s" % (item, commit)


def status(argv):
    branch, base = option(argv, "--branch"), option(argv, "--base")
    read = lambda key: git("config", "--get", "branch.%s.%s" % (branch, key), check=False).stdout.strip()
    item, source, commit, base_at = read(ON), read(FROM), read(AT), read(BASE)
    if not item or not commit:
        return "BUILD-AHEAD: NONE"
    # Landed only when the commit was NOT on the base the mark saw and IS on the base now; anything
    # git cannot prove either way stays WAITING (the safe direction: the landing holds).
    landed = bool(base_at) and contains(commit, base_at) is False and contains(commit, "origin/%s" % base) is True
    return "BUILD-AHEAD: LANDED %s %s" % (item, commit) if landed else "BUILD-AHEAD: WAITING %s %s" % (item, source)


def wait(argv):
    try:
        minutes, every = int(option(argv, "--minutes", "30")), int(option(argv, "--every", "60"))
    except ValueError:
        raise Refused("--minutes and --every take whole numbers")
    if not 0 <= minutes <= 240 or not 5 <= every <= 600:
        raise Refused("--minutes is 0 to 240 and --every 5 to 600")
    deadline = time.monotonic() + minutes * 60
    while True:
        git("fetch", "-q", "origin")
        answer = status(argv)
        if not answer.startswith("BUILD-AHEAD: WAITING") or time.monotonic() + every > deadline:
            return answer
        time.sleep(every)


def main(argv):
    command = argv[1] if len(argv) > 1 else None
    try:
        if command == "pick":
            request = json.loads(sys.stdin.read())
            if not isinstance(request, dict):
                raise Refused("stdin is one JSON object")
            print(json.dumps(pick(request)))
        elif command in ("mark", "status", "wait"):
            print({"mark": mark, "status": status, "wait": wait}[command](argv[2:]))
        else:
            sys.stderr.write("usage: build-ahead.py pick|mark|status|wait   (see the header)\n")
            return 2
    except (Refused, ValueError) as error:
        sys.stderr.write("build-ahead: %s\n" % str(error).splitlines()[0])
        return 2
    except (RuntimeError, OSError, subprocess.SubprocessError) as error:
        sys.stderr.write("build-ahead: %s\n" % str(error).splitlines()[0])
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
