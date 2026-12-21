---
name: patworks-normalization-qc
description: Trace flat, non-finite or unusually scaled spectra through a fitted PATworks normalization step (SNV, MSC, PQN, vector, band or peak normalization) in MATLAB R2026b, inspect each scan's divisor and identify the original rows that need review. Use when the user requests PATworks or the project uses patworks.*.
---

# Trace normalization failures scan by scan

Use the step fitted on calibration data and keep the original scan IDs.
First compare the number of variables, the axis values, their order and
units with calibration: a matching matrix width alone does not prove the
variables line up.

For a fitted `patworks.Pipeline`, pass the **original** spectra and
`Step=k` to `patworks.preprocessing.normalizationReport`; the report runs
steps 1 to k-1 first, so an already transformed matrix would be corrected
twice. For a fitted normalizer on its own, pass the spectra as they enter
that step and omit `Step`. For SpectralData `d` pass `d.X`,
`ScanIDs=d.SampleID` and `Metadata=d.metadata()`.

```matlab
cal = [1 2 3 4; 4 3 2 1];
snv = fit(patworks.preprocessing.SNV(), cal);
X = [cal(1,:); 0 0 0 0; 1 NaN 3 4; 1 1 1 1.00001];
ids = ["ordinary"; "flat"; "bad-channel"; "tiny-spread"];
[q, z] = patworks.preprocessing.normalizationReport(snv, X, ...
    ScanIDs=ids, AbsDivisorLimits=[1e-3 Inf]);
disp(q.Scans(q.Scans.NeedsReview, ["OriginalRow" "ScanID" "RawDivisor" "Divisor" "Action" "Reason"]))
assert(isequal(q.Scans.NeedsReview, [false; true; true; true]))
assert(all(isnan(z(3,:))))                    % non-finite input is rejected
expected = (X(1,:) - mean(X(1,:))) / std(X(1,:), 1);
assert(max(abs(z(1,:) - expected)) < 1e-12)   % SNV divides by the population SD
```

The same check on a fitted pipeline (finite scans only): smoothing, then
SNV as step 2, then centring. Put row-wise normalization (SNV, MSC) before
column centring or scaling; after centring, SNV's divisor measures the
distance from the calibration mean, not the scatter of the scan.

```matlab
pipe = fit(patworks.Pipeline({patworks.preprocessing.SavGol(Window=3, PolyOrder=1), ...
    patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()}), cal);
kept = [1 2 4];
qp = patworks.preprocessing.normalizationReport(pipe, X(kept,:), Step=2, ScanIDs=ids(kept));
assert(qp.Method == "patworks.preprocessing.SNV" && qp.Step == 2)
assert(isequal(qp.Scans.NeedsReview, [false; true; false]))   % no limit: tiny spread passes
assert(qp.Scans.Divisor(3) > 0 && qp.Scans.Divisor(3) < 1e-3)   % tiny but not zero
```

The toy lower limit `1e-3` flags the last scan although its output is
finite. Choose real limits from the measurement procedure and calibration
evidence; never tune them on a test outcome.

Report the original row, scan ID, `RawDivisor`, `Divisor`, `Action` and
`Reason` from `q.Scans`. For band-based steps add the band `Coordinates`
from `q.BandSets` with `q.XAxisUnits`. A flag can accompany a division that
was still performed. Review flagged scans before prediction, keep every row
identity and record any exclusion. For a zero difference spectrum check
whether a reference was subtracted from itself. If an earlier pipeline
step fails first, inspect the input to that step and report that failure
separately.
