#!/bin/bash
# Tests for skills/review/scripts/lessons-merge.py, the lessons store's merge resolver: through its
# git-free `merge` command, both sides' new lessons kept, a colliding number re-minted from Next-ID,
# one class found on both sides merged into one entry (recurrences summed, earliest first-seen,
# latest last-seen, the merged-in side's number), an eviction kept, a store taken over its cap or a lesson
# reworded differently on both sides left for a person (exit 2), and an unreadable side refused
# (exit 1); then `resolve` in a real repository, where a refresh merge stopped on the store alone is
# resolved, staged and committed, and a path with no conflict is refused. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/review/scripts/lessons-merge.py"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
OUT="$(python3 - "$HELPER" "$WORK" <<'PY'
import os, subprocess, sys
helper, work = sys.argv[1], sys.argv[2]

def lesson(number, heading, count, pattern=None, first="2026-11-01", last="2026-11-29"):
    return ["", "## L-%03d · %s" % (number, heading), "",
            "class: general · recurrences: %d · first-seen: %s · last-seen: %s" % (count, first, last), "",
            "- **Pattern:** %s." % (pattern or heading)]

def store(next_id, *lessons):
    lines = ["# Lessons — distilled review findings", "", "Next-ID: %d" % next_id]
    for item in lessons:
        lines += item if isinstance(item, list) else lesson(*item)
    return "\n".join(lines) + "\n"

def write(name, text):
    path = os.path.join(work, name)
    open(path, "w", encoding="utf-8", newline="").write(text)
    return path

def merge(ours, theirs, base=None):
    args = [write("ours.md", ours), write("theirs.md", theirs)] + ([write("base.md", base)] if base is not None else [])
    return subprocess.run([sys.executable, "-B", helper, "merge"] + args, capture_output=True, text=True)

def say(good, label, extra=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> " + extra))

def resolved(p, expect, label):
    good = p.returncode == 0 and p.stdout == expect and p.stderr.startswith("LESSONS MERGE: RESOLVED ") and p.stderr.count("\n") == 1
    say(good, label, "rc=%d\n%s\n---\n%s" % (p.returncode, p.stdout, p.stderr))

def refused(p, code, word, label):
    good = p.returncode == code and p.stdout == "" and p.stderr.startswith("LESSONS MERGE: %s " % word) and "Traceback" not in p.stderr
    say(good, label, "rc=%d %r %r" % (p.returncode, p.stdout, p.stderr))

base = store(2, (1, "Unanchored match", 1))
resolved(merge(store(3, (1, "Unanchored match", 1), (2, "Mine only", 1)),
               store(2, (1, "Unanchored match", 1)), base),
         store(3, (1, "Unanchored match", 1), (2, "Mine only", 1)),
         "a lesson only this branch added is kept under its own free number")
resolved(merge(store(3, (1, "Unanchored match", 1), (2, "Mine only", 1)),
               store(3, (1, "Unanchored match", 1), (2, "Theirs only", 1)), base),
         store(4, (1, "Unanchored match", 1), (2, "Theirs only", 1), (3, "Mine only", 1)),
         "both sides' new lessons kept; this branch's colliding L-002 re-minted as L-003 from Next-ID")
resolved(merge(store(3, (1, "Unanchored match", 5), (2, "Mine only", 1)),
               store(3, (1, "Unanchored match", 3), (2, "Theirs only", 1))),
         store(4, (1, "Unanchored match", 8), (2, "Theirs only", 1), (3, "Mine only", 1)),
         "no ancestor (both added the store): one class found on both sides is summed")
resolved(merge(store(2, (1, "Unchecked input", 2, "Missing validation", "2026-10-15", "2026-11-02")),
               store(3, (1, "Off by one", 1), (2, "Missing validation", 1, None, "2026-11-05", "2026-12-01")), store(1)),
         store(3, (1, "Off by one", 1), (2, "Missing validation", 3, None, "2026-10-15", "2026-12-01")),
         "a same-Pattern collision is one entry: recurrences summed, earliest first-seen, latest last-seen")
resolved(merge(store(4, (2, "Edited there", 1), (3, "Bumped both", 6)),
               store(4, (1, "Evicted here", 2), (2, "Edited there, reworded", 1, "Edited there"), (3, "Bumped both", 7)),
               store(4, (1, "Evicted here", 2), (2, "Edited there", 1), (3, "Bumped both", 5))),
         store(4, (2, "Edited there, reworded", 1, "Edited there"), (3, "Bumped both", 8)),
         "three-way: an eviction holds, a one-sided reword wins, both sides' new recurrences add up")
crlf = lambda text: text.replace("\n", "\r\n")
resolved(merge(crlf(store(3, (1, "Unanchored match", 1), (2, "Mine only", 1))),
               crlf(store(3, (1, "Unanchored match", 1), (2, "Theirs only", 1))), crlf(base)),
         store(4, (1, "Unanchored match", 1), (2, "Theirs only", 1), (3, "Mine only", 1)),
         "stores saved with Windows line endings merge like any other")
resolved(merge(store(2, (1, "A", 3)), store(2), store(2, (1, "A", 2))),
         store(3, (2, "A", 3)),
         "evicted over there but recorded again here: kept, under a fresh number")

twenty = [(n, "Shared%d" % n, 1) for n in range(1, 21)]
refused(merge(store(41, *(twenty + [(20 + n, "Mine%d" % n, 1) for n in range(1, 21)])),
              store(41, *(twenty + [(20 + n, "Theirs%d" % n, 1) for n in range(1, 21)])),
              store(21, *twenty)),
        2, "PERSON", "a merge past the 40-lesson cap is a person's eviction call (exit 2)")
long = "x" * 4500  # heading and Pattern: each side about 9 KB, the merge about 18 KB
refused(merge(store(3, (1, "A", 1), (2, "Mine " + long, 1)), store(3, (1, "A", 1), (2, "Theirs " + long, 1)), store(2, (1, "A", 1))),
        2, "PERSON", "a merge past the 16 KB cap is a person's call (exit 2)")
refused(merge(store(2, (1, "A ours", 1, "A")), store(2, (1, "A theirs", 1, "A")), store(2, (1, "A", 1))),
        2, "PERSON", "one lesson reworded differently on both sides is a person's call (exit 2)")
refused(merge("not a store\n", store(1)), 1, "ERROR", "a side with no Next-ID line is refused (exit 1)")
refused(merge(store(2, (1, "A", 1)), "# Lessons\n\nNext-ID: 2\n\n## L-001 · A\n"), 1, "ERROR",
        "an entry with no recurrences count is refused (exit 1)")
refused(merge(store(3, (1, "A", 1), (1, "B", 1)), store(1)), 1, "ERROR", "a store holding one number twice is refused (exit 1)")
p = subprocess.run([sys.executable, "-B", helper, "merge", os.path.join(work, "absent.md"), os.path.join(work, "absent.md")],
                   capture_output=True, text=True)
refused(p, 1, "ERROR", "a missing file is refused (exit 1)")
p = subprocess.run([sys.executable, "-B", helper], capture_output=True, text=True)
say(p.returncode == 1 and p.stderr.startswith("usage: ") and "Traceback" not in p.stderr, "no command prints the usage (exit 1)", repr(p.stderr))

# A real repository: the base gained a lesson while the story recorded its own under the same number.
repo = os.path.join(work, "repo"); os.makedirs(os.path.join(repo, "notes"))
def g(*args, check=True):
    return subprocess.run(["git", "-C", repo] + list(args), check=check, capture_output=True, text=True)
g("init", "-q", "-b", "main"); g("config", "user.email", "t@example.com"); g("config", "user.name", "t")
g("config", "commit.gpgsign", "false"); g("config", "core.hooksPath", "/dev/null")
path = os.path.join(repo, "notes", "lessons.md")
def commit(text, message, code=None):
    open(path, "w", encoding="utf-8", newline="").write(text)
    if code is not None:
        open(os.path.join(repo, "code.txt"), "w").write(code)
    g("add", "-A"); g("commit", "-qm", message)
commit(base, "store", "start\n")
g("checkout", "-q", "-b", "story")
commit(store(3, (1, "Unanchored match", 2), (2, "Mine only", 1)), "story", "story\n")
g("checkout", "-q", "main")
commit(store(3, (1, "Unanchored match", 1), (2, "Theirs only", 1)), "base moved")
g("checkout", "-q", "story")
merged = g("merge", "-q", "--no-edit", "main", check=False)
conflicted = g("diff", "--name-only", "--diff-filter=U").stdout.split()
say(merged.returncode != 0 and conflicted == ["notes/lessons.md"], "git: the refresh merge stops on the store alone", merged.stdout + merged.stderr)
p = subprocess.run([sys.executable, "-B", helper, "resolve", "notes/lessons.md"], cwd=os.path.join(repo, "notes"), capture_output=True, text=True)
expect = store(4, (1, "Unanchored match", 2), (2, "Theirs only", 1), (3, "Mine only", 1))
say(p.returncode == 0 and p.stdout == "LESSONS MERGE: RESOLVED notes/lessons.md: 3 lessons, Next-ID 4\n" and p.stderr == ""
    and open(path, encoding="utf-8", newline="").read() == expect,
    "git: resolve writes the merged store from git's three stages, the path read from the top of the work tree",
    "rc=%d %r %r" % (p.returncode, p.stdout, p.stderr))
g("add", "--", "notes/lessons.md"); done = g("commit", "-q", "--no-edit", check=False)
parents = g("rev-list", "--parents", "-n", "1", "HEAD").stdout.split()
say(done.returncode == 0 and len(parents) == 3 and g("status", "--porcelain").stdout == "",
    "git: staged and committed, the merge is finished with both parents and a clean tree", done.stderr)
p = subprocess.run([sys.executable, "-B", helper, "resolve", "notes/lessons.md"], cwd=repo, capture_output=True, text=True)
say(p.returncode == 1 and p.stdout.startswith("LESSONS MERGE: ERROR ") and open(path, encoding="utf-8", newline="").read() == expect,
    "git: a path with no conflict is refused and left as it is (exit 1)", "rc=%d %r %r" % (p.returncode, p.stdout, p.stderr))
PY
[ $? -eq 0 ] || echo "FAIL the case script stopped early"
)"
echo "$OUT" | sed 's/^/  /'
FAIL=0; echo "$OUT" | grep -q '^FAIL' && FAIL=1
[ "$(echo "$OUT" | grep -c '^ok')" -ge 18 ] || { echo "  FAIL too few cases ran"; FAIL=1; }
exit $FAIL
