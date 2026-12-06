# Learn curriculum and walkthrough history

PATworks `0.18.0` includes **18 Learn sheets** for **MATLAB R2026b**: the
original three PATworks walkthroughs and fifteen applied studies (including
`beerBootstrapUncertainty` covering simultaneous `sup-t` bands, wild/moving-block
resampling, and `QueryX` Jackknife+-after-Bootstrap prediction intervals, and
`beerPipelineScreening` covering combinatorial `screenPLS` stage-order physics,
Barry Wise `RMSECV/RMSEC` Pareto screening, and standalone `reconstructScreenedPipeline`
parity).
All use readable ordinary MATLAB sources under `examples/learn/source/`
and `.mlx` companions under `examples/learn/`. The extended studies contain
visible analysis, interpretation and exercises inspired by PLS_Toolbox
demonstration topics; they do not call vendor demo wrappers.

The [curriculum catalog](../LEARN_CURRICULUM.json) records the fifteen extended
filenames, datasets, objectives and local demonstration topics. Use the
[opening guide](../../examples/learn/README.md) for the complete table.

## Historical 0.11.0 migration baseline

The maintained sources use bundled credited numeric beer, iris, corn and Dorrit resources through `patworks.datasets.loadStudy`, and
native model/preprocessing APIs. No external engine, provider directory or
DataSet is needed. `experimentalDesignPlanning` retains simulated responses.
The declared minimum format remains R2024b; current execution is verified
on Windows R2026b Update 1. All **18 final source/live pairs passed** after
rebuilding with light graphics styling and ordinary fitted-model wording.
The three original results are in `artifacts/learn/report.json`; the fifteen
extended results are in `artifacts/learn_extended/report.json`. Seventy-nine
focused public Learn checks, the complete 2,330-case runtime suite, 343
restricted-path cases without Java, native thread/process checks and all
51 demos also passed. The gallery combines its full run with focused
correction and figure-theme reruns, retaining both raw reports.

Consult [release status](RELEASE.md) and the adjacent
`release/0.11.0/VALIDATION.json` for archive-specific validation. Earlier
execution/image counts below remain dated history; current report hashes
identify the final rebuilt source/live bytes.

## Helper-resolution follow-up

A user reported an unrecognized `beerStyleFigures` during **Run All** in
R2024b. Its local definition was present in the file, and the automated
Live Editor execution API did not reproduce that GUI failure in a fresh
process. The fifteen new sheets now avoid file-local helper lookup entirely:
shared styling, cleanup and callback functions live under the qualified
`patworks.internal.learn` namespace included in the runtime.

The regression suite adds fifteen cases that evaluate the lesson bodies
without local function definitions. Regeneration executes each `.mlx`
before its readable `.m` source and records that order in the report.
The corrected course archive uses the separate `fix1` filename; the
original archive and the user's edited historical sheets are preserved.

The repaired sheets passed **58 focused checks**, including all fifteen
independent-scope cases. All fifteen live copies ran before their sources
and retained the original numerical metrics. The fresh
[fix1 full profile](../../artifacts/ci/R2024b_learn_fix1_full/summary.json)
passed **2136/2136 tests from 139 files**, with zero failures or incomplete
results; runtime line coverage was 90.396%. All 52 saved figure snapshots
passed the image checks. Forty-nine have exact decoded-pixel equality to
the previously reviewed images; the remaining three, which include visible
axes toolbars, were inspected directly and passed.

## Choose a starting lesson

Start with [beerPLSCalibration](../../examples/learn/beerPLSCalibration.mlx)
for a complete calibration workflow,
[cornCalibrationTransfer](../../examples/learn/cornCalibrationTransfer.mlx)
for paired instrument transfer, or
[beerInnerRelations](../../examples/learn/beerInnerRelations.mlx)
for corresponding predictor/response scores.

| Learning goal | New sheet names |
| --- | --- |
| Choose preprocessing and calibrate PLS | `beerPreprocessing`, `beerPLSCalibration` |
| Read latent-score relations and sample diagnostics | `beerInnerRelations`, `beerInfluenceDiagnostics` |
| Evaluate interval selection, repeatability and combinatorial screening | `beerIntervalSelection`, `beerSelectionStability`, `beerPipelineScreening` |
| Calibrate prediction intervals and bootstrap bounds | `beerPredictionIntervals`, `beerBootstrapUncertainty` |
| Learn transfer maps and nuisance filters from paired standards | `cornCalibrationTransfer`, `cornGLSWFiltering` |
| Align instrument blocks and compare reference cohorts | `cornMultiblockFusion`, `cornDeploymentMonitoring` |
| Reconstruct held-out fluorescence tensors | `fluorescenceMultiwayModels` |
| Plan factor settings and model explicitly simulated responses | `experimentalDesignPlanning` |

After installing or locating the toolbox:

```matlab
patworks.setup
toolboxRoot = fileparts(fileparts(which('patworks.setup')));
open(fullfile(toolboxRoot,'examples','learn','beerPLSCalibration.mlx'))
```

Run sections in order. Each source leaves intermediate variables, fitted
values, figures and compact `learnResult` metrics for inspection. Readable
`.m` files remain in the separate `source` folder to avoid same-name
MLX/M-file resolution conflicts. They are ordinary scripts, not R2025a
plain-text Live Editor files. They are also distinct from the portable
usage skill's no-figure generated-data recipes.

## New-course data and execution policy

Fourteen extended lessons use the bundled beer, corn or
Dorrit studies with their original author credit and exact numeric identities.
The original three also use bundled public data. `loadStudy` returns plain
numeric/metadata structures; vendor MAT objects and executable providers are
not needed. See [the public-study notice](../../third_party/PUBLIC_STUDIES_NOTICE.md).
The optional MATLAB wine SVM comparison requires Statistics, while native
SVM-DA is available separately. The DoE lesson uses explicitly simulated
responses and native factorial/OLS methods.

Serial teaching searches select `NJobs=1`; Python, network access and PCT are
unnecessary. Automatic scheduling remains available for larger exercises
under the [shared policy](../PARALLEL_EXECUTION.md).

The fifteen extended distributable MLX files contain no saved execution
outputs. Development executed copies, HTML, figures and reports remain under
ignored `artifacts/`. Original saved outputs and earlier full/base/visual
reports describe their recorded source and live-document versions. Every
rebuilt live/source pair must pass the current release's own execution and
source-binding checks.

Preserve the scientific boundaries of each study:

- Beer retains the supplied response-sorted 40/20 calibration/test split.
  Minimum selection CV, complete outer validation and supplied-test error
  answer different questions; that split is not a prospective campaign.
- Conformal residual calibration stays separate from component selection
  and point-model fitting. Marginal coverage depends on exchangeable units;
  twenty observed test outcomes do not establish that assumption.
- Wine columns are measured variables, not a wavelength axis. Class-score
  explanations concern a fitted model and declared intervention/background,
  not calibrated probabilities, chemical specificity or causal effects.
- Corn transfer uses disjoint paired standards and an explicit
  target-to-source direction. Fusion requires all named instrument blocks.
  Monitoring compares paired instrument cohorts without timestamps; its
  descriptive flags are not guaranteed future false-alarm rates.
- Dorrit honors the 23 included samples from the original 27 and declares
  `SampleMode=1`. Original-row IDs differ from sample-axis codes. Held-out
  reconstruction does not establish analyte prediction or unique factors.
- The design lesson's responses are simulated. A bounded candidate with
  high fitted utility is not a measured process optimum.

## Initial new-course validation: execution and visual checks passed

On **14 November 2026**, all **15 source scripts and 15 executed live
copies passed** on **MATLAB R2024b Update 6**. Source/live metrics matched.
The completed [execution report](../../artifacts/learn_extended/report.json)
records **31 source figures and 52 saved inline figure snapshots**; some
figures appear in multiple execution states, so these are different counts.
All **31 source figures passed visual review**, including regenerated
category-label and monitoring-legend layouts. The fifteen clean distribution
copies each retain zero saved figures; licensed-data execution outputs remain
in the separate local artifacts described above. See the
[preview index](../../artifacts/learn_extended/index.html) for the executed studies.

The separate **31 final saved-inline figure presentations also passed
direct visual review** after extraction from the executed MLX files. These
were inspected independently of the full-size source exports. All 52 saved
snapshots passed PNG/header and minimum-width checks; the measured minimum
width was 1200 pixels. Earlier progressive snapshots account for the larger
52-snapshot count and are not counted as additional final presentations.
The final labels, legends and Viridis/tab10 colors are legible and unclipped.

Full-profile CI passed **2121/2121 tests from 138 test files**, with zero
failures, incomplete results or optional-dependency skips. Runtime line
coverage was **90.375%**. Code analysis covered 556 MATLAB files with zero
errors and 43 advisories. The runtime/test source hashes were unchanged
through the full run; focused source/live checks covered the subsequent
visual-only tutorial polish, with 43 focused acceptance cases passing.
These checks establish execution and interface contracts, not production
model validity or confidence in a new dataset.

Base-path CI also completed: **1823 passed, 298 expected optional-dependency
skips, zero failures and zero unexpected incomplete results**, from the
same 2121 discovered tests. This profile hid optional providers from the
MATLAB path; it does not claim physical product absence. The
[full-profile summary](../../artifacts/ci/R2024b_learn_full/summary.json) and
[base-path summary](../../artifacts/ci/R2024b_learn_base/summary.json) retain
the exact scopes. This course expansion is still an unreleased addition to
the 0.6 software baseline. The historical evidence below covers only the
original three walkthroughs.

The developer [extended builder](../../tools/buildExtendedLearn.m) creates
clean distribution copies and executes separate live copies before the
readable sources, compares metrics and checks saved figures/errors.
Use a dedicated development MATLAB session for that build. It uses the
installed R2024b internal Live Editor conversion API; running a finished
lesson does not use the conversion API. Neither rebuilding nor distributing
licensed-data execution artifacts is necessary to study a clean lesson.

## The original three walkthroughs

The original port adapted the three use cases linked from the
[Chemotools Learn section](https://chemotools.org/learn/index.html) when
retrieved on 3 November 2026. These adaptations use the bundled upstream
Chemotools data and native MATLAB workflows. The original version also had
optional provider sections, retired in the current native sources. Their live documents
were generated from ordinary `.m` sources with publishing markup, source
hyperlinks and saved outputs.

| Original use case | MATLAB live script | Main workflow |
|---|---|---|
| [Explore our datasets](https://chemotools.org/learn/datasets.html) | [exploreDatasets.mlx](../../examples/learn/exploreDatasets.mlx) | Table/matrix outputs, provenance and axes, response alignment, coffee classes, optional DataSet exclusions |
| [Glucose monitoring with PLS](https://chemotools.org/learn/pls_regression.html) | [glucoseMonitoring.mlx](../../examples/learn/glucoseMonitoring.mlx) | Native pipeline, ten-fold component selection, calibration diagnostics, online application, optional vendor comparison |
| [Classify coffees with PLS-DA](https://chemotools.org/learn/pls_classification.html) | [coffeeClassification.mlx](../../examples/learn/coffeeClassification.mlx) | Training-only PCA, source preprocessing recipe, stratified validation, held-out classification and softmax scores |

See the [opening and rebuilding instructions](../../examples/learn/README.md)
and [readable source companions](../../examples/learn/source/).

## Original-port sources and adaptations

The four public Learn pages were retrieved directly on **3 November 2026**.
HTTP metadata and content hashes are in
`artifacts/learn_source/http_manifest.json`. The original notebooks and
dataset overview used for comparison are from the pinned source commit
`d6e26c5bd5e652722e74d242021f8b327de34599`.

The MATLAB narratives are new teaching material around the corresponding
workflow. Constructor names use the current port API. Native Pipeline,
StandardScaler, PCA, validation, metrics and component-path search replace
the scikit-learn workflow dependencies. Normal tutorial execution needs no
Python or network connection.

Both predictive tutorials fit learned preprocessing inside their training
folds. Coffee reserves a stratified test set before fitting any PCA or
preprocessing. Its source positional cut is translated explicitly from
Python to MATLAB bounds. No physical units are invented for coffee's index
headers. The source's SNV, derivative and centering recipe is retained.

Glucose retains the source's implemented coordinate range and derivative
settings. The online files supply 1629 spectra and 34 independent HPLC
records, without spectral timestamps. The plot exposes its assumed cadence
and time origin, retains the original HPLC times and values, and reports no
online prediction error. It does not reproduce the source plot's reference
offset. A tuned calibration CV score is labelled as a selection estimate,
and apparent calibration error is shown separately.

The original R2024b walkthroughs included optional external DataSet and
SIMPLS comparisons. Those sections and adapters are retired from the 0.11.0
sources; their dated execution records below remain historical.

## Historical execution evidence: original three

On **3 November 2026**, all three source scripts and all three saved live
scripts passed on **MATLAB R2024b Update 6**, including the optional
PLS_Toolbox 9.6 sections. Source/live metrics matched. All **10 figures**
were saved into the live documents and HTML exports and visually reviewed.
Independent archive inspection verified matching executable code, recorded
hashes, clickable source attribution and zero saved execution errors; see
[verification.json](../../artifacts/learn/verification.json).

| Walkthrough | Recorded observations |
|---|---|
| Datasets | Three datasets loaded in both table/matrix formats; axes and alignment checked; optional DataSet metadata/exclusions passed; three figures |
| Glucose | 409 selected channels; ten-fold search selected 10 components; mean-fold MAE 0.9693 g/L, pooled OOF MAE 0.9748 g/L; fixed predictions for all 1629 online spectra; vendor comparison passed; four figures |
| Coffee | 48 training and 12 held-out spectra; four-fold search selected one component; all 12 held-out labels correct on this fixed split; three figures |

The glucose search used 11 preprocessing fits and 11 PLS fits including the
final refit, sharing component paths within each fold. Those work counts
describe reuse, not a timing benchmark. The small dataset and selection/
holdout qualifications below remain part of the interpretation.

The [developer builder](../../tools/buildLearn.m) produces the local
[execution report](../../artifacts/learn/report.json),
[HTML preview index](../../artifacts/learn/index.html), individual HTML exports
and PNG figures. It validates source execution before creating each live
document, checks source/live metrics, verifies saved figure counts and
absence of saved live errors, and records SHA256 hashes of source/live
files. Generated runtime evidence remains under the ignored `artifacts/`
folder.

Validation details are recorded in that original execution report. These
three walkthroughs were included in the 0.3.1 distribution, with qualified
startup commands and explicit vendor-name checks. Its validation brief and
the earlier 0.3.0 runtime's 1451-test/35-demo evidence remain historical
records, separate from the fifteen-study expansion and later runtime
release validation.

The R2024b live format was first checked with a small conversion/execution
probe: rich text, clickable attribution, a figure and a table were saved in
the MLX and exported to HTML. The build uses the installed internal
`matlab.internal.liveeditor.openAndSave` conversion API; tutorial execution
does not call it. R2025a plain-text Live Editor syntax is not used.

Coverage of these three use cases establishes executable examples of the
ported workflow. It does not establish production model validation,
statistical uncertainty from repeated experiments or exact equality with
the website notebook scores. The preprocessing-validation order and split
definitions differ deliberately from the original notebooks.
