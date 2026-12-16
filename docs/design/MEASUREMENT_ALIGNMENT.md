# Measurement alignment: which scans represent a sample, and when its result is known

**Function:** `patworks.monitoring.alignMeasurements(scans, samples, window)`.
**Scope:** ordinary tables of scans and of samples/assays from one or more
runs; a fixed transport lag and a bounded aggregation window. No
`ProcessRun` class: the relationships live in two tables and the result
struct. A class is worth introducing only when several real workflows need
the same relationships.
**Siblings:** `replayReferenceRun` and `traceRunPrediction` (reference-scan
CLS replay). Their timing vocabulary is reused: `SampleTime` is when the
material was taken, `AvailableTime` when its result was known.

## 1. Questions answered

1. Which scans (and with which weights) represent the material of each
   sample? Retrospective alignment.
2. For a prediction made at time t, which samples could already have been
   used to update a model? Causal availability.

Both answers are indices, weights and times. The function never preprocesses
or predicts. Given `Values=` (one row per scan) it also returns the weighted
mean of those rows per sample; whether these rows are spectra or predictions
is the caller's decision (section 6).

## 2. Inputs

| Table | Required columns | Optional columns |
| --- | --- | --- |
| `scans` | `RunID`, `ScanID`, `ScanTime` | `ExposureStart`, `ExposureEnd` (both or neither), `Sequence` (acquisition counter), `Excluded` (logical) |
| `samples` | `RunID`, `SampleID`, `SampleTime` | `AvailableTime` (required when `Causal=true`), `Role` (`"calibration"` or `"evaluation"`), `Value`, any other columns (kept) |

* IDs: numeric, text or categorical; `(RunID, ScanID)` and
  `(RunID, SampleID)` must be unique (`patworks:monitoring:AlignID`).
* **Matching key is `RunID`.** A sample is matched only to scans of its own
  run. Two runs whose local clocks overlap (both start at 0 s) never
  exchange scans.
* **Clock.** Every time column of both tables uses one clock type: numbers,
  durations or datetimes (datetimes all with or all without a time zone).
  A mixture is `patworks:monitoring:AlignClock`. Numeric times are in
  `TimeUnit` (`"seconds"` by default, or `"minutes"`, `"hours"`); numeric
  `Lag` and `window` are in `TimeUnit` for every clock type, duration values
  are converted.
* **Time integrity of scans** (per run): `ScanTime` must be present and
  finite (`AlignClock`); two scans with the same time are
  `patworks:monitoring:AlignDuplicateTime`; with a `Sequence` column, times
  must strictly increase with `Sequence`, otherwise
  `patworks:monitoring:AlignReversedClock`. Without `Sequence` the rows are
  ordered by time, so a reversed clock cannot be seen (documented
  limitation; supply `Sequence` from the instrument's counter). Row order of
  either table never changes a result.
* Exposure: `ExposureEnd > ExposureStart`, both finite, else
  `patworks:monitoring:AlignExposure`. Exposures of successive scans may
  overlap or leave gaps.
* Samples: a missing `SampleTime` is reported (unmatched, "missing sample
  time"), not an error. `AvailableTime < SampleTime` is `AlignClock`.

## 3. Sign convention and the window

`Lag` is the transport time from the scanning point (sensor) to the
sampling point. The material of a sample taken at `SampleTime` passed the
sensor at

    CorrectedTime = SampleTime - Lag

**Worked example.** Material needs 35 s to travel from an upstream sensor to
the sampling point (`Lag = 35`). A downstream sample taken at 100 s
corresponds to upstream time 100 - 35 = 65 s. With a symmetric 10 s window
the scans that represent it are those in

    [CorrectedTime - window/2, CorrectedTime + window/2) = [60, 70) s

**Boundary rule: start included, end excluded.** A scan stamped at exactly
60 s belongs to this sample; a scan at exactly 70 s does not (it belongs to
a window starting at 70 s). Consecutive windows therefore tile time without
double counting. A negative `Lag` means the sensor is downstream of the
sampling point. `window` must be positive and finite
(`patworks:monitoring:AlignWindow`).

**Membership.**

* Without exposure columns a scan is a point at `ScanTime`; it belongs when
  `WindowStart <= ScanTime < WindowEnd`.
* With exposure columns a scan is the interval `[ExposureStart,
  ExposureEnd)`; it belongs when the overlap with the window has positive
  length, `min(ExposureEnd, WindowEnd) - max(ExposureStart, WindowStart) >
  0`. Touching intervals (an exposure ending at 60 s) do not belong.
* A scan with `Excluded = true` that would belong is listed in the audit
  with weight 0 and note "excluded scan"; it does not count as support.

## 4. Aggregation

| `Aggregation` | Weight of contributing scan j | Needs exposures |
| --- | --- | --- |
| `"mean"` (default) | `1/n`: arithmetic mean of the n contributing scans | no |
| `"overlap"` | `o_j / sum(o)`, `o_j` = overlap of exposure j with the window | yes |

Example (window [60, 70)): exposures [58, 61), [62, 63) and [65, 72) overlap
by 1, 1 and 5 s. `"mean"` weights are 1/3 each; `"overlap"` weights are 1/7,
1/7 and 5/7. Overlapping exposures are weighted independently (their common
time counts once per scan).

No interpolation is done: a scan contributes as measured or not at all.

## 5. Support, coverage and unmatched samples

* `NumScans` = contributing (not excluded) scans.
* `Coverage` = length of the union of the contributing exposures inside the
  window, divided by the window (0 to 1). NaN without exposures. In the
  example above, coverage = (1 + 1 + 5)/10 = 0.7.
* `MinScans` (default 1) and `MinCoverage` (default 0; above 0 it needs
  exposures, `AlignExposure`).
* A window that starts before the run's first scan (exposure start) or ends
  after its last scan (exposure end) is **truncated**: data outside the
  record cannot be known.

Every sample gives exactly one row of `Matched`, in the input order:

| `Status` | When | `Adequate` |
| --- | --- | --- |
| `"matched"` | at least one scan, no support problem | true |
| `"inadequate support"` | at least one scan, but fewer than `MinScans`, coverage below `MinCoverage` or a truncated window; `Reason` lists each problem | false |
| `"unmatched"` | no contributing scan; `Reason` is one of "missing sample time", "run has no scans", "window before the run's scans", "window after the run's scans", "only excluded scans in window", "no scans in window (gap)" | false |

Matches with inadequate support are kept and flagged, never dropped. Gaps
are preserved: nothing is filled in.

## 6. Spectra or predictions

`Values=` takes one numeric row per scan and returns
`Averaged(i,:) = sum_j w_ij * Values(j,:)` over the contributing scans of
sample i (NaN rows for unmatched samples; a NaN in a contributing row
propagates). The weights are linear, so for a linear pipeline (centering,
linear baseline, derivative, PLS) averaging spectra before the pipeline and
averaging predictions after it give the same result. For nonlinear steps
(SNV, MSC, log transforms, nonlinear models) they differ. PATworks
recommends averaging **predictions after the model** when comparing to an
assay (each scan is preprocessed as at calibration) and averaging spectra
only for building calibration sets with a stated reason. The result records
neither choice; the caller states it.

## 7. Causal mode

A reference value can update a model only once (a) its result is known and
(b) every scan it is paired with has been acquired:

    UsableFrom = max(AvailableTime, latest end of a contributing scan)

(scan end = `ExposureEnd`, or `ScanTime` without exposures). It is usable by
a prediction made at time t only when `UsableFrom < t`, strictly earlier. A
result that arrives at the same instant as a prediction cannot be ordered
before it, so it first affects a later prediction. This agrees with
`replayReferenceRun`, where an equal-time result first affects the next
scan.

`Causal=true` requires `AvailableTime`, adds `UsableFrom` and
`UpdateStatus` to `Matched` ("usable", "evaluation only", "unknown
availability", "unmatched", "inadequate support"), and returns
`Availability`: one row per prediction time (every scan by default, or the
rows of `PredictionTimes=`, a table with `RunID` and `Time`) with the usable
calibration samples (`AvailableSampleIDs`, sorted by sample time then ID),
the samples already taken but not yet usable (`PendingSampleIDs`), and the
latest usable sample and its `Value` when the samples have a numeric `Value`
column.

**Example.** An assay sampled at 100 s and reported at 180 s is pending for
predictions at 120 s and at 180 s (the tie) and available to any prediction
after 180 s.

**Leakage guarantee.** A row of `Availability` at time t depends only on
samples with `SampleTime <= t` (UsableFrom >= AvailableTime >= SampleTime),
so changing, adding or removing any sample taken after t leaves it
bitwise unchanged. Evaluation samples never appear as available.

Tuning `Lag` or `window` (e.g. by maximising agreement) is a fit: do it on
training runs only.

## 8. Outputs

`R = alignMeasurements(...)` is a struct:

* `Matched` - one row per sample (input order): the sample's columns, then
  `CorrectedTime`, `WindowStart`, `WindowEnd`, `NumScans`, `Coverage`,
  `Adequate`, `Status`, `Reason` (and `UsableFrom`, `UpdateStatus` when
  causal).
* `Audit` - one row per sample and candidate scan (contributing or
  excluded), and one row with a missing `ScanID` for each sample without
  candidates: `RunID`, `SampleID`, `ScanID`, `ScanRow` (row of the input
  `scans`), `Included`, `Weight`, `Overlap`, `ScanTime`, (`ExposureStart`,
  `ExposureEnd`), `SampleTime`, `CorrectedTime`, `WindowStart`,
  `WindowEnd`, `Lag`, `Coverage`, `Note`. Rows are ordered by sample (input
  order) then scan time, so contributor identities do not depend on row
  order of the inputs.
* `Weights` - sparse samples-by-scans matrix of the weights (rows of
  `samples`, columns of `scans`).
* `Averaged` - the weighted means of `Values` (`[]` without `Values`).
* `Availability` - causal mode only (an empty table otherwise).
* `Settings` - `Lag`, `Window`, `TimeUnit`, `Aggregation`, `MinScans`,
  `MinCoverage`, `Causal`, `Clock`, `Boundary`.

## 9. Not in this version

Drift correction of clocks, event alignment (phase boundaries), varying
flow and distributed residence-time kernels. A stationary transport kernel
would replace the box window by normalised weights with explicit history
support; it needs a justification for stationarity and a flag for changed
operating regimes. Phase boundaries can be respected today by giving each
phase its own `RunID`.

## 10. Related limitation: movingBlockSD

`movingBlockSD` uses count-based blocks: its `Time` option only labels
blocks. With three scans per block and times [0,1,2,100,101,102,103] s a
block spans the 98 s gap. Reversed, duplicate and missing numeric
timestamps are accepted. This is documented in docs/MONITORING.md; its
behaviour is unchanged. Use `alignMeasurements`'s time-integrity checks
(duplicates, `Sequence`) on the same scan table before trusting `Time`.
