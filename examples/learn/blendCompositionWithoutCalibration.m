%[text] # Blend composition without calibration: how far do pure-component spectra get you?
%[text] A powder blend is made from four materials whose pure NIR spectra have been measured. If every blend spectrum is the fraction-weighted sum of those spectra (Beer–Lambert additivity), the composition of a new blend follows from its spectrum and the pure spectra alone, without a single reference analysis. This sheet asks how far that gets you, what breaks it, and how many calibration blends a conventional PLS model needs to do as well.
%[text] The blends here are **simulated**: no public blend study with pure-component spectra is bundled with PATworks, and a simulation lets every section compare the estimates with the true fractions, pathlengths and interferent amounts. The pure spectra are invented Gaussian bands on a 1100–2200 nm axis, not the spectra of real materials, so read the numbers as an illustration of the methods, not as the performance to expect on a real blend.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. A simulated four-component blend
%[text] Each material has two or three overlapping absorption bands, so no wavelength belongs to one material alone. A fifth spectrum, a water band at 1450 and 1935 nm, plays no role until section 5: the blends there pick up varying moisture that is not part of the recipe.
nm = 1100:4:2200;
band = @(centre, width) exp(-0.5*((nm - centre)/width).^2);
names = ["API", "filler", "binder", "disintegrant"];
pure = [0.9*band(1680, 30) + 0.5*band(2140, 45) + 0.3*band(1200, 40); ...
    0.7*band(1440, 50) + 0.8*band(2100, 60) + 0.3*band(1930, 40); ...
    0.6*band(1490, 60) + 0.9*band(2090, 70) + 0.4*band(1780, 50); ...
    0.5*band(1720, 40) + 0.7*band(1210, 50) + 0.6*band(2250, 80)];
water = 0.6*band(1450, 35) + band(1935, 45);

library = patworks.SpectralData([pure; water], Axis=nm, AxisName="Wavelength", AxisUnits="nm", ...
    SampleID=[names, "water"], Name="simulated pure spectra");
components = patworks.plot.spectra(library, ColorBy="SampleID", ...
    Title="Pure-component spectra and the water band");
%[text] The blends are drawn from one seeded random stream, so every run gives the same numbers. There are 50 test blends and a pool of 40 blends of known composition that later sections use for calibration. Each recipe has four fractions that sum to one, each between 0.1 and 0.5 and mostly near 0.25. Every spectrum gets white noise of standard deviation 0.002 absorbance units (the bands peak near 1), a pathlength factor between 0.92 and 1.08 (packing density and particle size change how much material the light passes through), and a water amount between 0 and 0.2. The same draws are reused below with or without each effect, so the comparisons are paired.
stream = RandStream("twister", Seed=2026);
noise = 0.002;
testC = 0.5 + rand(stream, 50, 4);
testC = testC ./ sum(testC, 2);
testPath = 1 + 0.08*(2*rand(stream, 50, 1) - 1);
testWater = 0.2*rand(stream, 50, 1);
testNoise = noise*randn(stream, 50, numel(nm));
poolC = 0.5 + rand(stream, 40, 4);
poolC = poolC ./ sum(poolC, 2);
poolPath = 1 + 0.08*(2*rand(stream, 40, 1) - 1);
poolWater = 0.2*rand(stream, 40, 1);
poolNoise = noise*randn(stream, 40, numel(nm));

asBlends = @(X, C) patworks.SpectralData(X, Axis=nm, AxisName="Wavelength", AxisUnits="nm", ...
    Y=C, ResponseNames=names, ResponseUnits="w/w", Name="simulated blends");
fixedTest = asBlends(testC*pure + testNoise, testC);                                 % fixed pathlength, dry
pathTest = asBlends(testPath.*(testC*pure) + testNoise, testC);                      % pathlength varies, dry
wetTest = asBlends(testPath.*(testC*pure + testWater.*water) + testNoise, testC);   % pathlength varies, water
dryPool = asBlends(poolPath.*(poolC*pure) + poolNoise, poolC);
wetPool = asBlends(poolPath.*(poolC*pure + poolWater.*water) + poolNoise, poolC);
%%
%[text] ## 2. Direct IOT: the pure spectra are the calibration
%[text] Iterative optimization technology (IOT, Muteki et al. 2013) fits each blend spectrum as a weighted sum of the pure spectra, with weights that are nonnegative and sum to one, imposed during the fit. With measured pure spectra it needs no calibration blends at all (direct IOT): `fit` only stores the library. Start with the ideal case, blends measured at the pathlength of the library and without water.
pureData = library.rows(1:4);
direct = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=pure, NJobs=1), pureData);
fractions = predict(direct, fixedTest);
rmsepDirect = patworks.metrics.rmse(fixedTest.Y, fractions);
fprintf("Direct IOT, fixed pathlength: RMSEP %.4f w/w (mean over the four components)\n", rmsepDirect);
fprintf("Smallest fraction %.3f, largest deviation of a row sum from 1: %.1e\n", ...
    min(fractions, [], "all"), max(abs(sum(fractions, 2) - 1)));
%[text] When the physics holds, the only error left is the propagated spectral noise. The fractions are nonnegative and every row sums to one by construction, which is what makes IOT attractive for blends: the answer is always a valid recipe.
%%
%[text] ## 3. Pathlength breaks closure; EstimateScale repairs it
%[text] Now the same blends are measured with the pathlength varying by up to 8 % from blend to blend. A blend measured at `a` times the library pathlength has the spectrum `a*c*S`. Closure cannot absorb that factor: while no fraction is at zero, the closed fit returns `a*c + (1-a)*w`, where `w` is a fixed set of weights that depends only on the pure spectra. Every blend measured off the library pathlength is pulled towards `w`.
%[text] `EstimateScale=true` fits nonnegative weights `b` in `x = b*S` without closure and reports the fractions `b/sum(b)` and the scale factor `sum(b)`. The pathlength cancels in the ratio.
biased = predict(direct, pathTest);
scaled = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=pure, EstimateScale=true, NJobs=1), pureData);
[scaledFractions, scaledDetail] = predict(scaled, pathTest);
rmsepBiased = patworks.metrics.rmse(pathTest.Y, biased);
rmsepScaled = patworks.metrics.rmse(pathTest.Y, scaledFractions);
fprintf("Pathlength 0.92-1.08: RMSEP %.4f w/w with closure alone, %.4f w/w with EstimateScale\n", ...
    rmsepBiased, rmsepScaled);
%[text] The scale factor is an estimate of the simulated pathlength, so it can be checked directly. Its error comes from the spectral noise alone and should be small compared with the 16 % spread of the pathlength.
scaleError = scaledDetail.Scale - testPath;
fprintf("Largest error of the estimated scale: %.4f (true pathlength %.3f-%.3f)\n", ...
    max(abs(scaleError)), min(testPath), max(testPath));
pathCheck = table(testPath(1:5), scaledDetail.Scale(1:5), 'VariableNames', ["Pathlength", "EstimatedScale"])
pathlength = patworks.plot.predicted(biased, pathTest, pathTest, Predictions={[], scaledFractions}, ...
    Names=["IOT, closure only", "IOT, EstimateScale"], Response=3, ...
    Title="Binder fraction under pathlength variation");
%[text] The plot shows the binder, the material whose fraction is pulled furthest in this library (`Response=3`; try the others). The closure-only points scatter around the 1:1 line: each blend is off by an amount that depends on its own pathlength. With `EstimateScale` they fall back onto the line. Keep in mind that the free scale also absorbs any real change in total signal, so it needs linearly independent pure spectra and cannot tell a thicker sample from a more concentrated one.
%%
%[text] ## 4. Indirect IOT: no pure spectra, a few calibration blends
%[text] Pure materials are not always available, or their spectra differ from the same material inside a blend (particle size, crystal form, interactions). Indirect IOT, the minimum-calibration variant, estimates the component spectra from blends of known composition, `S = C\X`, and then predicts exactly as direct IOT. Eight blends of known recipe from the dry pool are used here; four components need at least four, and a few more average out noise.
eight = dryPool.rows(1:8);
indirect = fit(patworks.regression.CLS(Algorithm="iot", EstimateScale=true, NJobs=1), eight);
rmsepIndirect = patworks.metrics.rmse(pathTest.Y, predict(indirect, pathTest));
fprintf("Same test blends: direct IOT %.4f w/w, indirect IOT from 8 blends %.4f w/w\n", ...
    rmsepScaled, rmsepIndirect);
fprintf("Largest error of the estimated component spectra: %.3f absorbance units (bands peak near 1)\n", ...
    max(abs(indirect.Spectra - pure), [], "all"));
%[text] The estimated spectra carry the noise and the pathlength variation of eight blends, so indirect IOT is somewhat less precise than measured pure spectra. In exchange its spectra were recorded the way the blends are, which on real material often matters more.
%%
%[text] ## 5. An unmodelled interferent biases IOT; PACLS removes it
%[text] Now the blends pick up water. Water is not in the library, but closure still returns four fractions that sum to one: the water signal is shared out among the materials whose bands overlap it. Nothing in the fractions shows that something is wrong. The residual does: water is the only part of the spectrum the library cannot fit.
[wetFractions, wetDetail] = predict(scaled, wetTest);
rmsepWetIOT = patworks.metrics.rmse(wetTest.Y, wetFractions);
fprintf("IOT with EstimateScale: RMSEP %.4f w/w dry, %.4f w/w with water\n", rmsepScaled, rmsepWetIOT);
fprintf("Median Q residual: %.2g dry, %.2g with water\n", ...
    median(scaledDetail.QResiduals), median(wetDetail.QResiduals));
%[text] Prediction-augmented classical least squares (PACLS, Haaland and Melgaard 2000) adds the spectral shape of the interferent to the library at prediction. The water band gets its own coefficient, so it no longer has to be explained by the materials. PACLS is unconstrained least squares, so it returns `a*c` (fractions times pathlength); dividing each row by its sum removes the pathlength exactly as `EstimateScale` does. The same model without the water shape is plain CLS, shown for comparison.
withWater = fit(patworks.regression.PACLS(PureSpectra=pure, Augmentation=water));
withoutWater = fit(patworks.regression.PACLS(PureSpectra=pure));
amounts = predict(withWater, wetTest);
paclsFractions = amounts ./ sum(amounts, 2);
clsAmounts = predict(withoutWater, wetTest);
clsFractions = clsAmounts ./ sum(clsAmounts, 2);
rmsepWetCLS = patworks.metrics.rmse(wetTest.Y, clsFractions);
rmsepWetPACLS = patworks.metrics.rmse(wetTest.Y, paclsFractions);
fprintf("Blends with water: CLS %.4f w/w, PACLS with the water spectrum %.4f w/w\n", ...
    rmsepWetCLS, rmsepWetPACLS);
interferent = patworks.plot.predicted(wetFractions, wetTest, wetTest, Predictions={[], paclsFractions}, ...
    Names=["IOT, EstimateScale", "PACLS + water spectrum"], Title="API fraction in blends that picked up water");
%[text] The IOT points drift away from the 1:1 line in proportion to each blend's water content; the PACLS points do not. PACLS needs the *shape* of the interferent, not its amount, and the shape must not be a combination of the pure spectra (`PACLS` stops with `IllConditionedSpectra` when it is).
%%
%[text] ## 6. No interferent spectrum? Residual shapes need concentrations
%[text] Often the interferent's spectrum is unknown. PACLS can estimate interferent shapes from the residuals of calibration spectra (`NumResidualComponents`), but what it can learn depends on what it is told. Ten blends from the pool, which contain water, are used twice:
%[text] - **Without their recipes** (`fit(model, X)`), the residual is the part of each spectrum the pure spectra cannot fit. That part is, by construction, orthogonal to every pure spectrum: it contains only the share of the water band that does not overlap the materials. The overlapping share is confounded with the materials and stays in the fractions. The predictions are therefore exactly those of plain CLS.
%[text] - **With their recipes** (`fit(model, X, C)`), the residual is `X - C*S`: everything the recipe does not explain, including the overlapping part of the water band. Its leading shape is the water spectrum itself (plus a little pathlength variation).
ten = wetPool.rows(1:10);
blind = fit(patworks.regression.PACLS(PureSpectra=pure, NumResidualComponents=1), ten.X);
informed = fit(patworks.regression.PACLS(PureSpectra=pure, NumResidualComponents=1), ten.X, ten.Y);
cosine = @(shape) abs(shape*water.')/(norm(shape)*norm(water));
blindAmounts = predict(blind, wetTest);
informedAmounts = predict(informed, wetTest);
rmsepBlind = patworks.metrics.rmse(wetTest.Y, blindAmounts ./ sum(blindAmounts, 2));
rmsepInformed = patworks.metrics.rmse(wetTest.Y, informedAmounts ./ sum(informedAmounts, 2));
residualShapes = table(["without recipes"; "with recipes"], ...
    [cosine(blind.ResidualShapes); cosine(informed.ResidualShapes)], [rmsepBlind; rmsepInformed], ...
    'VariableNames', ["CalibrationBlends", "CosineWithWater", "RMSEP"])
fprintf("For comparison: plain CLS %.4f w/w, PACLS with the true water spectrum %.4f w/w\n", ...
    rmsepWetCLS, rmsepWetPACLS);
%[text] A cosine of 1 means the estimated shape is the water spectrum. Without recipes the shape is only the non-overlapping part of the water band, and the RMSEP is that of plain CLS: the extra shape changed nothing in the fractions. With recipes PACLS comes close to the model that was given the true water spectrum. Residual shapes are not a free lunch: to remove an interferent that overlaps the analytes, either measure its spectrum or calibrate on blends of known composition.
%%
%[text] ## 7. How many calibration blends does PLS need to match?
%[text] PLS needs neither pure spectra nor an interferent model, only enough calibration blends to learn every source of variation from them. The water-containing pool is used in nested subsets of 5, 10, 20 and 40 blends to fit three models, all scored on the same 50 wet test blends:
%[text] - **PLS** with five latent variables, one per source of variation (three independent fractions, pathlength, water), or fewer when there are not enough blends (at most one fewer than the number of blends). It predicts the four fractions together.
%[text] - **Indirect IOT** with `EstimateScale`, as in section 4.
%[text] - **Indirect PACLS** with one residual shape: component spectra and the interferent shape both estimated from the blends and their recipes, fractions closed as in section 5.
counts = [5; 10; 20; 40];
curve = zeros(numel(counts), 3);
for k = 1:numel(counts)
    cal = wetPool.rows(1:counts(k));
    plsModel = fit(patworks.regression.PLS(NumComponents=min(5, counts(k) - 1)), cal);
    iotModel = fit(patworks.regression.CLS(Algorithm="iot", EstimateScale=true, NJobs=1), cal);
    paclsModel = fit(patworks.regression.PACLS(NumResidualComponents=1), cal);
    paclsAmounts = predict(paclsModel, wetTest);
    curve(k, 1) = patworks.metrics.rmse(wetTest.Y, predict(plsModel, wetTest));
    curve(k, 2) = patworks.metrics.rmse(wetTest.Y, predict(iotModel, wetTest));
    curve(k, 3) = patworks.metrics.rmse(wetTest.Y, paclsAmounts ./ sum(paclsAmounts, 2));
end
blendsNeeded = table(counts, curve(:, 1), curve(:, 2), curve(:, 3), ...
    'VariableNames', ["Blends", "PLS", "IndirectIOT", "IndirectPACLS"])
%[text] No plot function draws error against the number of calibration samples, so the figure is drawn directly. The dotted line is the calibration-free PACLS model of section 5 (pure spectra plus the measured water spectrum, no blends).
[curveFigure, ax] = patworks.plotting.setupFigure(FigSize=[8.6 5.0], XLabel="Calibration blends", ...
    YLabel="RMSEP (w/w, mean of four components)");
hold(ax, "on");
curves = plot(ax, counts, curve, "-o", LineWidth=1.4);
yline(ax, rmsepWetPACLS, ":", "PACLS, pure + water spectra, no blends", Color=[0.38 0.38 0.38], ...
    HandleVisibility="off");
set(ax, XScale="log", YScale="log", XTick=counts);
legend(ax, curves, ["PLS", "indirect IOT", "indirect PACLS"], Location="northeast");
[~, detailText] = title(ax, "How many calibration blends?", "50 simulated test blends with water and pathlength variation");
detailText.FontWeight = "normal";
detailText.Color = [0.38 0.38 0.38];
ax.TitleHorizontalAlignment = "left";
%[text] Read the columns from the top. From ten blends on, indirect IOT stays well above the other two, and more blends do not close the gap: its estimated spectra absorb the *average* water content of the calibration blends, but water that varies from blend to blend is outside its model, and more blends cannot change that. PLS and indirect PACLS both learn the water variation from the blends; with five blends PLS is short of latent variables and both depend on which blends were drawn, so do not read much into the first row. Compare the bottom rows with the dotted line: a measured interferent spectrum is worth many calibration blends.
%%
%[text] ## 8. When is calibration-free enough?
%[text] - **Direct IOT** is enough when the library is complete and measured like the blends: every material that varies is in it, spectra add linearly, and the pathlength is fixed or estimated (`EstimateScale`). Check the Q residuals of every prediction; closure hides a missing component in the fractions, never in the residual.
%[text] - **PACLS** extends a pure-spectrum model to an interferent whose shape can be measured (water, a known contaminant, a drift shape from repeat scans of one sample).
%[text] - **Calibration blends** become necessary when the interferent is unknown and overlaps the materials, when pure spectra cannot be measured the way the blends are, or when the response is not linear in the fractions. Then residual shapes need the recipes, and PLS needs enough blends to span every source of variation.
%[text] - What a simulation cannot show: real pure spectra measured on another day, real particle-size effects that are not a single multiplicative factor, and band shifts from interactions between materials. Validate on weighed blends before trusting a calibration-free method.
%%
%[text] ## Recap
%[text] - Direct IOT predicts blend fractions from measured pure-component spectra alone; the fractions are nonnegative and sum to one by construction, which also hides a missing component, so check the Q residuals.
%[text] - A pathlength that varies between samples biases closed IOT fits; `EstimateScale=true` lets the pathlength cancel in the fractions, but cannot tell a thicker sample from a more concentrated one.
%[text] - PACLS removes an unmodelled interferent when its spectral shape is known; estimating that shape from calibration residuals works only when the recipes of the calibration blends are supplied.
%[text] - PLS needs no pure spectra, only enough calibration blends to span every source of variation; indirect IOT cannot learn an interferent that varies between blends, however many blends it gets.
%%
%[text] ## Try this
%[text] - Widen the pathlength range in section 1 to $\\pm$20 % and see how far closure-only IOT drifts while `EstimateScale` holds.
%[text] - Give PACLS a slightly wrong water spectrum, for example `0.6*band(1460, 35) + band(1950, 45)`, and see how sensitive it is to the shape it is given.
%[text] - Remove the binder from the library (`pure([1 2 4], :)`) and fit direct IOT: the fractions still sum to one, but compare the Q residuals with those of section 2.
learnResult = struct('Name', "blendCompositionWithoutCalibration", 'Status', "passed", ...
    'Metrics', struct('TestBlends', fixedTest.NumSamples, 'Components', numel(names), 'Noise', noise, ...
        'DirectRMSEP', rmsepDirect, 'ClosureOnlyRMSEP', rmsepBiased, 'EstimateScaleRMSEP', rmsepScaled, ...
        'MaxScaleError', max(abs(scaleError)), 'IndirectIOTRMSEP', rmsepIndirect, ...
        'WaterIOTRMSEP', rmsepWetIOT, 'WaterCLSRMSEP', rmsepWetCLS, 'WaterPACLSRMSEP', rmsepWetPACLS, ...
        'ResidualShapeWithoutRecipesRMSEP', rmsepBlind, 'ResidualShapeWithRecipesRMSEP', rmsepInformed, ...
        'ResidualShapeWithoutRecipesCosine', cosine(blind.ResidualShapes), ...
        'ResidualShapeWithRecipesCosine', cosine(informed.ResidualShapes), ...
        'PLSRMSEP5Blends', curve(1, 1), 'PLSRMSEP10Blends', curve(2, 1), ...
        'PLSRMSEP20Blends', curve(3, 1), 'PLSRMSEP40Blends', curve(4, 1), ...
        'IndirectIOTRMSEP40Blends', curve(4, 2), 'IndirectPACLSRMSEP40Blends', curve(4, 3)), ...
    'Figures', [components.Figure, pathlength.Figure, interferent.Figure, curveFigure]);

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
