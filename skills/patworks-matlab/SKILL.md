---
name: patworks-matlab
description: Write MATLAB scripts with the PATworks toolbox (R2026b) for chemometrics and process analytical technology - import, plot and preprocess spectra, build and validate PLS calibrations, choose latent variables, find outliers, explore with PCA, write reports. Use when the user requests PATworks or the project uses patworks.*; respect another MATLAB library the user names.
---

# PATworks MATLAB

Rules, a script template, and a table that sends each task to one
module. Modules stand alone and their examples run as written. **Copy
names and options exactly; never invent one.**

## 1. Read the module for the task

Read the module for the main aim; add one per other workflow the
request spans. Do not open `scripts`.

| Main task | Read | Add only when |
| --- | --- | --- |
| Plot spectra; make or save any figure | [plotting](references/plotting.md) | |
| Read CSV, Excel, SPC, OPUS or JCAMP files | [import-files](references/import-files.md) | |
| Scatter correction, baseline, smoothing, derivatives; compare preprocessing | [preprocessing](references/preprocessing.md) | |
| PLS calibration; RMSEC, RMSECV, RMSEP | [calibration](references/calibration.md) | no ready test set, batches or replicates: [validation](references/validation.md) |
| Choose the number of latent variables; screen preprocessing | [model-selection](references/model-selection.md) | batches or replicates: [validation](references/validation.md) |
| Make a test set; folds by batch, replicate or time; nested CV | [validation](references/validation.md) | |
| Outliers, Hotelling T², Q residuals, Cook's distance | [diagnostics](references/diagnostics.md) | |
| PCA, scores, loadings, grouping of samples | [exploration](references/exploration.md) | |
| Look, cut ranges or try a recipe in a window (`patworks.app`) | [apps](references/apps.md) | |
| CV splits, variables, model, classifier or PCA in a window | [apps-modelling](references/apps-modelling.md) | |
| Workbench, WorkflowState; Diagnostics or Validation window | [apps-workflow](references/apps-workflow.md) | |
| Report; save, reload or hand over a model | [reporting](references/reporting.md) | |
| Bundled studies in detail; select samples or ranges; wrap a matrix | [data](references/data.md) | |
| Classification, transfer, monitoring, uncertainty, other models | [advanced](references/advanced.md) | |
| Review or tidy an existing script | [readable-scripts](references/readable-scripts.md) | |

## 2. Rules that always apply

1. Rows are samples, columns are variables; indices start at 1.
2. Keep what `fit` returns: `model = fit(template, cal)`. The template stays
   unfitted.
3. Split first. Fix the test set before anything is fitted and use it once,
   at the end. The independent unit (a specimen's scans, a batch) stays on
   one side of every split; split future batches by time for tuning and
   assessment.
4. Everything that learns from data (centring, scaling, MSC, variable
   selection, the model) goes inside one `patworks.Pipeline`; cross-validate
   the **unfitted** pipeline, never data preprocessed as a whole.
5. RMSEC is the fit to calibration samples, RMSECV comes from
   cross-validation, RMSEP from the test set; name each, with units.
6. Pass `Seed=` to every function that shuffles.
7. Unusual samples are reported, not silently deleted.

## 3. The script template

A header, settings at the top, one `%%` section per step, the split before
any fit, results and figures saved.

```matlab
%% Beer extract calibration from Vis-NIR spectra
% Purpose : PLS calibration of original extract, validated on a held-out test set.
% Data    : bundled "beer" study, 60 beers, 400-2250 nm; extract in % Plato.
% Split   : the study's own roles (40 calibration, 20 test), fixed before fitting.
% Outputs : predicted.png, results.mat
% Requires: MATLAB R2026b, PATworks

%% Settings
settings.NumComponents = 4;   % latent variables
settings.NumFolds      = 5;   % cross-validation folds
settings.Seed          = 1;   % seed for the folds

%% Load data and split (before anything is fitted)
data = patworks.datasets.load("beer");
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
fprintf("RMSEC %.3f | RMSECV %.3f | RMSEP %.3f %s\n", ...
    results.RMSEC, results.RMSECV, results.RMSEP, units);

%% Save figures and results
predictedPlot = patworks.plot.predicted(model, cal, test);
predictedPlot.save("predicted.png");
save("results.mat", "settings", "results", "model");
```

Bundled studies: `beer`, `tablets`, `corn`, `glucose`, `barley`, `straw`,
`iris`. Select with `data.role("test")`, `data.where("Instrument", 1)` (any
column of `data.Samples`), `data.rows(mask)` and `data.window(low, high)`
(axis units); calls chain.

Write a plain script: no `clear`, `clc`, `close all` or `try`/`catch`
around analysis, nothing the task does not need. Names say what a value
is (`rmsecv`), comments say why.

Text pitfall: `["a %d " "b %s"]` is two strings, and `sprintf` on it fails
("Invalid format"). Join with `+`: `sprintf("a %d " + "b %s", n, s)`.

## 4. Setup

- An installed toolbox is on the path; from a downloaded folder run
  `patworks.setup` there once per session. Never `addpath(genpath(...))`
  or `import patworks.*`; write full names.
- Target MATLAB R2026b; check optional toolboxes before use. `NJobs=1`
  is serial.
- For anything not shown, read the help (`help patworks.plot.predicted`);
  never guess.
