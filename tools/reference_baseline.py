"""Append baseline parity cases evaluated by the pinned upstream classes."""

from __future__ import annotations

import numpy as np

from chemotools.baseline import (
    ArPls,
    AsLs,
    CubicSplineCorrection,
    NonNegative,
    RubberbandCorrection,
    SubtractReference,
)


def append_cases(add, x_train, x_test, grid):
    """Use the shared fixture generator's add callback and spectral matrices."""
    del x_test
    for name, estimator, matlab_class, parameter, nondefault in (
        ("arpls", ArPls, "patworks.preprocessing.ArPLS", "ratio", 0.035),
        ("asls", AsLs, "patworks.preprocessing.AsLS", "penalty", 0.17),
    ):
        matlab_parameter = "Tolerance" if parameter == "ratio" else "Asymmetry"
        add(f"{name}_default", estimator, matlab_class)
        add(
            f"{name}_sparse", estimator, matlab_class,
            {"lam": 73.0, "solver_type": "sparse", parameter: nondefault},
            {"Lambda": 73.0, "Solver": "sparse", matlab_parameter: nondefault},
        )
        add(
            f"{name}_iteration_cap", estimator, matlab_class,
            {
                "lam": 137.0,
                "nr_iterations": 7,
                "max_iter_after_warmstart": 2,
                parameter: nondefault,
            },
            {
                "Lambda": 137.0,
                "MaxIterations": 7,
                "MaxIterationsAfterWarmStart": 2,
                matlab_parameter: nondefault,
            },
        )
        add(
            f"{name}_zero_lambda", estimator, matlab_class,
            {"lam": 0.0}, {"Lambda": 0.0},
        )

    cubic_class = "patworks.preprocessing.SplineBaseline"
    add("cubic_spline_default", CubicSplineCorrection, cubic_class)
    for name, indices in (
        ("two_interior_anchors", [2, 14]),
        ("three_anchors", [0, 8, 16]),
        ("four_anchors", [0, 4, 10, 16]),
        ("interior_anchors", [1, 4, 8, 12, 15]),
    ):
        add(
            f"cubic_spline_{name}", CubicSplineCorrection, cubic_class,
            {"indices": indices}, {"Indices": [index + 1 for index in indices]},
        )

    rubberband_class = "patworks.preprocessing.RubberbandBaseline"
    add("rubberband_default", RubberbandCorrection, rubberband_class)
    add(
        "rubberband_explicit_serial", RubberbandCorrection, rubberband_class,
        {"n_jobs": 1}, {"NJobs": 1},
    )
    nonnegative_class = "patworks.preprocessing.NonNegativeClip"
    add("nonnegative_default", NonNegative, nonnegative_class)
    add(
        "nonnegative_abs", NonNegative, nonnegative_class,
        {"mode": "abs"}, {"Mode": "abs"},
    )

    reference = np.mean(x_train, axis=0) + 0.013*np.sin(3.9*np.pi*grid)
    subtract_class = "patworks.preprocessing.ReferenceBaseline"
    add("subtract_reference_identity", SubtractReference, subtract_class)
    add(
        "subtract_reference_plain", SubtractReference, subtract_class,
        {"reference": reference}, {"Reference": reference},
    )
    add(
        "subtract_reference_scaled", SubtractReference, subtract_class,
        {"reference": reference, "scale_reference": True},
        {"Reference": reference, "ScaleReference": True},
    )
    add(
        "subtract_reference_scaled_interval", SubtractReference, subtract_class,
        {"reference": reference, "scale_reference": True, "start": 2, "end": 10},
        {"Reference": reference, "ScaleReference": True, "Start": 3, "End": 11},
    )
    add(
        "subtract_reference_scaled_clipped_end", SubtractReference, subtract_class,
        {"reference": reference, "scale_reference": True, "start": 2, "end": 100},
        {"Reference": reference, "ScaleReference": True, "Start": 3, "End": 101},
    )
    x_axis = np.linspace(1000.0, 1800.0, grid.size)
    add(
        "subtract_reference_scaled_axis", SubtractReference, subtract_class,
        {
            "reference": reference, "scale_reference": True,
            "start": 1108, "end": 1522, "x_axis": x_axis,
        },
        {
            "Reference": reference, "ScaleReference": True,
            "Start": 1108, "End": 1522, "XAxis": x_axis,
        },
    )
    zero_axis = np.arange(grid.size, dtype=np.float64) - 5
    add(
        "subtract_reference_axis_default_start", SubtractReference, subtract_class,
        {"reference": reference, "scale_reference": True, "x_axis": zero_axis},
        # Upstream reads its default start=0 as a coordinate; an omitted Start
        # is the first variable in PATworks, so pass the coordinate explicitly.
        {"Reference": reference, "ScaleReference": True, "Start": 0, "XAxis": zero_axis},
    )
    add(
        "subtract_reference_axis_default_end", SubtractReference, subtract_class,
        {
            "reference": reference, "scale_reference": True,
            "start": 1373, "x_axis": x_axis,
        },
        {
            "Reference": reference, "ScaleReference": True,
            "Start": 1373, "XAxis": x_axis,
        },
    )
