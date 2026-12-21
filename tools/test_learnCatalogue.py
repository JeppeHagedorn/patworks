"""Regression checks for the lesson finder and local help links."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import buildDocs
import learnCatalogue as learn


class LearnCatalogueTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.directory = self.root / "examples" / "learn"
        self.directory.mkdir(parents=True)
        self.catalog = self.root / "docs" / "LEARN_CURRICULUM.json"
        self.catalog.parent.mkdir()
        self.contents = {"NewSheetCount": 1, "ExistingSheets": ["old"],
                         "Sheets": [{"Name": "new", "File": "examples/learn/new.m"}]}
        self.write_catalog()
        self.readme = self.directory / "README.md"
        self.rows = "| [Old](old.m) | First? |\n| [New](new.m) | Second? |\n"
        self.readme.write_text(self.rows, encoding="utf-8")
        for stem in ["old", "new"]:
            (self.directory / (stem + ".m")).touch()

    def write_catalog(self):
        self.catalog.write_text(json.dumps(self.contents), encoding="utf-8")

    def test_questions_stay_in_author_order(self):
        with patch.object(learn, "INTRO", "Try `open new`\n"):
            output = learn.generate(self.root)
        self.assertLess(output.index("First?"), output.index("Second?"))
        self.assertIn("open old", output)

    def test_unlisted_script_and_missing_question_are_reported_by_name(self):
        self.readme.write_text(self.rows.splitlines()[0], encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "README.*new"):
            learn.generate(self.root)
        (self.directory / "forgotten.m").touch()
        with self.assertRaisesRegex(ValueError, "curriculum.*forgotten"):
            learn.generate(self.root)

    def test_duplicate_names_in_both_lists_are_rejected(self):
        self.readme.write_text(self.rows * 2, encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "twice"):
            learn.generate(self.root)
        self.contents["ExistingSheets"].append("new")
        self.write_catalog()
        with self.assertRaisesRegex(ValueError, "duplicate lesson names"):
            learn.generate(self.root)

    def test_shortcut_must_open_an_actual_lesson(self):
        with patch.object(learn, "INTRO", "Run `open unknown`"):
            with self.assertRaisesRegex(ValueError, "shortcut unknown"):
                learn.generate(self.root)

    def test_escaped_name_and_valid_anchor_pass_but_stale_anchors_fail(self):
        (self.root / "more help.html").write_text('<h2 id="q-and-t2">Q</h2>', encoding="utf-8")
        (self.root / "index.html").write_text(
            '<a href="more%20help.html#q-and-t2">ok</a><a href="#gone">bad</a>'
            '<a href="more%20help.html#q-and-t">bad</a><a href="https://example.org/">web</a>',
            encoding="utf-8")
        errors = buildDocs.broken_links(self.root)
        self.assertEqual(len(errors), 2)
        self.assertIn("index.html links to missing #gone", errors)
        self.assertIn("index.html links to missing more%20help.html#q-and-t", errors)
