# Exporting validation evidence as reports

The report writers turn results you have already computed into files someone
else can check: HTML for reading, CSV and JSON with every number, and plots.
They never refit a model or call a scoring function, so the report shows
exactly the predictions you validated. The rule that matters most: report the
predictions that were made on held-out rows (cross-validation, nested
validation or an external test set), with the sample and group identities
that make each number traceable.

To report a fitted model as a whole (data, errors, diagnostics, interpretation) in
one self-contained HTML file, use `patworks.report.calibration` or
`patworks.report.classification` ([Reports](REPORTS.md)). The writers here
export the fold-level evidence behind a validation run.

## Which one do I use?

| Evidence | Call |
| --- | --- |
| A completed cross-validation, nested validation or search | `validation.writeValidationReport(cv, OutputFolder=...)` |
| A fitted PLS model with calibration and external test predictions (optionally its CV) | `validation.writeModelReport(model, X, y, XTest=..., YTest=...)`: the older PLS-only writer (any other model raises `patworks:validation:InvalidModel` before anything is written); prefer `report.calibration` ([Reports](REPORTS.md)) |
| Two models compared on the same samples | `metrics.pairedModelComparison` then `validation.writePairedModelReport` ([Paired comparison](PAIRED_MODEL_COMPARISON.md)) |

## Worked example

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4, Scale=false)});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
report = patworks.validation.writeValidationReport(cv, OutputFolder=tempname, ...
    Observed=cal.Y, SampleIDs=cal.SampleID);
web(report.HTMLFile)
```

The HTML page summarizes the out-of-fold error; `samples.csv` lists every
beer with how often it was trained on and tested, and the other files (table
below) hold the per-fold numbers. The output folder must be new or empty.

## Cross-validation reports

`patworks.validation.writeValidationReport` exports existing predictions and split assignments. It accepts results from `crossValidate`, `nestedValidate` and searches that retain `BestCV`. A report on the winning search candidate describes its selection data. A report from nested validation describes predictions made on the independent outer test rows.

<!-- not run: template for your own data -->
```matlab
% cv is a completed run. All row-aligned inputs use its original ordering.
validation = patworks.validation.writeValidationReport(cv, ...
    OutputFolder="results/beer-cv",Observed=y,SampleIDs=sampleID,Groups=batchID);
web(validation.HTMLFile)
```

To include the same evidence alongside the calibration and independent external predictions of a fitted PLS model, pass `CrossValidation=cv` to the existing model report. The calibration responses supplied to the model report must correspond to the rows of the validation run.

<!-- not run: template for your own data -->
```matlab
modelReport = patworks.validation.writeModelReport(fitted,X,y, ...
    XTest=Xexternal,YTest=yExternal,OutputFolder="results/beer-model", ...
    CrossValidation=cv,SampleIDs=sampleID,Groups=batchID);
web(modelReport.ValidationReportFile)
```

Choose a new or empty destination. Reports are prepared in a staging folder and published after all artifacts are written. The exporter invokes no estimator or scoring callback. Titles are escaped for HTML and all numerical evidence uses relative filenames.

| File | Data available |
| --- | --- |
| `samples.csv` | Every original row with training and test appearance counts. `TestAppearances==0` identifies rows without a held-out prediction. Optional sample identifiers and groups are included. Supplying `Observed` adds all response columns, including those for untested rows. |
| `membership.csv` | Exact outer or ordinary fold membership with original row, role and position. Plans that retain explicit `GapIndices` label them `gap`. Rows absent from all recorded roles were unused. |
| `inner-membership.csv` | For a nested run, the outer fold plus inner fold, role, position and original row. The writer checks that each inner row belongs to its outer training set. |
| `predictions.csv` | One record per held-out appearance. `Observed1` and `Predicted1` describe the first response, with additional columns for other responses. Retained sample weights appear in `Weight`. Repeated splits retain repeated predictions. |
| `fold-scores.csv` | Recorded score and training/test counts for each outer or ordinary split. Fold ID, repeat and within-repeat fold columns are included where retained. |
| `validation.json` | The original scoring rule, selected aggregation, mean fold score, pooled test-appearance score when retained, sample coverage and chosen search settings. Nested searches have separate records by outer fold. |

For example, a named weighted RMSE can be checked directly from the prediction export for a single response:

<!-- not run: template for your own data -->
```matlab
p = readtable(validation.PredictionsFile);
w = p.Weight;
pooledRMSE = sqrt(sum(w .* (p.Predicted1-p.Observed1).^2) / sum(w));
```

For equal weights use `w = ones(height(p),1)`. Every appearance contributes to the pooled score. The mean fold score instead gives each fold equal weight. A single-sample fold can have an undefined R² while pooled R² across the held-out predictions remains defined. Consult the retained scoring and aggregation settings when comparing reports.

## Report the error of a physical specimen

<!-- not run: template for your own data -->
```matlab
report = patworks.validation.writeValidationReport(cv,OutputFolder="results/specimens", ...
    SpecimenIDs=specimen,Conditions=acquisitionMode,Batches=runID, ...
    ResponseNames="Concentration",IncludePlots=true);
```

All metadata vectors identify original input rows, including untested rows. `Groups` describes the split design. `SpecimenIDs` identifies replicates for reporting. The HTML displays unweighted scan- and specimen-level errors, within-specimen repeatability, a fold map and a residual plot per response. CSV files contain complete tables including counts for missing pairs. Relative artifact paths and the aggregation scope are recorded in `validation.json`. Retained CV weights continue to apply to the original fold and pooled scores.

If any scan was tested more than once or a specimen was scored by different folds, the report computes these diagnostics **within each fold**. The same held-out scan cannot increase the replicate count for one model. The residual display then overlays fold-specific values and the tables identify their fold. For test sets with distinct scans and every specimen scored by one fold, summaries pool the independent test assignments. The report also counts folds with a specimen shared between training and test.

`IncludePlots=true` by itself displays a split map for classification and custom scorers. A named regression metric enables the scan residuals and scan statistics. Supply `ResponseNames` to declare custom numeric regression. `writeModelReport` forwards specimen metadata to its validation report and uses `IncludeValidationPlots` for its figure switch. [Specimen and repeatability definitions](UNCERTAINTY.md#report-regression-statistics)

Current results retain their membership. Older runs may retain train/test index cells or explicit `FoldIDs`. Where the training assignments are missing, supply the original `Splits` to the standalone writer or `ValidationSplits` to the model report. Arbitrary train/test gaps cannot be recovered from test rows alone. Similarly, use `Observed` for archives that lack pooled truth. An unavailable historical pooled score remains unavailable in the report. Search settings include the retained best parameters, selected feature masks and the public configuration of unfitted PATworks candidate templates. Function handles are described by name, and fitted or external objects by class. The export does not serialize executable callbacks, captured workspaces or fitted model factors.

## What the report needs and what it does without it

The model reports of `patworks.report` ([Reports](REPORTS.md)) need a fitted
model and a calibration `SpectralData` with reference values (or true
classes). Everything else is optional: what is missing is replaced by one
sentence that says what to supply, never by an empty heading, a `NaN` or an
invented unit.

| Input or metadata | With it | Without it |
| --- | --- | --- |
| Test set with reference values | RMSEP, test checks and plots | Checks on cross-validation; a test set without references is predicted but not scored |
| `CrossValidation=` | RMSECV and the CV plots | Calibration errors only, and the summary says so |
| Response name and units | Used in every title, axis and table | "Response 1"; no units |
| Axis | Axis in its own units | "Variable index", 1-based |
| Sample IDs | Listed with flagged and misclassified samples | Row numbers |
| `Samples.Batch` (or `GroupColumn=`), repeated sample IDs | Samples and errors per group; how the test set and the folds treated the groups | "Samples are treated as independent" |
| A model with T², Q, a regression vector or scores | Outlier map and interpretation plots | The reason in one line; largest errors and permutation importance instead |

The full table, and how a failing plot is reported instead of stopping the
report, are in
[Reports](REPORTS.md#what-the-report-needs-and-what-it-does-without-it).
