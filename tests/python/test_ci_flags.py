"""Checks of the commit-message flags of .github/workflows/matlab.yml.

Runs the script of the licence job in bash for every kind of trigger and
compares the job outputs that select the test matrix and the seed sweep.
Evaluates the conditions of the jobs that [gallery] starts.
"""
import json
import os
from pathlib import Path
import re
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
        self.assertEqual(values["shards"], "1" if fast else "4")
        self.assertEqual(values["shard_list"], "[1]" if fast else "[1,2,3,4]")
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
        for message in ("", "Fix", "Use the statistics toolboxes", "Fix [package]", "Fix [gallery]",
                        "Fix [gap-study]"):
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

    def starts(self, job, event, message="", gallery=False, available="true", token="false"):
        # The condition as Python; a name that is not known here is an error.
        values = {"needs.licence.outputs.available": available, "needs.licence.outputs.token": token,
                  "github.event_name": event, "github.event.head_commit.message": message,
                  "inputs.gallery": gallery}
        text = re.sub(r"[a-z]+(?:\.[a-z_]+)+", lambda name: repr(values[name[0]]), self.jobs[job]["if"])
        text = text.replace("&&", " and ").replace("||", " or ")
        return bool(eval(text, {"__builtins__": {}, "contains": lambda whole, part: part in whole}))

    def test_gallery_jobs_run_only_when_asked_for(self):
        for job in ("gallery", "app-gallery-windows"):
            with self.subTest(job=job):
                self.assertTrue(self.starts(job, "push", "Fix\n\n[full-ci] [gallery]"))
                self.assertTrue(self.starts(job, "workflow_dispatch", gallery=True))
                for message in ("", "Fix", "Fix the gallery", "Fix [full-ci] [toolboxes] [package]"):
                    self.assertFalse(self.starts(job, "push", message))
                self.assertFalse(self.starts(job, "workflow_dispatch"))
                self.assertFalse(self.starts(job, "pull_request", "Fix [gallery]"))
                self.assertFalse(self.starts(job, "push", "[gallery]", available="false"))
                self.assertFalse(self.starts(job, "push", "[gallery]", token="true"))

    def test_suggest_runs_benchmark_runs_only_when_asked_for(self):
        self.assertTrue(self.starts("suggest-runs", "push", "Time it [suggest-runs]"))
        for message in ("", "suggest-runs", "Fix [full-ci] [gallery] [toolboxes]"):
            self.assertFalse(self.starts("suggest-runs", "push", message))
        self.assertFalse(self.starts("suggest-runs", "workflow_dispatch"))
        self.assertFalse(self.starts("suggest-runs", "pull_request", "[suggest-runs]"))
        self.assertFalse(self.starts("suggest-runs", "push", "[suggest-runs]", token="true"))
        for name, other in self.jobs.items():
            needs = other.get("needs", [])
            self.assertNotIn("suggest-runs", [needs] if isinstance(needs, str) else needs, name)

    def test_gap_study_runs_only_when_asked_for(self):
        self.assertTrue(self.starts("gap-study", "push", "Try it [gap-study]"))
        self.assertFalse(self.starts("suggest-runs", "push", "Try it [gap-study]"))
        for message in ("", "gap-study", "Fix [full-ci] [suggest-runs] [toolboxes]"):
            self.assertFalse(self.starts("gap-study", "push", message))
        self.assertFalse(self.starts("gap-study", "workflow_dispatch"))
        self.assertFalse(self.starts("gap-study", "pull_request", "[gap-study]"))
        self.assertFalse(self.starts("gap-study", "push", "[gap-study]", token="true"))
        for name, other in self.jobs.items():
            needs = other.get("needs", [])
            self.assertNotIn("gap-study", [needs] if isinstance(needs, str) else needs, name)

    def test_gap_study_makes_every_experiment_once(self):
        data = json.loads((ROOT / "tools" / "benchmarkGapRunData.json").read_text(encoding="utf-8"))
        surfaces = [(surface["Kind"], surface["Seed"]) for surface in data["Surfaces"]]
        self.assertEqual(len(set(surfaces)), 96)
        jobs = self.jobs["gap-study"]["strategy"]["matrix"]["include"]
        self.assertLessEqual(len(jobs), 14)
        planned = [(kind, int(seed)) for job in jobs
                   for kind in job["kinds"].split(" ") for seed in job["seeds"].split(" ")]
        self.assertEqual(sorted(planned), sorted(surfaces))

    def test_windows_gallery_is_four_jobs_that_nothing_waits_for(self):
        job = self.jobs["app-gallery-windows"]
        self.assertEqual(job["needs"], "licence")
        self.assertEqual(job["strategy"]["matrix"], {"part": [1, 2, 3, 4]})
        for name, other in self.jobs.items():
            needs = other.get("needs", [])
            self.assertNotIn("app-gallery-windows", [needs] if isinstance(needs, str) else needs, name)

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
