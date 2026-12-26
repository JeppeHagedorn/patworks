"""Checks that every text that states the version of PATworks states the same
one (tests/fixtures/version_sources.json, shared with tests/VersionSourcesTest.m),
and that the attach job of .github/workflows/matlab.yml refuses a package whose
version is not that of the tag.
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
SOURCES = ROOT / "tests" / "fixtures" / "version_sources.json"
WORKFLOW = ROOT / ".github" / "workflows" / "matlab.yml"


class VersionSourcesTest(unittest.TestCase):
    def test_every_source_has_one_version(self):
        found = {}
        for source in json.loads(SOURCES.read_text(encoding="utf-8"))["sources"]:
            pattern = source["pattern"].replace("VERSION", r"(\d+\.\d+\.\d+)")
            text = (ROOT / source["file"]).read_text(encoding="utf-8")
            match = re.search(pattern, text, re.MULTILINE)
            self.assertIsNotNone(match, f"{source['file']} no longer has a text that matches {source['pattern']}")
            found[f"{source['file']}: {source['pattern']}"] = match.group(1)
        self.assertEqual(len(set(found.values())), 1, json.dumps(found, indent=2))


@unittest.skipUnless(yaml is not None and os.name == "posix" and shutil.which("bash"),
                     "needs PyYAML and bash")
class AttachStepTest(unittest.TestCase):
    def attach(self, tag, packages):
        """Run the attach step with a stand-in for gh; return its result and the gh calls."""
        steps = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))["jobs"]["attach"]["steps"]
        script = next(step["run"] for step in steps if "run" in step)
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            for name in packages:
                target = folder / "package" / "release" / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text("package")
            gh = folder / "bin" / "gh"
            gh.parent.mkdir()
            gh.write_text('#!/bin/sh\necho "$@" >> "$GH_CALLS"\n')
            gh.chmod(0o755)
            calls = folder / "calls"
            calls.touch()
            env = {"PATH": f"{gh.parent}{os.pathsep}{os.environ['PATH']}", "TAG": tag,
                   "GH_CALLS": str(calls), "GITHUB_STEP_SUMMARY": str(folder / "summary")}
            result = subprocess.run(["bash", "-e", "-c", script], env=env, cwd=folder,
                                    capture_output=True, text=True)
            return result, calls.read_text()

    def test_the_package_of_the_tag_is_uploaded(self):
        result, calls = self.attach("v1.3.0", ["PATworks_MATLAB_1.3.0.mltbx"])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("release upload v1.3.0", calls)

    def test_a_package_of_another_version_is_refused(self):
        for tag, version in [("v1.3.0", "1.2.0"), ("v1.3.0-rc1", "1.3.0"), ("v1.3", "1.3.0")]:
            with self.subTest(tag=tag, version=version):
                result, calls = self.attach(tag, [f"PATworks_MATLAB_{version}.mltbx"])
                self.assertEqual(result.returncode, 1)
                self.assertIn("Version mismatch", result.stdout)
                self.assertEqual(calls, "")


if __name__ == "__main__":
    unittest.main()
