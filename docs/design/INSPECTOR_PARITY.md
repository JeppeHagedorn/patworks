# Classic inspectors: parity with the app windows

Status: **nothing is deprecated.** This is the migration table the owner
needs before deciding whether any classic inspector is deprecated. Each row
lists one public getter, view or action and its Phase 3 counterpart. Every
classic inspector keeps working unchanged, and none of them warns.

The table uses these counterparts:

- **Explore**: `patworks.app.Explore` (on `main`).
- **Diagnostics**: `patworks.app.Diagnostics`. It is on branch
  `claude/gui-phase3-diagnostics` and not yet merged; the table was checked
  against `b750a9b`. The four PLSInspector features the owner chose for
  v1.0 (explained variance per LV, any score pair with the T² ellipses,
  multi-select, residual Q-Q plot) were added on
  `claude/gui-diagnostics-parity`; their rows below say **Window (parity
  branch)**.
- **Validation**: `patworks.app.Validation`. It is on branch
  `claude/gui-phase3-validation` and not yet merged; the table was checked
  against `1de46ea`.
- **Functions**: `patworks.diagnostics.*`, `patworks.metrics.*`,
  `patworks.plot.*` and `patworks.plotting.*`. All of these are on `main` and
  need no GUI.

Each row is marked as follows:

| Mark | Meaning |
| --- | --- |
| **Window** | An app window does the same job. |
| **Function** | Only a function does it. A script can do it, but no window. |
| **Partial** | A window does part of the job. The rest is named. |
| **GAP** | There is no counterpart yet. |

The gaps are summarised [at the end](#gaps).

## PLSInspector

`patworks.inspector.PLSInspector`. `patworks.inspect(model, d)` returns one
for a PLS model.

### Construction and inputs

| Classic | Counterpart | Mark |
| --- | --- | --- |
| `PLSInspector(model, Xcal, Ycal, XTest=, YTest=, XValidation=, YValidation=)` | `Diagnostics(fitted, X, Y)` with matrices takes calibration rows only. `Diagnostics(fitted, d)` takes test and validation rows as Roles of `d`. Validation also takes `Test=`/`TestY=` | **Window** (with SpectralData roles) |
| `PLSInspector(model, d)` (split by `Samples.Role`) | `Diagnostics(fitted, d)`, `Validation(fitted, d)` | **Window** |
| `Axis=`, `Metadata=`, `StepNames=` | `Axis=` with a matrix; metadata comes from the SpectralData | **Window** (`StepNames` has no counterpart; the windows name steps by class) |
| `Confidence=` (T², Q, leverage, studentized limits) | `Diagnostics(..., Confidence=)` | **Window** |
| Any fitted continuous PLS or Pipeline ending in one; nothing refitted | Diagnostics takes any fitted model with `predict`; nothing is refitted except on Run cross-validation | **Window** |

### Statistics (properties and getters)

| Classic | Counterpart | Mark |
| --- | --- | --- |
| `RMSETrain`/`RMSETest`/`RMSEVal`, `R2*`, `SEP*`, `Syx*`, `Slope*` | Validation `Statistics` (one row per cohort, from `patworks.metrics.regressionStatistics`); `patworks.metrics.rmse`, `r2`, `sep`, `syx`, `slope` | **Window** |
| `regressionRMSE`, `regressionR2`, `regressionBias`, `regressionSEP`, `regressionSyx`, `regressionSlope` (dataset) | The same as above | **Window** |
| `regressionSummary`, `summary` (with X/Y variance totals and preprocessing details) | Validation `Statistics` for the metrics; `patworks.diagnostics.summarizeWorkflow` for one struct (steps, LVs, metrics, triage, warnings); Diagnostics `Variance` and lower plot `"variance"` for the X/Y variance totals | **Partial**: no window shows the summary struct |
| `getValidationStatistics(Batches=, SpecimenIDs=, ScanIDs=, Conditions=, NumBootstraps=, Seed=)` | `patworks.metrics.regressionStatistics` with the same options. Validation calls it with `Cohorts=` only | **Partial**: no window gives batch, specimen or condition grouping or bootstrap intervals |
| `getRegressionStats(dataset, Response=)` (studentized residuals and leverage per dataset, test included) | `patworks.diagnostics.sampleDiagnostics`; Diagnostics `Table` | **Partial**: leverage and studentized residuals of the calibration fit only. The inspector's batch-local studentized residuals of test rows have no counterpart |
| `HotellingT2Limit`, `QResidualsLimit` | Diagnostics `Limits` (from `sampleDiagnostics`) | **Window** |
| `LeverageDetector`, `StudentizedDetector` (fitted `patworks.outliers` detectors) | `patworks.outliers.Leverage`/`StudentizedResiduals` fitted in a script | **Function** |
| `getPredictions(dataset)` | Validation `Predicted`; `predict(fitted, ...)` | **Window** |

### Model parameters (getters)

| Classic | Counterpart | Mark |
| --- | --- | --- |
| `getXScores(dataset)` | Diagnostics map `"scores"`; `transform(fitted, X)` | **Window** |
| `getYScores(dataset)` | `[~, U] = transform(estimator, Xpre, Y)` | **Function** |
| `getXLoadings`, `getLatentLoadings` | Diagnostics drill `"loadings"` (`setComponent`); `patworks.plot.loadings` | **Window** |
| `getXWeights`, `getXRotations` | The estimator's `XWeights`/`XRotations`; `patworks.plot.loadings` | **GAP** in the windows (**Function** only) |
| `getRegressionCoefficients` | Diagnostics drill `"coefficients"`; `patworks.plot.coefficients` | **Window** |
| `getExplainedXVarianceRatio`, `getExplainedYVarianceRatio`, `getLatentExplainedVariance` | Diagnostics `Variance` (percent per LV and cumulative, X and Y, calibration rows; the same ratios for PLS and PLS-DA, PCR's PCA and score regression) and lower plot `"variance"`; `patworks.plot.scree` | **Window (parity branch)** |
| `getInnerRelations(dataset, Components=, YScoreMode=)` | `patworks.diagnostics.plsInnerRelations` | **Function** (the window uses it; see the inner-relations view below) |
| `getRegressionInfluence(Components=, Method=, NJobs=)` | `patworks.diagnostics.regressionInfluence`; Diagnostics `setMethod("conditional"/"refit")` | **Window** (fitted LV count only; the per-LV-count table is **Function**) |
| `getLatentDiagnostics` | `patworks.diagnostics.latentDiagnostics`; Diagnostics drill `"lvpath"` | **Window** |
| `getDataset`, `getPreprocessedData`, `getPreprocessedMetadata`, `getPreprocessedXAxis` | Diagnostics drill `"spectrum"` shows the model input of one row; `transformThrough` in code | **Partial** |
| `diagnostics` (one row per sample: scores, T², Q, measured, predicted, residual, leverage, studentized, Cook's, sample table) | Diagnostics `Table`, `result(app).Table`; `patworks.diagnostics.sampleDiagnostics` | **Window** (scores are not columns of the table) |

### Views

| Classic | Counterpart | Mark |
| --- | --- | --- |
| `inspect` (every standard figure at once, returned as a struct of figures for export) | Diagnostics and Validation, one window each | **Partial**: there is no export of a fixed set of figures; `patworks.plot.*` covers single figures |
| `createLatentScoresFigures`, `setScoreComponents` (any component pair, T² ellipse, menus) | Diagnostics map `"scores"` with `showComponents([I J])`, the **Score components** spinners and the X/Y keys; the 2-component T² ellipses of the calibration scores, the calibration limit for calibration rows and the prediction limit for new rows, both in the legend (RobustPLS: one robust ellipse; KernelPLS: none, no T²) | **Window (parity branch)** |
| `x_vs_y_scores` and `setXYScoresComponent` | Diagnostics drill `"inner"` with `setComponent` | **Partial** (see inner relations) |
| `createInnerRelationsPlot(Components=, YScoreMode=, ColorBy=)` with test/validation overlaid and the calibration line | Diagnostics drill `"inner"`: calibration rows only, default `YScoreMode` | **Partial**: there is no test or validation overlay, no `YScoreMode` choice, and no several-component grid. `patworks.plot.innerRelation` covers the rest in code |
| `createLatentDiagnosticsPlot` (Q/T² paths over the LV count, linked) | Diagnostics drill `"lvpath"` of the selected row | **Window** |
| `createCooksDistancePlot` (Cook's distance and residual-vs-leverage, LV slider, `Method=`) | Diagnostics map `"cooks"` and map `"williams"` (studentized residual vs leverage), `setMethod` | **Window** (fitted LV count only; there is no LV slider) |
| `createOutlierTriagePlot(ViewMode="2d"/"3d")` (reduced T², Q, Cook's) | Diagnostics maps `"t2q"`, `"cooks"`, `"williams"` and `Table` | **Partial**: there is no 3-D triage view. `patworks.plotting.OutlierTriagePlot` in code |
| `createInfluenceExplorer` (Q vs T² linked to spectra and Q/T² contributions) | Diagnostics map `"t2q"` with drills `"qcontrib"`, `"t2contrib"`, `"spectrum"` | **Window** |
| `createPredictedVsActualPlot` | Diagnostics `showPredictions("predicted")` (fitted or CV); Validation Prediction view (per cohort, 1:1 line) | **Window** |
| `createResidualsPlot` | Diagnostics `showPredictions("residuals")`, `residualsAgainst`; Validation `residualsAgainst` | **Window** |
| `createQQPlot` | Diagnostics lower plot `"qq"`: studentized residuals e/(s√(1−h)) of the calibration rows, Blom positions, line through the quartiles, the selection ringed; `patworks.plotting.QQPlot` | **Window (parity branch)** (calibration rows only; new rows are not plotted) |
| `createResidualDistributionPlot` | `patworks.plotting.ResidualDistributionPlot` | **GAP** in the windows (**Function** only) |
| `createLatentLoadingsFigure` (`loadings_x`, `loadings_weights`, `loadings_rotations`) | Diagnostics drill `"loadings"` (X loadings only) | **Partial**: weights and rotations are missing |
| `createLatentVarianceFigure` (`variance_x`, `variance_y`) | Diagnostics lower plot `"variance"` (X and Y per LV and cumulative in one plot); `patworks.plot.scree` | **Window (parity branch)** |
| `createLatentDistanceFigure` (`distances_hotelling_q`, `distances_q_y_residuals`, `distances_leverage_studentized`, `distances_cooks`) | Diagnostics maps `"t2q"`, `"williams"`, `"cooks"` | **Partial**: Q against the y residual has no map |
| `inspectSpectra` (raw and preprocessed spectra of every cohort, linked selection) | Diagnostics drill `"spectrum"` (one selected row); `patworks.app.Data` and `patworks.app.Preprocessing` show every spectrum | **Partial**: no window shows all preprocessed spectra of a fitted model next to its diagnostics |
| `showDiagnostic(X=, Y=, ColorBy=)`, `setDiagnosticAxes` (any two per-sample columns, coloured by a third) | Diagnostics `residualsAgainst` (reference, row or a numeric Samples column) and the fixed maps | **GAP**: no window offers a free choice of axes and colour |

### Selection and actions

| Classic | Counterpart | Mark |
| --- | --- | --- |
| `select(ids)`, `clearSelection`, `Selection` (several samples, linked in every open view, Shift-click) | Diagnostics `selectSamples(rows, add)`, `Selection`, Shift+click, Shift+drag, A/Shift+A, several table rows; `flag` of the whole selection (F); Explore `selectSamples(rows, add)` | **Window (parity branch)** |
| Flag samples (no flagging in the inspector; done in code) | Diagnostics `flag`/`unflag`, `result(app).Curation` (a proposal) | The window adds this |
| Cross-validated predictions (not available in the inspector) | Diagnostics `runCrossValidation`, `useCrossValidated`; Validation `CV=` | The window adds this |
| `closeFigures` | `close(app)` | **Window** |

## PCAInspector

`patworks.inspector.PCAInspector`. `patworks.inspect(model, d)` returns one
for a PCA, RotatedPCA or SparsePCA model.

Explore fits its own PCA, RotatedPCA or SparsePCA on the calibration rows
(with `Recipe=` for the preprocessing), or, with `Model=`, shows one fitted
before as it is (a PCA, RotatedPCA, SparsePCA or a fitted Pipeline ending
in one; nothing refitted, only the T² and Q limits fitted on the
calibration rows). Diagnostics needs a model with `predict`, so it does not
open a PCA; Explore draws the PCA contributions with the same function
(`patworks.diagnostics.modelContributions`). Rows marked **Window
(post-v1.0)** were added on `claude/post2-pcainspector`.

| Classic | Counterpart | Mark |
| --- | --- | --- |
| `PCAInspector(model, Xcal, ...)` on an already fitted PCA / RotatedPCA / SparsePCA / Pipeline | `Explore(d, Model=fitted)`: the model as it is (identical scores, loadings, explained variance; `result(app).Fitted` is the model), limits fitted on the calibration rows of `d`; `ModelName=` names it in the code | **Window (post-v1.0)** (test and validation rows as Roles of the data: a matrix takes them in a `Role` column of `Samples=`) |
| `XTest=`, `XValidation=`, `PCAInspector(model, d)` | Explore projects every non-calibration Role | **Window** |
| `Confidence=` | `Explore(..., Confidence=)`, **Limits (%)**, `setConfidence` (T² ellipse, T² and Q limits, component path; undoable, in the code and Restore) | **Window (post-v1.0)** |
| `getScores(dataset)` | Explore `result(app).Model` (fitted PCA) then `transform` | **Window** |
| `getLoadings`, `createLatentLoadingsFigure` | Explore lower view `"loadings"`, `showComponents` | **Window** |
| `getExplainedVarianceRatio`, `createLatentVarianceFigure` | Explore lower view `"variance"` | **Window** |
| `summary` | Explore `result(app)` (model, limits, selection) | **Partial**: there is no summary struct |
| `HotellingT2Limit`, `QResidualsLimit` | Explore `result(app).T2`, `.Q` (fitted `HotellingT2`, `QResiduals`) | **Window** |
| `createLatentScoresFigures`, `setScoreComponents` (any pair, T² ellipse) | Explore sample map, `showComponents([i j])` | **Window** |
| `createLatentDistanceFigure` (T² vs Q) | Explore influence plot (T² vs Q with limits) | **Window** |
| `createInfluenceExplorer` (Q/T² contributions of a sample) | Explore influence plot (T² vs Q) linked to lower plots `"qcontrib"` and `"t2contrib"` (`patworks.diagnostics.modelContributions`, as Diagnostics; calibration band); `patworks.plot.contributions` | **Window (post-v1.0)** (Explore shows no spectrum of the sample; `patworks.app.Data` does) |
| `createLatentDiagnosticsPlot`, `getLatentDiagnostics` (Q/T² over the component count) | Explore lower plot `"lvpath"`: Q and T² of the selected sample for 1 to A components (`patworks.diagnostics.latentDiagnostics`) over the T² (new sample) and Jackson-Mudholkar Q limits at each count; `patworks.diagnostics.latentDiagnostics` for the table | **Window (post-v1.0)** (PCA; one sample at a time; the inspector's percentile limits are `latentDiagnostics`'s) |
| `inspectSpectra` | `patworks.app.Data`; Explore shows no spectra | **Partial** |
| `diagnostics`, `showDiagnostic`, `setDiagnosticAxes` | Explore colours by any Samples column or response; its axes are fixed | **GAP** (free choice of axes) |
| `select`, `clearSelection`, `Selection` | Explore `selectSamples`, `clearSelection`, `Selection`, `copySelection` | **Window** |
| `ColorBy=`, `AnnotateBy=`, `ColorMode=` | Explore `colorBy` (cohort, Samples column, response) | **Window** (`AnnotateBy` has none) |
| Score maps beyond PCA (not in the inspector) | Explore UMAP and t-SNE maps | The window adds this |

## validation.methodPerformanceApp

`patworks.validation.methodPerformanceApp(study, ...)`. Its counterpart is the
Method performance view of `patworks.app.Validation`.

| Classic | Counterpart | Mark |
| --- | --- | --- |
| Input: any study table or CSV/XLSX/TSV file (results of *any* analytical method, with `Reference`, `Result`, `ReportID`, ...), or a file dialog with no input | Validation builds the study from `predict(fitted, ...)` on a cohort of a SpectralData (`StudyColumns=` maps Samples columns) | **GAP**: there is no window for a study that is not the predictions of a PATworks model (a reference-method or lab study, or a file) |
| Every `assessMethodPerformance` option (`Units`, `IndependentUnit`, `BiasLimit`, ...) | Validation options of the same names and `setStudyOption` | **Window** |
| Precision scope, scans per result, condition controls | `Scope=`, `ScansPerResult=`, `showCondition` | **Window** |
| Criteria edited, then Apply | `setStudyOption` (undoable) | **Window** |
| Export report (HTML) | `writeReport(app, "methodPerformance", folder)` | **Window** |
| `APP.Figure.UserData.Assessment` | `result(app)` | **Window** |
| `APP.Scope`, `APP.Apply`, `APP.Settings` (controls for scripted use) | Every action is a method | **Window** |

## Gaps

These have no counterpart in an app window yet. "Function" means a script
can still do it. Close the gaps, or accept them, before any deprecation.

**PLSInspector**

1. ~~Explained X and Y variance per LV~~: covered on the parity branch
   (Diagnostics `Variance`, lower plot `"variance"`).
2. X weights and X rotations (`getXWeights`, `getXRotations`,
   `loadings_weights`, `loadings_rotations`). Function: estimator
   properties, `patworks.plot.loadings`.
3. Y scores (`getYScores`). Function: `transform` with Y.
4. Residual distribution (`ResidualDistributionPlot`). The residual Q-Q
   plot is covered on the parity branch (Diagnostics lower plot `"qq"`).
   Function: `patworks.plotting.ResidualDistributionPlot`.
5. Inner relations of test and validation rows, `YScoreMode`, and the
   several-component grid. Diagnostics draws calibration rows, one
   component and the default mode. Function:
   `patworks.diagnostics.plsInnerRelations`, `patworks.plot.innerRelation`.
6. Free diagnostic scatter (`showDiagnostic`/`setDiagnosticAxes`: any two
   columns, coloured by a third).
7. 3-D outlier triage (reduced T², Q, Cook's). Function:
   `patworks.plotting.OutlierTriagePlot`.
8. Q against the y residual (`distances_q_y_residuals`).
9. ~~Score plot of any component pair with the T² ellipse~~: covered on
   the parity branch (Diagnostics `showComponents`, both ellipses).
10. Cook's distance and influence across LV counts (LV slider). Diagnostics
    uses the fitted count. Function:
    `patworks.diagnostics.regressionInfluence`.
11. Validation statistics by batch, specimen, scan or condition, and bootstrap
    intervals (`getValidationStatistics`). Function:
    `patworks.metrics.regressionStatistics`.
12. Studentized residuals and leverage of test rows (`getRegressionStats`).
13. ~~Selection of several samples at once in Diagnostics~~: covered on
    the parity branch (`selectSamples`, Shift+click, Shift+drag, A).
14. All preprocessed spectra of a fitted model beside its diagnostics
    (`inspectSpectra`).
15. A summary struct with the explained variance (`summary`). Function:
    `patworks.diagnostics.summarizeWorkflow`, without the variance.
16. One-call export of the standard figure set (`inspect` returning
    handles). Function: the `patworks.plot` functions one by one.
17. `StepNames=` (custom step names in summaries).

**PCAInspector**

18. ~~A window on an already fitted PCA, RotatedPCA, SparsePCA or PCA
    Pipeline~~: covered post-v1.0 (`Explore(d, Model=fitted)`).
19. ~~Q and T² contributions of a sample for PCA~~: covered post-v1.0
    (Explore lower plots `"qcontrib"`, `"t2contrib"`).
20. ~~Q and T² over the component count for PCA~~: covered post-v1.0
    (Explore lower plot `"lvpath"`).
21. ~~`Confidence=` other than 95 % in Explore~~: covered post-v1.0
    (`Confidence=`, `setConfidence`).
22. A free diagnostic scatter (as gap 6) and `AnnotateBy`.

**methodPerformanceApp**

23. A study that is not the predictions of a PATworks model: a table or
    file of results from any analytical method, or a file dialog. Validation
    assesses only a fitted model's predictions.

## Notes for the deprecation decision

- `PreprocessingInspector` and `ScreeningInspector` are kept and are not
  part of this table. They have no app counterpart:
  - PreprocessingInspector reviews a fitted pipeline of any steps.
  - ScreeningInspector browses a `screenPLS` result.

  `ScreeningInspector.recipeOf(ID)` hands a screened candidate's
  preprocessing to `patworks.app.Model(..., Recipe=)`. The Model window
  can then carry on from a screen without `createPLSInspector`.
- `patworks.inspect` returns a PLSInspector or PCAInspector. If either
  is deprecated, `inspect` must keep its return type until the inspector is
  removed.
- The Validation branch (`1de46ea`) adds a "Deprecated" paragraph to the
  help of `methodPerformanceApp`. That conflicts with the decision that
  nothing is deprecated in this phase, and it should be reworded before
  merge.
