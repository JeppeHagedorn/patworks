# Running the validation gates (CI)

`tools/ciValidate.m` is the one gate that decides whether the toolbox works:
it runs Code Analyzer on the source, examples, tools and tests, loads every
test class explicitly, runs all tests and measures line coverage, and writes
the results for one named profile. The GitHub Actions workflow
(`.github/workflows/matlab.yml`) runs it on every push and pull request. The
rule that matters most: a change is verified only when a gate run (on CI, or
`runPATworksTests` / `reportPATworksTests` in MATLAB) shows it passing.

## Which one do I use?

| Gate | Use it when | Call |
| --- | --- | --- |
| Local current path | You changed code and have MATLAB | `ciValidate(Profile="local")` |
| Local base path | You want to check behaviour without the optional toolboxes on the path | `ciValidate(Profile="local-base", Mode="base-path")` |
| Hosted CI | Every push and pull request; optional-toolbox profiles on demand | automatic; a [commit-message flag](#commit-message-flags) or **Actions > PATworks MATLAB > Run workflow** for the extra profiles |
| Quick test run | Iterating on one area | `runtests("tests/<Name>Test.m")`, `runPATworksTests` |
| GUI fast lane | Pushes to `claude/gui-*` branches (app windows) | automatic: Ubuntu only, `ciValidate(Tests="app")`; put `[full-ci]` in the head commit message for the full suite |

The fast lane still analyses every source file but runs only the app test
classes (`tests/App*Test.m`, `CurationTest`, `GuiIndependenceTest`) and checks
only the `app` coverage floor, plus the app gallery job. It is for iterating
on a GUI branch; `main` only ever moves to a commit whose **full** run passed
(a push with `[full-ci]` or another flag that implies it, a manual run of the
workflow, or any other branch).
External contributors open a pull request, which always gets the full run;
see [CONTRIBUTING](../CONTRIBUTING.md#commits-and-pull-requests).

## Worked example

From the repository root:

```matlab
addpath('tools')
report = ciValidate(Profile="R2026b-local", RequirePCT=false, RequireStatistics=false);
report.Status
```

The command prints one line such as `Profile R2026b-local: N passed, 0
failed, K optional skips; C% line coverage.` and writes its reports to
`artifacts/ci/R2026b-local/`. A status of `passed-with-optional-skips` means
some tests needed an optional toolbox that is not installed; they are listed,
not counted as passing.

## Local profiles

From the source folder:

```matlab
addpath('tools')
report = ciValidate(Profile="R2026b-win-current", ...
    RequirePCT=true,RequireStatistics=true);
```

The helper analyzes source, examples, developer tools and tests using factory
Code Analyzer settings. It loads every `tests/**/*Test.m` class explicitly, so
malformed or empty test classes cannot silently disappear from discovery. It
runs all discovered cases and writes separate artifacts under
`artifacts/ci/<profile>/`:

| Artifact | Contents |
| --- | --- |
| `summary.json` | Actual release/version, architecture, callable dependencies, product/path observations, test counts and skip reasons |
| `tests.xml` | JUnit results and test diagnostics |
| `coverage.xml` | Cobertura statement/line coverage of the native package |
| `code-issues.sarif` | Analyzer errors, warnings and informational findings |
| `running-test.txt` | Only when MATLAB hung or crashed: the test that was running and when it started |

Analysis errors, failed tests, missing/empty test classes, malformed coverage
and unexpected incomplete tests fail the gate, and so, in the base profile,
does a namespace below its coverage floor ([Coverage floors](#coverage-floors)).
Available failure reports are written before the error propagates. Code
Analyzer warnings and information are recorded but do not fail the gate.
Line coverage is measured; branch coverage is not.

`PortableExportRuntimeTest` executes the Python and Java verifiers that
`patworks.io.exportBundle` generates (through `tools/verifyExportBundles.py`)
for one fitted case per exportable class. The validate jobs install Python
3.12 (`actions/setup-python`) and a Temurin 17 JDK (`actions/setup-java`) and
pass them as `PATWORKS_PYTHON` and `PATWORKS_JAVA_HOME`. Locally the test is
skipped without Python 3 or a JDK; with `GITHUB_ACTIONS=true` a missing
runtime fails it. Before MATLAB starts, the same jobs run
`tools/test_verifyExportBundles.py`, which tests the driver's pass and fail
logic on hand-written stand-in bundles. Only Python 3.12 and JDK 17
(compiling with `--release 8`) are exercised; the Python 3.8 and JDK 8
floors stated in the bundle README are not run on CI. PATworks itself never
needs Python or Java.

The Windows-only tests exercise native file sharing and .NET file hashing.
The CI profile records their assumption skips on other operating systems.
The local `runPATworksTests` entry point runs the tests applicable to the host.

Unavailable optional PCT or Statistics products can cause known optional tests to fail assumptions.
These are listed as **expected optional skips**, with names and recorded
diagnostics; they are not counted as passing tests. Missing numerical-reference
fixtures are unexpected incomplete tests and fail validation. A profile with
optional skips reports `passed-with-optional-skips`, rather than claiming every
test passed. Required callable products can be asserted through `RequirePCT`
and `RequireStatistics`.

## Simulated base MATLAB path

```matlab
report = ciValidate(Profile="R2026b-win-base-path",Mode="base-path");
```

This mode starts with `restoredefaultpath`, removes Statistics/PCT product
paths, then adds only the source/tools/tests/examples paths. It explicitly
checks that `fitrsvm` and `gcp` cannot be resolved. Installed external add-ons
such as PLS_Toolbox are also absent from that fresh path.

This verifies behaviour when optional functions are unavailable on the path.
The products and licences can still exist on the machine; this is not a
physical base-only installation test. The report records this limitation and
the removed paths. Session path, default figure visibility, thread limit and
the original global random stream/state are restored on success or failure.
Only figures created during validation are closed.

The default thread limit is six and can be changed with `Threads`. Local
execution should use a separate MATLAB batch for a fresh process when testing
dependency boundaries. Existing shared build/release artifacts are untouched;
each profile has its own folder.

## Hosted matrix

The workflow runs **R2026b on Windows 2022 and Ubuntu 24.04** with the
base-path profile on every push and pull request, each split into four
test shards ([Shards](#shards)); a shard job may run for 120 minutes.
Manual dispatch (`workflow_dispatch`) can add the latest stable release and
the optional products; a push selects the products with a
[commit-message flag](#commit-message-flags):

| Selected products | Flag of a push | Profiles per OS and release | Test jobs |
| --- | --- | --- | --- |
| Neither | none | base | 8 |
| PCT | (dispatch only) | base, pct | 16 |
| Statistics | `[statistics]` | base, statistics | 16 |
| Both | `[toolboxes]` | base, pct, statistics, pct-statistics | 32 |

Optional-product profiles require their products to be callable and
licensed, and are sharded like the base profile. Every shard runs its part
of the same explicit suite and uploads its reports
(`artifacts/ci/<profile>-shard<K>of<N>/`, kept 14 days) even after a failing
gate; jobs have
read-only repository permissions and do not package, publish or install the
toolbox. MathWorks licenses MATLAB automatically for public repositories on
GitHub-hosted runners; a private repository needs a batch licensing token in
the `MLM_LICENSE_TOKEN` secret, and without one the MATLAB jobs are skipped.
Setup uses the maintained MathWorks actions
([setup-matlab](https://github.com/matlab-actions/setup-matlab)).

The separate **package** job builds the `.mltbx` with `tools/buildToolbox.m`
and smoke-tests the extracted copy with `tools/smokePackagedToolbox.m`. It
runs only for version tags, on request (input `package`) and for pushes whose
head commit message contains `[package]`. On every other push
`tests/PackagingManifestTest.m` checks the allowlist
(`buildUtilities/tbxManifest.m`) against the tree: allowlisted files exist,
runtime resources, `doc/html` and the skill are listed, and `docs/design`,
`docs/history`, `tests` and `tools` are not.

### Commit-message flags

A push can ask for more than the default run by naming a flag, anywhere in
the message of its **head** commit (the last commit pushed), exactly as
written here. Flags can be combined.

| Flag | Adds | Full suite on `claude/gui-*` |
| --- | --- | --- |
| `[full-ci]` | nothing on other branches, whose runs are always full | yes |
| `[statistics]` | the `statistics` profile (8 more shard jobs) | yes |
| `[toolboxes]` | the `pct`, `statistics` and `pct-statistics` profiles (24 more shard jobs) | yes |
| `[seed-sweep]` | the `seed-sweep` job: `seedSweep(Offsets=0:19)`, as in the [weekly run](#weekly-robustness-run) | yes |
| `[package]` | the `package` job | no |
| `[suggest-runs]` | twelve `suggest-runs` jobs: the time of a call of `patworks.doe.suggestRuns`, 280 simulated experiments compared with the simulation study, and 800 with and without the gap run (`tools/benchmarkSuggestRuns.m`); read the lines `SUGGESTRUNS` in the logs | no |
| `[gap-study]` | eight `gap-study` jobs: the 288 experiments of the simulation study on stopping, each with and without the gap run of `patworks.doe.suggestRuns` (`tools/benchmarkGapRun.m`, about 5 hours of machine time); read the lines `SUGGESTRUNS gapstudy` in the logs | no |
| `[gallery]` | the `gallery` job (help examples of `patworks.plot`) and four `app-gallery-windows` jobs ([the app windows on Windows](#the-same-windows-on-windows)) | no |

- Pull requests ignore every flag. Tags ignore the first four: a version tag
  runs the base profiles, `package` and `attach`, whatever the message of the
  tagged commit says.
- The coverage, `package` and `attach` jobs wait for every shard of every
  profile in the run. With `[toolboxes] [package]` the package is therefore
  built only after all 32 shard jobs pass, and an optional profile that fails
  stops it. No job waits for the seed sweep, the `[gallery]` jobs or the
  simulated experiments, but the run fails when one of them fails.
- GitHub limits how many jobs run at once, so a `[toolboxes]` run takes
  longer than a default one. Use `[statistics]` when the change needs only
  the Statistics and Machine Learning Toolbox.
  A change to the plans of `patworks.doe.design` is such a case: the tests
  that compare them with the toolbox (`DOEToolboxParityTest`, part of
  `DOEDesignTest`) are skipped in the base profile.
- A flag stays with its commit: fast-forwarding `main` to a flagged commit is a
  new push, so the flagged jobs run again there, and a failing seed sweep
  fails that run of `main` too. When one run is enough, put `[toolboxes]` or
  `[seed-sweep]` on a commit that will not itself land on `main`.
- Do not write a flag in brackets in a commit message that only talks about
  it: the workflow cannot tell the difference.

## Shards

A full run splits each OS and profile into four jobs, named
`R2026b / windows-2022 / base / shard 1 of 4` and so on, which run in
parallel; the fast lane stays one job. The shard count is `SHARDS` in the
`licence` job of `.github/workflows/matlab.yml`. Each shard calls
`ciValidate(Shard=K,ShardCount=N)`:

- **Partition.** `tools/ciShards.m` assigns every test class to exactly one
  shard. Classes with a time in `tools/ciTestTimes.json` go first, longest
  first, each to the shard with the least time so far; classes without a
  time (new ones) follow in name order with the median time, so they never
  move a measured class. The partition depends only on the class names, the
  shard count and that file, so every shard on both OSes computes the same
  one, and every test still runs on both OSes. `summary.json` lists the
  shard's classes and all classes (`Shard`).
- **Code Analyzer** runs in shard 1 only (about 30 s; its SARIF is in the
  shard-1 artifact). The other shards record `Analysis.RunInShard = 1`.
- **Coverage.** Each shard measures coverage of its own classes and records
  the floors as deferred (`CoverageFloorsDeferred`) instead of enforcing
  them. The `Coverage floors (merged shards)` job then downloads every
  `matlab-*` artifact and runs `tools/mergeCoverage.py`. For each OS and
  profile, it checks that shards 1..N all reported, that they listed the
  same classes and that each class ran in exactly one shard. It then sums
  the line hits of the shards' Cobertura reports, computes per-namespace
  line coverage as `ciValidate` does, and fails on a namespace below its
  floor wherever the shards deferred the floors (the base profiles). The
  merged `coverage.xml` and a `summary.json` per profile are uploaded as
  `coverage-merged`, and the tables appear in the job summary.
  `tests/python/test_merge_coverage.py` covers the script. Merging was
  chosen over enforcing the floors on an unsharded Ubuntu job because that
  job would keep the full suite's 60-120 minutes on the critical path, and
  the merge still checks the floors separately on Windows and Ubuntu, as
  before.
- **Dependencies.** The `package` and `attach` jobs need every shard and
  the coverage job, so nothing is packaged or attached to a release unless
  all of them passed.
- **Version.** The `attach` job refuses a package whose version is not that
  of the tag (`PATworks_MATLAB_1.4.0.mltbx` for `v1.4.0`). On every push
  `VersionSourcesTest` checks that all texts listed in
  `tests/fixtures/version_sources.json` state one version.

The times come from the JUnit reports of full runs (Windows, the slower
runner). When the shard durations drift apart, download the `matlab-*`
artifacts of a recent full run and regenerate the file:

```bash
gh run download <run> -p 'matlab-R2026b-windows-2022-base-*' -D runs/<run>
python3 tools/ciTestTimes.py runs/*/*/tests.xml --source "Windows base of run <run>"
```

To reproduce one shard locally:
`ciValidate(Profile="local-shard2", Mode="base-path", Shard=2, ShardCount=3)`.
Its floors are not enforced; run without `Shard` for the complete gate.

Durations when the shards were introduced (December 2026). Before: one
job per OS took 105-164 minutes on Windows and 90-127 on Ubuntu, so a full
run took 1 h 45 to 2 h 45. `HelpContractTest` alone took 28-51 minutes,
because each of its 783 cases re-read every public file's help; it now
reads it once per class (3.5-7 minutes). First sharded run (49265606437):
Windows shards 31-41 minutes of tests (35-47 minutes per job with MATLAB
setup), Ubuntu shards 21-28 (24-32 per job), the coverage merge 16 seconds,
and 47 minutes for the whole run.

## App gallery

CI runners have no screen, so the GUIs are reviewed from screenshots. The
`app-gallery` job (R2026b, Ubuntu 24.04, every push and manual run, in
parallel with the test jobs) calls `tools/renderAppGallery.m`, which opens
every state registered in `tools/appGalleryStates.m` with a hidden window,
drives it there through the window's public methods and captures it. It
writes to `artifacts/app-gallery/`:

| File | What |
| --- | --- |
| `<state>_1280x800.png`, `<state>_1024x768.png` | The whole app window (`exportapp`) at the two gallery sizes. Each size is a new window built at that size, never resized; the file is named by the size of the image it holds, and the manifest notes any difference from the size asked for |
| `<state>_resized_1024x768.png` | Resize check: one state per window opened at 1280×800, settled, resized to 1024×768 and captured again; compared with the window opened at 1024×768 |
| `benchmarkPreprocessingApp*.csv` | `benchmarkPreprocessingApp` on 500 × 2000 spectra, density view, hidden window (a separate step that never fails the job): relative edit and drawing times |
| `<state>_1280x800_plots.png` | Only the plot area, cut from the window capture, for judging the lines |
| `<state>_<NN>-<figure>_<W>x<H>.png` | Each figure of a classic inspector, at its own size |
| `timings.csv` | Per capture: build, start-up, first frame, the drawnow before the capture, and export time (ms) |
| `window-timings.csv` | The window's own `Timings` table (one row per change), with a `State` column |
| `manifest.json` | States, descriptions, files, timings, errors, MATLAB version, `rendererinfo`, OS, screen size, commit |
| `index.html` | Contact sheet of all of the above |

The window is captured with `exportapp`, then drawn and captured again every
0.2 s until four comparisons in a row match in the plot area and 3 s have
passed since the last change (`tools/layoutVerdict.m`; an intermediate layout,
with legend boxes at a placeholder size, can hold for a few captures). The
`_plots.png` image is cut from the same capture. `exportgraphics` is used
only for classic figures, as it lays a panel out again off-screen at its own
size; it is repeated until three pictures in a row are identical
(`tools/exportSettled.m`, also used by the plot gallery). A hidden window lays
out asynchronously; the time from the first capture to the last change is
recorded as `SettleMs` (`timings.csv`, contact sheet), and the manifest lists
the changed share and the time of every comparison (`ChangedPercent`,
`CheckedMs`). A layout not confirmed after 20 s and six comparisons (40 s at
most) keeps its last two captures as `<state>_<W>x<H>_unstable-a.png` and
`-b.png` and gets a note in the manifest and on the contact sheet, which says
whether it was still changing or only not confirmed; the state does not fail:
hidden windows on the CI runner can keep relaying out where a real display
holds still (seen at 1024×768: unstable in CI, 0 changed pixels on the
owner's display). The layout gate is `tools/ownerCheckApps`, run by the owner
on a real display: it captures each window repeatedly, checks that a resize
keeps the layout and runs `benchmarkPreprocessingApp`.

Resize check: for `preprocessing-recipe`, `data-curated`, `predict-chart-time`
and the first state of any other window class, a window opened at 1280×800 is resized to
1024×768 and compared (above the status bar, which shows times) with the
capture of the window opened at 1024×768. The manifest records the changed
share of the pixels (`Resize.ChangedShare`); above 2 % with every capture
settled the state fails, and with a capture that never settled the check is
only reported (`unsettled`).

To investigate an intermittent layout difference on a machine with a
display, `tools/probeAppLayout(STATE, Trace=FOLDER)` keeps a trace of every
open in a new subfolder of FOLDER (choose one outside the repository, for
example under `tempdir`): every settle frame, `attempts.csv` (each
`exportapp` attempt with its time and error identifier), `settle.csv`
(frames, consecutive matches and whether each phase settled) and
`layout.mat`; an open that differs by more than 2 % is also captured about
1, 3 and 8 s later (`late.csv`) without changing its verdict. `Show=true`
makes the window visible. Tracing is opt-in: CI never passes `Trace`, so
its captures, timings and verdicts are those of the untraced tool.

A state that fails is recorded in the manifest and on the contact sheet, the
other states still run, the folder is uploaded (artifact `app-gallery`, kept
14 days) and then the job fails. A new state is one `appGallery.entry` line in
its window's file under `tools/+appGallery/` (one file per window; a new
window adds its file to `appGalleryStates.m`); `tests/AppGalleryTest.m` covers the tool in the normal
suite.

To fetch the gallery of a run (`gh` with read access to the repository):

```bash
gh api "repos/JeppeHagedorn/patworks/actions/runs?head_sha=<sha>" --jq '.workflow_runs[] | [.id, .name, .status, .conclusion] | @tsv'
gh api repos/JeppeHagedorn/patworks/actions/runs/<run>/artifacts --jq '.artifacts[] | select(.name=="app-gallery") | .archive_download_url'
gh api <archive_download_url> > app-gallery.zip
unzip -q app-gallery.zip -d app-gallery
```

`gh run download <run> -n app-gallery -D app-gallery` does the same in one
step. **The timings are relative only**: the windows are hidden and the
runner renders in software, which understates drawing time by about a factor
of two against a visible window on a real display. Compare them between runs
to spot a regression; judge speed with `benchmarkPreprocessingApp` on a
desktop.

Locally:

```matlab
addpath('tools')
report = renderAppGallery(States="preprocessing-recipe", Sizes=[1280 800]);
web(fullfile('artifacts', 'app-gallery', 'index.html'))
```

### The same windows on Windows

Windows draws other fonts and controls than Linux, and some faults show only
there. The four `app-gallery-windows` jobs capture every state on Windows
2022. They run only for a push with `[gallery]` in its head commit message and
for a manual run with the input `gallery`. Every other push skips them. Job K
takes the states K, K+4, K+8, ... of `appGalleryStates` and uploads the
artifact `app-gallery-windows-K` with the same files as above. The resize
check is left out: the Ubuntu job and the test suite do it.

The runner starts with a 1024×768 screen, which would clamp the 1280×800
windows. The job first sets it to 1920×1080 (`Set-DisplayResolution`). If that
does not work, the job goes on with a warning in the run summary, and
`manifest.json` notes every clamped window. The test shards on Windows keep
the small screen.

A green job says only that every window opened. Somebody has to look at the
pictures:

```bash
gh run download <run> -p 'app-gallery-windows-*' -D app-gallery-windows
```

## Weekly robustness run

A second workflow (`.github/workflows/weekly.yml`) runs every Monday at
03:17 UTC and on request (**Actions > PATworks weekly > Run workflow**):

- the optional-product profiles `statistics`, `pct` and `pct-statistics` on
  Windows and Ubuntu (R2026b, `Mode="current"`, products required), in three
  shards per OS and profile with the same `ciValidate` call and reports as
  the push workflow (18 jobs). No coverage floors apply; the
  `Shards complete (optional profiles)` job runs `tools/mergeCoverage.py` and
  fails when a shard did not report or a test class did not run exactly once
  per profile;
- a **seed sweep**: `tools/seedSweep.m` reruns every test tagged
  `Stochastic` with `PATWORKS_TEST_SEED_OFFSET` set to 0..19 and fails when a
  test fails for any offset. For each such test and offset the log prints the
  first failing check with its diagnostic. Tagged tests build their data stream as
  `RandStream('mt19937ar','Seed',testSupport.seed(N))`; the offset is 0
  unless the variable is set, so ordinary runs see the usual numbers. The
  summary, with the same diagnostics (`Tests.Failures`), is uploaded as
  `artifacts/seed-sweep/summary.json`.

A push starts the same profiles with `[toolboxes]` and the same sweep with
`[seed-sweep]` in its head commit message
([Commit-message flags](#commit-message-flags)). To run the sweep in MATLAB:

```matlab
addpath('tools')
report = seedSweep(Offsets=0:4);   % quick local check
report.Flaky                        % tests that failed for some offset
```

Tag a new test `Stochastic` (`methods (Test, TestTags = {'Stochastic'})`)
when its assertions (tolerances, selections, coverage rates) depend on a
random draw, and seed its data with `testSupport.seed`. Such an assertion has
to hold for every seed: "this 95 % interval covers the truth" fails for one
draw in twenty, so count the covered intervals over many draws and bound the
count, or compare with a closed form.

## Speed-up benchmark

A third workflow (`.github/workflows/speedup-benchmark.yml`) compares two
commits on the workloads of the speed-ups made after version 1.2.0. It gates
nothing and never runs for `main` or an ordinary push: the name of the pushed
branch starts it, and `matlab.yml` ignores those branches.

| Push to | Runs | Artifact |
| --- | --- | --- |
| `claude/speedup-benchmark*` | `tools/benchmarkAuditSpeedups.m` on the baseline and the pushed commit in turn, in one job on one machine | `speedup-benchmark`: the times and a table of ratios, also in the run summary |
| `claude/speedup-fixture*` | `tools/makeSpeedupFixture.m` with the code of the 1.2.0 commit | `speedup-reference`: the values the speed-up tests compare with (`tests/fixtures/speedup_reference.json`) |

```bash
git push origin <commit>:refs/heads/claude/speedup-benchmark-1
```

The lines `Benchmark-Baseline: <40-digit commit ID>` and `Benchmark-Rounds: 7`
in the head commit message change the baseline (default: the 1.2.0 commit)
and the number of rounds (3 or 7; default 3). The header of the workflow file
says how to take the fixture from a job log. **Run workflow** in the Actions
tab offers the same choices on any branch except `main`.

## Coverage floors

After the tests, `ciValidate` prints the line coverage of each `+patworks`
namespace (files directly in `+patworks` are `(top-level)`) and compares it
with `tools/coverageFloors.json`. In the base CI profile (`Mode="base-path"`)
a namespace below its floor fails the gate with `patworks:ci:CoverageFloor`;
other profiles print the table only (`CoverageFloors="enforce"` or
`"report"` overrides this). A shard (`ShardCount>1`) defers the floors, and
hosted CI enforces them on the merged coverage of all shards of each OS
([Shards](#shards)). The floors started at the last base run rounded
down to an integer percent, minus one. Raise a floor when coverage improves.

## Known bugs and generated option checks

`tests/OptionContractTest.m` generates invalid values for every typed
name-value option in `functionSignatures.json` and checks that each public
entry rejects them with an argument-validation or `patworks:` identifier.
Minimal positional inputs, legitimately accepted values and current gaps are
listed in `tests/fixtures/minimal_calls.json`. A test that records a known
bug with `assumeFail("Known bug: ...")` is reported under
`Tests.KnownBugDetails` in `summary.json` and counted as `KnownBugs`; it does
not fail the gate. Remove the entry once the bug is fixed.

`tests/ConformanceTest.m` runs one contract (value semantics, SpectralData
input, wrong width, non-finite values, degenerate shapes, save/load,
determinism, side effects, output sizes) against every concrete class with a
public `fit` under `+patworks`; recipes, exclusions, known bugs and skips are
in `tests/fixtures/conformance_recipes.json` (see `CONTRIBUTING.md`). Both
suites use `testSupport.isCleanError` for the errors a user may see.


## Historical baselines

Earlier local runs (for example the R2024b base-path run of 2 November 2026,
1451 cases, and the R2026b 0.11.0 migration run) are recorded in
[release history](https://github.com/JeppeHagedorn/patworks/blob/main/docs/history/RELEASE.md) and `CHANGELOG.md`. They describe their
own snapshots, not the current toolbox.
