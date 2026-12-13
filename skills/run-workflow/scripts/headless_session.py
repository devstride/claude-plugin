#!/usr/bin/env python3
"""One headless Claude Code session, driven over its input and output.

The one place that builds a `claude -p` command line and touches the child's pipes. It knows
nothing about DevStride or workflows: unattended.py uses it to run a workflow with nobody at the
terminal, and its probe uses it to prove each control. Standard library only.

    from headless_session import HeadlessSession
    session = HeadlessSession(cwd, allowed_tools=["Edit"], denied_tools=["Bash(git push --force *)"], max_turns=5,
                              max_budget_usd=1)
    session.start(); session.send("Reply ok.")
    for event in session.events(timeout=60): ...
    session.end()
"""
import importlib.util
import io
import json
import os
import queue
import subprocess
import sys
import tempfile
import threading
import uuid

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
HELPERS = os.path.join(os.path.dirname(os.path.dirname(HERE)), "build-item/scripts")  # the skill beside this one
PROMPTS = ("none", "host")
_PORTABLE = None
_END = object()


def portable():
    """The plugin's cross-platform helper, loaded once by file path."""
    global _PORTABLE
    if _PORTABLE is None:
        spec = importlib.util.spec_from_file_location("devstride_portable", os.path.join(HELPERS, "portable.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        _PORTABLE = module
    return _PORTABLE


class SessionClosed(Exception):
    """The child's input is closed: it has exited, or end() closed it."""


def _unsafe(text):
    return not isinstance(text, str) or text.startswith("-") or any(ord(c) < 32 or ord(c) == 127 for c in text)


class HeadlessSession:
    def __init__(self, cwd, *, session_id=None, name=None, allowed_tools=(), denied_tools=(), max_turns=None,
                 max_budget_usd=None, model=None, effort=None, prompts="none", answer_schema=None,
                 append_system_prompt=None, resume=None, plugin_dir=None, extra_args=(),
                 env=None, claude="claude"):
        if prompts not in PROMPTS:
            raise ValueError("prompts must be one of %s" % ", ".join(PROMPTS))
        for label, value in [("allow rule", rule) for rule in allowed_tools] + [("deny rule", rule) for rule in denied_tools]:
            if _unsafe(value) or not value:
                raise ValueError("a %s must not start with - or hold a control character" % label)
        for label, value in (("name", name), ("model", model), ("effort", effort), ("session id", session_id),
                             ("resume", resume)):
            if value is not None and (_unsafe(value) or not value):
                raise ValueError("a %s must not start with - or hold a control character" % label)
        for label, value in (("turn limit", max_turns), ("spend limit", max_budget_usd)):
            if value is not None and (isinstance(value, bool) or not isinstance(value, (int, float)) or value <= 0):
                raise ValueError("a %s must be a positive number" % label)
        self.cwd = cwd
        self.session_id = resume or session_id or str(uuid.uuid4())
        self.name = name
        self.allowed_tools = list(allowed_tools)
        self.denied_tools = list(denied_tools)
        self.max_turns, self.max_budget_usd = max_turns, max_budget_usd
        self.model, self.effort, self.prompts = model, effort, prompts
        self.answer_schema, self.append_system_prompt = answer_schema, append_system_prompt
        self.resume, self.plugin_dir = resume, plugin_dir
        self.extra_args = list(extra_args)
        self.env = env
        self.claude = claude
        self.init = None
        self.pid = None
        self.returncode = None
        self._process = None
        self._queue = queue.Queue()
        self._errors = None
        self._closed = False
        self._done = False
        self._requests = 0
        self._writing = threading.Lock()  # one message at a time: several threads may write

    def command(self):
        """The argument list, program first. A value is always `--flag=value`, so a value is never
        read as another flag; --disallowedTools and --allowedTools take many values, so they are last,
        the deny rules first (a deny rule wins over any allow rule, wherever it is set)."""
        args = [self.claude, "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose"]
        if self.prompts == "host":
            args += ["--permission-prompts", "host", "--permission-prompt-tool", "stdio"]
        else:
            args += ["--permission-prompts", "none", "--permission-mode", "manual"]
        args.append(("--resume=%s" if self.resume else "--session-id=%s") % self.session_id)
        if self.name:
            args.append("--name=%s" % self.name)
        for flag, value in (("--max-turns", self.max_turns), ("--max-budget-usd", self.max_budget_usd),
                            ("--model", self.model), ("--effort", self.effort)):
            if value is not None:
                args.append("%s=%s" % (flag, value))
        if self.answer_schema is not None:
            schema = self.answer_schema if isinstance(self.answer_schema, str) else json.dumps(self.answer_schema)
            args.append("--json-schema=%s" % schema)
        if self.append_system_prompt:
            args.append("--append-system-prompt=%s" % self.append_system_prompt)
        if self.plugin_dir:
            args.append("--plugin-dir=%s" % self.plugin_dir)
        args += self.extra_args
        if self.denied_tools:
            args += ["--disallowedTools"] + self.denied_tools
        if self.allowed_tools:
            args += ["--allowedTools"] + self.allowed_tools
        return args

    def start(self):
        """Start the process; returns once it is running."""
        tool = portable()
        if os.path.isabs(self.claude):
            program = self.claude
        elif self.claude == "claude":
            program, reason = tool.native_claude()  # never npm's claude.cmd on Windows
            if not program:
                raise FileNotFoundError(reason)
        else:
            program = tool.which(self.claude)
        if not program:
            raise FileNotFoundError("%s is not on the search path" % self.claude)
        args = self.command()
        args[0] = program
        self._errors = tempfile.TemporaryFile()
        self._process = subprocess.Popen(
            args, cwd=self.cwd, env=self.env, bufsize=0, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=self._errors, **tool.group())
        self.pid = self._process.pid
        threading.Thread(target=self._read, daemon=True).start()
        return self

    def _read(self):
        try:
            for raw in io.BufferedReader(self._process.stdout, 65536):  # the pipes are unbuffered; reading need not be
                try:
                    event = json.loads(raw.decode("utf-8", "replace"))
                except ValueError:
                    continue
                if not isinstance(event, dict):
                    continue
                if self.init is None and event.get("type") == "system" and event.get("subtype") == "init":
                    self.init = event
                self._queue.put(event)
        except (OSError, ValueError):
            pass
        finally:
            self._queue.put(_END)

    def events(self, timeout=None):
        """Each event as it comes; None after `timeout` quiet seconds (the caller decides whether to
        go on reading); ends when the child's output closes."""
        while not self._done:
            try:
                event = self._next(timeout)
            except queue.Empty:
                yield None
                continue
            if event is _END:
                self._done = True
                self._reap(wait=5)
                return
            yield event

    def _next(self, timeout):
        """The next event, waiting at most `timeout` seconds (None: as long as it takes), in slices of
        0.2 seconds: on Windows a wait on the queue is never woken by a signal, so a stop raised for
        this process would otherwise wait out the whole timeout."""
        import time
        deadline = None if timeout is None else time.monotonic() + timeout
        while True:
            left = None if deadline is None else deadline - time.monotonic()
            if left is not None and left <= 0:
                raise queue.Empty
            try:
                return self._queue.get(timeout=0.2 if left is None else min(0.2, left))
            except queue.Empty:
                continue

    def _write(self, message):
        if self._closed or self._process is None:
            raise SessionClosed("the session's input is closed")
        try:
            with self._writing:  # unbuffered: nothing is left behind
                self._process.stdin.write((json.dumps(message) + "\n").encode("utf-8"))
        except (BrokenPipeError, OSError, ValueError) as error:
            self._closed = True
            raise SessionClosed("the session's input is closed") from error

    def send(self, text):
        """One user message."""
        self._write({"type": "user", "message": {"role": "user", "content": text}})

    def _request_id(self):
        self._requests += 1
        return "req_%d_%s" % (self._requests, uuid.uuid4().hex[:8])

    def interrupt(self, wait=5):
        """Interrupt the turn over the input; True when the session acknowledged it within `wait`
        seconds. Events read while waiting are put back, in order, for events()."""
        request_id = self._request_id()
        self._write({"type": "control_request", "request_id": request_id, "request": {"subtype": "interrupt"}})
        import time
        deadline = time.monotonic() + wait
        held, acknowledged = [], False
        while time.monotonic() < deadline:
            try:
                event = self._next(max(0.05, deadline - time.monotonic()))
            except queue.Empty:
                break
            held.append(event)
            if event is _END:
                break
            response = event.get("response") if event.get("type") == "control_response" else None
            if isinstance(response, dict) and response.get("request_id") == request_id:
                acknowledged = True
                break
        rest = []
        while True:
            try:
                rest.append(self._queue.get_nowait())
            except queue.Empty:
                break
        for event in held + rest:
            self._queue.put(event)
        return acknowledged

    def ask_interrupt(self, request_id):
        """Ask over the input for the turn to be interrupted, and return at once: the caller reads the
        answer, a control_response naming `request_id`, from events() itself."""
        self._write({"type": "control_request", "request_id": request_id, "request": {"subtype": "interrupt"}})

    def signal_interrupt(self):
        """The interrupt signal, which ends the turn; False where there is none (Windows) or the
        process is gone."""
        if portable().IS_WINDOWS or self._process is None or self._process.poll() is not None:
            return False
        import signal
        try:
            os.kill(self._process.pid, signal.SIGINT)
            return True
        except OSError:
            return False

    def respond(self, request_id, response):
        """Answer a request the session raised (a routed prompt)."""
        self._write({"type": "control_response",
                     "response": {"subtype": "success", "request_id": request_id, "response": response}})

    def end(self, now=False, grace=10, patience=300):
        """Close the input and wait for the turn in progress to end, at most `patience` seconds; with
        `now`, ask the process to end, then stop the whole tree after `grace` seconds. The exit code."""
        process = self._process
        if process is None:
            return None
        if now and process.poll() is None:
            portable().terminate(process.pid)  # before the input closes: a child may exit on that alone
        if not self._closed:
            self._closed = True
            try:
                process.stdin.close()
            except OSError:
                pass
        try:
            process.wait(timeout=grace if now else patience)
        except subprocess.TimeoutExpired:
            portable().kill_tree(process)
            process.wait()
        self._reap()
        return self.returncode

    def _reap(self, wait=0):
        """Keep the exit code. A child whose output or input has closed is ending but may not have
        exited yet, so `wait` gives it that many seconds first."""
        if self._process is None:
            return
        if wait and self._process.poll() is None:
            try:
                self._process.wait(timeout=wait)
            except subprocess.TimeoutExpired:
                pass
        if self._process.poll() is not None:
            self.returncode = self._process.returncode

    def error_text(self, limit=2000):
        """The tail of the child's error output."""
        if self._errors is None:
            return ""
        try:
            self._errors.flush()
            size = self._errors.seek(0, os.SEEK_END)
            self._errors.seek(max(0, size - limit))
            return self._errors.read().decode("utf-8", "replace")
        except (OSError, ValueError):
            return ""


def main(argv):
    print(__doc__.strip().splitlines()[0], file=sys.stderr)
    print("usage: imported by unattended.py; it has no command of its own", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
