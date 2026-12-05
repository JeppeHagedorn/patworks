"""Generate actual pinned PreprocessingInspector data and figure payloads.

The headless source inspector creates every cumulative step plot. Fixtures
record the plotted line coordinates, public summary, and fully preprocessed
data rather than substituting a separate preprocessing implementation.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import warnings
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
FIXTURES = ROOT / "tests" / "fixtures"
sys.path.insert(0, str(UPSTREAM))
os.environ.setdefault("MPLCONFIGDIR", str(ROOT / "artifacts" / "matplotlib"))

import matplotlib  # noqa: E402
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from sklearn.decomposition import PCA  # noqa: E402
from sklearn.pipeline import Pipeline  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402
from chemotools.feature_selection import IndexSelector  # noqa: E402
with warnings.catch_warnings():
    warnings.simplefilter("ignore", FutureWarning)
    from chemotools.inspector import PreprocessingInspector  # noqa: E402
from chemotools.regression import PLSRegression  # noqa: E402
from chemotools.scatter import StandardNormalVariate  # noqa: E402
from reference_models import pack  # noqa: E402


def build_fixture():
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    expected = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected:
        raise RuntimeError(f"Expected upstream {expected}, found {commit}")
    cases = []
    rng = np.random.default_rng(2300)
    x = rng.normal(size=(24, 8)) * np.arange(1, 9) + np.arange(8) * 3
    y = np.column_stack((x[:, 0] - 0.5*x[:, 4], 2*x[:, 2] + x[:, 7]))
    axis = np.linspace(700, 2100, 8)

    def add(name, configs, targets, explicit_axis=True, optional=True):
        steps = []
        for config in configs:
            kind = config["Kind"]
            if kind == "StandardScaler":
                step = StandardScaler(
                    with_mean=config.get("WithMean", True),
                    with_std=config.get("WithStd", True),
                )
            elif kind in ("StandardNormalVariate", "SNV"):
                step = StandardNormalVariate()
            elif kind == "IndexSelector":
                step = IndexSelector(features=np.asarray(config["Features"]) - 1)
            elif kind == "PCA":
                step = PCA(n_components=config["NumComponents"], svd_solver="full")
            else:
                step = PLSRegression(n_components=config["NumComponents"])
            steps.append((config["Name"], step))
        pipeline = Pipeline(steps).fit(x[:12], None if targets is None else targets[:12])
        arguments = {}
        if explicit_axis:
            arguments["x_axis"] = axis
        if optional:
            arguments.update(X_test=x[12:18], X_val=x[18:])
            if targets is not None:
                arguments.update(y_test=targets[12:18], y_val=targets[18:])
        inspector = PreprocessingInspector(
            pipeline, x[:12], None if targets is None else targets[:12], **arguments,
        )
        datasets = []
        for dataset_name, dataset in inspector.datasets_.items():
            figures = inspector.inspect(dataset_name, color_by=None)
            states = []
            for figure_name, figure in figures.items():
                lines = figure.axes[0].lines
                states.append({
                    "name": figure_name,
                    "X": pack(np.stack([line.get_ydata() for line in lines])),
                    "XAxis": pack(lines[0].get_xdata()),
                })
            datasets.append({
                "name": dataset_name, "X": pack(dataset.X),
                "Y": pack(np.empty(0) if dataset.y is None else dataset.y),
                "preprocessed": pack(inspector._get_preprocessed_data(dataset_name)),
                "states": states,
            })
            inspector.close_figures()
        type_map = {"StandardNormalVariate": "SNV", "PLSRegression": "PLS"}
        summary = inspector.summary().to_dict()
        expected_summary = {
            "PipelineType": summary["pipeline_type"],
            "TotalSteps": summary["total_steps"],
            "NumPreprocessingSteps": summary["n_preprocessing_steps"],
            "NumExcludedSteps": summary["n_excluded_steps"],
            "NumFeatures": summary["n_features"],
            "NumSamples": summary["n_samples"],
            "Steps": [{"Step": s["step"], "Name": s["name"],
                       "Type": type_map.get(s["type"], s["type"])}
                      for s in summary["steps"]],
            "Excluded": [{"Name": s["name"],
                          "Type": type_map.get(s["type"], s["type"])}
                         for s in summary["excluded"]],
        }
        cases.append({
            "name": name, "stepsJson": json.dumps(configs),
            "XAxis": pack(axis if explicit_axis else np.empty(0)),
            "displayXAxis": pack(inspector.x_axis),
            "preprocessedXAxis": pack(inspector._get_preprocessed_x_axis()),
            "datasets": datasets, "summaryJson": json.dumps(expected_summary),
        })
        plt.close("all")

    add("scaled_pca_physical_axis", [
        {"Kind": "StandardScaler", "Name": "center"},
        {"Kind": "PCA", "Name": "model", "NumComponents": 2},
    ], y[:, 0])
    add("successive_selectors_physical_axis", [
        {"Kind": "StandardScaler", "Name": "scaler"},
        {"Kind": "IndexSelector", "Name": "first", "Features": [1, 2, 4, 5, 7, 8]},
        {"Kind": "IndexSelector", "Name": "second", "Features": [1, 3, 6]},
        {"Kind": "PCA", "Name": "model", "NumComponents": 2},
    ], None)
    add("selection_implicit_index_axis", [
        {"Kind": "IndexSelector", "Name": "select", "Features": [2, 4, 6, 8]},
        {"Kind": "StandardScaler", "Name": "scale", "WithMean": False},
        {"Kind": "PLS", "Name": "model", "NumComponents": 2},
    ], y, explicit_axis=False)
    add("snv_preprocessing_only", [
        {"Kind": "SNV", "Name": "snv"},
        {"Kind": "StandardScaler", "Name": "center", "WithStd": False},
    ], None, explicit_axis=False)
    add("single_training_split", [
        {"Kind": "StandardScaler", "Name": "standardscaler"},
        {"Kind": "PCA", "Name": "pca", "NumComponents": 1},
    ], y[:, 0], optional=False)
    add("text_color_targets", [
        {"Kind": "StandardScaler", "Name": "standardscaler"},
        {"Kind": "PCA", "Name": "pca", "NumComponents": 2},
    ], np.tile(np.array(["amber", "blue", "crimson"]), 8))
    return {
        "schemaVersion": 1,
        "metadata": {"sourceCommit": commit, "caseCount": len(cases),
                     "matplotlibVersion": matplotlib.__version__},
        "cases": cases,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=FIXTURES / "preprocessing_inspector_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False) + "\n",
                           encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} preprocessing inspector cases to {destination}")


if __name__ == "__main__":
    main()
