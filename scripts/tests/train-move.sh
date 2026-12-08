#!/bin/bash
# scripts/tests/train-move.sh — skills/build-item/scripts/train_move.py, which moves a one-off's story
# branch off the release train onto the base branch and pushes that one ref with an explicit lease.
# A throwaway repository with a bare origin; no network.
#
#   bash scripts/tests/train-move.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
WORK="$(cd "$WORK" && pwd -P)"
export PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
printf '[user]\n\tname = t\n\temail = t@example.invalid\n[commit]\n\tgpgsign = false\n' > "$GIT_CONFIG_GLOBAL"
MOVE="$ROOT/skills/build-item/scripts/train_move.py"
FAIL=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; FAIL=1; }

git init -q --bare "$WORK/origin.git"
git init -q -b develop "$WORK/repo"
R="$WORK/repo"
g() { git -C "$R" "$@"; }
mkdir -p "$R/.claude"
cat > "$R/.claude/ds-config.json" <<'JSON'
{"baseBranch": "develop", "protectedBranches": ["release/*"], "releaseTrain": {"branch": "train/release"},
 "epicIntegrationBranches": {"pattern": "<prefix>/<YY-MM-DD>/epic-<epic-number>-<epic-title-slug>"}}
JSON
echo base > "$R/a.txt"; g add -A; g commit -q -m base
g remote add origin "$WORK/origin.git"; g push -q origin develop
g checkout -q -b train/release; echo train > "$R/train.txt"; g add -A; g commit -q -m "train work"; g push -q origin train/release
g checkout -q -b one/26-01-01/I20130-fix; echo fix > "$R/fix.txt"; g add -A; g commit -q -m "the fix"; g push -q origin one/26-01-01/I20130-fix
g checkout -q -b fresh/26-01-01/I20131-new train/release; echo new > "$R/new.txt"; g add -A; g commit -q -m "new work"
g checkout -q develop; echo moved-on > "$R/b.txt"; g add -A; g commit -q -m "develop moves"; g push -q origin develop

run() { OUT="$(cd "$R" && python3 "$MOVE" "$@" 2>&1)"; RC=$?; }

for head in develop Develop DEVELOP master train/release Train/Release release/26-01-01 me/26-01-01/epic-20130-thing me/26-01-01/plan-I20130-x me/26-01-01/release-train-26-01-01; do
  run --branch "$head" --base develop --train train/release
  [ "$RC" -eq 1 ] && case "$OUT" in "ERROR: "*"protected"*|"ERROR: "*"merge-only"*) true ;; *) false ;; esac \
    && ok "refuses $head: a protected or merge-only head is never moved" || bad "$head (rc=$RC out=$OUT)"
done

# the configured base branch is protected whatever --base names, and an unreadable config moves nothing
cp "$R/.claude/ds-config.json" "$WORK/config.json"
printf '{"baseBranch": "staging", "releaseTrain": {"branch": "train/release"}}\n' > "$R/.claude/ds-config.json"
run --branch staging --base develop --train train/release
[ "$RC" -eq 1 ] && case "$OUT" in "ERROR: staging is a protected branch"*) true ;; *) false ;; esac \
  && ok "refuses the configured base branch even when --base names another" || bad "configured base (rc=$RC out=$OUT)"
printf '{"baseBranch": ' > "$R/.claude/ds-config.json"
run --branch one/26-01-01/I20130-fix --base develop --train train/release
[ "$RC" -eq 1 ] && case "$OUT" in "ERROR: .claude/ds-config.json cannot be read"*) true ;; *) false ;; esac \
  && ok "an unreadable config is refused, never read as empty" || bad "unreadable config (rc=$RC out=$OUT)"
cp "$WORK/config.json" "$R/.claude/ds-config.json"

OLD="$(g rev-parse refs/remotes/origin/one/26-01-01/I20130-fix)"
run --branch one/26-01-01/I20130-fix --base develop --train train/release
NEW="$(git -C "$WORK/origin.git" rev-parse refs/heads/one/26-01-01/I20130-fix)"
[ "$RC" -eq 0 ] && [ "$OUT" = "MOVED one/26-01-01/I20130-fix ${OLD:0:12}..${NEW:0:12}" ] \
  && [ "$(git -C "$WORK/origin.git" rev-parse "$NEW^")" = "$(git -C "$WORK/origin.git" rev-parse refs/heads/develop)" ] \
  && ! git -C "$WORK/origin.git" cat-file -e "$NEW:train.txt" 2>/dev/null && git -C "$WORK/origin.git" cat-file -e "$NEW:fix.txt" \
  && ok "moves a pushed one-off onto the base, its own commit only, and pushes it with a lease" || bad "move (rc=$RC out=$OUT)"

run --branch fresh/26-01-01/I20131-new --base develop --train train/release
NEW="$(git -C "$WORK/origin.git" rev-parse refs/heads/fresh/26-01-01/I20131-new 2>/dev/null)"
[ "$RC" -eq 0 ] && case "$OUT" in "MOVED fresh/26-01-01/I20131-new none.."*) true ;; *) false ;; esac \
  && [ "$(git -C "$WORK/origin.git" rev-parse "$NEW^")" = "$(git -C "$WORK/origin.git" rev-parse refs/heads/develop)" ] \
  && ok "a branch never pushed is pushed plainly once moved" || bad "first push (rc=$RC out=$OUT)"

# a lease that no longer holds: origin moved since the branch was read is never overwritten
g checkout -q -b lease/26-01-01/I20110-x train/release; echo x > "$R/x.txt"; g add -A; g commit -q -m x; g push -q origin lease/26-01-01/I20110-x
git clone -q "$WORK/origin.git" "$WORK/other" 2>/dev/null; git -C "$WORK/other" checkout -q lease/26-01-01/I20110-x
echo y > "$WORK/other/y.txt"; git -C "$WORK/other" add -A; git -C "$WORK/other" commit -q -m y; git -C "$WORK/other" push -q origin lease/26-01-01/I20110-x
THEIRS="$(git -C "$WORK/origin.git" rev-parse refs/heads/lease/26-01-01/I20110-x)"
g checkout -q develop
run --branch lease/26-01-01/I20110-x --base develop --train train/release
[ "$RC" -eq 1 ] && case "$OUT" in "ERROR: origin's lease/26-01-01/I20110-x holds commits"*) true ;; *) false ;; esac \
  && [ "$(git -C "$WORK/origin.git" rev-parse refs/heads/lease/26-01-01/I20110-x)" = "$THEIRS" ] \
  && ok "a branch another machine pushed to since is refused, never pushed over" || bad "lease (rc=$RC out=$OUT)"

# a push the remote refuses (origin moved after this checkout last read it: here its fetch is narrowed so
# the move's own fetch cannot see the new tip): the lease holds, and the branch is put back
g checkout -q -b race/26-01-01/I20101-r train/release; echo r > "$R/r.txt"; g add -A; g commit -q -m r; g push -q origin race/26-01-01/I20101-r
BEFORE_LOCAL="$(g rev-parse race/26-01-01/I20101-r)"
git -C "$WORK/other" fetch -q origin; git -C "$WORK/other" checkout -q -b race/26-01-01/I20101-r origin/race/26-01-01/I20101-r
echo s > "$WORK/other/s.txt"; git -C "$WORK/other" add -A; git -C "$WORK/other" commit -q -m s; git -C "$WORK/other" push -q origin race/26-01-01/I20101-r
g config --replace-all remote.origin.fetch '+refs/heads/develop:refs/remotes/origin/develop'
g config --add remote.origin.fetch '+refs/heads/train/release:refs/remotes/origin/train/release'
g checkout -q develop
run --branch race/26-01-01/I20101-r --base develop --train train/release
THEIRS="$(git -C "$WORK/origin.git" rev-parse refs/heads/race/26-01-01/I20101-r)"
[ "$RC" -eq 1 ] && case "$OUT" in "ERROR: git push failed"*"back where it was"*) true ;; *) false ;; esac \
  && [ "$THEIRS" = "$(git -C "$WORK/other" rev-parse HEAD)" ] && [ "$(g rev-parse race/26-01-01/I20101-r)" = "$BEFORE_LOCAL" ] \
  && ok "the lease refuses a branch origin moved since this checkout read it, and the branch is put back" || bad "race (rc=$RC out=$OUT)"
g config --replace-all remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'

# a rebase git refuses for another reason is an error, not a conflict
g checkout -q -b dirty/26-01-01/I20102-d train/release; echo d > "$R/d.txt"; g add -A; g commit -q -m d
echo changed > "$R/a.txt"
run --branch dirty/26-01-01/I20102-d --base develop --train train/release
[ "$RC" -eq 1 ] && case "$OUT" in "ERROR: git rebase failed"*) true ;; *) false ;; esac \
  && ok "a rebase refused for local changes is an ERROR, never a CONFLICT" || bad "dirty (rc=$RC out=$OUT)"
g checkout -q -- a.txt; g checkout -q develop

g checkout -q -b clash/26-01-01/I20111-c train/release; echo clash > "$R/b.txt"; g add -A; g commit -q -m clash; g push -q origin clash/26-01-01/I20111-c
BEFORE="$(git -C "$WORK/origin.git" rev-parse refs/heads/clash/26-01-01/I20111-c)"
g checkout -q develop
run --branch clash/26-01-01/I20111-c --base develop --train train/release
[ "$RC" -eq 2 ] && case "$OUT" in "CONFLICT clash/26-01-01/I20111-c"*) true ;; *) false ;; esac \
  && [ ! -d "$R/.git/rebase-merge" ] && [ ! -d "$R/.git/rebase-apply" ] \
  && [ "$(git -C "$WORK/origin.git" rev-parse refs/heads/clash/26-01-01/I20111-c)" = "$BEFORE" ] \
  && ok "a conflict aborts the rebase, pushes nothing and exits 2" || bad "conflict (rc=$RC out=$OUT)"

# a rebase already paused in this checkout is never aborted by a move of another branch
g checkout -q -b paused/26-01-01/I20103-p train/release; echo paused > "$R/b.txt"; g add -A; g commit -q -m paused
g rebase -q develop >/dev/null 2>&1
run --branch one/26-01-01/I20130-fix --base develop --train train/release
[ "$RC" -eq 1 ] && case "$OUT" in "ERROR: a rebase is already paused"*) true ;; *) false ;; esac && [ -d "$R/.git/rebase-merge" -o -d "$R/.git/rebase-apply" ] \
  && ok "a paused rebase is left for a person, never aborted" || bad "paused (rc=$RC out=$OUT)"
g rebase --abort >/dev/null 2>&1; g checkout -q develop

# a machine with rebase.updateRefs on: only the story branch moves, never another local branch
g checkout -q -b stack/26-01-01/I20104-s train/release; echo s1 > "$R/s1.txt"; g add -A; g commit -q -m s1
g branch side/26-01-01/I20100-side; echo s2 > "$R/s2.txt"; g add -A; g commit -q -m s2
SIDE="$(g rev-parse side/26-01-01/I20100-side)"
g config rebase.updateRefs true; g checkout -q develop
run --branch stack/26-01-01/I20104-s --base develop --train train/release
[ "$RC" -eq 0 ] && [ "$(g rev-parse side/26-01-01/I20100-side)" = "$SIDE" ] \
  && ok "with rebase.updateRefs on, another local branch on the story's commits stays where it was" || bad "updateRefs (rc=$RC out=$OUT)"
g config --unset rebase.updateRefs; g checkout -q develop

for name in "--exec=touch $WORK/pwned" "-x touch $WORK/pwned" "no such branch" "gone/26-01-01/I20112-none"; do
  run "--branch=$name" --base develop --train train/release
  [ "$RC" -eq 1 ] && case "$OUT" in "ERROR: "*) true ;; *) false ;; esac && [ ! -e "$WORK/pwned" ] \
    && ok "refuses --branch '$name': an option or a name that is not a local branch never reaches git" || bad "name $name (rc=$RC out=$OUT)"
done
run --branch one/26-01-01/I20130-fix "--base=--exec=touch $WORK/pwned" --train train/release
[ "$RC" -eq 1 ] && [ ! -e "$WORK/pwned" ] && ok "refuses a base that reads as an option" || bad "base option (rc=$RC out=$OUT)"

run --branch only
[ "$RC" -eq 1 ] && case "$OUT" in "ERROR: usage"*) true ;; *) false ;; esac && ok "a missing argument is a usage error" || bad "usage (rc=$RC out=$OUT)"

[ $FAIL -eq 0 ] && echo "train-move: ok" || echo "train-move: FAIL"
exit $FAIL
