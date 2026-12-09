# Reporting: hand over a calibration

Use this module to write a report someone else can check, and to save a
model so it can be reloaded and verified. The report function never refits:
every number comes from the predictions of the model you pass.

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

% 2. The model, with what is needed to check it after reloading.
verification.Spectra   = test.rows(1:5);                  % five raw spectra ...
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

The report contains: a summary card (n, RMSEC, RMSECV, RMSEP, bias, slope,
R²) with automatic checks, the spectra, the pipeline steps, predicted
against reference, residuals, the T²/Q outlier map, the regression vector,
and provenance (PATworks and MATLAB versions, the settings of every step).

## Options of `patworks.report.calibration`

| Option | Effect |
| --- | --- |
| `CrossValidation=cv` | adds RMSECV and the cross-validation plots |
| `Search=search` | adds the model-selection section (result of `plsPathSearch` or `screenPLS`) |
| `OutputFile="x.html"` | one self-contained HTML file |
| `OutputFolder="x"` | a new folder with HTML, JSON, figures as PNG and all numbers as CSV |
| `Format=["html" "json"]` | several formats next to `OutputFile` |
| `Overwrite=true` | replace an existing report (default: error) |
| `Title`, `Author`, `Notes` | header texts |

The third input is the test set; pass `[]` when there is none. Without
`CrossValidation` the report has no RMSECV and says so.

## What a hand-over needs

State in the script and in `Notes`: what is measured and in which units,
which samples were calibration and test and how they were split, the
preprocessing and number of latent variables, how those were chosen, and
RMSEC, RMSECV and RMSEP. Save the fitted pipeline (not only coefficients):
it contains the preprocessing.

## Mistakes to avoid

- A long `Notes` text written as `sprintf(["part one " "part two"], ...)`:
  brackets make a string array and `sprintf` fails. Join the parts with `+`.
- Passing a model to the report that is not the one you save.
- Handing over only the report: a report describes a model, it cannot
  predict. Save `model` as well.
- Leaving out the verification case; the recipient then cannot tell whether
  the reloaded model is the same.
- Using the test set to choose anything and still calling its error RMSEP.
