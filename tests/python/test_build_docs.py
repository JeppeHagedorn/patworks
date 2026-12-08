"""Checks of the markdown converter behind the documentation browser pages."""
from pathlib import Path, PurePosixPath
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import buildDocs  # noqa: E402


def render(markdown: str, source: str = "GUIDE.md", pages=None) -> str:
    pages = {PurePosixPath(p) for p in (pages or ["GUIDE.md", "OTHER.md", "concepts/README.md"])}
    ctx = buildDocs.Context(source=PurePosixPath(source), pages=pages)
    return buildDocs.blocks(markdown.splitlines(), ctx, buildDocs.Page())


class ConverterTest(unittest.TestCase):
    def test_headings_get_github_anchors(self):
        out = render("# Title\n\n## Screen PLS-DA classifiers\n\n## `screenPLS` options")
        self.assertIn('<h2 id="screen-pls-da-classifiers">', out)
        self.assertIn('<h2 id="screenpls-options">', out)

    def test_links_to_guides_become_pages_and_others_go_to_github(self):
        out = render("[a](OTHER.md#x) [b](concepts/README.md) [c](../examples/README.md) [d](https://x.org)")
        self.assertIn('href="OTHER.html#x"', out)
        self.assertIn('href="concepts/index.html"', out)
        self.assertIn('href="https://github.com/JeppeHagedorn/patworks/blob/main/examples/README.md"', out)
        self.assertIn('href="https://x.org"', out)
        nested = render("[up](../GUIDE.md)", source="concepts/LEAKAGE.md",
                        pages=["GUIDE.md", "concepts/LEAKAGE.md"])
        self.assertIn('href="../GUIDE.html"', nested)

    def test_code_is_literal(self):
        out = render("Use `a*b*c` and `<x>`.\n\n```matlab\nx = a * b; % <not html>\n```")
        self.assertIn("<code>a*b*c</code>", out)
        self.assertIn("<code>&lt;x&gt;</code>", out)
        self.assertIn('<pre><code class="language-matlab">x = a * b; % &lt;not html&gt;</code></pre>', out)

    def test_html_comments_are_dropped(self):
        out = render("Text before.\n<!-- not run: a note -->\n```matlab\nx = 1;\n```\n\n<!-- two\nlines -->\nAfter.")
        self.assertNotIn("not run", out)
        self.assertNotIn("&lt;!--", out)
        self.assertNotIn("two", out)
        self.assertIn("<p>Text before.</p>", out)
        self.assertIn('<pre><code class="language-matlab">x = 1;</code></pre>', out)
        self.assertIn("<p>After.</p>", out)

    def test_emphasis_wraps_lines_but_not_identifiers(self):
        out = render("The **rule\nthat matters** and *this*; snake_case_name stays.")
        self.assertIn("<strong>rule\nthat matters</strong>", out)
        self.assertIn("<em>this</em>", out)
        self.assertIn("snake_case_name", out)

    def test_tables_keep_pipes_inside_code(self):
        out = render("| A | B |\n| --- | ---: |\n| `x | y` | 2 |")
        self.assertIn("<code>x | y</code>", out)
        self.assertIn('<td style="text-align:right">2</td>', out)

    def test_nested_and_loose_lists(self):
        out = render("- one\n  - inner\n- two\n\n1. first\n\n   more\n2. second")
        self.assertEqual(out.count("<ul>"), 2)
        self.assertIn("<li>one\n<ul>", out)
        self.assertIn("<ol>", out)
        self.assertIn("<p>more</p>", out)

    def test_details_blocks_keep_markdown_inside(self):
        out = render("<details>\n<summary>Maths</summary>\n\nThe **mean**.\n\n</details>")
        self.assertIn("<summary>Maths</summary>", out)
        self.assertIn("<strong>mean</strong>", out)

    def test_committed_pages_are_current(self):
        self.assertEqual(buildDocs.main(["--check"]), 0)


if __name__ == "__main__":
    unittest.main()
