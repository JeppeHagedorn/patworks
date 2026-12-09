# Validation: test sets and cross-validation designs
<!-- table names: patworks.modelSelection -->

Use this module when the data have no ready-made test set, when samples are
related (replicates, batches, time order), or when an honest error of a
tuned model is needed. The basic fixed-model workflow is in
[calibration](calibration.md). All functions here are in
`patworks.modelSelection`.

First decide what counts as an independent unit: a specimen, a batch, a
day. That unit must never sit on both sides of a split.

## Make a test set before anything is fitted

```matlab
data = patworks.datasets.load("glucose");          % 786 spectra from 5 bioreactor runs
batch = data.Samples.Batch;

% Whole batches held out (the right choice here: spectra within a run are related).
isTest = batch == 5;
cal  = data.rows(~isTest);
test = data.rows(isTest);

% Alternative for unrelated samples: a seeded random 25 % test set.
holdout = patworks.modelSelection.makeSplits(data.NumSamples, Method="holdout", ...
    TestFraction=0.25, Seed=1);
randomCal  = data.rows(holdout(1).TrainIndices);
randomTest = data.rows(holdout(1).TestIndices);
```

Pass `Groups=batch` to the holdout to keep groups whole. Record how the test
set was made; a random split of related samples gives an RMSEP that is too
low.

## Choose the folds

| Samples are | Design |
| --- | --- |
| unrelated | `makeSplits(n, NumFolds=5, Seed=1)` (shuffled K-fold) |
| sorted (by time or by reference value) | `makeSplits(n, Method="venetian", NumFolds=5)` |
| replicates, specimens or batches | `makeSplits(n, Method="group", Groups=g, NumFolds=4)` |
| very few (under about 20) | `makeSplits(n, Method="loo")` |
| a time series, model must predict the future | `makeSplits(n, Method="time", NumFolds=4)` |

`n` is the number of calibration samples and `g` has one label per sample.

```matlab
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});

groups = cal.Samples.Batch;
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="group", ...
    Groups=groups, NumFolds=4);                    % each fold holds out one whole batch
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, Groups=groups);

model  = fit(template, cal);
rmsecv = cv.Score;
rmsep  = patworks.metrics.rmse(test.Y, predict(model, test));
fprintf("RMSECV (leave-batch-out) %.2f, RMSEP (batch 5) %.2f %s\n", rmsecv, rmsep, cal.ResponseUnits(1));

patworks.plot.splits(splits, cal, GroupBy="Batch");   % which samples each fold tests
```

`Groups=` in `crossValidate` is a safety check: it raises an error if any
fold splits a group. `cv.FoldScores` has one RMSE per fold;
`cv.OutOfFoldPredictions` has one prediction per calibration sample.

## Honest error of a tuned model: nested CV

When cross-validation also chose something (latent variables,
preprocessing), its best score is optimistic. Without a test set, nested CV
repeats the whole choice inside each outer training set:

```matlab
beer = patworks.datasets.load("beer").role("calibration");
search = @(trainData, ~, innerSplits, ~) patworks.modelSelection.plsPathSearch( ...
    @(~) patworks.preprocessing.SNV(), struct('Name', "SNV"), 1:8, trainData, ...
    Splits=innerSplits, NJobs=1);
outer  = patworks.modelSelection.makeSplits(beer.NumSamples, NumFolds=5, Seed=1);
nested = patworks.modelSelection.nestedValidate(search, beer, Splits=outer, NumInnerFolds=4);
fprintf("Nested-CV RMSE of the whole procedure: %.3f %s\n", nested.Score, beer.ResponseUnits(1));
```

Report `nested.Score` as the error of the procedure; for the model to use,
run the search once on all calibration data.

## Mistakes to avoid

- Random folds when samples are replicates or come in batches: the model is
  tested on material it has seen, and RMSECV is too low.
- Making the test set after looking at model errors, or re-using it to
  choose settings.
- Calling a cross-validation score "RMSEP". RMSEP needs samples that took
  no part in fitting or choosing.
- Different folds for models that are being compared. Make `splits` once
  and pass it to every call.
