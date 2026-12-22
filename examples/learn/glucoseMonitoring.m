%[text] # Glucose: from calibration runs to monitoring new bioreactor runs
%[text] An in-line spectroscopic glucose model is calibrated on some fermentation runs and then used to follow new ones. This sheet walks that path with the bundled glucose study: 786 spectra (357–3085 cm⁻¹) in five batches, which this sheet calls runs, each spectrum with an off-line glucose reference. Three runs calibrate the model; the other two play the role of new runs.
%[text] The central lesson is about validation. Spectra from one run share the broth and the optics and look alike, so cross-validation must hold out whole runs. Holding out random spectra instead lets near-twins from the same run sit on both sides of a fold, and the error estimate becomes too good to be true. (Data contributed by the PATworks author; also distributed with OneButtonChemometrics.)
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the runs
%[text] `patworks.datasets.load("glucose")` returns all spectra in one `SpectralData` with a `Batch` column naming the run. Each `SampleID` is a code and a time stamp, about one spectrum per day; a run holds several codes, one after the other.
%[text] **Runs 1 and 2 are not independent.** All 22 codes of run 1 also occur in run 2, and 24 spectra are stored in both. Leaving out run 1 or run 2 therefore still tests on material the model has seen, and the leave-one-run-out error below is too low. Runs 4 and 5 share nothing with runs 1–3, so the final test is sound. The data guide (`docs/DATA.md`) shows a strict split.
d = patworks.datasets.load("glucose");
d
runs = groupsummary(table(d.Samples.Batch, d.Y(:, 1), 'VariableNames', ["Batch", "Glucose"]), ...
    "Batch", ["min", "max"], "Glucose")
%%
%[text] ## 2. What do the spectra look like?
%[text] Colour encodes the reference glucose. Large differences in overall intensity between spectra come from the optics and the broth, not from glucose. We keep the fingerprint region, 400–1800 cm⁻¹, where the glucose bands are; this is a fixed choice of columns, not something learned from the data.
patworks.plot.spectra(d, ColorBy=d.ResponseNames(1), Title="All glucose spectra");
fingerprint = d.window(400, 1800);
%%
%[text] ## 3. Calibration runs and new runs
%[text] Runs 1–3 calibrate the model. Runs 4 and 5 are set aside entirely: they stand in for future production runs and are used only in sections 6 and 7.
cal = fingerprint.where("Batch", [1 2 3]);
newRuns = fingerprint.where("Batch", [4 5]);
fprintf("Calibration: %d spectra from runs 1-3; new runs: %d spectra from runs 4-5\n", ...
    cal.NumSamples, newRuns.NumSamples);
%%
%[text] ## 4. Cross-validation that respects the runs
%[text] Leave-one-run-out gives three folds, each holding out one complete run. The grid shows it: every column is a spectrum, grouped by run, and each fold (row) tests one run (orange) on a model trained on the other two (blue).
runSplits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="loo", Groups=cal.Samples.Batch);
patworks.plot.splits(runSplits, cal, GroupBy="Batch", Title="Leave one run out");
%[text] Compare a random three-fold split of the same spectra: every run now appears in training and test of every fold.
randomSplits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="kfold", NumFolds=3, Seed=7);
patworks.plot.splits(randomSplits, cal, GroupBy="Batch", Title="Random folds mix the runs");
%%
%[text] ## 5. Preprocessing and the number of latent variables
%[text] A first-derivative Savitzky-Golay filter removes the sloping baseline, SNV removes the intensity differences, and mean centring prepares for PLS. All three are refitted inside every training fold. The leave-one-run-out error is computed for 1 to 12 LVs, and `ScoreTolerance=0.05` takes the smallest model whose RMSECV is within 0.05 g/L of the best (an absolute tolerance in the error's units).
prepFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
search = patworks.modelSelection.plsPathSearch(prepFactory, struct('Name', "SG15 d1 + SNV + MC"), ...
    1:12, cal.X, cal.Y, Splits=runSplits, Aggregation="pooled", ScoreTolerance=0.05, ...
    ModelOptions=struct('Scale', false));
numLVs = search.BestNumComponents;
patworks.plot.cvCurve(search, cal);

prep = prepFactory([]);
template = patworks.Pipeline([prep.Steps, {patworks.regression.PLS(NumComponents=numLVs, Scale=false)}]);
model = fit(template, cal);
patworks.plot.preprocessing(model, cal, Steps=2, ColorBy=cal.ResponseNames(1));
%[text] How much does the choice of folds matter? The same pipeline, cross-validated with random folds, typically reports a smaller error, because each held-out spectrum has close neighbours from its own run in the training set. The run-wise number asks the right question. Here it is still optimistic, because runs 1 and 2 overlap, so the two numbers may lie close together.
byRun = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=runSplits, ...
    Scoring="rmse", Aggregation="pooled");
shuffled = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=randomSplits, ...
    Scoring="rmse", Aggregation="pooled");
table(["Leave one run out"; "Random 3-fold"], [byRun.PooledScore; shuffled.PooledScore], ...
    'VariableNames', ["Folds", "RMSECV"])
%%
%[text] ## 6. How well does it predict the new runs?
%[text] The model fitted on runs 1–3 predicts runs 4 and 5 without any refitting. Compare the RMSEP of the new runs with the leave-one-run-out RMSECV: an RMSEP above it is what one expects, given the overlap of runs 1 and 2. The residual plot asks whether errors grow with concentration or differ between runs.
patworks.plot.predicted(model, cal, newRuns, Names=["Runs 1-3 (calibration)", "Runs 4-5 (new)"]);
patworks.plot.residuals(model, newRuns, Versus="reference", ColorBy="Batch", Limits=true);

newRunIDs = [4; 5];
rmsep = zeros(2, 1);
for k = 1:2
    oneRun = newRuns.where("Batch", newRunIDs(k));
    rmsep(k) = patworks.metrics.rmse(oneRun.Y, predict(model, oneRun));
end
table(newRunIDs, rmsep, 'VariableNames', ["Run", "RMSEP"])
%%
%[text] ## 7. Follow the new runs over time
%[text] In operation the model produces a glucose trajectory per run; the hollow markers are the reference values. The x-axis is the row order (run 4 first, then run 5). A run holds several sample codes one after the other, so the concentration jumps where the next code starts. Look for a trajectory that tracks the references, and for stretches where it drifts away from them.
patworks.plot.trajectory(model, newRuns, GroupBy="Batch");

learnResult = struct('Name', "glucoseMonitoring", 'Status', "passed", ...
    'Metrics', struct('Spectra', d.NumSamples, 'Runs', numel(unique(d.Samples.Batch)), ...
        'FingerprintChannels', cal.NumVariables, 'CalibrationSpectra', cal.NumSamples, ...
        'NewRunSpectra', newRuns.NumSamples, 'NumComponents', numLVs, ...
        'RMSECVByRun', byRun.PooledScore, 'RMSECVRandomFolds', shuffled.PooledScore, ...
        'RMSEPNewRuns', patworks.metrics.rmse(newRuns.Y, predict(model, newRuns))));
%%
%[text] ## Recap
%[text] - Spectra from one run look alike, so cross-validation must hold out whole runs; random folds put near-twins on both sides and report an error that is too good.
%[text] - The preprocessing is refitted inside every training fold, and `ScoreTolerance` picks the smallest model whose RMSECV is within an absolute tolerance of the best.
%[text] - Runs set aside entirely stand in for future runs. Check that a run label really separates the material: runs 1 and 2 share spectra here, so the run-wise RMSECV is too low.
%[text] - In operation the model gives a predicted trajectory per run; comparing it with the off-line references shows stretches where the predictions drift away.
%%
%[text] ## Try this
%[text] - Rotate the roles: calibrate on runs 2–5 and treat run 1 as the new run. Does the RMSEP stay close to the run-wise RMSECV?
%[text] - Add `Chart="ewma"` to the trajectory plot with `ChartReference` set to the first spectra of a run, and see when the chart signals as glucose is consumed.
%[text] - Replace SNV with `patworks.preprocessing.EMSC(Order=2)` in `prepFactory` and compare the run-wise RMSECV.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
