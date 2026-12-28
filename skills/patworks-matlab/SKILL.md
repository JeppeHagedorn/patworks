---
name: patworks-matlab
description: Write MATLAB R2026b analysis scripts with PATworks - import, plot and preprocess spectra, fit and validate PLS or PCA models, find outliers, handle missing values, use the apps, write reports, export models to Python or Java, plan experiments (DoE). Use when the user asks for PATworks or the project uses patworks.*; respect another library the user names. Not for changing PATworks itself.
---

# PATworks MATLAB

## Pick the module

Read the module for the main aim; add one only for another workflow the
request spans. **Copy names and options exactly; never invent one.**
Never open `scripts` (tooling, not help).

| I need to… | Read |
| --- | --- |
| Plot or colour raw spectra; save figures | [plotting](references/plotting.md) |
| Import CSV columns, Excel, SPC, OPUS, JCAMP files; join lab results | [import-files](references/import-files.md) |
| Select samples, instruments, ranges, targets; wrap a matrix | [data](references/data.md) |
| SNV, MSC, baseline, derivatives; compare preprocessing | [preprocessing](references/preprocessing.md) |
| PLS calibration; RMSEC, RMSECV, RMSEP, RPD | [calibration](references/calibration.md) |
| Choose the number of components (LVs); screen preprocessing | [model-selection](references/model-selection.md) |
| Test set; cross-validation by batch, run or time; nested CV | [validation](references/validation.md) |
| NaN, missing bands or reference values | [missing-data](references/missing-data.md) |
| Outliers, Hotelling T2, Q residuals, limits | [diagnostics](references/diagnostics.md) |
| PCA scores, loadings, explained variance | [exploration](references/exploration.md) |
| PLS-DA classifier, instrument transfer, monitoring | [advanced](references/advanced.md) |
| HTML report; save or hand over a model for MATLAB | [reporting](references/reporting.md) |
| Export a model as Python or Java code to predict without MATLAB | [exporting](references/exporting.md) |
| Plan an experiment (DoE); response surface, best factor settings; which run next, when to stop | [experiments](references/experiments.md) |
| Data or preprocessing windows, headless | [apps](references/apps.md) |
| Model, split, variable, classifier, PCA or Compare windows | [apps-modelling](references/apps-modelling.md) |
| Workbench; Diagnostics, Validation or Predict window; new data | [apps-workflow](references/apps-workflow.md) |
| Review or tidy a script | [readable-scripts](references/readable-scripts.md) |

Companion skills, if installed: `patworks-grouped-validation` (nested CV
with batches or time), `patworks-normalization-qc` (flat spectra) and
`patworks-paired-comparison` (two models, matched predictions).

## Every script has this shape

From a downloaded folder run `patworks.setup` once (installed: skip).
Rows are samples; indices start at 1.

```matlab
%% Beer extract: SNV + PLS, the study's test set held out
% Data: bundled beer study. Output: printed RMSEP.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

%% Unfitted recipe, fitted on calibration only
recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});
model = fit(recipe,cal);

%% Test set, used once
rmsep = patworks.metrics.rmse(test.Y,predict(model,test));
fprintf("RMSEP %.3f %s\n",rmsep,cal.ResponseUnits(1));
```

- Keep what `fit` returns; the template stays unfitted.
- Split first; a specimen or batch stays on one side; split future batches
  by time. Cross-validate the unfitted `Pipeline`. Seed shuffles.
- Use the test set once. Name RMSEC, RMSECV, RMSEP with units. Report,
  never silently delete, unusual samples.
- No `clear`, `close all`, `addpath(genpath(...))` or `import patworks.*`.
  Check names with `help patworks.regression.PLS`; `patworks.doctor`
  shows which PATworks copy MATLAB uses. Join format strings with `+`.
