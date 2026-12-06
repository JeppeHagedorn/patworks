# Reports: hand over a calibration in one file

`patworks.report` turns a fitted model, its data and the results you already
have (cross-validation, a search, a bootstrap) into a report someone else can
read and check: one self-contained HTML file, or a folder with the HTML, a
JSON summary, every plotted number as CSV and every figure as PNG. The rule
that matters most: **the report never refits the model you pass**. Every
number comes from its predictions, so the report describes exactly the model
you will deploy.

## Which one do I use?

| You have | Call | You get |
| --- | --- | --- |
| A fitted regression model or pipeline (PLS, PCR, MLR, ...) | `report.calibration(model, cal, test)` | Summary card and flags, data, pipeline, preprocessing, model selection, performance, diagnostics, interpretation, uncertainty, provenance |
| A fitted classifier (PLSDA, SIMCA, SVMDA) | `report.classification(model, cal, test)` | Accuracy, confusion matrices, sensitivity/specificity/precision per class, class distances, scores, misclassified samples |
| Your own figures, tables and text | `r = report.Report(title)`, then `addSection`, `addText`, `addTable`, `addFigure`, `addMetrics`, `addKeyValue`, `save` | Any report in the same style and formats |
| A completed cross-validation, nested validation or search, with fold membership | `validation.writeValidationReport` ([Validation reports](VALIDATION_REPORTS.md)) | Fold-level CSV evidence: membership, per-fold scores, every held-out prediction |
| A fitted PLS model from plain matrices (older, PLS only) | `validation.writeModelReport` | Calibration/test metrics, predicted plots and inner relations; prefer `report.calibration` |
| Two models compared on the same samples | `validation.writePairedModelReport` ([Paired comparison](PAIRED_MODEL_COMPARISON.md)) | Paired differences with intervals |

## Worked example

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});
model = fit(template, cal);

splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);

[r, files] = patworks.report.calibration(model, cal, test, CrossValidation=cv, ...
    Author="QC lab", Notes="Extract calibration for the 2026 season.", ...
    OutputFile=fullfile(tempdir, "beer-calibration.html"));
web(files.HTMLFile)
```

The HTML opens with the summary card: 40 calibration and 20 test beers,
RMSEC, RMSECV and RMSEP in % Plato, and SEP, bias, slope, Syx and R² of the
test set. Below it, each check says whether it raised a flag and by which
rule. The other sections follow, each with a one-line hint on how to read it.

Instead of a finished cross-validation you can pass the splits and an
unfitted copy of the model; the report then runs `crossValidate` itself (with
`Seed=2300`) on fresh copies, never on the fitted model:

```matlab
r = patworks.report.calibration(model, cal, test, Splits=splits, Template=template);
```

Add a search or a bootstrap to get their sections:

```matlab
search = patworks.modelSelection.plsPathSearch(@(~) patworks.preprocessing.SNV(), ...
    struct('Name', "SNV"), 1:8, cal, Splits=splits);
boot = patworks.modelSelection.bootstrapPLS(template, cal, ...
    NumBootstraps=200, RandomState=1);
r = patworks.report.calibration(model, cal, test, CrossValidation=cv, ...
    Search=search, Bootstrap=boot, OutputFolder=fullfile(tempdir, "beer-report"));
```

A classifier works the same way; true classes come from `Samples.Class`
(or `ClassColumn=`):

```matlab
iris = patworks.datasets.load("iris");
cal = iris.rows(1:2:150);
test = iris.rows(2:2:150);
plsda = fit(patworks.classification.PLSDA(NumComponents=3), cal.X, cal.Samples.Class);
patworks.report.classification(plsda, cal, test, OutputFile=fullfile(tempdir, "iris.html"));
```

## How to read the calibration report

| Section | What it shows | Look for |
| --- | --- | --- |
| Summary | n, RMSEC, RMSECV, RMSEP, and SEP, bias, slope, Syx, R² of the test set (else of cross-validation); a list of checks | Any line marked **Flag** |
| Data | Spectra coloured by the reference value; n, response range and axis range per set | Spectra that stand apart; test values outside the calibration range |
| Pipeline | The steps of the fitted model, the pipeline diagram and its summary table | That the steps are the ones you meant to deploy |
| Preprocessing | Spectra raw and after the preprocessing steps (at most three figures) | What variation the model is left with |
| Model selection | `cvCurve` and `candidates` (path or grid search) or `screening` (`screenPLS`) | Whether the chosen number of LVs is on the flat part of the curve |
| Performance | Metrics table (RMSE, SEP, bias, R², slope, intercept, Syx, slope SE) per set; predicted vs reference for calibration + test and calibration + CV; residuals; Bland-Altman | Slope near 1, bias near 0, no structure in the residuals |
| Diagnostics | T²/Q outlier map of calibration and test (limits from calibration), the samples outside either limit, Cook's distance | Test samples beyond the limits: their predictions are extrapolations |
| Interpretation | Regression vector, VIP, loadings, scores | Whether the important regions are chemically plausible |
| Uncertainty | Bootstrap bands of VIP or coefficients | Regions whose band excludes zero (or stays above VIP 1) |
| Provenance | PATworks and MATLAB versions, data names and provenance, model class, every step's settings, recorded random seeds | What is needed to reproduce the report |

The checks use these rules and no others:

- **Slope**: the slope of predicted on reference differs from 1 by more than
  2 standard errors, SE = Syx / sqrt(sum((y − ȳ)²)).
- **Bias**: the mean residual differs from 0 by more than 2 standard errors,
  SE = SEP / sqrt(n).
- **T² and Q**: more test samples outside the 95 % Hotelling T² or Q limit
  set on the calibration data (`patworks.plot.outlierMap`; the T² limit in
  its form for new samples) than chance explains. About p = 1 − 0.95² =
  9.75 % of samples from the calibration population fall outside either
  limit, so k of n test samples outside raises the flag only when
  P(X ≥ k | n, p) < 0.01 (binomial); the samples are listed under
  Diagnostics either way. The calibration count (against the exact T²
  limit for calibration samples) is reported but not flagged.
- **Range**: test reference values outside the calibration range.

Slope and bias are checked on the test set when it has at least 3 reference
values, or on the cross-validated predictions otherwise; calibration
predictions are fitted to the reference and are not checked. A skipped check
says why. Test responses are matched to the calibration responses by name;
a test set without the reported response gets no RMSEP, and the summary says
so. The model must predict the reported response: a model with fewer
response columns stops the report with `patworks:plot:ResponseMismatch`.
Plots that do not apply to the model (VIP of an MLR, T² of a model without
scores; the list is in `report.internal.notApplicable`) are replaced by a
note saying why; any other plot error stops the report.

The residual plot draws limits at the bias ± 2 SD and the Bland-Altman plot
at the bias ± 1.96 SD of the same differences.

The classification report flags misclassified test (or CV) samples, classes
missing from the test set, and classes that are never assigned correctly.
Samples without a true class are left out of accuracy, the confusion
matrices and the checks, which say how many.
Sensitivity is TP/(TP+FN), specificity TN/(TN+FP), precision TP/(TP+FP).

## Output formats

| Target | Files |
| --- | --- |
| `"report.html"` | One self-contained file: PNG images embedded as base64, CSS inline, a table of contents, and the CSV evidence as embedded download links. Safe to e-mail. |
| `"out/report"` (no extension) | `index.html` (figures linked), `report.json`, `figures/figure-NN.png`, `evidence/table-NN.csv` and `evidence/figure-NN-data.csv` (the `Data` table of each plot). The folder must be new or empty; it is published atomically, like the validation writers. |
| `"report.json"` | Title, author, creation time, every section's text, metrics and key values, the captions of its tables and figures, and the provenance. `jsondecode` reads it back. |
| `"report.md"` | Markdown with the PNGs next to it (`report-figure-NN.png`). |
| `"report.pdf"` | With MATLAB Report Generator installed and licensed: the full report. Without it: the figures and tables only (via `exportgraphics`), with a first page saying so. `PDFMode="full"` or `"figures"` forces one. |

`Format=["html" "json" "md" "pdf"]` writes several formats next to a file
target. Existing files are never replaced (`patworks:report:Exists`) unless
you pass `Overwrite=true`. With `Overwrite=true` a folder is replaced as a
whole (the new report is staged next to it and swapped in, so no figure or
evidence file of an older report remains), and files are written to a
temporary name and then moved. The report closes every figure it opened
(`KeepFigures=true` keeps them).

## Build your own report

`patworks.report.Report` is the builder behind both functions. It is a handle
object: each `add` call appends to the report in place.

```matlab
r = patworks.report.Report("Extract model, season 2026", Author="QC lab");
r.addSection("Prediction of the test beers");
r.addText("Predictions of **original extract** on 20 test beers.");
h = patworks.plot.predicted(model, cal, test, Visible="off");
r.addFigure(h, Caption="Predicted against reference", Width=60, Close=true);
r.addMetrics(h.Info.Metrics, Caption="Errors per set");
r.addSection("Decision", 2);
r.addKeyValue(["Approved by", "Valid until"], ["J. Doe", "2027-06-30"]);
files = r.save(fullfile(tempdir, "extract-model.html"));
```

| Method | Adds |
| --- | --- |
| `addSection(title, level)` | A section (level 1) or subsection (level 2); listed in the table of contents |
| `addText(text, Style=)` | Paragraphs (blank line between), `**bold**`, `` `code` ``, and `- ` bullet lists; `Style="note"` for a muted hint |
| `addTable(T, Caption=, MaxRows=)` | A table; HTML and PDF show `MaxRows` rows (default 50), the CSV has all |
| `addFigure(h, Caption=, Width=, Close=)` | A `patworks.plot.Plot` (its `Data` becomes CSV evidence) or a figure handle, as PNG; `Width` in percent of the page |
| `addMetrics(M, Caption=, Labels=)` | A card of tiles from a struct (one per field) or a compact table (one row per set) |
| `addKeyValue(names, values, Caption=)` | A two-column list |
| `save(target, Format=, Resolution=, Overwrite=, PDFMode=)` | Writes the report (table above) |

Figures are captured as PNG when added (at the `Resolution` given to the
constructor, default 150 dpi), so you can close them straight away with
`Close=true`. `save` writes that PNG and never exports the figure again, so
changing or reusing a figure after `addFigure` does not change the report.
To extend a generated report, add sections to the object that `calibration`
returns and save it again.

## See also

- [Validation reports](VALIDATION_REPORTS.md): fold-level evidence of a
  cross-validation, nested validation or search.
- [Plotting](PLOTTING.md): every figure in the reports is a `patworks.plot`
  function you can call on its own.
- [Diagnostics](DIAGNOSTICS.md), [Uncertainty](UNCERTAINTY.md),
  [Model selection](MODEL_SELECTION.md).
