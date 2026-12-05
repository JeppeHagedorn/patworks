"""Record complete outlier outputs from pinned PATworks and full-SVD PCA.

Run from the repository root with .venv/Scripts/python.exe. This evaluates
the actual upstream detectors, including their batch-dependent leverage and
signed multiresponse StudentizedResiduals conventions.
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
import scipy  # noqa: E402
import sklearn  # noqa: E402
from sklearn.decomposition import PCA  # noqa: E402
from sklearn.pipeline import Pipeline  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402

from chemotools.classification import PLSDA  # noqa: E402
from chemotools.feature_selection import IndexSelector  # noqa: E402
from chemotools.outliers import (  # noqa: E402
    DModX, HotellingT2, Leverage, QResiduals, StudentizedResiduals,
)
from chemotools.regression import PLSRegression  # noqa: E402
from chemotools.scatter import StandardNormalVariate  # noqa: E402
from reference_models import pack  # noqa: E402


def build_fixture():
    """Fit genuine source models, then calibrate their outlier detectors."""
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"], check=True,
        text=True, capture_output=True,
    ).stdout.strip()
    expected = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected:
        raise RuntimeError(f"Expected upstream {expected}, found {commit}")
    if importlib.metadata.version("ikpls") != "6.1.2":
        raise RuntimeError("Model fixtures require pinned IKPLS 6.1.2")
    classes = {
        "DModX": DModX, "HotellingT2": HotellingT2,
        "QResiduals": QResiduals, "Leverage": Leverage,
        "StudentizedResiduals": StudentizedResiduals,
    }
    cases = []

    def add(name, kind, x_train, y_train, x_cal, y_cal, x_test, y_test,
            model_options, detector_kind, detector_options=None, prefix=None):
        detector_options = detector_options or {}
        prefix = prefix or []
        count = model_options.get("NumComponents", 2)
        if kind == "pca":
            estimator = PCA(n_components=count, svd_solver="full")
        else:
            constructor = PLSRegression if kind == "pls" else PLSDA
            estimator = constructor(
                n_components=count, scale=model_options.get("Scale", True),
                algorithm=model_options.get("Algorithm", 1),
            )
        steps = []
        for index, config in enumerate(prefix):
            if config["kind"] == "StandardScaler":
                step = StandardScaler()
            elif config["kind"] == "StandardNormalVariate":
                step = StandardNormalVariate()
            else:
                # MATLAB indices are intentionally one-based in the fixture.
                step = IndexSelector(features=np.asarray(config["features"]) - 1)
            steps.append((f"prefix{index}", step))
        model = Pipeline(steps + [("model", estimator)]) if steps else estimator
        constructor_options = {
            "confidence": detector_options.get("Confidence", 0.95),
        }
        if detector_kind == "DModX":
            constructor_options["mean_centered"] = detector_options.get("MeanCentered", True)
        if detector_kind == "QResiduals":
            constructor_options["method"] = detector_options.get("Method", "jackson-mudholkar")
        is_studentized = detector_kind == "StudentizedResiduals"
        with warnings.catch_warnings(record=True):
            warnings.simplefilter("always")
            model.fit(x_train.copy(), None if kind == "pca" else y_train.copy())
            detector = classes[detector_kind](model, **constructor_options)
            # Detector calibration must not refit either the prefix or model.
            detector.fit(x_cal, y_cal if is_studentized else None)
            cal_stats = detector.predict_residuals(x_cal, y_cal if is_studentized else None)
            test_stats = detector.predict_residuals(x_test, y_test if is_studentized else None)
            unchecked = detector.predict_residuals(
                x_test, y_test if is_studentized else None, validate=False,
            )
            cal_labels = detector.predict(x_cal, y_cal if is_studentized else None)
            test_labels = detector.predict(x_test, y_test if is_studentized else None)
            scores = np.empty(0) if is_studentized else detector.score_samples(x_test)
            fit_stats = detector.fit_predict_residuals(x_cal, y_cal if is_studentized else None)
            fit_labels = np.empty(0) if is_studentized else detector.fit_predict(x_cal)
        cases.append({
            "name": name,
            "modelKind": kind,
            "modelOptionsJson": json.dumps(model_options, sort_keys=True),
            "detectorKind": detector_kind,
            "detectorOptionsJson": json.dumps(detector_options, sort_keys=True),
            "prefixJson": json.dumps(prefix, sort_keys=True),
            "Xtrain": pack(x_train), "Ytrain": pack(y_train),
            "Xcal": pack(x_cal), "Ycal": pack(y_cal),
            "Xtest": pack(x_test), "Ytest": pack(y_test),
            "criticalValue": pack(detector.critical_value_),
            "calStats": pack(cal_stats), "testStats": pack(test_stats),
            "uncheckedStats": pack(unchecked),
            "calLabels": pack(cal_labels), "testLabels": pack(test_labels),
            "scoreSamples": pack(scores), "fitStats": pack(fit_stats),
            "fitLabels": pack(fit_labels),
            "numFeaturesIn": detector.n_features_in_,
            "numModelFeatures": estimator.n_features_in_,
            "numComponents": detector.n_components_,
            "numSamples": detector.n_samples_,
            "trainSSE": pack(getattr(detector, "train_sse_", np.empty(0))),
            "meanAdjustment": pack(getattr(detector, "A0_", np.empty(0))),
            "pcaMean": pack(estimator.mean_ if kind == "pca" else np.empty(0)),
            "pcaComponents": pack(estimator.components_ if kind == "pca" else np.empty((0, 0))),
            "pcaVariance": pack(estimator.explained_variance_ if kind == "pca" else np.empty(0)),
            "pcaVarianceRatio": pack(estimator.explained_variance_ratio_ if kind == "pca" else np.empty(0)),
            "pcaSingularValues": pack(estimator.singular_values_ if kind == "pca" else np.empty(0)),
            "pcaNoiseVariance": pack(estimator.noise_variance_ if kind == "pca" else np.empty(0)),
        })

    rng = np.random.default_rng(2300)
    basis = rng.normal(size=(3, 7))
    scales = np.array([0.3, 1.1, 2.5, 0.8, 4.0, 1.5, 3.0])
    offsets = np.array([5, -2, 11, 1, 20, -7, 2])
    latent = rng.normal(size=(54, 3))
    x = (latent @ basis + rng.normal(scale=0.18, size=(54, 7))) * scales + offsets
    y = latent @ np.array([[2.0, -0.7], [-1.0, 1.5], [0.8, 0.2]]) + rng.normal(scale=0.25, size=(54, 2))
    # Deliberately use a calibration subset independent of model training.
    x_train, x_cal, x_test = x[:32], x[32:46], x[46:]
    y_train, y_cal, y_test = y[:32], y[32:46], y[46:]
    x_test = x_test.copy()
    x_test[-1] += np.array([2, -1, 5, 3, -6, 4, 1])
    for model_kind in ("pca", "pls"):
        for detector_kind in ("DModX", "HotellingT2", "Leverage"):
            add(f"{model_kind}_{detector_kind.lower()}", model_kind,
                x_train, y_train, x_cal, y_cal, x_test, y_test,
                {"NumComponents": 2}, detector_kind)
        for method in ("jackson-mudholkar", "chi-square", "percentile"):
            add(f"{model_kind}_q_{method.replace('-', '_')}", model_kind,
                x_train, y_train, x_cal, y_cal, x_test, y_test,
                {"NumComponents": 2}, "QResiduals", {"Method": method})
    add("pls_uncentered_dmodx", "pls", x_train, y_train[:, 0], x_cal,
        y_cal[:, 0], x_test, y_test[:, 0], {"NumComponents": 3, "Scale": False},
        "DModX", {"MeanCentered": False, "Confidence": 0.99})
    add("pls_algorithm2_hotelling", "pls", x_train, y_train, x_cal, y_cal,
        x_test, y_test, {"NumComponents": 3, "Algorithm": 2},
        "HotellingT2", {"Confidence": 0.9})
    for q in (1, 2):
        yy_train = y_train[:, 0] if q == 1 else y_train
        yy_cal = y_cal[:, 0] if q == 1 else y_cal
        yy_test = y_test[:, 0] if q == 1 else y_test
        add(f"studentized_{q}response", "pls", x_train, yy_train, x_cal,
            yy_cal, x_test, yy_test, {"NumComponents": 2}, "StudentizedResiduals")
    prefix_scaler = [{"kind": "StandardScaler"}]
    for detector_kind in ("DModX", "HotellingT2", "QResiduals", "Leverage"):
        add(f"scaled_pca_{detector_kind.lower()}", "pca", x_train, y_train,
            x_cal, y_cal, x_test, y_test, {"NumComponents": 2},
            detector_kind, prefix=prefix_scaler)
    add("scaled_pls_studentized", "pls", x_train, y_train, x_cal, y_cal,
        x_test, y_test, {"NumComponents": 2}, "StudentizedResiduals",
        prefix=prefix_scaler)
    selected = [{"kind": "IndexSelector", "features": [1, 3, 4, 6, 7]}]
    add("selected_pca_dmodx_raw_width_dof", "pca", x_train, y_train,
        x_cal, y_cal, x_test, y_test, {"NumComponents": 2}, "DModX", prefix=selected)
    add("snv_scaled_pls_q", "pls", x_train, y_train, x_cal, y_cal,
        x_test, y_test, {"NumComponents": 2}, "QResiduals", {"Method": "percentile"},
        prefix=[{"kind": "StandardNormalVariate"}, {"kind": "StandardScaler"}])

    labels = np.repeat(np.array(["amber", "blue", "crimson"]), 12)
    class_centers = rng.normal(size=(3, 7)) * 3
    class_x = np.repeat(class_centers, 12, axis=0) + rng.normal(scale=0.4, size=(36, 7))
    class_new = np.vstack([class_centers + rng.normal(scale=0.5, size=(3, 7)) for _ in range(3)])
    for detector_kind in ("DModX", "HotellingT2", "QResiduals", "Leverage"):
        add(f"plsda_{detector_kind.lower()}", "plsda", class_x, labels,
            class_x, labels, class_new, np.empty(0), {"NumComponents": 2}, detector_kind)
    numeric_labels = np.repeat(np.array([-4, 3, 9]), 12)
    observed_cal = numeric_labels.copy()
    observed_cal[::7] = np.roll(numeric_labels, 12)[::7]
    observed_test = np.tile(np.array([-4, 3, 9]), 3)
    observed_test[[1, 7]] = np.array([9, -4])
    for algorithm in (1, 2):
        add(f"studentized_plsda_numeric_algorithm{algorithm}", "plsda",
            class_x, numeric_labels, class_x, observed_cal, class_new,
            observed_test, {"NumComponents": 2, "Algorithm": algorithm},
            "StudentizedResiduals")
    add("studentized_plsda_numeric_scaled_pipeline", "plsda", class_x,
        numeric_labels, class_x, observed_cal, class_new, observed_test,
        {"NumComponents": 2}, "StudentizedResiduals", prefix=prefix_scaler)
    add("studentized_plsda_broadcast_observations", "plsda", class_x,
        numeric_labels, class_x, np.column_stack([observed_cal, observed_cal+0.5]),
        class_new, np.column_stack([observed_test, observed_test-0.25]),
        {"NumComponents": 2}, "StudentizedResiduals")
    for method in ("chi-square", "jackson-mudholkar"):
        add(f"pca_full_rank_q_{method.replace('-', '_')}", "pca",
            x_train, y_train, x_cal, y_cal, x_test, y_test,
            {"NumComponents": 7}, "QResiduals", {"Method": method})
    add("pca_full_rank_dmodx_nan", "pca", x_train, y_train, x_cal, y_cal,
        x_test, y_test, {"NumComponents": 7}, "DModX")
    # Explicit wide, sample-limited full SVD reference for the PCA companion.
    wide_train = rng.normal(size=(9, 14))
    wide_cal = rng.normal(size=(12, 14))
    wide_test = rng.normal(size=(8, 14))
    add("pca_wide_q", "pca", wide_train, np.empty(0), wide_cal,
        np.empty(0), wide_test, np.empty(0), {"NumComponents": 4}, "QResiduals")
    return {
        "schemaVersion": 1,
        "metadata": {
            "sourceRepository": "https://github.com/paucablop/chemotools",
            "sourceCommit": commit,
            "ikplsVersion": importlib.metadata.version("ikpls"),
            "numpyVersion": np.__version__, "scipyVersion": scipy.__version__,
            "sklearnVersion": sklearn.__version__,
            "pythonVersion": platform.python_version(),
            "pcaSolver": "full", "caseCount": len(cases),
        },
        "cases": cases,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=FIXTURES / "outliers_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} outlier cases to {destination}")


if __name__ == "__main__":
    main()
