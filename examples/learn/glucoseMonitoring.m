%[text] # Glucose: from calibration batches to monitoring new batches
%[text] An in-line spectroscopic glucose model is calibrated on some fermentation batches and then used to follow new ones. This sheet walks that path with the bundled glucose study: 728 spectra (357–3085 cm⁻¹) of 37 bioreactor batches, each spectrum with an off-line glucose reference. Most batches calibrate the model; the others play the role of new batches.
%[text] The central lesson is about validation. Spectra from one batch share the broth and the optics and look alike, so cross-validation must hold out whole batches. Holding out random spectra instead lets near-twins from the same batch sit on both sides of a fold, and the error estimate becomes too good to be true. (Data contributed by the PATworks author; also distributed with OneButtonChemometrics.)
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the batches
%[text] `patworks.datasets.load("glucose")` returns all spectra in one `SpectralData`. The `Batch` column names the batch (`bio8018`, `bio8019`, ...), with about one spectrum per day. The `Set` column (1–5) is the group in which the batches were stored.
%[text] **A set is not a batch.** Sets 1 and 2 hold spectra of the same batches, so only `Batch` tells which spectra belong together. Some spectra were stored twice, most of them with two different reference values; `load` returns each spectrum once with the mean of its references, and `d.Info.AveragedReferences` lists them.
d = patworks.datasets.load("glucose");
d
batches = groupsummary(table(d.Samples.Batch, d.Y(:, 1), 'VariableNames', ["Batch", "Glucose"]), ...
    "Batch", ["min", "max"], "Glucose")
%%
%[text] ## 2. What do the spectra look like?
%[text] Colour encodes the reference glucose. Large differences in overall intensity between spectra come from the optics and the broth, not from glucose. We keep the fingerprint region, 400–1800 cm⁻¹, where the glucose bands are; this is a fixed choice of columns, not something learned from the data.
patworks.plot.spectra(d, ColorBy=d.ResponseNames(1), Title="All glucose spectra");
fingerprint = d.window(400, 1800);
%%
%[text] ## 3. Calibration batches and new batches
%[text] The batches of sets 1–3 calibrate the model. The batches of sets 4 and 5 are set aside entirely: they stand in for future production batches and are used only in sections 6 and 7. No batch is on both sides. Sorting the new spectra by `SampleID`, which holds the batch and a time stamp, puts each batch in time order.
cal = fingerprint.where("Set", [1 2 3]);
newBatches = fingerprint.where("Set", [4 5]);
[~, timeOrder] = sort(newBatches.SampleID);
newBatches = newBatches.rows(timeOrder);
newBatchIDs = unique(newBatches.Samples.Batch);
fprintf("Calibration: %d spectra of %d batches; new: %d spectra of %d batches; %d batches in both\n", ...
    cal.NumSamples, numel(unique(cal.Samples.Batch)), newBatches.NumSamples, numel(newBatchIDs), ...
    numel(intersect(cal.Samples.Batch, newBatchIDs)));
%%
%[text] ## 4. Cross-validation that respects the batches
%[text] Five folds, each holding out several complete batches. (Leaving out one batch at a time asks the same question with one fit per batch; five folds are faster.) The grid shows the design: every column is a spectrum, grouped by batch, and each fold (row) tests some batches (orange) on a model trained on the others (blue).
batchSplits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="group", ...
    Groups=cal.Samples.Batch, NumFolds=5, Seed=7);
patworks.plot.splits(batchSplits, cal, GroupBy="Batch", Title="Whole batches held out");
%[text] Compare a random five-fold split of the same spectra: the batches are now cut up, with spectra in training and in test of the same fold.
randomSplits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="kfold", NumFolds=5, Seed=7);
patworks.plot.splits(randomSplits, cal, GroupBy="Batch", Title="Random folds mix the batches");
%%
%[text] ## 5. Preprocessing and the number of latent variables
%[text] A first-derivative Savitzky-Golay filter removes the sloping baseline, SNV removes the intensity differences, and mean centring prepares for PLS. All three are refitted inside every training fold. The error with whole batches held out is computed for 1 to 12 LVs, and `ScoreTolerance=0.05` takes the smallest model whose RMSECV is within 0.05 g/L of the best (an absolute tolerance in the error's units).
prepFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
search = patworks.modelSelection.plsPathSearch(prepFactory, struct('Name', "SG15 d1 + SNV + MC"), ...
    1:12, cal.X, cal.Y, Splits=batchSplits, Groups=cal.Samples.Batch, Aggregation="pooled", ...
    ScoreTolerance=0.05, ModelOptions=struct('Scale', false));
numLVs = search.BestNumComponents;
patworks.plot.cvCurve(search, cal);

prep = prepFactory([]);
template = patworks.Pipeline([prep.Steps, {patworks.regression.PLS(NumComponents=numLVs, Scale=false)}]);
model = fit(template, cal);
patworks.plot.preprocessing(model, cal, Steps=2, ColorBy=cal.ResponseNames(1));
%[text] How much does the choice of folds matter? The same pipeline, cross-validated with random folds, typically reports a smaller error, because each held-out spectrum has close neighbours from its own batch in the training set. The number with whole batches held out asks the right question: how well is a batch predicted that the model has not seen?
byBatch = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=batchSplits, ...
    Groups=cal.Samples.Batch, Scoring="rmse", Aggregation="pooled");
shuffled = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=randomSplits, ...
    Scoring="rmse", Aggregation="pooled");
%%
%[text] ## 6. How well does it predict the new batches?
%[text] The model fitted on the calibration batches predicts the new ones without any refitting. The table sets their RMSEP beside the two cross-validation errors: which of the two is closer to it?
rmsepNew = patworks.metrics.rmse(newBatches.Y, predict(model, newBatches));
table(["Cross-validation, whole batches"; "Cross-validation, random spectra"; "New batches"], ...
    [byBatch.PooledScore; shuffled.PooledScore; rmsepNew], 'VariableNames', ["Test", "RMSE"])
patworks.plot.predicted(model, cal, newBatches, Names=["Calibration batches", "New batches"]);
%[text] The residual plot asks whether errors grow with concentration or differ between the two sets. The next table gives the error of each new batch: the RMSEP is an average, and single batches lie well above and below it.
patworks.plot.residuals(model, newBatches, Versus="reference", ColorBy="Set", Limits=true);

rmsep = zeros(numel(newBatchIDs), 1);
for k = 1:numel(newBatchIDs)
    oneBatch = newBatches.where("Batch", newBatchIDs(k));
    rmsep(k) = patworks.metrics.rmse(oneBatch.Y, predict(model, oneBatch));
end
table(newBatchIDs, rmsep, 'VariableNames', ["Batch", "RMSEP"])
%%
%[text] ## 7. Follow the new batches over time
%[text] In operation the model produces a glucose trajectory per batch; the hollow markers are the reference values. The x-axis counts the spectra, one batch after the other, each in time order. Look for batches where the predictions track the references, and for batches where they run beside them: an offset that lasts a whole batch is the error that random folds hide.
trajectories = patworks.plot.trajectory(model, newBatches, GroupBy="Batch");
trajectoryLegend = trajectories.Graphics.Legend;
trajectoryLegend.Location = "eastoutside";   % one entry per batch: beside the plot

learnResult = struct('Name', "glucoseMonitoring", 'Status', "passed", ...
    'Metrics', struct('Spectra', d.NumSamples, 'Batches', numel(unique(d.Samples.Batch)), ...
        'FingerprintChannels', cal.NumVariables, 'CalibrationSpectra', cal.NumSamples, ...
        'NewBatchSpectra', newBatches.NumSamples, 'NumComponents', numLVs, ...
        'RMSECVByBatch', byBatch.PooledScore, 'RMSECVRandomFolds', shuffled.PooledScore, ...
        'RMSEPNewBatches', rmsepNew));
%%
%[text] ## Recap
%[text] - Spectra from one batch look alike, so cross-validation must hold out whole batches; random folds put near-twins on both sides and report an error that is too good.
%[text] - The preprocessing is refitted inside every training fold, and `ScoreTolerance` picks the smallest model whose RMSECV is within an absolute tolerance of the best.
%[text] - Batches set aside entirely stand in for future batches. Check that a label really names the batch: the sets of this study do not, because two of them hold the same batches.
%[text] - In operation the model gives a predicted trajectory per batch; comparing it with the off-line references shows stretches where the predictions drift away.
%%
%[text] ## Try this
%[text] - Rotate the roles: calibrate on sets 1, 2, 4 and 5 and treat the batches of set 3 as new. Does the RMSEP stay close to the RMSECV with whole batches held out?
%[text] - Leave out one batch at a time with `makeSplits(cal.NumSamples, Method="loo", Groups=cal.Samples.Batch)`. Does the RMSECV change much?
%[text] - Add `Chart="ewma"` to the trajectory plot of one batch, with `ChartReference` set to its first spectra, and see when the chart signals as glucose is consumed.
%[text] - Replace SNV with `patworks.preprocessing.EMSC(Order=2)` in `prepFactory` and compare the RMSECV with whole batches held out.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
