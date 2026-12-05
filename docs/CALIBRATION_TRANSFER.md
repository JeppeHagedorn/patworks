# Calibration transfer

`patworks.adaptation` holds first-order calibration-transfer transformers.
Two kinds are available:

- **Mapping methods** convert secondary-instrument spectra into the primary
  instrument's space, so the primary model is used unchanged:
  `DirectStandardization` (DS), `PiecewiseDirectStandardization` (PDS and
  double-window PDS), `SpectralSpaceTransform` (SST) and
  `CanonicalCorrelationTransfer` (CCA).
- **Projection methods** remove the between-instrument subspace from every
  spectrum, primary and secondary, before the model is (re)fitted:
  `TransferOrthogonalProjection` (TOP) and `DynamicOrthogonalProjection`
  (DOP). They work like `patworks.preprocessing.EPO`.

All are value classes. Mapping methods and TOP are fitted on paired transfer
standards: the secondary spectra are the fitted `X` and the primary spectra of
the same samples are `Metadata.XSource`, row for row. Without `XSource` they
warn (`patworks:adaptation:MissingSource`) and act as identity. A
`patworks.SpectralData` input returns `SpectralData` with its axis kept.

```matlab
pairs = struct('XSource', XprimaryStd);           % same rows as XsecondaryStd
pds = patworks.adaptation.PiecewiseDirectStandardization(WindowLength=5, NumComponents=2);
pds = pds.fit(XsecondaryStd, Metadata=pairs);
yHat = primaryModel.predict(pds.transform(Xsecondary));
```

## Piecewise direct standardization options

PDS fits one local PLS map per primary variable from a window of
`2*WindowLength+1` secondary variables (Wang, Veltkamp & Kowalski, 1991,
*Analytical Chemistry* 63, 2750-2756).

- `SecondWindowLength=M` (odd, default 1) gives **double-window PDS**: the
  local map of variable *i* is fitted on transfer standards pooled over the
  *M* neighbouring variables, each with its own shifted first window. This
  multiplies the regression rows by up to *M* and stabilizes maps estimated
  from few standards, at the cost of assuming the transfer relation changes
  slowly over *M* variables. `M = 1` is ordinary PDS.
- `BackgroundCorrection` (default `true`) keeps the additive background term
  of Wang et al. (1991), `b = mean(S1) - mean(S2)*F`, which PATworks PDS
  has always fitted through local centering. `false` fits each local map
  through the origin (no background, `Bias` is zero).

## CCA transfer

`CanonicalCorrelationTransfer(NumComponents=A, NumCanonical=C)` reduces each
instrument's centered standards to `A` principal components (`A <= n-1`),
computes canonical correlations between the two score sets, predicts the
primary canonical variates from the secondary ones and reconstructs primary
spectra (Fan, Liang, Yuan & Wang, 2008, *Analytica Chimica Acta* 623,
22-29). Whitening uses the SVD, so no Gram matrix is inverted; numerically
null components are dropped with `patworks:adaptation:RankDeficientStandards`.
Mapped spectra lie in the primary standards' `A`-component subspace, so
choose `A` large enough to describe the calibration variation.

## Transfer by orthogonal projection (TOP)

`TransferOrthogonalProjection(NumComponents=K)` takes the paired differences
`XSource - X` of the transfer standards, keeps the first `K` right singular
vectors `P` of the uncentered difference matrix and maps every spectrum to
`x*(I - P*P')` (Andrew & Fearn, 2004, *Chemometrics and Intelligent
Laboratory Systems* 72, 51-56). Fit the projection on the standards, then fit
the model on projected primary calibration spectra and predict projected
secondary spectra:

```matlab
top = patworks.adaptation.TransferOrthogonalProjection(NumComponents=3);
top = top.fit(XsecondaryStd, Metadata=struct('XSource', XprimaryStd));
model = patworks.regression.PLS(NumComponents=5);
model = model.fit(top.transform(Xcalibration), yCalibration);
yHat = model.predict(top.transform(Xsecondary));
```

## Dynamic orthogonal projection (DOP)

DOP (Zeaiter, Roger & Bellon-Maurel, 2006, *Chemometrics and Intelligent
Laboratory Systems* 80, 227-235) needs no sample measured on both
instruments. A few new-condition spectra with reference values are the
fitted `X` and `y`; the original calibration spectra and responses are
`Metadata.XSource` and `Metadata.YSource`. For each new sample a virtual
standard (its expected calibration-condition spectrum) is estimated by
Gaussian kernel regression of the calibration spectra on `y`; the leading
`K` directions of the new-minus-virtual differences are projected out of
every spectrum.

```matlab
dop = patworks.adaptation.DynamicOrthogonalProjection(NumComponents=4, KernelWidth=0.5);
dop = dop.fit(Xnew, yNew, Metadata=struct('XSource', Xcalibration, 'YSource', yCalibration));
model = patworks.regression.PLS(NumComponents=5);
model = model.fit(dop.transform(Xcalibration), yCalibration);
```

`KernelWidth` is in response units; empty uses Silverman's rule
`1.06*std(YSource)*m^(-1/5)`. Use a width small relative to the response
range: a wide kernel blurs the response itself into the differences, and DOP
then removes analyte signal. Refit as new reference values arrive.

## Validation

Projections and maps learn from data, so fit them inside the training part
of any split. Judge a transfer on independent secondary-instrument samples
that were not transfer standards or DOP references: report RMSEP of the
primary model on transferred secondary spectra next to the untransferred
RMSEP and the primary-instrument RMSEP.
