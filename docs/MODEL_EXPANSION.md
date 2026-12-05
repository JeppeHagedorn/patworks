# Nuisance filtering, contributions and native mixture/class models

These additions extend the MATLAB library beyond the pinned Python API.
All entry points are qualified under `patworks`. The 0.11.0 distribution
uses native numeric implementations and bundled credited studies; external
engine and DataSet adapters are retired. Preserve original algorithm credit
and source-specific terms.

## Compact GLSW

```matlab
template = patworks.preprocessing.GLSW(Alpha=.02);
fitted = template.fit(Xcal,Metadata=struct('XExternal',nuisanceSpectra));
XtestFiltered = fitted.transform(Xtest);
```

`fit(X)` treats X itself as the nuisance calibration block. Explicit
`XExternal` is preferable when analytical signal should not be learned as
nuisance. Calibration responses are ignored. `Center=true` removes the
nuisance mean when finding directions; it does not mean-center future
spectra as a separate preprocessing operation.

For covariance eigenvalues `lambda`, the attenuation is
`1/sqrt(1+lambda/Alpha^2)`. `Normalization="relative"` first divides the
eigenvalues by the largest one, making Alpha a relative parameter.
`Normalization="covariance"` retains sample-covariance units. A thin SVD
produces the stored `Basis`, `Eigenvalues` and `Attenuations`; transforming
uses a low-rank update rather than storing a P-by-P matrix. `NumComponents`
caps the retained nuisance directions. A zero-rank centered nuisance block
gives identity, rather than selecting an arbitrary singular vector.

`Mode="paired"` requires `Metadata.XReference` with matched nuisance rows
and variables. The learned difference is **target minus reference**.
`ApplyMean=true` subtracts that learned difference from new target spectra
before filtering. When `Center=true`, the nuisance covariance is based on
centered differences. This explicit convention does not reproduce the
installed vendor's doubled-mean expression for nonzero paired offsets.

`Mode="grouped"` requires `Metadata.SampleIDs` aligned with the nuisance
block. Each repeated group contributes its sample covariance, with equal
weight per group. Centered singleton groups are ignored. Group identifiers
are discrete; this API does not silently infer continuous-response gradient
filtering. Existing EPO remains the explicit hard-projection alternative.

## Signed wavelength contributions

```matlab
data = patworks.inspector.modelContributions( ...
    fittedPLS,Xtest,XAxis=wavelengths);
```

The result includes `QAmplitude`, `T2Amplitude`, their elementwise squared
`QContributions`/`T2Contributions`, row totals `QResiduals`/`HotellingT2`,
latent `Scores`, the propagated `XAxis`, and explicit convention/units.
Fitted selection or other preprocessing is applied without refitting and
the output axis refers to the estimator's resulting input variables.

Native Q amplitudes are reconstruction residuals in original estimator-input
units. Native T2 uses the same retained score variances as existing outlier
detectors (PCA sample variances; PLS population score variances). A polar
factor makes the retained loading rows orthonormal before distributing
normalized score amplitudes across variables. This preserves the squared
norm even for nonorthogonal PLS loadings. The attribution is a stated
convention, not a unique causal explanation. Undefined retained variances
produce NaN T2 and `DefinedT2=false`.

`Convention="native"` is the supported contribution convention. The retired
`Convention="vendor"` mode raises `patworks:NativeOnly`. Native Q/T2 definitions
are explicit statistical choices, not a promise of equality with older
external-engine diagnostics. Rotated and sparse score coordinates use the
full fitted score metric when supplied by their model.

## SIMCA qualification

```matlab
template = patworks.classification.SIMCA( ...
    NumComponents=2,Rule="both",PredictionRule="strict",NJobs=1);
fitted = template.fit(Xcal,classLabels);
diagnostics = fitted.diagnostics(Xtest);
labels = fitted.predict(Xtest);
```

Every class fits a native PCA model from its training rows. Limits and class
preprocessing are retained for prediction. `Membership`, `IsRejected` and
`IsAmbiguous` distinguish zero, one and multiple memberships. Strict labels
are strings and are empty for rejection/ambiguity; `Classes`, `NearestClass`
and most-probable predictions retain their documented label types. These
geometric decisions are not calibrated probabilities. See
[NATIVE_MODELS.md](NATIVE_MODELS.md) for Q/T2 conventions and per-class ranks.

## CLS and constrained MCR

```matlab
cls = patworks.regression.CLS(PureSpectra=pureComponentSpectra, ...
    Algorithm="cnnls",NJobs=1).fit(Xcal);
concentrations = cls.predict(Xtest);
mcr = patworks.decomposition.MCR(NumComponents=2, ...
    InitialSpectra=initialSpectra,KnownSpectra=knownSpectra, ...
    Closure=false,MaxIterations=100,NJobs=1).fit(Xcal);
```

CLS supports `ls`, `snnls`, `cnnls`, `nnls`, `stepwise` and `stepwisennls`,
with spectrum/concentration constraints distinguished explicitly. Supplied
pure spectra remain fixed; otherwise known calibration concentrations identify
spectra. No automatic centering or scaling is introduced.

MCR uses native constrained alternating least squares. Concentration and
spectrum nonnegativity masks, optional closure, initial and hard-known spectra,
multiple starts, actual objective histories and termination reasons have
explicit contracts. Prediction estimates concentrations against the fitted
spectra. Without identifying constraints, scale, permutation and rotational
ambiguity prevent raw factor equality from establishing correctness.
See [the native model guide](NATIVE_MODELS.md) for all constructor options.

## Validation and limits

Native GLSW tests use analytical attenuation and independent covariance
matrix-function oracles. Contribution tests compare row sums with existing
Q/T2 detectors and preserve physical variable axes. Native mixture and SIMCA
tests use known factors, held-out observations and explicit rejected/ambiguous
cases. Earlier vendor-comparison records belong to their historical releases.
A completed fit does not establish analyte specificity, correct uncertainty
calibration or general superiority on future samples.

## Train-only missing data

```matlab
imputer = patworks.preprocessing.FittedImputer(Strategy="mean");
fittedImputer = imputer.fit(XcalWithNaN);
completeTest = fittedImputer.transform(XtestWithNaN);
```

Observed entries are unchanged. `Strategy="median"` and explicit constant
replacement are available. Learned-statistic modes reject all-missing
calibration variables unless `AllMissing="constant"` explicitly chooses
`FillValue` as the fallback. Inf is rejected rather than treated as missing.
The replacement statistics and feature identities survive MAT persistence.

The ordinary numeric pipeline and evaluator still require finite arrays.
For safe evaluation, use the explicit boundary:

```matlab
cv = patworks.modelSelection.imputedCrossValidate( ...
    unfittedPipeline,XwithNaN,y,FoldIDs=foldIDs, ...
    Imputer=imputer,Scoring="rmse",ReturnModels=true);
```

It fits a fresh imputer on each training subset, completes data using only
those statistics, and delegates downstream training/scoring to the
existing evaluator. Complete partitions return OOF predictions; explicit
partial or repeated splits retain their predictions and indices.
`FittedImputers` and `FittedModels` are retained only when requested. A
pre-fitted imputer is rejected. This is not whole-matrix infilling before
cross-validation and does not relax finite-array behavior elsewhere.

## Explicit multiway PCA

```matlab
model = patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=3);
fitted = model.fit(timeByVariableByBatch);
scores = fitted.transform(newBatches);
reconstructed = fitted.inverseTransform(scores);
```

All non-sample dimensions retain their order when unfolded into matrix
features. Training means and native PCA factors are fixed; new arrays can
change the sample count but must preserve every other dimension. The
inverse restores the original mode order. One trailing singleton batch is
accepted as its ordinary two-dimensional MATLAB representation. Diagnostics
return per-sample Q/T2, scores and the folded reconstruction.

This is mean-centered unfolding PCA, tested against the exact explicit
unfolding and native matrix PCA. It is not PARAFAC, Tucker, NPLS, partial
batch prediction or a maturity-dependent process model. Tensor inputs use
this separate interface rather than ordinary matrix CV. Batch/group-safe
partitions must still be selected for a real application.

## Native robust models

```matlab
model = patworks.regression.RobustPLS( ...
    NumComponents=2,Alpha=.75,RandomState=42).fit(Xcal,ycal);
prediction = model.predict(Xtest);
```

`decomposition.RobustPCA` implements ROBPCA and `regression.RobustPLS`
implements RSIMPLS, written natively from the published papers. These
established algorithms are not new PATworks inventions; they are credited to
their authors and run in base MATLAB without any external robust-statistics
library. Read
[ROBUST_MODELS.md](ROBUST_MODELS.md) for subset sizes, available ranks, robust
distances, shorter-fit and convergence behavior. Robust fitting is not
guaranteed to improve every dataset.

## Demonstration and timing

`demoModelExpansion` uses native GLSW, CLS, MCR and SIMCA with generated data.
`demoMultiwayModels` uses native PARAFAC, Tucker, N-PLS and MLPCA. Both are
teaching examples; their elapsed times include work other than numerical
kernels. Historical timing reports identify their measured releases and
reference conditions. Current R2026b performance requires its own matched
measurements and correctness checks.

