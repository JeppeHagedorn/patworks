---
name: patworks-grouped-validation
description: Design and audit nested PLS validation in PATworks MATLAB (R2026b) when replicate scans, specimens, batches or time order constrain which rows may be used for tuning. Use when the user requests PATworks or the project uses patworks.*, and the task tunes a model with grouped or chronological data.
---

# Validate a PLS selection procedure with groups or time

State the prediction target before making folds. A new scan of a known
vial, a new vial and a future production batch ask different questions;
use the independent unit the claim needs. Check missing labels, IDs reused
across batches and the number of independent units left for tuning in each
training set. Reserve any external test set before this step.

## Exchangeable groups

Eight specimens, two scans each, four outer folds. Replace the generated
arrays with calibration rows only. Give the search the training subset its
callback receives: a callback that captures the full matrix leaks held-out
rows. Keep learned preprocessing and variable selection inside the search.

```matlab
g = repelem((1:8)', 2);                       % specimen of each scan
y = g + 0.1*sin(g);
s = RandStream('mt19937ar', 'Seed', 101);
X = (1:6) + y*sin(1:6) + 0.1*randn(s, numel(g), 6);
outer = patworks.modelSelection.makeSplits(numel(g), Method="group", ...
    Groups=g, NumFolds=4, Seed=19);
search = @(xTrain, yTrain, inner, ctx) patworks.modelSelection.plsPathSearch( ...
    @(config) patworks.preprocessing.SNV(), struct('Name', "SNV"), ...
    1:2, xTrain, yTrain, Splits=inner, NJobs=1);
r = patworks.modelSelection.nestedValidate(search, X, y, Splits=outer, ...
    Groups=g, NumInnerFolds=3, Seed=29, NJobs=1);
for k = 1:numel(outer)
    tr = outer(k).TrainIndices;
    te = outer(k).TestIndices;
    assert(isempty(intersect(g(tr), g(te))), "Outer group overlap in fold %d", k)
    sub = r.InnerSplitsOriginal{k};            % inner folds in original rows
    assert(isequal(sort(vertcat(sub.TestIndices)), sort(tr)), ...
        "Inner test rows must cover the outer training set once in fold %d", k)
    for j = 1:numel(sub)
        a = sub(j).TrainIndices;
        b = sub(j).TestIndices;
        assert(all(ismember([a; b], tr)), "Inner rows outside the outer training set")
        assert(isempty(intersect(g(a), g(b))), "Inner group overlap")
    end
end
assert(isequal(r.TestCounts, ones(numel(g), 1)))   % every scan tested once
fprintf("Nested RMSECV %.3f\n", r.Score);
```

`InnerSplitsOriginal` indexes the original rows, for audits against the
labels; `InnerSplitsLocal` indexes each training subset. The serial
settings keep this check cheap; for a large search parallelize one level.

## Future batches

Sort by acquisition time. Use `Method="time"` for single observations and
`Method="group-time"` for whole batches, at **both** levels: pass `Groups=`
and `InnerDesign=struct('Method', "group-time", 'NumFolds', 2)` to
`nestedValidate`.

```matlab
b = repelem((1:8)', 3);                       % batch of each row, in time order
yb = b + 0.1*cos(b);
s = RandStream('mt19937ar', 'Seed', 7);
Xb = (1:6) + yb*sin(1:6) + 0.1*randn(s, numel(b), 6);
forward = patworks.modelSelection.makeSplits(numel(b), Method="group-time", ...
    Groups=b, NumFolds=4, InitialTrainSize=4);
rb = patworks.modelSelection.nestedValidate(search, Xb, yb, Splits=forward, ...
    Groups=b, InnerDesign=struct('Method', "group-time", 'NumFolds', 2), ...
    Seed=29, NJobs=1);
for k = 1:numel(forward)
    assert(max(forward(k).TrainIndices) < min(forward(k).TestIndices))
    for split = reshape(rb.InnerSplitsOriginal{k}, 1, [])
        assert(max(split.TrainIndices) < min(split.TestIndices))
    end
end
untested = unique(b(rb.TestCounts == 0));    % warm-up batches, never assessed
fprintf("Forward RMSE %.3f; batches never tested: %s\n", rb.Score, join(string(untested'), " "));
```

Here row order is time order, so comparing row numbers checks time; with
real data compare the timestamps and look for ties and overlapping
batches. The first training windows are never tested, so report coverage
instead of asserting every row is tested once. If the first training
window cannot support inner folds, enlarge it (`InitialTrainSize=`) or fix
the model in advance.

## Report

The outer score with units, the assessment count per independent unit and
the candidate grid. Pooled error weights frequently scanned units more;
show unit-level results beside it. For deployment rerun the search on all
calibration rows. Keep the name RMSEP for an untouched external test set.
