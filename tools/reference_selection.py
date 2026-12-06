"""Actual upstream index/range selector calibration and held-out cases."""
import numpy as np
from chemotools.feature_selection import IndexSelector, RangeCut


def append_cases(add, x_train, x_test, grid):
    cls = "patworks.preprocessing.IndexSelector"
    add("select_index_all",IndexSelector,cls)
    add("select_index_duplicates",IndexSelector,cls,
        {"features":[16,0,0,5]},{"Features":[17,1,1,6]})
    add("select_index_negative",IndexSelector,cls,
        {"features":[-1,0,-3]},{"Features":[-1,1,-3]})
    mask = np.arange(grid.size)%3==0
    add("select_index_mask",IndexSelector,cls,{"features":mask},{"Features":mask})
    axis = 1000+100*grid
    add("select_index_coordinates",IndexSelector,cls,
        {"features":[1010,902,1088],"x_axis":axis},
        {"Features":[1010,902,1088],"XAxis":axis})
    cls = "patworks.preprocessing.RangeSelector"
    # RangeCut drops the last variable by default; RangeSelector keeps it, so
    # the upstream default is reproduced with an explicit End=-1.
    add("select_range_default",RangeCut,cls,{},{"End":-1})
    add("select_range_exclusive",RangeCut,cls,
        {"start":2,"end":9},{"Start":3,"End":10})
    add("select_range_negative_end",RangeCut,cls,
        {"start":1,"end":-3},{"Start":2,"End":-3})
    add("select_range_clipped",RangeCut,cls,
        {"start":10,"end":999},{"Start":11,"End":1000})
    add("select_range_coordinates",RangeCut,cls,
        {"start":930,"end":1082,"x_axis":axis},
        {"Start":930,"End":1082,"XAxis":axis})
