# Method validation

`patworks.validation`: Accuracy, precision and range of an analytical method, simulated instrument errors and validation reports.

Guides: [Quantifying uncertainty and method performance](../UNCERTAINTY.md), [Exporting validation evidence as reports](../VALIDATION_REPORTS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.validation.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`assessMethodPerformance`](../../+patworks/+validation/assessMethodPerformance.m) | function | Assess accuracy, precision and range of an analytical method | `Units`, `IndependentUnit`, `Scope`, `ScansPerResult`, `BiasLimit`, `ErrorLimit`, `ProjectedErrorLimit`, `PrecisionLimit`, and 13 more |
| [`assessSpectralPrecision`](../../+patworks/+validation/assessSpectralPrecision.m) | function | Repeatability and reproducibility of spectra and predicted results | `Model`, `ResponseNames`, `ResponseUnits`, `Units`, `Axis`, `AxisName`, `AxisUnits`, `ScansPerResult`, and 22 more |
| [`challengeModel`](../../+patworks/+validation/challengeModel.m) | function | Challenge a fitted procedure with a disturbance swept both ways | `Limit`, `Criterion`, `Y`, `Response`, `Axis`, `AxisUnits`, `RequiredChannels`, `EdgePolicy`, and 10 more |
| [`compareChallenges`](../../+patworks/+validation/compareChallenges.m) | function | Compare two procedures challenged with the same disturbances | `Names` |
| [`methodPerformanceApp`](../../+patworks/+validation/methodPerformanceApp.m) | function | Open an interactive app to explore a method performance study | `Visible` |
| [`plotChallenge`](../../+patworks/+validation/plotChallenge.m) | function | Plot the response curve and alarm rates of a challenge study | `Visible` |
| [`plotMethodPerformance`](../../+patworks/+validation/plotMethodPerformance.m) | function | Plot error by level and precision by scope of a method assessment | `Condition`, `Visible` |
| [`plotSpectralPrecision`](../../+patworks/+validation/plotSpectralPrecision.m) | function | Plot precision sources by wavelength and SD against scans per result | `Condition`, `Visible` |
| [`propagateSpectralUncertainty`](../../+patworks/+validation/propagateSpectralUncertainty.m) | function | Simulate how instrument errors propagate into predictions | `NoiseSD`, `ShiftSD`, `BaselineOffsetSD`, `BaselineSlopeSD`, `MultiplicativeSD`, `Axis`, `NumSimulations`, `Confidence`, and 4 more |
| [`writeMethodPerformanceReport`](../../+patworks/+validation/writeMethodPerformanceReport.m) | function | Export a method assessment as an HTML report with CSV tables | `IncludePlots` |
| [`writeModelReport`](../../+patworks/+validation/writeModelReport.m) | function | Export a fitted PLS model's diagnostics as an HTML report | `OutputFolder`, `XTest`, `YTest`, `Title`, `Provenance`, `Metadata`, `FeatureSchema`, `MaxPlotComponents`, and 9 more |
| [`writePairedModelReport`](../../+patworks/+validation/writePairedModelReport.m) | function | Export a paired model comparison as an HTML report with CSV tables | `OutputFolder`, `Title`, `IncludePlots` |
| [`writeSpectralPrecisionReport`](../../+patworks/+validation/writeSpectralPrecisionReport.m) | function | Export a spectral precision study as an HTML report with CSV tables | `IncludePlots` |
| [`writeValidationReport`](../../+patworks/+validation/writeValidationReport.m) | function | Export a cross-validation run as an HTML report with CSV tables | `OutputFolder`, `Title`, `Observed`, `SampleIDs`, `Groups`, `SpecimenIDs`, `Conditions`, `Batches`, and 3 more |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
