---
name: patworks-matlab
description: Write MATLAB scripts with the PATworks toolbox (R2026b) for chemometrics and process analytical technology - import and plot spectra, preprocess, build and validate PLS calibrations, choose the number of latent variables, find outliers, explore with PCA, write hand-over reports. Use whenever a task names PATworks, patworks.*, spectra, NIR or Raman calibration, PLS, PCA, RMSECV or RMSEP in MATLAB.
---

# PATworks MATLAB

This file routes a task to small module files. Each module stands alone and
its examples run as written (the toolbox's tests run them). **Copy names and
options from these files exactly; never invent a function or an option.**

## 1. Read only the modules the task needs

Find every row that matches the task, read those modules once each, then
write the script. Do not read modules the task does not need.

| The task involves | Read |
| --- | --- |
| Bundled data; selecting samples or a spectral range; wrapping a matrix | [data](references/data.md) |
| Reading CSV, Excel, SPC, OPUS or JCAMP files; joining lab results | [import-files](references/import-files.md) |
| Plotting spectra or any other figure; saving figures | [plotting](references/plotting.md) |
| Scatter correction, baseline, smoothing, derivatives, comparing preprocessing | [preprocessing](references/preprocessing.md) |
| A PLS calibration with RMSEC, RMSECV and RMSEP | [calibration](references/calibration.md) |
| Making a test set; folds by batch, replicate or time; nested CV | [validation](references/validation.md) |
| Choosing the number of latent variables; screening preprocessing; tuning | [model-selection](references/model-selection.md) |
| Outliers, unusual samples, Hotelling T², Q residuals | [diagnostics](references/diagnostics.md) |
| PCA, scores, loadings, grouping of samples | [exploration](references/exploration.md) |
| A report; saving, reloading or handing over a model | [reporting](references/reporting.md) |
| Classification, calibration transfer, monitoring, uncertainty, other models | [advanced](references/advanced.md) |
| **Always, last** | [readable-scripts](references/readable-scripts.md): the script template |

## 2. Rules that always apply

1. Rows are samples, columns are variables; indices start at 1.
2. Keep what `fit` returns: `model = fit(template, cal)`. The template stays
   unfitted.
3. Split first. Fix the test set before anything is fitted and use it once,
   at the end. Replicate scans of a specimen and samples of a batch stay on
   the same side of every split.
4. Everything that learns from data (centring, scaling, MSC, variable
   selection, the model) goes inside one `patworks.Pipeline`, and the
   **unfitted** pipeline is what gets cross-validated. Never preprocess all
   samples first and cross-validate afterwards.
5. RMSEC is the fit to calibration samples, RMSECV comes from
   cross-validation, RMSEP from the test set. Name each correctly and give
   the response units.
6. Pass `Seed=` to every function that shuffles.
7. Unusual samples are reported, not silently deleted.

## 3. The shape of every script

```matlab
% Calibration of original extract (% Plato) in beer from Vis-NIR spectra.
data = patworks.datasets.load("beer");        % 60 beers, 400-2250 nm
cal  = data.role("calibration");              % 40 beers that build the model
test = data.role("test");                     % 20 beers, used once at the end

template = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});

splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1);
cv     = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
model  = fit(template, cal);

rmsec  = patworks.metrics.rmse(cal.Y, predict(model, cal));
rmsecv = cv.Score;
rmsep  = patworks.metrics.rmse(test.Y, predict(model, test));
fprintf("RMSEC %.3f, RMSECV %.3f, RMSEP %.3f %s\n", rmsec, rmsecv, rmsep, cal.ResponseUnits(1));

figureHandle = patworks.plot.predicted(model, cal, test);
figureHandle.save("predicted.png");
```

## 4. Setup

- An installed toolbox is already on the MATLAB path. From a downloaded
  folder, change to it and run `patworks.setup` once per session. Never use
  `addpath(genpath(...))` or `import patworks.*`; write full names such as
  `patworks.preprocessing.SNV`.
- Only MATLAB R2026b is required. With Parallel Computing Toolbox,
  cross-validation runs in parallel on its own; `NJobs=1` forces serial.
- For anything these files do not show, read the help in MATLAB
  (`help patworks.plot.predicted`) instead of guessing.
