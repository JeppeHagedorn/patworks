%[text] # Beer selection stability: would a different set of beers pick the same region?
%[text] Interval selection returns one window, and it is tempting to read that window as "where extract is measured". But neighbouring channels are strongly correlated, so several windows can predict almost equally well, and which one wins can depend on which beers happen to be in the calibration set. This sheet reruns the complete interval search on subsamples of the calibration beers and counts how often each window is chosen.
%[text] Data: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
%%
%[text] ## 2. Declare the selection procedure
%[text] The procedure is the one from the `beerIntervalSelection` sheet: eight windows of 116 channels, 1 to 5 latent variables, mean centring learned inside each training fold, three cross-validation folds. Written as a function of the training data, it can be rerun unchanged on any subsample; each run draws its own folds from the seed that `selectionStability` passes in `context`.
windowWidth = ceil(cal.NumVariables / 8);
searchIntervals = @(X, y, splits) patworks.modelSelection.intervalPLSSearch(X, y, ...
    Width=windowWidth, Components=1:5, Splits=splits, ...
    PreprocessingFactory=@(~) patworks.preprocessing.MeanCenter(), ...
    ModelOptions=struct('Scale', false), NJobs=1, ErrorAction="error");
selectOnSubsample = @(X, y, context) searchIntervals(X, y, ...
    patworks.modelSelection.makeSplits(size(X, 1), NumFolds=3, Seed=context.Seed));
%%
%[text] ## 3. Rerun the whole search on subsamples
%[text] Six seeded subsamples, each of 30 of the 40 calibration beers drawn without replacement. Every subsample gets the complete search: new folds, new centring, new choice of window and LVs. The test beers take no part. Six draws are deliberately few so the sheet runs quickly; frequencies come in steps of 1/6 and are a rough description, not a precise estimate.
stability = patworks.modelSelection.selectionStability(selectOnSubsample, cal.X, cal.Y, ...
    NumResamples=6, SampleFraction=0.75, Seed=7220, NJobs=1);
starts = 1:windowWidth:cal.NumVariables;
table((1:numel(starts)).', cal.Axis(starts).', round(stability.SelectionFrequency(starts) * 6).', ...
    'VariableNames', ["Interval", "From_nm", "TimesChosen"])
fprintf("Mean pairwise Jaccard agreement of the selected channels: %.2f\n", ...
    stability.MeanPairwiseJaccard);
%[text] Jaccard agreement is the overlap of two selections divided by their union. Because the windows do not overlap, two subsamples score 1 when they pick the same window and 0 otherwise, even when the two windows carry the same chemistry: Jaccard measures agreement of the selection, not of the predictive information.
frequency = patworks.SpectralData(stability.SelectionFrequency, Axis=cal.Axis, ...
    AxisName=cal.AxisName, AxisUnits=cal.AxisUnits);
frequencyPlot = patworks.plot.spectra(frequency, YLabel="Selection frequency", ...
    Title="How often each wavelength was selected", Subtitle="6 subsamples of 30 calibration beers");
%[text] Every channel of a window gets the same frequency, because the unit of selection is the whole window. A high frequency is therefore not evidence that each wavelength in it matters, and the curve is not a significance test.
%%
%[text] ## 4. Fit the selection on all calibration beers
%[text] The stability study describes the procedure; it does not change it. The model to use is the same search run once on all 40 beers. Compare its window with the frequencies above: a window chosen by most subsamples is a firmer choice than one chosen by only a few.
folds = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=3, Seed=7221);
search = searchIntervals(cal.X, cal.Y, folds);
regionPlot = patworks.plot.regions(search, cal);
%%
%[text] ## 5. Predict the test set
%[text] Stability and accuracy are separate questions. A stable selection can predict poorly, and an unstable one can predict well when the competing windows are interchangeable. The test beers answer the accuracy question, once.
model = search.BestEstimator;
testPrediction = predict(model, test);
holdoutRMSE = patworks.metrics.rmse(test.Y, testPrediction);
testPlot = patworks.plot.predicted(model, cal, test);

learnResult = struct('Name', "beerSelectionStability", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'Resamples', 6, ...
        'SuccessfulResamples', stability.SuccessfulResamples, ...
        'SubsampleRows', numel(stability.TrainIndices{1}), ...
        'MeanPairwiseJaccard', stability.MeanPairwiseJaccard, ...
        'SelectedInterval', search.BestIntervalIndex, ...
        'SelectedVariables', numel(search.SelectedIndices), 'HoldoutRMSE', holdoutRMSE), ...
    'Figures', [frequencyPlot.Figure, regionPlot.Figure, testPlot.Figure]);
%%
%[text] ## Recap
%[text] - Neighbouring channels are strongly correlated, so several windows can predict almost equally well, and which one wins can depend on which samples are in the calibration set.
%[text] - `selectionStability` reruns the complete search (folds, centring, window and number of latent variables) on subsamples; the selection frequencies describe the procedure and are not a significance test.
%[text] - Jaccard agreement measures the overlap of the selections, not of their predictive information: two different windows that carry the same chemistry score 0.
%[text] - Stability and accuracy are separate questions; the stability study does not change the model, which is the same search run once on all calibration samples and tested once.
%%
%[text] ## Try this
%[text] - Increase to 30 subsamples and repeat with another `Seed`. Which frequencies change by more than 1/6?
%[text] - Use overlapping windows (`Step=windowWidth/2` in `searchIntervals`). Why can the Jaccard agreement rise even when the predictive information has barely changed?
%[text] - If you were to build a model from the windows chosen in at least 80 % of subsamples, that rule would itself be a selection procedure. Where would it have to run to be validated honestly?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
