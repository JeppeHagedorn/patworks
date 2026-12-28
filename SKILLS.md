# Using PATworks MATLAB with an Agent

**Writing an analysis?** Start with the portable [PATworks MATLAB skill](skills/patworks-matlab/SKILL.md): a short router with one runnable PLS script that sends a task to one stand-alone module with runnable examples. **Changing the toolbox?** Use the contributor skill [patworks-dev](https://github.com/JeppeHagedorn/patworks/blob/main/.claude/skills/patworks-dev/SKILL.md). For hands-on MATLAB practice open the [Learn lessons](docs/LEARN.md). The table further below points to the fuller guides in `docs/`, starting with the [PAT development workflow](docs/PAT_DEVELOPMENT_WORKFLOW.md).

## Give a small model just enough context

Give the assistant the `skills/patworks-matlab` folder if it can read files. Otherwise paste its `SKILL.md` and the module for the requested result. A checkout prints exactly that text with Python 3 (standard library only; no model is called):

```sh
python3 tools/skillContext.py                              # modules and their size with the router
python3 tools/skillContext.py missing-data                 # the router and one module
python3 tools/skillContext.py model-selection validation   # the router and two modules
```

Keep private data local: a field list, the dimensions and the split policy are usually enough to write the script.

| Task | Start with | What to check in the answer |
| --- | --- | --- |
| Fit a fixed PLS model and report test error | the router alone | uses the object `fit` returns; RMSEP labelled with units |
| PLS fit, CV and test errors | [calibration](skills/patworks-matlab/references/calibration.md) | cross-validates the unfitted pipeline |
| Choose components for new batches | [model-selection](skills/patworks-matlab/references/model-selection.md) and [validation](skills/patworks-matlab/references/validation.md) | no batch crosses a fold boundary |
| Score incomplete spectra | [missing-data](skills/patworks-matlab/references/missing-data.md) and the [guide](docs/MISSING_DATA.md) | PCA transforms, PLS predicts; calibration imputation stays inside folds and its convergence is checked |
| Join assay values to spectra | [import-files](skills/patworks-matlab/references/import-files.md) | matches sample IDs when the order differs |
| Export a model to Python or Java | [exporting](skills/patworks-matlab/references/exporting.md) and the [guide](docs/HANDOFF_EXPANSION.md#export-a-fitted-model-to-python-or-java) | exports the fitted pipeline, not the last step; gaps go through a leading imputer; embedding training rows is a deliberate choice |
| Plan an experiment and confirm the best setting | [experiments](skills/patworks-matlab/references/experiments.md) and the [guide](docs/DOE.md) | states the assumed scatter before the runs; a predicted best setting is checked with new runs |
| Choose the next runs from the results so far | [experiments](skills/patworks-matlab/references/experiments.md) and the [guide](docs/DOE.md#which-run-next) | asks first whether a plan would do; joins the sheets of all rounds; never calls the setting an optimum |
| Inspect unusual samples | [diagnostics](skills/patworks-matlab/references/diagnostics.md) | keeps flagged rows visible for review |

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
| **Export a fitted model to standalone Python or Java** | `patworks.io.exportModel`, `patworks.io.exportBundle` (verifiers; `assess` with T², Q and leverage flags, `LimitMethod`; `AllowTrainingData`, `AllowNonconvergedEM`) · [Handoff](docs/HANDOFF_EXPANSION.md#export-a-fitted-model-to-python-or-java) |
| **Apply a model to new data; compare recipes in a window** | `patworks.app.Predict`, `openPredict` and `importData` of `patworks.app.Workbench`, `patworks.app.Compare` · [Apps](docs/APPS.md) |
| **Choose the next runs round by round, and when to stop** | `suggestRuns`, `addRuns`, `joinResults`, `GaussianProcessModel`, `demoNextRuns`, `experimentalOptimization` (lesson) · [Which run next?](docs/DOE.md#which-run-next) |
| **Plan an experiment and find the best setting in windows** | `patworks.app.Experiment`, `patworks.app.ResponseSurface` · [Apps](docs/APPS.md#experiment) · [DoE](docs/DOE.md) |
| **Report RPD with its denominator** | `patworks.metrics.rpd` (SD/RMSE by default, `Denominator="sep"` for SD/SEP), `regressionStatistics`; SD/RMSE in the Model, Compare, Validation and Predict windows and the Workbench Summary · [Validation](docs/VALIDATION.md) |
| **Check which PATworks copy MATLAB uses** | `patworks.doctor` · [Installation](docs/INSTALLATION.md) |
| **Guided Live Editor lessons** | `beerPLSCalibration`, `beerPipelineScreening`, `cornCalibrationTransfer`, `beerInnerRelations`, `beerMissingBands`, `beerImputationCheck` · [Learn finder](docs/LEARN.md) · [Curriculum catalog](docs/LEARN_CURRICULUM.json) · [Learn opening guide](examples/learn/README.md) |

## Portable Skill & Contributor Agent Skills

- **End-user / workflow skill (distributable):** [`skills/patworks-matlab/SKILL.md`](skills/patworks-matlab/SKILL.md) is a short router (about 3,900 characters): what the skill is for (analysis scripts, not source maintenance), a table that sends a task to one module in [`references/`](skills/patworks-matlab/references/) (data, import-files, plotting, preprocessing, calibration, validation, model-selection, missing-data, diagnostics, exploration, apps, apps-modelling, apps-workflow, experiments, reporting, exporting, advanced, readable-scripts), the three companion skills, a short runnable PLS script that shows the expected shape, and the rules. Each module is a few thousand characters, stands alone and needs neither the source nor `docs/`, so a small model can write a correct script from the router plus one module. It works with any agent: copy the `patworks-matlab` folder into the agent's skill directory, or paste `SKILL.md` and the module it names into the conversation. PATworks never modifies personal agent configurations automatically.
- **Companion skills (distributable, stand-alone):** [`patworks-grouped-validation`](skills/patworks-grouped-validation/SKILL.md) audits nested validation when replicate scans, specimens, batches or time order constrain the folds (`nestedValidate` with `Groups=`, `InnerDesign`, `InnerSplitsOriginal`, forward `"group-time"` folds); [`patworks-normalization-qc`](skills/patworks-normalization-qc/SKILL.md) traces flat, non-finite or tiny-divisor spectra through a fitted normalization step (`normalizationReport`); [`patworks-paired-comparison`](skills/patworks-paired-comparison/SKILL.md) compares two models on matched held-out predictions with cluster-bootstrap intervals (`pairedModelComparison`). Each is one `SKILL.md` with its own trigger description; install it next to `patworks-matlab` when the work needs it. They are separate folders rather than modules of `patworks-matlab` so the router and its module budget stay unchanged for the small-model trials.
- **How the skill is kept true:** `tests/SkillExamplesTest.m` runs every MATLAB block of the skill (asserting each `isequal(...)   % true` line, such as an app's result against its generated code), checks that every `patworks.*` name and option it mentions exists, and holds the router to 6500 and each module to 5000 characters (16500 for the router and two modules; the sum over all modules has no limit, because a task reads only the router and one or two of them); it runs the companion skills' examples and the runnable contributor reference `.claude/skills/patworks-dev/references/numerical-tests.md` the same way, checks their names and options, and holds each companion to 5000 characters. Each task in `tests/fixtures/skillTrials/tasks.json` lists the modules it needs (main one first); `SkillExamplesTest` checks that the router routes them and that its row for one of them is among the three that share the most words with the request, and that it beats the rows of any `notModules` (such as reporting for an export request) (`tools/test_skillContext.py` applies the same rule without MATLAB). `python3 tools/runSkillTrial.py` gives those tasks to a small model that can read only the skill, stores the scripts it writes and records which files it read (it **updates** the saved trial evidence, so run it in a disposable checkout unless you mean to); `tests/SkillTrialScriptsTest.m` runs those scripts. When a script fails, correct the skill text and regenerate; never edit the script. `python3 tools/skillContext.py --audit` recounts the characters of the file sets in the saved trial against the current text (reading volume only, not correctness or speed).
- **Repository contributor skill & path-scoped rules (Claude Code):** [`CLAUDE.md`](https://github.com/JeppeHagedorn/patworks/blob/main/CLAUDE.md) holds the project conventions, [`.claude/skills/patworks-dev/SKILL.md`](https://github.com/JeppeHagedorn/patworks/blob/main/.claude/skills/patworks-dev/SKILL.md) the change workflow (with a reference on independent numerical tests and speed claims), and [`.claude/rules/`](https://github.com/JeppeHagedorn/patworks/tree/main/.claude/rules) the numerics and plotting rules that load when matching files are edited.

Executable generated-data recipes (`patworksRecipe("<name>")`):
- Core calibration & validation: `"basic"`, `"nested"`, `"cvdesign"`, `"contributions"`, `"glsw"`, `"uncertainty"`, `"schema"`, `"svm"`
- Explainability, DoE, MC/MCMC, triage, monitoring, stability & multiway: `"explain"`, `"doe"`, `"montecarlo"`, `"triage"`, `"monitoring"`, `"stability"`, `"multiinterval"`, `"multiway"`

## Contributor & Agent Conventions

- **Target release:** MATLAB R2026b (native `patworks.*` namespace; no external PLS_Toolbox, DataSet, or Python runtime dependencies).
- **Visual consistency:** All plots and HTML reports use **Viridis** for continuous scales, **tab10** for categorical series (`#E15759` coral red for thresholds/exclusions), `Helvetica` 14 pt typography, 1-based MATLAB coordinates, interactive DataTips, and explicit chemometric model-spec annotations ([`docs/VISUAL_STYLE.md`](docs/VISUAL_STYLE.md)).
- **Parallel policy:** Model-selection and resampling APIs default to `NJobs="auto"` (up to 6 workers, reusing caller pools); pass `NJobs=1` or `[]` for serial execution ([`docs/PARALLEL_EXECUTION.md`](docs/PARALLEL_EXECUTION.md)).
- **Verification:** Run `runPATworksTests` or `buildtool` on MATLAB R2026b whenever modifying public behavior, and update affected `help` blocks, `README.md`, and `SKILL.md` references. See [`CHANGELOG.md`](CHANGELOG.md) for version history.
