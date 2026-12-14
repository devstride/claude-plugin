#!/usr/bin/env python3
"""Is any of this work held back from release? Holds are data on the items, never memory.

The single implementation of `references/release-holds.md`. Run on an item and its ancestors
before anything lands on the release path (`build-item`: a one-off's merge onto the train or the
base branch, an epic's release onto its target) and, as a backstop, on every item in a release's
delta before the cut. Any other tool that lands or releases (a repository's own CLI) runs this
file, never a copy.

A hold is one line of an item's description, starting exactly `Release hold:` (case aside):

  Release hold: not before 2026-11-09               lifts at 00:00 that day in the hold zone
  Release hold: not before 2026-11-11T08:00-06:00   an instant: needs its offset (or Z)
  Release hold: after I20101 is live                I20101 deployed to production and checked
  Release hold: until check catalog passes          the repository's check `catalog` passes

A `Start hold:` line takes the same three forms and holds the work from STARTING; `scope` picks
which lines a request reads (`release`, the default, or `start`), never both.

A check is configured under `release.holdChecks.<name>`: `{"command": "<shell command>", "passLine":
"<text>", "timeoutSeconds"?: 120}`. It is run from the repository's top folder, and it passes only
when it exits 0 and its last line of output reads exactly `passLine` (spaces at either end aside).
A check that is not configured, will not start, runs past its time, exits non-zero or ends on any
other line holds, and its reason says which. Only a name comes from item text, never a command or
an address.

The hold zone is `release.holdTimeZone` (an IANA name; absent: UTC), so every machine reads a
date the same way. Any other text after `Release hold:` holds too: the run exits 2 naming the item
and the line, because a hold nobody can read is never read as no hold.

  decide  stdin {"items": [{"number", "description"}...], "scope"?, "now"?, "timeZone"?, "config"?,
                 "productionRef"?, "live"?, "checkRuns"?, "budgetSeconds"?}
          stdout {"held", "holds": [{"item", "kind", "value", "satisfied", "reason"}], "reason"}

`description` is the item's description as DevStride returns it (HTML, or get_item's
{"html": ...}) or plain text. `now` is an ISO date-time with its offset (absent: this machine's
clock). `config` replaces reading `.claude/ds-config.json`; `timeZone` replaces its hold zone.
`budgetSeconds` bounds every check of the request together: none runs past it (it then holds).

Live, for `after`: the newest commit whose message names the item as a whole word (`[I20101]`,
`merge: I20101 ...`, an `epic-I20101-...` branch merge) is reachable from `productionRef` (absent:
`origin/<release.productionBranch>`, fetched by the caller), and the production merge that carried
it, or a later one, has the commit status `release/post-deploy` at success: deployed and checked,
which a merge alone is not. A repository whose releases record no such status
(`release.clearance.scope` none of `cut-to-deploy`, `merge-and-deploy` and `single-hop`) counts the merge, and the reason says so.
`live` (a list of item numbers) replaces the git and GitHub lookups: the fixtures' mode.
`checkRuns` (`{"<name>": {"exitCode", "output"} | {"timedOut": true}}`) replaces running the checks
the same way; a configured check it does not name holds as one that would not start.

Each hold's `reason` is its reading: one line saying what it waits for and what was found, so the
evidence comment on the item is those lines as they stand.

Exit 0 with an answer (held or not), 2 with one `release-holds: <reason>` line on stderr (a bad
request, a hold line that does not parse, or a status that cannot be read), 1 for anything else.
A caller lands or releases nothing on a non-zero exit, nor while `held` is true.
"""
import datetime
import html
import json
import os
import re
import subprocess
import sys
import time

HOLD = re.compile(r"^\s*(release|start) hold\s*:\s*(.*?)\s*$", re.I)
NOT_BEFORE = re.compile(r"^not before\s+(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}(?::\d{2})?)\s*(Z|[+-](?:0\d|1[0-4]):?[0-5]\d)?)?\.?$", re.I)
AFTER = re.compile(r"^after\s+(I\d+)\s+is\s+live\.?$", re.I)
CHECK = re.compile(r"^until\s+check\s+([A-Za-z0-9][A-Za-z0-9._-]{0,63})\s+passes\.?$", re.I)
SCOPES = ("release", "start")
CHECK_TIMEOUT = 120
ITEM = re.compile(r"^I\d+$")
BREAKS = re.compile(r"<\s*/?\s*(br|p|li|ul|ol|h[1-6]|div|tr|td|th|table|blockquote|pre|section|article|hr)\b[^>]*>", re.I)
TAGS = re.compile(r"<[^>]*>")


class Refuse(Exception):
    pass


def need(cond, reason):
    if not cond:
        raise Refuse(reason)


def lines_of(description):
    plain = TAGS.sub("", BREAKS.sub("\n", description))
    return [html.unescape(line).replace(" ", " ") for line in plain.splitlines()]


def holds_of(item, scope="release"):
    need(isinstance(item, dict) and isinstance(item.get("number"), str) and ITEM.match(item["number"]),
         "each item needs a number like I20100")
    desc = item.get("description")
    if isinstance(desc, dict):  # get_item's {"html": ...}
        desc = desc.get("html")
    need(desc is None or isinstance(desc, str), "%s: description must be text or HTML" % item["number"])
    found = []
    for line in lines_of(desc or ""):
        m = HOLD.match(line)
        if not m or m.group(1).lower() != scope:
            continue
        rule = m.group(2)
        nb, after, check = NOT_BEFORE.match(rule), AFTER.match(rule), CHECK.match(rule)
        if nb and (nb.group(2) is None or nb.group(3)):
            found.append((item["number"], "notBefore", nb))
        elif after:
            found.append((item["number"], "after", after.group(1).upper()))
        elif check:
            found.append((item["number"], "check", check.group(1)))
        else:
            label = scope.capitalize() + " hold"
            raise Refuse("%s: \"%s\" does not parse, so it holds (write \"%s: not before YYYY-MM-DD\", "
                         "\"... not before YYYY-MM-DDTHH:MM-06:00\", \"... after I##### is live\" or "
                         "\"... until check <name> passes\")" % (item["number"], line.strip(), label))
    return found


def clock(req):
    if "now" not in req:
        return datetime.datetime.now().astimezone()
    need(isinstance(req["now"], str), "now must be an ISO date-time with its offset")
    try:
        now = datetime.datetime.fromisoformat(req["now"].replace("Z", "+00:00"))
    except ValueError:
        raise Refuse("now must be an ISO date-time with its offset: %r" % req["now"])
    need(now.tzinfo is not None, "now must carry its offset: %r" % req["now"])
    return now


def not_before(m, now, zone):
    day, time, offset = m.group(1), m.group(2), m.group(3)
    try:
        if time is None:
            instant = datetime.datetime.combine(datetime.date.fromisoformat(day), datetime.time(), zone)
        else:
            offset = "+00:00" if offset.upper() == "Z" else (offset if ":" in offset else offset[:3] + ":" + offset[3:])
            instant = datetime.datetime.fromisoformat("%sT%s%s" % (day, time, offset))
    except ValueError:
        raise Refuse("not a real date or time in a release hold: %s" % m.group(0))
    return now >= instant, instant.isoformat(), "now %s" % now.astimezone(zone).isoformat(timespec="minutes")


def git(*args):
    p = subprocess.run(["git"] + list(args), capture_output=True)
    need(p.returncode == 0, "git %s failed: %s" % (" ".join(args[:3]), p.stderr.decode("utf-8", "replace").strip()[:200]))
    return p.stdout.decode("utf-8", "replace")


def config_of(req):
    if "config" in req:
        need(isinstance(req["config"], dict), "config must be an object")
        return req["config"]
    root = git("rev-parse", "--show-toplevel").strip()
    path = os.path.join(root, ".claude", "ds-config.json")
    if not os.path.exists(path):
        return {}
    try:
        with open(path, encoding="utf-8") as f:
            config = json.load(f)
    except (OSError, ValueError) as err:
        raise Refuse("cannot read %s: %s" % (path, err))
    need(isinstance(config, dict), "%s is not a JSON object" % path)
    return config


def release_of(config):
    return config.get("release") if isinstance(config.get("release"), dict) else {}


def portable_module():
    sys.dont_write_bytecode = True  # leave no compiled file in the plugin directory
    here = os.path.dirname(os.path.abspath(__file__))
    if here not in sys.path:  # isolated mode (-I) leaves the script's own directory off the path
        sys.path.insert(0, here)
    import portable  # the one place the system differences live
    return portable


def zone_of(req, config):
    name = req.get("timeZone", release_of(config).get("holdTimeZone") or "UTC")
    portable = portable_module()
    try:
        if name in ("UTC", "Etc/UTC", "GMT"):  # needs no time-zone database, which Windows does not ship
            return portable.zone(name)
        from zoneinfo import ZoneInfo
        return ZoneInfo(name)
    except (KeyError, ValueError, TypeError, ImportError):  # KeyError: ZoneInfoNotFoundError
        hint = " (on Windows a zone other than UTC needs the tzdata package: py -m pip install tzdata)" if portable.IS_WINDOWS else ""
        raise Refuse("the hold zone must be an IANA time zone name such as America/Chicago: %r%s" % (name, hint))


def gh_status(sha):
    try:
        p = subprocess.run(["gh", "api", "repos/{owner}/{repo}/commits/%s/status" % sha, "--jq",
                            '[.statuses[] | select(.context == "release/post-deploy") | .state] | first // ""'],
                           capture_output=True)
    except OSError as err:
        raise Refuse("cannot read release/post-deploy on %s: %s" % (sha[:12], err))
    need(p.returncode == 0, "cannot read release/post-deploy on %s: %s" % (sha[:12], p.stderr.decode("utf-8", "replace").strip()[:200]))
    return p.stdout.decode().strip()


def live_check(req, config):
    if "live" in req:
        live = req["live"]
        need(isinstance(live, list) and all(isinstance(n, str) and ITEM.match(n) for n in live),
             "live must list item numbers like I20101")
        return lambda number: (number in live, "in the given live list" if number in live else "not in the given live list")
    release = release_of(config)
    ref = req.get("productionRef") or "origin/" + (release.get("productionBranch") or "master")
    need(isinstance(ref, str), "productionRef must be a ref")
    git("rev-parse", "--verify", "%s^{commit}" % ref)
    clearance = release.get("clearance") if isinstance(release.get("clearance"), dict) else {}
    checked = clearance.get("scope") in ("cut-to-deploy", "merge-and-deploy", "single-hop")

    def on_ref(number):
        commit = git("log", "-1", "--format=%H", "-E", "--grep=(^|[^0-9A-Za-z])%s([^0-9A-Za-z]|$)" % number, ref).strip()
        if not commit:
            return False, "no commit naming it on %s" % ref
        if not checked:
            return True, "merged to %s; this repository records no post-deploy status" % ref
        # Deploys are cumulative: a success on the carrying production merge or any later one on
        # the first-parent line proves it live. Newest first, so the usual answer is one lookup.
        # Candidates: production's first-parent commits that contain the item's commit (through any
        # parent, so a commit inside a merged branch counts), newest first.
        contains = set(git("rev-list", "--ancestry-path", "%s..%s" % (commit, ref)).split()) | {commit}
        line = [sha for sha in git("rev-list", "--first-parent", ref).split() if sha in contains]
        for sha in line:
            if gh_status(sha) == "success":
                return True, "release/post-deploy success on %s" % sha[:12]
        return False, "merged to %s (%s) but no release/post-deploy success on it or after" % (ref, commit[:12])
    return on_ref


def run_check(name, spec, req):
    """-> (passed, what was found) for one configured check; anything unexpected holds."""
    if not isinstance(spec, dict) or not isinstance(spec.get("command"), str) or not spec["command"].strip() \
            or not isinstance(spec.get("passLine"), str) or not spec["passLine"].strip():
        return False, "release.holdChecks.%s needs a command and a passLine, so it holds" % name
    timeout = spec.get("timeoutSeconds", CHECK_TIMEOUT)
    if not isinstance(timeout, int) or isinstance(timeout, bool) or not 1 <= timeout <= 3600:
        timeout = CHECK_TIMEOUT
    if "_deadline" in req:   # the caller's whole budget: no check outlives it
        left = req["_deadline"] - time.monotonic()
        if left < 0.2:
            return False, "no time was left to run it, so it holds"
        timeout = min(timeout, left)
    if "checkRuns" in req:
        need(isinstance(req["checkRuns"], dict), "checkRuns must map check names to their runs")
        ran = req["checkRuns"].get(name)
        if not isinstance(ran, dict):
            return False, "it could not start (no run given), so it holds"
        if ran.get("timedOut"):
            return False, "it ran past %d s, so it holds" % timeout
        code, output = ran.get("exitCode"), ran.get("output")
        need(isinstance(code, int) and isinstance(output, str), "checkRuns.%s needs exitCode and output" % name)
    else:
        try:
            root = git("rev-parse", "--show-toplevel").strip()
        except Refuse:
            root = None
        portable = portable_module()
        try:
            p = subprocess.Popen(portable.shell(spec["command"]), cwd=root, stdout=subprocess.PIPE,
                                 stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, **portable.group())
        except OSError as err:
            return False, "it could not start (%s), so it holds" % str(err)[:120]
        try:
            out, _ = p.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            portable.kill_tree(p)  # the shell AND everything it started: no check outlives its limit
            try:
                p.communicate(timeout=5)
            except Exception:
                pass
            return False, "it ran past %d s, so it holds" % timeout
        code, output = p.returncode, out.decode("utf-8", "replace")
    if code != 0:
        return False, "it exited %d, so it holds" % code
    lines = [line.strip() for line in output.splitlines() if line.strip()]
    if not lines:
        return False, "it printed nothing, so it holds"
    if lines[-1] != spec["passLine"].strip():
        return False, "its last line was %r, not %r, so it holds" % (lines[-1][:120], spec["passLine"].strip())
    return True, "its last line read %r" % lines[-1][:120]


def checks_of(req, config):
    checks = release_of(config).get("holdChecks")
    checks = checks if isinstance(checks, dict) else {}
    done = {}

    def check(name):
        if name not in done:
            done[name] = run_check(name, checks[name], req) if name in checks else \
                (False, "no release.holdChecks.%s is configured, so it holds" % name)
        return done[name]
    return check


def decide(req):
    need(isinstance(req, dict), "the request must be a JSON object")
    budget = req.get("budgetSeconds")
    if budget is not None:
        need(isinstance(budget, (int, float)) and not isinstance(budget, bool) and budget > 0,
             "budgetSeconds must be a positive number")
        req = dict(req, _deadline=time.monotonic() + budget)
    items = req.get("items")
    need(isinstance(items, list) and items, "items must list the work to check (the item and its ancestors)")
    scope = req.get("scope", "release")
    need(scope in SCOPES, "scope must be release or start")
    word = "%s hold" % scope
    found = [h for item in items for h in holds_of(item, scope)]
    if not found:
        return {"held": False, "holds": [], "reason": "no %s" % word}
    config = config_of(req)
    kinds = {kind for _, kind, _ in found}
    zone, now = zone_of(req, config), clock(req)
    is_live = live_check(req, config) if "after" in kinds else None
    check = checks_of(req, config) if "check" in kinds else None
    holds = []
    for number, kind, value in found:
        if kind == "notBefore":
            ok, shown, against = not_before(value, now, zone)
            reason = "%s: not before %s (%s)" % (number, shown, against)
        elif kind == "after":
            (ok, against), shown = is_live(value), value
            reason = "%s: after %s is live (%s)" % (number, value, against)
        else:
            (ok, against), shown = check(value), value
            reason = "%s: until check %s passes (%s)" % (number, value, against)
        holds.append({"item": number, "kind": kind, "value": shown, "satisfied": ok, "reason": reason})
    open_ = [h["reason"] for h in holds if not h["satisfied"]]
    return {"held": bool(open_), "holds": holds,
            "reason": ("held: " + "; ".join(open_)) if open_ else "every %s is met" % word}


def main(argv):
    if len(argv) != 2 or argv[1] != "decide":
        sys.stderr.write("release-holds: usage: release-holds.py decide < request.json\n")
        return 2
    try:
        request = json.loads(sys.stdin.read())
    except ValueError as err:
        sys.stderr.write("release-holds: the request is not JSON: %s\n" % err)
        return 2
    try:
        result = decide(request)
    except Refuse as err:
        sys.stderr.write("release-holds: %s\n" % str(err).replace("\n", " "))
        return 2
    sys.stdout.write(json.dumps(result, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Exception as err:  # never a traceback on the caller's screen
        sys.stderr.write("release-holds: internal error: %s\n" % err)
        sys.exit(1)
