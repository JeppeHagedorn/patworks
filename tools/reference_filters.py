"""Append actual upstream smoothing/derivative cases to the shared fixture set.

Imported by generate_reference_fixtures.py; this module does not write files or
run benchmarks. The add callback has the shared generator's signature:
add(name, estimator_type, matlab_class, python_options=None, matlab_options=None).
"""

from chemotools.derivative import NorrisWilliams
from chemotools.smooth import MeanFilter, MedianFilter, ModifiedSincFilter, SavitzkyGolayFilter


def append_cases(add, x_train, x_test, grid):
    """Cover boundary modes, short signals, axes, and exact kernel conventions."""
    modes = ("nearest", "constant", "reflect", "wrap", "mirror")
    for mode in modes:
        for width in (3, 4):
            add(
                f"mean_{mode}_width{width}", MeanFilter, "patworks.preprocessing.MeanFilter",
                {"window_length": width, "mode": mode},
                {"Window": width, "PaddingMode": mode},
            )
        add(
            f"norris_first_{mode}", NorrisWilliams, "patworks.preprocessing.NorrisWilliamsDerivative",
            {"mode": mode}, {"PaddingMode": mode},
        )
        add(
            f"norris_second_{mode}", NorrisWilliams, "patworks.preprocessing.NorrisWilliamsDerivative",
            {"window_length": 3, "gap_size": 5, "deriv": 2, "mode": mode},
            {"Window": 3, "GapSize": 5, "Derivative": 2, "PaddingMode": mode},
        )
    add("mean_width1", MeanFilter, "patworks.preprocessing.MeanFilter",
        {"window_length": 1}, {"Window": 1})
    add("mean_oversized_mirror", MeanFilter, "patworks.preprocessing.MeanFilter",
        {"window_length": 25, "mode": "mirror"},
        {"Window": 25, "PaddingMode": "mirror"})

    for mode in (*modes, "grid-constant", "grid-mirror", "grid-wrap"):
        add(
            f"median_{mode.replace('-', '_')}", MedianFilter,
            "patworks.preprocessing.MedianFilter",
            {"window_length": 5, "mode": mode}, {"Window": 5, "PaddingMode": mode},
        )
    add("median_oversized_reflect", MedianFilter, "patworks.preprocessing.MedianFilter",
        {"window_length": 25, "mode": "reflect"},
        {"Window": 25, "PaddingMode": "reflect"})

    for width, gap, deriv in ((4, 2, 1), (4, 3, 1), (4, 2, 2), (3, 1, 1), (3, 1, 2), (3, 4, 2)):
        add(
            f"norris_width{width}_gap{gap}_deriv{deriv}", NorrisWilliams,
            "patworks.preprocessing.NorrisWilliamsDerivative",
            {"window_length": width, "gap_size": gap, "deriv": deriv},
            {"Window": width, "GapSize": gap, "Derivative": deriv},
        )

    fir_modes = ("nearest", "constant", "wrap", "mirror", "interp")
    for mode in fir_modes:
        add(
            f"sinc_{mode}", ModifiedSincFilter, "patworks.preprocessing.ModifiedSincFilter",
            {"mode": mode}, {"PaddingMode": mode},
        )
        add(
            f"sinc_samples_{mode}", ModifiedSincFilter,
            "patworks.preprocessing.ModifiedSincFilter",
            {"window_length": 7, "n": 4, "axis": 0, "mode": mode},
            {"Window": 7, "N": 4, "Dimension": 1, "PaddingMode": mode},
        )
        add(
            f"sg_smooth_samples_{mode}", SavitzkyGolayFilter,
            "patworks.preprocessing.SavGol",
            {"window_length": 3, "polyorder": 1, "axis": 0, "mode": mode},
            {"Window": 3, "PolyOrder": 1, "Dimension": 1, "PaddingMode": mode},
        )
    for order in (2, 4, 6, 8, 10, 12):
        add(
            f"sinc_order{order}", ModifiedSincFilter, "patworks.preprocessing.ModifiedSincFilter",
            {"n": order}, {"N": order},
        )
    add("sinc_no_corrections", ModifiedSincFilter, "patworks.preprocessing.ModifiedSincFilter",
        {"use_corrections": False}, {"UseCorrections": False})
    add("sinc_alpha", ModifiedSincFilter, "patworks.preprocessing.ModifiedSincFilter",
        {"alpha": 1.7, "n": 8, "window_length": 25},
        {"Alpha": 1.7, "N": 8, "Window": 25})
    add("sinc_short_kernel", ModifiedSincFilter, "patworks.preprocessing.ModifiedSincFilter",
        {"window_length": 3, "n": 2}, {"Window": 3, "N": 2})
    add("sg_smooth_samples_short_interp", SavitzkyGolayFilter,
        "patworks.preprocessing.SavGol",
        {"window_length": 7, "polyorder": 2, "axis": 0, "mode": "interp"},
        {"Window": 7, "PolyOrder": 2, "Dimension": 1, "PaddingMode": "interp"})
