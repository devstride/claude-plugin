"""skills/machine/scripts/run_places.py — where this machine may run a workflow with nobody at the
terminal: python3 and the standard library only.

The list lives in run-places.json in the plugin's own folder (reporter_credential.folder()), written
owner-only:

  {"version": 1, "repositories": {"github.com/owner/name": {"directories": ["/path/one", ...]}}}

A directory is a checkout its owner set aside for runs started from DevStride, never one they work in.
It is added under the repository it is a checkout of (the remote named origin, else the only remote,
normalized to host/owner/name in lower case). Only the repository names ever leave the machine (the
supervisor sends them); the directories stay here.

Two changes, each started by the plugin's own hook from a line a person typed in a session they are at
(never an agent's tool call, never a session with nobody at it):

  allow <directory>   add it; refused for a path that does not exist, is not the top of a git work tree,
                      is not the user's own, has no remote it can name, or is already listed, and past 16
                      directories for one repository or 50 repositories
  remove <directory>  take it off the list; refused while a run of this machine is going there

and one read, which the skill runs:

  list                each repository, its directories, and what each is doing (free, running an item,
                      or held by an unfinished run of an item)

unattended-api-key, beside the list, is optional: one line, an Anthropic API key the owner put there by
hand. It is read only when it is the user's own and closed to others (devstride_connection.owned_file),
handed to a run's environment and nothing else, and never printed.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, os.path.join(PLUGIN_ROOT, "skills/build-item/scripts"))
import devstride_connection as connection  # noqa: E402
import portable  # noqa: E402
import reporter_credential as store  # noqa: E402
import workflow_report  # noqa: E402

PLACES_NAME = "run-places.json"
KEY_NAME = "unattended-api-key"
MAX_DIRECTORIES = 16
MAX_REPOSITORIES = 50
KEY_LIMIT = 4096


def places_path(environ=None):
    return os.path.join(store.folder(environ), PLACES_NAME)


def key_path(environ=None):
    return os.path.join(store.folder(environ), KEY_NAME)


def read(environ=None):
    """{repository: [directory, ...]}, empty when there is no list. Raises connection.UnsafeFile for a
    list that cannot be read safely."""
    values = store.load(places_path(environ), "run places")
    found = {}
    if not isinstance(values, dict) or not isinstance(values.get("repositories"), dict):
        return found
    for name, entry in values["repositories"].items():
        directories = entry.get("directories") if isinstance(entry, dict) else None
        if isinstance(name, str) and isinstance(directories, list):
            found[name] = [path for path in directories if isinstance(path, str) and path]
    return {name: paths for name, paths in found.items() if paths}


def write(places, environ=None):
    target = places_path(environ)
    os.makedirs(os.path.dirname(target), mode=0o700, exist_ok=True)
    store.write_private(target, {"version": 1, "repositories": {
        name: {"directories": list(paths)} for name, paths in sorted(places.items()) if paths}})


def repositories(environ=None):
    """The repository names this machine may run, sorted: what the supervisor sends DevStride."""
    try:
        return sorted(read(environ))
    except connection.UnsafeFile:
        return []


def repository_of(directory):
    """(the top of the git work tree `directory` is in, its repository name or None)."""
    try:
        out = subprocess.run(["git", "-C", directory, "rev-parse", "--show-toplevel"], capture_output=True,
                             text=True, encoding="utf-8", errors="replace", timeout=5)
        top = out.stdout.strip() if out.returncode == 0 else None
    except (OSError, subprocess.TimeoutExpired):
        top = None
    return top, (workflow_report.read_repository(directory) if top else None)


def allow(directory, environ=None):
    """Add `directory`; the one line for the person."""
    path = os.path.realpath(os.path.expanduser(directory or ""))
    if not directory or not os.path.isdir(path):
        return "DevStride: %s is not a directory on this machine." % (directory or "that")
    top, name = repository_of(path)
    if not top or os.path.realpath(top) != path:
        return "DevStride: %s is not the top of a git checkout." % path
    if os.stat(path).st_uid != portable.uid():
        return "DevStride: %s is not yours." % path
    if not name:
        return "DevStride: %s has no remote this plugin can name (origin, or its only remote)." % path
    places = read(environ)
    if any(path in paths for paths in places.values()):
        return "DevStride: %s is already set aside for runs." % path
    if name not in places and len(places) >= MAX_REPOSITORIES:
        return "DevStride: this machine already runs %d repositories, the most it may." % MAX_REPOSITORIES
    if len(places.get(name, [])) >= MAX_DIRECTORIES:
        return "DevStride: %s already has %d directories set aside, the most it may." % (name, MAX_DIRECTORIES)
    places.setdefault(name, []).append(path)
    write(places, environ)
    return ("DevStride: %s is set aside for runs of %s started from DevStride. Work somewhere else: a run may "
            "change anything in it." % (path, name))


def remove(directory, busy, environ=None, forget=None):
    """Take `directory` off the list unless `busy(path)` says a run is going there, and forget the runs
    that ended unfinished there (`forget(path)`, their items), so they no longer hold it; the one line."""
    path = os.path.realpath(os.path.expanduser(directory or ""))
    places = read(environ)
    owner = next((name for name, paths in places.items() if path in paths), None)
    if owner is None:
        return "DevStride: %s is not set aside for runs." % (directory or "that")
    if busy(path):
        return "DevStride: a run is going in %s; stop it first." % path
    places[owner] = [one for one in places[owner] if one != path]
    write(places, environ)
    items = [item for item in (forget(path) if forget else []) if isinstance(item, str)]
    if items:
        return ("DevStride: %s is no longer set aside for runs, and the unfinished run of %s there is forgotten: "
                "starting it again begins a new session." % (path, ", ".join(sorted(set(items)))))
    return "DevStride: %s is no longer set aside for runs." % path


def api_key(environ=None):
    """The owner's Anthropic API key from unattended-api-key, or None. Raises connection.UnsafeFile for
    a file that is not the user's own or that others can read. Never logged, never printed."""
    data = connection.owned_file("unattended API key", key_path(environ), limit=KEY_LIMIT)
    if data is None:
        return None
    lines = [line.strip() for line in data.decode("utf-8", "replace").splitlines() if line.strip()]
    return lines[0] if lines else None


def key_state(environ=None):
    """What `status` says about the key file: present, absent, or why it is refused. Never the key."""
    try:
        return "present" if api_key(environ) else "absent"
    except connection.UnsafeFile as error:
        return "refused (%s)" % error.reason


def list_lines(doing, environ=None):
    """One line per repository and per directory; `doing(path)` says what a directory is doing."""
    try:
        places = read(environ)
    except connection.UnsafeFile as error:
        return ["The run places cannot be read safely (%s)." % error.reason]
    if not places:
        return ["No directory is set aside for runs. Add one with /devstride:machine runs allow <directory>."]
    lines = []
    for name, paths in sorted(places.items()):
        lines.append(name)
        lines.extend("  %s: %s" % (path, doing(path)) for path in paths)
    lines.append("Unattended API key: %s" % key_state(environ))
    return lines


def check_lines(environ=None):
    """What doctor prints about the run places: each listed directory still a git checkout's top, and
    the API key file's state (never the key). No network."""
    try:
        places = read(environ)
    except connection.UnsafeFile as error:
        return ["RUN PLACES: cannot be read safely (%s)" % error.reason]
    lines = [] if places else ["RUN PLACES: none"]
    for paths in places.values():
        for path in paths:
            if not os.path.isdir(path):
                lines.append("RUN PLACE: %s: missing" % path)
                continue
            top, _ = repository_of(path)
            ok = top and os.path.realpath(top) == os.path.realpath(path)
            lines.append("RUN PLACE: %s: %s" % (path, "ok" if ok else "not the top of a git checkout"))
    lines.append("UNATTENDED API KEY: %s" % key_state(environ))
    return lines


def main(argv):
    if argv == ["list"]:
        sys.path.insert(0, HERE)
        import runs
        print("\n".join(list_lines(runs.doing_in, os.environ)))
        return 0
    if argv == ["repositories"]:
        print(json.dumps(repositories(os.environ)))
        return 0
    print("usage: run_places.py list | repositories  (runs allow and remove are typed: /devstride:machine runs allow <directory>)",
          file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
