%[text] # Beer preprocessing: what a correction does, and whether it helps prediction
%[text] Preprocessing is chosen to remove variation that has nothing to do with the analyte (light scatter, baseline offsets, noise) while keeping the variation that does. A correction can make spectra look tidy and still remove useful information, so this sheet looks at what SNV does to beer spectra, then lets cross-validation inside the calibration set decide between three recipes, and only then looks at the test set.
%[text] Data: visible/NIR spectra of 60 beers (400–2250 nm, 2 nm steps) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study
%[text] `patworks.datasets.load("beer")` returns all 60 spectra in one `SpectralData`; `role` picks the calibration and test sets. The test beers were chosen as every third sample after sorting by extract, so they span the same range as the calibration set: a fair interpolation test, not a new production campaign.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
groupsummary(d.Samples, "Role")
%%
%[text] ## 2. What do the raw spectra look like?
%[text] Colour encodes extract. Two things stand out. Below 700 nm the spectra differ strongly between beers: that is the colour of the beer, which may or may not track extract. Above about 1330 nm (shaded) water absorbs almost all the light; the absorbance exceeds 2.5 and the signal there is mostly noise. That opaque region is about half of the 926 channels, which matters for any correction that computes statistics over the whole spectrum.
water = [1330 2250];
rawPlot = patworks.plot.spectra(cal, ColorBy="y", Exclude=water, Title="Raw calibration spectra");
%%
%[text] ## 3. What does SNV change?
%[text] Standard normal variate (SNV) centres and scales each spectrum by its own mean and standard deviation. It removes multiplicative scatter (path length, turbidity) without learning anything from other samples, but it also removes any part of the extract signal that acts as an overall scale. Here the mean and SD of every spectrum are dominated by the opaque water region, so look at whether the extract colour ordering survives in the informative region below 1330 nm.
calSNV = patworks.preprocessing.SNV().fitTransform(cal);
snvPlot = patworks.plot.spectra(calSNV, ColorBy="y", Exclude=water, YLabel="SNV intensity", ...
    Title="After SNV");
%%
%[text] ## 4. Which corrections learn from data?
%[text] SNV works on one spectrum at a time. EMSC does not: it fits every spectrum as a polynomial baseline plus a scaled *reference spectrum*, and that reference is the mean of the spectra it was fitted on. Anything that learns from data must be fitted on training samples only and then applied, unchanged, to new samples. Here the reference learned from the calibration set is exactly the calibration mean, and correcting the test spectra reuses it.
[calEMSC, emsc] = patworks.preprocessing.EMSC(Order=2).fitTransform(cal);
testEMSC = emsc.transform(test);
fprintf("Largest difference between the EMSC reference and the calibration mean: %.1e\n", ...
    max(abs(emsc.ReferenceSpectrum - mean(cal.X, 1))));
%%
%[text] ## 5. Let cross-validation choose the recipe
%[text] Three recipes are declared before any result is seen: Savitzky-Golay smoothing (11 points = 20 nm, quadratic) and mean centring, with nothing, SNV or EMSC in front. Each is followed by PLS with 1 to 6 latent variables. The same five seeded folds are used for every recipe, and each fold fits its own EMSC reference, centring and PLS model from its training rows only.
sg = patworks.preprocessing.SavGol(Window=11, PolyOrder=2);
centre = patworks.preprocessing.MeanCenter();
recipes = struct('Name', {"SG + centre", "SNV + SG + centre", "EMSC + SG + centre"}, ...
    'Steps', {{sg, centre}, {patworks.preprocessing.SNV(), sg, centre}, ...
    {patworks.preprocessing.EMSC(Order=2), sg, centre}});
recipeFactory = @(recipe) patworks.Pipeline(recipe.Steps);

splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=7101);
search = patworks.modelSelection.plsPathSearch(recipeFactory, recipes, 1:6, cal.X, cal.Y, ...
    Splits=splits, Aggregation="pooled", ModelOptions=struct('Scale', false), NJobs=1);

results = search.Results;
results.Recipe = [recipes(results.PreprocessingCandidate).Name].';
ranking = renamevars(results(:, ["Recipe", "NumComponents", "SelectionScore"]), ...
    "SelectionScore", "RMSECV");
head(sortrows(ranking, "RMSECV"), 6)
bestRecipe = recipes(search.BestPreprocessingIndex).Name;
%[text] The curve below is for the winning recipe. RMSEC keeps falling with more latent variables because the model fits its own calibration data ever better; RMSECV, from samples the model did not see, is the number to choose by. The minimum RMSECV is still slightly optimistic, because it was itself selected from 18 candidates.
curvePlot = patworks.plot.cvCurve(search, cal);
%%
%[text] ## 6. Test the chosen recipe once
%[text] `search.BestEstimator` is the winning recipe refitted on all 40 calibration beers. The 20 test beers are now predicted for the first time. If this result tempts you to go back and change the recipe, the test set becomes part of the tuning and stops being a test.
model = search.BestEstimator;
testPrediction = predict(model, test);
testRMSE = patworks.metrics.rmse(test.Y, testPrediction);
testPlot = patworks.plot.predicted(model, cal, test);
fprintf("%s with %d LVs: RMSECV %.3f, RMSEP %.3f %% Plato\n", bestRecipe, ...
    search.BestNumComponents, search.BestScore, testRMSE);
%[text] There is no universally best correction. A recipe wins here because it suits these 40 beers and this split; differences of a few hundredths of a % Plato between recipes are within the noise of a 40-sample cross-validation.
learnResult = struct('Name', "beerPreprocessing", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'ComparedRecipes', numel(recipes), 'Folds', numel(splits), ...
        'BestRecipe', bestRecipe, 'BestComponents', search.BestNumComponents, ...
        'RMSECV', search.BestScore, 'TestRMSE', testRMSE), ...
    'Figures', [rawPlot.Figure, snvPlot.Figure, curvePlot.Figure, testPlot.Figure]);
%%
%[text] ## Recap
%[text] - A correction can make spectra look tidy and still remove useful information; SNV, for example, also removes any part of the analyte signal that acts as an overall scale.
%[text] - SNV works on each spectrum alone, whereas EMSC learns a reference spectrum; anything that learns from data is fitted on training samples only and applied unchanged to new samples.
%[text] - Declare the candidate recipes before seeing any result, compare them on the same folds, and choose by RMSECV, never by RMSEC.
%[text] - There is no universally best correction, and the test set is predicted once: changing the recipe after seeing the test result makes the test set part of the tuning.
%%
%[text] ## Try this
%[text] - Restrict the data to the informative region with `cal.window(400, 1328)` and rerun sections 3 and 5. Does SNV look different, and does the ranking change?
%[text] - Add a fourth recipe with `patworks.preprocessing.WhittakerFilter(Lambda=1e3)` instead of Savitzky-Golay. Declare it before you look at the new ranking.
%[text] - Which physical property of a beer could SNV remove along with the scatter, and how would you find out?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
