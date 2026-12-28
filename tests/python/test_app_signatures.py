"""Every public method of the two experiment windows can be completed with Tab.

functionSignatures.json drives tab completion, and tests/OptionContractTest.m
takes its option cases from it: a method without an entry is neither offered nor
tested. The other app windows list only the methods with a choice of values.

Run from the repository root:  python -m pytest -q tests/python
"""

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APPS = ROOT / "+patworks" / "+app"


def public_methods(source, class_name):
    """The methods in blocks `methods` and `methods (Static)`, without the constructor."""
    names = []
    for block in re.finditer(r"^    methods([^\n]*)\n(.*?)^    end\b", source, re.M | re.S):
        attributes = block.group(1).split("%")[0].strip()
        if attributes not in ("", "(Static)"):
            continue
        for line in re.finditer(r"^        function ([^%\n]+)", block.group(2), re.M):
            name = line.group(1).split("=")[-1].split("(")[0].strip()
            if name != class_name and "." not in name:      # no get.Property
                names.append(name)
    return names


class AppSignatures(unittest.TestCase):
    def test_every_public_method_has_an_entry(self):
        entries = json.loads((ROOT / "functionSignatures.json").read_text(encoding="utf-8"))
        for window in ("Experiment", "ResponseSurface"):
            source = (APPS / f"{window}.m").read_text(encoding="utf-8")
            methods = public_methods(source, window)
            with self.subTest(window=window):
                self.assertGreater(len(methods), 20)
                self.assertEqual([name for name in methods
                                  if f"patworks.app.{window}.{name}" not in entries], [])


if __name__ == "__main__":
    unittest.main()
