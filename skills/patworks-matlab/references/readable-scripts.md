# Readable, reproducible scripts

Use this checklist to review a script. The example below follows every
rule: a reader can repeat it with the same data, settings and splits.

## The rules

1. **Header** (comments): purpose, data (what, how many samples, units),
   split, outputs, requirements.
2. **Settings at the top.** Every number a reader might change
   (components, folds, seeds, ranges, file names) appears once, in
   `settings`, with its meaning or unit.
3. **One `%%` section per step**, titled by what it does.
4. **Split before fitting.** Every `fit` sees calibration samples only;
   the test set next appears in the evaluation, once.
5. **Explicit seeds.** `Seed=settings.Seed` to every function that
   shuffles; draw your own random numbers from
   `RandStream("twister", Seed=settings.Seed)`.
6. **Names say what a value is** (`rmsecv`, `calSpectra`; not `r`, `X2`).
   Name errors RMSEC, RMSECV or RMSEP for how they were computed; print
   units.
7. **Save what is needed to rerun**: `settings`, `results` and the fitted
   `model` in one MAT file; figures as files.
8. **Plain code.** No `clear`, `clc` or `close all`; no `try`/`catch`
   around analysis; no line the purpose does not need.
9. **Comments say why, not what**: `% above 1330 nm water absorbs nearly
   all light`, not `% fit the model`.

## A script that follows the rules

```matlab
%% Beer extract: SNV + PLS calibration
% Purpose: predict extract from NIR spectra. Data: bundled beer study,
% 40 calibration and 20 test beers. Split: the study's test set, used
% once; 5-fold CV inside calibration. Outputs: results.mat.
% Requires: PATworks only.

%% Settings
settings.NumComponents = 4;   % PLS latent variables
settings.NumFolds = 5;        % cross-validation folds
settings.Seed = 1;            % fold assignment

%% Load and split
data = patworks.datasets.load("beer");
cal = data.role("calibration");
test = data.role("test");

%% Cross-validate and fit SNV + PLS
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=settings.NumComponents)});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, ...
    NumFolds=settings.NumFolds, Seed=settings.Seed);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
results.RMSECV = cv.Score;
model = fit(template, cal);

%% Evaluate on the test set, once
results.RMSEP = patworks.metrics.rmse(test.Y, predict(model, test));
fprintf("RMSECV %.3f, RMSEP %.3f %s\n", results.RMSECV, results.RMSEP, ...
    cal.ResponseUnits(1));

%% Save what is needed to rerun
save("results.mat", "settings", "results", "model");
```
