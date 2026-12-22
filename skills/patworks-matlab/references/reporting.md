# Reporting: hand over a calibration

Write a report someone else can check and save a model that can be reloaded
and verified. The report never refits.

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

The report holds a summary card (n, RMSEC, RMSECV, RMSEP, RPD as SD/RMSE, bias, slope, R²)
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
| `Overwrite=true` | replace an existing report (default: error) |
| `Title`, `Author`, `Notes` | header texts |

The third input is the test set (`[]` if none). Without `CrossValidation`
the report says it has no RMSECV.

## Export to Python or Java

```matlab
info = patworks.io.exportModel(model, tempname + ".py", CalibrationX=cal.X);
disp(info.Operation)   % predict; CalibrationX adds assess (T2, Q, leverage flags)
```

`.java` writes Java; `patworks.io.exportBundle(model, folder, probes)` adds
check rows and verifiers. The file holds every fitted parameter: share it
only where the calibration data may go. No TSR: for NaN, lead with a
`FittedImputer`.

## What a hand-over needs

State in `Notes`: the property and units, the calibration and test samples
and their split, the recipe and LVs and how they were chosen. Save the
fitted pipeline (it holds the preprocessing), not only coefficients.

## Mistakes to avoid

- Handing over only the report: it cannot predict. Save `model` as well.
- No verification case: the recipient cannot tell whether the reloaded
  model is the same.
