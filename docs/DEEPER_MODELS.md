# Native tensor decompositions and uncertainty-weighted models

PARAFAC and Tucker keep genuine tensor-mode structure as standalone value
classes. Native N-PLS also retains separate mode weights and supports matrix
pipelines when `FeatureShape` explicitly declares their tensor interpretation.
These methods are not aliases for unfolded PCA. All model fitting belongs inside the
training partition. New complete batches use fixed feature factors and
training centering; incomplete-batch maturity prediction is outside scope.

Numeric rank, sample-mode, seed and iteration controls accept integer
numeric types and normalize those configuration values to double before
arithmetic. This normalization does not apply to user sample identifiers.

## Native CP/PARAFAC

```matlab
template = patworks.multiway.PARAFAC( ...
    NumComponents=2,SampleMode=3,Center=true, ...
    Initialization="svd",MaxIterations=300,Tolerance=1e-8);
model = template.fit(Xcal);
scores = model.transform(Xtest);
reconstructed = model.inverseTransform(scores);
diagnostics = model.diagnostics(Xtest);
```

`SampleMode` names the sample dimension. Every other dimension must retain
its fitted length and meaning. The returned score matrix has one row per
new sample and one column per CP component. Its inverse folds the samples
back into the original mode order, accepting a different sample count.
A trailing singleton sample dimension can be implicit in MATLAB arrays.

CP models a centered tensor as a sum of rank-one outer products. Alternating
least squares updates one mode factor at a time; thin factor products avoid
a full covariance matrix over the tensor's variables. Non-sample factor
columns are normalized, with their scale absorbed into the sample scores.
Component signs and permutations remain mathematical indeterminacies;
compare reconstructed tensors or aligned factors, not unaligned columns.

`Center=true` learns a separate mean for every non-sample coordinate from
training samples only. `Center=false` fits an uncentered CP model.
`Initialization="random"` uses a private stream controlled by `Seed` and
does not replace or advance the caller's global stream. The default SVD
initialization is deterministic. Fitting returns a new value and leaves
the unfitted template unchanged.

`Factors` contains one matrix per mode. `FeatureBasis` contains the fixed
flattened rank-one feature patterns. `TrainingScores` and new scores are
coefficients against those patterns. `reconstruct()` returns the fitted
training reconstruction; `reconstruct(Xnew)` projects and reconstructs a
new complete batch.

`ObjectiveHistory` stores actual training residual sums of squares,
including the initial state. `NumIterations` counts completed ALS sweeps.
`Converged` refers only to the documented relative-objective-change stopping
criterion. `TerminationReason="maximum-iterations"` does not claim
convergence. CP is a nonconvex problem: none of these fields proves a global
optimum, factor uniqueness or scientific identification. This first native
implementation accepts ranks no greater than the smallest fitted mode;
overcomplete CP ranks and constrained/nonnegative CP are outside scope.

## Native Tucker HOSVD/HOOI

```matlab
model = patworks.multiway.Tucker(Ranks=[2 3 2], ...
    SampleMode=3,Center=true,Algorithm="hooi").fit(Xcal);
fittedTensor = model.reconstruct();
testScores = model.transform(Xtest);
testReconstruction = model.inverseTransform(testScores);
```

`Ranks` specifies one retained rank per tensor mode, including the sample
mode. HOSVD computes a truncated singular-vector factor for each unfolding
and contracts the tensor into `Core`. HOOI starts from HOSVD and refines
orthonormal mode factors against the other retained subspaces. Unlike CP,
Tucker permits a full interaction core rather than a diagonal component
coupling. Neither algorithm is ordinary PCA on a single unfolded matrix.

`Core` and `Factors` describe the actual fitted decomposition. A new sample
count cannot reuse the training sample-mode factor matrix. The fixed
inference patterns therefore combine the learned core with every
non-sample factor. `transform` solves for least-squares coefficients against
these fixed patterns, returning one column per retained sample-mode rank.
`inverseTransform` uses those coefficients and restores the fitted mode
ordering. It does not estimate new spectral factors or a new core.

Feature patterns are formed by expanding the core along non-sample modes,
without materializing their full Kronecker product. With `p` flattened
feature coordinates and sample-mode rank `r`, these pattern-construction
tensors contain at most `p*r` values. This is an algebraic size bound,
not a measured process-memory or speed claim. A small explicit Kronecker
oracle in the tests checks the equivalent numerical patterns independently.

This distinction matters for approximate HOSVD: its training sample factor
need not equal the best coefficients against the subsequently fixed
patterns. `Factors{SampleMode}` retains the actual HOSVD factor;
`TrainingScores` retains the fixed-pattern projection. `reconstruct()`
returns the true core/factor training decomposition, whereas
`reconstruct(Xcal)` returns its fixed-pattern projection. Training
`ObjectiveHistory` concerns the former. `diagnostics(X)` reports residuals
of the latter. Do not silently equate these two approximations.

HOSVD is noniterative: `NumIterations=0`, `Converged=false` and
`TerminationReason="hosvd-completed"` distinguish completion from an
iterative convergence claim. HOOI records its initial objective and each
completed sweep, with explicit relative-change or iteration-limit
termination. No global-optimum claim is made. A zero-information tensor or
rank-deficient fixed sample-pattern basis is rejected rather than assigned
invented identifiable factors.

## Native N-PLS

```matlab
model = patworks.multiway.NPLS( ...
    NumComponents=2,SampleMode=3,Center=true).fit(Xcal,Ycal);
prediction = model.predict(Xtest);
```

N-PLS fits separate covariance weights for every non-sample tensor mode,
following Bro (1996) and Bro, Smilde and de Jong (2001). It uses native
numerical functions without a vendor provider. Multiple responses, fitted
training means, complete new tensors, actual convergence diagnostics and
MAT-file persistence are supported. `FeatureShape=[J K]` permits an explicitly
interpreted sample-by-J*K matrix in native Pipeline/CV workflows. The default
512 MiB `MaxBytes` guard bounds estimated dense work, including the interaction
core. See [NPLS.md](NPLS.md) for contracts, rank limits and author references.

## Native independent-error MLPCA

```matlab
model = patworks.multiway.MLPCA(NumComponents=2,NJobs=1).fit( ...
    Xcal,StandardDeviations=calibrationStd);
scores = model.transform(Xtest,StandardDeviations=testStd);
reconstruction = model.inverseTransform(scores);
diagnostics = model.diagnostics(Xtest,StandardDeviations=testStd);
```

MLPCA is a matrix model minimizing the sum of entrywise squared residuals
divided by their known variances. Every standard deviation must be finite,
strictly positive and shape-aligned with its observation. New rows need their
own uncertainties. There is no implicit centering, scaling or mean estimation.

The fit implements the independent-error case of maximum likelihood PCA
(Wentzell, Andrews, Hamilton, Faber & Kowalski 1997, *J. Chemometrics* 11,
339–366; Andrews & Wentzell 1997, *Anal. Chim. Acta* 350, 341–352): starting
from the uncentered SVD loadings, it alternates weighted least-squares row and
column projections, solved by thin QR, until the relative decrease of the
weighted objective reaches `Tolerance`. Repeated uncertainty patterns share
factorizations; equal uncertainties use the exact uncentered SVD optimum. `ObjectiveHistory`, `LogObjectiveHistory`, `NumIterations`,
`Converged` and `TerminationReason` report the actual fit. Heterogeneous fits
can reach local optima. Missing/zero errors and correlated-error ML fitting
remain outside this contract. See [MLPCA.md](MLPCA.md) for numerical boundaries
and references. `demoMultiwayModels` demonstrates all four native families.

