"""Portable checks on the source excerpts that the MATLAB demos display."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from auditDemoCoverage import executable_text


STEP = re.compile(r"demoSupport\.reviewStep\(\s*[\w.]+,\s*(\d+)\s*,")
START = re.compile(r"% @demo (\d+(?: \d+)*)")
EXAMPLES = ROOT / "examples"


class WalkthroughSourceTest(unittest.TestCase):
    def test_every_step_quotes_real_complete_statements(self):
        for path in sorted(EXAMPLES.glob("demo*.m")):
            with self.subTest(demo=path.stem):
                source = path.read_text(encoding="utf-8-sig")
                steps = list(map(int, STEP.findall(executable_text(source))))
                self.assertTrue(steps)
                self.assertEqual(sorted(steps), list(range(1, max(steps) + 1)))
                annotated = set()
                active = []
                body = []
                previous = ""
                for line_number, line in enumerate(source.splitlines(), 1):
                    label = line.strip()
                    start = START.fullmatch(label)
                    if start or label == "% @end":
                        self.assertFalse(previous.endswith("..."), f"Split statement at line {line_number}")
                    if start:
                        self.assertFalse(active, f"Nested excerpt at line {line_number}")
                        active = list(map(int, start[1].split()))
                        body = []
                    elif label == "% @end":
                        self.assertTrue(active, f"Unexpected end at line {line_number}")
                        code = executable_text("\n".join(body))
                        self.assertTrue(code.strip(), f"Empty excerpt at line {line_number}")
                        stack = []
                        for char in code:
                            if char in "([{":
                                stack.append(char)
                            elif char in ")]}":
                                self.assertTrue(stack, f"Unmatched {char} at line {line_number}")
                                self.assertEqual(stack.pop(), {")": "(", "]": "[", "}": "{"}[char])
                        self.assertFalse(stack, f"Partial expression at line {line_number}")
                        annotated.update(active)
                        active = []
                    elif active:
                        body.append(line)
                    previous = line.rstrip()
                self.assertFalse(active, "Unterminated source excerpt")
                self.assertEqual(annotated, set(steps))

    def test_snv_reveals_raw_and_replicate_evidence_before_transforming(self):
        source = (EXAMPLES / "demoSNV.m").read_text()
        steps = list(STEP.finditer(source))
        self.assertEqual([m[1] for m in steps], ["1", "2", "3"])
        raw = source[steps[0].end():steps[1].start()]
        paired = source[steps[1].end():steps[2].start()]
        corrected = source[steps[2].end():]
        self.assertLess(raw.index("rawLines = plot("), raw.index("demoSupport.observe(mode,fig)"))
        self.assertLess(paired.index("markPair("), paired.index("demoSupport.observe(mode,fig)"))
        self.assertNotIn(".transform(", raw + paired)
        self.assertLess(corrected.index("fitted.transform(raw)"), corrected.index("snvLines = plot("))

    def test_distribution_includes_the_helpers_used_by_the_demos(self):
        manifest = (ROOT / "buildUtilities" / "tbxManifest.m").read_text()
        names = re.search(r"supportNames\s*=\s*\[(.*?)\];", manifest, re.DOTALL)
        self.assertIsNotNone(names)
        allowlist = set(re.findall(r'"(\w+)"', names[1]))
        used = set()
        for demo in EXAMPLES.glob("demo*.m"):
            source = executable_text(demo.read_text(encoding="utf-8-sig"))
            used.update(re.findall(r"\bdemoSupport\.(\w+)", source))
        self.assertFalse(used - allowlist)
        for helper in used:
            self.assertTrue((EXAMPLES / "+demoSupport" / (helper + ".m")).is_file())


if __name__ == "__main__":
    unittest.main()
