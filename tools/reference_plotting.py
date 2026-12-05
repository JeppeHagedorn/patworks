"""Capture numerical plot content and labels from pinned PATworks/Agg.

MATLAB uses native Handle Graphics, so these are data and semantic fixtures,
not pixel comparisons.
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
config = ROOT / 'artifacts' / 'matplotlib'
config.mkdir(parents=True, exist_ok=True)
os.environ.setdefault('MPLCONFIGDIR', str(config))

import matplotlib  # noqa: E402

matplotlib.use("Agg")
import matplotlib.colors as mcolors  # noqa: E402
import matplotlib.pyplot as plt  # noqa: E402
from matplotlib.patches import Ellipse  # noqa: E402
import numpy as np  # noqa: E402

with warnings.catch_warnings():
    warnings.simplefilter("ignore", FutureWarning)
    from chemotools.plotting import (  # noqa: E402
        DistancesPlot, ExplainedVariancePlot, FeatureSelectionPlot,
        LoadingsPlot, ScoresPlot, SpectraPlot, add_confidence_ellipse,
        calculate_ylim_for_xlim, get_colors_from_labels,
    )
from reference_models import pack  # noqa: E402


def build_fixture():
    """Render actual source classes and record content before closing them."""
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    if commit != "d6e26c5bd5e652722e74d242021f8b327de34599":
        raise RuntimeError(f"Unexpected upstream commit {commit}")
    cases = []

    def add(name, constructor, inputs, options=None, python_options=None,
            render_options=None, python_render_options=None):
        options = options or {}
        python_options = python_options or {}
        render_options = render_options or {}
        python_render_options = python_render_options or {}
        obj = constructor(*inputs, **python_options)
        fig = obj.show(**python_render_options)
        ax = fig.axes[0]
        data = {}
        if isinstance(obj, SpectraPlot):
            data = {"X": pack(obj.x.reshape(1, -1)), "Y": pack(obj.y)}
            if isinstance(obj, FeatureSelectionPlot):
                regions = obj._get_continuous_regions(~obj.support)
                bounds = np.array([sorted([obj.x[a], obj.x[b]]) for a, b in regions])
                data["Support"] = pack(obj.support.reshape(1, -1))
                data["ExcludedRegions"] = pack(bounds.reshape(-1, 2))
        elif isinstance(obj, ScoresPlot):
            data = {"X": pack(obj.scores[:, obj.components[0], None]),
                    "Y": pack(obj.scores[:, obj.components[1], None])}
        elif isinstance(obj, LoadingsPlot):
            x = np.asarray(ax.lines[0].get_xdata(orig=False))
            data = {"X": pack(x[:, None]),
                    "Y": pack(obj.loadings[:, obj.components])}
        elif isinstance(obj, DistancesPlot):
            data = {"X": pack(obj._x[:, None]), "Y": pack(obj._y[:, None])}
        elif isinstance(obj, ExplainedVariancePlot):
            data = {"X": pack(np.arange(1, len(obj.explained_variance_ratio)+1)[None, :]),
                    "Y": pack(obj.explained_variance_ratio[None, :]),
                    "Cumulative": pack(obj.cumulative_variance[None, :])}
        ellipses = [p for p in ax.patches if isinstance(p, Ellipse)]
        cases.append({
            "name": name, "className": constructor.__name__,
            "inputs": [pack(value) for value in inputs],
            "optionsJson": json.dumps(options),
            "renderOptionsJson": json.dumps(render_options),
            "data": data,
            "xLabel": ax.get_xlabel(), "yLabel": ax.get_ylabel(),
            "title": ax.get_title(),
            "legend": [] if ax.get_legend() is None else [t.get_text() for t in ax.get_legend().get_texts()],
            "lineData": [{"x": pack(line.get_xdata(orig=False)),
                          "y": pack(line.get_ydata(orig=False)),
                          "label": line.get_label()} for line in ax.lines],
            "scatterData": [pack(collection.get_offsets()) for collection in ax.collections],
            "ellipses": [{"center": pack(ellipse.center), "width": ellipse.width,
                          "height": ellipse.height, "angle": ellipse.angle} for ellipse in ellipses],
        })
        plt.close(fig)

    x = np.array([900., 1000., 1100., 1200., 1300., 1400.])
    y = np.array([[1., 1.5, 2.4, 1.9, 1.0, 0.8],
                  [1.4, 1.1, 2.1, 2.3, 1.4, 0.9],
                  [0.8, 1.3, 1.9, 1.6, 1.3, 1.1],
                  [1.2, 1.6, 2.7, 2.0, 1.1, 0.7]])
    groups = np.array(["A", "B", "A", "B"])
    values = np.array([0.1, 0.3, 0.6, 1.2])
    add("spectra_default", SpectraPlot, [x, y])
    add("spectra_custom_labels", SpectraPlot, [x, y],
        {"Labels": ["a", "b", "c", "d"]}, {"labels": ["a", "b", "c", "d"]})
    add("spectra_categorical", SpectraPlot, [x, y],
        {"ColorBy": groups.tolist()}, {"color_by": groups})
    add("spectra_continuous", SpectraPlot, [x, y],
        {"ColorBy": values.tolist(), "ColorMode": "continuous", "Colormap": "viridis"},
        {"color_by": values, "color_mode": "continuous", "colormap": "viridis"})
    add("spectra_zoom", SpectraPlot, [x, y], render_options={"XLim": [1000, 1200]},
        python_render_options={"xlim": (1000, 1200)})
    support = np.array([True, False, False, True, False, True])
    add("selection_descending", FeatureSelectionPlot, [x[::-1], y, support],
        {"SelectionColor": "orange", "SelectionAlpha": 0.3},
        {"selection_color": "orange", "selection_alpha": 0.3})
    scores = np.array([[-1.1, 0.1, 0.5], [0.5, -0.4, 0.8],
                       [1.7, 0.9, -0.3], [0.1, -0.8, 0.2]])
    add("scores_default", ScoresPlot, [scores])
    add("scores_components_ellipse", ScoresPlot, [scores],
        {"Components": [1, 3], "ConfidenceEllipse": 0.9, "Annotations": ["a", "b", "c", "d"]},
        {"components": (0, 2), "confidence_ellipse": 0.9, "annotations": ["a", "b", "c", "d"]})
    add("scores_categorical", ScoresPlot, [scores],
        {"ColorBy": groups.tolist(), "Label": "Train"}, {"color_by": groups, "label": "Train"})
    add("scores_continuous", ScoresPlot, [scores],
        {"ColorBy": values.tolist()}, {"color_by": values})
    loadings = y.T[:, :3]
    add("loadings_default", LoadingsPlot, [loadings])
    add("loadings_multiple", LoadingsPlot, [loadings],
        {"Components": [1, 3], "FeatureNames": x.tolist(), "ComponentLabel": "LV"},
        {"components": [0, 2], "feature_names": x, "component_label": "LV"})
    add("loadings_text", LoadingsPlot, [loadings],
        {"FeatureNames": ["a", "b", "c", "d", "e", "f"]},
        {"feature_names": ["a", "b", "c", "d", "e", "f"]})
    distances = np.array([0.3, 0.7, 0.2, 0.9])
    add("distances_default", DistancesPlot, [distances])
    add("distances_limits", DistancesPlot, [distances],
        {"X": values.tolist(), "ConfidenceLines": [0.7, 0.8], "Marker": "s"},
        {"x": values, "confidence_lines": (0.7, 0.8), "marker": "s"})
    add("distances_categorical", DistancesPlot, [distances],
        {"ColorBy": groups.tolist()}, {"color_by": groups})
    ratios = np.array([0.6, 0.21, 0.12, 0.04])
    add("variance_default", ExplainedVariancePlot, [ratios])
    add("variance_no_threshold", ExplainedVariancePlot, [ratios],
        {"Threshold": []}, {"threshold": None})
    add("variance_custom", ExplainedVariancePlot, [ratios],
        {"Threshold": 0.9}, {"threshold": 0.9},
        {"BarOptions": {"Width": 0.5, "Color": "orange"},
         "LineOptions": {"Color": "purple", "LineWidth": 2}},
        {"bar_kwargs": {"width": 0.5, "color": "orange"},
         "line_kwargs": {"color": "purple", "linewidth": 2}})
    fig, ax = plt.subplots()
    add_confidence_ellipse(ax, scores[:, 0], scores[:, 1], confidence=0.95)
    ellipse = ax.patches[0]
    utilities = {
        "categoricalLabels": pack(groups),
        "categoricalColors": pack(get_colors_from_labels(groups)),
        "continuousLabels": pack(values),
        "viridisColors": pack(get_colors_from_labels(values, "viridis")),
        "ylim": pack(calculate_ylim_for_xlim(x, y, (1000, 1200))),
        "ellipseX": pack(scores[:, 0]), "ellipseY": pack(scores[:, 1]),
        "ellipseCenter": pack(ellipse.center),
        "ellipseWidth": ellipse.width, "ellipseHeight": ellipse.height,
    }
    plt.close(fig)
    return {"schemaVersion": 1,
            "metadata": {"sourceCommit": commit, "matplotlibVersion": matplotlib.__version__,
                         "caseCount": len(cases)}, "cases": cases, "utilities": utilities}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=FIXTURES / "plotting_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False)+"\n", encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} plotting cases")


if __name__ == "__main__":
    main()
