"""Exercise the small-context reader with the shipped skill and the saved trials."""
from contextlib import redirect_stdout, redirect_stderr
from io import StringIO
import json
import re
import unittest
from unittest.mock import patch

import skillContext as context


class SkillContextTest(unittest.TestCase):
    def invoke(self, *args):
        buf = StringIO()
        with patch("sys.argv", ["skillContext.py", *args]), redirect_stdout(buf):
            context.main()
        return buf.getvalue()

    def test_selected_modules_appear_once_in_requested_order(self):
        names = ["missing-data", "calibration"]
        paths = [context.SKILL / "SKILL.md"]
        paths.extend(context.SKILL / "references" / (name + ".md") for name in names)
        expected = "\n\n".join(path.read_text(encoding="utf-8").rstrip() for path in paths)
        self.assertEqual(self.invoke(*names, names[0]), expected + "\n")

    def test_invalid_module_cannot_silently_load_everything(self):
        err = StringIO()
        with redirect_stderr(err), self.assertRaises(SystemExit) as failure:
            self.invoke("../SKILL")
        self.assertEqual(failure.exception.code, 2)
        self.assertIn("unknown module", err.getvalue())

    def test_audit_counts_unique_files_across_path_separators(self):
        buf = StringIO()
        records = {"demo": {"filesRead": ["references/x.md", "references\\x.md"]}}
        with redirect_stdout(buf):
            context.audit({"references/x.md": "abc"}, records)
        self.assertEqual(buf.getvalue().splitlines()[-1].split(), ["demo", "1", "3"])
        with redirect_stdout(buf), self.assertRaisesRegex(ValueError, "missing skill files"):
            context.audit({}, records)

    def test_saved_files_are_still_available(self):
        self.assertGreater(len(self.invoke("--audit").splitlines()), 1)


class RoutingTableTest(unittest.TestCase):
    """The rule of SkillExamplesTest/trialTasksFindTheirModule, run without MATLAB."""

    STOP = {"the", "and", "for", "with", "from", "any", "one", "set", "two", "see", "use"}

    def words(self, text):
        found = re.findall(r"[a-z0-9]+", text.lower())
        kept = [w for w in found if len(w) >= 3 and w not in self.STOP]
        return {w[:-1] if w.endswith("s") and len(w) > 3 else w for w in kept}

    def test_trial_tasks_find_their_module(self):
        router = (context.SKILL / "SKILL.md").read_text(encoding="utf-8")
        rows = re.findall(r"(?m)^\|\s*([^|\n]+?)\s*\|\s*\[[\w-]+\]\(references/([\w-]+)\.md\)", router)
        names = [name for _, name in rows]
        words = [self.words(text) for text, _ in rows]
        plan = json.loads((context.ROOT / "tests" / "fixtures" / "skillTrials" / "tasks.json")
                          .read_text(encoding="utf-8"))
        tasks = plan["tasks"] + plan["routingOnly"]
        self.assertIn("missing-data", [task["modules"][0] for task in tasks])
        for task in tasks:
            with self.subTest(task=task["id"]):
                modules = task["modules"]
                self.assertTrue(set(modules) <= set(names))
                request = self.words(task["prompt"])
                scores = [len(w & request) for w in words]
                self.assertGreater(scores[names.index(modules[0])], 0)
                ranks = [1 + sum(other > s for other in scores) for s in scores]
                self.assertLessEqual(ranks[names.index(modules[0])], 3)
                for other in task.get("notModules", []):
                    self.assertLess(scores[names.index(other)], scores[names.index(modules[0])])
