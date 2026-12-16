"""tools/reference_model_challenge.py reproduces the numbers pinned in
tests/ModelChallengeTest.m (silentShiftFailureMatchesIndependentPort) and
the margins that make that test a silent failure.

    python3 -B -m unittest discover -s tests/python -p "test_reference_model_challenge.py"
"""
from pathlib import Path
import re
import sys
import unittest

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True

import reference_model_challenge as challenge  # noqa: E402

METHOD = "silentShiftFailureMatchesIndependentPort"


def method_body():
    source = (ROOT / "tests" / "ModelChallengeTest.m").read_text(encoding="utf-8")
    start = source.index("function " + METHOD + "(")
    following = re.search(r"\n {8}function ", source[start + 1:])
    return source[start:start + 1 + following.start()] if following else source[start:]


def assigned(body, name):
    match = re.search(r"\b" + name + r" = (\[.*?\]|[-+0-9.eE]+);", body, re.S)
    text = match.group(1).strip("[]")
    rows = [row for row in text.replace("...", " ").split(";") if row.strip()]
    return np.array([[float(v) for v in re.split(r"[,\s]+", row.strip()) if v] for row in rows])


class ModelChallengeReference(unittest.TestCase):
    def setUp(self):
        self.numbers = challenge.pinned()
        self.body = method_body()

    def test_pinned_numbers(self):
        tolerances = {"Original": 1e-12, "Change": 1e-12, "T2": 1e-11,
                      "NominalT2": 1e-11, "Q": 1e-15, "NominalQ": 1e-15, "QLimit": 1e-15}
        for name, tolerance in tolerances.items():
            with self.subTest(variable=name):
                pinned = assigned(self.body, name)
                value = np.atleast_2d(self.numbers[name])
                if value.shape[0] == 1 and pinned.shape[1] == 1:
                    value = value.T
                self.assertEqual(pinned.shape, value.shape)
                self.assertLessEqual(np.abs(pinned - value).max(), tolerance)

    def test_t2_limit_quoted(self):
        match = re.search(r"r\.Limits\.T2, ([0-9.]+), RelTol=([0-9.e-]+)", self.body)
        self.assertIsNotNone(match)
        self.assertLessEqual(abs(float(match.group(1)) / self.numbers["T2Limit"] - 1),
                             float(match.group(2)))

    def test_silent_failure_margins(self):
        # Every shifted prediction moves by more than the 0.1 limit, while T2
        # stays below a sixth and Q below 40 % of their limits.
        n = self.numbers
        self.assertGreater(np.abs(n["Change"]).min(), 0.18)
        self.assertLess(n["T2"].max(), n["T2Limit"] / 6)
        self.assertLess(n["Q"].max(), 0.4 * n["QLimit"])
        self.assertLess(n["NominalT2"].max(), n["T2Limit"] / 6)
        self.assertLess(n["NominalQ"].max(), 0.4 * n["QLimit"])


if __name__ == "__main__":
    unittest.main()
