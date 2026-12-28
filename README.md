<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/branding/patworks-logo-v1-dark.png">
    <img src="docs/branding/patworks-logo-v1.png" alt="PATworks — chemometrics &amp; process analytics for MATLAB" width="560">
  </picture>
</p>

<p align="center">
  <img alt="MATLAB R2026b" src="https://img.shields.io/badge/MATLAB-R2026b-E16737">
  <img alt="Version 1.4.0" src="https://img.shields.io/badge/version-1.4.0-4E79A7">
  <img alt="Dependencies: base MATLAB" src="https://img.shields.io/badge/dependencies-base%20MATLAB-59A14F">
  <a href="https://github.com/JeppeHagedorn/patworks/actions/workflows/matlab.yml"><img alt="CI" src="https://github.com/JeppeHagedorn/patworks/actions/workflows/matlab.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="License: MIT with third-party exceptions" src="https://img.shields.io/badge/license-MIT%20%2B%20exceptions-79706E"></a>
</p>

**PATworks** is a MATLAB toolbox for chemometrics and process analytical
technology (PAT): spectral preprocessing, latent-variable regression and
classification, validation, analytical method performance, diagnostics,
calibration transfer, process monitoring and designed experiments. It is
written in MATLAB from end to end and runs in base MATLAB R2026b.

## What sets it apart

- **Validation without leakage.** Anything that learns from data (centring,
  scaling, scatter correction, variable selection, the number of latent
  variables, hyperparameter search) is fitted inside the training split only.
  `crossValidate` refits a whole `Pipeline` in every fold, `nestedValidate`
  validates a tuning procedure, and splits keep replicate scans and batches
  together.
- **No vendor runtime.** No PLS_Toolbox, no `DataSet` class, no Python engine.
  Base MATLAB runs every serial algorithm; Parallel Computing and Statistics
  and Machine Learning toolboxes are optional and only used when present.
- **Value classes.** Transformers, estimators, selectors and `Pipeline` are
  values: `fitted = fit(template, X, y)` returns a new object and leaves the
  template unchanged, so a fitted model cannot be changed behind your back.
- **Apps that write the script.** Every app window generates a script that
  reproduces its result exactly (`isequal`), and the test suite checks this
  for every window. The GUI is a convenience, never the only route.
- **Experiments from the plan to the confirmed setting.** `patworks.doe`
  suggests a plan and shows, before the first run, how precisely it will
  predict and which effects it can detect. It then analyses the results, finds
  the best setting within your limits and compares it with new runs. Factors
  that are hard to change, blocks and mixtures are part of the plan and of the
  analysis. Two windows do the same without code. If runs come in small rounds,
  `suggestRuns` proposes the next ones from the results so far and says when it is
  reasonable to stop. The guide says when a plan serves you as well or better.
- **Plain data layout.** Samples in rows, variables in columns, 1-based
  indices throughout. `SpectralData` carries the axis, responses and sample
  table with the spectra.
- **Methods from the papers, checked independently.** Algorithms are
  implemented from their published descriptions (the guides cite them).
  Reference tests compare results with values computed independently in
  Python (NumPy, SciPy, scikit-learn and the original implementations where
  they exist). Two numerical audits before 1.0 checked the core against the
  published formulas and corrected what disagreed, each change with a test
  (see the [changelog](CHANGELOG.md)).

## Quick start: the Workbench

```matlab
patworks.setup                          % from a source checkout; skip after installing the .mltbx
d  = patworks.datasets.load("beer");    % 60 beers, Vis/NIR, original extract in % Plato
wb = patworks.app.Workbench(d);
```

The Workbench lists the stages of a workflow: Data, Explore, CV scheme,
Preprocessing, Variable selection, Model (or Classification), Diagnostics and
Validation. **Open** a stage, work in its window and press its primary button
to hand the result back. The Workbench marks a stage stale when one of its
inputs changes, and shows the assembled script as you go:

```matlab
ws   = result(wb);                      % patworks.app.WorkflowState: every decision
code = generateCode(wb);                % the script that rebuilds it
```

## Quick start: a script

```matlab
d    = patworks.datasets.load("beer");
cal  = d.role("calibration");           % 40 beers
test = d.role("test");                  % 20 beers, used once at the end

template = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)});

splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);  % SNV refitted in every fold

model = fit(template, cal);             % keep the returned value
yhat  = predict(model, test);

fprintf("RMSECV %.3f %% Plato, RMSEP %.3f %% Plato, R² (test) %.3f\n", ...
    cv.Score, patworks.metrics.rmse(test.Y, yhat), patworks.metrics.r2(test.Y, yhat));
patworks.plot.predicted(model, cal, test);   % RMSEC, RMSEP, bias and R² on the plot
```

`cv.Score` is the pooled RMSECV and `cv.OutOfFoldPredictions` holds one
held-out prediction per calibration beer. [Getting started](docs/GETTING_STARTED.md)
continues with choosing the number of latent variables, testing once and
checking for outliers; the [PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md)
follows one calibration from reportable units to handover.

## Capabilities

| Area | Representative methods | Guide |
| --- | --- | --- |
| Preprocessing | `SNV`, `MSC`, `EMSC`, `VSN`, `SavGol`, `WhittakerFilter`, `AirPLS`, `AsLS`, `SNIPBaseline`, `OSC`, `EPO`, `GLSW`, `MeanCenter`, `ParetoScaler`, `PCAImputer` (gaps) | [Preprocessing](docs/PREPROCESSING.md) |
| Regression | `PLS` (IKPLS, SIMPLS, DSPLS), `PCR`, `MLR`, `CLS`, `RobustPLS`, `SPORT`, `LocallyWeightedPLS`, `KernelPLS`, `SVR`, `GaussianProcess`, `SplitConformalRegressor` | [Models](docs/MODELS.md) |
| Classification | `PLSDA`, `SIMCA`, `SVMDA`, `KNN`, `DiscriminantAnalysis`, `RandomForest` | [Models](docs/MODELS.md) |
| Decomposition | `PCA`, `RobustPCA`, `SparsePCA`, `MCR`, `KernelPCA`, `UMAP`, `TSNE` | [Models](docs/MODELS.md) |
| Variable selection | `VIPSelector`, `SRSelector`, `CARSSelector`, `CovSelSelector`, `MCUVESelector`, `IntervalPLSSelector`, `selectionStability` | [Model selection](docs/MODEL_SELECTION.md) |
| Model selection and validation | `makeSplits` (venetian, grouped, contiguous, time), `crossValidate`, `plsPathSearch`, `gridSearch`, `nestedValidate`, `permutationTest`, `bootstrapPLS`, `pairedModelComparison`, `pairedClassifierComparison` (McNemar), `matthewsCorrelation` | [Validation](docs/VALIDATION.md), [Model selection](docs/MODEL_SELECTION.md), [Paired comparison](docs/PAIRED_MODEL_COMPARISON.md) |
| Method performance and reports | `assessMethodPerformance` (repeatability, intermediate precision, linearity), `rpd` (SD/RMSE or SD/SEP), `limitOfDetection`, `report.calibration`, `writeValidationReport` | [Uncertainty](docs/UNCERTAINTY.md), [Reports](docs/REPORTS.md), [Validation reports](docs/VALIDATION_REPORTS.md) |
| Outliers and diagnostics | `HotellingT2`, `QResiduals`, `CooksDistance`, `sampleDiagnostics`, `modelContributions`, `PLSInspector` | [Diagnostics](docs/DIAGNOSTICS.md) |
| Explainability | `permutationImportance`, `permutationShapley` (with variable groups), `partialDependence`, `accumulatedLocalEffects` | [Explainability](docs/EXPLAINABILITY.md) |
| Calibration transfer and adaptation | `DirectStandardization`, `PiecewiseDirectStandardization`, `SpectralSpaceTransform`, `TransferOrthogonalProjection`, `DomainInvariantPLS`, `kernelTwoSampleTest` | [Calibration transfer](docs/CALIBRATION_TRANSFER.md) |
| Monitoring | `ResidualControlChart` (EWMA, CUSUM), `BatchMonitor`, `movingBlockSD`, `variogram`, `replayReferenceRun`, `kalmanFilter`, `kalmanModel`, `alignMeasurements` | [Monitoring](docs/MONITORING.md) |
| Multiway | `PARAFAC`, `Tucker`, `NPLS`, `MultiwayPCA`, `MLPCA` | [Models](docs/MODELS.md) |
| Design of experiments | `doe.suggestDesign`, `doe.design` (full and fractional factorial, Plackett-Burman, definitive screening, central composite, Box-Behnken, mixture, Latin hypercube, D- and I-optimal; also split-plot and in blocks), `predictionError`, `designPower`, `aliasMatrix`, `joinResults`, `fitResponseSurface` with analysis of variance, `findBestSetting`, `goalRegion`, `confirmRuns`, `designSpaceMC`, `asca`; in rounds: `suggestRuns`, `addRuns`, `GaussianProcessModel` | [Design of experiments](docs/DOE.md) |
| Detection and hyperspectral | `iterativeTargetDetection`, `StreamingRX`, `fitNetAnalyteSignal`, `spectralSimilarity` | [Target detection](docs/TARGET_DETECTION.md), [Detection performance](docs/DETECTION_PERFORMANCE.md) |
| I/O and datasets | `readOPUS`, `readSPC`, `readJCAMP`, `readTable`, `SpectralData`; eight bundled studies (`beer`, `corn`, `tablets`, `barley`, `straw`, `glucose`, `dorrit`, `iris`) | [Data](docs/DATA.md) |
| Use without MATLAB | `exportModel` and `exportBundle` write a fitted pipeline as plain Python and Java, with T², Q and leverage limits and programs that check it against MATLAB | [Handoff](docs/HANDOFF_EXPANSION.md) |
| Plots | one `patworks.plot` function per question, returning the plotted numbers | [Plotting](docs/PLOTTING.md) |

The [method catalogue](docs/methods/README.md) lists every public class and
function with its options.

## Apps

The apps are optional. Each window calls only the public API, hands back
ordinary PATworks objects and writes the script that reproduces its result;
base MATLAB runs everything without them. See [Apps](docs/APPS.md).

| Window | What it does |
| --- | --- |
| `patworks.app.Data` | Look at the spectra, cut axis ranges, exclude samples with a reason (a `Curation` record) |
| `patworks.app.Explore` | PCA scores, UMAP or t-SNE map, loadings and T² vs Q, with linked selection |
| `patworks.app.CVScheme` | Choose and check a cross-validation scheme, including group and replicate leakage |
| `patworks.app.Preprocessing` | Build a preprocessing recipe on live spectra |
| `patworks.app.VariableSelection` | Run selectors inside the CV folds; selection frequency and CV error with and without |
| `patworks.app.Model` | Choose a regressor and its tuning value by cross-validation |
| `patworks.app.Compare` | Cross-validate preprocessing recipes × regressors on the same splits, rank them by RMSECV and pick one |
| `patworks.app.Classification` | Choose a classifier (PLS-DA, SIMCA, SVM-DA, k-NN) and its tuning value by cross-validation |
| `patworks.app.Diagnostics` | Look inside one fitted model: residuals, T², Q, Cook's distance, contributions, permutation importance and Shapley values over grouped variables; flag samples |
| `patworks.app.Validation` | Statistics per cohort (with MCC for classifiers), comparison with a baseline (McNemar's test for classifiers), method performance and reports |
| `patworks.app.Predict` | Apply a fitted regression model to new spectra; see which predictions need review, and why |
| `patworks.app.Experiment` | Plan an experiment: a suggested plan, how precisely it predicts, which effects it can detect, the run sheet and the results |
| `patworks.app.ResponseSurface` | Analyse an experiment: where all limits are met, the best setting, the analysis of variance and residuals, a check with new runs, and which runs to make next |
| `patworks.app.Workbench` | Ties the calibration windows into one workflow with stale-stage tracking and one assembled script |

`patworks.app.WorkflowState` holds the same chain of decisions without any
window, so a workflow can be scripted, saved, reopened in the Workbench and
turned into one script with `generateCode`.

## Requirements and installation

PATworks needs **MATLAB R2026b**. Base MATLAB runs every serial algorithm,
the plots and the apps. Two toolboxes are optional:

- **Parallel Computing Toolbox** runs eligible cross-validation, search and
  bootstrap jobs in parallel (`NJobs=1` forces serial execution;
  [Parallel execution](docs/PARALLEL_EXECUTION.md)).
- **Statistics and Machine Learning Toolbox** enables the MATLAB model
  bridge (`compose.MatlabEstimator`) and the MathWorks explanation bridges.

Install in one of two ways:

- **Toolbox installer.** Download the `.mltbx` from a
  [release](https://github.com/JeppeHagedorn/patworks/releases), open it in
  MATLAB and select **Install**.
- **Source checkout.** Clone the repository, `cd` to its root in MATLAB and
  run `patworks.setup`. It adds only the repository root to the path and
  does not save the path.

[Installation](docs/INSTALLATION.md) covers both routes, upgrading and the
names removed since 0.19. Check the installed copy with `patworks.version`;
`patworks.doctor` shows which copy MATLAB uses.

## Documentation

- **MATLAB documentation browser.** After installing, run `doc` and open
  **Supplemental Software > PATworks**. The pages are generated from the
  guides in [`docs/`](docs/README.md) ([`doc/html`](doc/html/index.html)).
- **[Guide index](docs/README.md).** One guide per capability, each with a
  "Which one do I use?" table, a runnable example on bundled data and
  references, plus [concept pages](docs/concepts/README.md) on pipelines,
  leakage, optimism and latent variables.
- **[Learn by doing](docs/LEARN.md).** Pick a question and open its Live
  Script in MATLAB. Start with `exploreDatasets` or `beerPLSCalibration`.
- **[Missing values in PCA and PLS](docs/MISSING_DATA.md).** Work through a
  detector gap, an imputation warning or a missing laboratory reference.
- **[Demos](examples/README.md).** One runnable script per method or
  workflow; `runDemos` runs them all.
- **[Method catalogue](docs/methods/README.md).** Every public class and
  function by namespace, generated from the help text.
- **[Usage skill](skills/patworks-matlab/SKILL.md).** Instructions for AI
  coding assistants writing PATworks code, with three stand-alone companion
  skills for grouped or time-ordered nested validation, normalization QC and
  paired model comparison ([SKILLS.md](SKILLS.md)).

## Testing

From the repository root:

<!-- not run: runs the whole suite (tests/ReadmeExamplesTest.m runs the quick starts) -->
```matlab
patworks.setup
runPATworksTests      % unit, reference and contract tests
buildtool             % code analysis, tests and coverage gates
buildtool package     % also builds the .mltbx under release/
```

Every push and pull request runs the full suite on Windows and Ubuntu in
GitHub Actions ([workflow](https://github.com/JeppeHagedorn/patworks/blob/main/.github/workflows/matlab.yml),
[CI guide](docs/CI.md)). The examples in the guides are run as tests, and so
is the reproduction of each app window's result by its generated script.

## Contributing

Issues and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md)
describes the conventions (value classes, `arguments` blocks, error IDs
`patworks:<area>:<Reason>`, fitting inside training splits) and the checks a
change must pass. Contributions must not include code under non-commercial or
non-redistributable terms.

## Citing

[`CITATION.cff`](CITATION.cff) holds the citation data. There is no DOI yet, so
cite PATworks by name, version and URL, for example: *PATworks: chemometrics
and process analytical technology for MATLAB, version 1.4.0,
https://github.com/JeppeHagedorn/patworks*.
Please also cite the original papers of the methods you used; each guide lists
them under References.

## Licence and provenance

PATworks' own code is released under the [MIT License](LICENSE). It began as
a MATLAB port of Pau Cabaneros's Python library
[chemotools](https://github.com/paucablop/chemotools) (MIT); that copyright
notice is kept in [`LICENSE`](LICENSE). Some adapted components keep their
original terms: IKPLS (Apache-2.0) and the CC0 viridis-family colormap tables.
The robust estimators behind `RobustPCA` and `RobustPLS` are clean-room
implementations written from the published papers. Each bundled dataset keeps
the credit and terms recorded in its catalogue entry. See the *Components
under other terms* section of [`LICENSE`](LICENSE) and
[`third_party/`](third_party) for the upstream licences and provenance
notices.

<p align="right"><img src="docs/branding/spectral-mark-v2.png" alt="" width="40"></p>
