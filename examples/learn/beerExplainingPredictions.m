%[text] # Beer: do Shapley values, ALE, VIP and the regression vector tell the same story?
%[text] "Which wavelengths does the calibration use?" has at least four common answers. The regression vector and VIP are read from inside the PLS model. Shapley values and accumulated local effects (ALE) treat the model as a black box: they change parts of the input spectra and watch the prediction move. This sheet asks all four the same question about one beer extract calibration, ranks 20 spectral windows by each, and explains where and why the rankings disagree.
%[text] Data: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. One fixed calibration to explain
%[text] Every explanation below describes a *fitted* model, not the chemistry and not the procedure that built it. The model is fitted once: PLS with four latent variables on the raw calibration spectra, centred but not autoscaled (`Scale=false`, so the nearly opaque channels above 1330 nm keep their small weight). Four LVs is a fixed choice that keeps the sheet about explanation; `beerPLSCalibration` shows how to choose it by cross-validation.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
model = fit(patworks.regression.PLS(NumComponents=4, Scale=false), cal);
rmsep = patworks.metrics.rmse(test.Y, predict(model, test));
fprintf("RMSEP on the 20 test beers: %.3f %% Plato\n", rmsep);
%%
%[text] ## 2. The model's own view: regression vector and VIP
%[text] The regression vector $b$ gives the change in predicted extract per unit of absorbance at one wavelength *with every other wavelength held fixed*, which never happens in a spectrum. Neighbouring channels are almost perfectly correlated, so PLS spreads weight across them and often lets coefficients alternate in sign; a single large coefficient is not a single important wavelength.
coefPlot = patworks.plot.coefficients(model, cal, Exclude=[1330 2250]);
b = coefPlot.Data.Coefficient;
%[text] VIP summarises how strongly each channel loads on the latent variables, weighted by how much response variance each LV explains. It is always positive (it has no direction) and its squares average exactly 1 over all channels, hence the dashed threshold at 1. Look for regions where both plots agree and for regions with large VIP but a coefficient that flips sign within a few channels.
vipPlot = patworks.plot.importance(model, cal, Exclude=[1330 2250]);
vip = vipPlot.Data.Value;
%%
%[text] ## 3. Shapley values for 20 spectral windows
%[text] A Shapley value shares one prediction among the inputs: base value + sum of the values = prediction, exactly. Single channels are meaningless inputs for spectra, so the 926 channels are cut into 20 contiguous windows of about 92 nm. The groups must cover every channel once.
numWindows = 20;
edges = round(linspace(0, cal.NumVariables, numWindows + 1));
windows = cell(1, numWindows);
names = strings(numWindows, 1);
for k = 1:numWindows
    windows{k} = edges(k) + 1:edges(k + 1);
    names(k) = sprintf("%.0f-%.0f nm", cal.Axis(windows{k}(1)), cal.Axis(windows{k}(end)));
end
%[text] `permutationShapley` is *interventional*: to switch a window off it replaces it with the same window from the background beers (here the 40 calibration beers), keeping the rest of the query spectrum. The base value is then the mean prediction over the background, which for a PLS model is the mean calibration extract. The 20 test beers are explained.
shap = patworks.explain.permutationShapley(model, test.X, cal.X, VariableGroups=windows, ...
    VariableGroupNames=names, NumPermutations=8, Seed=11);
shapPlot = patworks.plot.shapley(shap, test);
%[text] For a linear model the Shapley value has a closed form: window $g$ of beer $i$ gets $\\sum_{j \\in g} b_j (x_{ij} - \\bar{x}_j)$, the coefficients times the beer's deviation from the background mean. Every permutation order gives the same answer, so 8 permutations are as exact as 500. The check below confirms it to rounding error.
deviation = test.X - mean(cal.X, 1);
closedForm = zeros(test.NumSamples, numWindows);
for k = 1:numWindows
    closedForm(:, k) = deviation(:, windows{k}) * b(windows{k});
end
fprintf("Largest difference from b·(x − mean): %.1e %% Plato\n", max(abs(shap.Values - closedForm), [], 'all'));
%[text] This is the key to reading the summary plot: a window gets a large mean |Shapley value| where a sizeable coefficient meets channels that *vary from beer to beer*. Colour in the visible region and baseline or scatter offsets vary a lot between beers, so they can earn large Shapley values with modest coefficients.
%%
%[text] ## 4. One beer, accounted for
%[text] The single-sample view is the one to show a colleague who asks "why did this beer read high?". Bars above zero pushed this beer's prediction above the base value, bars below pulled it down. The beer shown is the test beer whose prediction lies furthest from the base value. Check the card: base + sum = prediction.
[~, row] = max(abs(shap.Prediction - shap.BaseValue));
beerPlot = patworks.plot.shapley(shap, test, View="sample", Sample=test.SampleID(row));
fprintf("Beer %s: base %.2f + sum %.2f = %.2f %% Plato (reference %.2f)\n", string(test.SampleID(row)), ...
    shap.BaseValue, sum(shap.Values(row, :)), shap.Prediction(row), test.Y(row));
%%
%[text] ## 5. Accumulated local effects of one channel
%[text] ALE asks how the prediction changes when one channel moves *locally* within the range the data cover, averaging over the beers in each bin; partial dependence (PDP) sets the channel to each grid value for every beer. Both are drawn for the centre channel of the window with the largest mean |Shapley value|, with the calibration values as a rug.
[~, top] = max(shapPlot.Data.Value);
members = windows{top};
centre = members(round(numel(members) / 2));
ale = patworks.explain.accumulatedLocalEffects(model, cal.X, Feature=centre, NumBins=8);
pdp = patworks.explain.partialDependence(model, cal.X, Feature=centre, NumGridPoints=10);
effectPlot = patworks.plot.effects({pdp, ale}, cal);
fprintf("Most important window %s; ALE slope %.3g vs coefficient %.3g %% Plato per absorbance unit\n", ...
    names(top), mean(ale.LocalDifferences ./ diff(ale.Edges), 'omitnan'), b(centre));
%[text] For a linear model both curves are straight lines with the same slope $b_j$ (the printed ALE slope equals the coefficient): the plot adds nothing the coefficient did not already say, except the scale of the data range. Its small total range is the collinearity lesson again: one channel out of about 46 in a window carries only a sliver of the band's effect, and moving it alone creates spectra that no beer would ever produce. For a nonlinear model (an SVM or a network) the curves would bend, and PDP and ALE would differ where channels are correlated; ALE is the safer of the two because it never leaves the data.
%%
%[text] ## 6. Do the four views agree?
%[text] Each view gives a window score: the summed |coefficient|, the mean VIP, the mean |Shapley value| over the test beers and the ALE range of the window's centre channel. Ranks are shown for the eight windows with the largest Shapley values, then the rank correlation between every pair of methods (1 = identical ranking).
coefScore = zeros(numWindows, 1);
vipScore = zeros(numWindows, 1);
aleScore = zeros(numWindows, 1);
for k = 1:numWindows
    members = windows{k};
    coefScore(k) = sum(abs(b(members)));
    vipScore(k) = mean(vip(members));
    effect = patworks.explain.accumulatedLocalEffects(model, cal.X, ...
        Feature=members(round(numel(members) / 2)), NumBins=8);
    aleScore(k) = max(effect.Effects) - min(effect.Effects);
end
shapScore = mean(abs(shap.Values), 1).';

views = ["Coefficients", "VIP", "Shapley", "ALE"];
scores = [coefScore, vipScore, shapScore, aleScore];
ranks = zeros(size(scores));
for m = 1:numel(views)
    [~, order] = sort(scores(:, m), 'descend');
    ranks(order, m) = (1:numWindows).';
end
comparison = array2table(ranks, 'VariableNames', views, 'RowNames', cellstr(names));
comparison = sortrows(comparison, "Shapley");
head(comparison, 8)
rankCorrelation = array2table(corrcoef(ranks), 'VariableNames', views, 'RowNames', cellstr(views))
%[text] Why they differ, in short:
%[text] - **Coefficients and VIP** are properties of the model alone. They do not know how much each window varies between beers, and collinearity lets PLS distribute weight in ways that make single-channel values unstable.
%[text] - **Shapley values** combine the coefficients with the data: $b \\cdot (x - \\bar{x})$. A window that varies a lot (colour, baseline, scatter) can rank high with modest coefficients, and a window with large but rarely exercised coefficients can rank low. They also depend on the chosen background and query beers.
%[text] - **ALE of one channel** is $b_j$ times that channel's spread: a single-channel, interventional view that ignores the band around it.
%[text] None of them is causal, and agreement between them is not proof of chemistry; it only says the model and the data point the same way. To learn whether a region *matters for prediction*, remove it and validate (see `beerIntervalSelection`).
%%
%[text] ## Recap
%[text] - Regression vectors, VIP, Shapley values and ALE all describe one fitted model, not the chemistry, and none of them is causal.
%[text] - With strongly correlated neighbouring channels a single large coefficient is not a single important wavelength; VIP has no sign, and its squares average to 1 over all channels.
%[text] - Shapley values add up exactly to the prediction; for a linear model a window's value is its coefficients times the sample's deviation from the background mean, so windows that vary a lot can rank high with modest coefficients.
%[text] - Agreement between explanation methods only says that the model and the data point the same way; to learn whether a region matters for prediction, remove it and validate.
%%
%[text] ## Try this
%[text] - Use the test beers as their own background (`permutationShapley(model, test.X, test.X, ...)`). Which windows change rank, and why does every window's Shapley value now average to zero over the beers?
%[text] - Fit `patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4, Scale=false)})` instead. SNV removes scatter offsets; does the Shapley ranking move away from the windows dominated by them? (SNV makes the model nonlinear in raw absorbance, so the closed form no longer holds and the number of permutations starts to matter.)
%[text] - Repeat with 10 and with 30 windows. How sensitive is the story to where the window edges fall?
learnResult = struct('Name', "beerExplainingPredictions", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'PLSComponents', 4, 'Windows', numWindows, ...
        'TestRMSE', rmsep, 'BaseValue', shap.BaseValue, ...
        'MaxAccountingError', max(abs(shap.BaseValue + sum(shap.Values, 2) - shap.Prediction)), ...
        'MaxClosedFormError', max(abs(shap.Values - closedForm), [], 'all'), ...
        'TopShapleyWindow', names(top), 'ExplainedBeer', string(test.SampleID(row)), ...
        'VIPShapleyRankCorrelation', rankCorrelation{"VIP", "Shapley"}, ...
        'CoefficientShapleyRankCorrelation', rankCorrelation{"Coefficients", "Shapley"}), ...
    'Figures', [coefPlot.Figure, vipPlot.Figure, shapPlot.Figure, beerPlot.Figure, effectPlot.Figure]);

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
