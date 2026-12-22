# Monitoring a calibration in use

Once a calibration is in routine use, two questions come back with every new
batch: are the predictions still accurate, and are the new spectra still like
the calibration spectra? PATworks answers the first with control charts on
check-sample residuals and the second with distance diagnostics (Hotelling
T², Q), batch-shift summaries and a two-sample test. It also replays what a
run could have predicted at each scan time and helps you choose which sample
to assay next. The rule that matters most: fix the reference (model, limits,
monitor) on a stable period chosen in advance, then apply it unchanged; never
refit it on a batch you are still assessing.

## Which one do I use?

| Question | Use it when | Call |
| --- | --- | --- |
| How do the predictions evolve during a run? | You have time-ordered spectra (and maybe references) | `patworks.plot.trajectory(model, D, GroupBy="Batch")` |
| Is a bias developing? | You have check samples with reference values, in time order | `plot.trajectory(residuals, Chart="ewma")`, `monitoring.ResidualControlChart` |
| Are new spectra inside the model? | Per spectrum, against the calibration | `patworks.plot.outlierMap(model, D, Calibration=cal)` |
| Which new predictions can I trust, in a window? | New spectra, the calibration and maybe references: T², Q, range and a residual chart per sample, with reasons | `patworks.app.Predict(model, D, Calibration=cal)` ([Apps](APPS.md#predict)) |
| Has a whole batch shifted? | Per batch: distances, per-variable distribution and mean shifts | `monitoring.BatchMonitor` then `compare` |
| Has the distribution of spectra changed? | Including changes in the relation between bands | `monitoring.kernelTwoSampleTest` |
| What did the run predict, and why? | Replaying a run with a reference scan and delayed assays | `monitoring.replayReferenceRun`, `traceRunPrediction` |
| Which scans represent each assay, and when was its result known? | Pairing spectra or predictions with delayed reference values, with a transport lag | `monitoring.alignMeasurements` |
| Which sample should be assayed next? | Building or extending a calibration with few assays | `modelSelection.nextReferenceSample` |
| Has the blend stopped changing? | Time-ordered scans of a blender (or their predicted contents) | `monitoring.movingBlockSD` |
| How variable is the process between samples, and how often must I sample? | A series of 60 or more equally spaced values | `monitoring.variogram` |
| What is the current value of a noisy trace, and how sure am I, also through gaps? | A series at a fixed interval or at irregular times and a linear model of how it evolves | `monitoring.kalmanFilter` (`monitoring.kalmanModel` for irregular times) |

## Worked example

The glucose study has 728 Raman spectra of 37 bioreactor batches, stored in
[five sets](DATA.md#load-a-bundled-study). The batches of sets 1–3 calibrate the
model; those of sets 4 and 5 are other batches and play the role of new
production.

```matlab
d = patworks.datasets.load("glucose").window(400, 1800);
cal = d.where("Set", [1 2 3]);
newBatches = d.where("Set", [4 5]);
[~, timeOrder] = sort(newBatches.SampleID);   % batch code, then time stamp
newBatches = newBatches.rows(timeOrder);

template = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=6, Scale=false)});
model = fit(template, cal);

patworks.plot.trajectory(model, newBatches, GroupBy="Batch");
patworks.plot.outlierMap(model, d, Calibration=cal, ColorBy="Set");
```

`plot.trajectory` draws one line of predictions per batch against the row
order, because the data have no `Time` column, with the reference values as
hollow markers. Some batches are not stored in time order. Sorting by
`SampleID`, which holds the batch code and a time stamp, puts each batch in
time order, so a gap that grows along a batch is drift. `plot.outlierMap` plots each
spectrum's T² against its Q with the 95 % limits set on the calibration
batches. New spectra above the Q limit contain structure the model has not seen; spectra
above the T² limit are extreme but well modelled.

To chart the residuals, you need a reference period that the model did not
fit. Here the out-of-fold residuals of the calibration spectra, with whole
batches held out, are the reference, and the new batches follow:

```matlab
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="group", ...
    Groups=cal.Samples.Batch, NumFolds=5);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, Aggregation="pooled");
residuals = [cv.OutOfFoldPredictions - cal.Y; predict(model, newBatches) - newBatches.Y];
patworks.plot.trajectory(residuals, Chart="ewma", ChartReference=1:cal.NumSamples, ...
    Target=0, YLabel="Prediction minus reference");
```

The EWMA line leaves its coral limits when the residuals of the new batches
settle away from zero; `H.Info.NumAlarms` counts the points outside.

## Chart predictions or residuals over time

`plot.trajectory` takes a fitted model and a `SpectralData`, or precomputed
values (out-of-fold predictions, or residuals). Time comes from the
`Samples.Time` column (or `TimeColumn`; datetimes are shown in hours from the
first sample), otherwise from the row order.

| `Chart` | What it draws |
| --- | --- |
| `"ewma"` | EWMA of the values with control limits |
| `"cusum"` | Marks where a two-sided tabular CUSUM signals |
| `"shewhart"` | Individuals chart: centre line at the target, limits at target ± `LimitMultiplier` × SD of the reference values |

`ChartReference` picks the rows that set the target and SD (default all rows:
a Phase I chart, where the reference includes the data you are judging).
With `GroupBy`, every group gets its own chart, run over that group only in
its own time order; its reference is the `ChartReference` rows inside the
group or, by default, the first half of the group's samples (at least two),
so the limits come from the start of each run. Groups without two distinct
reference values get no chart (`H.Info.SkippedGroups`). For `Chart="cusum"`,
`Data.LowerLimit`/`UpperLimit` are NaN: the decision interval is
`DecisionInterval` reference SDs.
`Target` fixes the centre line, for example 0 for residuals. `Lambda`,
`LimitMultiplier`, `Allowance` and `DecisionInterval` are passed to
`ResidualControlChart`. `H.Data` holds, per sample, the plotted value and the
EWMA, limits, CUSUM sums and alarm flag.

For a chart that runs as data arrive, use the chart object. Residuals are
prediction minus reference in response units, one row per independent check:

<!-- not run: template for your own data -->
```matlab
chart = patworks.monitoring.ResidualControlChart(Lambda=0.2, Allowance=0.5, DecisionInterval=5);
chart = chart.fit(baselineResiduals, Target=0);
[recent, chart] = chart.update(firstCheckResults);
[later, chart] = chart.update(nextCheckResults);
later.EWMAAlarm | later.CUSUMAlarm
```

Keep the returned chart between chunks: it carries the EWMA and CUSUM state.
`Target=0` charts the deviation from unbiased prediction; without `Target`
the chart monitors departures from the baseline mean. Run
`demoResidualMonitoring` to see both charts react to a planted bias.

## Check new spectra against the calibration

`plot.outlierMap` is the per-spectrum check. Pass the calibration as
`Calibration` so the limits come from it, and the new data (or both) as `D`.
The quadrants (`H.Info.Quadrants`) are regular, good leverage (T² high),
orthogonal outlier (Q high) and bad leverage (both high). See
[Diagnostics](DIAGNOSTICS.md) for contributions and the limit formulas.

`monitoring.BatchMonitor` summarizes a whole batch against fixed calibration
quantities:

```matlab
monitor = fit(patworks.monitoring.BatchMonitor(NumComponents=3, ...
    Preprocessing=patworks.preprocessing.SNV()), cal);
report = monitor.compare(newBatches.where("Batch", "bio8468"));
[mean(report.QExceeded), max(report.PSI), report.PSIFlag, report.MeanShiftFlag]
```

Fitting learns, from the calibration only, an optional preprocessing step,
per-variable means and SDs, a PCA model of the standardized data, histogram
bins and the Q and T² thresholds. With the default cross-validated limits
(`LimitMethod="crossvalidated"`) each calibration row is scored by a
preprocessing step, standardisation and PCA all fitted without it: the
`Preprocessing` is refitted on the training rows of every held-out fit, so a
learning step (MSC's reference spectrum, a scaler, a variable selector) does
not see the row it scores. Per-row metadata (the `SampleIDs` of a
`SpectralData`, and any column with one entry per row) is sliced to each
fold's training and held-out rows, as in `crossValidate`, so a row-aware step
such as `GLSW(Mode="grouped")` sees the IDs of the rows it is fitted on.
`compare` uses the preprocessing fitted on all calibration rows. `compare` applies them unchanged and
returns per-row `Q`, `T2`, `QExceeded` and `T2Exceeded`; per-variable
population stability index (`PSI`) and `StandardizedMeanShift`; and the flags
`PSIFlag` (any PSI above `PSIThreshold`, default 0.2) and `MeanShiftFlag`
(any |shift| above `MeanShiftThreshold`, default 3). The corn lesson below
compares three instruments this way. `PSIFlag` needs a threshold that fits
your sample sizes: see [Set the PSI threshold](#set-the-psi-threshold).

To test whether the whole distribution of spectra has changed, including
the relation between bands, use `monitoring.kernelTwoSampleTest`; it is
described in [Calibration transfer](CALIBRATION_TRANSFER.md#check-whether-two-spectral-populations-differ).
`demoJointSpectralDrift` shows it on two bands whose correlation changes sign.

### Set the PSI threshold

PSI is not zero for an unchanged process: two finite samples never fill the
bins equally. With n calibration rows, m rows in the batch and B bins, a
variable without any shift has a mean PSI of about
**(B − 1)(1/n + 1/m)** (independent rows, continuous values), and `PSIFlag`
looks at the largest PSI over all variables. The default threshold of 0.2
is therefore only useful with several hundred rows on both sides:

| Calibration rows n | Batch rows m | Bins | (B − 1)(1/n + 1/m) | Stable batches with `PSIFlag` |
| --- | --- | --- | --- | --- |
| 60 | 20 | 10 | 0.60 | 100 % |
| 60 | 128 | 10 | 0.22 | 97 % |
| 60 | 128 | 5 | 0.10 | 37 % |
| 200 | 128 | 10 | 0.12 | 48 % |
| 600 | 128 | 10 | 0.09 | 16 % |
| 600 | 600 | 10 | 0.03 | 0 % |

The last column is simulated for ten variables that follow two normal
factors plus noise (1,000 to 4,000 repeats per row); other data give other
rates. `PSIFlag` is a descriptive flag, not an alarm with a known
false-alarm rate. Before you act on it:

- Compute the formula first. If it is near or above `PSIThreshold`, the flag
  says nothing; use fewer bins (`NumBins=4` or `5`), larger batches or more
  calibration rows.
- Set `PSIThreshold` from stable batches that were not used in `fit`, of the
  size you will monitor: with 39 of them, the second largest
  `max(report.PSI)` is exceeded by the next stable batch at most 5 % of the
  time, averaged over such studies and as long as the batches are
  exchangeable.
- Or compare with a control batch of the same size, as the corn lesson does.

## Replay a run and trace a prediction

`monitoring.replayReferenceRun` reconstructs what a monitoring workflow could
have predicted at each scan time of one run. It uses a reference intensity
spectrum, a library of constituent spectra (a CLS model), offline assays with
their sampling and release times, and records every calibration version.
`traceRunPrediction` then returns, for any prediction, the contributing scans,
their weights and the assays behind the calibration.

<!-- not run: runs a demo, which DemoSmokeTest covers -->
```matlab
addpath('examples')
d = demoReferenceRun;
q = patworks.monitoring.traceRunPrediction(d.Replay, "scan-16", "A");
q.Prediction(:, ["ScanID","ScanTime","ReferenceScanID","Version","Prediction"])
q.Calibrations(:, ["Version","Component","Slope","Intercept","AssayIDs"])
```

In this generated example the second calibration sample is taken at hour 5,
its result is available at hour 7, and the scan at 7.5 h is the first updated
prediction. To replay your own run:

<!-- not run: template for your own data -->
```matlab
r = patworks.monitoring.replayReferenceRun(intensity, scans, library, initial, assays, ...
    ReferenceScanID=scans.ScanID(1), ScanAxis=wavelength, LibraryAxis=wavelength, ...
    MinAssays=4, PredictionWindow=1);
```

| Input | Contents |
| --- | --- |
| `intensity`, `scans` | One spectrum per row of `scans`. `ScanID` is unique and `ScanTime` strictly increases (numbers in one unit, durations or datetimes). |
| `library` | One row per constituent in differential absorbance, optionally with other terms such as scatter. Coefficients are unconstrained. |
| `initial` | One row per `Analyte`: its library `Component` (1-based), initial `Slope` and `Intercept`. Prediction = `Slope * ComponentScore + Intercept`. |
| `assays` | One row per result: `AssayID`, `Analyte`, `SampleTime`, `AvailableTime`, `Value`, `Role` (`"calibration"` or `"evaluation"`). IDs are unique per analyte. Use `table()` for no assays. Extra columns are kept. |

Read the details below before relying on the timing rules.

## Align scans with samples and assays

`monitoring.alignMeasurements` answers two questions for ordinary tables of
scans and samples (assays, grab samples): which scans represent the material
of each sample, and which reference values were already known when a
prediction was made. A sample only matches scans of its own `RunID`, so two
runs whose clocks both start at 0 never exchange scans.

`Lag` is the transport time from the sensor to the sampling point. If the
material needs 35 s to travel from an upstream probe to the sampling valve, a
sample taken at 100 s passed the probe at 100 − 35 = 65 s, and a 10 s window
uses the scans in **[60, 70) s: a scan at 60 s belongs, a scan at 70 s does
not**. Consecutive windows therefore never share a scan.

```matlab
t = (0:2:200).';                                   % one scan every 2 s
scanTable = table(repmat("run1", numel(t), 1), "s" + t, t, ...
    VariableNames=["RunID" "ScanID" "ScanTime"]);
prediction = 5 + 0.01 * t;                         % one prediction per scan
assays = table(["run1"; "run1"], ["a1"; "a2"], [100; 150], [180; 260], [5.7; 6.2], ...
    VariableNames=["RunID" "SampleID" "SampleTime" "AvailableTime" "Value"]);
aligned = patworks.monitoring.alignMeasurements(scanTable, assays, 10, Lag=35, ...
    MinScans=4, Causal=true, Values=prediction);
aligned.Matched(:, ["SampleID" "CorrectedTime" "WindowStart" "WindowEnd" "NumScans" "Status" "UsableFrom"])
aligned.Averaged      % mean prediction over [60,70) s and [110,120) s: 5.64 and 6.14
aligned.Audit(aligned.Audit.SampleID == "a1", ["ScanID" "ScanTime" "Weight" "Note"])
```

`Matched` has one row per sample, in input order, including samples without
scans (`Status="unmatched"` with a `Reason`) and samples with too little
support (`"inadequate support"`, `Adequate=false`): nothing is dropped.
`Audit` lists every contributing or excluded scan with its original time, the
corrected time, window, lag, weight, exposure overlap and coverage.
`Weights` is the samples-by-scans weight matrix. `Values` (one row per scan)
gives `Averaged`, the weighted mean per sample. Whether those rows are
spectra or predictions is your choice: the two agree only for linear
pipelines, so average predictions to compare with an assay unless you have a
reason to average spectra.

With `Causal=true` a calibration sample can be used by a prediction at time
t only when `UsableFrom` < t, where `UsableFrom` is the later of its
`AvailableTime` and the end of its last contributing scan. An assay sampled at
100 s and reported at 180 s is pending for a prediction at 120 s, still pending
at 180 s (a result at the same instant first affects a later prediction) and
available at 190 s:

```matlab
when = table(["run1"; "run1"; "run1"], [120; 180; 190], VariableNames=["RunID" "Time"]);
check = patworks.monitoring.alignMeasurements(scanTable, assays, 10, Lag=35, ...
    Causal=true, PredictionTimes=when);
check.Availability(:, ["Time" "NumAvailable" "NumPending" "LatestSampleID" "LatestValue"])
```

Each `Availability` row depends only on samples taken at or before its time,
so later assays cannot leak into earlier rows. With exposure intervals, weight
each scan by how much of the window it covers and require coverage:

<!-- not run: template for your own data -->
```matlab
scans.ExposureStart = scanStart;  scans.ExposureEnd = scanEnd;   % [start, end) per scan
r = patworks.monitoring.alignMeasurements(scans, assays, seconds(10), Lag=seconds(35), ...
    Aggregation="overlap", MinScans=3, MinCoverage=0.8, Values=predictions);
```

The rules (boundaries, exposures, coverage, clocks, time integrity) are in
the details below and in
the design note `docs/design/MEASUREMENT_ALIGNMENT.md` in the repository.

## Find a blend end point

`monitoring.movingBlockSD` takes the scans of a blender in time order and
computes, for every block of `BlockSize` consecutive scans, the standard
deviation of each variable across the block; the mean over variables is the
moving-block standard deviation (Sekulic et al. 1996). It is high while
successive scans still differ and falls to the noise of repeated scans when
they no longer do. With `Threshold` it reports the end point: the first scan
at which the value has stayed below the limit for `Consecutive` blocks.

<!-- not run: template for your own data -->
```matlab
pre = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)}), scans);
r = patworks.monitoring.movingBlockSD(transform(pre, scans), BlockSize=10, ...
    Threshold=limit, Consecutive=5, Time=scanTime);
plot(r.Time, r.Value); yline(r.Threshold); xline(r.EndPointTime)
```

Use row-wise, stateless preprocessing only (SNV, derivatives): anything fitted
on the whole run would use scans from after the end point. Take `Threshold`
from blends known to be uniform or from repeated scans of a static sample,
with the same preprocessing, block size and statistic. `Statistic="pooled"` is
the root mean variance and `"max"` follows the slowest variable;
`r.VariableSD` shows which bands are still changing. For one column of
predicted contents, `Relative=true` gives the moving-block % RSD. Blocks
overlap, so `Consecutive` counts strongly correlated values, and a flat trace
shows that the scans stopped changing, not that the composition is on target
(a segregated or dead zone in front of the probe also gives a flat trace):
confirm the content with a calibration.

**Blocks count scans, not time.** A block is `BlockSize` consecutive rows,
whatever their time stamps; `Time` only labels each block and the end point.
With `BlockSize=3`, `Consecutive=2`, constant data and times
[0, 1, 2, 100, 101, 102, 103] s, the end point is row 4 at 100 s: the second
block spans the 98 s gap. Restarting the calculation after the gap gives row
7 at 103 s. Time stamps are not checked: reversed, duplicate and missing
numeric times are accepted, and numeric, duration and datetime stamps give the
same rows. A value equal to `Threshold` does not count as below it. Check the
scan times first (for example with the duplicate and `Sequence` checks of
`alignMeasurements`) and split the series at gaps or restarts yourself.

## Characterise a process with a variogram

`monitoring.variogram` describes how values of a series depend on their
distance in time. For lag `j`, `V(j)` is half the mean squared difference
between values `j` steps apart (by default relative to the mean, so a square
root times 100 reads as % RSD). It is the tool of the theory of sampling (Gy;
Esbensen) for process sampling and PAT measurement systems:

<!-- not run: template for your own data -->
```matlab
r = patworks.monitoring.variogram(predictedContent, Spacing=0.5);   % one value every 0.5 min
plot(r.Distance, r.V, "o-"); yline(r.Sill, "--"); yline(r.Nugget, ":")
100 * sqrt(r.Nugget)            % % RSD that no sampling scheme removes
100 * sqrt(r.Systematic(10))    % % RSD of one increment every 10 steps
```

| Output | Reading |
| --- | --- |
| `Nugget` | `V(0)`, extrapolated from the first `NuggetLags` lags: measurement and sampling error of a single value (the minimum possible error). A nugget close to the sill means the measurement system, not the process, dominates. |
| `Sill`, `Range` | The overall variance, and the first distance at which `V` reaches it. Values further apart than the range are unrelated. |
| Shape | Rising: a trend. Rising and falling: a cycle; its period is the lag of the first minimum. Flat: no autocorrelation. |
| `Systematic`, `Stratified`, `Random` | Sampling-error variance of one increment per `Lag` steps taken at fixed intervals, at random within each interval, or at random overall. Divided by `NumIncrements` for a composite sample. |

The error variances integrate the variogram joined by straight lines from the
nugget at lag zero (Gy's auxiliary functions `w` and `w'`, evaluated exactly
for that line). Lags near `MaxLag` rest on few pairs, so the default stops at
half the series, and about 60 values are needed for a stable picture.
Systematic sampling at the period of a cycle returns a small error variance
because it always hits the same phase: read the variogram before choosing an
interval. `Mass` weights increments of unequal mass or flow, and a matrix
input gives one variogram per column (for example PCA scores).

## Filter a noisy trace with a Kalman filter

`monitoring.kalmanFilter` is the discrete linear Kalman filter (Kalman 1960)
for a model you supply: a state that evolves as `x(k) = F*x(k-1) + w` and
observations `z(k) = H*x(k) + v`, with process noise covariance `Q` and
observation noise covariance `R`. Each row of `Z` is one step at a fixed
interval (for irregular times see below). At every step the filter predicts the state from the previous
estimate, then corrects it with the observed values of that row, so each
estimate uses only the rows up to its own. `x0` and `P0` describe the state
*before* the first row: the first step predicts, then corrects.

A random-walk model of one concentration (`F = H = 1`) follows a step
change and carries its uncertainty through a gap in the measurements:

```matlab
t = (1:120)';
truth = 5 + 2 * (t > 60);                          % a step at scan 61
z = truth + 0.3 * sin(2.3 * t) + 0.2 * cos(5.1 * t);
z(80:89) = NaN;                                    % no measurement for ten scans
r = patworks.monitoring.kalmanFilter(z, 1, 1, 0.01, 0.1, 0, 100);
sd = sqrt(squeeze(r.Covariance));
fprintf("SD before the gap %.2f, at its end %.2f\n", sd(79), sd(89));
plot(t, z, ".", t, r.State, "-", t, r.State + 2 * sd, ":", t, r.State - 2 * sd, ":")
```

`Q` and `R` set the trade-off. With `R` near the noise variance, a smaller
`Q` gives a smoother trace that lags a real change (here the estimate passes
6 at the eighth scan of the new level with `Q = 0.001`, at the third with
`Q = 0.01` and at the first with `Q = 0.1`), and a larger `Q`
passes more noise and widens the uncertainty faster in a gap. They are
choices of the model, not estimated: tune them on development runs and check
them on later, independent runs. A misspecified `R` or `Q` also makes the
reported covariance wrong, so check that the innovations (`r.Innovation`)
are about as large as `r.InnovationCovariance` says.

A missing value is `NaN`. A row with nothing observed only predicts
(`r.Updated` is false); a row with some channels missing is corrected with
the observed channels alone (their rows of `H`, rows and columns of `R`).
`r.FinalState` holds the estimate after the last row; passing it on
continues the filter exactly where it stopped, so a process can be filtered
in pieces as data arrive:

```matlab
first = patworks.monitoring.kalmanFilter(z(1:70), 1, 1, 0.01, 0.1, 0, 100);
rest = patworks.monitoring.kalmanFilter(z(71:end), 1, 1, 0.01, 0.1, ...
    first.FinalState.State, first.FinalState.Covariance);
isequal([first.State; rest.State], r.State)         % the same as one run
```

For several channels or states pass matrices, for example a level and its
slope with `F = [1 1; 0 1]` and `H = [1 0]`. The covariance update is the
Joseph form (Bucy and Joseph 1968), which stays symmetric positive
semidefinite under round-off; `Q`, `R` and `P0` must be symmetric positive
semidefinite and the covariance of the observed innovations positive
definite. An observation updates the step of its row: place a delayed
assay on the row of the time it represents.
The filter does not smooth retrospectively, estimate `Q` and `R`, or handle
nonlinear models. Design notes: `docs/design/KALMAN_FILTER.md`.

### Irregular sampling times

When the values do not arrive at a fixed interval (lab assays, scans with
pauses, a stop of the line), give the time of every row with `Times` and
the time of `x0` and `P0` with `InitialTime`. The model then has to know
how far apart the rows are, so `F` and `Q` become function handles of the
interval `dt` in seconds, evaluated once per step with
`dt = Times(k) - Times(k-1)` (and `Times(1) - InitialTime` for the first
row). `monitoring.kalmanModel` returns them for the two common
continuous-time models, so `Q` need not be derived by hand:

| Model | States | `F(dt)` | `Q(dt)` | `q` |
| --- | --- | --- | --- | --- |
| `"randomWalk"` | level | `1` | `q*dt` | variance the level gains per second |
| `"constantVelocity"` | level and rate per second | `[1 dt; 0 1]` | `q*[dt^3/3 dt^2/2; dt^2/2 dt]` | spectral density of the white acceleration |

Both are exact discretisations, so a step over a gap equals the steps over
its pieces, and the uncertainty grows with the length of a gap rather than
with the number of rows:

```matlab
stamps = cumsum([0.5; 0.5; 1; 0.25; 0.25; 8; 1; 0.5; 2; 1]);   % seconds; 8 s gap
level = [5.1; 4.9; 5.2; 5.0; 4.8; 6.9; 7.1; 7.0; 6.8; 7.2];
[Fdt, Qdt] = patworks.monitoring.kalmanModel("randomWalk", 0.01);
ri = patworks.monitoring.kalmanFilter(level, Fdt, 1, Qdt, 0.04, 5, 1, ...
    Times=stamps, InitialTime=0);
fprintf("Prior SD %.3f before the gap, %.3f after it\n", ...
    sqrt(ri.PriorCovariance(5)), sqrt(ri.PriorCovariance(6)));
firstPart = patworks.monitoring.kalmanFilter(level(1:5), Fdt, 1, Qdt, 0.04, 5, 1, ...
    Times=stamps(1:5), InitialTime=0);
lastPart = patworks.monitoring.kalmanFilter(level(6:end), Fdt, 1, Qdt, 0.04, ...
    firstPart.FinalState.State, firstPart.FinalState.Covariance, ...
    Times=stamps(6:end), InitialTime=firstPart.FinalState.Time);
isequal([firstPart.State; lastPart.State], ri.State)      % the same as one run
```

The prior standard deviation is 0.126 before the gap and 0.302 after the
8 s gap. `Times` can be numbers (seconds), durations or datetimes
(`InitialTime` on the same clock); they must be finite and strictly
increasing, and `FinalState.Time` carries the last time to the next call.
For a model of your own, pass any two handles, for example
`F = @(dt) exp(-dt / tau)` with `Q = @(dt) s2 * (1 - exp(-2 * dt / tau))`
for a level that relaxes to zero with time constant `tau`; one of `F` and
`Q` may stay a matrix. The handles' outputs are checked at every step (size,
finite values, `Q(dt)` symmetric positive semidefinite). Constant matrices
with `Times` are rejected: they would treat a 10 s gap like a 1 s step.

A row's time is the time its value represents (when the sample was taken),
not when the result became available. The filter does not handle delayed or
out-of-sequence assays: a late assay belongs to an earlier time, so re-run
from a `FinalState` saved before that time with the assay in its place.
`demoKalmanFilter` compares the filter with raw values, persistence and a
moving average on a simulated trace with a step and a gap, with `Q` chosen on
a development run and judged on a separate run.

## Choose the next sample to assay

When reference assays are expensive, `modelSelection.nextReferenceSample`
recommends one specimen from an unassayed pool. The default, improved greedy
sampling (iGS), scores each candidate by its smallest product of predictor
distance and response distance to the assayed specimens and picks the
largest score.

<!-- not run: template for your own data -->
```matlab
model = fit(patworks.regression.PLS(NumComponents=2), XCal, yCal);
[rows, query] = patworks.modelSelection.nextReferenceSample(XCal, yCal, XPool, ...
    predict(model, XPool), CalibrationGroups=calSpecimen, PoolGroups=poolSpecimen);
query.Ranking(1:min(5, height(query.Ranking)), :)
query.SelectedID
```

`XCal` and `XPool` must be in the same fitted predictor or score space. Assay
`query.SelectedID`, add it to the calibration, remove `rows` from the pool,
refit, then query again. `Method="gsx"` uses predictor distance only and
`"gsy"` response distance only. To design the first calibration set before any
reference results exist, use `modelSelection.selectSamples` (Kennard–Stone or
DUPLEX). `demoReferenceAcquisition` compares iGS, GSx and random selection on
the beer spectra: at 20 reference assays the median held-out RMSE was 1.381
°Plato for iGS, 1.499 for GSx and 1.501 for random selection (eight starting
panels, the same 20 external beers throughout).

When assays go to the lab in batches, `modelSelection.selectAssayBatch(XCal,
yCal, XPool, poolIDs, BatchSize=4)` picks several specimens at once. They are
both uncertain for the current calibration (Gaussian-process variance) and
different from each other (one per cluster of the pool), so a batch does not
spend four assays on near-duplicates.

## Check the stability of a variable selection

`modelSelection.selectionStability` runs a complete selector on training
subsamples drawn without replacement and reports how often each variable is
selected and how much the selections agree. The callback receives
`(Xsub, ysub, context)` and returns a mask or indices of original columns, or
a search result with `SelectedIndices` or `SupportMask`; all preprocessing,
tuning and selection must happen inside it. `Groups` keeps whole groups
together (`SampleFraction`, default 0.75, then counts groups), and explicit
`Resamples` replace random subsampling. `BandGroups` (one region ID per
variable) adds region-level results. Read `ChanceAdjustedStability`: 1 for
identical selections, around 0 for agreement no better than chance, possibly
negative. The [beer selection stability](../examples/learn/beerSelectionStability.m)
lesson shows it.

## Details

**Residual control charts.** The chart learns the target (mean, or the given
`Target`) and the **sample** SD of the reference residuals per response; each
response needs at least two finite reference residuals with positive SD. The
EWMA weights recent residuals more (`Lambda`, default 0.2). Its SD at the
first valid check is `Lambda × baselineSD` and grows towards
`LimitMultiplier × baselineSD × sqrt(Lambda/(2−Lambda))` for the limit
half-width (`LimitMultiplier` default 3). The two signed CUSUMs accumulate
standardized residuals beyond `Allowance` (default 0.5); `DecisionInterval`
(default 5) is in baseline SDs. A missing residual pauses that response's
chart; an alarm does not reset it. The limits assume a stable reference and
independent checks; serial correlation, several responses and frequent
inspection change the real false-alarm rate. The Shewhart option of
`plot.trajectory` uses the same sample SD.

Judge a chart by the chance of any false alarm over the period you will run
it, not by the rate per check. Simulated with the default settings and no
bias (20,000 runs of 60 normal checks each):

| Reference residuals | Checks | EWMA, per check | EWMA, any alarm in 60 | CUSUM, any alarm in 60 |
| --- | --- | --- | --- | --- |
| 100 | independent | 0.5 % | 16 % | 16 % |
| 20 | independent | 2.1 % | 33 % | 35 % |
| 100, `Target=0` (the true mean) | independent | 0.3 % | 12 % | 13 % |
| 100 | lag-1 correlation 0.6 | 10 % | 78 % | 83 % |

Collect a long reference, space the checks until they are independent, and
simulate your own period and settings before you attach an action to an
alarm.

**BatchMonitor.**
- Distances use the calibration-standardized output of the preprocessing
  step; PSI and mean shifts describe the same variables and axis. The mean
  shift is divided by the calibration **sample** SD, not by a standard error.
  Constant variables use scale 1. Undefined retained PCA variances give NaN
  T² and `DefinedT2=false`.
- The Q and T² limits (`LimitMethod="crossvalidated"`, the default) come
  from cross-validated distances: each calibration row is scored by a
  standardisation and PCA fitted without it (leave-one-out up to 200 rows,
  else 20 interleaved folds). The limit is the `ceil(Confidence*(n+1))`-th
  smallest of these n distances (capped at the largest). This is an
  empirical rank, not a conformal guarantee: each row is scored by its own
  held-out fit while `compare` uses the model fitted on all rows, the
  jackknife/cross-validation scheme, which has no finite-sample coverage
  guarantee (Barber, Candès, Ramdas and Tibshirani 2021). A new in-control
  spectrum exceeds the limit with probability approximately
  `1 - Confidence` (default 0.99) when the PCA is stable across the
  held-out fits; with n rows the smallest achievable rate is about
  1/(n+1). A held-out fit with a degenerate component leaves its rows out
  of the T² limit (warning `patworks:monitoring:LimitFallback`, noted in
  `ThresholdMethod`). The held-out distances are
  `LimitQ` and `LimitT2`; the in-sample ones stay in `CalibrationQ` and
  `CalibrationT2`. The in-sample distances, and `compare`, use the
  preprocessing fitted once on all rows.
- `LimitMethod="resubstitution"` (the rule up to 0.20) takes the
  `ceil(n*Confidence)`-th in-sample distance. In-sample distances are
  smaller than a new spectrum's, so these limits are too tight: in a
  simulation with 40 rows, 60 variables and 3 PCs at Confidence 0.95, 27 %
  (Q) and 11 % (T²) of new in-control spectra exceeded them, against about
  4 % for the cross-validated limits. With fewer than `NumComponents + 2`
  rows a held-out fit leaves no residual, so the monitor uses
  resubstitution with the warning `patworks:monitoring:LimitFallback`.
- Q and T² each have their own limit at `Confidence`. A spectrum that must
  pass both is flagged more often than one that must pass a single limit
  (at 0.95 each, up to about 10 % of in-control spectra, see
  [Diagnostics](DIAGNOSTICS.md#how-many-good-samples-exceed-a-limit)).
- Neither rule is a guarantee for a drifting process. The PSI and
  mean-shift thresholds are descriptive settings, not p-values.
- Histogram bins (`NumBins`, default 10) have unbounded outer edges;
  `PseudoCount` (default 0.5, in reference-sample units) smooths empty bins
  in both histograms, so repeating the same distribution does not create PSI
  drift. PSI still varies with batch size. A constant variable has one bin, so
  its PSI cannot detect every shift, but its mean shift does.
- The preprocessing step must be an unfitted, deterministic transformer;
  augmentation steps are rejected. With an axis or variable names at fit, the
  monitor checks them at `compare`. Save the fitted monitor with its
  preprocessing and the provenance of the reference. Drift detection does not
  correct or update the model.

**Reference run: reference scan and grid.** The reference defaults to the
first scan; choose another with `ReferenceScanID`. Earlier scans are marked
`awaiting reference`; the reference is kept for the rest of the run. The
signal is `-log10(scan intensity / reference intensity)`, channel by channel,
so the reference itself has zero differential absorbance. A non-positive or
non-finite reference value on a used channel is an error; an invalid later
scan gets a missing prediction, with channels listed in
`Scans.InvalidChannels`. With `SpectralMethod="direct"` the library is fitted
to differential absorbance over the selected channels. With
`SpectralMethod="centered-gradient"`, library rows and measured differences
go through the same operator on the library channels only: the measured
difference is taken at `LibraryVariables`, then both are mean-centred,
optionally LOESS-smoothed (`SpectralWindow` in channels; 1 disables
smoothing), differentiated with respect to the channel positions (central
differences with the true spacing, so non-contiguous `LibraryVariables`
are handled), smoothed again and re-centred. Channels outside
`LibraryVariables` are not used (an invalid value there does not stop a
scan). A scan whose differential absorbance is c times a library row on
those channels therefore scores exactly c, whatever the spectrum does
beyond the crop. Up to 0.20 the library was differentiated along its own
columns and never smoothed while the scans used the full grid before the
crop, which halved the scores for every-second-channel libraries and mixed
components when smoothing. `LibraryVariables` maps each library column to an input
column (default all). With physical axes, both `ScanAxis` and `LibraryAxis`
are required and must match in order and units; without them the output
records `Grid.Basis="channel indices only"`, which checks only array sizes.

**Reference run: when an assay is used.**
1. An assay is matched to the most recent scan at or before its sampling
   time, or to `AnchorScanID` when given.
2. A finite calibration result becomes usable on the first scan strictly
   after both its availability time and its matched scan time; an equal-time
   result first affects the following scan. Missing availability, unusable
   matched scans and missing values are recorded separately. Evaluation
   results never update the calibration.
3. At each new eligibility, each analyte refits concentration on its matched
   component score with all eligible results. With fewer than `MinAssays`
   (default 4) or indistinguishable scores the current coefficients stay;
   `Updates` records the decision.

A release time inferred from a schedule is an assumption: store its source,
or leave it missing. Compare `SampleTime` and `MatchedScanTime` to see the gap
between sample and scan.

**Reference run: reading a prediction.** `Predictions` has one row per scan
and analyte. Version 0 uses the initial coefficients; later versions are
numbered per analyte, and each version in `Calibrations` lists its
`AssayIDs`. `RawPrediction` uses the current scan and version. With an odd
`PredictionWindow` > 1, `Prediction` is the end point of a straight line
fitted to the trailing raw predictions, starting after the first assay-based
calibration once a complete window exists; a smoothed prediction just after an
update can therefore depend on two versions. The end-point weights can be
negative and sum to one. For an accuracy check, compare evaluation assays at
their matched scans and report the version, smoothing and time unit. Repeated
scans of one run are not independent runs.

**Measurement alignment.**
- Every time column of both tables uses one clock: numbers in `TimeUnit`
  (`"seconds"` by default, `"minutes"`, `"hours"`), durations or datetimes
  (all with or all without a time zone); a mixture is
  `patworks:monitoring:AlignClock`. Numeric `Lag` and window are in
  `TimeUnit`; durations are converted.
- `CorrectedTime = SampleTime - Lag`; the window is
  `[CorrectedTime - window/2, CorrectedTime + window/2)`. A negative `Lag`
  puts the sensor downstream of the sampling point.
- Without exposure columns a scan belongs when its `ScanTime` is in the
  window. With `ExposureStart` and `ExposureEnd` (the scan is `[start, end)`)
  it belongs when its exposure overlaps the window by a positive length, so
  an exposure ending exactly at the window start does not. `Excluded` scans
  are audited with weight 0 and never count.
- `Aggregation="mean"` weights the n contributing scans 1/n;
  `"overlap"` weights them by their overlap with the window (exposures
  [59, 61), [62, 63) and [65, 72) s in [60, 70) give 1/7, 1/7 and 5/7).
  `Coverage` is the covered fraction of the window (0.7 here; NaN without
  exposures). No interpolation is done.
- A sample is `"inadequate support"` with fewer than `MinScans` scans, coverage
  below `MinCoverage`, or a window that reaches before the run's first or
  after its last scan. A sample without scans is `"unmatched"` with the reason:
  missing sample time, run has no scans, window before or after the run's
  scans, only excluded scans in window, or a gap.
- Time integrity: `ScanTime` must be present, finite and unique within a run
  (`patworks:monitoring:AlignDuplicateTime`). Rows may come in any order. With
  a `Sequence` column (the instrument's acquisition counter) the times must
  increase with it, otherwise `patworks:monitoring:AlignReversedClock`; without
  it a reversed clock cannot be detected.
- Causal use: `UsableFrom = max(AvailableTime, end of the last contributing
  scan)` and a prediction at t may use the sample only when `UsableFrom` < t:
  an equal-time result first affects a later prediction, the same rule as
  `replayReferenceRun` (first scan strictly after). Evaluation samples (`Role="evaluation"`),
  missing `AvailableTime`, unmatched and inadequate samples are never usable
  (`UpdateStatus`). Estimate a tuned `Lag` or window on training runs only.

**Next sample.** With specimen IDs, predictor rows and predictions are
averaged per specimen; each calibration specimen needs one reference value,
and a specimen cannot be in both sets. Without IDs each row is a unit. Ties
pick the earliest candidate. The score describes coverage only; it is not a
prediction interval, and response distances are unreliable far outside the
model's domain. Compare acquisition strategies on an independent test set at
a fixed assay budget.

**Selection stability.** Failed resamples are excluded from the frequency
denominator only with `ErrorAction="record"`, and stay visible. Two empty
selections have Jaccard 1; one successful resample gives a NaN pairwise mean.
`ChanceAdjustedStability` uses the unbiased sample variance of each selection
indicator; fewer than two successful resamples, or selecting all or no
variables, gives NaN. A region counts as selected when any of its variables
is; wider regions have more chances. These are stability summaries, not
p-values or performance estimates: validate the whole selection procedure in
an outer loop. The global random stream is restored afterwards.

## References

- Roberts, S. W. (1959). Control chart tests based on geometric moving
  averages. *Technometrics*, 1(3), 239–250.
  [doi:10.1080/00401706.1959.10489860](https://doi.org/10.1080/00401706.1959.10489860)
- Page, E. S. (1954). Continuous inspection schemes. *Biometrika*, 41(1–2),
  100–115. [doi:10.1093/biomet/41.1-2.100](https://doi.org/10.1093/biomet/41.1-2.100)
- Wu, D., Lin, C.-T. and Huang, J. (2019). Active learning for regression
  using greedy sampling. *Information Sciences*, 474, 90–105.
  [arXiv:1808.04245](https://arxiv.org/abs/1808.04245)
- Nogueira, S., Sechidis, K. and Brown, G. (2018). On the stability of feature
  selection algorithms. *Journal of Machine Learning Research*, 18(174), 1–54
  (equation 2). [jmlr.org](https://www.jmlr.org/papers/v18/17-514.html)
- Sekulic, S. S. et al. (1996). On-line monitoring of powder blend homogeneity
  by near-infrared spectroscopy. *Analytical Chemistry*, 68(3), 509–513.
  [doi:10.1021/ac950964m](https://doi.org/10.1021/ac950964m)
- Gy, P. (1998). *Sampling for Analytical Purposes*. Wiley.
- Kalman, R. E. (1960). A new approach to linear filtering and prediction
  problems. *Journal of Basic Engineering*, 82(1), 35–45.
  [doi:10.1115/1.3662552](https://doi.org/10.1115/1.3662552)
- Bucy, R. S. and Joseph, P. D. (1968). *Filtering for Stochastic Processes
  with Applications to Guidance*. Interscience.
- Esbensen, K. H., Friis-Petersen, H. H., Petersen, L., Holm-Nielsen, J. B. and
  Mortensen, P. P. (2007). Representative process sampling — in practice:
  variographic analysis and estimation of total sampling errors (TSE).
  *Chemometrics and Intelligent Laboratory Systems*, 88(1), 41–59.
  [doi:10.1016/j.chemolab.2006.09.011](https://doi.org/10.1016/j.chemolab.2006.09.011)
- Gretton et al. (2012), kernel two-sample test: see
  [Calibration transfer](CALIBRATION_TRANSFER.md#references).

## See also

- [Diagnostics](DIAGNOSTICS.md): T², Q, contributions and influence.
- [Calibration transfer](CALIBRATION_TRANSFER.md): correcting a drift once it
  is found; the MMD² two-sample test.
- [Model selection](MODEL_SELECTION.md): variable selection and its validation.
- Learn: [Glucose monitoring](../examples/learn/glucoseMonitoring.m),
  [Corn deployment monitoring](../examples/learn/cornDeploymentMonitoring.m),
  [Beer selection stability](../examples/learn/beerSelectionStability.m).
- Demos: `demoResidualMonitoring`, `demoFutureBatchMonitoring`,
  `demoJointSpectralDrift`, `demoReferenceRun`, `demoReferenceAcquisition`,
  `demoSelectionStability`.
