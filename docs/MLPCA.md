# Independent-error maximum-likelihood PCA

`patworks.multiway.MLPCA` fits an **uncentered** low-rank matrix with one known
standard deviation for every observed entry. It minimizes

```text
sum(((X - TrainingScores*Loadings')./StandardDeviations).^2, 'all')
```

This is entrywise uncertainty weighting. Different variables in the same row
can have different uncertainties; a new row needs its own uncertainty values.
The model does not estimate a mean, center the observations, or estimate noise.

```matlab
model = patworks.multiway.MLPCA(NumComponents=2, NJobs=1);
model = model.fit(Xcal, StandardDeviations=Scal);
scores = model.transform(Xnew, StandardDeviations=Snew);
Xhat = model.inverseTransform(scores);
diagnostics = model.diagnostics(Xnew, StandardDeviations=Snew);
```

Run `demoMultiwayModels` for a native generated-data example. Its MLPCA panel
compares the weighted and ordinary orthogonal projection of new observations
onto the same fixed loading subspace. The weighted projection minimizes the
supplied entrywise uncertainty criterion; the ordinary projection minimizes
the unweighted residual norm. The other panel evaluates native NPLS response
prediction on separate complete tensors.

`Xcal` and `Scal` must have equal sizes and finite real dense numeric entries;
all standard deviations must be strictly positive. `NumComponents` must be
smaller than both training matrix dimensions and cannot exceed its numerical
rank. The same feature count is required at projection. Missing observations,
zero-error markers, correlated measurement errors, and maximum-likelihood mean
estimation are outside this implementation's contract.

## Algorithm

For independent Gaussian errors with known standard deviations, the
log-likelihood of a rank-`R` model is, up to a constant, minus half the
weighted criterion above. MLPCA (Wentzell et al. 1997) maximizes it by
alternating weighted least-squares projections in the row and column spaces:

1. Start from the `R` leading right singular vectors `V` of the uncentered
   data. With equal uncertainties this is already the exact optimum
   (Eckart–Young), so the fit returns the uncentered rank-`R` SVD with
   `NumIterations = 0` and `TerminationReason = "uniform-uncertainty-SVD"`.
2. **Row sweep.** Each row `x_i` is projected onto `span(V)` with its own
   inverse-variance weights: `t_i = argmin sum(((x_i - t*V')./s_i).^2)`.
3. **Column sweep.** Each column is projected in the same way onto
   `span(T)`; the new loadings are orthonormalized by a thin QR, which
   changes coordinates but not the fitted subspace. A row sweep follows.
4. Each sweep minimizes the criterion exactly over one factor, so the
   objective cannot increase in exact arithmetic. Iteration stops when the
   relative objective decrease is at most `Tolerance`.

Only the independent-error (diagonal covariance) case of the paper is
implemented; no full error-covariance matrices are formed. Every weighted
least-squares problem is solved by a thin QR factorization of the weighted
basis rather than normal equations. Rows (or columns) whose uncertainties
have the same relative pattern share one factorization, and each row is
scaled by its own largest value before solving so very small and very large
rows do not interact. After the first start converges, a second start from the
leading right singular vectors of `X./S` is tried only if its initial
objective is already lower than the converged one; the better fit is kept.

The retained components are ordered by the singular values of the fitted
matrix. `Loadings` are orthonormal, `TrainingScores` are the weighted
projections of the training rows onto the final loadings (so
`transform(Xcal, StandardDeviations=Scal)` reproduces them), they have the
units of the observations, and the sign of each component makes its largest
absolute loading positive.

## Convergence and diagnostics

For heterogeneous uncertainties this is a local iterative fit. `Converged` means
the relative weighted-objective change reached `Tolerance` (default `1e-10`),
or the residual is exactly zero. It does not certify a global optimum.
`MaxIterations` defaults to 1000. `NumIterations` counts accepted complete
column/row cycles; `ObjectiveHistory` holds the objective of the weighted
projection onto the starting loadings followed by one value per accepted cycle
and never increases. `ExitFlag=0` means convergence and `ExitFlag=1` means the
fit stopped without convergence. `TerminationReason` is
`"uniform-uncertainty-SVD"`, `"relative-objective"`, `"zero-residual"`,
`"maximum-iterations"` or `"nonmonotone-update"` (an update that increased the
objective by more than `Tolerance` through rounding was rejected and the
previous factors kept). Numerical rank loss raises
`patworks:multiway:MLPCARank`.

## Numerical range

The implementation normalizes data and uncertainty scales during fitting;
`Objective` and `ObjectiveHistory` are restored to the original weighted units.
`NormalizedObjectiveHistory`, `LogObjectiveHistory`, and `LogObjective` also
expose the internal scale and logarithmic objectives. Numerically
unrepresentable weight ratios,
scores, or overflowing objectives raise `patworks:multiway:MLPCARange`.
An objective smaller than the representable positive double range can underflow
to zero; logarithmic histories retain its scale. The internal convergence test
compares relative objective changes in logarithmic form, so squaring a tiny
normalized residual cannot produce false exact-zero convergence.

`NJobs=1` or `[]` uses base MATLAB only. `NJobs="auto"` stays serial when one
sweep is estimated below about `5e7` floating-point operations (reason
`"automatic-small-workload"`); larger automatic requests use the shared
`parallelPlan` and fall back to serial execution if parallel resources are
unavailable. An explicit parallel request requires Parallel Computing Toolbox
when multiple independent pattern groups exist. Caller-owned pools are reused
without resizing or deletion; worker calls remain serial. Parallel and serial
runs solve the same groups with the same arithmetic. `Execution` records the
scheduler used for the fit's sweeps, while the second output of `transform`
reports the projection scheduler, pattern count, and actual QR count.

All fitted state is ordinary MATLAB numeric data and value properties; normal
`save`/`load` preserves the fixed subspace. Fitting and projection do not draw
random numbers. No PLS_Toolbox, DataSet, Statistics and Machine Learning Toolbox,
or Java runtime is needed for serial execution. Fitted native models retain
their numeric factors and require no external engine provider.

## References

The method is due to Peter D. Wentzell, Darren T. Andrews, David C. Hamilton,
Klaas Faber and Bruce R. Kowalski. PATworks implements the independent-error
case natively from the published description:

- P. D. Wentzell, D. T. Andrews, D. C. Hamilton, K. Faber, B. R. Kowalski
  (1997), “Maximum likelihood principal component analysis,” *Journal of
  Chemometrics* 11(4), 339–366.
  [Original publisher paper](https://analyticalsciencejournals.onlinelibrary.wiley.com/doi/pdf/10.1002/%28SICI%291099-128X%28199707%2911%3A4%3C339%3A%3AAID-CEM476%3E3.0.CO%3B2-L).
- D. T. Andrews and P. D. Wentzell (1997), “Applications of maximum likelihood
  principal component analysis: incomplete data sets and calibration transfer,”
  *Analytica Chimica Acta* 350, 341–352.
  [Author-hosted manuscript](https://three-mode.leidenuniv.nl/pdf/a/andrewswentzell1997aca.pdf).
  These applications extend beyond the strictly positive complete-data
  uncertainty contract implemented here.
