<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/branding/patworks-logo-v1-dark.png">
    <img src="docs/branding/patworks-logo-v1.png" alt="PATworks — chemometrics &amp; process analytics for MATLAB" width="560">
  </picture>
</p>

<p align="center">
  <img alt="MATLAB R2026b" src="https://img.shields.io/badge/MATLAB-R2026b-E16737">
  <img alt="Version 0.20.0" src="https://img.shields.io/badge/version-0.20.0-4E79A7">
  <img alt="Dependencies: base MATLAB" src="https://img.shields.io/badge/dependencies-base%20MATLAB-59A14F">
  <a href="LICENSE"><img alt="License: MIT with third-party exceptions" src="https://img.shields.io/badge/license-MIT%20%2B%20exceptions-79706E"></a>
</p>

**PATworks** is a native MATLAB toolbox for chemometrics in process analytical technology (PAT). It covers spectral preprocessing, latent-variable regression and classification, model selection without data leakage, analytical method performance, process monitoring and interactive model diagnostics.

It started as a faithful MATLAB port of Pau Cabaneros's Python library [`chemotools`](https://github.com/paucablop/chemotools/tree/d6e26c5bd5e652722e74d242021f8b327de34599). It has since grown into a broader toolkit: multiway models, calibration transfer, variable selection, design of experiments, target detection and validation reporting. It has **no vendor runtime dependencies**: no PLS_Toolbox, no `DataSet` class and no Python engine.

---

## Contents

- [Quick start](#quick-start)
- [Documentation](#documentation)
- [Installation](#installation)
- [Core contracts](#core-contracts)
- [Capabilities](#capabilities)
- [Datasets, demos and Learn curriculum](#datasets-demos-and-learn-curriculum)
- [Visual style](#visual-style)
- [Testing and building](#testing-and-building)
- [Repository layout](#repository-layout)
- [Provenance and licensing](#provenance-and-licensing)

---

## Quick start

```matlab
patworks.setup                                   % from the repository root
d = patworks.datasets.load("beer");              % spectra, axis, references, roles
cal = d.role("calibration");  test = d.role("test");

template = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=3, Scale=false)});
model = fit(template, cal);
patworks.plot.predicted(model, cal, test);       % RMSEC, RMSEP, bias, R² on the plot
```

Cross-validate the whole pipeline. Preprocessing is refit inside every training fold:

```matlab
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=42);
cv = patworks.modelSelection.crossValidate(template, cal, ...
    Splits=splits, Scoring="rmse");
yhatCV = cv.OutOfFoldPredictions;          % out-of-fold predictions
```

[Getting started](docs/GETTING_STARTED.md) continues from here: choosing the
number of latent variables, testing once, and checking for outliers. For a
full worked PAT calibration, read the
[PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md) or run
`demoPATDevelopment`.

---

## Documentation

The [guide index](docs/README.md) lists every guide. The most used:

| Guide | Topic |
| --- | --- |
| [Getting started](docs/GETTING_STARTED.md) | Data, pipeline, validation and plots in ten minutes |
| [Data](docs/DATA.md) | `SpectralData`, bundled studies, reading SPC/OPUS/text files |
| [Preprocessing](docs/PREPROCESSING.md) | Choosing and validating corrections |
| [Validation](docs/VALIDATION.md) | CV designs, nested CV, test sets |
| [Model selection](docs/MODEL_SELECTION.md) | Number of LVs, preprocessing search, screening, variable selection |
| [Models](docs/MODELS.md) | Which model for which problem |
| [Diagnostics](docs/DIAGNOSTICS.md) | Outliers, influence, contributions |
| [Uncertainty](docs/UNCERTAINTY.md) | Bootstrap, prediction intervals, method performance |
| [Calibration transfer](docs/CALIBRATION_TRANSFER.md) | Moving a model between instruments |
| [Monitoring](docs/MONITORING.md) | Drift, control charts, reference runs |
| [Plotting](docs/PLOTTING.md) | The `patworks.plot` gallery |

---

## Installation

PATworks requires **MATLAB R2026b**. Base MATLAB runs every serial algorithm and all interactive graphics.

| Option | How |
| --- | --- |
| **Source checkout** | Clone the repository, `cd` to its root in MATLAB and run `patworks.setup`. This adds only the folder that contains `+patworks` to the path and does not save it. |
| **Toolbox installer** | Download the `.mltbx` attached to a [release](https://github.com/JeppeHagedorn/patworks/releases), or run `buildtool package` to build one under `release/`; double-click it to install. |

Two optional toolboxes add features:

- **Parallel Computing Toolbox**: eligible cross-validation, search, bootstrap, VSN and deleted-case influence jobs run in parallel, capped at 6 workers. An existing pool is reused. Pass `NJobs=1` to force serial execution. See [`docs/PARALLEL_EXECUTION.md`](docs/PARALLEL_EXECUTION.md).
- **Statistics and Machine Learning Toolbox**: enables `compose.MatlabEstimator` (e.g. `fitrsvm` and ensembles), the MathWorks explanation bridges and the extra DoE design engines.

See [`docs/INSTALLATION.md`](docs/INSTALLATION.md) for release notes and earlier installers.

---

## Core contracts

1. **Samples in rows, variables in columns.** Numeric pipelines accept finite real matrices or `patworks.SpectralData`, which carries the axis, responses and sample table with the spectra ([Data](docs/DATA.md)). `patworks.datasets.loadStudy` still returns the bundled studies as numeric structs.
2. **One-based indexing everywhere.** Components, sample rows, spectral variable indices and default plot coordinates all count from 1.
3. **Fitted models are immutable values.** Transformers and estimators are MATLAB value classes, so always keep the returned object: `fitted = template.fit(X,y)` or `[Xt,fitted] = template.fitTransform(X)`.
4. **Split before learning.** Keep physical replicates and batches together (`Method="group"` or chronological forward windows). Centering, scaling, scatter correction, wavelength selection (`FoldPLSSelector`) and hyperparameter search all happen strictly inside training splits. Use [`nestedValidate`](docs/VALIDATION.md#estimate-the-error-of-a-tuned-model-nested-cv) to evaluate a whole tuning procedure, then refit separately for deployment.
5. **Different statistics answer different questions.** Calibration fit, cross-validated error, external RMSEP, inner-relation score correlation, Hotelling's T² and Q, permutation importance and analytical method precision are each reported separately.

---

## Capabilities

| Area | Highlights | Guides |
| --- | --- | --- |
| **Spectral preprocessing** | Baselines: `AirPLS`, `ArPLS`, `AsLS`, `SNIPBaseline`, `TopHatBaseline`, `IModPolyBaseline`, `BEADS`, polynomial, spline, rubberband and reference; measured backgrounds (`BackgroundFit`). Scatter and path length: `SNV`, `RNV`, `SubsetSNV`, `MSC`, `EMSC` (with learned interferents), `EISC`, `OPLEC`, `VSN`. Filters and derivatives: `SavGol`, `WhittakerFilter` (GCV/CV lambda), `PSplineSmoother`, `WaveletDenoiser`, `LOWESSSmoother`, `GaussianSmoother`, `HampelFilter`, `ModifiedSincFilter`, `NorrisWilliamsDerivative`, `SIMCADerivative`. Row normalizers and column scalers (`MeanCenter`, `GroupCenter`, `StandardScaler`, `ParetoScaler`, `PoissonScaler`, `VastScaler`, `BlockScaler` …). Clutter filters: `OSC`, `OPLSFilter`, `EPO`, `GLSW`. | [Preprocessing](docs/PREPROCESSING.md) |
| **Calibration transfer & alignment** | DS, PDS and double-window PDS, SST, CCA transfer, TOP, DOP, loading space standardization for temperature (LSS), Domain-Invariant PLS, piecewise spectral registration, `XAxisInterpolator` | [Calibration transfer](docs/CALIBRATION_TRANSFER.md) |
| **Regression & mixtures** | `PLS` (IKPLS/SIMPLS/DSPLS), `PCR`, `MLR`, `CLS`, `bayesianCLS`, `RobustPLS`, `HuberPLS`, `SPORT` and multi-block fusion, `SBC`, `PredictorEnvelope`, `SplitConformalRegressor`, `BiasCorrectedRegressor`; nonlinear `LocallyWeightedPLS`, `KernelPLS`, `RandomForest`, `GradientBoosting`, `KNN`; kernel models `SVR`, `GaussianProcess`, `LSSVM`; neural networks `MLP`, `CNN1D` (native, optional Deep Learning Toolbox backend) | [Models](docs/MODELS.md) · [Mixture & NAS](docs/MODELS.md#mixtures-cls-iot-mcr-and-net-analyte-signal) · [Uncertainty & fusion](docs/UNCERTAINTY.md) |
| **Classification & decomposition** | `PLSDA`, `SIMCA`, `SVMDA` (C/nu, Platt probabilities), `RandomForest`, `GradientBoosting`, `KNN`, `DiscriminantAnalysis`, neural `MLP` and `CNN1D`; `PCA`, `RobustPCA`, `SparsePCA`, `RotatedPCA`, `MCR`, `UMAP`, `TSNE`, `KernelPCA`, `Autoencoder`, `ConvAutoencoder` | [Models](docs/MODELS.md) |
| **Variable selection** | `VIPSelector`, `SRSelector`, `SPASelector`, `CARSSelector`, `CovSelSelector`, `RecursivePLSSelector`, `MCUVESelector`, `FoldPLSSelector`, `IntervalPLSSelector`; single- and multi-interval PLS; chance-adjusted `selectionStability` (`plsSelectionWorkflow` for a fast VIP/SR/coefficient selection) | [Model selection](docs/MODEL_SELECTION.md#select-variables-inside-the-folds) |
| **Validation & model selection** | Stratified, venetian-blind, contiguous, grouped, LOO and forward-batch splits; `plsPathSearch`, `gridSearch`, `randomSearch`, `screenPLS` and `screenPLSDA` with named stages and editable `screeningPlan` tables, `nestedValidate`; bootstrap CIs with simultaneous `sup-t` bands and JaB+ intervals; permutation tests (`plsCVWorkflow` for a fast PLS test); batched PLS1 resampling for LOO, repeated CV, bootstrap, MC-UVE, stability selection and permutation tests; `pairedModelComparison` and the paired `randomizationTest` for two models on the same held-out samples, `pairedClassifierComparison` (McNemar's test) for two classifiers; active reference-sample acquisition | [Validation](docs/VALIDATION.md) · [Model selection](docs/MODEL_SELECTION.md) · [Uncertainty](docs/UNCERTAINTY.md) · [Paired comparison](docs/PAIRED_MODEL_COMPARISON.md) |
| **Method performance & handoff** | `assessMethodPerformance` (repeatability, intermediate precision, reproducibility, linearity, sensitivity, system suitability), `methodPerformanceApp` for study tables from any method (for PATworks models, the Method performance view of `patworks.app.Validation`), and HTML/JSON/CSV/MAT report writers | [Uncertainty & method performance](docs/UNCERTAINTY.md) · [Validation reports](docs/VALIDATION_REPORTS.md) |
| **Diagnostics & explainability** | `PCAInspector`, `PLSInspector`, `PreprocessingInspector`, `ScreeningInspector`; interactive `patworks.app.Preprocessing` window (experimental, [Apps](docs/APPS.md)); linked `InfluenceExplorer`; Q/T² paths and contributions, Cook's distance, inner relations and workflow summaries as numbers without a GUI (`patworks.diagnostics`); permutation importance, Shapley values, PDP and ALE | [Diagnostics](docs/DIAGNOSTICS.md) · [Explainability](docs/EXPLAINABILITY.md) |
| **Monitoring & target detection** | `BatchMonitor`, EWMA/CUSUM `ResidualControlChart`, `kernelTwoSampleTest`, blend end point (`movingBlockSD`), process `variogram` with sampling-error variances, reference-run replay; iterative target detection, net analyte signal, streaming RX anomaly scoring | [Monitoring](docs/MONITORING.md) · [Kernel drift](docs/CALIBRATION_TRANSFER.md#check-whether-two-spectral-populations-differ) · [Target detection](docs/TARGET_DETECTION.md) |
| **DoE, multiway & spectral I/O** | Factorial, CCD, Box-Behnken and D-optimal designs, response surfaces, desirability, `asca`; `MultiwayPCA`, `PARAFAC`, `Tucker`, `NPLS`, `MLPCA`; readers for Bruker OPUS, Galactic SPC and JCAMP-DX files, tidy CSV/Excel tables (`readTable`), plus `importSpectra` | [DoE & ASCA](docs/DOE.md) · [Models](docs/MODELS.md) · [Data & readers](docs/DATA.md) |

For the full list of methods and which demos use each, see [`docs/METHODS_COVERAGE.md`](docs/METHODS_COVERAGE.md).

---

## Datasets, demos and Learn curriculum

Eight chemometric benchmark studies ship with the toolbox as plain numeric MAT files. Source, citation, terms and SHA-256 for each are recorded in [`studies/catalog.json`](+patworks/+datasets/data/studies/catalog.json).

| Study | Task | Contents |
| --- | --- | --- |
| `beer` | regression | Vis/NIR spectra of beer with original extract (°Plato) |
| `corn` | regression | Corn NIR on three instruments with four responses; calibration-transfer benchmark |
| `tablets` | regression | IDRC 2002 shootout: NIR transmission of pharmaceutical tablets on two spectrometers |
| `barley` | regression | NIR of milled barley across mutants and growth environments |
| `straw` | regression | Vis-NIR of wheat and barley straw from nine European sites |
| `glucose` | regression | Bioreactor spectra over five fermentation runs with glucose reference values. Group CV by `BatchID`. |
| `dorrit` | multiway | Fluorescence EEM mixtures |
| `iris` | classification | Fisher/Anderson Iris measurements |

```matlab
d = patworks.datasets.load("beer");      % SpectralData; d.role("calibration"), d.role("test")
```

See [Data](docs/DATA.md) for the roles and sample columns of each study.

The chemotools coffee FTIR and fermentation data are also included, with their own loaders: `loadCoffee`, `loadFermentationTrain` and `loadFermentationTest`.

- **Demos** ([`examples/`](examples/README.md)): one runnable script per method or workflow, listed in `demoSupport.registeredDemos` and run together by `runDemos`. Good starting points are `demoPlotGallery`, `demoPATDevelopment`, `demoPipelineTuning`, `demoBootstrapWorkflows`, `demoOutlierDiagnostics` and `demoMethodPerformance`.
- **Learn curriculum** ([`examples/learn/`](examples/learn/README.md)): plain-text Live Scripts that each answer one chemometric question on bundled data — preprocessing, PLS calibration, validation design, model selection and tuning, diagnostics, uncertainty, calibration transfer (with and without standards), calibration-free mixtures, robust calibration, explanation and embeddings, monitoring, multiway models, DoE, and documenting a model with a report.

---

## Visual style

`patworks.plot` has one function per question, each drawing one figure and returning the plotted numbers ([Plotting](docs/PLOTTING.md)). All plots, inspectors, apps and HTML reports share one visual grammar ([`docs/VISUAL_STYLE.md`](docs/VISUAL_STYLE.md)):

- **Viridis** for continuous values and **Tableau 10** for categories. Train, test and validation sets always appear as blue circles, orange squares and green triangles. Coral red (`#E15759`) is reserved for statistical limits and excluded spectral regions. Palettes are applied per figure, and `groot` defaults are never changed.
- **Spectroscopy-first layouts**: wide figures, tight wavelength limits, padded peak clearance and Helvetica 14 pt.
- **Figures of merit on the plot**: `#LVs`, `RMSEC`/`RMSECV`/`RMSEP`, `R²`, `Bias` and per-component explained variance.
- **R2026b interactivity**: informative data tips, clickable legends, zoom-safe regions and limit lines, and linked selection across views.

---

## Testing and building

From the repository root:

```matlab
patworks.setup
runPATworksTests      % unit and reference test suite
buildtool             % code analysis -> test discovery -> tests -> coverage
buildtool package     % also builds a versioned .mltbx under release/
```

CI runs the same gates on every push and pull request ([`.github/workflows/matlab.yml`](https://github.com/JeppeHagedorn/patworks/blob/main/.github/workflows/matlab.yml)). It needs a `MLM_LICENSE_TOKEN` repository secret. See [`docs/CI.md`](docs/CI.md) and [`docs/history/RELEASE.md`](docs/history/RELEASE.md).

For AI-assisted work, start with [`skills/patworks-matlab/SKILL.md`](skills/patworks-matlab/SKILL.md), [`SKILLS.md`](SKILLS.md), and for development with Claude Code [`CLAUDE.md`](https://github.com/JeppeHagedorn/patworks/blob/main/CLAUDE.md).

---

## Repository layout

| Path | Contents |
| --- | --- |
| `+patworks/` | The toolbox package (`preprocessing`, `regression`, `classification`, `decomposition`, `modelSelection`, `validation`, `plotting`, `inspector`, …) |
| `examples/` | Runnable demos and the `learn/` Live Script curriculum |
| `tests/` | MATLAB unit, reference and contract tests; reference fixtures; Python tooling tests |
| `docs/` | Task guides ([index](docs/README.md)), design notes, `history/` release records and `branding/` assets |
| `buildUtilities/`, `buildfile.m` | `buildtool` tasks and the toolbox packaging manifest |
| `tools/` | Benchmarking, auditing and packaging helpers |
| `skills/` | Agent skill for writing PATworks code |

---

## Provenance and licensing

PATworks' own code is released under the [MIT License](LICENSE). It began as a port of [paucablop/chemotools](https://github.com/paucablop/chemotools) (commit `d6e26c5`, MIT, © Pau Cabaneros); that copyright notice is kept in [`LICENSE`](LICENSE).

Some adapted components keep their original terms: IKPLS (Apache-2.0) and the CC0 viridis-family colormap tables. The robust estimators behind `RobustPCA` and `RobustPLS` are native implementations written from the published papers and are covered by the MIT grant. Each bundled dataset keeps the credit and terms recorded in its catalog entry. See the *Components under other terms* section of [`LICENSE`](LICENSE), and [`third_party/`](third_party) for the full upstream licences and provenance notices ([public studies](third_party/PUBLIC_STUDIES_NOTICE.md), [KU lineage](third_party/KU_PROVENANCE_NOTICE.md), [colormaps](third_party/COLORMAPS_NOTICE.txt)).

<p align="right"><img src="docs/branding/spectral-mark-v2.png" alt="" width="40"></p>
