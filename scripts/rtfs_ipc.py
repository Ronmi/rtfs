"""Static list of the shell's IPC interface, read from the IpcHandler blocks in shell/*.qml.

Every function and signal directly inside an IpcHandler carries an annotation in the comment
block right above it:

    // @ipc public: <description shown by rtfsctl --help>
    // @ipc internal: <why it is not for other programs>

rtfsctl lists only public entries; scripts/ipc-lint fails on missing or malformed annotations.
The parser is line based and relies on the formatting qmlformat produces (one declaration per
line, the opening brace of a function on its own line); ipc-lint cross-checks it against the
running instance's `qs ipc show` so a parser miss cannot go unnoticed.

Usage: `from rtfs_ipc import load` then `entries, errors = load()`.
"""

import os
import re
import subprocess
from dataclasses import dataclass, field

# scripts/ and shell/ are siblings both in the repo and in /usr/share/rtfs.
ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
SHELL_DIR = os.path.join(ROOT, "shell")

HANDLER = re.compile(r"^\s*IpcHandler\s*\{")
TARGET = re.compile(r'^\s*target\s*:\s*"([^"]*)"')
FUNCTION = re.compile(r"^\s*function\s+(\w+)\s*\(([^)]*)\)\s*(?::\s*(\w+))?")
SIGNAL = re.compile(r"^\s*signal\s+(\w+)\s*(?:\(([^)]*)\))?")
ANNOTATION = re.compile(r"^\s*//\s*@ipc\s+(public|internal)\s*:\s*(\S.*?)\s*$")
# Anything mentioning @ipc that ANNOTATION rejects is a typo, never a plain comment.
MENTION = re.compile(r"@ipc\b")
# Types `qs ipc` can pass (QuickShell 0.3.2 IpcHandler docs).
ARG_TYPES = {"string", "int", "bool", "real", "color"}
RETURN_TYPES = ARG_TYPES | {"void"}


@dataclass
class Entry:
    path: str  # relative to the project root
    line: int
    target: str
    kind: str  # "function" | "signal"
    name: str
    params: list = field(default_factory=list)  # [(name, type)]
    returns: str = ""  # functions only
    visibility: str = ""  # "public" | "internal" | "" (missing)
    desc: str = ""

    def signature(self):
        """Same spelling as `qs ipc show`."""
        args = ", ".join(f"{n}: {t}" for n, t in self.params)
        if self.kind == "function":
            return f"function {self.name}({args}): {self.returns}"
        return f"signal {self.name}({args})"


def brace_delta(line):
    """Net { minus } on a line, ignoring string literals and // comments."""
    delta = 0
    quote = None
    i = 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\":
                i += 1
            elif c == quote:
                quote = None
        elif c in "\"'`":
            quote = c
        elif c == "/" and line[i + 1:i + 2] == "/":
            break
        elif c == "{":
            delta += 1
        elif c == "}":
            delta -= 1
        i += 1
    return delta


def parse_params(text):
    params = []
    for part in filter(None, (p.strip() for p in text.split(","))):
        name, _, typ = (s.strip() for s in part.partition(":"))
        params.append((name, typ))
    return params


def parse_file(rel, text, entries, errors):
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        if not HANDLER.match(lines[i]):
            i += 1
            continue
        start = i
        depth = brace_delta(lines[i])
        target = None
        found = []
        comments = []  # contiguous // lines right above the current line, inside the handler
        i += 1
        while i < len(lines) and depth > 0:
            line = lines[i]
            stripped = line.strip()
            if depth == 1:
                m_t, m_f, m_s = TARGET.match(line), FUNCTION.match(line), SIGNAL.match(line)
                if m_t:
                    target = m_t.group(1)
                if m_f or m_s:
                    m = m_f or m_s
                    e = Entry(rel, i + 1, "", "function" if m_f else "signal", m.group(1),
                              parse_params(m.group(2) or ""), (m_f.group(3) or "") if m_f else "")
                    for c in comments:
                        a = ANNOTATION.match(c[1])
                        if a:
                            if e.visibility:
                                errors.append(f"{rel}:{c[0]}: more than one @ipc annotation for {e.name}")
                            e.visibility, e.desc = a.group(1), a.group(2)
                    found.append(e)
                if stripped.startswith("//"):
                    comments.append((i + 1, line))
                else:
                    comments = []
                if MENTION.search(line) and not ANNOTATION.match(line):
                    errors.append(f"{rel}:{i + 1}: malformed annotation, expected "
                                  f"'// @ipc public: …' or '// @ipc internal: …'")
            depth += brace_delta(line)
            i += 1
        if target is None:
            errors.append(f"{rel}:{start + 1}: IpcHandler without a literal target")
            continue
        for e in found:
            e.target = target
            where = f"{rel}:{e.line}: {target}.{e.name}"
            if not e.visibility:
                errors.append(f"{where}: missing '// @ipc public: …' or '// @ipc internal: …' above it")
            for n, t in e.params:
                if t not in ARG_TYPES:
                    errors.append(f"{where}: parameter '{n}' needs one of the types {sorted(ARG_TYPES)}")
            if e.kind == "function" and e.returns not in RETURN_TYPES:
                errors.append(f"{where}: needs a return type, one of {sorted(RETURN_TYPES)}")
            entries.append(e)


def read_worktree():
    for name in sorted(os.listdir(SHELL_DIR)):
        if name.endswith(".qml"):
            with open(os.path.join(SHELL_DIR, name), encoding="utf-8") as f:
                yield "shell/" + name, f.read()


def read_index():
    """The staged versions, for the pre-commit hook."""
    names = subprocess.run(["git", "-C", ROOT, "ls-files", "--", "shell/*.qml"],
                           capture_output=True, text=True, check=True).stdout.split()
    for rel in names:
        yield rel, subprocess.run(["git", "-C", ROOT, "show", ":" + rel],
                                  capture_output=True, text=True, check=True).stdout


def load(files=None):
    """Return (entries, errors). `files` yields (relative path, text); default: the work tree."""
    entries, errors = [], []
    for rel, text in files if files is not None else read_worktree():
        parse_file(rel, text, entries, errors)
    seen = {}
    for e in entries:
        key = (e.target, e.name)
        if key in seen:
            errors.append(f"{e.path}:{e.line}: {e.target}.{e.name} is also declared at {seen[key]}")
        seen[key] = f"{e.path}:{e.line}"
    return entries, errors


def live_show():
    """Parse `qs ipc show` of the running instance: {target: {signature, ...}}, or None if none runs.

    While the instance reloads it answers with no targets at all (exit 0, verified 2026-11-28);
    that is reported as None too, since an empty list is never the real state of rtfs.
    """
    try:
        r = subprocess.run(["qs", "ipc", "show"], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if r.returncode != 0:
        return None
    out, current = {}, None
    for line in r.stdout.splitlines():
        if line.startswith("target "):
            current = out.setdefault(line[len("target "):].strip(), set())
        elif current is not None and line.strip():
            current.add(line.strip())
    return out or None
