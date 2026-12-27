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

## Where to start

![Five questions, each adding candidate steps: spikes, scatter, baseline, noise, scaling; then screen the short list](figures/preprocessing-flowchart.svg)

The five questions narrow the methods below to a few candidates per stage.
Keep the candidates you cannot rule out by looking at the spectra, put each
question's candidates (and "skip") in one stage, and let
[`screenPLS`](MODEL_SELECTION.md#screen-many-pipelines) compare the
combinations on the same folds. The winner's RMSECV is a selection score
([why](concepts/OPTIMISM.md)); confirm it with nested CV or a test set.

## Which one do I use?

| Problem in the spectra | Method | Use it when | Call |
| --- | --- | --- | --- |
| Multiplicative scatter and offset (particle size, path length) | SNV | Default first try; works on each spectrum alone | `preprocessing.SNV()` |
| | MSC | Scatter relative to a calibration mean (or median) spectrum | `preprocessing.MSC(Method="mean")` |
| | EMSC | MSC plus a polynomial baseline and known interferents, or interferents learned from "bad" spectra | `preprocessing.EMSC(Order=2, Interferences=K)`, `EMSC(InterferentSamples=B)` |
| | EISC | Strong, wavelength-dependent scatter; inverted model, needs responses at fit | `preprocessing.EISC(Order=2)` |
| | OPLEC | Multiplicative path-length changes that SNV/MSC cannot separate from chemistry; needs responses at fit | `preprocessing.OPLEC(NumComponents=3)` |
| | RNV, SubsetSNV | SNV is pulled by strong peaks or an uninformative region | `preprocessing.RNV(Percentile=25)`, `SubsetSNV(Variables=idx)` |
| | VSN | Normalize only on variables that behave like scatter, learned from calibration | `preprocessing.VSN(NumParameters=2)` |
| Offset and slope | Derivative | Simple, robust baseline removal; amplifies noise | `preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)` |
| | Norris-Williams, SIMCA derivative | Gap-segment or short quadratic derivatives | `NorrisWilliamsDerivative(...)`, `SIMCADerivative()` |
| Curved baseline | AsLS, ArPLS, AirPLS | Smooth baselines under positive peaks (Raman, fluorescence background) | `preprocessing.AsLS(Lambda=1e5, Asymmetry=0.01)` |
| | SNIP, top-hat | Many narrow peaks on a slow background (XRF, Raman, MS); one width parameter | `SNIPBaseline(MaxHalfWidth=20)`, `TopHatBaseline(HalfWidth=25)` |
| | I-ModPoly | Broad fluorescence under Raman peaks | `IModPolyBaseline(Order=5)` |
| | BEADS | Separated peaks on a drifting baseline, with denoising | `BEADS(Cutoff=0.006)` |
| | Polynomial, linear, constant, spline, rubberband, reference | A baseline of known shape or anchor points | `PolynomialBaseline(Order=2)`, `LinearBaseline()` (line through the end points), `SplineBaseline(Indices=i)` (spline through anchor variables), `RubberbandBaseline()`, ... |
| Measured background (glass, container, solvent) | BackgroundFit | Its shape is measured, its amount varies from sample to sample | `BackgroundFit(Background=R)` |
| Noise | Savitzky-Golay, Whittaker, P-splines | Smoothing that keeps peak shape; Whittaker and P-splines can choose their own smoothness (GCV) | `SavGol(Window=11, PolyOrder=2)`, `WhittakerFilter(Lambda="gcv")`, `PSplineSmoother(NumKnots=100)` |
| | Wavelet denoising | Sharp and broad features in one spectrum | `WaveletDenoiser(Wavelet="sym8")` |
| | LOWESS, Gaussian, mean, median, modified sinc | Uneven axis, outlying points (LOWESS), simple kernel or moving filters | `LOWESSSmoother(Span=0.05)`, `GaussianSmoother(Sigma=2)`, `MeanFilter`, ... |
| Isolated spikes (cosmic rays) | Hampel filter | Single-channel outliers in otherwise smooth spectra | `preprocessing.HampelFilter(Window=7)` |
| | Cosmic-ray removal across acquisitions | Two or more repeat acquisitions of the same stable material; keeps narrow genuine bands | `preprocessing.removeCosmicRays(X, Groups)` |
| | Detector noise (gain, read variance) | Repeated darks, or repeats of a stable material at several signal levels; sets the noise model of cosmic-ray removal | `preprocessing.estimateDetectorNoise(Darks)` |
| Missing channels (NaN) | Interpolation along the axis | A few dead or removed channels; learns nothing from other samples | `FittedImputer(Strategy="interpolate")` |
| | From a PCA model of the calibration spectra | Blocks of channels missing in some spectra; check `Converged` | `PCAImputer(NumComponents=2)` |
| Dilution or overall intensity | PQN | Samples differ by an unknown overall dilution | `preprocessing.PQN(Variables=idx)` |
| | Band, peak, vector, range normalizers | Normalize to an internal standard band, a point, the norm or the range | `BandNormalizer(Start=a, End=b)`, `PeakNormalizer(Point=x)`, `VectorNormalizer` |
| Columns on different scales | Mean centering | Almost always before PLS/PCA on spectra | `preprocessing.MeanCenter()` |
| | Autoscaling, Pareto, VAST, range, robust | Variables in different units, or small variables that matter | `StandardScaler`, `ParetoScaler`, `VastScaler(Center=..., Scaling=...)` |
| | Poisson scaling | Count data whose noise grows with the square root of the signal | `PoissonScaler(OffsetPercent=3)` |
| | Block scaling | Several instruments or regions should weigh equally | `BlockScaler(VariableGroups=g)` |
| Known instrument or site offsets | Group centering | The group is known when the spectrum is measured | `GroupCenter(Mode="within")` |
| Variation unrelated to the response | OSC, OPLS filter, DO | Remove the largest Y-orthogonal variation | `OSC(NumComponents=1)`, `OPLSFilter(NumComponents=1)` |
| | EPO, GLSW | Remove a measured nuisance (temperature, instrument) | `EPO(NumComponents=2)`, `GLSW(Alpha=0.02)` |
| An uninformative region | Range or index selection | Drop opaque, saturated or empty regions | `RangeSelector(Start=a, End=b)`, `RangeSelector(Ranges=[a b; c d])`, `d.window(a, b)` |
| Peaks shift between spectra | Piecewise registration | Known reference peaks move by a few channels | `adaptation.PiecewiseSpectralRegistration(AnchorWindows=W)` |
| You want a few interpretable numbers | Band features | Area, height or position of named bands | `preprocessing.SpectralBandFeatures(Bands=B)` |
| Spectra in transmittance or reflectance | Unit conversion | Bring the signal to a scale linear in concentration (absorbance, Kubelka-Munk) | `IntensityConverter(InputUnit="reflectance", OutputUnit="kubelka_munk")` |
| Negative values where the next step needs none (MCR, a logarithm) | Clipping | After baseline removal; adds a small positive bias to noise around zero | `NonNegativeClip(Mode="zero")` |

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
orthogonal filter learn from the rows they are fitted on. AsLS, ArPLS and
AirPLS correct every spectrum from unit weights, so a corrected spectrum
depends only on itself (up to 0.20 they started from the weights fitted on
the first calibration spectrum, as chemotools, and `MaxIterationsAfterWarmStart`
capped transform; that option now has no effect).

`OSC(Method="wold")` follows Wold et al. (1998): starting from the first
principal component score t, it repeats t* = t orthogonalised to y, w from a
generalised inverse of X (X*w = t*) and t = X*w until t is stable, and removes
that same t from the calibration and from new spectra. So
`transform(fit(osc, X, y), X)` equals the fit's own correction and X'y is
kept. As Fearn (2000) pointed out, with centred data and more variables than
samples X*w = t* exactly, so the iteration stops after one pass and the
component is simply the first principal component score orthogonalised to y.
Up to 0.20 (as chemotools 0.5.0) transform removed X*w for a one-component
weight, which is not orthogonal to y and removed part of the predictive
covariance.

`OSC(Method="sjoblom")` is kept as published (Sjöblom et al. 1998): its
component X*w with w = X'*t* is not orthogonal to y, so it can remove a large
part of the X–y covariance. Prefer `"wold"` or `"fearn"` when that matters.

`OSC(Method="fearn")` stops with `patworks:preprocessing:ZeroNorm` when you ask
for more components than the spectra have variation orthogonal to the response.

With several responses `OPLSFilter` removes only variation that is orthogonal to
every response (Trygg and Wold 2002), so the covariance of the spectra with each
response is kept. The part predicted first follows the largest covariance: scale
the responses yourself when their units differ much.

## Try recipes interactively

<!-- not run -->
```matlab
app = patworks.app.Preprocessing(cal);   % opens the window
```

`patworks.app.Preprocessing` opens calibration spectra (a `SpectralData` or a
matrix) in a window with the raw spectra above and the preprocessed spectra
below. Add steps from the list, reorder or remove them and change their
settings; the lower plot is redrawn after every change and the Code box holds
the equivalent `patworks.Pipeline` script. A setting that a step rejects (for
example `PolyOrder` not below `Window`) is reported under the settings and in
the status bar, and the recipe stays as it was. Ctrl+Z undoes a change; **Use
recipe** hands the recipe back. `r = patworks.app.Preprocessing.pick(cal)`
waits for it and returns the result (`[]` if you close the window). Window,
shortcuts and large data sets: see [Apps](APPS.md).

Everything the window does is also a method, so a session can be scripted:

```matlab
app = patworks.app.Preprocessing(cal, Steps=["SNV" "SavGol"], Visible="off");
setOption(app, 2, "Window", 21);      % the same as editing Window in the window
addStep(app, "MeanCenter");
Xp = processed(app);                  % spectra after every step
r = result(app);                      % r.Recipe, r.Fitted, r.Processed
disp(generateCode(app))               % the recipe as a Pipeline script
close(app)
```

The app offers 15 common steps (`patworks.app.Preprocessing.catalogue()`)
with their main settings. While you edit, a change to step K refits steps K
and later only; `result` and `app.Pipeline` fit the whole recipe with
`Pipeline/fit`, so they are identical to what the generated code gives.
`app.Timings` records, for every change, the time spent refitting
(`ComputeMs`) and updating the window (`DrawMs`). Each step is fitted on the
calibration spectra only (test and validation rows of a `SpectralData`, or a
`Test=` matrix, are shown transformed by that fit; see [Apps](APPS.md)), so
judge the recipe by cross-validation as below. Steps can be bypassed,
compared before and after, saved and loaded (`saveRecipe`, `loadRecipe`,
`Recipe=`).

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

<!-- not run: template for your own data -->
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

<!-- not run: template for your own data -->
```matlab
filter = fit(patworks.preprocessing.HampelFilter(Window=7, MinDeviation=0.02), Xcal);
[corrected, info] = filter.despike(Xnew);
find(info.Replaced(1, :))          % channels replaced in the first spectrum
```

Choose the window (in channels) and the intensity floor so that narrow genuine
peaks survive. `Replaced`, `LocalMedian` and `RobustSigma` show the evidence
for each replacement.

### Cosmic rays across repeat acquisitions

When the same stable material is measured two or more times (Raman
acquisitions taken back to back), compare the acquisitions channel by channel
instead of the channels of one spectrum. A narrow genuine band is present in
every repeat and is left alone; a cosmic ray is in one acquisition only.
`removeCosmicRays` is a function, not a step: it needs explicit acquisition
groups and never compares rows of different groups.

```matlab
x = 1:400;
band = 800 + 3000 ./ (1 + ((x - 200) / 1.2).^2);    % a narrow genuine band
rng(3);
X = round([band; 0.97 * band] + sqrt([band; 0.97 * band]) .* randn(2, 400));
X(1, 120) = X(1, 120) + 4000;                       % cosmic ray in the first
X(2, 300:301) = X(2, 300:301) + [2500 1800];        % two-pixel hit in the second
[Z, info] = patworks.preprocessing.removeCosmicRays(X, ["a"; "a"]);
disp(info.Events(:, ["OriginalRow" "FirstChannel" "Width" "Action" "Reason"]))
isequal(Z(:, 200), X(:, 200))                       % the band apex is untouched
```

Rows are grouped by the second input (numbers, text, or for a `SpectralData`
the name of a `Samples` column). Groups of two use `Method="pair"`: a robust
gain and offset between the rows, a Poisson-plus-read-noise model with the
noise of both rows (`Gain` in counts per electron, `ReadVariance` in
counts^2, or `ReadNoise` as its square root, or `NoiseModel=` from
`estimateDetectorNoise`, below),
and a standardized excess `z`. A run of positive excess with a channel above
`Threshold` (5) is replaced from the other row, widened by `Width` (1)
channel; a run wider than `MaxEventWidth` (5 channels), such as a band in one
acquisition only, and a run whose donor is itself flagged or saturated, are
kept and reported for review. A pair whose difference is broad (a gain,
background or composition change: noise ratio above `MaxNoiseRatio` or too
many channels above the threshold) is refused as a whole. Groups of three or
more use `Method="replicates"`: each row against the median of the other
rows, repaired from the peers that are clean at that channel, each row
separately. `Method="ubs"` reproduces the owner's upper-bound-spectrum rule
(Zhang, Jallad and Ben-Amotz 2001) as a historical reference, with the
detector gain added: a channel is replaced when
`A > cB + 3.5*sqrt(Gain*min(A, cB) + SigNu)`, where `SigNu` is the read-noise
variance in counts^2 (the same term as `ReadVariance`). It flags every
channel of the brighter acquisition after a clean gain change.

`info` keeps the input (`Original`), the masks (`Flagged`, `Replaced`,
`Review`), donors, scales, limits, scores, and tables of events, changed
channels and scans with a disposition and reason; `DetectOnly=true` changes
nothing. A hit at the same channel of both acquisitions of a pair cannot be
told from a band and is not found; with three acquisitions it can be.
Replacing values from another acquisition makes the rows dependent, so
compare raw and corrected results in repeatability studies. Design and
limitations: [design/COSMIC_RAY_REMOVAL.md](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/COSMIC_RAY_REMOVAL.md).
`demoCosmicRayRemoval` works through pairs, a triple, `HampelFilter` on a
narrow band and `Method="ubs"` after a gain change on simulated counts.

### Detector noise: gain and read variance

Spectrometers export counts (ADU), not photoelectrons. One acquisition at a
dark-corrected level `L` has the variance `Gain*L + ReadVariance`, with
`Gain` in counts per photoelectron and `ReadVariance` in counts^2 (read
noise, plus the dark-current shot noise and quantization at that exposure).
`estimateDetectorNoise` measures both:

- `Method="darks"` (default): repeated dark acquisitions at the exposure time
  and temperature of the samples. The variance across the repeats of each
  channel (the fixed-pattern offset cancels), cosmic-ray hits in the darks
  flagged against the median of the other repeats, and `ReadVariance` the
  mean over the clean channels; `MeanDark` is the dark to subtract.
- `Method="photonTransfer"`: repeat acquisitions of a stable material, best
  at several laser powers or exposures (`Groups`), including a weak one. The
  per-channel variance is fitted against the mean level (slope `Gain`,
  intercept `ReadVariance`) with weights for the scatter of a variance
  estimate, excluding cosmic-ray channels; `ReadVariance=` fixes the
  intercept from darks. Source flicker or drift makes the variance grow
  faster than linearly and biases the gain high; the result then carries
  `Curvature` or `ScaleVariation` warnings. With few acquisitions per group the
  gain comes out too low and the read variance too high.
  `Fit.LevelNoiseBiasBound` gives about the largest size of that bias (it is
  smaller when part of the read variance is dark-current shot noise), and a
  `LevelNoise` warning appears when it exceeds one standard error. More acquisitions per
  group, or `ReadVariance` from darks, reduce it; more channels do not.

```matlab
rng(7);
pDet = 400; gainTrue = 2.5; readSD = 4;          % counts/electron, counts
darks = 500 + readSD * randn(6, pDet);           % six dark acquisitions
darks(3, 77) = darks(3, 77) + 900;               % a cosmic ray in a dark
nd = patworks.preprocessing.estimateDetectorNoise(darks);
electrons = 100 + 8000 ./ (1 + ((1:pDet) - 200).^2 / 25);
electrons = repelem([1; 0.3; 0.02] .* electrons, 4, 1);   % 3 powers x 4 repeats
counts = gainTrue * (electrons + sqrt(electrons) .* randn(size(electrons))) + ...
    readSD * randn(size(electrons));
np = patworks.preprocessing.estimateDetectorNoise(counts, Method="photonTransfer", ...
    Groups=repelem(1:3, 4), ReadVariance=nd.ReadVariance);
fprintf("read variance %.1f counts^2, gain %.2f +- %.2f counts/electron\n", ...
    nd.ReadVariance, np.Gain, np.GainSE)
[Zc, infoC] = patworks.preprocessing.removeCosmicRays(counts(1:2, :), [1 1], NoiseModel=np);
infoC.Scans.NoiseRatio                           % near 1 with the right model
```

`NoiseModel=` sets `Gain` (unless it is NaN, as after darks only) and
`ReadVariance` together; giving one of those options as well is an error.
The darks estimate also reports a robust median-based value with its
consistency constant, the per-channel spread and the degrees of freedom; the
photon-transfer estimate reports standard errors, the per-channel table of
levels and variances with the excluded channels, and the checks. Design and
statistics: section 8 of
[design/COSMIC_RAY_REMOVAL.md](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/COSMIC_RAY_REMOVAL.md).

## Missing channels

<!-- not run: template for your own data -->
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
([`MODELS.md`](MODELS.md#missing-values)). `PCAImputer` uses the same
structure to fill calibration and new spectra before any other step;
[Missing values](MISSING_DATA.md#choose-how-to-fill-calibration-gaps) says
when it helps.

## Align shifting peaks

<!-- not run: template for your own data -->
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

<!-- not run: template for your own data -->
```matlab
extractor = patworks.preprocessing.SpectralBandFeatures(Bands=[1023 1037; 1063 1077], ...
    BandNames=["A", "B"], Measures=["area", "height", "position"]);
fitted = fit(extractor, Xcal, Metadata=m);
[features, info] = fitted.extract(Xnew, Metadata=m);
T = array2table(features, 'VariableNames', fitted.OutputNames);
```

## Removing a background (glass, container, solvent)

When the sample is measured through glass, in a vial or in a solvent, the
background spectrum can be measured on its own (empty vial, solvent blank).
Its shape is then known, but its amount changes with wall thickness,
positioning and filling. `BackgroundFit` fits each spectrum as
`a * background + smooth baseline + remainder` and subtracts the first two:

```matlab
x = linspace(-1, 1, 400);
glass = exp(-((x + 0.2)/0.5).^2) + 0.3*exp(-((x - 0.5)/0.15).^2);   % measured vial
X = exp(-((x - 0.3)/0.02).^2) + [0.8; 1.7]*glass + 0.1 + 0.05*x;     % two samples
step = patworks.preprocessing.BackgroundFit(Background=glass, Order=2, Asymmetry=0.01);
[corrected, info] = decompose(fit(step, X), X);
info.Scale                    % amount of glass in each spectrum (about 0.8 and 1.7)
```

- The amounts are fitted with asymmetric weights (`Asymmetry`, as in AsLS):
  points above the model, the sample's own bands, count little, so the
  background is not over-subtracted. `Asymmetry=0` ignores them entirely.
- `NonNegativeScale=true` (default) keeps every amount `>= 0`; several
  backgrounds (glass and solvent) are columns of one `Background` matrix.
- The baseline is a polynomial (`Order`), a stiff Whittaker curve
  (`Baseline="whittaker"`, `Lambda`) or nothing. A background as smooth as
  the baseline cannot be told apart from it: keep the baseline stiffer than
  the background's features.
- `decompose` returns `Scale`, `Background`, `Baseline` and `Iterations` per
  spectrum. The step learns nothing at `fit` (the background is given), so it
  cannot leak between calibration and test.
- `ReferenceBaseline` subtracts a fixed reference, or one scaled over a
  region where only the reference absorbs; `EMSC(Interferences=R)` models the
  background together with multiplicative scatter.

### Peak-clipping and morphological baselines

`SNIPBaseline` (Ryan et al. 1988; Morháč et al. 1997) clips every point to
the mean of its neighbours `k` points away for `k = 1..MaxHalfWidth`;
`TopHatBaseline` takes the morphological opening (moving minimum, then moving
maximum) over `2*HalfWidth+1` variables. Both need one width, about the
half-width of the widest peak, given in axis units on `SpectralData` (or
variables with `PositionUnits="index"`); both leave peaks on a flat baseline
untouched. SNIP follows curved baselines more closely between peaks, its
`Transform="lls"` option suits count data with large dynamic range.
`IModPolyBaseline` (Zhao et al. 2007) is the iterative polynomial fit used for
Raman fluorescence, and `BEADS` (Ning et al. 2014) separates a low-pass
baseline, sparse peaks and noise at once (`Output="denoised"` returns the
peaks without noise). BEADS has two solvers: `Solver="original"` (default)
keeps the published iteration, and `Solver="pcg"` solves each iteration in
signal coordinates with a banded preconditioner. Only `Solver="pcg"` can be
exported with `patworks.io.exportModel` / `exportBundle`; the results of the
two solvers differ slightly, so refit and validate the whole pipeline when
you change solver.

Exported BEADS code differs from MATLAB by rounding, and more so for large
spectral values: below 1e-12 for peaks near 1, but up to 1e-8 of the largest
value at 4e5 counts. The default tolerances of `exportBundle` (1e-10) then fail
although the code is right. For spectra in counts, divide the spectra (new ones
too) and `Lambdas` by one constant that brings the peak height near 1. Or, for a
model that ends with BEADS, set `AbsTol` to 1e-8 times the largest spectral value
up to 2e4 counts, and to 1e-7 times it from there to 1e6.

## Matrix and path-length effects

| Effect | Method | Needs at fit | Call |
| --- | --- | --- | --- |
| Offset, slope and curvature from scatter | EMSC | calibration spectra | `EMSC(Order=2)` |
| Known interferent spectra (water, a solvent) | EMSC | the spectra | `EMSC(Interferences=K)` |
| Interferent variation shown by "bad" spectra (blanks, replicate differences, the same sample at several temperatures) | EMSC with learned interferents | the bad spectra | `EMSC(InterferentSamples=B, NumInterferentComponents=2)` |
| Strong, wavelength-dependent scatter (single kernels, powders) | EISC | responses (or constituent spectra) | `EISC(Order=2)` |
| Multiplicative path length that also changes band shapes relative to SNV | OPLEC | responses | `OPLEC(NumComponents=J)` |
| Temperature or instrument as a measured nuisance | EPO, GLSW | nuisance spectra | `EPO(NumComponents=2)`, `GLSW(Alpha=0.02)` |
| Temperature known for every spectrum, with band shifts or broadening | LSS | the same samples at several temperatures | `patworks.adaptation.LoadingSpaceStandardization(NumComponents=3)` |

- **EMSC with learned interferents** (Martens, Nielsen and Engelsen 2003;
  Kohler et al. 2009). `InterferentSamples` are spectra that show only the
  unwanted variation; their first `NumInterferentComponents` principal
  components (uncentered SVD) join the EMSC model and are removed. Pass
  differences from a mean (`B - mean(B)`) when the mean itself should stay.
  Without `InterferentSamples`, EMSC gives exactly its earlier results.
- **EISC** (Pedersen et al. 2002) inverts the scatter model: the reference is
  regressed on each spectrum plus a polynomial and the constituent spectra,
  and the corrected spectrum is `b*x + polynomial`. The constituent spectra
  are estimated from the calibration responses (or given with
  `ConstituentSpectra`), so it is supervised: keep it inside the folds.
- **OPLEC** (Chen, Morris and Martin 2006) assumes `x = b * (c*S)` with an
  unknown path length `b` per sample. It estimates `b = x*V*alpha` from the
  calibration spectra and responses, and divides every spectrum by its own
  estimate. *Why a transformer:* the paper builds two calibration models (for
  `b*y` and for `b`) and divides their predictions. Dividing the spectra by
  the linear path-length estimate first gives the same ratio model for any
  linear regression that follows, so `Pipeline({OPLEC(NumComponents=J),
  PLS(NumComponents=A)})` is OPLEC, it cross-validates like any other
  pipeline, and `pathLengths(fitted, X)` reports the factors. Choose `J` at
  least the number of absorbing species. Spectra should not be centered or
  offset-corrected after OPLEC.

```matlab
S = exp(-(((1:200) - [50; 100; 150])/15).^2) + 0.1;   % three pure spectra
rng(1); C = rand(40, 3);  C = C ./ sum(C, 2);           % closed mixtures
Xp = (0.6 + rand(40, 1)) .* (C * S);                   % a random path length per sample
pipe = patworks.Pipeline({patworks.preprocessing.OPLEC(NumComponents=3), ...
    patworks.regression.PLS(NumComponents=3)});
folds = patworks.modelSelection.makeSplits(40, NumFolds=5, Seed=1);
result = patworks.modelSelection.crossValidate(pipe, Xp, C(:, 1), Splits=folds);
```

The beer spectra in the first example do not follow this model: there OPLEC
estimates non-positive path lengths for some spectra and returns them as NaN.

- **Loading space standardisation** (LSS; Chen, Morris and Martin 2005) is
  `patworks.adaptation.LoadingSpaceStandardization`. It converts a spectrum
  measured at a known temperature into the spectrum the sample would give at
  a reference temperature, so one calibration serves a range of temperatures.
  It learns from a designed set, the same samples measured at several
  temperature levels: the spectra averaged over the levels are decomposed
  by an uncentred SVD, the loadings at each level are computed with those
  scores, and every loading element is modelled as a polynomial in
  temperature. A new spectrum gets its scores from the loadings at its own
  temperature and is rebuilt with the loadings at the reference temperature;
  the part outside the loadings is kept.

<!-- not run: template for your own data -->
```matlab
% design: the same samples at several temperatures (no reference values needed)
meta = struct('XExternal', design.X, 'ExternalSampleIDs', design.SampleID, ...
    'ExternalTemperature', design.Samples.Temperature, ...
    'Temperature', cal.Samples.Temperature);        % one value per calibration row
pipe = patworks.Pipeline({ ...
    patworks.adaptation.LoadingSpaceStandardization(NumComponents=3), ...
    patworks.regression.PLS(NumComponents=3)});
model = fit(pipe, cal, Metadata=meta);
yHat = predict(model, new, Metadata=struct('Temperature', new.Samples.Temperature));
cv = patworks.modelSelection.crossValidate(pipe, cal, Splits=splits, Metadata=meta);
```

  The designed set goes in `Metadata.XExternal` with one sample label and one
  temperature per row (`ExternalSampleIDs`, `ExternalTemperature`), as the
  nuisance spectra of EPO do; the temperature of the spectra being fitted or
  predicted is `Metadata.Temperature` (cross-validation slices it per fold).
  Put the step first, or give designed spectra that went through the same
  earlier steps. Without `XExternal` the fitted spectra themselves are the
  designed set (`SampleIDs` and `Temperature`), which suits a calibration
  measured as a full sample-by-temperature design.
  - **Design.** Every designed sample must be measured at every level
    (`patworks:adaptation:IncompleteDesign` otherwise), with at least
    `PolynomialOrder`+1 levels: three for the default second order (Chen and
    Martin 2007) and at least `NumComponents` samples that differ in
    composition. The levels should span the temperatures met in use;
    temperatures outside them raise `patworks:adaptation:TemperatureOutOfRange`
    unless `Extrapolation="warn"` or `"allow"`. Published designs range from
    3 solutions at 10 temperatures with two factors (Chong et al. 2022) to
    19 ternary mixtures at 5 temperatures (the data of Wülfert et al. used
    by Chen and Martin 2007); there is no general rule for the number of
    samples. `LevelTolerance` merges measured temperatures that scatter
    around a set point.
  - **Settings.** `NumComponents` counts the independent spectral
    contributions (nothing is centred, so the mean spectrum takes one);
    `ReferenceTemperature` defaults to the median level (a mid-range
    reference is the usual advice, Wülfert et al. 2000b). Choose
    `NumComponents` and `PolynomialOrder` by cross-validating the model that
    follows.
  - **Alternatives.** LSS needs the temperature of every future spectrum and
    a designed set. Without a temperature reading, use EPO or GLSW with the
    designed spectra as `XExternal` (they remove or shrink fixed directions,
    which suits small, nearly linear effects), or EMSC with
    `InterferentSamples` set to their differences. With a calibration set
    that itself spans the temperatures, try a global model first (PLS on
    all temperatures, optionally with temperature as a variable): in the
    comparison of Chen and Martin (2007) it matched or beat LSS and CPDS,
    and Wülfert et al. (2000a) found that explicit temperature models did
    not beat such implicit inclusion. Standardisation is worth its
    experimental effort when the calibration exists at one temperature, or
    when isothermal-model accuracy is needed (Chong et al. 2022).

## Choosing a smoother

| Smoother | Good for | Parameter | Automatic choice |
| --- | --- | --- | --- |
| `SavGol` | Light smoothing that keeps peak height; derivatives | `Window`, `PolyOrder` (variables) | no |
| `WhittakerFilter` | Strong smoothing, no edge effects, gaps (`Weights=0`) | `Lambda` | `Lambda="gcv"` or `"cv"` |
| `PSplineSmoother` | Uneven axes, compact model | `NumKnots`, `Lambda` | `Lambda="gcv"` or `"cv"` |
| `WaveletDenoiser` | Sharp and broad features together | `Wavelet`, `Threshold` | thresholds from the noise (MAD) |
| `LOWESSSmoother` | Uneven axes; spikes or outliers (`RobustIterations`) | `Span` (fraction) | no |
| `GaussianSmoother` | Plain low-pass with a width in axis units | `Sigma` | no |
| `MeanFilter`, `MedianFilter`, `ModifiedSincFilter` | Simple moving windows | window | no |

`Lambda="gcv"` (generalized cross-validation) and `Lambda="cv"` (leave-one-out
CV from the diagonal of the hat matrix, Eilers 2003) search `LambdaGrid`
(log-spaced). With `LambdaScope="spectrum"` (default) every spectrum gets its
own lambda at transform; `LambdaScope="calibration"` chooses one lambda from
the calibration spectra at fit and keeps it. `selectLambda(fitted, X)` shows
the choice and the criterion curve. A numeric `Lambda` gives exactly the
results of earlier versions. GCV tends to undersmooth when the noise is
correlated (interpolated or already smoothed spectra): fix `Lambda` there.

`SavGol` keeps full accuracy on long windows. A `PolyOrder` too high for double
precision (some orders above 22) raises
`patworks:preprocessing:InvalidPolynomialOrder`.

```matlab
fitted = fit(patworks.preprocessing.WhittakerFilter(Lambda="gcv"), cal);
[lambdas, criterion] = selectLambda(fitted, cal.X);
semilogx(fitted.LambdaGrid, criterion(1, :))
```

`WaveletDenoiser` implements the orthogonal DWT itself (Daubechies `db1`–`db8`
and symlets `sym2`–`sym8`, periodic or symmetric extension); it does not need
the Wavelet Toolbox. SureShrink (default) adapts the threshold per level,
VisuShrink (`Threshold="visu"`) smooths more.

## Details

### Conventions that change results

- **SNV** divides by the **population** SD (1/N). VSN's final step and the
  `"sample-std"` scaling of `VastScaler` use the **sample** SD (1/(N−1)).
- **Flat spectra.** A spectrum counts as flat when its range is at most
  p·eps times its largest absolute value, i.e. constant up to rounding. SNV,
  MSC and EMSC return NaN for it with the warning
  `patworks:preprocessing:FlatSpectrum`; SubsetSNV and
  CenteredVectorNormalizer follow `ZeroScale`.
- **Exact zeros.** Derivatives are exactly 0 for a flat spectrum (unless
  `PaddingMode="constant"`, or `NorrisWilliamsDerivative` has `GapSize=1`,
  whose weights do not sum to zero), and an odd derivative is exactly 0 at the ends
  that `"mirror"` padding reflects. `LinearBaseline` and `SplineBaseline` are
  exactly 0 at their anchors. A scaler then leaves these channels unscaled
  instead of scaling rounding noise to unit variance.
- `StandardScaler` uses the **population** SD; `ParetoScaler` divides by a
  power (`P`) of the population SD; `MinMaxScaler` maps each column to a
  range; `MeanCenter` subtracts the calibration mean.
- A zero divisor in the column scalers becomes one (the variable is left
  unscaled); `UnitScaleMask` records where. Fitted `CenterValues` and `Scale`
  are exposed, and `inverseTransform` restores column units.
- Steps that take spectral positions (`RangeSelector`, `PeakNormalizer`,
  `BandNormalizer`, `ConstantBaseline`, `ReferenceBaseline`) read them as
  **axis values** when an axis is available: their `Axis` option, or the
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
- **Several ranges.** `RangeSelector(Ranges=[a b; c d])` keeps every
  variable whose axis value lies in any of the closed intervals (one per
  row, ends included, in either order; rows may overlap). `Ranges` are
  always axis values: without an axis the fit raises
  `patworks:preprocessing:NoAxis`, and a range that holds no variable raises
  `patworks:preprocessing:EmptyRange`. A range may reach past the ends of the
  axis. `Ranges` cannot be combined with `Start`/`End` or
  `PositionUnits="index"`.

```matlab
d = patworks.datasets.load("beer");
step = patworks.preprocessing.RangeSelector(Ranges=[1100 1300; 1500 1700]);
kept = transform(fit(step, d.role("calibration")), d);
fprintf("%d of %d variables kept\n", kept.NumVariables, d.NumVariables);
```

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
  empty `VariableGroups` means one block.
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
   *K* × *K* system, count variables with absolute residual ≤ `ResidualTolerance`.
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

- `ResidualTolerance` is absolute, in the units of the spectra.
  `NumIterations` and `NumCouples` accept `"auto"`: `max(1, round(100*log10(p)))` and
  `max(1, round(200*log10(n)))`.
- `ResidualTolerance="auto"` (default) tries `std(Xcal(:))*10.^(-4:2)`;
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
- Eilers PHC, Marx BD (1996). Flexible smoothing with B-splines and
  penalties. *Stat. Sci.* 11:89–121.
- Eilers PHC (2003). A perfect smoother. *Anal. Chem.* 75:3631–3636.
- Eilers PHC, Boelens HFM (2005). Baseline correction with asymmetric least
  squares smoothing. Leiden University Medical Centre report.
- Cleveland WS (1979). Robust locally weighted regression and smoothing
  scatterplots. *J. Am. Stat. Assoc.* 74:829–836.
- Donoho DL, Johnstone IM (1994). Ideal spatial adaptation by wavelet
  shrinkage. *Biometrika* 81:425–455; (1995) Adapting to unknown smoothness
  via wavelet shrinkage. *J. Am. Stat. Assoc.* 90:1200–1224.
- Ryan CG, Clayton E, Griffin WL, Sie SH, Cousens DR (1988). SNIP, a
  statistics-sensitive background treatment for the quantitative analysis of
  PIXE spectra in geoscience applications. *Nucl. Instrum. Methods B*
  34:396–402.
- Morháč M, Kliman J, Matoušek V, Veselský M, Turzo I (1997). Background
  elimination methods for multidimensional coincidence γ-ray spectra.
  *Nucl. Instrum. Methods A* 401:113–132.
- Kneen MA, Annegarn HJ (1996). Algorithm for fitting XRF, SEM and PIXE
  X-ray spectra backgrounds. *Nucl. Instrum. Methods B* 109:209–213.
- Zhao J, Lui H, McLean DI, Zeng H (2007). Automated autofluorescence
  background subtraction algorithm for biomedical Raman spectroscopy.
  *Appl. Spectrosc.* 61:1225–1232.
- Ning X, Selesnick IW, Duval L (2014). Chromatogram baseline estimation and
  denoising using sparsity (BEADS). *Chemom. Intell. Lab. Syst.* 139:156–167.
- Martens H, Nielsen JP, Engelsen SB (2003). Light scattering and light
  absorbance separated by extended multiplicative signal correction.
  *Anal. Chem.* 75:394–404.
- Kohler A, Böcker U, Warringer J, et al. (2009). Reducing inter-replicate
  variation in Fourier transform infrared spectroscopy by extended
  multiplicative signal correction. *Appl. Spectrosc.* 63:296–305.
- Pedersen DK, Martens H, Nielsen JP, Engelsen SB (2002). Near-infrared
  absorption and scattering separated by extended inverted signal correction
  (EISC). *Appl. Spectrosc.* 56:1206–1214.
- Chen ZP, Morris J, Martin E (2006). Extracting chemical information from
  spectral data with multiplicative light scattering effects by optical path
  length estimation and correction. *Anal. Chem.* 78(22):7674.
- Chen ZP, Morris J, Martin E (2005). Correction of temperature-induced
  spectral variations by loading space standardization. *Anal. Chem.*
  77(5):1376–1384. (LSS.)
- Chen T, Martin E (2007). The impact of temperature variations on
  spectroscopic calibration modelling: a comparative study. *J. Chemom.*
  21:198–207. (Restates the LSS equations; compares LSS, CPDS and global
  models.)
- Wülfert F, Kok WT, de Noord OE, Smilde AK (2000a). Linear techniques to
  correct for temperature-induced spectral variation in multivariate
  calibration. *Chemom. Intell. Lab. Syst.* 51:189–200. (Implicit and
  explicit temperature models; not LSS.)
- Wülfert F, Kok WT, de Noord OE, Smilde AK (2000b). Correction of
  temperature-induced spectral variation by continuous piecewise direct
  standardization. *Anal. Chem.* 72:1639–1644. (CPDS.)
- Chong MWS, McGlone T, Chai CY, et al. (2022). Temperature correction of
  spectra to improve solute concentration monitoring by in situ ultraviolet
  and mid-infrared spectrometries toward isothermal local model performance.
  *Org. Process Res. Dev.* 26:3096–3105.
- Janesick JR (2007). *Photon Transfer: DN -> lambda*. SPIE Press,
  Bellingham. <https://doi.org/10.1117/3.725073>
- Zhang D, Jallad KN, Ben-Amotz D (2001). Stripping of cosmic spike spectral
  artifacts using a new upper-bound spectrum algorithm. *Appl. Spectrosc.*
  55(11):1523. <https://doi.org/10.1366/0003702011953757>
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
