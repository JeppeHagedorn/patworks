"""Checks of the commit-message flags of .github/workflows/matlab.yml.

Runs the script of the licence job in bash for every kind of trigger and
compares the job outputs that select the test matrix and the seed sweep.
"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

try:
    import yaml
except ImportError:
    yaml = None

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github" / "workflows" / "matlab.yml"
BASE = '["base"]'
STATISTICS = '["base","statistics"]'
PARALLEL = '["base","pct"]'
ALL = '["base","pct","statistics","pct-statistics"]'
MAIN = "refs/heads/main"
GUI = "refs/heads/claude/gui-data"
TAG = "refs/tags/v1.2.0"


@unittest.skipUnless(yaml is not None and os.name == "posix" and shutil.which("bash"),
                     "needs PyYAML and bash")
class CiFlagsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.jobs = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))["jobs"]
        cls.step = next(step for step in cls.jobs["licence"]["steps"] if step.get("id") == "check")

    def outputs(self, event, ref, message="", parallel="", statistics=""):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "output"
            target.touch()
            env = {"PATH": os.environ["PATH"], "GITHUB_OUTPUT": str(target), "TOKEN": "",
                   "PRIVATE": "false", "EVENT": event, "REF": ref, "MESSAGE": message,
                   "PCT": parallel, "STATISTICS": statistics}
            self.assertEqual(set(self.step["env"]), set(env) - {"PATH", "GITHUB_OUTPUT"})
            subprocess.run(["bash", "-e", "-c", self.step["run"]], env=env, cwd=folder, check=True)
            lines = target.read_text(encoding="utf-8").splitlines()
            self.assertEqual(os.listdir(folder), ["output"])
        values = dict(line.split("=", 1) for line in lines)
        self.assertEqual(len(values), len(lines))
        self.assertEqual(set(values), set(self.jobs["licence"]["outputs"]))
        return values

    def check(self, values, profiles, fast=False, sweep=False):
        self.assertEqual(values["profiles"], profiles)
        self.assertEqual(values["fast"], str(fast).lower())
        self.assertEqual(values["seed_sweep"], str(sweep).lower())
        self.assertEqual(values["shards"], "1" if fast else "3")
        self.assertEqual(values["shard_list"], "[1]" if fast else "[1,2,3]")
        self.assertEqual(values["available"], "true")

    def test_flags_of_a_push_to_a_branch(self):
        for ref in (MAIN, GUI):
            for message, profiles, sweep in [
                    ("Fix\n\n[full-ci]", BASE, False),
                    ("Fix [statistics]", STATISTICS, False),
                    ("Fix [toolboxes]", ALL, False),
                    ("Fix [statistics] [toolboxes]", ALL, False),
                    ("Fix [seed-sweep]", BASE, True),
                    ("Fix\n\nBody [toolboxes] [seed-sweep] [full-ci]", ALL, True)]:
                with self.subTest(ref=ref, message=message):
                    self.check(self.outputs("push", ref, message), profiles, sweep=sweep)

    def test_other_pushes_run_the_base_profile(self):
        for message in ("", "Fix", "Use the statistics toolboxes", "Fix [package]", "Fix [gallery]"):
            with self.subTest(message=message):
                self.check(self.outputs("push", MAIN, message), BASE)
                self.check(self.outputs("push", GUI, message), BASE, fast=True)

    def test_tags_and_pull_requests_ignore_the_flags(self):
        message = "Release [toolboxes] [statistics] [seed-sweep] [full-ci]"
        self.check(self.outputs("push", TAG, message), BASE)
        self.check(self.outputs("pull_request", "refs/pull/1/merge", message), BASE)

    def test_dispatch_inputs_select_the_profiles(self):
        for ref in (MAIN, GUI):
            for parallel, statistics, profiles in [
                    ("false", "false", BASE), ("true", "false", PARALLEL),
                    ("false", "true", STATISTICS), ("true", "true", ALL)]:
                with self.subTest(ref=ref, parallel=parallel, statistics=statistics):
                    self.check(self.outputs("workflow_dispatch", ref, "", parallel, statistics), profiles)

    def test_the_message_is_never_executed_or_written_out(self):
        message = 'x"; touch injected; $(touch injected) `touch injected`\nprofiles=["evil"]\n* [a-z]'
        self.check(self.outputs("push", MAIN, message), BASE)

    def test_no_script_interpolates_an_expression(self):
        for name, job in self.jobs.items():
            for step in job["steps"]:
                script = step.get("run", "") + step.get("with", {}).get("command", "")
                self.assertNotIn("${{", script, f"{name}: {step.get('name', step.get('id'))}")


if __name__ == "__main__":
    unittest.main()
