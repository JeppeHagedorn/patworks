# Choosing and validating preprocessing

Preprocessing removes variation that has nothing to do with the analyte
(scatter, baselines, noise, dilution, instrument offsets) while keeping the
variation that does. A correction can make spectra look tidy and still remove
signal, so the choice is made by cross-validated prediction error, not by eye.
The rule that matters most: **anything that learns from data (a reference
spectrum, column means, scale factors, weights, an orthogonal filter) is fitted
inside the training folds only**. Put the steps in a `patworks.Pipeline` and
give the unfitted pipeline to `crossValidate` or a search; every fold then
fits its own statistics.

## Which one do I use?

| Problem in the spectra | Method | Use it when | Call |
| --- | --- | --- | --- |
| Multiplicative scatter and offset (particle size, path length) | SNV | Default first try; works on each spectrum alone | `preprocessing.SNV()` |
| | MSC | Scatter relative to a calibration mean (or median) spectrum | `preprocessing.MSC(Method="mean")` |
| | EMSC | MSC plus a polynomial baseline and known interferents | `preprocessing.EMSC(Order=2, Interferences=K)` |
| | RNV, SubsetSNV | SNV is pulled by strong peaks or an uninformative region | `preprocessing.RNV(Percentile=25)`, `SubsetSNV(Variables=idx)` |
| | VSN | Normalize only on variables that behave like scatter, learned from calibration | `preprocessing.VSN(NumParameters=2)` |
| Offset and slope | Derivative | Simple, robust baseline removal; amplifies noise | `preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)` |
| | Norris-Williams, SIMCA derivative | Gap-segment or short quadratic derivatives | `NorrisWilliamsDerivative(...)`, `SIMCADerivative()` |
| Curved baseline | AsLS, ArPLS, AirPLS | Smooth baselines under positive peaks (Raman, fluorescence background) | `preprocessing.AsLS(Lambda=1e5, Asymmetry=0.01)` |
| | Polynomial, linear, constant, spline, rubberband, reference | A baseline of known shape or anchor points | `PolynomialBaseline(Order=2)`, `RubberbandBaseline()`, ... |
| Noise | Savitzky-Golay, Whittaker | Smoothing that keeps peak shape | `SavGol(Window=11, PolyOrder=2)`, `WhittakerFilter(Lambda=1e3)` |
| | Mean, median, modified sinc | Simple moving filters | `MeanFilter`, `MedianFilter`, `ModifiedSincFilter` |
| Isolated spikes (cosmic rays) | Hampel filter | Single-channel outliers in otherwise smooth spectra | `preprocessing.HampelFilter(Window=7)` |
| Missing channels (NaN) | Interpolation along the axis | A few dead or removed channels; learns nothing from other samples | `FittedImputer(Strategy="interpolate")` |
| Dilution or overall intensity | PQN | Samples differ by an unknown overall dilution | `preprocessing.PQN(Variables=idx)` |
| | Band, peak, vector, range normalizers | Normalize to an internal standard band, a point, the norm or the range | `BandNormalizer(Start=a, End=b)`, `PeakNormalizer(Point=x)`, `VectorNormalizer` |
| Columns on different scales | Mean centering | Almost always before PLS/PCA on spectra | `preprocessing.MeanCenter()` |
| | Autoscaling, Pareto, VAST, range, robust | Variables in different units, or small variables that matter | `StandardScaler`, `ParetoScaler`, `VastScaler(Center=..., Scaling=...)` |
| | Poisson scaling | Count data whose noise grows with the square root of the signal | `PoissonScaler(OffsetPercent=3)` |
| | Block scaling | Several instruments or regions should weigh equally | `BlockScaler(VariableGroups=g)` |
| Known instrument or site offsets | Group centering | The group is known when the spectrum is measured | `GroupCenter(Mode="within")` |
| Variation unrelated to the response | OSC, OPLS filter, DO | Remove the largest Y-orthogonal variation | `OSC(NumComponents=1)`, `OPLSFilter(NumComponents=1)` |
| | EPO, GLSW | Remove a measured nuisance (temperature, instrument) | `EPO(NumComponents=2)`, `GLSW(Alpha=0.02)` |
| An uninformative region | Range or index selection | Drop opaque, saturated or empty regions | `RangeSelector(Start=a, End=b)`, `d.window(a, b)` |
| Peaks shift between spectra | Piecewise registration | Known reference peaks move by a few channels | `adaptation.PiecewiseSpectralRegistration(AnchorWindows=W)` |
| You want a few interpretable numbers | Band features | Area, height or position of named bands | `preprocessing.SpectralBandFeatures(Bands=B)` |

All classes are in `patworks.preprocessing` unless named otherwise, and all run
in base MATLAB.

## Worked example

Beer extract from Vis/NIR spectra. Above 1330 nm water absorbs nearly all
light, so the example keeps 400–1328 nm.

```matlab
d = patworks.datasets.load("beer");
cal  = d.role("calibration").window(400, 1328);
test = d.role("test").window(400, 1328);

% 1. What does each step do?
sg = patworks.preprocessing.SavGol(Window=11, PolyOrder=2);
mc = patworks.preprocessing.MeanCenter();
snv = patworks.preprocessing.SNV();
pipe = fit(patworks.Pipeline({snv, sg, mc, ...
    patworks.regression.PLS(NumComponents=4, Scale=false)}), cal);
patworks.plot.preprocessing(pipe, cal, ColorBy="y");

% 2. Which recipe predicts best? Cross-validation inside the calibration set decides.
recipes = struct('Name', {"SG", "SNV + SG", "MSC + SG", "EMSC + SG", "SG 1st derivative"}, ...
    'Steps', {{sg, mc}, {snv, sg, mc}, {patworks.preprocessing.MSC(), sg, mc}, ...
    {patworks.preprocessing.EMSC(Order=2), sg, mc}, ...
    {patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1), mc}});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=7101);
search = patworks.modelSelection.plsPathSearch(@(r) patworks.Pipeline(r.Steps), recipes, ...
    1:6, cal, Splits=splits, ModelOptions=struct('Scale', false));
patworks.plot.candidates(search, cal, Labels=[recipes.Name]);

% 3. Test the chosen recipe once.
patworks.plot.predicted(search.BestEstimator, cal, test);
```

`plot.preprocessing` draws one figure per stage (raw, after SNV, after
smoothing, after centering), coloured by extract: look for whether the
extract ordering survives each step. `plot.candidates` draws one RMSECV curve
per recipe against the number of LVs and rings the chosen one. Differences of
a few hundredths of a % Plato between recipes are within the noise of a
40-sample cross-validation; the minimum is also slightly optimistic because it
was selected from many candidates. Use the test set once, after the choice.

## Look at what a step does

```matlab
patworks.plot.preprocessing(pipe, cal, Steps=1);       % after step 1 only
[Xt, fitted] = patworks.preprocessing.SNV().fitTransform(cal);   % SpectralData out
patworks.plot.spectra(Xt, ColorBy="y", YLabel="SNV intensity");
```

`transformThrough` on a fitted pipeline returns the output (and metadata) after
any step. Row-wise corrections (SNV, RNV, derivatives, smoothing, baselines)
learn nothing; MSC, EMSC, VSN, PQN, every column scaler and every
orthogonal filter learn from the rows they are fitted on.

## Compare recipes without leakage

- Declare the candidate recipes before you look at any result.
- Use the same splits for every recipe (`Splits=`), split by batch or specimen
  when replicates exist, and let the search refit each recipe per fold.
- `plsPathSearch` evaluates every recipe for 1 to max LVs in one pass; use
  `screenPLS` to cross many stages (smoothing × scatter × scaling × variable
  sets) and `nestedValidate` to report the error of the whole selection
  procedure. See [Model selection](MODEL_SELECTION.md) and
  [Validation](VALIDATION.md).
- Never fit a correction on all data and then cross-validate the model: the
  held-out spectra have then already shaped the reference or the scale.

## Center and scale variables

Choose the direction before the divisor. Column (variable) scaling across
samples changes how much each wavelength counts; unit variance gives small,
noisy variables as much weight as strong bands. Row (spectrum) normalization
removes overall intensity, which can itself be the signal. For spectra the
usual choice is mean centering only, which is what `PLS` does by default
(`Scale=false`); pass `Scale=true` only to autoscale inside the model.

```matlab
robust = patworks.preprocessing.VastScaler(Center="median", Scaling="mad");
fitted = robust.fit(cal);
[fitted.CenterValues(1:3); fitted.Scale(1:3)]
```

## Correct dilution: PQN and Poisson scaling

```matlab
pqn = patworks.preprocessing.PQN(Variables=20:180).fit(Xcal);
dilution = pqn.dilutionFactors(Xnew);
Xcorrected = pqn.transform(Xnew);

poisson = patworks.preprocessing.PoissonScaler(OffsetPercent=3).fit(Xcal);
Xscaled = poisson.transform(Xnew);
```

PQN divides each spectrum by the median ratio to a reference spectrum, so a
pure dilution gives the same corrected spectrum whatever its amplitude. It is
meaningful only when most of the chosen bands follow the shared dilution.
Poisson scaling divides each variable by the square root of its calibration
mean signal, for counts whose noise SD grows with √signal.

## Blocks, known groups and tensor modes

| Situation | Call and what it does |
| --- | --- |
| Several instruments or regions | `BlockScaler(VariableGroups=blockPerColumn)` gives each block total sample variance one; `WithMean=false` keeps offsets |
| Known instrument, site or acquisition group | `GroupCenter(Mode="within")` subtracts the fitted mean of each sample's group; groups come from `Metadata.GroupLabels` at fit and transform |
| Unequal calibration groups | `GroupCenter(Mode="centroid")` subtracts the equal-weight mean of group means from every row; group IDs are needed only to fit |
| Centre each spectrum | `FeatureModeScaler(Center="mean")` (or `"median"`); `CenteredVectorNormalizer` centers and then normalizes |
| Excitation, emission or time modes | `FeatureModeScaler(FeatureShape=[J K], Mode=2, Scaling="rms", Center="mean")` |

In cross-validation pass row-aligned group labels with
`SampleMetadata=struct('GroupLabels', instrumentID(:))`; PATworks slices them
for each fold. A group used for centering must be known at measurement time.
Using the response class as the group leaks the answer. Groups that define the
folds and groups that give preprocessing context are different things.

## Inspect normalization scan by scan

```matlab
step = fit(patworks.preprocessing.SNV(), cal);
[r, Y] = patworks.preprocessing.normalizationReport(step, test.X, ...
    Metadata=test.metadata(), ScanIDs=string(test.SampleID));
r.Scans(r.Scans.NeedsReview, ["OriginalRow", "ScanID", "Divisor", "Reason"])
```

`normalizationReport` takes a **fitted** row normalizer (or a fitted pipeline
with `Step=k`) and the spectra that enter it, as a plain matrix (pass the axis
with `Metadata=`). For every scan it returns the
measured and the applied divisor, the bands used to estimate it, and a review
flag with its reason; the second output is the corrected spectra in the input
order. Flag divisors outside an independently established range with
`AbsDivisorLimits=[low high]`. A flagged scan is a prompt to look at the
spectrum and its acquisition record; a scan the method rejects should not be
passed to a model as a valid observation.

## Remove spikes

```matlab
filter = fit(patworks.preprocessing.HampelFilter(Window=7, MinDeviation=0.02), Xcal);
[corrected, info] = filter.despike(Xnew);
find(info.Replaced(1, :))          % channels replaced in the first spectrum
```

Choose the window (in channels) and the intensity floor so that narrow genuine
peaks survive. `Replaced`, `LocalMedian` and `RobustSigma` show the evidence
for each replacement.

## Missing channels

```matlab
imputer = patworks.preprocessing.FittedImputer(Strategy="interpolate");
fitted = fit(imputer, Xcal);                                % learns nothing
filled = transform(fitted, Xnew, Metadata=struct('XAxis', wavelength));
```

Each `NaN` is replaced by linear interpolation between the nearest observed
channels of the same spectrum, along `Metadata.XAxis` (or the axis of a
`SpectralData`; else the axis seen at `fit`; else the channel index 1..p).
Gaps at either end take the nearest observed value (no extrapolation). The
axis may be decreasing or unevenly spaced. Because a spectrum is filled
from itself only, the step cannot leak information between calibration and
test samples. A spectrum with no observed value is an error
(`patworks:preprocessing:AllMissingRow`) unless `AllMissing="constant"`
fills it with `FillValue`. For a fitted PCA or PLS model, scoring the
incomplete spectrum directly with `MissingX="tsr"` uses the correlation
structure of the calibration data instead
([`MODELS.md`](MODELS.md#missing-values)).

## Align shifting peaks

```matlab
m = struct('XAxis', wavelength, 'XAxisUnits', "nm", 'FeatureUnits', "AU");
align = fit(patworks.adaptation.PiecewiseSpectralRegistration( ...
    AnchorWindows=[1023 1037; 1063 1077], AnchorNames=["A", "B"], ...
    MaxShift=2, MinProminence=0.15), Xcal, Metadata=m);
[aligned, info] = align.register(Xnew, Metadata=m);
info.AnchorStatus
patworks.plotting.plotSpectralRegistration(align, Xnew(1,:), Metadata=m);
```

Choose disjoint windows in increasing axis order, each with at least three
channels and one identifiable reference peak. A spectrum whose peak is
missing, ambiguous or shifted beyond `MaxShift` is returned as NaN (and stops
a pipeline) rather than guessed.

## Extract named band features

```matlab
extractor = patworks.preprocessing.SpectralBandFeatures(Bands=[1023 1037; 1063 1077], ...
    BandNames=["A", "B"], Measures=["area", "height", "position"]);
fitted = fit(extractor, Xcal, Metadata=m);
[features, info] = fitted.extract(Xnew, Metadata=m);
T = array2table(features, 'VariableNames', fitted.OutputNames);
```

## Details

### Conventions that change results

- **SNV** divides by the **population** SD (1/N). VSN's final step and the
  `"sample-std"` scaling of `VastScaler` use the **sample** SD (1/(N−1)).
- `StandardScaler` uses the **population** SD; `ParetoScaler` divides by a
  power (`P`) of the population SD; `MinMaxScaler` maps each column to a
  range; `MeanCenter` subtracts the calibration mean.
- A zero divisor in the column scalers becomes one (the variable is left
  unscaled); `UnitScaleMask` records where. Fitted `CenterValues` and `Scale`
  are exposed, and `inverseTransform` restores column units.
- Steps that take spectral positions (`RangeSelector`, `PeakNormalizer`,
  `BandNormalizer`, `ConstantBaseline`, `ReferenceBaseline`) read them as
  **axis values** when an axis is available: their `XAxis` option, or the
  axis of the data at fit (a `SpectralData`, or `Metadata.XAxis` routed by a
  `Pipeline`). Without an axis they are 1-based variable indices. Set
  `PositionUnits="index"` to give indices on `SpectralData`, or `PositionUnits="axis"` to
  require an axis (error `patworks:preprocessing:NoAxis`). With the default
  `PositionUnits="auto"` and no axis, a position beyond p+1 looks like an axis value
  and also raises `NoAxis`. Omitted positions always mean the documented
  variables (e.g. the first one), never an axis value.
- **The rule for `Start` and `End`.**

  | Units | Which variables | Notes |
  | --- | --- | --- |
  | Axis values | every variable whose axis value lies in `[min(Start,End), max(Start,End)]` — both ends included | the same in every step and in `SpectralData.window(low, high)`; ascending and descending (wavenumber) axes select the same variables; the order of `Start` and `End` does not matter |
  | Indices | as before: `RangeSelector`, `BandNormalizer` and `ReferenceBaseline` stop before `End` (Python slicing; `RangeSelector` counts a negative `End` from the end, `BandNormalizer` `End=-1` stops before the last variable, `ReferenceBaseline` `End=-1` runs through the last); `ConstantBaseline` includes `End` | kept unchanged so explicit index code gives the same result |

  A position (`Start`, `End`, `Point`) in axis units must lie on the axis, at
  most half an axis step beyond its first or last value; further out it raises
  `patworks:preprocessing:OutsideAxis` instead of being moved to the nearest
  end. This catches index-style code (`PeakNormalizer(Point=300)` on a
  400–2250 nm axis). A `Point` maps to the nearest variable. An axis interval
  that contains no variable is an error. `BandNormalizer(Aggregation="area")`
  integrates over increasing axis values, so a descending axis gives a
  positive area. `RangeSelector()` without `End` keeps the full spectrum
  (earlier versions dropped the last variable; pass `End=-1` with index
  positions for the old result).
- `PeakNormalizer` and `BandNormalizer` leave a spectrum unscaled (with a
  warning, `patworks:preprocessing:ZeroPeakFactor` / `ZeroBandFactor`) only when its
  divisor is zero up to round-off relative to that spectrum,
  `|f| <= p*eps(max|x|)` (times the band width for areas). Data on any scale,
  such as derivative spectra around 1e-5, are normalized as given.
  `ReferenceBaseline(ScaleReference=true)` uses the same relative test on
  the reference.

  ```matlab
  d = patworks.datasets.load("beer");
  cal = d.role("calibration");
  pipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
      patworks.preprocessing.RangeSelector(Start=1100, End=1700)});   % nm
  out = fitTransform(pipe, cal);
  ```

### Column scalers (`VastScaler`)

`VastScaler(Center=..., Scaling=...)` subtracts a fitted column location
(`"mean"`, `"median"` (default) or `"none"`) and divides by a fitted scale
computed on the original calibration intensities:

| `Scaling` | Divisor per column |
| --- | --- |
| `"none"` (default) | One (median centering only) |
| `"sample-std"` | Calibration SD, denominator *n* − 1; with mean centering, sample autoscaling |
| `"mad"` | Median absolute deviation from the calibration median, no normal-consistency factor |
| `"iqr"` | Third minus first quartile; quantiles interpolate linearly at sorted position 1 + (*n* − 1)*p* |
| `"range"` | Maximum minus minimum; with mean centering, classical range scaling |
| `"maxabs"`, `"rms"` | Maximum absolute value or root mean square of the uncentered column |
| `"level"`, `"vast"` | Calibration mean, or sample variance divided by the calibration mean; signed means keep their sign. A zero mean gives a divisor of one |
| `"log-decay"` | exp(−*t*/τ) with *t* evenly spaced from 0 to 1 in column order, τ = `DecayConstant` (default 0.3). Use `Center="none"` to compensate an exponential decay along the axis |

`"sample-std"` and `"vast"` need at least two training rows.

### Poisson scaling

By default column *j* is divided by √(|mean(*x_j*)| + offset), the mean taken
over the training rows and the offset `OffsetPercent` (default 3) % of the
largest absolute training mean; `OffsetPercent=0` removes the offset. Signed
data use the absolute mean. A zero divisor becomes one. This divides by a
learned statistic and keeps a linear intensity scale; it is not a pointwise
square-root or Anscombe transform. `Dimension="samples"` scales each spectrum by
its own absolute mean, with the offset learned on calibration; invert with
`s = fitted.scaleFactors(Xnew)` and `fitted.inverseTransform(Xscaled, RowFactors=s)`.

### Probabilistic quotient normalization

Each calibration spectrum is normalized to unit L1 sum on the selected bands
(`Variables`; `[]` = all), and the **variable-wise median** of these spectra
is the reference. A new spectrum is divided by the median of its quotients to
the reference (equivalently: L1-normalize it, divide by the median of the
normalized quotients, and keep the product of both divisors). Only the
selected bands estimate the factor; it is applied to the whole spectrum.
Reference bands at or below `RelativeTolerance` (default √eps) times the
largest selected reference intensity are excluded (`UsableVariables`).
`Reference` supplies an independent reference in original units;
`InitialNormalization="none"` learns or accepts a reference in raw units. An
empty support, a non-positive median quotient or a zero L1 sum is an error.
Invert with `fitted.inverseTransform(Xcorrected, dilution)`.

### Blocks, groups and feature modes

- `BlockScaler` divides every variable of a block by √(sum of the block's
  column sample variances); columns of one block need not be contiguous;
  empty `Groups` means one block.
- `GroupCenter`: an unseen group is an error by default;
  `UnseenGroup="centroid"` applies the equal-weight centroid instead.
  `PooledScale=true` also divides by √(pooled within-group sum of squares /
  (*n* − number of groups)); singleton groups add no degrees of freedom.
- `FeatureModeScaler` works on one declared feature mode of a dense
  sample × flattened-feature matrix in MATLAB column-major order (for a tensor
  with samples first, `reshape(cube, size(cube,1), [])`). The divisor per level
  of the chosen mode is pooled over training samples (`"rms"`, `"sample-std"`,
  `"poisson"` (√|level mean|) or `"none"`); centering along the mode is done
  within each sample, so one sample and a batch give the same result. Save
  `fiberCenters(Xnew)` before `inverseTransform` to restore units. Compose
  several to handle more modes.

### Normalization report

| Field | Meaning |
| --- | --- |
| `Scans.OriginalRow`, `ScanID` | Input row and identifier (default the row number) |
| `Scans.BandSet` | Key into `BandSets`; identical band selections share one entry; 0 = non-finite scan, nothing evaluated |
| `BandSets.Indices`, `Coordinates`, `FeatureNames`, `Weights` | Column indices actually used, their coordinates and names, and non-zero weights for weighted corrections |
| `Scans.RawDivisor` | Factor before any fallback: the lower-tail spread for RNV, the reference slope for MSC/EMSC |
| `Scans.Divisor` | Signed divisor actually applied; zero is kept when the transform divides by zero; NaN for rejected or zero-filled rows |
| `Scans.Action`, `NeedsReview`, `Reason` | Configured action, review flag and its explanation (zero or non-finite divisor, non-finite output, method-specific degeneracy, `AbsDivisorLimits`) |

Supported: point, band mean/area, vector norm, row min–max/maximum, centered
vector, PQN, sample-mode Poisson, SNV, subset SNV, RNV, MSC, EMSC and VSN.
Variable-wise scalers have one divisor per column and are not row
normalizations. `AbsDivisorLimits` endpoints are inclusive and only flag;
they never change the result (default `[0 Inf]`, built-in checks only).
Divisors have method-specific units, and an integrated band area changes with
the axis units: set limits in the representation of the fitted step. With
`Step=k` the preceding fitted steps are applied first and must accept the
batch. Centered vector normalization and VSN divide in two stages and report
`Amplitude` and `ScaledSpread`, whose product is the divisor (it can overflow
while the normalized spectrum is finite). A worked band example: a
baseline-corrected `BandNormalizer` area of 12 divides the spectrum by 12; a
band lying on a straight line has area zero, so the divisor falls back to one
and the scan is flagged. Inspect each CV fold with its own fitted pipeline.

### VSN (variable sorting for normalization)

Scatter and smooth baselines act on every variable; chemical variation acts
on some. VSN finds the variables that two spectra share up to scatter and
baseline, and normalizes on those.

1. Draw `NumCouples` random ordered pairs (*i*, *j*) of distinct calibration
   spectra.
2. For each pair, model *x_i* ≈ *a*·*x_j* + *c*₀ + *c*₁*t* + … + *c*_(K−2)*t*^(K−2),
   with *t* = `linspace(-1,1,p)` the variable position and *K* = `NumParameters`.
3. Repeat `NumIterations` minimal fits: pick *K* variables at random, solve the
   *K* × *K* system, count variables with absolute residual ≤ `Tolerance`.
   Singular systems (rcond ≤ 1e−12) are skipped. The first trial with the
   largest count gives the pair's inlier set.
4. A variable's inlier probability is its frequency in those sets over pairs
   with at least one full-rank trial. Weights are the squared probabilities.

| `NumParameters` | Effects |
| --- | --- |
| 1 | Multiplicative only |
| 2 (default) | Multiplicative and constant |
| 3 | Multiplicative and linear |
| 4 | Multiplicative and quadratic |
| 5 | Multiplicative and cubic |

Larger values are allowed with at least `max(2, NumParameters)` variables;
realistic spectra need many more variables than parameters.

- `Tolerance` is absolute, in the units of the spectra. `NumIterations` and
  `NumCouples` accept `"auto"`: `max(1, round(100*log10(p)))` and
  `max(1, round(200*log10(n)))`.
- `Tolerance="auto"` (default) tries `std(Xcal(:))*10.^(-4:2)`;
  `NumParameters="auto"` also tries `1:min(5,p)`. The candidate with the
  largest sample SD of the (unsquared) inlier probabilities wins; ties keep
  the first. This is an unsupervised heuristic, not a measure of predictive
  value: still compare VSN with other recipes by CV.
- Prediction: remove each spectrum's weighted least-squares polynomial
  (`K−1` terms; nothing for *K* = 1), then divide by `std(z.*w)`, the **sample**
  SD of the weighted residual over all variables. With unit weights and *K* = 2
  this is SNV with the sample SD. Each row is first divided by its largest
  absolute value to avoid overflow. New spectra never change the weights.
- `ZeroScale="error"` (default) rejects rows with zero or unresolved spread;
  `"zero"` maps them to zeros. Calibration errors (`patworks:scatter:...`):
  `VSNTooFewSamples`, `VSNTooFewVariables`, `VSNNoConsensus`,
  `VSNBaselineSupport`, `VSNMemoryLimit`.
- The polynomial uses variable position, not the physical axis: resample an
  irregular axis first if a polynomial in wavelength is intended.
- One `mrg32k3a` stream seeded by `Seed` drives the draws (substream 1
  for pairs, substream *c*+1 for pair *c*); the global random stream is never
  touched. Serial and parallel fits with the same seed give identical weights.
  `NJobs="auto"` uses Parallel Computing Toolbox only for large fits;
  `NJobs=1` is serial. `BatchSize` (64) minimal fits are evaluated together;
  `MaxMemoryMB` (128) bounds the planned workspace.
- Fitted state: `Weights`, `InlierProbability`, `PairIndices`,
  `NumParametersFitted`, `ToleranceFitted`, `Result` (settings, counts, valid
  and rejected trials, per-pair consensus sizes, the candidate grid in
  `Result.grid_search`) and `Execution`.

### Hampel filter

Each channel's window (length `Window`, in channels, including the channel
itself; shortened at the ends) gives a median and a MAD of the original
intensities. The robust scale is 1.4826022185 × MAD. A channel is replaced by
the local median when its absolute deviation is strictly greater than both
`Threshold` × scale and `MinDeviation`; with a zero MAD, `MinDeviation` is the
cutoff. Rows are processed independently.

### Piecewise registration

Fit learns the calibration mean as the reference (or takes `Reference` on the
same axis); each new spectrum is matched to these fixed positions on its own.
`Polarity="min"` looks for troughs; polarity and `MinProminence` (in
intensity units, evaluated within the window, so the window must include the
peak flanks) can be set per anchor. Peaks are refined by a three-point
quadratic on the physical grid and must lie within `MaxShift` of the
reference. A missing peak, a candidate outside the bound, a plateau or several
eligible peaks gives a recorded status, and `register` returns NaN for that
row while keeping the candidate positions. Between anchors the displacement is
interpolated linearly; outside them the nearest displacement is held. Rows are
sampled at `OutputAxis + displacement`; fit crops `MaxShift` from each edge so
all rows share one output grid. The axis direction and metadata are kept
(`transformMetadata`). Intensities are interpolated linearly; a wrong anchor
identity can distort local shape or area.

### Band features

Each band includes its physical endpoints (intensities interpolated from the
neighbouring channels) and needs at least one measured interior point. A
straight line between the endpoints is subtracted first by default. Area is
the **signed trapezoidal integral** in increasing axis order; height is the
maximum remaining intensity; position is the coordinate of that maximum (the
midpoint of a flat top). A flat band or separated equal maxima give NaN
position and `PeakDefined=false`; ties are judged within eight floating-point
spacings of the band's intensity scale. `AtEdge` marks maxima touching a band
edge. `transform` stops on an undefined requested position. Outputs follow
band order, then measure order; units carry forward (absorbance on an nm axis
gives AU·nm, AU and nm; unknown input units stay unspecified).

## References

- van den Berg RA, Hoefsloot HCJ, Westerhuis JA, Smilde AK, van der Werf MJ
  (2006). Centering, scaling, and transformations: improving the biological
  information content of metabolomics data. *BMC Genomics* 7:142.
  <https://doi.org/10.1186/1471-2164-7-142>
- Dieterle F, Ross A, Schlotterbeck G, Senn H (2006). Probabilistic quotient
  normalization as robust method to account for dilution of complex biological
  mixtures. *Anal. Chem.* 78:4281–4290. <https://doi.org/10.1021/ac051632c>
- Rabatel G, Marini F, Walczak B, Roger JM (2020). VSN: Variable sorting for
  normalization. *J. Chemometrics* 34(2):e3164. <https://doi.org/10.1002/cem.3164>
- Eigenvector Research. Poisson scaling (`poissonscale`) documentation.
  <https://www.software.eigenvector.com/docarchive/v79/poissonscale.html>

## See also

- [Getting started](GETTING_STARTED.md), [Data](DATA.md),
  [Model selection](MODEL_SELECTION.md), [Validation](VALIDATION.md),
  [Calibration transfer](CALIBRATION_TRANSFER.md) (GLSW, EPO, DS/PDS between
  instruments).
- Learn lessons `beerPreprocessing`, `beerPipelineScreening`,
  `cornGLSWFiltering` ([examples/learn](../examples/learn/README.md)).
- Demos ([examples](../examples/README.md)): `demoSNV`, `demoMSC`, `demoEMSC`,
  `demoRNV`, `demoVSN`, `demoSavGolSmoothing`, `demoSavGolDerivative`,
  `demoWhittaker`, `demoAsLs`, `demoArPls`, `demoAirPls`,
  `demoGeometricBaselines`, `demoScaling`, `demoOtherFilters`,
  `demoOrthogonalCorrection`, `demoLocalSpectralPreprocessing` (spikes,
  registration, band features), `demoPreprocessingWorkflow`.
