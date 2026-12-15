# Running work in parallel

Cross-validation, searches, resampling and some models consist of many
independent fits. When Parallel Computing Toolbox (PCT) is available,
PATworks runs these on a local pool: it reuses an open pool, or starts a
small `Threads` pool when none is open, and falls back to serial execution
without PCT. You control it with one option, `NJobs`. The rule that matters
most: parallel and serial runs give the same results (to rounding) for the same seeds, so
choose `NJobs` for speed only, and read `result.Execution` to see what
actually ran.

## Worked example

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4, Scale=false)});
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, NJobs="auto");
cv.Execution
serialCV = patworks.modelSelection.crossValidate(template, cal, Splits=splits, NJobs=1);
```

`cv.Execution.Method` says whether the folds ran in parallel and
`cv.Execution.Reason` why (for example `parallel-unavailable` without PCT, or
`automatic-parallel`). The out-of-fold predictions of `cv` and `serialCV` are
the same to rounding.

## Which one do I use? (the NJobs policy)

The following model-selection APIs default to `NJobs="auto"`:
`gridSearch`, `randomSearch`, `crossValidate`, `imputedCrossValidate`,
`nestedValidate`, `plsPathSearch`, `plsdaPathSearch`, `intervalPLSSearch`,
`multiIntervalPLSSearch`, `selectionStability` and `permutationTest`.

| `NJobs` | Policy |
| --- | --- |
| `"auto"` | Start or reuse a pool for independent tasks when available. |
| `1` or numeric `[]` | Select serial PATworks scheduling. |
| Positive integer greater than one | Request parallel execution with this task limit before resource bounds. |
| Negative integer | Request `max(1, availableCPUs + 1 + NJobs)` workers; `-1` requests all available CPUs before other bounds. |

When a call takes the batched PLS1 engine (plain PLS1 resampling:
[PERFORMANCE.md](PERFORMANCE.md#batched-pls1-resampling)), it runs serially
on the client whatever `NJobs` says, because its matrix products already use
every core; `Execution.Reason` is then `"batched-pls1"`.

Zero, fractional values, logical values and other text are invalid. Forced
requests require PCT unless a single task, an enclosing serial scope or worker
context already makes concurrency unnecessary. Single-worker plans also
remain serial. These
settings control PATworks task scheduling; MATLAB numerical libraries and
external providers can use their own internal computational threads.

A cold automatic request (`NJobs="auto"` with no pool open) starts a fast local
`Threads` pool bounded by `parallelWorkerLimit("threads")` (up to six workers),
even if the first operation has fewer tasks. When a pool (`Threads` or
`Processes`, e.g., 14–20 CPU workers) is **already open**, `NJobs="auto"`,
positive integer `NJobs`, and negative CPU-relative `NJobs` (such as `NJobs=-1`)
reuse the open pool at its **full worker capacity** without clamping to six.
Cold explicit requests exceeding the `Threads` budget (for example `NJobs=20`
or `NJobs=-1` on a 20-thread CPU) or passing `Pool="processes"` to
`parallelPlan` start the local `Processes` pool up to `parcluster("Processes").NumWorkers`.
On `ProcessPool`, read-only matrices and CV splits are broadcast once per call
via `parallel.pool.Constant` (`patworks.internal.poolConstant`), and multi-candidate
searches schedule heavy iterative pipelines (`VSN`, `AsLS`, `AirPLS`, `ArPLS`,
`SVMDA`, `RobustPLS`) first (`candidateTaskOrder`) to prevent tail stragglers on
hybrid P/E-core CPUs while preserving exact 1-based result, tie, and error order.

Automatic mode runs serially when PCT is unavailable or pool startup fails.
A forced request reports the resource error. Pool startup time is part of a
cold run. An eligible small operation can start the pool, which stays available
for later calls.

## Task boundaries and work estimates

Let `F` be the number of CV folds and `G` the preprocessing/settings count.
`numel(X)` refers to the complete input supplied to that API, before row slicing.

| API | Independent work | Work estimate |
| --- | --- | --- |
| `gridSearch` / finite `randomSearch` | Candidate settings | Evaluated candidates times `F` times `numel(X)` |
| `crossValidate` / `imputedCrossValidate` | Validation folds | `F * numel(X)` |
| `nestedValidate` | Outer searches | Outer fold count times `NumInnerFolds` times `numel(X)` |
| PLS / PLSDA path search | Settings groups; folds when there is one settings group | `G * F * numel(X)` times the maximum requested component count capped by the smaller input dimension |
| Interval / multi-interval search | Underlying path stages | The underlying PLS path estimate for each stage |
| `selectionStability` | Training resamples | Resample count times `numel(X)` |
| `permutationTest` | Null response permutations, collected in bounded chunks | Permutation count times `numel(X)` |

Path searches retain one preprocessing fit and one component path for each
settings/fold pair. Splitting the work among workers does not fit a separate
maximum-component model for every requested leading count. Multi-interval
forward/backward/genetic stages remain sequential where one stage depends on
the preceding results; independent work inside a stage can run concurrently.

SVM search parallelizes candidates or CV folds. Native multiclass SVMDA also fits independent class pairs in parallel. A single SVM kernel fit remains
the compiled Statistics and Machine Learning Toolbox operation invoked by
`compose.MatlabEstimator`. This feature does not add a `parfor` loop inside
that fit. SVM needs Statistics; native PLS does not. PCT is optional in both
cases when the selected policy remains serial.

Only one PATworks scheduling level runs concurrently. Parallel candidate
tasks use serial inner CV. Calls made from a worker remain serial even when
they request concurrency. When an automatic outer layer remains on the client,
an automatic inner operation can start or reuse a pool for its own tasks.
Explicit `NJobs=1` or `[]` establishes a serial scope for the complete operation,
including PATworks calls made by its callbacks; a nested forced request does
not override that scope. Custom callbacks that create their own pools or call
MATLAB parallel APIs directly remain the caller's responsibility.

## Inspect the actual execution

Inspect `result.Execution`, rather than inferring execution from the request:

| Field | Meaning |
| --- | --- |
| `Method`, `Backend` | `"serial"` / `"for"` or `"parallel"` / `"parfor"`. |
| `Concurrency`, `PoolType` | Selected task concurrency and actual pool class; serial plans have concurrency one. |
| `Reason` | Why the planner selected that method. |
| `TaskName`, `TaskCount` | Scheduled work and count at that API's task boundary. |
| `NJobsRequested`, `WorkEstimate` | Original request and arithmetic estimate. |
| `WarmPoolWorkThreshold`, `ColdPoolWorkThreshold`, `AutoWorkerLimit` | Legacy threshold fields report zero; `AutoWorkerLimit` reports the cold `Threads` budget (`<= 6`), while warm pools and `Processes` pools scale up to `pool.NumWorkers`. |
| `AvailabilityChecked`, `ParallelAvailable`, `PoolDiagnostic` | Whether PCT was checked, its availability and a pool-start failure identifier if applicable. |

Check `AvailabilityChecked` before interpreting `ParallelAvailable`. Common
reasons include `parallel-unavailable`, `pool-unavailable`, `single-task`,
`single-worker`, `inside-worker`, `explicit-serial`, `serial-scope`,
`automatic-parallel` and `explicit-parallel`.

The outer plan describes that layer. For example, a serial automatic
`gridSearch.Execution` does not assert that every `BestCV` fold ran serially.
Inspect `BestCV.Execution` or `nestedValidate.Searches` as appropriate.
`multiIntervalPLSSearch.Execution` aggregates completed stages: concurrency is
the maximum across stages, and work/task counts are sums. Its `PathExecutions`
retains each stage's actual plan. `permutationTest.Execution.WorkItems`, when
present, records the draw count separately from the scheduled chunk count.

Results retain input order, stable ties and sample identities. Parallel strict
failures report the first input-order task error after scheduled tasks finish;
serial strict execution stops at the first failure. Search `ErrorAction="record"`
continues to retain candidate failure identifiers/messages. Final search
refitting runs on the client. Candidate seconds exclude time waiting for a
worker and are not the wall time of the full operation.

## Randomness and callbacks

CV and nested validation default to `Seed=2300`; fold `k` uses
`mod(Seed+k-1,2^32)` independently of scheduling. Nested callback context carries
`Seed` and `FoldIndex`. Finite random search samples with its own seeded local
stream. Selection stability and response permutation retain their documented
seeded resampling protocols. These APIs restore the caller's exact global
MATLAB random-stream handle and state on success and failure, including final
client refits where applicable.

Factories must return fresh unfitted models. Callbacks must avoid shared
mutable handles and external side effects. Known native augmenters in parallel
fits require explicit integer `Seed` seeds; supplied shared streams do
not become independent merely because a value estimator was copied. Automatic CV uses serial execution when the supplied model stores a shared augmentation stream. Native
inner PATworks estimators may use their automatic default in grid/random
search. User-supplied estimators that manage concurrency should be serial.
Arbitrary private streams, file writes and third-party state cannot be made
independent automatically. Keep stochastic augmentation out of the fixed
prediction procedure unless that is an explicitly intended model contract.

## Example policies

For supplied `X`, `y` and training-only splits:

<!-- not run: template for your own data -->
```matlab
prefix = @(s) patworks.preprocessing.StandardScaler(WithStd=s.Scale);
settings = struct('Scale',{false,true});
automatic = patworks.modelSelection.intervalPLSSearch( ...
    X,y,Splits=splits,Width=20,Step=20,Components=1:3, ...
    PreprocessingFactory=prefix,PreprocessingCandidates=settings);
disp(automatic.Execution)

serial = patworks.modelSelection.intervalPLSSearch( ...
    X,y,Splits=splits,Width=20,Step=20,Components=1:3, ...
    PreprocessingFactory=prefix,PreprocessingCandidates=settings,NJobs=1);

% Requires PCT and requests parallel work even for a small candidate set.
forced = patworks.modelSelection.intervalPLSSearch( ...
    X,y,Splits=splits,Width=20,Step=20,Components=1:3, ...
    PreprocessingFactory=prefix,PreprocessingCandidates=settings,NJobs=6);
```

The component counts must be feasible for each interval and training fold;
inspect recorded failures when adapting these illustrative values. Parallel
execution does not make a minimum selection-CV error independent validation.
Use complete training-only search callbacks in `nestedValidate`, then fit the
final deployment model separately. See [search execution](VALIDATION.md#execution-and-reproducibility)
for component-path behavior and clearly labeled historical timings.

## Validation scope

On Windows R2024b, the same 137 parallel-focused cases passed on a local
thread pool and a local two-worker process pool, with no failures or skips.
They include native paths, real SVM regression/classification, predictions,
ranking, refit, metadata, RNG, serial scopes and augmentation safeguards.
A separate fresh-session check verified automatic four-thread pool creation
for default iPLS and prediction agreement within floating-point tolerance.
Cold duration includes worker startup and compilation; warmed timings below
exclude those costs. Custom estimators, external vendor engines, clusters,
GPU and distributed arrays require separate validation.

## R2026b native-model verification

The 0.11.0 native pool gate passed on Windows R2026b Update 1 without Java,
using two thread workers and two process workers in separate checks.
Worker resolution verified the maintained RobustPCA, RobustPLS, NPLS, MLPCA
and VSN classes with no external PLS provider. Direct fitted outputs matched
serial references on the generated fixtures; outer `parfor` calls preserved
serial nested execution, and parallel RobustPLS/NPLS CV matched serial CV.

Ordered ROBPCA/RSIMPLS and N-PLS stages remain serial inside a fit. MLPCA and
VSN can schedule their independent tasks directly; all can participate in
appropriate outer parallel workflows. These correctness checks do not imply
that every algorithm has internal parallel updates or a measured speedup.
The source report is `artifacts/migration_r2026b/native_pools/summary.json`.
The separate 343-case base-path gate hid optional product paths; pool testing
with PCT available does not emulate a missing product. Caller path and random
state were restored. All 51 demos and 18 final Learn source/live pairs also
passed; the gallery retains its full run plus focused correction and figure-theme
reruns. Archive-specific evidence is recorded in the release-adjacent
`VALIDATION.json`; see [RELEASE.md](https://github.com/JeppeHagedorn/patworks/blob/main/docs/history/RELEASE.md).

## Measured workloads

The 14 November 2026 Windows/R2024b run used an existing two-worker thread
pool and six native computational threads. Each entry is the median of three
alternating warmed `timeit` estimates, including fitting/search/refit.
Inputs and pool startup are excluded. Numerical, ranking, selected-feature,
fit-work and caller-RNG checks passed before timing.

| Workflow | Samples by variables | Serial | Automatic | Actual auto backend |
| --- | --- | ---: | ---: | --- |
| iPLS | 20 by 250 | 0.071 s | 0.055 s | serial |
| Nested PLS grid | 20 by 250 | 0.087 s | 0.089 s | serial |
| iPLS | 1000 by 3000 | 0.559 s | 0.375 s | parfor |
| Nested PLS grid | 1000 by 3000 | 1.019 s | 1.007 s | parfor |
| SVM regression search | 720 by 250 | 0.398 s | 0.228 s | parfor |

Large iPLS and SVM regression were about 1.5x and 1.7x faster in this run.
Nested native PLS showed no meaningful gain. Small serial-mode differences
reflect timing variability rather than parallel execution. Classification
timings were more variable, including differences between equivalent auto
and forced-two-worker runs; inspect raw rounds in the release's parallel
validation report. These are recorded CPU workloads, not universal speedups.
The original/updated serial numerical references match; their separately
collected timings do not isolate a release-to-release performance change.
