"""The NumPy reference scripts reproduce the numbers the MATLAB tests quote.

Each tools/reference_<feature>.py below is an independent port whose numbers
are pinned (or quoted as margins) in a MATLAB test class. These checks read
the numbers from the MATLAB source, so a change on either side shows up here.

    python3 -B -m unittest discover -s tests/python -p "test_reference_scripts.py"
"""
from pathlib import Path
import re
import sys
import unittest

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True

import reference_conv_autoencoder as conv_autoencoder  # noqa: E402
import reference_gradient_boosting_classifier as gradient_boosting  # noqa: E402
import reference_loading_space_standardization as lss  # noqa: E402


def matlab_source(name):
    return (ROOT / "tests" / name).read_text(encoding="utf-8")


def method_body(source, name):
    """Text of one test method: from its header to the next method header."""
    start = source.index("function " + name + "(")
    following = re.search(r"\n {8}function ", source[start + 1:])
    return source[start:start + 1 + following.start()] if following else source[start:]


def matlab_matrix(text):
    rows = [row for row in text.replace("...", " ").split(";") if row.strip()]
    return np.array([[float(value) for value in re.split(r"[,\s]+", row.strip()) if value]
                     for row in rows])


def assigned(body, name):
    match = re.search(r"\b" + name + r" = \[(.*?)\];", body, re.S)
    return matlab_matrix(match.group(1))


class GradientBoostingClassifierReference(unittest.TestCase):
    TOLERANCE = 1e-10   # AbsTol of the pinned numbers in the MATLAB test

    def test_pinned_numbers(self):
        source = matlab_source("GradientBoostingClassifierTest.m")
        numbers = gradient_boosting.pinned()
        for method in ("pinnedThreeClassCaseMatchesIndependentPort",
                       "pinnedTwoClassCaseUsesOneTreePerStage"):
            body = method_body(source, method)
            for name, value in numbers[method].items():
                with self.subTest(method=method, variable=name):
                    if name == "InitialScores":
                        match = re.search(r"model\.InitialScores, \.\.\.\s*\[(.*?)\]", body, re.S)
                        pinned = matlab_matrix(match.group(1))
                    else:
                        pinned = assigned(body, name)
                    value = np.atleast_2d(value)
                    self.assertEqual(pinned.shape, value.shape)
                    self.assertLessEqual(np.abs(pinned - value).max(), self.TOLERANCE)

    def test_stated_margin_and_closed_forms(self):
        numbers = gradient_boosting.pinned()
        # "no split is within 0.8 % of the runner-up"
        self.assertGreater(numbers["smallestSplitMargin"], 0.008)
        self.assertLess(numbers["oneTreeAgainstTwoMirroredTrees"], 1e-12)
        self.assertLess(max(gradient_boosting.closed_forms()), 1e-12)


class LoadingSpaceStandardizationReference(unittest.TestCase):
    def quoted(self, pattern):
        match = re.search(pattern, matlab_source("LoadingSpaceStandardizationTest.m"))
        self.assertIsNotNone(match, pattern)
        return [float(value) for value in match.groups()]

    def assertRoundsTo(self, value, quoted, digits):
        self.assertEqual(float(f"{value:.{digits - 1}e}"), quoted)

    def test_quoted_numbers(self):
        before, after = self.quoted(r"NumPy port: ([\d.e-]+) before, ([\d.e-]+) after")
        jitter = lss.jittered_levels()
        self.assertRoundsTo(jitter["before"], before, 3)
        self.assertRoundsTo(jitter["after"], after, 2)
        (rmsep,) = self.quoted(r"NumPy port: RMSEP ([\d.]+) before")
        self.assertRoundsTo(lss.pls_bias()["before"], rmsep, 3)
        (rmsecv,) = self.quoted(r"NumPy port: RMSECV ([\d.]+) without")
        self.assertRoundsTo(lss.pipeline_cv()["raw"], rmsecv, 3)

    def test_model_data_are_corrected_to_round_off(self):
        self.assertLess(lss.pls_bias()["after"], 1e-12)
        cv = lss.pipeline_cv()
        self.assertLess(max(cv["corrected"], cv["prediction"]), 1e-12)
        for effect, error in lss.closed_forms().values():
            self.assertGreater(effect, 1e-3)
            self.assertLess(error, 1e-12)


class ConvAutoencoderReference(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = matlab_source("ConvAutoencoderTest.m")

    def quoted(self, pattern):
        match = re.search(pattern, re.sub(r"\n\s*% ", " ", self.source))
        self.assertIsNotNone(match, pattern)
        return [float(value) for value in match.groups()]

    def test_training_margins(self):
        low, high = self.quoted(r"between ([\d.]+) and ([\d.]+) of the mean-spectrum error")
        loss_low, loss_high = self.quoted(r"last epoch's loss at ([\d.]+)-([\d.]+) of the first")
        (times,) = self.quoted(r"more than (\d+) times the error of ordinary ones")
        margins = conv_autoencoder.training_margins()
        self.assertEqual(round(float(np.median(margins["final"])), 3), low)
        self.assertEqual(round(float(margins["final"].max()), 3), high)
        self.assertEqual(round(float(np.median(margins["loss"])), 3), loss_low)
        self.assertEqual(round(float(margins["loss"].max()), 3), loss_high)
        self.assertGreater(margins["novelty"].min(), times)
        # the thresholds asserted in MATLAB hold for every seed
        self.assertLess(margins["final"].max(), 0.25)
        self.assertLess(margins["loss"].max(), 0.25)
        self.assertGreater(margins["novelty"].min(), 3)

    def test_denoising_margin(self):
        (percent,) = self.quoted(r"noisy-target loss differs by ([\d.]+) % or more")
        margins = conv_autoencoder.denoising_margins()
        self.assertGreaterEqual(100 * margins["target"].min(), percent)
        self.assertLess(100 * margins["target"].min(), percent + 0.1)
        self.assertGreater(margins["clean"].min(), 1e-8)

    def test_gradient_differences(self):
        (bound,) = self.quoted(r"differences were below ([\de.-]+) with losses of order 1")
        self.assertLess(conv_autoencoder.gradient_margins()["worst"][1e-5], bound)


if __name__ == "__main__":
    unittest.main()
