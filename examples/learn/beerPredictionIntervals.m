%[text] # Beer: honest prediction intervals with split conformal calibration
%[text] A point prediction of original extract is only half an answer; a brewer also wants to know how far off it can be. Split conformal prediction turns any fitted model into one with prediction intervals, and the recipe is short: fit the model on one set of samples, measure its absolute errors on a second, separate set, and use a high quantile of those errors as the interval half-width.
%[text] The whole method rests on keeping three roles apart: *proper training* rows fit preprocessing, choose the number of latent variables and fit PLS; *calibration* rows only score the fitted model; *test* rows only check the result. Data: 40 calibration and 20 test beers, Vis-NIR spectra 400–2250 nm (Nørgaard et al., Appl. Spectrosc. 2000; credited to Lars Nørgaard and coauthors).
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the beers
%[text] `patworks.datasets.load("beer")` returns one `SpectralData` with the supplied 40/20 split in its `Role` column. The test beers stay untouched until section 5.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
d
%%
%[text] ## 2. Split the forty beers into proper training and calibration
%[text] Thirty beers will build the model and ten will calibrate the intervals. The split is made first, before any modelling choice, so the ten calibration responses cannot influence the model they later judge.
holdout = patworks.modelSelection.makeSplits(cal.NumSamples, Method="holdout", ...
    TestFraction=0.25, Seed=7501);
proper = cal.rows(holdout.TrainIndices);
calib = cal.rows(holdout.TestIndices);
fprintf("Proper training: %d beers; interval calibration: %d; test: %d\n", ...
    proper.NumSamples, calib.NumSamples, test.NumSamples);
%%
%[text] ## 3. How many latent variables? Ask the proper-training beers only
%[text] A Savitzky-Golay smoother and mean centring feed PLS with 1 to 4 LVs, compared in three folds of the 30 proper-training beers. Choosing the LVs on all 40 beers would let the calibration beers leak into the model.
prepFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11, PolyOrder=2), patworks.preprocessing.MeanCenter()});
properSplits = patworks.modelSelection.makeSplits(proper.NumSamples, NumFolds=3, Seed=7502);
search = patworks.modelSelection.plsPathSearch(prepFactory, struct('Name', "SG11 + MC"), 1:4, ...
    proper.X, proper.Y, Splits=properSplits, ModelOptions=struct('Scale', false), NJobs=1);
patworks.plot.cvCurve(search, proper);
%%
%[text] ## 4. Fit on proper training, calibrate on the other ten
%[text] `SplitConformalRegressor` takes an *unfitted* pipeline. `fitCalibration` fits it on the proper-training beers and stores the sorted absolute errors of the ten calibration beers. The model is never refitted on all 40 beers afterwards: the stored errors describe this exact model, and a refit would make them describe a different one.
template = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11, PolyOrder=2), patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=search.BestNumComponents, Scale=false)});
conformal = patworks.regression.SplitConformalRegressor(template, Coverage=0.90, Seed=7503);
conformal = conformal.fitCalibration(proper.X, proper.Y, calib.X, calib.Y);
model = conformal.FittedEstimator;
calibScores = conformal.CalibrationScores
%[text] For $m$ calibration errors and coverage $1-\\alpha$, the half-width is the error of rank $\\lceil (m+1)(1-\\alpha) \\rceil$. With $m = 10$ and 90 % that is rank 10: the largest calibration error.
%%
%[text] ## 5. Apply the intervals to the test beers
%[text] Every test beer gets the same half-width around its prediction. Read the plot as: each bar is one beer's 90 % interval, square markers are beers whose reference value falls outside. With 20 test beers, the observed coverage moves in steps of 5 %, so expect it to scatter around the nominal 90 % rather than hit it.
[low, high, prediction, rankInfo] = conformal.predictInterval(test.X);
fprintf("90 %% intervals: rank %d of %d, half-width %.2f %s\n", rankInfo.QuantileRank, ...
    rankInfo.CalibrationCount, rankInfo.Quantiles, test.ResponseUnits(1));
patworks.plot.intervals(conformal, test);
%[text] Ask for 95 % and the required rank is $\\lceil 11 \\cdot 0.95 \\rceil = 11$, more errors than ten beers can supply. The method then honestly returns unbounded intervals rather than pretending.
[~, ~, ~, rankInfo95] = conformal.predictInterval(test.X, Coverage=0.95);
fprintf("95 %%: rank %d of %d, unbounded: %d\n", rankInfo95.QuantileRank, rankInfo95.CalibrationCount, rankInfo95.Unbounded);
%%
%[text] ## 6. What the guarantee does and does not cover
%[text] Split conformal intervals cover a *new* sample with at least the nominal probability on average, provided calibration and future samples are exchangeable (drawn the same way from the same population). The supplied beer test set was picked systematically from extract-sorted data, so here the coverage is an illustration, not a proof. The intervals are also marginal: one width for every beer, not a statement about a particular spectrum. Section 4 of `beerBootstrapUncertainty` builds intervals that adapt to each sample while using all 40 beers.
testRMSE = patworks.metrics.rmse(test.Y, prediction);
coverage = mean(test.Y >= low & test.Y <= high);
fprintf("Test RMSEP %.2f %s; observed coverage %.0f %% (nominal 90 %%)\n", ...
    testRMSE, test.ResponseUnits(1), 100 * coverage);

learnResult = struct('Name', "beerPredictionIntervals", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'ProperTrainingRows', proper.NumSamples, 'IntervalCalibrationRows', calib.NumSamples, ...
        'SelectedComponents', search.BestNumComponents, 'NominalCoverage', 0.90, ...
        'QuantileRank', rankInfo.QuantileRank, 'HalfWidth', rankInfo.Quantiles, ...
        'ObservedTestCoverage', coverage, 'TestRMSE', testRMSE, ...
        'ExchangeabilityEstablished', false));
%%
%[text] ## Recap
%[text] - Split conformal prediction keeps three roles apart: proper-training rows build the model, including the number of latent variables, calibration rows only score it, and test rows only check the result.
%[text] - The interval half-width is a high-ranked calibration error; when there are too few calibration errors for the requested coverage, the method returns unbounded intervals instead of pretending.
%[text] - The model is not refitted on all samples afterwards, because the stored calibration errors describe that exact fitted model.
%[text] - The coverage guarantee holds on average over new samples, with one width for every sample, and only if calibration and future samples are exchangeable.
%%
%[text] ## Try this
%[text] - Change `Seed=7501` in section 2 to two or three other values, decided in advance, and compare the half-widths. Ten calibration errors give a coarse quantile; never pick the split with the nicest test coverage.
%[text] - Set `TestFraction=0.5`: twenty calibration beers make 95 % intervals finite, at the price of a model fitted on fewer beers.
%[text] - When replicate scans belong to one physical sample, pass `CalibrationGroups` to `fitCalibration` so each sample contributes one error, not several near-identical ones.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
