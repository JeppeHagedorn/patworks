# Handoff: input identity, registration and model reports

A calibration is only valid for spectra measured on its axis, in its column
order and in its units. These tools keep that true after the model leaves
your session: a `FeatureSchema` step that refuses misaligned spectra, a
registration step that corrects a constant axis shift, a file importer that
keeps axis and sample identity, and a folder report of the fitted model. The
rule that matters most: **put `patworks.io.FeatureSchema` first in every
pipeline that will predict spectra read from files**, so a model is never
applied to columns it was not fitted on.

## Which one do I use?

| You need to | Use | Note |
| --- | --- | --- |
| Stop prediction on spectra with another axis, order or units | `patworks.io.FeatureSchema()` as the first pipeline step | `Alignment="reorder"` puts reordered columns back by name or axis value |
| Correct one constant shift of each spectrum against a reference | `patworks.adaptation.SpectralRegistration` | crops channels without support; never extrapolates |
| Correct shifts that vary along the axis | `patworks.adaptation.PiecewiseSpectralRegistration` | [Preprocessing](PREPROCESSING.md) |
| Read spectra from CSV, JCAMP-DX, SPC, OPUS or MRSpectra files | `patworks.io.importSpectra` | keeps the axis, sample identities and file hashes; see [Data](DATA.md) |
| Write a folder report (HTML, JSON, PNG) of a fitted PLS model | `patworks.validation.writeModelReport` | prefer `patworks.report.calibration` for a full report ([Reports](REPORTS.md)) |

## Worked example

Fit a beer calibration with a feature schema in front, then present the
test spectra with their columns (and axis) reversed, as a file exported in
descending wavelength order would:

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration"); test = d.role("test");
template = patworks.Pipeline({patworks.io.FeatureSchema(), ...
    patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)});
model = fit(template, cal);                    % learns the axis (nm) and its order

flipped = test.metadata();                     % XAxis, XAxisUnits, SampleIDs
flipped.XAxis = flip(flipped.XAxis);
try
    predict(model, fliplr(test.X), Metadata=flipped);
catch err
    disp(err.identifier)                       % patworks:io:FeatureAxis: refused
end

reorder = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
    patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)}), cal);
yhat = predict(reorder, fliplr(test.X), Metadata=flipped);   % columns put back in order
max(abs(yhat - predict(reorder, test)))        % 0: the same predictions

wrongUnits = test.metadata(); wrongUnits.XAxisUnits = "cm-1";
try
    predict(model, test.X, Metadata=wrongUnits);
catch err
    disp(err.identifier)                       % patworks:io:FeatureUnits
end
```

The default `Alignment="strict"` refuses the reversed spectra: with axis
values only, the columns must arrive in the calibration order, and here the
axis values no longer match column by column. `Alignment="reorder"` asks for
the columns to be put back in calibration order, and the predictions are the
same as for the test spectra as stored. A change of unit is always refused;
nothing is converted.

## Explicit feature identity

`patworks.io.FeatureSchema` is an ordinary fitted transformer. It learns
`Metadata.FeatureNames`, `XAxis`, `XAxisUnits` and optional `FeatureUnits`
from calibration (a `SpectralData` passes its axis and units). Names or axis
coordinates are required; the fields learned at fit must also be present at
prediction. Names and coordinates must be unique. Unit strings must match;
no unit conversion is guessed.

For a matrix with your own metadata:

<!-- not run: template for your own data -->
```matlab
metadata = struct('FeatureNames',["bandA" "bandB" "bandC"], ...
    'XAxis',[900 1000 1100],'XAxisUnits',"nm");
schema = patworks.io.FeatureSchema(Alignment="reorder");
schema = schema.fit(Xcal,Metadata=metadata);
Xaligned = schema.transform(Xnew,Metadata=incomingMetadata);
canonicalMetadata = schema.transformMetadata(incomingMetadata);
```

`Alignment="reorder"` restores calibration order using names, or unique
coordinates if calibration had no names. It rejects missing or unknown
variables rather than inserting values. `AxisTolerance=0` requires exact
coordinate agreement; a positive tolerance is absolute in the axis units. A
tolerance spanning neighbouring coordinates is rejected as ambiguous.
Reordering does not interpolate measurements.

## Learned reference registration

For local peak displacements, use the anchor-based
`PiecewiseSpectralRegistration` ([Preprocessing](PREPROCESSING.md)).

`patworks.adaptation.SpectralRegistration` estimates one bounded constant
shift for each spectrum relative to a fixed reference. Calibration learns
the mean reference, or accepts an explicit reference. Metadata provides a
strictly increasing or decreasing physical `XAxis` and its `XAxisUnits`.
Nonuniform grids are accepted. Predictions must retain that input grid and
unit string; use a separate explicit resampling/conversion step when needed.

<!-- not run: template for your own data -->
```matlab
registration = patworks.adaptation.SpectralRegistration(MaxShift=.8);
registration = registration.fit(Xcal,Metadata=spectralMetadata);
[Xregistered,diagnostics] = registration.register( ...
    Xnew,Metadata=spectralMetadata);
registeredMetadata = registration.transformMetadata(spectralMetadata);
```

The shift search compares centered, unit-norm profiles, reducing sensitivity
to constant offsets and positive intensity gains. A coarse bounded grid
brackets scalar refinement; `SearchPoints` and `ShiftTolerance` govern this
search. Output intensities preserve input units. A positive reported shift
samples the incoming spectrum at `OutputAxis + shift`. `Shifts` is in physical
axis units; `Objective` and `AtBoundary` make fit quality/range limitations
inspectable. Constant profiles are explicitly unsupported.

All channels lacking support under the full allowed shift range are cropped
at calibration. Prediction never extrapolates or fills edge values, and
`transformMetadata` records the retained physical coordinates and labels.
This changes output width and should precede downstream model fitting.
Held-out spectra do not update the reference, target axis or search bounds.
The model is a MATLAB value and supports ordinary MAT persistence.

This method estimates constant shifts, not local warping or independent peak
deformations; use `PiecewiseSpectralRegistration` for those.

## Import spectra from files

<!-- not run: template for your own data -->
```matlab
data = patworks.io.importSpectra("spectra.csv");
spc = patworks.io.importSpectra("spectrum.spc");
```

Tables whose column names include numbers are read as tidy tables
(`readTable`: numeric names become the axis, other columns sample metadata);
other numeric CSV/TSV/text tables retain their variable names and reject
nonnumeric columns. Native JCAMP-DX, SPC, OPUS and MRSpectra readers preserve their documented axes,
sample identities and source positions. `MissingVariables` controls nonfinite
binary-variable handling. Explicit metadata can overlay known physical
coordinates/units; apart from numeric tidy-table headers, the importer does
not infer physical meaning from a header.
The result includes `X`, `Metadata`, `Rows`, `Columns` and source hashes.

Unknown formats fail explicitly and do not invoke an interactive import
chooser. `Method` can select a supported binary layout for an unconventional
extension. The retired `Engine="plstoolbox"` route raises `patworks:io:NativeOnly`.
Read [DATA.md](DATA.md) for bounded supported variants;
no external reader or DataSet implementation is required.

## Model report

<!-- not run: template for your own data -->
```matlab
report = patworks.validation.writeModelReport(fittedModel,Xcal,ycal, ...
    XTest=Xtest,YTest=ytest,OutputFolder="validation_report", ...
    Title="Calibration and independent test", ...
    Provenance=struct('Dataset',"measurement campaign A", ...
        'Split',"batch holdout"));
```

The report uses the fitted PLS model or pipeline as it is (it never refits)
and writes:

- HTML with escaped user text and relative image links.
- JSON with actual split/response RMSE, MAE, bias, predictive R2, sample
  counts, supplied provenance and an explicitly supplied or pipeline-retained
  feature schema.
- PNG observed-versus-predicted plots and component inner relations using
  the new [score definitions](DIAGNOSTICS.md#inner-relation-scores). Inner-relation lines
  are fitted on calibration only and then applied to held-out scores.
- A readable model description and its SHA256. The description fingerprints
  public fitted numerical factors and preprocessing step types; it is not
  complete model serialization. Raw matrices and fitted model objects are
  not exported.

`MaxPlotComponents=6` limits the inner-relation overview by default and the
summary records the components actually shown. Metrics use every supplied
response. These are descriptive calibration/held-out results, not an
automatically nested validation or calibrated uncertainty claim.

`OutputFolder` must be new or empty. The function does not overwrite or
age-delete existing reports, open a browser, automate Office or save a
permanent MATLAB path. Only figures it creates are closed. The caller's
folder and original random-stream handle/state are restored, including
error cleanup.

## Export a fitted model to Python or Java

Use `patworks.io.exportModel(fitted, "beer_model.py")` or
`patworks.io.exportModel(fitted, "BeerModel.java")` with a new filename.
The Java class name must begin with a capital letter. Both files store the
fitted parameters. Treat them as part of the calibration.

The exporter supports double-precision PLS, PCR, multiple linear regression,
PCA, SVR, LS-SVM and SVM-DA. A fitted FeatureSchema can lead the pipeline.
Unsupported stages stop the export. For optional latent diagnostics, supply
the original calibration rows. Prediction intervals are outside the
exported interface.

Check `info.RequiredMetadata`, `info.Alignment` and `info.Operation` in the
returned struct. A schema-aware Python file expects `predict(row, metadata)`
or `predict_many(rows, metadata)`. Pass a dictionary using the same field
names as MATLAB. For Java use the generated nested
`BeerModel.Metadata(featureNames, xAxis, xAxisUnits, featureUnits)` constructor
with string arrays, a double array, a string and a string array respectively.
Use `null` for absent optional fields. Then call `BeerModel.predict(row, meta)`
or `BeerModel.predictMany(rows, meta)`. PCA exposes `transform` instead.
Models without a schema take numeric rows alone, in the original order.

> **Confidentiality.** An export is the calibration in plain text. Every
> fitted parameter is written as numbers: loadings and coefficients,
> centring and scaling vectors, reference spectra (MSC, EMSC, EISC, PQN),
> fitted baselines and, with `CalibrationX`, aggregate calibration limits.
> These reveal the mean and spread of the calibration spectra. A bundle
> also contains the probe rows and their MATLAB outputs. A nonlinear SVR or
> SVM-DA stores its support vectors and a nonlinear LS-SVM every training
> spectrum (standardized), that is, individual training rows; such an export
> is refused unless you pass `AllowTrainingData=true`, and
> `info.SVM.DataIncluded` records what was written. Use synthetic or
> approved probes and share an export only with recipients who may see the
> calibration data.

PATworks needs neither Python nor Java: export only writes source text. The
generated Python needs a standard Python 3 and nothing else; the Java needs a
JDK 8 or later. The CI suite (`PortableExportRuntimeTest`) runs the generated
Python and Java verifiers of one fitted case per exportable class against
the MATLAB references on every push, with Python 3.12 and a JDK 17
(`--release 8`). Older Python 3 versions are not run on CI. Overflow (for
example `10^-v` of a very negative absorbance) raises the same `ValueError`
in Python as any other nonfinite input, matching Java's
`IllegalArgumentException`.

When order changes, pass the labels, axis, per-column units and values in
their actual incoming order. Reordering works only when the fitted schema
permits it. Metadata checks cannot detect a file whose values have moved
under stale column labels. Verify the instrument export with a known sample
before depending on a new reader.

## Check a deployment on the receiving computer

Use `patworks.io.exportBundle` to send standalone Python and Java source
with a set of predictions obtained from the fitted MATLAB object. Keep a
unique ModelID in the calibration record. Choose synthetic or approved
probe rows covering the working range. The folder contains those rows,
their predicted values, model parameters and any fitted channel metadata.
It can be used without the original reference responses or MATLAB.

```matlab
k = (1:30)';
X = sin(k*(1:4)/5) + cos(k/7);
meta = struct("XAxis",900:10:930,"XAxisUnits","nm");
pipe = patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
    patworks.regression.PLS(NumComponents=2)});
fitted = fit(pipe,X,k/10,Metadata=meta);
probe = [0.2 0.4 0.3 0.5; 0.6 0.7 0.8 0.9];
dest = string(tempname);
info = patworks.io.exportBundle(fitted,dest,probe,Metadata=meta,ModelID="demo-01");
disp(dest)
disp(info.Checks)
```

Open the new folder on the receiving computer. Confirm the sender and
ModelID before running code. For Python run `python -I -B verify.py`. For
Java run `javac Calibration.java Verify.java`, then `java -cp . Verify`.
Both programs read the same checks. A failure returns a nonzero exit code.
A numerical failure names the first row and output, both values and the
error limit. Set the tolerance in the export call. By default the allowed
absolute difference is `1e-10 + 1e-10 * abs(MATLAB output)`.

A schema adds two checks when there are at least two channels. One changes
units or removes a required field. The other reverses the channels and
their header together. The receiving program must follow the fitted
alignment rule. For positional input, verify channel identity upstream.

A successful check establishes numerical agreement on the probe rows.
Evaluate accuracy on independent samples and confirm that the instrument
reader preserves the correspondence between measurements and labels.
Treat the manifest as a record. It provides no signature or authentication.

## Transfer a raw spectrum and inspect its applicability

Use the fitted pipeline as the export input. A standalone regressor trained
on a preprocessed matrix has no record of how that matrix was produced.
A fitted pipeline carries the input order, preprocessing and selected
variables into each prediction. Supply the entire instrument row in its
original units. A second round of preprocessing would change the prediction.

```matlab
i = (1:60)';
t = linspace(-1,1,71);
X = 2+cos(5*t)+sin(i/6).*exp(-10*(t-.3).^2)+cos(i/4).*exp(-12*(t+.5).^2) ...
    +0.01*cos(i*(1:71));
Y = [sin(i/6) cos(i/4)];
meta = struct("XAxis",900:970,"XAxisUnits","nm","FeatureNames","nm_"+(900:970));
pipe = patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
    patworks.preprocessing.MSC(), ...
    patworks.preprocessing.SavGol(Window=9,PolyOrder=3,Derivative=1,PaddingMode="interp"), ...
    patworks.preprocessing.RangeSelector(Ranges=[900 927;940 970]), ...
    patworks.regression.PLS(NumComponents=2,Scale=true)});
fitted = fit(pipe,X(1:50,:),Y(1:50,:),Metadata=meta);
folder = string(tempname);
info = patworks.io.exportBundle(fitted,folder,X(51:60,:),Metadata=meta, ...
    CalibrationX=X(1:50,:),CalibrationMetadata=meta,ModelID="spectrum-01");
disp(info.Domain)
disp(folder)
```

On the receiving computer, use the live header from the same measurement
as the values. The exported model needs 71 channels. It first aligns the
header, then uses fitted scatter correction, differentiates, retains the
two wavelength ranges and applies the scaled PLS model.

```python
import Calibration
result = Calibration.assess(raw_spectrum, instrument_metadata)
print(result["output"])
if result["outside_domain"]:
    print(result["t2_flag"], result["q_flag"], result["leverage_flag"])
```

```java
Calibration.Assessment result = Calibration.assess(rawSpectrum, metadata);
if (result.outsideDomain) {
    System.out.println("Review this spectrum before using the prediction.");
}
```

Use `CalibrationX` for pipelines ending in PLS, PCA or PCR. Supply every
original raw fitting row in training order. The exporter checks the
recomputed latent scores against the fitted scores. Keep the NaN of the
raw rows when the pipeline starts with a `FittedImputer`; the fitted
imputer fills them. For a bare `MissingX="em"` model the NaN must sit
exactly where fit imputed them, and the exporter completes them with
`ImputedValues`. Any other NaN in `CalibrationX` raises
`patworks:io:ExportCalibrationMissing`. This catches many
mix-ups, but scores alone cannot authenticate spectra. For a fitted
FeatureSchema provide `CalibrationMetadata` in the calibration order and
`Metadata` in the probe order. `Confidence` (0.95 by default) applies to all
three limits and `LimitMethod` chooses the rule of the T² and Q limits (see
below). The verification rows never set limits.

| Check | Interpretation when high | Definition |
|---|---|---|
| Hotelling T² | Extreme score position | Sum of squared raw scores divided by fitted score variances, before PCA whitening |
| Q residual | Spectral structure the retained factors cannot reconstruct | Squared reconstruction error in the final estimator's input space |
| Leverage | Unusual position relative to the calibration sample centre | Intercept contribution 1/N plus squared centred score distance using the calibration SVD |

The three limits are separate checks. In PCR without an
intercept the score distance uses the fitted zero origin. Leverage still
uses centred scores. A value strictly above any bound triggers review.
A percentile limit is a quantile of the calibration distances, so a
calibration spectrum can lie exactly on it (always possible for leverage,
for T² and Q with `LimitMethod="percentile"`). Its flag may then differ
between MATLAB, Python and Java by rounding; compare the distance with the
limit before treating such a difference as a fault. New spectra practically
never tie.
The combined flag has no guaranteed false-alarm rate. Inspect the raw
spectrum and the instrument before accepting or rejecting a result. A
removed wavelength, a baseline removed by preprocessing or an earlier
PCA projection can hide a change. Check instrument health separately.

### Choose the T² and Q limits

| `LimitMethod` | T² limit | Q limit | Same flags as MATLAB for a new spectrum |
|---|---|---|---|
| `"parametric"` (default) | F prediction limit (`HotellingT2`, `PredictionLimit`) | Jackson-Mudholkar limit (`QResiduals`) | Yes, for a complete spectrum: `sampleDiagnostics`, the Predict and Diagnostics windows (PLS, PCR); `HotellingT2` and `QResiduals` (PCA) |
| `"percentile"` | Percentile of the calibration T² | Percentile of the calibration Q | No |

The windows and `sampleDiagnostics` give no T² or Q flag when a row has NaN,
and the two detectors refuse such calibration rows. For a model calibrated
with gaps the exported limits are those of the filled calibration rows, and
behind a `FittedImputer` `assess` fills a new spectrum before judging it. To
compare in MATLAB, fill the rows first.

The T² and Q distances are the same with both rules and equal MATLAB's; only
the limits differ. The leverage limit is a calibration percentile with both
rules, so `outside_domain` can be true for a spectrum that passes T² and Q.
Both rules need `CalibrationX`: the Q limit comes from the calibration
residuals and the leverage limit from the calibration scores.
`disp(info.Domain)` shows `LimitMethod`, the three limits and the rule of
each (`T2LimitRule`, `QLimitRule`, `LeverageLimitRule`). The source, its
constants `LIMIT_METHOD` and `CONFIDENCE`, and `manifest.json` carry the same
record. `verify.py` and `Verify.java` check that the source has the rule,
confidence and limits it was exported with; they do not read `manifest.json`.

```matlab
i = (1:24)';
X = 1+sin(i/3)*cos((1:12)/3)+.5*cos(1.7*i)*sin((1:12)/4)+.05*sin(i*(1:12));
fitted = fit(patworks.regression.PLS(NumComponents=2),X,sin(i/3));
file = string(tempname)+".py";
info = patworks.io.exportModel(fitted,file,CalibrationX=X);   % LimitMethod="parametric"
disp(info.Domain)
```

A parametric limit can be undefined: no residual variation is left in the
calibration rows (as many components as the data have directions), or a PCR
has `FitIntercept=false` and its scores are not centred. The export then
stops with `patworks:io:ExportLimit`. It never writes a limit that would
accept every spectrum. Fit fewer components or, for the PCR, refit with an
intercept or export it with `LimitMethod="percentile"`.

The calibration spectra shaped the model and therefore lie closer to it
than new spectra do, so with few of them the percentiles are too tight for
new samples, above all for Q. In a simulation of new spectra from the
calibration population (100 channels, 3 components, 95 % limits, 300 runs):

| Calibration spectra | T² flags: percentile / F | Q flags: percentile / Jackson-Mudholkar |
|---|---|---|
| 20 | 19 % / 5 % | 81 % / 20 % |
| 30 | 13 % / 5 % | 60 % / 11 % |
| 60 | 9 % / 5 % | 28 % / 5 % |
| 200 | 6 % / 5 % | 10 % / 4 % |

The direction depends on the data. In this simulation, with normally
distributed scores and noise, the percentiles flag more new spectra; when the
calibration distances have a long tail they can flag fewer. On the bundled
beer data (40 calibration and 20 test spectra, SNV and PCR with 3 components,
95 %) the T² percentile (11.2) flags none of the test spectra and the F limit
(9.27) one, while the Q percentile flags six and the Jackson-Mudholkar limit
four. The exported `t2`, `q` and the matching `*_limit` are returned with the
flags, so a receiving system can apply limits of its own.
[Diagnostics](DIAGNOSTICS.md#which-limit-each-tool-uses) lists the limit of
every tool.

Without `CalibrationX`, the exported model exposes its ordinary prediction
or transform operation. It makes no claim about applicability. A request
for unsupported diagnostics raises an error. For deployment decisions,
prefer the combined `assess` call. It preprocesses a spectrum once and
returns both the output and all three diagnostics.

## Support vector models

Export fitted epsilon-SVR, nu-SVR, LS-SVM or SVM-DA. The fitted kernel
scale, centring, support vectors, intercepts and response transformations
travel with the file. Linear machines export weights. Nonlinear SVR and
SVM-DA expose standardized support vectors. Nonlinear LS-SVM exposes
**all standardized training spectra**. These exports need
`AllowTrainingData=true` (otherwise `patworks:io:TrainingDataExport`).
Review `info.SVM.DataIncluded` and obtain any necessary permission before
sharing a file.

SVR and LS-SVM provide `predict`. SVM-DA provides `classify` for the
winning text label and `decision` for the ordered class scores. The
manifest lists `SVM.Classes`. Numeric labels use text representations.
Pairwise votes and the bounded tie contribution follow the fitted model.
Scores do not represent class probabilities. A nonconverged solver blocks
export. T², Q and score leverage apply only to supported latent models.

## Which fitted preprocessing steps transfer?

Use a leading FeatureSchema to enforce wavelength identity. Selection uses
the fitted support mask. The exporter never fits a replacement transform.
Pass finite, dense double rows as bundle probes. Missing measurements in
deployed numeric rows require a supported leading imputer; then NaN in a
probe marks a missing channel and the verifiers check how it is filled.
`Inf` is never a missing value: the generated code refuses it on input, and
the bundle of such a pipeline holds rows with `Inf` that every generated
operation must refuse (`nonfinite.tsv`).

### Deploying a model fitted to data with gaps

The generated code has no TSR or PMP. A `MissingX="em"` PLS or PCA
predicts incomplete rows by TSR in MATLAB, but its export rejects any NaN
(Python `ValueError`, Java `IllegalArgumentException`). To carry gap
handling into production, fit a pipeline whose first step, after an
optional `FeatureSchema`, is a mean, median or constant `FittedImputer`,
and validate that pipeline. An imputer anywhere else is refused, and so is
a `PCAImputer`, which fills new rows by TSR.

A `MissingX="em"` stage whose imputation stopped at `MaxIterations`
(`Converged=false`, also for a model loaded from a PATworks 1.1.0 file) is
refused with `patworks:io:NonconvergedEM`, as `gridSearch` refuses such a
candidate. `AllowNonconvergedEM=true` exports it anyway. The export
report, `info.EM` and `manifest.json` list every EM stage with `Converged`,
`TerminationReason`, `NumIterations` and `LastRelativeChange`.

| Family | Available fitted classes | Conditions |
|---|---|---|
| Channel selection | RangeSelector, IndexSelector and the nine native feature selectors | Nonempty fitted masks, in the fitted order |
| Scaling | MeanCenter, StandardScaler, MinMaxScaler, BlockScaler, ParetoScaler, VastScaler, PoissonScaler, GroupCenter, FeatureModeScaler | GroupCenter requires centroid mode. Within-group centring needs the row's group label. |
| Normalization | SNV, SubsetSNV, CenteredVectorNormalizer, RangeNormalizer, VectorNormalizer, RNV, VSN, PQN, PeakNormalizer, BandNormalizer | A flat interval may reject a row or produce zeros according to the fitted policy; flat means constant up to rounding, by the same rule in MATLAB, Python and Java. |
| Scatter and nuisance correction | MSC, EMSC, EISC, EPO, DirectOrthogonalization, OPLSFilter, OSC, GLSW, OPLEC | Use the original reference and learned weights. Flat spectra, unresolved scatter slopes and nonpositive path lengths fail (MATLAB warns and returns NaN rows for MSC and EMSC). |
| Smoothing and derivatives | SavGol, MeanFilter, MedianFilter, ModifiedSincFilter, GaussianSmoother, LOWESSSmoother, WhittakerFilter, PSplineSmoother, NorrisWilliamsDerivative, SIMCADerivative | Filters run along channels. Use cropped SIMCA, nonrobust LOWESS and a fixed or calibration-selected smoothing penalty. |
| Baselines | ConstantBaseline, LinearBaseline, PolynomialBaseline, ReferenceBaseline, RubberbandBaseline, SplineBaseline, SNIPBaseline, TopHatBaseline, IModPolyBaseline, BackgroundFit, AirPLS, ArPLS, AsLS | Use the banded solver for reweighted methods. BackgroundFit requires one background, polynomial or no baseline, and asymmetry strictly between zero and one. |
| Signal processing | NonNegativeClip, IntensityConverter, HampelFilter, WaveletDenoiser, FittedImputer, SpectralBandFeatures | Fit the imputer first (after an optional FeatureSchema) with mean, median or constant replacement. Only NaN marks a missing measurement. For band features supply a leading FeatureSchema with the fitted axis. |

For a new BEADS pipeline use `patworks.preprocessing.BEADS(Solver="pcg")`.
It works in signal coordinates with a banded preconditioner and checks
the residual of every iterative solve. The original solver remains the
default for compatibility. Its low-cutoff results can be unstable and
export is blocked. Changing the solver requires a new fit and validation.

Retain the original MATLAB pipeline for spectrum-specific smoothing searches,
robust LOWESS, group-dependent centring, interpolating imputers, unsupported
background configurations and sample-axis filters. No unsupported step is
dropped. Test the actual combination on the receiving computer, including
flat, low-signal and unusual spectra. Data-dependent corrections can change
branch near a cutoff. Fixed dense operators can produce large files for wide spectra.

## See also

- [Data](DATA.md): `SpectralData`, file readers and a `FeatureSchema`-first
  pipeline.
- [Calibration transfer](CALIBRATION_TRANSFER.md): moving a model to another
  instrument (DS, PDS, SST).
- [Reports](REPORTS.md) and [PAT development workflow](PAT_DEVELOPMENT_WORKFLOW.md).
- Demo: `demoHandoffExpansion` ([examples](../examples/README.md)).
