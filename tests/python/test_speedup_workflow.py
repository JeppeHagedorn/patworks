"""Checks of .github/workflows/speedup-benchmark.yml.

Runs the script of the select job in bash for every kind of trigger, checks
that the rounds alternate between the two checkouts, and takes the fixture
back out of a job log with the command the workflow file gives.
"""
import hashlib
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
WORKFLOW = ROOT / ".github" / "workflows" / "speedup-benchmark.yml"
RELEASE120 = "004e1f45ea3ed8004a0a8410982dfc1739e4fd75"
OTHER = "0123456789abcdef0123456789abcdef01234567"
FIXTURE = "refs/heads/claude/speedup-fixture-1"
BENCHMARK = "refs/heads/claude/speedup-benchmark-rsimpls"


@unittest.skipUnless(yaml is not None and os.name == "posix" and shutil.which("bash"),
                     "needs PyYAML and bash")
class SpeedupWorkflowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = WORKFLOW.read_text(encoding="utf-8")
        cls.workflow = yaml.safe_load(cls.text)
        cls.jobs = cls.workflow["jobs"]
        cls.step = cls.jobs["select"]["steps"][0]

    def run_select(self, event, ref, message="", job="", baseline="", rounds="", private="false"):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "output"
            target.touch()
            env = {"PATH": os.environ["PATH"], "GITHUB_OUTPUT": str(target),
                   "RELEASE120": self.step["env"]["RELEASE120"], "PRIVATE": private,
                   "EVENT": event, "REF": ref, "MESSAGE": message, "INPUT_JOB": job,
                   "INPUT_BASELINE": baseline, "INPUT_ROUNDS": rounds}
            self.assertEqual(set(self.step["env"]), set(env) - {"PATH", "GITHUB_OUTPUT"})
            done = subprocess.run(["bash", "-e", "-c", self.step["run"]], env=env, cwd=folder,
                                  capture_output=True, text=True, check=False)
            lines = target.read_text(encoding="utf-8").splitlines()
            self.assertEqual(os.listdir(folder), ["output"])
        values = dict(line.split("=", 1) for line in lines)
        if done.returncode == 0:
            self.assertEqual(set(values), set(self.jobs["select"]["outputs"]))
            self.assertEqual(len(values), len(lines))
        return done.returncode, values

    def check(self, result, job, baseline=RELEASE120, rounds="3"):
        status, values = result
        self.assertEqual(status, 0)
        self.assertEqual(values, {"fixture": str(job == "fixture").lower(),
                                  "benchmark": str(job == "benchmark").lower(),
                                  "release120": RELEASE120, "baseline": baseline, "rounds": rounds})

    def test_only_named_branches_start_the_workflow(self):
        triggers = self.workflow[True]        # YAML 1.1 reads the key "on" as true
        self.assertEqual(set(triggers), {"push", "workflow_dispatch"})
        self.assertEqual(triggers["push"], {"branches": ["claude/speedup-fixture*",
                                                         "claude/speedup-benchmark*"]})
        self.assertEqual(self.workflow["permissions"], {"contents": "read"})
        for name in ("fixture", "benchmark"):
            self.assertEqual(self.jobs[name]["if"], f"needs.select.outputs.{name} == 'true'")

    def test_the_branch_selects_the_job(self):
        self.check(self.run_select("push", FIXTURE, "Any message"), "fixture")
        self.check(self.run_select("push", BENCHMARK, "Any message"), "benchmark")
        for ref in ("refs/heads/main", "refs/heads/claude/v13-v0", "refs/tags/v1.2.0"):
            self.check(self.run_select("push", ref, "Any message"), "none")
        self.check(self.run_select("push", FIXTURE, private="true"), "none")

    def test_message_lines_set_the_comparison(self):
        message = f"Faster norms\n\nBenchmark-Baseline: {OTHER}\r\nBenchmark-Rounds: 7\n\nMore text"
        self.check(self.run_select("push", BENCHMARK, message), "benchmark", OTHER, "7")
        for line in ("Benchmark-Baseline: main", "Benchmark-Baseline: 0123abc",
                     f"Benchmark-Baseline: {OTHER}; echo", "Benchmark-Rounds: 5",
                     "Benchmark-Rounds: 7 $(touch injected)"):
            with self.subTest(line=line):
                self.assertEqual(self.run_select("push", BENCHMARK, "Fix\n\n" + line)[0], 1)

    def test_the_message_is_never_executed_or_written_out(self):
        message = 'x"; touch injected; $(touch injected) `touch injected`\nbaseline=evil\n* [a-z]'
        self.check(self.run_select("push", BENCHMARK, message), "benchmark")

    def test_manual_runs_use_the_inputs_but_not_main(self):
        branch = "refs/heads/claude/any"
        self.check(self.run_select("workflow_dispatch", branch, job="benchmark", baseline=OTHER,
                                   rounds="7"), "benchmark", OTHER, "7")
        self.check(self.run_select("workflow_dispatch", branch, job="fixture", rounds="3"), "fixture")
        self.assertEqual(self.run_select("workflow_dispatch", "refs/heads/main", job="fixture",
                                         rounds="3")[0], 1)

    def test_the_baseline_is_the_commit_the_tests_expect(self):
        source = (ROOT / "tests" / "+testSupport" / "speedupCases.m").read_text(encoding="utf-8")
        commit = re.search(r"'BaselineCommit', \"([0-9a-f]{40})\"", source).group(1)
        self.assertEqual(commit, RELEASE120)
        self.assertEqual(self.step["env"]["RELEASE120"], RELEASE120)

    def test_rounds_alternate_and_name_their_checkout(self):
        paths = {}
        rounds = []
        for step in self.jobs["benchmark"]["steps"]:
            if "checkout" in step.get("uses", ""):
                paths[step["with"]["path"]] = step["with"].get("ref", "")
            found = re.search(r'Root="(\w+)",Label="(\w+)",Round=(\d+),', step.get("with", {}).get("command", ""))
            if found:
                self.assertEqual(found.group(1), found.group(2))
                self.assertEqual(step["name"], f"Round {found.group(3)}, {found.group(1)}")
                self.assertEqual("if" in step, int(found.group(3)) > 3)
                rounds.append((int(found.group(3)), found.group(1)))
        self.assertEqual(paths, {"head": "", "baseline": "${{ needs.select.outputs.baseline }}"})
        order = [("baseline", "head"), ("head", "baseline")]
        self.assertEqual(rounds, [(k, side) for k in range(1, 8) for side in order[(k + 1) % 2]])

    def test_no_script_interpolates_an_expression(self):
        for name, job in self.jobs.items():
            for step in job["steps"]:
                script = step.get("run", "") + step.get("with", {}).get("command", "")
                self.assertNotIn("${{", script, f"{name}: {step.get('name', step.get('id'))}")

    @unittest.skipUnless(all(map(shutil.which, ("gzip", "base64", "sha256sum", "grep"))), "needs coreutils")
    def test_the_fixture_can_be_taken_from_the_log(self):
        print_step = next(step for step in self.jobs["fixture"]["steps"]
                          if step["name"] == "Print the fixture")
        header = self.text.split("\non:\n")[0]
        command = re.search(r"#   (tr -d .*?\.json)\n", header, re.S).group(1).replace("\\\n#", "")
        content = ("{\n" + ", ".join(f"{k / 7:.17g}" for k in range(5000)) + "\n}\n").encode()
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "fixture" / "speedup_reference.json"
            source.parent.mkdir()
            source.write_bytes(content)
            output = subprocess.run(["bash", "-e", "-c", print_step["run"]], cwd=folder, check=True,
                                    capture_output=True, text=True).stdout
            self.assertIn(hashlib.sha256(content).hexdigest(), output)
            # A log repeats the script and puts a time in front of every line.
            log = "".join(f"2026-12-27T10:00:00.0000000Z {line}\r\n"
                          for line in (print_step["run"] + output).splitlines())
            (Path(folder) / "job.log").write_text(log, encoding="utf-8", newline="")
            subprocess.run(["bash", "-e", "-c", command], cwd=folder, check=True)
            self.assertEqual((Path(folder) / "speedup_reference.json").read_bytes(), content)


if __name__ == "__main__":
    unittest.main()
