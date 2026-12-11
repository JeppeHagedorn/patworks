# Validation: test sets and cross-validation designs
<!-- table names: patworks.modelSelection -->

For data without a test set, related samples (replicates, batches, time),
or the honest error of a tuned model. First decide the independent unit
(specimen, batch, day): it never sits on both sides of a split.

## Make a test set before anything is fitted

```matlab
data = patworks.datasets.load("glucose");   % 786 spectra, 5 bioreactor runs
isTest = data.Samples.Batch == 5;   % a whole run held out
cal  = data.rows(~isTest);
test = data.rows(isTest);
% Unrelated samples: a seeded random 25 % (Groups= keeps groups whole).
holdout = patworks.modelSelection.makeSplits(data.NumSamples, Method="holdout", ...
    TestFraction=0.25, Seed=1);
randomTest = data.rows(holdout(1).TestIndices);
```

Record how the test set was made; a random split of related samples gives
too low an RMSEP.

## Choose the folds

| Samples are | Design |
| --- | --- |
| unrelated | `makeSplits(n, NumFolds=5, Seed=1)` (shuffled K-fold) |
| sorted (by time or reference value) | `makeSplits(n, Method="venetian", NumFolds=5)` |
| replicates, specimens or batches | `makeSplits(n, Method="group", Groups=g, NumFolds=4)` |
| very few (under about 20) | `makeSplits(n, Method="loo")` |
| a time series; the model predicts the future | `makeSplits(n, Method="time", NumFolds=4)` |

`n` is the number of calibration samples, `g` one label per sample.

```matlab
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});
groups = cal.Samples.Batch;
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="group", ...
    Groups=groups, NumFolds=4);   % each fold holds out one whole batch
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, Groups=groups);
model = fit(template, cal);
rmsep = patworks.metrics.rmse(test.Y, predict(model, test));
fprintf("RMSECV (leave-batch-out) %.2f, RMSEP (batch 5) %.2f %s\n", cv.Score, rmsep, cal.ResponseUnits(1));
patworks.plot.splits(splits, cal, GroupBy="Batch");   % which samples each fold tests
```

`Groups=` in `crossValidate` raises an error if a fold splits a group.
`cv.FoldScores`: one RMSE per fold; `cv.OutOfFoldPredictions`: one per
sample.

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
on all calibration data for the model to use. Statistics per cohort in a
window: [apps-workflow](apps-workflow.md).

## Mistakes to avoid

- Random folds for replicates or batches: RMSECV is too low.
- Making the test set after looking at errors, or using it to choose
  settings; if it was seen first, say so.
- Calling a CV score "RMSEP": RMSEP needs samples untouched by fitting
  and choosing.
- Different folds for compared models: make `splits` once.
