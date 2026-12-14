"""Write tools/ciTestTimes.json, the per-class test times that balance CI shards.

Usage (from the repository root, after downloading the matlab-* artifacts of
one or more full CI runs, e.g. with ``gh run download <run> -p 'matlab-*'``):

    python3 tools/ciTestTimes.py <tests.xml> [<tests.xml> ...]

Each argument is a JUnit report written by tools/ciValidate.m. The time of a
class is the mean, over the reports that contain it, of the summed times of
its test cases, rounded up to whole seconds. Pass the reports of the slowest
runner (Windows): the shards are balanced for the job that takes longest.
tools/ciShards.m reads the file; a class missing from it still runs (it is
given the median time), so the file only needs refreshing when the balance
drifts.
"""
import argparse
import collections
import json
import math
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "tools" / "ciTestTimes.json"
COMMENT = [
    "Mean seconds per test class over the JUnit reports of recent full CI runs (Windows base), written by tools/ciTestTimes.py.",
    "tools/ciShards.m balances the CI shards with these times; classes not listed get the median. Regenerate when the shard times drift apart.",
]


def class_times(report):
    """Summed test-case seconds per class of one JUnit report."""
    times = collections.Counter()
    for case in ET.parse(report).getroot().iter("testcase"):
        name = (case.get("classname") or "").split(".")[0].split("/")[0]
        if name:
            times[name] += float(case.get("time") or 0)
    return times


def mean_times(reports):
    totals = collections.Counter()
    counts = collections.Counter()
    for report in reports:
        for name, seconds in class_times(report).items():
            totals[name] += seconds
            counts[name] += 1
    return {name: max(1, math.ceil(totals[name] / counts[name])) for name in totals}


def write(times, output, sources):
    # One class per line, so a refresh reads as a short diff.
    rows = ",\n".join(f'    {json.dumps({"name": name, "seconds": times[name]})}'
                      for name in sorted(times))
    text = (f'{{\n  "_comment": {json.dumps(COMMENT, indent=4)[:-1]}  ],\n'
            f'  "sources": {json.dumps(sources)},\n  "classes": [\n{rows}\n  ]\n}}\n')
    json.loads(text)
    Path(output).write_text(text, encoding="utf-8")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("reports", nargs="+", help="JUnit tests.xml files of ciValidate")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--source", action="append", default=[],
                        help="text recorded under 'sources' (e.g. the run ids)")
    args = parser.parse_args(argv)
    times = mean_times(args.reports)
    write(times, args.output, args.source)
    print(f"{len(times)} classes, {sum(times.values()) / 60:.1f} min in total -> {args.output}")


if __name__ == "__main__":
    main()
