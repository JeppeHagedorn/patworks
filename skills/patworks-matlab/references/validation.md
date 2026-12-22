# Validation: test sets and cross-validation designs
<!-- table names: patworks.modelSelection -->

First decide the independent unit (specimen, batch, day): it never sits on
both sides of a split.

## Make a test set before anything is fitted

```matlab
data = patworks.datasets.load("glucose");   % 37 batches, stored in 5 sets
isTest = data.Samples.Set == 5;   % two whole batches; no other set has them
cal  = data.rows(~isTest);
test = data.rows(isTest);
```

Record how the test set was made. Unrelated rows: a random holdout with
`makeSplits(n, Method="holdout", TestFraction=0.25, Seed=1)`.

## Choose the folds

| Samples are | Design |
| --- | --- |
| unrelated | `makeSplits(n, NumFolds=5, Seed=1)` (shuffled K-fold) |
| sorted by response, exchangeable rows | `makeSplits(n, Method="venetian", NumFolds=5)` |
| replicates, specimens or batches | `makeSplits(n, Method="group", Groups=g, NumFolds=4)` |
| few independent rows | `makeSplits(n, Method="loo")` |
| future observations in time order | `makeSplits(n, Method="time", NumFolds=4)` |

`n` is the number of calibration samples, `g` one label per sample.

```matlab
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});
groups = cal.Samples.Batch;   % the batch, not Set: sets 1 and 2 share batches
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="group", ...
    Groups=groups, NumFolds=4);   % each fold holds out whole batches
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, Groups=groups);
model = fit(template, cal);
rmsep = patworks.metrics.rmse(test.Y, predict(model, test));
fprintf("RMSECV (whole batches out) %.2f, RMSEP (set 5) %.2f %s\n", cv.Score, rmsep, cal.ResponseUnits(1));
patworks.plot.splits(splits, cal, GroupBy="Batch");   % which samples each fold tests
```

`Groups=` in `crossValidate` errors if a fold splits a group.
`cv.FoldScores`: one RMSE per fold; `cv.OutOfFoldPredictions`: one per
sample. Future batches: `Method="group-time"` (rows in time order); in
nested CV also `Groups=` and `InnerDesign=struct('Method', "group-time")`.
Check both levels for time overlap; time folds never test the first rows.

## Honest error of a tuned model: nested CV

When CV also chose something (LVs, preprocessing), its best score is
optimistic. Nested CV repeats the choice inside each outer fold:

```matlab
beer = patworks.datasets.load("beer").role("calibration");
search = @(trainData, ~, innerSplits, ~) patworks.modelSelection.plsPathSearch( ...
    @(~) patworks.preprocessing.SNV(), struct('Name', "SNV"), 1:8, trainData, ...
    Splits=innerSplits, NJobs=1);
outer  = patworks.modelSelection.makeSplits(beer.NumSamples, NumFolds=5, Seed=1);
nested = patworks.modelSelection.nestedValidate(search, beer, Splits=outer, NumInnerFolds=4);
fprintf("Nested-CV RMSE %.3f %s\n", nested.Score, beer.ResponseUnits(1));
```

Report `nested.Score` as the error of the procedure; run the search once
on all calibration data for the model to use.

## Mistakes to avoid

- Making the test set after looking at errors, or using it to choose
  settings; if it was seen first, say so.
- Different folds for compared models: make `splits` once.
