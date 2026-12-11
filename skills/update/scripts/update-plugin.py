#!/usr/bin/env python3
"""Safely update the exact DevStride installation that loaded this plugin."""

from __future__ import annotations

import argparse
import ast
from contextlib import contextmanager
import functools
import hashlib
import io
import json
import os
from pathlib import Path
import posixpath
import re
import secrets
import selectors
import shlex
import signal
import stat
import subprocess
import sys
import threading
import time
from typing import Any, Callable, Optional, Union
import urllib.parse
import urllib.request
import zipfile


MAX_OUTPUT = 1024 * 1024
SEMVER = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+$")
SAFE_ID = re.compile(r"^[A-Za-z0-9._-]+@[A-Za-z0-9._-]+$")
SCOPES = {"user", "project", "local", "managed"}
CANONICAL_REPO = "devstride/claude-plugin"
GITHUB_URL = "https://github.com/devstride/claude-plugin"
CATALOG_LIMIT = 1024 * 1024          # a catalog read from an address: one megabyte at most
ARCHIVE_LIMIT = 64 * 1024 * 1024     # a release zip: 64 megabytes at most
SHA256 = re.compile(r"^[0-9a-f]{64}$")
# The oldest Claude Code that installs a plugin from a zip a catalog names by address.
MIN_ARCHIVE_CLAUDE = "2.1.224"
# Maintainer files no session reads: the root documents and the scripts/ tooling. No skill, hook or
# manifest references them (scripts/tests/update-plugin.sh pins that), so a commit touching only
# these ships nothing: it needs no version bump (scripts/check-version-bump.sh imports is_inert) and
# it does not stop an update from installing the release it follows. Every other path is shipped.
INERT_FILES = frozenset(
    {".gitignore", "AGENTS.md", "CHANGELOG.md", "CLAUDE.md", "CONTRIBUTING.md", "LICENSE", "README.md", "RELEASING.md"}
)
INERT_DIRS = ("scripts/", ".github/", ".claude/")
TOTAL_DEADLINE: Optional[float] = None
IS_WINDOWS = os.name == "nt"
# Descriptor-relative calls (dir_fd, O_DIRECTORY): every macOS and Linux Python has them; Windows has
# none, so there each check below runs by path instead, still comparing what it opened with what it
# inspected, so a file swapped in between is caught the same way.
DIR_FD = hasattr(os, "O_DIRECTORY") and {os.open, os.stat} <= os.supports_dir_fd


def portable() -> Any:
    """The plugin's shared helper for the system calls that differ on Windows, loaded only there:
    on macOS and Linux this file keeps needing nothing beside it."""
    sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
    scripts = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "build-item/scripts")
    if scripts not in sys.path:
        sys.path.insert(0, scripts)
    import portable as helper

    return helper


def sources() -> Any:
    """The plugin's one classifier of where an install comes from and which sources it trusts
    (skills/build-item/scripts/plugin_source.py)."""
    sys.dont_write_bytecode = True
    scripts = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "build-item/scripts")
    if scripts not in sys.path:
        sys.path.insert(0, scripts)
    import plugin_source as helper

    return helper


def uid() -> int:
    """This user's id; 0 on Windows, the owner every file reports there."""
    return os.getuid() if hasattr(os, "getuid") else 0


def claude() -> str:
    # npm installs claude.cmd on Windows, which CreateProcess does not find by its bare name.
    return (portable().which("claude") or "claude") if IS_WINDOWS else "claude"


def open_dir(path: str, *, at: Any = None) -> Any:
    """A directory to look inside without following a link: a descriptor where the system has
    descriptor-relative calls, else its path, once it has been checked to be a real directory."""
    if DIR_FD:
        flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
        return os.open(path, flags) if at is None else os.open(path, flags, dir_fd=at)
    full = path if at is None else os.path.join(at, path)
    if not stat.S_ISDIR(os.lstat(full).st_mode):
        raise NotADirectoryError(full)
    return full


def close_dir(handle: Any) -> None:
    if isinstance(handle, int):
        os.close(handle)


def stat_dir(handle: Any) -> os.stat_result:
    return os.fstat(handle) if isinstance(handle, int) else os.lstat(handle)


def stat_at(handle: Any, name: str) -> os.stat_result:
    if isinstance(handle, int):
        return os.stat(name, dir_fd=handle, follow_symlinks=False)
    return os.lstat(os.path.join(handle, name))


def open_at(handle: Any, name: str, flags: int) -> int:
    if isinstance(handle, int):
        return os.open(name, flags, dir_fd=handle)
    return os.open(os.path.join(handle, name), flags)


def read_flags() -> int:
    """O_RDONLY | O_NONBLOCK | O_NOFOLLOW where they exist, in binary mode on Windows."""
    return os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0)


class UpdateProblem(Exception):
    def __init__(self, code: str, *, status: str = "blocked", **fields: Any) -> None:
        super().__init__(code)
        self.code = code
        self.status = status
        self.fields = fields


def emit(payload: dict[str, Any], exit_code: int) -> None:
    print(json.dumps(payload, separators=(",", ":"), sort_keys=True))
    raise SystemExit(exit_code)


def real(path: str | Path) -> str:
    return os.path.realpath(os.fspath(path))


def is_inert(path: str) -> bool:
    return path in INERT_FILES or path.startswith(INERT_DIRS)


def parse_inert(source: str) -> tuple[frozenset[str], tuple[str, ...]]:
    """INERT_FILES / INERT_DIRS as a helper's source text defines them, read with ast and never
    executed. A missing or malformed list reads as empty: nothing inert, the strict rule."""
    files: frozenset[str] = frozenset()
    dirs: tuple[str, ...] = ()
    try:
        tree = ast.parse(source)
    except (SyntaxError, ValueError):
        return files, dirs
    for node in tree.body:
        if not (
            isinstance(node, ast.Assign)
            and len(node.targets) == 1
            and isinstance(node.targets[0], ast.Name)
        ):
            continue
        name, value = node.targets[0].id, node.value
        try:
            if (
                name == "INERT_FILES"
                and isinstance(value, ast.Call)
                and getattr(value.func, "id", None) == "frozenset"
                and len(value.args) == 1
                and not value.keywords
            ):
                parsed = ast.literal_eval(value.args[0])
                if isinstance(parsed, (set, frozenset)) and all(isinstance(x, str) for x in parsed):
                    files = frozenset(parsed)
            elif name == "INERT_DIRS":
                parsed = ast.literal_eval(value)
                if isinstance(parsed, tuple) and all(
                    isinstance(x, str) and x.endswith("/") for x in parsed
                ):
                    dirs = parsed
        except (ValueError, TypeError, SyntaxError):
            continue
    return files, dirs


def own_root() -> Optional[str]:
    # The copy holding this file: <root>/skills/update/scripts/update-plugin.py. A skill's shell
    # command does not receive CLAUDE_PLUGIN_ROOT (hooks do), and a skill runs this helper by the
    # loaded copy's full path, so its own location is that copy.
    parents = Path(__file__).resolve().parents
    return str(parents[3]) if len(parents) > 3 else None


def semver(value: str) -> tuple[int, int, int]:
    if not SEMVER.fullmatch(value):
        raise UpdateProblem("invalid-version", value=value)
    return tuple(int(part) for part in value.split("."))  # type: ignore[return-value]


def safe_json_file(
    path: Path, label: str, *, within: Optional[Union[str, Path]] = None
) -> Any:
    allowed = real(within) if within is not None else None
    parent = real(path.parent)
    if allowed is not None and os.path.commonpath((allowed, parent)) != allowed:
        raise UpdateProblem(f"{label}-unsafe")
    try:
        dir_fd = open_dir(parent)
    except OSError as exc:
        raise UpdateProblem(f"{label}-unreadable") from exc
    try:
        before = stat_at(dir_fd, path.name)
        fd = open_at(dir_fd, path.name, read_flags())
    except OSError as exc:
        close_dir(dir_fd)
        raise UpdateProblem(f"{label}-missing") from exc
    try:
        after = os.fstat(fd)
        identity = lambda value: (
            value.st_dev,
            value.st_ino,
            value.st_size,
            value.st_mtime_ns,
            (getattr(value, "st_birthtime_ns", 0) if os.name == "nt" else value.st_ctime_ns),
            value.st_mode,
            value.st_uid,
            value.st_nlink,
        )
        if (
            not stat.S_ISREG(after.st_mode)
            or after.st_uid not in {uid(), 0}
            or after.st_nlink != 1
            or identity(before) != identity(after)
        ):
            raise UpdateProblem(f"{label}-unsafe")
        if after.st_size > MAX_OUTPUT:
            raise UpdateProblem(f"{label}-too-large")
        data = b""
        while len(data) <= MAX_OUTPUT:
            chunk = os.read(fd, min(65536, MAX_OUTPUT + 1 - len(data)))
            if not chunk:
                break
            data += chunk
        final = os.fstat(fd)
        if len(data) > MAX_OUTPUT or identity(after) != identity(final):
            raise UpdateProblem(f"{label}-changed")
    finally:
        os.close(fd)
        close_dir(dir_fd)
    try:
        return json.loads(data)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise UpdateProblem(f"{label}-invalid") from exc


def run_command(
    argv: list[str],
    *,
    cwd: str,
    timeout: int,
    extra_env: Optional[dict[str, str]] = None,
) -> tuple[int, bytes, bytes]:
    if TOTAL_DEADLINE is not None:
        timeout = min(timeout, max(0.0, TOTAL_DEADLINE - time.monotonic()))
    if timeout <= 0:
        raise UpdateProblem("update-deadline-exceeded", status="failed", command=argv[:3])
    env = os.environ.copy()
    if extra_env:
        env.update(extra_env)
    process: Optional[subprocess.Popen[bytes]] = None
    completed_normally = False
    selector = selectors.DefaultSelector()
    try:
        process = subprocess.Popen(
            argv,
            cwd=cwd,
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            **(portable().group() if IS_WINDOWS else {"start_new_session": True}),
        )
        assert process.stdout is not None and process.stderr is not None
        if IS_WINDOWS:  # select() takes only sockets there: communicate() reads both pipes itself
            out, err = process.communicate(timeout=timeout)
            if len(out) > MAX_OUTPUT or len(err) > MAX_OUTPUT:
                raise UpdateProblem("command-output-too-large", status="failed", command=argv[:3])
            return_code = process.returncode
            completed_normally = True
            return return_code, out, err
        selector.register(process.stdout, selectors.EVENT_READ, "out")
        selector.register(process.stderr, selectors.EVENT_READ, "err")
        buffers = {"out": bytearray(), "err": bytearray()}
        deadline = time.monotonic() + timeout
        while selector.get_map():
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise UpdateProblem("command-timeout", status="failed", command=argv[:3])
            for key, _ in selector.select(min(remaining, 0.1)):
                chunk = os.read(key.fileobj.fileno(), 65536)
                if not chunk:
                    selector.unregister(key.fileobj)
                    continue
                buffers[key.data].extend(chunk)
                if len(buffers[key.data]) > MAX_OUTPUT:
                    raise UpdateProblem(
                        "command-output-too-large", status="failed", command=argv[:3]
                    )
        return_code = process.wait(timeout=max(0.1, deadline - time.monotonic()))
        out, err = bytes(buffers["out"]), bytes(buffers["err"])
        completed_normally = True
    except FileNotFoundError as exc:
        raise UpdateProblem("command-missing", status="failed", command=argv[0]) from exc
    except subprocess.TimeoutExpired as exc:
        raise UpdateProblem("command-timeout", status="failed", command=argv[:3]) from exc
    except OSError as exc:
        raise UpdateProblem("command-start-failed", status="failed", command=argv[0]) from exc
    finally:
        selector.close()
        if process is not None and not completed_normally and IS_WINDOWS:
            portable().kill_tree(process)
            try:
                process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                pass
        elif process is not None and not completed_normally:
            # SIGTERM first, so git can remove its own lock files (a SIGKILLed deepen leaves
            # .git/shallow.lock and wedges every later one), then SIGKILL the whole group.
            for sig, fallback in ((signal.SIGTERM, process.terminate), (signal.SIGKILL, process.kill)):
                try:
                    os.killpg(process.pid, sig)
                except (ProcessLookupError, PermissionError):
                    if process.poll() is None:
                        fallback()
                try:
                    process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    pass
        if process is not None:
            if process.stdout is not None:
                process.stdout.close()
            if process.stderr is not None:
                process.stderr.close()
    return return_code, out, err


def command_json(argv: list[str], *, cwd: str, timeout: int, label: str) -> Any:
    code, out, _ = run_command(argv, cwd=cwd, timeout=timeout)
    if code != 0:
        raise UpdateProblem(f"{label}-failed", status="failed")
    try:
        return json.loads(out)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise UpdateProblem(f"{label}-invalid", status="failed") from exc


def repository_root(explicit: Optional[str]) -> str:
    candidate = explicit or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()
    try:
        result = subprocess.run(
            ["git", "-C", candidate, "rev-parse", "--show-toplevel"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=5,
            check=False,
        )
        if result.returncode == 0 and result.stdout.strip():
            return real(result.stdout.decode().strip())
    except (OSError, subprocess.TimeoutExpired, UnicodeDecodeError):
        pass
    return real(candidate)


def read_pin(repo: str) -> Optional[str]:
    path = Path(repo, ".claude", "ds-config.json")
    if not os.path.lexists(path):
        return None
    try:
        data = safe_json_file(path, "repository-config", within=repo)
    except UpdateProblem as exc:
        raise UpdateProblem(exc.code, status=exc.status, **{**exc.fields, "path": str(path)}) from exc
    if not isinstance(data, dict):
        raise UpdateProblem("repository-config-invalid", path=str(path))
    plugin = data.get("plugin") or {}
    if not isinstance(plugin, dict):
        raise UpdateProblem("repository-config-invalid", path=str(path))
    pin = plugin.get("pin")
    if pin is None:
        return None
    if not isinstance(pin, str) or not SEMVER.fullmatch(pin):
        raise UpdateProblem("repository-pin-invalid", path=str(path))
    return pin


def plugin_rows(cwd: str) -> list[dict[str, Any]]:
    data = command_json(
        [claude(), "plugin", "list", "--json"], cwd=cwd, timeout=15, label="plugin-list"
    )
    if not isinstance(data, list) or any(not isinstance(row, dict) for row in data):
        raise UpdateProblem("plugin-list-invalid", status="failed")
    return data


def row_id(row: dict[str, Any]) -> str:
    value = row.get("id") or row.get("name") or ""
    return value if isinstance(value, str) else ""


def is_devstride(row: dict[str, Any]) -> bool:
    plugin_id = row_id(row)
    return SAFE_ID.fullmatch(plugin_id) is not None and plugin_id.split("@", 1)[0] in {
        "devstride",
        "ds",
    }


@functools.lru_cache(maxsize=None)
def repository_key(path: str) -> str:
    """The main worktree's root for any checkout of a repository (via its git common dir), so the
    main checkout and every linked worktree share one key; the path itself when git cannot say."""
    try:
        result = subprocess.run(
            ["git", "-C", path, "rev-parse", "--git-common-dir"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=5,
            check=False,
        )
        common = result.stdout.decode().strip() if result.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired, UnicodeDecodeError):
        common = ""
    if common:
        common = real(common if os.path.isabs(common) else os.path.join(path, common))
        if os.path.basename(common) == ".git":
            return os.path.dirname(common)
    return real(path)


def describe_row(row: dict[str, Any]) -> str:
    project = row.get("projectPath")
    where = f", {real(project)}" if isinstance(project, str) else ""
    return f"{row_id(row)} ({row.get('scope', 'unknown')}{where})"


def row_bound_to_repo(row: dict[str, Any], repo: str) -> bool:
    scope = row.get("scope")
    project = row.get("projectPath")
    if scope not in {"project", "local"} or not isinstance(project, str):
        return False
    # Claude Code applies a project or local install to every checkout of its repository — the main
    # checkout and each linked worktree — so the helper binds it the same way.
    return real(project) == repo or repository_key(real(project)) == repository_key(repo)


def inspect_install(root: str, repo: str) -> dict[str, Any]:
    manifest = safe_json_file(
        Path(root, ".claude-plugin", "plugin.json"), "running-manifest", within=root
    )
    if not isinstance(manifest, dict) or manifest.get("name") != "devstride":
        raise UpdateProblem("running-manifest-invalid")
    running = manifest.get("version")
    if not isinstance(running, str) or not SEMVER.fullmatch(running):
        raise UpdateProblem("running-version-invalid")

    rows = plugin_rows(repo)
    devstride_rows = [row for row in rows if is_devstride(row)]
    if any(type(row.get("enabled", True)) is not bool for row in devstride_rows):
        raise UpdateProblem("installed-row-invalid")
    root_rows = [
        row
        for row in devstride_rows
        if real(str(row.get("installPath") or "")) == root
    ]
    # One version's installs share one cache folder, so other repositories' project installs can
    # point at the loaded copy too; they do not apply here. What applies is every machine-wide row and
    # every project/local row recorded in a checkout of THIS repository — Claude Code may load any of
    # them — so two of those remain the ambiguity, never a guess.
    shared = [row for row in devstride_rows if row.get("scope") in {"user", "managed"}]
    bound = [row for row in devstride_rows if row_bound_to_repo(row, repo)]
    applicable = shared + bound
    if any(
        row.get("enabled", True) is not True
        and real(str(row.get("installPath") or "")) == root
        for row in applicable
    ):
        raise UpdateProblem("loaded-install-disabled")
    applicable = [row for row in applicable if row.get("enabled", True) is True]
    if len(applicable) > 1:
        candidates = sorted(describe_row(row) for row in applicable)
        raise UpdateProblem("multiple-applicable-installs", candidates=candidates)
    if not applicable:
        if any(row.get("scope") in {"project", "local"} for row in root_rows):
            raise UpdateProblem("project-install-unbound")
        raise UpdateProblem("loaded-install-not-found")

    row = applicable[0]
    plugin_id = row_id(row)
    scope = row.get("scope")
    install_path = row.get("installPath")
    version = row.get("version")
    if not SAFE_ID.fullmatch(plugin_id) or scope not in SCOPES:
        raise UpdateProblem("installed-row-invalid")
    if not isinstance(install_path, str) or not install_path:
        raise UpdateProblem("installed-row-invalid")
    if not isinstance(version, str) or not SEMVER.fullmatch(version):
        raise UpdateProblem("installed-version-invalid")

    installed_root = real(install_path)
    if installed_root == root:
        resolution = "exact"
    else:
        root_path = Path(root)
        installed_path = Path(installed_root)
        derived = f"{root_path.parent.name}@{root_path.parent.parent.name}"
        same_lineage = real(root_path.parent) == real(installed_path.parent)
        if derived != plugin_id or not same_lineage:
            raise UpdateProblem("loaded-install-not-found")
        resolution = "cache-lineage"

    installed_manifest = safe_json_file(
        Path(installed_root, ".claude-plugin", "plugin.json"),
        "installed-manifest",
        within=installed_root,
    )
    if (
        not isinstance(installed_manifest, dict)
        or installed_manifest.get("name") != "devstride"
        or installed_manifest.get("version") != version
    ):
        raise UpdateProblem("installed-manifest-mismatch")

    project_path = row.get("projectPath") if scope in {"project", "local"} else None
    if scope in {"project", "local"} and not row_bound_to_repo(row, repo):
        raise UpdateProblem("project-install-unbound")
    checkouts = [repo]
    if isinstance(project_path, str) and real(project_path) != repo and os.path.isdir(project_path):
        checkouts.append(real(project_path))  # a worktree cannot unpin the checkout that owns the copy
    pin_sources = [
        {"pin": found, "path": str(Path(checkout, ".claude", "ds-config.json"))}
        for checkout in checkouts
        for found in [read_pin(checkout)]
        if found
    ]
    pin = "|".join(sorted({source["pin"] for source in pin_sources})) or None
    fingerprint_input = json.dumps(
        [plugin_id, scope, real(project_path) if isinstance(project_path, str) else None, pin],
        separators=(",", ":"),
    )
    return {
        "status": "ok",
        "code": "installed",
        "runningVersion": running,
        "diskVersion": version,
        "id": plugin_id,
        "scope": scope,
        "installPath": installed_root,
        "marketplace": plugin_id.split("@", 1)[1],
        "projectPath": real(project_path) if isinstance(project_path, str) else None,
        "repoBound": row_bound_to_repo(row, repo),
        "bindingExact": isinstance(project_path, str) and real(project_path) == repo,
        "resolution": resolution,
        "pin": pin,
        "pinSources": pin_sources,
        "fingerprint": hashlib.sha256(fingerprint_input.encode()).hexdigest(),
    }


def marketplace_row(name: str, cwd: str) -> dict[str, Any]:
    data = command_json(
        [claude(), "plugin", "marketplace", "list", "--json"],
        cwd=cwd,
        timeout=15,
        label="marketplace-list",
    )
    if not isinstance(data, list):
        raise UpdateProblem("marketplace-list-invalid", status="failed")
    matches = [row for row in data if isinstance(row, dict) and row.get("name") == name]
    if len(matches) != 1:
        raise UpdateProblem("marketplace-missing" if not matches else "marketplace-ambiguous")
    row = matches[0]
    ref = row.get("ref")
    repo_source = row.get("repo")
    source = row.get("source")
    if (isinstance(ref, str) and ref) or (
        isinstance(repo_source, str) and re.fullmatch(r"[^/@]+/[^/@]+@.+", repo_source)
    ):
        raise UpdateProblem("marketplace-pinned", ref=ref or repo_source)
    if source in {"seed", "managed-seed"}:
        raise UpdateProblem("marketplace-managed")
    if source == "github" and repo_source == CANONICAL_REPO:
        location = row.get("installLocation")
        if not isinstance(location, str) or not location:
            raise UpdateProblem("marketplace-location-missing")
        return dict(row, kind="github", channel="latest")
    # A catalog added from an address: trusted only when the address is exactly one of the fixed
    # set (production's catalog, plus a stage's or the tests-only one this machine's own
    # environment names). No server answer can add to it.
    if source == "url" and sources().is_trusted_catalog(row.get("url")):
        return dict(row, kind="devstride", channel=sources().catalog_channel(row.get("url")))
    raise UpdateProblem("marketplace-untrusted")


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args: Any, **kwargs: Any) -> None:
        return None  # a redirect answer is then an error: the address itself must answer


def fetch(url: str, *, limit: int, label: str, timeout: float = 10.0, redirects: bool = False) -> bytes:
    """One https GET, its body at most `limit` bytes, the whole call inside the helper's deadline.
    Python's default certificate store is used (so SSL_CERT_FILE applies). A redirect is followed
    only when `redirects` (the zip, which its checksum proves); a catalog must answer from its own
    trusted address."""
    if not url.startswith("https://"):
        raise UpdateProblem(f"{label}-unsafe", status="failed")
    deadline = time.monotonic() + timeout
    if TOTAL_DEADLINE is not None:
        deadline = min(deadline, TOTAL_DEADLINE)
    if deadline - time.monotonic() <= 0:
        raise UpdateProblem("update-deadline-exceeded", status="failed")
    request = urllib.request.Request(url, headers={"User-Agent": "devstride-plugin"})
    outcome: dict[str, Any] = {}

    def worker() -> None:
        data = bytearray()
        try:
            opener = urllib.request.build_opener() if redirects else urllib.request.build_opener(_NoRedirect)
            with opener.open(request, timeout=max(0.5, min(10.0, deadline - time.monotonic()))) as response:
                if response.status != 200:
                    outcome["problem"] = UpdateProblem(f"{label}-unreachable", status="failed")
                    return
                while time.monotonic() <= deadline:
                    chunk = response.read(65536)
                    if not chunk:
                        outcome["data"] = bytes(data)
                        return
                    data.extend(chunk)
                    if len(data) > limit:
                        outcome["problem"] = UpdateProblem(f"{label}-too-large", status="failed")
                        return
        except Exception:  # unreachable, refused, cut short, a bad certificate
            outcome["problem"] = UpdateProblem(f"{label}-unreachable", status="failed")

    # A socket timeout bounds each read, not the call: a body that trickles in would hold it, so
    # the whole call runs in a thread the deadline abandons.
    thread = threading.Thread(target=worker, daemon=True)
    thread.start()
    thread.join(max(0.0, deadline - time.monotonic()) + 0.5)
    if "data" in outcome and not thread.is_alive():
        return outcome["data"]
    if "problem" in outcome:
        raise outcome["problem"]
    raise UpdateProblem(f"{label}-unreachable", status="failed", reason="timeout")


def catalog_release(catalog_url: str, entry_name: str = "devstride") -> dict[str, str]:
    """The newest release a DevStride catalog names: its version, zip address (https) and sha256
    (64 hex characters)."""
    if not sources().is_trusted_catalog(catalog_url):
        raise UpdateProblem("marketplace-untrusted")
    raw = fetch(catalog_url, limit=CATALOG_LIMIT, label="catalog")
    try:
        catalog = json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise UpdateProblem("catalog-invalid", status="failed") from exc
    plugins = catalog.get("plugins") if isinstance(catalog, dict) else None
    if not isinstance(plugins, list):
        raise UpdateProblem("catalog-invalid", status="failed")
    entries = [entry for entry in plugins if isinstance(entry, dict) and entry.get("name") == entry_name]
    if len(entries) != 1:
        raise UpdateProblem("marketplace-entry-unsupported")
    entry = entries[0]
    version, source = entry.get("version"), entry.get("source")
    if not isinstance(version, str) or not SEMVER.fullmatch(version):
        raise UpdateProblem("marketplace-version-invalid")
    if not isinstance(source, dict):
        raise UpdateProblem("marketplace-entry-unsupported")
    # The zip is trusted by the sha256 this trusted catalog gives, never by its host: a release's
    # zip is answered from the media host, and a stand-in catalog's from a private address.
    url, digest = source.get("url"), source.get("sha256")
    parsed = urllib.parse.urlsplit(url) if isinstance(url, str) else None
    if (
        parsed is None
        or parsed.scheme != "https"
        or not parsed.netloc
        or not isinstance(digest, str)
        or not SHA256.fullmatch(digest)
    ):
        raise UpdateProblem("marketplace-entry-unsupported")
    return {"version": version, "url": url, "sha256": digest, "catalog": catalog_url}


def archive_payload(release: dict[str, str]) -> tuple[dict[str, tuple[str, str]], Callable[[str], bool]]:
    """The release's shipped files from its zip, in the shape tagged_payload builds from a tag:
    path -> (mode, git blob id). The zip is trusted only by its sha256 from the catalog; a link, an
    absolute path or one that climbs out of the folder is refused before anything is compared."""
    data = fetch(release["url"], limit=ARCHIVE_LIMIT, label="archive", timeout=60.0, redirects=True)
    if hashlib.sha256(data).hexdigest() != release["sha256"]:
        raise UpdateProblem("archive-checksum-mismatch", status="failed", expected=release["sha256"])
    try:
        archive = zipfile.ZipFile(io.BytesIO(data))
        members = archive.infolist()
    except (zipfile.BadZipFile, OSError, ValueError) as exc:
        raise UpdateProblem("archive-invalid", status="failed") from exc
    contents: dict[str, tuple[str, bytes]] = {}
    total = 0
    try:
        for info in members:
            name = info.filename
            if name.endswith("/"):
                continue
            kind = (info.external_attr >> 16) & 0o170000
            parts = name.split("/")
            if (
                not name
                or name.startswith("/")
                or "\\" in name
                or re.match(r"^[A-Za-z]:", name)
                or ".." in parts
                or "" in parts
                or kind == stat.S_IFLNK
                or (kind and kind != stat.S_IFREG)
                or name in contents
            ):
                raise UpdateProblem("archive-unsafe", status="failed", path=name[:200])
            body = archive.read(info)
            total += len(body)
            if total > ARCHIVE_LIMIT:
                raise UpdateProblem("archive-too-large", status="failed")
            mode = "100755" if (info.external_attr >> 16) & 0o111 else "100644"
            contents[name] = (mode, body)
    except UpdateProblem:
        raise
    except (zipfile.BadZipFile, OSError, ValueError, RuntimeError, EOFError) as exc:
        raise UpdateProblem("archive-invalid", status="failed") from exc
    helper = contents.get("skills/update/scripts/update-plugin.py")
    try:
        files, dirs = parse_inert(helper[1].decode("utf-8")) if helper else (frozenset(), ())
    except UnicodeDecodeError:
        files, dirs = frozenset(), ()
    inert = lambda path: is_inert(path) and (path in files or path.startswith(dirs))
    manifest = contents.get(".claude-plugin/plugin.json")
    try:
        shipped = json.loads(manifest[1]) if manifest else None
    except (UnicodeDecodeError, json.JSONDecodeError):
        shipped = None
    if not isinstance(shipped, dict) or shipped.get("name") != "devstride":
        raise UpdateProblem("archive-invalid", status="failed")
    if shipped.get("version") != release["version"]:
        raise UpdateProblem("marketplace-release-mismatch", publishedVersion=release["version"])
    entries = {
        path: (mode, hashlib.sha1(b"blob " + str(len(body)).encode() + b"\0" + body).hexdigest())
        for path, (mode, body) in contents.items()
        if not inert(path)
    }
    if not entries:
        raise UpdateProblem("archive-invalid", status="failed")
    return entries, inert


MARKETPLACE_KEYS = ("name", "source", "repo", "url", "ref", "installLocation")


def marketplace_target(row: dict[str, Any], entry_name: str) -> str:
    location = Path(str(row["installLocation"]))
    catalog = safe_json_file(
        location / ".claude-plugin" / "marketplace.json",
        "marketplace-catalog",
        within=location,
    )
    if not isinstance(catalog, dict) or not isinstance(catalog.get("plugins"), list):
        raise UpdateProblem("marketplace-catalog-invalid")
    entries = [
        entry
        for entry in catalog["plugins"]
        if isinstance(entry, dict) and entry.get("name") == entry_name
    ]
    if len(entries) != 1 or entries[0].get("source") != "./":
        raise UpdateProblem("marketplace-entry-unsupported")
    manifest = safe_json_file(
        location / ".claude-plugin" / "plugin.json",
        "marketplace-manifest",
        within=location,
    )
    if not isinstance(manifest, dict) or manifest.get("name") != "devstride":
        raise UpdateProblem("marketplace-manifest-invalid")
    version = manifest.get("version")
    if not isinstance(version, str) or not SEMVER.fullmatch(version):
        raise UpdateProblem("marketplace-version-invalid")
    return version


def newest_release(cwd: str) -> dict[str, str]:
    code, out, _ = run_command(
        [
            "git",
            "ls-remote",
            "--tags",
            "https://github.com/devstride/claude-plugin",
            "refs/tags/devstride--v*",
        ],
        cwd=cwd,
        timeout=15,
    )
    direct: dict[str, str] = {}
    peeled: dict[str, str] = {}
    try:
        for raw_line in out.decode("ascii").splitlines():
            oid, ref = raw_line.split()
            if not re.fullmatch(r"[0-9a-f]{40,64}", oid):
                continue
            if ref.endswith("^{}"):
                peeled[ref[:-3]] = oid
            elif re.fullmatch(r"refs/tags/devstride--v[0-9]+\.[0-9]+\.[0-9]+", ref):
                direct[ref] = oid
    except (UnicodeDecodeError, ValueError) as exc:
        raise UpdateProblem("latest-release-unreachable", status="failed") from exc
    if code != 0 or not direct:
        raise UpdateProblem("latest-release-unreachable", status="failed")
    ref = max(direct, key=lambda item: semver(item.rsplit("--v", 1)[1]))
    version = ref.rsplit("--v", 1)[1]
    return {
        "version": version,
        "tag": ref[len("refs/tags/") :],
        "commit": peeled.get(ref, direct[ref]),
    }


def git_code(location: str, args: list[str], cwd: str, timeout: int = 10) -> tuple[int, bytes]:
    code, out, _ = run_command(["git", "-C", location, *args], cwd=cwd, timeout=timeout)
    return code, out


def ensure_release_history(location: str, release_commit: str, cwd: str) -> None:
    """Claude Code clones a marketplace with --depth 1 and only ever pulls, so a copy cloned after
    the tag can lack the release commit or the history linking HEAD to it. Deepen it once: HEAD and
    the working tree do not move, and nothing fetched is trusted except by its hash."""
    code, out = git_code(location, ["rev-parse", "--show-toplevel"], cwd)
    if code != 0 or real(out.decode("utf-8", "replace").strip()) != location:
        raise UpdateProblem("marketplace-checkout-invalid")

    def present() -> bool:
        return git_code(location, ["cat-file", "-e", f"{release_commit}^{{commit}}"], cwd)[0] == 0

    if present() and git_code(
        location, ["merge-base", "--is-ancestor", release_commit, "HEAD"], cwd
    )[0] == 0:
        return
    code, out = git_code(location, ["rev-parse", "--is-shallow-repository"], cwd)
    if code == 0 and out.strip() == b"true":
        code, git_dir = git_code(location, ["rev-parse", "--absolute-git-dir"], cwd)
        lock = os.path.join(git_dir.decode("utf-8", "replace").strip(), "shallow.lock")
        if code == 0 and os.path.lexists(lock):
            raise UpdateProblem("marketplace-shallow-lock", path=lock, retryCommand=None)
        try:
            fetch, _ = git_code(
                location, ["fetch", "--quiet", "--no-tags", "--unshallow", "origin"], cwd, timeout=60
            )
        except UpdateProblem as exc:
            if exc.code not in {"command-timeout", "update-deadline-exceeded"}:
                raise
            raise UpdateProblem(
                "marketplace-deepen-failed",
                status="failed",
                reason="timeout",
                retryCommand="/devstride:update",
            ) from exc
        if fetch != 0:
            raise UpdateProblem(
                "marketplace-deepen-failed",
                status="failed",
                reason="error",
                retryCommand="/devstride:update",
            )
    if not present():
        raise UpdateProblem("release-commit-unavailable", expectedCommit=release_commit)


def release_inert(location: str, release_commit: str, cwd: str) -> Callable[[str], bool]:
    """A path goes unverified only when this helper AND the release being installed both list it
    as inert, so older helpers honour a release that narrows the list. A release without the list
    (older than 3.5.1) makes nothing inert: the strict rule it was built for."""
    code, out = git_code(
        location, ["show", f"{release_commit}:skills/update/scripts/update-plugin.py"], cwd
    )
    try:
        files, dirs = parse_inert(out.decode("utf-8")) if code == 0 else (frozenset(), ())
    except UnicodeDecodeError:
        files, dirs = frozenset(), ()
    return lambda path: is_inert(path) and (path in files or path.startswith(dirs))


def shipped_changes(
    location: str, release_commit: str, head: str, cwd: str, inert: Callable[[str], bool]
) -> Optional[list[str]]:
    """Shipped paths a later HEAD changes relative to the release, or None when HEAD does not
    descend from it — a rewritten or diverged history is never 'the release plus maintainer docs'."""
    code, _ = git_code(location, ["merge-base", "--is-ancestor", release_commit, head], cwd)
    if code == 1:
        return None
    if code != 0:
        raise UpdateProblem("marketplace-checkout-invalid")
    # --no-renames: a move out of skills/ must list the shipped path it removes, not only the
    # inert path it lands on.
    code, out, _ = run_command(
        ["git", "-C", location, "diff", "--no-ext-diff", "--no-renames", "--name-only", "-z",
         release_commit, head],
        cwd=cwd,
        timeout=10,
    )
    if code != 0:
        raise UpdateProblem("marketplace-checkout-invalid")
    try:
        paths = [raw.decode("utf-8") for raw in out.split(b"\0") if raw]
    except UnicodeDecodeError as exc:
        raise UpdateProblem("marketplace-checkout-invalid") from exc
    return sorted(path for path in paths if not inert(path))


def attest_marketplace(
    row: dict[str, Any], release: dict[str, str], cwd: str, inert: Callable[[str], bool]
) -> str:
    """Prove the catalogue checkout serves the release: HEAD is the tag's commit, or a descendant
    that changes only inert files, so what Claude copies from it ships exactly the release. Returns
    HEAD, which the re-attestation before mutation must see again."""
    location = real(str(row["installLocation"]))
    checks = (
        (["git", "-C", location, "rev-parse", "--show-toplevel"], "root"),
        (["git", "-C", location, "rev-parse", "HEAD"], "head"),
        (["git", "-C", location, "status", "--porcelain", "--untracked-files=all"], "status"),
    )
    values: dict[str, str] = {}
    for argv, key in checks:
        code, out, _ = run_command(argv, cwd=cwd, timeout=10)
        if code != 0:
            raise UpdateProblem("marketplace-checkout-invalid")
        values[key] = out.decode("utf-8", "replace").strip()
    if real(values["root"]) != location:
        raise UpdateProblem("marketplace-checkout-invalid")
    if values["status"]:
        raise UpdateProblem("marketplace-checkout-dirty")
    head = values["head"]
    if head != release["commit"]:
        shipped = shipped_changes(location, release["commit"], head, cwd, inert)
        if shipped is None or shipped:
            raise UpdateProblem(
                "marketplace-checkout-untagged",
                expectedCommit=release["commit"],
                actualCommit=head,
                descendsFromRelease=shipped is not None,
                shippedChanges=(shipped or [])[:5],
            )
    return head


def tagged_payload(
    row: dict[str, Any], release: dict[str, str], cwd: str, inert: Callable[[str], bool]
) -> dict[str, tuple[str, str]]:
    """The release's shipped files. Inert files are left out: the install may carry a later
    commit's copies of them, and nothing a session runs reads them."""
    location = real(str(row["installLocation"]))
    code, out, _ = run_command(
        ["git", "-C", location, "ls-tree", "-r", "-z", release["commit"]],
        cwd=cwd,
        timeout=10,
    )
    if code != 0:
        raise UpdateProblem("marketplace-tree-unreadable")
    entries: dict[str, tuple[str, str]] = {}
    all_modes: dict[str, str] = {}
    try:
        for record in out.rstrip(b"\0").split(b"\0"):
            if not record:
                continue
            metadata, raw_path = record.split(b"\t", 1)
            mode, kind, blob = metadata.decode("ascii").split()
            path = raw_path.decode("utf-8")
            parts = Path(path).parts
            if (
                kind != "blob"
                or mode not in {"100644", "100755", "120000"}
                or not re.fullmatch(r"[0-9a-f]{40,64}", blob)
                or not parts
                or Path(path).is_absolute()
                or ".." in parts
                or path in all_modes
            ):
                raise ValueError
            all_modes[path] = mode
            if not inert(path):
                entries[path] = (mode, blob)
    except (UnicodeDecodeError, ValueError) as exc:
        raise UpdateProblem("marketplace-tree-invalid") from exc
    if not entries:
        raise UpdateProblem("marketplace-tree-invalid")
    for path, (mode, blob) in entries.items():
        if mode != "120000":
            continue
        # A shipped link may point only at a shipped regular file of this release — never a
        # directory (the tree root included), another link, a case variant, or a skipped path.
        code, target, _ = run_command(
            ["git", "-C", location, "cat-file", "blob", blob], cwd=cwd, timeout=10
        )
        try:
            text = target.decode("utf-8") if code == 0 else ""
        except UnicodeDecodeError:
            text = ""
        resolved = posixpath.normpath(posixpath.join(posixpath.dirname(path), text)) if text else ""
        if (
            not text
            or posixpath.isabs(text)
            or all_modes.get(resolved) not in {"100644", "100755"}
            or inert(resolved)
        ):
            raise UpdateProblem("marketplace-tree-invalid", path=path)
    return entries


def python_cache(parent: str, name: str) -> bool:
    """A `__pycache__` folder Python wrote: a real directory holding only regular `.pyc` files."""
    path = os.path.join(parent, name)
    if name != "__pycache__" or os.path.islink(path) or not os.path.isdir(path):
        return False
    try:
        with os.scandir(path) as entries:
            return all(
                entry.name.endswith(".pyc") and entry.is_file(follow_symlinks=False)
                for entry in entries
            )
    except OSError:
        return False


def _verify_installed_payload(
    root: str, entries: dict[str, tuple[str, str]], inert: Callable[[str], bool]
) -> None:
    root = real(root)
    try:
        root_stat = os.lstat(root)
    except OSError as exc:
        raise UpdateProblem("installed-payload-missing") from exc
    me = uid()
    if not stat.S_ISDIR(root_stat.st_mode) or root_stat.st_uid not in {me, 0}:
        raise UpdateProblem("installed-payload-unsafe")

    marker_snapshot: Optional[tuple[int, ...]] = None
    marker_identity = lambda value: (
        value.st_dev,
        value.st_ino,
        value.st_mode,
        value.st_uid,
        value.st_nlink,
        value.st_mtime_ns,
        (getattr(value, "st_birthtime_ns", 0) if os.name == "nt" else value.st_ctime_ns),
    )
    try:
        root_fd = open_dir(root)
        try:
            opened_root = stat_dir(root_fd)
            if (opened_root.st_dev, opened_root.st_ino) != (root_stat.st_dev, root_stat.st_ino):
                raise UpdateProblem("installed-payload-changed")
            try:
                marker_info = stat_at(root_fd, ".in_use")
            except FileNotFoundError:
                marker_info = None
            if marker_info is not None:
                if not stat.S_ISDIR(marker_info.st_mode) or marker_info.st_uid != me:
                    raise UpdateProblem("installed-payload-unsafe")
                marker_fd = open_dir(".in_use", at=root_fd)
                try:
                    opened_marker = stat_dir(marker_fd)
                    if marker_identity(marker_info) != marker_identity(opened_marker):
                        raise UpdateProblem("installed-payload-changed")
                    marker_snapshot = marker_identity(opened_marker)
                    for name in os.listdir(marker_fd):
                        info = stat_at(marker_fd, name)
                        if (
                            not re.fullmatch(r"[0-9]+", name)
                            or not stat.S_ISREG(info.st_mode)
                            or info.st_uid != me
                            or info.st_nlink != 1
                            or info.st_size > 4096
                        ):
                            raise UpdateProblem("installed-payload-unsafe")
                        fd = open_at(marker_fd, name, read_flags())
                        try:
                            data = os.read(fd, 4097)
                            final = os.fstat(fd)
                        finally:
                            os.close(fd)
                        if len(data) > 4096 or (final.st_size, final.st_mtime_ns) != (
                            info.st_size,
                            info.st_mtime_ns,
                        ):
                            raise UpdateProblem("installed-payload-changed")
                        try:
                            marker = json.loads(data)
                        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
                            raise UpdateProblem("installed-payload-unsafe") from exc
                        # Claude Code names the start time procStart on macOS and Linux and
                        # procStartFt (a Windows file time) on Windows: exactly one of them.
                        started = next((k for k in ("procStart", "procStartFt") if isinstance(marker, dict) and k in marker), None)
                        if (
                            not isinstance(marker, dict)
                            or started is None
                            or set(marker) != {"pid", started}
                            or type(marker["pid"]) is not int
                            or marker["pid"] != int(name)
                            or not isinstance(marker[started], str)
                            or len(marker[started]) > 128
                        ):
                            raise UpdateProblem("installed-payload-unsafe")
                    if marker_identity(opened_marker) != marker_identity(stat_dir(marker_fd)):
                        raise UpdateProblem("installed-payload-changed")
                finally:
                    close_dir(marker_fd)
        finally:
            close_dir(root_fd)
    except UpdateProblem:
        raise
    except OSError as exc:
        # Claude creates/removes `.in_use` markers as sessions start and stop. A race is not an
        # integrity verdict: retry once in the wrapper, then fail closed with a useful code.
        raise UpdateProblem("installed-payload-changed") from exc

    actual: set[str] = set()
    def walk_error(error: OSError) -> None:
        raise error
    try:
        for directory, dirs, files in os.walk(root, followlinks=False, onerror=walk_error):
            relative_dir = os.path.relpath(directory, root).replace(os.sep, "/")
            for name in list(dirs):
                path = name if relative_dir == "." else f"{relative_dir}/{name}"
                if path == ".in_use" or inert(f"{path}/") or python_cache(directory, name):
                    # Python's compiled-copy cache is written beside any helper a process imports
                    # (a 3.17.0 status line did, every refresh): never shipped, so never payload.
                    # Only a real folder of plain .pyc files counts; anything else in one is checked.
                    dirs.remove(name)
                elif os.path.islink(os.path.join(directory, name)):
                    actual.add(path)
                    dirs.remove(name)
            for name in files:
                path = name if relative_dir == "." else f"{relative_dir}/{name}"
                if path != ".in_use" and not path.startswith(".in_use/") and not inert(path):
                    actual.add(path)
    except OSError as exc:
        raise UpdateProblem("installed-payload-unreadable") from exc
    expected = set(entries)
    if actual != expected:
        raise UpdateProblem(
            "installed-payload-mismatch",
            missing=sorted(expected - actual)[:5],
            extra=sorted(actual - expected)[:5],
        )

    total = 0
    for relative, (mode, expected_blob) in entries.items():
        path = Path(root, relative)
        parent = real(path.parent)
        if os.path.commonpath((root, parent)) != root:
            raise UpdateProblem("installed-payload-unsafe")
        dir_fd = None
        try:
            dir_fd = open_dir(parent)
            item = stat_at(dir_fd, path.name)
        except OSError as exc:
            if dir_fd is not None:
                close_dir(dir_fd)
            raise UpdateProblem("installed-payload-unreadable") from exc
        try:
            if item.st_uid not in {me, 0} or item.st_nlink != 1:
                raise UpdateProblem("installed-payload-unsafe")
            if mode == "120000":
                if not stat.S_ISLNK(item.st_mode):
                    raise UpdateProblem("installed-payload-mismatch")
                if isinstance(dir_fd, int):
                    data = os.readlink(path.name, dir_fd=dir_fd).encode("utf-8")
                else:
                    data = os.readlink(os.path.join(dir_fd, path.name)).encode("utf-8")
            else:
                if not stat.S_ISREG(item.st_mode):
                    raise UpdateProblem("installed-payload-mismatch")
                expected_exec = mode == "100755"
                # Windows keeps no execute bit (it reports one only for .exe-style names).
                executable = bool(item.st_mode & 0o111) if not IS_WINDOWS else expected_exec
                if executable != expected_exec or item.st_size > 16 * MAX_OUTPUT:
                    raise UpdateProblem("installed-payload-mismatch")
                fd = open_at(dir_fd, path.name, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0))
                try:
                    opened = os.fstat(fd)
                    if (opened.st_dev, opened.st_ino, opened.st_size, opened.st_mtime_ns) != (
                        item.st_dev,
                        item.st_ino,
                        item.st_size,
                        item.st_mtime_ns,
                    ):
                        raise UpdateProblem("installed-payload-changed")
                    chunks: list[bytes] = []
                    remaining = opened.st_size
                    while remaining:
                        chunk = os.read(fd, min(65536, remaining))
                        if not chunk:
                            raise UpdateProblem("installed-payload-changed")
                        chunks.append(chunk)
                        remaining -= len(chunk)
                    data = b"".join(chunks)
                    final = os.fstat(fd)
                    if (final.st_size, final.st_mtime_ns) != (opened.st_size, opened.st_mtime_ns):
                        raise UpdateProblem("installed-payload-changed")
                finally:
                    os.close(fd)
            total += len(data)
            if total > 64 * MAX_OUTPUT:
                raise UpdateProblem("installed-payload-too-large")
            blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
            if blob != expected_blob:
                raise UpdateProblem("installed-payload-mismatch", file=relative)
        finally:
            close_dir(dir_fd)

    # Claude can add/remove `.in_use` markers while another session starts or stops. Recheck the
    # directory after the payload proof; if it moved, retry everything instead of ignoring a name
    # whose contents changed after validation.
    try:
        root_fd = open_dir(root)
        try:
            try:
                final_marker = stat_at(root_fd, ".in_use")
            except FileNotFoundError:
                final_snapshot = None
            else:
                final_snapshot = marker_identity(final_marker)
        finally:
            close_dir(root_fd)
    except OSError as exc:
        raise UpdateProblem("installed-payload-changed") from exc
    if final_snapshot != marker_snapshot:
        raise UpdateProblem("installed-payload-changed")


def verify_installed_payload(
    root: str, entries: dict[str, tuple[str, str]], inert: Callable[[str], bool]
) -> None:
    last: Optional[UpdateProblem] = None
    for attempt in range(2):
        try:
            _verify_installed_payload(root, entries, inert)
            return
        except UpdateProblem as exc:
            last = exc
            if exc.code != "installed-payload-changed" or attempt:
                break
    assert last is not None
    changed = last.code == "installed-payload-changed"
    raise UpdateProblem(
        last.code,
        status="failed",
        retryCommand="/devstride:update" if changed else None,
        safeToReload=False,
        repairRequired=not changed,
        **last.fields,
    ) from last


@contextmanager
def update_lock(info: dict[str, Any]) -> Any:
    del info  # One marketplace checkout is shared by every alias, scope, and repository.
    base = Path(
        os.environ.get("XDG_RUNTIME_DIR")
        or os.environ.get("XDG_STATE_HOME")
        or Path.home() / ".local" / "state"
    )
    try:
        base.mkdir(mode=0o700, parents=True, exist_ok=True)
        base = Path(real(base))
        base_info = base.lstat()
        if not stat.S_ISDIR(base_info.st_mode) or base_info.st_uid != uid():
            raise UpdateProblem("update-lock-unsafe")
        base_fd = open_dir(str(base))
        try:
            try:
                if isinstance(base_fd, int):
                    os.mkdir("devstride-plugin", 0o700, dir_fd=base_fd)
                else:
                    os.mkdir(os.path.join(base_fd, "devstride-plugin"), 0o700)
            except FileExistsError:
                pass
            lock_dir_info = stat_at(base_fd, "devstride-plugin")
            if not stat.S_ISDIR(lock_dir_info.st_mode) or lock_dir_info.st_uid != uid():
                raise UpdateProblem("update-lock-unsafe")
            if isinstance(base_fd, int):  # Windows keeps no mode bits to set
                os.chmod("devstride-plugin", 0o700, dir_fd=base_fd, follow_symlinks=False)
        finally:
            close_dir(base_fd)
        path = base / "devstride-plugin" / "update.lock"
        fd = os.open(path, os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0), 0o600)
        current = os.fstat(fd)
        if not stat.S_ISREG(current.st_mode) or current.st_uid != uid() or current.st_nlink != 1:
            raise UpdateProblem("update-lock-unsafe")
        if hasattr(os, "fchmod"):  # Windows before Python 3.13 has none, and no mode bits to set
            os.fchmod(fd, 0o600)
        if IS_WINDOWS:
            if not portable().lock(fd, False):
                raise BlockingIOError("another update holds the lock")
        else:
            import fcntl

            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError as exc:
        if "fd" in locals():
            os.close(fd)
        raise UpdateProblem("update-in-progress") from exc
    except OSError as exc:
        if "fd" in locals():
            os.close(fd)
        raise UpdateProblem("update-lock-unavailable") from exc
    try:
        yield
    finally:
        if not IS_WINDOWS:
            import fcntl

            fcntl.flock(fd, fcntl.LOCK_UN)
        os.close(fd)  # which releases the Windows lock too


def same_install(left: dict[str, Any], right: dict[str, Any]) -> bool:
    return all(left.get(key) == right.get(key) for key in ("id", "scope", "projectPath", "pin"))


def contextual(base: dict[str, Any], function: Any, *args: Any, **kwargs: Any) -> Any:
    try:
        return function(*args, **kwargs)
    except UpdateProblem as exc:
        raise UpdateProblem(exc.code, status=exc.status, **{**base, **exc.fields}) from exc


def reinstall_commands(info: dict[str, Any]) -> list[str]:
    # Claude Code resolves a project/local install in the checkout it is recorded in, so the repair
    # runs there — in a subshell, so the directory change ends with the command instead of moving
    # the session's shell into another checkout.
    where = info.get("projectPath") if info.get("scope") in {"project", "local"} else None

    def there(command: str) -> str:
        return f"(cd {shlex.quote(where)} && {command})" if isinstance(where, str) and where else command

    return [
        there(f"claude plugin uninstall {info['id']} --scope {info['scope']} --keep-data"),
        there(f"claude plugin install {info['id']} --scope {info['scope']}"),
        "/devstride:update",
    ]


def apply_update_locked(root: str, repo: str, before: dict[str, Any]) -> dict[str, Any]:
    base = {
        "runningVersion": before["runningVersion"],
        "diskBefore": before["diskVersion"],
        "diskAfter": before["diskVersion"],
        "targetVersion": None,
        "id": before["id"],
        "scope": before["scope"],
        "projectPath": before["projectPath"],
        "marketplace": before["marketplace"],
        "reloadRequired": before["runningVersion"] != before["diskVersion"],
        "safeToReload": False,
        "repairRequired": False,
        "manualInspectionRequired": False,
        "repairCommands": [],
        "retryCommand": "/devstride:update",
    }
    if before["pin"]:
        raise UpdateProblem(
            "repository-pinned", **base, pin=before["pin"], pinSources=before["pinSources"],
            **(retired_pin(before["pinSources"]) or {})
        )
    if before["scope"] == "managed":
        raise UpdateProblem("managed-install", **base)

    first_marketplace = contextual(base, marketplace_row, before["marketplace"], repo)
    # The machine has one registration of the catalog, and it follows one channel. Nothing
    # automatic moves it to another (two repositories wanting different channels would move it
    # back and forth): a checkout that wants another channel holds, and the person is told how.
    # The checkout that owns the copy is asked first: a worktree cannot change its channel.
    owners = [path for path in (before.get("projectPath"), repo) if isinstance(path, str)]
    wanted, registered = sources().stated_channel(owners), first_marketplace.get("channel")
    if wanted is not None and registered != wanted:
        raise UpdateProblem("repository-channel", **base, channel=wanted, registeredChannel=registered,
                            channelNotice=sources().channel_notice(wanted, registered))
    keep_cache = {"CLAUDE_CODE_PLUGIN_KEEP_MARKETPLACE_ON_FAILURE": "1"}
    refresh = [claude(), "plugin", "marketplace", "update", before["marketplace"]]
    code, _, _ = contextual(
        base, run_command, refresh, cwd=repo, timeout=30, extra_env=keep_cache
    )
    if code != 0:
        raise UpdateProblem("marketplace-refresh-failed", status="failed", **base)

    after_refresh = contextual(base, inspect_install, root, repo)
    if not same_install(before, after_refresh):
        raise UpdateProblem("install-changed-during-update", **base)
    second_marketplace = contextual(base, marketplace_row, before["marketplace"], repo)
    for key in MARKETPLACE_KEYS:
        if first_marketplace.get(key) != second_marketplace.get(key):
            raise UpdateProblem("marketplace-changed-during-update", **base)

    entry_name = before["id"].split("@", 1)[0]
    from_catalog = second_marketplace["kind"] == "devstride"
    if from_catalog:
        # A DevStride registration: the release comes from the catalog, and its zip is proved by
        # the catalog's sha256 where a GitHub registration's checkout is proved by its tag.
        release = contextual(base, catalog_release, second_marketplace["url"], entry_name)
        payload, inert = contextual(base, archive_payload, release)
        target = release["version"]
        attested_head = None
    else:
        release = contextual(base, newest_release, repo)
        location = real(str(second_marketplace["installLocation"]))
        contextual(base, ensure_release_history, location, release["commit"], repo)
        inert = contextual(base, release_inert, location, release["commit"], repo)
        attested_head = contextual(base, attest_marketplace, second_marketplace, release, repo, inert)
        payload = contextual(base, tagged_payload, second_marketplace, release, repo, inert)
        target = contextual(base, marketplace_target, second_marketplace, entry_name)
    published = release["version"]
    base["targetVersion"] = target
    if target != published:
        raise UpdateProblem(
            "marketplace-release-mismatch", **base, publishedVersion=published
        )

    if semver(after_refresh["diskVersion"]) > semver(target) and from_catalog and sources().catalog_channel(
            second_marketplace["url"]) in ("stable", "pinned"):
        # The stable channel or one release's catalog serves an older release than the copy already
        # here: it is kept until the channel catches up, never downgraded and never a repair.
        base["diskAfter"] = after_refresh["diskVersion"]
        return {"status": "current", "code": "ahead-of-channel", **base, "repairCommands": [], "reloadRequired": False,
                "safeToReload": False}
    if semver(after_refresh["diskVersion"]) > semver(target):
        base["repairCommands"] = reinstall_commands(before)
        raise UpdateProblem(
            "installed-ahead-of-release",
            **{
                **base,
                "retryCommand": None,
                "safeToReload": False,
                "repairRequired": True,
            },
        )
    if after_refresh["diskVersion"] == target:
        base["repairCommands"] = reinstall_commands(before)
        contextual(base, verify_installed_payload, after_refresh["installPath"], payload, inert)
        base["diskAfter"] = after_refresh["diskVersion"]
        base["reloadRequired"] = before["runningVersion"] != after_refresh["diskVersion"]
        base["safeToReload"] = True
        base["repairCommands"] = []
        return {"status": "current", "code": "already-current", **base}

    update = [
        claude(),
        "plugin",
        "update",
        before["id"],
        "--scope",
        before["scope"],
    ]
    before_mutation = contextual(base, inspect_install, root, repo)
    current_marketplace = contextual(base, marketplace_row, before["marketplace"], repo)
    if not same_install(before, before_mutation) or before_mutation["diskVersion"] != before["diskVersion"]:
        raise UpdateProblem("install-changed-during-update", **base)
    for key in MARKETPLACE_KEYS:
        if second_marketplace.get(key) != current_marketplace.get(key):
            raise UpdateProblem("marketplace-changed-during-update", **base)
    if from_catalog:
        if contextual(base, catalog_release, current_marketplace["url"], entry_name) != release:
            raise UpdateProblem("marketplace-changed-during-update", **base)
    else:
        if contextual(base, attest_marketplace, current_marketplace, release, repo, inert) != attested_head:
            raise UpdateProblem("marketplace-changed-during-update", **base)
        if contextual(base, marketplace_target, current_marketplace, entry_name) != target:
            raise UpdateProblem("marketplace-changed-during-update", **base)
    # From a linked worktree, run the mutation in the repository the install is bound to.
    update_cwd = before["projectPath"] or repo
    update_code, _, _ = contextual(
        base, run_command, update, cwd=update_cwd, timeout=60, extra_env=keep_cache
    )
    try:
        after = inspect_install(root, repo)
    except UpdateProblem as exc:
        raise UpdateProblem(
            "post-update-inspection-failed",
            status="failed",
            **{
                **base,
                "retryCommand": None,
                "safeToReload": False,
                "repairRequired": False,
                "manualInspectionRequired": True,
            },
        ) from exc
    base["diskAfter"] = after["diskVersion"]
    base["reloadRequired"] = before["runningVersion"] != after["diskVersion"]
    if not same_install(before, after):
        raise UpdateProblem(
            "updated-wrong-install",
            status="failed",
            **{
                **base,
                "retryCommand": None,
                "safeToReload": False,
                "repairRequired": False,
                "manualInspectionRequired": True,
            },
        )
    if after["diskVersion"] != target:
        base["repairCommands"] = reinstall_commands(after)
        raise UpdateProblem(
            "update-verification-failed",
            status="failed",
            **{
                **base,
                "retryCommand": None,
                "safeToReload": False,
                "repairRequired": True,
            },
        )
    base["repairCommands"] = reinstall_commands(after)
    contextual(base, verify_installed_payload, after["installPath"], payload, inert)
    base["safeToReload"] = True
    base["repairCommands"] = []
    code_name = "updated-with-cli-warning" if update_code != 0 else "updated"
    return {"status": "updated", "code": code_name, **base}


def apply_update(root: str, repo: str, allow_source_move: bool = False) -> dict[str, Any]:
    initial = inspect_install(root, repo)
    with update_lock(initial):
        before = inspect_install(root, repo)
        if (
            initial["fingerprint"] != before["fingerprint"]
            or initial["diskVersion"] != before["diskVersion"]
        ):
            raise UpdateProblem("install-changed-during-update")
        moved = None
        if allow_source_move:
            # The person typed the update: with the staff switch on, a move to DevStride runs
            # first, then the update reads from whichever source is registered after it.
            moved = noticed_move(root, repo, "person")  # a held or failed move never stops the update
            if moved.get("result") == "moved":
                before = inspect_install(root, repo)
        try:
            result = apply_update_locked(root, repo, before)
        except UpdateProblem as exc:
            if moved is not None:
                exc.fields["sourceMove"] = moved
            raise
        return dict(result, sourceMove=moved) if moved is not None else result


# --- moving the registration to DevStride --------------------------------------------------------
# A move points this machine's one registration of the devstride catalog at DevStride's address
# through Claude Code's own `claude plugin marketplace add`, with the declaration it writes kept in
# one personal settings file. It never removes a catalog, never uninstalls, never edits a committed
# file and never touches the folder a session runs from.


def claude_version(cwd: str) -> Optional[str]:
    try:
        code, out, _ = run_command([claude(), "--version"], cwd=cwd, timeout=10)
    except UpdateProblem:
        return None
    match = re.search(rb"([0-9]+\.[0-9]+\.[0-9]+)", out)
    return match.group(1).decode() if code == 0 and match else None


# The first version that carries the move to DevStride. A copy older than it, installed for another
# repository on this machine, never learns the new source once the registration moves, so it holds
# the move until it is updated; a copy at or past it moves with the machine (fact F16).
BRIDGE_VERSION = "6.0.0"
GITHUB_ADD = "devstride/claude-plugin"   # what `claude plugin marketplace add` takes for the GitHub source


def retired_pin(pin_sources: Any) -> Optional[dict[str, str]]:
    """For a repository pinned below the oldest release DevStride's catalog holds: that pin, the
    checkout whose config holds it, and the notice that tells the person the version is ending and
    how to update. None for no pin, or pins the catalog holds."""
    for source in pin_sources if isinstance(pin_sources, list) else []:
        if not isinstance(source, dict) or not isinstance(source.get("path"), str):
            continue
        pin = source.get("pin")
        if sources().below_catalog(pin):
            folder = str(Path(source["path"]).parent.parent)
            return {"retiredPin": pin, "pinFolder": folder, "pinNotice": sources().retired_pin_notice(pin, folder)}
    return None


def older_installs(bridge: str) -> list[dict[str, str]]:
    """The installs on this machine older than `bridge`, read from Claude Code's
    installed_plugins.json: each one's checkout (or its scope for a machine-wide one), id and scope."""
    data = sources().read_json(os.path.join(sources().config_dir(), "plugins", "installed_plugins.json"))
    plugins = data.get("plugins") if isinstance(data, dict) else None
    if not isinstance(plugins, dict):
        return []
    found: dict[tuple[str, str, str], dict[str, str]] = {}
    for plugin_id in sources().PLUGIN_IDS:
        records = plugins.get(plugin_id)
        for record in records if isinstance(records, list) else []:
            if not isinstance(record, dict):
                continue
            version = record.get("version")
            try:
                older = isinstance(version, str) and semver(version) < semver(bridge)
            except UpdateProblem:
                older = True  # a record whose version cannot be read is not known to be the bridge
            where = record.get("projectPath")
            if (older and isinstance(where, str) and os.path.isabs(where) and not os.path.isdir(where)
                    and os.path.isdir(os.path.dirname(where))):
                # a record left behind by a folder since deleted holds nothing back; one whose
                # parent is missing too (a disk not mounted now) still does
                older = False
            if older:
                scope = record.get("scope") if record.get("scope") in SCOPES else "user"
                place = where if isinstance(where, str) and where else f"{scope} install"
                found[(place, plugin_id, scope)] = {"where": place, "id": plugin_id, "scope": scope}
    return [found[key] for key in sorted(found)]


def user_settings() -> Path:
    return Path(sources().config_dir(), "settings.json")


def user_declares() -> bool:
    """Whether the person's own Claude Code settings declare the devstride catalog. When they do,
    they decide where the plugin comes from, whatever a repository declares (fact F3)."""
    return previous_user_entry() is not _ABSENT


def previous_user_entry() -> Any:
    """The person's own devstride declaration as it stands, or _ABSENT. Read through a link (a
    dotfile manager's), so a linked file that declares the catalog is seen, and then refused."""
    return declared_entry(user_settings(), follow=True)


def declared_entry(path: Path, follow: bool = False) -> Any:
    """The devstride entry of extraKnownMarketplaces in `path` as it stands, or _ABSENT."""
    try:
        info = os.stat(path) if follow else os.lstat(path)  # never open a FIFO or a device
        if not stat.S_ISREG(info.st_mode) or info.st_size > MAX_OUTPUT:
            return _ABSENT
        with open(path, "rb") as handle:
            data = json.loads(handle.read(MAX_OUTPUT + 1))
    except (OSError, ValueError):
        return _ABSENT
    markets = data.get("extraKnownMarketplaces") if isinstance(data, dict) else None
    return markets.get("devstride", _ABSENT) if isinstance(markets, dict) else _ABSENT


def settings_file(info: dict[str, Any], repo: str) -> tuple[Path, bool]:
    """(the one file a move writes, whether it is the person's own settings). The person's own
    settings when they declare the catalog (they win) or the install is a user install; otherwise
    the personal settings.local.json of the checkout the session started in."""
    if user_declares() or info.get("scope") == "user":
        return user_settings(), True
    return Path(repo, ".claude", "settings.local.json"), False


def git_output(repo: str, args: list[str]) -> tuple[int, str]:
    try:
        done = subprocess.run(["git", "-C", repo, *args], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, timeout=5, check=False)
        return done.returncode, done.stdout.decode("utf-8", "replace").strip()
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""


def git_state(path: Path, repo: str) -> str:
    """`no-git` (not in a repository), `tracked`, `ignored` or `untracked` for `path`."""
    code, _ = git_output(repo, ["rev-parse", "--git-dir"])
    if code != 0:
        return "no-git"
    relative = os.path.relpath(path, repo)
    if git_output(repo, ["ls-files", "--error-unmatch", "--", relative])[0] == 0:
        return "tracked"
    return "ignored" if git_output(repo, ["check-ignore", "-q", "--", relative])[0] == 0 else "untracked"


def settings_problem(path: Path, repo: Optional[str]) -> Optional[str]:
    """Why `path` may not be written, in plain words, or None. It must be absent or a plain file
    this user owns that holds a JSON object, and inside a repository it must not be tracked by git
    (an untracked one is ignored first, through the clone's own exclude file)."""
    try:
        info = os.lstat(path)
    except FileNotFoundError:
        info = None
    except OSError:
        return "it cannot be read"
    if info is not None:
        if stat.S_ISLNK(info.st_mode):
            return "it is a link"
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != uid():
            return "it is not a plain file of yours"
        try:
            data = safe_json_file(path, "settings")
        except UpdateProblem:
            return "it is not valid JSON"
        markets = data.get("extraKnownMarketplaces") if isinstance(data, dict) else None
        if not isinstance(data, dict) or (markets is not None and not isinstance(markets, dict)):
            return "it is not valid JSON settings"
    if repo is not None and git_state(path, repo) == "tracked":
        return "it is tracked by git"
    return None


def ensure_excluded(path: Path, repo: str) -> None:
    """Make git ignore `path` through the clone's own info/exclude (shared by its linked worktrees
    and never committed), so the personal file a move writes never shows as a change to commit."""
    if git_state(path, repo) != "untracked":
        return
    code, where = git_output(repo, ["rev-parse", "--git-path", "info/exclude"])
    if code != 0 or not where:
        raise UpdateProblem("exclude-failed", status="failed")
    exclude = Path(where if os.path.isabs(where) else os.path.join(repo, where))
    pattern = "/" + os.path.relpath(path, repo).replace(os.sep, "/")
    try:
        exclude.parent.mkdir(parents=True, exist_ok=True)
        current = b""
        if os.path.lexists(exclude):
            info = os.lstat(exclude)
            if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_size > MAX_OUTPUT:
                raise UpdateProblem("exclude-failed", status="failed")
            current = exclude.read_bytes()
        if pattern.encode() not in current.splitlines():  # a rule a project file overrides is added once
            lead = b"" if not current or current.endswith(b"\n") else b"\n"
            with open(exclude, "ab") as handle:
                handle.write(lead + b"# Personal Claude Code settings (added by the devstride plugin)\n"
                             + pattern.encode() + b"\n")
    except OSError as exc:
        raise UpdateProblem("exclude-failed", status="failed") from exc
    if git_state(path, repo) != "ignored":
        raise UpdateProblem("exclude-failed", status="failed")


_ABSENT = object()   # no devstride entry in a settings file
_NEW = object()      # write_declaration's default: the declaration naming the catalog


def write_declaration(path: Path, catalog: str, entry: Any = _NEW) -> str:
    """Set extraKnownMarketplaces.devstride in `path` to the declaration naming `catalog` (or to
    `entry` when given: _ABSENT removes it, any other value is written as it is), read fresh and
    written atomically, keeping every other key. `written` or `unchanged`."""
    path.parent.mkdir(parents=True, exist_ok=True)
    current: dict[str, Any] = {}
    mode = 0o600
    if os.path.lexists(path):
        data = safe_json_file(path, "settings")
        if not isinstance(data, dict):
            raise UpdateProblem("settings-unsafe", path=str(path), why="it is not valid JSON settings")
        current = data
        mode = stat.S_IMODE(os.lstat(path).st_mode) or 0o600
    markets = current.get("extraKnownMarketplaces")
    if markets is None:
        markets = {}
    if not isinstance(markets, dict):
        raise UpdateProblem("settings-unsafe", path=str(path), why="it is not valid JSON settings")
    wanted = sources().declaration(catalog) if entry is _NEW else entry
    if markets.get("devstride", _ABSENT) == wanted:
        return "unchanged"
    if wanted is _ABSENT:
        markets = {key: value for key, value in markets.items() if key != "devstride"}
        updated = dict(current, extraKnownMarketplaces=markets)
    else:
        updated = dict(current, extraKnownMarketplaces=dict(markets, devstride=wanted))
    temporary = path.parent / f".{path.name}.{secrets.token_hex(8)}.tmp"
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0), 0o600)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(updated, handle, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        if hasattr(os, "chmod") and not IS_WINDOWS:
            os.chmod(temporary, mode)
        # The file must still be the one read: a writer that changed it meanwhile wins.
        if os.path.lexists(path) and safe_json_file(path, "settings") != current:
            raise UpdateProblem("settings-changed", status="failed", path=str(path))
        if not os.path.lexists(path) and current:
            raise UpdateProblem("settings-changed", status="failed", path=str(path))
        (portable().replace if IS_WINDOWS else os.replace)(temporary, path)
    finally:
        if os.path.lexists(temporary):
            os.unlink(temporary)
    return "written"


def registered_kind() -> Optional[str]:
    """`github`, `devstride` or `other` for the registration Claude Code records, or None."""
    try:
        entry = sources().registration()
        return sources().kind_of(entry.get("source")) if isinstance(entry, dict) else None
    except Exception:
        return None


def unresponsive(code: str) -> bool:
    return code in {"command-timeout", "update-deadline-exceeded", "command-start-failed"}


def move_channel(repo: str) -> str:
    """The channel a move registers: the one the checkout that owns this worktree asks for, else this
    checkout's, else the machine's, else `latest` (a worktree cannot choose the owner's channel)."""
    return sources().stated_channel([repository_key(repo), repo]) or "latest"


def judge_move(root: str, repo: str, by: str) -> dict[str, Any]:
    """Whether the registration may move to DevStride now, and if not the reason code. `by` says
    who asked (`session`, the session-start check, or `person`, a typed /devstride:update); both are
    judged alike, so the session-start check sees exactly what a person's yes would meet. Reads
    only: nothing is written."""
    catalog = sources().channel_catalog(move_channel(repo))
    result: dict[str, Any] = {
        "registration": None, "movable": False, "reason": None, "target": catalog, "by": by,
        "install": None, "claudeVersion": None, "settingsFile": None,
    }

    def refuse(reason: str, **detail: Any) -> dict[str, Any]:
        result.update(reason=reason, **detail)
        return result

    try:
        row = marketplace_row("devstride", repo)
    except UpdateProblem as exc:
        if exc.code == "marketplace-managed":
            result["registration"] = "managed"
            return refuse("managed-install", catalog=catalog)
        if exc.code == "command-missing":
            return refuse("claude-missing")
        if unresponsive(exc.code) or exc.code == "marketplace-list-failed":
            return refuse("claude-unresponsive", code=exc.code)
        result["registration"] = "other" if exc.code in {"marketplace-untrusted", "marketplace-pinned"} else "missing"
        return refuse("marketplace-other", code=exc.code, ref=exc.fields.get("ref"))
    result["registration"] = row["kind"]
    if row["kind"] == "devstride":
        return result  # already moved: nothing to do and nothing to say
    try:
        info = inspect_install(root, repo)
    except UpdateProblem as exc:
        if unresponsive(exc.code) or exc.code == "plugin-list-failed":
            return refuse("claude-unresponsive", code=exc.code)
        return refuse("install-unknown", code=exc.code)
    result["install"] = {key: info.get(key) for key in ("id", "scope", "projectPath", "repoBound", "pin")}
    if info["scope"] == "managed":
        return refuse("managed-install", catalog=catalog)
    if info.get("pin"):
        retired = retired_pin(info.get("pinSources"))
        if retired:  # no catalog of that release exists: the person is told to update instead
            return refuse("repository-pinned", pin=info["pin"], **retired)
        return refuse("repository-pinned", pin=info["pin"],
                      pinCatalog=sources().release_catalog(catalog, info["pin"].split("|")[0]))
    version = claude_version(repo)
    result["claudeVersion"] = version
    try:
        too_old = version is None or semver(version) < semver(MIN_ARCHIVE_CLAUDE)
    except UpdateProblem:
        too_old = True
    if too_old:
        return refuse("claude-code-too-old", minimum=MIN_ARCHIVE_CLAUDE)
    older = older_installs(BRIDGE_VERSION)
    if older:
        return refuse("older-install-elsewhere", where=[found["where"] for found in older[:5]], older=older[:5],
                      olderCount=len(older))
    path, personal = settings_file(info, repo)
    result["settingsFile"] = str(path)
    result["personalSettings"] = personal
    problem = settings_problem(path, None if personal else repo)
    if problem:
        return refuse("settings-unsafe", why=problem)
    if not personal:
        result["excludeNeeded"] = git_state(path, repo) == "untracked"
    result["movable"] = True
    return result


def move_source(root: str, repo: str, by: str, switch: Optional[str] = None) -> dict[str, Any]:
    """Move the registration to DevStride when the staff switch reads on and judge_move allows it.
    `switch` is the answer the caller already read (the session-start check keeps one); else it is
    read here. Results: moved (registered from DevStride now, with Claude Code's own updates for the
    catalog on), held (with the judge's reason), failed (with its reason; nothing is left half-done),
    switch-off, or already.

    The order keeps the plugin loading if the move is stopped at any point (fact F3): the devstride
    entry is first removed from the one settings file, so nothing names either source and the
    GitHub registration keeps loading; then `claude plugin marketplace add` from DevStride's address
    writes its own declaration and moves the registration at once (F7; `--scope local` for a
    checkout's personal file); then the person's other keys of that entry are merged back with
    `autoUpdate` on. A refused or failed add puts the old entry back."""
    _, switch_url = sources().move_target()
    catalog = sources().channel_catalog(move_channel(repo))
    if sources().classify(root) == "devstride":
        return {"result": "already", "registration": "devstride", "target": catalog, "reason": None}
    state = switch if switch in {"on", "off"} else sources().read_switch(switch_url)
    if state != "on":
        return {"result": "switch-off", "registration": None, "target": catalog, "reason": None}
    judged = judge_move(root, repo, by)
    if judged["registration"] == "devstride":
        return dict(judged, result="already")
    if not judged["movable"]:
        return dict(judged, result="held")
    path, personal, target = Path(judged["settingsFile"]), judged["personalSettings"], judged["target"]
    if judged.get("excludeNeeded"):
        try:
            ensure_excluded(path, repo)
        except UpdateProblem:
            return dict(judged, result="failed", reason="exclude-failed", wrote="unchanged")
    previous = declared_entry(path, follow=personal)
    written = "unchanged"
    if previous is not _ABSENT:
        written = write_declaration(path, target, entry=_ABSENT)

    def put_back(reason: str, **detail: Any) -> dict[str, Any]:
        wrote = written
        try:
            if write_declaration(path, target, entry=previous) == "written" or wrote == "written":
                wrote = "restored"
        except Exception:
            wrote = "restore-failed"
        return dict(judged, result="failed", reason=reason, wrote=wrote, **detail)

    add = [claude(), "plugin", "marketplace", "add", target] + ([] if personal else ["--scope", "local"])
    try:
        code, _, err = run_command(add, cwd=repo, timeout=30)
    except UpdateProblem as exc:
        code, err = 1, exc.code.encode()
    after = registered_kind()   # Claude Code's own record, read locally: no call that can time out
    if after == "github":
        if code != 0 and b"extraKnownMarketplaces" in err:
            # Settings this plugin never changes (an administrator's managed settings) name another
            # source, and Claude Code refuses a catalog that does not match them (F7).
            return put_back("managed-settings")
        return put_back("marketplace-add-failed" if code != 0 else "not-moved")
    if after != "devstride":
        # Registered from neither source, or unreadable: putting GitHub's entry back could contradict
        # whatever is registered, and an entry naming no registered source unloads the plugin (F3),
        # so the entry stays out and the next session start judges the machine again.
        return dict(judged, result="failed", reason="registration-unknown", wrote="removed" if written == "written" else written)
    # Registered from DevStride: merge back what the person had on the entry beside its source, and
    # turn on Claude Code's own background updates for this catalog (third-party catalogs default
    # to off, F14), so the machine keeps itself current from here on.
    entry = declared_entry(path, follow=personal)
    merged = dict(entry) if isinstance(entry, dict) and "source" in entry else sources().declaration(target)
    if isinstance(previous, dict):
        merged = {**{key: value for key, value in previous.items() if key != "source"}, **merged}
    merged["autoUpdate"] = True
    try:
        write_declaration(path, target, entry=merged)
        auto = True
    except Exception:
        auto = False  # moved all the same; the notice says what was not put back
    return dict(judged, result="moved", wrote="written", autoUpdate=auto)


# --- what the person is told about a move -------------------------------------------------------
# kind `told` is said once (a move that happened); `ask` at every session start until it is done
# (one yes, /devstride:update, finishes it); `fix` names what only the person or their
# administrator can change, repeated weekly by the session-start check.

def move_notice(moved: dict[str, Any]) -> Optional[dict[str, str]]:
    result, reason = moved.get("result"), moved.get("reason")
    target = moved.get("target") or "DevStride's catalog"
    path = moved.get("settingsFile") or "your Claude Code settings"
    local = "" if moved.get("personalSettings", True) else " --scope local"
    head = "devstride plugin: DevStride now serves this plugin"
    if result == "moved":
        kept = ("and Claude Code keeps it up to date by itself" if moved.get("autoUpdate")
                else "but turning on Claude Code's own updates for it, and putting back any other setting you had on "
                     "its entry in %s, failed (run /devstride:update for new versions)" % path)
        # Going back has to stop this check too, or the next session start moves the machine again.
        line = ("devstride plugin: this machine now gets the devstride plugin from DevStride instead of GitHub, %s; "
                "running sessions are unaffected. To go back to GitHub, set DEVSTRIDE_PLUGIN_UPDATE_CHECK=0 in your "
                "environment, remove the devstride entry under extraKnownMarketplaces in %s, then run: claude plugin "
                "marketplace add %s%s" % (kept, path, GITHUB_ADD, local))
        return {"kind": "told", "key": "moved:%s" % target, "line": line[:1000]}
    if result not in {"held", "failed"}:
        return None
    unlink = ("remove the devstride entry under extraKnownMarketplaces in the file it points to, then run: "
              "claude plugin marketplace add %s%s" % (target, local))
    fixes = {
        "it is a link": unlink,
        "it is tracked by git": "stop tracking it (git rm --cached .claude/settings.local.json), then start a new session",
        "it is not valid JSON": "correct the JSON in it, then start a new session",
        "it is not valid JSON settings": "correct the JSON in it, then start a new session",
    }
    older = [o for o in moved.get("older") or [] if isinstance(o, dict)]
    steps = "; ".join("in %s, run: claude plugin update %s --scope %s" % (o.get("where"), o.get("id"), o.get("scope"))
                      for o in older[:3])
    count = moved.get("olderCount") if type(moved.get("olderCount")) is int else len(older)
    if older and (len(steps) > 500 or count > 3):  # one line the person can act on: the rest via doctor
        steps = "in %s, run: claude plugin update %s --scope %s (and %d more: /devstride:doctor lists them)" % (
            older[0].get("where"), older[0].get("id"), older[0].get("scope"), count - 1)
    pinned = moved.get("code") == "marketplace-pinned"
    fix_lines = {
        "managed-install": head + ", but your administrator manages this install, so it is not moved here. Ask them to point the devstride catalog at %s." % target,
        "managed-settings": head + ", but your administrator's managed settings name another source for the devstride catalog, so Claude Code refuses the move. Ask them to change that entry's source to {\"source\": \"url\", \"url\": \"%s\"}." % target,
        "repository-pinned": head + ", but this repository pins version %s, so the install stays as it is. To take that version from DevStride, remove any devstride entry under extraKnownMarketplaces in your Claude Code settings, then run: claude plugin marketplace add %s (or remove plugin.pin from .claude/ds-config.json)." % (moved.get("pin"), moved.get("pinCatalog")),
        "claude-code-too-old": head + ", but installing from it needs Claude Code %s or newer (this machine runs %s). Run: claude update, then start a new session." % (moved.get("minimum"), moved.get("claudeVersion") or "an older one"),
        "claude-missing": head + ", but the claude command is not on this machine's PATH (an editor extension or the desktop app does not add it), so nothing can move it. Install Claude Code's command line or add it to the PATH, then start a new session.",
        "settings-unsafe": head + ", but %s cannot be changed safely: %s. To move it, %s." % (path, moved.get("why") or "it is not safe", fixes.get(moved.get("why"), "make it a plain JSON file of yours, then start a new session")),
        "older-install-elsewhere": head + ", but an older copy of the plugin (before %s) is installed elsewhere on this machine and would stop updating if this machine moved. Update it first: %s. This machine then moves at its next session start." % (BRIDGE_VERSION, steps or "update it there"),
        "marketplace-other": (head + ", but this machine's devstride catalog is pinned to %s, so it is left as it is. To take the plugin from DevStride instead, remove any devstride entry under extraKnownMarketplaces in your Claude Code settings, then run: claude plugin marketplace add %s" % (moved.get("ref") or "one version", target)) if pinned
            else (head + ", but this machine's devstride catalog comes from neither GitHub nor DevStride (%s), so it is left as it is. Run /devstride:doctor to see where it comes from." % (moved.get("code") or "unknown")),
        "install-unknown": head + ", but the install this session runs could not be identified (%s), so nothing was changed. Run /devstride:doctor to see which installs conflict and how to keep one." % (moved.get("code") or "unknown"),
        "exclude-failed": head + ", but git in this repository does not ignore .claude/settings.local.json (a project rule makes it visible), so the move will not write it. Add it to your own git ignore rules, or remove that rule, then start a new session.",
        "registration-unknown": "devstride plugin: moving this machine's plugin to DevStride could not confirm where Claude Code now gets it, and the devstride entry was taken out of %s. To finish, run: claude plugin marketplace add %s%s" % (path, target, local),
    }
    if result == "failed" and moved.get("wrote") == "restore-failed":
        line = ("devstride plugin: moving this machine's plugin to DevStride stopped half-way, and the devstride entry "
                "removed from %s could not be put back. Run: claude plugin marketplace add %s%s" % (path, target, local))
        return {"kind": "fix", "key": "restore-failed:%s" % path, "line": line}
    if reason == "repository-pinned" and moved.get("retiredPin") and moved.get("pinFolder"):
        # No catalog of that release exists. The prompt hook repeats this at every prompt
        # (hooks/session-runtime.py), so it is never cut short.
        line = sources().retired_pin_notice(moved["retiredPin"], moved["pinFolder"])
        return {"kind": "fix", "key": "retired-pin:%s:%s" % (moved["retiredPin"], moved["pinFolder"]), "line": line}
    if reason in fix_lines:
        detail = [moved.get(k) for k in ("pin", "claudeVersion", "settingsFile", "why", "where", "code")]
        return {"kind": "fix", "key": "%s:%s" % (reason, json.dumps(detail, sort_keys=True)), "line": fix_lines[reason][:1000]}
    why = {
        "claude-unresponsive": "Claude Code did not answer in time",
        "marketplace-add-failed": "Claude Code could not add DevStride's catalog",
        "not-moved": "Claude Code still lists GitHub as the source afterwards",
    }.get(reason, "it stopped (%s)" % (reason or "no reason given"))
    line = ("devstride plugin: this machine still gets the devstride plugin from GitHub, and moving it to DevStride "
            "did not finish at this session start: %s. Nothing was left half-done." % why)
    return {"kind": "ask", "key": "ask:%s" % reason, "line": line}


def noticed_move(root: str, repo: str, by: str, switch: Optional[str] = None) -> dict[str, Any]:
    """move_source with its notice, where any error becomes a failed move with a reason: a move
    always answers with something to say."""
    try:
        moved = move_source(root, repo, by, switch)
    except UpdateProblem as exc:
        moved = {"result": "failed", "reason": exc.code, "target": sources().move_target()[0]}
    except Exception:
        moved = {"result": "failed", "reason": "internal-error", "target": sources().move_target()[0]}
    return dict(moved, notice=move_notice(moved))


# --- every project install on this machine, between runs --------------------------------------
# A machine with several checkouts has one install per checkout, and only the one a session runs
# from updates itself. `apply-all` brings each to the version its repository and the machine's
# registration agree on, by running `apply` once per install, never while a workflow run is under
# way in that checkout's repository, and never moving the registration (a pin or another channel
# holds that install, with its notice).

RUN_FRESH_SECONDS = 24 * 3600  # a run nothing has touched for a day is not under way
APPLY_EACH_SECONDS = 150


def project_installs() -> list[dict[str, str]]:
    """Every project- or local-scope install of the plugin Claude Code records on this machine
    whose checkout still exists: id, scope, checkout and installed copy, one per checkout and id."""
    data = sources().read_json(os.path.join(sources().config_dir(), "plugins", "installed_plugins.json"))
    plugins = data.get("plugins") if isinstance(data, dict) else None
    found: dict[tuple[str, str, str], dict[str, str]] = {}
    for plugin_id in sources().PLUGIN_IDS:
        records = plugins.get(plugin_id) if isinstance(plugins, dict) else None
        for record in records if isinstance(records, list) else []:
            if not isinstance(record, dict) or record.get("scope") not in {"project", "local"}:
                continue
            project, copy = record.get("projectPath"), record.get("installPath")
            if not (isinstance(project, str) and os.path.isabs(project) and os.path.isdir(project)
                    and isinstance(copy, str) and os.path.isabs(copy)):
                continue
            found[(real(project), plugin_id, record["scope"])] = {
                "projectPath": real(project), "id": plugin_id, "scope": record["scope"], "installPath": copy}
    return [found[key] for key in sorted(found)]


def runs_under_way(repo: str, now: Optional[float] = None) -> int:
    """How many unfinished workflow runs in this repository's checkouts changed within the last
    day: the step runner's own state files (under XDG_CACHE_HOME, else ~/.cache), read only."""
    folder = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "devstride-plugin", "workflows")
    try:
        names = os.listdir(folder)
    except OSError:
        return 0
    now = time.time() if now is None else now
    key, count = repository_key(repo), 0
    for name in names:
        if not name.endswith(".json") or name.endswith(".outbox.json"):
            continue
        path = os.path.join(folder, name)
        try:
            if now - os.lstat(path).st_mtime > RUN_FRESH_SECONDS:
                continue
        except OSError:
            continue
        state = sources().read_json(path)
        if not isinstance(state, dict) or state.get("outcome"):
            continue
        context = state.get("context")
        cwd = context.get("cwd") if isinstance(context, dict) else None
        if isinstance(cwd, str) and os.path.isdir(cwd) and repository_key(real(cwd)) == key:
            count += 1
    return count


APPLY_ALL_FIELDS = ("status", "code", "diskBefore", "diskAfter", "targetVersion", "reloadRequired", "pin",
                    "pinNotice", "channel", "registeredChannel", "channelNotice", "retryCommand", "repairRequired",
                    "manualInspectionRequired")


def apply_all() -> dict[str, Any]:
    """`apply` for every project install on this machine, one after another; each install's own
    answer, or why it was left alone. Never moves the registration and never runs mid-run."""
    installs = []
    for install in project_installs():
        entry: dict[str, Any] = {key: install[key] for key in ("projectPath", "id", "scope")}
        running = runs_under_way(install["projectPath"])
        if running:
            entry.update(status="skipped", code="run-in-progress", runs=running)
        elif not os.path.isdir(install["installPath"]):
            entry.update(status="skipped", code="install-missing")
        else:
            command = [sys.executable, "-I", os.path.abspath(__file__), "apply", "--root", install["installPath"],
                       "--repo", install["projectPath"], "--total-timeout", "120"]
            try:
                done = subprocess.run(command, cwd=install["projectPath"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                      stderr=subprocess.DEVNULL, timeout=APPLY_EACH_SECONDS, check=False)
                answer = json.loads(done.stdout.decode().strip().splitlines()[-1])
            except (OSError, subprocess.TimeoutExpired, ValueError, IndexError, UnicodeDecodeError):
                answer = {"status": "failed", "code": "apply-unanswered"}
            if not isinstance(answer, dict):
                answer = {"status": "failed", "code": "apply-unanswered"}
            entry.update({key: answer[key] for key in APPLY_ALL_FIELDS if key in answer})
        installs.append(entry)
    counts: dict[str, int] = {}
    for entry in installs:
        counts[entry["status"]] = counts.get(entry["status"], 0) + 1
    return {"status": "ok", "code": "apply-all", "installs": installs, "counts": counts}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="action", required=True)
    for action in ("inspect", "apply", "source", "move-source"):
        command = subparsers.add_parser(action)
        command.add_argument("--root", default=os.environ.get("CLAUDE_PLUGIN_ROOT") or own_root())
        command.add_argument("--repo")
        command.add_argument("--total-timeout", type=float)
        if action == "apply":
            command.add_argument("--allow-source-move", action="store_true")
        if action in ("source", "move-source"):
            command.add_argument("--by", choices=("session", "person"), default="person")
        if action == "move-source":
            command.add_argument("--switch", choices=("on", "off"))
    subparsers.add_parser("apply-all")
    latest = subparsers.add_parser("latest")
    latest.add_argument("--json", action="store_true")
    latest.add_argument("--switch", choices=("on", "off"))
    args = parser.parse_args()
    if args.action == "apply-all":
        try:
            result = apply_all()
        except Exception:
            emit({"status": "failed", "code": "internal-error"}, 4)
        emit(result, 0)
    if args.action == "latest":
        # The newest release where this machine's registration points: the catalog for a
        # DevStride registration, the public tags otherwise (a local read decides which). While a
        # GitHub registration waits to move (DevStride's switch on), DevStride's catalog answers, so
        # a machine on GitHub's last version still hears of newer ones; its tags if that fails.
        try:
            entry = sources().registration()
            source = entry.get("source") if isinstance(entry, dict) else None
            kind = sources().kind_of(source)
        except Exception:
            kind, source = "other", None  # a registration that cannot be read keeps today's source
        catalog_url = source["url"] if kind == "devstride" else None
        if kind == "github":
            target, switch_url = sources().move_target()
            if (args.switch or sources().read_switch(switch_url)) == "on":
                catalog_url = target
        release = None
        try:
            if catalog_url:
                release = dict(catalog_release(catalog_url), source=catalog_url)
        except UpdateProblem:
            if kind == "devstride":
                raise SystemExit(1)
        try:
            if release is None:
                release = dict(newest_release(os.getcwd()), source=GITHUB_URL)
        except UpdateProblem:
            raise SystemExit(1)
        print(json.dumps(release, separators=(",", ":"), sort_keys=True) if args.json else release["version"])
        raise SystemExit(0)
    if not args.root:
        emit({"status": "blocked", "code": "plugin-root-missing"}, 3)
    if args.total_timeout is not None:
        if not 1 <= args.total_timeout <= 600:
            emit({"status": "blocked", "code": "invalid-total-timeout"}, 3)
        global TOTAL_DEADLINE
        TOTAL_DEADLINE = time.monotonic() + args.total_timeout
    root = real(args.root)
    repo = repository_root(args.repo)
    try:
        if args.action == "inspect":
            result = inspect_install(root, repo)
        elif args.action == "source":
            result = dict(judge_move(root, repo, args.by), status="ok", code="source")
        elif args.action == "move-source":
            moved = noticed_move(root, repo, args.by, args.switch)
            result = dict(moved, status="ok", code="source-" + moved["result"])
        else:
            result = apply_update(root, repo, allow_source_move=args.allow_source_move)
    except UpdateProblem as exc:
        emit({"status": exc.status, "code": exc.code, **exc.fields}, 4 if exc.status == "failed" else 3)
    except Exception:
        emit({"status": "failed", "code": "internal-error"}, 4)
    emit(result, 0)


if __name__ == "__main__":
    main()
