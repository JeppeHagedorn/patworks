# Model challenge studies (design)

Status: first version (`patworks.validation.challengeModel`,
`patworks.validation.compareChallenges`). Source of the requirements: the
implementation handover, section 6 "Stress testing and robustness".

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
        Xs = disturb(X, s)      shift | gain | offset | tilt, at the raw level
        lost channels -> NaN; required lost -> abstain (or error)
        + common detector noise (optional, seeded, the same draw for all s)
        predictions, change from original, bias, RMSEP, worst sample,
        criterion value, failed samples, T²/Q alarms, silent failures
  6  status per severity (pass / fail / unevaluated)
  7  boundaries: contiguous passing range on each side of nominal
  8  mandatory range -> Qualified
compareChallenges(resultA, resultB)
  same design and specimens -> disqualify on any mandatory non-pass,
  then order the qualified procedures by nominal RMSEP
```

Both functions return plain structs and tables; no figure is needed to
read the result (a plot can be added later on top of `Summary`).

## Disturbances (severity `s`, nominal `s = 0`)

| Disturbance | Challenged spectrum | Units of `s` |
| --- | --- | --- |
| `"shift"` | `x_s(a) = x(a - s)`: a feature at `a0` moves to `a0 + s` | axis units (`AxisUnits`) |
| `"gain"` | `(1 + s) x` (path length, source intensity) | relative gain; `s > -1` |
| `"offset"` | `x + s` | X units |
| `"tilt"` | `x + s z`, `z = (a - mid)/half` in `[-1, 1]` | X units at the upper axis end (`-s` at the lower end) |

Worked sign example: with `Axis` in nm and `s = +2`, a band measured at
1500 nm by the reference instrument is reported at 1502 nm.

**Shift interpolation.** Linear interpolation of each spectrum on the
declared grid (`interp1`, linear). The grid must be strictly monotonic
(increasing or decreasing); otherwise `patworks:validation:UnsupportedAxis`.
A target position outside `[min(Axis), max(Axis)]` has no support: that
channel is **lost** and set to NaN. There is never extrapolation or
circular wrapping. Lost channels are reported per severity
(`LostChannelIndex`, `Summary.LostChannels`).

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
interpolation, multiplication or addition is performed), so the challenged
predictions at nominal equal the original predictions exactly (tolerance
0) for a deterministic model without `NoiseSD`. `NominalIdentityError`
reports the largest absolute difference so that a stochastic predictor is
visible.

## Outcomes per severity (`Summary`, one row per severity)

Denominators are explicit columns, never implied:

* `NumSamples`, `NumPredicted` (scans with a finite prediction),
  `NumAbstained`, `NumNonFinite` (scans predicted as NaN or Inf),
  `Coverage = NumPredicted/NumSamples`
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
references), disturbance, grid, axis, noise and seed, criterion, limit,
mandatory range and coverage rule; otherwise
`patworks:validation:ChallengeMismatch`. The required channels may differ
(they belong to the procedure), and so may `Response`: it is a column
index into each model's own predictions, which can legitimately differ;
the response is matched through the references. A procedure with **any** non-pass inside
`MandatoryRange` is disqualified, regardless of its nominal RMSEP and of
how many severities it passes elsewhere. Qualified procedures are
ordered by nominal RMSEP; the number of criteria or severities passed is
never used to rank.

## Reproducibility

The only stochastic element is optional detector noise (`NoiseSD`). It is
drawn once from a local `mrg32k3a` stream (`patworks.internal.mcStreams`,
seed `Seed`, substream 1) and added to every severity: common random
numbers, so the difference between severities is the disturbance alone,
and reordering or extending the severity grid leaves the result of every
severity unchanged. The global random stream is not used or changed. The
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

* Combined disturbances, resolution broadening, noise sweeps, measured
  disturbance profiles; per-scan disturbances and partial abstention.
* Repeats with several noise draws and their summary; parallel execution.
* Matching specimens by ID across procedures with different eligibility
  (both procedures must see the same rows in this version).
* Reference uncertainty, R&R and applicability-domain integration; a plot
  and an HTML report of the study.
* Separating detector faults, sampling variation and composition changes
  when interpreting a failure.
