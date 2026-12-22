"""Tests of tools/verifyExportBundles.py with hand-written stand-in bundles.

The stand-ins mimic what patworks.io.exportBundle writes (manifest.json with
Checks, verify.py, Calibration.java and Verify.java that print one PASS line
per check), so the driver's pass/fail logic is tested without MATLAB.
"""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).resolve().parent / "verifyExportBundles.py"

PY_OK = 'print("PASS reference.tsv (2 rows) max absolute error 0")\n'
PY_BAD = 'import sys\nprint("row 1 output 1 differs")\nsys.exit(1)\n'
JAVA_CAL = "public final class Calibration { static int value() { return 1; } }\n"
JAVA_OK = ("public final class Verify { public static void main(String[] a) {"
           " System.out.println(\"PASS reference.tsv (2 rows) max absolute error \" + Calibration.value()); } }\n")
JAVA_BAD = ("public final class Verify { public static void main(String[] a) {"
            " throw new IllegalStateException(\"row 1 output 1 differs\"); } }\n")


def bundle(root, name, python, java):
    folder = Path(root) / name
    folder.mkdir()
    (folder / "manifest.json").write_text(json.dumps(
        {"Checks": {"File": "reference.tsv", "Rows": 2, "Rejection": ""}}), encoding="utf-8")
    (folder / "verify.py").write_text(python, encoding="utf-8")
    (folder / "Calibration.java").write_text(JAVA_CAL, encoding="utf-8")
    (folder / "Verify.java").write_text(java, encoding="utf-8")
    return folder


def driver(*args):
    done = subprocess.run([sys.executable, str(TOOL), *map(str, args)],
                          capture_output=True, text=True, timeout=600)
    return done.returncode, done.stdout


class VerifyExportBundlesTest(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.root)

    def test_python_pass_and_failure(self):
        good = bundle(self.root, "good", PY_OK, JAVA_OK)
        bad = bundle(self.root, "bad", PY_BAD, JAVA_OK)
        code, out = driver(good, "--python", sys.executable)
        self.assertEqual(code, 0, out)
        self.assertIn("OK good python", out)
        code, out = driver(good, bad, "--python", sys.executable)
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL bad python: exit status 1", out)
        code, out = driver(bad, "--python", sys.executable, "--expect-failure")
        self.assertEqual(code, 0, out)
        code, out = driver(good, "--python", sys.executable, "--expect-failure")
        self.assertEqual(code, 1, out)

    def test_parent_folder_expands_to_its_bundles(self):
        bundle(self.root, "one", PY_OK, JAVA_OK)
        bundle(self.root, "two", PY_OK, JAVA_OK)
        code, out = driver(self.root, "--python", sys.executable)
        self.assertEqual(code, 0, out)
        self.assertIn("OK one python", out)
        self.assertIn("OK two python", out)
        empty = Path(self.root) / "one" / "nothing"
        empty.mkdir()
        code, out = driver(empty, "--python", sys.executable)
        self.assertEqual(code, 1, out)

    def test_missing_pass_line_fails(self):
        quiet = bundle(self.root, "quiet", "print('done')\n", JAVA_OK)
        code, out = driver(quiet, "--python", sys.executable)
        self.assertEqual(code, 1, out)
        self.assertIn("expected PASS lines", out)

    @unittest.skipUnless(shutil.which("javac") and shutil.which("java"), "needs a JDK")
    def test_java_pass_and_failure(self):
        good = bundle(self.root, "good", PY_OK, JAVA_OK)
        bad = bundle(self.root, "bad", PY_OK, JAVA_BAD)
        java = ["--javac", shutil.which("javac"), "--java", shutil.which("java")]
        code, out = driver(good, *java)
        self.assertEqual(code, 0, out)
        self.assertIn("OK good java", out)
        code, out = driver(bad, *java)
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL bad java", out)
        code, out = driver(bad, *java, "--expect-failure")
        self.assertEqual(code, 0, out)
        broken = bundle(self.root, "broken", PY_OK, "this is not Java\n")
        code, out = driver(broken, *java, "--expect-failure")
        self.assertEqual(code, 1, out)
        self.assertIn("javac failed", out)


if __name__ == "__main__":
    unittest.main()
