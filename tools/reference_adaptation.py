"""Append calibration transfer, interpolation, and metadata-function oracles."""

from __future__ import annotations

import numpy as np

from chemotools.adaptation import (
    DirectStandardization,
    MetadataFunctionTransformer,
    PiecewiseDirectStandardization,
    SpectralSpaceTransform,
    XAxisInterpolator,
    functions,
)


def append_cases(add, x_train, x_test, grid):
    """Evaluate actual pinned estimators with fit and prediction metadata."""
    feature = np.arange(1, grid.size + 1, dtype=np.float64)
    source = 1.13*x_train + 0.035*np.roll(x_train, 1, axis=1) + 0.04*np.sin(feature)
    paired = {
        "fit_parameters": {"X_source": source},
        "matlab_metadata": {"XSource": source},
        "matlab_transform_metadata": {},
        "absolute_tolerance": 1e-8,
    }
    for estimator in (DirectStandardization, PiecewiseDirectStandardization,
                      SpectralSpaceTransform):
        matlab_class = f"patworks.adaptation.{estimator.__name__}"
        add(f"adaptation_{estimator.__name__}_identity", estimator, matlab_class)
        # PATworks PDS defaults to Scale=false; the upstream default autoscales.
        upstream = {"Scale": True} if estimator is PiecewiseDirectStandardization else None
        add(f"adaptation_{estimator.__name__}_default", estimator, matlab_class,
            None, upstream, **paired)
    pds_class = "patworks.adaptation.PiecewiseDirectStandardization"
    for storage in ("dense", "band"):
        for scale in (True, False):
            add(
                f"adaptation_pds_{storage}_scale_{scale}", PiecewiseDirectStandardization,
                pds_class,
                {"window_length": 2, "n_components": 2, "scale": scale, "storage": storage},
                {"WindowLength": 2, "NumComponents": 2, "Scale": scale, "Storage": storage},
                **paired,
            )
    add(
        "adaptation_pds_band_oversized_window", PiecewiseDirectStandardization,
        pds_class, {"storage": "band"}, {"Storage": "band", "Scale": True}, **paired,
    )
    add(
        "adaptation_pds_one_component", PiecewiseDirectStandardization,
        pds_class, {"window_length": 1, "n_components": 1},
        {"WindowLength": 1, "NumComponents": 1, "Scale": True}, **paired,
    )
    sst_class = "patworks.adaptation.SpectralSpaceTransform"
    for with_mean, with_std in ((True, True), (False, False), (False, True)):
        add(
            f"adaptation_sst_mean_{with_mean}_std_{with_std}", SpectralSpaceTransform,
            sst_class, {"with_mean": with_mean, "with_std": with_std},
            {"WithMean": with_mean, "WithStd": with_std}, **paired,
        )
    add(
        "adaptation_sst_one_component", SpectralSpaceTransform, sst_class,
        {"n_components": 1}, {"NumComponents": 1}, **paired,
    )

    interpolator_class = "patworks.adaptation.XAxisInterpolator"
    common = np.linspace(-0.8, 0.8, 23)
    for method in ("linear", "cubic", "pchip"):
        add(
            f"adaptation_interpolation_{method}", XAxisInterpolator, interpolator_class,
            {"common_x_axis": common, "method": method},
            {"CommonXAxis": common, "Method": method},
            fit_parameters={"x_axis": grid}, transform_parameters={"x_axis": grid},
            matlab_metadata={"XAxis": grid}, matlab_transform_metadata={"XAxis": grid},
        )
    common_outside = np.linspace(-1.3, 1.3, 23)
    for method in ("linear", "cubic", "pchip"):
        add(
            f"adaptation_interpolation_{method}_fills", XAxisInterpolator,
            interpolator_class,
            {"common_x_axis": common_outside, "method": method, "left": -3.0, "right": 4.0},
            {"CommonXAxis": common_outside, "Method": method, "Left": -3.0, "Right": 4.0},
            fit_parameters={"x_axis": grid}, transform_parameters={"x_axis": grid},
            matlab_metadata={"XAxis": grid}, matlab_transform_metadata={"XAxis": grid},
        )
    add(
        "adaptation_interpolation_endpoint_fills", XAxisInterpolator, interpolator_class,
        {"common_x_axis": common_outside, "left": None, "right": None},
        {"CommonXAxis": common_outside, "Left": [], "Right": []},
        fit_parameters={"x_axis": grid}, transform_parameters={"x_axis": grid},
        matlab_metadata={"XAxis": grid}, matlab_transform_metadata={"XAxis": grid},
    )
    train_axes = grid + np.linspace(-0.04, 0.04, x_train.shape[0])[:, None]
    test_axes = grid + np.linspace(0.03, -0.02, x_test.shape[0])[:, None]
    add(
        "adaptation_interpolation_per_row_axes", XAxisInterpolator, interpolator_class,
        {"common_x_axis": common, "method": "pchip"},
        {"CommonXAxis": common, "Method": "pchip"},
        fit_parameters={"x_axis": train_axes}, transform_parameters={"x_axis": test_axes},
        matlab_metadata={"XAxis": train_axes}, matlab_transform_metadata={"XAxis": test_axes},
    )

    metadata_class = "patworks.adaptation.MetadataFunctionTransformer"
    shared_reference = np.mean(x_train, axis=0, keepdims=True)*0.1
    helper_names = {
        "subtract_reference": "subtractReference",
        "divide_by_reference": "divideByReference",
        "scale_by_factor": "scaleByFactor",
        "add_offset": "addOffset",
    }
    helper_cases = (
        ("subtract_reference", "reference", shared_reference, shared_reference),
        ("divide_by_reference", "reference", shared_reference, shared_reference),
        ("scale_by_factor", "factor", np.linspace(0.7, 1.3, grid.size)[None, :],
         np.linspace(0.7, 1.3, grid.size)[None, :]),
        ("add_offset", "offset", 0.3, -0.2),
    )
    for name, key, train_value, test_value in helper_cases:
        add(
            f"adaptation_metadata_{name}", MetadataFunctionTransformer, metadata_class,
            {"func": getattr(functions, name), "metadata": [key]},
            {"Func": helper_names[name], "MetadataFields": [key]},
            fit_parameters={key: train_value, "ignored": 123},
            transform_parameters={key: test_value, "ignored": 456},
            matlab_metadata={key: train_value, "ignored": 123},
            matlab_transform_metadata={key: test_value, "ignored": 456},
        )
    for name, key in (("subtract_reference", "reference"), ("scale_by_factor", "factor")):
        train_values = np.linspace(0.7, 1.1, x_train.shape[0])[:, None]
        test_values = np.linspace(0.8, 1.2, x_test.shape[0])[:, None]
        add(
            f"adaptation_metadata_{name}_per_sample", MetadataFunctionTransformer,
            metadata_class, {"func": getattr(functions, name), "metadata": [key]},
            {"Func": helper_names[name], "MetadataFields": [key]},
            fit_parameters={key: train_values}, transform_parameters={key: test_values},
            matlab_metadata={key: train_values}, matlab_transform_metadata={key: test_values},
        )
    add(
        "adaptation_metadata_full_reference", MetadataFunctionTransformer, metadata_class,
        {"func": functions.subtract_reference, "metadata": ["reference"]},
        {"Func": "subtractReference", "MetadataFields": ["reference"]},
        fit_parameters={"reference": 0.1*np.sin(x_train)},
        transform_parameters={"reference": 0.2*np.cos(x_test)},
        matlab_metadata={"reference": 0.1*np.sin(x_train)},
        matlab_transform_metadata={"reference": 0.2*np.cos(x_test)},
    )
    add(
        "adaptation_metadata_no_validation", MetadataFunctionTransformer, metadata_class,
        {"func": functions.add_offset, "metadata": ["offset"], "validate": False},
        {"Func": "addOffset", "MetadataFields": ["offset"], "Validate": False},
        fit_parameters={"offset": 0.25}, transform_parameters={"offset": -0.5},
        matlab_metadata={"offset": 0.25}, matlab_transform_metadata={"offset": -0.5},
    )
