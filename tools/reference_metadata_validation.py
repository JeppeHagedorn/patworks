"""Record actual pinned metadata-validator outputs, errors, and call counts.

Run with this project's .venv/Scripts/python.exe. MATLAB uses explicit
metadata structures instead of Python keyword arguments; this fixture
compares the observable validation contract rather than exception wording.
"""

from __future__ import annotations

import argparse
from functools import wraps
import hashlib
import inspect
import json
from pathlib import Path
import platform
import subprocess
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
FIXTURES = ROOT / "tests" / "fixtures"
SOURCE_COMMIT = "d6e26c5bd5e652722e74d242021f8b327de34599"
sys.path.insert(0, str(UPSTREAM))

import numpy as np  # noqa: E402
import sklearn  # noqa: E402
from chemotools.adaptation.validation import check_metadata_function  # noqa: E402


def pack(value):
    """Store finite numeric values with explicit shape and Fortran order."""
    array = np.asarray(value, dtype=float)
    return {"shape": list(array.shape), "data": array.ravel(order="F").tolist()}


def build_fixture():
    """Invoke the source public validator and retain its observed outcomes."""
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    if commit != SOURCE_COMMIT:
        raise RuntimeError(f"Expected upstream {SOURCE_COMMIT}, found {commit}")
    source_file = Path(inspect.getsourcefile(check_metadata_function)).resolve()
    expected_file = (UPSTREAM / "chemotools" / "adaptation" / "validation.py").resolve()
    if source_file != expected_file:
        raise RuntimeError(f"Validator import did not resolve to pinned source: {source_file}")

    x = np.array([[1., 2., 4.], [3., 5., 8.]])
    sentinel = RuntimeError("metadata callable sentinel")
    cases = []

    def record(name, func, *, metadata=None, preserve_features=True,
               native_error_identifier=""):
        calls = 0

        @wraps(func)
        def counted(*args, **kwargs):
            nonlocal calls
            calls += 1
            return func(*args, **kwargs)

        entry = {
            "name": name, "X": pack(x),
            "metadata": {key: pack(value) for key, value in (metadata or {}).items()},
            "preserveFeatures": preserve_features, "status": "success",
            "output": pack(np.empty((0, 0))), "calls": 0,
            "errorType": "", "errorMessage": "",
            "callableExceptionPreserved": False,
            "nativeErrorIdentifier": native_error_identifier,
        }
        try:
            result = check_metadata_function(
                counted, x.copy(), metadata=metadata,
                preserve_features=preserve_features,
            )
            entry["output"] = pack(result)
        except Exception as exc:
            entry["status"] = "error"
            entry["errorType"] = type(exc).__name__
            entry["errorMessage"] = str(exc)
            entry["callableExceptionPreserved"] = exc is sentinel
        entry["calls"] = calls
        cases.append(entry)

    def identity(X):
        return X

    def affine_metadata(X, *, reference, factor):
        return (X-reference)*factor

    def accepts_metadata(X, **metadata):
        return X

    def raise_sentinel(X):
        raise sentinel

    output_error = "patworks:adaptation:OutputContract"
    record("identity", identity)
    record("array_metadata", affine_metadata, metadata={
        "reference": np.array([[.1, .2, .4], [.3, .5, .8]]),
        "factor": np.array([[2.], [.5]]),
    })
    record("execute_once", lambda X: X+1)
    record("feature_change_allowed", lambda X: X[:, :1], preserve_features=False)
    record("feature_change_rejected", lambda X: X[:, :1],
           native_error_identifier=output_error)
    record("row_change_rejected", lambda X: X[:1, :],
           native_error_identifier=output_error)
    record("nan_output", lambda X: np.full_like(X, np.nan),
           native_error_identifier=output_error)
    record("inf_output", lambda X: np.full_like(X, np.inf),
           native_error_identifier=output_error)
    record("complex_output", lambda X: X+1j,
           native_error_identifier=output_error)
    record("non_numeric_output", lambda X: np.full(X.shape, "text"),
           native_error_identifier=output_error)
    record("reserved_X", accepts_metadata, metadata={"X": x},
           native_error_identifier="patworks:adaptation:MetadataNames")
    record("reserved_y", accepts_metadata, metadata={"y": np.array([[1.], [2.]])},
           native_error_identifier="patworks:adaptation:MetadataNames")
    record("callable_error", raise_sentinel,
           native_error_identifier="patworks:test:MetadataCallable")

    return {
        "schemaVersion": 1,
        "metadata": {
            "sourceCommit": commit,
            "sourceFunction": "chemotools.adaptation.validation.check_metadata_function",
            "sourcePath": "chemotools/adaptation/validation.py",
            "sourceSha256": hashlib.sha256(source_file.read_bytes()).hexdigest(),
            "pythonVersion": platform.python_version(),
            "numpyVersion": np.__version__, "sklearnVersion": sklearn.__version__,
            "caseCount": len(cases),
            "nativeConvention": "func(X, metadataStruct), or func(X) without metadata",
        },
        "cases": cases,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=FIXTURES / "metadata_validation_reference.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside tests/fixtures")
    fixture = build_fixture()
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2, allow_nan=False)+"\n",
                           encoding="utf-8")
    print(f"Wrote {fixture['metadata']['caseCount']} metadata-validation cases to {destination}")


if __name__ == "__main__":
    main()
