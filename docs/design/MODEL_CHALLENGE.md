# Model challenge studies (design)

Status: second version (`patworks.validation.challengeModel`,
`patworks.validation.compareChallenges`, `patworks.validation.plotChallenge`).
Source of the requirements: the implementation handover, section 6 "Stress
testing and robustness", and its "After the first sweep" paragraph
(resolution broadening, noise, combined disturbances, the response curve).

## Decision the study supports

Which plausible, physically meaningful disturbance makes one already
fitted analytical procedure fail on a declared held-out set, how far from
nominal the procedure keeps meeting a prespecified criterion in each
direction, and how many of the failures the model's own diagnostics
(Hotelling T² and Q) would have caught.

A challenge study **evaluates an unchanged procedure**. Nothing is fitted
or refitted: the fitted model (or `Pipeline`) and its preprocessing are
used as they are, and the disturbance is applied to the **raw spectra**,
the physical point where an instrument error enters, before the fitted
pipeline. This is the opposite of training augmentation
(`+patworks/+augmentation`), which changes the calibration data a model
learns from. The augmenters were inspected and are not reused: they are
`Transformer` steps with random draws per call and wrap-around or
edge-padding conventions chosen for training, while a challenge needs a
deterministic disturbance of declared size, no circular wrapping and no
edge extrapolation.

`propagateSpectralUncertainty` answers a different question (the spread
of predictions under random instrument errors of a given SD, with a
second-order Taylor shift). A challenge sweeps one disturbance of known
size in both directions and judges each size against a criterion.

## Architecture

```
challengeModel(model, X, disturbance, severity, Limit=..., ...)
  1  validate inputs, resolve the axis, the required channels and the grid
     (sorted, duplicates removed, 0 added when missing)
  2  original predictions of the raw X                      (no disturbance)
  3  check that the non-required channels do not move the predictions
  4  optional: fit HotellingT2 and QResiduals detectors on CalibrationX
     (they wrap the fitted model; neither refits it)
  5  for each severity s:
        Xd = disturb(X, s)      deterministic components in physical order:
                                broadening, shift, gain, offset, tilt
        lost channels -> NaN; required lost -> abstain (or error)
        for each repeat r = 1..R (only r = 1 when nothing is random):
            Xs = Xd + noise component (s-scaled standard draw of repeat r)
            lost, not required channels -> undisturbed value
            + detector noise NoiseSD (draw of repeat r, the same for all s)
            predictions, change from original, T²/Q
  6  per severity: pooled bias, RMSEP, change, worst sample, failed scans,
     alarms, silent failures; per repeat the criterion value; its mean and
     upper quantile; status (pass / fail / unevaluated) on the upper quantile
  7  boundaries: contiguous passing range on each side of nominal
  8  mandatory range -> Qualified
compareChallenges(resultA, resultB)
  same design and specimens -> disqualify on any mandatory non-pass,
  then order the qualified procedures by nominal RMSEP
```

All three functions return or read plain structs and tables; no figure
is needed to read the result. `plotChallenge(result)` draws only values
that are in the result (`Summary`, `PassingRange`, `Design`).

## Disturbances (severity `s`, nominal `s = 0`)

| Disturbance | Challenged spectrum | Units of `s` |
| --- | --- | --- |
| `"shift"` | `x_s(a) = x(a - s)`: a feature at `a0` moves to `a0 + s` | axis units (`AxisUnits`) |
| `"gain"` | `(1 + s) x` (path length, source intensity) | relative gain; `s > -1` |
| `"offset"` | `x + s` | X units |
| `"tilt"` | `x + s z`, `z = (a - mid)/half` in `[-1, 1]` | X units at the upper axis end (`-s` at the lower end) |
| `"broadening"` | `x` convolved with a Gaussian of FWHM `s` on the axis | FWHM in axis units; `s >= 0` |
| `"noise"` | `x + s e`, `e` a standard normal draw per scan and channel | SD in X units; `s >= 0` |
| `"combined"` | the components of `Combination` in physical order (below) | the common scale `s`; component `c` has size `Combination.c * s` |

Worked sign example: with `Axis` in nm and `s = +2`, a band measured at
1500 nm by the reference instrument is reported at 1502 nm.

**Shift interpolation.** Linear interpolation of each spectrum on the
declared grid (`interp1`, linear). The grid must be strictly monotonic
(increasing or decreasing); otherwise `patworks:validation:UnsupportedAxis`.
A target position outside `[min(Axis), max(Axis)]` has no support: that
channel is **lost** and set to NaN. There is never extrapolation or
circular wrapping. Lost channels are reported per severity
(`LostChannelIndex`, `Summary.LostChannels`).

**Broadening (resolution loss).** A Gaussian instrument line shape of
full width at half maximum `s` (axis units; `sigma = s / (2 sqrt(2 ln 2))`)
convolved with each raw spectrum on the declared axis:

    x_s(a_j) = sum_k w_jk x(a_k),  w_jk = K(a_j - a_k) d_k / sum_k' K(a_j - a_k') d_k'

with `K` the Gaussian truncated at `|a_j - a_k| <= 8 sigma` (the omitted
tail is below 1e-15 of the kernel) and `d_k` the channel width (half the
distance between the neighbours; at an end, the distance to the one
neighbour), so a non-uniform axis is integrated correctly. The axis must
be strictly monotonic (`UnsupportedAxis` otherwise). **Edges:** the kernel
is truncated at the ends of the measured axis and renormalised to unit
sum: no wrap-around, no extrapolation, no padding. Such channels are not
lost (they keep a weighted mean of measured channels) but they are biased
towards the interior, so a channel is reported as an **edge channel** when
more than 0.1 % of its continuous kernel lies outside `[min(Axis),
max(Axis)]` (`EdgeChannelIndex`, `Summary.EdgeChannels`; within about
3.09 sigma of an end). Closed form used by the tests: a Gaussian band of SD
`sigma_b` becomes a Gaussian of SD `sqrt(sigma_b^2 + sigma^2)` with the
same area, away from the edges (on a grid finer than the kernel the
discrete sum equals the integral to rounding). A kernel whose 8 sigma
radius is below the channel spacing leaves the spectrum unchanged. `s < 0` (sharpening) is not a broadening:
`patworks:validation:InvalidSeverity`.

**Noise.** Additive Gaussian noise with SD `s` in X units. Repeat `r`
draws one standard normal matrix `E_r` (scans by channels) from the local
`mrg32k3a` stream (seed `Seed`, substream `2r`), and size `s` adds
`s E_r`: common random numbers, so the result of every severity is
independent of the grid order and of the other severities, and the first
repeat of an `R`-repeat study equals the single-repeat study. `s < 0` is
`InvalidSeverity`. The detector noise `NoiseSD` is separate: a background
noise of fixed SD added at every severity (substream `2r - 1`, so repeat 1
keeps the first version's substream 1).

**Combined disturbances.** `disturbance = "combined"` with
`Combination=struct(name=coefficient, ...)`, names from `broadening`,
`shift`, `gain`, `offset`, `tilt`, `noise`. At severity `s` component `c`
has size `Combination.c * s` (one common severity scale; a scenario is one
grid point). The components are always applied in the physical order of a
spectrometer, whatever the field order of the struct:

    broadening (line shape) -> shift (axis) -> gain (intensity)
      -> offset, tilt (baseline) -> noise (detector)

The order matters: gain then offset gives `(1 + g) x + o`, offset then gain
would give `(1 + g)(x + o)`. Each component's own constraints apply to its
size over the whole grid (gain `> -1`, broadening and noise `>= 0`). A
component whose size is 0 is skipped, so `s = 0` is the identity.
`Combination` with any other disturbance, an unknown name or a non-finite
or non-scalar coefficient is `patworks:validation:InvalidCombination`.
Explicit scenario lists (component sizes not proportional to one scale)
are not supported in this version.

**Required channels.** `RequiredChannels` declares which raw channels the
procedure depends on (default all). A lost required channel makes every
scan of that severity an **abstention** (no prediction, NaN), or, with
`EdgePolicy="error"`, raises `patworks:validation:UnsupportedAxis`. A lost
channel that is not required (for example outside an `IndexSelector` or
`RangeSelector` crop at the start of the pipeline) keeps its undisturbed
value, so the pipeline receives finite input. Because that substitution
would hide a real dependence, the function first verifies the declaration:
it replaces every non-required channel of the original X with a different
finite value and requires identical predictions (relative tolerance 1e-9);
otherwise `patworks:validation:RequiredChannelsInfluence`.

Because one axis serves all scans, a shift loses the same channels for every
scan: abstention is all or nothing per severity in this version.

**Nominal identity.** At `s = 0` the raw spectra are passed unchanged (no
interpolation, convolution, multiplication, addition or noise is
performed, for every disturbance including `"combined"`), so the
challenged predictions at nominal equal the original predictions exactly
(tolerance 0) for a deterministic model without `NoiseSD`. `NominalIdentityError`
reports the largest absolute difference so that a stochastic predictor is
visible.

## Repeats

`NumRepeats=R` (default 1) repeats the study with independent noise draws
(both the `"noise"` component and `NoiseSD`). Without any random element
the repeats would be identical, so only one is computed and copied. Per
severity and repeat the criterion value is computed as in the single study
(`RepeatCriterion`, severities by repeats). `Summary.CriterionMean` is its
mean over the repeats and `Summary.CriterionUpper` its upper empirical
quantile at `RepeatQuantile` (default 0.95): the `ceil(q R)`-th smallest
value, no interpolation, so with `R = 1` it is the single value. The status
is judged on `CriterionUpper` (`CriterionValue = CriterionUpper`): a
severity passes when the criterion stays within the limit in at least the
fraction `q` of the repeats. The per-scan arrays become scans by
severities by repeats; `Abstained` stays scans by severities (an
abstention does not depend on the draw). With `R = 1` every number of the
first version is reproduced.

## Outcomes per severity (`Summary`, one row per severity)

Denominators are explicit columns, never implied. With `R > 1` repeats,
every count except `NumSamples` and `NumAbstained` counts scan-repeats,
pooled over the repeats: `NumEvaluations = (NumSamples - NumAbstained) * R`
scan-repeats were predicted, `NumPredicted` of them finite and
`NumNonFinite` not, and `Coverage = NumPredicted / (NumSamples * R)`. Bias,
RMSEP, mean and largest change are pooled over the finite scan-repeats.
With `R = 1` these are the scan counts of the single study:

* `NumSamples`, `NumPredicted` (scans with a finite prediction),
  `NumAbstained`, `NumNonFinite` (scans predicted as NaN or Inf),
  `NumEvaluations`, `Coverage = NumPredicted/NumSamples`
* `NumWithReference` (predicted scans with a finite reference)
* `Bias = mean(pred - y)`, `RMSEP` over `NumWithReference`; NaN without references
* `MeanChange`, `MaxAbsChange` (change from the original prediction of the
  same scan), `WorstSample` (row with the largest absolute change)
* `CriterionValue`: `MaxAbsChange` or `RMSEP`, per `Criterion`
* `NumFailedSamples`: scans whose own value exceeds `Limit`
  (`|change| > Limit`, or `|pred - y| > Limit` for `MaxRMSEP`). A severity
  that fails its criterion always has at least one failed scan, because
  `RMSEP <= max |pred - y|`.
* `NumAlarms`, `NumT2Alarms`, `NumQAlarms`: predicted scans above the
  Hotelling T² prediction limit (new-row F form) or the Q limit
  (Jackson-Mudholkar) of the **fitted** model, from detectors fitted on
  `CalibrationX`; NaN when no diagnostics were requested.
* `NumRepeats`, `CriterionMean`, `CriterionUpper` (see
  Repeats); `EdgeChannels` (broadening edge channels).
* `FailureRate = NumFailedSamples / NumEvaluations`, `AlarmRate`,
  `T2AlarmRate`, `QAlarmRate` (alarms over `NumEvaluations`; NaN without
  diagnostics or predictions): the values of the plot's second panel.
* `NumSilentFailures`: failed scans with no alarm; `Detection` is
  `"silent"`, `"partly silent"`, `"detected"`, `"not assessed"` or `""`
  (no failed scan).

Per-scan matrices (`ChallengedPrediction`, `Change`, `Abstained`,
`FailedSample`, `T2`, `Q`, `Alarm`) keep every number behind the table.

**Non-finite predictions.** A scan that was not abstained but whose
prediction is NaN or Inf (a log or SNV step meeting a negative or flat
disturbed spectrum) delivered no usable result. It is a failed scan
(`FailedSample`, `NumFailedSamples`), it is not covered, and it is left out
of the criterion value, bias, RMSEP and the change statistics, which are
computed over the finite predictions only. Any non-finite prediction fails
its severity, whatever `MinCoverage`, so a severity at which every
prediction is NaN is a `"fail"`, never `"unevaluated"`.

**Status.** `"fail"` when `CriterionValue > Limit`,
`Coverage < MinCoverage` (default 1: an abstention is a failure to deliver a
result; a low error on a narrow accepted subset must not look like a pass)
or `NumNonFinite > 0`; `"unevaluated"` when nothing was predicted because
every scan abstained and `MinCoverage = 0` allows it; otherwise `"pass"`.
`FailureReason` lists `criterion`, `coverage` and `non-finite prediction`
as they apply. The boundary interpretation says "fails at" or "is
unevaluated at" accordingly.

## Boundaries

From nominal outwards, separately in each direction, the passing range
ends at the first severity that is not `"pass"`. A later isolated pass
does not bridge it; such passes are counted (`PassesBeyondFailure`) but
never extend the range. When no severity on a side fails, the side is
**unresolved**: `FirstFailingSeverity` is NaN, `Resolved` is false and
`TestedExtreme` is the boundary that was tested, not a limit of the
procedure. When nominal itself does not pass, the passing range is empty
(`LastPassingSeverity` NaN on both sides).

## Comparing procedures

`compareChallenges(A, B)` requires the same specimens (fingerprint of X,
references), disturbance, combination, grid, axis, noise and seed, number
of repeats and their quantile, criterion, limit,
mandatory range and coverage rule; otherwise
`patworks:validation:ChallengeMismatch`. The required channels may differ
(they belong to the procedure), and so may `Response`: it is a column
index into each model's own predictions, which can legitimately differ;
the response is matched through the references. A procedure with **any** non-pass inside
`MandatoryRange` is disqualified, regardless of its nominal RMSEP and of
how many severities it passes elsewhere. Qualified procedures are
ordered by nominal RMSEP; the number of criteria or severities passed is
never used to rank.

## Response curve (`plotChallenge`)

Left panel: the criterion value against severity (with repeats, the upper
quantile judged and the mean), the limit (coral red), the contiguous
passing range shaded separately on each side of nominal (green; nothing is
shaded on a side whose range is empty), failed severities marked by how
the diagnostics saw them (detected; silent or partly silent; not
assessed) and severities with abstentions marked at the limit. Right
panel: per severity the fraction of evaluated scans that failed and that
raised an alarm (any, T², Q), with the nominal false-alarm rate
`1 - Confidence` of each statistic for reference; without diagnostics only
the failure rate. Every drawn value is a column of `Summary`, an element
of `PassingRange` or `Design.Limit`/`Design.Confidence`.

## Reproducibility

The stochastic elements are the detector noise (`NoiseSD`) and the
`"noise"` component. Repeat `r` draws them from a local `mrg32k3a` stream
(`patworks.internal.mcStreams`, seed `Seed`, substreams `2r - 1` and `2r`)
and uses the same draws at every severity: common random numbers, so the
difference between severities is the disturbance alone, and reordering or
extending the severity grid, or adding repeats, leaves the result of every
severity and earlier repeat unchanged. The global random stream is not used or changed. The
fitted model is a value object and is not modified (no fit is called on
it; the detectors wrap a copy).

## Assumptions

* X are raw spectra of the declared held-out set, in rows, on the axis
  the procedure was fitted on, complete (finite).
* One response is judged (`Response`, default 1).
* The procedure's `predict` is deterministic and row-wise (one scan's
  prediction does not depend on the other scans).
* Diagnostics are available for models `HotellingT2` and `QResiduals`
  accept (PLS, PCA and their rotated/sparse forms, alone or ending a
  `Pipeline`); any other model with `CalibrationX` raises
  `patworks:validation:DiagnosticsUnavailable`.
* Simulated disturbances motivate experiments; measured instrument
  challenges are needed to claim real-world robustness. The guide says so.

## Out of scope (later)

* Measured disturbance profiles; explicit scenario lists for combined
  disturbances; per-scan disturbances and partial abstention; non-Gaussian
  line shapes and wavelength-dependent resolution or noise.
* Parallel execution of repeats.
* Matching specimens by ID across procedures with different eligibility
  (both procedures must see the same rows in this version).
* Reference uncertainty, R&R and applicability-domain integration; an
  HTML report of the study.
* Separating detector faults, sampling variation and composition changes
  when interpreting a failure.
