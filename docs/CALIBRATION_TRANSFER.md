# Transferring a calibration to another instrument

A calibration built on one instrument (the primary) usually predicts worse on
a second instrument (the secondary), or on the same instrument after a lamp,
probe or temperature change. Calibration transfer repairs this without a full
recalibration. The methods differ mainly in what you have to measure: the
same samples on both instruments (paired transfer standards), a few secondary
samples with reference values, or only unlabelled secondary spectra. The rule
that matters most: judge every transfer on secondary-instrument samples that
were not used to fit it, and fit every map, projection or correction inside
the training part of any split.

## Which one do I use?

| Method | Use it when | Needs | Call |
| --- | --- | --- | --- |
| Slope/bias correction | The secondary predictions are shifted or tilted but otherwise good | Secondary samples with reference values | `patworks.regression.correctBias(model, X2, y2)` |
| DS (direct standardization) | Many standards; one global linear map from secondary to primary | Paired standards | `adaptation.DirectStandardization()` |
| PDS (piecewise DS) | Differences are local along the axis (band shifts, broadening); the usual first choice | Paired standards | `adaptation.PiecewiseDirectStandardization(WindowLength=5)` |
| SST (spectral space transform) | Few standards; the difference lives in a few joint components | Paired standards | `adaptation.SpectralSpaceTransform(NumComponents=4)` |
| CCA transfer | As SST, through canonical correlations of PCA scores | Paired standards | `adaptation.CanonicalCorrelationTransfer(NumComponents=5)` |
| TOP (transfer by orthogonal projection) | Refit the model so it ignores the between-instrument directions | Transfer samples on both instruments | `adaptation.TransferOrthogonalProjection()` (paper: mean spectra) or `(Basis="differences", NumComponents=3)` |
| EPO | As TOP, from any nuisance spectra (instrument differences, temperature, replicate scatter) | Nuisance spectra (or paired differences) | `preprocessing.EPO(NumComponents=2)` |
| GLSW | As EPO, but shrinks nuisance directions instead of removing them | Nuisance spectra, pairs or replicate groups | `preprocessing.GLSW(Alpha=0.02)` |
| LSS (loading space standardization) | The spectra change with a measured temperature (or another measured continuous variable) | The same samples at several temperatures, and the temperature of every spectrum | `adaptation.LoadingSpaceStandardization(NumComponents=3)` |
| DOP (dynamic orthogonal projection) | No sample was measured on both instruments | Secondary samples with reference values, plus the primary calibration | `adaptation.DynamicOrthogonalProjection(NumComponents=4)` |
| di-PLS (domain-invariant PLS) | You have only unlabelled secondary spectra | Unlabelled secondary spectra, plus the primary calibration | `regression.DomainInvariantPLS(NumComponents=4)` |

The `adaptation` and `preprocessing` names are under `patworks.`. There are
two kinds of spectral method:

- **Mapping methods** (DS, PDS, SST, CCA) convert secondary spectra into the
  primary instrument's space, so the primary model is used unchanged. LSS is
  the mapping method for a continuous condition: it converts a spectrum
  measured at any temperature into the spectrum at a reference temperature.
- **Projection methods** (TOP, DOP, EPO, GLSW) remove or shrink the
  between-instrument directions in every spectrum, from either instrument,
  and the model is refitted on the projected primary calibration.

di-PLS is a regression model that adapts itself to the secondary instrument;
slope/bias correction leaves the spectra alone and corrects the predictions.

## Worked example

The IDRC 2002 tablets were measured on two instruments. 40 tablets from the
calibration set are transfer standards measured on both, and 460 test tablets
were measured on both. The primary model is refitted without the standards,
so that they stay independent of it.

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
standards = d.role("transfer");
std1 = standards.where("Instrument", 1);          % primary
std2 = standards.where("Instrument", 2);          % secondary, same tablets
test2 = d.role("test").where("Instrument", 2);

primaryCal = cal.rows(~ismember(cal.SampleID, standards.SampleID));
template = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4, Scale=false)});
primaryModel = fit(template, primaryCal);

sst = patworks.adaptation.SpectralSpaceTransform(NumComponents=4).fit(std2.X, ...
    Metadata=struct('XSource', std1.X));
patworks.plot.transfer(std1, std2, std2.withX(sst.transform(std2.X)), ...
    Names=["instrument 1" "instrument 2"]);

test2SST = test2.withX(sst.transform(test2.X));
patworks.plot.predicted(primaryModel, test2, test2SST, ...
    Names=["instrument 2", "instrument 2 + SST"]);
```

`plot.transfer` shows the mean difference between the instruments on the
standards (secondary minus primary, with a ±1 SD band) before and after the
transform; its card gives the RMS difference before and after. The standards
were used to fit the transform, so this plot shows how well it fits, not how
well it predicts. `plot.predicted` answers that question: it predicts the 460
independent secondary test tablets with and without SST and prints RMSEP,
bias and slope for each. A large bias that disappears after transfer is the
typical pattern.

## Use paired transfer standards (DS, PDS, SST, CCA)

All mapping methods are fitted the same way: the secondary standards are the
fitted `X` and the primary spectra of the same samples are
`Metadata.XSource`, row for row. Then transform new secondary spectra and
predict with the unchanged primary model.

```matlab
pairs = struct('XSource', std1.X);       % same rows as std2.X
pds = patworks.adaptation.PiecewiseDirectStandardization(WindowLength=5, NumComponents=2);
pds = pds.fit(std2.X, Metadata=pairs);
yHat = predict(primaryModel, test2.withX(pds.transform(test2.X)));
```

The primary standards go in `Metadata`, not in the place of the responses:
`fit(pds, std2, std1)` raises `patworks:adaptation:SourceAsResponse`. A fit
without any source only warns (`patworks:adaptation:MissingSource`) and
returns a step that leaves spectra unchanged, so check `pds.SourceProvided`
when a transfer seems to do nothing.

- **DS** fits one global linear map. With far more variables than standards
  the map is the minimum-norm solution, computed from an SVD of the secondary
  standards; it needs standards that span the calibration variation.
- **PDS** fits one local PLS map per primary variable from a window of
  `2*WindowLength+1` secondary variables (`WindowLength` is a **half**-width,
  unlike the full-width `Window` of the smoothing filters; default
  `WindowLength=25`, 51 variables; `NumComponents=2`; `Scale=false` by default, like PLS; `Scale=true` autoscales each local window).
  `Storage="band"` stores the coefficients as a band matrix for wide spectra.
  `PoolingWindow` and `BackgroundCorrection` are described below.
- **SST** concatenates the centred standards of both instruments, keeps
  `NumComponents` joint singular components (default 2) and maps through
  them. Each instrument is centred on its own mean (`WithMean=true`);
  `WithStd=true` also scales each by its population SD (zero SD becomes 1).
  Centred, n standards support at most n−1 components; asking for more raises
  `patworks:adaptation:TooManyComponents`. Use fewer components or more standards.
- **CCA** reduces each instrument's centred standards to `NumComponents`
  principal components (default 3, at most n−1 for n standards), correlates
  the two score sets and keeps up to `NumCanonical` canonical pairs (default
  all). Mapped spectra lie in the primary standards' `NumComponents`-dimensional
  subspace, so choose it large enough to describe the calibration variation.

### PDS options

- `PoolingWindow=M` (odd, default 1) gives **double-window PDS**. The
  local map of variable *i* is fitted on the standards pooled over the *M*
  neighbouring variables, each with its own shifted first window. This
  multiplies the regression rows by up to *M* and stabilizes maps estimated
  from few standards. It assumes the transfer relation changes slowly over *M*
  variables. `M = 1` is ordinary PDS.
- `BackgroundCorrection` (default `true`) keeps the additive background term
  of Wang et al. (1991), `b = mean(S1) - mean(S2)*F`, fitted through local
  centring and stored in `Bias`. `false` fits each local map through the
  origin, and `Bias` is zero.

## Project out the instrument difference (TOP, EPO, GLSW)

Projection methods learn the directions in which the instruments differ and
remove them from every spectrum before the model is refitted. The model
becomes blind to those directions; the price is that any analyte signal along
them is lost too.

```matlab
top = patworks.adaptation.TransferOrthogonalProjection(Basis="differences", NumComponents=3);
top = top.fit(std2.X, Metadata=struct('XSource', std1.X));
model = fit(template, primaryCal.withX(top.transform(primaryCal.X)));
yHat = predict(model, test2.withX(top.transform(test2.X)));
```

EPO and GLSW are preprocessing steps, so they go first in the pipeline and
take the nuisance spectra as `Metadata.XExternal`. Paired differences of the
standards are a natural nuisance set:

```matlab
epoModel = fit(patworks.Pipeline([{patworks.preprocessing.EPO(NumComponents=2)}, template.Steps]), ...
    primaryCal, Metadata=struct('XExternal', std2.X - std1.X));
yHat = predict(epoModel, test2);
```

- **TOP** with the default `Basis="means"` follows Andrew and Fearn (2004):
  a PCA of the m-by-p matrix of per-instrument mean spectra of the transfer
  samples, centred over the instruments. With two instruments that is one
  direction, the mean instrument difference, and the rows need not be paired.
  `Basis="differences"` (the default up to 0.18) takes the uncentred paired
  differences `XSource - X` and keeps their first `NumComponents` right
  singular vectors (default 2): it also removes sample-dependent instrument
  effects and a constant offset, at a higher risk of removing analyte
  signal with few standards. Every spectrum becomes `x*(I - P*P')`.
- **EPO** centres the nuisance spectra (or, with `Metadata.ExternalSampleIDs`,
  one label per `XExternal` row, takes deviations from each group's mean,
  ignoring groups of one; when every group has one row it warns
  `patworks:preprocessing:SingletonGroups` and removes nothing) and removes their
  first `NumComponents` directions (default 2) around the calibration mean.
  A constant offset between instruments is therefore not removed. Without
  `XExternal` it is the identity.
- **GLSW** shrinks each nuisance direction instead of removing it.

### GLSW

For nuisance covariance eigenvalues `lambda` the attenuation of each direction
is `1/sqrt(1 + lambda/Alpha^2)`: small `Alpha` (default 0.02) removes more.
This is the form documented for PLS_Toolbox `glsw` (`diag(S)/a^2` with `S`
the eigenvalues of the nuisance covariance; Martens et al. 2003). Some
implementations write `D = sqrt(S^2/alpha + 1)` with `alpha` not squared;
their `alpha` corresponds to `Alpha^2` here.
`Normalization="relative"` (default) first divides the eigenvalues by the
largest, so `Alpha` is relative; `"covariance"` keeps covariance units.
`NumComponents` caps the number of nuisance directions (default all). A
nuisance block with no variation gives the identity.

- `Mode="single"` (default) learns from `Metadata.XExternal`, or from `X`
  itself when no `XExternal` is given. Prefer an explicit `XExternal`: fitted
  on `X`, GLSW also shrinks analyte signal. Responses are ignored.
- `Mode="paired"` needs `Metadata.XReference` with the same rows as
  `XExternal`; it learns from the differences target minus reference.
  `ApplyMean=true` also subtracts the mean difference from new spectra.
- `Mode="grouped"` needs group labels: `Metadata.ExternalSampleIDs` for the
  `XExternal` rows, or the `SampleIDs` of the fitted spectra when there is no
  `XExternal` (a SpectralData supplies them, sliced per fold in
  cross-validation). Each group of replicates contributes its covariance with
  equal weight; groups of one are ignored. The `SampleIDs` of the fitted
  spectra are never used as labels for `XExternal` rows.

`Center=true` removes the nuisance mean when finding directions; it does not
centre future spectra.

## Standardise to a reference temperature (LSS)

Temperature shifts and broadens bands, so a calibration built at one
temperature is biased at another. Loading space standardization (Chen, Morris
and Martin 2005) treats temperature as a continuous "instrument": from a
designed set of the same samples measured at several temperature levels it
learns how the spectral loadings change with temperature, and converts a
spectrum measured at a known temperature into the spectrum at a reference
temperature. Any measured continuous variable (pressure, flow) can take the
place of temperature.

<!-- not run: template for your own data -->
```matlab
% designed set: every sample at every level; no reference values needed
design = struct('SampleIDs', designIDs, 'Temperature', designTemperature);
lss = patworks.adaptation.LoadingSpaceStandardization(NumComponents=3, ReferenceTemperature=30);
lss = fit(lss, designX, Metadata=design);

% the calibration model was built at 30 degrees; process spectra arrive at TNew
yHat = predict(model30, transform(lss, XNew, Metadata=struct('Temperature', TNew)));
```

Fitted this way (the designed set is the fitted `X`, as the standards are
for DS and PDS) the step corrects spectra for an existing model. As a
`Pipeline` step in front of a model, the calibration spectra are `X` and
the designed set goes in `Metadata.XExternal`, as for EPO:

<!-- not run: template for your own data -->
```matlab
meta = struct('XExternal', designX, 'ExternalSampleIDs', designIDs, ...
    'ExternalTemperature', designTemperature, 'Temperature', calTemperature);
pipe = patworks.Pipeline({patworks.adaptation.LoadingSpaceStandardization(NumComponents=3), ...
    patworks.regression.PLS(NumComponents=3)});
cv = patworks.modelSelection.crossValidate(pipe, calX, calY, Splits=splits, Metadata=meta);
model = fit(pipe, calX, calY, Metadata=meta);
yHat = predict(model, XNew, Metadata=struct('Temperature', TNew));
```

`Metadata.Temperature` holds one value per row of the spectra being fitted or
predicted (one value may stand for all rows); cross-validation slices it to
each fold, while `XExternal`, `ExternalSampleIDs` and `ExternalTemperature`
reach every fold whole. A SpectralData does not pass its `Samples` columns
to steps: give `Metadata=struct('Temperature', d.Samples.Temperature)`.

- **Algorithm** (Chen, Morris and Martin 2005, as restated by Chen and
  Martin 2007, eqs 5-8). With `X(t_k)` the designed samples at level `k`:
  the mean over the levels is decomposed by an uncentred SVD,
  `Xmean = T*P'`, keeping `NumComponents` factors; the loadings at each level
  are `P(t_k)' = pinv(T)*X(t_k)`; a polynomial of order `PolynomialOrder`
  (default 2) in temperature is fitted to every loading element. A spectrum
  `x` at temperature `t` gets scores `s = x*pinv(P(t)')` and becomes
  `x + s*(P(t_ref) - P(t))'`. The polynomials are fitted in the centred and
  scaled temperature and stored in `Coefficients`.
- **PATworks choices where the restatement leaves room.** `P(t_ref)` is
  taken from the fitted polynomials (not from the level itself), so a
  spectrum at the reference temperature is returned unchanged and the
  reference need not be a designed level. Replicates of a sample at a level
  are averaged; `LevelTolerance` groups measured temperatures that scatter
  around a set point into one level at their mean.
- **Design.** Every sample at every level, at least `PolynomialOrder`+1
  levels and at least `NumComponents` samples of different composition; the
  levels should cover the temperatures met in use. Nothing is centred, so
  the mean spectrum counts as one component. A temperature-dependent
  background common to all samples is handled the same way.
- **Reference and range.** `ReferenceTemperature` defaults to the median
  designed level; a mid-range reference keeps the corrections small.
  Temperatures outside the designed range raise
  `patworks:adaptation:TemperatureOutOfRange`; `Extrapolation="warn"` or
  `"allow"` extrapolates the polynomials instead.
- **When not to use it.** When the calibration set itself spans the
  temperatures, a global model is simpler and was as good or better in the
  comparison of Chen and Martin (2007). When no temperature reading comes
  with future spectra, use EPO or GLSW with the designed spectra as
  `XExternal`. See [Preprocessing](PREPROCESSING.md#matrix-and-path-length-effects).

## Transfer without paired standards (DOP)

DOP needs no sample measured on both instruments. Measure a few samples on the
secondary instrument with reference values; they are the fitted `X` and `y`.
The primary calibration spectra and responses go in `Metadata.XSource` and
`Metadata.YSource`.

<!-- not run: template for your own data -->
```matlab
dop = patworks.adaptation.DynamicOrthogonalProjection(NumComponents=4);
dop = dop.fit(Xnew, yNew, Metadata=struct('XSource', Xcal, 'YSource', yCal));
model = fit(patworks.regression.PLS(NumComponents=5), dop.transform(Xcal), yCal);
yHat = predict(model, dop.transform(Xsecondary));
```

For each new sample DOP estimates a virtual standard, the spectrum it would
have given on the primary instrument, by Gaussian kernel regression of the
calibration spectra on the response. The leading `NumComponents` directions
of the new-minus-virtual differences are projected out of every spectrum.
Refit as new reference values arrive.

`KernelScale` is in response units; the default `[]` uses Silverman's rule
`1.06*std(YSource)*m^(-1/5)` for m calibration samples (1 when the responses
are constant). Keep the width small relative to the response range: a wide
kernel blurs the response itself into the differences, and DOP then removes
analyte signal. Only one response column is supported.

## Transfer with unlabelled secondary spectra (di-PLS)

`patworks.regression.DomainInvariantPLS` fits one response from labelled
primary (source) spectra and a separate set of unlabelled secondary (target)
spectra. Use three sets of specimens: source calibration, target adaptation
and target evaluation.

```matlab
corn = patworks.datasets.load("corn");
source = corn.where("Instrument", "m5");
target = corn.where("Instrument", "mp5");
template = patworks.regression.DomainInvariantPLS(NumComponents=4, Regularization=1);
f = template.fit(source.rows(1:40), source.Y(1:40, 1), target.rows(41:60));
rmsep = patworks.metrics.rmse(target.Y(61:80, 1), f.predict(target.rows(61:80)))
```

The three row ranges are different corn samples, so no specimen is used in
two roles. `demoCornDomainTransfer` runs the same design on moisture: source
PLS applied directly to the target gave RMSEP 2.141, updating only the target
mean (`Regularization=0`) gave 0.26420, and the covariance penalty gave
0.26419. On this instrument pair, target centring accounts for almost all of
the gain, so always compare against `Regularization=0`.

How it works: each domain is centred separately. At each component the
source covariance with the residual response gives a PLS direction, and
directions along which the two residual covariance matrices differ are
penalized in proportion to the absolute eigenvalues of their difference.
Both domains are deflated separately; the source response gives the final
slope.

- `Regularization` is a nonnegative scalar in the units of the fitted problem,
  so its effective strength changes with the units of the spectra and response.
- `predict` uses the target mean by default; use `Domain="source"` to predict
  primary-instrument spectra.
- `Preprocessing=P` fits one deterministic, row-preserving step on the source
  rows and applies the same fitted step to the target and to new spectra.
- `SourceScoreVariance` and `TargetScoreVariance` give the variance of each
  domain along each direction; `NumComponentsFitted` the number of
  identifiable components; `Coef` the slopes in the preprocessed variables.
- Source metadata with an axis or variable names is checked at prediction.
  `TargetMetadata` lets the fit check separately supplied target coordinates.

The unlabelled target spectra reflect both the instrument and the sampled
composition, so the adaptation set should cover the intended material range.
Keep evaluation spectra out of the adaptation set, including when you tune
`NumComponents` or `Regularization`.

## Correct slope and bias of the predictions

When the secondary predictions are mainly offset or tilted, correct the
predictions instead of the spectra. Measure some secondary samples with
reference values (here the secondary standards) and fit the correction
without refitting the model:

```matlab
[corrected, stats] = patworks.regression.correctBias(primaryModel, std2.X, std2.Y);
patworks.plot.predicted(primaryModel, test2, test2, ...
    Predictions={[], predict(corrected, test2)}, Names=["instrument 2", "slope/bias corrected"]);
```

The correction fits `prediction = Slope*reference + Intercept` on the
correction samples and inverts it: corrected = (prediction − Intercept) /
Slope. `UseSlope=false` corrects the bias only. `Method="robust"` uses
bisquare iteratively reweighted least squares. Fewer than `MinSamples` (3)
correction samples give a warning. `Input="predictions"` takes predictions
instead of spectra. `stats` (also `corrected.Statistics`) holds the fitted
slope, intercept and the RMSE before and after on the correction samples;
those numbers describe the fit, and only separate samples validate it.

## Apply a measured correction per call

Some corrections need a value that arrives with each measurement: a blank
spectrum recorded with the batch, a reference intensity, a known offset. Four
small functions do the arithmetic, `subtractReference`, `divideByReference`,
`addOffset` and `scaleByFactor` (all in `patworks.adaptation`). Each takes a
scalar, one value per spectrum, one value per variable or a matrix the size of
the spectra. Inside a pipeline, `MetadataFunctionTransformer` passes the value
from the call's metadata, so the same fitted pipeline uses each batch's own
blank:

<!-- not run: template for your own data -->
```matlab
step = patworks.adaptation.MetadataFunctionTransformer( ...
    Func="subtractReference", MetadataFields="reference");
model = fit(patworks.Pipeline({step, patworks.regression.PLS(NumComponents=3)}), ...
    Xcal, ycal, Metadata=struct('reference', calBlank));
yHat = predict(model, Xnew, Metadata=struct('reference', newBlank));
```

To try your own function first, `patworks.adaptation.checkMetadataFunction(F,
X, Metadata=M)` runs it once the way the step would and checks that the result
has the size of `X` and only finite values.

## Check whether two spectral populations differ

Before choosing a transfer method, or to decide whether one is needed, you
can test whether two sets of spectra come from the same distribution.
`patworks.monitoring.kernelTwoSampleTest` measures the squared maximum mean
discrepancy (MMD²) between them using whole spectra, so it also detects a
change in the relationship between bands when each band alone looks the same.

```matlab
drift = patworks.monitoring.kernelTwoSampleTest(std1.X, std2.X, NumPermutations=999, Seed=27);
[drift.MMD2, drift.PValue]
```

Preprocess both sets the same way and keep the band order. Rows are
independent units; with `ReferenceSpecimenIDs` and `NewSpecimenIDs` each
specimen contributes its mean spectrum once, whatever its number of scans
(the IDs must not overlap between the two sets). Run `demoJointSpectralDrift`
to see two bands change from positive to negative correlation.

The default `NumPermutations=0` returns the statistic with an empty `PValue`.
See Details for the kernel, bandwidth and when the p-value is valid. In this
example the two sets are the same tablets on two instruments, so the units
are paired, not independent; the p-value is only illustrative.

## Validate a transfer

Maps and projections learn from data: fit them inside the training part of
any split. Judge a transfer on independent secondary samples that were not
transfer standards, DOP references, di-PLS adaptation spectra or bias
correction samples. Report three numbers side by side: the primary model's
RMSEP on primary test spectra, on untransferred secondary spectra and on
transferred secondary spectra.

```matlab
test1 = d.role("test").where("Instrument", 1);
rmsep = [patworks.metrics.rmse(test1.Y, predict(primaryModel, test1)), ...
         patworks.metrics.rmse(test2.Y, predict(primaryModel, test2)), ...
         patworks.metrics.rmse(test2.Y, predict(primaryModel, test2SST))]
```

Align the variable axes of the two instruments before any of these methods:
they assume column *j* is the same wavelength on both. Use
`patworks.adaptation.XAxisInterpolator` to resample to a common grid and
`patworks.adaptation.SpectralRegistration` for a constant shift per spectrum.
A fitted `XAxisInterpolator` (also as the first step of a `Pipeline`)
accepts spectra with any number of points, so a model built on instrument
1 can predict instrument 2 spectra read on their own grid; pass that grid
as `Metadata.XAxis`, one value per column.

<!-- not run: template for your own data -->
```matlab
step = fit(patworks.adaptation.XAxisInterpolator(CommonXAxis=1000:2:2000), X1, ...
    Metadata=struct('XAxis', axis1));                     % 501 grid points
X2common = transform(step, X2, Metadata=struct('XAxis', axis2));  % any width
```

## Details

- All transfer classes are value classes: `fitted = template.fit(...)`.
  A `patworks.SpectralData` input returns `SpectralData` with its axis kept.
- DS fits `X1 = X2*F` through the origin by default. `BackgroundCorrection=true`
  adds the additive background term of Wang, Veltkamp and Kowalski (1991):
  both standard sets are centred, `F` is fitted on the centred spectra and
  `Bias = mean(X1) - mean(X2)*F`, so a constant instrument offset is carried
  by the intercept (PDS does this per window by default).
- Mapping methods and TOP without `Metadata.XSource` warn
  (`patworks:adaptation:MissingSource`) and act as the identity. `XSource`
  must have the same size as `X` (`patworks:adaptation:SourceSize`).
- CCA computes whitening with the SVD, so no Gram matrix is inverted;
  numerically null components are dropped with the warning
  `patworks:adaptation:RankDeficientStandards`. With all canonical pairs kept,
  CCA equals least-squares regression of the primary PCA scores on the
  secondary PCA scores. For a secondary spectrum x the map is
  `mP + (x - mS)*VS*inv(SS)*L*diag(r)*Q`.
- TOP (`Basis="means"`) is the two-instrument case of Andrew and Fearn's
  method; `NumComponents` above 1 raises `patworks:adaptation:TooManyComponents`
  there. DOP and TOP projections are idempotent and orthogonal to the
  learned subspace. DOP decomposes the uncentred differences between the new
  spectra and their virtual standards: their mean, a systematic offset
  between the conditions, is part of the removed subspace.
- LSS raises `patworks:adaptation:IncompleteDesign` when a designed sample
  lacks a temperature level, `TooFewLevels` for fewer than
  `PolynomialOrder`+1 levels, `TooManyComponents` when `NumComponents`
  exceeds the number or the rank of the designed samples' mean spectra, and
  `MissingTemperature` when a call brings no temperature. The scores are
  computed with a pseudoinverse, so loadings that become collinear at some
  temperature give the minimum-norm scores instead of an error.
- EPO and GLSW raise `patworks:preprocessing:ExternalWidth` when the nuisance
  spectra have a different width from `X`. GLSW paired mode without
  `XReference` raises `patworks:preprocessing:PairedReferenceRequired`.
- di-PLS needs at least two spectra per domain and the same number of
  variables in both (`patworks:regression:TransferData`), and a separate
  target matrix as the third `fit` input (`patworks:regression:TransferTarget`).
  On wide spectra the solver works in an orthonormal basis of the joint row space.
- Slope/bias correction raises `patworks:regression:BiasDegenerateSlope` for a
  zero or non-finite slope. It refuses classifiers.
- **MMD² statistic.** For distance `d` between spectra the kernel is
  `exp(-0.5*(d/KernelScale)^2)`. MMD² is the mean similarity between distinct
  reference units plus the mean between distinct new units minus twice the
  mean across the sets. It is dimensionless; excluding self-pairs makes it an
  unbiased estimate for a fixed bandwidth, so it can be negative. `KernelScale`
  is in the Euclidean distance units of the preprocessed spectra. The default
  is the median of all pairwise distances in the pooled sample (the median
  positive distance when the median is zero); identical spectra give a
  bandwidth of zero, MMD² = 0 and p = 1. To compare periods on the same scale,
  set a fixed positive `KernelScale` (called `Bandwidth=` until 0.19; the old
  option name was removed in 0.20, the result keeps both fields).
- **MMD² p-value.** Each permutation keeps the group sizes and moves whole
  units; the bandwidth stays fixed. The one-sided p-value is
  `(1 + ExtremeCount)/(1 + NumPermutations)`, with ties counted as extreme, so
  999 permutations give a smallest p-value of 0.001. `Seed` (default 2300)
  controls a private random stream. The p-value is valid only when units are
  exchangeable under the null: preprocessing must not be fitted on the
  reference labels, and consecutive scans, one batch per period or time trends
  need a design that accounts for them. A descriptive MMD² is often more
  defensible then. A difference can come from composition, instrument or
  process; it does not say which.
- **MMD² cost.** For N units and p variables, distances cost order N²p work
  and N² storage, and each permutation up to N². `MaxKernelBytes` (default
  256 MiB) bounds the pairwise working storage; `EstimatedPairwiseBytes`
  reports it.

## References

- Wang, Y., Veltkamp, D. J. and Kowalski, B. R. (1991). Multivariate
  instrument standardization. *Analytical Chemistry*, 63(23), 2750–2756.
  (DS and PDS.) The double-window PDS option is a PATworks formulation of the
  double-window idea described by Wise and co-workers (Eigenvector Research).
- Fan, W., Liang, Y., Yuan, D. and Wang, J. (2008). Calibration model transfer
  for near-infrared spectra based on canonical correlation analysis.
  *Analytica Chimica Acta*, 623(1), 22–29.
- Andrew, A. and Fearn, T. (2004). Transfer by orthogonal projection: making
  near-infrared calibrations robust to between-instrument variation.
  *Chemometrics and Intelligent Laboratory Systems*, 72(1), 51–56.
- Zeaiter, M., Roger, J.-M. and Bellon-Maurel, V. (2006). Dynamic orthogonal
  projection. *Chemometrics and Intelligent Laboratory Systems*, 80(2),
  227–235.
- Chen, Z.-P., Morris, J. and Martin, E. (2005). Correction of
  temperature-induced spectral variations by loading space standardization.
  *Analytical Chemistry*, 77(5), 1376–1384.
  [doi:10.1021/ac040119g](https://doi.org/10.1021/ac040119g)
- Chen, T. and Martin, E. (2007). The impact of temperature variations on
  spectroscopic calibration modelling: a comparative study. *Journal of
  Chemometrics*, 21(5-6), 198–207. (Restates the LSS equations implemented
  here; compares LSS, CPDS and global models.)
- Nikzad-Langerodi, R., Zellinger, W., Saminger-Platz, S. and Moser, B. A.
  (2020). Domain adaptation for regression under Beer–Lambert's law.
  *Knowledge-Based Systems*, 210, 106447.
  [doi:10.1016/j.knosys.2020.106447](https://doi.org/10.1016/j.knosys.2020.106447)
  (the DIPALS algorithm implemented here, Algorithm 1).
- Nikzad-Langerodi, R. et al. (2018). Domain-invariant partial least squares
  regression. *Analytical Chemistry*, 90, 6693–6701.
  [doi:10.1021/acs.analchem.8b00498](https://doi.org/10.1021/acs.analchem.8b00498)
- Gretton, A., Borgwardt, K. M., Rasch, M. J., Schölkopf, B. and Smola, A.
  (2012). A kernel two-sample test. *Journal of Machine Learning Research*,
  13, 723–773. [jmlr.org](https://www.jmlr.org/papers/v13/gretton12a.html)

## See also

- [Monitoring](MONITORING.md): detect drift after deployment.
- [Preprocessing](PREPROCESSING.md): EPO, GLSW and other filters as
  preprocessing steps.
- Learn: [Corn calibration transfer](../examples/learn/cornCalibrationTransfer.m)
  (DS, PDS), [Corn GLSW filtering](../examples/learn/cornGLSWFiltering.m),
  [Corn multiblock fusion](../examples/learn/cornMultiblockFusion.m).
- Demos: `tabletsChemometricWalkthrough` (section 11, SST and EPO),
  `demoCalibrationTransfer` (DS, PDS, SST), `demoCornDomainTransfer` (di-PLS),
  `demoJointSpectralDrift` (MMD²), `demoOrthogonalCorrection`.
