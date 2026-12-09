%[text] # Beer inner relations: is each PLS component a linear X–Y relation?
%[text] PLS builds every latent variable (LV) as a pair: an X score $t_a$, a weighted sum of the spectrum, and a Y score $u_a$, the part of the response still to be explained by that LV. The model assumes the two are related by a straight line. Plotting $u_a$ against $t_a$ (the *inner relation*) shows whether that holds, whether some samples pull the line, and whether later LVs still carry response information.
%[text] Data: visible/NIR spectra of 60 beers (400–2250 nm) with original extract in % Plato, from Nørgaard et al., *Applied Spectroscopy* 54 (2000) 413–419, with the authors' 40/20 calibration/test split.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study and fit a four-LV model
%[text] Four LVs is a fixed choice for illustration, so that there are early and late components to compare; choosing the number of LVs is the subject of the `beerPLSCalibration` sheet. The model sees only the 40 calibration beers.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

numLVs = 4;
template = patworks.Pipeline({patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
    patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=numLVs, Scale=false)});
model = fit(template, cal);
%%
%[text] ## 2. Is the first LV a straight-line relation?
%[text] For LV $a$, $u_a$ is the centred extract left over after LVs $1..a-1$, divided by the response loading $q_a$. With that scaling the least-squares line through the calibration points has slope 1 *by construction*, so the slope says nothing about model quality. What matters is the scatter around the line (the R² in the card), curvature, and single beers far from the rest.
lv1Plot = patworks.plot.innerRelation(model, cal, Component=1);
%%
%[text] ## 3. What is left for the last LV?
%[text] Each LV explains part of the remaining extract variation, so later inner relations usually have a smaller spread in $u$ and more scatter. A late LV whose inner relation is essentially a cloud fits little more than noise in the calibration set.
lv4Plot = patworks.plot.innerRelation(model, cal, Component=numLVs);
%%
%[text] ## 4. Do new beers follow the same relations?
%[text] The same scores can be computed for the test beers, using the model fitted on the calibration set and their *measured* extract (an inner relation needs the reference value; for unknown samples only $t$ exists). Calibration correlations are optimistic because the LVs were built to maximise them; a test correlation that drops sharply for a component means that component does not generalise.
innerCalibration = patworks.diagnostics.plsInnerRelations(model, cal.X, cal.Y);
innerTest = patworks.diagnostics.plsInnerRelations(model, test.X, test.Y);
pearson = @(t, u) sum(normalize(t) .* normalize(u), 1) / (size(t, 1) - 1);
table((1:numLVs).', pearson(innerCalibration.XScores, innerCalibration.YScores).', ...
    pearson(innerTest.XScores, innerTest.YScores).', ...
    'VariableNames', ["LV", "r_calibration", "r_test"])
testPlot = patworks.plot.innerRelation(model, test, Component=1, Title="Inner relation, test beers");
%[text] The line in this plot is fitted to the test points, so here the slope is informative: a slope near 1 means the test beers follow the calibration relation of LV1.
%%
%[text] ## 5. The slope of 1 is a convention
%[text] Multiplying $u_a$ by $|q_a|$ (the `"unit-direction"` mode) leaves the picture unchanged except for the vertical scale, and the calibration slope becomes $|q_a|$ instead of 1. Same model, different convention: compare inner-relation slopes only within one convention, and never read them as a measure of predictive accuracy.
unitCalibration = patworks.diagnostics.plsInnerRelations(model, cal.X, cal.Y, YScoreMode="unit-direction");
loadingNorm = vecnorm(innerCalibration.ResponseLoadings, 2, 1);
fprintf("Largest difference between unit-direction and rescaled deflated scores: %.1e\n", ...
    max(abs(unitCalibration.YScores - innerCalibration.YScores .* loadingNorm), [], 'all'));

testRMSE = patworks.metrics.rmse(test.Y, predict(model, test));
learnResult = struct('Name', "beerInnerRelations", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'IllustrativeComponents', numLVs, ...
        'LV1CalibrationSlope', lv1Plot.Info.Slope, 'LV1CalibrationR2', lv1Plot.Info.R2, ...
        'LastLVCalibrationR2', lv4Plot.Info.R2, 'LV1TestSlope', testPlot.Info.Slope, ...
        'TestRMSE', testRMSE), ...
    'Figures', [lv1Plot.Figure, lv4Plot.Figure, testPlot.Figure]);
%%
%[text] ## Recap
%[text] - Each PLS latent variable pairs an X score $t_a$ with a Y score $u_a$, and the model assumes a straight-line relation between them; plotting $u_a$ against $t_a$ checks that assumption and shows samples that pull the line.
%[text] - With the default scaling the calibration slope is 1 by construction, so judge an inner relation by the scatter around the line, curvature and isolated samples, never by its slope.
%[text] - Later latent variables explain less of the remaining response; one whose inner relation is essentially a cloud fits little more than noise.
%[text] - Calibration correlations are optimistic because the latent variables were built to maximise them; inner relations of test samples, which need measured reference values, show whether a component generalises.
%%
%[text] ## Try this
%[text] - Draw the inner relations of LV2 and LV3. At which component does the relation turn into a cloud, and does that agree with the number of LVs cross-validation chooses in `beerPLSCalibration`?
%[text] - Compute `plsInnerRelations(model, cal.X, cal.Y, YScoreMode="projection")`. Why are the projected response scores of a single response collinear across components?
%[text] - Redraw the LV1 plot with `ColorBy="y"`. Do the beers at the ends of the extract range sit on the line, or do they bend it?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
