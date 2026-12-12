# Compare two models on the same observations

Use this workflow to decide whether changing preprocessing, wavelengths or the regressor improves predictions on the materials you care about. Keep the fitted predictions from both alternatives. Use a separate evaluation cohort or matching outer validation splits if you selected either recipe using data. The rule that matters most: compare the two models sample by sample on the same observations, and resample by the independent unit (specimen or batch), not by scan.

## Worked example

<!-- not run: runs a demo, which DemoSmokeTest covers -->
```matlab
addpath('examples')
r = demoPairedModelComparison;
r.External.Summary
r.External.Intervals
report = patworks.validation.writePairedModelReport(r.External, ...
    OutputFolder="results/paired-beer");
web(report.HTMLFile)
```

Both recipes smooth the spectra and use three PLS components. The second adds a training-only selectivity-ratio selector with 12 channels. The demo compares the same five calibration folds, refits each recipe on all 40 calibration beers and evaluates both on the supplied 20 test beers. The test table for model B is deliberately reversed. Each numerical pair in the report still belongs to the same beer.

## Which one do I use? Match the comparison to the experiment

| Existing evidence | What to supply |
| --- | --- |
| Completed ordinary or nested cross-validation on identical original rows | Pass both result structs. Supply a `SampleInfo` table with a unique `SampleID` per scan and optionally `SpecimenID` and `Batch`. Without the table, the original row number is the identity and the caller asserts that both input orders were identical. |
| Same experiment stored in a different order | Supply `SampleInfo` in A's original order and `CandidateSampleInfo` in B's. The comparison checks the original sample set, train/test/gap membership, tested appearances, groups, references and evaluation weights. |
| External predictions | Supply one table per model. Required columns are `SampleID`, `Observed` and `Predicted`. Optional columns are `Weight`, `SpecimenID` and `Batch`. Each row identifies one scan. Both tables use the same response column order and units. |

<!-- not run: template for your own data -->
```matlab
% cvA and cvB are completed using the same outer plan.
info = table(scanID,specimenID,batchID,VariableNames=["SampleID","SpecimenID","Batch"]);
c = patworks.metrics.pairedModelComparison(cvA,cvB,SampleInfo=info, ...
    ModelNames=["Production","Candidate"],ResponseNames="Concentration (mg/mL)");
patworks.plotting.plotPairedModelComparison(c,Level="batch");

% Each row belongs to an independent batch or a scan within that batch.
A = table(scanID,batchID,y,predictionA,VariableNames=["SampleID","Batch","Observed","Predicted"]);
B = A;
B.Predicted = predictionB;
e = patworks.metrics.pairedModelComparison(A,B,BootstrapUnit="batch", ...
    NumBootstraps=2000,Confidence=.95,Seed=17);
e.ByBatch
```

## Read the result

Differences are **B minus A**. A negative RMSE or MAE difference favors B. Bias is mean prediction minus reference, so its sign gives the direction of the offset. The scatter shows one absolute-error pair per eligible appearance. Points below the identity line favor B. The other panel shows which batches, specimens or splits gained or lost.

Each response uses the same positive-weight, finite pairs for both models. Repeated holdouts contribute repeated appearances. `Coverage` shows scans never held out, and `Appearances` records repeats, exclusions, weights and original indices. `BySpecimen` and `ByBatch` describe the scan errors within each unit. To evaluate the error of a reported specimen mean, aggregate both prediction tables and their references to that reporting unit before comparing.

Choose a bootstrap unit that was independently sampled in the experiment. Every draw keeps both predictions and all scans and appearances of the resampled unit together. The intervals describe uncertainty conditional on the recorded fits and validation design. Retraining variability requires rerunning the full fitting and selection procedure. Ordinary fold scores share training data, so treating folds as independent replicates can understate uncertainty. [Bengio and Grandvalet on K-fold variance](https://www.jmlr.org/papers/v5/grandvalet04a.html)

The HTML report includes the metrics, exclusions, interval bounds and eligible unit counts. Its linked CSVs preserve enough evidence to look up either prediction for a discrepant scan. Empty group tables are omitted. Use a fresh or empty output folder.

## Compare two classifiers: McNemar's test

`patworks.metrics.pairedClassifierComparison` is the counterpart for class
predictions. It takes two `crossValidate` (or `nestedValidate`) results of
classifiers on the same splits, or two tables with `SampleID`, `Observed` and
`Predicted` (optional `SpecimenID`), pairs the held-out predictions sample by
sample and counts the discordant samples: b classified correctly only by A,
c only by B. McNemar's test (McNemar 1947) asks whether b and c differ more
than chance allows: under equal error rates min(b, c) follows
Binomial(b + c, 1/2).

```matlab
d = patworks.datasets.load("iris"); y = string(d.classLabels());
folds = mod((0:numel(y)-1).', 5) + 1;
a = patworks.modelSelection.crossValidate(patworks.classification.PLSDA(NumComponents=1), d.X, y, FoldIDs=folds, NJobs=1);
b = patworks.modelSelection.crossValidate(patworks.classification.PLSDA(NumComponents=3), d.X, y, FoldIDs=folds, NJobs=1);
r = patworks.metrics.pairedClassifierComparison(a, b, ModelNames=["1 LV" "3 LV"]);
r.Summary(:, ["OnlyACorrect" "OnlyBCorrect" "PValueExact" "PValueMidP" "DeltaAccuracy" "DeltaMCC"])
```

| Column | Meaning |
| --- | --- |
| `OnlyACorrect`, `OnlyBCorrect` | the discordant counts b and c |
| `PValueExact` | exact two-sided binomial p-value, min(1, 2·P(X ≤ min(b, c))) |
| `PValueMidP` | mid-p value, 2·P(X ≤ min(b, c)) − P(X = min(b, c)); recommended by Fagerland, Lydersen and Laake (2013, BMC Med. Res. Methodol. 13:91), because the exact test is conservative |
| `ChiSquareCC`, `PValueChiSquareCC` | max(\|b − c\| − 1, 0)² / (b + c) with continuity correction and its chi-square (1 df) p-value, for reference only |
| `Accuracy_*`, `BalancedAccuracy_*`, `MCC_*`, `Delta*` | both models and the difference B − A |

Two rules keep the test honest:

- **One prediction per sample.** The test assumes independent units. A
  sample held out several times (repeated or Monte-Carlo cross-validation)
  gives correlated predictions, so such a result is refused
  (`patworks:metrics:RepeatedAppearances`). Compare the runs of one repeat,
  or aggregate each sample's predictions yourself (for example a majority
  vote) into a table with one row per `SampleID`.
- **The specimen is the unit when it is known.** With a `SpecimenID` (in the
  tables, or in `SampleInfo` for validation results) the replicate scans of a
  specimen are combined first: the specimen's class is the one most of its
  scans get (a tie gives no class and counts as wrong), and the test and the
  accuracy, balanced accuracy and MCC are computed over specimens.

A small p-value says the two models' error rates on these samples differ;
it does not say by how much (read `DeltaAccuracy`) and it is conditional on
this calibration set.
