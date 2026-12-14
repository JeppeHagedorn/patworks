"""Merge the coverage of sharded CI jobs and enforce tools/coverageFloors.json.

Usage (CI runs this in the "coverage floors" job of
.github/workflows/matlab.yml after every test shard):

    python3 tools/mergeCoverage.py <artifact-folder> [--output <folder>]

<artifact-folder> holds the downloaded matlab-* artifacts: one folder per job
with the summary.json and coverage.xml that tools/ciValidate.m wrote. Jobs are
grouped by profile, without the "-shard<K>of<N>" suffix. For every group of
shards the script

1. checks the partition: shards 1..N are all present, they list the same test
   classes, and each class ran in exactly one of them;
2. merges their Cobertura reports (hits of a line are summed over the shards,
   so a line counts as covered when any shard ran it) and writes
   <output>/<profile>/coverage.xml and summary.json;
3. computes line coverage per +patworks namespace exactly as ciValidate does
   (class-level <lines> only; files directly in +patworks are "(top-level)")
   and compares it with tools/coverageFloors.json.

The floors fail the script when every shard of the group deferred them
(CoverageFloorsDeferred in summary.json: the base profile); with
Tests="app" only the app floor counts, as in ciValidate. Other groups are
reported only. An unsharded job enforced its own floors and is listed as such.
A table per group is appended to $GITHUB_STEP_SUMMARY when it is set.
Exit status 1 means a partition problem or a namespace below its floor.
"""
import argparse
import copy
import json
import os
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
FLOORS = ROOT / "tools" / "coverageFloors.json"
SHARD_SUFFIX = re.compile(r"-shard(\d+)of(\d+)$")


class MergeError(Exception):
    """A problem with the shards of one profile."""


def as_list(value):
    """jsonencode writes a one-element string array as a plain string."""
    if value is None:
        return []
    if isinstance(value, str):
        return [value]
    return list(value)


def read_jobs(folder):
    jobs = []
    for summary_file in sorted(Path(folder).rglob("summary.json")):
        summary = json.loads(summary_file.read_text(encoding="utf-8-sig"))
        profile = str(summary.get("Profile", ""))
        shard = summary.get("Shard") or {}
        jobs.append({
            "folder": summary_file.parent,
            "profile": profile,
            "group": SHARD_SUFFIX.sub("", profile),
            "index": int(shard.get("Index", 1)),
            "count": int(shard.get("Count", 1)),
            "all": as_list(shard.get("AllClasses")),
            "classes": as_list(shard.get("Classes")),
            "summary": summary,
        })
    return jobs


def check_partition(group, jobs):
    counts = {job["count"] for job in jobs}
    if len(counts) != 1:
        raise MergeError(f"{group}: shards disagree on the shard count {sorted(counts)}.")
    count = counts.pop()
    indices = sorted(job["index"] for job in jobs)
    if indices != list(range(1, count + 1)):
        missing = sorted(set(range(1, count + 1)) - set(indices))
        raise MergeError(f"{group}: expected shards 1..{count}, found {indices}"
                         + (f" (missing {missing})" if missing else "") + ".")
    everything = jobs[0]["all"]
    if not everything:
        raise MergeError(f"{group}: shard 1 lists no test classes.")
    for job in jobs:
        if sorted(job["all"]) != sorted(everything):
            raise MergeError(f"{group}: shard {job['index']} discovered other test classes than shard 1.")
    seen = {}
    for job in jobs:
        for name in job["classes"]:
            if name in seen:
                raise MergeError(f"{group}: {name} ran in shards {seen[name]} and {job['index']}.")
            seen[name] = job["index"]
    unrun = sorted(set(everything) - set(seen))
    extra = sorted(set(seen) - set(everything))
    if unrun or extra:
        raise MergeError(f"{group}: classes not run by any shard {unrun}; unknown classes {extra}.")
    return count


def normalize(filename):
    return (filename or "").replace("\\", "/")


def class_lines(element):
    """The class-level <line> elements (method <lines> repeat them)."""
    lines = element.find("lines")
    return [] if lines is None else list(lines.iter("line"))


def merge_documents(paths):
    """Sum the hits of every line over the Cobertura reports in PATHS."""
    documents = [ET.parse(path) for path in paths]
    hits = {}
    for document in documents:
        for element in document.getroot().iter("class"):
            key = normalize(element.get("filename"))
            table = hits.setdefault(key, {})
            for line in class_lines(element):
                number = int(line.get("number"))
                table[number] = table.get(number, 0) + int(float(line.get("hits") or 0))
    merged = documents[0]
    root = merged.getroot()
    packages = root.find("packages")
    if packages is None:
        packages = ET.SubElement(root, "packages")
    present = {normalize(e.get("filename")) for e in root.iter("class")}
    # A class only some shard reported (not expected: every shard measures
    # the whole package) is copied over with its package.
    for document in documents[1:]:
        for package in document.getroot().iter("package"):
            for element in package.iter("class"):
                key = normalize(element.get("filename"))
                if key in present:
                    continue
                target = next((p for p in packages.findall("package")
                               if p.get("name") == package.get("name")), None)
                if target is None:
                    target = ET.SubElement(packages, "package", dict(package.attrib))
                    ET.SubElement(target, "classes")
                classes = target.find("classes")
                if classes is None:
                    classes = ET.SubElement(target, "classes")
                classes.append(copy.deepcopy(element))
                present.add(key)
    for element in root.iter("class"):
        table = hits.get(normalize(element.get("filename")), {})
        lines = element.find("lines")
        if lines is None:
            lines = ET.SubElement(element, "lines")
        for line in list(lines):
            lines.remove(line)
        for number in sorted(table):
            ET.SubElement(lines, "line", {"hits": str(table[number]), "number": str(number)})
        for method in element.iter("method"):
            for line in method.iter("line"):
                line.set("hits", str(table.get(int(line.get("number")), 0)))
    update_rates(root)
    return merged


def rate(covered, valid):
    return f"{covered / valid:.5g}" if valid else "1"


def update_rates(root):
    total_covered = total_valid = 0
    for package in root.iter("package"):
        package_covered = package_valid = 0
        for element in package.iter("class"):
            lines = class_lines(element)
            covered = sum(1 for line in lines if int(line.get("hits")) > 0)
            element.set("line-rate", rate(covered, len(lines)))
            package_covered += covered
            package_valid += len(lines)
        package.set("line-rate", rate(package_covered, package_valid))
        total_covered += package_covered
        total_valid += package_valid
    root.set("line-rate", rate(total_covered, total_valid))
    root.set("lines-covered", str(total_covered))
    root.set("lines-valid", str(total_valid))


def namespace_of(filename):
    """"+patworks/+regression/PLS.m" or "+regression/PLS.m" -> "regression"."""
    filename = normalize(filename)
    if "+patworks/" in filename:
        filename = filename.split("+patworks/", 1)[1]
    parts = filename.split("/")
    if len(parts) > 1 and parts[0].startswith("+"):
        return parts[0][1:]
    return "(top-level)"


def namespace_coverage(root):
    """Rows sorted by percent, as ciValidate's namespaceCoverage."""
    covered, total, order = {}, {}, []
    for element in root.iter("class"):
        namespace = namespace_of(element.get("filename"))
        if namespace not in total:
            order.append(namespace)
            covered[namespace] = total[namespace] = 0
        lines = class_lines(element)
        total[namespace] += len(lines)
        covered[namespace] += sum(1 for line in lines if float(line.get("hits") or 0) > 0)
    rows = [{"Namespace": name, "CoveredLines": covered[name], "Lines": total[name],
             "Percent": 100 * covered[name] / max(total[name], 1)} for name in order]
    return sorted(rows, key=lambda row: row["Percent"])


def compare_floors(rows, floors_file):
    floors = {}
    if Path(floors_file).is_file():
        decoded = json.loads(Path(floors_file).read_text(encoding="utf-8"))
        for entry in decoded.get("floors", []):
            floors.setdefault(entry["namespace"], entry["percent"])
    below = []
    for row in rows:
        row["Floor"] = floors.get(row["Namespace"])
        row["BelowFloor"] = row["Floor"] is not None and row["Percent"] < row["Floor"]
        if row["BelowFloor"]:
            below.append(row["Namespace"])
    return below


def table_text(rows):
    lines = [f"{'Namespace':<20} {'Lines':>8} {'Covered':>8} {'Percent':>8} {'Floor':>6}"]
    for row in rows:
        floor = "-" if row["Floor"] is None else str(row["Floor"])
        flag = "  BELOW FLOOR" if row["BelowFloor"] else ""
        lines.append(f"{row['Namespace']:<20} {row['Lines']:>8} {row['CoveredLines']:>8} "
                     f"{row['Percent']:>7.1f}% {floor:>6}{flag}")
    return "\n".join(lines)


def merge_group(group, jobs, output, floors_file):
    count = check_partition(group, jobs)
    jobs = sorted(jobs, key=lambda job: job["index"])
    reports = [job["folder"] / "coverage.xml" for job in jobs]
    for job, report in zip(jobs, reports):
        if not report.is_file():
            raise MergeError(f"{group}: shard {job['index']} has no coverage.xml.")
    merged = merge_documents(reports)
    rows = namespace_coverage(merged.getroot())
    below = compare_floors(rows, floors_file)
    selection = {str(job["summary"].get("TestSelection", "all")) for job in jobs}
    if selection == {"app"}:
        below = [name for name in below if name == "app"]
    enforce = all(bool(job["summary"].get("CoverageFloorsDeferred")) for job in jobs)
    destination = Path(output) / group
    destination.mkdir(parents=True, exist_ok=True)
    merged.write(destination / "coverage.xml", encoding="UTF-8", xml_declaration=True)
    result = {
        "Profile": group,
        "Shards": count,
        "TestClasses": len(jobs[0]["all"]),
        "LineCoverage": float(merged.getroot().get("line-rate")),
        "CoverageFloorsEnforced": enforce,
        "BelowFloor": below,
        "Status": "failed" if enforce and below else "passed",
        "NamespaceCoverage": rows,
    }
    (destination / "summary.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("artifacts", help="folder with the downloaded matlab-* artifacts")
    parser.add_argument("--output", default=str(ROOT / "artifacts" / "coverage"))
    parser.add_argument("--floors", default=str(FLOORS))
    args = parser.parse_args(argv)

    jobs = read_jobs(args.artifacts)
    if not jobs:
        print(f"::error::No summary.json under {args.artifacts}: no test job reported.")
        return 1
    groups = {}
    for job in jobs:
        groups.setdefault(job["group"], []).append(job)
    failed = False
    notes = []
    for group in sorted(groups):
        members = groups[group]
        if len(members) == 1 and members[0]["count"] == 1:
            enforced = bool(members[0]["summary"].get("CoverageFloorsEnforced"))
            text = (f"{group}: unsharded; its job {'enforced' if enforced else 'reported'} "
                    "the floors itself.")
            print(text)
            notes.append(f"- {text}")
            continue
        try:
            result = merge_group(group, members, args.output, args.floors)
        except MergeError as problem:
            print(f"::error title=Coverage merge::{problem}")
            notes.append(f"- **{group}: {problem}**")
            failed = True
            continue
        table = table_text(result["NamespaceCoverage"])
        verdict = ("floors enforced" if result["CoverageFloorsEnforced"] else "floors reported only")
        print(f"\n{group}: {result['Shards']} shards, {result['TestClasses']} test classes, "
              f"{100 * result['LineCoverage']:.1f}% line coverage ({verdict}).\n{table}\n")
        notes.append(f"### {group}\n\n{result['Shards']} shards, {result['TestClasses']} test "
                     f"classes, {100 * result['LineCoverage']:.1f}% line coverage ({verdict}).\n\n"
                     f"```\n{table}\n```")
        if result["Status"] == "failed":
            print(f"::error title=Coverage floor::{group}: line coverage dropped below its floor "
                  f"in {', '.join(result['BelowFloor'])} (see tools/coverageFloors.json).")
            failed = True
    step_summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if step_summary:
        with open(step_summary, "a", encoding="utf-8") as handle:
            handle.write("## Merged coverage\n\n" + "\n\n".join(notes) + "\n")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
