#!/usr/bin/env python3
"""committed-catalog.py — where a repository's committed settings tell Claude Code to get the plugin.

Usage: committed-catalog.py [--repo <path>]

Reads the devstride catalog declaration (`extraKnownMarketplaces.devstride`) in the repository's
committed `.claude/settings.json`, as the last commit holds it: that is what every fresh clone, CI
run and Claude Code on the web session reads. Read-only: it never writes a file, never changes
git state and calls no network.

The first line is the verdict, `COMMITTED CATALOG: <value>`:

  NONE            the committed file declares no devstride catalog (or there is no such file)
  DEVSTRIDE       it declares DevStride's catalog
  GITHUB          it declares the public GitHub repository, which is being retired and will stop
                  receiving plugin updates: the lines after it give the exact replacement entry and why
  OTHER           it declares some other source; reported, never judged
  NOT COMMITTED   the file exists but git does not track it, so it reaches nobody else
  UNREADABLE      the committed file could not be read as JSON
  NO REPOSITORY   the directory is not inside a git repository

Each later line starts with PASS, WARN or INFO. Exit 0 for every verdict; 2 for a usage error.
python3 and the standard library only.
"""
import json
import os
import re
import subprocess
import sys

SETTINGS = ".claude/settings.json"
GITHUB_REPO = "devstride/claude-plugin"
GITHUB_URLS = ("https://github.com/devstride/claude-plugin", "https://github.com/devstride/claude-plugin.git",
               "git@github.com:devstride/claude-plugin.git")
TAG = re.compile(r"^devstride--v([0-9]+\.[0-9]+\.[0-9]+)\Z")


def sources():
    """The plugin's one classifier of sources (skills/build-item/scripts/plugin_source.py)."""
    sys.dont_write_bytecode = True
    here = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    scripts = os.path.join(here, "build-item/scripts")
    if scripts not in sys.path:
        sys.path.insert(0, scripts)
    import plugin_source as helper

    return helper


def git(repo, *args):
    """(exit code, stdout) of one bounded git call; (None, "") when git cannot run."""
    try:
        done = subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None, ""
    return done.returncode, done.stdout


def entry_of(text):
    """(entry, error): the devstride declaration in a settings document, None when absent."""
    try:
        data = json.loads(text)
    except ValueError:
        return None, "not valid JSON"
    if not isinstance(data, dict):
        return None, "not a JSON object"
    markets = data.get("extraKnownMarketplaces")
    if markets is None:
        return None, None
    if not isinstance(markets, dict):
        return None, "extraKnownMarketplaces is not an object"
    return markets.get("devstride"), None


def kind(entry):
    """`devstride`, `github`, `other` or `none` for one declaration entry."""
    if entry is None:
        return "none"
    source = entry.get("source") if isinstance(entry, dict) else None
    if not isinstance(source, dict):
        return "other"
    if source.get("source") == "github" and source.get("repo") == GITHUB_REPO:
        return "github"
    if source.get("source") == "git" and source.get("url") in GITHUB_URLS:
        return "github"
    if sources().kind_of(source) == "devstride" or release_of(source.get("url")):
        return "devstride"
    return "other"


def release_of(url):
    """The version of one release's catalog on a trusted DevStride host (what a pinned entry is
    replaced with), or None."""
    helper = sources()
    for catalog in helper.trusted_catalogs():
        prefix = (helper.base_of(catalog) or "") + helper.RELEASES_PATH
        if isinstance(url, str) and url.startswith(prefix) and url.endswith("/marketplace.json"):
            version = url[len(prefix):-len("/marketplace.json")]
            if helper.VERSION_RULE.match(version) and not helper.below_catalog(version):
                return version
    return None


def replacement(entry):
    """The entry the committed file should hold instead of a GitHub one: DevStride's catalog (one
    release's catalog when the GitHub entry was pinned to a release tag DevStride's catalog holds;
    the main catalog for an older tag, which has none), the entry's other keys kept, and automatic
    updates on unless the entry already says otherwise."""
    helper = sources()
    source = entry.get("source") or {}
    pinned = TAG.match(str(source.get("ref") or ""))
    url = (pinned and helper.release_catalog(helper.PRODUCTION_CATALOG, pinned.group(1))) or helper.PRODUCTION_CATALOG
    wanted = {key: value for key, value in entry.items() if key != "source"}
    wanted["source"] = {"source": "url", "url": url}
    wanted.setdefault("autoUpdate", True)
    ordered = {"source": wanted.pop("source")}
    ordered.update(wanted)
    return ordered, source.get("ref")


def report(repo):
    code, top = git(repo, "rev-parse", "--show-toplevel")
    if code != 0:
        return ["COMMITTED CATALOG: NO REPOSITORY", "INFO %s is not inside a git repository" % repo]
    top = top.strip()
    code, _ = git(top, "ls-files", "--error-unmatch", "--", SETTINGS)
    if code != 0:
        if os.path.exists(os.path.join(top, SETTINGS)):
            return ["COMMITTED CATALOG: NOT COMMITTED",
                    "INFO %s exists but git does not track it, so its catalog reaches nobody else" % SETTINGS]
        return ["COMMITTED CATALOG: NONE", "PASS no committed %s, so it names no catalog" % SETTINGS]
    code, text = git(top, "show", "HEAD:" + SETTINGS)
    if code != 0:
        # Tracked but not in a commit yet (added, never committed): read what was added.
        code, text = git(top, "show", ":" + SETTINGS)
    if code != 0:
        return ["COMMITTED CATALOG: UNREADABLE", "WARN the committed %s could not be read" % SETTINGS]
    entry, error = entry_of(text)
    if error:
        return ["COMMITTED CATALOG: UNREADABLE", "WARN the committed %s is %s" % (SETTINGS, error)]
    found = kind(entry)
    if found == "none":
        return ["COMMITTED CATALOG: NONE", "PASS the committed %s declares no devstride catalog" % SETTINGS]
    if found == "devstride":
        url = entry["source"].get("url")
        line = "PASS the committed %s declares DevStride's catalog (%s)" % (SETTINGS, url)
        if entry.get("autoUpdate") is not True:
            line += "; Claude Code's automatic updates for it are off, so add \"autoUpdate\": true beside its source to keep every clone current"
        return ["COMMITTED CATALOG: DEVSTRIDE", line]
    if found == "other":
        return ["COMMITTED CATALOG: OTHER",
                "INFO the committed %s declares the devstride catalog from a source that is neither GitHub nor DevStride: %s"
                % (SETTINGS, json.dumps(entry.get("source") if isinstance(entry, dict) else entry, sort_keys=True))]
    wanted, ref = replacement(entry)
    lines = [
        "COMMITTED CATALOG: GITHUB",
        "WARN the committed %s declares the devstride catalog from GitHub%s. GitHub's copy is being "
        "retired and will stop receiving plugin updates; after that, every fresh clone, CI run and Claude "
        "Code on the web session that reads this file keeps installing an old plugin from there."
        % (SETTINGS, " (pinned to %s)" % ref if ref else ""),
        "WARN replace its extraKnownMarketplaces.devstride entry with:",
        '  "devstride": %s' % json.dumps(wanted),
    ]
    old = TAG.match(str(ref or ""))
    if old and sources().below_catalog(old.group(1)):
        lines.append("WARN version %s is deprecated and will be discontinued fully very soon; DevStride's catalog "
                     "holds %s and later only, so the entry above follows its newest release"
                     % (old.group(1), sources().CATALOG_FLOOR))
    lines += [
        "WARN then commit the change; doctor never edits a committed file. Each person's own machine "
        "moves to DevStride by itself (or with /devstride:update); this file is what new clones read.",
    ]
    try:
        with open(os.path.join(top, SETTINGS), encoding="utf-8") as handle:
            working, working_error = entry_of(handle.read())
        if not working_error and kind(working) != "github":
            lines.append("INFO the working copy of %s already has a different entry: commit it" % SETTINGS)
    except OSError:
        pass
    return lines


def main(argv):
    repo = "."
    args = list(argv)
    while args:
        flag = args.pop(0)
        if flag == "--repo" and args:
            repo = args.pop(0)
        else:
            print("usage: committed-catalog.py [--repo <path>]", file=sys.stderr)
            return 2
    print("\n".join(report(repo)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
