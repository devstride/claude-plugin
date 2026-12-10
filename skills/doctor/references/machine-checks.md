---
load: contract
---
# Doctor's machine checks — Python, Windows, the hooks and the Claude Code version

Four checks of doctor's plugin section, each reported on its own line.

- **Python 3** — the hooks and every script need it. `python3 --version` answering 3.8+ passes;
  on Windows so does `py -3 --version` or `python --version` (the hooks find those; the Microsoft
  Store's `python3` placeholder is not Python). None → FAIL: install Python 3 (Windows: from
  python.org, never the Store), then start Claude Code again.
- **Windows only** (the session's platform is Windows; N/A elsewhere) — Git for Windows found
  (`git --version`, Git Bash at its install path or on `PATH`, and the session able to run its
  Bash tool) else FAIL: the hooks are bash lines, so without it live
  status, a Fleet stop and the merge guard are off; install it and start again. A checkout under a
  OneDrive folder → WARN: move it to a local folder such as `C:\src`.
- **Hooks ran in this session** — the session-start hook writes this session's record,
  `${XDG_CACHE_HOME:-$HOME/.cache}/devstride-plugin/sessions/$CLAUDE_CODE_SESSION_ID.json`. The
  file missing → FAIL: the plugin's hooks never ran here (no Python 3; on Windows no Git for
  Windows; or hooks switched off by policy). `CLAUDE_CODE_SESSION_ID` unset → not checked, said so.
- **Claude Code version** — `claude --version` at or above 2.1.251 (on Windows 2.1.309), the
  minimums the plugin's README states, else WARN: run `claude update` (a WinGet install: `winget upgrade Anthropic.ClaudeCode`), then start
  a new session.

## Cited by

- `skills/doctor/SKILL.md` §2 (the plugin install checks)
