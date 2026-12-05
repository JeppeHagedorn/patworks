# Validation profiles and prepared CI

Hosted execution is deferred. The workflow is prepared locally; no repository
has been created, published, authenticated or modified remotely for this work.
Only completed local reports establish validation evidence. The 0.11.0 source
has no external vendor engine/adapter tests in the maintained suite. Windows
R2026b Update 1 passed 2,330/2,330 cases from 143 files with no failed,
incomplete or skipped cases. Analysis covered 656 MATLAB files with zero
errors, 110 warnings and 261 information findings; line coverage was 88.654%.
A separate 343-case base-path run passed without Java, and two-worker thread
and process checks passed direct/native outer-parfor/CV comparisons. The
current full report is `artifacts/ci/r2026b_native_0_11_0/summary.json`; base
and pool reports are under `artifacts/migration_r2026b/`. All 51 demos and
all 18 final light-theme Learn source/live pairs also passed. The canonical
gallery retains a complete run plus focused correction and figure-theme reruns.
Use [RELEASE.md](RELEASE.md) and [`CHANGELOG.md`](../CHANGELOG.md) for current
`0.18.0` scope, and the historical `release/*/VALIDATION.json` records for
sealed archive snapshots. MATLAB R2026b is the required minimum release;
earlier R2024b and 0.11.0 report counts below are retained as historical
migration baselines.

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

Analysis errors, failed tests, missing/empty test classes, malformed coverage
and unexpected incomplete tests fail the gate. Available failure reports are
written before the error propagates. Warnings and information are retained
without inventing a zero-warning claim or an unmeasured coverage threshold.
Branch coverage is not measured.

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

On 2 November 2026, the local Windows/R2024b base-path run discovered all
**1451 cases in 58 files**: **1328 passed**, **zero failed**, **123 expected
optional skips**, and **zero unexpected incomplete tests**. Callable PCT,
Statistics, PLS_Toolbox and DataSet checks were all false.
Measured line coverage for this restricted profile is recorded in its Cobertura report. Its
analysis covered 329 files, reporting zero errors, 21 warnings and 74
informational findings. This broader analysis includes tests and developer
tools, so its counts differ from the release build's source analysis.

Reports are under `artifacts/ci/R2024b-win-base-path/`; the execution log is
`artifacts/ci_base_path.log`. The batch exited successfully after separately
asserting restoration of path, visibility, RNG and thread limit. These are
completed local observations; hosted profiles remain unexecuted.

The default thread limit is six and can be changed with `Threads`. Local
execution should use a separate MATLAB batch for a fresh process when testing
dependency boundaries. Existing shared build/release artifacts are untouched;
each profile has its own folder.

## Prepared hosted matrix

The workflow defaults to **R2024b on Windows 2022 and Ubuntu 24.04**, using the
base-path profile. Manual dispatch can additionally select the latest stable
release, PCT and/or Statistics:

| Selected products | Profiles prepared per OS/release |
| --- | --- |
| Neither | base |
| PCT | base, pct |
| Statistics | base, statistics |
| Both | base, pct, statistics, pct-statistics |

Optional-product profiles require their selected callable/licensed products.
Every matrix job runs the same explicit suite and retains separate reports,
including skips for optional MathWorks products absent from a selected
profile. Jobs use read-only repository permissions and upload artifacts even
after a failing gate; they do not package, publish or install this toolbox.

MATLAB setup and commands use the maintained MathWorks actions. Product
installation names and the optional batch-licence-token mechanism follow the
[official setup action documentation](https://github.com/matlab-actions/setup-matlab).
Actual hosted execution and any required licensing configuration remain
deferred with the user's decision to postpone repository setup. Additional
platform/release compatibility must not be inferred from the prepared matrix.
