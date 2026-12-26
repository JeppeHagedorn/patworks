# Developer verification

PATworks `1.2.0` uses native MATLAB R2026b algorithms and bundled credited
numeric studies. No PLS_Toolbox or DataSet provider is needed
by the maintained runtime, examples or tests. Python supports development
references, static inventories and archive inspection; ordinary toolbox use
needs no Python. Tools and tests are excluded from the installed toolbox.

Windows MATLAB R2026b is the required minimum release and active validation
target. All registered gallery demos (`demoSupport.registeredDemos`) and
all Learn lessons ([catalog](../docs/LEARN_CURRICULUM.json)) target R2026b. Consult [release status](../docs/history/RELEASE.md)
and [`CHANGELOG.md`](../CHANGELOG.md) for current scope, and per-release
`VALIDATION.json` files for historical archive snapshots.

## Native tests and release gates

From the source checkout:

```matlab
patworks.setup
buildtool package
```

`buildtool package` follows the check, discovery, test, coverage and package
chain. For tests alone, call `results = runPATworksTests`; it discovers every
`tests/**/*Test.m` explicitly and fails on unsuccessful results. With `tools`
on the path, `validateRelease` instead runs code checks, the complete suite,
coverage reporting and the demo gallery without installing or packaging. `buildToolbox` is the mechanical packaging helper; invoking it alone
is not evidence that the other quality gates passed.

For an independently labelled local profile:

```matlab
report = ciValidate(Profile="R2026b-win-current", ...
    RequirePCT=true,RequireStatistics=true);
```

`ciValidate` records analysis, exact test identities, failures/incomplete cases,
coverage and callable product observations under `artifacts/ci/<profile>`.
`Mode="base-path"` checks unavailable optional product paths; it does not
uninstall products or emulate absent licences. Missing optional MathWorks
products can produce explicitly recorded assumption skips. Skips are not
passing cases, and a release requiring those routes needs their own checks.
Hosted CI splits the suite into shards (`ciValidate(Shard=K,ShardCount=N)`,
partition by `ciShards` from the class times in `ciTestTimes.json`, refreshed
with `ciTestTimes.py`) and enforces the coverage floors on the merged shards
with `mergeCoverage.py`.
See [CI.md](../docs/CI.md) for prepared hosted profiles and report semantics.

A fresh-process `smokePackagedToolbox` run extracts the actual `.mltbx` and
checks its resolution, startup, data, models and graphics. Use the completed
versioned archive, not a source directory:

```matlab
smokePackagedToolbox(fullfile(pwd,'release','0.11.0', ...
    'PATworks_MATLAB_0.11.0.mltbx'))
```

The release-adjacent `release/0.11.0/VALIDATION.json` is authoritative for
archive hashes, extracted-payload checks and temporary-registration status.
Extraction alone does not install or publish the toolbox. Source/package
hashes and per-version evidence bind the tested files to that archive.

### Verify the 0.13 workflows in R2026b

In a fresh R2026b process, provide the archive to test and an empty evidence
directory. An extracted or installed toolbox root also works for a preflight.

```matlab
addpath('tools')
verify013Workflows('release/0.13.0/PATworks_MATLAB_0.13.0.mltbx', ...
    'artifacts/workflows-0.13')
```

The verifier restricts the session path to MathWorks installation folders
and the nominated PATworks payload. It exercises Poisson scaling and Huber
PLS with grouped forward validation, exports specimen statistics and plots,
reloads a calibrated target detector, builds a two-demo gallery and runs the
packaged CV skill recipe. `workflow-evidence.json` records the results,
resolved source paths and the SHA-256 for an archive input.

### Verify the 0.14 workflows in R2026b

Start a fresh MATLAB R2026b session at the repository root and choose a new
or empty evidence directory.

```matlab
addpath('tools')
verify014Workflows('release/0.14.0/PATworks_MATLAB_0.14.0.mltbx', ...
    'artifacts/014_validation/archive_workflows')
```

The verifier extracts the archive, isolates the MATLAB path and runs all
nine 0.14 demonstrations. Open `gallery/index.html` to review the figures.
`paired-report/comparison.html` links the held-out predictions, metrics
and specimen-bootstrap intervals. The verifier recomputes both model
RMSEs from the exported predictions and checks the beer and corn study
files against their catalog hashes. `workflow-evidence.json` records the
archive digest, resolved entry points, data credits and output digests.
For a source preflight, supply the directory containing `+patworks` in
place of the archive and use a separate output directory.

## Retained analytical research contracts

```matlab
addpath('tools')
report = runPLSReview;
```

The historical runner name is retained. Its default and supported mode is
now `Mode="native"`: analytical DS/PDS/EPO tests run on a default MATLAB path,
with strict discovery, source hashes, Code Analyzer output, JUnit and summary
reports. It restores the caller's path, folder, figures and random stream.
The retired `Mode="vendor"` fails with `patworks:review:NativeOnly` before changing
state. See [the retained test README](../tests/pls_review/README.md).

## Pinned Python references

Reference regeneration uses the upstream commit
`d6e26c5bd5e652722e74d242021f8b327de34599` and project-local Python environment:

```powershell
git clone https://github.com/paucablop/chemotools.git upstream/chemotools
git -C upstream/chemotools checkout d6e26c5bd5e652722e74d242021f8b327de34599
python -m venv --system-site-packages .venv
.venv/Scripts/python.exe -m pip install -r tools/requirements-reference.txt
.venv/Scripts/python.exe tools/generate_reference_fixtures.py
```

The generator imports actual pinned upstream objects and saves calibration
and held-out numerical fixtures. Additional `reference_*.py` and RNG/feature
name/discovery generators cover their named public surfaces. Once generated,
MATLAB verification uses the saved fixtures without a Python installation.
The upstream checkout and private development environment are not packaged.

Random fixtures retain complete stream state. Graphics references retain
numerical coordinates, histogram edges, labels, legends and confidence
geometry; native rendering uses MATLAB. Fixture counts and file presence do
not establish all-option or cross-platform equivalence.

Three reference scripts need NumPy only and no upstream checkout. Each is an
independent port of one native algorithm, written from the published method,
and prints the numbers that the named MATLAB test pins or quotes as margins:

| Script | MATLAB test |
| --- | --- |
| `reference_gradient_boosting_classifier.py` | `tests/GradientBoostingClassifierTest.m` (pinned to 1e-10) |
| `reference_loading_space_standardization.py` | `tests/LoadingSpaceStandardizationTest.m` (margins of its tolerances) |
| `reference_conv_autoencoder.py` | `tests/ConvAutoencoderTest.m` (margins of its thresholds) |

```
python3 -B tools/reference_gradient_boosting_classifier.py
python3 -B -m unittest discover -s tests/python -p "test_reference_scripts.py"
```

The unit test reads the numbers from the MATLAB test sources and compares
them with the scripts, so a change on either side fails it. It does not run
MATLAB: agreement of the native code with the ports is established by the
MATLAB tests.

## Inventories and demonstrations

```powershell
python -B tools/auditPort.py
python -B tools/auditSklearn.py
python -B tools/auditDemoCoverage.py
python -B tools/auditMethods.py --check
python -B tools/auditErrorIds.py --check
```

`auditErrorIds.py` checks that every error and warning identifier raised under
`+patworks` follows the one-area-per-namespace rule of
[ERROR_IDS.md](../docs/design/ERROR_IDS.md) (`--summary`, `--exceptions`,
`--mapping` and `--apply` for renames).

The audits separate pinned Python mappings from native companions and retain
source credit. `allEstimators` intentionally preserves the original 53-estimator
catalog; it is not a catalog of every later native model. Demo constructor
coverage and historical saved execution reports are separate evidence.
See [method coverage](../docs/METHODS_COVERAGE.md).

The [examples index](../examples/README.md) lists the registered demos and the
standalone native workflows. Run `runDemos` from the examples path to produce
local PNG, JSON and HTML gallery artifacts. Current names include
`demoPreprocessingWorkflow`, `demoBeerTuning`, `demoSpectralDiagnostics`,
`demoModelExpansion` and `demoMultiwayModels`. Beer, iris, corn
and Dorrit resources are bundled with author credits through `patworks.datasets.loadStudy`.
Optional MATLAB estimator/DoE/explanation examples declare their Statistics
requirements. Runner durations include graphics/export/I/O and are not
numerical-kernel benchmarks.

## Performance and parallel verification

Run benchmark processes sequentially so they do not compete for resources.
Inspect each function's help for its actual workload, labels and overwrite
policy. Current native entry points include:

```matlab
benchmarkPort('native',Profile=true)
benchmarkVSN('native')
benchmarkModelExpansion
benchmarkNativeModels(Name="native_current",Reference=false,Profile=true)
benchmarkFastPLS1(Quick=true)
benchmarkPreprocessingApp          % app startup and redraw; needs a visible window
benchmarkAppStartup                % every app window's open time, cold and warm
benchmarkAuditSpeedups             % times two checkouts alternately; see the benchmark workflow
makeSpeedupFixture                 % baseline only: writes the reference values of the 1.2.0 commit
```

`makeSpeedupFixture(Root=R, Output=F)` refuses to run on any code but the
unchanged 1.2.0 commit. Its file, `tests/fixtures/speedup_reference.json`,
holds results that the tests of the speed-ups compare with
(`testSupport.verifySpeedupReference`). Both tools run in
`.github/workflows/speedup-benchmark.yml`, which starts from a push to a
branch named `claude/speedup-fixture*` or `claude/speedup-benchmark*`; its
header says how to set the baseline and the number of rounds and how to take
the fixture from the artifact or the job log. `useCheckout` keeps two
versions apart in all of this.

`probeAppLayout(STATE, Count=N)` opens one gallery state N times at
1024×768 and compares each with itself after a resize to 1280×800 and back,
printing which axes, title, subtitle or legend moved: the gallery resize
check in a loop, for an intermittent layout difference. An open that
differs by more than 2 % also prints where the pixels differ and every
property of the window that differs (axes limits and ticks, text strings
and extents, legends, components' text and positions, tables), and with
`Save=FOLDER` writes its captures there (opened, at the detour size, and
resized back); `AppLayoutStabilityTest` saves them to the CI job's artifact
(`artifacts/ci/<profile>/layout`).
With `Trace=FOLDER` (opt-in; pick a folder outside the repository) it also
keeps every settle frame, a per-attempt export log, a settle summary, the
compared layouts and, for an open that differs by more than 2 %, late
captures about 1, 3 and 8 s after the verdict; `Show=true` makes the
window visible (see `docs/CI.md`).

Both capture app windows with `exportAppRetrying(FIG, FILE)`: `exportapp`,
retried at most twice (drawnow, 0.5 s pause, a logged line) when it throws
`MATLAB:ui:figure:ExportUnsuccessful`, as it sometimes does on the Windows
runner; the image comparisons and layout checks are never retried.
`AttemptLog=FILE` appends one CSV row per attempt (frame, attempt,
seconds, status); `tests/LayoutTraceTest.m` checks the retry contract with a
synthetic export function.

`renderAppGallery` opens every app state registered in `appGalleryStates`
(one file per window under `tools/+appGallery/`, one `appGallery.entry(...)`
line per state: name, description, kind, data loader and a
`Build` function that opens the window hidden at the position it is given
and drives it through its public methods) and writes PNGs at 1280×800 and
1024×768 (a new window per size, files named by the size of the image), `timings.csv`,
`window-timings.csv`, `manifest.json` and an `index.html` contact sheet to
`artifacts/app-gallery/`. A failing state is recorded and the rest still run;
the function throws `patworks:tools:AppGalleryFailed` at the end. CI runs it
on every push (job `app-gallery`, artifact `app-gallery`); download it with
`gh api repos/JeppeHagedorn/patworks/actions/runs/<run>/artifacts` and the
`archive_download_url` of the `app-gallery` entry (or `gh run download <run>
-n app-gallery`). Its timings come from hidden windows with software
rendering: relative only, about 2× understated against a visible window, so
`benchmarkPreprocessingApp` on a real display remains the speed judge. See
[CI.md](../docs/CI.md#app-gallery) and the
[review loop](../docs/design/REVIEW_LOOP.md).

`ownerCheckApps` is the owner's local counterpart of the CI app checks, for a
real display: it runs the app test classes, opens the recipe, preview and
dense-editing windows visibly at both sizes and reports whether their layout
holds still between captures and survives a resize, then runs
`benchmarkPreprocessingApp`. Run `patworks.setup; addpath tools;
ownerCheckApps` from the repository root and paste
`artifacts/owner-check/summary.txt` into the review.

`benchmarkFastPLS1` times every call site of the batched PLS1 resampling
engines (MC-UVE, MCCV, bootstrap, LOO and repeated-CV path searches, interval
search, CARS, permutation test, stability selection) with the engines on and with
`patworks.internal.fastPLS1("off")`, and prints the speed-up and the largest
relative difference; it writes `artifacts/benchmarkFastPLS1.csv`. The cases
`intervals` and `cars` force the fold Gram route, `intervalsGated` and
`carsGated` run as shipped. `benchmarkFastPLS1(Sweeps=true)` adds two
synthetic sweeps for the internal tuning constants (batched against per-fold
solves; three ways to build Gram matrices of filtered spectra) and writes
`artifacts/benchmarkFastPLS1-loop.csv` and `benchmarkFastPLS1-filter.csv`.
The reduced sweeps also run in CI: grep the log of
`tests/FastPLS1TimingProbeTest.m` for `FASTPLS1-PROBE`.

`benchmarkVSN` measures native learning and application, checking the latter
against an independent weighted correction equation. It needs no external VSN
implementation. `benchmarkModelExpansion` uses native GLSW/contribution code.
The optional `benchmarkNativeModels(Reference=true)` reference is MATLAB's
Statistics SVM implementation; retired external engine adapters are not used.
Exact embedding workloads also report quality rather than assuming coordinate
identity. Historical [performance](../docs/history/PERFORMANCE_BENCHMARKS.md) and
[native benchmark](../docs/history/NATIVE_MODEL_BENCHMARKS.md) reports retain their
original runtime and reference conditions.

Warmup, profiling, fitting and prediction have separate roles. Data generation,
imports and output writing should remain outside numerical timing regions.
Require correctness checks before timing comparisons; keep slower/noisy cases
and actual thread/pool settings. No historical R2024b ratio establishes an
R2026b gain for a new algorithm or workload.

`verifyNativeModelPools` and `verifyR2026bNativePools` test
their documented serial/parallel contracts. The R2026b helper creates temporary
two-worker thread/process pools and requires that no caller pool is already
open. Reusable model APIs instead preserve existing caller pools. These gate
durations are not speed benchmarks. Keep MATLAB runtimes coordinated and do
not launch competing sessions during release or performance work.

## Hosted CI

The prepared [workflow](../.github/workflows/matlab.yml) defines Windows/Ubuntu
R2024b jobs and optional latest-release/PCT/Statistics profiles. Prepared jobs
do not establish actual hosted execution or compatibility. The workflow uses
saved fixtures and does not require Python or external vendor engines at runtime;
it does not install or publish a PATworks archive. Licensing and execution
records remain separate from local source validation; see [CI.md](../docs/CI.md).
