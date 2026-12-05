"""Generate two synthetic six-scan Eigenvector v6 objects in MAT v5 format.

Current MATLAB classdef objects use a different on-disk representation. The
checked-in fixture exercises the original format without a toolbox dependency.
"""
from pathlib import Path

import numpy as np
from scipy.io import savemat
from scipy.io.matlab import MatlabObject


def cells(shape):
    result = np.empty(shape, dtype=object)
    for index in np.ndindex(shape):
        result[index] = np.empty((0, 0))
    return result


def spectrum(controlled):
    order = np.roll(np.arange(6), 3) if controlled else np.arange(6)
    ids = ["API02_RW1_v1", "API05_RW1_v2"]
    label = cells((2, 2, 2))
    label[0, 0, 0] = np.array([f"RH00_{ids[j//3]}.{j%3}" for j in order])
    label[0, 1, 0] = "Scan"
    label[0, 0, 1] = np.array([["Cal", "Test"][j//3] for j in order])
    label[0, 1, 1] = "Role"
    include = cells((2, 2))
    include[0, 0] = np.arange(1, 7, dtype=float)
    include[1, 0] = np.arange(1, 4, dtype=float)
    axis = cells((2, 2))
    axis[1, 0] = np.array([30., 20., 10.])
    empty = np.empty((0, 0))
    now = np.array([2000., 1., 1., 0., 0., 0.])
    axis_types = np.array([["none"], ["none"]], dtype=object)
    fields = dict(name="fixture", type="data", author="", date=now, moddate=now,
                  imagesize=empty, imagemode=empty,
                  data=np.arange(1, 19, dtype=float).reshape(6, 3, order="F")[order]+5*controlled,
                  label=label, axisscale=axis, imageaxisscale=cells((2, 2)), title=cells((2, 2)))
    fields.update({"class": cells((2, 2)), "include": include, "classlookup": cells((2, 1)),
                   "axistype": axis_types, "imageaxistype": axis_types, "description": "",
                   "userdata": empty, "datasetversion": "6.0",
                   "history": np.array([["Synthetic fixture"]], dtype=object),
                   "uniqueid": "synthetic-controlled" if controlled else "synthetic-ambient"})
    value = np.empty((1, 1), dtype=[(name, object) for name in fields])
    value[0, 0] = tuple(fields.values())
    return MatlabObject(value, "dataset")


if __name__ == "__main__":
    savemat(Path(__file__).with_name("granule_legacy_objects.mat"),
            {"Granules_NIR_data_ambient_moisture": spectrum(False),
             "Granules_NIR_data_moisture_controlled": spectrum(True)}, do_compression=True)
