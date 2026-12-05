# Regression validation by response, cohort and batch

For repeatability, intermediate precision, reproducibility and error criteria
across tested concentrations, use the [analytical method performance workflow](METHOD_PERFORMANCE.md).

Use held-out predictions to measure where a model succeeds or fails. Each row of the inputs is one observation and each column is one response. The function uses the supplied predictions without fitting a model.

```matlab
r = patworks.metrics.regressionStatistics(measured,predicted, ...
    Cohorts=cohort,Batches=batchID,ResponseNames=["potency","moisture"], ...
    NumBootstraps=1000,Seed=42);
r.Summary
r.ByBatch
r.Intervals(r.Intervals.Metric=="Bias",:)
patworks.plotting.plotRegressionResiduals(r,Response="potency")
```

`Summary` contains one row per cohort and response. When batch IDs are present, `ByBatch` breaks the same metrics down by batch within each cohort. Rows with NaN in either measurement or prediction are excluded for that response and counted in `MissingPairs`. A one-row, multi-column matrix represents one observation with several responses. Use a column vector for a series of observations of a single response.

| Statistic | Definition |
| --- | --- |
| N, NumBatches | Counts of usable pairs and batches with at least one usable pair. NumBatches requires batch IDs. |
| Bias, MAE, RMSE | Mean signed, mean absolute and root mean squared error for `predicted - observed`. A positive bias means overprediction. |
| SEP | Sample standard deviation of the errors, using N−1 degrees of freedom. For unweighted observations, RMSE² = Bias² + (N−1)/N × SEP². |
| Slope, Intercept | Ordinary least-squares fit of predicted against observed values, with intercept. |
| R2 | One minus the ratio of squared prediction error to squared deviations of the observations from their mean. |

SEP is undefined for fewer than two pairs. Constant observed values have no identifiable slope, intercept or variance-based R2 and give NaN. The existing estimator scoring API retains its own constant-target convention.

## Physical specimens and scan repeatability

Supply one row per physical scan and one reference per specimen and response. The optional `ScanIDs` vector checks that an acquisition occurs once within each cohort. A physical specimen can have unequal numbers of scans or be measured under several conditions.

```matlab
r = patworks.metrics.regressionStatistics(reference,prediction, ...
    SpecimenIDs=specimen,ScanIDs=scanID,Conditions=staticOrMoving,Batches=runID);
r.Summary        % each usable scan has equal weight
r.SpecimenMeans  % observed value, scan counts, mean prediction and error
r.SpecimenSummary
r.Repeatability
patworks.plotting.plotRegressionResiduals(r,Unit="specimen");
```

`SpecimenSummary` uses the mean prediction of all usable paired scans for each specimen and gives each specimen equal weight. The same specimen ID is interpreted separately in each cohort. All finite references for a specimen and response must agree, even if a corresponding prediction is missing. A specimen with zero complete pairs appears in the audit table and counts as missing in the summary.

`Repeatability` reports the pooled SD of predictions within specimens for each cohort, condition and response. If batch labels are present, a set of replicates shares specimen, condition **and** batch. For each set of *n* usable scans the numerator accumulates squared deviations from the set mean and the denominator accumulates *n* − 1 degrees of freedom. Singleton sets contribute zero degrees of freedom. The reported SD is undefined when no set contains a pair. This describes repeat measurement of the same material with the fitted model. Separate crossed effects for operator, day or instrument require an appropriate experimental design.

When an inspector retains several cohorts, pass `SpecimenIDs`, `ScanIDs` and `Conditions` as structures with one vector per cohort, just as for `Batches`.

## Batch uncertainty

`NumBootstraps` defaults to zero. When enabled, the function samples whole batches uniformly with replacement within each cohort and recomputes the ordinary observation-weighted metrics. The observations within a selected batch travel together. `Intervals` reports the point estimate, percentile limits, and number of finite bootstrap replicates for each statistic. At least two contributing batches and two finite bootstrap estimates are needed for a limit. With few independent batches these limits can be unstable. The local random stream leaves the caller's RNG unchanged.

These intervals describe uncertainty in the supplied observations and predictions conditional on the fitted model. Refitting a calibration model, reselecting components and estimating variation across repeated predictions of one physical sample are separate analyses. A batch should identify the actual independent sampling unit for the intended claim.

## From a PLS inspector

```matlab
r = inspector.getValidationStatistics(Batches=struct( ...
    'train',calibrationBatches,'test',externalBatches), ...
    NumBootstraps=1000,Seed=42);
```

The batch structure must contain fields for each retained dataset, including `val` if present. The inspector collects its model predictions, keeps cohorts separate and forwards the numerical work to `regressionStatistics`. The residual plot shows one panel per selected cohort with common batch colors. Data tips show original input row and batch identity. For a completed CV with uneven coverage, explicitly choose whether to analyze test appearances or one prediction per independent sample.
