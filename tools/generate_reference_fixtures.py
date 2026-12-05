"""Generate MATLAB parity fixtures using the checked-out Python implementation.

From the repository root, after installing NumPy, SciPy, and scikit-learn:

    .venv/Scripts/python.exe tools/generate_reference_fixtures.py

The default output is tests/fixtures/upstream_reference.json. An optional
--output path must remain inside tests/fixtures. No MATLAB, PLS_Toolbox, or
upstream source files are modified. Python bytecode writing is disabled.
Expected values always come from actual upstream estimator methods, never
from a separate numerical reimplementation.
"""

from __future__ import annotations

import argparse
import importlib
import json
import platform
import subprocess
import sys
from pathlib import Path
from typing import Any

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
SOURCE_COMMIT = "d6e26c5bd5e652722e74d242021f8b327de34599"
FIXTURES = ROOT / "tests" / "fixtures"
sys.path.insert(0, str(UPSTREAM))

import numpy as np  # noqa: E402
import scipy  # noqa: E402
import sklearn  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402

import chemotools  # noqa: E402
from chemotools.baseline import (  # noqa: E402
    AirPls,
    ConstantBaselineCorrection,
    LinearCorrection,
    PolynomialCorrection,
)
from chemotools.derivative import SavitzkyGolay  # noqa: E402
from chemotools.scale import (  # noqa: E402
    MinMaxScaler,
    NormScaler,
    ParetoScaler,
    PointScaler,
)
from chemotools.scatter import (  # noqa: E402
    ExtendedMultiplicativeScatterCorrection,
    MultiplicativeScatterCorrection,
    StandardNormalVariate,
)
from chemotools.smooth import SavitzkyGolayFilter, WhittakerSmooth  # noqa: E402


def as_json(value: Any) -> Any:
    """Convert estimator options and outputs to strict JSON values."""
    if isinstance(value, np.ndarray):
        return value.tolist()
    if isinstance(value, np.generic):
        return value.item()
    if isinstance(value, dict):
        return {key: as_json(item) for key, item in value.items()}
    if isinstance(value, (tuple, list)):
        return [as_json(item) for item in value]
    if callable(value):
        return f"{value.__module__}.{value.__qualname__}"
    return value


def spectral_data() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Create deterministic, positive, noncollinear calibration and test rows."""
    grid = np.linspace(-1.0, 1.0, 17)
    peak_a = np.exp(-((grid + 0.35) / 0.22) ** 2)
    peak_b = np.exp(-((grid - 0.40) / 0.31) ** 2)
    ripple_a = np.sin(2.3 * np.pi * grid)
    ripple_b = np.cos(3.7 * np.pi * grid)
    configurations = [
        (1.0, 0.7, 2.0, 0.15, 0.10, 0.04, 0.02),
        (1.5, 0.5, 2.3, -0.12, 0.16, -0.03, 0.05),
        (0.7, 1.2, 1.8, 0.22, 0.07, 0.06, -0.04),
        (1.2, 1.0, 2.5, -0.18, 0.21, -0.05, -0.03),
        (1.1, 0.9, 2.2, 0.08, 0.12, 0.02, -0.01),
        (0.8, 1.4, 1.9, -0.20, 0.25, -0.04, 0.03),
        (1.6, 0.6, 2.7, 0.17, 0.04, 0.03, 0.06),
    ]
    rows = []
    for a, b, offset, slope, curve, ripple_1, ripple_2 in configurations:
        rows.append(
            offset
            + a * peak_a
            + b * peak_b
            + slope * grid
            + curve * grid**2
            + ripple_1 * ripple_a
            + ripple_2 * ripple_b
        )
    data = np.asarray(rows, dtype=np.float64)
    return data[:4], data[4:], grid


def build_fixture() -> dict[str, Any]:
    """Evaluate each supported case against the actual local upstream classes."""
    module_path = Path(chemotools.__file__).resolve()
    if not module_path.is_relative_to(UPSTREAM.resolve()):
        raise RuntimeError(f"Chemotools imported from unexpected location: {module_path}")
    commit = subprocess.run(
        ["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout.strip()
    if commit != SOURCE_COMMIT:
        raise RuntimeError(f"Expected Chemotools {SOURCE_COMMIT}, found {commit}")

    x_train, x_test, grid = spectral_data()
    cases: list[dict[str, Any]] = []

    def add(
        name: str,
        estimator_type: type,
        matlab_class: str,
        python_options: dict[str, Any] | None = None,
        matlab_options: dict[str, Any] | None = None,
        *,
        train_data: np.ndarray | None = None,
        test_data: np.ndarray | None = None,
        absolute_tolerance: float = 1e-10,
        train_response: np.ndarray | None = None,
        fit_parameters: dict[str, Any] | None = None,
        transform_parameters: dict[str, Any] | None = None,
        matlab_metadata: dict[str, Any] | None = None,
        matlab_transform_metadata: dict[str, Any] | None = None,
    ) -> None:
        python_options = {} if python_options is None else python_options
        matlab_options = {} if matlab_options is None else matlab_options
        estimator = estimator_type(**python_options)
        train_data = x_train if train_data is None else np.asarray(train_data,dtype=np.float64)
        test_data = x_test if test_data is None else np.asarray(test_data,dtype=np.float64)
        fit_parameters = {} if fit_parameters is None else fit_parameters
        transform_parameters = {} if transform_parameters is None else transform_parameters
        matlab_metadata = {} if matlab_metadata is None else matlab_metadata
        matlab_transform_metadata = matlab_metadata if matlab_transform_metadata is None else matlab_transform_metadata
        expected_train = np.asarray(estimator.fit_transform(
            train_data.copy(),train_response,**fit_parameters), dtype=np.float64)
        expected_test = np.asarray(estimator.transform(test_data.copy(),**transform_parameters), dtype=np.float64)
        if expected_train.ndim != 2 or expected_test.ndim != 2:
            raise ValueError(f"Unexpected output dimensions for reference case {name}")
        if not np.isfinite(expected_train).all() or not np.isfinite(expected_test).all():
            raise ValueError(f"Non-finite values in reference case {name}")
        cases.append(
            {
                "name": name,
                "matlabClass": matlab_class,
                "options": matlab_options,
                "pythonClass": f"{estimator_type.__module__}.{estimator_type.__qualname__}",
                "pythonOptions": python_options,
                "Xtrain": train_data,
                "Xtest": test_data,
                "absoluteTolerance": absolute_tolerance,
                "trainResponse": [] if train_response is None else train_response,
                "matlabMetadata": matlab_metadata,
                "predictionMetadata": matlab_transform_metadata,
                "expectedTrain": expected_train,
                "expectedTest": expected_test,
            }
        )

    add("snv", StandardNormalVariate, "patworks.preprocessing.SNV")
    msc_class = "patworks.preprocessing.MSC"
    add("msc_mean", MultiplicativeScatterCorrection, msc_class)
    add(
        "msc_median", MultiplicativeScatterCorrection, msc_class,
        {"method": "median"}, {"Method": "median"},
    )
    weights = np.linspace(0.5, 1.7, grid.size)
    weights[[2, 9]] = 0.0
    reference = np.mean(x_train, axis=0) + 0.015 * np.sin(4.1 * np.pi * grid)
    add(
        "msc_weighted_reference", MultiplicativeScatterCorrection, msc_class,
        {"weights": weights, "reference": reference},
        {"Weights": weights, "Reference": reference},
    )

    emsc_class = "patworks.preprocessing.EMSC"
    add("emsc_mean", ExtendedMultiplicativeScatterCorrection, emsc_class)
    add(
        "emsc_median_order_one", ExtendedMultiplicativeScatterCorrection, emsc_class,
        {"method": "median", "order": 1}, {"Method": "median", "Order": 1},
    )
    add(
        "emsc_weighted", ExtendedMultiplicativeScatterCorrection, emsc_class,
        {"weights": weights}, {"Weights": weights},
    )
    interferences = np.stack(
        (np.sin(3.1 * np.pi * grid), np.cos(5.2 * np.pi * grid)), axis=0
    )
    add(
        "emsc_interferences", ExtendedMultiplicativeScatterCorrection, emsc_class,
        {"interferences": interferences}, {"Interferences": interferences},
    )
    add(
        "emsc_weighted_reference_interferences",
        ExtendedMultiplicativeScatterCorrection, emsc_class,
        {"weights": weights, "reference": reference, "interferences": interferences},
        {"Weights": weights, "Reference": reference, "Interferences": interferences},
    )

    pareto_class = "patworks.preprocessing.ParetoScaler"
    add("pareto_default", ParetoScaler, pareto_class)
    add("pareto_center", ParetoScaler, pareto_class, {"p": 0.0}, {"P": 0.0})
    add("pareto_autoscale", ParetoScaler, pareto_class, {"p": 1.0}, {"P": 1.0})
    add(
        "pareto_no_center", ParetoScaler, pareto_class,
        {"p": 0.3, "with_mean": False}, {"P": 0.3, "WithMean": False},
    )
    for order in (1, 2, 3):
        add(
            f"norm_l{order}", NormScaler, "patworks.preprocessing.VectorNormalizer",
            {"l_norm": order}, {"LNorm": order},
        )
    add("point_default", PointScaler, "patworks.preprocessing.PeakNormalizer")
    add(
        "point_index", PointScaler, "patworks.preprocessing.PeakNormalizer",
        {"point": 8}, {"Point": 9},
    )
    x_axis = np.linspace(1000.0, 1800.0, grid.size)
    add(
        "point_axis", PointScaler, "patworks.preprocessing.PeakNormalizer",
        {"point": 1473, "x_axis": x_axis}, {"Point": 1473, "XAxis": x_axis},
    )
    add("minmax_range", MinMaxScaler, "patworks.preprocessing.RangeNormalizer")
    add(
        "minmax_max_only", MinMaxScaler, "patworks.preprocessing.RangeNormalizer",
        {"use_min": False}, {"UseMin": False},
    )
    for with_mean, with_std, suffix in (
        (True, True, "default"),
        (True, False, "center"),
        (False, True, "scale"),
        (False, False, "identity"),
    ):
        add(
            f"standard_{suffix}", StandardScaler, "patworks.preprocessing.StandardScaler",
            {"with_mean": with_mean, "with_std": with_std},
            {"WithMean": with_mean, "WithStd": with_std},
        )

    modes = ("nearest", "mirror", "constant", "wrap", "interp")
    for mode in modes:
        add(
            f"sg_derivative_odd_{mode}", SavitzkyGolay,
            "patworks.preprocessing.SavGol",
            {"window_length": 5, "polyorder": 3, "deriv": 1, "mode": mode},
            {"Window": 5, "PolyOrder": 3, "Derivative": 1, "PaddingMode": mode},
        )
        add(
            f"sg_derivative_even_{mode}", SavitzkyGolay,
            "patworks.preprocessing.SavGol",
            {"window_length": 4, "polyorder": 2, "deriv": 1, "mode": mode},
            {"Window": 4, "PolyOrder": 2, "Derivative": 1, "PaddingMode": mode},
        )
        add(
            f"sg_smooth_{mode}", SavitzkyGolayFilter,
            "patworks.preprocessing.SavGol",
            {"window_length": 5, "polyorder": 2, "mode": mode},
            {"Window": 5, "PolyOrder": 2, "PaddingMode": mode},
        )
    add(
        "sg_second_derivative", SavitzkyGolay, "patworks.preprocessing.SavGol",
        {"window_length": 7, "polyorder": 3, "deriv": 2, "mode": "interp"},
        {"Window": 7, "PolyOrder": 3, "Derivative": 2, "PaddingMode": "interp"},
    )
    add("sg_derivative_default", SavitzkyGolay, "patworks.preprocessing.SavGol",
        {}, {"Derivative": 1})
    add("sg_smooth_default", SavitzkyGolayFilter, "patworks.preprocessing.SavGol")

    add("whittaker_default", WhittakerSmooth, "patworks.preprocessing.WhittakerFilter")
    add(
        "whittaker_sparse", WhittakerSmooth, "patworks.preprocessing.WhittakerFilter",
        {"lam": 237.0, "solver_type": "sparse"},
        {"Lambda": 237.0, "SolverType": "sparse"},
    )
    add(
        "whittaker_weighted", WhittakerSmooth, "patworks.preprocessing.WhittakerFilter",
        {"lam": 37.0, "weights": weights}, {"Lambda": 37.0, "Weights": weights},
    )
    add("airpls_default", AirPls, "patworks.preprocessing.AirPLS")
    add(
        "airpls_sparse", AirPls, "patworks.preprocessing.AirPLS",
        {"lam": 73.0, "solver_type": "sparse"},
        {"Lambda": 73.0, "SolverType": "sparse"},
    )
    add(
        "airpls_iteration_cap", AirPls, "patworks.preprocessing.AirPLS",
        {"lam": 137.0, "nr_iterations": 7, "max_iter_after_warmstart": 2},
        {"Lambda": 137.0, "MaxIterations": 7, "MaxIterAfterWarmstart": 2},
    )

    constant_class = "patworks.preprocessing.ConstantBaseline"
    add("constant_default", ConstantBaselineCorrection, constant_class)
    add(
        "constant_interval", ConstantBaselineCorrection, constant_class,
        {"start": 2, "end": 6}, {"Start": 3, "End": 7},
    )
    add(
        "constant_axis", ConstantBaselineCorrection, constant_class,
        {"start": 1108, "end": 1322, "x_axis": x_axis},
        {"Start": 1108, "End": 1322, "XAxis": x_axis},
    )
    add("linear", LinearCorrection, "patworks.preprocessing.LinearBaseline")
    add("polynomial_default", PolynomialCorrection, "patworks.preprocessing.PolynomialBaseline")
    add(
        "polynomial_quadratic", PolynomialCorrection,
        "patworks.preprocessing.PolynomialBaseline", {"order": 2}, {"Order": 2},
    )
    baseline_indices = [0, 1, 7, 14, 16]
    add(
        "polynomial_indices", PolynomialCorrection,
        "patworks.preprocessing.PolynomialBaseline",
        {"order": 2, "indices": baseline_indices},
        {"Order": 2, "Indices": [index + 1 for index in baseline_indices]},
    )

    from chemotools.physics import IntensityConversion
    conversions = [
        ("absorbance", "transmittance"), ("transmittance", "absorbance"),
        ("reflectance", "kubelka_munk"), ("kubelka_munk", "reflectance"),
        ("reflectance", "pseudoabsorbance"), ("pseudoabsorbance", "reflectance"),
    ]
    for source_unit, target_unit in conversions:
        add(f"physics_{source_unit}_to_{target_unit}", IntensityConversion,
            "patworks.preprocessing.IntensityConverter",
            {"input_unit":source_unit,"output_unit":target_unit},
            {"InputUnit":source_unit,"OutputUnit":target_unit},
            train_data=x_train/6,test_data=x_test/6)

    for module_name in ("reference_baseline", "reference_filters", "reference_normalization",
                        "reference_projection", "reference_selection", "reference_adaptation"):
        importlib.import_module(module_name).append_cases(add, x_train, x_test, grid)

    names = [case["name"] for case in cases]
    if len(set(names)) != len(names):
        raise ValueError("Reference case names must be unique")
    return as_json(
        {
            "schemaVersion": 1,
            "metadata": {
                "sourceRepository": "https://github.com/paucablop/chemotools",
                "sourceCommit": commit,
                "pythonVersion": platform.python_version(),
                "numpyVersion": np.__version__,
                "scipyVersion": scipy.__version__,
                "sklearnVersion": sklearn.__version__,
                "chemotoolsVersion": getattr(chemotools, "__version__", f"git:{commit}"),
                "generator": "tools/generate_reference_fixtures.py",
                "indexConvention": "Python zero-based indices map to MATLAB one-based indices",
                "caseCount": len(cases),
            },
            "Xtrain": x_train,
            "Xtest": x_test,
            "cases": cases,
        }
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output", type=Path, default=FIXTURES / "upstream_reference.json",
        help="Destination JSON file, restricted to the repository tests/fixtures directory",
    )
    arguments = parser.parse_args()
    destination = arguments.output.resolve()
    if not destination.is_relative_to(FIXTURES.resolve()) or destination.suffix.lower() != ".json":
        parser.error("--output must be a .json file inside this repository's tests/fixtures")
    payload = build_fixture()
    encoded = json.dumps(payload, indent=2, allow_nan=False) + "\n"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(encoded, encoding="utf-8")
    print(f"Wrote {payload['metadata']['caseCount']} reference cases to {destination}")
    print(f"Upstream source commit: {payload['metadata']['sourceCommit']}")


if __name__ == "__main__":
    main()
