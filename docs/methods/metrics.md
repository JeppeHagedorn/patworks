# Metrics

`patworks.metrics`: Prediction errors, class scores, regression statistics, model comparison, detection limits and spectral distances.

Guides: [Validating a calibration: cross-validation, nested CV and test sets](../VALIDATION.md), [Quantifying uncertainty and method performance](../UNCERTAINTY.md), [Compare two models on the same observations](../PAIRED_MODEL_COMPARISON.md), [Choosing a model](../MODELS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.metrics.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`accuracy`](../../+patworks/+metrics/accuracy.m) | function | Fraction of samples assigned to the correct class | `SampleWeights`, `ClassOrder` |
| [`balancedAccuracy`](../../+patworks/+metrics/balancedAccuracy.m) | function | Mean of the per-class recall (fair to rare classes) | `SampleWeights`, `ClassOrder` |
| [`classificationReport`](../../+patworks/+metrics/classificationReport.m) | function | Per-class sensitivity, specificity, precision, F1 and MCC | `Classes` |
| [`confusionMatrix`](../../+patworks/+metrics/confusionMatrix.m) | function | Count predicted classes against true classes | `SampleWeights`, `ClassOrder` |
| [`definition`](../../+patworks/+metrics/definition.m) | function | Look up a metric's task and whether lower or higher is better |  |
| [`detectionPerformance`](../../+patworks/+metrics/detectionPerformance.m) | function | Choose a detection threshold and report sensitivity and specificity | `Cohort`, `CalibrationCohort`, `Threshold`, `MaxFalsePositiveRate`, `SpecimenIDs`, `CalibrationUnit`, `NoCall`, `OriginalRows` |
| [`evaluate`](../../+patworks/+metrics/evaluate.m) | function | Compute any built-in metric by name | `Metric`, `SampleWeights`, `ClassOrder`, `VectorAsSamples` |
| [`limitOfDetection`](../../+patworks/+metrics/limitOfDetection.m) | function | Estimate detection and quantitation limits of a PLS, PCR or MLR model | `Multiplier`, `Alpha`, `Beta`, `LOQFactor`, `SpectralVariance`, `BlankSpectra`, `ResponseVariance`, `CVPredictions`, and 7 more |
| [`mae`](../../+patworks/+metrics/mae.m) | function | Mean absolute error of predictions | `SampleWeights`, `VectorAsSamples` |
| [`matthewsCorrelation`](../../+patworks/+metrics/matthewsCorrelation.m) | function | Matthews correlation coefficient (MCC) of class predictions | `SampleWeights`, `ClassOrder` |
| [`mse`](../../+patworks/+metrics/mse.m) | function | Mean squared error of predictions | `SampleWeights`, `VectorAsSamples` |
| [`pairedClassifierComparison`](../../+patworks/+metrics/pairedClassifierComparison.m) | function | McNemar test of two classifiers on the same held-out samples | `SampleInfo`, `ModelNames`, `ClassOrder` |
| [`pairedModelComparison`](../../+patworks/+metrics/pairedModelComparison.m) | function | Compare two models on the same held-out samples | `ModelNames`, `ResponseNames`, `SampleInfo`, `CandidateSampleInfo`, `NumBootstraps`, `BootstrapUnit`, `Confidence`, `Seed` |
| [`r2`](../../+patworks/+metrics/r2.m) | function | Coefficient of determination (R²) of predictions | `SampleWeights`, `VectorAsSamples` |
| [`randomizationTest`](../../+patworks/+metrics/randomizationTest.m) | function | Test whether two models differ in prediction error (paired) | `Groups`, `Loss`, `Tail`, `NumPermutations`, `Seed` |
| [`regressionStatistics`](../../+patworks/+metrics/regressionStatistics.m) | function | Summarize prediction errors per response, cohort and batch | `Cohorts`, `Batches`, `NumBootstraps`, `Confidence`, `Seed`, `SpecimenIDs`, `ScanIDs`, `Conditions`, and 1 more |
| [`rmse`](../../+patworks/+metrics/rmse.m) | function | Root mean squared error of predictions | `SampleWeights`, `VectorAsSamples` |
| [`rpd`](../../+patworks/+metrics/rpd.m) | function | Ratio of performance to deviation (reference SD over RMSE or SEP) | `Denominator`, `SampleWeights`, `VectorAsSamples` |
| [`sep`](../../+patworks/+metrics/sep.m) | function | Standard error of prediction (SEP), the bias-corrected error SD | `SampleWeights`, `VectorAsSamples` |
| [`slope`](../../+patworks/+metrics/slope.m) | function | Slope of predicted against reference values | `SampleWeights`, `VectorAsSamples` |
| [`spectralDistance`](../../+patworks/+metrics/spectralDistance.m) | function | Distances between every pair of spectra in two sets | `Method`, `Calibration`, `Regularization` |
| [`syx`](../../+patworks/+metrics/syx.m) | function | Residual standard deviation about the predicted-vs-reference line | `SampleWeights`, `VectorAsSamples` |
| [`trustworthiness`](../../+patworks/+metrics/trustworthiness.m) | function | How well a low-dimensional map keeps the true neighbours | `NumNeighbors` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.
