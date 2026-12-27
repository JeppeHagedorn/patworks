# Measuring speed

This page shows how to time your own workflow and describes the one speed-up
that changes how some functions run: repeated PLS fits that are computed
together. A speed number means something only for the stated data size,
MATLAB release, hardware, thread count and warm-up, and only when the faster
result also agrees numerically with the reference; every table here and in
the records states them. The dated benchmark records of earlier versions
(against Python `chemotools` and `scikit-learn`, engine optimisations of
0.17.0, the first port) are kept in
[history/PERFORMANCE_BENCHMARKS.md](https://github.com/JeppeHagedorn/patworks/blob/main/docs/history/PERFORMANCE_BENCHMARKS.md).

## Worked example: time your own workflow

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4, Scale=false)}), cal);
one = cal.X(1, :);
predict(model, one);                               % warm up
secondsPerSpectrum = timeit(@() predict(model, one))
```

`timeit` repeats the call and returns a robust estimate in seconds; warm up
first so that the first-call cost (loading code, starting a pool) is not
counted. Time batch fitting, single-spectrum prediction and cross-validation
separately: they scale differently. The benchmark scripts in `tools/`
(`benchmarkPort.m`, `benchmarkNativeModels.m`, `benchmarkSearchExecution.m`,
`benchmarkFastPLS1.m`, `benchmarkPython.py` and others; see
[tools/README.md](https://github.com/JeppeHagedorn/patworks/blob/main/tools/README.md)) produce the table below and the
benchmark records.

## Faster since version 1.2.0

| Function | Data | Time of 1.2.0 divided by time now |
| --- | --- | --- |
| `regression.RobustPLS` | 200 × 2000, 10 components | 75 (16 s to 0.2 s) |
| `monitoring.alignMeasurements`, causal | 5000 scans, 40 assays | more than 30 |
| `regression.bayesianCLS`: nonnegative / simplex / unconstrained | 20 × 2000, 4 pure spectra | 21 / 15 / 8 |
| `preprocessing.OPLEC`, fit | 5000 × 100, 3 components | 15 |
| `regression.CLS`: stepwise / stepwise nonnegative | 500 × 1500, 6 library spectra | 10 / 4.6 |
| `modelSelection.screenPLS` with `BEADS` | 60 × 400, 5 folds | 5.8 |
| `preprocessing.VSN`, automatic tolerance | 60 × 700 | 4.1 |

Median of three alternating rounds of the two versions on one CI machine, MATLAB
R2026b, one thread (`benchmarkAuditSpeedups`). The gain depends on the size of the
data: stepwise CLS with a library of 30 spectra gains only 1.2. The results are the
same, except that `bayesianCLS` draws other random numbers.

## Batched PLS1 resampling

Several functions fit the same PLS model hundreds of times on different rows
or responses: Monte Carlo subsets, bootstrap replicates, the folds of
leave-one-out or repeated cross-validation, the subsamples of a stability
check, the shuffled responses of a permutation test. For a PLS model with
one response (PLS1) these functions fit all their models in one computation
instead of one after another. You do not ask for it. It happens whenever the
conditions below hold, and you get what the separate fits give: the same
subsamples and folds, the same selections, and numbers that agree to about
1e-12 relative.

### What is batched, and what it gains

| Function | Fitted in one computation | Speed-up: tablets / beer / corn / glucose | Largest difference |
| --- | --- | --- | --- |
| `featureSelection.MCUVESelector` | all Monte Carlo subsets | 5.9 / 13.2 / 5.0 / 3.0 | 2.5e-13 |
| `outliers.mccvOutlierMap` | all Monte Carlo splits | 6.2 / 11.0 / 3.7 / 3.9 | 4.7e-13 |
| `bootstrapPLS`, coefficients | all replicates (also the jackknife, out-of-bag and `QueryX` predictions) | 4.6 / 4.5 / 2.7 / 4.2 | 6.3e-13 |
| `bootstrapPLS`, VIP, X weights and loadings | all replicates | 3.4 / 2.2 / 1.8 / 2.6 | 1.2e-12 |
| `plsPathSearch`, leave-one-out | all folds of a candidate | 6.3 / 10.6 / 4.8 / 8.6 | 8.3e-14 |
| `plsPathSearch`, 10 × 10-fold | all folds of a candidate | 5.7 / 8.3 / 4.5 / 6.0 | 1.9e-14 |
| `permutationTest` with [`plsCVWorkflow`](UNCERTAINTY.md#a-fast-permutation-test-for-a-plain-pls) | all shuffled responses | 10.3 / 2.1 / 3.3 / 23.5 | 8.8e-13 |
| `selectionStability` with [`plsSelectionWorkflow`](MODEL_SELECTION.md#check-selection-stability) | all subsamples | not timed in this run | |
| `intervalPLSSearch`, `multiIntervalPLSSearch` | all windows and folds, only where that is predicted to be clearly faster | forced: 1.02 / 0.55 / 0.97 / 1.85 | see below |
| `featureSelection.CARSSelector` | the RMSECV of every round, only where that is predicted to be clearly faster | forced: 1.98 / 0.59 / 1.05 / 1.13 | see below |

Speed-up is the time of the separate fits divided by the time of the
batched computation; the difference is the largest relative difference of
the main result over the four studies (tablets 655 × 650, beer 40 × 926,
corn 80 × 700, glucose 786 × 2729: all rows of the file, of which `load` now
returns 728). Measured in December 2026 on MATLAB Online, MATLAB
26.2.0.3468271 (R2026b) Update 2, 8 threads, with
`benchmarkFastPLS1(Quick=true)`: 40 resamples, 50 bootstrap replicates, 40
permutations, 10 components, warmed `timeit`.

The gain grows with the number of fits that share the data: a single 5- or
10-fold cross-validation gains little, a leave-one-out search or a
permutation test a lot.

Interval searches and CARS are different. Sharing matrices between their
windows or rounds was not reliably faster in these timings (0.55 to 2.0
times; the rows marked "forced", where the benchmark imposed that route),
and it loses digits for deep models on narrow windows (differences up to
2.0e-9 in that run; such folds are detected and fitted on their own). So
`intervalPLSSearch`, `multiIntervalPLSSearch` and `CARSSelector` take that
route only where a cost model predicts a clear win, which is on none of the
four studies: by default they fit fold by fold, with the results of those
fits. One case is batched by default: an interval search that only cuts
columns fits the folds of each window together when the windows are wide
enough. That is the 1.85 of the glucose study, whose shared matrices would
not fit the 512 MiB budget; its CARS run (1.13) was fitted fold by fold.

The constants of that cost model are the shipped defaults. They were set
from the timings above rather than from a designed experiment and may be
retuned. They decide which route computes a result, not the result.

### When it applies

- One numeric response, double precision, and a `patworks.regression.PLS`
  with its default `Algorithm=1` and `MissingX="error"`.
- No preprocessing that learns from the data ahead of the PLS. Row-wise
  steps without fitted state (SNV and the other row normalizers, smoothing and
  derivatives, baselines including `BEADS`, range selection) are allowed and are
  applied once to all rows. `WhittakerFilter` and `PSplineSmoother` count as
  row-wise with a numeric `Lambda` above 0; with `Lambda="gcv"` or `"cv"` they
  keep the per-fold fits. So do filters across samples (`Dimension=1`).
- For `permutationTest` and `selectionStability`: the workflow made by
  `plsCVWorkflow` or `plsSelectionWorkflow`, passed directly and not wrapped
  in another function.

Everything else runs one fit per resample, as before: MSC, scaling steps,
OSC and selectors ahead of the PLS, several responses (PLS2), PLS-DA,
`Algorithm=2`, SIMPLS, single precision, and a bootstrap of scores or with
Procrustes alignment on scores. `nestedValidate` is not batched itself (its
search is your function), but a `plsPathSearch` inside it is.

### Accuracy, random numbers and parallel pools

The batched results agree with the separate fits to about 1e-12 relative;
the largest difference measured on the routes that run by default is
1.2e-12 (table above), and the tests require identical selections and accept
1e-8 on predictions and RMSECV. A resample that is rank deficient, close to
the stability limit of the PLS algorithm or estimated to lose more than
1e-12 is fitted on its own, so `MaxStableComponents`, the
`UnstableComponents` warning and errors such as `MonteCarloRank` are
unchanged. Random draws are made with the same calls in the same order: the
same `Seed` gives the same rows.

A batched call runs serially on the client and uses MATLAB's multithreaded
matrix products, whatever `NJobs` says; no pool is started and the result's
`Execution.Reason` is `"batched-pls1"`. Inside an outer parallel loop it
runs on each worker. See [PARALLEL_EXECUTION.md](PARALLEL_EXECUTION.md).

### Switch it off

```matlab
scope = patworks.internal.fastPLS1("off");   % separate fits until scope is cleared
boot = patworks.modelSelection.bootstrapPLS(4, cal, NumBootstraps=200);
clear scope                                  % previous setting again
```

`patworks.internal.fastPLS1("off")` without an output switches the batched
computations off for the rest of the session (`"on"` switches them back on),
and the environment variable `PATWORKS_FAST_PLS1=off` sets the initial state,
also on parallel workers. Use it to compare both routes on your own data, or
when a result must be reproduced bit for bit with an earlier version.
`benchmarkFastPLS1` in `tools/` times every function above both ways.

### How it works

A PLS1 model with *a* components is the *a*-th Krylov (Lanczos) solution of
X'X b = X'y started at X'y, so many such problems can be advanced together
in one iteration. Resamples are handled as row weights (nothing is copied),
and permutation tests reuse one set of per-fold cross-product matrices for
every shuffled response. The two engines, the per-study timings in
milliseconds, the cost model that decides for interval searches and CARS,
its tuning constants, the accuracy studies and the transform for grids of
smoothing filters are documented in
[design/FAST_PLS1_RESAMPLING.md](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/FAST_PLS1_RESAMPLING.md).
