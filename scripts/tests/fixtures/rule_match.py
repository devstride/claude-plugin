#!/usr/bin/env python3
"""A maintainer's stand-in for how Claude Code matches its allow and deny rules, so a test can ask
whether a session would be let run a command without starting one. Not shipped behaviour: the
plugin never matches rules itself; `unattended.py probe --only deny-rules` proves the real thing.

What it follows, from Claude Code's documented rules and what the probe found:
- `Tool` alone matches every use of that tool; `Tool(pattern)` matches when the pattern does.
- In a Bash pattern `*` matches any text, spaces included; the rest is literal. A command is tried
  as written and with the shell's quotes read (`'+main'` is `+main`).
- A compound command is split on `&&`, `||`, `;` and `|`: it is allowed only when every part is,
  and a deny rule that matches any part refuses it. Deny always wins.
- A leading variable assignment is part of the command: an allow rule never skips past it.
- An Edit, Write or Read pattern is a path: `//x` is the absolute path `/x`, `~/x` the home
  folder's, `**` any run of folders, `*` one name.

    import rule_match
    rule_match.decide(allowed, denied, "Bash", "git push origin main")  # "allow", "deny" or "ask"
"""
import os
import re
import shlex


def _bash_regex(pattern):
    return re.compile("^" + ".*".join(re.escape(part) for part in pattern.split("*")) + "$", re.S)


def _parts(command):
    """The simple commands of a command line, split outside quotes on && || ; and |."""
    parts, word, quote, i = [], "", None, 0
    while i < len(command):
        ch = command[i]
        if quote:
            word += ch
            if ch == quote:
                quote = None
            elif ch == "\\" and quote == '"' and i + 1 < len(command):
                word += command[i + 1]
                i += 1
        elif ch in "'\"":
            quote = ch
            word += ch
        elif command.startswith(("&&", "||"), i):
            parts.append(word)
            word = ""
            i += 1
        elif ch in ";|\n":
            parts.append(word)
            word = ""
        else:
            word += ch
        i += 1
    parts.append(word)
    return [part.strip() for part in parts if part.strip()]


def _forms(part):
    forms = [part]
    try:
        forms.append(" ".join(shlex.split(part)))
    except ValueError:
        pass
    return forms


def _path_regex(pattern):
    if pattern.startswith("//"):
        pattern = pattern[1:]
    elif pattern.startswith("~/"):
        pattern = os.path.expanduser("~") + pattern[1:]
    out, rest = "", pattern
    while rest:
        if rest.startswith("**"):
            out, rest = out + ".*", rest[2:]
        elif rest.startswith("*"):
            out, rest = out + "[^/]*", rest[1:]
        else:
            out, rest = out + re.escape(rest[0]), rest[1:]
    return re.compile("^" + out + "$")


def _split(rule):
    found = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_]*)(?:\((.*)\))?", rule, re.S)
    return (found.group(1), found.group(2)) if found else (rule, None)


def matches(rule, tool, value=None):
    """Whether one rule matches one use of a tool (`value`: a Bash part, or a path)."""
    name, pattern = _split(rule)
    if name != tool:
        return False
    if pattern is None:
        return True
    if value is None:
        return False
    if tool == "Bash":
        regex = _bash_regex(pattern)
        return any(regex.match(form) for form in _forms(value))
    return bool(_path_regex(pattern).match(os.path.normpath(value)))


def decide(allowed, denied, tool, value=None):
    """"deny" when a deny rule matches any part, "allow" when every part is allowed, else "ask"."""
    parts = _parts(value) if tool == "Bash" and value is not None else [value]
    if any(matches(rule, tool, part) for rule in denied for part in parts):
        return "deny"
    if all(any(matches(rule, tool, part) for rule in allowed) for part in parts):
        return "allow"
    return "ask"

