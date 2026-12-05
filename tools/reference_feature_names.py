"""Record actual upstream feature-name defaults and validation behavior."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
FIXTURES = ROOT / "tests" / "fixtures"
sys.path.insert(0, str(UPSTREAM))

import numpy as np  # noqa: E402
from sklearn.decomposition import PCA  # noqa: E402
from sklearn.pipeline import Pipeline  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402
from chemotools.adaptation import PiecewiseDirectStandardization, XAxisInterpolator  # noqa: E402
from chemotools.baseline import LinearCorrection  # noqa: E402
from chemotools.classification import PLSDA  # noqa: E402
from chemotools.feature_selection import IndexSelector  # noqa: E402
from chemotools.regression import PLSRegression  # noqa: E402
from chemotools.scale import ParetoScaler  # noqa: E402
from chemotools.scatter import StandardNormalVariate  # noqa: E402
from reference_models import pack  # noqa: E402


def build_fixture():
    commit = subprocess.run(["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
                            check=True, text=True, capture_output=True).stdout.strip()
    expected = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected:
        raise RuntimeError(f"Expected upstream {expected}, found {commit}")
    sample = np.arange(1, 13, dtype=float)[:, None]
    feature = np.arange(1, 6, dtype=float)
    grid = np.linspace(-1, 1, 5)
    x = 2+0.1*sample+np.sin(0.3*sample)*grid+np.cos(0.17*sample)*grid**2+0.02*np.sin(sample*feature)
    y = np.sin(0.7*sample)+0.2*sample
    labels = np.resize(np.array(["amber", "blue", "crimson"]), 12)
    custom = np.array(["a", "b", "c", "d", "e"])
    cases = []
    for kind in ("snv", "pareto", "standard", "linear", "pds", "pca", "pls", "plsda", "interpolator", "pipeline_pca", "pipeline_pls"):
        fit_args = {}
        transform_args = {}
        response = y
        if kind == "snv":
            model = StandardNormalVariate()
        elif kind == "pareto":
            model = ParetoScaler()
        elif kind == "standard":
            model = StandardScaler()
        elif kind == "linear":
            model = LinearCorrection()
        elif kind == "pds":
            model = PiecewiseDirectStandardization(window_length=1, n_components=1)
            fit_args["X_source"] = 1.05*x+0.02*grid
        elif kind == "pca":
            model = PCA(n_components=2, svd_solver="full")
        elif kind == "pls":
            model = PLSRegression(n_components=2)
        elif kind == "plsda":
            model = PLSDA(n_components=2)
            response = labels
        elif kind == "interpolator":
            model = XAxisInterpolator(common_x_axis=np.array([-1, 0, 0.5, 1, 2, 4, 5]))
            transform_args["x_axis"] = np.arange(5)
        else:
            final = PCA(n_components=2, svd_solver="full") if kind == "pipeline_pca" else PLSRegression(n_components=2)
            model = Pipeline([("select", IndexSelector(features=[0, 2, 4])),
                              ("scale", StandardScaler()), ("model", final)])
        before_fit_raises = False
        try:
            model.get_feature_names_out()
        except Exception:
            before_fit_raises = True
        model.fit(x, response, **fit_args)
        names = model.get_feature_names_out()
        custom_names = model.get_feature_names_out(custom)
        wrong_raises = False
        wrong_names = np.empty(0, dtype=str)
        try:
            wrong_names = model.get_feature_names_out(custom[:4])
        except Exception:
            wrong_raises = True
        transformed = model.transform(x, **transform_args)
        if isinstance(transformed, tuple):
            transformed = transformed[0]
        cases.append({
            "name": kind, "X": pack(x), "Y": pack(response),
            "source": pack(fit_args.get("X_source", np.empty((0, 0)))),
            "defaultNames": pack(names), "inputNames": pack(custom),
            "customNames": pack(custom_names), "wrongNames": pack(wrong_names),
            "beforeFitRaises": before_fit_raises, "wrongCountRaises": wrong_raises,
            "outputWidth": transformed.shape[1],
        })
    return {"schemaVersion": 1, "metadata": {"sourceCommit": commit,
            "numpyVersion": np.__version__, "caseCount": len(cases)}, "cases": cases}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=FIXTURES / "feature_names_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False)+"\n", encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} feature-name cases to {destination}")


if __name__ == "__main__":
    main()
