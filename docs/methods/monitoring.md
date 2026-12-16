# Monitoring

`patworks.monitoring`: Watch a running model: residual charts, batch shifts, blend end points and sampling error.

Guides: [Monitoring a calibration in use](../MONITORING.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.monitoring.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`alignMeasurements`](../../+patworks/+monitoring/alignMeasurements.m) | function | Match samples to the scans that represent them, with lag and window | `Lag`, `TimeUnit`, `Aggregation`, `MinScans`, `MinCoverage`, `Causal`, `PredictionTimes`, `Values` |
| [`BatchMonitor`](../../+patworks/+monitoring/BatchMonitor.m) | class | Check whether a new batch of spectra still looks like the calibration | `Preprocessing`, `NumComponents`, `Confidence`, `LimitMethod`, `NumBins`, `PSIThreshold`, `MeanShiftThreshold`, `PseudoCount` |
| [`kalmanFilter`](../../+patworks/+monitoring/kalmanFilter.m) | function | Filter a time series with a discrete linear Kalman filter | `Tolerance`, `Times`, `InitialTime` |
| [`kalmanModel`](../../+patworks/+monitoring/kalmanModel.m) | function | Interval-dependent F and Q of a common continuous-time model |  |
| [`kernelTwoSampleTest`](../../+patworks/+monitoring/kernelTwoSampleTest.m) | function | Test whether two sets of spectra come from the same distribution | `NumPermutations`, `KernelScale`, `ReferenceSpecimenIDs`, `NewSpecimenIDs`, `Seed`, `MaxKernelBytes` |
| [`movingBlockSD`](../../+patworks/+monitoring/movingBlockSD.m) | function | Follow blend uniformity with the moving-block standard deviation | `BlockSize`, `Statistic`, `Relative`, `Threshold`, `Consecutive`, `Time` |
| [`replayReferenceRun`](../../+patworks/+monitoring/replayReferenceRun.m) | function | Replay what a reference-scan calibration predicted during a run | `ReferenceScanID`, `MinAssays`, `PredictionWindow`, `LibraryVariables`, `ScanAxis`, `LibraryAxis`, `SpectralMethod`, `SpectralWindow` |
| [`ResidualControlChart`](../../+patworks/+monitoring/ResidualControlChart.m) | class | EWMA and CUSUM charts of prediction residuals over time | `Lambda`, `LimitMultiplier`, `Allowance`, `DecisionInterval` |
| [`traceRunPrediction`](../../+patworks/+monitoring/traceRunPrediction.m) | function | Show the scans, calibration and assays behind one replayed prediction |  |
| [`variogram`](../../+patworks/+monitoring/variogram.m) | function | Characterise a process series and its sampling error (theory of sampling) | `MaxLag`, `Relative`, `Mass`, `NuggetLags`, `Spacing`, `NumIncrements` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
