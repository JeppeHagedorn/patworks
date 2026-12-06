# PATworks public API consistency audit (main @ fcd7ae0, 6 Dec 2026)

Scope: 321 public `.m` files under `+patworks` (excluding `+internal`). Parsed
with a small parser script (not committed):
2,014 `arguments` entries (name-value options with default and validator),
1,409 error-ID literals, 1,419 class properties. Call-site counts come from
`count.py`/grep over `tests/ examples/ docs/ skills/`; they are single-line
matches, so treat them as **lower bounds** (multi-line calls are missed).

Classification used below:
- **NB** non-breaking: add an alias (option or Dependent property), widen a
  validator, add result fields, rename something not yet released, or change an
  error ID no test asserts.
- **B** breaking: rename/remove a released public option, property, result
  field or asserted error ID.
- **FREE**: the API was added in `[Unreleased]` (SpectralData, `plot.*`,
  `report.*`, `datasets.load`, PACLS, TOP/DOP/CCT, the PDS options, the
  preprocessing `Units` option — confirmed from the first commit's file list
  and CHANGELOG). Renaming these now costs only in-repo call sites.

What is already consistent (no action): `NJobs="auto"` (41 files, one
validator, no `Parallel`/`UseParallel`); `Visible` name (60 files, always
`"on"` default); `Metadata=struct()` (75 of 76 files); `MaxIterations` (21, no
`MaxIter`); `Tolerance` (17, no `Tol`); `SampleWeights` (41); `Groups` for
sample groups in all 20 modelSelection functions (no `GroupIDs`);
`Splits/FoldIDs/Groups` trio in every search; `plot.trajectory` and
`monitoring.ResidualControlChart` share `Lambda/LimitMultiplier/Allowance/DecisionInterval`;
`Coverage` (conformal / tolerance-interval content) vs `Confidence` (level of a
limit or CI) is used correctly, including `assessMethodPerformance`, which
takes both on purpose.

---------------------------------------------------------------------------

## 1. Same concept, different option names

| # | Concept | Members (files) | Canonical | Class | Call sites |
|---|---|---|---|---|---|
| 1.1 | RNG seed | `Seed` 33 files (modelSelection, metrics, explain, featureSelection, doe, multiway PARAFAC/NPLS, SplitConformal, PredictionEnsemble, MatlabEstimator, …) vs `RandomState` 16: decomposition `PCA, RobustPCA, MCR, TSNE, UMAP`; `RobustPLS`; `bootstrapPLS/PCA`; `preprocessing.VSN`; 7 augmentation classes | `Seed` (majority; sibling PARAFAC/NPLS already use it) | NB alias now; B to deprecate `RandomState` | `RandomState=` ≥160 (tests 85, examples 36), `Seed=` ≥238 |
| 1.2 | Which response | `Response` (10 `plot.*`, `report.calibration`, 2 plotting) vs `TargetIndex` (6 explain funcs incl. `PredictionGateway`; 6 legacy plotting classes; `PLSInspector.createInnerRelationsPlot`) vs `ResponseIndex` (`plotting.plotResidualControlChart`) vs `YColumns` (`metrics.limitOfDetection`) | `Response` (glossary: "response", not "target") | NB alias | TargetIndex ≥10, ResponseIndex 0, YColumns ≥1 |
| 1.3 | Number of LVs as a model hyperparameter | `NumComponents` (34 classes) vs `SPORT(Components=)` (one count per view) | `NumComponents` (vector allowed, as SIMCA does) | B (alias) | SPORT ≥11 |
| 1.4 | Validation-set inputs | `XVal/YVal` (PLSInspector, PCAInspector, PreprocessingInspector) and `XValScores/ValColorBy/ValSampleIDs/ValOriginalRows/ValAnnotations` (`InnerRelationsPlot`) vs `XValidation/ValidationMetadata/ValidationSampleIDs/ValidationOriginalRows/ValidationColorBy` (`latentDiagnostics`, `LatentDiagnosticsPlot`, `InfluenceExplorer`) | `XValidation`, `YValidation`, `Validation*` (glossary: "validation set") | NB alias | XVal/YVal ≥10, Val* ≥3 |
| 1.5 | Test-set inputs | `XTest/YTest` (10 files) vs `TestSpectra/TestResponses` (`limitOfDetection`) | `XTest/YTest` | NB alias | ≥3 |
| 1.6 | Outer CV design | `nestedValidate(OuterSplits=)` vs `Splits=` in every other CV function; `writeModelReport(ValidationSplits=)`; `report.calibration(Splits=)` | `Splits` | NB alias (keep `OuterSplits`) | OuterSplits ≥47 |
| 1.7 | CV result passed in | `report.calibration/classification(CrossValidation=)` (FREE), `writeModelReport(ValidationResult=)`, `summarizeWorkflow(CVResult=)` | `CrossValidation` | NB alias | ≥6 |
| 1.8 | Spectral axis values | `Axis` (SpectralData, 8 `plot.*`) vs `XAxis` (20 files: inspectors, preprocessing selectors/normalizers, detection, `propagateSpectralUncertainty`, `plotBootstrapCI`, `plot.landscape`) vs `Wavelengths` (`DetectionPerformancePlot`) | `Axis` (new SpectralData/plot design) | NB alias now; B (long deprecation) | XAxis= ≥84 (tests 151 incl. struct fields) |
| 1.9 | Axis units / label | `AxisUnits`, `AxisName` (SpectralData), `AxisLabel` (`plot.multiwayLoadings`, `plot.shapley`) vs `XAxisUnits` (`summarizeWorkflow`, 3 detection) vs `XAxisLabel` (`InfluenceExplorer`) vs `plot.embedding(Method=)` used as axis label | `AxisUnits`, `AxisLabel` | NB alias; `plot.embedding` FREE | XAxisUnits ≥17 |
| 1.10 | Sample IDs | `SampleIDs` (15 files) vs `SpectralData(SampleID=)` option (FREE) | option `SampleIDs`; keep property/column `SampleID` | NB (accept both) | SpectralData option ≥2 |
| 1.11 | Sample-group vector in estimators | functions: `Groups=` vector; estimators (`MCUVESelector`, `CARSSelector`, `SplitConformalRegressor`, `PredictionEnsemble`): `GroupField="name"` + `SampleMetadata` at fit; plots: `GroupBy="column"` | keep both forms (vector vs. column name) but document; `GroupBy` = `GroupField` concept → prefer `GroupBy` for column names only in plots | doc only | – |
| 1.12 | Scaling switch | `Scale` (16, logical) vs `Standardize` (`SVMDA` true, `TSNE`, `UMAP` false) vs `WithStd` (`StandardScaler`, `SpectralSpaceTransform` default **false**) vs `ScaleResponses` (`CovSelSelector`) vs `MeanCentered` (`DModX`) | `Scale` for models; keep sklearn-style `WithMean/WithStd` on `StandardScaler` only | NB alias on SVMDA/TSNE/UMAP/SpectralSpaceTransform | Standardize ≥13 |
| 1.13 | Iteration cap | `MaxIterations` (21) vs `RecursivePLSSelector(Iterations=)` (it is a cap: stops early on Tolerance) vs `MaxIterAfterWarmstart` (AsLS/ArPLS/AirPLS) vs `MaxEpochs` (UMAP) vs `Epochs` (PairedBarlowRegressor) | `MaxIterations`; `MaxIterationsAfterWarmStart` | NB alias | ≥2, ≥16 |
| 1.14 | Convergence tolerance | `Tolerance` vs `ArPLS(Ratio=)` (doc: "stop when the weights change by less than this") | `Tolerance` | NB alias | ≥2 |
| 1.15 | Resample counts | `NumBootstraps` (bootstrap), `NumResamples` (`selectionStability`, `MCUVESelector`), `NumIterations` (`mccvOutlierMap` MC-CV draws; `CARSSelector`), `NumRepeats` (`permutationImportance`) vs `Repeats` (`makeSplits`) | `NumResamples` for subsampling, `NumBootstraps` for bootstrap, `NumRepeats` for repeats | NB alias (`mccvOutlierMap NumResamples`, `makeSplits NumRepeats`) | ≥2, ≥8 |
| 1.16 | Subsample fraction | `SampleFraction` (MCUVE, CARS, selectionStability) vs `TrainFraction` (`mccvOutlierMap`) | `SampleFraction` | NB alias | 0 |
| 1.17 | Random restarts | `NumTrials` (RobustPCA/PLS, FAST-MCD), `NumStarts` (MCR), `NumTries` (`doe.design`) | `NumStarts` (keep `NumTrials` = literature term, doc) | NB alias on `doe.design` | ≥1 |
| 1.18 | Metric option | `Scoring` (searches/CV) vs `Metric` (`permutationImportance`, `metrics.evaluate`) | `Scoring` in workflows; `Metric` only in `metrics.evaluate` | NB alias on permutationImportance | ≥1 |
| 1.19 | Statistical limit level | `Confidence` (24) vs `Cutoff` (RobustPCA/RobustPLS: chi-square level 0.975) vs `QConfidence` (`iterativeTargetDetection`) vs `ResponseSurfaceModel.predict(Alpha=.05)` | `Confidence` | NB alias | Cutoff 0 |
| 1.20 | Q-limit method | `plot.outlierMap/distances(QMethod=)` (FREE) vs `latentDiagnostics/LatentDiagnosticsPlot(QLimitMethod=, T2LimitMethod=)` vs `QResiduals(Method=)` | `QLimitMethod` | FREE rename | QMethod 0 |
| 1.21 | Ridge on a covariance | `Ridge` (SBC, ConsistencyRegressor, StreamingRX) vs `Regularization` (`spectralDistance`, `spectralSimilarity`; `DomainInvariantPLS` = a different penalty weight) | `Regularization` | NB alias / B later | Ridge ≥9 |
| 1.22 | Kernel width | `SVMDA(KernelScale=)` vs `DynamicOrthogonalProjection(KernelWidth=)` (FREE) vs `kernelTwoSampleTest(Bandwidth=)` | `KernelScale` (MATLAB `fitcsvm` term) | FREE for DOP; NB alias for kernel test | KernelWidth ≥7 |
| 1.23 | Window size | `Window` = full odd width (SavGol, Median, Hampel, ModifiedSinc, SIMCADerivative, Mean) vs `PDS(WindowLength=)` = **half**-width vs `PDS(SecondWindowLength=)` (FREE) = **full** width vs `Width` (interval searches, full) | `Window` (full width); PDS: keep `WindowLength`, rename FREE `SecondWindowLength` → `PoolingWindow` | FREE + doc | SecondWindowLength ≥9 |
| 1.24 | Which variables | `Variables` (PQN, SubsetSNV, CenteredVectorNormalizer) vs `IndexSelector(Features=)` vs `Indices` (Spline/PolynomialBaseline anchors) vs `MandatoryFeatures/ExcludedFeatures` (interval searches) vs `plot.*(Exclude=)` (axis ranges) | `Variables` (glossary) | NB alias; B not worth it (IndexSelector ≥35) | – |
| 1.25 | Reference spectrum | `Reference` (MSC, EMSC, ReferenceBaseline, SpectralRegistration) vs `PQN(ReferenceSpectrum=)` | `Reference` (option); `ReferenceSpectrum` stays as fitted property | NB alias | 0 |
| 1.26 | Solver choice | `Solver` (PCA) vs `SolverType` (Whittaker, AsLS, ArPLS, AirPLS) vs `Algorithm` (PLS/PLSDA numeric 1/2 or text, CLS, SparsePCA, Tucker) vs `Method` (30 files) | `Method` for statistical variants, `Solver` for numerical back-ends | NB alias `Solver` | SolverType ≥9 |
| 1.27 | Polynomial degree | `PolyOrder` (SavGol) vs `Order` (PolynomialBaseline, EMSC, ScatterShift) vs `BaselineOrder` (bayesianCLS) | keep (SavGol term is standard); doc | none | – |
| 1.28 | Plot target | `Parent` (all `plot.*`) vs `Axes` (`plotMCCVOutliers`, `plotDesignSpace`, `explain.plotImportance`) vs `Figure` (`plotBootstrapCI`) | `Parent` | NB alias | ≥0 |
| 1.29 | Metrics overlay switch | `ShowMetrics` (PredictedVsActualPlot, ScreeningRatioPlot) vs `ShowMetricsBox` (plotMCCVOutliers, plotDesignSpace) vs `AddStats` (ResidualDistributionPlot) vs `ShowStatistics` (InnerRelationsPlot.show) | `ShowMetrics` | NB alias (legacy plotting; low value) | 0 |
| 1.30 | Axis scale | `plot.classScores(Scale="auto|linear|log")` (FREE) vs `plot.tuning(LogScale="auto"|...)` | `LogScale` | FREE | ≥2 |
| 1.31 | Perturbation size | augmentation `Scale=` (AddNoise, BaselineShift, SpectrumScale: numeric SD) vs `propagateSpectralUncertainty(NoiseSD=, ShiftSD=, BaselineOffsetSD=, MultiplicativeSD=)` | `*SD` names (they are SDs) | B (alias); low priority | ≥23 |

## 2. Same option name, different meaning or default

| # | Name | Meanings / defaults | Recommendation | Class |
|---|---|---|---|---|
| 2.1 | `Units` | preprocessing `RangeSelector, PeakNormalizer, BandNormalizer, ConstantBaseline, ReferenceBaseline`: **mode** `"auto"|"index"|"axis"` (FREE, added in this cycle) vs everywhere else a **label** string (`plot.tuning/comparison/screening/searchPath/shapley/candidates`, `report.calibration`, `assessMethodPerformance`, `PredictedVsActualPlot`, `doe.FactorSchema`) | Rename the preprocessing mode to `PositionUnits` before release | FREE (≥21 sites: AxisFromDataTest, docs/DATA.md, docs/PREPROCESSING.md, CHANGELOG) |
| 2.2 | `Axis` | x-axis values (SpectralData, plot) vs filter **dimension** `2` (`SavGol`, `ModifiedSincFilter`) vs `"variables"|"samples"` (`PoissonScaler`) | Filters/PoissonScaler → `Dimension` | B (alias), ≥6–8 sites |
| 2.3 | `Groups` | sample groups (20 modelSelection funcs, mccvOutlierMap, summarizeWorkflow, reports) vs **variable** groups (`permutationImportance`, `permutationShapley`, `partialDependence`, `accumulatedLocalEffects`, `mathworksExplain` — cell of column indices; `BlockScaler` — block label per variable; `selectionStability` already says `BandGroups`) | Variable groups → `VariableGroups` (+`GroupNames` → `VariableGroupNames`); `permutationImportance(RowBlocks=)` is the sample-group concept and could later become `Groups` | B (alias), ≥6 + GroupNames ≥13 |
| 2.4 | `Components` | indices / list of LV counts to evaluate (plots, inspectors, CooksDistance, regressionInfluence, interval searches — consistent with `plsPathSearch`'s positional COMPONENTS grid) vs hyperparameter (`SPORT`) | Keep `Components` = "which/which counts to evaluate"; only SPORT moves (1.3) | B for SPORT |
| 2.5 | `Labels` | class labels for stratification (`makeSplits`, `plot.cvSchemes`) vs display text (`plot.candidates`, `SpectraPlot`, `FeatureSelectionPlot`, `Report.addMetrics`, `plotCVSplits`) | `makeSplits`: accept `Classes=` alias; keep `Labels` = display | NB |
| 2.6 | `Metadata` | struct passed to fit/predict (75 files) vs **list of field names** (`MetadataFunctionTransformer`) | `MetadataFields` (cf. `SampleMetadataFields` in conformal/ensemble) | B (alias), ≥2 |
| 2.7 | `Scale` | logical autoscaling (models) vs numeric noise SD (augmentation) vs axis scale (`plot.classScores`, FREE) | see 1.30 / 1.31 | – |
| 2.8 | `Alpha` | significance level (`limitOfDetection` .05, `plot.permutation` .05, `ResponseSurfaceModel.predict` .05), MCD clean fraction (RobustPCA/PLS .75, literature), transparency (`ResidualDistributionPlot` .6, `addConfidenceEllipse` 1), GLSW regularisation .02, ModifiedSinc shape 4 | Only fix RSM `predict` (accept `Confidence=0.95`); document the rest | NB |
| 2.9 | `Tolerance` | convergence (relative fit change: PARAFAC/Tucker/MCR/MLPCA/orthomax; weight change: HuberPLS/NPLS/RecursivePLS; solver: SVMDA SMO 1e-3, CLS active set) vs **VSN** "residual limit for a variable to count as fitting" (`"auto"`) | VSN → `ResidualTolerance` alias; document "relative" vs "absolute" per class in help | NB |
| 2.10 | `*Tolerance` for selection | `plsPathSearch/plsdaPathSearch(ScoreTolerance=)` absolute score units vs `screenPLS(RMSECVTolerance=0.05)` **fraction** vs `multiIntervalPLSSearch(ImprovementTolerance=1e-12)` absolute | Already documented (CHANGELOG, help). Optionally add `RelativeScoreTolerance` to plsPathSearch so both forms exist under explicit names | NB |
| 2.11 | `Seed` defaults | 2300 (30 files) vs 271 (`ConsistencyRegressor`), 380 (`StreamingRX`), 150 (`assessMethodPerformance`); `RandomState` 0 (decomposition, RobustPLS, bootstrapPLS/PCA), 2300 (VSN), `[]` = unseeded (augmentation) | Keep numbers (changing them changes results); document in one table (docs/VALIDATION.md or a "reproducibility" note). If 0.19 is a results-changing release anyway, move outliers to 2300 together with the `Seed` rename | doc / B(results) |
| 2.12 | `Confidence` default | 0.95 everywhere except `BatchMonitor` 0.99, `RobustPCA/PLS Cutoff` 0.975, `iterativeTargetDetection QConfidence` 0.999 | Intentional (monitoring/robust conventions); state the reason in each help Notes line | doc |
| 2.13 | Default folds | `makeSplits NumFolds` 5, `plot.cvSchemes` 5, `screenPLS` silently 5 venetian when no design is given, every other search **requires** a design, `nestedValidate NumInnerFolds` 3, `PredictionEnsemble NumWeightFolds` 3 | Inner defaults 3 vs outer 5 is defensible; `screenPLS` is the only search with an implicit design — require it or document prominently | doc (B if required) |
| 2.14 | `Scoring` default | `"auto"` (crossValidate, imputedCrossValidate, gridSearch, randomSearch, nestedValidate) vs `"rmse"` (plsPathSearch, interval searches — equal to auto for PLS) vs **`"balancedAccuracy"`** (`plsdaPathSearch`) while `"auto"` gives `"accuracy"` for classifiers | Either make `"auto"` resolve to balanced accuracy for classifiers everywhere, or document that plsdaPathSearch and crossValidate disagree. Cosmetic: switch plsPathSearch/interval defaults to `"auto"` (no result change) | NB (cosmetic) / B(results) |
| 2.15 | `Aggregation` default | `"auto"` (CV, grid/random) vs `"pooled"` (path/interval searches, nestedValidate); identical results unless `Scoring="model"` | Use `"auto"` everywhere | NB |
| 2.16 | `ErrorAction` default | `"record"` (searches) vs `"error"` (`selectionStability`) | Intentional and documented | – |
| 2.17 | `ReturnIndices` default | `false` (crossValidate) vs `true` (imputedCrossValidate) | `true` in both (adds fields only) | NB |
| 2.18 | `Seed` availability | `crossValidate`/`imputedCrossValidate`/`randomSearch`/`screenPLS`/`nestedValidate` have `Seed`; `gridSearch`, `plsPathSearch`, `plsdaPathSearch`, `intervalPLSSearch` do not, so stochastic estimators inside them cannot be re-seeded per fold | Add `Seed=2300` (same default crossValidate uses) and pass through | NB (verify identical results with default) |
| 2.19 | `NumComponents` default | 2 everywhere; `PCA` `[]` (= all), `GLSW` `Inf`, `BatchMonitor` 3, `CanonicalCorrelationTransfer` 3, `OPLSFilter/DirectOrthogonalization` 1 | Document PCA's "all" in its help Notes | doc |
| 2.20 | `Visible` validation | `plot.*` (37): `(1,1) string` without member check; legacy plotting/inspector (14): `mustBeMember(["on","off"])`; `setupFigure` bare text | Accept `matlab.lang.OnOffSwitchState` everywhere (also `true/false`) | NB (widening) |
| 2.21 | `Reference` | reference spectrum (preprocessing) vs `plot.embedding(Reference=false)` "draw training map" (FREE) | `plot.embedding` → `ShowReference` | FREE |
| 2.22 | `Response` type | numeric index in every `plot.*` except `plot.comparison` and `plotting.plotPairedModelComparison` (response **name**) | Accept index or name in all (widen) | NB |

Enumerated values mix styles: camelCase `"balancedAccuracy"` vs kebab
`"kennard-stone"`, `"least-squares"`, `"mean-fold"`, `"jackson-mudholkar"`,
`"els-gls"`. Recommend case-insensitive matching plus a hyphenated alias
`"balanced-accuracy"` (NB).

## 3. Error identifiers

> **Status:** unified for 0.19, including the core two-part IDs (now
> `patworks:estimator:*` / `patworks:pipeline:*`). The rule, exceptions and
> the complete old → new table are in [ERROR_IDS.md](ERROR_IDS.md). The
> observations below describe the 0.18.0 tree.

Contract (CONTRIBUTING.md): `patworks:<area>:<Reason>`. Observed areas per
namespace (counts are literals in public files):

| Namespace | Areas used | Should be |
|---|---|---|
| preprocessing | `scale` 43, `baseline` 19, `projection` 16, `selection` 12, `scatter` 10, `preprocessing` 7, `smooth` 2, `physics` 2, `derivative` 1, 2-part 7 | `preprocessing` |
| featureSelection | `selection` 36 (also used by preprocessing RangeSelector/IndexSelector), `rpls` 4 | `featureSelection` |
| decomposition | `projection` 39 (shared with preprocessing and multiway), `regression` 8 (MCR) | `decomposition` |
| multiway | `multiway` 27, `projection` 4 (MultiwayPCA) | `multiway` |
| regression | `regression` 69, `compose` 22 (MultiBlockRegressor), `semi` 2, `envelope` 2, `robust` 1 | `regression` |
| io / compose / validation | `integration` 20 / 10 / 25 (one area across three namespaces) | `io`, `compose`, `validation` |
| detection | `image` 9 | `detection` |
| datasets | `granules` 7 | `datasets` |
| inspector | `audit` 7, `outliers` 1 (regressionInfluence) | `inspector` |
| outliers | `inspector` 1 (CooksDistance) — the two are swapped | `outliers` |
| modelSelection | `classification` 3 (plsdaPathSearch), `assay` 3 | `modelSelection` |
| plotting | `bootstrap` 9, `detection` 5 | `plotting` |
| root | `data` 18 (SpectralData), `scale` 1 (Transformer) | `data` ok; Transformer → core |

Two-part IDs: the cross-cutting core IDs `patworks:NotFitted` (59),
`patworks:FeatureMismatch` (38), `patworks:MissingResponses` (22) and the
Pipeline IDs (`InvalidStep`, `NoPredictor`, `NoScore`, `NoTransform`,
`NoFeatureNamesOut`) are a deliberate shared vocabulary — keep, but write the
rule down in CONTRIBUTING.md. Ad hoc two-part IDs that break the rule:
`patworks:InvalidWindowLength` (SavGol, MedianFilter, ModifiedSinc),
`InvalidPolynomialOrder`, `InvalidSincOrder`, `KernelNormalization`,
`InvalidWeights` (Whittaker), `WindowTooLong`, `NativeOnly`
(importSpectra, modelContributions, InfluenceExplorer), `SingularSystem`,
`InvalidMatrix`, `NoFeaturesSelected`, and internal `InvalidNJobs`,
`InvalidPoolKind`, `InvalidPath`, `ParallelUnavailable`,
`ParallelPoolUnavailable` (these surface through public `NJobs`).

Duplicated meaning: `MissingResponses` exists as core and as
`patworks:outliers:`, `regression:`, `inspector:`, `adaptation:` variants;
`NotFitted` as core and `inspector:`, `plot:`, `report:`. Components errors
use 15 different reasons (`TooManyComponents`, `InvalidComponents`,
`InvalidComponentCount`, `Components`, `SPORTComponents`, …) — fine per area
but `TooManyComponents`/`InvalidComponents` should be the two reasons.
Well-formedness: no literal is malformed; two IDs are built at runtime
(`['patworks:adaptation:' reason]` in DOP, `['patworks:doe:' identifier]` in
FactorSchema) — make sure `reason` is always a valid identifier token.

Test exposure (IDs asserted in `tests/` / out-of-area IDs in that group):
not asserted at all → **NB to fix now**: `preprocessing derivative` 0/1,
`modelSelection assay` 0/3, `plotting bootstrap` 0/6, `regression semi` 0/2,
`regression robust` 0/1; mostly unasserted → NB for the unasserted members:
`decomposition projection` 9/24, `decomposition regression` 3/8,
`datasets granules` 1/7, `detection image` 1/6, `inspector audit` 3/7,
`regression compose` 4/10, `plotting detection` 2/4. Heavily asserted (B):
`preprocessing scale` 18/24, `scatter` 7/8, `baseline` 4/7, `projection`
8/11, `featureSelection selection` 20/24, `io integration` 8/10,
`validation integration` 3/5, `compose integration` 5/7, SpectralData `data`
9/10. Error IDs cannot be aliased in MATLAB, so every asserted change is a
breaking change for user code that catches the ID.

## 4. Result / struct naming

| # | Issue | Members | Canonical | Class |
|---|---|---|---|---|
| 4.1 | Search result shape | `gridSearch/randomSearch/plsPathSearch/plsdaPathSearch/interval searches`: `Results`, `BestIndex`, `BestScore`, `BestCV`, `BestEstimator`, `BestParameters`, `BestNumComponents` vs `screenPLS`: `Models`, `BestModelID`, `MinRMSECVModelID`, `ElitePool`, `Thresholds`, no `BestScore/BestNumComponents/BestCV` (plot.searchPath special-cases it: 14 refs to `BestModelID`/`.Models` in `+plot`) | Add to screenPLS: `Results` (= Models), `BestIndex`, `BestScore` (= its RMSECV), `BestNumComponents`, `Scoring="rmse"`, `Direction="minimize"` | NB (additive) |
| 4.2 | Results candidate column | `gridSearch`: `Candidate`; `plsPathSearch/interval`: `PreprocessingCandidate` | add `Candidate` to the path searches too | NB |
| 4.3 | LV column name | `NumComponents` in search tables; `latentDiagnostics` table column `LVs`; `plot.searchPath`/`plot.candidates` guess among 7 spellings (`NumComponents, Components, NumLV, NumLVs, LV, LVs, NumLatentVariables`) | `NumComponents`; add it to latentDiagnostics' table | NB (add column) |
| 4.4 | Variable count column | `selectionStability` band table `ChannelCount` (glossary: variable) | `NumVariables` (screenPLS already uses it) | NB add / B remove |
| 4.5 | Out-of-fold naming | `OutOfFoldPredictions` (crossValidate, nestedValidate, BestCV, screenPLS ElitePool), `PooledPredictions/PooledTruth/PooledSampleIndices`, `SplitPredictions`; `plot.*(Predictions={[], cv.OutOfFoldPredictions})`; `bootstrapPLS.OOBPrediction` (singular, out-of-bag) | Consistent except singular `OOBPrediction`/`QueryPrediction`; add plural `OutOfBagPredictions` alias | NB |
| 4.6 | Score fields | `Score` (selected), `MeanScore`, `PooledScore`, `FoldScores`, `SelectionScore` (table), `BestScore`, `OptimalScore` | consistent; keep | – |
| 4.7 | Timing fields | `Seconds`/`RefitSeconds` (searches) vs `Time` struct `{Bootstrap, Jackknife, Total}` (bootstrapPLS/PCA) | `Seconds` (add `Seconds = Time.Total`) | NB |
| 4.8 | `Execution` shape | flat `parallelPlan` struct `{Method, Backend, Concurrency, PoolType, Reason, TaskCount, NJobsRequested, …}` (searches, CV, most models) vs nested `{Bootstrap, Jackknife}` (bootstrap), `{Spectra, Concentrations}` (CLS), `{Starts, Concentrations, Spectra}` (MCR), `{Candidates, Pairs}` (VSN); SBC/RobustPLS/NPLS/RobustPCA hand-built `{Method, Backend, …}` without `Concurrency` | Always top-level `Method, Backend, Concurrency, NJobsRequested`; put sub-plans in `Stages` | NB (additive) |
| 4.9 | Seed echo | `permutationTest`, `selectionStability`, `mccvOutlierMap` return `Seed`; CV/searches do not | add `Seed` to every seeded result | NB |
| 4.10 | Output variable name | `bootstrapPLS/PCA` return `[results, model]` (plural) vs `result` elsewhere | cosmetic, help text only | NB |
| 4.11 | Plot output | `plot.Plot`: `Figure, Axes, Graphics, Data (table), Info (struct)`; Info metric keys mix `RMSE_A/RMSE_B` (underscore) with `RMSECV`, `R2CV`; limit keys `QLimit/T2Limit/Limits/LimitReference` vs `Threshold/Thresholds` | `RMSEA/RMSEB` or `RMSE(1..2)`; `Limit` for statistical limits (glossary) | FREE |
| 4.12 | Reports | `report.calibration/classification`: `OutputFile`, `OutputFolder`, `Format`, `Overwrite`, `Title`, `Author`, `Resolution`; `validation.write*Report`: `OutputFolder`, `IncludePlots`/`IncludeValidationPlots`, `Title`, no `Overwrite` | Two report systems — point users to `patworks.report`; add `Overwrite` to `write*Report` | NB |

## 5. Fitted property naming

| # | Concept | Members | Canonical | Class | Refs (tests/examples) |
|---|---|---|---|---|---|
| 5.1 | Fit state | `IsFitted`, `NumFeaturesIn`, `NumFeaturesOut` on Transformer and on 22 standalone estimators; **missing** `NumFeaturesIn` on `PARAFAC`, `Tucker` (use `ModeSizes`), `ResidualControlChart`; `NumFeaturesOut` missing on 10 regressors | add where meaningful | NB | – |
| 5.2 | Response count | `NumTargets` (12 estimators) vs `SpectralData.NumResponses` | `NumResponses` (glossary) as Dependent alias | NB; B to drop | 8 / 0 |
| 5.3 | Coefficients | `Coef` (PLS, HuberPLS, RobustPLS, DomainInvariantPLS, SBC, RotatedPredictor, MLR/PCR via LinearRegressor) vs `Coefficients` (`PredictorEnvelope`, `doe.ResponseSurfaceModel`) vs `B` (`DirectStandardization` transfer matrix) | `Coef` for regressors (majority, 64 test refs); add `Coef` to PredictorEnvelope; keep RSM `Coefficients` (DoE term) | NB | 64 / 3 |
| 5.4 | Scores / loadings | `XScores`/`XLoadings` (PCA family, PLS, PCR, NPLS, OPLSFilter) vs `Scores`/`Loadings` (`OSC`, TOP/DOP/CCT, MLPCA, MultiwayPCA); `PCA` has both `Components` (sklearn `components_`) and `XLoadings` | `XScores`/`XLoadings` for 2-way models; multiway keeps `Factors`. Add `XLoadings` alias to OSC/MultiwayPCA/MLPCA; TOP/DOP/CCT (FREE) → `XLoadings` | NB / FREE | – |
| 5.5 | Centring / scale | `XMean` (PLS, HuberPLS, RobustPLS, SVMDA) vs `Mean` (PCA family, multiway, TSNE/UMAP, MeanCenter); `XStd` (PLS, RobustPLS) vs `XScale` (SVMDA, HuberPLS) | `XMean/XScale` for supervised, `Mean/Scale` for transformers; add `XScale` alias to PLS (`XStd` is a sample SD, XScale a general divisor) | NB |
| 5.6 | Iteration count | `NumIterations` (MCR, CARS, MLPCA, NPLS, PARAFAC, Tucker, VSN) vs `Iterations` (SparsePCA, TSNE, RecursivePLSSelector [also an option], OSC, HuberPLS) | `NumIterations` | NB alias; B drop | 3 / 1 |
| 5.7 | Stop reason | `TerminationReason` (MLPCA, NPLS, PARAFAC, Tucker, RobustPLS) vs `StopReason` (HuberPLS) vs `ConvergenceStatus` (MCR); `Converged` logical (9 classes) | `TerminationReason` + `Converged` | NB alias | 4 / 0 |
| 5.8 | Components kept | `NumComponentsFitted` (11) vs `ComponentsFitted` (SIMCA per class, SPORT per view) | `NumComponentsFitted` (vector allowed) | NB alias | 5 / 2 |
| 5.9 | Statistical limits | `CriticalValue` (outliers base class), `QThreshold/T2Threshold/ThresholdMethod` (`BatchMonitor`), `ScoreCutoff/OrthogonalCutoff/ResponseCutoff` (RobustPCA/PLS), plot Info `QLimit/T2Limit` | `QLimit`, `T2Limit` (glossary "limit"); alias on BatchMonitor; keep `CriticalValue` (21 test refs) but add `Limit` alias | NB |
| 5.10 | Variable scores | `FeatureScores` (VIP/SR/MCUVE selectors) and `NumFeaturesIn` — "feature" is entrenched core vocabulary; glossary says "variable" | keep (renaming `NumFeaturesIn` would touch every class); note the exception in HELP_PLAN glossary | – |
| 5.11 | Option echo | Constructor options stored as same-name read-only properties (consistent); PLS/PLSDA `Copy` and `DType` are scikit-learn parity relics (`Copy` "stored compatibility option for value semantics" — no effect in MATLAB) | deprecate `Copy` | B (warning) |

## 6. Functions vs classes with different call shapes

| # | Pair | Difference | Recommendation |
|---|---|---|---|
| 6.1 | `plsPathSearch(FACTORY, CANDIDATES, COMPONENTS, X, Y)`, `plsdaPathSearch(...)`, `screenPLS(STAGES, COMPONENTS, X, Y)` vs `intervalPLSSearch(X, Y, Components=, PreprocessingFactory=, PreprocessingCandidates=)` and `multiIntervalPLSSearch(X, Y, …)` | same three concepts positional in one family, name-value in the other | NB: let path searches also accept `PreprocessingFactory/PreprocessingCandidates/Components` name-value when positionals are `[]`; document the mapping |
| 6.2 | `regression.CLS(PureSpectra=S).fit(X)` vs `regression.bayesianCLS(X, pureSpectra, …)` | positional vs option, function vs estimator, `Confidence`+`Seed` only in the function | NB: `bayesianCLS(X, PureSpectra=S)` alias; long-term an estimator class |
| 6.3 | `regression.correctBias(est, X, Y, …)` vs `BiasCorrectedRegressor(...)` | same options; `correctBias` adds `Input`; returns `[model, statistics]` | keep; make help say one wraps the other |
| 6.4 | `detection.fitNetAnalyteSignal` + `applyNetAnalyteSignal`, `iterativeTargetDetection` + `applyTargetDetection`/`scoreTargetTiles` vs `detection.StreamingRX` class and the estimator convention | fit/apply function pairs | NB: add `NetAnalyteSignal` estimator class (fit/transform) delegating to the functions |
| 6.5 | `decomposition.orthomax(input, …)` vs `RotatedPCA(Method=…)` | consistent options (Method, Gamma, Normalize, Tolerance, MaxIterations) | fine |
| 6.6 | `doe.fitResponseSurface(schema, runs, y)` vs `ResponseSurfaceModel(Model=, Terms=)` | two entry points; `predict(Alpha=.05)` vs `Confidence` elsewhere | fix `Alpha` (2.8) |
| 6.7 | `inspector.latentDiagnostics` / `regressionInfluence` / `plsInnerRelations` vs `plotting.LatentDiagnosticsPlot` / `RegressionInfluencePlot` / `InnerRelationsPlot` vs `plot.distances/outlierMap/innerRelation` | three layers with different option vocabularies (`XValidation` vs `XVal`, `TargetIndex` vs `Response`, `QLimitMethod` vs `QMethod`) | make `plot.*` the vocabulary of record (HELP_PLAN step 5) and align the inspector/compute functions to it via aliases |
| 6.8 | `datasets.load(name)` (SpectralData) vs `loadStudy` (struct) vs `loadCoffee/loadFermentationTrain/Test(Output="table")` | three loader shapes | route coffee/fermentation through `load(name)`; keep old loaders |
| 6.9 | `modelSelection.selectSamples(Method="kennard-stone"|"duplex")`, `nextReferenceSample(Method="igs"…)`, `selectAssayBatch(BatchSize=)` | three sample-selection entry points, different group options (`Groups` vs `CalibrationGroups/PoolGroups`) | doc ("which one" table) |
| 6.10 | `fitTransform` output order | `[T, obj, U]` (PLS), `[Y, obj]`, `[scores, obj]` — consistent (output first, fitted object second) | fine |
| 6.11 | `functionSignatures.json` (41 entries) drift | missing options: `PLS Copy`; `bayesianCLS KeepDraws/PriorAlpha/PriorPrecision`; `propagateSpectralUncertainty MaxBatchRows`; `summarizeWorkflow SampleIDs/TestSampleIDs`; `OutlierTriagePlot SampleIDs/TestSampleIDs/OriginalRows/TestOriginalRows`; positional named `Xtrain` (PreprocessingInspector) vs `XTrain` elsewhere | NB fix |

---------------------------------------------------------------------------

## Alias mechanics (used by every NB/B item below)

Option alias (no ambiguity, no default clash):
```matlab
options.Seed {mustBeScalarOrEmpty} = []           % canonical, [] = not given
options.RandomState {mustBeScalarOrEmpty} = []    % deprecated alias
...
seed = patworks.internal.resolveAlias(options, "Seed", "RandomState", 0);
% errors patworks:arguments:AliasConflict if both given;
% from 0.19: warning('patworks:deprecated:RandomState', ...) when old used
```
Property alias: `properties (Dependent, Hidden) RandomState; end` with
`get.RandomState` returning the canonical value (hidden so tab-completion and
help show only the new name). Add one `tests/ApiAliasTest.m` that, for a
table of {constructor, old, new}, checks equal results and the warning ID.
Each alias also needs `functionSignatures.json`, `Contents.m` (if the H1
changes), the docs guide and a CHANGELOG line (CLAUDE.md rule).

## (a) Non-breaking fixes to apply now, in priority order

1. **Rename unreleased options before they ship (FREE).** Preprocessing
   `Units="auto|index|axis"` → `PositionUnits` (2.1; ≥21 sites incl.
   `tests/AxisFromDataTest.m`, `docs/DATA.md`, `docs/PREPROCESSING.md`,
   CHANGELOG); DOP `KernelWidth` → `KernelScale` (1.22; ≥7);
   PDS `SecondWindowLength` → `PoolingWindow` (1.23; ≥9);
   `plot.outlierMap/distances QMethod` → `QLimitMethod` (1.20; 0);
   `plot.classScores Scale` → `LogScale` (1.30; ≥2);
   `plot.embedding Method` → `AxisLabel`, `Reference` → `ShowReference`
   (1.9, 2.21; ≥1); `SpectralData(SampleID=)` also accepts `SampleIDs=`
   (1.10); TOP/DOP/CCT `Loadings` → `XLoadings` (5.4); plot Info keys
   `RMSE_A/RMSE_B` → `RMSEA/RMSEB` (4.11). Doing this after 0.19 ships would
   make each one a breaking change.
2. **Additive search-result fields** so plots and users stop special-casing:
   screenPLS `Results/BestIndex/BestScore/BestNumComponents/Scoring/Direction`
   (4.1); `Candidate` column in path/interval searches (4.2); `NumComponents`
   column in latentDiagnostics (4.3); `Seconds` in bootstrap results (4.7);
   top-level `Method/Backend/Concurrency` in every `Execution` (4.8); `Seed`
   echoed (4.9). Then simplify `plot.searchPath`/`plot.candidates` LV-column
   guessing.
3. **`Seed` alias** on the 16 `RandomState` files (1.1), plus `Seed` added to
   `gridSearch`, `plsPathSearch`, `plsdaPathSearch`, `intervalPLSSearch`,
   `multiIntervalPLSSearch` with crossValidate's default 2300 (2.18; verify
   bit-identical results first).
4. **`Response` alias** for `TargetIndex` (explain ×6, plotting ×6,
   PLSInspector) and `ResponseIndex`; `plot.comparison` and all `plot.*`
   accept index or name (1.2, 2.22).
5. **Validation/test vocabulary aliases**: `XValidation/YValidation` on the
   three inspectors, `Validation*` on InnerRelationsPlot (1.4); `XTest/YTest`
   on `limitOfDetection` (1.5); `Splits` on `nestedValidate` (1.6);
   `CrossValidation` on `writeModelReport`/`summarizeWorkflow` (1.7).
6. **Error IDs no test asserts** → their namespace area: `derivative` →
   `preprocessing`; `assay`, `classification` (plsdaPathSearch) →
   `modelSelection`; `plotting:bootstrap` → `plotting`; `regression:semi`,
   `regression:robust` → `regression`; the unasserted members of
   `decomposition:projection` (15), `decomposition:regression` (5),
   `datasets:granules` (6), `detection:image` (5), `inspector:audit` (4),
   `regression:compose` (6), `plotting:detection` (2). Write the
   core two-part ID list into CONTRIBUTING.md (section 3).
7. **Wrong-name aliases on released classes**: `ArPLS Tolerance` (for
   `Ratio`), `AsLS Asymmetry` (for `Penalty`; it is the asymmetry p, not a
   penalty), `RecursivePLSSelector MaxIterations` (for `Iterations`),
   `PQN Reference` (for `ReferenceSpectrum`), `RobustPCA/PLS Confidence`
   (for `Cutoff`), `VSN ResidualTolerance` (for `Tolerance`),
   `mccvOutlierMap NumResamples/SampleFraction` (for
   `NumIterations/TrainFraction`), `makeSplits NumRepeats` (for `Repeats`),
   `Solver` (for `SolverType`), `permutationImportance Scoring` (for
   `Metric`), `ResponseSurfaceModel.predict Confidence` (for `Alpha`),
   `MaxIterationsAfterWarmStart`, `Parent` on `plotMCCVOutliers`,
   `plotDesignSpace`, `explain.plotImportance`, `plotBootstrapCI`.
8. **Dependent property aliases**: `NumResponses` (= NumTargets),
   `NumIterations` (= Iterations) on 5 classes, `TerminationReason` on
   HuberPLS/MCR, `NumComponentsFitted` on SIMCA/SPORT, `QLimit/T2Limit` on
   BatchMonitor, `Limit` on outliers, `Coef` on PredictorEnvelope,
   `XLoadings/XScores` on OSC/MultiwayPCA/MLPCA, `OutOfBagPredictions`.
9. **Widen validators**: `Visible` accepts `OnOffSwitchState`/logical
   everywhere (2.20); case-insensitive enum values with `"balanced-accuracy"`
   alias; `Aggregation="auto"` and `Scoring="auto"` as the spelled default in
   path/interval searches (identical results); `ReturnIndices=true` in
   crossValidate (2.17).
10. **Docs/metadata**: one seed/default table (2.11–2.13, 2.19), the
    plsdaPathSearch vs crossValidate classifier-score default (2.14),
    `functionSignatures.json` drift (6.11), "feature" exception in the HELP_PLAN
    glossary (5.10), PDS half-width note (1.23).

## (b) Breaking changes worth doing before 0.19 (each: old name accepted with `patworks:deprecated:<Old>` warning for at least one minor release)

1. **`Groups` for variable groups → `VariableGroups`** (explain ×5,
   `BlockScaler`), `GroupNames` → `VariableGroupNames` (2.3). Migration: accept
   `Groups`/`GroupNames` with a warning in 0.19, remove in 0.20; only then may
   `Groups` mean sample groups in explain (replacing `RowBlocks`). Sites ≥6 +
   ≥13.
2. **`Axis` as a dimension → `Dimension`** in `SavGol`, `ModifiedSincFilter`,
   `PoissonScaler` (2.2), so `Axis` means only "axis values". Sites ≈8. Old
   name warns; a numeric `Axis` on these three is unambiguous, so the shim is
   exact.
3. **`RandomState` → `Seed`** (option and property) after the 0.18.x alias
   (1.1). Warning in 0.19, removal in 0.20. Defaults unchanged; if 0.19 is a
   results-changing release anyway, also move `ConsistencyRegressor` 271,
   `StreamingRX` 380, `assessMethodPerformance` 150 and the `0` defaults to
   2300 and list it under "results change". Sites ≥160.
4. **Error-ID unification of asserted IDs** (section 3): preprocessing
   `scale/scatter/baseline/projection/selection/smooth/physics` →
   `preprocessing`; `selection/rpls` → `featureSelection`; `projection` →
   `decomposition`/`multiway`; `integration` → `io`/`compose`/`validation`;
   swap `outliers`/`inspector`; ad hoc two-part IDs get an area. No aliasing
   is possible: ship as one change with a CHANGELOG mapping table and keep
   the Reason part unchanged so `contains(ME.identifier, Reason)` keeps
   working. About 150 test assertions to update (scale 20, scatter 21,
   selection 31, projection 26, integration 37, baseline 7, data 11, …).
5. **`SPORT(Components=)` → `NumComponents`** (1.3). Sites ≥11.
6. **`MetadataFunctionTransformer(Metadata=)` → `MetadataFields`** (2.6).
   Sites ≥2; the old name clashes with the `Metadata=struct()` option every
   `fit` takes.
7. **`XAxis`/`XAxisUnits`/`XAxisLabel`/`Wavelengths` → `Axis`/`AxisUnits`/
   `AxisLabel`** (1.8, 1.9). Accept both silently in 0.19, warn from 0.20 —
   sites ≥84 + ≥17, and the preprocessing `FittedAxis`/`XAxis` properties need
   Dependent aliases.
8. **Fitted-property renames** after the aliases in (a)8: `Iterations` →
   `NumIterations`, `StopReason`/`ConvergenceStatus` → `TerminationReason`,
   `ComponentsFitted` → `NumComponentsFitted`, `QThreshold/T2Threshold` →
   `QLimit/T2Limit`, `NumTargets` → `NumResponses` (largest: 39 internal
   refs). Keep old names as Hidden Dependent properties that warn.
9. **`Standardize` → `Scale`** on SVMDA/TSNE/UMAP and `WithStd` on
   SpectralSpaceTransform (1.12), keeping each class's current default
   (SVMDA stays `true`; say so in Notes). Sites ≥13.
10. **`Ridge` → `Regularization`** (SBC, ConsistencyRegressor, StreamingRX;
    1.21), **augmentation `Scale` → `SD`/`*SD`** to match
    `propagateSpectralUncertainty` (1.31), **screenPLS `Models` → `Results`**
    once (a)2 has shipped, and deprecate the no-op `PLS/PLSDA Copy` (5.11).
    Lower value; do them only if 0.19 is already a breaking release.

Not recommended: renaming `NumFeaturesIn`/`FeatureScores` (entrenched),
`IndexSelector Features` (≥35 sites; alias only), `PolyOrder`, `Coef` →
`Coefficients` (64 test refs for the majority name), `RobustPCA Alpha`
(literature term), `plot.permutation Alpha` (significance level is the
natural parameter of a test).

---------------------------------------------------------------------------

## Status: 0.20 axis-naming pass and 0.19 leftovers

> **Status:** done for 0.20 (see CHANGELOG `[Unreleased]`). Inventory taken
> with `grep` over the `arguments` blocks (`options.`/`opts.` lines),
> `properties` blocks and help of every public file, then over `tests/`,
> `examples/`, `docs/`, `skills/`, `tools/` and the fixtures.

### (b)2 `Axis` as a dimension — removed

The 0.19 aliases `SavGol`/`ModifiedSincFilter`/`PoissonScaler` `Axis`
(option and property, = `Dimension`) are deleted; no call site in the
repository used them. `Axis` now only means axis values.

### (b)7 / 1.8 / 1.9 spectral-axis names — inventory and decision

User-facing name → `Axis` / `AxisUnits` / `AxisLabel`; the old name is a
deprecated alias (options through `deprecatedOption`, properties as Hidden
Dependent aliases).

| File | Old name (kind) | New name | Done |
|---|---|---|---|
| `preprocessing.RangeSelector`, `IndexSelector`, `PeakNormalizer`, `BandNormalizer`, `ConstantBaseline`, `ReferenceBaseline` | `XAxis` (option + property) | `Axis` | alias |
| `inspector.PLSInspector`, `PCAInspector` (property on `internal.ModelInspector`) | `XAxis` (option + property) | `Axis` | alias |
| `inspector.PreprocessingInspector`, `ScreeningInspector` | `XAxis` (option + property) | `Axis` | alias |
| `ModelInspector.createInfluenceExplorer` | `XAxisLabel` (option) | `AxisLabel` | alias |
| `inspector.summarizeWorkflow` | `XAxis`, `XAxisUnits` (options) | `Axis`, `AxisUnits` | alias |
| `inspector.modelContributions` | `XAxis` (option) | `Axis` (result gains `Axis`) | alias |
| `monitoring.BatchMonitor` | `XAxis` (property; report field) | `Axis` (report gains `Axis`) | alias |
| `validation.propagateSpectralUncertainty` | `XAxis` (option) | `Axis` | alias |
| `plotting.plotBootstrapCI` | `XAxis` (option) | `Axis` | alias |
| `plotting.InfluenceExplorer` | `XAxis`, `XAxisLabel` (options) | `Axis`, `AxisLabel` | alias |
| `plotting.DetectionPerformancePlot` | `Wavelengths` (option) | `Axis` | alias |
| `explain.plotImportance` | `XAxis` (option; data field) | `Axis` (data gains `Axis`) | alias |
| `detection.iterativeTargetDetection`, `applyTargetDetection`, `scoreTargetTiles` | `XAxis`, `XAxisUnits` (options) | `Axis`, `AxisUnits` | alias |

Kept, with the reason:
- `Metadata.XAxis`, `XAxisUnits`, `XAxisFromData`: the metadata struct
  passed between steps (used in ~90 files); plumbing, documented in
  `docs/DATA.md`.
- Result and stored-model fields that already carried the name
  (`bootstrapPLS/PCA` `XAxis`/`XAxisLabel`, `selectionStability`, `screenPLS`
  `ElitePool`, `PreprocessingInspector.getStepData`, detector
  `Model.XAxis`/`XAxisUnits`, reader `Metadata`, `datasets.loadStudy`,
  `FeatureSchema.Schema`): renaming them would break saved results and
  models; the functions that echo a renamed option add `Axis` next to the
  old field instead.
- `plot.landscape` `XAxis`/`YAxis`: the two coordinates of a 2-D map, not a
  spectral axis; `Axis`/`YAxis` would lose the pairing.
- `adaptation.XAxisInterpolator` `CommonXAxis`: not in this audit; the class
  name itself carries `XAxis`, so rename both together if ever.
- `FittedAxis` (preprocessing): the axis resolved at fit (option or data),
  a different quantity from the `Axis` option; keeps its name.
- `getPreprocessedXAxis` (inspector methods), `YResidualsPlot` `XValues`,
  `replayReferenceRun` `ScanAxis`/`LibraryAxis`: methods or other axes.

### Other 0.19 leftovers

| Item | Decision |
|---|---|
| 2.22 `Response` by name: `plot.coefficients`, `plot.pipeline` | done (`mustBeResponse`/`responseIndex`) |
| 2.22 `plot.designSpace` | skipped: a `ResponseSurfaceModel` has no response names |
| 1.13 `UMAP MaxEpochs` | → `MaxIterations` (alias); `TransformEpochs` and `PairedBarlowRegressor Epochs` not in scope |
| 1.19 `iterativeTargetDetection QConfidence` | → `Confidence` (alias, default 0.999) |
| 1.29 `ShowMetricsBox` (`plotMCCVOutliers`, `plotDesignSpace`), `AddStats` (`ResidualDistributionPlot`), `ShowStatistics` (`InnerRelationsPlot.show/render`) | → `ShowMetrics` (alias) |
| 1.12 `CovSelSelector ScaleResponses` | skipped: the audit recommends `Scale` for X scaling of models only; this scales Y, so `Scale` would mislead |
| 1.12 `DModX MeanCentered` | skipped: states whether the model was centred, not a scaling switch; not recommended |
| 2.10 `RelativeScoreTolerance` | skipped: optional in the audit and a new behaviour, not a rename |
| 1.12 `TSNE/UMAP Standardize`, `SpectralSpaceTransform WithStd` | still open (not part of this pass) |

## Status: 0.20 removal of the 0.19 aliases

> **Status:** done for 0.20. The names that 0.19 deprecated (CHANGELOG
> `[0.19.0]` → Deprecated) are deleted: the old option is no longer declared
> in the `arguments` block, so MATLAB rejects it as an unknown name-value
> argument; the hidden Dependent alias properties and their get/set methods
> are gone. No "was removed" error was added. The old → new table for users
> is in [`docs/INSTALLATION.md`](../INSTALLATION.md#upgrading-from-019).

Removed (items of sections (a) and (b) above):

| Item | Removed alias | Kept name |
|---|---|---|
| (b)1 | `Groups`, `GroupNames` for variable groups (explain ×5, `BlockScaler`) | `VariableGroups`, `VariableGroupNames` |
| (b)3 | `RandomState` (16 constructors and functions; property on 7 classes and `Augmenter`) | `Seed` |
| (b)5 | `SPORT` `Components` | `NumComponents` |
| (b)6 | `MetadataFunctionTransformer` `Metadata` (constructor) | `MetadataFields` |
| (b)8 | `NumTargets`, `Iterations`, `StopReason`, `ConvergenceStatus`, `ComponentsFitted`, `QThreshold`, `T2Threshold` (hidden properties) | `NumResponses`, `NumIterations`, `TerminationReason`, `NumComponentsFitted`, `QLimit`, `T2Limit` |
| (b)9 | `SVMDA` `Standardize` | `Scale` (default `true`) |
| (b)10 | `Ridge` (`SBC`, `ConsistencyRegressor`, `StreamingRX`); `PLS`/`PLSDA` `Copy` (option and stored property, no replacement) | `Regularization` |
| 1.x responses | `TargetIndex`, `ResponseIndex`, `YColumns` | `Response` |
| 1.x validation and test sets | `XVal`, `YVal`, `XValScores`, `YValScores`, `ValColorBy`, `ValAnnotations`, `ValSampleIDs`, `ValOriginalRows`, `TestSpectra`, `TestResponses`, `ValidationResult`, `CVResult` | `XValidation`, `YValidation`, `XValidationScores`, `YValidationScores`, `ValidationColorBy`, `ValidationAnnotations`, `ValidationSampleIDs`, `ValidationOriginalRows`, `XTest`, `YTest`, `CrossValidation` |
| 1.x model settings | `RobustPCA`/`RobustPLS` `Cutoff`; `RecursivePLSSelector` `Iterations` | `Confidence`; `MaxIterations` |
| 1.x preprocessing | `AsLS` `Penalty`; `ArPLS` `Ratio`; `SolverType`; `MaxIterAfterWarmstart`; `PQN` `ReferenceSpectrum=`; `VSN` `Tolerance` | `Asymmetry`; `Tolerance`; `Solver`; `MaxIterationsAfterWarmStart`; `Reference=`; `ResidualTolerance` |
| 1.x resampling and design | `mccvOutlierMap` `NumIterations`/`TrainFraction`; `makeSplits` `Repeats`; `doe.design` `NumTries`; `ResponseSurfaceModel.predict` `Alpha`; `permutationImportance` `Metric`; `kernelTwoSampleTest` `Bandwidth` | `NumResamples`/`SampleFraction`; `NumRepeats`; `NumStarts`; `Confidence` (= 1 − `Alpha`); `Scoring`; `KernelScale` |
| 1.x plot targets | `Axes` (`plotMCCVOutliers`, `plotDesignSpace`, `explain.plotImportance`); `Figure` (`plotBootstrapCI`) | `Parent` |

Kept on purpose:

- The 0.20 deprecations of the section above (`XAxis`, `XAxisUnits`,
  `XAxisLabel`, `Wavelengths`, `QConfidence`, `UMAP` `MaxEpochs`,
  `ShowMetricsBox`, `AddStats`, `ShowStatistics`) and the machinery
  (`patworks.internal.deprecatedOption`, `deprecationWarning`,
  `patworks:arguments:AliasConflict`).
- Result-struct fields. 0.19 added the new field next to the old one
  (CHANGELOG `[0.19.0]` → Added) and did not deprecate the old field:
  `permutationImportance` `Groups`, `GroupNames`, `Metric`;
  `permutationShapley` `Groups`, `GroupNames`; `PredictionGateway` details
  `TargetIndex`; `limitOfDetection`
  `YColumns`; `mccvOutlierMap` `NumIterations`, `TrainFraction`;
  `kernelTwoSampleTest` `Bandwidth`; `BatchMonitor.compare` `QThreshold`,
  `T2Threshold`; `RobustPCA`/`RobustPLS` settings `Cutoff`, `RandomState`;
  `doe.design` `NumTries`; `MCR` `ConvergenceStatus`; `orthomax` and
  `iterativeTargetDetection` `StopReason`; `plsInnerRelations` and
  `writeModelReport` `NumTargets`; `ResponseSurfaceModel.predict` details
  `Alpha`. `patworks.plot.shapley` and `report.internal.recordedSeeds` read
  some of them. Removing them is a separate breaking change.
- The stored `PQN.ReferenceSpectrum` property (only the option name went).
- The non-deprecating synonyms of 0.19 (`SpectralData` `SampleID=`,
  `makeSplits` `Classes=`, `nestedValidate` `OuterSplits=`, `XScale`,
  `Limit`, `XLoadings`).
- Error identifiers that carry an old word (`patworks:explain:TargetIndex`,
  `patworks:explain:Groups`, `patworks:explain:Metric`): identifiers are not
  renamed with options; the messages name the current options.

`functionSignatures.json` and `tests/fixtures/minimal_calls.json` never
listed the aliases, so they did not change. `tests/ApiAliasTest.m` keeps the
0.20 alias cases and checks a sample of the removed names (rejected option,
missing property). Reference fixtures: `upstream_reference.json` now passes
`MetadataFields` to `MetadataFunctionTransformer` (generator
`tools/reference_adaptation.py`), and `ModelsReferenceTest` drops the
reference library's `Copy` flag before it builds the PATworks model.
