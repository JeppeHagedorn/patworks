# Inspect normalization scan by scan

Use `patworks.preprocessing.normalizationReport` with the **fitted** normalizer and the spectra that entered that step. It returns the measured divisor, the divisor actually applied, the band set used to estimate it, and a review reason for each scan. A second output returns the corrected spectra in the original row order.

```matlab
axisNm = [1000 1002 1006 1014];
meta = struct('XAxis',axisNm,'XAxisUnits',"nm");
cal = [1 5 1 9; 2 8 2 10];
new = [1 5 1 9; 1 2 4 8];
step = fit(patworks.preprocessing.BandNormalizer(Start=1000,End=1014,XAxis=axisNm, ...
    Aggregation="area",BaselineCorrection=true),cal);
[r,Y] = patworks.preprocessing.normalizationReport(step,new, ...
    Metadata=meta,ScanIDs=["blend-11";"blend-12"]);
r.Scans(:,["ScanID","BandSet","RawDivisor","Divisor","Action","NeedsReview"])
r.BandSets.Coordinates{1}
r.Scans(r.Scans.NeedsReview,["OriginalRow","ScanID","Reason"])
```

Here both scans use 1000, 1002 and 1006 nm. The fitted band uses an exclusive end. The first band has a baseline-corrected area of 12 and the whole spectrum is divided by 12. The second band lies on a straight line, so its area is zero. The band normalizer uses a divisor of one and the report flags that scan.

## Reading the results

| Field | Meaning |
| --- | --- |
| `Scans.OriginalRow`, `ScanID` | Input row and supplied identifier. IDs default to input row numbers. |
| `Scans.BandSet` | One-based key to `BandSets`. Identical band selections share an entry. Zero means the input scan was nonfinite and no bands were evaluated. |
| `BandSets.Indices`, `Coordinates`, `FeatureNames`, `Weights` | Actual fitted column indices, physical coordinates and names when provided, and nonzero weights for weighted scatter corrections. Use `XAxisUnits` for coordinate units. |
| `Scans.RawDivisor` | Measured factor before a fallback or epsilon adjustment. For robust normal variate this is the lower-tail spread. For MSC and EMSC it is the fitted reference slope. |
| `Scans.Divisor` | Actual signed divisor after the method's adjustment. A zero divisor is retained when the transform divides by zero. Rejected or explicitly zero-filled rows have no effective divisor and show NaN. |
| `Scans.Action`, `NeedsReview`, `Reason` | The configured transform action, a logical filter and its explanation. Checks include zero or nonfinite divisors, nonfinite output, method-specific degeneracies, and optional limits. |

Use `AbsDivisorLimits=[low high]` to flag a usable divisor whose absolute value lies outside an independently established range. Both endpoints are inclusive. Limits do not modify the result. The default `[0 Inf]` applies the built-in checks only. Factors have method-specific units. A change in physical axis units can also change an integrated-area divisor. Choose limits in the same representation as the fitted normalizer.

The report supports point, band mean/area, vector norm, row min–max/maximum, centered vector, PQN, and sample-mode Poisson scaling. It also supports SNV, subset SNV, robust normal variate, MSC, EMSC and VSN. PQN reports the usable reference channels remaining after its calibration mask. Robust normal variate reports each scan's actual lower-tail channels for the spread calculation. Centered vector normalization and VSN expose `Amplitude` and `ScaledSpread` because they divide in two stages. Their product can overflow even when the normalized spectrum is finite. VSN reports the nonzero-weight channels and uses the full fitted width in its weighted spread convention. Variable-wise scaling has a divisor per column and is outside this row report.

If a fitted method rejects an individual scan, the report records its raw factor where available and fills the corresponding audit output row with NaNs. Other scans remain available. A normal call to `transform` keeps the method's usual errors, warnings and output. A rejected scan should not be passed on to a predictive model as a valid observation.

## Inspecting a pipeline

```matlab
r = patworks.preprocessing.normalizationReport(fittedPipeline,Xtest, ...
    Step=2,Metadata=meta,ScanIDs=scanIDs);
writetable(r.Scans,'normalization-scans.csv')
plot(r.Scans.OriginalRow,r.Scans.Divisor,'.')
```

`Step` applies the preceding fitted steps and propagates their feature metadata before inspecting the selected step. Those preceding steps must be able to transform the supplied batch. All row identifiers and flags refer to the supplied spectra. For cross-validation, inspect each held-out fold with its own fitted pipeline and original scan IDs. A flagged row is a prompt to inspect the input spectrum, reference bands and acquisition record. [Centering and scaling](CENTERING_SCALING.md)

## Extending the report

A new row normalizer can implement the hidden `normalizeRows` hook. Share its numerical calculation with ordinary transformation so the reported factors follow the fitted algorithm. The two-output form returns the corrected spectra and per-row details from `normalizationDetails`. It can describe rejected scans while processing the rest of the batch. Supply one-based indices for fixed support or a logical scan-by-channel mask for scan-specific support. Test the ordinary transform's existing error policy as well as report values on mixed valid and invalid scans.
