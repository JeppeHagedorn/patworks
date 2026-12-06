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

All seven steps of section 6 are wired; nothing has been run in MATLAB yet
(the cloud session has none), so every statement below waits for the CI run
of `tests/FastPLS1EngineTest.m` and `tests/FastPLS1IntegrationTest.m`, and
every speed figure for `tools/benchmarkFastPLS1.m` on the owner's machine.

### What was built

| Piece | File | Notes |
|---|---|---|
| Batched Lanczos | `+patworks/+regression/+internal/lanczosPLS1.m` | Section 2.2 reference, twice reorthogonalised, Cholesky recurrence; adds fitIKPLS's stopping rules and a "doubtful" flag (below) and optionally returns the Krylov basis |
| Engine A | `+patworks/+regression/+internal/resamplePLS1.m` | weight matrix, chunks of 128 resamples, lossless QR compression when p > n and no per-resample column factor, column mask, `Scale`, per-resample Y, predictions of all rows and of query rows, weights/loadings/VIP |
| Engine B | `+patworks/+regression/+internal/FoldGram.m` | value class: `fromSplits` (downdating for complement splits, direct Grams otherwise), `fromFolds` (per-fold cached data), `setResponse`, `solve`, `press`; responses chunked to bound the basis at about 64 MB |
| Guards | `+patworks/+regression/+internal/fastPLS1Template.m`, `+patworks/+modelSelection/+internal/isStatelessPrefix.m` | one place for the section 6.3 checks |
| Escape hatch | `+patworks/+internal/fastPLS1.m` | `scope = fastPLS1("off")` (restored when cleared), session-wide without output, `PATWORKS_FAST_PLS1=off` |

### Call sites

| Step | Call site | Wired as | Not taken for |
|---|---|---|---|
| 2 | `MCUVESelector` | all draws first (same `sampleUnitRows` calls), engine A with the per-draw `varying` mask, errors re-raised in draw order | multi-column Y |
| 2 | `outliers.mccvOutlierMap` | splits drawn by the same `mcStreams` substreams, engine A with the per-split component count `fitIKPLS` would use; Pipelines with stateless prefixes too | other templates |
| 3 | `bootstrapPLS` (`runLatentBootstrap`, `bootstrapReplicateTask`) | engine A per chunk of 64 replicates; coefficients, VIP, X weights and X loadings, OOB and `QueryX` predictions; jackknife draws the same way; wild bootstrap with one response per replicate; alignment, pruning and interval code unchanged (`bootstrapReplicateTask` takes the precomputed values) | `Quantities` with `"scores"`, `Alignment="procrustes"` with `ProcrustesMode` `"scores"`/`"both"`, PCA |
| 4 | `componentPathTask` / `componentPathSearch` | engine A over all folds of a candidate (LOO, repeated K-fold, any splits); row-wise stateless prefixes applied once | prefixes that learn (MSC, scaling, ...), PLS-DA, multi-response |
| 5 | `CARSSelector` `subsetRMSECV` | one `FoldGram` (with held-out Grams) for all rounds; PRESS as the quadratic form | fold Grams above 512 MiB (then the existing loop) |
| 5 | `intervalPLSSearch`, `multiIntervalPLSSearch` | `intervalFoldGrams`: downdated Grams for interval cutting only, `fromFolds` Grams from `precomputeIntervalFolds`' cache when preprocessing is fitted per fold; predictions from the cached test rows; multi-interval builds them once for all stages | settings whose cache failed, total Grams above 512 MiB (interval-only cutting then uses engine A per interval) |
| 6 | `permutationTest` + new `modelSelection.plsCVWorkflow` | `plsCVWorkflow` returns `@(X, y) evaluatePLSCVWorkflow(spec, X, y)` (a `crossValidate`); `permutationTest` recognises it through `functions(workflow)`, draws all row orders with the same `generateRows`/`Permutations` code, scores all shuffled responses from PRESS (engine B; engine A with replicated columns when the Grams would exceed 512 MiB); a shuffle that leaves Y unchanged gets exactly the observed statistic | wrapped workflows, multi-response or label Y |
| 7 | `nestedValidate` | **not special-cased.** The search is an opaque `@(X, y, inner, context)` closure; recognising "plsPathSearch on a plain PLS" would mean parsing the closure's text and captured variables, which is fragile and would silently change which code runs for a user-written search. The gain arrives through `componentPathTask`: each inner `plsPathSearch` batches its folds (also on parallel workers, where it runs single-threaded). | |

### Decisions and deviations from the hand-over

- **Scale=true** (section 5 left it open). Engine A: per resample the
  weighted sample SD `sqrt((sum(w z.^2) - n_w zbar.^2) / (n_w - 1))` with
  `n_w = sum(w)`: bootstrap counts act as frequency weights, so the SD is
  exactly `std` of the replicated rows, as `PLS(Scale=true)` computes it
  (`preparePLSBlocks`: `std(X, 0, 1)`, SDs `<= eps` set to 1). The operator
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
  batched Lanczos run over all folds (|J|·M ≤ 300) and a per-fold loop. The
  MATLAB version always batches with `pagemtimes` over the folds; measure
  with `benchmarkFastPLS1` before adding the switch.
- **Not done:** the linear-filter Gram transform `D'GD` (measured not faster
  at n ≈ 650), `selectionStability` (selectors are opaque), MSC folded into
  the operator.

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
