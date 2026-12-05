"""Capture actual pinned Agg regression diagnostic plots for MATLAB tests."""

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
config = ROOT / "artifacts" / "matplotlib"
config.mkdir(parents=True, exist_ok=True)
os.environ.setdefault("MPLCONFIGDIR", str(config))

import matplotlib  # noqa: E402

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import scipy  # noqa: E402

with warnings.catch_warnings():
    warnings.simplefilter("ignore", FutureWarning)
    from chemotools.plotting import (  # noqa: E402
        PredictedVsActualPlot, QQPlot, ResidualDistributionPlot, YResidualsPlot,
    )
from reference_models import pack  # noqa: E402


def build_fixture():
    """Read source computed attributes and actual rendered primitive data."""
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    if commit != "d6e26c5bd5e652722e74d242021f8b327de34599":
        raise RuntimeError(f"Unexpected upstream commit {commit}")
    cases = []

    def add(name, constructor, inputs, options=None, python_options=None,
            render_options=None, python_render_options=None):
        options, python_options = options or {}, python_options or {}
        render_options, python_render_options = render_options or {}, python_render_options or {}
        with warnings.catch_warnings(record=True):
            warnings.simplefilter("always")
            obj = constructor(*inputs, **python_options)
            fig = obj.show(**python_render_options)
        ax = fig.axes[0]
        if isinstance(obj, PredictedVsActualPlot):
            actual = np.asarray(obj.y_true_1d)
            predicted = np.asarray(obj.y_pred_1d)
            limits = np.array([min(actual.min(), predicted.min()), max(actual.max(), predicted.max())])
            data = {"X": actual, "Y": predicted, "IdealX": limits, "IdealY": limits}
        elif isinstance(obj, YResidualsPlot):
            data = {"X": obj.x_axis, "Y": obj.residuals_1d,
                    "BandLower": np.empty(0), "BandUpper": np.empty(0), "NStd": np.empty(0)}
            if obj.add_confidence_band is not None:
                red_lines = [line for line in ax.lines if line.get_color() == "red"]
                values = [float(np.asarray(line.get_ydata())[0]) for line in red_lines]
                data["BandLower"], data["BandUpper"] = min(values), max(values)
                data["NStd"] = 2 if isinstance(obj.add_confidence_band, bool) else obj.add_confidence_band
        elif isinstance(obj, QQPlot):
            reference = np.array([obj.theoretical_quantiles.min(), obj.theoretical_quantiles.max()])
            data = {"X": obj.theoretical_quantiles, "Y": obj.sample_quantiles,
                    "Slope": obj.slope, "Intercept": obj.intercept, "RValue": obj.r_value,
                    "ReferenceX": reference, "ReferenceY": obj.slope * reference + obj.intercept,
                    "BandLower": np.empty(0), "BandUpper": np.empty(0), "ConfidenceLevel": np.empty(0)}
            if obj.add_confidence_band is not None:
                polygon = ax.collections[-1].get_paths()[0].vertices
                lower, upper = [], []
                for coordinate in obj.theoretical_quantiles:
                    values = polygon[polygon[:, 0] == coordinate, 1]
                    lower.append(values.min())
                    upper.append(values.max())
                data["BandLower"], data["BandUpper"] = np.asarray(lower), np.asarray(upper)
                data["ConfidenceLevel"] = .95 if isinstance(obj.add_confidence_band, bool) else obj.add_confidence_band
        else:
            patches = ax.patches
            edges = [patches[0].get_x()] + [patch.get_x() + patch.get_width() for patch in patches]
            data = {"Edges": np.asarray(edges), "Counts": np.array([patch.get_height() for patch in patches]),
                    "Mean": obj.mean, "Std": obj.std, "Skewness": obj.skewness, "Kurtosis": obj.kurtosis,
                    "NormalX": np.empty(0), "NormalY": np.empty(0)}
            if obj.add_normal_curve and obj.density:
                data["NormalX"] = ax.lines[0].get_xdata()
                data["NormalY"] = ax.lines[0].get_ydata()
        cases.append({
            "name": name, "className": constructor.__name__,
            "inputs": [pack(value) for value in inputs],
            "optionsJson": json.dumps(options, sort_keys=True),
            "renderOptionsJson": json.dumps(render_options, sort_keys=True),
            "data": {key: pack(value) for key, value in data.items()},
            "xLabel": ax.get_xlabel(), "yLabel": ax.get_ylabel(), "title": ax.get_title(),
            "legend": [] if ax.get_legend() is None else [item.get_text() for item in ax.get_legend().get_texts()],
            "annotationText": [item.get_text() for item in ax.texts if constructor != ResidualDistributionPlot],
            "colorbarLabel": "" if len(fig.axes) == 1 else fig.axes[1].get_ylabel(),
            "histogramOverride": constructor == ResidualDistributionPlot and "Bins" in render_options,
        })
        plt.close(fig)

    residual = np.array([-1.7, -.4, .1, -.8, .3, 1.4, .7, -.2, 2.1, -.6, .2, .9])
    actual = np.linspace(-2, 3, residual.size)
    predicted = actual + residual * .3
    groups = np.array(["A", "B", "A", "C"] * 3)
    color_values = np.linspace(.1, 2.0, residual.size)
    annotations = [f"s{i}" for i in range(residual.size)]
    multi = np.column_stack([residual, residual[::-1] * 2 + .4])
    add("predicted_default", PredictedVsActualPlot, [actual, predicted])
    add("predicted_labeled", PredictedVsActualPlot, [actual, predicted],
        {"Label": "Train", "Color": "orange", "Marker": "s"},
        {"label": "Train", "color": "orange", "marker": "s"})
    add("predicted_categorical", PredictedVsActualPlot, [actual, predicted],
        {"ColorBy": groups.tolist()}, {"color_by": groups})
    add("predicted_continuous", PredictedVsActualPlot, [actual, predicted],
        {"ColorBy": color_values.tolist(), "ColorMode": "continuous", "Colormap": "viridis"},
        {"color_by": color_values, "color_mode": "continuous", "colormap": "viridis"})
    add("predicted_no_ideal", PredictedVsActualPlot, [actual, predicted],
        {"AddIdealLine": False}, {"add_ideal_line": False})
    add("predicted_multiy", PredictedVsActualPlot, [np.column_stack([actual, actual * 3]), np.column_stack([predicted, predicted * 2])],
        {"TargetIndex": 2}, {"target_index": 1})
    add("residuals_default", YResidualsPlot, [residual])
    add("residuals_x_band", YResidualsPlot, [residual],
        {"XValues": predicted.tolist(), "AddConfidenceBand": 1.5, "Annotations": annotations},
        {"x_values": predicted, "add_confidence_band": 1.5, "annotations": annotations})
    add("residuals_boolean_false_band", YResidualsPlot, [residual],
        {"AddConfidenceBand": False, "AddZeroLine": False},
        {"add_confidence_band": False, "add_zero_line": False})
    add("residuals_categorical", YResidualsPlot, [residual],
        {"ColorBy": groups.tolist(), "Label": ""}, {"color_by": groups, "label": ""})
    add("residuals_continuous", YResidualsPlot, [residual],
        {"ColorBy": color_values.tolist(), "ColorbarLabel": "Concentration"},
        {"color_by": color_values, "colorbar_label": "Concentration"})
    add("residuals_multiy", YResidualsPlot, [multi], {"TargetIndex": 2}, {"target_index": 1})
    add("qq_default", QQPlot, [residual])
    add("qq_band_annotated", QQPlot, [residual],
        {"AddConfidenceBand": .9, "Annotations": annotations},
        {"add_confidence_band": .9, "annotations": annotations})
    add("qq_boolean_false_band", QQPlot, [residual],
        {"AddConfidenceBand": False, "AddReferenceLine": False},
        {"add_confidence_band": False, "add_reference_line": False})
    add("qq_multiy", QQPlot, [multi], {"TargetIndex": 2}, {"target_index": 1})
    add("qq_constant", QQPlot, [np.repeat(2.0, 8)])
    add("distribution_default", ResidualDistributionPlot, [residual])
    for rule in ("fd", "doane", "scott", "rice", "sturges", "sqrt", "stone"):
        add(f"distribution_{rule}", ResidualDistributionPlot, [residual], {"Bins": rule}, {"bins": rule})
    add("distribution_count", ResidualDistributionPlot, [residual],
        {"Bins": 5, "Density": False}, {"bins": 5, "density": False})
    add("distribution_edges", ResidualDistributionPlot, [residual],
        {"Bins": [-2, -.5, 0, .5, 2.5], "AddNormalCurve": False, "AddStats": False},
        {"bins": [-2, -.5, 0, .5, 2.5], "add_normal_curve": False, "add_stats": False})
    add("distribution_multiy", ResidualDistributionPlot, [multi], {"TargetIndex": 2}, {"target_index": 1})
    add("distribution_last_target", ResidualDistributionPlot, [multi], {"TargetIndex": -1}, {"target_index": -1})
    add("distribution_constant", ResidualDistributionPlot, [np.repeat(2.0, 8)])
    add("distribution_render_bins", ResidualDistributionPlot, [residual],
        {"Bins": 4}, {"bins": 4}, {"Bins": 7}, {"bins": 7})
    return {"schemaVersion": 1,
            "metadata": {"sourceCommit": commit, "matplotlibVersion": matplotlib.__version__,
                         "numpyVersion": np.__version__, "scipyVersion": scipy.__version__, "caseCount": len(cases)},
            "cases": cases}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=FIXTURES / "plotting_diagnostics_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} diagnostic plot cases to {destination}")


if __name__ == "__main__":
    main()
