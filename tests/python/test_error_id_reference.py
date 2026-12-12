"""Checks of tools/errorIdReference.py, the generator of docs/ERROR_IDS.md."""
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import errorIdReference  # noqa: E402


class ParsingTest(unittest.TestCase):
    def collect(self, source: str, name: str = "demo.m") -> dict:
        with tempfile.TemporaryDirectory() as scratch:
            folder = Path(scratch) / "+patworks" / "+preprocessing"
            folder.mkdir(parents=True)
            (folder / name).write_text(source, encoding="utf-8")
            return errorIdReference.collect(Path(scratch))

    def test_raise_sites_with_their_messages(self):
        entries = self.collect(
            "function demo(x)\n"
            "    %demo - help naming patworks:preprocessing:NotRaised is not a raise site\n"
            "    if x < 0\n"
            "        error('patworks:preprocessing:Negative', ...\n"
            "            'X must be nonnegative, got %g.', x);\n"
            "    end\n"
            "    warning(\"patworks:preprocessing:Flat\", \"It''s \"\"flat\"\".\");\n"
            "    warning('off', 'patworks:preprocessing:Silenced');\n"
            "    error('patworks:preprocessing:Built', message);\n"
            "end\n")
        self.assertEqual(sorted(entries), ["patworks:preprocessing:Built",
                                           "patworks:preprocessing:Flat",
                                           "patworks:preprocessing:Negative"])
        negative = entries["patworks:preprocessing:Negative"]
        self.assertEqual(negative.kinds, {"error"})
        self.assertEqual(negative.messages, ["X must be nonnegative, got %g."])
        self.assertEqual(negative.files, {"patworks.preprocessing.demo"})
        self.assertEqual(entries["patworks:preprocessing:Flat"].kinds, {"warning"})
        self.assertEqual(entries["patworks:preprocessing:Flat"].messages, ['It\'\'s "flat".'])
        self.assertEqual(entries["patworks:preprocessing:Built"].messages, [None])

    def test_table_cells_escape_markdown(self):
        self.assertEqual(errorIdReference.cell("a | b <c> *d*"), "a \\| b \\<c\\> \\*d\\*")


class PageTest(unittest.TestCase):
    def test_page_is_current(self):
        stale = errorIdReference.differences(errorIdReference.generate())
        self.assertEqual(stale, [], "run python3 tools/buildDocs.py and commit docs/ERROR_IDS.md")

    def test_every_area_has_a_section_and_every_raised_identifier_a_row(self):
        text = errorIdReference.generate()
        entries = errorIdReference.collect()
        self.assertGreater(len(entries), 500)
        for identifier in entries:
            self.assertIn(f"| `{identifier}` |", text)
        for area in {errorIdReference.area_of(i) for i in entries}:
            self.assertIn(f"\n## {area}\n", text)


if __name__ == "__main__":
    unittest.main()
