"""Record full numeric PCA/PLS inspector output from pinned PATworks.

Uses actual fitted source inspectors, full-SVD scikit-learn PCA, and native
IKPLS-backed source PLSRegression. Every numeric summary leaf is packed with
its explicit shape and nonfinite positions for unambiguous MATLAB checking.
"""

from __future__ import annotations

import argparse
from dataclasses import asdict
import importlib.metadata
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
import numpy as np  # noqa: E402
import scipy  # noqa: E402
import sklearn  # noqa: E402
from sklearn.decomposition import PCA  # noqa: E402
from sklearn.pipeline import Pipeline  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402
from chemotools.feature_selection import IndexSelector  # noqa: E402
with warnings.catch_warnings():
    warnings.simplefilter("ignore", FutureWarning)
    from chemotools.inspector import PCAInspector, PLSRegressionInspector  # noqa: E402
from chemotools.regression import PLSRegression  # noqa: E402
from chemotools.scatter import StandardNormalVariate  # noqa: E402
from reference_models import pack  # noqa: E402


def summary_leaves(value, path=""):
    """Flatten summary structures while preserving every source value."""
    leaves = []
    if isinstance(value, dict):
        for key, item in value.items():
            location = f"{path}.{key}" if path else key
            leaves.extend(summary_leaves(item, location))
    elif isinstance(value, list) and value and isinstance(value[0], dict):
        for index, item in enumerate(value, 1):
            leaves.extend(summary_leaves(item, f"{path}.{index}"))
    else:
        leaves.append({"path": path, "value": pack(np.empty(0) if value is None else value)})
    return leaves


def mean_response_rmse(observed, predicted):
    """Native PATworks RMSE: the mean of the per-response RMSEs.

    Since 0.20 PLSInspector reports the multi-response RMSE as the mean of
    the per-response RMSEs (as patworks.metrics.rmse does), not the source
    inspector's pooled root mean square over every response. The two agree
    for one response, so only multi-response cases change.
    """
    residual = np.asarray(predicted, dtype=float) - np.asarray(observed, dtype=float)
    residual = residual.reshape(residual.shape[0], -1)
    return float(np.mean(np.sqrt(np.mean(residual**2, axis=0))))


def use_mean_response_rmse(case, rmse):
    """Replace every pooled source RMSE in a PLS case with the native value."""
    for payload in case["datasets"]:
        metrics = np.array(payload["metrics"]["data"], dtype=float)
        metrics[0] = rmse[payload["name"]]
        payload["metrics"] = pack(metrics)
    case["optionalRMSE"] = pack(np.array([rmse.get("test", np.nan), rmse.get("val", np.nan)]))
    for key in ("summary", "regressionSummary"):
        for leaf in case[key]:
            parts = leaf["path"].split(".")
            if parts[:2] == ["Metrics", "RMSE"]:
                leaf["value"] = pack(rmse[parts[2]])
            elif len(parts) == 2 and parts[1] == "RMSE":
                leaf["value"] = pack(rmse[parts[0].lower()])


def summary_pascal(inspector, kind):
    """Rename source dataclass fields to the native documented casing."""
    type_map = {"StandardNormalVariate": "SNV", "PLSRegression": "PLS"}
    source = inspector.summary().to_dict()
    result = {
        "ModelType": type_map.get(source["model_type"], source["model_type"]),
        "HasPreprocessing": source["has_preprocessing"],
        "NumFeatures": source["n_features"],
        "NumSamples": source["n_samples"],
        "PreprocessingSteps": [
            {"Step": entry["step"], "Name": entry["name"],
             "Type": type_map.get(entry["type"], entry["type"])}
            for entry in source["preprocessing_steps"]
        ],
        "NumComponents": source["n_components"],
        "HotellingT2Limit": source["hotelling_t2_limit"],
        "QResidualsLimit": source["q_residuals_limit"],
    }
    if kind == "pca":
        result.update({
            "ExplainedVarianceRatio": source["explained_variance_ratio"],
            "CumulativeVariance": source["cumulative_variance"],
            "PCVariances": source["pc_variances"],
            "TotalVariance": source["total_variance"],
            "VarianceThresholds": {
                f"Percent{percentage}": {
                    "NumComponents": source["variance_thresholds"][f"{percentage}%"]["n_components"],
                    "ActualVariance": source["variance_thresholds"][f"{percentage}%"]["actual_variance"],
                }
                for percentage in (90, 95, 99)
            },
        })
    else:
        for dataset in ("train", "test", "val"):
            values = source.get(dataset)
            result[dataset.capitalize()] = None if values is None else {
                "RMSE": values["rmse"], "R2": values["r2"], "Bias": values["bias"],
            }
        # Metrics is the native struct counterpart of the source property.
        metrics = inspector.regression_summary().metrics
        result["Metrics"] = {"RMSE": metrics["rmse"], "R2": metrics["r2"], "Bias": metrics["bias"]}
        result.update({
            "ExplainedXVarianceRatio": source.get("explained_x_variance_ratio"),
            "ExplainedYVarianceRatio": source.get("explained_y_variance_ratio"),
            "TotalXVariance": source.get("total_x_variance"),
            "TotalYVariance": source.get("total_y_variance"),
        })
    return result


def build_fixture():
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    expected = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected:
        raise RuntimeError(f"Expected upstream {expected}, found {commit}")
    if importlib.metadata.version("ikpls") != "6.1.2":
        raise RuntimeError("Inspector fixtures require pinned IKPLS 6.1.2")
    rng = np.random.default_rng(2300)
    latent = rng.normal(size=(56, 3))
    x = (latent @ rng.normal(size=(3, 7)) + rng.normal(scale=0.15, size=(56, 7)))
    x = x * np.array([0.2, 1.0, 3.0, 0.7, 5.0, 2.0, 0.4]) + np.arange(7)*4
    y = latent @ np.array([[1.0, -0.7], [-2.0, 1.0], [0.5, 1.3]]) + rng.normal(scale=0.2, size=(56, 2))
    cases = []

    def add(name, kind, options, prefix=None, values=x, targets=y,
            train_count=32, inspector_count=None, optional=True,
            explicit_axis=True, confidence=0.95):
        prefix = prefix or []
        inspector_count = inspector_count or train_count
        if kind == "pca":
            estimator = PCA(n_components=options.get("NumComponents"), svd_solver="full")
            constructor = PCAInspector
        else:
            estimator = PLSRegression(
                n_components=options.get("NumComponents", 2),
                scale=options.get("Scale", True),
                algorithm=options.get("Algorithm", 1),
            )
            constructor = PLSRegressionInspector
        steps = []
        for config in prefix:
            if config["Kind"] == "StandardScaler":
                step = StandardScaler(
                    with_mean=config.get("WithMean", True),
                    with_std=config.get("WithStd", True),
                )
            elif config["Kind"] == "IndexSelector":
                step = IndexSelector(features=np.asarray(config["Features"]) - 1)
            else:
                step = StandardNormalVariate()
            steps.append((config["Name"], step))
        model = Pipeline(steps + [("model", estimator)]) if steps else estimator
        Xfit = values[:train_count]
        Yfit = np.empty(0) if targets is None else targets[:train_count]
        datasets = {"train": (values[:inspector_count], None if targets is None else targets[:inspector_count])}
        kwargs = {"confidence": confidence}
        if optional:
            datasets["test"] = (values[train_count:train_count+12], None if targets is None else targets[train_count:train_count+12])
            datasets["val"] = (values[train_count+12:], None if targets is None else targets[train_count+12:])
            kwargs.update(X_test=datasets["test"][0], y_test=datasets["test"][1],
                          X_val=datasets["val"][0], y_val=datasets["val"][1])
        axis = np.linspace(700, 2100, values.shape[1]) if explicit_axis else np.empty(0)
        if explicit_axis:
            kwargs["x_axis"] = axis
        with warnings.catch_warnings(record=True):
            warnings.simplefilter("always")
            model.fit(Xfit.copy(), None if kind == "pca" else Yfit.copy())
            inspector = constructor(model, datasets["train"][0], datasets["train"][1], **kwargs)
            A = inspector.n_components
            selected = np.array([A-1, 0], dtype=int)
            loadings = inspector.get_latent_loadings()
            payloads = []
            rmse = {}
            for dataset_name, (raw_x, raw_y) in datasets.items():
                if kind == "pca":
                    predictions = np.empty(0)
                    y_scores = np.empty((0, 0))
                    metrics = np.empty(0)
                    regression_stats = []
                    scores = inspector.get_scores(dataset_name)
                else:
                    predictions = inspector._get_predictions(dataset_name)
                    y_scores = inspector.get_y_scores(dataset_name)
                    metrics = np.array([inspector.regression_rmse(dataset_name),
                                        inspector.regression_r2(dataset_name),
                                        inspector.regression_bias(dataset_name)])
                    rmse[dataset_name] = mean_response_rmse(raw_y, predictions)
                    scores = inspector.get_x_scores(dataset_name)
                    q = 1 if raw_y.ndim == 1 else raw_y.shape[1]
                    regression_stats = []
                    for target in range(q):
                        stats = inspector._get_regression_stats(dataset_name, target, inspector.leverage_detector)
                        regression_stats.append({
                            "targetIndex": target+1, "X": pack(stats["X"]),
                            "YTrue": pack(stats["y_true"]), "YPred": pack(stats["y_pred"]),
                            "Studentized": pack(stats["studentized"]),
                            "Leverages": pack(stats["leverages"]),
                        })
                payloads.append({
                    "name": dataset_name, "X": pack(raw_x),
                    "Y": pack(np.empty(0) if raw_y is None else raw_y),
                    "preprocessed": pack(inspector._get_preprocessed_data(dataset_name)),
                    "scores": pack(scores), "latentScores": pack(inspector.get_latent_scores(dataset_name)),
                    "yScores": pack(y_scores), "predictions": pack(predictions),
                    "metrics": pack(metrics), "regressionStats": regression_stats,
                })
            summary = summary_pascal(inspector, kind)
            latent_summary = asdict(inspector.latent_summary())
            regression_leaves = []
            detector_stats = np.empty(0)
            leverage_critical = studentized_critical = np.empty(0)
            if kind == "pls":
                regression_summary = summary_pascal(inspector, kind)
                regression_summary = {key: regression_summary[key] for key in ("Train", "Test", "Val", "Metrics")}
                regression_leaves = summary_leaves(regression_summary)
                leverage_critical = inspector.leverage_detector.critical_value_
                studentized_critical = inspector.studentized_detector.critical_value_
                detector_stats = inspector.studentized_detector.predict_residuals(
                    datasets["train"][0], datasets["train"][1])
            cases.append({
                "name": name, "kind": kind,
                "modelOptionsJson": json.dumps(options), "prefixJson": json.dumps(prefix),
                "Xfit": pack(Xfit), "Yfit": pack(Yfit), "XAxis": pack(axis),
                "confidence": confidence, "datasets": payloads,
                "displayXAxis": pack(inspector.x_axis),
                "preprocessedXAxis": pack(inspector._get_preprocessed_x_axis()),
                "numFeatures": inspector.n_features, "numComponents": A,
                "numSamplesJson": json.dumps(inspector.n_samples),
                "loadings": pack(loadings),
                "selectedComponents": (selected+1).tolist(),
                "selectedLoadings": pack(inspector.get_loadings(selected) if kind == "pca" else inspector.get_x_loadings(selected)),
                "weights": pack(np.empty((0, 0)) if kind == "pca" else inspector.get_x_weights()),
                "selectedWeights": pack(np.empty((0, 0)) if kind == "pca" else inspector.get_x_weights(selected)),
                "rotations": pack(np.empty((0, 0)) if kind == "pca" else inspector.get_x_rotations()),
                "selectedRotations": pack(np.empty((0, 0)) if kind == "pca" else inspector.get_x_rotations(selected)),
                "coefficients": pack(np.empty((0, 0)) if kind == "pca" else inspector.get_regression_coefficients()),
                "xVariance": pack(inspector.get_latent_explained_variance()),
                "yVariance": pack(np.empty(0) if kind == "pca" else inspector.get_explained_y_variance_ratio()),
                "hotellingT2Limit": pack(inspector.hotelling_t2_limit),
                "qResidualsLimit": pack(inspector.q_residuals_limit),
                "latentSummary": summary_leaves({"NumComponents": latent_summary["n_components"],
                    "HotellingT2Limit": latent_summary["hotelling_t2_limit"],
                    "QResidualsLimit": latent_summary["q_residuals_limit"]}),
                "summary": summary_leaves(summary), "regressionSummary": regression_leaves,
                "leverageCritical": pack(leverage_critical),
                "studentizedCritical": pack(studentized_critical),
                "studentizedCalibrationStats": pack(detector_stats),
                "optionalRMSE": pack(np.array([np.nan if inspector.RMSE_test is None else inspector.RMSE_test,
                                                np.nan if inspector.RMSE_val is None else inspector.RMSE_val]) if kind == "pls" else np.empty(0)),
                "optionalR2": pack(np.array([np.nan if inspector.R2_test is None else inspector.R2_test,
                                              np.nan if inspector.R2_val is None else inspector.R2_val]) if kind == "pls" else np.empty(0)),
            })
            if kind == "pls":
                use_mean_response_rmse(cases[-1], rmse)

    add("pca_one_component", "pca", {"NumComponents": 1}, targets=None)
    add("pca_default_full_svd", "pca", {}, targets=None)
    add("pca_explicit_full_svd", "pca", {"NumComponents": 7}, targets=None, explicit_axis=False)
    add("pca_scaled", "pca", {"NumComponents": 3}, prefix=[{"Kind": "StandardScaler", "Name": "scale"}])
    selectors = [{"Kind": "IndexSelector", "Name": "select", "Features": [1, 3, 4, 6, 7]}]
    add("pca_selected_physical_axis", "pca", {"NumComponents": 2}, prefix=selectors)
    add("pca_successive_selectors", "pca", {"NumComponents": 2}, prefix=selectors + [
        {"Kind": "IndexSelector", "Name": "again", "Features": [1, 3, 5]}])
    snv_scale = [{"Kind": "StandardNormalVariate", "Name": "snv"}, {"Kind": "StandardScaler", "Name": "scale"}]
    add("pca_snv_scaled", "pca", {"NumComponents": 3}, prefix=snv_scale, explicit_axis=False)
    add("pca_inspector_training_subset", "pca", {"NumComponents": 2}, inspector_count=17, confidence=0.9)
    wide = rng.normal(size=(48, 18))
    add("pca_wide_reduced", "pca", {"NumComponents": 3}, values=wide, targets=None, train_count=12)
    add("pca_only_training_split", "pca", {"NumComponents": 2}, targets=None, optional=False)
    add("pls_one_component", "pls", {"NumComponents": 1}, targets=y[:, 0])
    for algorithm in (1, 2):
        add(f"pls_univariate_algorithm{algorithm}", "pls", {"NumComponents": 3, "Algorithm": algorithm}, targets=y[:, 0])
        add(f"pls_multivariate_algorithm{algorithm}", "pls", {"NumComponents": 3, "Algorithm": algorithm})
    add("pls_multivariate_unscaled", "pls", {"NumComponents": 3, "Scale": False}, explicit_axis=False)
    add("pls_scaled_prefix", "pls", {"NumComponents": 3}, prefix=[{"Kind": "StandardScaler", "Name": "scale"}])
    add("pls_selected_prefix", "pls", {"NumComponents": 2}, prefix=selectors, targets=y[:, 0])
    add("pls_snv_scaled_prefix", "pls", {"NumComponents": 3}, prefix=snv_scale)
    add("pls_inspector_training_subset", "pls", {"NumComponents": 2}, inspector_count=17, confidence=0.99)
    add("pls_only_training_split", "pls", {"NumComponents": 2}, optional=False)
    return {"schemaVersion": 1, "metadata": {
        "sourceCommit": commit, "caseCount": len(cases),
        "ikplsVersion": importlib.metadata.version("ikpls"),
        "numpyVersion": np.__version__, "scipyVersion": scipy.__version__,
        "sklearnVersion": sklearn.__version__, "pcaSolver": "full",
    }, "cases": cases}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=FIXTURES / "inspectors_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} inspector cases to {destination}")


if __name__ == "__main__":
    main()
