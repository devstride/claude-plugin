#!/usr/bin/env python3
"""Resolve a merge conflict in the review's lessons store by the store's own rule.

Two branches that each recorded a lesson conflict in the store even when their code never meets.
`merge-story` runs this when a refresh merge of the working base into a story conflicts in the
store alone (`skills/merge-story/references/merge-paths.md`, "Base moved"). The rule is the format
document's (`skills/review/references/lessons-format.md`: "File format", the MERGE RESOLVER's rule,
and "Size cap and eviction"), applied three-way against the common ancestor. Deterministic: no
network, no clock; `resolve` reads git's index and writes one file, nothing else.

  resolve <path>                   in a merge stopped on a conflict in <path> (relative to the top
                                   of the work tree, as `git diff --name-only` prints it): reads
                                   git's three stages of it (:1: the ancestor, absent when both
                                   sides added the file; :2: this branch; :3: the branch merged
                                   in), writes the merged store over <path> and prints one verdict
                                   line. It never stages or commits: the caller does.
  merge <ours> <theirs> [<base>]   git-free, three files (no <base>: both sides added the store):
                                   prints the merged store on stdout and the verdict on stderr.

Verdict, one line, and exit status:
  LESSONS MERGE: RESOLVED <path>: <n> lessons, Next-ID <k>       (`stdout` for `merge`)  exit 0
  LESSONS MERGE: PERSON <reason>   a curation call the rule leaves to a person; nothing written   exit 2
  LESSONS MERGE: ERROR <reason>    a side is not a lessons store, or git could not be read        exit 1

The rule:
  - a lesson is known by its Pattern bullet (white space collapsed), the format's sameness test,
    so one an earlier merge renumbered is still found; by its number only when it has no Pattern;
  - a lesson one side evicted stays evicted (its number retired), unless the other side recorded it
    since (its `class:` line moved: recurrences or dates; a reword alone is curation): then it is
    kept, under a fresh number when the side it lands on retired the old one;
  - a lesson only one side changed takes that side;
  - a lesson both sides changed adds both sides' new recurrences, takes the earlier first-seen and
    the later last-seen; both also reworded it, differently -> PERSON;
  - a lesson this branch added whose Pattern matches a lesson of the branch merged in, under any
    number, is the same class: one entry, under that lesson's number, recurrences summed, earliest
    first-seen, latest last-seen; otherwise, under a number the branch merged in holds or has
    handed out since the ancestor (or the ancestor used), it is re-minted from Next-ID, which is
    the largest of every side's counter and every number seen plus one, and grows per re-mint;
  - the header takes an edit made on one side only; edits on both, differently -> PERSON;
  - a result over a cap (40 lessons, 16 KB) that both sides were within -> PERSON (an eviction is
    curation); a side already over one is the review's to trim at its next write.
"""
import os
import re
import subprocess
import sys

MAX_LESSONS = 40
MAX_BYTES = 16 * 1024
ENTRY = re.compile(r"## L-([0-9]{3,}) · ([^\r\n  ]+)")
NEXT_ID = re.compile(r"^Next-ID: ([0-9]+)$", re.M)
RECURRENCES = re.compile(r"(?:^|· )recurrences: ([0-9]+)(?: ·|$)", re.M)
PATTERN = re.compile(r"^- \*\*Pattern:\*\*(.*?)(?=^- \*\*|\Z)", re.M | re.S)
CLASS_LINE = re.compile(r"^class: .*$", re.M)
NUMBER = re.compile(r"\A## L-[0-9]{3,}")


class Lesson:
    def __init__(self, number, recurrences, pattern, text):
        self.id = number
        self.recurrences = recurrences
        self.pattern = pattern
        self.text = text


class Store:
    def __init__(self, header, next_id, lessons, empty=False):
        self.header = header
        self.next_id = next_id
        self.lessons = lessons
        self.empty = empty


class Unreadable(Exception):
    pass


class ForPerson(Exception):
    pass


def parse(text, side):
    lines = text.replace("\r\n", "\n").split("\n")
    first = next((i for i, line in enumerate(lines) if line.startswith("## ")), -1)
    header = re.sub(r"\n+\Z", "", "\n".join(lines if first == -1 else lines[:first]))
    found = NEXT_ID.search(header)
    if not found:
        raise Unreadable("%s has no Next-ID line before its first lesson" % side)
    lessons = []
    if first != -1:
        start = first
        for i in range(first + 1, len(lines) + 1):
            if i < len(lines) and not lines[i].startswith("## "):
                continue
            entry = re.sub(r"\n+\Z", "", "\n".join(lines[start:i]))
            match = ENTRY.fullmatch(lines[start])
            count = RECURRENCES.search(entry)
            if not match or not count:
                raise Unreadable("%s: an entry is not `## L-NNN · <heading>` with a recurrences count: %s"
                                 % (side, lines[start][:80]))
            pattern = PATTERN.search(entry)
            pattern = re.sub(r"\s+", " ", pattern.group(1)).strip() if pattern else ""
            lessons.append(Lesson(int(match.group(1)), int(count.group(1)), pattern, entry))
            start = i
    numbers = [lesson.id for lesson in lessons]
    if len(set(numbers)) != len(numbers):
        raise Unreadable("%s holds one lesson number twice" % side)
    return Store(header, int(found.group(1)), lessons)


def label(number):
    return "L-%03d" % number


def renumber(lesson, number):
    return Lesson(number, lesson.recurrences, lesson.pattern, NUMBER.sub("## " + label(number), lesson.text, count=1))


def body(lesson):
    """The entry without its number, which a merge may change."""
    return NUMBER.sub("## L", lesson.text, count=1)


def wording(lesson):
    """The entry without its number or its class line, which every recurrence rewrites."""
    return CLASS_LINE.sub("", body(lesson), count=1)


def recorded(lesson, before):
    """Recorded since `before`: its class line (recurrences and dates) moved."""
    def line(item):
        found = CLASS_LINE.search(item.text)
        return found.group(0) if found else ""
    return line(lesson) != line(before)


def same_class(a, b):
    return a.pattern == b.pattern if (a.pattern or b.pattern) else a.id == b.id


def find(lessons, lesson):
    """`lesson`'s class in `lessons`: at its own number first, else under any number, else None."""
    for item in lessons:
        if item.id == lesson.id and same_class(item, lesson):
            return item
    return next((item for item in lessons if same_class(item, lesson)), None)


def field(lesson, name):
    found = re.search(r"(?:^|· )%s: (\S+)" % name, lesson.text, re.M)
    return found.group(1) if found else None


def with_counts(lesson, recurrences, first_seen, last_seen):
    """`lesson` with its class line's counts and dates set; a field it lacks stays absent."""
    text = re.sub(r"((?:^|· )recurrences: )[0-9]+", lambda m: m.group(1) + str(recurrences), lesson.text, count=1, flags=re.M)
    if first_seen:
        text = re.sub(r"((?:^|· )first-seen: )\S+", lambda m: m.group(1) + first_seen, text, count=1, flags=re.M)
    if last_seen:
        text = re.sub(r"((?:^|· )last-seen: )\S+", lambda m: m.group(1) + last_seen, text, count=1, flags=re.M)
    return Lesson(lesson.id, recurrences, lesson.pattern, text)


def earlier(a, b):
    return min(a, b) if a and b else (a or b)


def later(a, b):
    return max(a, b) if a and b else (a or b)


def merge(ours, theirs, base):
    """The merged store's text. `ours` is this branch, `theirs` the branch merged in, `base` their
    common ancestor (None when both sides added the file). Raises Unreadable or ForPerson."""
    mine = parse(ours, "this branch's store")
    target = parse(theirs, "the merged-in store")
    ancestor = Store("", 1, [], empty=True) if base is None or not base.strip() else parse(base, "the ancestor's store")
    every = mine.lessons + target.lessons + ancestor.lessons
    state = {"next": max([mine.next_id, target.next_id, ancestor.next_id] + [lesson.id + 1 for lesson in every])}
    theirs_by_id = {lesson.id: lesson for lesson in target.lessons}
    # A number is free only above every number the merged-in side's history handed out and outside
    # the ancestor's own list: anything else is held, or was given to another lesson and retired.
    handed_out = max([target.next_id, ancestor.next_id] + [lesson.id + 1 for lesson in target.lessons])

    def taken(number):
        return number in theirs_by_id or number < handed_out or any(lesson.id == number for lesson in ancestor.lessons)

    def mint(lesson):
        fresh = renumber(lesson, state["next"])
        state["next"] += 1
        return fresh

    merged = {}
    # Evicted on this branch: a class the ancestor held and this branch dropped stays evicted,
    # unless the merged-in side recorded it since.
    for lesson in target.lessons:
        before = find(ancestor.lessons, lesson)
        if not (before and not find(mine.lessons, before) and not recorded(lesson, before)):
            merged[lesson.id] = lesson
    for lesson in mine.lessons:
        before = find(ancestor.lessons, lesson)
        if before:
            there = find(target.lessons, before)
            if body(lesson) == body(before):
                continue  # unchanged here: the other side's copy stands, or its eviction does
            if not there:
                # Evicted over there: a reword here does not bring it back, a recording does.
                if recorded(lesson, before):
                    kept = mint(lesson) if taken(lesson.id) else lesson
                    merged[kept.id] = kept
                continue
            if body(there) == body(before):
                merged[there.id] = renumber(lesson, there.id)
                continue
            our_words = wording(lesson) != wording(before)
            their_words = wording(there) != wording(before)
            if our_words and their_words and wording(lesson) != wording(there):
                raise ForPerson("both sides reworded %s differently" % label(there.id))
            kept = renumber(lesson, there.id) if our_words and not their_words else there
            merged[there.id] = with_counts(
                kept, there.recurrences + lesson.recurrences - before.recurrences,
                earlier(field(lesson, "first-seen"), field(there, "first-seen")),
                later(field(lesson, "last-seen"), field(there, "last-seen")))
            continue
        # New here. One entry per class: a merged-in lesson of the same Pattern takes this one in.
        clash = taken(lesson.id)
        same = None
        if lesson.pattern:
            same = next((t for t in target.lessons if t.pattern == lesson.pattern and t.id in merged), None)
        into = merged.get(same.id) if same else None
        if into:
            merged[into.id] = with_counts(
                into, into.recurrences + lesson.recurrences,
                earlier(field(lesson, "first-seen"), field(into, "first-seen")),
                later(field(lesson, "last-seen"), field(into, "last-seen")))
        elif clash:
            fresh = mint(lesson)
            merged[fresh.id] = fresh
        else:
            merged[lesson.id] = lesson

    def plain(store):
        return NEXT_ID.sub("Next-ID", store.header, count=1)

    head = target.header
    if not ancestor.empty and plain(mine) != plain(ancestor):
        if plain(target) == plain(ancestor):
            head = mine.header
        elif plain(target) != plain(mine):
            raise ForPerson("both sides edited the store's header differently")
    header = NEXT_ID.sub("Next-ID: %d" % state["next"], head, count=1)
    entries = [merged[number].text for number in sorted(merged)]
    result = "\n\n".join([header] + entries) + "\n"
    if len(merged) > MAX_LESSONS and len(mine.lessons) <= MAX_LESSONS and len(target.lessons) <= MAX_LESSONS:
        raise ForPerson("the merge takes the store to %d lessons, past its cap of %d: an eviction is a person's call"
                        % (len(merged), MAX_LESSONS))
    size = len(result.encode("utf-8"))
    if size > MAX_BYTES and len(ours.encode("utf-8")) <= MAX_BYTES and len(theirs.encode("utf-8")) <= MAX_BYTES:
        raise ForPerson("the merge takes the store to %d bytes, past its cap of %d: an eviction is a person's call"
                        % (size, MAX_BYTES))
    return result, len(merged), state["next"]


def verdict(line, stream=sys.stdout):
    print("LESSONS MERGE: " + line, file=stream)


def read_file(path):
    with open(path, encoding="utf-8", newline="") as handle:
        return handle.read()


def git(args, cwd=None):
    proc = subprocess.run(["git"] + args, cwd=cwd, capture_output=True)
    return proc.returncode, proc.stdout


def stage(top, number, path):
    """git's stage <number> of <path>, or None when the index holds no such stage."""
    code, out = git(["cat-file", "blob", ":%d:%s" % (number, path)], cwd=top)
    return out.decode("utf-8") if code == 0 else None


def main(argv):
    command = argv[0] if argv else ""
    if command == "merge" and len(argv) in (3, 4):
        stream = sys.stderr
        try:
            texts = [read_file(path) for path in argv[1:]]
        except (OSError, UnicodeDecodeError) as error:
            verdict("ERROR cannot read a side: %s" % error, stream)
            return 1
        where = "stdout"
    elif command == "resolve" and len(argv) == 2:
        stream = sys.stdout
        path = argv[1]
        code, out = git(["rev-parse", "--show-toplevel"])
        if code != 0:
            verdict("ERROR not inside a git work tree", stream)
            return 1
        top = out.decode("utf-8").strip()
        try:
            ours, theirs, base = stage(top, 2, path), stage(top, 3, path), stage(top, 1, path)
        except UnicodeDecodeError:
            verdict("ERROR a side of %s is not UTF-8 text" % path, stream)
            return 1
        if ours is None or theirs is None:
            verdict("ERROR %s is not in a merge conflict between two versions (git holds no stage 2 and 3 for it)" % path, stream)
            return 1
        texts = [ours, theirs] + ([base] if base is not None else [])
        where = path
    else:
        print("usage: lessons-merge.py resolve <path> | merge <ours> <theirs> [<base>]", file=sys.stderr)
        return 1
    try:
        result, count, next_id = merge(texts[0], texts[1], texts[2] if len(texts) == 3 else None)
    except Unreadable as error:
        verdict("ERROR %s" % error, stream)
        return 1
    except ForPerson as error:
        verdict("PERSON %s" % error, stream)
        return 2
    if command == "merge":
        sys.stdout.write(result)
    else:
        try:
            with open(os.path.join(top, path), "w", encoding="utf-8", newline="") as handle:
                handle.write(result)
        except OSError as error:
            verdict("ERROR cannot write %s: %s" % (path, error), stream)
            return 1
    verdict("RESOLVED %s: %d lessons, Next-ID %d" % (where, count, next_id), stream)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
