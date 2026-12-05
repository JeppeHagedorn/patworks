"""Generate VIP/SR fixtures using the pinned upstream fitted PLS models.

Run from the repository root with .venv/Scripts/python.exe. This fixture
rebuilds each model separately in MATLAB; no serialized Python model is used.
"""

from __future__ import annotations

import argparse
import importlib.metadata
import json
import platform
import subprocess
import sys
import warnings
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
FIXTURES = ROOT / "tests" / "fixtures"
sys.path.insert(0, str(UPSTREAM))

import numpy as np  # noqa: E402
import sklearn  # noqa: E402
from sklearn.pipeline import make_pipeline  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402

from chemotools.classification import PLSDA  # noqa: E402
from chemotools.feature_selection import SRSelector, VIPSelector  # noqa: E402
from chemotools.regression import PLSRegression  # noqa: E402
from reference_models import pack  # noqa: E402


def build_fixture():
    """Record scores, support, transforms, and inverse transforms upstream."""
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    expected_commit = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected_commit:
        raise RuntimeError(f"Expected upstream {expected_commit}, found {commit}")
    version = importlib.metadata.version("ikpls")
    if version != "6.1.2":
        raise RuntimeError(f"Expected IKPLS 6.1.2, found {version}")
    cases = []

    def add(name, selector, x, y, new_x, options, *, kind="regression",
            prefix=False, threshold=1.0, calibration_x=None):
        constructor = PLSRegression if kind == "regression" else PLSDA
        final = constructor(
            n_components=options.get("NumComponents", 3),
            algorithm=options.get("Algorithm", 1),
            scale=options.get("Scale", True),
        )
        model = make_pipeline(StandardScaler(), final) if prefix else final
        selector_class = VIPSelector if selector == "VIPSelector" else SRSelector
        selector_x = x if calibration_x is None else calibration_x
        with warnings.catch_warnings(record=True):
            warnings.simplefilter("always")
            model.fit(x.copy(), y.copy())
            fitted = selector_class(model, threshold=threshold).fit(selector_x)
            train_result = fitted.transform(selector_x)
            test_result = fitted.transform(new_x)
            inverse = fitted.inverse_transform(test_result)
        cases.append({
            "name": name,
            "selector": selector,
            "modelKind": kind,
            "pipelinePrefix": "standardScaler" if prefix else "none",
            "modelOptionsJson": json.dumps(options),
            "threshold": threshold,
            "Xtrain": pack(x),
            "Ytrain": pack(y),
            "Xselector": pack(selector_x),
            "Xtest": pack(new_x),
            "featureScores": pack(fitted.feature_scores_),
            "supportMask": pack(fitted.get_support()),
            "supportIndices": pack(fitted.get_support(indices=True) + 1),
            "selectedTrain": pack(train_result),
            "selectedTest": pack(test_result),
            "inverseTest": pack(inverse),
            "modelCoef": pack(final.coef_),
        })

    rng = np.random.default_rng(6701)
    x = rng.normal(size=(31, 9))
    x *= np.array([0.2, 1.0, 2.3, 0.8, 1.4, 0.5, 3.0, 1.2, 0.7])
    x += np.linspace(-2.0, 3.0, 9)
    new_x = rng.normal(size=(6, 9)) + np.linspace(-1.5, 2.0, 9)
    beta = rng.normal(size=(9, 3))
    y = x @ beta + np.array([1.0, -2.0, 4.0])
    y += 0.025 * rng.normal(size=y.shape)
    for algorithm in (1, 2):
        for scale in (False, True):
            for response_name, response in (("single", y[:, 0]), ("multi", y)):
                for selector in ("VIPSelector", "SRSelector"):
                    add(
                        f"{selector}_{response_name}_alg{algorithm}_scale{int(scale)}",
                        selector, x, response, new_x,
                        {"NumComponents": 3, "Algorithm": algorithm, "Scale": scale},
                    )
    for algorithm in (1, 2):
        for selector in ("VIPSelector", "SRSelector"):
            add(
                f"{selector}_pipeline_alg{algorithm}", selector,
                x, y, new_x,
                {"NumComponents": 3, "Algorithm": algorithm, "Scale": False},
                prefix=True, threshold=0.75,
            )
    labels = np.tile(np.array(["alpha", "beta", "gamma"]), 11)[:x.shape[0]]
    class_x = x + (labels == "beta")[:, None]*np.linspace(0.3, 1.0, 9)
    for selector in ("VIPSelector", "SRSelector"):
        add(
            f"{selector}_classification", selector, class_x, labels, new_x,
            {"NumComponents": 2, "Algorithm": 1, "Scale": True},
            kind="classification", threshold=0.4,
        )
        add(
            f"{selector}_independently_calibrated_model", selector, x, y, new_x,
            {"NumComponents": 3, "Algorithm": 2, "Scale": False},
            calibration_x=x[4:23]*0.8+np.linspace(0.1, 1.0, 9),
            threshold=2.0,
        )
        add(
            f"{selector}_threshold_zero", selector, x, y[:, 0], new_x,
            {"NumComponents": 2, "Algorithm": 1, "Scale": True},
            threshold=0.0,
        )
    return {
        "schemaVersion": 1,
        "metadata": {
            "sourceRepository": "https://github.com/paucablop/chemotools",
            "sourceCommit": commit,
            "ikplsVersion": version,
            "numpyVersion": np.__version__,
            "sklearnVersion": sklearn.__version__,
            "pythonVersion": platform.python_version(),
            "caseCount": len(cases),
        },
        "cases": cases,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output", type=Path, default=FIXTURES / "model_selection_reference.json"
    )
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(
        json.dumps(fixture, indent=2, allow_nan=False) + "\n", encoding="utf-8"
    )
    print(f"Wrote {fixture['metadata']['caseCount']} model-selection cases to {destination}")


if __name__ == "__main__":
    main()
