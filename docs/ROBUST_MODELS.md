# Robust PCA and PLS

## Response-residual weighting for PLS1

`patworks.regression.HuberPLS` is a native single-response estimator for calibration sets in which occasional reference responses have large errors. It fits a weighted PLS1 model and updates each scan's weight from its response residual. `TrainingWeights`, `ResidualScale`, `Iterations`, `WeightChange` and `Converged` describe the final calibration. A user can inspect the measurements behind small weights.

```matlab
model = patworks.regression.HuberPLS(NumComponents=3,Scale=true);
cv = patworks.modelSelection.crossValidate(model,X,y,Splits=splits, ...
    Scoring="rmse",Aggregation="pooled",Groups=specimens);
fitted = model.fit(X,y);
ynew = fitted.predict(Xnew);
```

Each weighted fit uses weighted centering and, if requested, weighted sample deviations of X. All component weights and loadings are learned anew from the weighted calibration cross-products. After fitting, the next scan weight is one when the absolute residual is below the cutoff and otherwise equals cutoff divided by absolute residual. The cutoff is `TuningConstant` times the residual MAD divided by 0.67448975. Degenerate MAD uses the median absolute residual about zero and a response-unit numerical floor. `TuningConstant=Inf` requests ordinary PLS1 and provides a direct comparison. The default tuning constant is 1.345. A bounded iteration count leaves the last fitted model available and reports `StopReason="iteration-limit"`. Its stored training weights reproduce the published fit.

Weights use response residuals. A high-leverage spectrum may have a small residual and retain its full weight. PRM and RSIMPLS handle leverage using different estimators. Keep model complexity, preprocessing and tuning inside calibration folds. Huber's influence function is the basis of the scan weighting. [Huber (1964)](https://doi.org/10.1214/aoms/1177703732)

## ROBPCA and RSIMPLS

`patworks.decomposition.RobustPCA` implements **ROBPCA** and
`patworks.regression.RobustPLS` implements **RSIMPLS**. Both are native
PATworks implementations written from the published papers (see the
references below) and are covered by the MIT licence. They use base MATLAB
only: no PLS_Toolbox, DataSet, external robust-statistics library or
Statistics and Machine Learning Toolbox. The algorithms are credited to their
authors; PATworks does not claim ROBPCA, RSIMPLS or FAST-MCD as new methods.

The numerical kernels live in `patworks.internal.robust`: `uniMCD` (exact
univariate MCD), `fastMCD` (reweighted FAST-MCD), `robpca`, `rsimpls`,
`mahalanobis` (rank-aware distances) and chi-square/normal helpers built on
`gammainc`, `gammaincinv` and `erfcinv`.

## Algorithms and scope

**FAST-MCD** (Rousseeuw and Van Driessen, 1999) draws `NumTrials` random
`(p+1)`-subsets (enlarged with random points while singular), applies two
concentration steps to each, iterates the ten best until the determinant stops
decreasing, and keeps the smallest-determinant `h`-subset. For more than 1500
rows the first stage runs on a random 1500-row subsample with a proportional
subset size and only the final concentration steps use all rows (a simplified
form of the paper's nested scheme). The raw covariance gets the Croux and
Haesbroeck (1999) consistency factor; points within the 97.5% chi-square
distance are then averaged into the reweighted estimate, again
consistency-corrected. If `h` points lie on a hyperplane the exact fit is
reported instead of a singular inverse. One variable uses the exact
univariate MCD.

**ROBPCA** (Hubert, Rousseeuw and Vanden Branden, 2005) first reduces the
centred data exactly to its numerical row space (rank `r`). When `UseMCD=true`
and `r <= 20` and `r < n/5`, reweighted FAST-MCD on that space gives the robust
center and eigenvectors directly. Otherwise projection pursuit ranks rows by
their largest standardized distance from the univariate MCD along directions
through pairs of data points (all pairs when `n(n-1)/2 <= NumTrials`, else
`NumTrials` random pairs). The `h` least outlying rows define an initial
`k`-dimensional subspace; rows whose orthogonal distance passes the 97.5%
Wilson-Hilferty cutoff refine it; reweighted FAST-MCD of the `k`-dimensional
scores gives the final center, loadings and eigenvalues. `UseMCD=false` always
uses projection pursuit. Pair directions and FAST-MCD starts are drawn by row
index, so the fit is equivariant under translation and orthogonal rotation.

**RSIMPLS** (Hubert and Vanden Branden, 2003) runs ROBPCA on the joint matrix
`[X,Y]` with `RobustComponents` components (default
`min(rank, max(NumComponents+q, 10), floor(n/2))`, at least `NumComponents`)
and takes the predictor covariance and predictor-response cross-covariance
blocks of the robust rank-`k0` scatter. SIMPLS (de Jong, 1993) builds the
directions from those blocks. Y is then regressed on the scores with the
reweighted MCD regression of Rousseeuw et al. (2004): FAST-MCD of `[T,Y]`
gives the slopes, rows within the 97.5% chi-square residual distance are kept,
and least squares on the kept rows gives the final coefficients. This is a
joint high-breakdown covariance construction, not a classical PLS fit followed
by outlier deletion. It supports one or multiple continuous responses.

`Alpha=1` gives the classical limits: RobustPCA returns ordinary PCA (column
mean, SVD loadings, eigenvalues normalized by `n-1`) and RobustPLS returns
SIMPLS on the sample covariances followed by ordinary least squares.

Both constructors require a fixed positive `NumComponents` (default two).
There are no interactive component-selection prompts. Select the dimension
using native training-only model selection. Requested dimensions exceeding
the centred numerical rank fail with `patworks:robust:TooManyComponents`; for
`Alpha<1` so do ROBPCA dimensions above `floor(samples/2)`. Zero-rank data,
degenerate robust subsets and too few reweighting inliers also fail
explicitly (`ZeroRank`, `DegenerateSubset`, `TooFewInliers`).

If robust predictor-response covariance is exhausted after one or more
RSIMPLS directions, the valid shorter regression is retained.
`NumComponentsFitted` reports its actual dimension and `TerminationReason`
reports `"predictive-covariance-exhausted"` (otherwise
`"requested-components"`); `NumComponents` retains the requested count. A fit
with no predictive covariance still rejects (`NoPredictiveCovariance`).

Subset sizes: ROBPCA uses `h = max(floor(Alpha*n), floor((n+k+1)/2))` (raised
to `floor((n+r+1)/2)` on the direct-MCD route), and the RSIMPLS score
regression uses the FAST-MCD rule with `d = NumComponentsFitted + q`:

```
h = floor(2*floor((n+d+1)/2) - n + ...
          2*(n-floor((n+d+1)/2))*Alpha)
```

`RobustSubsetSize` reports the actual `h` (for RobustPLS, that of the score
regression; `Metadata.JointSubsetSize` holds the ROBPCA one). Alpha is not
exactly `h/n`, and the actual resistance depends on dimension, sample count,
contamination and model assumptions. High-breakdown fitting does not
establish predictive validity.

Predictors and responses are **not autoscaled**. Robust PLS is sensitive to
the relative units of `[X,Y]`, as is the published method. Choose any
predictor preprocessing deliberately and fit it inside each fold.

## Native value-model use

```matlab
pcaTemplate = patworks.decomposition.RobustPCA( ...
    NumComponents=3, Alpha=.75, NumTrials=250, RandomState=0);
pcaModel = fit(pcaTemplate, Xcal);
scores = transform(pcaModel, Xtest);
Xhat = inverseTransform(pcaModel, scores);
pcaDetails = diagnostics(pcaModel, Xtest);

plsTemplate = patworks.regression.RobustPLS( ...
    NumComponents=3, Alpha=.75, NumTrials=250, RandomState=0);
plsModel = fit(plsTemplate, Xcal, Ycal);
Yhat = predict(plsModel, Xtest);
plsDetails = diagnostics(plsModel, Xtest, Ytest);
```

Templates remain unfitted values. Refit returns a fresh learned state; all
future transforms, predictions, reconstructions and diagnostic cutoffs use
the retained calibration state. Both classes extend `patworks.Transformer`,
support `fitTransform`, and replace predictor axis metadata with score names.
They can be placed in native pipelines. RobustPLS can be the final predictor;
RobustPCA can precede a native regressor.

```matlab
template = patworks.Pipeline({ ...
    patworks.preprocessing.StandardScaler(), ...
    patworks.regression.RobustPLS(NumComponents=3)});
cv = patworks.modelSelection.crossValidate(template, Xcal, Ycal, ...
    FoldIDs=foldIDs, NJobs=1, Scoring="rmse");
```

The example's standard scaler is a deliberate modeling choice and is itself
not robust. It is fitted only on each training fold. For outlier resistance
in variable scaling, choose suitable preprocessing rather than assuming that
a classical scaler inherits the estimator's robustness.

Single fits use ordered covariance estimation, concentration and deflation
stages. They report `Execution.Method="serial"`; their coordinate updates
are not independent work. Native cross-validation and search can parallelize
independent fits through their existing `NJobs` scheduler. `NJobs=1` or `[]`
forces serial outer work, `"auto"` uses the normal workload/pool policy, and
an explicit worker request needs Parallel Computing Toolbox. No PCT license
is needed for serial fitting. Each fit draws its pair directions and FAST-MCD
starts from a private `RandStream("mt19937ar", Seed=RandomState)`, so it never
changes the caller's RNG state and gives matching results on serial and
parallel workers for the same data, options and numerical environment.

## Fitted quantities and diagnostic interpretation

| Quantity | RobustPCA | RobustPLS |
|---|---|---|
| Fitted predictor location | `Mean` | `XMean` |
| Predictor loadings, features by components | `XLoadings` | `XLoadings` |
| Projection directions | `XLoadings` | `XRotations` |
| Calibration scores | `XScores` | `XScores` |
| Robust retained eigenvalues | `ExplainedVariance` | not reported as PCA variance |
| Regression coefficients | — | `Coef` is responses by predictors |
| Original-unit row intercept | — | `Intercept` |
| Actual retained robust subset size | `RobustSubsetSize` | `RobustSubsetSize` |
| Calibration classification | `InlierMask` | `InlierMask` |
| Final score-regression reweighting | — | `TrainingWeights` |
| Fitted score/response covariance | diagonal eigenvalues | `ScoreCovariance`, `ResidualCovariance` |
| Provenance and numerical settings | `Metadata` | `Metadata` |

For RobustPLS, `YMean` is the fitted response value at `XMean`, including the
final score-regression offset. It need not be the arithmetic response mean.
Prediction evaluates `(X-XMean)*Coef' + YMean`, avoiding cancellation from
adding a large original-unit intercept. `Intercept` represents the equivalent
uncentered form.

`diagnostics` returns score and orthogonal distances using calibration
parameters. PCA score distance is the Euclidean norm of robust standardized
scores. PLS score distance uses the score block of the reweighted MCD center
and covariance from the score regression (`ScoreCenter`, `ScoreCovariance`).
PLS response distance uses the covariance of the kept regression residuals,
normalized by `inliers-1`; it is a diagnostic scale, not an unbiased
regression error-variance estimate with a residual-df correction.

PCA inliers satisfy both score and orthogonal cutoffs. The RSIMPLS
regression inlier flag combines orthogonal distance and response residual
distance, allowing good leverage rows; `PredictorInlierMask` additionally
includes score distance. Calling PLS diagnostics without observed `Y` leaves
response residuals, response distances and the combined `InlierMask` empty.
Singular residual covariance gives infinite distance to an error outside its
fitted range; perfect-fit roundoff is tolerated in original response units.
Roundoff thresholds use each query row and calibration scales, so an
unrelated very large companion row cannot change another row's outlier flag.

`Cutoff=.975` controls the diagnostic (outlier-map) cutoffs and
`InlierMask`. The internal reweighting steps (FAST-MCD, the ROBPCA
orthogonal-distance refinement and the RSIMPLS score regression) always use
the published .975 convention. Orthogonal
cutoffs use a robust normal approximation to distance raised to the 2/3 power.
Very small negative transformed cutoffs are truncated at zero; floating-point
reconstruction roundoff is tolerated when comparing orthogonal distances.

RobustPCA's loadings are orthonormal. RSIMPLS projection directions and
reconstruction loadings have different roles; its reconstruction is
`scores*XLoadings' + XMean`. A leading subset of scores can be reconstructed,
but changing the number of fitted predictive components requires a fresh fit.
These robust models do not currently provide coefficient bootstrap wrappers,
classification, missing-data imputation, or the legacy interactive plots.

## Implementation notes and validation

The implementation follows the published algorithm stages. PATworks-specific
choices: a thin SVD for the affine-span reduction, with column signs fixed by
the left singular vectors; running-sum window search with a direct recheck of
near-tied windows in the univariate MCD; a scale-invariant (correlation-based)
singularity test inside FAST-MCD; Cholesky and QR solves instead of explicit
inverses; the RSIMPLS residual covariance computed from the kept residuals;
the large-sample simplification of FAST-MCD described above; and explicit
rank, inlier and subset guards. Results are not bitwise comparable with other
ROBPCA or RSIMPLS implementations.

`RobustCoreTest` checks the kernels: the univariate MCD against a brute-force
window search, the classical limit of FAST-MCD, its affine equivariance,
resistance to planted outliers, determinism for a fixed seed with the caller
RNG unchanged, exact-fit detection, rank-aware distances and ROBPCA subspace
recovery on both routes. `NativeRobustModelsTest` covers independent SVD and
least-squares limiting cases, contamination resistance,
high-dimensional/calibration geometry, rotation/translation equivariance,
exact-fit residual diagnostics, RNG/figure preservation, metadata, fresh value
fitting, Pipeline/CV fold isolation and invalid inputs. Runtime results and
performance measurements must be reported from a MATLAB run; this document
does not assert a speedup.

## References

- Hubert, M., Rousseeuw, P. J., and Vanden Branden, K. (2005).
  [ROBPCA: A New Approach to Robust Principal Component Analysis](https://doi.org/10.1198/004017004000000563).
  *Technometrics*, 47(1), 64–79.
- Hubert, M., and Vanden Branden, K. (2003).
  [Robust Methods for Partial Least Squares Regression](https://doi.org/10.1002/cem.822).
  *Journal of Chemometrics*, 17, 537–549.
- Rousseeuw, P. J., and Van Driessen, K. (1999).
  [A Fast Algorithm for the Minimum Covariance Determinant Estimator](https://doi.org/10.1080/00401706.1999.10485670).
  *Technometrics*, 41(3), 212–223.
- Croux, C., and Haesbroeck, G. (1999). Influence function and efficiency of
  the minimum covariance determinant scatter matrix estimator. *Journal of
  Multivariate Analysis*, 71, 161–190.
- de Jong, S. (1993). SIMPLS: an alternative approach to partial least squares
  regression. *Chemometrics and Intelligent Laboratory Systems*, 18, 251–263.
- Rousseeuw, P. J., Van Aelst, S., Van Driessen, K., and Agulló, J. (2004).
  Robust multivariate regression. *Technometrics*, 46(3), 293–305.
- Hubert, M., and Debruyne, M. (2010). Minimum covariance determinant.
  *WIREs Computational Statistics*, 2, 36–43.
