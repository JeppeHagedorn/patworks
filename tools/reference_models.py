"""Generate complete model fixtures from pinned PATworks and IKPLS.

Run from the repository root with .venv/Scripts/python.exe. Arrays store
explicit shapes and column-major data so MATLAB can preserve singleton axes.
No numerical reference implementation is substituted for the actual models.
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

from chemotools.classification import PLSDA  # noqa: E402
from chemotools.regression import PLSRegression  # noqa: E402


def pack(value):
    """Pack an array, preserving shape and nonfinite positions explicitly."""
    array = np.asarray(value)
    text = array.dtype.kind in "OUS"
    flattened = array.ravel(order="F")
    nan, positive, negative = [], [], []
    if text:
        data = [str(item) for item in flattened]
    else:
        numeric = flattened.astype(float)
        nan = (np.flatnonzero(np.isnan(numeric)) + 1).tolist()
        positive = (np.flatnonzero(np.isposinf(numeric)) + 1).tolist()
        negative = (np.flatnonzero(np.isneginf(numeric)) + 1).tolist()
        numeric[~np.isfinite(numeric)] = 0.0
        data = numeric.tolist()
    return {
        "shape": list(array.shape),
        "data": data,
        "text": text,
        "nanIndices": nan,
        "positiveInfIndices": positive,
        "negativeInfIndices": negative,
    }


def append_cases(add, x_train, x_test, grid):
    """No generic transform fixtures: this module writes model payloads."""
    del add, x_train, x_test, grid


def build_fixture():
    """Fit actual upstream models and record all public numerical outputs."""
    version = importlib.metadata.version("ikpls")
    if version != "6.1.2":
        raise RuntimeError(f"Expected IKPLS 6.1.2, found {version}")
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    expected_commit = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected_commit:
        raise RuntimeError(f"Expected upstream {expected_commit}, found {commit}")
    cases = []

    def add(name, kind, x_train, y_train, x_test, options):
        constructor = PLSRegression if kind == "regression" else PLSDA
        python_options = {
            "n_components": options.get("NumComponents", 2),
            "scale": options.get("Scale", True),
            "algorithm": options.get("Algorithm", 1),
            "copy": options.get("Copy", True),
            "dtype": np.float32 if options.get("DType") == "single" else np.float64,
        }
        model = constructor(**python_options)
        with warnings.catch_warnings(record=True):
            warnings.simplefilter("always")
            model.fit(x_train.copy(), y_train.copy())
        train_scores = model.transform(x_train)
        test_scores = model.transform(x_test)
        if kind == "regression":
            # Transform accepts arbitrary responses of the fitted width.
            if y_train.ndim > 1:
                test_y = np.tile(
                    np.mean(y_train, axis=0), (x_test.shape[0], 1)
                ) + np.linspace(-0.2, 0.3, x_test.shape[0])[:, None]
            else:
                test_y = np.mean(y_train) + np.linspace(-0.2, 0.3, x_test.shape[0])
            _, response_scores = model.transform(x_test, test_y)
            reconstructed_x, reconstructed_y = model.inverse_transform(
                test_scores, response_scores
            )
            classes = np.array([], dtype=float)
            centroids = np.empty((0, 0))
            probabilities = np.empty((0, 0))
            decision = np.empty((0, 0))
        else:
            test_y = np.empty((0, 0))
            response_scores = np.empty((0, 0))
            reconstructed_x = model.inverse_transform(test_scores)
            reconstructed_y = np.empty((0, 0))
            classes = model.classes_
            centroids = model.centroids_
            probabilities = model.predict_proba(x_test)
            decision = model.decision_function(x_test)
        entry = {
            "name": name,
            "kind": kind,
            "optionsJson": json.dumps(options),
            "Xtrain": pack(x_train),
            "Ytrain": pack(y_train),
            "Xtest": pack(x_test),
            "Ytest": pack(test_y),
            "prediction": pack(model.predict(x_test)),
            "allPredictions": pack(model.predict_all_components(x_test)),
            "trainXScores": pack(train_scores),
            "testXScores": pack(test_scores),
            "testYScores": pack(response_scores),
            "xWeights": pack(model.x_weights_),
            "xLoadings": pack(model.x_loadings_),
            "xRotations": pack(model.x_rotations_),
            "yWeights": pack(model.y_weights_),
            "yLoadings": pack(model.y_loadings_),
            "yRotations": pack(model.y_rotations_),
            "coef": pack(model.coef_),
            "intercept": pack(model.intercept_),
            "xMean": pack(model.inner_.X_mean),
            "yMean": pack(model.inner_.Y_mean),
            "xStd": pack(
                model.inner_.X_std if model.scale else np.ones((1, x_train.shape[1]))
            ),
            "yStd": pack(
                model.inner_.Y_std if model.scale else np.ones((1, model.coef_.shape[0]))
            ),
            "componentCoefficients": pack(model.inner_.B),
            "explainedX": pack(model.explained_x_variance_ratio_),
            "explainedY": pack(model.explained_y_variance_ratio_),
            "reconstructedX": pack(reconstructed_x),
            "reconstructedY": pack(reconstructed_y),
            "classes": pack(classes),
            "centroids": pack(centroids),
            "probabilities": pack(probabilities),
            "decision": pack(decision),
            "maxStableComponents": model.max_stable_components_,
            "score": model.score(x_train, y_train),
            "scoreWeights": pack(np.arange(1, x_train.shape[0] + 1, dtype=float)),
            "weightedScore": model.score(
                x_train, y_train,
                sample_weight=np.arange(1, x_train.shape[0] + 1, dtype=float),
            ),
            "featureNames": pack(model.get_feature_names_out()),
        }
        cases.append(entry)

    rng = np.random.default_rng(2300)
    x = rng.normal(size=(28, 7))
    x[:, 1] *= 0.2
    x[:, 2] *= 3.0
    x += np.linspace(-1.0, 2.0, 7)
    x_new = rng.normal(size=(5, 7)) + np.linspace(-1.0, 2.0, 7)
    beta = rng.normal(size=(7, 3))
    multi_y = x @ beta + np.array([2.0, -4.0, 1.5])
    multi_y += 0.02 * rng.normal(size=multi_y.shape)
    single_y = multi_y[:, 0]
    for algorithm in (1, 2):
        for scale in (False, True):
            suffix = f"alg{algorithm}_{'scaled' if scale else 'centered'}"
            options = {"NumComponents": 4, "Scale": scale, "Algorithm": algorithm}
            add(f"univariate_{suffix}", "regression", x, single_y, x_new, options)
            add(f"multivariate_{suffix}", "regression", x, multi_y, x_new, options)
    add(
        "single_precision", "regression", x, multi_y, x_new,
        {"NumComponents": 3, "DType": "single"},
    )
    add(
        "copy_false", "regression", x, multi_y, x_new,
        {"NumComponents": 3, "Copy": False},
    )
    x_wide = rng.normal(size=(10, 17))
    y_wide = x_wide[:, :3] @ np.array([[1.2, -0.4], [-0.3, 1.7], [0.6, 0.2]])
    add(
        "wide_predictors", "regression", x_wide, y_wide,
        rng.normal(size=(4, 17)), {"NumComponents": 4},
    )
    x_few = rng.normal(size=(24, 3))
    y_many = x_few @ rng.normal(size=(3, 5)) + 0.02 * rng.normal(size=(24, 5))
    for algorithm in (1, 2):
        add(
            f"more_responses_than_predictors_alg{algorithm}", "regression",
            x_few, y_many, rng.normal(size=(4, 3)),
            {"NumComponents": 3, "Algorithm": algorithm},
        )
    t = np.linspace(-1.0, 1.0, 12)
    rank_one = np.column_stack((t, 2*t, 3*t))
    for algorithm in (1, 2):
        add(
            f"rank_deficient_alg{algorithm}", "regression", rank_one,
            5*t+2, rank_one[:4], {"NumComponents": 3, "Algorithm": algorithm},
        )
    add(
        "constant_response", "regression", x[:, :3], np.full(28, 7.0),
        x_new[:, :3], {"NumComponents": 2},
    )
    add(
        "constant_predictors", "regression", np.ones((12, 3)), t,
        np.ones((4, 3)), {"NumComponents": 2},
    )

    class_centers = np.array([[-3.0, -1.0, 0.5], [0.0, 3.0, -1.0], [3.0, -1.0, 1.0]])
    class_x = np.repeat(class_centers, 8, axis=0) + rng.normal(scale=0.2, size=(24, 3))
    labels = np.repeat(np.array(["amber", "blue", "crimson"]), 8)
    class_new = class_centers + np.array([[0.2, 0.1, -0.1], [-0.1, 0.2, 0.1], [0.1, -0.1, 0.2]])
    for algorithm in (1, 2):
        add(
            f"multiclass_strings_alg{algorithm}", "classification", class_x,
            labels, class_new, {"NumComponents": 2, "Algorithm": algorithm},
        )
    binary_x = class_x[np.r_[0:8, 16:24]]
    binary_labels = np.repeat(np.array([-4, 9]), 8)
    add(
        "binary_numeric", "classification", binary_x, binary_labels,
        class_new[[0, 2]], {"NumComponents": 2},
    )
    add(
        "multiclass_centered", "classification", class_x, labels, class_new,
        {"NumComponents": 2, "Scale": False},
    )
    add(
        "one_class", "classification", class_x[:8], np.repeat("only", 8),
        class_new, {"NumComponents": 2},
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
    parser.add_argument("--output", type=Path, default=FIXTURES / "models_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} model cases to {destination}")


if __name__ == "__main__":
    main()
