# PATworks guides

![The PATworks workflow: load data, preprocess, model, validate and choose; then diagnose and explain, report and hand over, transfer, monitor](figures/workflow-map.svg)

**Where to start**

- **New to PATworks?** [Getting started](GETTING_STARTED.md) goes from
  bundled spectra to a cross-validated, test-set-checked PLS model and its
  plots in about ten minutes.
- **Prefer to learn by doing?** [Find a Learn lesson](LEARN.md) by
  question and open it directly in MATLAB.
- **Seeing NaN or an imputation warning?** [Check missing values in PCA and PLS](MISSING_DATA.md)
  before reporting prediction error.
- **Know chemometrics, new to the toolbox?** Read the
  [Concepts](concepts/README.md): spectra and their axis, pipelines,
  leakage, the optimism of choosing, latent variables and orthogonal
  filters, each in a page with a runnable example.
- **Prefer windows?** [Apps](APPS.md) opens with a worked Workbench session
  on the beer data: nine windows, one per stage, and one script at the end.
- **Met an unfamiliar word?** The [Glossary](GLOSSARY.md) defines the
  statistics (T², Q, DModX, RMSECV, SEP, MCC, ...) and the PATworks terms
  (recipe, curation, hand-off, stale stage, Restore, ...).
- **Looking for a method?** The [Method catalogue](methods/README.md) lists
  every public class and function by namespace, with a one-line summary and
  its options. The "Which one do I use?" table at the top of each guide below
  helps you choose between them for one stage.

**The workflow, stage by stage**

| Stage | Guides | Concepts |
| --- | --- | --- |
| 1 Load data | [Data](DATA.md) | [Spectra and their axis](concepts/SPECTRA.md) |
| 2 Preprocess | [Preprocessing](PREPROCESSING.md) | [Pipelines](concepts/PIPELINES.md), [Leakage](concepts/LEAKAGE.md), [Orthogonal filters](concepts/ORTHOGONAL.md) |
| 3 Model | [Models](MODELS.md) | [Reading a latent-variable model](concepts/LATENT_VARIABLES.md), [Maps keep neighbours](concepts/EMBEDDINGS.md) |
| 4 Validate and choose | [Validation](VALIDATION.md), [Model selection](MODEL_SELECTION.md) | [Leakage](concepts/LEAKAGE.md), [Optimism](concepts/OPTIMISM.md) |
| 5 Diagnose and explain | [Diagnostics](DIAGNOSTICS.md), [Explainability](EXPLAINABILITY.md), [Uncertainty](UNCERTAINTY.md) | |
| 6 Report and hand over | [Reports](REPORTS.md), [Validation reports](VALIDATION_REPORTS.md) | |
| 7 Transfer | [Calibration transfer](CALIBRATION_TRANSFER.md) | |
| 8 Monitor | [Monitoring](MONITORING.md) | |

Every figure comes from a `patworks.plot` function ([Plotting](PLOTTING.md)).
Each guide opens with a "Which one do I use?" table and a runnable example on
bundled data, then gives the details and references. The same pages are in
MATLAB's documentation browser: `doc`, then **Supplemental Software >
PATworks** (desktop MATLAB).

## Start here

| Guide | Read it when you want to |
| --- | --- |
| [Learn by doing](LEARN.md) | Choose a lesson, open it in the Live Editor and inspect the result |
| [Missing values in PCA and PLS](MISSING_DATA.md) | Handle gaps in measurements and responses and check convergence |
| [Concepts](concepts/README.md) | Understand how PATworks works: pipelines, leakage, the optimism of choosing, reading LV models |
| [Getting started](GETTING_STARTED.md) | Go from data to a validated model and plots, and find the next guide |
| [Installation](INSTALLATION.md) | Install the toolbox or run from a checkout; names removed since 0.19 |
| [Data](DATA.md) | Load bundled studies, wrap your own spectra in `SpectralData`, read SPC/OPUS/text files |
| [Plotting](PLOTTING.md) | Find the `patworks.plot` function for your question, combine and save figures |
| [Apps](APPS.md) | Work in windows: the Workbench, eleven windows for calibrations (data, explore, CV scheme, preprocessing, variable selection, model, compare, classification, diagnostics, validation, predict) and two for designed experiments (experiment, response surface), each handing back ordinary objects and the script that makes them |
| [Glossary](GLOSSARY.md) | Look up a chemometric statistic or a PATworks term, with its formula and the guide that uses it |
| [Method catalogue](methods/README.md) | Look up any class or function: what it does, its options, where its source is |

## Building a calibration

| Guide | Read it when you want to |
| --- | --- |
| [Preprocessing](PREPROCESSING.md) | Choose scatter, baseline, smoothing, scaling and normalization steps, and compare them without leakage |
| [Validation](VALIDATION.md) | Design CV folds (groups, batches, time), nest a search, use a test set |
| [Model selection](MODEL_SELECTION.md) | Choose the number of LVs, search preprocessing, screen pipelines, select wavelengths (iPLS, CARS, CovSel) |
| [Models](MODELS.md) | Choose a model: PLS, PCR, robust, multiway, multiblock (SPORT), mixtures, classification |
| [Diagnostics](DIAGNOSTICS.md) | Find unusual samples (T², Q, Cook's distance), see why, check inner relations |
| [Uncertainty](UNCERTAINTY.md) | Bootstrap coefficients and VIP, prediction intervals, method performance and regression statistics |
| [Paired model comparison](PAIRED_MODEL_COMPARISON.md) | Decide whether a new model beats the current one on the same samples |
| [Explainability](EXPLAINABILITY.md) | Permutation importance, Shapley values, PDP and ALE for a fitted model |

## Deployment and monitoring

| Guide | Read it when you want to |
| --- | --- |
| [Calibration transfer](CALIBRATION_TRANSFER.md) | Move a model to another instrument (DS, PDS, SST, domain-invariant PLS) and test for a changed population |
| [Monitoring](MONITORING.md) | Watch predictions and residuals over time (EWMA, CUSUM), replay reference runs, choose the next sample to assay |
| [PAT development workflow](PAT_DEVELOPMENT_WORKFLOW.md) | Follow one calibration from reportable units to handoff |
| [Reports](REPORTS.md) | Hand over a calibration or classifier as one HTML file (or HTML, JSON, CSV, Markdown, PDF) in one call, or build your own report |
| [Validation reports](VALIDATION_REPORTS.md) | Write HTML/JSON/CSV reports of completed validation runs |
| [Detection performance](DETECTION_PERFORMANCE.md) | Choose and check a detection threshold for a binary decision |
| [Target detection](TARGET_DETECTION.md) | Search a spectral image for a known material |
| [Spectral distances](SPECTRAL_DISTANCES.md) | Measure how far spectra are from reference spectra |

## Design, extensions and running

| Guide | Read it when you want to |
| --- | --- |
| [Design of experiments](DOE.md) | Plan runs, fit response surfaces, find the best setting, choose the next runs round by round, decompose designed spectral experiments (ASCA) |
| [Handoff](HANDOFF_EXPANSION.md) | Refuse spectra with another axis, order or units (`FeatureSchema`), correct axis shifts, import files, write a model report, export a fitted model as standalone Python or Java (`exportModel`, `exportBundle`) |
| [Parallel execution](PARALLEL_EXECUTION.md) | Run searches and CV in parallel, or force serial runs |
| [Performance](PERFORMANCE.md) | Time your own workflow; which repeated PLS fits are computed together, what that gains and how to switch it off |
| [Error and warning identifiers](ERROR_IDS.md) | Catch or silence one error or warning: every identifier with its message and the functions that raise it |
| [Visual style](VISUAL_STYLE.md) | The palette, typography and interaction rules every figure follows |
| [Continuous integration](CI.md) | How the test suite runs on GitHub Actions |
| [Architecture](ARCHITECTURE.md) | For contributors: the base classes, the shared internal patterns, the app layer and how to add a public method |

## Elsewhere in the repository

- [Learn lessons](LEARN.md): short Live Scripts, one
  question per section, on the bundled studies.
- [Demos](../examples/README.md): runnable scripts for every method family;
  `tabletsChemometricWalkthrough` is the reference walkthrough.
- [design/](https://github.com/JeppeHagedorn/patworks/tree/main/docs/design): design notes and plans for contributors.
- [history/](https://github.com/JeppeHagedorn/patworks/tree/main/docs/history): release records and retired planning documents.
- [Dataset credits](../third_party/PUBLIC_STUDIES_NOTICE.md) and
  [licence](../LICENSE).
