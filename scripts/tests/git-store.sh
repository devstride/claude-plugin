#!/bin/bash
# scripts/tests/git-store.sh — skills/build-item/scripts/git_store.py, which writes a receipt or a
# review ledger under the repository's .git/devstride folder for a session that cannot write there.
#
#   bash scripts/tests/git-store.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export PYTHONDONTWRITEBYTECODE=1
STORE="$ROOT/skills/build-item/scripts/git_store.py"
FAIL=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; FAIL=1; }

git -C "$WORK" init -q -b main repo
git -C "$WORK/repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
git -C "$WORK/repo" worktree add -q "$WORK/linked" -b other 2>/dev/null
COMMON="$(cd "$WORK/repo/.git" && pwd -P)"
printf '{"tree": "abc"}\n' > "$WORK/in.json"

out="$(cd "$WORK/repo" && python3 "$STORE" write verification/abc.json < "$WORK/in.json")"; rc=$?
[ $rc -eq 0 ] && [ "$(cat "$COMMON/devstride/verification/abc.json")" = '{"tree": "abc"}' ] \
  && ok "writes the file under .git/devstride, making the folders" || bad "write (rc=$rc)"
[ "$(cd "$(dirname "$out")" && pwd -P)/$(basename "$out")" = "$COMMON/devstride/verification/abc.json" ] \
  && ok "prints the absolute path it wrote" || bad "printed $out"
[ -z "$(git -C "$WORK/repo" status --porcelain)" ] && ok "the working tree stays clean" || bad "tree changed"

(cd "$WORK/linked" && python3 "$STORE" write reviews/x.md < "$WORK/in.json" >/dev/null)
[ -f "$COMMON/devstride/reviews/x.md" ] && ok "from a linked checkout it writes the folder every checkout shares" \
  || bad "linked checkout"

printf 'second\n' > "$WORK/in2.json"
(cd "$WORK/repo" && python3 "$STORE" write verification/abc.json < "$WORK/in2.json" >/dev/null)
[ "$(cat "$COMMON/devstride/verification/abc.json")" = "second" ] && ok "a second write replaces the file whole" \
  || bad "replace"
[ -z "$(ls -A "$COMMON/devstride/verification" | grep '^\.git-store-')" ] && ok "no temporary file is left behind" \
  || bad "temporary left"

for path in "../escape.json" "/abs.json" "a/../../b" "" "a//b" "./a"; do
  err="$(cd "$WORK/repo" && python3 "$STORE" write "$path" < "$WORK/in.json" 2>&1 >/dev/null)"; rc=$?
  [ $rc -eq 2 ] && case "$err" in git_store:*) true ;; *) false ;; esac \
    && ok "refuses $(printf %q "$path") with exit 2 and one line" || bad "path $path (rc=$rc)"
done
[ ! -e "$COMMON/escape.json" ] && ok "nothing is written outside the folder" || bad "escaped"

for path in "reviews/local-full/record.json" "reviews/local-full/x.md" "verification/abc.md" "verification/ABC.json" \
            "settings.json" "reviews/.hidden.md" "session/x.json" "verification/abc.json/x"; do
  err="$(cd "$WORK/repo" && python3 "$STORE" write "$path" < "$WORK/in.json" 2>&1 >/dev/null)"; rc=$?
  [ $rc -eq 2 ] && case "$err" in git_store:*) true ;; *) false ;; esac \
    && ok "refuses $path: only a receipt or a ledger is stored" || bad "name $path (rc=$rc)"
done
mkdir -p "$COMMON/devstride/reviews/local-full"; printf 'settled\n' > "$COMMON/devstride/reviews/local-full/r.json"
(cd "$WORK/repo" && python3 "$STORE" delete reviews/local-full/r.json >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && [ -f "$COMMON/devstride/reviews/local-full/r.json" ] && ok "a settled review record is never deleted" \
  || bad "deleted a settled record (rc=$rc)"

mkdir -p "$WORK/elsewhere"
mv "$COMMON/devstride/verification" "$WORK/verification-kept" && ln -s "$WORK/elsewhere" "$COMMON/devstride/verification"
(cd "$WORK/repo" && python3 "$STORE" write verification/abc.json < "$WORK/in.json" >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && [ ! -e "$WORK/elsewhere/abc.json" ] && ok "a linked folder on the way is refused, and nothing is written through it" \
  || bad "followed a linked folder (rc=$rc)"
rm "$COMMON/devstride/verification" && mv "$WORK/verification-kept" "$COMMON/devstride/verification"
printf 'outside\n' > "$WORK/elsewhere/target.md"
ln -s "$WORK/elsewhere/target.md" "$COMMON/devstride/reviews/linked.md"
(cd "$WORK/repo" && python3 "$STORE" write reviews/linked.md < "$WORK/in.json" >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && [ "$(cat "$WORK/elsewhere/target.md")" = "outside" ] && ok "a linked file is refused, and what it points at is untouched" \
  || bad "wrote through a linked file (rc=$rc)"
(cd "$WORK/repo" && python3 "$STORE" delete reviews/linked.md >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && [ -L "$COMMON/devstride/reviews/linked.md" ] && ok "delete refuses a linked file too" || bad "delete link (rc=$rc)"

mkdir -p "$WORK/plain"
(cd "$WORK/plain" && python3 "$STORE" write a.json < "$WORK/in.json" >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && ok "outside a repository: exit 2" || bad "outside a repository (rc=$rc)"
(cd "$WORK/repo" && python3 "$STORE" move a.json >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && ok "an unknown command: exit 2" || bad "unknown command (rc=$rc)"

(cd "$WORK/linked" && python3 "$STORE" delete verification/abc.json); rc=$?
[ $rc -eq 0 ] && [ ! -e "$COMMON/devstride/verification/abc.json" ] && ok "delete removes the file, from a linked checkout too" \
  || bad "delete (rc=$rc)"
(cd "$WORK/repo" && python3 "$STORE" delete verification/abc.json); rc=$?
[ $rc -eq 0 ] && ok "deleting a file already gone is not an error" || bad "delete gone (rc=$rc)"
err="$(cd "$WORK/repo" && python3 "$STORE" delete ../escape.json 2>&1)"; rc=$?
[ $rc -eq 2 ] && case "$err" in git_store:*) true ;; *) false ;; esac && ok "delete refuses a path outside the folder" \
  || bad "delete escape (rc=$rc)"
err="$(cd "$WORK/repo" && python3 "$STORE" delete verification 2>&1)"; rc=$?
[ $rc -eq 2 ] && [ -d "$COMMON/devstride/verification" ] && ok "delete refuses a folder and leaves it" || bad "delete folder (rc=$rc)"

[ $FAIL -eq 0 ] && echo "git-store: ok" || echo "git-store: FAIL"
exit $FAIL
