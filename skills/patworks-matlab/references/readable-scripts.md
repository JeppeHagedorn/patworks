# Readable, reproducible scripts

Every PATworks script follows this template. It is written for the person
who opens the script in a year: they must see what was done, on which data,
with which settings, and be able to run it again and get the same numbers.

## The template

```matlab
%% Beer extract calibration from Vis-NIR spectra
% Purpose : PLS calibration of original extract, validated on a held-out test set.
% Data    : bundled "beer" study, 60 beers, 400-2250 nm; extract in % Plato.
% Split   : the study's own roles (40 calibration, 20 test), fixed before fitting.
% Outputs : results/predicted.png, results/results.mat
% Requires: MATLAB R2026b, PATworks

%% Settings
settings.Study         = "beer";
settings.NumComponents = 4;          % latent variables
settings.NumFolds      = 5;          % cross-validation folds
settings.Seed          = 1;          % seed for the folds
settings.OutputFolder  = "results";

%% Load data and split (before anything is fitted)
data = patworks.datasets.load(settings.Study);
cal  = data.role("calibration");
test = data.role("test");
units = cal.ResponseUnits(1);

%% Define the model (unfitted)
template = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=settings.NumComponents)});

%% Cross-validate on the calibration set, then fit the final model
splits = patworks.modelSelection.makeSplits(cal.NumSamples, ...
    NumFolds=settings.NumFolds, Seed=settings.Seed);
cv    = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
model = fit(template, cal);

%% Evaluate (test set used once)
results.RMSEC  = patworks.metrics.rmse(cal.Y, predict(model, cal));
results.RMSECV = cv.Score;
results.RMSEP  = patworks.metrics.rmse(test.Y, predict(model, test));
results.Units  = units;
fprintf("RMSEC %.3f | RMSECV %.3f | RMSEP %.3f %s\n", ...
    results.RMSEC, results.RMSECV, results.RMSEP, units);

%% Save figures and results
if ~isfolder(settings.OutputFolder), mkdir(settings.OutputFolder); end
predictedPlot = patworks.plot.predicted(model, cal, test);
predictedPlot.save(fullfile(settings.OutputFolder, "predicted.png"));
save(fullfile(settings.OutputFolder, "results.mat"), "settings", "results", "model");
```

## The rules behind it

1. **Header.** Purpose, data (what, how many, units), how the split was
   made, outputs, requirements. Comment lines, no code.
2. **Settings at the top.** Every number a reader might change (components,
   folds, seeds, ranges, file names) appears once, in `settings`, with a
   comment giving its meaning or unit. No unexplained numbers further down.
3. **One section per step**, each starting with `%%` and a title that says
   what the step does: load and split, define the model, cross-validate and
   fit, evaluate, save.
4. **Split before fitting.** The test set is defined in the loading section
   and next appears in the evaluation section, once.
5. **Explicit seeds.** Pass `Seed=settings.Seed` to every function that
   shuffles (`makeSplits`, searches). If the script itself draws random
   numbers, create a stream: `stream = RandStream("twister", Seed=settings.Seed)`.
6. **Names say what a value is.** `rmsecv`, `calSpectra`, `numComponents`;
   not `r`, `X2`, `tmp`. Errors are named RMSEC, RMSECV or RMSEP for how
   they were computed, and printed with units.
7. **Save what is needed to rerun.** `settings`, `results` and the fitted
   `model` in one MAT file; figures as files, not only on screen.
8. **Plain code.** A script, not a function, unless asked. No `clear`,
   `clc` or `close all` at the top (they destroy the caller's work). No
   `try`/`catch` around analysis steps: an error should stop the script.
   No code that is not needed for the stated purpose.
9. **Comments say why, not what.** `% above 1330 nm water absorbs nearly
   all light` is useful; `% fit the model` is not.

## Before handing the script over

- Does every `fit` see calibration samples only?
- Is everything that learns from data inside the cross-validated pipeline?
- Would the script give the same numbers if run twice?
- Could a colleague find and change the number of components in ten seconds?
