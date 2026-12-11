#!/bin/bash
# scripts/tests/behaviors-covered.sh — the Behaviors covered step's search
# (skills/behaviors-covered/scripts/coverage.py), run against throwaway git repositories built here,
# and the step skill's shape: its one verdict line is the catalog's, its body and description short.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/skills/behaviors-covered/scripts/coverage.py"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export PYTHONDONTWRITEBYTECODE=1 HOME="$WORK/home" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global user.email "test@example.com"; git config --global user.name "Test"
git config --global init.defaultBranch main

REPO="$WORK/repo"
mkdir -p "$REPO/tests" "$REPO/docs" "$REPO/src"
cd "$REPO" && git init -q
# What existed at the base: one file naming I20130.1, the rest naming nothing it is asked for.
printf "it('rejects an expired token [I20130.1]', () => {})\n" > tests/old.spec.ts
printf "ignored-out/\n" > .gitignore
printf "gone\n" > tests/deleted.spec.ts
git add -A && git commit -qm base && git tag base
# After the base: new tests, several keys per bracket, quotes, look-alikes and excluded files.
printf "it('one [I20130.2, I20130.3]', () => {})\nit('two [I20130.4,I20130.5]', () => {})\nit('three [I20130.6 I20130.7]', () => {})\n" > tests/new.spec.ts
printf '@pytest.mark.parametrize("behavior", ["I20130.8"])\n' > tests/test_quoted.py
printf "x = '[I20130.12]'\ny = '[xI20130.9]'\nz = '[wip I20130.10]'\nw = '[I20130.11x]'\n" > src/lookalike.ts
git add -A && git commit -qm change
printf "rejects [I20130.13]\n" > docs/notes.md
printf "rejects [I20130.14]\n" > docs/notes.txt
printf "rejects [I20130.15]\n" > yarn.lock
printf "rejects [I20130.16]\n" > package-lock.json
printf 'a\0b [I20130.17]\n' > src/binary.bin
python3 -c 'import sys; open(sys.argv[1], "w").write("x" * (1024 * 1024 + 1) + " [I20130.18]\n")' src/large.ts
mkdir -p ignored-out && printf "[I20130.19]\n" > ignored-out/built.js
printf "it('untracked [I20130.20]', () => {})\n" > tests/untracked.spec.ts
rm tests/deleted.spec.ts
KEYS="I20130.1 I20130.2 I20130.3 I20130.4 I20130.5 I20130.6 I20130.7 I20130.8 I20130.9 I20130.10 I20130.11 I20130.12 I20130.13 I20130.14 I20130.15 I20130.16 I20130.17 I20130.18 I20130.19 I20130.20 I20130.1"

OUT="$(cd "$REPO/tests" && python3 -B "$SCRIPT" --base base $KEYS 2>"$WORK/err")"; RC=$?
printf '%s' "$OUT" > "$WORK/out.json"
python3 - "$WORK/out.json" "$RC" "$WORK/err" <<'PY' || FAIL=1
import json, sys
out, rc, err = sys.argv[1], int(sys.argv[2]), open(sys.argv[3]).read()
fail = 0
def check(label, good, detail=""):
    global fail
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> %r" % (detail,)))
    fail |= not good
check("a search exits 0 with nothing on standard error", rc == 0 and err == "", (rc, err))
data = json.load(open(out))
covered = dict((c["key"], c) for c in data["covered"])
check("the answer holds covered, uncovered, searched and skipped", sorted(data) == ["covered", "searched", "skipped", "uncovered"], sorted(data))
check("[I20130.1] names I20130.1, and [I20130.12] is not taken for it", "I20130.1" in covered and covered["I20130.1"]["files"] == ["tests/old.spec.ts"], covered.get("I20130.1"))
check("a key named only inside [I20130.12] is covered by its own file", covered.get("I20130.12", {}).get("files") == ["src/lookalike.ts"], covered.get("I20130.12"))
check("several keys in one bracket: a comma and a space, a comma, a space",
      all(k in covered for k in ("I20130.2", "I20130.3", "I20130.4", "I20130.5", "I20130.6", "I20130.7")), sorted(covered))
check('a quoted key in a list (["I20130.8"]) counts', "I20130.8" in covered)
check("[xI20130.9], [wip I20130.10] and [I20130.11x] name nothing", all(k in data["uncovered"] for k in ("I20130.9", "I20130.10", "I20130.11")), data["uncovered"])
check("Markdown, plain text, lock files, a binary, a file over 1 MB and an ignored file never count",
      all(k in data["uncovered"] for k in ("I20130.13", "I20130.14", "I20130.15", "I20130.16", "I20130.17", "I20130.18", "I20130.19")), data["uncovered"])
check("an untracked, not ignored file counts and is in this change", covered.get("I20130.20", {}).get("inThisChange") is True, covered.get("I20130.20"))
check("inThisChange: false for a file that existed at the base, true for one added after it",
      covered["I20130.1"]["inThisChange"] is False and covered["I20130.2"]["inThisChange"] is True, (covered["I20130.1"], covered["I20130.2"]))
given = ["I20130.%d" % n for n in range(1, 21)]
check("a duplicate key is one, and the keys keep the order given",
      [c["key"] for c in data["covered"]] == [k for k in given if k in covered]
      and data["uncovered"] == [k for k in given if k not in covered], data)
check("the tracked file deleted from disk and the excluded files are skipped, not read", data["skipped"] >= 7 and data["searched"] >= 5, data)
check("paths are relative to the work tree root with forward slashes, three at most",
      all(not f.startswith("/") and "\\" not in f and len(c["files"]) <= 3 and c["fileCount"] >= len(c["files"]) for c in data["covered"] for f in c["files"]))
sys.exit(fail)
PY

OUT="$(cd "$REPO" && python3 -B "$SCRIPT" --base no-such-ref I20130.2 2>"$WORK/err")"; RC=$?
if [ $RC -eq 0 ] && [ ! -s "$WORK/err" ] && printf '%s' "$OUT" | grep -q '"inThisChange": false'; then
  ok "an unresolvable base is no error: inThisChange is false"; else bad "an unresolvable base: rc=$RC out=$OUT err=$(cat "$WORK/err")"; fi

refused() {  # label, directory, arguments...
  local label="$1" dir="$2"; shift 2
  local err rc
  err="$(cd "$dir" && python3 -B "$SCRIPT" "$@" 2>&1 >/dev/null)"; rc=$?
  if [ $rc -eq 2 ] && [ "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" = 1 ] && printf '%s' "$err" | grep -q '^coverage: ' \
     && ! printf '%s' "$err" | grep -q Traceback; then ok "$label exits 2 with one coverage: line"; else bad "$label: rc=$rc err=$err"; fi
}
refused "a bad key" "$REPO" I20130
refused "a key with a word around it" "$REPO" xI20130.1
refused "no keys" "$REPO"
refused "an unknown option" "$REPO" --nope I20130.1
mkdir -p "$WORK/plain"
refused "a directory that is not a git work tree" "$WORK/plain" I20130.1
refused "--max-seconds 0" "$REPO" --max-seconds 0 I20130.1
if (cd "$REPO" && python3 -B "$SCRIPT" --help) | grep -q '^Which of an item'; then ok "--help prints the docstring"; else bad "--help"; fi

# The skill: the one verdict line is the catalog's, the body at most 3,600 bytes, the description at most 15 words.
python3 - "$ROOT" <<'PY' || FAIL=1
import json, os, re, sys
root = sys.argv[1]
entry = json.load(open(os.path.join(root, "schemas", "step-contracts.json")))["contracts"]["behaviors-covered@1"]
marks = {"none": "%s", "required": "%s <%s>", "optional": "%s [<%s>]"}
line = "%s: %s" % (entry["verdict"]["label"], " | ".join(
    marks[v["detail"]] % ((v["value"],) if v["detail"] == "none" else (v["value"], v["detailName"])) for v in entry["verdict"]["values"]))
raw = open(os.path.join(root, "skills", "behaviors-covered", "SKILL.md"), "rb").read()
text = raw.decode("utf-8")
section = re.search(r"^## Verdict\n(.*?)(?=^## |\Z)", text, re.S | re.M)
description = re.search(r'^description: "(.*)"$', text, re.M).group(1)
fail = 0
for label, good in (("the skill's one verdict line is the catalog's", section and re.findall(r"`([^`]+)`", section.group(1)) == [line]),
                    ("the skill's body is at most 3,600 bytes", len(raw) <= 3600),
                    ("the skill's description is at most 15 words", len(description.split()) <= 15),
                    ("every verdict value carries on", all(v["class"] == "continue" for v in entry["verdict"]["values"]))):
    print(("  ok   " if good else "  FAIL ") + label)
    fail |= not good
sys.exit(fail)
PY
exit $FAIL
