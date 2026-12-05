"""Paired advanced benchmark for actual pinned Chemotools estimators.

Run sequentially after benchmarkAdvanced.m, with no concurrent MATLAB work:

    .venv/Scripts/python.exe tools/benchmark_advanced.py --threads 6

Model calibration includes actual fit_transform and both PLS score arrays;
prediction or transformation is measured separately. Seeded augmentation
calibration resets its stream, while application timing advances a fitted
stream. Input construction, constructors, warmup, and I/O are excluded.
"""

from __future__ import annotations

import argparse
import importlib.metadata
import json
import os
import platform
import re
import subprocess
import sys
import warnings
from pathlib import Path
from time import perf_counter

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
sys.path.insert(0, str(UPSTREAM))

import numpy as np  # noqa: E402
import scipy  # noqa: E402
import sklearn  # noqa: E402
from threadpoolctl import threadpool_info, threadpool_limits  # noqa: E402
import chemotools  # noqa: E402
from chemotools.adaptation import DirectStandardization, PiecewiseDirectStandardization  # noqa: E402
from chemotools.augmentation import AddNoise  # noqa: E402
from chemotools.classification import PLSDA  # noqa: E402
from chemotools.regression import PLSRegression  # noqa: E402
from benchmarkPython import measure, numeric_summary, spectra  # noqa: E402


NAMES = (
    "pls_uni_alg1", "pls_uni_alg2", "pls_multi_alg1", "pls_multi_alg2",
    "plsda_alg1", "plsda_alg2", "direct_standardization", "pds_window3",
    "noise_gaussian", "noise_poisson",
)
SIZES = ((20, 20, 256), (100, 100, 512), (100, 1000, 2048))


def analytic_inputs(n_samples, n_features, offset):
    """Match benchmarkAdvanced.m formula version two in double precision."""
    x = spectra(n_samples, n_features, offset)
    grid = 2.0 * (np.arange(n_features, dtype=np.float64)/(n_features-1)) - 1.0
    sample = (np.arange(n_samples, dtype=np.float64) + offset + 1.0)[:, None]
    feature = np.arange(n_features, dtype=np.float64)[None, :] + 1.0
    classes = np.mod(sample-1, 3) + 1
    x = (x + 0.002*np.sin(3.1*sample*feature)
         + 0.001*np.cos(1.7*sample*feature)
         + 0.05*(classes-2)*np.cos(5*np.pi*grid)
         + 0.04*(classes == 2)*np.sin(7*np.pi*grid))
    y = np.column_stack((
        (1.2 + 0.8*np.sin(0.17*sample) - 0.4*np.cos(0.13*sample)
         + 0.2*np.sin(0.05*sample) + 0.01*np.cos(0.37*sample)).ravel(),
        (-0.3 + 0.3*np.cos(0.13*sample) + 0.5*np.sin(0.09*sample)
         + 0.02*np.sin(0.29*sample)).ravel(),
    ))
    target = x*(1+0.035*grid) + 0.02*grid + 0.008*np.sin(0.21*sample)*np.cos(9*np.pi*grid)
    return x, y, classes.ravel(), target


def make_estimator(name):
    if name.startswith("pls_"):
        return PLSRegression(n_components=5, algorithm=int(name[-1]))
    if name.startswith("plsda_"):
        return PLSDA(n_components=5, algorithm=int(name[-1]))
    if name == "direct_standardization":
        return DirectStandardization()
    if name == "pds_window3":
        return PiecewiseDirectStandardization(window_length=3, n_components=2)
    distribution = "gaussian" if name == "noise_gaussian" else "poisson"
    return AddNoise(distribution=distribution, scale=0.01, random_state=2300)


def as_matrix(values):
    values = np.asarray(values)
    return values[:, None] if values.ndim == 1 else values


def canonical_train(result, estimator, model):
    """Remove arbitrary latent-vector signs from output diagnostics only."""
    values = result[0] if isinstance(result, tuple) else result
    values = as_matrix(values)
    if model:
        loadings = estimator.x_loadings_
        positions = np.argmax(np.abs(loadings), axis=0)
        signs = np.sign(loadings[positions, np.arange(loadings.shape[1])])
        signs[signs == 0] = 1
        values = values*signs
    return values


def benchmark(label, threads, max_pds_seconds):
    imported = Path(chemotools.__file__).resolve()
    if not imported.is_relative_to(UPSTREAM.resolve()):
        raise RuntimeError(f"Unexpected Chemotools source: {imported}")
    commit = subprocess.run(["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
                            check=True, text=True, capture_output=True).stdout.strip()
    expected_commit = "d6e26c5bd5e652722e74d242021f8b327de34599"
    if commit != expected_commit:
        raise RuntimeError(f"Expected pinned upstream {expected_commit}, got {commit}")
    report = {"schemaVersion": 1, "metadata": {
        "implementation": "Python actual pinned Chemotools", "label": label,
        "sourceCommit": commit, "pythonVersion": platform.python_version(),
        "numpyVersion": np.__version__, "scipyVersion": scipy.__version__,
        "sklearnVersion": sklearn.__version__,
        "ikplsVersion": importlib.metadata.version("ikpls"),
        "platform": platform.platform(), "logicalCPUCount": os.cpu_count(),
        "requestedThreadLimit": threads, "nativeThreadPools": threadpool_info(),
        "threadEnvironment": {key: os.environ.get(key, "") for key in
                              ("OMP_NUM_THREADS", "MKL_NUM_THREADS", "OPENBLAS_NUM_THREADS")},
        "timingMethod": "Warmed median of five perf_counter batches >=0.1s",
        "inputFormulaVersion": 2, "seed": 2300,
        "pdsPilotWidth": 128, "maxProjectedPDSFitSeconds": max_pds_seconds,
        "notes": "No concurrent MATLAB timing. Fit_transform and apply are separate. PLS score diagnostics use canonical loading signs; predictions are unchanged. Augmentation pilot diagnostics begin after one seeded training fit_transform; application timings advance the stream. PDS full-fit estimates are explicit extrapolations, never measured timings.",
    }, "cases": []}
    for n_train, n_test, p in SIZES:
        x_source, y, labels, x_target = analytic_inputs(n_train, p, 0)
        x_test, _, _, target_test = analytic_inputs(n_test, p, n_train)
        for name in NAMES:
            is_model = name.startswith("pls")
            is_transfer = name in ("direct_standardization", "pds_window3")
            train_x = x_target if is_transfer else x_source
            test_x = target_test if is_transfer else x_test
            response = (labels if name.startswith("plsda") else
                        y[:, :1] if name.startswith("pls_uni") else y) if is_model else None
            record = {
                "name": name, "nTrain": n_train, "nPrediction": n_test,
                "nFeatures": p, "operation": "predict" if is_model else "transform",
                "status": "measured", "skipReason": "",
                "fitTransformSeconds": None, "applySeconds": None,
                "fitPilotSeconds": None, "applyPilotSeconds": None,
                "pdsPilotWidth": None, "pdsPilotSeconds": None,
                "projectedPDSFitSeconds": None,
                "fitTiming": {}, "applyTiming": {},
                "inputTrainSummary": numeric_summary(train_x),
                "inputPredictionSummary": numeric_summary(test_x),
                "sourceStandardsSummary": numeric_summary(x_source) if is_transfer else {},
                "responseSummary": numeric_summary(as_matrix(response)) if is_model else {},
                "trainSummary": {}, "predictionSummary": {},
            }
            try:
                if name == "pds_window3":
                    pilot_width = min(p, 128)
                    pilot = make_estimator(name)
                    pilot_args = {"X_source": x_source[:, :pilot_width]}
                    pilot.fit_transform(train_x[:, :pilot_width], **pilot_args)
                    started = perf_counter()
                    pilot.fit_transform(train_x[:, :pilot_width], **pilot_args)
                    pilot_seconds = perf_counter()-started
                    projected = pilot_seconds*(p-6)/(pilot_width-6)
                    record.update(pdsPilotWidth=pilot_width, pdsPilotSeconds=pilot_seconds,
                                  projectedPDSFitSeconds=projected)
                    if p >= 512 and projected > max_pds_seconds:
                        record.update(status="skipped", skipReason=(
                            f"128-column warmed PDS pilot projects {projected:.3g}s for full-width fit; "
                            f"exceeds {max_pds_seconds:g}s guard. Projection is not a measured full-width fit."))
                        report["cases"].append(record)
                        print(f"{name:24s} {n_train}x{p}: SKIP {record['skipReason']}", flush=True)
                        continue
                fit_object = make_estimator(name)
                fit_args = {"X_source": x_source} if is_transfer else {}
                callback = lambda: fit_object.fit_transform(train_x, response, **fit_args)
                callback()
                started = perf_counter()
                fitted_train = callback()
                record["fitPilotSeconds"] = perf_counter()-started
                record["trainSummary"] = numeric_summary(canonical_train(fitted_train, fit_object, is_model))
                # This independent estimator keeps apply's stream progression
                # independent of the adaptive number of fit timing iterations.
                apply_object = make_estimator(name)
                apply_object.fit_transform(train_x, response, **fit_args)
                apply_callback = (lambda: apply_object.predict(test_x)) if is_model else (lambda: apply_object.transform(test_x))
                started = perf_counter()
                prediction = apply_callback()
                record["applyPilotSeconds"] = perf_counter()-started
                record["predictionSummary"] = numeric_summary(as_matrix(prediction))
                fit_timing = measure(callback)
                apply_timing = measure(apply_callback)
                record.update(fitTransformSeconds=fit_timing["seconds"], applySeconds=apply_timing["seconds"],
                              fitTiming=fit_timing, applyTiming=apply_timing)
            except Exception as error:
                record.update(status="error", skipReason=f"{type(error).__name__}: {error}")
            report["cases"].append(record)
            print(f"{name:24s} train={n_train}x{p}, apply={n_test}x{p}: "
                  f"status={record['status']}, fit={record['fitTransformSeconds']}, apply={record['applySeconds']}", flush=True)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--label", default="threads6")
    parser.add_argument("--threads", type=int, default=6)
    parser.add_argument("--max-pds-seconds", type=float, default=2.0)
    args = parser.parse_args()
    if re.fullmatch(r"[A-Za-z0-9_-]+", args.label) is None:
        parser.error("--label must contain letters, numbers, underscores, or dashes")
    if args.threads < 1 or args.max_pds_seconds <= 0:
        parser.error("Thread count and PDS guard must be positive")
    with threadpool_limits(limits=args.threads), warnings.catch_warnings(record=True):
        warnings.simplefilter("always")
        report = benchmark(args.label, args.threads, args.max_pds_seconds)
    destination = ROOT / "artifacts" / f"advanced_python_{args.label}.json"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2, allow_nan=False)+"\n", encoding="utf-8")
    print(f"Wrote {destination}")


if __name__ == "__main__":
    main()
