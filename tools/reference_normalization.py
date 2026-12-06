"""Append independent upstream RNV and BandScaler reference cases."""

from __future__ import annotations

from chemotools.scale import BandScaler
from chemotools.scatter import RobustNormalVariate


def append_cases(add, x_train, x_test, grid):
    """Register cases through generate_reference_fixtures.build_fixture.add."""
    rnv_class = "patworks.preprocessing.RNV"
    add("rnv_default", RobustNormalVariate, rnv_class)
    add(
        "rnv_middle_percentile", RobustNormalVariate, rnv_class,
        {"percentile": 45.5}, {"Percentile": 45.5},
    )
    add(
        "rnv_minimum_percentile", RobustNormalVariate, rnv_class,
        {"percentile": 0, "epsilon": 0.01},
        {"Percentile": 0, "Epsilon": 0.01},
    )
    add(
        "rnv_maximum_percentile", RobustNormalVariate, rnv_class,
        {"percentile": 100}, {"Percentile": 100},
    )
    add(
        "rnv_without_epsilon", RobustNormalVariate, rnv_class,
        {"percentile": 50, "epsilon": 0.0},
        {"Percentile": 50, "Epsilon": 0.0},
    )
    add(
        "rnv_with_epsilon", RobustNormalVariate, rnv_class,
        {"percentile": 62.5, "epsilon": 0.001},
        {"Percentile": 62.5, "Epsilon": 0.001},
    )

    band_class = "patworks.preprocessing.BandNormalizer"
    add("band_default_excludes_last", BandScaler, band_class, {}, {"End": -1})
    add(
        "band_exclusive_indices", BandScaler, band_class,
        {"start": 2, "end": 9}, {"Start": 3, "End": 10},
    )
    add(
        "band_full_width", BandScaler, band_class,
        {"end": x_train.shape[1]}, {"End": x_train.shape[1] + 1},
    )
    add(
        "band_mean_with_baseline", BandScaler, band_class,
        {"start": 1, "end": 12, "baseline_correction": True},
        {"Start": 2, "End": 13, "BaselineCorrection": True},
    )
    axis = 1000.0 + 100.0 * (grid + 1.0) ** 2
    add(
        "band_mean_nonuniform_axis", BandScaler, band_class,
        {"start": 1050, "end": 1300, "x_axis": axis},
        {"Start": 1050, "End": 1300, "XAxis": axis},
    )
    add(
        "band_area_nonuniform_axis", BandScaler, band_class,
        {"start": 1010, "end": 1400, "x_axis": axis, "aggregation": "area"},
        {"Start": 1010, "End": 1400, "XAxis": axis, "Aggregation": "area"},
    )
    add(
        "band_area_with_baseline", BandScaler, band_class,
        {
            "start": 1010, "end": 1400, "x_axis": axis,
            "aggregation": "area", "baseline_correction": True,
        },
        {
            "Start": 1010, "End": 1400, "XAxis": axis,
            "Aggregation": "area", "BaselineCorrection": True,
        },
    )
