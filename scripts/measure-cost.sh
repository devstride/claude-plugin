#!/bin/bash
# scripts/measure-cost.sh — what a skill costs to load, against committed budgets.
#
# Runs under macOS /bin/bash 3.2: bash does argument parsing only; the logic is
# python3, the toolchain hooks/version-check.sh already assumes.
#
# THE METHOD (fixed here; recorded in scripts/cost-budgets.json as _method):
#   tokens(file) = ceil(utf8_bytes(file) / 3), bytes exactly as `wc -c` prints.
# It is a pure function of the file, needs no dependency, and anyone can
# cross-check it with a one-liner. It over-estimates plain prose and
# under-estimates dense identifier lists; that bias is the same on both sides
# of every before/after table, which is what the tables are for. Changing the
# formula means running --write-budgets in the same commit so every budget is
# re-baselined against the new method and the diff shows both.
#
# What is measured:
#   bodies       every skills/*/SKILL.md, the WHOLE file. The loader strips the
#                YAML frontmatter before the body enters context, so this
#                over-counts by that much (~1% of a body) — kept deliberately so
#                the number equals `wc -c`, which anyone can cross-check, and the
#                bias is identical on both sides of every table. Budgeted.
#   references   every skills/*/references/*.md. Budgeted individually so moving
#                mandatory text out of a body cannot manufacture a free saving. Each
#                must declare `load:` (contract | rationale | digest | tooling) in its
#                frontmatter; a `digest` is capped at 400 words; a `digest:` field must
#                name an existing sibling. --check fails on any of those.
#   paths        a few representative, explicitly listed composed load paths.
#                Budgeted as the sum of their body/reference files.
#   scripts      hooks/*.sh, hooks/*.py, scripts/*.sh, skills/*/scripts/* — bytes only,
#                "executed, not loaded".
#   alwaysOn.context   what enters every session's context: the skill listing,
#                the sum over SKILL.md files of "- devstride:<name>: <description>\n"
#                from each frontmatter. Budgeted (alwaysOnContext).
#   alwaysOn.executed  hooks/hooks.json + hooks/version-check.sh + hooks/session-gate.sh +
#                hooks/session-runtime.py + hooks/presence.py + hooks/stop-gate.py + hooks/permission-request.py + hooks/run-watch.py + hooks/merge-guard.py + .claude-plugin/plugin.json in bytes — parsed or executed by the
#                harness, never read as context.
#
# Flags:
#   (none)                 human table
#   --check                exit 1 on any OVER / MISSING-BUDGET / STALE-BUDGET /
#                          hard-ceiling / path / always-on breach or unparsable
#                          budgets; else summarize bodies, references and paths
#   --json                 the same data as one JSON document
#   --table --since <ref>  markdown before/after table for CHANGELOG; @ref
#                          columns come from `git show <ref>:./<path>`, read from
#                          the plugin directory, so the plugin may be the
#                          repository root or a subdirectory of a larger one
#   --write-budgets        rewrite the budgets file from the current measurement
#   --budgets <path>       use another budgets file (tests)
#
# Exit codes: --check and the plain table exit 1 on any problem (a breach, a
# missing/stale budget or path, a missing always-on input, a body without frontmatter,
# a broken budgets file). --json is pure data: it always exits 0 and lists the
# same problems under "problems". --write-budgets and --table exit 0 on success.
set -u
command -v python3 >/dev/null 2>&1 || { echo "measure-cost: python3 is required" >&2; exit 2; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE=""; SINCE=""; BUDGETS="$ROOT/scripts/cost-budgets.json"
while [ $# -gt 0 ]; do
  case "$1" in
    --check|--json|--table|--write-budgets)
      [ -n "$MODE" ] && { echo "measure-cost: --$MODE and $1 are both modes — pass exactly one" >&2; exit 2; }
      MODE="${1#--}"; shift ;;
    --since|--budgets)
      [ $# -ge 2 ] || { echo "measure-cost: $1 needs a value" >&2; exit 2; }
      if [ "$1" = "--since" ]; then SINCE="$2"; else BUDGETS="$2"; fi; shift 2 ;;
    -h|--help) awk 'NR>1 && !/^#/{exit} NR>1{print}' "$0"; exit 0 ;;
    *) echo "measure-cost: unknown argument: $1" >&2; exit 2 ;;
  esac
done
if [ "$MODE" = "table" ] && [ -z "$SINCE" ]; then echo "measure-cost: --table needs --since <git-ref>" >&2; exit 2; fi
export MC_ROOT="$ROOT" MC_MODE="$MODE" MC_SINCE="$SINCE" MC_BUDGETS="$BUDGETS"
exec python3 - <<'PY'
import glob, json, math, os, re, subprocess, sys, datetime

ROOT, MODE, SINCE, BUDGETS_PATH = (os.environ[k] for k in ("MC_ROOT", "MC_MODE", "MC_SINCE", "MC_BUDGETS"))
METHOD = "tokens = ceil(utf8_bytes / 3); bytes as `wc -c`"
DEFAULT_HARD_BODY_CEILING = 8000
# These were already above the destination when the ceiling was introduced. Their
# caps are code constants, not editable budget rows: they may shrink, never grow.
GRANDFATHERED_HARD_BODY_CEILINGS = {
    "plan": 11800,
    "setup": 10700,
}

def tokens(nbytes): return math.ceil(nbytes / 3)
def nbytes(path): return os.path.getsize(path)
def rel(p): return os.path.relpath(p, ROOT)

def frontmatter(text):
    """Minimal YAML front matter: `key: value`, quoted values, and `>`/`|` block scalars whose
    indented continuation lines are joined with spaces. Returns {} when there is none — callers
    treat that as a problem, never as an empty description."""
    text = text.lstrip("\ufeff")
    m = re.match(r"^---\r?\n(.*?)\r?\n---\r?\n", text, re.S)
    fm, last = {}, None
    if m:
        for line in m.group(1).splitlines():
            if last and line[:1] in (" ", "\t"):
                fm[last] = (fm[last] + " " + line.strip()).strip(); continue
            k, sep, v = line.partition(":")
            if sep and k.strip() and not k[:1].isspace():
                v = v.strip()
                if v in (">", "|", ">-", "|-"): v = ""
                elif len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'": v = v[1:-1]
                fm[k.strip()] = v; last = k.strip()
    return fm

def listing_line(fm, dirname):
    return "- devstride:%s: %s\n" % (fm.get("name") or dirname, fm.get("description", ""))

# --- current tree -------------------------------------------------------------------------
bodies = {}
for p in sorted(glob.glob(os.path.join(ROOT, "skills", "*", "SKILL.md"))):
    name = os.path.basename(os.path.dirname(p))
    b = nbytes(p)
    bodies[name] = {"path": rel(p), "bytes": b, "tokens": tokens(b)}
refs = {}
# Every reference declares how it must be loaded, as the first thing an agent reading it sees:
#   contract   strings are copied literally — read the cited section in full, never a digest
#   rationale  consulted for one question — a digest may stand in for it
#   digest     a <= 400-word stand-in for a large rationale/mixed file, named by `digest:`
#   tooling    read by scripts and maintainers, never at runtime
LOAD_VALUES = ("contract", "rationale", "digest", "tooling")
DIGEST_WORDS = 400
load_problems = []
for p in sorted(glob.glob(os.path.join(ROOT, "skills", "*", "references", "**", "*.md"), recursive=True)):
    b = nbytes(p); refs[rel(p)] = {"bytes": b, "tokens": tokens(b)}
    if os.path.dirname(rel(p)).count("/") > 2:
        continue  # a nested directory holds templates copied into repositories, not rules (AGENTS.md)
    with open(p, encoding="utf-8") as f: text = f.read()
    fm = frontmatter(text); load = fm.get("load", "")
    refs[rel(p)]["load"] = load or None
    if load not in LOAD_VALUES:
        load_problems.append("NO-LOAD-FIELD %s (frontmatter `load:` must be one of %s)" % (rel(p), "|".join(LOAD_VALUES)))
    if load == "digest":
        body = text.split("---", 2)[2] if text.startswith("---") else text
        words = len(body.split())
        if words > DIGEST_WORDS:
            load_problems.append("DIGEST-TOO-LONG %s %d words > %d" % (rel(p), words, DIGEST_WORDS))
    if fm.get("digest"):
        d = os.path.join(os.path.dirname(p), fm["digest"])
        if not os.path.isfile(d):
            load_problems.append("DIGEST-MISSING %s names %s, which does not exist" % (rel(p), fm["digest"]))
scripts = {}
for pat in ("hooks/*.sh", "hooks/*.py", "scripts/**/*.sh", "skills/*/scripts/**/*"):
    for p in sorted(glob.glob(os.path.join(ROOT, pat), recursive=True)):
        if os.path.isfile(p): scripts[rel(p)] = {"bytes": nbytes(p)}
def listed(fm):
    # A skill with `disable-model-invocation: true` is user-invoked only and is left out of the
    # listing the model sees, so it costs nothing per session; its body still costs on invocation.
    return str(fm.get("disable-model-invocation", "")).strip().lower() != "true"
ctx_bytes, early_problems = 0, list(load_problems)
for name, b in bodies.items():
    with open(os.path.join(ROOT, b["path"]), encoding="utf-8") as f:
        fm = frontmatter(f.read())
    if not fm: early_problems.append("NO-FRONTMATTER %s" % b["path"])
    if listed(fm): ctx_bytes += len(listing_line(fm, name).encode("utf-8"))
EXECUTED = ("hooks/hooks.json", "hooks/version-check.sh", "hooks/session-gate.sh", "hooks/session-runtime.py", "hooks/presence.py", "hooks/stop-gate.py", "hooks/permission-request.py", "hooks/run-watch.py", "hooks/merge-guard.py", ".claude-plugin/plugin.json")
executed_bytes = 0
for p in EXECUTED:
    if os.path.exists(os.path.join(ROOT, p)): executed_bytes += nbytes(os.path.join(ROOT, p))
    else: early_problems.append("MISSING %s (alwaysOn.executed is defined as exactly eight files)" % p)
always = {"context": {"bytes": ctx_bytes, "tokens": tokens(ctx_bytes)}, "executed": {"bytes": executed_bytes}}

# --- budgets --------------------------------------------------------------------------------
def round_up_100(n): return n if n % 100 == 0 else (n // 100 + 1) * 100

if MODE == "write-budgets":
    with open(os.path.join(ROOT, ".claude-plugin", "plugin.json"), encoding="utf-8") as f:
        version = json.load(f).get("version", "?")
    try:
        with open(BUDGETS_PATH, encoding="utf-8") as f:
            previous = json.load(f)
        path_specs = previous.get("paths", {})
        if not isinstance(path_specs, dict) or not path_specs:
            raise ValueError("paths must contain at least one representative composed path")
    except Exception as e:  # noqa: BLE001 — never erase the hand-curated path membership
        print("measure-cost: cannot preserve composed paths from %s: %s" % (rel(BUDGETS_PATH), e), file=sys.stderr)
        sys.exit(2)
    measured_files = {b["path"]: b["tokens"] for b in bodies.values()}
    measured_files.update({p: r["tokens"] for p, r in refs.items()})
    written_paths = {}
    for name, spec in sorted(path_specs.items()):
        files = spec.get("files") if isinstance(spec, dict) else None
        if not isinstance(files, list) or not files or any(p not in measured_files for p in files):
            raise SystemExit("measure-cost: paths.%s has an invalid or missing file" % name)
        written_paths[name] = {"budget": round_up_100(sum(measured_files[p] for p in files)), "files": files}
    out = {
        "_method": METHOD,
        "_generatedBy": "scripts/measure-cost.sh --write-budgets at %s on %s" % (version, datetime.date.today().isoformat()),
        "_rounding": "measured tokens rounded UP to the next multiple of 100",
        "_readme": "A RATCHET over bodies, references, and representative composed paths. Hard body ceilings live in measure-cost.sh: 8,000 normally, with two frozen grandfathered caps. Lower freely; raise a ratchet only with the text that needs it. Changing _method re-baselines every entry.",
        "alwaysOnContext": round_up_100(always["context"]["tokens"]),
        "bodies": {n: round_up_100(b["tokens"]) for n, b in sorted(bodies.items())},
        "references": {p: round_up_100(r["tokens"]) for p, r in sorted(refs.items())},
        "paths": written_paths,
    }
    with open(BUDGETS_PATH, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=2, ensure_ascii=False); f.write("\n")
    print("wrote %s: %d bodies, %d references, %d paths, alwaysOnContext %d" %
          (rel(BUDGETS_PATH), len(out["bodies"]), len(out["references"]), len(out["paths"]), out["alwaysOnContext"]))
    sys.exit(0)

budgets, budget_error = None, None
try:
    with open(BUDGETS_PATH, encoding="utf-8") as f: budgets = json.load(f)
    if (not isinstance(budgets.get("bodies"), dict) or
            not isinstance(budgets.get("references"), dict) or
            not isinstance(budgets.get("paths"), dict) or not budgets["paths"] or
            not isinstance(budgets.get("alwaysOnContext"), int) or
            isinstance(budgets.get("alwaysOnContext"), bool)):
        raise ValueError("missing bodies/references/paths/alwaysOnContext")
    for section in ("bodies", "references"):
        for k, v in budgets[section].items():
            if not isinstance(v, int) or isinstance(v, bool) or v < 0:
                raise ValueError("%s.%s must be a non-negative integer, got %r" % (section, k, v))
    for name, spec in budgets["paths"].items():
        if not isinstance(spec, dict): raise ValueError("paths.%s must be an object" % name)
        value, files = spec.get("budget"), spec.get("files")
        if not isinstance(value, int) or isinstance(value, bool) or value < 0:
            raise ValueError("paths.%s.budget must be a non-negative integer" % name)
        if not isinstance(files, list) or not files or any(not isinstance(p, str) for p in files):
            raise ValueError("paths.%s.files must be a non-empty string list" % name)
        if len(files) != len(set(files)): raise ValueError("paths.%s.files contains a duplicate" % name)
except Exception as e:  # noqa: BLE001 — a broken budgets file is a failure, not silence
    budget_error = "%s: %s" % (rel(BUDGETS_PATH), e)

problems = list(early_problems)
composed_paths = {}
if budget_error:
    problems.append("BAD-BUDGETS %s" % budget_error)
else:
    for n, b in bodies.items():
        b["budget"] = budgets["bodies"].get(n)
        b["hardCeiling"] = GRANDFATHERED_HARD_BODY_CEILINGS.get(n, DEFAULT_HARD_BODY_CEILING)
        if b["budget"] is None: problems.append("MISSING-BUDGET %s" % n)
        elif b["tokens"] > b["budget"]: problems.append("OVER %s %s > %s (+%s)" % (b["path"], format(b["tokens"], ","), format(b["budget"], ","), format(b["tokens"] - b["budget"], ",")))
        if b["tokens"] > b["hardCeiling"]:
            problems.append("HARD-OVER %s %s > %s" % (b["path"], format(b["tokens"], ","), format(b["hardCeiling"], ",")))
        if b["budget"] is not None and b["budget"] > b["hardCeiling"]:
            problems.append("BUDGET-ABOVE-HARD-CEILING %s %s > %s" % (n, format(b["budget"], ","), format(b["hardCeiling"], ",")))
    for n in budgets["bodies"]:
        if n not in bodies: problems.append("STALE-BUDGET %s" % n)
    for p, r in refs.items():
        r["budget"] = budgets["references"].get(p)
        if r["budget"] is None: problems.append("MISSING-REFERENCE-BUDGET %s" % p)
        elif r["tokens"] > r["budget"]:
            problems.append("OVER-REFERENCE %s %s > %s (+%s)" % (p, format(r["tokens"], ","), format(r["budget"], ","), format(r["tokens"] - r["budget"], ",")))
    for p in budgets["references"]:
        if p not in refs: problems.append("STALE-REFERENCE-BUDGET %s" % p)
    measured_files = {b["path"]: b["tokens"] for b in bodies.values()}
    measured_files.update({p: r["tokens"] for p, r in refs.items()})
    for name, spec in budgets["paths"].items():
        missing = [p for p in spec["files"] if p not in measured_files]
        if missing:
            for p in missing: problems.append("PATH-MISSING %s %s" % (name, p))
            total = None
        else:
            total = sum(measured_files[p] for p in spec["files"])
            if total > spec["budget"]:
                problems.append("OVER-PATH %s %s > %s (+%s)" % (name, format(total, ","), format(spec["budget"], ","), format(total - spec["budget"], ",")))
        composed_paths[name] = {"tokens": total, "budget": spec["budget"], "files": spec["files"]}
    always["context"]["budget"] = budgets["alwaysOnContext"]
    if always["context"]["tokens"] > always["context"]["budget"]:
        problems.append("OVER alwaysOn.context %s > %s" % (format(always["context"]["tokens"], ","), format(always["context"]["budget"], ",")))
    budgets_method = budgets.get("_method")
    if budgets_method != METHOD: problems.append("METHOD-MISMATCH budgets say %r, script uses %r — re-baseline with --write-budgets" % (budgets_method, METHOD))

# --- output ---------------------------------------------------------------------------------
def fmt(n): return format(n, ",")

if MODE == "check":
    for p in problems: print(p)
    if problems: sys.exit(1)
    for n, b in sorted(bodies.items(), key=lambda kv: -kv[1]["tokens"]):
        print("ok %s %s <= %s (hard %s)" % (b["path"], fmt(b["tokens"]), fmt(b["budget"]), fmt(b["hardCeiling"])))
    print("ok references %s/%s budgeted" % (len(refs), len(refs)))
    for name, path in sorted(composed_paths.items()):
        print("ok path %s %s <= %s" % (name, fmt(path["tokens"]), fmt(path["budget"])))
    print("alwaysOn.context %s <= %s (budget alwaysOnContext)" % (fmt(always["context"]["tokens"]), fmt(always["context"]["budget"])))
    sys.exit(0)

if MODE == "json":
    print(json.dumps({"method": METHOD, "bodies": {n: {k: v for k, v in b.items()} for n, b in bodies.items()},
                      "references": refs, "paths": composed_paths, "scripts": scripts, "alwaysOn": always,
                      "problems": list(problems)}, indent=2, ensure_ascii=False))
    sys.exit(0)

if MODE == "table":
    def git(*args):
        r = subprocess.run(["git", "-C", ROOT] + list(args), capture_output=True)
        return r.stdout if r.returncode == 0 else None
    head = (git("rev-parse", "--short", "HEAD") or b"?").decode().strip()
    if git("rev-parse", "--verify", SINCE + "^{commit}") is None:
        print("measure-cost: unknown git ref %r" % SINCE, file=sys.stderr); sys.exit(2)
    ref_bodies = {}
    # git runs in the plugin directory (-C ROOT): ls-tree names paths from there, and `<ref>:./<path>`
    # reads them from there too, wherever the plugin sits in its repository.
    ls = git("ls-tree", "-r", "--name-only", SINCE, "--", "skills") or b""
    ref_ctx = 0
    for path in ls.decode().splitlines():
        parts = path.split("/")
        if len(parts) == 3 and parts[2] == "SKILL.md":
            blob = git("show", "%s:./%s" % (SINCE, path)) or b""
            ref_bodies[parts[1]] = {"bytes": len(blob), "tokens": tokens(len(blob)), "path": path}
            fm = frontmatter(blob.decode("utf-8", "replace"))
            if listed(fm): ref_ctx += len(listing_line(fm, parts[1]).encode("utf-8"))
    print("<!-- scripts/measure-cost.sh --table --since %s @ %s, method: %s -->" % (SINCE, head, METHOD))
    print("| File | bytes@%s | tokens@%s | bytes now | tokens now | Δ tokens | budget |" % (SINCE, SINCE))
    print("|---|---:|---:|---:|---:|---:|---:|")
    tb = tt = nb = nt = 0
    # ties in the name's order: a set has none of its own, and two runs on one tree must print one table
    names = sorted(set(bodies) | set(ref_bodies), key=lambda n: (-(bodies.get(n) or ref_bodies[n])["tokens"], n))
    for n in names:
        b, r = bodies.get(n), ref_bodies.get(n)
        if r: tb += r["bytes"]; tt += r["tokens"]
        if b: nb += b["bytes"]; nt += b["tokens"]
        delta = "%+d" % ((b["tokens"] if b else 0) - (r["tokens"] if r else 0))
        print("| %s | %s | %s | %s | %s | %s | %s |" % ((b or r)["path"] + (" (added)" if not r else "") + ("" if b else " (removed)"), fmt(r["bytes"]) if r else "—", fmt(r["tokens"]) if r else "—", fmt(b["bytes"]) if b else "—", fmt(b["tokens"]) if b else "—", delta, fmt(b["budget"]) if b and b.get("budget") is not None else "—"))
    print("| alwaysOn.context (skill listing) | %s | %s | %s | %s | %+d | %s |" % (fmt(ref_ctx), fmt(tokens(ref_ctx)), fmt(ctx_bytes), fmt(always["context"]["tokens"]), always["context"]["tokens"] - tokens(ref_ctx), fmt(always["context"].get("budget", 0)) if not budget_error else "—"))
    print("| **total (bodies)** | %s | %s | %s | %s | %+d | |" % (fmt(tb), fmt(tt), fmt(nb), fmt(nt), nt - tt))
    sys.exit(0)

# human table
print("%-40s %9s %8s %8s %9s  %s" % ("body", "bytes", "tokens", "budget", "headroom", "status"))
for n, b in sorted(bodies.items(), key=lambda kv: -kv[1]["tokens"]):
    bud = b.get("budget"); status = "ok" if bud is not None and b["tokens"] <= bud else ("OVER" if bud is not None else "no budget")
    print("%-40s %9s %8s %8s %9s  %s" % (b["path"], fmt(b["bytes"]), fmt(b["tokens"]), fmt(bud) if bud is not None else "—", fmt(bud - b["tokens"]) if bud is not None else "—", status))
print("\n%-56s %9s %8s %8s %9s  %s" % ("reference", "bytes", "tokens", "budget", "headroom", "status"))
for p, r in sorted(refs.items(), key=lambda kv: -kv[1]["tokens"]):
    bud = r.get("budget"); status = "ok" if bud is not None and r["tokens"] <= bud else ("OVER" if bud is not None else "no budget")
    print("%-56s %9s %8s %8s %9s  %s" % (p, fmt(r["bytes"]), fmt(r["tokens"]), fmt(bud) if bud is not None else "—", fmt(bud - r["tokens"]) if bud is not None else "—", status))
print("\n%-32s %8s %8s %9s  %s" % ("composed path", "tokens", "budget", "headroom", "status"))
for name, path in sorted(composed_paths.items()):
    total, bud = path["tokens"], path["budget"]
    status = "ok" if total is not None and total <= bud else "OVER"
    print("%-32s %8s %8s %9s  %s" % (name, fmt(total) if total is not None else "—", fmt(bud), fmt(bud - total) if total is not None else "—", status))
print("\n%-40s %9s   (executed, not loaded)" % ("script", "bytes"))
for p, s in sorted(scripts.items()): print("%-40s %9s" % (p, fmt(s["bytes"])))
print("\nalwaysOn.context   %s bytes / %s tokens  budget %s — the skill listing every session loads; the session-start hook adds at most two lines of stdout, and only when it speaks" % (fmt(ctx_bytes), fmt(always["context"]["tokens"]), fmt(always["context"].get("budget", 0)) if not budget_error else "—"))
print("alwaysOn.executed  %s bytes — hooks/hooks.json + hooks/version-check.sh + hooks/session-gate.sh + hooks/session-runtime.py + hooks/presence.py + hooks/stop-gate.py + hooks/permission-request.py + hooks/run-watch.py + hooks/merge-guard.py + .claude-plugin/plugin.json: parsed or executed by the harness, never read as context" % fmt(executed_bytes))
print("\ntotals: %d bodies %s bytes / %s tokens; %d references %s tokens" % (len(bodies), fmt(sum(b["bytes"] for b in bodies.values())), fmt(sum(b["tokens"] for b in bodies.values())), len(refs), fmt(sum(r["tokens"] for r in refs.values()))))
for p in problems: print(p)
sys.exit(1 if problems else 0)
PY
