# PATworks demo and lesson review

All 70 callable gallery demos pause by default in the MATLAB Command Window
and narrate in batch. The standalone PAT development and Bjerring granules
examples use the same defaults. Set `PauseBetweenSteps=false` to skip
narration and pauses. The Learn curriculum contains
19 sectioned lessons with readable MATLAB sources. Standalone examples cover
first fits, staged PAT development and studies with separate data inputs.
Choose a walkthrough when learning a development decision. Use the gallery
to see the inputs and outputs of a specific method.

## Development walkthroughs

| Demo | What the walkthrough reveals |
| --- | --- |
| `demoPATDevelopment` | Define the intended result and limits, tune on earlier lots, then reveal a passing lot and a selectivity failure. |
| `demoPreprocessingWorkflow` | Check calibration rows and wavelength identity, refit MSC within folds, and apply the fitted correction to a new spectrum. |
| `demoPLSValidation` | Keep specimen repeats together, choose components from calibration error, and reveal the predictions from the selected model on new groups. |
| `demoCrossValidationDesigns` | Compare coverage and scores for class-wise grouped blinds and chronological tests with a gap. The two plans answer different questions. |
| `demoMethodPerformance` | Start at the reportable result, reveal how a slope of one hides curvature, then inspect precision and routine checks. |

From the project root, run the SNV example on the desktop or export its
stages for an offline review.

```matlab
patworks.setup
addpath('examples')
r = demoSNV;
report = runDemos(Names="demoSNV",Visible="off",PauseBetweenSteps=false);
web(fullfile(pwd,"artifacts","demos","index.html"))
```

The desktop displays the relevant source lines before executing each step.
The gallery stores the code, observed tables and PNGs captured at that point.
An exported figure captures the state of the axes. Run the MATLAB demo to
click a different specimen or inspect a data tip.

When revising a demo, put `demoSupport.reviewStep` before the operation it
introduces. Mark a short block of executable statements with `% @demo 2` and
`% @end` to quote it in step 2. A block marked `% @demo 2 3` is shared by
both steps. Call `demoSupport.observe(options.PauseBetweenSteps,value)` when
the figure or table is ready for inspection. Pass the figure before the next
step updates its axes. The final figures are recorded by `runDemos`.

The four gallery workflows listed above also accept `CreateFigures=false`
for numerical checks. The [19 Learn lessons](../../examples/learn/README.md)
use Run Section. The [examples index](../../examples/README.md) lists the
callable walkthroughs.

## Follow-up for comparing transformations

Explore a quick comparison of two preprocessing choices. Jaccard overlap is
a candidate for selected wavelength masks or flagged sample sets. PATworks
already calculates it across resampled masks in `selectionStability`.
For continuous spectra, define whether the comparison should measure shape,
absolute intensity, or both before choosing a score.

## Current native workflows

| Demo | Purpose |
| --- | --- |
| `demoPreprocessingWorkflow` | Native preprocessing, numeric inputs, explicit axes and retained fitted state. |
| `demoPipelineTuning` | Compare named preprocessing and PLS choices, view a fitted preprocessing trace, read RMSEC/RMSECV/RMSEP and examine calibration Cook's distance. |
| `demoBeerTuning` | Same native PLS candidates/folds with path reuse and independent fitting, preserving the public beer holdout. |
| `demoSpectralDiagnostics` | Native preprocessing, fitted PLS diagnostics and physical feature coordinates. |
| `demoNativeModels` | Native CLS/MCR/MLR/PCR/SIMCA/SVM-DA/UMAP/t-SNE on generated data. |
| `demoModelExpansion` | Native GLSW, mixtures and class membership; three figures. |
| `demoMultiwayModels` | Native PARAFAC, Tucker, N-PLS and uncertainty-weighted MLPCA; two figures. |
| `demoVSN` | Native variable-sorting consensus weights and fitted application. |
| `demoSubspaceAndBootstrap` | Subspace rotation, sparse PCA, pointwise vs simultaneous `sup-t` bootstrap bands, SBC and detection limits. |
| `demoBootstrapWorkflows` | Simultaneous `sup-t` VIP screening (`plotBootstrapCI`), moving-block inline PAT resampling, cluster-wild Mammen perturbations and `QueryX` Jackknife+-after-Bootstrap bounds. |
| `demoSpectralReaders` | Native MRSpectra/SPC/OPUS layouts and provenance. |

No current demo resolves PLS_Toolbox or DataSet providers.
Five public study resources are bundled with original author credit through
`patworks.datasets.loadStudy`; generated data are identified explicitly.
Some MATLAB estimator, experimental-design and explanation demonstrations
require Statistics and Machine Learning Toolbox and report its absence
explicitly. Native serial methods need base MATLAB. PCT is optional for
automatic pool use and explicit serial comparisons.

## Presentation and numerical checks

Callable demos return figures and compact `Metrics`, `Data` and `Notes` as
specified by each function. Use `Visible="off"` for batch work. Shared helpers
restore caller path/folder/random state and preserve unrelated figures.
`runDemos` exports PNGs, JSON and a searchable local gallery under ignored
`artifacts/`. Runner elapsed times include graphics/export/I/O and are not
numerical-kernel benchmarks.

Plots use Viridis for continuous values and tab10 for categories, with explicit
sample roles, physical coordinate units and calibration/test distinctions.
Source/live/PNG presentation must be checked on the actual regenerated files;
editing source does not recolor an old saved figure.

Check value-class return retention, training-only preprocessing, group and
sample identity, held-out predictions, uncertainty/constraint assumptions and
actual convergence diagnostics. PCA/PLS distances and inner-score slopes are
not prediction validation; mixture and tensor factors need identifiability
constraints before chemical interpretation. Class scores are not calibrated
probabilities unless a method explicitly implements calibration.

## Gallery execution and visual checks

`runDemos` needs a MATLAB session that can initialize figures. Setting
`Visible="off"` hides windows. `ExportFigures=false` skips PNG export.
The numerical-only option of a walkthrough avoids figure creation altogether.

Use a fresh, workspace-writable output directory for each gallery run.
Keep the release, source revision or file hashes, warnings, run status and
PNGs together. Review the new images for clipped labels, legibility,
physical units and consistent calibration and test roles. Evaluate
interactive selection separately in a desktop graphics session.

## Historical records

The 0.16.0 release recorded 69 passes and exported 88 figures. The 0.11.0 source recorded 51 passes across the full gallery run and a focused retry for a local name collision. Those records describe the corresponding release snapshots.

The initial 2 November 2026 delivery ran 30 demos on Windows R2024b with
30 passing, none skipped/failed, and 33 reviewed figures. It included then
optional external integrations. Later release records contain their own
expanded demo counts. These records and the original source snapshots are
historical; retired provider tests and helpers are outside the new package.

Historical artifacts include `artifacts/demos/demo_report.json`, the local
HTML gallery and per-release validation reports. Current 0.11.0 demo evidence
is under `artifacts/migration_r2026b/demos`; archive-specific evidence is
recorded in the adjacent `release/0.11.0/VALIDATION.json`. Older R2024b timings
and figure reviews do not establish R2026b numerical speed or display results.
