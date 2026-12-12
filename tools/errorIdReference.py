#!/usr/bin/env python3
"""Write docs/ERROR_IDS.md: every error and warning identifier PATworks raises.

The page is generated from the source, so it lists exactly the identifiers
that ``+patworks`` raises today. A raise site is a call

    error('patworks:<area>:<Reason>', 'message template', ...)
    warning('patworks:<area>:<Reason>', 'message template', ...)
    MException('patworks:<area>:<Reason>', 'message template', ...)

whose first argument is the identifier literal (single or double quotes; the
call may continue over several lines with ``...``). Identifiers built at run
time, and identifiers that are only caught, switched off or named in help,
are not raise sites. The page groups the identifiers by area and gives, for
each, whether it is an error or a warning, its message template (sprintf
format, as written in the source; "built at run time" when the message is
not a literal) and the files that raise it.

    python3 tools/errorIdReference.py           # write docs/ERROR_IDS.md
    python3 tools/errorIdReference.py --check   # exit 1 if it is out of date

tools/buildDocs.py runs it before building doc/html, so the page and its HTML
stay current together. Standard library only.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass, field
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "+patworks"
OUTPUT = ROOT / "docs" / "ERROR_IDS.md"

IDENTIFIER = r"patworks:[A-Za-z]\w*:[A-Za-z]\w*"
# A call whose first argument is an identifier literal, then optionally a
# literal message (single- or double-quoted, doubled quotes inside).
CALL = re.compile(
    r"(?<![\w.])(?P<kind>error|warning|MException)\(\s*"
    r"(?P<q>['\"])(?P<id>" + IDENTIFIER + r")(?P=q)"
    r"(?:\s*,\s*(?:'(?P<single>(?:[^'\n]|'')*)'|\"(?P<double>(?:[^\"\n]|\"\")*)\"))?")
CONTINUATION = re.compile(r"\.\.\.[^'\"]*$")

MESSAGE_LIMIT = 220


@dataclass
class Entry:
    identifier: str
    kinds: set = field(default_factory=set)
    messages: list = field(default_factory=list)
    files: set = field(default_factory=set)


def code_lines(text: str) -> list[str]:
    """Logical code lines: comment lines dropped, ``...`` continuations joined."""
    joined, pending = [], ""
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("%"):
            continue
        match = CONTINUATION.search(line)
        if match:
            pending += line[:match.start()] + " "
            continue
        joined.append(pending + line)
        pending = ""
    if pending:
        joined.append(pending)
    return joined


def member_name(path: Path, root: Path = ROOT) -> str:
    """patworks.<ns>[.internal].<name> for a file under +patworks."""
    parts = path.relative_to(root).with_suffix("").parts
    return ".".join(p.lstrip("+") for p in parts if p != "private")


def collect(root: Path = ROOT) -> dict[str, Entry]:
    entries: dict[str, Entry] = {}
    # Sort by the POSIX relative path: Windows paths compare case-insensitively,
    # which would change which message is listed first.
    paths = sorted((root / "+patworks").rglob("*.m"), key=lambda p: p.relative_to(root).as_posix())
    for path in paths:
        text = path.read_text(encoding="utf-8-sig", errors="replace")
        for line in code_lines(text):
            for match in CALL.finditer(line):
                identifier = match.group("id")
                entry = entries.setdefault(identifier, Entry(identifier))
                entry.kinds.add("warning" if match.group("kind") == "warning" else "error")
                if match.group("single") is not None:
                    message = match.group("single").replace("''", "'")
                elif match.group("double") is not None:
                    message = match.group("double").replace('""', '"')
                else:
                    message = None
                if message not in entry.messages:
                    entry.messages.append(message)
                entry.files.add(member_name(path, root))
    return entries


def area_of(identifier: str) -> str:
    return identifier.split(":")[1]


def cell(text: str) -> str:
    text = re.sub(r"\s+", " ", text).strip()
    if len(text) > MESSAGE_LIMIT:
        text = text[:MESSAGE_LIMIT - 1].rstrip() + "…"
    text = text.replace("\\", "\\\\").replace("|", "\\|").replace("`", "'")
    text = text.replace("<", "\\<").replace(">", "\\>").replace("*", "\\*").replace("_", "\\_")
    return text


def message_cell(entry: Entry) -> str:
    literal = [m for m in entry.messages if m]
    if not literal:
        return "*(built at run time)*"
    shown = cell(literal[0])
    others = len(entry.messages) - 1
    if others:
        shown += f" *(+{others} other message{'s' if others > 1 else ''})*"
    return shown


def generate(root: Path = ROOT) -> str:
    entries = collect(root)
    areas: dict[str, list[Entry]] = {}
    for identifier in sorted(entries, key=str.lower):
        areas.setdefault(area_of(identifier), []).append(entries[identifier])
    errors = sum(1 for e in entries.values() if "error" in e.kinds)
    warnings = sum(1 for e in entries.values() if "warning" in e.kinds)
    lines = [
        "# Error and warning identifiers",
        "",
        "<!-- Generated by tools/errorIdReference.py from the +patworks source. "
        "Do not edit; run python3 tools/buildDocs.py. -->",
        "",
        "Every error and warning PATworks raises has an identifier",
        "`patworks:<area>:<Reason>`. The area is the namespace that raises it",
        "(`preprocessing`, `regression`, ...), `pipeline` and `data` for the root",
        "classes, or a cross-cutting area shared by every namespace (`estimator`,",
        "`data`, `arguments`, `parallel`, `robust`, `missing`, `deprecated`).",
        "Use the identifier, not the message text, to react to one condition:",
        "",
        "<!-- not run: a pattern; model, X and Y are your own -->",
        "```matlab",
        "try",
        "    fitted = fit(model, X, Y);",
        "catch err",
        "    if err.identifier == \"patworks:estimator:FeatureMismatch\"",
        "        % handle it",
        "    else",
        "        rethrow(err)",
        "    end",
        "end",
        "warning(\"off\", \"patworks:preprocessing:ZeroRobustSpread\")   % silence one warning",
        "```",
        "",
        "In tests, `verifyError(@() ..., \"patworks:<area>:<Reason>\")` checks the",
        "identifier. A warning means the result was still computed; read its",
        "message and the help of the raising function to judge whether it is",
        "usable.",
        "",
        "The tables list each identifier with its kind, its message template as",
        "written in the source (`%s`, `%d` and `%g` are filled in when it is",
        "raised; a message assembled at run time is marked so) and the functions",
        "or classes that raise it (`internal` names are helpers called by the",
        "public ones). They are generated from the source on every documentation",
        f"build: {len(entries)} identifiers ({errors} errors, {warnings} warnings).",
        "",
        "**Areas:** " + ", ".join(f"[{a}](#{a.lower()})" for a in areas),
        "",
    ]
    for area, items in areas.items():
        lines += [f"## {area}", "", "| Identifier | Kind | Message | Raised in |", "| --- | --- | --- | --- |"]
        for entry in items:
            kind = " and ".join(sorted(entry.kinds))
            files = ", ".join(f"`{f}`" for f in sorted(entry.files))
            lines.append(f"| `{entry.identifier}` | {kind} | {message_cell(entry)} | {files} |")
        lines.append("")
    return "\n".join(lines)


def differences(text: str, path: Path = OUTPUT) -> list[str]:
    if not path.is_file():
        return [f"missing: {path.relative_to(ROOT).as_posix()}"]
    if path.read_text(encoding="utf-8") != text:
        return [f"out of date: {path.relative_to(ROOT).as_posix()}"]
    return []


def write(text: str, path: Path = OUTPUT) -> None:
    path.write_text(text, encoding="utf-8", newline="\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true",
                        help="report whether docs/ERROR_IDS.md is current instead of writing it")
    args = parser.parse_args(argv)
    text = generate()
    if args.check:
        stale = differences(text)
        if stale:
            print("docs/ERROR_IDS.md is out of date; run python3 tools/buildDocs.py", file=sys.stderr)
            print("\n".join(stale), file=sys.stderr)
            return 1
        print("docs/ERROR_IDS.md is up to date")
        return 0
    write(text)
    print(f"Wrote {OUTPUT.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
