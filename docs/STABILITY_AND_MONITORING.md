# Selection stability and fixed future-batch monitoring

## Check an issued calibration for gradual bias

Collect chronological check-material residuals in response units, calculated as prediction minus reference. Fit the chart on a stable historical period using checks representative of the future sampling unit. Use `Target=0` to chart deviation from an unbiased prediction, or omit `Target` to monitor departures from the baseline mean.

```matlab
chart = patworks.monitoring.ResidualControlChart(Lambda=.2,Allowance=.5,DecisionInterval=5);
chart = chart.fit(baselineResiduals,Target=0);
[recent,chart] = chart.update(firstCheckResults);
[later,chart] = chart.update(nextCheckResults);
patworks.plotting.plotResidualControlChart(later,ResponseIndex=1,ResponseLabel="Bias (mg/mL)");
```

The EWMA gives recent residuals more weight. At the first valid check its standard deviation is `lambda * baselineSD`. The limit width grows to `LimitMultiplier * baselineSD * sqrt(lambda/(2-lambda))`. The two signed CUSUMs accumulate standardized residuals beyond the specified allowance. The decision interval is in baseline standard deviations. A missing check pauses that response's chart, and an alarm remains available for investigation while the series continues. Retain the returned chart between chunks. The limits assume a stable reference distribution and independent checks. Serial correlation, multiple responses and frequent inspection affect the observed alarm rate. [Roberts on EWMA charts](https://doi.org/10.1080/00401706.1959.10489860) · [Page on cumulative sums](https://doi.org/10.1093/biomet/41.1-2.100)

Run `demoResidualMonitoring` for a planted bias. With no fresh reference assays, `kernelTwoSampleTest` answers a different question about changes in the spectral population. [Kernel drift](KERNEL_DRIFT.md)

`modelSelection.selectionStability` calls a complete selector on training
subsamples without replacement. The callback receives `(Xsub,ysub,context)`
and returns an original-column mask/indices or a search result containing
`SelectedIndices`/`SupportMask`. Any preprocessing, tuning and selection
must happen inside that callback. `Groups` selects complete groups;
`SampleFraction` then refers to group counts. Explicit `Resamples` can
define scientifically appropriate subsets instead of exchangeable sampling.

The result retains original training rows, successful/failed appearances,
selection frequencies, pairwise Jaccard agreement and thresholded indices.
Failed runs are excluded from the frequency denominator only when the
caller explicitly chooses `ErrorAction="record"`; their validity mask and
errors remain visible. Two empty masks have Jaccard one. One successful
resample has no pairwise mean, reported as NaN. Static reference provenance
and callback closures remain caller-controlled. The global random stream
handle/state are restored after successful or failing callbacks.

`ChanceAdjustedStability` summarizes reproducibility relative to chance.
It equals one for identical, nontrivial selections. Values around zero
indicate variability comparable with chance at the observed average
selection rate. Negative values are possible. The estimate uses the
unbiased sample variance of each selection indicator across successful
resamples. Fewer than two successful resamples, universal selection and
universal exclusion give an undefined denominator or variance and return
NaN. [Nogueira, Sechidis and Brown, equation 2](https://www.jmlr.org/papers/v18/17-514.html)

Supply `BandGroups` with one physical region ID per wavelength to compare
spectral regions. A resample selects a region when it selects at least
one of its channels. The `Bands` table reports widths in channels and
selection frequencies. `BandChanceAdjustedStability` applies the same
formula to these region indicators. Assign regions before inspecting
the masks. Wider regions give a selector more chances to hit a band.
Adjacent channels can exchange places across resamples while their
region remains reproducibly selected.

These are empirical stability summaries, not selection p-values or an
independent performance estimate. Interval selection selects entire
regions, so all channels in a stable interval may have frequency one even
when only some carry predictive signal. Evaluate an entire stability-based
selection procedure inside outer validation before comparing its accuracy.

`monitoring.BatchMonitor` fits an optional deterministic prefix, calibration
feature means/scales, full-SVD PCA geometry, quantile histogram edges and
distance thresholds. `compare` applies them unchanged to each future
batch. It reports per-row Q/T2, empirical threshold exceedances, per-feature
population stability index (PSI) and standardized mean differences.

Distances use standardized calibration-prefix outputs. PSI and mean
differences concern the prefix-output feature space, with its propagated
axis. The mean difference is divided by the calibration sample standard
deviation, not a test statistic's standard error. Constant variables use
scale one; undefined retained PCA variances give explicit NaN T2 and a
false `DefinedT2` flag. A constant feature's single-bin PSI cannot detect
all shifts, while its mean difference remains visible.

`Confidence` chooses the calibration order statistic at `ceil(n*c)` for
Q/T2. It does not guarantee that proportion of future samples will pass.
PSI/mean-shift flag settings are descriptive thresholds rather than
p-values, multiple-testing corrections or causal diagnoses. Reference bins
include unbounded outer edges; positive pseudocounts smooth empty bins.
Smoothing mass is defined in reference-sample units and applied to both
empirical proportions; simply repeating the same distribution does not
create PSI drift because the incoming batch has a different size.
Finite-sample histogram variability still depends on batch size.

When labels/axes are supplied at fit, the fitted schema checks them at
comparison. The monitor rejects known stochastic augmentation prefixes;
ordinary custom transforms remain responsible for deterministic fixed
behavior. Save the complete fitted monitor, preprocessing/schema and
reference provenance. Do not refit it on a suspect batch before assessing
that batch. Drift detection is separate from correction or model updating.
