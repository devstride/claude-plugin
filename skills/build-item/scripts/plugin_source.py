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
      prints the trusted catalog addresses, one per line: each trusted host's newest catalog and
      its stable catalog (one release's own catalog under a trusted host is trusted too).
  channel [--repo <checkout>]
      prints one JSON line {wanted, registered}: the channel this checkout wants (plugin.channel in
      its .claude/ds-config.json, else DEVSTRIDE_PLUGIN_CHANNEL, else `latest`) and the one this
      machine's registration follows (`latest`, `stable`, `pinned`, or null when it is neither
      GitHub nor a trusted DevStride catalog). GitHub follows `latest`.
  target
      prints one JSON line {catalog, switch}: the catalog a move would point this machine at, and
      the address of the on/off answer, always on that catalog's own host.
  switch [--timeout <seconds>]
      prints `on` or `off`: one GET of the on/off answer, sending nothing that identifies the
      machine. Only the exact answer {"move": "on"} reads as on; anything else, a timeout or an
      error reads as off.

Channels. A machine's one registration of the catalog follows one channel: `latest` (DevStride's
newest catalog, or GitHub), `stable` (DevStride's stable catalog: the newest release published at
least a week before, so a team takes releases on a slower schedule) or one pinned release (that
release's own catalog). A repository chooses with plugin.channel, a machine with
DEVSTRIDE_PLUGIN_CHANNEL. A machine moving from GitHub to DevStride moves to the channel its
repository wants; after that, nothing automatic moves the registration from one channel to another:
two repositories on one machine wanting different channels would otherwise move it back and forth.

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
STABLE_PATH = RELEASES_PATH + "stable/marketplace.json"
CHANNELS = ("latest", "stable")
CHANNEL_ENV = "DEVSTRIDE_PLUGIN_CHANNEL"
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


def trusted_bases(environ=None):
    """Every trusted DevStride host, production first."""
    found = [PRODUCTION_BASE]
    for base in (stage_base(environ), test_base(environ)):
        if base and base not in found:
            found.append(base)
    return found


def trusted_catalogs(environ=None):
    """Every channel catalog address this plugin accepts a registration from: each trusted host's
    newest catalog, then its stable one, production first. One release's own catalog under a
    trusted host is accepted too (catalog_channel), but never listed: there is one per release."""
    found = [base + CATALOG_PATH for base in trusted_bases(environ)]
    return found + [base + STABLE_PATH for base in trusted_bases(environ)]


def catalog_channel(url, environ=None):
    """The channel a catalog address serves: `latest`, `stable` or `pinned` (one release's own
    catalog), for an address under a trusted DevStride host; None for any other address."""
    if not isinstance(url, str):
        return None
    for base in trusted_bases(environ):
        if url == base + CATALOG_PATH:
            return "latest"
        if url == base + STABLE_PATH:
            return "stable"
        if url.startswith(base + RELEASES_PATH) and url.endswith("/marketplace.json"):
            version = url[len(base + RELEASES_PATH):-len("/marketplace.json")]
            if VERSION_RULE.match(version) and not below_catalog(version):
                return "pinned"
    return None


def is_trusted_catalog(url, environ=None):
    """True for a DevStride catalog address this plugin accepts a registration from."""
    return catalog_channel(url, environ) is not None


def channel_catalog(channel, environ=None):
    """The catalog address a move to `channel` points this machine at: on the host of the DevStride
    catalog it is registered to, else the move's host."""
    catalog, _ = move_target(environ)
    entry = registration(environ)
    source = entry.get("source") if isinstance(entry, dict) else None
    url = source.get("url") if isinstance(source, dict) else None
    base = base_of(url) if is_trusted_catalog(url, environ) else base_of(catalog)
    return base + STABLE_PATH if channel == "stable" else base + CATALOG_PATH


def stated_channel(repos=(), environ=None):
    """The channel asked for: plugin.channel in the first of these checkouts' .claude/ds-config.json
    that names one, else the machine's DEVSTRIDE_PLUGIN_CHANNEL, else None (nothing asks: whatever
    the machine follows). A value that is not a channel reads as unset."""
    environ = environ if environ is not None else os.environ
    for repo in repos:
        config = read_json(os.path.join(repo, ".claude", "ds-config.json")) if repo else None
        plugin = config.get("plugin") if isinstance(config, dict) else None
        value = plugin.get("channel") if isinstance(plugin, dict) else None
        if value in CHANNELS:
            return value
    value = (environ.get(CHANNEL_ENV) or "").strip().lower()
    return value if value in CHANNELS else None


def wanted_channel(repo=None, environ=None):
    """The channel a checkout takes: the one it or the machine asks for (stated_channel), else `latest`."""
    return stated_channel([repo] if repo else [], environ) or "latest"


def registered_channel(environ=None):
    """The channel this machine's registration follows: `latest` for GitHub, the catalog's channel
    for a trusted DevStride address, else None."""
    entry = registration(environ)
    source = entry.get("source") if isinstance(entry, dict) else None
    kind = kind_of(source, environ)
    if kind == "github":
        return "latest"
    return catalog_channel(source.get("url"), environ) if kind == "devstride" else None


def channel_notice(wanted, registered, environ=None):
    """What a person is told when this checkout wants another channel than the machine follows:
    automatic updates hold, and the one command that switches the machine."""
    target = channel_catalog(wanted, environ)
    follows = {"pinned": "one pinned release's catalog", None: "an unknown source"}.get(registered, "the %s channel" % registered)
    keep = (" -- or set plugin.channel in .claude/ds-config.json (or DEVSTRIDE_PLUGIN_CHANNEL) to %s" % registered
            if registered in CHANNELS else "")
    return ("devstride plugin: this repository takes the %s channel, but this machine's plugin follows %s, so it is "
            "not updated automatically (another repository on this machine may want what it follows). To switch "
            "this machine, remove any devstride entry under extraKnownMarketplaces in your Claude Code settings, "
            "then run: claude plugin marketplace add %s%s." % (wanted, follows, target, keep))


def trusted_sources(environ=None):
    """The newest-release cache's accepted `source` values: for a DevStride registration only its own
    catalog (of its channel or pinned release), so a cached answer from another channel is never read
    as this one's; else GitHub and every channel catalog (a GitHub machine waiting to move reads news
    from DevStride's)."""
    entry = registration(environ)
    source = entry.get("source") if isinstance(entry, dict) else None
    kind = kind_of(source, environ)
    if kind == "github":
        return [GITHUB_URL] + trusted_catalogs(environ)  # waiting to move, its news comes from DevStride's catalog
    if kind == "devstride":
        return [source.get("url")]
    return [GITHUB_URL] + trusted_catalogs(environ)


def move_target(environ=None):
    """(catalog, switch): where a move would point this machine, and the on/off answer on that
    same host, so a stage's switch can only move a machine to that stage's catalog."""
    base = test_base(environ) or stage_base(environ) or PRODUCTION_BASE
    return base + CATALOG_PATH, base + SWITCH_PATH


def base_of(catalog):
    """The scheme and host of a catalog address (the newest, the stable or one release's), or None.
    It does not check the host: pass only an address is_trusted_catalog accepts."""
    if not isinstance(catalog, str):
        return None
    if catalog.endswith(CATALOG_PATH):
        return catalog[: -len(CATALOG_PATH)]
    at = catalog.find(RELEASES_PATH)
    return catalog[:at] if at > 0 and catalog.endswith("/marketplace.json") else None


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
    if source.get("source") == "url" and is_trusted_catalog(source.get("url"), environ):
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
    elif command == "channel":
        print(json.dumps({"wanted": wanted_channel(options.get("--repo")), "registered": registered_channel()}, sort_keys=True))
    elif command == "switch":
        try:
            timeout = min(max(float(options.get("--timeout", "3")), 0.5), 10.0)
        except ValueError:
            timeout = 3.0
        print(read_switch(move_target()[1], timeout))
    else:
        print("usage: plugin_source.py classify|trusted|target|channel|switch", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
