%[text] # Beer PLS calibration: choosing the number of latent variables
%[text] A PLS model with too few latent variables (LVs) misses part of the chemistry; with too many it starts fitting noise in the 40 calibration spectra and predicts new beers worse. This sheet fixes the preprocessing in advance, lets cross-validation inside the calibration set choose the number of LVs, and compares three errors that are easy to confuse: the calibration fit (RMSEC), the cross-validated error (RMSECV) and the test error (RMSEP).
%[text] Data: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study
%[text] The 20 test beers were picked as every third sample after sorting by extract, so they cover the calibration range. They are set aside until the model is final.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
fprintf("Extract in the calibration set: %.2f to %.2f %% Plato\n", min(cal.Y), max(cal.Y));
%%
%[text] ## 2. Fix the recipe and the folds before fitting anything
%[text] The recipe is Savitzky-Golay smoothing (11 points, quadratic) followed by mean centring, then PLS without autoscaling (`Scale=false`: autoscaling would give the noisy, nearly opaque channels above 1330 nm the same weight as the informative ones). The recipe is passed as a *factory*, a function that builds a fresh, unfitted pipeline, so every fold learns its own centring from its own training rows.
%[text] Five folds, seeded so the sheet is reproducible: each beer is left out exactly once, and the plot shows which beers train and which validate in every fold.
recipe = @(~) patworks.Pipeline({patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
    patworks.preprocessing.MeanCenter()});
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=7201);
splitPlot = patworks.plot.splits(splits, cal);
%%
%[text] ## 3. How many latent variables?
%[text] `plsPathSearch` fits the recipe once per fold and the largest PLS model once; the smaller models are nested in it, so 1 to 6 LVs cost one fit each per fold. RMSECV pools the out-of-fold residuals of all 40 beers.
%[text] Read the curve from the left: RMSEC always falls as LVs are added, RMSECV falls while the new LV carries real extract information and flattens or rises once it fits noise. The minimum is marked. It is slightly optimistic as an estimate of future error, because it was picked as the best of six.
search = patworks.modelSelection.plsPathSearch(recipe, struct('Name', "SG + centre"), 1:6, ...
    cal.X, cal.Y, Splits=splits, Aggregation="pooled", ModelOptions=struct('Scale', false), NJobs=1);
curvePlot = patworks.plot.cvCurve(search, cal);
model = search.BestEstimator;
oofPrediction = search.BestCV.OutOfFoldPredictions;
%%
%[text] ## 4. Three errors, three questions
%[text] - **RMSEC** (model refitted on all 40, predicting the same 40): how well the model describes its own data. Always optimistic.
%[text] - **RMSECV** (each beer predicted by the model of the fold that left it out): the honest estimate *during* development.
%[text] - **RMSEP** (the final model on the 20 untouched test beers): the estimate of future performance, used once.
testPrediction = predict(model, test);
rmsec = patworks.metrics.rmse(cal.Y, predict(model, cal));
rmsecv = patworks.metrics.rmse(cal.Y, oofPrediction);
rmsep = patworks.metrics.rmse(test.Y, testPrediction);
table(["RMSEC"; "RMSECV"; "RMSEP"], [rmsec; rmsecv; rmsep], ...
    'VariableNames', ["Error", "Percent_Plato"])
testPlot = patworks.plot.predicted(model, cal, test);
%[text] In the plot, look for a slope near 1 and a bias near 0 in the test card, and for test beers that sit away from the 1:1 line. A high R² can coexist with an error too large for the intended use; decide the acceptable error from the application, not from this plot.
%%
%[text] ## 5. What does the model use?
%[text] The regression vector applies to the *preprocessed* spectra (smoothed and centred). Large coefficients in the opaque region above 1330 nm would be a warning sign: the model would be leaning on noise. Look for structure where the spectra carry information, in particular on the shoulder of the water band near 1320 nm, where extract correlates most strongly with absorbance.
coefPlot = patworks.plot.coefficients(model, cal, Exclude=[1330 2250]);

learnResult = struct('Name', "beerPLSCalibration", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'Folds', numel(splits), ...
        'SelectedComponents', search.BestNumComponents, 'RMSEC', rmsec, ...
        'RMSECV', rmsecv, 'TestRMSE', rmsep, 'TestBias', mean(testPrediction - test.Y), ...
        'TestR2', patworks.metrics.r2(test.Y, testPrediction)), ...
    'Figures', [splitPlot.Figure, curvePlot.Figure, testPlot.Figure, coefPlot.Figure]);
%%
%[text] ## Recap
%[text] - RMSEC always falls as latent variables are added; RMSECV falls while a new latent variable carries real information and flattens or rises once it fits noise.
%[text] - RMSEC describes the model's own data, RMSECV is the honest estimate during development, and RMSEP on untouched test samples is used once, for the final model.
%[text] - Passing the preprocessing as a factory gives every fold a fresh, unfitted pipeline, so each fold learns its own centring from its own training rows.
%[text] - The minimum RMSECV is slightly optimistic because it is the best of several candidates, and a high R² can coexist with an error too large for the intended use.
%%
%[text] ## Try this
%[text] - Rerun the search with `ScoreTolerance=0.05`, which picks the smallest model whose RMSECV is within 0.05 (in the response units) of the best. How many LVs does it choose, and what does that cost in RMSECV?
%[text] - Change the seed of `makeSplits` to 7202 and 7203. Does the chosen number of LVs stay the same? What does that tell you about the precision of RMSECV with 40 samples?
%[text] - Wrap the whole search in `patworks.modelSelection.nestedValidate` to estimate the error of the *procedure* "choose LVs by CV, then fit", and compare it with the minimum RMSECV.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
