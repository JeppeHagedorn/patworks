# Using PATworks MATLAB with an Agent

Start with the portable [PATworks MATLAB skill](skills/patworks-matlab/SKILL.md): it routes a task to one short, stand-alone module with runnable examples. The table below points to the fuller guides in `docs/`, starting with the [PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md).

## Quick Routing by Task

| Goal | Entry Point & Guide |
| --- | --- |
| **Develop & validate a PAT calibration** | `demoPATDevelopment` · [PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md) |
| **Design splits, tune components & select wavelengths** | `makeSplits`, `plsPathSearch`, `FoldPLSSelector`, `SPASelector`, `MCUVESelector`, `CARSSelector`, `CovSelSelector`, `RecursivePLSSelector`, `nestedValidate` · [Validation](docs/VALIDATION.md) · [Model selection](docs/MODEL_SELECTION.md) |
| **Compare two models on identical held-out specimens** | `patworks.metrics.pairedModelComparison`, `plotPairedModelComparison`, `patworks.validation.writePairedModelReport` · [Paired comparison](docs/PAIRED_MODEL_COMPARISON.md) |
| **Assess analytical method performance** | `patworks.validation.assessMethodPerformance`, `methodPerformanceApp` (study tables from any method), `writeMethodPerformanceReport`, `patworks.app.Validation` (PATworks models) · [Method performance](docs/UNCERTAINTY.md#assess-an-analytical-procedure) |
| **Inspect preprocessing, latent diagnostics & influence** | `PCAInspector`, `PLSInspector`, `PreprocessingInspector`, `summarizeWorkflow`, `OutlierTriagePlot`, `mccvOutlierMap`, `InfluenceExplorer`, `InnerRelationsPlot`, `normalizationReport` · [Diagnostics](docs/DIAGNOSTICS.md) · [Normalization QC](docs/PREPROCESSING.md#inspect-normalization-scan-by-scan) |
| **Monte Carlo, MCMC, QbD Design Space & Uncertainty** | `bayesianCLS`, `designSpaceMC`, `plotDesignSpace`, `propagateSpectralUncertainty`, `bootstrapPLS` (`wild`/`moving-block`/`QueryX` JaB+/`sup-t`), `SplitConformalRegressor` · [Uncertainty](docs/UNCERTAINTY.md) · [DoE](docs/DOE.md) |
| **Mixture IOT, Net Analyte Signal, ITD & Streaming RX** | `CLS(Algorithm="iot")`, `bayesianCLS`, `fitNetAnalyteSignal`, `iterativeTargetDetection`, `StreamingRX` · [Mixture & selectivity](docs/MODELS.md#mixtures-cls-iot-mcr-and-net-analyte-signal) · [Target detection](docs/TARGET_DETECTION.md) |
| **Process monitoring, drift & reference-run replay** | `BatchMonitor`, `ResidualControlChart`, `kernelTwoSampleTest`, `movingBlockSD`, `variogram`, `replayReferenceRun`, `traceRunPrediction` · [Monitoring](docs/MONITORING.md) |
| **Guided Live Editor lessons** | `beerPLSCalibration`, `beerPipelineScreening`, `cornCalibrationTransfer`, `beerInnerRelations` · [Curriculum catalog](docs/LEARN_CURRICULUM.json) · [Learn opening guide](examples/learn/README.md) |

## Portable Skill & Contributor Agent Skills

- **End-user / workflow skill (distributable):** [`skills/patworks-matlab/SKILL.md`](skills/patworks-matlab/SKILL.md) is a short router: the rules, the script template and a table that sends a task to one module in [`references/`](skills/patworks-matlab/references/) (data, import-files, plotting, preprocessing, calibration, validation, model-selection, diagnostics, exploration, apps, apps-modelling, reporting, advanced, readable-scripts). Each module is a few thousand characters, stands alone and needs neither the source nor `docs/`, so a small model can write a correct script from the router plus one module. It works with any agent: copy the `patworks-matlab` folder into the agent's skill directory, or paste `SKILL.md` and the module it names into the conversation. PATworks never modifies personal agent configurations automatically.
- **How the skill is kept true:** `tests/SkillExamplesTest.m` runs every MATLAB block of the skill (asserting each `isequal(...)   % true` line, such as an app's result against its generated code), checks that every `patworks.*` name and option it mentions exists, and holds the router and each module to a size budget. `python3 tools/runSkillTrial.py` gives the tasks in `tests/fixtures/skillTrials/tasks.json` to a small model that can read only the skill, stores the scripts it writes and records which files it read; `tests/SkillTrialScriptsTest.m` runs those scripts. When a script fails, correct the skill text and regenerate; never edit the script.
- **Repository contributor skill & path-scoped rules (Claude Code):** [`CLAUDE.md`](https://github.com/JeppeHagedorn/patworks/blob/main/CLAUDE.md) holds the project conventions, [`.claude/skills/patworks-dev/SKILL.md`](https://github.com/JeppeHagedorn/patworks/blob/main/.claude/skills/patworks-dev/SKILL.md) the change workflow, and [`.claude/rules/`](https://github.com/JeppeHagedorn/patworks/tree/main/.claude/rules) the numerics and plotting rules that load when matching files are edited.

Executable generated-data recipes (`patworksRecipe("<name>")`):
- Core calibration & validation: `"basic"`, `"nested"`, `"cvdesign"`, `"contributions"`, `"glsw"`, `"uncertainty"`, `"schema"`, `"svm"`
- Explainability, DoE, MC/MCMC, triage, monitoring, stability & multiway: `"explain"`, `"doe"`, `"montecarlo"`, `"triage"`, `"monitoring"`, `"stability"`, `"multiinterval"`, `"multiway"`

## Contributor & Agent Conventions

- **Target release:** MATLAB R2026b (native `patworks.*` namespace; no external PLS_Toolbox, DataSet, or Python runtime dependencies).
- **Visual consistency:** All plots and HTML reports use **Viridis** for continuous scales, **tab10** for categorical series (`#E15759` coral red for thresholds/exclusions), `Helvetica` 14 pt typography, 1-based MATLAB coordinates, interactive DataTips, and explicit chemometric model-spec annotations ([`docs/VISUAL_STYLE.md`](docs/VISUAL_STYLE.md)).
- **Parallel policy:** Model-selection and resampling APIs default to `NJobs="auto"` (up to 6 workers, reusing caller pools); pass `NJobs=1` or `[]` for serial execution ([`docs/PARALLEL_EXECUTION.md`](docs/PARALLEL_EXECUTION.md)).
- **Verification:** Run `runPATworksTests` or `buildtool` on MATLAB R2026b whenever modifying public behavior, and update affected `help` blocks, `README.md`, and `SKILL.md` references. See [`docs/history/RELEASE.md`](docs/history/RELEASE.md) for version history.
