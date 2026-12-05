#!/usr/bin/env python3
"""Where this machine's devstride plugin comes from, and which sources the plugin trusts.

The one place the plugin decides it: the session-start check (hooks/version-check.sh), the status
report (hooks/presence.py), the updater (skills/update/scripts/update-plugin.py) and doctor all ask
this file, so two readings can never disagree.

  classify [--root <loaded copy>]
      prints one word: `github` (the catalog is registered from the public GitHub repository),
      `devstride` (registered from a trusted DevStride catalog address), `other` (registered from
      anything else, or this session loaded the plugin from a working folder with --plugin-dir) or
      `missing` (no registration can be read). One small local read of Claude Code's
      plugins/known_marketplaces.json under CLAUDE_CONFIG_DIR (else ~/.claude): no network, no
      subprocess.
  trusted
      prints the trusted catalog addresses, one per line.
  target
      prints one JSON line {catalog, switch}: the catalog a move would point this machine at, and
      the address of the on/off answer, always on that catalog's own host.
  switch [--timeout <seconds>]
      prints `on` or `off`: one GET of the on/off answer, sending nothing that identifies the
      machine. Only the exact answer {"move": "on"} reads as on; anything else, a timeout or an
      error reads as off.

The trusted set is fixed in this file. Always: the GitHub repository and DevStride's production
catalog. In addition, never instead: a stage's catalog when DEVSTRIDE_BASE_URL names a DevStride
API host, and the tests-only catalog when DEVSTRIDE_PLUGIN_TEST_CATALOG_URL is https on the
loopback address with a port. No answer from any server can add to it. python3 and the standard
library only.
"""
import json
import os
import re
import stat
import sys
import threading
import urllib.request

CANONICAL_REPO = "devstride/claude-plugin"
GITHUB_URL = "https://github.com/devstride/claude-plugin"
PRODUCTION_BASE = "https://api.devstride.com"
CATALOG_PATH = "/v1/claude-plugin/marketplace.json"
RELEASES_PATH = "/v1/claude-plugin/releases/"
SWITCH_PATH = "/v1/claude-plugin/source-move"
PRODUCTION_CATALOG = PRODUCTION_BASE + CATALOG_PATH
MARKETPLACE = "devstride"
PLUGIN_IDS = ("devstride@devstride", "ds@devstride")
# A stage's API host, the rule the DevStride connection uses (devstride_connection.BASE_URL_RULE).
BASE_URL_RULE = re.compile(r"^https://api(-[a-z0-9-]+)?\.devstride\.(com|dev)\Z")
TEST_CATALOG_ENV = "DEVSTRIDE_PLUGIN_TEST_CATALOG_URL"
TEST_CATALOG_RULE = re.compile(r"^https://(127[.]0[.]0[.]1|localhost):[0-9]+\Z")
READ_LIMIT = 1048576
SWITCH_LIMIT = 4096


def stage_base(environ=None):
    """The stage's API host DEVSTRIDE_BASE_URL names, when it passes the host rule and is not
    production; else None."""
    value = ((environ if environ is not None else os.environ).get("DEVSTRIDE_BASE_URL") or "").strip().rstrip("/")
    if BASE_URL_RULE.match(value) and value != PRODUCTION_BASE:
        return value
    return None


def test_base(environ=None):
    """The tests-only catalog's host, when the variable matches its whole-string rule; else None."""
    value = ((environ if environ is not None else os.environ).get(TEST_CATALOG_ENV) or "").strip()
    return value if TEST_CATALOG_RULE.match(value) else None


def trusted_catalogs(environ=None):
    """Every catalog address this plugin accepts a registration from, production first."""
    found = [PRODUCTION_CATALOG]
    for base in (stage_base(environ), test_base(environ)):
        if base and base + CATALOG_PATH not in found:
            found.append(base + CATALOG_PATH)
    return found


def trusted_sources(environ=None):
    """The newest-release cache's accepted `source` values: GitHub and every trusted catalog."""
    return [GITHUB_URL] + trusted_catalogs(environ)


def move_target(environ=None):
    """(catalog, switch): where a move would point this machine, and the on/off answer on that
    same host, so a stage's switch can only move a machine to that stage's catalog."""
    base = test_base(environ) or stage_base(environ) or PRODUCTION_BASE
    return base + CATALOG_PATH, base + SWITCH_PATH


def base_of(catalog):
    """The scheme and host of a trusted catalog address, or None."""
    return catalog[: -len(CATALOG_PATH)] if isinstance(catalog, str) and catalog.endswith(CATALOG_PATH) else None


def declaration(catalog):
    """The settings declaration of the devstride catalog that names `catalog` (contract C6)."""
    return {"source": {"source": "url", "url": catalog}}


# DevStride's catalog holds this release and every later one; an older release has no catalog of
# its own there (its address answers 404), so a repository pinned below it is told to update instead.
CATALOG_FLOOR = "6.0.0"
VERSION_RULE = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+\Z")


def below_catalog(version):
    """True for an x.y.z version older than the oldest release DevStride's catalog holds."""
    if not isinstance(version, str) or not VERSION_RULE.match(version):
        return False
    return tuple(int(part) for part in version.split(".")) < tuple(int(part) for part in CATALOG_FLOOR.split("."))


def release_catalog(catalog, version):
    """The catalog of one release on the host of `catalog`, or None for a release it does not hold."""
    base = base_of(catalog)
    if not base or not VERSION_RULE.match(str(version)) or below_catalog(version):
        return None
    return base + RELEASES_PATH + version + "/marketplace.json"


def retired_pin_notice(pin, folder):
    """What a repository pinned below the catalog's oldest release is told: the version is ending,
    then the exact steps, with the commands for Mac or Linux and for Windows where they differ.
    `folder` is the checkout whose .claude/ds-config.json holds the pin. Every command only edits
    that one line or runs the plugin's own update; none names an address that does not exist."""
    pattern = r'"pin"\s*:\s*"%s"' % pin.replace(".", r"\.")
    posix_folder = "'%s'" % folder.replace("'", "'\\''")
    windows_folder = "'%s'" % folder.replace("'", "''")
    return (
        "devstride plugin: this repository pins plugin version %(pin)s (plugin.pin in .claude/ds-config.json). "
        "Version %(pin)s is deprecated and will be discontinued fully very soon. To update: "
        "1. Remove the pin. On Mac or Linux, in Terminal, run: cd %(posix)s; perl -pi -e 's/%(pattern)s/\"pin\": null/' "
        ".claude/ds-config.json -- on Windows, in PowerShell, run: cd %(windows)s; $p = (Resolve-Path "
        ".claude\\ds-config.json).Path; [IO.File]::WriteAllText($p, ([IO.File]::ReadAllText($p) -replace "
        "'%(pattern)s', '\"pin\": null')) -- or open that file in any editor and change \"pin\": \"%(pin)s\" to "
        "\"pin\": null. 2. In Claude Code, in this repository, run /devstride:update (the same on every system): "
        "it moves the plugin to DevStride's catalog and updates it. 3. Type /reload-plugins, or restart Claude Code."
        % {"pin": pin, "posix": posix_folder, "windows": windows_folder, "pattern": pattern}
    )


def config_dir(environ=None):
    environ = environ if environ is not None else os.environ
    return environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")


def read_json(path, limit=READ_LIMIT):
    """A regular file this user (or root) owns, opened without following a link; None on any doubt."""
    flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0)
    try:
        fd = os.open(path, flags)
    except OSError:
        return None
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid not in (getattr(os, "getuid", lambda: 0)(), 0) or info.st_size > limit:
            return None
        data = b""
        while len(data) <= limit:
            chunk = os.read(fd, 65536)
            if not chunk:
                break
            data += chunk
        return json.loads(data) if len(data) <= limit else None
    except (OSError, ValueError):
        return None
    finally:
        os.close(fd)


def kind_of(source, environ=None):
    """`github`, `devstride` or `other` for one registration's source object."""
    if not isinstance(source, dict):
        return "other"
    if source.get("source") == "github" and source.get("repo") == CANONICAL_REPO and not source.get("ref"):
        return "github"
    if source.get("source") == "url" and source.get("url") in trusted_catalogs(environ):
        return "devstride"
    return "other"


def registration(environ=None):
    """The devstride catalog's registration as known_marketplaces.json records it, or None."""
    data = read_json(os.path.join(config_dir(environ), "plugins", "known_marketplaces.json"))
    entry = data.get(MARKETPLACE) if isinstance(data, dict) else None
    return entry if isinstance(entry, dict) else None


def loaded_from_folder(root, environ=None):
    """True when the loaded copy is not under Claude Code's plugin cache: a --plugin-dir session."""
    if not root:
        return False
    cache = os.path.realpath(os.path.join(config_dir(environ), "plugins", "cache"))
    here = os.path.realpath(root)
    try:
        return os.path.commonpath((cache, here)) != cache
    except ValueError:
        return True


def classify(root=None, environ=None):
    """`github`, `devstride`, `other` or `missing` for this machine's registration."""
    try:
        if loaded_from_folder(root, environ):
            return "other"
        entry = registration(environ)
        if entry is None:
            return "missing"
        return kind_of(entry.get("source"), environ)
    except Exception:
        return "missing"


def read_switch(url, timeout=3.0):
    """`on` only for the exact answer {"move": "on"} over https; `off` for anything else. The
    whole call, a body that trickles in included, ends by `timeout`: a socket timeout alone bounds
    each read, not the call."""
    if not isinstance(url, str) or not url.startswith("https://"):
        return "off"
    answer = []

    def fetch():
        request = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "devstride-plugin"})
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                if response.status != 200:
                    return
                body = response.read(SWITCH_LIMIT + 1)
            if len(body) > SWITCH_LIMIT:
                return
            value = json.loads(body)
            if isinstance(value, dict) and value.get("move") == "on":
                answer.append("on")
        except Exception:
            return

    worker = threading.Thread(target=fetch, daemon=True)
    worker.start()
    worker.join(timeout)
    return "on" if answer and not worker.is_alive() else "off"


def main(argv):
    command = argv[0] if argv else ""
    options = dict(zip(argv[1::2], argv[2::2]))
    if command == "classify":
        print(classify(options.get("--root") or os.environ.get("CLAUDE_PLUGIN_ROOT")))
    elif command == "trusted":
        print("\n".join(trusted_catalogs()))
    elif command == "target":
        catalog, switch = move_target()
        print(json.dumps({"catalog": catalog, "switch": switch}, sort_keys=True))
    elif command == "switch":
        try:
            timeout = min(max(float(options.get("--timeout", "3")), 0.5), 10.0)
        except ValueError:
            timeout = 3.0
        print(read_switch(move_target()[1], timeout))
    else:
        print("usage: plugin_source.py classify|trusted|target|switch", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
