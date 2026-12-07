%[text] # Beer interval selection: which spectral region predicts extract?
%[text] Interval PLS (iPLS) splits the spectrum into contiguous windows, builds a PLS model on each, and keeps the window that cross-validates best. A narrow region can give a simpler, more robust calibration than the full spectrum. But choosing the region is model selection, just like choosing the number of latent variables, so its cross-validated error is optimistic. This sheet runs the search, then estimates the error of the *whole procedure* with nested cross-validation, and only then predicts the test set.
%[text] Data: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, the paper that introduced iPLS, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
%%
%[text] ## 2. Where does the extract signal live?
%[text] The correlation between absorbance and extract at every wavelength is a first, univariate look. Above about 1330 nm (shaded) water absorbs almost all the light and the signal is mostly noise. The strongest correlation sits on the shoulder of the water band just below that. PLS combines many channels, so the best interval need not be the one with the strongest single correlation.
corrPlot = patworks.plot.correlation(cal, Exclude=[1330 2250]);
%%
%[text] ## 3. Declare the search, then run it
%[text] Eight contiguous windows of 116 channels (about 230 nm; the last is slightly shorter), each with 1 to 5 latent variables, are declared before any result is seen. Mean centring is the only preprocessing; it is learned inside every training fold before the window is cut. The search is written as a function of the training data and folds, so the same procedure can be repeated later inside outer folds (its fourth input is the context that `nestedValidate` passes in; this search does not need it).
windowWidth = ceil(cal.NumVariables / 8);
searchIntervals = @(X, y, splits, ~) patworks.modelSelection.intervalPLSSearch(X, y, ...
    Width=windowWidth, Components=1:5, Splits=splits, ...
    PreprocessingFactory=@(~) patworks.preprocessing.MeanCenter(), ...
    ModelOptions=struct('Scale', false), NJobs=1, ErrorAction="error");

folds = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=3, Seed=7210);
search = searchIntervals(cal.X, cal.Y, folds, []);
%[text] The table is the classic iPLS summary: the best cross-validated error of each window over 1 to 5 LVs. Neighbouring windows with similar errors mean the choice between them is not sharp.
table((1:numel(search.Intervals)).', ...
    cellfun(@(k) cal.Axis(k(1)), search.Intervals), cellfun(@(k) cal.Axis(k(end)), search.Intervals), ...
    groupsummary(search.Results.SelectionScore, search.Results.PreprocessingCandidate, "min"), ...
    'VariableNames', ["Interval", "From_nm", "To_nm", "BestRMSECV"])
regionPlot = patworks.plot.regions(search, cal);
%%
%[text] ## 4. How good is the procedure, not just the winner?
%[text] The winning window's RMSECV is the minimum of 40 cross-validated errors (8 windows × 5 LVs), so it is biased low. Nested cross-validation repeats the *entire* search (window and number of LVs, with fresh inner folds) on the training part of each outer fold and predicts the outer validation beers, which took no part in any choice. Outer folds may pick different windows; that variation is information about how firm the choice is, not a reason to prefer the fold with the best error.
outer = patworks.modelSelection.nestedValidate(searchIntervals, cal.X, cal.Y, Splits=folds, ...
    NumInnerFolds=3, Seed=7211, NJobs=1);
chosen = @(field) reshape(cellfun(@(s) s.(field), outer.Searches), [], 1);
table((1:numel(folds)).', chosen("BestIntervalIndex"), chosen("BestNumComponents"), outer.FoldScores(:), ...
    'VariableNames', ["OuterFold", "Interval", "LVs", "RMSE"])
%%
%[text] ## 5. Predict the test set once
%[text] `search.BestEstimator` is the winning window and LV count refitted on all 40 calibration beers; it keeps the learned centring and the selected channels. The 20 test beers are scored only now.
model = search.BestEstimator;
testPrediction = predict(model, test);
selectionRMSE = search.BestScore;
outerRMSE = outer.PooledScore;
holdoutRMSE = patworks.metrics.rmse(test.Y, testPrediction);
table(["Selection (minimum RMSECV)"; "Nested CV (whole procedure)"; "Test set"], ...
    [selectionRMSE; outerRMSE; holdoutRMSE], 'VariableNames', ["Estimate", "RMSE_Plato"])
testPlot = patworks.plot.predicted(model, cal, test);
%[text] The three numbers answer different questions with different amounts of data (26–27 or 40 training beers, 13–14 or 20 validation beers), so do not expect them to agree closely. None of them is a guarantee for future batches, brewing years or instruments.
learnResult = struct('Name', "beerIntervalSelection", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'Intervals', numel(search.Intervals), ...
        'Components', search.BestNumComponents, 'SelectedInterval', search.BestIntervalIndex, ...
        'SelectedVariables', numel(search.SelectedIndices), 'SelectionRMSE', selectionRMSE, ...
        'OuterRMSE', outerRMSE, 'HoldoutRMSE', holdoutRMSE), ...
    'Figures', [corrPlot.Figure, regionPlot.Figure, testPlot.Figure]);
%%
%[text] ## Recap
%[text] - Choosing a spectral interval is model selection, like choosing the number of latent variables, so the winning window's cross-validated error is biased low.
%[text] - Nested cross-validation repeats the whole search (window and number of latent variables, with fresh inner folds) inside each outer fold and estimates the error of the procedure, not of the winner.
%[text] - Outer folds may choose different windows; that variation shows how firm the choice is and is not a reason to prefer the fold with the best error.
%[text] - PLS combines many channels, so the best interval need not contain the strongest single-wavelength correlation.
%%
%[text] ## Try this
%[text] - Halve the window width. Does the selection RMSECV improve, and does the nested estimate follow it? What does a larger candidate grid do to the gap between the two?
%[text] - Exclude the opaque region with `ExcludedFeatures=find(cal.Axis >= 1330)` in `searchIntervals` and repeat sections 3 and 4.
%[text] - Try `patworks.modelSelection.multiIntervalPLSSearch` with `Strategy="forward"` to combine windows. Wrap it in `nestedValidate` before comparing it with single-window iPLS.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
