<!-- Design hand-over from a separate prototyping session (2026-12-06). Decisions taken by the maintainer: Scale=true is supported in the fast path; MSC always takes the exact path (no approximate opt-in); permutationTest gets a dedicated fast workflow; all seven integration steps are in scope. -->

# Hand-over: batched resampling engine for PLS1 in PATworks

**Audience:** agents working on `JeppeHagedorn/patworks` (reviewed at commit `49e9537`, 2026-12-06).
**Goal:** make the loops *around* PLS1 (repeated/nested CV, leave-one-out, bootstrap, MC-UVE, permutation tests, interval and subset searches) several times faster without changing any result beyond round-off.
**Status:** prototype validated in NumPy on PATworks study data; core routine also verified as MATLAB-compatible code under Octave 8.4. Nothing has been run inside PATworks itself (Octave cannot run the toolbox's syntax). Treat every speed figure as a NumPy measurement that must be re-measured in MATLAB.

---

## 1. What this is, and what it is not

A single PLS1 cross-validation at typical sizes (n and p in the hundreds to low thousands) is already near the arithmetic floor with IKPLS. There is no worthwhile gain left in one call. The gain is in the loops that call PLS hundreds or thousands of times, where per-call overhead, row copies (`X(rows,:)`) and repeated setup dominate.

Two engines, both exact (not approximations):

| Engine | Use when | Cost per resample/model | Section |
|---|---|---|---|
| **A. Weight-matrix engine** | many row-resamples of the same columns: CV folds, repeated/nested CV, LOO, bootstrap, MC-UVE, jackknife | 2·A matrix products with X, shared across all resamples in BLAS-3 | 2 |
| **B. Fold-Gram engine** | many column subsets or responses on a fixed fold partition: interval/synergy search, CV over selected subsets, permutation tests | A·k² per fold, independent of n | 3 |

Neither is a new PLS algorithm. PLS1 is solved as Lanczos tridiagonalisation of X'X started at X'y, with full reorthogonalisation; the a-th Krylov solution **is** the a-component PLS1 regression vector. The speed comes from solving many such problems in one batched run.

Things tried and rejected (do not revisit without new evidence):

- **Low-rank truncation of X before PLS** (randomised or PCA): large speed-ups on simulated data, but on the tablets data rank 30 was 10% worse in RMSECV and selected 6 components instead of 20. The idea is also published (PCT-PLS, Barros & Rutledge 2004). Only the *lossless* compression (QR when p > n) is used here.
- **Gram transform for filter grids** (`D'GD` for Savitzky-Golay): correct, but not faster at n ≈ 650 (0.7x). Might pay at n in the tens of thousands; untested there.

---

## 2. Engine A: resampling as a weight matrix

### 2.1 Idea

Any row-resampling scheme is an n-by-R matrix `Wt` of nonnegative weights, one column per resample:

- CV fold: 1 for training rows, 0 for held-out rows.
- Repeated K-fold with r repeats: K·r columns.
- Leave-one-out: `ones(n) - eye(n)`.
- Bootstrap: resampling counts (0, 1, 2, ...). Rows with 0 are out-of-bag.
- Monte Carlo subsampling (MC-UVE, MCCV): 0/1.
- Nested CV: the inner training set of (outer fold o, inner fold i) is the product of the two indicators.

For resample r with weights w, mean-centred PLS1 needs only the operator and right-hand side

```
G_r v = Z' (w .* (Z v)) - n_w * zbar_r * (zbar_r' v)        % weighted, re-centred X'X
s_r   = Z' (w .* y)     - n_w * zbar_r * ybar_r
n_w = sum(w),  zbar_r = Z' w / n_w,  ybar_r = y' w / n_w
```

Applied to a k-by-R block V (column r belongs to resample r) this is two dense products, `Z*V` and `Z'*(Wt.*(Z*V))`, for all resamples at once. No Gram matrix is formed and `X(rows,:)` is never copied. Per-resample centring is exact (training means only, no leakage).

When p > n, X is first replaced losslessly by `Z = R'` from `qr((X - mean)', 0)`; regression vectors are mapped back with `P`. This is an orthonormal change of basis and changes nothing but speed.

### 2.2 Reference implementation (MATLAB-compatible, verified under Octave against NIPALS to 1e-14)

```matlab
function [B, b0, stable] = resamplePLS1(X, y, A, Wt)
%resamplePLS1  Mean-centred PLS1 for many resamples at once (reference implementation).
%   [B, b0, stable] = resamplePLS1(X, y, A, Wt)
%   X  n-by-p, y n-by-1, A components, Wt n-by-R nonnegative row weights:
%   column r defines resample r (bootstrap counts, or 1/0 for in/out of a
%   training set).  Rows with weight 0 are that resample's out-of-sample rows.
%
%   B(:, r, a)  p-by-R-by-A regression vectors of the a-component model
%   b0(r, a)    intercepts:  yhat = x * B(:, r, a) + b0(r, a)
%   stable(r)   number of numerically usable components (Krylov rank) per resample
%
%   Equivalent to fitting NIPALS/IKPLS PLS1 on repelem-style resampled rows with
%   the resample's own means, to ~1e-12.  No Gram matrix and no X(rows,:) copies:
%   every resample shares the same BLAS-3 products.
[n, p] = size(X);
R = size(Wt, 2);
xm = mean(X, 1);
Z = X - xm;                                   % global centring: conditioning only
P = [];
if p > n                                      % lossless compression to k = n columns
    [P, Rf] = qr(Z', 0);
    Z = Rf';
end
k = size(Z, 2);
nw = sum(Wt, 1);                              % 1-by-R
zb = (Z' * Wt) ./ nw;                         % k-by-R weighted means
yb = (y' * Wt) ./ nw;                         % 1-by-R
S = Z' * (Wt .* y) - zb .* (nw .* yb);        % k-by-R centred X'y
matvec = @(V) Z' * (Wt .* (Z * V)) - zb .* (nw .* sum(zb .* V, 1));
[Bz, stable] = blanczos(matvec, S, A);        % k-by-R-by-A
b0 = zeros(R, A);
B = zeros(p, R, A);
for a = 1:A
    Ba = Bz(:, :, a);
    if isempty(P), Bp = Ba; else, Bp = P * Ba; end
    B(:, :, a) = Bp;
    b0(:, a) = (yb - sum(zb .* Ba, 1) - xm * Bp).';
end
end

function [B, stable] = blanczos(matvec, S, A)
% Lanczos with full (twice) reorthogonalisation, batched over the columns of S.
[k, M] = size(S);
A0 = min(A, k);
ns = sqrt(sum(S.^2, 1));
V = zeros(k, M, A0);  al = zeros(A0, M);  be = zeros(A0, M);
safe = ns;  safe(safe == 0) = 1;
V(:, :, 1) = S ./ safe;
gs = zeros(1, M);
for j = 1:A0
    W = matvec(V(:, :, j));
    al(j, :) = sum(V(:, :, j) .* W, 1);
    gs = max(gs, abs(al(j, :)));
    for pass = 1:2
        c = sum(V(:, :, 1:j) .* W, 1);        % 1-by-M-by-j
        W = W - sum(V(:, :, 1:j) .* c, 3);
    end
    be(j, :) = sqrt(sum(W.^2, 1));
    if j < A0
        ok = be(j, :) > 1e-13 * gs;
        d = be(j, :);  d(~ok) = 1;
        V(:, :, j + 1) = (W ./ d) .* ok;
    end
end
% all 1..A solutions from the Cholesky recurrence of the tridiagonal matrix
B = zeros(k, M, A);
alive = ns > 0;  stable = zeros(1, M);
ePrev = zeros(1, M);  gPrev = zeros(1, M);  WdPrev = zeros(k, M);  cur = zeros(k, M);
for j = 1:A0
    t = al(j, :) - ePrev.^2;
    alive = alive & (t > 1e-14 * gs);
    d = ones(1, M);  d(alive) = sqrt(t(alive));
    if j == 1, g = ns ./ d; else, g = -ePrev .* gPrev ./ d; end
    g(~alive) = 0;
    Wd = (V(:, :, j) - ePrev .* WdPrev) ./ d;
    cur = cur + Wd .* g;
    B(:, :, j) = cur;
    stable = stable + alive;
    ePrev = be(j, :) ./ d;  ePrev(~alive) = 0;  gPrev = g;  WdPrev = Wd;
end
for j = A0 + 1:A, B(:, :, j) = cur; end
end
```

Notes for a production version:

- Chunk the R dimension (128 to 256 resamples per call) to bound memory: `V` is k-by-R-by-A.
- Out-of-sample predictions for resample r are `X(Wt(:,r)==0,:) * B(:,r,a) + b0(r,a)`. In the compressed case predict in Z-space (`Z * Bz`) and skip the map back through `P` unless coefficients are needed.
- `stable(r)` is the Krylov rank. It is the natural replacement for `MaxStableComponents`; confirm the two agree on rank-deficient draws before relying on it for the existing error paths.
- Implicit expansion over the third dimension is used for reorthogonalisation. `pagemtimes` is not needed.

### 2.3 Measured (NumPy, 4 cores, PATworks study data, IKPLS 6.3.0 single job as baseline)

| Task | Data | Engine A | Baseline | Speed-up | Max rel. deviation |
|---|---|---|---|---|---|
| Leave-one-out, 20 comps, SNV | tablets 655×650 | 1.20 s | IKPLS fast CV 6.08 s | 5.1x | 5e-13 |
| 50× repeated 10-fold, 20 comps, SNV | tablets | 0.85 s | IKPLS fast CV 4.18 s | 4.9x | 7e-13 |
| Bootstrap coefficients, 1000 replicates, 10 comps | tablets | 0.56 s | IKPLS refits 6.4 s | 11.5x | 2e-12 |
| Bootstrap, 1000 replicates, 8 comps | glucose 786×2729 | 0.73 s | 14.6 s | 20x | 1e-12 |
| Bootstrap, 1000 replicates, 8 comps | beer 40×926 | 0.02 s | 0.55 s | 36x | 2e-13 |
| Bootstrap, 1000 replicates, 8 comps | corn 80×700 | 0.03 s | 0.57 s | 17x | 8e-13 |

Bootstrap baselines were extrapolated from 20 refits. Tablets = `X` and `XTest` pooled.

---

## 3. Engine B: per-fold Gram matrices

### 3.1 Idea

For a fixed fold partition, one pass over X gives, per fold f (training size n_t, held-out rows Z_f, held-out size n_f), with Z globally centred and `G = Z'Z`:

```
m_f   = sum(Z_f, 1)',  zbar = -m_f / n_t                       % training mean (Z has zero column sums)
Gt_f  = G - Z_f'Z_f - n_t * zbar*zbar'                         % training Gram, training-centred
Gh_f  = Z_f'Z_f - m_f*zbar' - zbar*m_f' + n_f * zbar*zbar'     % held-out Gram, training-centred
```

and per response y (S = Z'y, ysum = sum(y), y_f held-out values):

```
ybar  = (ysum - sum(y_f)) / n_t
St_f  = S - Z_f'y_f - n_t * zbar*ybar                          % training X'y
sh_f  = Z_f'y_f - m_f*ybar - zbar*sum(y_f) + n_f*zbar*ybar     % held-out X'y
yy_f  = sum(y_f.^2) - 2*ybar*sum(y_f) + n_f*ybar^2
```

Then for any column subset J and any number of components a:

```
b      = PLS1 solution from (Gt_f(J,J), St_f(J))               % Lanczos, A*|J|^2
PRESS_f = yy_f - 2 * b' * sh_f(J) + b' * Gh_f(J,J) * b         % no access to X
```

So after setup, an interval, a synergy combination, a CARS-selected subset or a permuted response costs nothing that depends on n. A permuted or new response only changes `St`, `sh`, `yy` (O(n·p) for the whole batch via one `Z'*Y`).

Memory is 2 · folds · p² doubles. Fine for 10 folds and p up to a few thousand; not for leave-one-out (use Engine A).

### 3.2 Measured (NumPy; baselines extrapolated from 2 to 30 sampled calls each)

| Task | Data | Engine B | Best baseline | Speed-up | Max rel. deviation |
|---|---|---|---|---|---|
| 170 moving-window intervals, 10-fold, 15 comps | tablets | 0.65 s | 1.30 s | 2.0x | 1e-9 vs IKPLS alg. 1 |
| 190 synergy pairs of 20 intervals | tablets | 0.36 s | 1.23 s | 3.4x | 9e-9 |
| 1140 synergy triples | tablets | 3.5 s | 8.9 s | 2.6x | 3e-10 |
| Permutation test, 1000 permutations × full CV | tablets | 7.1 s | 68 s | 10x | 4e-12 |
| 170 intervals, n = 50,000 (semi-synthetic) | resampled tablets | 0.69 s + 0.66 s setup | 25 s | 37x | 1e-10 |
| 200 permutations × full CV, n = 50,000 (semi-synthetic) | resampled tablets | 2.1 s | 136 s | 64x | 8e-12 |

The interval gain scales roughly with n / (folds × components). At small n a share of it comes from batching all folds into one Lanczos run (worth doing only when |J| × responses is small, about ≤ 300; above that a per-fold loop with threaded BLAS was faster).

IKPLS algorithm 2 deviated from the references by up to 5e-7 on narrow intervals, algorithm 1 by up to 1e-9. Harmless, but set equivalence tolerances accordingly.

---

## 4. Where it plugs into PATworks

Observed from a read of the call sites, not from running them. Verify each before changing it.

| Call site | What it does now | Engine | Expected gain | Notes |
|---|---|---|---|---|
| `+featureSelection/MCUVESelector.m` (loop at `for run = 1:obj.NumResamples`) | independent row subsamples, one `PLS.fit` each, accumulates coefficient mean and variance | A | high (bootstrap-like, 10x or more) | Draw all `rows` first with the same stream calls in the same order, then build `Wt`. See caveats on `Scale`, multi-column y and the per-draw `varying` column mask. |
| `+modelSelection/bootstrapPLS.m`, `+internal/runLatentBootstrap.m`, `fitBootstrapModel.m` | `template.fit` per replicate | A | high | Only for plain PLS1 templates. Pipelines with fitted steps must keep the existing path. Check what the latent bootstrap needs beyond coefficients (scores/loadings are not produced by Engine A; see 5). |
| `+modelSelection/+internal/componentPathTask.m` (already has a `fitIKPLS` fast path per fold) | one IKPLS fit per fold | A | moderate (about 5x for many folds or repeats; little for a single 5 to 10-fold) | The existing `canFastIKPLS` guard is the right place to add a PLS1 branch. |
| `+modelSelection/nestedValidate.m` | outer loop calling a user search with inner splits | A | moderate to high, but needs design | The search is a user callback, so batching inner and outer folds together requires a recognisable special case (e.g. `plsPathSearch` on a plain PLS). Otherwise the gain arrives indirectly through `componentPathTask`. |
| `+outliers/mccvOutlierMap.m` (loop `for b = 1:B`, `fitIKPLS` per draw) | Monte Carlo CV | A | high | Same pattern as MC-UVE. |
| `+modelSelection/selectionStability.m` | resample, then run a selector | A if the selector is PLS-coefficient based | depends | |
| `+featureSelection/CARSSelector.m`, sampling rounds | **sequential**: each round's columns depend on the previous round's coefficients and stream state | none for batching | small | Cannot be batched across rounds. Only gain: a lighter single fit than constructing a `PLS` object per round. |
| `+featureSelection/CARSSelector.m`, `subsetRMSECV` (when choosing the round by CV) | folds × rounds `PLS.fit` calls on column subsets | B | moderate (2 to 4x at tablets size) | All rounds share one fold vector, so one Engine B setup serves every round. |
| `+modelSelection/intervalPLSSearch.m`, `multiIntervalPLSSearch.m` | per (preprocessing setting, fold) cache of transformed data, then fits per interval | B | 2 to 4x at n ≈ 650, growing with n | Build one Engine B per preprocessing setting from the cached fold data. Per-fold *fitted* preprocessing breaks the downdating formulas in 3.1; in that case compute `Gt_f`, `Gh_f` directly from each fold's cached `TrainX`/`TestX` (still one Gram per fold, then all intervals reuse it). |
| `+modelSelection/permutationTest.m` | calls an opaque `WORKFLOW(X, Y)` per permutation | B | 10x, but needs an API decision | The workflow is a black box, so the fast path needs an opt-in, e.g. a recognised "CV of plain PLS1 with fixed folds" workflow object. Respect `ExchangeabilityBlocks`, `Groups` and the supplied `Permutations` matrix: only the permuted Y changes, so these are untouched. |

**Correction to an earlier estimate:** CARS was previously guessed at 5 to 10x. The sampling rounds are sequential, so that figure does not apply; only the CV-selection stage batches.

---

## 5. Constraints and caveats

**Model scope**

- **PLS1 only.** A multi-column Y in PATworks means PLS2, which is *not* a set of independent PLS1 models. Keep the existing path for `size(Y,2) > 1` (MC-UVE allocates `coefMean` per response, so it does reach this case).
- **Centring only is implemented.** `Scale=true` needs per-resample weighted standard deviations. In Engine A this is a diagonal column scaling inside the operator, valid only in the uncompressed case (scaling does not commute with the QR compression). In Engine B it follows Engstrøm & Jensen's formulas. Neither is written. Until then, guard the fast path with `~Scale`.
- **Outputs are regression vectors, intercepts and predictions.** Scores, loadings and weights (T, P, W, R) are not produced. Anything that needs them (inspectors, latent-space bootstrap bands, VIP, explained variance) must either keep the existing path or reconstruct them from the Krylov basis, which is not done here.
- **Single precision:** untested. The engine was only run in double. `preparePLSBlocks` casts to `dataType`; either restrict the fast path to double or validate tolerances in single first.

**Preprocessing**

- **Row-wise steps are unaffected**: SNV, Savitzky-Golay, detrending, MSC/EMSC against a *fixed* reference. Apply once before the engine; the result is identical under any resampling.
- **MSC with a training-set reference** changes every row per resample, so strictly it needs a refit. Measured effect of using the global mean instead: 4.6e-5 relative in RMSECV on tablets (10-fold), 9.8e-5 on beer (LOO, n = 40), 1.7e-6 on corn (LOO, n = 80). PATworks should still take the exact path by default; the fast path applies only when the pipeline has no fitted steps before the PLS. (MSC is a per-row scale plus a rank-one shift, so it could be folded into Engine A's operator. Derived, not implemented.)
- **Steps fitted with y** (OSC, OPLS-type filters) and **fitted column steps** always need the existing path.

**Behavioural equivalence to preserve**

- **Random streams.** Draw rows exactly as now (same stream, same call order, e.g. `sampleUnitRows`), then solve. Results must be reproducible for a given `Seed` and identical in which rows were drawn.
- **Constant columns.** MC-UVE and CARS drop columns that are constant within a draw (`varying`) before fitting. A constant column contributes a zero row and column to the centred operator, so the regression weight is exactly zero and the fit is unchanged; but the existing code also uses `nnz(varying)` in rank checks and error messages. Reproduce those checks from `Wt` (a column is constant in resample r if its weighted variance is zero).
- **Rank and stability errors.** Map `stable(r) < NumComponents` to the existing `MonteCarloRank` / `UnstableComponents` behaviour. Thresholds differ (Lanczos breakdown at 1e-13 relative versus whatever `MaxStableComponents` uses), so test on deliberately rank-deficient draws.
- **Grouped sampling units** (`GroupField`, `resolveGroupUnits`) only affect which rows are drawn, so they map directly to `Wt`.
- **Parallelism.** The engine is already BLAS-3 threaded. Running it inside `parfor`/`NJobs` workers will oversubscribe cores; when the fast path is taken, run serially.

**Numerical**

- Engine A never squares the condition number (it applies Z and Z' separately). Engine B works on Gram matrices and evaluates PRESS as a quadratic form, which loses about log10(total SS / PRESS) digits; observed agreement was still 1e-9 or better.
- Reorthogonalisation is applied twice per step. Do not remove it: without it the later components drift.

---

## 6. Acceptance criteria

1. **Equivalence.** For every wired call site, results with the fast path on and off agree to a stated tolerance on the bundled studies (tablets, beer, corn, glucose, barley, straw): 1e-8 relative on predictions and RMSECV, 1e-6 on coefficients, identical selected variables, identical selected component counts. Include deep component counts (up to the rank limit) and a rank-deficient case.
2. **Reference check.** `resamplePLS1` against a deflation-based NIPALS PLS1 on bootstrap, 0/1 and leave-one-out weight matrices, for both n > p and p > n (the Octave test did exactly this and got 8e-15).
3. **Guards.** The fast path is taken only for: single response, double precision, `Scale=false`, no fitted preprocessing ahead of the PLS, and outputs limited to coefficients/predictions. Every other configuration falls through to the existing code unchanged.
4. **Speed.** Per CONTRIBUTING.md, `timeit` before and after in MATLAB. The NumPy figures above are an upper-bound guide: MATLAB's per-call overhead profile differs, and `PLS.fit` object overhead may make the real gains larger or smaller.
5. **Reproducibility.** Same `Seed` gives the same draws and the same results as before, within tolerance.

Suggested order: (1) add the engine as `+patworks/+regression/+internal/` functions with unit tests against `fitIKPLS`; (2) MC-UVE and `mccvOutlierMap` (simplest, independent draws); (3) bootstrap; (4) `componentPathTask` for repeated/LOO CV; (5) Engine B for CARS `subsetRMSECV` and the interval searches; (6) permutation test opt-in; (7) nested CV special case.

---

## 7. Open questions for the maintainer

- Should `Scale=true` be supported in the fast path now (extra derivation and tests), or left on the existing path?
- Is an approximate "global reference" MSC mode acceptable anywhere as an explicit opt-in, or must MSC always refit?
- `permutationTest` takes an opaque workflow. Is a dedicated fast workflow type acceptable API surface?
- Is this worth writing up? Literature check found the building blocks published (Engstrøm & Jensen 2025 for fold-wise X'X; Liland et al. 2020 for wide kernels; Björck & Indahl 2017 for reorthogonalised bidiagonalisation; Barros & Rutledge 2004 for compression before CV) and no paper combining weight-matrix batching or Gram sub-indexing with these loops. One third-party pull request mentions a "kernel-based iPLS" and was not read. Estimate: 25 to 30% for a software note, under 10% for a methods paper.

---

## 8. Prototype files

These live in an ephemeral session and are attached alongside this document; the MATLAB reference above is the part that matters.

| File | Content |
|---|---|
| `resamplePLS1.m`, `test_resamplePLS1.m` | Engine A reference and its Octave test |
| `gramcv.py` | Engine B (`GramCV`), batched Lanczos (`blanczos`), bootstrap routine |
| `resample.py` | Engine A in NumPy; LOO, repeated CV and the MSC reference check |
| `loops.py`, `loops_results.txt` | interval, filter-grid, permutation and bootstrap experiments and their log |
| `bench_real.py`, `bench.py`, `cgpls1.py`, `cgpls1.m` | earlier benchmarks against IKPLS, including the rejected truncation idea |

## 9. References

- Engstrøm & Jensen, Fast Partition-Based Cross-Validation With Centering and Scaling for X'X and X'Y, J. Chemometrics 39 (2025), arXiv:2401.13185
- Engstrøm, Improving Improved Kernel PLS, arXiv:2607.16138 (2026)
- Engstrøm et al., IKPLS, JOSS 9(99):6533 (2024); https://github.com/Sm00thix/IKPLS
- Liland, Stefansson & Indahl, Much faster cross-validation in PLSR-modelling by avoiding redundant calculations, J. Chemometrics 34 (2020), doi:10.1002/cem.3201 (abstract only was read)
- Björck & Indahl, Fast and stable partial least squares modelling, J. Chemometrics 31 (2017), doi:10.1002/cem.2898
- Barros & Rutledge, Principal components transform-partial least squares, Chemom. Intell. Lab. Syst. (2004), doi:10.1016/j.chemolab.2004.03.007 (abstract only was read)
- Dayal & MacGregor, Improved PLS algorithms, J. Chemometrics 11 (1997)

---

## 10. Integration status (2026-12-06)

All seven steps of section 6 are wired, and the three items first deferred
(`selectionStability`, the per-fold loop inside engine B, the linear-filter
Gram transform) were added afterwards. The code is written in a cloud
session without MATLAB: the maths was checked with line-by-line NumPy ports
against independent NIPALS/row computations, and every statement about
MATLAB behaviour waits for the CI run of `tests/FastPLS1EngineTest.m`,
`tests/FastPLS1IntegrationTest.m`, `tests/FastPLS1GramTest.m`,
`tests/PLSSelectionWorkflowTest.m` and `tests/FastPLS1TimingProbeTest.m`.
One MATLAB benchmark run exists (below, "First MATLAB timings"); it changed
the default of engine B for the interval searches and CARS.

### What was built

| Piece | File | Notes |
|---|---|---|
| Batched Lanczos | `+patworks/+regression/+internal/lanczosPLS1.m` | Section 2.2 reference, twice reorthogonalised, Cholesky recurrence; adds fitIKPLS's stopping rules and a "doubtful" flag (below) and optionally returns the Krylov basis |
| Engine A | `+patworks/+regression/+internal/resamplePLS1.m` | weight matrix, chunks of 128 resamples, lossless QR compression when p > n and no per-resample column factor, column mask, `Scale`, per-resample Y, predictions of all rows and of query rows, weights/loadings/VIP |
| Engine B | `+patworks/+regression/+internal/FoldGram.m` | value class: `fromSplits` (downdating for complement splits, direct Grams otherwise), `fromFolds` (per-fold cached data), `setResponse`, `solve`, `press`; responses chunked to bound the basis at about 64 MB |
| Guards | `+patworks/+regression/+internal/fastPLS1Template.m`, `+patworks/+modelSelection/+internal/isStatelessPrefix.m` | one place for the section 6.3 checks |
| Escape hatch | `+patworks/+internal/fastPLS1.m` | `scope = fastPLS1("off")` (restored when cleared), session-wide without output, `PATWORKS_FAST_PLS1=off` |
| Tuning constants | `+patworks/+regression/+internal/fastPLS1Tuning.m` | `FoldLoopThreshold` (Inf), `FilterGramPenalty` (32), `FoldGramAdvantage` (2), `FoldFitOverhead` (2e5), `GramTolerance` (1e-12); query, or set with a scope that restores; all provisional |
| Engine B gate | `+patworks/+regression/+internal/foldGramWorthwhile.m` | flop model: fold Gram matrices against per-fold fits ("Engine B gate" below) |
| Filter matrix | `+patworks/+preprocessing/+internal/linearFilterMatrix.m`, `FoldGram.applyLinearFilter` | sparse D of a row-wise linear filter (`SavGol`, `ModifiedSincFilter`, `MeanFilter`, `NorrisWilliamsDerivative`, Pipelines of these) and the guarded transform D'GD |
| Selection workflow | `+patworks/+modelSelection/plsSelectionWorkflow.m`, `+internal/evaluatePLSSelectionWorkflow.m`, `+internal/batchedPLSSelection.m` | public factory (VIP, selectivity ratio, coefficients; `Threshold` or `TopK`) and its batched evaluation with engine A |
| Timing probe | `tests/FastPLS1TimingProbeTest.m` | prints `FASTPLS1-PROBE` lines in the CI log; asserts numeric agreement only |

### Call sites

| Step | Call site | Wired as | Not taken for |
|---|---|---|---|
| 2 | `MCUVESelector` | all draws first (same `sampleUnitRows` calls), engine A with the per-draw `varying` mask, errors re-raised in draw order | multi-column Y |
| 2 | `outliers.mccvOutlierMap` | splits drawn by the same `mcStreams` substreams, engine A with the per-split component count `fitIKPLS` would use; Pipelines with stateless prefixes too | other templates |
| 3 | `bootstrapPLS` (`runLatentBootstrap`, `bootstrapReplicateTask`) | engine A per chunk of 64 replicates; coefficients, VIP, X weights and X loadings, OOB and `QueryX` predictions; jackknife draws the same way; wild bootstrap with one response per replicate; alignment, pruning and interval code unchanged (`bootstrapReplicateTask` takes the precomputed values) | `Quantities` with `"scores"`, `Alignment="procrustes"` with `ProcrustesMode` `"scores"`/`"both"`, PCA |
| 4 | `componentPathTask` / `componentPathSearch` | engine A over all folds of a candidate (LOO, repeated K-fold, any splits); row-wise stateless prefixes applied once | prefixes that learn (MSC, scaling, ...), PLS-DA, multi-response |
| 5 | `CARSSelector` `subsetRMSECV` | one `FoldGram` (with held-out Grams) for all rounds; PRESS as the quadratic form | **gate says no** (default on every bundled study), fold Grams above 512 MiB, folds over `GramTolerance` (then the existing loop) |
| 5 | `intervalPLSSearch`, `multiIntervalPLSSearch` | `intervalFoldGrams`: downdated Grams for interval cutting only, `fromFolds` Grams from `precomputeIntervalFolds`' cache when preprocessing is fitted per fold (or D'GD of the unfiltered folds where exact and cheaper); predictions from the cached test rows; multi-interval builds them once for all stages | **gate says no** (default on every bundled study), settings whose cache failed, total Grams above 512 MiB, folds over `GramTolerance`. Without Grams, interval-only cutting uses engine A per interval when `2·A·n_t·k ≥ FoldFitOverhead`, else the per-fold fits |
| new | `selectionStability` + new `modelSelection.plsSelectionWorkflow` | recognised through `functions(selector)` (as `plsCVWorkflow`); subsamples drawn by the unchanged code, scores of all subsamples from engine A, cut-off by the same `scoreSupportMask` as the exact evaluation; unusable subsamples (rank, doubtful) evaluated by the closure itself | any other selector, `Y` with several columns, data the guards reject |
| 6 | `permutationTest` + new `modelSelection.plsCVWorkflow` | `plsCVWorkflow` returns `@(X, y) evaluatePLSCVWorkflow(spec, X, y)` (a `crossValidate`); `permutationTest` recognises it through `functions(workflow)`, draws all row orders with the same `generateRows`/`Permutations` code, scores all shuffled responses from PRESS (engine B; engine A with replicated columns when the Grams would exceed 512 MiB); a shuffle that leaves Y unchanged gets exactly the observed statistic | wrapped workflows, multi-response or label Y |
| 7 | `nestedValidate` | **not special-cased.** The search is an opaque `@(X, y, inner, context)` closure; recognising "plsPathSearch on a plain PLS" would mean parsing the closure's text and captured variables, which is fragile and would silently change which code runs for a user-written search. The gain arrives through `componentPathTask`: each inner `plsPathSearch` batches its folds (also on parallel workers, where it runs single-threaded). | |

### Decisions and deviations from the hand-over

- **Scale=true** (section 5 left it open). Engine A: per resample the
  weighted sample SD `sqrt((sum(w z.^2) - n_w zbar.^2) / (n_w - 1))` with
  `n_w = sum(w)`: bootstrap counts act as frequency weights, so the SD is
  exactly `std` of the replicated rows, as `PLS(Scale=true)` computes it
  (`preparePLSBlocks`: `std(X, 0, 1)`, constant columns and SDs `<= eps`
  set to 1). The operator
  becomes `D_r^-1 G_r D_r^-1` with `D_r = diag(sd_r)`. Entries whose one-pass
  variance lost more than six digits (a column nearly constant within the
  resample) are recomputed with two passes over the rows, so the `<= eps`
  test sees the same value as `std`. Scaling does not commute with the
  QR compression, so `Scale=true` (and any column mask) skips compression.
  The response SD is only needed for the stopping rules (PLS1 coefficients
  in original units do not depend on it). Engine B: the fold's training SD
  (computed directly with `std` on the fold's training rows) scales the
  training Gram matrix and X'y, `D^-1 Gt D^-1` (Engström and Jensen 2025);
  PRESS uses the unscaled coefficients `D^-1 b`.
- **Stability.** `lanczosPLS1` reproduces fitIKPLS's two stopping rules from
  Lanczos quantities: `||X'y_deflated||` before component a is
  `beta_(a-1) |g_(a-1)| / d_(a-1)` and the score norm `t_a't_a` is the
  Cholesky pivot `d_a^2`. `Stable` is the count fitIKPLS would accept;
  `Doubtful` marks any problem with one of the two ratios within 1e4 of its
  limit or a Lanczos breakdown before A. Callers use the batched result only
  when `~Doubtful` and `Stable` covers the components they need, and refit
  everything else with the existing code. So `MaxStableComponents`,
  `UnstableComponents`, `MonteCarloRank`, `RankDeficient` and the padding of
  unstable paths come from the existing code by construction; the price is
  that near-deficient resamples are not accelerated.
- **Latent quantities.** fitIKPLS's weights are `w_a = (-1)^(a-1) v_a` and its
  loadings reduce to `(-1)^(a-1) (v_a + (e_a/d_a) v_(a+1))` (three-term
  recurrence with `T = L L'`); VIP uses `t_a't_a = d_a^2` and
  `q_a = ||X'y_(a-1)|| / d_a^2`. Verified in NumPy against a deflation NIPALS
  to 2e-14 before writing the MATLAB. Scores are not reconstructed.
- **Algorithm 2, SIMPLS, DSPLS, DType single** take the existing path (the
  hand-over saw 5e-7 differences for IKPLS algorithm 2 on narrow intervals,
  above the 1e-8 acceptance tolerance).
- **MSC** always takes the existing path, as decided; no approximate mode.
- **Parallelism.** A call site that takes the batched path plans itself
  serially (`Execution.Reason = "batched-pls1"`), whatever `NJobs` says.
  Path searches decide before planning: each candidate's prefix is built
  once ("probe") under fold 1's seeded stream; fold 1 reuses the probe and
  the stream state after it, so factory calls and random draws are
  unchanged. If some candidates are not stateless the usual plan stands and
  the batched path is used only when that plan is serial.
- **Work counters.** `plsPathSearch` counts a row-wise stateless recipe once
  in `Work.PreprocessingFitCalls` (it is fitted once); `PLSFitCalls` still
  counts one per fold. `PLSPathSearchTest` was updated accordingly;
  `ParallelPathSearchTest` and `ParallelSearchTest` switch the engine off
  because they compare serial and parfor scheduling of the exact fits.
- **Batching threshold.** The prototype switched engine B between one
  batched Lanczos run over all folds (|J|·M ≤ 300) and a per-fold loop.
  `FoldGram` now has both paths (the loop solves one fold at a time with the
  same `lanczosPLS1` call; agreement tested at 1e-10 relative on PRESS and
  coefficients). `fastPLS1Tuning("FoldLoopThreshold")` selects the loop when
  |J|·M exceeds it; the default is Inf (always batched) because the
  cross-over has not been measured in MATLAB. The probe and
  `benchmarkFastPLS1(Sweeps=true)` time both.
- **Not done:** MSC folded into the operator (decided: always the existing
  path); `nestedValidate` (opaque search callback); a block-wise Gram
  matrix for disjoint windows (only the diagonal blocks of X'X are needed
  by an interval search that never joins windows, which would cut the p²
  set-up to Σk²; not implemented because multi-interval and overlapping
  searches need the off-diagonal blocks); downdating the Gram matrix of the
  *filtered* rows for filter grids (see "Linear-filter Gram transform").

### First MATLAB timings (evidence)

MATLAB Online, MATLAB 26.2.0.3468271 (R2026b) Update 2, 8 threads,
`benchmarkFastPLS1(Quick=true)` (40 resamples, 50 bootstrap replicates, 40
permutations, 10 components; warmed `timeit`), engines as first committed (before the
gate, the accuracy guard and the items of this section's later
subsections). Studies: tablets 655×650, beer 40×926, corn 80×700, glucose
786×2729. Cells: engines on / off (ms), speed-up, largest relative
difference of the main result.

| Case | tablets | beer | corn | glucose |
| --- | --- | --- | --- | --- |
| `mcuve` | 47 / 277 ms, x5.93, 2.5e-13 | 8 / 101 ms, x13.16, 2.5e-14 | 8 / 38 ms, x5.00, 1.1e-13 | 134 / 407 ms, x3.03, 7.0e-14 |
| `mccv` | 34 / 210 ms, x6.23, 1.0e-14 | 8 / 93 ms, x11.00, 1.4e-13 | 7 / 24 ms, x3.66, 4.7e-13 | 72 / 281 ms, x3.90, 1.7e-13 |
| `bootstrap` | 90 / 419 ms, x4.64, 6.3e-13 | 60 / 273 ms, x4.52, 1.9e-13 | 50 / 137 ms, x2.75, 4.8e-13 | 174 / 725 ms, x4.17, 1.3e-13 |
| `bootstrapLatent` | 141 / 474 ms, x3.36, 1.1e-14 | 154 / 336 ms, x2.18, 2.3e-14 | 89 / 162 ms, x1.83, 4.0e-14 | 338 / 886 ms, x2.62, 1.2e-12 |
| `pathLOO` | 820 / 5130 ms, x6.26, 1.4e-15 | 15 / 155 ms, x10.61, 8.3e-14 | 20 / 95 ms, x4.80, 2.8e-14 | 1300 / 11212 ms, x8.63, 2.3e-14 |
| `pathRepeated` | 159 / 898 ms, x5.65, 7.4e-16 | 33 / 273 ms, x8.30, 1.9e-14 | 24 / 105 ms, x4.46, 1.8e-14 | 242 / 1449 ms, x5.98, 7.4e-15 |
| `intervals` | 171 / 174 ms, x1.02, 6.3e-10 | 160 / 88 ms, x0.55, 1.4e-09 | 97 / 94 ms, x0.97, 2.0e-09 | 185 / 344 ms, x1.85, 5.6e-13 |
| `cars` | 192 / 380 ms, x1.98, 5.8e-10 | 111 / 65 ms, x0.59, 1.0e-12 | 67 / 71 ms, x1.05, 2.0e-10 | 437 / 495 ms, x1.13, 0 |
| `permutation` | 267 / 2756 ms, x10.30, 3.5e-15 | 292 / 616 ms, x2.11, 7.5e-14 | 193 / 643 ms, x3.34, 8.8e-13 | 184 / 4318 ms, x23.53, 1.2e-13 |

Reading:

- Engine A wins everywhere (x1.8 to x13.2, differences at most 1.2e-12).
- Engine B wins clearly for the permutation test (x2.1 to x23.5, at most
  8.8e-13): one set of matrices serves every shuffle and every fold.
- Engine B does **not** pay for one interval search (x0.55, x0.97, x1.02) or
  reliably for CARS (x0.59, x1.05, x1.98) on these sizes.
- The two glucose rows did not run engine B at all: ten 2729×2729 matrices
  (and their held-out partners) exceed the 512 MiB budget, so `intervals`
  ran engine A per window (x1.85, 5.6e-13) and `cars` ran the exact loop
  (difference exactly 0; x1.13 is timing noise).
- Where engine B did run on windows and subsets, the differences are
  1e-12 to 2e-9: the Gram route squares the condition number (below).
- The NumPy prototype's 2-3x for interval searches (section 3.2) was not
  reproduced. It was measured on 170 overlapping windows and on 190 to 1140
  interval combinations with an extrapolated baseline; the benchmark's 41
  disjoint windows share the matrices far less. Its table already showed
  the 1e-9 deviations.

### Engine B gate

Decision: engine B stays on, ungated, for `permutationTest`. For
`intervalPLSSearch`, `multiIntervalPLSSearch` and `CARSSelector` it is
taken only when `foldGramWorthwhile` predicts a clear win; otherwise the
exact per-fold fits run (or engine A per window, below).

Model, in flops and flop equivalents, for candidates c with k_c variables
and A_c = min(A, k_c, n_t − 1) components, F folds of n_t training rows and
p columns in the matrices:

    rows route = Σ_c F·(H + 8·A_c·n_t·k_c)
    Gram route = (rows accumulated + 8·matrices)·p² + Σ_c F·A_c·k_c²
    engine B  ⇔  rows route > FoldGramAdvantage · Gram route

"Rows accumulated" is n plus the held-out rows for downdated folds (interval
cutting only), 3n for CARS (global matrix, downdates, held-out matrices),
and S times the training rows of all folds for S cached preprocessing
settings; "matrices" counts the p×p arrays kept (F, 2F for CARS, S·F). The
factor 8 on the rows stands for the IKPLS products and the copies of the
fold's rows, the factor 8 on the matrices for the passes over F·p² doubles
during downdating, and H = `FoldFitOverhead` = 2e5 for the fixed cost of one
fold fit (validation, object construction).

How well it fits the six in-budget measurements (modelled against measured
ratio exact/engine B): intervals tablets 0.66 / 1.02, beer 0.78 / 0.55,
corn 1.00 / 0.97; CARS tablets 1.31 / 1.98, beer 0.41 / 0.59, corn 0.76 /
1.05 (CARS modelled with its nominal subset sizes). The model ranks the
cases roughly and is within a factor of about 1.6; it was tuned by hand on
these six points, not fitted on a designed experiment, so all three
constants are **provisional**. With `FoldGramAdvantage = 2` none of the
measured cases takes engine B (with the two glucose cases, whose matrices
exceed the memory budget anyway, the modelled ratios of the eight timed
cases are 0.1 to 1.3). Known cost of that choice: the tablets CARS
run (x1.98 measured) now stays on the exact path. Lowering the advantage to
about 1.3 would take it back without taking any measured loser, but one
point does not justify that. `FASTPLS1-PROBE intervals` and `cars` lines
print n, p, width, A, folds, the three timings and the modelled ratio for
beer, corn and tablets in every CI log.

Engine A per window. When no Gram matrices are built and the search only
cuts columns, the folds of each window are batched with engine A if
`2·A·n_t·k ≥ FoldFitOverhead` (mean over the windows), else the per-fold
fits run. This keeps the one measured win (glucose: k = 68, n_t ≈ 707,
x1.85) and leaves narrow windows on the exact path; whether engine A also
pays for narrow windows has not been timed (the probe's `rows=` column
times it).

`multiIntervalPLSSearch` builds the matrices once for all stages but the
gate only sees the first stage's candidates (later stages depend on the
search): a conservative estimate of the rows route.

`fastPLS1Tuning("FoldGramAdvantage", 0)` forces engine B (tests and the
benchmark cases `intervals` and `cars` use it); `Inf` forbids it.

### Accuracy of the Gram route

Measured 6e-10 to 2e-9 on forced interval searches and CARS. Cause: with
Gram matrices the Lanczos recurrence works on X'X, and the relative error of
the a-component coefficients is about eps·cond(T_a), T_a the Lanczos
tridiagonal matrix. The Cholesky pivots of T_a are the PLS score norms
t_a't_a, so `lanczosPLS1` now returns `Loss = max(t't) / min(t't)` per
problem as the estimate of cond(T_a), and `FoldGram.solve/press` take a
tolerance: a fold with `eps·Loss > tolerance` is reported doubtful and the
caller refits it exactly. The existing 1e4 margin on the stopping rules
could not serve: it is relative to fitIKPLS's limits (score norms near
eps), far below the level where the Gram route starts to lose digits.

NumPy study (912 cases: eight smooth bands plus noise of 1e-5 to 1e-2,
windows of 8 to 40 variables at the shapes of the bundled studies, downdated
fold matrices, 2 to 10 components; held-out predictions of the Gram route
against a deflation NIPALS on the rows): actual error / estimate was 0.2 in
the median, 0.64 at the 90th percentile and at most 25. With the guard at an
estimate of 1e-12 the worst accepted error was 8.6e-13 (at 1e-13: 1.6e-13).

Decision: `GramTolerance = 1e-12` for the interval searches and CARS. This
does not guarantee the 1e-13 of `.claude/rules/numerics.md` (the estimate
is not a bound, and engine A itself was measured at 1.2e-12). The
permutation route is not capped (measured at most 8.8e-13). No test
tolerance was changed: the integration tests keep 1e-8 on RMSECV and
identical selections, and run forced engine B both with the guard and with
`GramTolerance = Inf`.

Consequence for speed, not yet measured: a fold is refitted for all its
components when its deepest model is over the tolerance, and deep models on
narrow windows of smooth spectra usually are (the collinear test window has
eps·cond of 4.7e-9 or more at eight components; the measured 6e-10 to 2e-9
came from ten components). Forced engine B on such searches therefore runs
mostly exact fits on top of its set-up: the ungated speed-ups in the table
above (CARS on the tablets, x1.98) were obtained without the guard and will
be lower with it. Engine B with the guard is a route for shallow or
well-conditioned problems and for many candidates; that is one more reason
for the gate's default.

**PRESS as a quadratic form (CARS).** The study above compared held-out
predictions, which is what the interval searches use (cached test rows).
`CARSSelector` takes PRESS from `yy - 2 b'sh + b'Gh b`, and that expression
cancels on its own, even with an exact b: forced engine B on the corn study
differed from the exact RMSECV path by 8.1e-11 with the guard at 1e-12
(MATLAB Online, December 2026). The evaluation error is about
`eps * (yy + 2|b|'|sh| + |b|'|Gh||b|)`, large against PRESS when the fit is
good or b has large coefficients of alternating sign. `FoldGram.press` with
a finite tolerance therefore also reports a fold doubtful when
`eps * (sum_j |b_j| sqrt(Gh_jj) + sqrt(yy))^2 > tolerance * PRESS` for any
requested component (Cauchy-Schwarz bound on the three terms, O(k) per fold
and component). NumPy study (2235 cases: eight smooth bands, noise 1e-5 to
1e-2, 8 to 100 variables, 2 to 10 components, b from NIPALS on the rows,
truth in extended precision): the quadratic form was wrong by up to 1.6e-8,
its error was 0.05 times the bound in the median and at most 0.57 times; at
1e-12 the bound accepted 84 % of the cases with a worst accepted error of
1.6e-13. The permutation test calls `press` without a tolerance and is
unchanged: its statistic is R2 or Q2 of permuted responses, where PRESS is
of the size of yy.

### Linear-filter Gram transform

For a stateless, linear, row-wise filter x ↦ x·D the fold Gram matrices of
the filtered spectra are D'G D (training-centred G commutes with the filter
because the mean row is filtered by the same D). `linearFilterMatrix` builds
D by filtering the identity matrix with the step itself (so every padding
mode is included) and stores it sparse;
`FoldGram.applyLinearFilter` forms `Dt*(Dt*G).'` per fold, takes the cheap
O(n·p) terms (means, SDs, X'y) from the filtered training rows, and checks
the result a posteriori against those rows: the diagonal against the
columns' sums of squares (flat columns referenced to the largest) and the
action on two Krylov directions, all to 1e-13 relative. Above that the
transform is rejected and the fold's matrices are accumulated directly.

Findings from the NumPy ports:

- X·D reproduces the filters to 1.2e-13 or better for every padding mode
  and derivative order tested.
- Smoothers and the identity pass the guard (errors up to 2e-15).
  **Derivative filters usually fail it**: a derivative removes most of the
  variance in G (baseline offsets, broad bands), so D'G D is a difference of
  large numbers (1e-7 on spectra with a 1e4 baseline). They fall back to
  direct accumulation, so the transform helps smoothing grids only.
- Cost model in `intervalFoldGrams` (comment there): direct accumulation
  costs n_t·p² per fold, the transform 2·p·nnz(D) sparse flops per fold
  weighted by `FilterGramPenalty` (32: sparse products run far below dense
  BLAS speed); the transform is taken only when cheaper, and with a dense
  product when `penalty·nnz(D) > p²`. The penalty is a guess, not a
  measurement; `FASTPLS1-PROBE dgd` lines print the value the timings
  imply (n = 2,000 and 20,000, p = 200, six settings).
- For derivative grids the better route is to downdate the Gram matrix of
  the *filtered rows* per setting (one n·p² product per setting instead of
  one per setting and fold). It is exact for the same reason interval
  cutting is, needs no guard, and the probe times it as `downdate=`. It is
  not wired: it changes `precomputeIntervalFolds`' per-fold contract and
  the whole route currently sits behind a gate that says no at the bundled
  sizes.

### selectionStability

`plsSelectionWorkflow` is the selector analogue of `plsCVWorkflow`: an
ordinary `@(X, y)` selector whose closure `selectionStability` recognises.
The subsampling code is untouched (same stream calls, same rows); only the
evaluation of the drawn subsamples changes. Scores: VIP from the engine;
selectivity ratio from the target projection, explained = (Z'·t_c)²/(t't)
per variable against the centred sum of squares; coefficient scores as
|b|·SD(x)/SD(y). The cut-off is the same `scoreSupportMask` in both paths
(ties within 1e-10 of the largest score keep column order). NumPy: batched
scores against the definitions on a deflation NIPALS, 1e-10 or better;
usable/unusable flags and the VIP of a column constant within a subsample
agreed over 30 seeds.

### Risks that need MATLAB

- Round-off on near ties: the selected window, CARS round or component count
  could flip where two candidates differ by less than about 1e-10; the
  integration tests check identical selections on the bundled studies only.
- `functions()` on an anonymous handle is documented for debugging; if a
  future release changes its fields, `permutationTest` silently takes the
  exact path (correct, slower).
- Identical columns: MC-UVE ranks exact ties by column order; the batched
  BLAS products should give bitwise-equal values for identical columns, but
  this is not guaranteed by BLAS.
- Every tuning constant is provisional (`FoldLoopThreshold` Inf,
  `FilterGramPenalty` 32, `FoldGramAdvantage` 2, `FoldFitOverhead` 2e5, the
  two factors 8 of the gate, `GramTolerance` 1e-12): set them from the
  `FASTPLS1-PROBE` lines and `benchmarkFastPLS1(Sweeps=true)`.
- None of the code added after the first timings has run in MATLAB.
  Assumptions that only MATLAB can confirm: `functions()` exposes
  `workspace{1}.spec` for the `plsSelectionWorkflow` closure as it does for
  `plsCVWorkflow`; a sparse-times-full product returns a full matrix (the
  transform also calls `full` explicitly); `mustBeA` failures carry the
  identifier `MATLAB:validators:mustBeA`; the probe finishes in about a
  minute on a CI runner (n = 20,000 by 200 is its largest case).
- The accuracy estimate eps·cond(T) was exceeded by up to a factor 25 in
  the NumPy study; an adversarial window could pass the guard with an
  error near 1e-11.
- `describeScreeningStep` lists `SavGol` and `ModifiedSincFilter` as
  row-wise stateless whatever their `Dimension`; `linearFilterMatrix`
  returns [] unless `Dimension == 2`, but the hoisting itself (older code)
  does not look at it. Not changed here.
