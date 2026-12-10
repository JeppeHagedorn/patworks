# Reporting: hand over a calibration

Write a report someone else can check, and save a model that can be
reloaded and verified. The report never refits: every number comes from the
predictions of the model you pass.

## Report and saved model in one script

```matlab
data = patworks.datasets.load("beer");
cal  = data.role("calibration");
test = data.role("test");

template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});
splitSeed = 1;
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=splitSeed);
cv     = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
model  = fit(template, cal);

outputFolder = "handover";
if ~isfolder(outputFolder), mkdir(outputFolder); end

% 1. The report: one self-contained HTML file.
notes = "Fixed recipe: SNV + PLS, 4 LVs, not tuned on the test set. " + ...
    "5-fold CV on " + cal.NumSamples + " calibration beers, seed " + splitSeed + ".";   % join text with +
[report, files] = patworks.report.calibration(model, cal, test, CrossValidation=cv, ...
    Author="Your name", Notes=notes, ...
    OutputFile=fullfile(outputFolder, "calibration-report.html"), Overwrite=true);
fprintf("Report: %s\n", files.HTMLFile);

% 2. The model, with what checks it after reloading.
verification.Spectra   = test.rows(1:5);   % five raw spectra ...
verification.Predicted = predict(model, verification.Spectra);   % ... and their predictions
provenance = struct("Created", string(datetime("now")), "MATLAB", string(version), ...
    "PATworks", patworks.version, ...
    "Data", data.Name, "SplitSeed", splitSeed, "Recipe", "SNV + PLS (4 LVs)");
save(fullfile(outputFolder, "model.mat"), "model", "verification", "provenance");

% 3. The check a recipient runs in a fresh session.
saved = load(fullfile(outputFolder, "model.mat"));
difference = max(abs(predict(saved.model, saved.verification.Spectra) - saved.verification.Predicted));
assert(difference < 1e-10, "The reloaded model does not reproduce its stored predictions.");
```

The report holds a summary card (n, RMSEC, RMSECV, RMSEP, bias, slope, R²)
with automatic checks, the spectra, the pipeline steps, predicted against
reference, residuals, the T²/Q outlier map, the regression vector and
provenance (PATworks and MATLAB versions, every step's settings).

## Options of `patworks.report.calibration`

| Option | Effect |
| --- | --- |
| `CrossValidation=cv` | adds RMSECV and the cross-validation plots |
| `Search=search` | adds model selection (from `plsPathSearch` or `screenPLS`) |
| `OutputFile="x.html"` | one self-contained HTML file |
| `OutputFolder="x"` | a new folder: HTML, JSON, PNG figures, all numbers as CSV |
| `Format=["html" "json"]` | several formats next to `OutputFile` |
| `Overwrite=true` | replace an existing report (default: error) |
| `Title`, `Author`, `Notes` | header texts |

The third input is the test set (`[]` if none). Without `CrossValidation`
the report says it has no RMSECV.

## What a hand-over needs

State in the script and in `Notes`: what is measured, in which units; which
samples were calibration and test and how they were split; the
preprocessing and number of LVs and how they were chosen; RMSEC, RMSECV and
RMSEP. Save the fitted pipeline (it contains the preprocessing), not only
coefficients.

## Mistakes to avoid

- `Notes` built as `sprintf(["part one " "part two"], ...)`: brackets make a
  string array and `sprintf` fails. Join the parts with `+`.
- Reporting a model other than the one you save.
- Handing over only the report: it cannot predict. Save `model` as well.
- No verification case: the recipient cannot tell whether the reloaded
  model is the same.
