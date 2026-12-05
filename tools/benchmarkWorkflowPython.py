"""Compare actual pinned Python Chemotools workflows on exact MATLAB arrays.

Run sequentially after exportOptimizationBenchmarkData.m and MATLAB timing:
    .venv/Scripts/python.exe -B tools/benchmarkWorkflowPython.py --threads 6

Three alternating warmed one-call perf_counter rounds, without timing-loop
amplification. Input loading, verification and JSON output are untimed.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.metadata
import json
import platform
import subprocess
import sys
from pathlib import Path
from time import perf_counter

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
sys.path.insert(0, str(UPSTREAM))

import numpy as np
import scipy
import sklearn
from scipy.io import loadmat
from sklearn.pipeline import Pipeline
from sklearn.model_selection import GridSearchCV
from sklearn.preprocessing import StandardScaler
from threadpoolctl import threadpool_info, threadpool_limits
import chemotools
from chemotools.regression import PLSRegression
from chemotools.scatter import StandardNormalVariate
from chemotools.smooth import SavitzkyGolayFilter

PIN = "d6e26c5bd5e652722e74d242021f8b327de34599"


def prefix(snv: bool) -> Pipeline:
    steps = []
    if snv:
        steps.append(("snv", StandardNormalVariate()))
    steps.extend([("savgol", SavitzkyGolayFilter(window_length=11, polyorder=2)),
                  ("center", StandardScaler(with_std=False))])
    return Pipeline(steps)


def model(snv: bool, components: int) -> Pipeline:
    return Pipeline([("prefix", prefix(snv)),
                     ("pls", PLSRegression(n_components=components))])


def sklearn_grid(x, y, splits):
    search = GridSearchCV(model(False, 1),
                          [{"prefix": [prefix(False)], "pls__n_components": list(range(1, 9))},
                           {"prefix": [prefix(True)], "pls__n_components": list(range(1, 9))}],
                          cv=splits, scoring="neg_root_mean_squared_error", n_jobs=1,
                          refit=True, error_score="raise", return_train_score=False)
    search.fit(x, y)
    return {"scores": -search.cv_results_["mean_test_score"],
            "foldScores": np.column_stack([-search.cv_results_[f"split{i}_test_score"]
                                            for i in range(len(splits))]),
            "bestIndex": int(search.best_index_), "fitted": search.best_estimator_}


def independent(x, y, splits):
    scores = np.empty((16, len(splits)))
    predictions = np.empty((x.shape[0], 16))
    for group in range(2):
        for count in range(1, 9):
            row = 8 * group + count - 1
            for fold, (training, test) in enumerate(splits):
                fitted = model(bool(group), count).fit(x[training], y[training])
                predicted = fitted.predict(x[test]).reshape(-1)
                predictions[test, row] = predicted
                scores[row, fold] = np.sqrt(np.mean((predicted - y[test, 0]) ** 2))
    means = scores.mean(axis=1)
    best = int(np.argmin(means))
    fitted = model(bool(best // 8), best % 8 + 1).fit(x, y)
    return {"scores": means, "foldScores": scores, "predictions": predictions,
            "bestIndex": best, "fitted": fitted}


def reused_path(x, y, splits):
    scores = np.empty((16, len(splits)))
    predictions = np.empty((x.shape[0], 16))
    for group in range(2):
        rows = slice(group * 8, (group + 1) * 8)
        for fold, (training, test) in enumerate(splits):
            preprocessing = prefix(bool(group))
            train_x = preprocessing.fit_transform(x[training], y[training])
            test_x = preprocessing.transform(x[test])
            fitted = PLSRegression(n_components=8).fit(train_x, y[training])
            predicted = fitted.predict_all_components(test_x)
            if predicted.shape != (8, len(test), 1):
                raise RuntimeError(f"Unexpected actual predict_all_components shape: {predicted.shape}")
            values = predicted[:, :, 0].T
            predictions[test, rows] = values
            scores[rows, fold] = np.sqrt(np.mean((values - y[test]) ** 2, axis=0))
    means = scores.mean(axis=1)
    best = int(np.argmin(means))
    fitted = model(bool(best // 8), best % 8 + 1).fit(x, y)
    return {"scores": means, "foldScores": scores, "predictions": predictions,
            "bestIndex": best, "fitted": fitted}


def difference(first, second):
    first, second = np.asarray(first), np.asarray(second)
    if first.shape != second.shape or not np.isfinite(first).all() or not np.isfinite(second).all():
        raise RuntimeError(f"Nonfinite output or shape mismatch: {first.shape}/{second.shape}")
    error = float(np.max(np.abs(first - second)))
    scaled = float(np.max(np.abs(first - second) / (1 + np.abs(second))))
    if scaled > 1e-9:
        raise RuntimeError(f"Numerical mismatch: absolute={error}, scaled={scaled}")
    return {"maxAbsolute": error, "maxScaled": scaled}


def benchmark(input_file, threads, repeats):
    actual = Path(chemotools.__file__).resolve()
    if not actual.is_relative_to(UPSTREAM.resolve()):
        raise RuntimeError(f"Unexpected Chemotools import: {actual}")
    commit = subprocess.run(["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
                            check=True, capture_output=True, text=True).stdout.strip()
    if commit != PIN:
        raise RuntimeError(f"Expected pinned source {PIN}, got {commit}")
    saved = loadmat(input_file, simplify_cells=True)
    cases = saved["cases"]
    if isinstance(cases, dict):
        cases = [cases]
    report = {"sourceCommit": commit, "pythonVersion": platform.python_version(),
              "numpyVersion": np.__version__, "ikplsVersion": importlib.metadata.version("ikpls"),
              "scipyVersion": scipy.__version__, "sklearnVersion": sklearn.__version__,
              "threads": threads, "threadPools": threadpool_info(),
              "inputFile": str(input_file), "inputSHA256": hashlib.sha256(input_file.read_bytes()).hexdigest(),
              "matlabInputMetadata": {key: str(value) for key, value in saved["metadata"].items()},
              "timing": "Alternating warmed single-call perf_counter rounds; input loading/checks/output excluded; refit included.",
              "genericImplementation": "sklearn GridSearchCV n_jobs=1; explicit independent loops additionally verified and timed",
              "inputLayout": "C-contiguous double copies created before timing from exact exported MATLAB arrays",
              "cases": []}
    for case in cases:
        x = np.ascontiguousarray(case["X"], dtype=np.float64)
        y = np.asarray(case["y"], dtype=np.float64).reshape(-1, 1)
        split_values = case["Splits"]
        if isinstance(split_values, dict):
            split_values = [split_values]
        splits = [(np.asarray(s["TrainIndices"], dtype=np.int64).reshape(-1) - 1,
                   np.asarray(s["TestIndices"], dtype=np.int64).reshape(-1) - 1) for s in split_values]
        generic, path = independent(x, y, splits), reused_path(x, y, splits)
        ecosystem = sklearn_grid(x, y, splits)
        checks = {"genericVersusPathScores": difference(generic["scores"], path["scores"]),
                  "sklearnGridVersusIndependentScores": difference(ecosystem["scores"], generic["scores"]),
                  "sklearnGridVersusIndependentFoldScores": difference(ecosystem["foldScores"], generic["foldScores"]),
                  "genericVersusPathOOF": difference(generic["predictions"], path["predictions"]),
                  "pythonVersusMatlabScores": difference(generic["scores"], case["NativeGenericScores"]),
                  "pythonVersusMatlabOOF": difference(generic["predictions"], case["NativeCandidateOOF"]),
                  "pythonVersusMatlabFinal": difference(generic["fitted"].predict(x).reshape(-1),
                                                       np.asarray(case["NativeBestPrediction"]).reshape(-1))}
        if (generic["bestIndex"] != path["bestIndex"] or ecosystem["bestIndex"] != generic["bestIndex"]
                or generic["bestIndex"] + 1 != int(case["NativeBestIndex"])):
            raise RuntimeError("Selected candidate differs across equivalent workflows")
        full_paths = []
        for group in range(2):
            train_x = prefix(bool(group)).fit_transform(x, y)
            predicted = PLSRegression(n_components=8).fit(train_x, y).predict_all_components(train_x)
            native = np.asarray(case["NativeFullPathPredictions"][group]).reshape(8, len(x), 1)
            checks[f"fullPath{group}VersusMatlab"] = difference(predicted, native)
            full_paths.append(predicted.tolist())
        generic_times, independent_times, path_times = [], [], []
        for repeat in range(repeats):
            jobs = [(sklearn_grid, generic_times), (independent, independent_times),
                    (reused_path, path_times)]
            if repeat % 2:
                jobs.reverse()
            for function, times in jobs:
                started = perf_counter()
                function(x, y, splits)
                times.append(perf_counter() - started)
        item = {"samples": len(x), "variables": x.shape[1], "candidateCount": 16,
                "genericSeconds": generic_times, "pathSeconds": path_times,
                "independentLoopSeconds": independent_times,
                "genericMedian": float(np.median(generic_times)), "pathMedian": float(np.median(path_times)),
                "independentLoopMedian": float(np.median(independent_times)),
                "bestIndexOneBased": generic["bestIndex"] + 1, "checks": checks,
                "genericScores": generic["scores"].tolist(), "pathScores": path["scores"].tolist(),
                "foldScores": generic["foldScores"].tolist(),
                "candidateOOF": generic["predictions"].tolist(), "fullPathPredictions": full_paths}
        report["cases"].append(item)
        print(f"Python workflow {len(x)}x{x.shape[1]}: sklearn grid {item['genericMedian']:.4f}s, "
              f"independent loop {item['independentLoopMedian']:.4f}s, "
              f"path {item['pathMedian']:.4f}s", flush=True)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--threads", type=int, default=6)
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--input", type=Path, default=ROOT / "artifacts" / "optimization_workflow_inputs.mat")
    parser.add_argument("--output", type=Path, default=ROOT / "artifacts" / "workflow_python.json")
    args = parser.parse_args()
    if args.threads < 1 or args.repeats < 1:
        parser.error("Threads and repeats must be positive")
    with threadpool_limits(limits=args.threads):
        result = benchmark(args.input, args.threads, args.repeats)
    args.output.write_text(json.dumps(result, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
