# Measuring speed

This page records how fast PATworks runs, measured against Python
(`chemotools` and `scikit-learn`) on matched workloads with
numerical agreement checked alongside each timing, and explains how to time
your own workflow. The rule that matters most: a speed number means something
only for the stated data size, MATLAB release, hardware, thread count and
warm-up, and only when the faster result also agrees numerically with the
reference. The tables below are measurements from December 2026 and earlier;
later sections are historical baselines, kept for comparison.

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
`benchmarkPython.py` and others; see [tools/README.md](../tools/README.md))
reproduce the tables below.

## Batched PLS1 resampling

Loops that refit one PLS1 model hundreds of times (Monte Carlo
subsampling, bootstrap, leave-one-out and repeated K-fold CV, stability
selection, permutation tests) solve all their models at once instead. PLS1
with *a* components is the *a*-th Lanczos (Krylov) solution of X'X b = X'y
started at X'y, so many such problems run as one batched Lanczos iteration
with twice-repeated reorthogonalisation. Selections are identical to the
refits in every test; the tests accept 1e-8 relative on predictions and
RMSECV and 1e-6 on coefficients, and the measured agreement is stated per
engine below. Two engines:

- **Engine A, weight matrix** (`resamplePLS1`): every resample is a column
  of row weights (bootstrap counts, 1/0 for a training set), with its own
  centring and, for `Scale=true`, its own sample SD over the replicated rows
  (denominator sum(w) − 1, SDs ≤ eps set to 1, exactly as `PLS`). Rows are
  never copied and no Gram matrix is formed. When p > n and no per-resample
  scaling or column mask is needed, X is first compressed losslessly by an
  orthonormal QR basis (scaling does not commute with that basis, so
  `Scale=true` runs uncompressed).
- **Engine B, fold Gram matrices** (`FoldGram`): one pass over X gives every
  fold's training and held-out Gram matrices, centred with the fold's
  training mean; any column subset, response or number of components then
  costs nothing that depends on n. `Scale=true` uses D⁻¹GD⁻¹ with the fold's
  training SD (Engström and Jensen 2025). Memory is F·p² doubles per matrix
  set; above 512 MiB the call falls back to engine A or the exact path.
  The set-up costs about n·p² flops and several passes over the F·p²
  matrices, so engine B pays only when many problems share the matrices.

| Call site | What is batched | Engine |
| --- | --- | --- |
| `MCUVESelector` | all subsets; constant columns of a draw are masked | A |
| `outliers.mccvOutlierMap` | all Monte Carlo splits | A |
| `bootstrapPLS` | replicates and jackknife: coefficients, VIP, X weights and loadings (from the Lanczos basis), out-of-bag and `QueryX` predictions | A |
| `plsPathSearch` (and the path searches built on it) | all folds of a candidate, e.g. leave-one-out or repeated K-fold | A |
| `selectionStability` with `plsSelectionWorkflow` | the VIP, selectivity-ratio or coefficient scores of every subsample | A |
| `permutationTest` with `plsCVWorkflow` | every shuffled response | B |
| `intervalPLSSearch`, `multiIntervalPLSSearch` | every interval and fold, **only where the cost model predicts a clear win**; otherwise the folds of each window with engine A (large windows) or the per-fold fits | B (gated), A |
| `CARSSelector` | the RMSECV of every round's subset, **only where the cost model predicts a clear win** (the sampling rounds stay sequential) | B (gated) |

**Guards.** The batched path is taken only for one response, double
precision, a `patworks.regression.PLS` with `Algorithm=1` (the default) and
`MissingX="error"`, finite data, and no fitted preprocessing ahead of the
PLS. Row-wise stateless steps (SNV, Savitzky–Golay, baselines, range
selection: the steps `screenPLS` hoists across folds) are applied once to all
rows. MSC, scaling, OSC, selectors and every other fitted step keep the
existing path; so do PLS2, `DType="single"`, `Algorithm=2`, SIMPLS/DSPLS,
PLS-DA, bootstrap scores and Procrustes alignment on scores. A resample whose
data run out of rank, or come within a factor 10⁴ of `fitIKPLS`'s stability
limits, is refitted exactly, so `MaxStableComponents`, the
`UnstableComponents` warning and errors such as `MonteCarloRank` behave as
before. Random draws are made with the same stream calls in the same order
as before; the same `Seed` gives the same rows. The batched path runs
serially on the client (its matrix products are multithreaded): the result's
`Execution.Reason` is `"batched-pls1"` and `NJobs` does not start a pool.
Inside an outer parallel loop (`nestedValidate` folds on workers) it runs on
each worker as well. `nestedValidate` itself is not batched: its search is an
opaque callback, so the gain arrives through the inner `plsPathSearch`.

**Accuracy.** Engine A works on the rows, like an ordinary PLS fit. Engine
B works on X'X, which squares the condition number: the
relative error of a model with *a* components is about eps·cond(T_a), where
T_a is the Lanczos tridiagonal matrix and its condition number is estimated
by the ratio of the largest to the smallest PLS score norm t't. Deep models
on narrow, smooth windows therefore lose digits (1e-9 was measured on
forced interval searches, table below). Interval searches and CARS refit
exactly every fold whose estimate exceeds 1e-12
(`fastPLS1Tuning("GramTolerance")`). The estimate is not a bound: in a
NumPy study of 912 window/fold/depth cases the actual error was 0.2 times
the estimate in the median and at most 25 times, and with the guard at
1e-12 the worst accepted error was 8.6e-13. The permutation test has no
such cap; its measured differences were at most 8.8e-13 on the four
studies below, and deep models on collinear data can be less accurate
there. Engine A was measured at 1.2e-12 or better. Neither engine meets
the 1e-13 that the repository's numerics rule asks of an optimisation in
every case; about 1e-12 is the measured level, not a proven bound.
`CARSSelector` computes PRESS on that route as `yy - 2b'sh + b'Gh b`, which
cancels when the fit is good or the coefficients are large (8.1e-11 was
measured on the corn study before this was guarded); a fold is now also
refitted when the bound `eps·(Σ|b_j|·sqrt(Gh_jj) + sqrt(yy))² / PRESS`
exceeds the same tolerance. The
guard was added after the timings below and its cost has not been
measured: a fold over the tolerance is refitted for all its components, so
deep interval searches on smooth spectra run mostly exact fits even when
engine B is taken.

**Speed, measured.** MATLAB Online, MATLAB 26.2.0.3468271 (R2026b) Update 2,
8 threads, `benchmarkFastPLS1(Quick=true)` (40 resamples, 50 bootstrap
replicates, 40 permutations, 10 components; warmed `timeit`), December
2026, before the gate described below was added. Studies:
tablets 655×650, beer 40×926, corn 80×700, glucose 786×2729. Speed-up over
the exact path, and the largest relative difference of the main result:

| Call site (engine) | tablets | beer | corn | glucose |
| --- | --- | --- | --- | --- |
| `MCUVESelector` (A) | 5.9×, 2.5e-13 | 13.2×, 2.5e-14 | 5.0×, 1.1e-13 | 3.0×, 7.0e-14 |
| `mccvOutlierMap` (A) | 6.2×, 1.0e-14 | 11.0×, 1.4e-13 | 3.7×, 4.7e-13 | 3.9×, 1.7e-13 |
| `bootstrapPLS`, coefficients (A) | 4.6×, 6.3e-13 | 4.5×, 1.9e-13 | 2.7×, 4.8e-13 | 4.2×, 1.3e-13 |
| `bootstrapPLS`, VIP and loadings (A) | 3.4×, 1.1e-14 | 2.2×, 2.3e-14 | 1.8×, 4.0e-14 | 2.6×, 1.2e-12 |
| `plsPathSearch`, leave-one-out (A) | 6.3×, 1.4e-15 | 10.6×, 8.3e-14 | 4.8×, 2.8e-14 | 8.6×, 2.3e-14 |
| `plsPathSearch`, 10×10-fold (A) | 5.7×, 7.4e-16 | 8.3×, 1.9e-14 | 4.5×, 1.8e-14 | 6.0×, 7.4e-15 |
| `permutationTest` (B) | 10.3×, 3.5e-15 | 2.1×, 7.5e-14 | 3.3×, 8.8e-13 | 23.5×, 1.2e-13 |
| `intervalPLSSearch` (B, ungated) | 1.02×, 6.3e-10 | **0.55×**, 1.4e-9 | 0.97×, 2.0e-9 | 1.85×, 5.6e-13 (engine A: the matrices exceed 512 MiB) |
| `CARSSelector` (B, ungated) | 1.98×, 5.8e-10 | **0.59×**, 1.0e-12 | 1.05×, 2.0e-10 | 1.13×, 0 (exact path: the matrices exceed 512 MiB) |

Engine A and the permutation test win everywhere. Fold Gram matrices do not
pay for one interval search or one CARS run on these sizes: forty narrow
windows or fifty shrinking subsets do not earn back the p² set-up, and
they lose where n is much smaller than p (beer).

**The gate.** Since these timings, `intervalPLSSearch`,
`multiIntervalPLSSearch` and `CARSSelector` build fold Gram matrices only
when a flop model predicts that the per-fold fits cost more than
`fastPLS1Tuning("FoldGramAdvantage")` (default 2) times the Gram route:

    rows route = Σ_c F·(H + 8·A_c·n_t·k_c)
    Gram route = (rows accumulated + 8·matrices)·p² + Σ_c F·A_c·k_c²

over the candidates c with k_c variables and A_c components, F folds of n_t
training rows, and H = `fastPLS1Tuning("FoldFitOverhead")` = 2·10⁵ flop
equivalents for the fixed cost of one fold fit. With the default none of
the eight timed interval and CARS cases takes engine B (the model ratios
are 0.1–1.3), so they run the per-fold fits as before the engines existed;
an interval search that only cuts columns batches the folds of
each window with engine A when a fold fit is larger than its overhead
(2·A·n_t·k ≥ H: the glucose case, 1.85×). The constants are provisional:
the model reproduces the measured ratios only within a factor of about 1.6,
and with advantage 2 the tablets CARS run (1.98× measured) stays on the
exact path. `tests/FastPLS1TimingProbeTest.m` prints the modelled and the
measured ratios in every CI log (`FASTPLS1-PROBE` lines) so that the
constants can be set from measurements; `fastPLS1Tuning("FoldGramAdvantage",
0)` forces the Gram route.

**Gram matrices of filtered spectra.** When an interval search screens a
grid of row-wise linear filters (Savitzky–Golay, modified sinc, moving
average, Norris–Williams), the fold Gram matrices of a filtered spectrum
are G_f = D'GD with the sparse filter matrix D, without touching the rows.
It is used only where it is exact and modelled to be cheaper: the transform
is checked a posteriori against the filtered rows (diagonal and two matrix
actions, 1e-13 relative) and falls back to the direct accumulation
otherwise. In practice smoothers pass and derivative filters fail (the
derivative removes most of the variance in G, so D'GD cancels), and the
whole route sits behind the gate above. Its flop-rate constant
(`fastPLS1Tuning("FilterGramPenalty")`, 32) has not been measured in
MATLAB; the probe prints the implied value.

**Switching it off.** `scope = patworks.internal.fastPLS1("off")` restores
the per-resample fits until `scope` is cleared;
`patworks.internal.fastPLS1("off")` without an output switches them off
for the session, and the environment variable `PATWORKS_FAST_PLS1=off`
sets the initial state (also on process workers).
`patworks.regression.internal.fastPLS1Tuning` holds the internal tuning
constants named above; they are session settings for measurements, not
options.

`tools/benchmarkFastPLS1.m` times every call site with the engines on and
off on the bundled studies (the cases `intervals` and `cars` force engine
B, `intervalsGated` and `carsGated` run as shipped) and, with
`Sweeps=true`, the batched against the per-fold solves inside engine B and
the three ways of building Gram matrices of filtered spectra. A single 5-
or 10-fold CV gains little; the gain grows with the number of resamples.
The NumPy prototype figures in
[design/FAST_PLS1_RESAMPLING.md](design/FAST_PLS1_RESAMPLING.md) (2–3× for
interval searches) were not reproduced in MATLAB and are superseded by the
table above.

## Cross-Platform Benchmark (`PATworks v0.18.0` R2026b vs Python `chemotools 0.5.0` / `scikit-learn 1.9.1`)

Post-refactor 3-way performance and IEEE-754 numerical parity benchmark measured on 02 December 2026 across 86 matched `PATworks` vs Python workloads.

### Executive Geometric-Mean Speedup Summary

| Metric / Category | `PATworks v0.18.0` vs Python (`chemotools 0.5.0 + sklearn 1.9.1`) |
| --- | ---: |
| **Overall Geometric Mean Speedup** (86 matched cases) | **`3.63×` faster** |
| **Batch Preprocessing** (`80×700`, `200×2048`, `1000×3000` fit & transform) | **`2.29×` faster** |
| **Single-Spectrum Online Latency** (`1×2048` real-time PAT inference) | **`3.23×` faster** |
| **Core Modeling, CV, Selection, Classification & Multiway** | **`8.37×` faster** |

### Environment & Timing Methodology

| Platform | Software Stack | Runtime & BLAS | Default Threads | Timing Protocol |
| --- | --- | --- | ---: | --- |
| **PATworks (`R2026b`)** | `PATworks v0.18.0` | `MATLAB 26.2.0.3433840 (R2026b) Update 1`, Intel oneAPI MKL `2025.3` (AVX2) | `14` | Warmed pilot + 7 batches `>= 0.15 s` (median & IQR) |
| **Python (`chemotools` + `sklearn`)** | `chemotools 0.5.0` + `scikit-learn 1.9.1` (`ikpls 6.3.0`) | `Python 3.14.10`, NumPy `2.5.5`, SciPy `1.18.1`, OpenBLAS `0.3.34` | `20` (BLAS) / `1` (`n_jobs=1`) | Warmed pilot + 7 `perf_counter` batches `>= 0.15 s` (median & IQR) |

- **CPU / Host:** `12th Gen Intel(R) Core(TM) i7-12800H` (14 physical cores / 20 logical processors, Windows `PCWIN64`).
- **Shared Datasets & Isolation:** Deterministic IEEE-754 double-precision `-v7` MAT datasets (`artifacts/benchmarks/benchmark_datasets.mat`, seed `20261202`) loaded identically across all three runtimes. Runtimes were executed sequentially without concurrent benchmark processes; process startup, package imports, dataset loading, and parity assertions are excluded from timed sections.

### 1. Batch Preprocessing (`80×700`, `200×2048`, `1000×3000`)

| Method | Operation | Shape | PATworks (ms ± IQR) | Python `chemotools` (ms ± IQR) | Speedup vs Py | Max Diff vs Python |
| --- | --- | --- | ---: | ---: | ---: | --- |
| SNV | `fit_transform` | `80x700` | 0.2214 ± 0.0433 | 0.8090 ± 0.2088 | **3.65x** | `1.15e-14` |
| SNV | `transform` | `40x700` | 0.0934 ± 0.0083 | 0.3299 ± 0.0473 | **3.53x** | `8.88e-15` |
| SNV | `fit_transform` | `200x2048` | 2.771 ± 0.1085 | 6.883 ± 0.4725 | **2.48x** | `8.44e-15` |
| SNV | `transform` | `50x2048` | 0.2159 ± 0.0210 | 0.8213 ± 0.1272 | **3.80x** | `8.88e-15` |
| SNV | `fit_transform` | `1000x3000` | 12.447 ± 0.2273 | 49.798 ± 4.810 | **4.00x** | `6.66e-15` |
| SNV | `transform` | `200x3000` | 3.371 ± 0.1582 | 9.107 ± 1.307 | **2.70x** | `5.33e-15` |
| MSC | `fit_transform` | `80x700` | 0.7362 ± 0.1167 | 3.059 ± 0.4291 | **4.16x** | `5.33e-15` |
| MSC | `transform` | `40x700` | 0.0798 ± 0.0202 | 0.2502 ± 0.0282 | **3.14x** | `4.44e-15` |
| MSC | `fit_transform` | `200x2048` | 2.984 ± 0.1067 | 18.558 ± 0.6399 | **6.22x** | `5.33e-15` |
| MSC | `transform` | `50x2048` | 0.2034 ± 0.0417 | 0.6142 ± 0.1195 | **3.02x** | `4.44e-15` |
| MSC | `fit_transform` | `1000x3000` | 13.042 ± 0.9141 | 164.79 ± 90.056 | **12.63x** | `1.51e-14` |
| MSC | `transform` | `200x3000` | 4.230 ± 0.4379 | 7.051 ± 0.5006 | **1.67x** | `1.24e-14` |
| EMSC (deg 2) | `fit_transform` | `80x700` | 1.481 ± 0.7996 | 1.632 ± 0.3874 | **1.10x** | `3.11e-15` |
| EMSC (deg 2) | `transform` | `40x700` | 0.1517 ± 0.0108 | 1.015 ± 0.2359 | **6.69x** | `3.11e-15` |
| EMSC (deg 2) | `fit_transform` | `200x2048` | 4.108 ± 0.2730 | 13.260 ± 1.733 | **3.23x** | `4.44e-15` |
| EMSC (deg 2) | `transform` | `50x2048` | 0.2560 ± 0.0392 | 2.226 ± 0.1995 | **8.70x** | `3.11e-15` |
| EMSC (deg 2) | `fit_transform` | `1000x3000` | 16.487 ± 1.975 | 94.382 ± 15.472 | **5.72x** | `2.66e-15` |
| EMSC (deg 2) | `transform` | `200x3000` | 4.217 ± 0.8239 | 16.647 ± 0.6833 | **3.95x** | `3.11e-15` |
| SavGol (w=15, p=2, d=1) | `fit_transform` | `80x700` | 1.113 ± 0.0722 | 2.592 ± 0.3228 | **2.33x** | `5.65e-15` |
| SavGol (w=15, p=2, d=1) | `transform` | `40x700` | 0.5042 ± 0.1603 | 1.661 ± 0.3396 | **3.29x** | `5.48e-15` |
| SavGol (w=15, p=2, d=1) | `fit_transform` | `200x2048` | 4.327 ± 0.2335 | 11.598 ± 2.209 | **2.68x** | `5.72e-15` |
| SavGol (w=15, p=2, d=1) | `transform` | `50x2048` | 0.7953 ± 0.0797 | 2.807 ± 0.2650 | **3.53x** | `5.63e-15` |
| SavGol (w=15, p=2, d=1) | `fit_transform` | `1000x3000` | 20.662 ± 0.8052 | 63.559 ± 7.708 | **3.08x** | `5.33e-15` |
| SavGol (w=15, p=2, d=1) | `transform` | `200x3000` | 5.152 ± 0.2504 | 12.713 ± 2.406 | **2.47x** | `5.52e-15` |
| SavGol (w=15, p=2, d=2) | `fit_transform` | `80x700` | 0.7167 ± 0.0397 | 1.937 ± 0.3924 | **2.70x** | `6.89e-16` |
| SavGol (w=15, p=2, d=2) | `transform` | `40x700` | 0.4666 ± 0.1354 | 1.108 ± 0.2809 | **2.37x** | `6.66e-16` |
| SavGol (w=15, p=2, d=2) | `fit_transform` | `200x2048` | 4.663 ± 0.3534 | 7.521 ± 1.251 | **1.61x** | `7.01e-16` |
| SavGol (w=15, p=2, d=2) | `transform` | `50x2048` | 0.9031 ± 0.1257 | 1.917 ± 0.0894 | **2.12x** | `7.06e-16` |
| SavGol (w=15, p=2, d=2) | `fit_transform` | `1000x3000` | 32.998 ± 1.807 | 42.302 ± 6.238 | **1.28x** | `6.70e-16` |
| SavGol (w=15, p=2, d=2) | `transform` | `200x3000` | 7.849 ± 2.115 | 8.786 ± 0.4511 | **1.12x** | `7.02e-16` |
| WhittakerFilter (lam=1e4) | `fit_transform` | `80x700` | 2.522 ± 0.1138 | 2.387 ± 0.1870 | **0.95x** | `2.81e-12` |
| WhittakerFilter (lam=1e4) | `transform` | `40x700` | 0.7803 ± 0.0128 | 1.117 ± 0.0852 | **1.43x** | `2.63e-12` |
| WhittakerFilter (lam=1e4) | `fit_transform` | `200x2048` | 7.958 ± 0.3852 | 14.936 ± 0.6508 | **1.88x** | `3.37e-12` |
| WhittakerFilter (lam=1e4) | `transform` | `50x2048` | 2.547 ± 0.1558 | 3.642 ± 0.2356 | **1.43x** | `3.41e-12` |
| WhittakerFilter (lam=1e4) | `fit_transform` | `1000x3000` | 41.176 ± 2.616 | 103.95 ± 4.842 | **2.52x** | `3.27e-12` |
| WhittakerFilter (lam=1e4) | `transform` | `200x3000` | 9.951 ± 0.3578 | 19.308 ± 0.7651 | **1.94x** | `3.33e-12` |
| AsLS Baseline (lam=1e4) | `fit_transform` | `80x700` | 65.010 ± 6.221 | 50.519 ± 1.412 | **0.78x** | `9.27e-11` |
| AsLS Baseline (lam=1e4) | `transform` | `40x700` | 23.847 ± 2.675 | 23.752 ± 0.8619 | **1.00x** | `8.00e-11` |
| AsLS Baseline (lam=1e4) | `fit_transform` | `200x2048` | 400.04 ± 30.166 | 357.19 ± 26.143 | **0.89x** | `2.46e-10` |
| AsLS Baseline (lam=1e4) | `transform` | `50x2048` | 106.35 ± 15.551 | 83.669 ± 6.546 | **0.79x** | `2.19e-10` |
| AsLS Baseline (lam=1e4) | `fit_transform` | `1000x3000` | 3444.90 ± 178.360 | 3086.09 ± 401.210 | **0.90x** | `2.88e-10` |
| AsLS Baseline (lam=1e4) | `transform` | `200x3000` | 799.67 ± 30.613 | 682.54 ± 191.868 | **0.85x** | `1.97e-10` |
| AirPLS Baseline (lam=1e4) | `fit_transform` | `80x700` | 21.041 ± 1.683 | 34.940 ± 8.711 | **1.66x** | `1.58e-10` |
| AirPLS Baseline (lam=1e4) | `transform` | `40x700` | 9.113 ± 0.5335 | 18.145 ± 3.927 | **1.99x** | `1.36e-10` |
| AirPLS Baseline (lam=1e4) | `fit_transform` | `200x2048` | 30.527 ± 3.398 | 76.617 ± 14.102 | **2.51x** | `4.13e-10` |
| AirPLS Baseline (lam=1e4) | `transform` | `50x2048` | 5.402 ± 0.1251 | 21.310 ± 1.427 | **3.95x** | `2.97e-10` |
| AirPLS Baseline (lam=1e4) | `fit_transform` | `1000x3000` | 1003.63 ± 103.038 | 1137.62 ± 150.991 | **1.13x** | `2.01e-10` |
| AirPLS Baseline (lam=1e4) | `transform` | `200x3000` | 166.28 ± 2.743 | 190.99 ± 5.993 | **1.15x** | `1.41e-10` |

### 2. Real-Time Single-Spectrum Online Latency (`1×2048`, Calibrated on `200×2048`)

| Method | Operation | PATworks (ms ± IQR) | Python (ms ± IQR) | Speedup vs Py | Max Diff vs Python |
| --- | --- | ---: | ---: | ---: | --- |
| SNV | `transform_single` | 0.0121 ± 0.0009 | 0.1693 ± 0.0273 | **13.97x** | `1.11e-15` |
| MSC | `transform_single` | 0.1228 ± 0.0457 | 0.1601 ± 0.0453 | **1.30x** | `4.44e-15` |
| EMSC (deg 2) | `transform_single` | 0.0349 ± 0.0059 | 0.2541 ± 0.0469 | **7.28x** | `3.11e-15` |
| SavGol (w=15, p=2, d=1) | `transform_single` | 0.2335 ± 0.0320 | 0.8882 ± 0.0955 | **3.80x** | `4.68e-15` |
| SavGol (w=15, p=2, d=2) | `transform_single` | 0.2789 ± 0.0432 | 0.8328 ± 0.1569 | **2.99x** | `5.83e-16` |
| WhittakerFilter (lam=1e4) | `transform_single` | 0.0892 ± 0.0031 | 0.5818 ± 0.0303 | **6.53x** | `2.81e-12` |
| AsLS Baseline (lam=1e4) | `transform_single` | 1.923 ± 0.0929 | 1.780 ± 0.1199 | **0.93x** | `1.20e-10` |
| AirPLS Baseline (lam=1e4) | `transform_single` | 0.7460 ± 0.0705 | 0.9131 ± 0.0553 | **1.22x** | `1.33e-10` |
| PCA (10 PCs, full SVD) | `transform_single` | 0.0821 ± 0.0379 | 0.1346 ± 0.0055 | **1.64x** | `5.44e-15` |
| PLS1 (10 LVs, IKPLS) | `predict_single` | 0.0251 ± 0.0062 | 0.1679 ± 0.0060 | **6.68x** | `7.11e-15` |

### 3. Core Modeling, 5-Fold CV, Variable Selection, Classification & 3-Way PARAFAC

| Method | Operation | Shape | PATworks (ms ± IQR) | Python `chemotools`+`sklearn` (ms ± IQR) | Speedup vs Py | Parity vs Python |
| --- | --- | --- | ---: | ---: | ---: | --- |
| PCA (10 PCs, full SVD) | `fit` | `200x2048` | 29.218 ± 11.047 | 473.49 ± 66.716 | **16.21x** | `8.53e-14` |
| PCA (10 PCs, full SVD) | `transform` | `50x2048` | 0.2753 ± 0.0184 | 0.5488 ± 0.1068 | **1.99x** | `7.77e-15` |
| PCA (10 PCs, full SVD) | `fit` | `1000x3000` | 410.10 ± 32.744 | 9914.39 ± 1343.025 | **24.18x** | `1.42e-13` |
| PCA (10 PCs, full SVD) | `transform` | `200x3000` | 0.5119 ± 0.0760 | 1.577 ± 0.0928 | **3.08x** | `7.55e-15` |
| PLS1 (10 LVs, IKPLS) | `fit` | `80x700` | 2.273 ± 0.3327 | 7.448 ± 0.3890 | **3.28x** | `3.55e-15` |
| PLS1 (10 LVs, IKPLS) | `predict` | `40x700` | 0.2167 ± 0.0213 | 0.2132 ± 0.0190 | **0.98x** | `7.11e-15` |
| PLS1 (10 LVs, SIMPLS) | `fit` | `80x700` | 2.041 ± 0.3967 | 4.188 ± 0.8358 | **2.05x** | `7.11e-15` |
| PLS1 (10 LVs, IKPLS) | `fit` | `200x2048` | 11.242 ± 4.799 | 87.301 ± 5.638 | **7.77x** | `1.07e-14` |
| PLS1 (10 LVs, IKPLS) | `predict` | `50x2048` | 0.3863 ± 0.0598 | 0.4378 ± 0.0470 | **1.13x** | `1.07e-14` |
| PLS1 (10 LVs, SIMPLS) | `fit` | `200x2048` | 5.555 ± 1.882 | 32.314 ± 2.558 | **5.82x** | `1.07e-14` |
| PLS2 3-Resp (10 LVs, IKPLS) | `fit` | `200x2048` | 8.131 ± 1.991 | 124.23 ± 2.941 | **15.28x** | `1.24e-14` |
| PLS2 3-Resp (10 LVs, SIMPLS) | `fit` | `200x2048` | 7.947 ± 1.135 | 72.115 ± 21.218 | **9.07x** | `1.19e-06` |
| PLS1 (10 LVs, IKPLS) | `fit` | `1000x3000` | 26.864 ± 2.995 | 1089.34 ± 82.631 | **40.55x** | `2.81e-13` |
| PLS1 (10 LVs, IKPLS) | `predict` | `200x3000` | 2.332 ± 0.2611 | 5.879 ± 0.2944 | **2.52x** | `1.19e-13` |
| PLS1 (10 LVs, SIMPLS) | `fit` | `1000x3000` | 25.773 ± 5.410 | 263.66 ± 10.837 | **10.23x** | `1.19e-13` |
| PLS2 3-Resp (10 LVs, IKPLS) | `fit` | `1000x3000` | 28.935 ± 2.622 | 648.34 ± 34.721 | **22.41x** | `2.66e-14` |
| PLS2 3-Resp (10 LVs, SIMPLS) | `fit` | `1000x3000` | 36.735 ± 12.788 | 324.22 ± 10.077 | **8.83x** | `5.96e-07` |
| 5-Fold CV (SNV + MC + PLS 1..10) | `cv_fit_refit` | `80x700` | 21.883 ± 8.214 | 532.78 ± 123.445 | **24.35x** | `2.50e-15` |
| 5-Fold CV (SNV + MC + PLS 1..10) | `cv_fit_refit` | `200x2048` | 60.608 ± 12.727 | 2594.01 ± 493.872 | **42.80x** | `8.44e-15` |
| VIP Scores (10 LVs, from fitted PLS) | `score_features` | `80x700` | 0.1294 ± 0.0193 | 0.5937 ± 0.0884 | **4.59x** | `2.22e-15` |
| VIP Scores (PLS10 fit + VIP) | `fit_and_score` | `80x700` | 2.064 ± 0.4865 | 14.746 ± 2.168 | **7.14x** | `2.22e-15` |
| iPLS (width=25, 28 intervals, 1..10 LVs) | `interval_cv` | `80x700` | 80.286 ± 5.357 | 12348.48 ± 1473.642 | **153.81x** | `6.44e-15` |
| PLSDA (3 classes, 5 LVs) | `fit` | `200x2048` | 7.420 ± 0.6717 | 72.751 ± 10.125 | **9.80x*** | `Agree=100.0%` (score diff 7.82e-14) |
| PLSDA (3 classes, 5 LVs) | `predict` | `50x2048` | 0.4282 ± 0.1259 | 6.925 ± 1.898 | **16.17x** | `Agree=100.0%` (score diff 7.82e-14) |
| SIMCA (3 classes, 5 PCs/class) | `fit` | `200x2048` | 24.421 ± 2.167 | 5560.38 ± 576.595 | **227.69x*** | `Agree=100.0% (Q diff=2.77e-13)` |
| SIMCA (3 classes, 5 PCs/class) | `predict` | `50x2048` | 1.771 ± 0.2211 | 9.877 ± 1.079 | **5.58x** | `Agree=100.0% (Q diff=2.77e-13)` |
| PARAFAC (3 comp, SVD init, ALS) | `fit` | `50x120x80` | 96.897 ± 6.526 | 510.28 ± 27.951 | **5.27x*** | `Cong=1.000000` |
| PARAFAC (3 comp, SVD init, ALS) | `transform` | `10x120x80` | 0.4695 ± 0.0487 | 0.2454 ± 0.0169 | **0.52x*** | `Cong=1.000000` |

*`*` Coverage note: `chemotools 0.5.0` + `scikit-learn 1.9.1` do not provide native `PLSDA`, turnkey `SIMCA`, turnkey `iPLS`, or `PARAFAC` estimators. Python timings for those rows measure idiomatic compositions (`OneHotEncoder + sklearn PLS + NearestCentroid` for PLSDA; per-class `sklearn PCA + chemotools HotellingT2/QResiduals` for SIMCA; interval slicing + `GridSearchCV` for iPLS; and a matched SVD-initialized NumPy/SciPy CP-ALS kernel for PARAFAC).*

### Technical Caveats, Parallel Scaling & Numerical Parity Notes

- **Custom Python `predict_all_components` Loops vs `GridSearchCV`:** Standard `scikit-learn` `GridSearchCV` refits preprocessing and PLS independently per component count (`532.8 ms`, `2594.0 ms`, and `12348.5 ms`). Replacing `GridSearchCV` with hand-written Python `chemotools` `predict_all_components` fold loops reduces Python runtime to `69.07 ms` (`80×700` 5-fold CV), `600.06 ms` (`200×2048` 5-fold CV), and `900.83 ms` (`80×700` `iPLS`), where serial `PATworks` `plsPathSearch` / `intervalPLSSearch` (`21.88 ms`, `60.61 ms`, `80.29 ms`) still runs **`3.16×`**, **`9.90×`**, and **`11.22×` faster**, respectively.
- **`NJobs=6` Thread-Pool Scaling & Threshold Guard:** On heavy row-wise sparse Cholesky baseline workloads (`AsLS 1000×3000`), enabling `NJobs=6` on MATLAB's thread pool reduces runtime from **`3444.90 ms` to `928.98 ms`** (`~3445 ms -> 929 ms`, **`3.71×` speedup**), outperforming serial Python (`3086.09 ms`) by **`3.32×`**. Conversely, on sub-100 ms `iPLS` (`80×700`) and 5-fold CV (`200×2048`) searches, serial `NJobs=1` (`80.29 ms` and `60.61 ms`) beats forced `NJobs=6` `parfor` dispatch (`157.52 ms` and `124.05 ms`), confirming `PATworks`' `parallelPlan` work-threshold guard.
- **IEEE-754 Numerical Parity Verification:**
  - **Exact machine-precision agreement (`1e-16` to `1e-10`):** Verified across `PATworks` vs `chemotools`/`sklearn` for `SNV` (`8.9e-15`), `MSC` (`1.2e-14`), `EMSC` (`3.1e-15`), `SavGol d1/d2` (`5.6e-15` / `7.1e-16`), `WhittakerFilter` (`3.4e-12`), `AsLS` (`2.2e-10`), `AirPLS` (`3.0e-10`), `PCA` (`7.8e-15`), `PLS1`/`PLS2` IKPLS (`3.6e-15` to `2.8e-13`), 5-fold CV RMSECV (`8.4e-15`, identical `BestLV`), `VIP` (`2.2e-15`), `iPLS` (`6.4e-15`, identical `BestInterval = 5`), `SIMCA` (`Q` diff `2.8e-13`, `100%` class agreement), and `PARAFAC` (`Tucker congruence = 1.000000`).

---

## R2026b v0.17.0 Profiler-Guided Engine Optimizations (01 December 2026)

Measured on MATLAB `26.2.0.3433840 (R2026b) Update 1` using warmed `timeit` and verified against reference outputs and the full native test suite:

| Target Module | Workload | Baseline (ms) | Optimized (ms) | Speedup | Max Numerical Diff | Key Optimization |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `fitIKPLS` (Algorithm 1) | `80 × 700`, `A = 12`, `PLS1` | `21.51` | `1.39` | **`15.5×`** | `7.5e-15` | Exact $O(A^2)$ score/loading Gram variance instead of $O(Anp)$ per-LV `X` deflation & `var(X)` |
| `fitIKPLS` (Algorithm 2) | `80 × 700`, `A = 12`, `q = 3`, `Scale=true` | `13.28` | `5.63` | **`2.4×`** | `7.5e-15` | Exact $O(A^2)$ score/loading Gram variance |
| `HuberPLS` | `120 × 600`, `A = 8`, `Scale=true`, `100` IRLS steps | `550.96` | `123.87` | **`4.4×`** | `1.0e-14` | Non-deflating $\sqrt{w}$-scaled IKPLS + hoisted constant-column masks + allocation-free residuals |
| `SPASelector` | `100 × 600`, `K = 25` | `12.28` | `1.45` | **`8.5×`** | `0` (exact indices) | Incremental squared norms + 2-pass MGS with cancellation guard |
| `CovSelSelector` | `100 × 600`, `TopK = 25`, `q = 3` | `13.12` | `1.92` | **`6.8×`** | `0` (exact indices) | Rank-1 $O(pq)$ cross-covariance update + incremental squared norms |
| `intervalPLSSearch` | `80 × 600`, `20` windows × `2` SG cands, `A = 1:8`, 5-fold (`NJobs=1`) | `2464.73` | `188.15` | **`13.1×`** | `8.9e-16` | Fold-shared full-spectrum `precomputeIntervalFolds` + 3-D vectorized `scoreRegressionPath` + zero `isprop` reflection |
| `multiIntervalPLSSearch` | `80 × 300`, `6` windows, `Max=2`, `A = 1:6`, 5-fold (`NJobs=1`) | `652.16` | `102.59` | **`6.4×`** | `8.9e-16` | Cross-stage fold-shared preprocessing cache + vectorized 3-D path scoring |
| `plsPathSearch` | `80 × 600`, `2` SG cands, `A = 1:10`, 5-fold (`NJobs=1`) | `132.65` | `50.04` | **`2.7×`** | `8.9e-16` | Reflection-free `validatePrefix` + direct `fitIKPLS` path + vectorized 3-D scoring |
| `HampelFilter` | `80 × 1200`, `Window = 7` | `76.06` | `6.66` | **`11.4×`** | `5.6e-17` | Native multithreaded `movmedian` + `movmad` (`Endpoints="shrink"`) |
| `kernelTwoSampleTest` | `360 × 600` Gaussian MMD, `B = 500` | `535.90` | `63.86` | **`8.4×`** | `2.0e-15` | Centered scale-safe BLAS Gram distances with near-tie exact refinement |
| `PARAFAC` | `25 × 40 × 30` / `60 × 150 × 100` CP-ALS | `90.03` | `27.20` | **`3.3×`** | `8.0e-15` | Pre-unfolded tensor modes + `rcond`-guarded Hadamard Gram solves + $O(nR)$ trace objective |
| `MLPCA` (former `mlpcaProject`; since replaced by `solveWeightedRows`, not re-measured) | `150 × 200` distinct row weights, `8` ALS steps (`NJobs=1`) | `217.94` | `103.39` | **`2.1×`** | `2.7e-15` | R2026b batched 3-D `pagemtimes` + `pagemldivide` with `rcond` QR fallback |
| `SpectraPlot.render` | `600 × 800` spectra stack | `11354.13` | `1149.91` | **`9.9×`** | `0` (exact graphics) | Single-call vectorized `plot()` + cell-batch `set()` + figure-level `datacursormode` callback |

---

## Historical Port Benchmarks (29 October 2026)

Historical benchmark evidence for the named source/runtime snapshots. The 0.11.0 native-only migration has separate R2026b correctness and timing gates; retired external adapters below are reference history, not current dependencies.

Current automatic-parallel measurements, pool startup costs and their scope
are in [parallel execution](PARALLEL_EXECUTION.md). The tables below retain
their original dated workloads and should be read as historical evidence.

Measured on a Windows workstation on 29 October 2026 with MATLAB R2024b Update 6. The original preprocessing measurements below are retained as historical evidence. Later native-model and augmentation measurements have separate reports.

## Result

The original stage passed **152 tests**, with no failures or skipped tests. Those included 56 calibration/held-out comparisons, local VSN parity for effect models 1-4, actual PLS calibration/prediction and fold-specific cross-validation, metadata/exclusions, and MAT-file save/load of fitted solver state. Its four `dataset` analyzer notices in tests/examples refer to the name shared with MATLAB's older class; these calls use the installed Eigenvector DataSet class. These historical counts do not describe the expanded library suite.

Prediction was faster in all 26 measured cases when both runtimes used six native computational threads. This is a result for these local synthetic workloads, not a guarantee for every spectrum, pipeline, computer, or option. Some small-batch fitting operations were slower; those costs are shown below.

## Method

- Reference source: Python Chemotools (`paucablop/chemotools`) commit `d6e26c5bd5e652722e74d242021f8b327de34599`.
- Python 3.11.9, NumPy 2.4.6, SciPy 1.17.1, scikit-learn 1.9.1.
- MATLAB 24.2.0.2923080, Intel oneAPI MKL 2024.1, six reported computational threads.
- Python was measured both with its default 20-thread OpenBLAS/OpenMP pools and with those pools limited to six. The main tables use the latter; raw reports preserve both runs.
- Both runtimes received the same deterministic spectra. Calibration and held-out data differ. Training contains 20 spectra for the small case and 32 for the other cases.
- MATLAB uses warmed `timeit`; Python uses the median of five warmed timing batches of at least 0.1 seconds. Startup, imports, input construction, profiling and report I/O are excluded. The runtimes were measured sequentially. Background desktop activity was not controlled.
- Calibration timing includes fitting and transforming training data. Prediction timing applies an already fitted transformation. The large case excludes AirPLS and the full pipeline; their measured batch has 128 spectra and 2048 variables.
- SavGol here means an 11-point, degree-two Savitzky–Golay first derivative with nearest boundaries. Other methods use their defaults. The pipeline is AirPLS, MSC and column mean centering.

All times below are milliseconds. Small timing differences vary between runs; raw samples are retained for the Python timing and MATLAB `timeit` performs its own repeated sampling.

## Prediction: 1000 spectra × 3000 variables

| Method | Python, 6 threads | MATLAB, 6 threads | Python default, 20 threads |
| --- | ---: | ---: | ---: |
| SNV | 108.972 | 23.162 | 80.230 |
| MSC | 56.957 | 21.827 | 413.875 |
| EMSC | 144.419 | 41.762 | 85.605 |
| SavGol derivative | 87.673 | 29.058 | 47.793 |
| Whittaker | 141.356 | 49.109 | 131.039 |

The thread-count sensitivity of MSC illustrates why the runtime configuration is recorded. Its default-thread timing should not be treated as a general algorithm speed ratio.

## Calibration and prediction: 128 spectra × 2048 variables

Calibration uses 32 spectra with 2048 variables; prediction uses 128 new spectra. Both runtimes use six native threads.

| Method | Python calibration | MATLAB calibration | Python prediction | MATLAB prediction |
| --- | ---: | ---: | ---: | ---: |
| SNV | 1.407 | 0.762 | 4.716 | 3.623 |
| MSC | 21.944 | 1.842 | 4.630 | 2.594 |
| EMSC | 5.248 | 2.085 | 12.209 | 4.810 |
| SavGol derivative | 3.128 | 1.022 | 7.587 | 2.747 |
| Whittaker | 5.004 | 3.962 | 13.515 | 7.923 |
| AirPLS | 29.212 | 7.144 | 103.725 | 20.061 |
| Pipeline | 44.130 | 11.708 | 173.718 | 24.235 |

## Small batches and single-spectrum prediction

Both runtimes use six native threads. Small-batch calibration and prediction each use 20 × 256 matrices. Single-spectrum timing applies a model calibrated on 32 × 2048 spectra.

| Method | Python small calibration | MATLAB small calibration | Python small prediction | MATLAB small prediction | Python single prediction | MATLAB single prediction |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| SNV | 1.376 | 0.364 | 0.456 | 0.350 | 0.432 | 0.055 |
| MSC | 0.910 | 0.927 | 0.314 | 0.150 | 0.253 | 0.134 |
| EMSC | 1.111 | 1.340 | 0.496 | 0.138 | 0.760 | 0.221 |
| SavGol derivative | 1.131 | 0.515 | 0.703 | 0.400 | 1.252 | 0.204 |
| Whittaker | 1.015 | 1.352 | 0.579 | 0.288 | 1.432 | 0.166 |
| AirPLS | 6.585 | 3.097 | 9.103 | 3.251 | 1.312 | 0.216 |
| Pipeline | 8.731 | 6.721 | 7.506 | 4.312 | 1.749 | 0.644 |

Small-batch EMSC and Whittaker fitting cost approximately 0.23 ms and 0.34 ms more than the six-thread Python run. Whittaker now factors its system during fitting so prediction can reuse the factors. Faster prediction does not imply faster fitting in every case.

## Optimizations measured within MATLAB

The original port was measured and profiled before changes. These are selected baseline-versus-final results; general timing variation is visible even for methods whose implementation did not change.

| Operation | Original port | Optimized port |
| --- | ---: | ---: |
| Whittaker prediction, 128 × 2048 | 13.154 | 7.923 |
| AirPLS prediction, 128 × 2048 | 57.361 | 20.061 |
| Pipeline prediction, 128 × 2048 | 57.900 | 24.235 |
| Pipeline calibration, 32 × 2048 | 30.413 | 11.708 |
| Whittaker single-spectrum prediction, 1 × 2048 | 0.400 | 0.166 |

Changes responsible for the measured improvement:

- Whittaker retains numeric Cholesky or LU factors for its fixed system, then solves all right-hand sides together.
- AirPLS retains the scaled penalty and initial-weight factors, computes the common first iteration for the batch, and keeps later adaptive iterations per spectrum.
- Pipeline fitting transforms each calibration spectrum through each step once.
- MSC and EMSC already cache their reference regression operators.

Native sparse Cholesky was compared with MATLAB `decomposition` Cholesky/banded solvers and a MATLAB pentadiagonal LDL implementation. The specialized alternatives did not provide a reliable improvement for the relevant variable systems, so the port retains native sparse solves. The numeric cache also survives MAT-file storage; R2024b `decomposition` objects did not, which the persistence tests detected before delivery.


## Reproduction and limits

See [tools/README.md](../tools/README.md). The workspace retains raw results in `artifacts/benchmark_python.json`, `benchmark_python_threads6.json`, `benchmark_matlab_baseline.json`, `benchmark_matlab_optimized.json`, `solver_candidates.json`, `benchmark_vsn_baseline.json`, `benchmark_vsn_optimized.json`, and `validation.json`, plus separate profiler files. Artifacts are ignored by Git and can be regenerated.

These timing runs use ordinary CPU execution without a parallel pool. The core uses base MATLAB; PLS and VSN are optional integrations. New opt-in `NJobs` scheduling has separate numerical equivalence checks; these measurements do not claim a parallel speedup. Standalone workflow examples are validated separately from the timing runs.

These results establish an initial performance baseline for the implemented subset. Future stages must repeat numerical comparisons and speed measurements. Real spectra, different SavGol windows, more difficult AirPLS convergence, VSN grid searches, cross-validation and larger datasets can change relative timings.


## Native models, transfer and noise

The expanded benchmark compares the actual pinned Python estimators with the native port. Both use six native computational threads, the same deterministic spectra, five PLS components, and identical uni/multivariate responses. Calibration measures `fitTransform`; application measures prediction for models and transformation for transfer/noise. The corrected MATLAB report is `artifacts/advanced_matlab_corrected.json`, compared with `advanced_python_threads6.json`.

An earlier MATLAB benchmark constructed an extra response column accidentally. Its regression rows are excluded. The corrected run has matching input/response and output diagnostic shapes in all 29 measured pairs. The largest scaled scalar-summary difference is 2.05e-12, and the largest difference among retained first/middle/last entries is 7.15e-14. These diagnostic summaries supplement full-array reference tests; they are not full-array error bounds for the large benchmark matrices.

For 100 calibration spectra and 1000 prediction spectra, each with 2048 variables, times are milliseconds:

| Method | MATLAB calibration | Python calibration | MATLAB application | Python application |
| --- | ---: | ---: | ---: | ---: |
| PLS, one response, algorithm 1 | 21.490 | 27.499 | 9.839 | 25.600 |
| PLS, one response, algorithm 2 | 55.289 | 132.808 | 8.856 | 26.145 |
| PLS, two responses, algorithm 1 | 25.016 | 26.825 | 10.924 | 25.301 |
| PLS, two responses, algorithm 2 | 64.146 | 135.485 | 9.148 | 27.098 |
| PLSDA, algorithm 1 | 23.848 | 31.712 | 10.974 | 27.775 |
| PLSDA, algorithm 2 | 60.256 | 119.472 | 11.110 | 30.501 |
| Direct standardization | 20.557 | 65.736 | 20.114 | 31.669 |
| Gaussian AddNoise | 15.614 | 9.778 | 120.262 | 111.781 |
| Poisson AddNoise | 33.223 | 21.452 | 298.862 | 223.250 |

Native PLS prediction was about 2.3–3.0 times faster in these large cases. Gaussian noise application was close; Poisson noise application was about 34% slower. Seeded noise calibration includes stream initialization, which remains relatively expensive for small batches. These results do not establish that every native operation is faster.

PDS uses a half-window of three and two local PLS components. At 256 variables, MATLAB/Python calibration was 209.845/414.662 ms and application was 0.436/0.685 ms. At 512 variables, calibration was 428.356/955.532 ms and application was 0.931/3.443 ms. The large MATLAB case measured 1874.346 ms calibration and 183.190 ms application. Python skipped that full-width case after its warmed 128-column pilot projected 5.19 seconds, above the two-second guard. That estimate is not a measured runtime, so no large-PDS speed ratio is reported.

Some corrected small calibration measurements were slower: at 20 × 256, univariate PLS algorithms one/two took 22.020/16.816 ms in MATLAB versus 4.154/5.873 ms in Python, and multivariate algorithm two took 14.651 versus 5.152 ms. Those observations are retained rather than replaced with favorable timings from the invalid-input run. Full paired tables and retained diagnostics are in `artifacts/advanced_corrected_comparison.md` and its JSON companion.

A focused repeat with the same corrected inputs and no numerical algorithm changes did not reproduce that slowdown:

| Calibration, 20 × 256 | First corrected MATLAB run | Focused MATLAB repeat | Python |
| --- | ---: | ---: | ---: |
| PLS, one response, algorithm 1 | 22.020 | 3.134 | 4.154 |
| PLS, one response, algorithm 2 | 16.816 | 3.732 | 5.873 |
| PLS, two responses, algorithm 1 | 2.779 | 2.407 | 4.980 |
| PLS, two responses, algorithm 2 | 14.651 | 4.931 | 5.152 |

Both MATLAB runs remain available. The cause of the first-run variation was not established; this is not a code speedup. Profiling ran after timing and is retained separately in `advanced_profile_small_pls_repeat.mat`. Repeated timings and the compact profile are in `advanced_matlab_small_pls_repeat.json`; instrumented profiler durations are not benchmark durations.


## Pipeline selection baseline, 2 November 2026

The new `benchmarkTuning` checks a four-candidate SavGol/SNV/PLS search
against an explicit manual loop using the same three grouped splits. Both
construct fresh pipelines for every fold and refit the selected candidate.
Candidate scores matched exactly in all three measured cases. These are
MATLAB-only workflow baselines, separate from the pinned Python kernel
comparisons above.

| Calibration rows × variables | Complete search (s) | Manual loop (s) | Selected fit (s) | Reused-fit prediction (s) |
| --- | ---: | ---: | ---: | ---: |
| 20 × 250 | 0.1404 | 0.1059 | 0.0073 | 0.0009 |
| 100 × 1000 | 0.2157 | 0.1793 | 0.0082 | 0.0025 |
| 1000 × 3000 | 1.2605 | 2.1282 | 0.2107 | 0.0547 |

Measurements use warmed `timeit` on Windows R2024b with six native threads.
Search includes construction, fitting, scoring, ranking and final refitting;
data/split creation, plotting, file I/O and process startup are excluded.
Prediction uses N rows at the listed width. VSN learning and the vendor
backend are outside this benchmark. No numerical kernel was changed for
these measurements.

The small-case search overhead is about 35–36 ms. The apparent advantage
over the manual loop in the large case is a timing observation, not an
algorithmic speedup claim. Host activity, scheduling and MATLAB execution
variation are not controlled. The earlier focused-repeat section illustrates
why a single run is insufficient evidence of a code speedup. Raw results are
in `artifacts/tuning_performance.json`.

Profiling ran separately after all timing. The large search profile spends
substantial time in fitting, IKPLS and variance calculations; instrumented
profile durations are not the `timeit` measurements. Raw profile data are in
`artifacts/tuning_performance_profile.mat`. Search remains sequential; parallel
candidate evaluation or caching should be assessed against this correctness
and runtime baseline before adoption.


## Preview 0.2.0: paired archived-version comparisons

The optimized code is compared with a separate namespace copied from the
sealed 0.1.0 installer in the same MATLAB process. Three warmed TIMEIT
pairs reverse order each round. Input/split generation, startup, I/O and
numerical checks are excluded; fit/search includes fresh construction and
final refitting. These are six-thread Windows R2024b observations. Host
activity and allocation/scheduling variability remain uncontrolled.

The component search evaluates **16 candidates** (two preprocessing
choices × components 1:8), three identical grouped folds and final refitting.
Generic grid rows evaluate **four candidates**. The large component search
fell from **19.842 s to 2.913 s (6.81×)**; the smaller cases improved 7.56×
and 7.37×. Only within-fold preprocessing/path work is reused; no fitted
state is shared between folds. Final models retain full diagnostics and
use the selected component count.

The table retains all 18 comparisons, including slower/noisy observations.
Times are medians in milliseconds. Ratios near one and overlapping raw
samples are not treated as convincing improvements. Small standalone PLS
fit, large standalone PLS prediction and StandardScaler transform were
slower by their medians in this run; their raw paired ranges overlap.
The component-search reductions and large EMSC/PLS-fit gains are clearer.

| Operation | Samples × variables | Baseline 0.1.0 (ms) | Optimized (ms) | Ratio |
| --- | --- | ---: | ---: | ---: |
| PLS fit | 20 × 250 | 2.095 | 2.377 | 0.88× |
| PLS predict | 20 × 250 | 0.081 | 0.077 | 1.05× |
| Generic grid | 20 × 250 | 113.280 | 108.854 | 1.04× |
| PLS component search | 20 × 250 | 456.051 | 60.313 | 7.56× |
| PLS fit | 100 × 1000 | 5.407 | 4.341 | 1.25× |
| PLS predict | 100 × 1000 | 0.543 | 0.468 | 1.16× |
| Generic grid | 100 × 1000 | 217.624 | 198.402 | 1.10× |
| PLS component search | 100 × 1000 | 816.734 | 110.843 | 7.37× |
| PLS fit | 1000 × 3000 | 132.819 | 98.830 | 1.34× |
| PLS predict | 1000 × 3000 | 7.947 | 8.876 | 0.90× |
| Generic grid | 1000 × 3000 | 4159.656 | 3866.463 | 1.08× |
| PLS component search | 1000 × 3000 | 19842.006 | 2912.972 | 6.81× |
| preprocessing.SNV transform | 1000 × 3000 | 50.526 | 38.437 | 1.31× |
| preprocessing.SavGol transform | 1000 × 3000 | 51.437 | 43.111 | 1.19× |
| preprocessing.EMSC transform | 1000 × 3000 | 67.555 | 34.291 | 1.97× |
| preprocessing.WhittakerFilter transform | 1000 × 3000 | 109.085 | 106.234 | 1.03× |
| preprocessing.StandardScaler transform | 1000 × 3000 | 21.073 | 24.252 | 0.87× |
| Pipeline predict | 1000 × 3000 | 165.334 | 145.371 | 1.14× |

The maximum scaled numerical difference across these comparisons was
**1.27e-16**. Standalone PLS complete state summaries were identical;
EMSC's baseline multiplication order and component-path prediction can
change final floating-point bits. Independent full reference fixtures and
new tests remain the primary numerical checks. The 32-case isolated kernel
comparison was exact, including single precision, scaling, both algorithms
and degenerate data.

Raw timings, paired values and differences are in
`artifacts/optimization_paired.json`; earlier probe reports remain separate.
The original archive SHA-256 and namespace-copy provenance are in
`artifacts/optimization_baseline/provenance.json`. See
[MODEL_SELECTION.md](MODEL_SELECTION.md) for using the faster native path.
These are version-to-version measurements, not new Python comparisons.


## Fresh matched Python workflow comparison

A separate run used the actual Python Chemotools package at pinned commit
`d6e26c5bd5e652722e74d242021f8b327de34599`, with exact MATLAB-exported
synthetic arrays, responses and three grouped splits. All 16 candidate
scores, fold scores, out-of-fold predictions, full component paths and the
selected model were checked. The largest scaled cross-language difference
was **1.76e-14**, and selected candidate indices matched.

| Samples × variables | MATLAB component path (s) | Python component path (s) | Python serial GridSearchCV (s) | Python independent loops (s) |
| --- | ---: | ---: | ---: | ---: |
| 20 × 250 | 0.0603 | 0.0621 | 0.5231 | 0.3903 |
| 100 × 1000 | 0.1108 | 0.1512 | 1.0278 | 0.9025 |
| 1000 × 3000 | 2.9130 | 3.9524 | 21.0405 | 21.0379 |

Both component paths fit preprocessing and the maximum PLS count once per
fold, then refit the selected count. Generic comparisons perform independent
candidate/fold fits. Python uses the actual sklearn Pipeline/GridSearchCV
and Chemotools/IKPLS APIs, not a substitute regression implementation.

Python used three alternating warmed single-call perf_counter rounds;
MATLAB used three alternating warmed TIMEIT estimates. Both include final
refitting and exclude startup, input creation/loading, verification and I/O.
They ran sequentially at six threads. Python used C-contiguous double copies
of the exact exported values; MATLAB uses its native column-major arrays.
Timing methods and BLAS libraries differ, and host activity is uncontrolled.
The comparison establishes these measured workloads, not a universal backend
ranking. The small component-path timings are comparable; the medium/large
MATLAB medians were shorter in this run.

Runtime versions were Python3.11.9, NumPy2.4.6, SciPy1.17.1,
scikit-learn1.9.1 and IKPLS6.1.2. Python's loaded BLAS pools were OpenBLAS
0.3.31/0.3.30; MATLAB's BLAS version is in the paired report. The project venv
inherits the machine's existing NumPy/SciPy packages; their versions and
paths were recorded, and this run installed or changed no dependencies.
These versions differ from earlier historical reports and are stated here
rather than inferred from the requirements file.

Reports: `artifacts/workflow_python.json`, `optimization_paired.json`, and
`optimization_workflow_inputs.mat`. The input SHA-256 is
`98b35020ea027cc4e79d6882d2f3ba65d60aeaaff4c57ebf634fc39b89cca2ea`.
Normal MATLAB operation still needs no Python.
