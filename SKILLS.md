# Using PATworks MATLAB with an Agent

Start with the portable [PATworks MATLAB skill](skills/patworks-matlab/SKILL.md) and the [PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md).

## Quick Routing by Task

| Goal | Entry Point & Guide |
| --- | --- |
| **Develop & validate a PAT calibration** | `demoPATDevelopment` · [PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md) |
| **Design splits, tune components & select wavelengths** | `makeSplits`, `plsPathSearch`, `FoldPLSSelector`, `SPASelector`, `MCUVESelector`, `CARSSelector`, `CovSelSelector`, `RecursivePLSSelector`, `nestedValidate` · [Validation](docs/VALIDATION.md) · [Model selection](docs/MODEL_SELECTION.md) |
| **Compare two models on identical held-out specimens** | `patworks.metrics.pairedModelComparison`, `plotPairedModelComparison`, `patworks.validation.writePairedModelReport` · [Paired comparison](docs/PAIRED_MODEL_COMPARISON.md) |
| **Assess analytical method performance** | `patworks.validation.assessMethodPerformance`, `methodPerformanceApp`, `writeMethodPerformanceReport` · [Method performance](docs/UNCERTAINTY.md#assess-an-analytical-procedure) |
| **Inspect preprocessing, latent diagnostics & influence** | `PCAInspector`, `PLSInspector`, `PreprocessingInspector`, `summarizeWorkflow`, `OutlierTriagePlot`, `mccvOutlierMap`, `InfluenceExplorer`, `InnerRelationsPlot`, `normalizationReport` · [Diagnostics](docs/DIAGNOSTICS.md) · [Normalization QC](docs/PREPROCESSING.md#inspect-normalization-scan-by-scan) |
| **Monte Carlo, MCMC, QbD Design Space & Uncertainty** | `bayesianCLS`, `designSpaceMC`, `plotDesignSpace`, `propagateSpectralUncertainty`, `bootstrapPLS` (`wild`/`moving-block`/`QueryX` JaB+/`sup-t`), `SplitConformalRegressor` · [Uncertainty](docs/UNCERTAINTY.md) · [DoE](docs/DOE.md) |
| **Mixture IOT, Net Analyte Signal, ITD & Streaming RX** | `CLS(Algorithm="iot")`, `bayesianCLS`, `fitNetAnalyteSignal`, `iterativeTargetDetection`, `StreamingRX` · [Mixture & selectivity](docs/MODELS.md#mixtures-cls-iot-mcr-and-net-analyte-signal) · [Target detection](docs/TARGET_DETECTION.md) |
| **Process monitoring, drift & reference-run replay** | `BatchMonitor`, `ResidualControlChart`, `kernelTwoSampleTest`, `movingBlockSD`, `variogram`, `replayReferenceRun`, `traceRunPrediction` · [Monitoring](docs/MONITORING.md) |
| **Guided Live Editor studies (20 sheets)** | `beerPLSCalibration`, `beerPipelineScreening`, `cornCalibrationTransfer`, `beerInnerRelations` · [Curriculum catalog](docs/LEARN_CURRICULUM.json) · [Learn opening guide](examples/learn/README.md) |

## Portable Skill & Contributor Agent Skills

- **End-user / workflow skill (distributable):** [`skills/patworks-matlab/SKILL.md`](skills/patworks-matlab/SKILL.md) alongside its `scripts/patworksRecipe.m` runner. Copy the entire `patworks-matlab` folder into an agent's skill directory if desired; PATworks never modifies personal agent configurations automatically.
- **Repository contributor skill & path-scoped rules (Claude Code):** [`CLAUDE.md`](CLAUDE.md) holds the project conventions, [`.claude/skills/patworks-dev/SKILL.md`](.claude/skills/patworks-dev/SKILL.md) the change workflow, and [`.claude/rules/`](.claude/rules/) the numerics and plotting rules that load when matching files are edited.

Executable generated-data recipes (`patworksRecipe("<name>")`):
- Core calibration & validation: `"basic"`, `"nested"`, `"cvdesign"`, `"contributions"`, `"glsw"`, `"uncertainty"`, `"schema"`, `"svm"`
- Explainability, DoE, MC/MCMC, triage, monitoring, stability & multiway: `"explain"`, `"doe"`, `"montecarlo"`, `"triage"`, `"monitoring"`, `"stability"`, `"multiinterval"`, `"multiway"`

## Contributor & Agent Conventions

- **Target release:** MATLAB R2026b (native `patworks.*` namespace; no external PLS_Toolbox, DataSet, or Python runtime dependencies).
- **Visual consistency:** All plots and HTML reports use **Viridis** for continuous scales, **tab10** for categorical series (`#E15759` coral red for thresholds/exclusions), `Helvetica` 14 pt typography, 1-based MATLAB coordinates, interactive DataTips, and explicit chemometric model-spec annotations ([`docs/VISUAL_STYLE.md`](docs/VISUAL_STYLE.md)).
- **Parallel policy:** Model-selection and resampling APIs default to `NJobs="auto"` (up to 6 workers, reusing caller pools); pass `NJobs=1` or `[]` for serial execution ([`docs/PARALLEL_EXECUTION.md`](docs/PARALLEL_EXECUTION.md)).
- **Verification:** Run `runPATworksTests` or `buildtool` on MATLAB R2026b whenever modifying public behavior, and update affected `help` blocks, `README.md`, and `SKILL.md` references. See [`docs/history/RELEASE.md`](docs/history/RELEASE.md) for version history.
