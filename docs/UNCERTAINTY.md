# Quantifying uncertainty and method performance

A prediction error such as RMSEP is one number from one set of samples. This
guide covers how certain that number is and what it means for a single
result: confidence bands on coefficients and VIP, prediction intervals for
new samples, tests against chance, paired comparison of two models,
agreement with the reference method, and the precision, bias and linearity
of an analytical procedure. The rule that matters most: **resample the
independent unit** — whole specimens, batches or blocks of a time series,
not individual scans — and make every interval rest on samples that did not
train the model it describes.

## Which one do I use?

| Question | Method | Call |
| --- | --- | --- |
| Which wavelengths matter beyond resampling noise? | Bootstrap bands on coefficients, VIP, loadings | `patworks.modelSelection.bootstrapPLS(template, X, y)` → `patworks.plot.bootstrap` |
| How wide is an honest interval for a new sample? | Split-conformal interval | `patworks.regression.SplitConformalRegressor(model, Coverage=0.9)` → `patworks.plot.intervals` |
| The same, without giving up calibration samples | Jackknife+-after-bootstrap (JaB+) | `bootstrapPLS(..., QueryX=Xnew)` → `QueryPrediction` |
| Is the model better than chance? | Response permutation test | `patworks.modelSelection.permutationTest(workflow, X, y)` → `patworks.plot.permutation` |
| Is model B really better than model A? | Paired comparison on the same samples | `patworks.metrics.pairedModelComparison(a, b)` → `patworks.plot.comparison` |
| Is the difference in RMSEP more than chance? | Paired randomisation test (p-value) | `patworks.metrics.randomizationTest(y, predA, predB)` |
| Does the method agree with the reference? | Bland-Altman limits of agreement | `patworks.plot.blandAltman(model, test)` |
| Bias, SEP, slope, Syx per cohort, batch or specimen | Regression statistics | `patworks.metrics.regressionStatistics(observed, predicted)` |
| Repeatability, intermediate precision, accuracy, linearity, DL/QL | Method performance study | `patworks.validation.assessMethodPerformance(T)` |
| Which wavelengths and sources make replicate spectra differ; more scans or more preparations? | Spectral precision study | `patworks.validation.assessSpectralPrecision(X, study, Model=model)` → `plotSpectralPrecision` |
| Combine several models | Prediction ensemble | `patworks.regression.PredictionEnsemble(members)` |
| How far can the instrument drift before the model fails, and do T² and Q notice? | Challenge study of the fitted procedure | `patworks.validation.challengeModel(model, X, "shift", grid, Limit=L)` → `plotChallenge`, `compareChallenges` |

## Worked example

Bootstrap a 4-LV PLS model for beer extract, then check prediction intervals
on the 20 test beers.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
model = fit(patworks.regression.PLS(NumComponents=4, Scale=false), cal);

boot = patworks.modelSelection.bootstrapPLS(4, cal, NumBootstraps=200, ...
    QueryX=test.X, Seed=1);
patworks.plot.bootstrap(boot, cal, Quantity="coefficients");
patworks.plot.intervals(model, test, Lower=boot.QueryPrediction.Lower, ...
    Upper=boot.QueryPrediction.Upper, Coverage=0.95);
patworks.plot.blandAltman(model, test);
```

In the bootstrap plot, the line is the regression vector, the dark band the
pointwise 95 % interval and the light band the simultaneous band that holds
for all wavelengths at once; wavelengths whose simultaneous band excludes
zero carry signal beyond resampling noise. The interval plot reports the
empirical coverage on the test set against the nominal 95 %: with 20 test
samples, one or two misses are expected. The Bland-Altman plot shows the
bias and the 95 % limits of agreement between predicted and reference
values.

## Choose the independent unit first

Decide before fitting which units are independent of each other: usually
the specimen or the batch, not the scan. Replicate scans of one specimen, or
neighbouring scans of a process, count as one unit. Treating them as
separate samples makes intervals too narrow and p-values too small, and no
resampling method can detect the mistake.

The rates below come from simulated data with a known answer (3 normal
predictors, a linear response with unit noise, a full-rank model). They
show the size of the effect in these designs, not a rate for your data.

| Nominal 95 % interval or 5 % test | Independent rows | Copies treated as rows | Whole specimens |
| --- | --- | --- | --- |
| Split-conformal interval, new specimens (80 rows; copies: 4 scans of 20 specimens) | 95 % covered | 87 % covered | use `GroupField` |
| BCa coefficient interval (about 80 rows; same copies) | 93 % covered | 59 % covered | use `Resample="groups"` |
| Paired sign-flip test, two equally good models (20 specimens, 3 scans each) | — | 28 % false positives | 5 % with `Groups` |

Name the unit in every step: `Groups` in the splits, in `bootstrapPLS`
(with `Resample="groups"`), `permutationTest` and `randomizationTest`;
`GroupField` in `SplitConformalRegressor`; `BootstrapUnit` in
`pairedModelComparison`; `Batches` in `regressionStatistics`;
`IndependentUnit` in `assessMethodPerformance`.

**Which intervals are exact?** Only split conformal has a finite-sample
guarantee, on average over exchangeable units. JaB+, BCa, percentile and
sup-t intervals are approximate and tend to cover a little less than their
level when samples are few. In the simulation above, with 79 independent
rows, the nominal 95 % BCa interval covered the true coefficient 93.5 % of
the time and the simultaneous sup-t band all three coefficients 93 % (499
draws; 92 % and 93 % with 149). More draws reduce the resampling noise;
only more independent samples add information.

## Put confidence bands on coefficients, VIP and loadings

`bootstrapPLS(template, X, Y)` and `bootstrapPCA(template, X)` refit an
**unfitted** template (a `PLS`/`PCA`, a `Pipeline` ending in one, or an
integer: `bootstrapPLS(3, X, Y)` means a centered 3-LV `PLS(Scale=false)`) on
`NumBootstraps` resamples (default 500, minimum 50). Preprocessing in the
pipeline is refitted on every draw, so there is no leakage. The second
output is the template fitted on all data.

```matlab
plsTemplate = patworks.Pipeline({patworks.preprocessing.SavGol(Derivative=1), ...
    patworks.regression.PLS(NumComponents=3, Scale=false)});
boot = patworks.modelSelection.bootstrapPLS(plsTemplate, cal, ...
    Quantities=["reg" "vip"], Method="bca", Seed=19);
patworks.plot.bootstrap(boot, cal, Quantity="vip");   % VIP with the threshold of 1
```

How to read it:

- **Pointwise** bands (`Lower`, `Upper`) hold for one wavelength at a time.
  Over hundreds of wavelengths, some exclude zero by chance. The
  **simultaneous** studentised sup-t band (`SimultaneousLower`,
  `SimultaneousUpper`) holds for the whole curve at once; use it to claim a
  region matters. It needs no extra fits.
- For VIP, `H.Data.Significant` flags wavelengths whose lower bound exceeds
  the threshold (default 1); for coefficients and loadings, intervals that
  exclude zero.
- Bands are conditional on the template: the number of LVs and the
  preprocessing are fixed, not re-selected per draw.

Choose the resampling unit to match the data (`Resample`):

| `Resample` | Use it when |
| --- | --- |
| `"samples"` (default) | Rows are independent |
| `"groups"` with `Groups=g` | Replicate scans of specimens, vials or batches: whole groups are drawn |
| `"moving-block"` with `BlockLength=L` | An autocorrelated inline stream; circular blocks of L consecutive scans (default max(2, min(n−1, round(n^(1/3)))), the n^(1/3) rate of Hall, Horowitz & Jing 1995) |
| `"wild-rademacher"` (PLS only) | Heteroscedastic, symmetric reference errors; residuals are flipped in sign, X stays fixed; `Groups` gives one multiplier per cluster |
| `"wild-mammen"` (PLS only) | Heteroscedastic and skewed reference errors (Mammen two-point multipliers) |

Interval methods (`Method`): `"bca"` (default; bias-corrected and
accelerated, acceleration from a delete-unit jackknife), `"bc"`,
`"percentile"` and `"basic"`. Quantities: PLS defaults to
`["loadings" "weights" "reg" "vip"]` (add `"scores"` for sample scores);
PCA to `["loadings" "scores"]`.

## Give each new prediction an interval

### Split conformal

```matlab
conformal = patworks.regression.SplitConformalRegressor( ...
    patworks.regression.PLS(NumComponents=4), Coverage=0.9);
conformal = conformal.fit(cal.X, cal.Y);
patworks.plot.intervals(conformal, test);
[lower, upper, prediction] = conformal.predictInterval(test.X);
```

The wrapper fits the model on part of the calibration set and uses the rest
(`CalibrationFraction`, default 0.25) only to measure absolute residuals.
For m calibration residuals and coverage c, the interval half-width is the
`ceil((m+1)c)`-th smallest residual. If that rank exceeds m, the interval is
**unbounded** — here m = 10, so 90 % works and 95 % does not. Read the plot
for empirical coverage close to nominal and a mean width that is useful
for the application.

- Put all learned preprocessing **inside** the wrapped model; a step fitted
  outside would see the calibration residual rows.
- `GroupField` (a metadata field of replicate or batch labels) keeps groups
  intact and uses the group maximum residual, so the calibration unit is the
  group.
- `fitCalibration(Xtrain, ytrain, Xcal, ycal)` uses an explicit independent
  calibration set (`CalibrationGroups` for its groups).
- `Method="marginal"` (default) gives one interval per response;
  `Method="joint"` uses the maximum standardised residual across responses
  for simultaneous coverage of the response vector.
- Coverage holds on average over exchangeable future samples; it is not
  conditional on a sample's concentration and does not survive a process or
  instrument change.

### Jackknife+-after-bootstrap

`bootstrapPLS(..., QueryX=Xnew)` returns `QueryPrediction` with JaB+
intervals (`Lower`, `Upper`, `Nominal`, `BootstrapMean`). For each
calibration sample it aggregates the predictions of the bootstrap models
that did not draw that sample, so all calibration samples still train the
model — useful when n is small. The limits are the ⌊α(n+1)⌋-th smallest of
μ₋ᵢ(x) − Rᵢ and the ⌈(1−α)(n+1)⌉-th smallest of μ₋ᵢ(x) + Rᵢ over the n
calibration samples with an out-of-bag prediction (α = 1 − `Confidence`,
Rᵢ the out-of-bag residual, μ₋ᵢ the median prediction of the draws without
sample i). When α(n+1) < 1 (fewer than 19 such samples at 95 %) these ranks
do not exist and the limits are −Inf and +Inf, as in Kim, Xu & Barber
(2020): with so few samples no finite interval has the guarantee. Their
guarantee (coverage at least 1 − 2α) assumes a random, binomial number of
draws; `bootstrapPLS` uses the fixed `NumBootstraps`, as is usual in
practice, so the guarantee is not formally proved, though coverage is near
1 − α in the paper's experiments. `OOBPrediction` holds out-of-bag
predictions for the calibration samples and their `RMSE`. Use
`Resample="groups"` when scans belong to specimens. Not available with the
wild bootstraps.

### Which instrument error limits the model?

`patworks.validation.propagateSpectralUncertainty(model, X, NoiseSD=...,
ShiftSD=..., BaselineOffsetSD=..., BaselineSlopeSD=..., MultiplicativeSD=...)`
perturbs each
spectrum many times with the instrument errors you specify (detector noise,
axis shift, baseline offset and tilt, gain), predicts every copy and reports
the spread of the predictions. The tilt is a straight line over the axis, from −1
at the first to +1 at the last variable, times a random size with SD
`BaselineSlopeSD`. With `DecomposeVariance=true` (default) it also
simulates each error alone, which shows the one to improve first. It covers
the instrument only; `bootstrapPLS` covers the choice of calibration samples.
Per-row `Metadata` (one value per spectrum, such as a temperature or a
dilution factor) goes with every perturbed copy of its spectrum.

### How far can the instrument drift before the model fails?

`patworks.validation.challengeModel(model, X, disturbance, severity,
Limit=L)` is a challenge study of one fitted procedure on a declared
held-out set. It applies one controlled disturbance of each declared size
to the **raw** spectra (before the fitted pipeline; nothing is refitted),
predicts them and judges every size against one prespecified criterion:
`Criterion="MaxAbsChange"` (largest change of a prediction from its
undisturbed value, the default) or `"MaxRMSEP"` (needs `Y`). The
disturbances are `"shift"` (axis shift in `Axis` units: with `s = +2` nm a
band at 1500 nm is reported at 1502 nm), `"gain"` (`X*(1+s)`), `"offset"`
(`X+s`), `"tilt"` (`X + s*z`, `z` from -1 at the lower to +1 at the upper
axis end), `"broadening"` (resolution loss: a Gaussian line shape of FWHM
`s` in `Axis` units, `s >= 0`), `"noise"` (Gaussian noise of SD `s` in X
units, `s >= 0`) and `"combined"`. Sweep both signs where the disturbance
has two: the response need not be monotone.

A shift interpolates linearly on the axis and never extrapolates or wraps:
channels whose source lies outside the measured range are lost. Declare
the channels the procedure uses with `RequiredChannels` (checked: changing
the others must not move a prediction). A lost required channel turns every
scan of that size into an abstention, which counts against coverage
(`MinCoverage`, default 1), or an error with `EdgePolicy="error"`. Size 0
passes the spectra unchanged, so nominal predictions are reproduced exactly.

A broadening convolves each spectrum on the axis with the Gaussian,
truncated at 8 SD and renormalised to unit sum. At the ends of the measured
axis the kernel is cut and renormalised: nothing is wrapped around or
extrapolated, but channels near an end lean towards the interior, so
`Summary.EdgeChannels` and `EdgeChannelIndex` report every channel with
more than 0.1 % of its kernel outside the axis. A Gaussian band of SD
`sigma_b` broadened by a line shape of SD `sigma` (FWHM / 2.3548) becomes
a Gaussian of SD `sqrt(sigma_b^2 + sigma^2)` with the same area.

A noise of size `s` adds `s` times one standard normal draw per repeat, the
same draw at every size, from a local seeded stream: the result of a size
does not depend on the grid or its order, and the global random stream is
untouched. Use `NumRepeats` (default 1) for the Monte Carlo spread: each
repeat redraws the noise (and `NoiseSD`), `RepeatCriterion` keeps the
criterion of every repeat, `Summary.CriterionMean` is their mean and
`Summary.CriterionUpper` the `RepeatQuantile` quantile (default 0.95, the
`ceil(q*R)`-th smallest value) on which the size is judged. Repeat 1 is the
single-repeat study, so adding repeats never changes it. With repeats the
counts in `Summary` are scan-repeats (`NumEvaluations` is the
denominator).

`"combined"` applies several components on one severity scale:
`Combination=struct('shift', 0.5, 'gain', 0.01)` gives, at severity `s`, a
shift of `0.5*s` axis units and a gain of `0.01*s`. The components are
always applied in the order of a spectrometer, whatever the field order:
broadening (line shape), shift (axis), gain (intensity), offset and tilt
(baseline), noise (detector). The order matters: a gain `g` then an offset
`o` gives `(1+g)*X + o`, not `(1+g)*(X + o)`.

A prediction that comes back NaN or Inf (a log or SNV step meeting a
negative or flat disturbed spectrum) counts as a failed, uncovered scan
(`NumNonFinite`) and fails its size.

With `CalibrationX` (the raw calibration spectra) every challenged scan
also gets the fitted model's Hotelling T² and Q against their limits.
`Summary` reports, per size and with the denominators, coverage, bias,
RMSEP, the change from nominal, the worst sample, failed samples, alarms
and **silent failures** (failed samples that neither statistic flagged).
`Boundaries` gives the contiguous passing range on each side of nominal; a
pass beyond the first failure does not extend it, and a side that never
fails is reported as unresolved at the tested extreme.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
used = cal.Axis >= 1100 & cal.Axis <= 2200;
pipe = fit(patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=used), ...
    patworks.regression.PLS(NumComponents=4)}), cal);
r = patworks.validation.challengeModel(pipe, test.X, "shift", [-4 -2 -1 1 2 4], ...
    Axis=test.Axis, AxisUnits="nm", RequiredChannels=used, Limit=0.5, ...
    Y=test.Y, CalibrationX=cal.X);
disp(r.Summary(:, ["Severity" "Status" "MaxAbsChange" "RMSEP" ...
    "NumFailedSamples" "NumAlarms" "NumSilentFailures"]))
disp(r.Boundaries(:, ["Direction" "LastPassingSeverity" "FirstFailingSeverity" "Interpretation"]))
```

`plotChallenge(r)` draws the full response curve: the criterion against
severity with the limit, the contiguous passing range shaded on each side
of nominal, failed sizes marked as detected by T² or Q, silent or not
assessed, and abstentions; a second panel shows the fraction of scans that
failed and that raised a T², Q or any alarm, against the nominal
false-alarm rate. Every plotted value is a column of `r.Summary`.

```matlab
r = patworks.validation.challengeModel(pipe, test.X, "broadening", [2 4 8 16], ...
    Axis=test.Axis, AxisUnits="nm", RequiredChannels=used, Limit=0.5, CalibrationX=cal.X);
patworks.validation.plotChallenge(r);

combo = struct('broadening', 4, 'shift', 1, 'noise', 0.001);   % per unit severity
r = patworks.validation.challengeModel(pipe, test.X, "combined", [0.5 1 2], ...
    Combination=combo, Axis=test.Axis, AxisUnits="nm", RequiredChannels=used, ...
    Limit=0.5, NumRepeats=20, CalibrationX=cal.X);
disp(r.Summary(:, ["Severity" "Status" "CriterionMean" "CriterionUpper" "EdgeChannels" "AlarmRate"]))
```

The severities in these examples are **illustrative**, chosen to show the
behaviour of the study, not measured properties of any instrument. A study
that supports a claim takes its ranges from measurements: the wavelength
offset seen between instruments or after service, the resolution (FWHM)
in the instrument's qualification records, the detector noise SD from
replicate scans (`patworks.preprocessing.estimateDetectorNoise`), and the
gain and baseline changes observed on check standards. Record in the study
which ranges are measured and which are illustrative, and keep the axis
units (nm or cm⁻¹) explicit: a shift or FWHM in nm is not the same size in
wavenumbers across the range.

`compareChallenges(rA, rB)` compares two procedures challenged on the same
specimens, sizes, seed and rules. A procedure that fails any size inside
`MandatoryRange` is disqualified, whatever its nominal RMSEP and however
many other sizes it passes; the qualified ones are then ordered by nominal
RMSEP. SNV removes a multiplicative gain exactly, so the SNV pipeline's
predictions do not move; plain PLS qualifies only if its predictions stay
within the limit over the mandatory ±2 %:

```matlab
gains = [-0.04 -0.02 0.02 0.04];
plain = fit(patworks.regression.PLS(NumComponents=4), cal);
snv = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)}), cal);
ra = patworks.validation.challengeModel(plain, test.X, "gain", gains, Limit=0.3, ...
    Y=test.Y, MandatoryRange=[-0.02 0.02]);
rb = patworks.validation.challengeModel(snv, test.X, "gain", gains, Limit=0.3, ...
    Y=test.Y, MandatoryRange=[-0.02 0.02]);
c = patworks.validation.compareChallenges(ra, rb, Names=["PLS" "SNV+PLS"]);
disp(c.Procedures(:, ["Procedure" "Qualified" "NominalRMSEP" "FirstMandatoryFailure" "Rank"]))
disp(c.Decision)
```

Optional detector noise (`NoiseSD`) is one draw from a local seeded stream
shared by every size, so the global random stream is untouched and
reordering or extending the grid leaves each size's result unchanged. A
simulated challenge shows where to look; claims about real instrument
robustness need measured challenges.

## Test whether the model beats chance

```matlab
folds = mod((0:cal.NumSamples-1).', 5) + 1;
workflow = @(X, y) patworks.modelSelection.crossValidate( ...
    patworks.regression.PLS(NumComponents=3), X, y, FoldIDs=folds);
perm = patworks.modelSelection.permutationTest(workflow, cal, NumPermutations=99);
patworks.plot.permutation(perm, StatisticLabel="RMSECV (% Plato)");
```

The workflow returns the whole `crossValidate` result: `permutationTest`
uses its `Score` (the pooled RMSECV) and reads `Direction="auto"` from its
`Scoring` (RMSE: smaller is better). A workflow that returns a plain number
needs `Direction="minimize"` or `"maximize"`.

The histogram is the RMSECV with the responses shuffled; the dark line is
the real RMSECV. A real value far beyond the null distribution means the
model has learned a genuine X–Y relation. The callback must rerun the
**complete** workflow — preprocessing, variable selection and LV choice —
on each permuted response; reusing variables selected on the real responses
tests a different, optimistic procedure.

- p = (r + 1)/(B + 1), where r of B permutations are at least as extreme
  (ties count as extreme); it is never zero. With B permutations, p cannot
  go below 1/(B+1), so 99 permutations cannot reach p < 0.01.
- `ExchangeabilityBlocks` permutes only within blocks; `Groups` moves
  equal-sized groups intact. Justify exchangeability for your design; time
  series are not exchangeable.
- All response columns move together. Each evaluation starts from the same
  temporary seed; the caller's global RNG is restored.

### A fast permutation test for a plain PLS

For a PLS model with a fixed number of LVs and no fitted preprocessing,
build the workflow with `plsCVWorkflow` instead of an anonymous function:

```matlab
workflow = patworks.modelSelection.plsCVWorkflow(NumComponents=3, FoldIDs=folds);
perm = patworks.modelSelection.permutationTest(workflow, cal, NumPermutations=999);
```

`workflow(X, y)` is an ordinary `crossValidate` of
`PLS(NumComponents=3)` (options `Scale`, `Scoring` = `"rmse"`, `"mse"` or
`"r2"`, `Aggregation`), so it works anywhere a workflow does.
`permutationTest` recognises it and computes every shuffled RMSECV from
per-fold Gram matrices instead of refitting (about 10x faster in the
prototype; see [PERFORMANCE.md](PERFORMANCE.md#batched-pls1-resampling)).
The row orders, `ExchangeabilityBlocks`, `Groups`, a supplied `Permutations`
matrix and the p-value are the same as with the exact workflow. Wrapping it
in another function (`@(X, y) workflow(X, y)`) hides it and gives the exact,
slower path.

## Compare two models fairly

```matlab
a = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=3), ...
    cal, FoldIDs=folds);
b = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=5), ...
    cal, FoldIDs=folds);
r = patworks.metrics.pairedModelComparison(a, b, ModelNames=["3 LV" "5 LV"]);
patworks.plot.comparison(r, Units="%");
```

Each point is one held-out sample at (|error A|, |error B|); points below
the 1:1 line favour B. Because both models predict the same samples, the
paired difference is far more precise than comparing two RMSEs. Add
`NumBootstraps` with `BootstrapUnit="specimen"` or `"batch"` for an interval
on ΔRMSE; `View="groups"` shows the difference per batch or split. Models
chosen using these same samples need an outer loop or an independent test
set. Full guide: [PAIRED_MODEL_COMPARISON.md](PAIRED_MODEL_COMPARISON.md).

For a p-value, give the reference values and both models' held-out
predictions to the randomisation test (van der Voet 1994):

<!-- not run: template for your own data -->
```matlab
predA = predict(modelA, test.X);
predB = predict(modelB, test.X);
t = patworks.metrics.randomizationTest(test.Y, predA, predB, Groups=specimen);
fprintf("RMSEP %.3f vs %.3f, p = %.3f\n", t.ScoreA, t.ScoreB, t.PValue);
```

It flips the sign of each sample's difference in squared error at random
(all scans of one `Groups` unit together) and counts how often the mean
difference is at least as large as the observed one, so it assumes no error
distribution. With fewer than six independent units p < 0.05 cannot be
reached. `Tail="left"` tests "B has the smaller error" only;
`Loss="absolute"` compares MAE instead of RMSE. The test asks whether the
two predictions of a unit could be swapped, which is more than an equal
expected error. A model with constant error 1 and a model that is exact
except for an error of 10 in one sample of a hundred have the same expected
RMSE, yet with 60 samples the test gives p ≤ 0.05 in 55 % of simulated
studies, mostly those in which the rare error did not occur. Look for rare
large errors before you read a small p-value as "better".

## Check agreement with the reference method

`patworks.plot.blandAltman(model, test)` plots predicted − reference against
their mean, with the bias and the 95 % limits of agreement, bias ± 1.96 SD
(sample SD, n − 1). It accepts precomputed predictions instead of a model,
e.g. out-of-fold CV predictions. A trend in the cloud means the error
depends on the level (a slope or curvature problem); a funnel means the
error grows with concentration. Whether the limits are acceptable is a
decision about the intended use, not a statistical test.
`patworks.plot.residuals(model, test, Versus="reference")` shows the same
residuals against the reference, the prediction, row order or time.

## Report regression statistics

<!-- not run: template for your own data -->
```matlab
r = patworks.metrics.regressionStatistics(observed, predicted, ...
    Cohorts=cohort, Batches=batchID, ResponseNames=["potency" "moisture"], ...
    NumBootstraps=1000, Seed=42);
r.Summary                                     % one row per cohort and response
r.ByBatch
r.Intervals(r.Intervals.Metric == "Bias", :)
```

`regressionStatistics` uses predictions you supply (it fits nothing). Rows
are observations, columns responses; rows with NaN in either input are left
out for that response and counted in `MissingPairs`. `patworks.plot.predicted`
shows the same numbers on its metrics card (RMSE, SEP, bias, R², slope,
Syx).

| Statistic | Definition (e = predicted − observed) |
| --- | --- |
| N, NumBatches | Usable pairs; batches with at least one pair |
| Bias | mean(e). Positive means over-prediction |
| MAE, RMSE | mean(\|e\|), √mean(e²) |
| SEP | Sample SD of e (n − 1): the bias-corrected error. RMSE² = Bias² + (n−1)/n · SEP² |
| Slope, Intercept | OLS fit of predicted on observed, with intercept |
| Syx | SD of predicted about that line, n − 2 degrees of freedom (ASTM E1655) |
| R² | 1 − Σe² / Σ(observed − mean)² |

SEP needs two pairs and Syx three; a constant reference gives NaN slope,
intercept, Syx and R². The standalone functions are
`patworks.metrics.rmse`, `sep`, `syx`, `slope`, `r2` and `evaluate`.

The sums of squares and cross-products behind these statistics are formed
per response after an exact power-of-two rescale and about a local origin
(the first counted value). The agreement line is fitted in whichever frame
has the smaller rounding error, per response: through the errors (slope =
1 + slope of e on observed), which avoids cancellation when the predictions
track the reference, as long as the largest |e| is no larger than the
spread of the predictions about their first value; otherwise on the
predictions directly (predictions shrunk towards a constant, in much
smaller units, or carrying a bias that is large against their spread,
where e itself is rounded at the scale of the bias). Slope, intercept and
Syx of a response always come from the same frame. The results therefore do not
depend on the units: data multiplied by 10⁻¹⁷⁰ or 10¹⁶⁰ give RMSE, SEP
and Syx multiplied by the same factor and the same R² and slope, and a
large common offset (10¹⁵) does not cancel through a rounded mean. Only a value that itself lies outside the double range (an
MSE of 10³²⁰) overflows. The intercept stays sensitive to an offset: it
changes by −mean(observed) per unit change of the slope.

**Specimens and repeatability.** With one row per scan, pass `SpecimenIDs`
(and `ScanIDs`, `Conditions`, `Batches`). `Summary` weights every scan
equally; `SpecimenSummary` averages the scans of each specimen and weights
specimens equally; `SpecimenMeans` lists them. `Repeatability` is the pooled
within-specimen SD of predictions per cohort, condition and response (a
replicate set shares specimen, condition and batch; each set of n scans adds
n − 1 degrees of freedom). For several cohorts pass these as structs with
one vector per cohort.

**Batch intervals.** `NumBootstraps` (default 0) resamples whole batches
within each cohort and gives percentile limits in `Intervals` (at least two
contributing batches and two finite replicates). They are conditional on the
fitted model: refitting, LV re-selection and repeat-prediction variation are
separate analyses. A batch should be the real independent unit.
`PLSInspector.getValidationStatistics(Batches=...)` runs this for an
inspector's cohorts, and `patworks.plotting.plotRegressionResiduals(r)`
draws residuals per cohort coloured by batch.

For a CV with repeated or partial coverage, decide whether to analyse every
test appearance or one prediction per independent sample.

## Assess an analytical procedure

Method validation asks how precise and accurate one **reported result** is.
A single scan, the mean of three scans of one preparation and the mean of
three preparations have different precision, so start from the reporting
protocol.

<!-- not run: template for your own data -->
```matlab
T = readtable("study.csv", TextType="string");
mapping = struct('Reference', "HPLC", 'Result', "PAT", 'ReportID', "SampleResult");
a = patworks.validation.assessMethodPerformance(T, ColumnMap=mapping, ...
    IndependentUnit="Batch", Units="mg/mL", Scope="intermediate", ...
    ScansPerResult=3, ErrorLimit=0.8, PrecisionLimit=0.25);
a.TestedLevels          % which tested levels meet the criteria
a.Criteria              % evidence and limit behind each decision
a.Design.Notes          % effects that need another experiment
patworks.validation.plotMethodPerformance(a);
r = patworks.validation.writeMethodPerformanceReport(a, "results/study-01");
```

`demoMethodPerformance` simulates four laboratories at five concentrations:
the agreement slope is one and the mean error zero, yet the low and high
levels read high and the centre low — curvature that only the residual plot
reveals. To change the precision scope, scans per result and criteria
interactively, open the Method performance view of
[`patworks.app.Validation`](APPS.md#validation) on the fitted model and its
test rows. For a study table from any method,
`patworks.validation.methodPerformanceApp(...)`, which takes the same
arguments as `assessMethodPerformance`, remains supported (see "Moving from
`methodPerformanceApp` to Validation" in [Apps](APPS.md#validation)).

Study table columns:

| Column | Meaning |
| --- | --- |
| `Result`, `Reference` | One PAT result and accepted reference per row, same units; NaN if missing. Precision-only studies supply `Level` instead of references |
| `ScanID`, `ReportID` | ScanID unique; scans sharing a ReportID are averaged with equal weight into one reported result |
| `Preparation`, `Day`, `Analyst`, `Instrument`, `Lab` | The factors that were varied. An equal Day, Analyst, Instrument or Lab label is the same one in the whole study: write `"LabA-Day1"` when days differ between labs. A Preparation label is counted within its level: the same label at two levels is two preparations. Within one level a Preparation label under more than one Day or Lab, and in the whole study a Day label under more than one Lab, gives the warning `patworks:validation:NestedIdentity` |
| `Level`, `Condition` | Common material for precision contrasts (default: matching references); `Condition` separates whole assessments (e.g. static vs moving) |
| `Role`, `Signal` | `validation` (default), `low-level`, `blank`, `system-check`; optional instrument signal in signal units |

`IndependentUnit` names the column whose units are independent for the claim
(Batch, Lab, ReportID); the effective evidence is the number of independent
units, not scans.

### Precision

| Scope | Variation included |
| --- | --- |
| Scan | Repeat acquisition of one prepared material |
| Repeatability | Fresh preparations under the same conditions, plus scan |
| Intermediate | Repeatability plus the studied day, analyst and instrument changes |
| Reproducibility | Between laboratories plus the within-laboratory contributions |

Each scan is modelled as y = m(level) + Σ_f u_f(ID) + e: fixed level means,
independent zero-mean random effects with variance σ²_f for every
`Preparation`, `Day`, `Analyst`, `Instrument` and `Lab` ID, and a scan error
with variance σ²_scan. Variance components are estimated from pairs of
scans of the same material and condition, where the level mean cancels:

E[(y_i − y_j)²] / 2 = σ²_scan + Σ σ²_f over the factors whose IDs differ.

Pairs are grouped by the exact set of factors they share; the mean half
squared difference of each group is equated with that sum, and the
components are the nonnegative least-squares solution weighted by the
number of pairs (a method-of-moments estimator). It works for crossed,
nested and unbalanced designs; for a balanced nested design it gives the
classical ANOVA estimates of ISO 5725-2 and ISO 5725-3 (when none is
negative). It assumes additive independent effects and equal variance
within scope. The scopes add components: scan = σ²_scan / `ScansPerResult`
(`ScansPerResult` divides **only the scan variance**), repeatability = scan
+ σ²_Preparation, intermediate = repeatability + the day, analyst and
instrument components that vary, reproducibility = intermediate + σ²_Lab.
Confounded factors (analyst always changes with day) still contribute to
their combined scope but cannot be separated; a one-lab study has no
reproducibility. A zero component is a boundary estimate; an unidentifiable
one is NaN.

Precision intervals are parametric bootstrap percentile intervals at the
observed design: `NumSimulations` data sets (default 200; 0 for point
estimates) are drawn with normal effects of the fitted variances from a
private random stream seeded with `Seed` (default 150; the global stream is
not touched), refitted the same way, and the (1 − `Confidence`)/2 and
(1 + `Confidence`)/2 quantiles of each variance give the SD limits. They
are approximate and conditional on the layout and on normality.
`PrecisionByLevel=true` estimates precision per level instead of assuming
constant variance: per reference value, and per `Level` label for rows without a
reference value.

A long assessment can be stopped: `InterruptFcn=fcn` is called as
`stop = fcn(done, total)` before each condition (`done` 0) and after every
bootstrap draw (`done` of `total` = `NumSimulations`), and when it returns
`true` the call stops with `patworks:validation:Interrupted` and returns
nothing. The Validation window uses it for its **Stop** button, Esc and
Ctrl+.. The hook draws no random number and is not kept in `Options`: a
hook that never stops gives a result identical to the call without it.

### Bias, accuracy and linearity

- **Bias** = result − reference; **recovery** = 100 · mean result /
  reference (undefined at zero). Relative measures are unstable near zero.
- **Agreement**: OLS of result on reference (slope, intercept, maximum
  level-mean departure, residual plot). With replicated levels, a lack-of-fit
  F test compares level-mean deviations with pure error. `VarianceRatio`
  λ (PAT error variance / reference error variance) adds a Deming fit
  (Deming 1943; Linnet 1993) when the reference also has appreciable
  error: slope (S_yy − λS_xx + √((S_yy − λS_xx)² + 4λS_xy²)) / (2S_xy) from
  the centred sums of squares and products of reference x and result y,
  intercept ȳ − slope·x̄ (`DemingSlope`, `DemingIntercept`; no interval,
  no criterion).
- **Confidence intervals** for level bias and OLS coefficients use cluster
  sums over independent units with a finite-sample sandwich correction and
  t critical values with m − 1 degrees of freedom for m units: the level
  bias (one parameter) needs at least two independent units at the level,
  the slope and intercept (two parameters) at least three overall. With
  two units the bias interval is valid but wide (t with 1 degree of
  freedom, 12.7 at 95 %).
- **Individual results**: `FutureLower`/`FutureUpper` are normal-theory
  prediction intervals including uncertainty in the mean (at least two
  independent reports per level). `ProjectedLower`/`ProjectedUpper` are
  plug-in limits — level bias ± coverage factor × SD for the chosen scope
  and scan count — that omit estimation uncertainty. Neither is a tolerance
  interval.
- **Criteria**: `BiasLimit`, `ErrorLimit`, `ProjectedErrorLimit` and
  `CheckLimit` are symmetric absolute allowances; `PrecisionLimit` a maximum
  SD; `LinearityLimit` the maximum level-mean departure (three or more
  levels); `SlopeLimits`, `InterceptLimits` two-sided bounds. An interval
  overlapping a limit gives "insufficient evidence". Every limit defaults to
  NaN: not assessed, and no row in `Criteria`. Claims apply to the tested
  levels; extending them requires justification.

### Sensitivity, detection and routine checks

With a `Signal`, `Sensitivity.Slope` is signal per unit concentration. With
blank reports and a nonzero slope, preliminary DL = 3.3 · SD_blank / |slope|
and QL = 10 · SD_blank / |slope|; verify the response near the limit and
inspect `LowLevels`. `SystemChecks` lists every routine check and verdict;
`SystemSuitability` summarises them per condition, separately from the
method assessment. For detection thresholds of a classifier or detector
score see [DETECTION_PERFORMANCE.md](DETECTION_PERFORMANCE.md).

`patworks.metrics.limitOfDetection(model, X, Y)` gives the multivariate
LOD interval of a PLS, PCR or MLR calibration (Allegrini and Olivieri
2014). Its spectral noise variance is `SpectralVariance` when given, else
the mean squared residual of `BlankSpectra`, else the calibration
residuals E: sum(E(:).^2)/((n−1−A)·(p−A)), the degrees of freedom left
after the mean and the A latent variables (as for the pooled residual SD of
SIMCA, Wold 1978). Up to 0.20 that default divided by n·p, which made the
noise variance too small (about 0.68 of it for n = 20, A = 5, p = 200) and
the LOD about 17 % too low when the spectral term dominates. The default
response variance divides by n−A−1 for the same reason; pass
`CVPredictions` for a realistic one.

The LOD assumes a model without bias at low levels, normal independent
errors, and a noise variance that is right for routine spectra. With
`Multiplier=[]` and equal `Alpha` and `Beta`, a sample is judged "detected"
above LOD/2. In a simulation (MLR on two channels, 60 calibration samples,
noise SD 0.1 given correctly) 5.6 % of blanks were then called detected and
4.5 % of samples at the LOD were missed, against 5 % intended; with the noise SD given
as 0.07 the two rates were 14 % and 11 %. `LODMin` to `LODMax` is a range
over sample backgrounds, not a confidence interval. Confirm the limit on
independent blanks and low-level samples with routine backgrounds.

## Spectral repeatability and reproducibility

When a reported result is too variable, the question is what to change:
collect more scans, prepare or sample the material differently, or look at
the instrument, day or laboratory. `assessSpectralPrecision` answers it
from replicate spectra of common materials. It applies the precision
estimator of `assessMethodPerformance` to **every wavelength** (one pass
over all channels), then, with a fixed `Model`, to the prediction of every
scan, and plans the reported result: m scans on each of k preparations.

The balanced nested study below (2 scans × 2 preparations × 2 days × 2
labs) has known answers: the components of channel 1 are 2, 7, 28 and 112,
channel 2 = 2·channel 1 + 7 has four times as much, and the projection
b = [2; −1] is constant, so the predicted result has no variance at all —
a sum of per-wavelength variances (8 times channel 1) would be badly
wrong, because the effects are perfectly correlated across wavelengths.

```matlab
[scan, prep, day, lab] = ndgrid([-1; 1], [-1; 1], [-1; 1], [-1; 1]);
y = 50 + scan(:) + 2*prep(:) + 4*day(:) + 8*lab(:);
study = table(repmat("blend A", 16, 1), findgroups(lab(:), day(:), prep(:)), ...
    findgroups(lab(:), day(:)), findgroups(lab(:)), ...
    VariableNames=["Material" "Preparation" "Day" "Lab"]);
rr = patworks.validation.assessSpectralPrecision([y, 2*y + 7], study, ...
    Model=[1; 0], ScansPerResult=[1 2 4 8], TargetSD=2.8, NumSimulations=0);
rr.Components(:, ["Source" "Variance" "SignedVariance"])
rr.Recommendation(:, ["SingleScanSD" "FloorSD" "FirstScansMeetingTarget" "Decision"])
flat = patworks.validation.assessSpectralPrecision([y, 2*y + 7], study, ...
    Model=[2; -1], NumSimulations=0);
flat.Response.Components.SD'    % all zero: the covariance cancels
```

With one scan per result the repeatability SD of the prediction is 3
(√(2 + 7)); four scans give √(7 + 2/4) = 2.74, and no number of scans goes
below the floor √7 = 2.65 set by the preparations. Four scans per result
are a **projection** here (only two were observed per preparation), which
`rr.Design.Notes` says.

Study table columns, one row per scan (rename with `ColumnMap`):

| Column | Meaning |
| --- | --- |
| `Material` | Common material (required). Only scans of one material are contrasted; equal nominal concentrations are not assumed to be the same material |
| `ScanID` | Unique scan identity. With a `SpectralData`, a study that has `ScanID` is joined one-to-one on `SampleID`; otherwise rows align by order |
| `Preparation`, `Day`, `Analyst`, `Instrument`, `Lab` | Precision factors, read as in `assessMethodPerformance`. An equal Day, Analyst, Instrument or Lab label is the same one in the whole study: write `"LabA-Day1"` when days differ between labs. A Preparation label is counted within its material: the same label in two materials is two preparations. Within one material a Preparation label under more than one Day or Lab, and in the whole study a Day label under more than one Lab, raises `patworks:validation:NestedIdentity` (`assessMethodPerformance` counts Preparation within the level and gives a warning with the same identifier): use labels such as `"Day1-P1"` |
| `Condition` | Separate assessments, e.g. `static` and `moving` presentation |
| `AcquisitionOrder`, `ExclusionReason` | Scan order for the averaging check; a nonempty reason excludes the scan (listed in `Exclusions` with non-finite spectra and missing IDs) |

What the result holds and how to read it:

| Field | Use it to |
| --- | --- |
| `Design.Counts`, `Design.Sources`, `Design.Notes` | See what the layout can separate: aliased factors ("aliased with Analyst"), sources that never vary, scan counts that are projections |
| `Components` | Read the SD spectrum of each source. `Variance` is nonnegative; `SignedVariance` is the unconstrained moment estimate and can be negative (`Boundary`); `Share` is each source's part of the channel-averaged single-scan variance |
| `Precision`, `Response.Precision` | SD by scope for every preparations × scans design; `Includes` lists the terms (`Scan/4 + Preparation`) |
| `Planning`, `Recommendation` | SD of the reported quantity (the prediction, or without a model `"RMS over channels"`, the root-mean-square SD over channels: the root of the channel-mean variance) at `Scope` against scans, its floor, its cost with `Cost=[prep scan]`, the first scan count and the cheapest design that meet `TargetSD`, the cost-optimal scans per preparation √(s²_scan c_prep / (s²_prep c_scan)) and a one-sentence `Decision`. With one scan per preparation, scan and preparation cannot be separated: the floor, scan share and scan counts are NaN and the `Decision` asks for rescans |
| `AveragingCheck`, `Response.AveragingCheck` | Test the 1/m projection: means of consecutive blocks of m rescans (same material and IDs, in `AcquisitionOrder`) should vary by s²_scan/m. A `Ratio` well above 1 means drift or correlated rescans, and more scans will help less than projected |
| `Contrasts`, `Response.Contrasts` | Each condition minus `BaselineCondition` per source, signed, on the materials measured in both |
| `Response.Components` | The same components for the predicted result, with parametric bootstrap intervals (`NumSimulations`, `Seed`; identical to `assessMethodPerformance` on the same predictions) |
| `Components.Lower`/`Upper`, `Precision.Lower`/`Upper` | Per-wavelength bootstrap SD limits with `SpectralIntervals=true` (NaN otherwise) |
| `ByMaterial` | With `ByMaterial=true`: the components and precision of each material alone (`Components`, `Precision`, `Response.Components`, `Response.Precision`, each with a `Material` column) and `Homogeneity` |

Assumptions to check before acting on the numbers:

- **Additive, independent effects with constant variance within a
  condition.** Scatter and path length act multiplicatively, so their
  variance grows with absorbance; very different materials violate this,
  and the pooled estimate is then an average that fits none of them.
  Check with `ByMaterial=true` (below).
- **The model is fixed.** It is never refitted. For a linear model the
  projected components equal b′Σ_f b with the full wavelength covariance of
  each source. For a nonlinear pipeline (SNV, normalised derivatives) they
  describe single-scan predictions, and the 1/m projection assumes the
  predictions, not the spectra, are averaged.
- **"Scan" means what the presentation does.** A static probe rescans the
  same powder; a moving presentation views new powder with every scan, so
  its scan term includes sampling. A moving-minus-static contrast mixes
  detector noise and sampling unless the design separates them.
- **Few levels, wide intervals.** Two days estimate a day variance with one
  degree of freedom per material; read `Response.Components.Upper` before
  concluding that a source is negligible.

**Per material.** `ByMaterial=true` runs the same estimator on each
material's scans alone, within each condition, and adds
`rr.ByMaterial.Homogeneity`: for every source the largest and smallest
material variance (for spectra the channel-mean variance, and the median of
the per-channel ratio) and their `Ratio`. For a predicted response, `Check`
is `"different"` when the bootstrap SD intervals of those two materials do
not overlap, `"consistent"` when they do and `"not tested"` without
intervals; this is a conservative screen, not a formal test. A multiplicative
effect scales the SD with the signal. In the study above, a second
material whose deviations are three times larger has nine times every
component:

```matlab
second = 50 + 3*(y - 50);
both = [study; study];
both.Material(17:32) = "blend B";
both.Preparation(17:32) = both.Preparation(17:32) + 100;
byMaterial = patworks.validation.assessSpectralPrecision([y, 2*y + 7; second, 2*second + 7], both, ...
    Model=[1; 0], ByMaterial=true, NumSimulations=0);
byMaterial.Components.Variance(:, 1)'                        % pooled: 10 35 140 560
byMaterial.ByMaterial.Homogeneity(:, ["Quantity" "Source" "Ratio"])  % 9 everywhere
```

**Intervals for every wavelength.** `SpectralIntervals=true` adds
`Lower`/`Upper` SD spectra to `Components` and `Precision` (off by default:
it refits the components NumSimulations times per channel). Every channel
uses the same standard normal draws as the response bootstrap, scaled by its
own fitted variances, so a channel equal to the predicted result gets the
same interval, and the result does not depend on how channels are blocked
(`MaxMemoryMB`, default 256, bounds the working arrays of one block). The
draws ignore the dependence between channels: the limits hold channel by
channel, not as a simultaneous band, and must not be combined across
channels.

**Report.** `writeSpectralPrecisionReport(rr, folder)` writes `index.html`
(recommendation, design notes, summary tables and one figure per
condition), a CSV per table (summaries over channels and `sd-spectra.csv`,
the SD spectrum of every source in long form), `settings.json` and
`assessment.mat` into a new or empty folder; it never writes into a folder
that holds files.

```matlab
report = patworks.validation.writeSpectralPrecisionReport(rr, tempname);
```

`demoSpectralPrecision` works through a static versus moving powder-blend
study: packing dominates the raw spectral variance, the SNV-PLS model
removes it, and the two presentations need opposite remedies (more cup
fills for static, more scans for moving). `plotSpectralPrecision(rr)` draws
the SD spectra by source, the scans-per-result curve with floor and target,
and the condition contrast. Design and assumptions:
`docs/design/SPECTRAL_PRECISION.md` in the repository.

## Combine models

```matlab
members = {patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)}), ...
    patworks.Pipeline({patworks.preprocessing.SavGol(Derivative=1), patworks.regression.PLS(NumComponents=3)})};
ensemble = patworks.regression.PredictionEnsemble(members, CVWeighting=true).fit(cal.X, cal.Y);
```

`Method="mean"` averages members (uniform, or fixed `Weights`);
`Method="median"` takes the member median. `CVWeighting=true` sets
inverse-error weights from out-of-fold predictions on the training rows
(`NumWeightFolds`, `Seed`, `GroupField`); `CVErrors` stores the pooled MSE.
Weights are fixed and global — not local or stacked. Each member is then
refitted on all training rows; keep each member's learned preprocessing
inside the member. `predictMembers` shows member disagreement, which is not
a calibrated interval: wrap the whole ensemble in `SplitConformalRegressor`
for that.

## Details

- **Reproducibility.** Bootstrap draw b uses an `mrg32k3a` substream of
  `Seed` (default 0), so results are identical for any `NJobs`; the
  global RNG is restored. Permutation and conformal splits use local seeds.
- **Jackknife.** `Jackknife="auto"` runs delete-one-unit (group, block)
  fits when there are at most 2000 units; `"off"` turns BCa into BC
  (`MethodFallback` records it).
- **Alignment.** Loadings and weights are aligned across draws
  (`Alignment="correlation"`: matching and sign flips; `"procrustes"`:
  rotation, `ProcrustesMode`, `AllowReflection`; or `"none"`). With
  `AllowReflection=false` the components are first matched by signed
  correlation (so sign flips are always undone) and only the rotation
  applied after that is kept proper (det +1). Regression
  coefficients and VIP are taken before alignment, so they are not affected
  by sign or rotation.
- **Failures and memory.** Failed draws are counted in `NumValid`,
  `NumFailed` and `Diagnostics`, never silently replaced; more than 5 %
  raises the warning `patworks:modelSelection:FailedReplicates`, and all of
  them the error `patworks:modelSelection:AllReplicatesFailed`. A step that
  selects variables from the data (`FoldPLSSelector`, `IntervalPLSSelector`)
  picks different variables in every replicate, so every replicate fails:
  bootstrap a model with a fixed variable set. `MaxMemoryMB`
  (default 512) bounds the arrays before work starts.
- **Supported templates.** Pipelines may contain spectral corrections,
  derivatives, scalers and orthogonal filters (`EPO`, `GLSW`, `OSC`, ...)
  that keep the variable identity; latent-coordinate steps (PCA, UMAP, t-SNE)
  and nested pipelines are rejected. `Metadata` is static; `SampleMetadata`
  is sliced with every draw.
- **Score limits.** `ScoreGlobalLimits` and `ScoreAsymptoticLimits` from
  bootstrap scores are descriptive reference limits, not simultaneous score
  bands.
- **Coverage claims.** Every interval here assumes the future samples are
  exchangeable with the calibration units. Report the empirical coverage on
  real held-out data with its sample size.

The sup-t band: with bootstrap SD σ*_j at variable j over the active set A,

t_max(b) = max_j |θ*_j(b) − θ̂_j| / σ*_j,  c = quantile_(1−α) of t_max,
band_j = θ̂_j ± c · σ*_j.

## References

- Cochran, W.G. (1977). *Sampling Techniques*, 3rd ed. Wiley, New York.
  Chapter 10: two-stage sampling and the optimum subsample size.
- Efron, B. (1987). Better bootstrap confidence intervals. *Journal of the
  American Statistical Association* 82, 171–185.
  [doi:10.1080/01621459.1987.10478410](https://doi.org/10.1080/01621459.1987.10478410)
- Künsch, H.R. (1989). The jackknife and the bootstrap for general
  stationary observations. *Annals of Statistics* 17, 1217–1241.
  [doi:10.1214/aos/1176347265](https://doi.org/10.1214/aos/1176347265)
- Hall, P., Horowitz, J.L., Jing, B.-Y. (1995). On blocking rules for the
  bootstrap with dependent data. *Biometrika* 82, 561–574.
- Mammen, E. (1993). Bootstrap and wild bootstrap for high dimensional
  linear models. *Annals of Statistics* 21, 255–285.
  [doi:10.1214/aos/1176349025](https://doi.org/10.1214/aos/1176349025)
- Babamoradi, H., van den Berg, F., Rinnan, Å. (2013). Bootstrap based
  confidence limits in principal component analysis — a case study.
  *Chemometrics and Intelligent Laboratory Systems* 120, 97–105.
  [doi:10.1016/j.chemolab.2012.10.007](https://doi.org/10.1016/j.chemolab.2012.10.007)
- Kim, B., Xu, C., Barber, R.F. (2020). Predictive inference is free with
  the jackknife+-after-bootstrap. *Advances in Neural Information Processing
  Systems* 33, 4138–4149.
- Angelopoulos, A.N., Bates, S. (2021). A gentle introduction to conformal
  prediction and distribution-free uncertainty quantification.
  [arXiv:2107.07511](https://arxiv.org/abs/2107.07511)
- Phipson, B., Smyth, G.K. (2010). Permutation p-values should never be
  zero. *Statistical Applications in Genetics and Molecular Biology* 9(1),
  Article 39. [PubMed 21044043](https://pubmed.ncbi.nlm.nih.gov/21044043/)
- Bland, J.M., Altman, D.G. (1986). Statistical methods for assessing
  agreement between two methods of clinical measurement. *The Lancet* 327,
  307–310.
- ASTM E1655, Standard Practices for Infrared Multivariate Quantitative
  Analysis.
- ISO 5725-2:2019. Accuracy (trueness and precision) of measurement methods
  and results — Part 2: Basic method for the determination of
  repeatability and reproducibility of a standard measurement method.
- ISO 5725-3. Accuracy (trueness and precision) of measurement methods and
  results — Part 3 (intermediate precision).
- Deming, W.E. (1943). *Statistical Adjustment of Data*. Wiley.
- Linnet, K. (1993). Evaluation of regression procedures for methods
  comparison studies. *Clinical Chemistry* 39, 424–432.
- ICH Q2(R2) Validation of Analytical Procedures (2023).
  [database.ich.org](https://database.ich.org/sites/default/files/ICH_Q2%28R2%29_Guideline_2023_1130_ErrorCorrection_2025.pdf)
- NIST/SEMATECH e-Handbook of Statistical Methods, measurement process
  characterization: measurement variability.
  [itl.nist.gov](https://www.itl.nist.gov/div898/handbook/mpc/section4/mpc44.htm)
- IUPAC Gold Book, sensitivity.
  [goldbook.iupac.org](https://goldbook.iupac.org/terms/view/08124)

The bootstrap code keeps the lineage of the University of Copenhagen
chemometrics group; see the [KU provenance notice](../third_party/KU_PROVENANCE_NOTICE.md).

## See also

- [VALIDATION.md](VALIDATION.md) — RMSEC, RMSECV, RMSEP and nested CV.
- [MODEL_SELECTION.md](MODEL_SELECTION.md) — selection stability.
- [PAIRED_MODEL_COMPARISON.md](PAIRED_MODEL_COMPARISON.md) and
  [VALIDATION_REPORTS.md](VALIDATION_REPORTS.md) — reports.
- [DETECTION_PERFORMANCE.md](DETECTION_PERFORMANCE.md) — detection limits for
  multivariate methods.
- Learn: [Beer prediction intervals](../examples/learn/beerPredictionIntervals.m),
  [Beer bootstrap uncertainty](../examples/learn/beerBootstrapUncertainty.m),
  and the [tablets walkthrough](../examples/tabletsChemometricWalkthrough.m)
  (sections 5, 9 and 10).
- Demos: `demoBootstrapWorkflows`, `demoSubspaceAndBootstrap`,
  `demoUncertaintyFusion`, `demoPairedModelComparison`,
  `demoMethodPerformance`.
