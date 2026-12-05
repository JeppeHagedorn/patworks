"""Benchmark the pinned Python implementation with the MATLAB benchmark inputs.

Run this without concurrent MATLAB timing or other heavy computation:

    .venv/Scripts/python.exe tools/benchmarkPython.py

To cap native thread pools and label a comparison run:

    .venv/Scripts/python.exe tools/benchmarkPython.py --threads 6 --label threads6

It writes artifacts/benchmark_python.json. Imports, data construction, JIT
warmup, and file I/O are excluded from timings. Thread counts are unchanged
unless --threads is supplied; effective native thread pools are recorded.
"""

from __future__ import annotations

import argparse
import json
import os
import platform
import re
import statistics
import subprocess
import sys
from contextlib import nullcontext
from pathlib import Path
from time import perf_counter
from typing import Any, Callable

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
sys.path.insert(0, str(UPSTREAM))

import numpy as np  # noqa: E402
import scipy  # noqa: E402
import sklearn  # noqa: E402
from sklearn.pipeline import make_pipeline  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402
from threadpoolctl import threadpool_info, threadpool_limits  # noqa: E402

import chemotools  # noqa: E402
from chemotools.baseline import AirPls  # noqa: E402
from chemotools.derivative import SavitzkyGolay  # noqa: E402
from chemotools.scatter import (  # noqa: E402
    ExtendedMultiplicativeScatterCorrection,
    MultiplicativeScatterCorrection,
    StandardNormalVariate,
)
from chemotools.smooth import WhittakerSmooth  # noqa: E402


def spectra(n_samples: int, n_features: int, sample_offset: int) -> np.ndarray:
    """Match benchmarkPort.m arithmetic and zero-based sample indices."""
    grid = 2.0 * (np.arange(n_features, dtype=np.float64) / (n_features - 1)) - 1.0
    sample = (np.arange(n_samples, dtype=np.float64) + sample_offset + 1.0)[:, None]
    peak_a = np.exp(-((grid + 0.32) / 0.18) ** 2)
    peak_b = np.exp(-((grid - 0.37) / 0.26) ** 2)
    peak_c = np.exp(-((grid + 0.03) / 0.09) ** 2)
    return (
        2.0
        + 0.2 * np.sin(0.11 * sample)
        + (0.8 + 0.4 * np.sin(0.17 * sample)) * peak_a
        + (0.9 + 0.3 * np.cos(0.13 * sample)) * peak_b
        + (0.3 + 0.05 * np.sin(0.09 * sample)) * peak_c
        + (0.12 * np.cos(0.07 * sample)) * grid
        + (0.06 + 0.02 * np.sin(0.05 * sample)) * grid**2
        + (0.015 * np.sin(0.19 * sample)) * np.sin(11.0 * np.pi * grid)
        + (0.008 * np.cos(0.23 * sample)) * np.cos(17.0 * np.pi * grid)
    )


def numeric_summary(values: np.ndarray) -> dict[str, Any]:
    """Record diagnostics; these summaries do not replace parity tests."""
    values = np.asarray(values, dtype=np.float64)
    if not np.isfinite(values).all():
        raise ValueError("Benchmark produced non-finite output")
    row_weights = np.arange(1, values.shape[0] + 1, dtype=np.float64)[:, None]
    feature_weights = np.arange(1, values.shape[1] + 1, dtype=np.float64)[None, :]
    return {
        "shape": list(values.shape),
        "sum": float(values.sum()),
        "sumSquares": float(np.square(values).sum()),
        "min": float(values.min()),
        "max": float(values.max()),
        "weightedChecksum": float((values * row_weights * feature_weights).sum()),
        "first": float(values[0, 0]),
        "middle": float(values[(values.shape[0] - 1) // 2, (values.shape[1] - 1) // 2]),
        "last": float(values[-1, -1]),
    }


def measure(callback: Callable[[], Any]) -> dict[str, Any]:
    """Warm, then take five median per-call samples of at least 0.1 seconds."""
    callback()
    start = perf_counter()
    callback()
    pilot_seconds = perf_counter() - start
    batch_size = 1 if pilot_seconds >= 0.1 else max(
        1, min(10000, int(np.ceil(0.1 / max(pilot_seconds, 1e-9))))
    )
    samples = []
    counts = []
    elapsed_samples = []
    for _ in range(5):
        start = perf_counter()
        count = 0
        elapsed = 0.0
        while elapsed < 0.1:
            for _ in range(batch_size):
                callback()
            count += batch_size
            elapsed = perf_counter() - start
        samples.append(elapsed / count)
        counts.append(count)
        elapsed_samples.append(elapsed)
    return {
        "seconds": statistics.median(samples),
        "samplesSeconds": samples,
        "iterationsPerSample": counts,
        "elapsedPerSampleSeconds": elapsed_samples,
    }


def benchmark() -> dict[str, Any]:
    imported = Path(chemotools.__file__).resolve()
    if not imported.is_relative_to(UPSTREAM.resolve()):
        raise RuntimeError(f"Unexpected Chemotools source: {imported}")
    source_commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, capture_output=True, text=True,
    ).stdout.strip()
    report: dict[str, Any] = {
        "schemaVersion": 1,
        "metadata": {
            "implementation": "Python",
            "label": "reference",
            "sourceCommit": source_commit,
            "pythonVersion": platform.python_version(),
            "numpyVersion": np.__version__,
            "scipyVersion": scipy.__version__,
            "sklearnVersion": sklearn.__version__,
            "platform": platform.platform(),
            "logicalCPUCount": os.cpu_count(),
            "nativeThreadPools": threadpool_info(),
            "threadEnvironment": {
                name: os.environ.get(name, "")
                for name in ("OMP_NUM_THREADS", "MKL_NUM_THREADS", "OPENBLAS_NUM_THREADS")
            },
            "timingMethod": "5 median perf_counter batches, each >=0.1s after warmup",
            "inputFormulaVersion": 1,
            "trainSampleOffset": 0,
            "predictionSampleOffset": 32,
            "notes": "Timing excludes startup, imports, data construction, and I/O. Numeric summaries are diagnostics, not a replacement for fixtures.",
        },
        "cases": [],
    }
    factories: list[tuple[str, Callable[[], Any]]] = [
        ("snv", StandardNormalVariate),
        ("msc", MultiplicativeScatterCorrection),
        ("emsc", ExtendedMultiplicativeScatterCorrection),
        ("sg_derivative", lambda: SavitzkyGolay(window_length=11, polyorder=2, deriv=1)),
        ("whittaker", WhittakerSmooth),
        ("airpls", AirPls),
        ("pipeline", lambda: make_pipeline(
            AirPls(), MultiplicativeScatterCorrection(), StandardScaler(with_std=False)
        )),
    ]
    for n_prediction, n_features in ((20, 256), (128, 2048), (1000, 3000), (1, 2048)):
        n_train = 32 if n_prediction == 1 else min(32, n_prediction)
        x_train = spectra(n_train, n_features, 0)
        x_test = spectra(n_prediction, n_features, 32)
        for name, factory in factories:
            if n_prediction >= 1000 and name in {"airpls", "pipeline"}:
                continue
            estimator = factory()
            fitted_train = estimator.fit_transform(x_train)
            predicted = estimator.transform(x_test)
            fit_timing = measure(lambda: estimator.fit_transform(x_train))
            estimator.fit(x_train)
            transform_timing = measure(lambda: estimator.transform(x_test))
            record = {
                "name": name,
                "nTrain": n_train,
                "nPrediction": n_prediction,
                "nFeatures": n_features,
                "fitTransformSeconds": fit_timing["seconds"],
                "transformSeconds": transform_timing["seconds"],
                "fitTiming": fit_timing,
                "transformTiming": transform_timing,
                "inputTrainSummary": numeric_summary(x_train),
                "inputTestSummary": numeric_summary(x_test),
                "trainSummary": numeric_summary(fitted_train),
                "predictionSummary": numeric_summary(predicted),
            }
            report["cases"].append(record)
            print(
                f"{name:14s} train={n_train}x{n_features}, prediction={n_prediction}x{n_features}: "
                f"fit_transform={fit_timing['seconds']:.6g}s, "
                f"transform={transform_timing['seconds']:.6g}s",
                flush=True,
            )
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--threads", type=int, default=None,
                        help="Optional positive cap on native thread pools")
    parser.add_argument("--label", default=None,
                        help="Optional output label: letters, numbers, underscores, or dashes")
    arguments = parser.parse_args()
    if arguments.threads is not None and arguments.threads <= 0:
        parser.error("--threads must be a positive integer")
    if arguments.label is not None and re.fullmatch(r"[A-Za-z0-9_-]+", arguments.label) is None:
        parser.error("--label must contain letters, numbers, underscores, or dashes")
    context = (
        threadpool_limits(limits=arguments.threads)
        if arguments.threads is not None else nullcontext()
    )
    with context:
        report = benchmark()
    if arguments.threads is not None:
        report["metadata"]["requestedThreadLimit"] = arguments.threads
        report["metadata"]["notes"] += (
            f" Native thread pools capped at {arguments.threads} via threadpoolctl."
        )
    if arguments.label is not None:
        report["metadata"]["label"] = arguments.label
    filename = (
        f"benchmark_python_{arguments.label}.json"
        if arguments.label is not None else "benchmark_python.json"
    )
    destination = ROOT / "artifacts" / filename
    encoded = json.dumps(report, indent=2, allow_nan=False) + "\n"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(encoded, encoding="utf-8")
    print(f"Wrote {destination}")


if __name__ == "__main__":
    main()
