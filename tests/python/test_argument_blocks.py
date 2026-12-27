"""Input arguments blocks name the same arguments, in the same order, as the function line.

MATLAB reports a difference only when the file is first used, so one slip
stops every window or function that touches the class.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FUNCTION = re.compile(r"^\s*function\s+(?:(?:\[[^\]]*\]|[A-Za-z]\w*)\s*=\s*)?([A-Za-z][\w.]*)\s*(?:\(([^)]*)\))?")


def joined_lines(text):
    """Lines of code with continuations joined, comments left out."""
    lines, pending = [], ""
    for raw in text.splitlines():
        code = raw.strip()
        if "..." in code and not code.startswith("%"):
            pending += " " + code.split("...", 1)[0]
            continue
        lines.append((pending + " " + code).strip() if pending else code)
        pending = ""
    return lines


def mismatches(text):
    """(function, inputs of the line, inputs of the blocks) where they differ."""
    lines, found = joined_lines(text), []
    for start, line in enumerate(lines):
        match = FUNCTION.match(line)
        if not match:
            continue
        inputs = [name.strip() for name in (match.group(2) or "").split(",") if name.strip()]
        declared, blocks, k = [], 0, start + 1
        while k < len(lines):
            code = lines[k]
            if not code or code.startswith("%"):
                k += 1
                continue
            head = re.match(r"^arguments\s*(\([^)]*\))?\s*(%.*)?$", code)
            if not head:
                break
            is_input = "Output" not in (head.group(1) or "")
            blocks += is_input
            k += 1
            while k < len(lines) and not re.match(r"^end\b", lines[k]):
                name = re.match(r"^([A-Za-z]\w*|~)(\.\??\w*)?", lines[k])
                option = name and name.group(2) and name.group(1) in declared
                if is_input and name and not option:
                    declared.append(name.group(1))
                k += 1
            k += 1
        if blocks and declared != inputs:
            found.append((match.group(1), inputs, declared))
    return found


class ArgumentBlockTest(unittest.TestCase):
    def test_a_missing_input_is_found(self):
        text = "function f(a, b)\n    arguments\n        a\n        b = 1\n        c = 2\n    end\nend\n"
        self.assertEqual(mismatches(text), [("f", ["a", "b"], ["a", "b", "c"])])
        self.assertEqual(mismatches(text.replace("(a, b)", "(a, b, c)")), [])

    def test_every_function_line_matches_its_blocks(self):
        wrong = []
        for folder in ("+patworks", "tests", "tools", "examples", "buildUtilities"):
            for path in sorted((ROOT / folder).rglob("*.m")):
                for name, inputs, declared in mismatches(path.read_text(encoding="utf-8")):
                    wrong.append(f"{path.relative_to(ROOT)}: {name}({', '.join(inputs)}) declares {declared}")
        self.assertEqual(wrong, [], "\n".join(wrong))


if __name__ == "__main__":
    unittest.main()
