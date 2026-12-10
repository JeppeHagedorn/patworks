"""Checks of the generator behind docs/methods (the method catalogue)."""
import copy
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import methodCatalogue  # noqa: E402


class HelpParsingTest(unittest.TestCase):
    HELP = [
        "Demo - Do one thing well",
        "   OBJ = Demo(Window=N) does it.",
        "",
        "   Options:",
        "       Window      - window width (default 3); odd when",
        "                     Derivative - is zero",
        "       PolyOrder   - polynomial degree",
        "",
        "   Notes:",
        "       Speed  - not an option",
    ]

    def test_options_are_the_names_at_the_block_indent(self):
        self.assertEqual(methodCatalogue.parse_options(self.HELP), ["Window", "PolyOrder"])

    def test_shared_lines_and_a_noted_heading_list_every_option(self):
        help_lines = [
            "Demo - Do one thing well",
            "   Options (as in makeSplits):",
            "       Method      - the method",
            "       Axis, Test, TestY - matrix inputs only",
            "       Title, Position, Visible",
            "                   - as for every window",
        ]
        self.assertEqual(methodCatalogue.parse_options(help_lines), ["Method", "Axis", "Test", "TestY"])

    def test_no_options_block_means_no_options(self):
        self.assertEqual(methodCatalogue.parse_options(self.HELP[:2]), [])

    def test_long_option_lists_are_shortened(self):
        cell = methodCatalogue.option_cell([f"O{k}" for k in range(11)])
        self.assertTrue(cell.endswith("and 3 more"))
        self.assertIn("`O7`", cell)
        self.assertNotIn("`O8`", cell)


class CatalogueTest(unittest.TestCase):
    def setUp(self):
        self.layout = json.loads(methodCatalogue.LAYOUT.read_text(encoding="utf-8"))
        self.members = methodCatalogue.collect()

    def test_every_public_file_is_listed_once(self):
        pages = methodCatalogue.generate()
        text = "\n".join(t for name, t in pages.items() if name not in ("README.md", "plot-gallery.md"))
        public = [p for p in (ROOT / "+patworks").rglob("*.m")
                  if "+internal" not in p.parts and "private" not in p.parts
                  and p.name != "Contents.m"]
        self.assertGreater(len(public), 300)
        for path in public:
            link = f"](../../{path.relative_to(ROOT).as_posix()})"
            self.assertEqual(text.count(link), 1, path.name)

    def test_an_ungrouped_member_is_an_error(self):
        layout = copy.deepcopy(self.layout)
        group = layout["namespaces"]["preprocessing"]["groups"][0]
        group["members"] = [m for m in group["members"] if m != "SNV"]
        with self.assertRaisesRegex(methodCatalogue.CatalogueError, "preprocessing.SNV is in no group"):
            methodCatalogue.validate(layout, self.members)

    def test_a_missing_namespace_is_an_error(self):
        layout = copy.deepcopy(self.layout)
        layout["categories"][0]["namespaces"].remove("compose")
        with self.assertRaisesRegex(methodCatalogue.CatalogueError, "namespace compose is in no category"):
            methodCatalogue.validate(layout, self.members)

    def test_committed_pages_are_current(self):
        self.assertEqual(methodCatalogue.main(["--check"]), 0)


if __name__ == "__main__":
    unittest.main()
