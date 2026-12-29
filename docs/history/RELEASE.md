# PATworks Releases

## 1.4.0 (MATLAB R2026b)

- **Which run next?** `patworks.doe.suggestRuns` and the page Next runs of
  `patworks.app.ResponseSurface` suggest the next runs of an experiment from
  the results so far, and say when stopping is reasonable. Plans can grow in
  rounds, and `patworks.doe.GaussianProcessModel` describes responses that a
  second-order model does not. See [CHANGELOG.md](../../CHANGELOG.md).
- **Validation status:** hosted CI on MATLAB R2026b, Windows Server 2022 and
  Ubuntu 24.04.
  - Release candidate `519db23` (branch `claude/nifty-curie-afoa6f`): run
    52318884086, every job green: the base profile on both systems, the app and
    plot galleries, the coverage floors and the package. Ubuntu: 15,394 tests
    passed, 0 failed, 227 optional skips, 93.3 % line coverage; Windows: 15,398
    passed, 0 failed, 223 skips, 93.4 %. The package job built
    `PATworks_MATLAB_1.4.0.mltbx` and smoke-tested the extracted copy.
  - The release differs from that candidate in the legends below the plots of
    two windows (added entries ran into each other on Linux), in the timers of
    the app windows (they no longer lay a plot out), in the Workbench (it
    draws its Summary plots while it opens, not from a timer), tests,
    corrected texts and this entry. In two runs of such later commits one job
    stopped responding (Linux, the test of the Preprocessing window that opens
    two windows). Repeated on its own, that test stopped MATLAB in 4 of 6
    jobs: the timer of the first window, inside the `drawnow` of the second,
    read a property that makes MATLAB lay out a plot. The base profile, the galleries and
    the package run again on the released commit, with the Parallel Computing,
    Statistics and combined profiles and the seed sweep.
  - Advice to stop was tested in MATLAB on 488 simulated experiments with rounds
    of 3 runs, one response, no limits and a worthwhile gain of 10 % of the
    range (`tools/benchmarkSuggestRuns.m` and `tools/benchmarkGapRun.m`): 5 of
    184 such stops were wrong, and without the run that fills the largest gap
    18 of 238. No real experiment was part of this.
- **Checked by the owner** in MATLAB Online on 2026-12-28: the Response surface
  window with its page Next runs (`examples/ipadCheck.m`). It opened in 13.9 s
  as the first window of the session.
  Not validated: macOS, releases other than R2026b.

## 1.3.0 (MATLAB R2026b)

- **Design of experiments.** `patworks.doe` plans, analyses and confirms
  designed experiments, and two windows (`patworks.app.Experiment`,
  `patworks.app.ResponseSurface`) do the same and write the script. The
  release also corrects the faults an audit of 1.2.0 found; numbers that
  change are listed in [CHANGELOG.md](../../CHANGELOG.md).
- **Validation status:** hosted CI on MATLAB R2026b, Windows Server 2022 and
  Ubuntu 24.04.
  - Release candidate `8444781` (branch `claude/gui-doe-windows`): run
    52110557216, every job green: the base, Parallel Computing, Statistics
    and combined profiles on both systems, the seed sweep, the app and plot
    galleries, the coverage floors and the package. Base profile on Ubuntu:
    15,008 tests passed, 0 failed, 227 optional skips; on Windows 15,012
    passed, 0 failed, 223 skips, 93.2 % line coverage. The package job built
    `PATworks_MATLAB_1.3.0.mltbx` and smoke-tested the extracted copy.
  - The release differs from that candidate in two corrections of the windows
    (the room above the spectra in Data and Preprocessing; timers that wait
    while MATLAB takes a picture of a window), their tests, three gallery
    examples, the release date and this entry. The base profile, the galleries
    and the package run again on the released commit.
- **Checked by the owner** in MATLAB Online on an iPad with a trackpad and
  keyboard on 2026-12-27: the two new windows (`examples/ipadCheck.m`).
  Not validated: macOS, releases other than R2026b.

## 1.0.0 (MATLAB R2026b)

- **First stable release.** The numerical core was audited twice before
  1.0, and a final review followed; results can differ from 0.20 (see
  "Fixed: numerical results change" in the 1.0.0 entry of
  [CHANGELOG.md](../../CHANGELOG.md)). Nine app windows and the Workbench
  ship as a supported part of the toolbox; every window writes a script
  that reproduces its result. `sampleDiagnostics` covers PLS, PCR, PLS-DA,
  RobustPLS and KernelPLS; classifier validation adds MCC and McNemar's test;
  `BatchMonitor` limits are cross-validated with the preprocessing refitted
  in each held-out fit.
- **Validation status:** hosted CI (`.github/workflows/matlab.yml`,
  `tools/ciValidate.m`, base-path profile) on MATLAB R2026b, Windows Server
  2022 and Ubuntu 24.04: Code Analyzer over the package, examples, tools and
  tests with zero errors, every explicit test class, line coverage against
  `tools/coverageFloors.json`. The PCT and Statistics profiles run in the
  weekly workflow and on manual dispatch.
  - Release candidate `4a248c6` (branch `claude/v1-native-nav`): run
    49092474004, every job green (Windows base, Ubuntu base, package, app
    gallery).
  - Same commit on `main`: run 49104628867, every job green. Ubuntu base:
    11,651 tests passed, 0 failed, 170 optional skips; 91.6 % line coverage.
  - Optional profiles (Parallel Computing, Statistics and both, on Windows
    and Ubuntu): last dispatched on `main` at `6003b14`, run 48963277722.
    Its only failures were the robust zero-cutoff test, fixed in `d1046a7`,
    and one intermittent layout check; not rerun on `4a248c6` (owner's
    decision: no change since then touches the optional-toolbox paths).
  - Tag `v1.0.0` (`4a248c6`): run 49109259274, every job green. `package`
    built `PATworks_MATLAB_1.0.0.mltbx` and smoke-tested the extracted copy
    on a factory path; `attach` uploaded it to the GitHub release
    (47,565,107 bytes, SHA-256
    `fae13e3eaa7f618982c3c6a9ba74da93b9965ebccac310c8ee5f057ba7ea7655`).
- **What was validated:** the source tree at the tag on both platforms
  without the optional toolboxes; the `.mltbx` built from the
  `buildUtilities/tbxManifest.m` allowlist (now with `doc/html`,
  `docs/methods`, the plot gallery, the usage skill and `CITATION.cff`, and
  without `docs/design`), installed into a fresh session by
  `tools/smokePackagedToolbox.m`; the app windows rendered by the app
  gallery job and checked by the owner on a real display
  (`tools/ownerCheckApps`) and on a tablet (`examples/ipadCheck.m`): the
  owner checked all ten windows in MATLAB Online on an iPad with a trackpad
  and keyboard on 2026-12-12 and 2026-12-13, the last pass with MATLAB's
  native plot navigation.
  Not validated: macOS, releases other than R2026b.

## 0.18.0 (MATLAB R2026b)

- **Combinatorial Pipeline Screening (`screenPLS`), `SEP`/`Syx`/`Slope` Metrics & Full `ProcessPool` Scaling:** Adds `stepGrid`, `intervalSteps`, `screenPLS`, `reconstructScreenedPipeline`, `ScreeningRatioPlot`, and `ScreeningInspector` (`demoPipelineScreening`), standalone `sep`/`syx`/`slope` metrics across models/inspectors/reports, full 20-worker `Processes` pool scaling with `poolConstant` and LPT straggler elimination, four new bundled public studies (`"tablets"`, `"barley"`, `"straw"`, `"glucose"`), and the executed plain-text R2026b Live Script `examples/tabletsChemometricWalkthrough.m`.
- **Succinct `chemotools`-Style Core & Unified 18-Package Architecture:** Streamlines the entire `+patworks` codebase while preserving `<= 1e-13` IEEE-754 numerical parity; consolidates baselines, scatter corrections, smoothers, derivatives (`SavGol` with `Window`, `PolyOrder`, `Derivative`, `PaddingMode`), row normalizers (`SNV`, `RNV`, `SubsetSNV`, `MSC`, `EMSC`, `VSN`, `VectorNormalizer`, `RangeNormalizer`, `BandNormalizer`, `PeakNormalizer`, `PQN`, `CenteredVectorNormalizer`), column scalers (`MeanCenter`, `GroupCenter`, `StandardScaler`, `ParetoScaler`, `PoissonScaler`, `VastScaler`, `MinMaxScaler`, `BlockScaler`, `FeatureModeScaler`), clutter filters (`OSC`, `OPLSFilter`, `DirectOrthogonalization`, `EPO`, `GLSW`), `RangeSelector`, `IndexSelector`, and `IntensityConverter` under `patworks.preprocessing.*`; moves latent projections & `MCR` to `patworks.decomposition.*`, wavelength selectors to `patworks.featureSelection.*` (`SPASelector`, `MCUVESelector`), `MatlabEstimator` to `patworks.compose`, `importSpectra`/`FeatureSchema` to `patworks.io`, and report writers to `patworks.validation`; renames `PLS`, `SBC`, `SPORT`, and `PLSInspector`; harmonizes `SampleWeights` and `NumBootstraps`; and removes trailing `_` from public MATLAB properties.
- **3-Way Cross-Platform Benchmarks ([`docs/PERFORMANCE.md`](../PERFORMANCE.md)):** Verifies **`3.63×` overall geomean speedup** vs Python `chemotools 0.5.0 + scikit-learn 1.9.1` (86 matched workloads) and **`12.26×` overall geomean speedup** vs `PLS_Toolbox 9.6` (79 matched workloads).

## 0.17.0 (MATLAB R2026b)

- **Monte Carlo, Bayesian Unmixing & Bootstrap Suite:** Adds `bayesianCLS` (`O(K²)` simplex/nonnegative MCMC unmixing with split-$\hat{R}$/ESS diagnostics), `designSpaceMC` & `plotDesignSpace` (joint multi-CQA ICH Q8 compliance maps), `propagateSpectralUncertainty` (pipeline shift/noise/baseline variance budgets), `mccvOutlierMap` & `plotMCCVOutliers`, and expands `bootstrapPLS`, `bootstrapPCA`, and `plotBootstrapCI` with `"moving-block"`, `"wild-rademacher"`, and `"wild-mammen"` resampling, zero-extra-fit simultaneous studentized `sup-t` bands (`BandType="simultaneous"`), and locally adaptive `QueryX` Jackknife+-after-Bootstrap intervals (see `demoBootstrapWorkflows`, `beerBootstrapUncertainty`, and [`docs/BOOTSTRAP.md`](../UNCERTAINTY.md)).
- **Direct-Scores / SIMPLS Solvers, 3-Way Outlier Triage & Agent Inspection:** Adds native `"simpls"` and `"dspls"` orthonormal-score algorithms in `PLS`, `"direct-scores"` scaling in `plsInnerRelations`, synchronized 2-D/3-D `OutlierTriagePlot`, and JSON-ready `summarizeWorkflow`.
- **Unified R2026b Visual & Interactive Grammar:** Harmonizes all `BasePlot` classes, diagnostic explorers, standalone `plot*` functions, inspectors, `methodPerformanceApp`, and all four HTML report generators around `Viridis` + `tab10`, `Helvetica` 14 pt typography, wide landscape spectral proportions (`[10.8 4.8]` in, `XLimitMethod="tight"`), 1-based MATLAB coordinates, zoom-persistent `xregion`/`yregion`/`xline`/`yline` decorations, clickable series-toggle legends, rich hover DataTips, and publication model-spec cards (`#LVs`, `RMSEC`/`RMSECV`/`RMSEP`, `R²`, `Bias`, `% variance explained`).
- **MATLAB R2026b Minimum Release & Code Quality:** Sets `R2026b` as the minimum release, adds `+patworks/Contents.m`, replaces `O(p²)` dense projection matrices in Fearn OSC with factored `O(npq)` projection, fixes `updatecov.m` and `mcdcov.m` numerical/indexing defects, fixes `QQPlot` encoding/aspect-ratio bugs, eliminates `turbo` and factory-color leaks, and resolves R2026b `codeIssues` warnings and deprecated file/Java APIs.

## 0.16.1 Windows preview

Staged demos pause by default in the MATLAB Command Window and narrate in batch. The pipeline-tuning walkthrough shows the grouped CV scores, the fitted preprocessing stages, and prediction error on held-out specimens. Eligible PATworks operations start or reuse a parallel pool automatically when Parallel Computing Toolbox is available.

[Installer](../../release/0.16.1/PATworks_MATLAB_0.16.1.mltbx) · [Verification](../../release/0.16.1/VALIDATION.json)

## 0.16.0 Windows preview

This release adds rPLS wavelength selection, Cook predictor envelopes,
paired-view and teacher regression, batch assay selection, streaming RX,
pixel endmembers and tiled calibrated target detection. It also preserves exact
decimal reference levels when grouping repeated measurements for method
performance. The granules demo uses the supplied local dataset folder.
[Installer](../../release/0.16.0/PATworks_MATLAB_0.16.0.mltbx) · [Release evidence](../../release/0.16.0/VALIDATION.json)

## 0.15.0 Windows preview

Run `demoMethodPerformance` for the simulated interlaboratory study, then
open `patworks.validation.methodPerformanceApp(d.Study)` after assigning
`d = demoMethodPerformance;`. The release includes the method assessment,
HTML/CSV/MAT report export, precision design diagnostics and worked guidance.
It also packages the reference-run replay, IOT/NAS workflows and normalization report.
[Method performance](../UNCERTAINTY.md) · [Installer](../../release/0.15.0/PATworks_MATLAB_0.15.0.mltbx) · [Verification record](../../release/0.15.0/VALIDATION.json)

## 0.14.0 Windows preview

The [local installer](../../release/0.14.0/PATworks_MATLAB_0.14.0.mltbx) includes
nine new gallery workflows. Start with `demoPairedModelComparison`, then use the
[methods guide](../WORKFLOW_METHODS.md) to choose an acquisition, selection,
transfer, monitoring or experimental-design example. The
[validation record](../../release/0.14.0/VALIDATION.json) identifies the exact archive and the checks performed.

Windows MATLAB R2026b Update 1 passed 2,660 tests from 176 files. The validation
record includes native-package line coverage. The source gallery passed
all 65 demos, including the nine new examples.
All 84 exported PNGs decoded and resolved from the gallery.

## 0.13.0 Windows preview

The [local 0.13.0 installer](../../release/0.13.0/PATworks_MATLAB_0.13.0.mltbx)
includes the selection, preprocessing, validation and calibrated detection
workflows in the [README](../../README.md#latest-packaged-release). Run
`demoWavelengthSelection` for the component selection plot. The release
folder holds the [validation record](../../release/0.13.0/VALIDATION.json).

## 0.12.0 release

**PATworks (Preview) 0.12.0** is distributed as
[PATworks_MATLAB_0.12.0.mltbx](../../release/0.12.0/PATworks_MATLAB_0.12.0.mltbx).
The adjacent [VALIDATION.json](../../release/0.12.0/VALIDATION.json) is the
authoritative record of its archive SHA256, source snapshot, payload checks
and temporary isolated registration results. Building does not install or
publish the toolbox to the user's account.

## New in 0.12.0

- Interactive cumulative Q/T² paths for native PCA, PCR, continuous PLS,
  RobustPCA and RobustPLS, including compatible fitted pipelines.
- Calibration Cook's distance for native MLR, PCR and continuous PLS.
  Fixed-basis calculations and actual deleted-case refits have separate,
  explicit definitions; optional PCT scheduling retains serial operation.
- Stable sample selection and exports linked across component diagnostics,
  regression influence and every displayed PLS inner-relation component.
- A three-figure generated-data demo and an enhanced beer inner-relations
  Learn source/live pair, with the PATworks light theme, Viridis continuous
  colors, tab10 cohort colors and red screening lines.

The [outlier diagnostics guide](../DIAGNOSTICS.md) records supported
models, component conventions, calibration-only reference percentiles,
conditional versus refitted influence, undefined cases and the `4/N`
screening heuristic. These statistics support investigation; selecting a
point does not remove data or alter a fit.

## Verification evidence

Windows MATLAB R2026b Update 1 passed the complete diagnostic-source suite:
**2,419/2,419 tests from 148 files**, with zero failures, incomplete cases or
skips. Code analysis covered **676 MATLAB files**, with zero errors,
117 warnings and 277 informational findings. Measured line coverage is
**88.93%**; branch coverage is not measured. The source report is
`artifacts/ci/r2026b_outlier_diagnostics/summary.json`.

A separate **47/47-case numerical gate** passed with Statistics/PCT paths
hidden and no JVM. This checks callable path isolation, not physical product
removal. Cook's deletion refits also passed on two thread workers and two
process workers, including a worker call using serial nested execution.
The generated-data demo passed and its three exported plots were visually
reviewed. The enhanced `beerInnerRelations` source and rebuilt clean `.mlx`
passed independently with identical numerical metrics. These records and
source hashes are indexed by `artifacts/outlier_diagnostics/VALIDATION.json`.

Fresh release checks and archive-specific verification are recorded beside
the installer in `release/0.12.0/VALIDATION.json`. Consult that record for the
actual status of archive extraction, metadata, dependencies and temporary
registration. Source tests alone do not establish those package checks.
The declared minimum remains R2024b; current execution was checked on
Windows R2026b. Hosted CI and other platforms remain separate.

## Build and installation

```matlab
patworks.setup
buildtool package
```

The build dependency chain is **check -> discovery -> test -> coverage ->
package**. Analysis errors and test failures stop the build. SARIF records
analyzer findings, JUnit records discovered test cases, and Cobertura records
measured line coverage. Versioned installers are not overwritten.

Open the completed `.mltbx` in MATLAB and select **Install**. The add-on UUID
is `c34a7296-2a27-41f3-8e54-fa8f047b7224`, preserving the normal MATLAB add-on
upgrade identity. See [installation](../INSTALLATION.md) for path management.
From the installed archive:

```matlab
patworks.GettingStarted
demoOutlierDiagnostics
open(which('beerInnerRelations'))
```

Use a single active copy and inspect `which patworks.Pipeline -all` when a
checkout and an add-on coexist. The installer maps the package root,
`examples` and `examples/learn`; same-name readable Learn source companions
are included without becoming separate MATLAB path roots.

## Distribution contents and dependencies

`buildUtilities/toolboxSpecification.m` records version, identity and source
scope. `tbxManifest.m` defines the package allowlist. The payload contains
native MATLAB R2026b source, the registered gallery demos (`demoSupport.registeredDemos`),
18 Learn live/source pairs, documentation, the usage skill and licenses/notices.
Tests, reference fixtures, generated results, external checkouts and build tools are excluded.

The data payload includes six original CSV resources and normalized beer,
iris, corn and Dorrit studies. Authors, source URLs, exact
versions, selections and conversion hashes are recorded in
[the study notice](../../third_party/PUBLIC_STUDIES_NOTICE.md) and study catalog.
PLS_Toolbox and DataSet runtime adapters were retired in
0.11.0; they are unnecessary for ordinary execution. Numeric/table inputs
and native fitted models replace those external objects. Saved vendor fits
are not automatically converted.

Serial native methods use base MATLAB. PCT enables supported independent
parallel work. Statistics and Machine Learning Toolbox enables selected
MATLAB estimator, experimental-design and explanation interfaces. Ordinary
execution requires no Python or network access. Keep original author
credits and the notices under `third_party`.

CV and search refit complete pipelines within each training split. Component
paths reuse work only within the same fold. `NJobs=1` or `[]` selects serial
scheduling, including nested callbacks; automatic scheduling uses bounded
independent tasks when appropriate and reuses caller pools. See
[parallel execution](../PARALLEL_EXECUTION.md) and [model selection](../MODEL_SELECTION.md).

## Historical evidence

The sealed **0.11.0** R2026b archive removed external engine/DataSet runtime
dependencies and added native N-PLS, entrywise uncertainty-weighted MLPCA,
ROBPCA and robust PLS. Its quality gate passed **2,330 tests in 143 files**,
with zero failures/skips, zero analysis errors over 656 files and **88.654%**
line coverage. Its separate 343-case base-path gate and native thread/process
checks passed. All 51 then-registered demos and all 18 final Learn source/live
pairs passed; the demo record combines its full run with focused correction
and light-theme reruns. Those results belong to that source snapshot.
Its archive-specific evidence remains in `release/0.11.0/VALIDATION.json`.

The sealed **0.10.0** Windows R2024b build passed **2,391 tests in 154 files**
with zero failures/skips and **90.2%** measured line coverage. Its 145 MR spectra
reader cases also had separate base-path and thread/process checks. Earlier
benchmark guides retain their measured workloads and runtime context.
Historical counts do not certify 0.12.0 or establish R2026b speed gains.
Earlier sealed installers retain their bytes, metadata and release-specific
validation records.
