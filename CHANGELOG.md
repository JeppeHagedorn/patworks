# Changelog

All notable changes to **PATworks** are documented in this file.

## [Unreleased]

### Added
- `patworks.SpectralData`: spectra with axis, responses and a sample-metadata table; `rows`, `role`, `where`, `window`, `select`, `withX`. Transformers, `Pipeline` and `PLS` accept it (responses and axis taken from the data; preprocessing returns `SpectralData`, projections return scores).
- `patworks.plot`: one-call plots that read axis, units, responses and sample metadata from `SpectralData` and fitted models, draw one figure each (or into `Parent=ax`), and return a standard `patworks.plot.Plot` (`Figure`, `Axes`, `Graphics`, `Data`, `Info`, `save`). Functions: data `spectra`, `preprocessing`, `correlation`, `splits`; models `scores`, `loadings`, `scree`, `cvCurve`, `coefficients`, `importance`, `innerRelation`, `regions`, `screening`, `bootstrap`; prediction `predicted` (RMSE, SEP, bias, R², slope, Syx), `residuals`, `blandAltman`, `intervals`, `trajectory` (with EWMA/CUSUM/Shewhart charts), `comparison`; diagnostics `outlierMap`, `distances`, `contributions`; `transfer`, `confusion`, `classScores`, `designSpace`, `multiwayLoadings`. `predicted`, `residuals` and `blandAltman` also take precomputed predictions (e.g. out-of-fold, `Predictions={[], cv.OutOfFoldPredictions}` for RMSECV). Metrics are written as a small transparent card (at most four lines) in the emptiest corner and are also returned in `Info`.
- Every spectral estimator entry point (`fit`, `predict`, `transform`, `fitTransform`, `score`, `diagnostics`, `predictProba`, `decisionFunction`, `fitPredict`, `predictInterval`, `compare`) of the regression, classification, decomposition, outlier, monitoring, `MatlabEstimator`, `FittedImputer`, `MetadataFunctionTransformer`, `MLPCA` and matrix-mode `NPLS` classes accepts `SpectralData`. Responses are optional positional inputs there (taken from the data); `score` raises `patworks:MissingResponses` when neither is given.
- `patworks.datasets.load(name)` returns a study as `SpectralData` with `Role`, `Instrument`, `Batch` and similar columns; `loadStudy` still returns the struct.
- `reportPATworksTests` runs the suite without input prompts or stopping on failure and writes a compact summary to `artifacts/test-report.txt` (`Name=` filters tests). Intended for MATLAB Online and other interactive sessions.
- `PATWORKS_DEMO_STEPS` environment variable (`"echo"` or `"off"`) overrides `demoSupport.defaultStepMode` so demo walkthroughs do not pause outside `-batch`.

### Changed
- Repository moved to standard SHA-1 Git (history converted; commit IDs changed) so MATLAB Online and standard CI tooling can clone it.
- **Python parity dropped.** Augmentation draws from MATLAB `RandStream` ("mt19937ar") instead of a bit-exact NumPy `RandomState` translation; seeded results differ from earlier versions. `getRandomState` now returns `struct(Generator="mt19937ar", State=...)`. Poisson noise uses Knuth's method below rate 10 and Hormann's PTRS above.
- Histogram bin rules live in `plotting.internal.histogramCounts`; the "stone" rule is a direct least-squares cross-validation implementation (Rudemo 1982; Stone 1984).
- Colormap tables reduced to the CC0 viridis, plasma, inferno and magma maps plus built-in tab10/vega10/shap. Matplotlib's named-colour catalogue was replaced by the 148 W3C CSS colour names (`cssColorTable`); `tab:<name>`, `C0`–`C9`, hex codes and MATLAB colour codes still work.
- Feature selection by `TopK` treats scores within rounding of each other as ties and keeps column order.
- CI skips the MATLAB jobs with a notice when no `MLM_LICENSE_TOKEN` secret is configured.
- `preprocessing.VSN` reimplemented from Rabatel et al. (2020) with new internal kernels (`fitVariableSorting`, `variableSortingConsensus`, `applyVariableSorting`, `variableSortingBasis`); public options, properties and error IDs are unchanged, but seeded weights and pair plans differ from earlier versions.
- Claude Code setup: `CLAUDE.md`, `.claude/skills/patworks-dev`, path-scoped `.claude/rules/`.
- `RobustPCA` (ROBPCA) and `RobustPLS` (RSIMPLS) now run on a clean-room native implementation written from the published papers (Rousseeuw & Van Driessen 1999; Croux & Haesbroeck 1999; Hubert, Rousseeuw & Vanden Branden 2005; Hubert & Vanden Branden 2003; de Jong 1993; Rousseeuw et al. 2004) in the new internal package `patworks.internal.robust` (`uniMCD`, `fastMCD`, `robpca`, `rsimpls`, rank-aware `mahalanobis`, chi-square/normal helpers). Public properties, options and error IDs are unchanged; fitted numbers differ from earlier releases. ROBPCA now uses the paper's subset size `max(floor(Alpha*n), floor((n+k+1)/2))`, internal reweighting uses the fixed .975 convention (`Cutoff` sets the diagnostic cutoffs), RobustPLS reports `"requested-components"` for complete fits, `Execution.Backend` is `"native-robpca"`/`"native-rsimpls"`, and the former 50,000-row size limit is gone (FAST-MCD subsamples its first stage above 1,500 rows). The whole project is now under the MIT licence.
- New `tests/RobustCoreTest.m` for the robust kernels.
- `NPLS` now runs on a clean-room native implementation written from Bro (1996), de Jong (1998) and Bro, Smilde & de Jong (2001) (internal `fitMultilinearPLS`, `fitMultilinearCore`, replacing `nplsFit`/`nplsRankOne`); public properties, options and error IDs are unchanged, `Execution.Backend` is `"native-multilinear-pls"`, a complete fit reports `"component-limit"`, early stops report `"no-predictive-covariance"`/`"dependent-scores"`, and fitted numbers can differ from earlier releases.
- `MLPCA` now runs on a clean-room native implementation of the independent-error case written from the published papers (Wentzell et al. 1997; Andrews & Wentzell 1997): new internal kernels `fitWeightedPCA`, `solveWeightedRows`, `projectWeightedRows`, `groupUncertaintyPatterns`, `checkUncertainMatrix`, `weightedSumOfSquares` and `planWeightedSolves` replace `mlpcaALS`/`mlpcaInput`/`mlpcaProject`/`mlpcaWeights`. Public properties, options and documented error IDs are unchanged (invalid data matrices raise `patworks:multiway:MLPCAData`); heterogeneous fits can differ from earlier releases at convergence level, `TerminationReason` values are `"uniform-uncertainty-SVD"`, `"relative-objective"`, `"zero-residual"`, `"maximum-iterations"` and `"nonmonotone-update"`, and `NJobs="auto"` stays serial for small fits.

### Removed
- The `wineregion` study (redistribution terms unverified) with `demoWineRegionTuning`, the `wineClassification` and `wineExplainability` Learn sheets and their helper; the curriculum now has 18 sheets.
- Credits: `glucose` is the repository owner's own data.
- An example built on internal data, the PLS_Toolbox catalogue auditor (`tools/auditPLSToolbox.py`), the unused `multiway.internal.vendorScope`, and references to internal tools; vendor timing comparisons removed from `docs/PERFORMANCE.md`.
- The previous robust-estimator port (`patworks.internal.robustlibra`) and its non-commercial third-party notice; `LICENSE`, `README.md`, `CONTRIBUTING.md`, `docs/ROBUST_MODELS.md` and `third_party/KU_PROVENANCE_NOTICE.md` no longer list non-commercial components.

## [0.18.0] - 2026-12-02

### Added
- **Combinatorial Pipeline Screening Engine, Pareto Ratio Plot & Inspector:**
  - `patworks.modelSelection.stepGrid` & `intervalSteps` — expand arbitrary PATworks preprocessing and variable-selection constructors over parameter sweeps while automatically pruning invalid or degenerate parameter tuples.
  - `patworks.modelSelection.screenPLS` & `reconstructScreenedPipeline` — prefix-tree combinatorial screening with zero-leakage hoisting of row-stateless prefixes, shared fold-local subtree traversal, vectorized IKPLS calibration + CV component paths (`RMSEC`, `RMSECV`, `RMSECV / RMSEC`, `SEPCV`, `SyxCV`, `SlopeCV`), and on-demand pipeline reconstruction.
  - `patworks.plotting.ScreeningRatioPlot` & `patworks.inspector.ScreeningInspector` — Barry Wise / Diviner `RMSECV` vs. `RMSECV / RMSEC` Pareto explorer and 3-panel interactive consensus inspector (`demoPipelineScreening`).
- **First-Class `SEP`, `Syx`, and `Slope` Reporting:**
  - Added standalone `patworks.metrics.sep`, `syx`, and `slope` functions, enriched `regressionStatistics`, `pairedModelComparison`, regressor/pipeline `.diagnostics()`, `PLSInspector`, `PredictedVsActualPlot`, `summarizeWorkflow`, and HTML validation reports.
- **Full `ProcessPool` Multi-Core Scaling & Hybrid CPU Scheduling:**
  - Uncapped `parallelPlan` and `parallelWorkerLimit` so warm `Processes`/`Threads` pools and explicit `NJobs > 6` / `Pool="processes"` requests scale across all cluster workers (e.g., 20 workers in R2026b), added `poolConstant` (`parallel.pool.Constant`) zero-IPC data sharing, and added Longest-Processing-Time-First (`candidateTaskOrder`) scheduling.
- **New Bundled Public Studies & End-to-End Plain-Text R2026b Live Script:**
  - Added `"tablets"` (IDRC 2002 Chambersburg NIR Shootout: 195 Cal, 460 Test on Master & Slave spectrometers, 40 paired transfer standards, $\pm 1.3\text{ mg}$ ref precision), `"barley"`, `"straw"`, and `"glucose"` to `patworks.datasets.loadStudy` with full provenance in `third_party/PUBLIC_STUDIES_NOTICE.md`.
  - Added `examples/tabletsChemometricWalkthrough.m` — executed plain-text R2026b Live Script with inline figures walking from raw/SNV inspection and `PCA`/`SparsePCA` through `PLSInspector`, 3-way outlier triage, variable selection, 29,280-model screening, bootstrap CIs, 460-tablet `RMSEP` ratio overlay, and cross-instrument calibration transfer.

### Changed & Optimized
- **Core Codebase `chemotools`-Style Succinctness & Readability Refactoring:** Streamlined numerical, preprocessing, decomposition, selection, and validation classes across `+patworks` while preserving `<= 1e-13` IEEE-754 numerical parity and exact discrete index selection.
- **Unified 18-Package Architecture & Canonical Naming Clean Cut:**
  - Consolidated all spectral baselines, scatter corrections, smoothers, derivatives, scalers, normalizers, intensity conversions, range/index selectors, and clutter filters into `patworks.preprocessing.*` (50 public members).
  - Unified smoothing and derivative Savitzky-Golay filtering into `patworks.preprocessing.SavGol(Window=..., PolyOrder=..., Derivative=..., PaddingMode=...)`, standardized `Window` and `PaddingMode` across filters, and standardized `MaxIterations` on `AirPLS`, `ArPLS`, and `AsLS`.
  - Separated row-wise normalizers (`SNV`, `RNV`, `SubsetSNV`, `MSC`, `EMSC`, `VSN`, `VectorNormalizer`, `RangeNormalizer`, `BandNormalizer`, `PeakNormalizer`, `PQN`, `CenteredVectorNormalizer`) from column-wise scalers (`MeanCenter`, `GroupCenter`, `StandardScaler`, `ParetoScaler`, `PoissonScaler`, `VastScaler`, `MinMaxScaler`, `BlockScaler`, `FeatureModeScaler`), alongside `OSC`, `OPLSFilter`, `DirectOrthogonalization`, `EPO`, `GLSW`, `RangeSelector`, `IndexSelector`, and `IntensityConverter`.
  - Reorganized latent projections and curve resolution under `patworks.decomposition.*` (`PCA`, `RobustPCA`, `SparsePCA`, `RotatedPCA`, `RotatedPredictor`, `orthomax`, `MCR`, `TSNE`, `UMAP`) and `patworks.multiway.MultiwayPCA`, wavelength selectors under `patworks.featureSelection.*` (`VIPSelector`, `SRSelector`, `SPASelector`, `CARSSelector`, `CovSelSelector`, `FoldPLSSelector`, `MCUVESelector`, `RecursivePLSSelector`), flattened `patworks.adaptation.*` (`addOffset`, `divideByReference`, `scaleByFactor`, `subtractReference`, `checkMetadataFunction`), and moved `MatlabEstimator` to `patworks.compose`, `importSpectra`/`FeatureSchema` to `patworks.io`, and HTML/JSON report writers to `patworks.validation`.
  - Renamed core regression/inspection classes (`PLS`, `SBC`, `SPORT`, `PLSInspector`), harmonized `SampleWeights` on `score(...)` and `NumBootstraps` on resampling/statistics APIs, and removed Python-style trailing underscores (`_`) from all public MATLAB properties.
- **3-Way Cross-Platform Performance & Parity Benchmarks (`docs/PERFORMANCE.md`):** Verified **`3.63×` overall geometric-mean speedup** vs Python `chemotools 0.5.0 + scikit-learn 1.9.1` (86 matched workloads) and **`12.26×` overall geometric-mean speedup** vs `PLS_Toolbox 9.6` (79 matched workloads), including `3.23×` / `36.15×` single-spectrum online inference speedups and `8.37×` / `28.96×` core modeling, CV, selection, classification & multiway speedups.

## [0.17.0] - 2026-12-01

### Added
- **Monte Carlo & Bayesian Inference Suite:**
  - `patworks.regression.bayesianCLS` — constrained simplex (Bayesian IOT), nonnegative, and unconstrained mixture unmixing on $O(K^2)$ sufficient statistics with polynomial baseline projection and multi-chain `ESS` / split-$\hat{R}$ diagnostics (`patworks.internal.mcmcDiagnostics`, `patworks.internal.mcStreams`).
  - `patworks.doe.designSpaceMC` & `patworks.plotting.plotDesignSpace` — exact Bayesian/fiducial OLS posterior simulation for joint multi-CQA ICH Q8 Design Space compliance maps.
  - `patworks.validation.propagateSpectralUncertainty` — batched BLAS propagation and variance decomposition of detector noise, wavelength registration shift, additive baseline drift, and multiplicative pathlength variation through any fitted `Pipeline`.
  - `patworks.outliers.mccvOutlierMap` & `patworks.plotting.plotMCCVOutliers` — group-aware Monte Carlo cross-validation Mean–SD outlier triage maps.
  - Expanded `patworks.modelSelection.bootstrapPLS`, `bootstrapPCA`, and `patworks.plotting.plotBootstrapCI` with `"wild-rademacher"`, `"wild-mammen"`, and `"moving-block"` resampling, `QueryX` Jackknife+-after-Bootstrap locally adaptive prediction intervals, and zero-extra-fit simultaneous studentized `sup-t` confidence bands (`BandType="simultaneous"`).
- **Direct-Scores / SIMPLS Solvers & Linked 3-Way Outlier Triage:**
  - Native de Jong `"simpls"` and Andersson `"dspls"` orthonormal-score algorithms in `patworks.regression.PLS` (`Algorithm=1|2|"ikpls1"|"ikpls2"|"simpls"|"dspls"`).
  - `"direct-scores"` scaling mode (`||t_cal|| = 1`, slope $= \sqrt{\text{SSQ}_Y}$) and `ShareYLim` support in `patworks.inspector.plsInnerRelations`, `patworks.plotting.InnerRelationsPlot`, and `PLSInspector`.
  - Interactive 2-D bubble and 3-D (`Reduced T² × Reduced Q × Normalized Cook's D`) `patworks.plotting.OutlierTriagePlot` and `PLSInspector.createOutlierTriagePlot`, synchronized with `SelectionLink`.
- **Agent-Native Inspection, Skills & IDE Support:**
  - `patworks.inspector.summarizeWorkflow` — single-call JSON-ready workflow and chemometric guardrail auditor.
  - Portable workflow intricacies reference (`skills/patworks-matlab/references/chemometrics-intricacies.md`), `"montecarlo"` and `"triage"` executable skill recipes, repository contributor skill (`.github/skills/patworks-dev-r2026b/SKILL.md`), file-scoped instructions (`.github/instructions/`), `functionSignatures.json`, and `demos.xml`.

### Changed & Optimized
- **R2026b Visual & Interactive Harmonization:** Unified all `BasePlot` classes, interactive explorers, UI apps, and HTML reports around **Viridis** (continuous) + **Modern Tableau 10 (`tab10`)** (categorical, `#E15759` coral-red thresholds), `Helvetica` `14 pt` typography, wide spectral aspect ratios (`XLimitMethod="tight"`), 1-based MATLAB coordinates, hover DataTips, clickable legends, zoom-persistent `xregion`/`yregion`/`xline`/`yline`, and chemometric model-spec callout cards (`#LVs`, `RMSEC`/`RMSECV`/`RMSEP`, `R²`, `Bias`).
- **Profiler-Guided Speedups (Preserving `<= 1e-14` Numerical Parity):**
  - `fitIKPLS` (`15.5×` Alg 1, `2.4×` Alg 2), `intervalPLSSearch` (`13.1×`), `HampelFilter` (`11.4×`), `SpectraPlot` (`9.9×` per spectrum at scale), `SPASelector` (`8.5×`), `kernelTwoSampleTest` (`8.4×`), `CovSelSelector` (`6.8×`), `multiIntervalPLSSearch` (`6.4×`), `HuberPLS` (`4.45×`), `PARAFAC` (`3.3×`), `plsPathSearch` (`2.65×`), and `MLPCA` (`2.1×` via R2026b `pagemtimes`/`pagemldivide`).
- **Simplified Architecture:** Raised minimum MATLAB release to `R2026b`, flattened internal bootstrap helpers under `+patworks/+modelSelection/+internal/`, renamed `demoSubspaceAndBootstrap`.
