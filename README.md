<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/branding/patworks-logo-v1-dark.png">
    <img src="docs/branding/patworks-logo-v1.png" alt="PATworks — chemometrics &amp; process analytics for MATLAB" width="560">
  </picture>
</p>

<p align="center">
  <img alt="MATLAB R2026b" src="https://img.shields.io/badge/MATLAB-R2026b-E16737">
  <img alt="Version 0.18.0" src="https://img.shields.io/badge/version-0.18.0-4E79A7">
  <img alt="Dependencies: base MATLAB" src="https://img.shields.io/badge/dependencies-base%20MATLAB-59A14F">
  <a href="LICENSE"><img alt="License: MIT with third-party exceptions" src="https://img.shields.io/badge/license-MIT%20%2B%20exceptions-79706E"></a>
</p>

**PATworks** is a native MATLAB toolbox for chemometrics in process analytical technology (PAT). It covers spectral preprocessing, latent-variable regression and classification, model selection without data leakage, analytical method performance, process monitoring and interactive model diagnostics.

It started as a faithful MATLAB port of Pau Cabaneros's Python library [`chemotools`](https://github.com/paucablop/chemotools/tree/d6e26c5bd5e652722e74d242021f8b327de34599). It has since grown into a broader toolkit: multiway models, calibration transfer, variable selection, design of experiments, target detection and validation reporting. It has **no vendor runtime dependencies**: no PLS_Toolbox, no `DataSet` class and no Python engine.

---

## Contents

- [Quick start](#quick-start)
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
patworks.setup
beer = patworks.datasets.loadStudy("beer");

pipeline = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=3,Scale=false)});
fitted = pipeline.fit(beer.X,beer.y);
yhat   = fitted.predict(beer.XTest);
rmsep  = patworks.metrics.rmse(beer.yTest,yhat)
```

Open the fitted pipeline in an interactive inspector. It shows publication-style plots and reports the usual figures of merit (`#LVs`, `RMSEC`, `RMSEP`, `R²`, `Bias`):

```matlab
inspector = patworks.inspector.PLSInspector( ...
    fitted,beer.X,beer.y,XTest=beer.XTest,YTest=beer.yTest,XAxis=beer.Axis);
figs = inspector.inspect(["train","test"]);
```

Cross-validate the whole pipeline. Preprocessing is refit inside every training fold:

```matlab
splits = patworks.modelSelection.makeSplits(size(beer.X,1),NumFolds=5,Seed=42);
cv = patworks.modelSelection.crossValidate(pipeline,beer.X,beer.y, ...
    Splits=splits,Scoring="rmse");
yhatCV = cv.OutOfFoldPredictions;
```

For a full worked PAT calibration, read the [PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md) or run `demoPATDevelopment`. It goes from deciding the reportable units and splitting by future lots, through model selection and selectivity review, to handoff.

---

## Installation

PATworks requires **MATLAB R2026b**. Base MATLAB runs every serial algorithm and all interactive graphics.

| Option | How |
| --- | --- |
| **Source checkout** | Clone the repository, `cd` to its root in MATLAB and run `patworks.setup`. This adds only the folder that contains `+patworks` to the path and does not save it. |
| **Toolbox installer** | Run `buildtool package` to produce a versioned `.mltbx` under `release/`, then double-click it to install. |

Two optional toolboxes add features:

- **Parallel Computing Toolbox**: eligible cross-validation, search, bootstrap, VSN and deleted-case influence jobs run in parallel, capped at 6 workers. An existing pool is reused. Pass `NJobs=1` to force serial execution. See [`docs/PARALLEL_EXECUTION.md`](docs/PARALLEL_EXECUTION.md).
- **Statistics and Machine Learning Toolbox**: enables `compose.MatlabEstimator` (e.g. `fitrsvm` and ensembles), the MathWorks explanation bridges and the extra DoE design engines.

See [`docs/INSTALLATION.md`](docs/INSTALLATION.md) for release notes and earlier installers.

---

## Core contracts

1. **Samples in rows, variables in columns.** Numeric pipelines accept finite real matrices. Dataset loaders return tables by default where documented. Pass `Output="matrix"` to get matrices, or use `patworks.datasets.loadStudy` for the bundled numeric study structs.
2. **One-based indexing everywhere.** Components, sample rows, spectral variable indices and default plot coordinates all count from 1.
3. **Fitted models are immutable values.** Transformers and estimators are MATLAB value classes, so always keep the returned object: `fitted = template.fit(X,y)` or `[Xt,fitted] = template.fitTransform(X)`.
4. **Split before learning.** Keep physical replicates and batches together (`Method="group"` or chronological forward windows). Centering, scaling, scatter correction, wavelength selection (`FoldPLSSelector`) and hyperparameter search all happen strictly inside training splits. Use [`nestedValidate`](docs/NESTED_CV.md) to evaluate a whole tuning procedure, then refit separately for deployment.
5. **Different statistics answer different questions.** Calibration fit, cross-validated error, external RMSEP, inner-relation score correlation, Hotelling's T² and Q, permutation importance and analytical method precision are each reported separately.

---

## Capabilities

| Area | Highlights | Guides |
| --- | --- | --- |
| **Spectral preprocessing** | Baselines: `AirPLS`, `ArPLS`, `AsLS`, polynomial, spline, rubberband and reference. Scatter correction: `SNV`, `RNV`, `SubsetSNV`, `MSC`, `EMSC`, `VSN`. Filters and derivatives: `SavGol`, `WhittakerFilter`, `HampelFilter`, `ModifiedSincFilter`, `NorrisWilliamsDerivative`, `SIMCADerivative`. Row normalizers and column scalers (`MeanCenter`, `GroupCenter`, `StandardScaler`, `ParetoScaler`, `PoissonScaler`, `VastScaler`, `BlockScaler` …). Clutter filters: `OSC`, `OPLSFilter`, `EPO`, `GLSW`. | [Centering & scaling](docs/CENTERING_SCALING.md) · [VSN](docs/VSN.md) · [Normalization QC](docs/NORMALIZATION_REPORT.md) · [Local preprocessing](docs/LOCAL_SPECTRAL_PREPROCESSING.md) |
| **Calibration transfer & alignment** | DS, PDS and double-window PDS, SST, CCA transfer, TOP, DOP, Domain-Invariant PLS, piecewise spectral registration, `XAxisInterpolator` | [Calibration transfer](docs/CALIBRATION_TRANSFER.md) · [Domain-invariant PLS](docs/DOMAIN_INVARIANT_PLS.md) |
| **Regression & mixtures** | `PLS` (IKPLS/SIMPLS/DSPLS), `PCR`, `MLR`, `CLS`, `bayesianCLS`, `RobustPLS`, `HuberPLS`, `SPORT` and multi-block fusion, `SBC`, `PredictorEnvelope`, `SplitConformalRegressor`, `BiasCorrectedRegressor` | [Native models](docs/NATIVE_MODELS.md) · [Robust models](docs/ROBUST_MODELS.md) · [SPORT](docs/SPORT.md) · [Mixture & NAS](docs/MIXTURE_SELECTIVITY.md) · [Uncertainty & fusion](docs/UNCERTAINTY_AND_FUSION.md) |
| **Classification & decomposition** | `PLSDA`, `SIMCA`, `SVMDA`; `PCA`, `RobustPCA`, `SparsePCA`, `RotatedPCA`, `MCR`, `UMAP`, `TSNE` | [Native models](docs/NATIVE_MODELS.md) |
| **Variable selection** | `VIPSelector`, `SRSelector`, `SPASelector`, `CARSSelector`, `CovSelSelector`, `RecursivePLSSelector`, `MCUVESelector`, `FoldPLSSelector`; single- and multi-interval PLS; chance-adjusted `selectionStability` | [Fold selection](docs/FOLD_SELECTION.md) · [CARS](docs/CARS.md) · [CovSel](docs/COVSEL.md) · [Multi-interval PLS](docs/MULTI_INTERVAL_SELECTION.md) |
| **Validation & model selection** | Stratified, venetian-blind, contiguous, grouped, LOO and forward-batch splits; `plsPathSearch`, `gridSearch`, `randomSearch`, `screenPLS`, `nestedValidate`; bootstrap CIs with simultaneous `sup-t` bands and JaB+ intervals; `pairedModelComparison`; active reference-sample acquisition | [Cross-validation](docs/CROSS_VALIDATION.md) · [Model selection](docs/MODEL_SELECTION.md) · [Nested CV](docs/NESTED_CV.md) · [Bootstrap](docs/BOOTSTRAP.md) · [Paired comparison](docs/PAIRED_MODEL_COMPARISON.md) |
| **Method performance & handoff** | `assessMethodPerformance` (repeatability, intermediate precision, reproducibility, linearity, sensitivity, system suitability), `methodPerformanceApp`, and HTML/JSON/CSV/MAT report writers | [Method performance](docs/METHOD_PERFORMANCE.md) · [Regression statistics](docs/REGRESSION_STATISTICS.md) · [Validation reports](docs/VALIDATION_REPORTS.md) |
| **Diagnostics & explainability** | `PCAInspector`, `PLSInspector`, `PreprocessingInspector`, `ScreeningInspector`; linked `InfluenceExplorer`, Q/T² paths, Cook's distance, inner relations; permutation importance, Shapley values, PDP and ALE | [Outliers](docs/OUTLIER_DIAGNOSTICS.md) · [Influence explorer](docs/INFLUENCE_EXPLORER.md) · [Inner relations](docs/INNER_RELATIONS.md) · [Explainability](docs/EXPLAINABILITY.md) |
| **Monitoring & target detection** | `BatchMonitor`, EWMA/CUSUM `ResidualControlChart`, `kernelTwoSampleTest`, reference-run replay; iterative target detection, net analyte signal, streaming RX anomaly scoring | [Monitoring](docs/STABILITY_AND_MONITORING.md) · [Kernel drift](docs/KERNEL_DRIFT.md) · [Reference run](docs/REFERENCE_RUN.md) · [Target detection](docs/TARGET_DETECTION.md) |
| **DoE, multiway & spectral I/O** | Factorial, CCD, Box-Behnken and D-optimal designs, response surfaces, desirability, `asca`; `MultiwayPCA`, `PARAFAC`, `Tucker`, `NPLS`, `MLPCA`; readers for Bruker OPUS and Galactic SPC files, plus `importSpectra` | [DoE & ASCA](docs/DOE.md) · [Multiway](docs/DEEPER_MODELS.md) · [N-PLS](docs/NPLS.md) · [MLPCA](docs/MLPCA.md) · [Spectral readers](docs/SPECTRAL_READERS.md) |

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
beer = patworks.datasets.loadStudy("beer");
```

The chemotools coffee FTIR and fermentation data are also included, with their own loaders: `loadCoffee`, `loadFermentationTrain` and `loadFermentationTest`.

- **Demos** ([`examples/`](examples/README.md)): 78 runnable scripts. Good starting points are `demoPlotGallery`, `demoPATDevelopment`, `demoPipelineTuning`, `demoBootstrapWorkflows`, `demoOutlierDiagnostics` and `demoMethodPerformance`.
- **Learn curriculum** ([`examples/learn/`](examples/learn/README.md)): 18 guided Live Scripts. They cover preprocessing, PLS calibration, inner relations, influence diagnostics, interval selection, prediction intervals, calibration transfer, GLSW, multiblock fusion, classification, monitoring, PARAFAC/N-PLS and DoE. Do not put `examples/learn/source` on the path at the same time as `examples/learn`.

---

## Visual style

All plots, inspectors, apps and HTML reports share one visual grammar ([`docs/VISUAL_STYLE.md`](docs/VISUAL_STYLE.md)):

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

CI runs the same gates on every push and pull request ([`.github/workflows/matlab.yml`](.github/workflows/matlab.yml)). It needs a `MLM_LICENSE_TOKEN` repository secret. See [`docs/CI.md`](docs/CI.md) and [`docs/RELEASE.md`](docs/RELEASE.md).

For AI-assisted work, start with [`skills/patworks-matlab/SKILL.md`](skills/patworks-matlab/SKILL.md), [`SKILLS.md`](SKILLS.md), and for development with Claude Code [`CLAUDE.md`](CLAUDE.md).

---

## Repository layout

| Path | Contents |
| --- | --- |
| `+patworks/` | The toolbox package (`preprocessing`, `regression`, `classification`, `decomposition`, `modelSelection`, `validation`, `plotting`, `inspector`, …) |
| `examples/` | Runnable demos and the `learn/` Live Script curriculum |
| `tests/` | MATLAB unit, reference and contract tests; reference fixtures; Python tooling tests |
| `docs/` | Method guides, design notes, release records and `branding/` assets |
| `buildUtilities/`, `buildfile.m` | `buildtool` tasks and the toolbox packaging manifest |
| `tools/` | Benchmarking, auditing and packaging helpers |
| `skills/` | Agent skill for writing PATworks code |

---

## Provenance and licensing

PATworks' own code is released under the [MIT License](LICENSE). It began as a port of [paucablop/chemotools](https://github.com/paucablop/chemotools) (commit `d6e26c5`, MIT, © Pau Cabaneros); that copyright notice is kept in [`LICENSE`](LICENSE).

Some adapted components keep their original terms: IKPLS (Apache-2.0) and the CC0 viridis-family colormap tables. The robust estimators behind `RobustPCA` and `RobustPLS` are native implementations written from the published papers and are covered by the MIT grant. Each bundled dataset keeps the credit and terms recorded in its catalog entry. See the *Components under other terms* section of [`LICENSE`](LICENSE), and [`third_party/`](third_party) for the full upstream licences and provenance notices ([public studies](third_party/PUBLIC_STUDIES_NOTICE.md), [KU lineage](third_party/KU_PROVENANCE_NOTICE.md), [colormaps](third_party/COLORMAPS_NOTICE.txt)).

<p align="right"><img src="docs/branding/spectral-mark-v2.png" alt="" width="40"></p>
