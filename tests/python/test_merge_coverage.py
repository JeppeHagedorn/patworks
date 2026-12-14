"""Checks of tools/mergeCoverage.py, which enforces the coverage floors of sharded CI runs."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import mergeCoverage  # noqa: E402

FILES = {"+regression/PLS.m": [1, 2, 3, 4], "+regression/+internal/fit.m": [5, 6], "SpectralData.m": [7, 8]}


def cobertura(hits, separator="/"):
    """A Cobertura report like MATLAB's; HITS maps (file, line) to a count."""
    packages = []
    for filename, lines in FILES.items():
        rows = "".join(f'<line hits="{hits.get((filename, n), 0)}" number="{n}"/>' for n in lines)
        method = f'<methods><method name="m"><lines><line hits="0" number="{lines[0]}"/></lines></method></methods>'
        name = filename.replace(separator, ".")
        packages.append(f'<package line-rate="0" name="p.{name}"><classes><class line-rate="0" '
                        f'filename="{filename.replace("/", separator)}" name="{name}">{method}'
                        f'<lines>{rows}</lines></class></classes></package>')
    return f'<coverage line-rate="0" lines-covered="0" lines-valid="0"><packages>{"".join(packages)}</packages></coverage>'


class MergeCoverageTest(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.floors = self.folder / "floors.json"
        self.floors.write_text(json.dumps({"floors": [{"namespace": "regression", "percent": 80},
                                                      {"namespace": "app", "percent": 99}]}))

    def job(self, profile, index, count, classes, everything, hits, deferred=True, selection="all", separator="/"):
        folder = self.folder / "in" / f"matlab-{profile}"
        folder.mkdir(parents=True)
        (folder / "coverage.xml").write_text(cobertura(hits, separator))
        summary = {"Profile": profile, "TestSelection": selection, "CoverageFloorsDeferred": deferred,
                   "CoverageFloorsEnforced": False,
                   "Shard": {"Index": index, "Count": count, "AllClasses": everything, "Classes": classes}}
        (folder / "summary.json").write_text(json.dumps(summary))

    def run_merge(self):
        code = mergeCoverage.main([str(self.folder / "in"), "--output", str(self.folder / "out"),
                                   "--floors", str(self.floors)])
        return code

    def merged(self, group):
        return json.loads((self.folder / "out" / group / "summary.json").read_text())

    def test_hits_are_summed_so_a_line_run_by_any_shard_is_covered(self):
        everything = ["ATest", "BTest", "CTest"]
        self.job("base-shard1of2", 1, 2, ["ATest", "CTest"], everything,
                 {("+regression/PLS.m", 1): 2, ("+regression/PLS.m", 2): 1}, deferred=False)
        self.job("base-shard2of2", 2, 2, "BTest", everything,  # one class: a plain string
                 {("+regression/PLS.m", 2): 3, ("+regression/PLS.m", 3): 1, ("+regression/+internal/fit.m", 5): 1},
                 deferred=False)
        self.assertEqual(self.run_merge(), 0)
        result = self.merged("base")
        rows = {row["Namespace"]: row for row in result["NamespaceCoverage"]}
        self.assertEqual((rows["regression"]["CoveredLines"], rows["regression"]["Lines"]), (4, 6))
        self.assertEqual((rows["(top-level)"]["CoveredLines"], rows["(top-level)"]["Lines"]), (0, 2))
        root = ET.parse(self.folder / "out" / "base" / "coverage.xml").getroot()
        pls = next(e for e in root.iter("class") if e.get("filename") == "+regression/PLS.m")
        self.assertEqual([line.get("hits") for line in pls.find("lines")], ["2", "4", "1", "0"])
        self.assertEqual(pls.find("methods/method/lines/line").get("hits"), "2")
        self.assertEqual((root.get("lines-covered"), root.get("lines-valid")), ("4", "8"))
        self.assertEqual(root.get("line-rate"), "0.5")

    def test_a_namespace_below_its_floor_fails_only_when_deferred(self):
        everything = ["ATest", "BTest"]
        self.job("base-shard1of2", 1, 2, ["ATest"], everything, {("+regression/PLS.m", 1): 1})
        self.job("base-shard2of2", 2, 2, ["BTest"], everything, {})
        self.job("pct-shard1of2", 1, 2, ["ATest"], everything, {}, deferred=False)
        self.job("pct-shard2of2", 2, 2, ["BTest"], everything, {}, deferred=False)
        self.assertEqual(self.run_merge(), 1)
        self.assertEqual(self.merged("base")["BelowFloor"], ["regression"])
        self.assertEqual(self.merged("base")["Status"], "failed")
        self.assertEqual(self.merged("pct")["Status"], "passed")

    def test_the_app_lane_checks_only_the_app_floor(self):
        everything = ["AppATest", "AppBTest"]
        self.job("gui-shard1of2", 1, 2, ["AppATest"], everything, {}, selection="app")
        self.job("gui-shard2of2", 2, 2, ["AppBTest"], everything, {}, selection="app")
        self.assertEqual(self.run_merge(), 0)
        self.assertEqual(self.merged("gui")["BelowFloor"], [])

    def test_a_missing_shard_fails(self):
        self.job("base-shard1of3", 1, 3, ["ATest"], ["ATest", "BTest", "CTest"], {})
        self.job("base-shard3of3", 3, 3, ["CTest"], ["ATest", "BTest", "CTest"], {})
        self.assertEqual(self.run_merge(), 1)
        self.assertFalse((self.folder / "out" / "base").exists())

    def test_a_class_run_twice_or_never_fails(self):
        everything = ["ATest", "BTest", "CTest"]
        self.job("twice-shard1of2", 1, 2, ["ATest", "BTest"], everything, {})
        self.job("twice-shard2of2", 2, 2, ["BTest", "CTest"], everything, {})
        with self.assertRaisesRegex(mergeCoverage.MergeError, "BTest ran in shards 1 and 2"):
            mergeCoverage.merge_group("twice", mergeCoverage.read_jobs(self.folder / "in"),
                                      self.folder / "out", self.floors)
        jobs = [{"index": 1, "count": 2, "all": everything, "classes": ["ATest"]},
                {"index": 2, "count": 2, "all": everything, "classes": ["BTest"]}]
        with self.assertRaisesRegex(mergeCoverage.MergeError, "not run by any shard \\['CTest'\\]"):
            mergeCoverage.check_partition("never", jobs)

    def test_unsharded_jobs_are_left_to_their_own_gate(self):
        self.job("fast", 1, 1, ["AppATest"], ["AppATest"], {}, deferred=False, selection="app")
        self.assertEqual(self.run_merge(), 0)
        self.assertFalse((self.folder / "out" / "fast").exists())

    def test_windows_paths_map_to_the_same_namespaces(self):
        everything = ["ATest", "BTest"]
        self.job("win-shard1of2", 1, 2, ["ATest"], everything,
                 {(f, n): 1 for f, lines in FILES.items() for n in lines}, separator="\\")
        self.job("win-shard2of2", 2, 2, ["BTest"], everything, {}, separator="\\")
        self.assertEqual(self.run_merge(), 0)
        rows = {row["Namespace"]: row["Percent"] for row in self.merged("win")["NamespaceCoverage"]}
        self.assertEqual(rows, {"regression": 100, "(top-level)": 100})

    def test_no_reports_is_an_error(self):
        (self.folder / "in").mkdir()
        self.assertEqual(self.run_merge(), 1)


if __name__ == "__main__":
    unittest.main()
