# Trace predictions to a run reference and offline assays

`patworks.monitoring.replayReferenceRun` reconstructs what a monitoring workflow could have predicted at each scan time in one run. It keeps the reference intensity spectrum, library mapping, assay sampling and release times, and every calibration version. For any reported prediction, `traceRunPrediction` returns the contributing scans, their weights and the offline results used to calibrate them.

Run `demoReferenceRun` from the examples folder. In this generated example, the second calibration sample is taken at hour 5, its result becomes available at hour 7, and the next scan at 7.5 h is the first updated prediction.

```matlab
addpath('examples')
d = demoReferenceRun;
r = d.Replay;
q = patworks.monitoring.traceRunPrediction(r,"scan-16","A");
q.Prediction(:,["ScanID","ScanTime","ReferenceScanID","ReferenceTime","Version","Prediction"])
q.Contributors(:,["ScanID","ScanTime","Version","RawPrediction","Weight"])
q.Calibrations(:,["Version","Component","Slope","Intercept","AssayIDs"])
q.Assays(:,["AssayID","SampleTime","MatchedScanID","MatchedScanTime","AvailableTime","Value"])
```

## Supply a run

```matlab
r = patworks.monitoring.replayReferenceRun(intensity,scans,library,initial,assays, ...
    ReferenceScanID=scans.ScanID(1),ScanAxis=wavelength,LibraryAxis=wavelength, ...
    MinAssays=4,PredictionWindow=1);
```

| Input | Contract |
| --- | --- |
| `intensity`, `scans` | One spectrum per table row. `ScanID` is unique and `ScanTime` strictly increases. Use elapsed numeric times in one unit, durations, or compatible datetimes throughout. |
| `library` | One row per constituent in the differential-absorbance representation, with optional other constituents such as scatter. The fitted native CLS model uses unconstrained coefficients. |
| `initial` | One row per `Analyte`, with its one-based library `Component`, initial `Slope` and `Intercept`. The initial prediction is `Slope * ComponentScore + Intercept`. |
| `assays` | One row per analyte result, with `AssayID`, `Analyte`, `SampleTime`, `AvailableTime`, `Value` and `Role`. Roles are `"calibration"` and `"evaluation"`. IDs are unique within each analyte. A sample ID can be shared by multiple analytes. Supply `table()` for a run without assays. Extra columns, such as a laboratory record ID or release-time source, are retained. |

### Reference and wavelength grid

The reference defaults to the first scan. Select another recorded scan by ID when the operating procedure calls for it. Earlier scans are marked `awaiting reference`. The reference is used for the rest of this run. Replay a new run separately with its own reference.

The signal is the negative base-10 logarithm of scan intensity divided by reference intensity, channel by channel. The reference itself has zero differential absorbance. A nonpositive or nonfinite reference value on a contributing channel raises an error identifying its position. An invalid later scan gets a missing prediction with channel positions in `Scans.InvalidChannels`. `ReferenceIntensity` and `Reference` retain the actual reference row and identity.

With `SpectralMethod="direct"`, the library is fitted to differential absorbance over the selected input channels. With `SpectralMethod="centered-gradient"`, each library row is mean-centered, differentiated per channel and re-centered. Each measured difference spectrum is mean-centered, optionally LOESS-smoothed, differentiated per channel, optionally smoothed again, cropped and re-centered. `SpectralWindow` is a window in channels. A value of one disables smoothing. This second mode uses the full scan before the crop.

`LibraryVariables` maps each library column to a distinct, ordered input column. The default is all channels. If you supply physical axes, both are required and the selected coordinates must match in the same order and units. Align differing axes before invoking the replay. Without physical axes the output records `Grid.Basis="channel indices only"`. An index match verifies array dimensions; wavelength registration requires physical coordinates.

### When an assay becomes eligible

1. The default match is the most recent scan at or before the assay's **sampling time**, inside the recorded run. Supply optional `AnchorScanID` to use a recorded pairing instead. The report retains the match rule, row, ID and time. An unknown explicit ID stays unmatched.
2. A finite calibration result becomes eligible on the first scan **strictly after both** its result-availability time and its matched scan time. An equal-time result first affects the following scan. Missing availability (`NaN`, a missing duration, or `NaT`), an unusable matched scan, and a missing assay value are recorded separately. A held-out evaluation result never updates the calibration.
3. At each new eligibility event, each analyte fits assay concentration on its matched component score using all eligible results for that analyte. `MinAssays` defaults to four. Too few assays or indistinguishable scores leave the active coefficients in place. `Updates` records the decision. Use calibration roles only for the desired anchors to retain a four-assay calibration.

A release time inferred from an acquisition schedule is an assumption. Store it alongside its source, or leave it missing to see what can be justified from recorded releases alone. Compare `SampleTime` and `MatchedScanTime` to see the gap between the sample and the scan. Its acceptability depends on sampling practice and how rapidly the process changes.

### Reading a prediction

`Predictions` has one row per scan and analyte. Version zero uses the supplied initial coefficients. Later versions are numbered separately for each analyte. Each successful version in `Calibrations` links to its exact `AssayIDs`. `Assays.FirstEligibleRow` describes when a result could be used. Its inclusion in a specific fitted version is recorded in `Calibrations.AssayIDs`.

`RawPrediction` uses the current scan and calibration version. With an odd `PredictionWindow` greater than one, `Prediction` is the endpoint of a straight-line fit to the trailing raw predictions. Smoothing starts after the first assay-based calibration, once a complete valid window is available. An incomplete window or a gap yields the current raw value. Earlier raw predictions retain their original versions. Consequently a smoothed prediction just after an update can depend on two calibrations. `traceRunPrediction` lists all contributing versions and their assay evidence. The endpoint weights can be negative and sum to one. A no-call has an explicit status and no prediction contributors.

For a chronological accuracy check, use finite `evaluation` assays and compare at their matched scan rows. Report the initial or updated version, the smoothing rule and the time unit alongside prediction errors. Repeated scans are measurements within a run. Independent runs are needed for a between-run performance assessment.
