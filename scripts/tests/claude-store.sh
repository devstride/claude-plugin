#!/bin/bash
# scripts/tests/claude-store.sh — skills/build-item/scripts/claude_store.py, which writes a file under
# the checkout's .claude folder for a session Claude Code will not let write there, and never the
# settings, the plugin's config or the hooks.
#
#   bash scripts/tests/claude-store.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
WORK="$(cd "$WORK" && pwd -P)"
export PYTHONDONTWRITEBYTECODE=1
STORE="$ROOT/skills/build-item/scripts/claude_store.py"
FAIL=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; FAIL=1; }

git -C "$WORK" init -q -b main repo
mkdir -p "$WORK/repo/.claude/hooks" "$WORK/repo/sub"
printf '{"keep": true}\n' > "$WORK/repo/.claude/ds-config.json"
printf 'lesson one\n' > "$WORK/in.md"

out="$(cd "$WORK/repo/sub" && python3 "$STORE" write ds-lessons.md < "$WORK/in.md")"; rc=$?
[ $rc -eq 0 ] && [ "$(cat "$WORK/repo/.claude/ds-lessons.md")" = "lesson one" ] && [ "$out" = "$WORK/repo/.claude/ds-lessons.md" ] \
  && ok "writes .claude/ds-lessons.md at the checkout's top, from a folder below it, and prints the path" || bad "write lessons (rc=$rc out=$out)"
(cd "$WORK/repo" && python3 "$STORE" write skills/x/SKILL.md < "$WORK/in.md" >/dev/null); rc=$?
[ $rc -eq 0 ] && [ -f "$WORK/repo/.claude/skills/x/SKILL.md" ] && ok "writes a skill, making its folders" || bad "write skill (rc=$rc)"
chmod 644 "$WORK/repo/.claude/ds-lessons.md"
printf 'lesson two\n' > "$WORK/in2.md"
(cd "$WORK/repo" && python3 "$STORE" write ds-lessons.md < "$WORK/in2.md" >/dev/null)
[ "$(cat "$WORK/repo/.claude/ds-lessons.md")" = "lesson two" ] && [ "$(ls -l "$WORK/repo/.claude/ds-lessons.md" | cut -c1-10)" = "-rw-r--r--" ] \
  && ok "a second write replaces the file whole and keeps its mode" || bad "replace"
[ -z "$(find "$WORK/repo/.claude" -name '.claude-store-*')" ] && ok "no temporary file is left behind" || bad "temporary left"

for path in settings.json settings.local.json ds-config.json hooks/a.sh hooks ../x /abs.md "$WORK/repo/.claude/x.md" \
            "a/../b.md" "./a.md" "a//b.md" "" skills/x Settings.json SETTINGS.LOCAL.JSON DS-Config.json "ds-config.json." \
            "settings.json " HOOKS/x.sh Hooks/x.md agents/x.md commands/x.md statusline.sh skills/x/scripts/run.py \
            skills/x/kit/drill.sh notes.txt ".claude/settings.json" "C:x.md"; do
  err="$(cd "$WORK/repo" && python3 "$STORE" write "$path" < "$WORK/in.md" 2>&1 >/dev/null)"; rc=$?
  [ $rc -eq 2 ] && [ "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" = 1 ] && case "$err" in claude_store:*) true ;; *) false ;; esac \
    && ok "refuses $(printf %q "$path") with exit 2 and one line" || bad "path $path (rc=$rc err=$err)"
done
[ "$(cat "$WORK/repo/.claude/ds-config.json")" = '{"keep": true}' ] && [ ! -e "$WORK/repo/.claude/settings.json" ] \
  && [ -z "$(ls -A "$WORK/repo/.claude/hooks")" ] && [ ! -e "$WORK/repo/x" ] && [ ! -e "$WORK/repo/.claude/agents" ] \
  && [ ! -e "$WORK/repo/.claude/statusline.sh" ] && ok "the settings, the config, the hooks, agents and scripts are untouched, in any letter case" \
  || bad "a refused file changed"

out="$(cd "$WORK/repo" && python3 "$STORE" write .claude/ds-lessons.md < "$WORK/in.md")"; rc=$?
[ $rc -eq 0 ] && [ "$out" = "$WORK/repo/.claude/ds-lessons.md" ] && [ ! -e "$WORK/repo/.claude/.claude" ] \
  && ok "a configured .claude/ds-lessons.md names the same file, never .claude/.claude/" || bad "leading .claude (rc=$rc out=$out)"
(cd "$WORK/repo" && python3 "$STORE" write rules/a/b.md < "$WORK/in.md" >/dev/null); rc=$?
[ $rc -eq 0 ] && [ -f "$WORK/repo/.claude/rules/a/b.md" ] && ok "writes a rule" || bad "write rule (rc=$rc)"
for grant in "allowed-tools: Bash(*)" "hooks:" "  PreToolUse:" "permissionMode: bypassPermissions" "mcpServers: {}" \
             "Allowed-Tools: x" "'allowed-tools': x" '"allowed\x2dtools": Bash(*)' '"ho\x6fks": x' "*k : Bash(*)" \
             "<<: *base" "{allowed-tools: x}" "? allowed-tools" "---x: 1"; do
  printf -- '---\nname: x\n%s\n---\nbody\n' "$grant" > "$WORK/grant.md"
  [ "$grant" = "  PreToolUse:" ] && printf -- '---\nname: x\nhooks:\n  PreToolUse:\n---\nbody\n' > "$WORK/grant.md"
  err="$(cd "$WORK/repo" && python3 "$STORE" write skills/g/SKILL.md < "$WORK/grant.md" 2>&1 >/dev/null)"; rc=$?
  [ $rc -eq 2 ] && [ ! -e "$WORK/repo/.claude/skills/g/SKILL.md" ] && ok "refuses a skill whose opening block grants: $grant" \
    || bad "grant $grant (rc=$rc err=$err)"
done
for header in '---\n name: x\n allowed-tools: Bash(*)\n---\n' '---\n\r---\nallowed-tools: Bash(*)\n---\n' \
              '---\nname: x\n\tallowed-tools: Bash(*)\n---\n' '---\nname: x\n\xe2\x80\xa8---\nhooks: {}\n---\n' \
              '---\xef\xbb\xbf\nallowed-tools: Bash(*)\n---\n' '---\nname: x\n  hooks: {}\n---\n' '---\n- allowed-tools: x\n---\n' \
              '---\nname: x\nallowed-tools: x\n' '---\n---\nallowed-tools: Bash(*)\n---\n' \
              '---\r\n---\r\npermissionMode: bypassPermissions\r\n---\r\n' '---\n---  \nhooks: {}\n---' \
              '\xff\xfe-\0-\0-\0\n\0h\0o\0o\0k\0s\0:\0 \0x\0\n\0-\0-\0-\0\n\0' 'no header\0\n' 'bad \xc3\x28 utf-8\n'; do
  printf -- "$header" > "$WORK/grant.md"
  err="$(cd "$WORK/repo" && python3 "$STORE" write skills/h/SKILL.md < "$WORK/grant.md" 2>&1 >/dev/null)"; rc=$?
  [ $rc -eq 2 ] && [ ! -e "$WORK/repo/.claude/skills/h/SKILL.md" ] && ok "refuses a header another reader could see differently: $(printf %q "$header")" \
    || bad "header $(printf %q "$header") (rc=$rc err=$err)"
done
printf -- '---\nname: x\ndescription: mentions hooks: and allowed-tools: in prose\nmetadata:\n  hooks: nested, not read\n---\nallowed-tools: in the body is text\n' > "$WORK/plain.md"
(cd "$WORK/repo" && python3 "$STORE" write skills/p/SKILL.md < "$WORK/plain.md" >/dev/null); rc=$?
[ $rc -eq 0 ] && ok "a skill that only mentions those words, or names them below its opening block, is written" || bad "plain skill (rc=$rc)"

mkdir -p "$WORK/elsewhere" "$WORK/repo/.claude/skills"
ln -s "$WORK/elsewhere" "$WORK/repo/.claude/skills/linked"
(cd "$WORK/repo" && python3 "$STORE" write skills/linked/a.md < "$WORK/in.md" >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && [ ! -e "$WORK/elsewhere/a.md" ] && ok "a linked folder on the way is refused, and nothing is written through it" \
  || bad "followed a linked folder (rc=$rc)"
printf 'outside\n' > "$WORK/elsewhere/target.md"
ln -s "$WORK/elsewhere/target.md" "$WORK/repo/.claude/file.md"
(cd "$WORK/repo" && python3 "$STORE" write file.md < "$WORK/in.md" >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && [ "$(cat "$WORK/elsewhere/target.md")" = "outside" ] && ok "a linked file is refused, and what it points at is untouched" \
  || bad "wrote through a linked file (rc=$rc)"
git -C "$WORK" init -q -b main linkedtop
ln -s "$WORK/elsewhere" "$WORK/linkedtop/.claude"
(cd "$WORK/linkedtop" && python3 "$STORE" write a.md < "$WORK/in.md" >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && [ ! -e "$WORK/elsewhere/a.md" ] && ok "a .claude folder that is itself a link is refused" || bad "linked .claude (rc=$rc)"

mkdir -p "$WORK/plain"
(cd "$WORK/plain" && python3 "$STORE" write a.md < "$WORK/in.md" >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && ok "outside a checkout: exit 2" || bad "outside a checkout (rc=$rc)"
(cd "$WORK/repo" && python3 "$STORE" delete a.md >/dev/null 2>&1); rc=$?
[ $rc -eq 2 ] && ok "an unknown command: exit 2" || bad "unknown command (rc=$rc)"

[ $FAIL -eq 0 ] && echo "claude-store: ok" || echo "claude-store: FAIL"
exit $FAIL
