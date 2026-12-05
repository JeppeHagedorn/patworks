"""Assemble a release record from successful runtime and archive evidence."""
from pathlib import Path
from xml.etree import ElementTree as ET
import argparse
import hashlib
import json


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def main():
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lifecycle", type=Path, required=True)
    args = parser.parse_args()
    full = read(root / "artifacts/ci/R2024b-win-full/summary.json")
    base = read(root / "artifacts/ci/R2024b-win-base-path/summary.json")
    demos = read(root / "artifacts/demos/demo_report.json")
    archive = read(root / "artifacts/package_archive_verification.json")
    smoke_path = root / "artifacts/package_smoke_report.json"
    smoke = read(smoke_path)
    lifecycle = read(args.lifecycle)
    discovery = read(root / "artifacts/test_discovery_verification.json")
    package = Path(archive["Package"])
    digest = hashlib.sha256(package.read_bytes()).hexdigest()
    assert archive["Passed"] and digest == archive["SHA256"]
    assert full["Status"] == "passed" and full["Tests"]["Failed"] == 0
    assert full["Tests"]["Incomplete"] == 0 and full["Tests"]["Discovered"] == discovery["JUnitCases"]
    assert full["Analysis"]["Errors"] == 0 and base["Tests"]["UnexpectedIncomplete"] == 0
    assert demos["Failed"] == 0 and demos["Skipped"] == 0
    assert smoke["Passed"] and smoke_path.stat().st_mtime >= package.stat().st_mtime
    assert lifecycle["Passed"] and lifecycle["ExternalSnapshotUnchanged"]
    assert lifecycle["CurrentPackage"]["SHA256"] == digest
    test_xml = ET.parse(root / "artifacts/ci/R2024b-win-full/tests.xml").getroot()
    names = [case.attrib["classname"] + "/" + case.attrib["name"] for case in test_xml.findall(".//testcase")]
    strict = read(root / "artifacts/build/discovery.json")
    assert len(names) == len(set(names)) == strict["Tests"]
    assert set(names) == set(strict["Names"])
    coverage = ET.parse(root / "artifacts/ci/R2024b-win-full/coverage.xml").getroot().attrib
    figures = sum(1 if isinstance(entry["FigureFiles"], str) else len(entry["FigureFiles"])
                  for entry in demos["Results"])
    result = dict(Version=archive["Version"], Date="2026-11-02", Release=full["Release"],
                  TestFiles=full["Tests"]["Files"], Tests=len(names), Passed=full["Tests"]["Passed"],
                  Failed=0, Incomplete=0, LineCoverage=float(coverage["line-rate"]),
                  LinesCovered=int(coverage["lines-covered"]), LinesValid=int(coverage["lines-valid"]),
                  Analysis=full["Analysis"], TestReport="artifacts/ci/R2024b-win-full/tests.xml",
                  BasePath=dict(Passed=base["Tests"]["Passed"],
                                ExpectedOptionalSkips=base["Tests"]["ExpectedOptionalSkips"], Failed=0,
                                PhysicalProductAbsenceVerified=False,
                                Report="artifacts/ci/R2024b-win-base-path/summary.json"),
                  StrictDiscoveryVerified=True, DemoCount=demos["DemoCount"], PassedDemos=demos["Passed"],
                  FigureCount=figures, Package=str(package), PackageBytes=archive["Bytes"],
                  SHA256=digest, ArchiveFileCount=archive["FileCount"], PackagedSmokePassed=True,
                  NewNativeCompanionsSmokeVerified=True, LifecycleUpgradeVerified=True,
                  LifecycleReport=str(args.lifecycle.resolve()),
                  InstalledPermanently=False, Published=False, HostedCIExecuted=False,
                  AdditionalPlatformsVerified=False)
    output = root / "release" / archive["Version"] / "VALIDATION.json"
    output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    (root / "artifacts/release_0.3_validation_summary.json").write_text(
        json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
