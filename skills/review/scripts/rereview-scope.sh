#!/usr/bin/env bash
# Decide one contextual follow-up scope — delta or full — from SHAs alone.
#
# Contract (skills/review/references/delta-re-review.md holds the reasoning):
#   - Everything is SHA-pinned and three-dot: reviewed patch = `<base>...<reviewed-head>`,
#     next delta = `<reviewed-head>...HEAD`. Never a capped PR-files list or judgement.
#   - A `--generated <path>` file (repeatable; a directory covers what is under it; an entry with
#     `*` is a pattern, as routing.py reads one) never counts as a new file or toward the line
#     threshold, but a delta of only generated files is still read (a rename is generated only when
#     both its paths are). Not review scope: a file outside this change's own patch
#     `<base>...HEAD`, which arrived through a merge of the base.
#   - Decision, first match wins:
#       full: unreadable          any git call failed (no merge base, a missing object)
#       none              HEAD == reviewed-head — no fix commits, no follow-up cycle spent
#       none              a rebase moved the reviewed head, but the patch is the same
#                         (`git patch-id --verbatim`, white space counting, of `<base>...<reviewed-head>`
#                         and `<base>...HEAD`, generated files left out; both ids computed and
#                         equal, and the generated files' own patch the same too)
#       full: history-rewritten   reviewed-head is not an ancestor of HEAD and the patch changed
#                                 (generated files included), or could not be compared
#       none              every file the delta touches arrived with the base
#       delta             every other file the delta touches is generated: the follow-up reads them
#       full: new-file <path>     the delta touches no file in the preceding reviewed patch
#                                 (a delta rename is matched on source AND destination)
#       full: delta <n> of <m> lines (> T%)   the delta rewrote more than --threshold of
#                                 the preceding reviewed patch's authored lines — the fixes ARE new work
#       delta             otherwise: the engine is reading fixes to a diff it already read
#   - `runsCode`: false only when every file the delta touches (generated ones included, both
#     sides of a rename) is Markdown (`.md`, `.mdx`, `.markdown`, any case), so the fix changes no
#     code that runs and the main agent checks it alone (delta-re-review.md, "Sizing an ordinary
#     follow-up"); true for every other delta, and for a rewritten or unreadable history.
#   - Prints ONE JSON line with the numbers the step-8 report needs. Exit 0 always on a
#     decision; 2 on usage error (a RESULT-shaped line is still printed).
#
# Usage: rereview-scope.sh --base <ref> --reviewed-head <sha> [--threshold 0.5] [--generated <path>]...
set -u
BASE=""; PREV=""; T="0.5"; GENERATED=""
need() { [ $# -ge 2 ] || { echo "{\"scope\":\"usage-error\",\"error\":\"$1 needs a value\"}"; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --base) need "$@"; BASE="$2"; shift 2 ;;
    --reviewed-head) need "$@"; PREV="$2"; shift 2 ;;
    --threshold) need "$@"; T="$2"; shift 2 ;;
    --generated) need "$@"; GENERATED="$GENERATED$2
"; shift 2 ;;
    -h|--help) awk 'NR>1 && !/^#/{exit} NR>1{print}' "$0"; exit 0 ;;
    *) echo "{\"scope\":\"usage-error\",\"error\":\"unknown argument: $1\"}"; exit 2 ;;
  esac
done
[ -n "$BASE" ] && [ -n "$PREV" ] || { echo '{"scope":"usage-error","error":"--base and --reviewed-head are required"}'; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo '{"scope":"usage-error","error":"python3 is required"}'; exit 2; }
python3 -c 'import sys; v=float(sys.argv[1]); sys.exit(0 if 0 < v <= 1 else 1)' "$T" 2>/dev/null || { echo '{"scope":"usage-error","error":"--threshold must be a number in (0, 1]"}'; exit 2; }
git rev-parse --verify -q "$BASE^{commit}" >/dev/null || { echo "{\"scope\":\"usage-error\",\"error\":\"unknown ref: $BASE\"}"; exit 2; }
git rev-parse --verify -q "$PREV^{commit}" >/dev/null || { echo "{\"scope\":\"usage-error\",\"error\":\"unknown ref: $PREV\"}"; exit 2; }
HEAD_SHA="$(git rev-parse HEAD)"; PREV_SHA="$(git rev-parse "$PREV^{commit}")"
S_ROUTING="$(cd "$(dirname "$0")/../../build-item/scripts" && pwd)/routing.py"
export S_BASE="$BASE" S_PREV="$PREV_SHA" S_HEAD="$HEAD_SHA" S_T="$T" S_GENERATED="$GENERATED" S_ROUTING
python3 - <<'PY'
import json, os, subprocess, sys
E = os.environ; BASE, PREV, HEAD, T = E["S_BASE"], E["S_PREV"], E["S_HEAD"], float(E["S_T"])
GENERATED = [g.strip("/") for g in E.get("S_GENERATED", "").splitlines() if g.strip("/")]
class Unreadable(Exception): pass
def git(*a, **kw):   # bytes: a diff need not be UTF-8; a failed call raises, so unreadable history never reads as empty
    p = subprocess.run(["git"] + list(a), capture_output=True, **kw)
    if p.returncode != 0: raise Unreadable("git %s exited %d" % (a[0], p.returncode))
    return p.stdout
def pattern(g):   # an entry with `*` is a pattern, read as build-item's routing.py reads one
    import importlib.util
    spec = importlib.util.spec_from_file_location("routing", E["S_ROUTING"]); routing = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(routing); return routing.pattern_regex(g)
PATTERNS = [pattern(g) for g in GENERATED if "*" in g]
def generated(path): return any(r.match(path) for r in PATTERNS) or any(
    path == g or path.startswith(g + "/") for g in GENERATED if "*" not in g)
def patch_id(a, b, of_generated=False):
    """The verbatim patch id of `a...b` with the generated files left out (or of those files alone;
    every byte counts, white space too, as review-gate.py's does), or None for an empty patch."""
    paths = sorted({p for pair in numstat(a, b)[0] for p in pair if generated(p) == of_generated})
    if not paths: return None
    diff = git("diff", "%s...%s" % (a, b), "--", *[":(top,literal)" + d for d in paths])
    if not diff: return None
    out = git("patch-id", "--verbatim", input=diff).split()
    return out[0].decode() if out else None
def ancestor(a, b):   # True / False; any other exit of --is-ancestor is unreadable history
    rc = subprocess.run(["git", "merge-base", "--is-ancestor", a, b], capture_output=True).returncode
    if rc not in (0, 1): raise Unreadable("git merge-base exited %d" % rc)
    return rc == 0
def numstat(a, b):
    """entries as (source, destination) — equal for a plain path, both sides for a rename —
    plus added+deleted lines and bytes; three-dot, SHA-pinned. `-z` makes git emit a rename's
    two paths as separate NUL-terminated fields, so no brace form is ever parsed."""
    entries, lines = [], 0
    tokens = git("diff", "--numstat", "-M", "-z", "%s...%s" % (a, b)).decode("utf-8", "surrogateescape").split("\0")
    i = 0
    while i < len(tokens):
        parts = tokens[i].split("\t", 2); i += 1   # a path may itself contain a tab
        if len(parts) < 3: continue
        add, dele, path = parts[0], parts[1], parts[2]
        if path == "" and i + 1 < len(tokens):   # rename: the next two tokens are source, destination
            entries.append((tokens[i], tokens[i + 1])); i += 2
        else: entries.append((path, path))
        for v in (add, dele):
            if v.isdigit(): lines += int(v)
    nbytes = len(git("diff", "%s...%s" % (a, b)))
    return entries, lines, nbytes
def markdown(path): return path.lower().endswith((".md", ".mdx", ".markdown"))
out = {"scope": None, "reason": None, "reviewed": None, "delta": None, "newFiles": [], "runsCode": True, "threshold": T, "reviewedHead": PREV, "head": HEAD}
try:
  prev_entries, prev_lines, prev_bytes = numstat(BASE, PREV)
  # Files in the preceding reviewed patch as they exist at its head. A rename counts under its
  # destination; a deleted path is absent, so recreating it is new.
  at_prev = set(git("ls-tree", "-r", "--name-only", "-z", PREV).decode("utf-8", "surrogateescape").split("\0"))
  prev_files = {dst for (src, dst) in prev_entries} & at_prev
  out["reviewed"] = {"files": len(prev_entries), "lines": prev_lines, "bytes": prev_bytes}
  if HEAD == PREV:
      out.update(scope="none", reason="no fix commits: HEAD is the reviewed head", delta={"files": 0, "lines": 0, "bytes": 0}, runsCode=False)
  elif ancestor(PREV, HEAD) is False:
      d_entries, d_lines, d_bytes = numstat(BASE, HEAD)
      delta = {"files": len(d_entries), "lines": d_lines, "bytes": d_bytes}
      try: ids = (patch_id(BASE, PREV), patch_id(BASE, HEAD))
      except Unreadable: ids = (None, None)
      # The same patch only when both ids were computed: two failures, or two empty patches, prove nothing.
      if None not in ids and ids[0] == ids[1]:
          # Generated files are left out of the comparison (a rebase regenerates them), but a change
          # to them still has to be read.
          try: same_generated = patch_id(BASE, PREV, True) == patch_id(BASE, HEAD, True)
          except Unreadable: same_generated = False
          if same_generated:
              out.update(scope="none", reason="rebased: the reviewed head moved, but the patch is the same", delta=delta)
          else:
              out.update(scope="full", reason="history-rewritten: the authored patch is the same, but the generated files changed", delta=delta)
      elif None in ids:
          out.update(scope="full", reason="history-rewritten: the reviewed head is not an ancestor of HEAD, and the patch could not be compared", delta=delta)
      else:
          out.update(scope="full", reason="history-rewritten: the reviewed head is not an ancestor of HEAD", delta=delta)
  else:
      d_entries, d_lines, d_bytes = numstat(PREV, HEAD)
      # This change's own files, now or as reviewed (a fix that undoes a file's whole change is still
      # this change's): whatever else the delta touches arrived with a merge of the base.
      own = {dst for (src, dst) in numstat(BASE, HEAD)[0]} | {p for pair in prev_entries for p in pair}
      mine = [(src, dst) for (src, dst) in d_entries if src in own or dst in own]
      # A rename is generated only when both its paths are: one moved out of a generated path is authored.
      kept = [(src, dst) for (src, dst) in mine if not (generated(src) and generated(dst))]
      out["runsCode"] = any(not markdown(p) for pair in mine for p in pair)
      out["notScope"] = len(d_entries) - len(mine); out["generated"] = len(mine) - len(kept)
      if len(kept) < len(d_entries):
          # Lines are counted again over the files that are scope.
          paths = sorted({p for pair in kept for p in pair})
          d_lines = 0
          if paths:
              raw = git("diff", "--numstat", "-M", "%s...%s" % (PREV, HEAD), "--", *[":(top,literal)" + p for p in paths]).decode("utf-8", "surrogateescape")
              d_lines = sum(int(v) for row in raw.splitlines() for v in row.split("\t")[:2] if v.isdigit())
      out["delta"] = {"files": len(kept), "lines": d_lines, "bytes": d_bytes}
      # The threshold compares like with like: generated lines count on neither side.
      scope_lines = prev_lines
      # A rename is generated only when both its paths are; both paths of any other are counted, or
      # git would read a file moved out of a generated path as wholly new.
      authored = sorted({p for (src, dst) in prev_entries if not (generated(src) and generated(dst)) for p in (src, dst)})
      if GENERATED and len(authored) < len({p for pair in prev_entries for p in pair}):
          scope_lines = 0
          if authored:
              raw = git("diff", "--numstat", "-M", "%s...%s" % (BASE, PREV), "--", *[":(top,literal)" + p for p in authored]).decode("utf-8", "surrogateescape")
              scope_lines = sum(int(v) for row in raw.splitlines() for v in row.split("\t")[:2] if v.isdigit())
      # NEW only when neither side belongs to the preceding reviewed patch.
      new = sorted(dst for (src, dst) in kept if src not in prev_files and dst not in prev_files)
      out["newFiles"] = new
      if not kept and mine: out.update(scope="delta", reason="the delta touches only generated files: the follow-up reads them")
      elif not kept: out.update(scope="none", reason="the delta touches only files that arrived with the base")
      elif new: out.update(scope="full", reason="new-file %s" % new[0] + (" (+%d more)" % (len(new) - 1) if len(new) > 1 else ""))
      elif d_lines > T * scope_lines: out.update(scope="full", reason="delta %d of %d lines (> %d%%)" % (d_lines, scope_lines, int(T * 100)))
      else: out.update(scope="delta", reason="the fixes stay inside the reviewed patch's files and under %d%% of its lines" % int(T * 100))
except Unreadable as e:
  out.update(scope="full", reason="unreadable: %s, so the patch could not be compared" % e)
print(json.dumps(out, separators=(",", ":")))
PY
