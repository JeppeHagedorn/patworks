# Calibration: a PLS model with honest errors

Predict a property (concentration, moisture, API content) from spectra with
a `patworks.Pipeline` of preprocessing steps and `patworks.regression.PLS`,
fitted on calibration samples only.

## The complete workflow

```matlab
data = patworks.datasets.load("beer");
cal  = data.role("calibration");   % 40 beers
test = data.role("test");   % 20 beers, used once at the end
units = cal.ResponseUnits(1);   % "% Plato"

% 1. An UNFITTED template: preprocessing, then PLS.
numComponents = 4;
template = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=numComponents)});

% 2. Cross-validate the template on the calibration set (RMSECV).
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
rmsecv = cv.Score;

% 3. Fit the final model on all calibration samples (RMSEC).
model = fit(template, cal);
rmsec = patworks.metrics.rmse(cal.Y, predict(model, cal));

% 4. Test once (RMSEP).
predictedTest = predict(model, test);
rmsep = patworks.metrics.rmse(test.Y, predictedTest);
bias  = mean(predictedTest - test.Y);

fprintf("%d LVs: RMSEC %.3f, RMSECV %.3f, RMSEP %.3f, bias %.3f %s\n", ...
    numComponents, rmsec, rmsecv, rmsep, bias, units);

% 5. Figures: calibration with CV predictions; calibration with test.
cvPlot = patworks.plot.predicted(model, cal, cal, ...
    Predictions={[], cv.OutOfFoldPredictions}, Names=["calibration" "cross-validation"]);
testPlot = patworks.plot.predicted(model, cal, test);
testPlot.save("predicted-vs-reference.png");
```

`fit(template, cal)` takes reference values from `cal.Y`; `predict` returns
one row per sample. `cv.OutOfFoldPredictions` holds each calibration
sample's prediction by a model that did not see it.

## What the three errors mean

| Error | Computed from | Says |
| --- | --- | --- |
| RMSEC | final model on its calibration samples | the fit; always optimistic |
| RMSECV | out-of-fold predictions of calibration samples | expected error for samples like the calibration set |
| RMSEP | final model on the test set | expected error for future samples like the test set; report this |

RMSECV much above RMSEC: too many latent variables. RMSEP much above
RMSECV: test samples differ from calibration; check them with
[diagnostics](diagnostics.md).

## A full table of statistics

```matlab
statistics = patworks.metrics.regressionStatistics( ...
    [cal.Y; cal.Y; test.Y], ...
    [predict(model, cal); cv.OutOfFoldPredictions; predictedTest], ...
    Cohorts=[repmat("Calibration", cal.NumSamples, 1); ...
             repmat("Cross-validation", cal.NumSamples, 1); ...
             repmat("Test", test.NumSamples, 1)]);
disp(statistics.Summary(:, ["Cohort" "N" "RMSE" "SEP" "Bias" "Slope" "R2"]))
```

Bias is prediction minus reference. Single numbers:
`patworks.metrics.rmse(y, yhat)`, `patworks.metrics.r2(y, yhat)`,
`patworks.metrics.sep(y, yhat)`; `patworks.metrics.rpd(y, yhat)` (SD/RMSE;
`Denominator="sep"`: SD/SEP; say which).

## Inspect the fitted model

```matlab
summary(model)   % one line per step: settings, variables in and out
pls = model.Steps{end};   % the fitted PLS step
size(pls.XScores)   % calibration samples by latent variables
explainedY = 100 * sum(pls.ExplainedYVarianceRatio);
patworks.plot.coefficients(model, cal);   % regression vector along the axis
```

## Settings worth knowing

- `NumComponents` (latent variables): for a real model, choose it by
  cross-validation ([model-selection](model-selection.md)).
- `patworks.regression.PLS` mean-centres itself and does not scale
  (`Scale=false`). Compare scaling inside CV when the units or spreads differ.
- PLS supports multiple responses. For one target, select its column
  explicitly ([data](data.md)). For NaN see [missing-data](missing-data.md).

## Mistakes to avoid

- Cross-validating a **fitted** model, or preprocessing `cal` before
  `crossValidate`: pass the unfitted `template` and the raw `cal`.
- `fit` on anything that contains test samples.
- Calling RMSEC or RMSECV "prediction error"; choosing settings by RMSEP
  (the test set is used once).
- Replicate scans or batches split across folds: use grouped folds
  ([validation](validation.md)).
