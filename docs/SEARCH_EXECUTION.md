# Search execution and classification component paths

Search defaults to `NJobs="auto"`. Independent tasks start or reuse a pool when Parallel Computing Toolbox is available. Path
search also reduces repeated fitting within a training fold. No fitted
preprocessing state is shared between calibration folds. See
[automatic parallel execution](PARALLEL_EXECUTION.md) for the shared policy,
serial opt-out, task boundaries and `Execution` reports.

## PLSDA component-path search

```matlab
prefixes = struct('Autoscale',{false,true});
prefixFactory = @(s) patworks.preprocessing.StandardScaler(WithStd=s.Autoscale);
splits = patworks.modelSelection.makeSplits(size(X,1), ...
    Method="stratified",Labels=y,NumFolds=3,Seed=42);
result = patworks.modelSelection.plsdaPathSearch( ...
    prefixFactory,prefixes,1:8,X,y,Splits=splits);
```

Each preprocessing choice is fitted once per training split. One native PLSDA
fit supplies all requested leading component counts for that split. Prediction
uses the corresponding leading predictor scores and class centroids. It does
not classify continuous indicator predictions or reuse the maximum-count class
distances for smaller models. The winning prefix and actual selected component
count are refitted on all supplied calibration rows.

`PLSDA.predictClassPath(X)` exposes the underlying capability: N-by-A labels,
optionally N-by-C-by-A pseudo-probabilities and per-count decisions. Existing
`predictAllComponents` retains its continuous class-indicator meaning.
Probabilities retain the model's softmax-distance interpretation and are not
calibrated posterior probabilities.

The search mirrors `plsPathSearch`: explicit `Splits` or complement `FoldIDs`,
`Metadata` and row-sliced `SampleMetadata`, scoring weights, callbacks with
explicit direction, `Refit` and `ErrorAction`. Default scoring is balanced
accuracy. Named metrics must be classification metrics. Infeasible high counts
fail separately while feasible lower counts remain available. Numeric, logical,
string, cellstr and categorical class labels retain their types. Class order is
learned independently in each training fold.

`Results` is ordered by preprocessing candidate, then component input order;
ties retain this order. `BestCV` retains per-split predictions and coverage.
`Work` reports preprocessing and PLS fitting calls. Shared group seconds are
reported explicitly, with amortized per-component seconds. Model options use
the same algorithms, scaling and precision settings as native PLSDA.

Prefixes must return a fresh unfitted native Transformer or `[]`. Deterministic
custom preprocessing is the caller's contract; native augmenters require
integer seeds. Shared/global random streams are rejected. All component choices
within a fold see the same preprocessing realization. Vendor classification
models are outside this helper's scope.

## Parallel candidate evaluation

```matlab
result = patworks.modelSelection.gridSearch(factory,candidates,X,y, ...
    Splits=splits,Scoring="rmse",NJobs=6);
```

`gridSearch` and finite `randomSearch` default to automatic scheduling. Empty
numeric `NJobs` or one selects serial PATworks scheduling, including nested
calls made by callbacks. Other nonzero integers request concurrency bounded by
candidate count, CPUs, requested jobs and any existing pool. Negative values
count back from available CPUs. An existing pool is reused without resizing or
deletion; new pools use threads. Automatic mode falls back to serial if PCT is
unavailable, while forced parallel work reports the resource error.

The scheduler uses actual `parfor` candidate tasks. Each worker fits its
candidate independently on every split, with serial inner CV. An automatic
candidate layer that remains serial can instead use automatic fold scheduling.
Results, stable ties and the winner retain original candidate order. Strict
parallel failures report the first error in that order after scheduled tasks
finish. Serial strict execution stops at its first failure. Final refitting
runs on the client. `Execution` reports the actual backend, concurrency, pool
type and selection reason; inspect `BestCV.Execution` for the inner plan.
Candidate seconds exclude queue waiting and are not total search wall time.

Factories, custom estimators and scoring callbacks must be independent,
deterministic and compatible with the selected pool. Native augmenters require
explicit integer seeds. Inner estimators with their own `NJobs` must use serial
execution, preventing nested native parallel scheduling. The caller's exact
global MATLAB RNG handle and state are restored, including final client refit
and errors. Fold seeds are independent of scheduling. Arbitrary side effects,
private streams and shared mutable state in callbacks remain caller-controlled.
Thread support of third-party vendor routines is not assumed; use serial
execution or an explicitly configured compatible pool for those routines.

Parallel scheduling can cost more than it saves for small matrices. Benchmark a
complete representative workflow with its pool already started, and measure
pool startup separately. These APIs do not promise a speedup for every workload.

## Distribution-based parameter generation

```matlab
spec.Components = struct(Type="integer",Lower=1,Upper=8);
spec.Lambda = struct(Type="loguniform",Lower=1e-3,Upper=1e5);
spec.Center = struct(Type="categorical",Values=[false true]);
candidates = patworks.modelSelection.sampleParameters(spec, ...
    NumCandidates=30,Seed=42);
result = patworks.modelSelection.gridSearch(factory,candidates,X,y, ...
    Splits=splits,NJobs=6);
```

`sampleParameters` draws independent settings with replacement from explicit
`uniform`, `loguniform`, inclusive `integer`, or `categorical` descriptors.
Categorical choices may be a cell vector containing structured settings. The
generator uses a local stream, preserves global RNG state and produces ordinary
inspectable candidate structures. It uses base MATLAB and does not accept
arbitrary Python/SciPy distribution objects. `randomSearch` retains its original
sampling without replacement from a finite supplied candidate list.

## Verification and historical 0.5 performance evidence

`PLSDAPathSearchTest` compares labels, pseudo-probabilities and decisions with
independent fits at every component count across both algorithms, single/double
precision, scaled/unscaled predictors and all supported label families. Search
tests compare every candidate score, ranking, out-of-fold prediction and final
prediction, including partial/repeated coverage, weighted callbacks and invalid
high counts. Parallel tests compare serial and concurrent predictions, ordering,
candidate failures, local RNG behaviour, seeded augmentation and pool reuse.

The timings below describe the **0.5 implementation**, including its earlier
candidate-future scheduler. They are retained as historical measurements of
component-path reuse and are not benchmarks of the current `parfor` scheduler
or automatic thresholds.

`tools/benchmarkSearchExecution.m` records a warmed serial baseline and profile
before implementation changes, then makes alternating repeated `timeit`
comparisons of equivalent candidate sets. Baseline profiling measured 49 PLS
fits for two preprocessing settings, eight counts, three folds and final refit.
Class paths require seven. Reports and raw profile data are written under
`artifacts/search_execution_*`. Host activity and BLAS scheduling are uncontrolled;
measured timings are evidence for the recorded workload and environment.

The local Windows/R2024b run used six native threads and two candidate workers.
Each row below is the median of three alternating warmed `timeit` estimates,
with identical arrays, stratified folds, all 16 candidates and final refitting.
Pool setup, input generation and numerical checks are excluded from timing.

| Spectra by variables | Serial independent fits | Class paths | Path ratio | Generic NJobs=2 |
| --- | ---: | ---: | ---: | ---: |
| 20 by 250 | 0.1750 s | 0.0331 s | 5.29x | 0.1449 s |
| 1000 by 3000 | 4.4852 s | 0.7930 s | 5.66x | 3.7094 s |

All candidate scores and the selected out-of-fold predictions agreed between
serial independent fitting and class paths. Candidate-parallel scores agreed
too; selected predictions are also covered by the focused equivalence tests.
Both rows reduced PLS fitting calls from 49 to seven. These are comparisons of
native search strategies, not new Python speed comparisons.

Generic parallel medians were about 1.21x faster in this run. Small-case raw
serial samples ranged from 0.1615 to 0.2711 s and parallel samples from 0.1305
to 0.1722 s, so the overlap does not establish a stable small-case gain. Large
serial samples were 4.3386-4.7670 s and parallel samples 3.6889-3.7543 s.
The larger path gains were clear in both workloads. Raw JSON reports are
`artifacts/search_execution_paired_small.json` and
`artifacts/search_execution_paired_large.json`; the combined approved
validation/demo/timing log is `artifacts/search_execution_validation.log`.
