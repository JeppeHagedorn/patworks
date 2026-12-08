# Choosing and checking a detection threshold

Use `patworks.metrics.detectionPerformance` with one binary truth value and one continuous score per observation. Larger scores must favor the positive material or class. The function chooses a threshold from the designated calibration cohort and applies it unchanged to every other cohort. For an independent evaluation, fit the model on separate training data and select the threshold using validation or out-of-fold scores. Keep acquisition batches and specimens intact when making those splits. The rule that matters most: choose the threshold on calibration or validation scores only, then report its sensitivity and false-positive rate on a separate cohort. The three ways to set the threshold are listed under [Choose and reuse an operating point](#choose-and-reuse-an-operating-point).

## Worked example

<!-- not run: template for your own data -->
```matlab
% Separate calibration and test measurements from the same scoring model.
cohort = [repmat("calibration",numel(calScore),1); repmat("test",numel(testScore),1)];
r = patworks.metrics.detectionPerformance([calPositive(:);testPositive(:)], ...
    [calScore(:);testScore(:)],Cohort=cohort, ...
    SpecimenIDs=[calSpecimen(:);testSpecimen(:)], ...
    OriginalRows=[calRows(:);testRows(:)],MaxFalsePositiveRate=0.05);
r.Threshold
r.Summary

view = patworks.plotting.DetectionPerformancePlot(r,[Xcal;Xtest],Axis=nm);
view.show();
% Inspect a source row even when two cohorts use the same row numbers.
firstFP = find(r.Rows.Cohort=="test" & r.Rows.Outcome=="FP",1);
if ~isempty(firstFP)
    view.selectSamples("test",r.Rows.OriginalRow(firstFP));
end
```

Click a point in the decisions panel to inspect its spectrum. Shift-click adds or removes a row. `view.exportSelected()` returns cohort, original row, truth, score and decision. The figure marks the selected operating point on each cohort's ROC and precision–recall curves. Use `Unit="specimen"` on the plot to inspect specimen performance. The decision and spectrum panels retain row-level identities. Views sharing the same identities also work with `patworks.plotting.linkSelections`.

## Choose and reuse an operating point

- **Default.** Maximize sensitivity minus false-positive rate on callable calibration observations (Youden's J). Equal optima select the highest threshold.
- **False-alarm constraint.** `MaxFalsePositiveRate=F` maximizes calibration sensitivity among thresholds with callable false-positive rate at most F. At equal sensitivity it selects the highest threshold. The cap describes the calibration observations.
- **Fixed threshold.** Pass `Threshold=r.Threshold` to evaluate new data without calibration labels. A score equal to the threshold counts as positive. A threshold of `Inf` declares no callable scores positive.
- **Specimen rule.** With `SpecimenIDs`, specify `CalibrationUnit="specimen"` to choose the rule at the specimen level. Within a specimen, any positive truth makes the specimen positive and the maximum callable score supplies its prediction score. All-abstained specimens receive a no-call. `r.Specimens.NoCallRows` identifies partial coverage. Identifiers must refer to distinct physical specimens across cohorts.

## ITD and PLS-DA scores

For a single material in ITD, keep the matching rows of scores, truth, spectra and source indices. Exclude pixels outside the region of interest. Carry genuine no-calls explicitly so that they remain in the denominators. Here `known` is an independently assigned binary truth vector, `specimen` identifies the physical specimens, and `det` is the image's ITD result.

<!-- not run: template for your own data -->
```matlab
k = 1;
included = det.PixelClass~="excluded";
calibration = patworks.metrics.detectionPerformance(known(included),det.Scores(included,k), ...
    NoCall=det.PixelClass(included)=="no-call", ...
    OriginalRows=find(included),SpecimenIDs=specimen(included));
```

The continuous curve evaluates rethresholding a target score. To audit the exact original ITD high-threshold decisions, pass `double(det.Classifications(included,k)=="detected")` as the score with `Threshold=1` and the same no-call mask. This retains the detector's strict threshold, positive-contribution gate and residual override. Its binary scores have just one nontrivial operating point.

For a fitted binary `PLSDA`, `decisionFunction(X)` returns positive scores in favor of `model.Classes(2)`. Use `truth==model.Classes(2)` or flip both the score direction and the binary truth to study the first class. A multiclass model returns one score column per entry in `model.Classes`. Select one column and supply one-vs-rest truth. Preprocessing must match the model used to generate each score.

## NAS scores on low-level blends

Fit the NAS direction and its blank-RMS scale with separate reference and placebo material. Complete the model calibration before generating scores for threshold selection and final evaluation. Here `cohort` contains `"calibration"` for threshold-selection preparations and `"test"` for independently prepared test material. Keep repeat scans of a preparation in the same cohort.

<!-- not run: template for your own data -->
```matlab
scores = patworks.detection.applyNetAnalyteSignal(nasModel,X,Metadata=meta);
operatingPoint = patworks.metrics.detectionPerformance(isPositive,scores.SignalToError, ...
    Cohort=cohort,SpecimenIDs=preparationID,CalibrationUnit="specimen", ...
    NoCall=~isfinite(scores.SignalToError),MaxFalsePositiveRate=0.05);
```

This specimen-level rule uses the largest callable scan score per preparation. Fix the scan count and sampling protocol when using that rule. The target calibration false-positive rate and the held-out performance are reported separately. [NAS score construction and blank roles](MODELS.md#mixtures-cls-iot-mcr-and-net-analyte-signal)

## Ties, no-calls and missing classes

`r.Curves(i).Points` starts at the unattainable upper threshold and adds complete groups of equal scores in descending order. ROC area uses trapezoids. Average precision sums each increase in recall multiplied by precision after that group. Precision is undefined when there are no positive predictions. ROC area needs callable observations of both classes. Average precision needs at least one callable positive. Fixed-threshold evaluation preserves cohorts with a missing class or no callable scores. Automatic selection requires both classes in calibration. [ROC convention](https://scikit-learn.org/stable/modules/generated/sklearn.metrics.roc_curve.html) · [Average precision](https://scikit-learn.org/stable/modules/generated/sklearn.metrics.average_precision_score.html)

| Summary field | Denominator |
| --- | --- |
| `Coverage` | All known observations or specimens in the cohort |
| `Sensitivity`, `Specificity` | Callable positives and callable negatives, respectively |
| `Precision` | Callable predicted positives |
| `DetectedPerPositive` | All known positives, including positive no-calls |
| `FalseAlarmsPerBlank` | All known negatives, including negative no-calls |
| `PositiveNoCalls`, `NegativeNoCalls` | Counts by truth class |

The curve denominators are callable observations. Keep coverage and no-call counts alongside areas and rates so that changing rejection behavior remains visible.
