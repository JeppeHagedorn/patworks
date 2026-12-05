# Native multilinear PLS

`patworks.multiway.NPLS` fits genuine N-way partial least squares using only
base MATLAB. Each component has a separate unit weight vector for every
non-sample tensor mode. Ordinary PLS on an unfolded matrix is a different
model; this implementation retains the multilinear restrictions.

```matlab
% X: emission-by-excitation-by-samples; Y: samples-by-responses.
template = patworks.multiway.NPLS(NumComponents=2,SampleMode=3);
fitted = template.fit(XCalibration,YCalibration);
prediction = fitted.predict(XTest);
scores = fitted.transform(XTest);
details = fitted.diagnostics(XTest,YTest);
```

`demoMultiwayModels` provides a generated-data walkthrough of native NPLS,
PARAFAC, Tucker and uncertainty-weighted MLPCA. Its second figure separates
held-out response prediction from uncertainty-weighted reconstruction loss.

Retain the returned fitted value. Fitting a previously fitted value starts a
new calibration and replaces its means, factors, core and convergence state.
`Center=true` learns arithmetic X means across calibration samples and one
mean per Y response. Prediction uses these fixed means and restores the Y
offset. A query's prediction does not depend on other samples in its cohort.
`Center=false` fits through the origin without automatic scaling or offsets.

## Tensor and matrix interfaces

`SampleMode` identifies samples in a tensor with at least three modes; all
other mode sizes must match calibration. New batches can contain any number
of complete samples, including one. `Y` can contain multiple response columns.
NaN, Inf, sparse arrays, missing cells and partial batches are unsupported.

PATworks pipelines and generic cross-validation use samples-by-features
matrices. Supply `FeatureShape` to interpret their columns as tensor
coordinates. In this explicit interface, columns follow MATLAB's
column-major order over non-sample modes in their original order.

```matlab
% X has J-by-K-by-N coordinates; use one row per complete tensor sample.
rows = reshape(permute(X,[3 1 2]),size(X,3),[]);
estimator = patworks.multiway.NPLS(NumComponents=2,FeatureShape=[J K]);
result = patworks.modelSelection.crossValidate(estimator,rows,Y, ...
    FoldIDs=foldIDs,Scoring="rmse",NJobs=1,ReturnModels=true);
```

Reshaping here preserves the model: covariance tensors are reshaped to
`FeatureShape` and factored independently along their modes. Each CV fit
learns means and supervised factors on that fold's calibration rows. Select
component count within training data; reserve independent samples for final
evaluation. A preprocessing pipeline may precede the final NPLS estimator
provided its output keeps the declared feature shape and ordering.

## Numerical method and outputs

The implementation is written from the published method descriptions
(Bro 1996; de Jong 1998; Bro, Smilde and de Jong 2001). X is unfolded to a
samples-by-features matrix (column-major over the non-sample modes) and
centred together with Y when `Center=true`.

**Weights.** For a response score `u`, the covariance vector `z = X'*u` is
reshaped to the feature-mode shape. N-PLS restricts the feature weight to
`w = wD ⊗ ... ⊗ w1` with one unit vector per feature mode and maximises the
covariance `w'*z`, which is the best rank-one approximation of that tensor
(Bro 1996). For three-way X it is the leading singular-vector pair of the
covariance matrix. For four-way and higher X it is computed by alternating
least squares from two starts, the leading singular vectors of each mode
unfolding (HOSVD) and one random start drawn from a private stream seeded
by `Seed`; the start reaching the larger covariance is kept. This rank-one
problem can have local optima; global optimality is not claimed. Each mode
weight has its largest entry positive, except the last mode, whose sign
makes the covariance positive.

**Responses.** With one response `u` is the residual response. With several
responses, `u` starts at the residual response column with the largest sum
of squares and is updated as `u = Yres*q`, `q = Yres'*t/norm(Yres'*t)`, until
the score `t` changes by at most `Tolerance` relative to its norm or
`MaxIterations` updates have been made (Bro 1996).

**Scores and deflation.** X is not deflated: every score is `t = X*w` on the
original centred X, so `FeatureWeights` maps a new centred sample directly to
its scores and `FeatureWeights*ScoreCoefficients` is the regression vector
(de Jong 1998 gives the corresponding closed-form coefficients). After each
component, Y is regressed jointly on all extracted scores by least squares
and the next component targets that joint residual. With one feature mode
of length one the restriction is void and the model reproduces ordinary PLS1
regression; `tests/NativeNPLSTest.m` checks this against
`patworks.regression.PLS`. For genuinely multiway X the method differs from
both unfolded PLS and from variants that deflate X with each rank-one term,
so results need not match other N-PLS software.

The stored `Factors` cell follows original tensor mode order: the sample
mode contains `XScores` and other cells contain their individual mode weights.
`Weights` contains just the non-sample factors. `FeatureWeights` contains the
corresponding column-wise Kronecker products. `ScoreCoefficients` maps scores
to centered Y, and `YLoadings` records the normalised response directions
`q` of each component.

**X model.** The rank-one terms `t ⊗ w1 ⊗ ... ⊗ wD` describe X poorly
because the scores and weights of different components are not orthogonal.
After extraction, `Core` is therefore the least-squares Tucker core for the
fixed scores and mode weights, obtained by mode-wise pseudoinverse projection
(Bro, Smilde and de Jong 2001), rather than a superdiagonal core.
`reconstruct()` rebuilds calibration X. `reconstruct(XNew)` and
`inverseTransform(scores)` use the fixed core and restore fitted X means.
`XResidualSumSquares(a)` is the residual sum of squares of centred
calibration X under the same least-squares model with the first `a`
components. `diagnostics` returns predictions, scores, reconstruction,
per-sample X residual sums of squares and optional Y residuals.

`NumComponentsFitted` reports actual extraction. Constant centered responses
give an explicit intercept-only model (`"no-response-variation"`). Extraction
stops before `NumComponents` when the joint response residual norm falls
below `sqrt(eps)` times the centred response norm
(`"response-residual-tolerance"`), when the covariance vanishes
(`"no-predictive-covariance"`), or when a new score lies in the span of
earlier scores (`"dependent-scores"`); a complete fit reports
`"component-limit"`. `YResidualSumSquares` records the residual after each
component. `ComponentIterations` and `NumIterations` count supervised score
updates; `ComponentConverged` and `RankOneConverged` separately report their
stopping conditions. `Converged=false` and
`TerminationReason="iteration-limit"` identify an unfinished iterative fit.
Neither convergence nor a good calibration fit establishes predictive
validity or chemically unique factors.

## Execution, memory and validation

Extraction is serial because supervised components and iterative updates
depend on one another. Independent training folds can use the existing
PATworks `NJobs` scheduler; the estimator itself neither starts a pool nor
modifies the path. It works inside an existing `parfor` on serial base MATLAB
code, without requiring Parallel Computing Toolbox for direct serial use.
The local `Seed` controls higher-order restarts without consuming the caller's
random stream. Three-way extraction uses deterministic SVDs.

The implementation avoids feature-by-feature covariance matrices. With N
samples, P tensor entries per sample, A components and Q responses, retained
scores/feature weights scale as `O((N+P)*A)`, alongside the data and an
`A^D` core for D tensor modes. Supervised iterations use matrix-vector
contractions and mode SVDs; higher-order rank-one ALS adds mode contractions.
The default `MaxBytes=512*1024^2` checks a conservative dense workspace
estimate before model allocation, covering data/reconstruction copies,
scores, coefficients, mode work and core growth. Increase it explicitly only
when that workspace is acceptable. It is an estimate, rather than an
operating-system memory reservation or allocator guarantee.

`tests/NativeNPLSTest.m` contains independent single-component covariance-SVD
and generated tensor-truth prediction checks, multiple response/sample-mode
cases, higher-order factors, calibration-only CV, persistence, fresh fitting,
caller-state preservation, rank exhaustion, iteration-limit and memory guards,
the ordinary PLS1 identity for a singleton feature mode and the
least-squares normal equations of the Tucker core.
Runtime results and timing belong to the central release validation run;
this documentation makes no unmeasured speedup claim. Benchmark cold/warm
fit, repeated fixed prediction and independent folds on the same tensors,
component counts and tolerances before claiming a performance comparison.

## Literature

The method originates with **Rasmus Bro**, “Multiway calibration. Multilinear
PLS”, *Journal of Chemometrics* **10** (1996), 47–61.
[Original paper](https://doi.org/10.1002/%28SICI%291099-128X%28199601%2910%3A1%3C47%3A%3AAID-CEM400%3E3.0.CO%3B2-C).

Regression coefficients for multilinear PLS are derived by **Sijmen de Jong**,
“Regression coefficients in multilinear PLS”, *Journal of Chemometrics*
**12** (1998), 77–81.

The interaction-core reconstruction of X follows **Rasmus Bro, Age K. Smilde
and Sijmen de Jong**, “On the difference between low-rank and subspace
approximation: improved model for multi-linear PLS regression”,
*Chemometrics and Intelligent Laboratory Systems* **58** (2001), 3–13.
[Original paper](https://doi.org/10.1016/S0169-7439%2801%2900134-4).

The kernels `patworks.multiway.internal.fitMultilinearPLS` and
`patworks.multiway.internal.fitMultilinearCore` are a native implementation
written from these papers. They use base MATLAB only and call no external
engine.
