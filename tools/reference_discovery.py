"""Record pinned discovery behavior and the explicit native API adaptation.

Python's all_functions includes implementation helpers and all_displays
matches the literal class suffix Display. Native discovery reports the
supported callable surface and concrete plot classes, with differences
recorded here instead of manufacturing callable placeholders.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import warnings
from pathlib import Path

from auditDemoCoverage import native_companion_records
from auditPort import PYTHON_SYMBOL_MAP

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "upstream" / "chemotools"))
sys.dont_write_bytecode = True
config = ROOT / "artifacts" / "matplotlib"
config.mkdir(parents=True, exist_ok=True)
os.environ.setdefault("MPLCONFIGDIR", str(config))
warnings.simplefilter("ignore", FutureWarning)

from chemotools.utils import all_displays, all_estimators, all_functions  # noqa: E402

FILTERS = ["classifier", "regressor", "cluster", "transformer", "selector", "outlier"]
FUNCTIONS = {
    "add_confidence_ellipse": "patworks.plotting.addConfidenceEllipse",
    "add_offset": "patworks.adaptation.addOffset",
    "annotate_points": "patworks.plotting.annotatePoints",
    "calculate_ylim_for_xlim": "patworks.plotting.calculateYLimForXLim",
    "check_metadata_function": "patworks.adaptation.checkMetadataFunction",
    "divide_by_reference": "patworks.adaptation.divideByReference",
    "get_colors_from_labels": "patworks.plotting.getColorsFromLabels",
    "is_displayable": "patworks.plotting.isDisplayable",
    "scale_by_factor": "patworks.adaptation.scaleByFactor",
    "setup_figure": "patworks.plotting.setupFigure",
    "subtract_reference": "patworks.adaptation.subtractReference",
}
DISPLAYS = ["DistancesPlot", "ExplainedVariancePlot", "FeatureSelectionPlot", "LoadingsPlot",
            "PredictedVsActualPlot", "QQPlot", "ResidualDistributionPlot", "ScoresPlot",
            "SpectraPlot", "YResidualsPlot"]


def main():
    by_type = {key: {name for name, _ in all_estimators(key)} for key in FILTERS}
    estimator_map = {}
    for name, cls in all_estimators():
        package = cls.__module__.split(".")[1]
        matlab_pkg, matlab_name = PYTHON_SYMBOL_MAP.get((package, name), (package, name))
        types = [key for key in FILTERS if name in by_type[key]]
        if matlab_name in estimator_map:
            existing_types = set(estimator_map[matlab_name]["types"])
            estimator_map[matlab_name]["types"] = [
                key for key in FILTERS if key in existing_types or key in types
            ]
        else:
            estimator_map[matlab_name] = {
                "name": matlab_name,
                "matlab": f"patworks.{matlab_pkg}.{matlab_name}",
                "types": types,
            }
    estimators = sorted(estimator_map.values(), key=lambda item: item["name"])
    functions = [{"name": target.rsplit(".", 1)[1], "matlab": target, "pythonName": source}
                 for source, target in FUNCTIONS.items()]
    functions.sort(key=lambda item: item["name"])
    displays = [{"name": name, "matlab": f"patworks.plotting.{name}"} for name in DISPLAYS]
    source_functions = [{"name": name, "module": function.__module__,
                         "nativePublicCallable": FUNCTIONS.get(name)}
                        for name, function in all_functions()]
    commit = subprocess.run(["git", "-C", str(ROOT / "upstream" / "chemotools"), "rev-parse", "HEAD"],
                            check=True, text=True, capture_output=True).stdout.strip()
    expected = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected:
        raise RuntimeError(f"Expected {expected}, got {commit}")
    fixture = {
        "sourceCommit": commit,
        "estimators": estimators,
        "displays": displays,
        "functions": functions,
        "sourceDisplays": [{"name": name, "module": cls.__module__} for name, cls in all_displays()],
        "sourceFunctions": source_functions,
        "adapterDifferences": [
            "allEstimators preserves source estimator names and mixin filters, excluding native-only companions such as PCA.",
            "allDisplays returns ten concrete native plot implementations; upstream's suffix filter returns only the abstract Display protocol.",
            "allFunctions returns supported native public plotting/adaptation functions, excluding incidental Python implementation helpers, discovery itself, and datasets.",
            "All discovery results are sorted N-by-2 cell arrays of names and constructor/function handles; discovery does not execute the callables.",
        ],
    }
    target = ROOT / "+patworks" / "+utils" / "+internal"
    target.mkdir(parents=True, exist_ok=True)
    catalog = {key: fixture[key] for key in ("sourceCommit", "estimators", "displays", "functions")}
    catalog["nativeCompanions"] = native_companion_records()
    (target / "discovery.json").write_text(json.dumps(catalog, indent=2)+"\n", encoding="utf-8")
    (ROOT / "tests" / "fixtures" / "discovery_reference.json").write_text(
        json.dumps(fixture, indent=2)+"\n", encoding="utf-8")
    print(f"Wrote {len(estimators)} estimators, {len(displays)} displays, {len(functions)} native functions; "
          f"recorded all {len(source_functions)} source-discovered functions.")


if __name__ == "__main__":
    main()
