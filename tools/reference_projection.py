"""Append supervised and external projection cases from pinned source code."""

from __future__ import annotations

import numpy as np

from chemotools.projection import (
    DirectOrthogonalization,
    ExternalParameterOrthogonalization,
    OrthogonalPLS,
    OrthogonalSignalCorrection,
)


def _spectra(n_samples, n_features, offset=0):
    grid = np.linspace(-1.0, 1.0, n_features)
    sample = np.arange(1, n_samples + 1, dtype=np.float64)[:, None] + offset
    return (
        2.0 + 0.1*sample
        + (0.8 + 0.2*np.sin(0.3*sample))*np.exp(-((grid + 0.3)/0.2)**2)
        + (0.6 + 0.15*np.cos(0.2*sample))*np.exp(-((grid - 0.4)/0.3)**2)
        + 0.03*sample*grid
        + 0.08*np.sin(1.7*sample*grid)
        + 0.06*np.cos(2.3*sample*(grid + 0.2))
    )


def append_cases(add, x_train, x_test, grid):
    """Add finite, identifiable calibration and held-out source oracles."""
    del x_train, x_test, grid
    train = _spectra(9, 13)
    test = _spectra(4, 13, offset=9)
    sample = np.arange(1, 10, dtype=np.float64)
    response = 0.4*np.sin(0.37*sample) + 0.03*sample + 0.01*np.cos(0.8*sample)
    response_multi = np.column_stack((
        response,
        0.6*np.cos(0.29*sample) + 0.02*sample**2,
    ))
    data = {"train_data": train, "test_data": test, "absolute_tolerance": 1e-8}

    add(
        "projection_do_default", DirectOrthogonalization,
        "patworks.preprocessing.DirectOrthogonalization",
        train_response=response, **data,
    )
    add(
        "projection_do_multivariate_two", DirectOrthogonalization,
        "patworks.preprocessing.DirectOrthogonalization",
        {"n_components": 2}, {"NumComponents": 2},
        train_response=response_multi, **data,
    )
    add(
        "projection_do_rank_deficient_response", DirectOrthogonalization,
        "patworks.preprocessing.DirectOrthogonalization",
        train_response=np.column_stack((response, response)), **data,
    )
    add(
        "projection_opls_default", OrthogonalPLS,
        "patworks.preprocessing.OPLSFilter",
        train_response=response, **data,
    )
    add(
        "projection_opls_multivariate_two", OrthogonalPLS,
        "patworks.preprocessing.OPLSFilter",
        {"n_components": 2}, {"NumComponents": 2},
        train_response=response_multi, **data,
    )
    osc_class = "patworks.preprocessing.OSC"
    add(
        "projection_osc_default", OrthogonalSignalCorrection, osc_class,
        train_response=response, **data,
    )
    for method in ("wold", "sjoblom", "fearn"):
        add(
            f"projection_osc_{method}_multivariate", OrthogonalSignalCorrection,
            osc_class, {"method": method, "n_components": 1},
            {"Method": method, "NumComponents": 1},
            train_response=response_multi, **data,
        )
        if method != "wold":
            add(
                f"projection_osc_{method}_two", OrthogonalSignalCorrection,
                osc_class, {"method": method}, {"Method": method},
                train_response=response, **data,
            )
    add(
        "projection_osc_sjoblom_controls", OrthogonalSignalCorrection, osc_class,
        {"method": "sjoblom", "n_components": 1, "max_iter": 900, "tol": 1e-7},
        {"Method": "sjoblom", "NumComponents": 1,
         "MaxIterations": 900, "Tolerance": 1e-7},
        train_response=response, **data,
    )
    add(
        "projection_osc_fearn_rank_deficient_response", OrthogonalSignalCorrection,
        osc_class, {"method": "fearn", "n_components": 1},
        {"Method": "fearn", "NumComponents": 1},
        train_response=np.column_stack((response, response)), **data,
    )

    epo_class = "patworks.preprocessing.EPO"
    external = _spectra(11, 13, offset=17)
    add(
        "projection_epo_identity", ExternalParameterOrthogonalization,
        epo_class, **data,
    )
    add(
        "projection_epo_external_default", ExternalParameterOrthogonalization,
        epo_class, fit_parameters={"X_external": external},
        matlab_metadata={"XExternal": external}, **data,
    )
    nuisance_grid = np.linspace(-1.0, 1.0, 13)
    first = np.sin(2.1*np.pi*nuisance_grid)
    second = np.cos(3.4*np.pi*nuisance_grid)
    grouped = np.vstack((
        train[0] + 0.3*first, train[0] - 0.3*first,
        train[1] + 0.2*second, train[1] - 0.2*second,
        train[2] + 0.2*first + 0.4*second,
        train[2] - 0.2*first - 0.4*second,
        train[3] + 0.4*first - 0.2*second,
        train[3] - 0.4*first + 0.2*second,
        train[4] + 5.0*first,
    ))
    ids = np.array(["a", "a", "b", "b", "c", "c", "d", "d", "single"])
    add(
        "projection_epo_grouped", ExternalParameterOrthogonalization, epo_class,
        fit_parameters={"X_external": grouped, "sample_ids": ids},
        matlab_metadata={"XExternal": grouped, "SampleIDs": ids}, **data,
    )
    singleton_ids = np.arange(external.shape[0])
    add(
        "projection_epo_singletons", ExternalParameterOrthogonalization, epo_class,
        fit_parameters={"X_external": external, "sample_ids": singleton_ids},
        matlab_metadata={"XExternal": external, "SampleIDs": singleton_ids}, **data,
    )
    full_external = _spectra(17, 13, offset=23)
    add(
        "projection_epo_truncates_component_count", ExternalParameterOrthogonalization,
        epo_class, {"n_components": 99}, {"NumComponents": 99},
        fit_parameters={"X_external": full_external},
        matlab_metadata={"XExternal": full_external}, **data,
    )
