---
name: patworks-paired-comparison
description: Compare two PATworks regression models (MATLAB R2026b) on matched held-out predictions, check that the prediction tables align by scan, specimen and batch, and interpret differences in RMSE, bias and agreement with cluster-bootstrap intervals. Use when the user requests PATworks or the project uses patworks.*, and asks whether a new model is better.
---

# Compare two models on the same material

Name baseline A, candidate B, the response, its units and the direction of
improvement. Confirm the reference assays, preprocessing provenance and
assessment sets are comparable. If the candidates were chosen on these
rows, call the comparison exploratory.

For two validation results (`crossValidate` or `nestedValidate`), reuse
identical outer splits and pass both results to
`patworks.metrics.pairedModelComparison`. Give `SampleInfo=` a table with a
unique `SampleID` per original row (optional `SpecimenID`, `Batch`), and
`CandidateSampleInfo=` when B's rows are in another order. If the
assessment sets differ, rerun both with common splits: a shared fold
number does not make two test sets the same.

For two external prediction tables, put the IDs in each table: `SampleID`
for each scan, `SpecimenID` for repeated physical units and `Batch` for
shared production runs, with `Observed` and `Predicted`. This toy example
reverses B's rows and checks the sign and size of the result against a
hand calculation.

```matlab
id = "scan" + (1:12)';
vial = repelem((1:6)', 2);
y = 10 + vial;
err = repmat([-1; 2], 6, 1);
A = table(id, vial, y, y + err, 'VariableNames', ...
    {'SampleID', 'SpecimenID', 'Observed', 'Predicted'});
B = A;
B.Predicted = y + err/2;                      % half the error of A
reversed = B(end:-1:1, :);
r = patworks.metrics.pairedModelComparison(A, reversed, ModelNames=["Current" "New"], ...
    NumBootstraps=200, BootstrapUnit="specimen", Seed=2300);
assert(r.Summary.Pairs == 12 && r.Summary.MissingPairs == 0)
assert(abs(r.Summary.DeltaRMSE + sqrt(2.5)/2) < 1e-12)   % B - A, negative favours B
assert(abs(r.Summary.Bias_A - 0.5) < 1e-12)
same = patworks.metrics.pairedModelComparison(A, B, ModelNames=["Current" "New"], ...
    NumBootstraps=200, BootstrapUnit="specimen", Seed=2300);
assert(isequal(same.Summary, r.Summary) && isequal(same.Intervals, r.Intervals))
disp(r.Summary(:, ["Pairs" "RMSE_A" "RMSE_B" "DeltaRMSE" "Bias_A" "Bias_B" "DeltaBias"]))
disp(r.Intervals)
disp(r.BySpecimen(:, ["SpecimenID" "Pairs" "DeltaRMSE"]))
```

Investigate unmatched IDs, changed references or duplicate rows at the
source; never trim either table silently (mismatches stop with
`patworks:metrics:PairAlignment` or `patworks:metrics:PairIdentity`;
validation results with different splits, test sets or training rows stop
with `patworks:metrics:PairSplits`).
Inspect `r.Coverage`, `r.Appearances`, `MissingPairs` and
`ZeroWeightPairs`. Repeated test appearances and repeated scans give some
material more weight; resampling clusters does not equalize it.

## Interpret

Report both models' errors and the differences in assay units.
Differences are B minus A: a negative `DeltaRMSE` favours B. Compare each
signed bias with zero. SEP is the spread of the bias-corrected residuals;
Syx the scatter about the fitted predicted-versus-reference line. Inspect
slope and intercept when agreement matters.

Choose `BootstrapUnit` from the study design: `"batch"` (with a `Batch`
column) when specimens share a run effect. The intervals condition on the
two fitted models and leave out refitting uncertainty. Six specimens and
200 draws show the mechanics only. Report the number of clusters
(`r.Intervals.Clusters`), the seed, the draw count and the practical
improvement threshold; an interval that crosses zero leaves the direction
open.
