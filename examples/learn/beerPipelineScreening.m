%[text] # Beer: screening preprocessing pipelines without leakage
%[text] Which smoothing, which scatter correction, which scaling and which wavelengths? Rather than guess, `screenPLS` builds every combination of a few candidate steps, cross-validates each with 1 to 6 latent variables, and reports the whole cloud. Steps that learn from data (VSN and EMSC references, scaling, VIP or selectivity-ratio selection) are refitted inside each training fold, so no pipeline ever sees its own validation beers.
%[text] The sheet then asks the questions that matter after a screen: does the order of the steps matter, which model sits in the sweet spot of low error and little overfitting, can it be rebuilt exactly, and how does it do on the 20 test beers? Data: 40 calibration and 20 test beers, Vis-NIR 400–2250 nm, original extract in % Plato (Nørgaard et al., Appl. Spectrosc. 2000; credited to Lars Nørgaard and coauthors).
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Drop the channels the detector cannot measure
%[text] Above about 1330 nm water absorbs so strongly that the beer cell passes almost no light; absorbance above 2.5 AU is detector noise and stray light. The cut-off is decided from the calibration spectra only (shaded), and the same columns are later removed from the test beers by the fitted model.
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

keep = all(cal.X < 2.5, 1);
calCut = cal.select(':', keep);
responseUnits = cal.ResponseUnits(1);
patworks.plot.spectra(cal, ColorBy=cal.ResponseNames(1), Exclude=[min(cal.Axis(~keep)) max(cal.Axis)], ...
    Title="Calibration spectra and the 2.5 AU limit");
fprintf("Kept %d of %d channels (%g-%g nm)\n", calCut.NumVariables, cal.NumVariables, ...
    min(calCut.Axis), max(calCut.Axis));
%%
%[text] ## 2. Does the order of the steps matter?
%[text] Yes, for two physical reasons. A Savitzky-Golay filter needs neighbours on both sides; applied *after* cutting a narrow interval, the points near its edges are fitted with one-sided polynomials. And SNV or VSN normalise each spectrum by statistics of the channels they see; applied *before* cutting, the reference includes the visible region (400–700 nm), where beer colour, not extract, dominates.
%[text] One screen compares three orders of the same steps over eight 58-channel iPLS intervals. The stages are named fields of a struct, applied in field order; `screeningPlan` lists the pipelines of one order as a table, `orderfields` gives the other orders, and stacking the three tables (with an `Order` column to tell them apart) screens all of them in one call. Folds are five venetian blinds.
splits = patworks.modelSelection.makeSplits(calCut.NumSamples, Method="venetian", NumFolds=5);
intervals = patworks.modelSelection.intervalSteps(calCut.NumVariables, Width=58, Step=58, ...
    Metadata=calCut.metadata());
smoothers = {patworks.preprocessing.SavGol(Window=21, PolyOrder=2, Derivative=0), ...
    patworks.preprocessing.SavGol(Window=21, PolyOrder=2, Derivative=1)};
vsn = patworks.preprocessing.VSN(NumCouples=15, NumIterations=8, Seed=7701, NJobs=1);
normalisers = {patworks.preprocessing.SNV(), vsn};
centre = {patworks.preprocessing.MeanCenter()};

steps = struct();
steps.Smoothing = smoothers;
steps.Scatter = normalisers;
steps.Interval = intervals;
steps.Centring = centre;
planA = patworks.modelSelection.screeningPlan(steps, Metadata=calCut.metadata());
planB = patworks.modelSelection.screeningPlan(orderfields(steps, [1 3 2 4]), Metadata=calCut.metadata());
planCut = patworks.modelSelection.screeningPlan(orderfields(steps, [3 1 2 4]), Metadata=calCut.metadata());
planA.Order = repmat("Filter, normalise, cut", height(planA), 1);
planB.Order = repmat("Filter, cut, normalise", height(planB), 1);
planCut.Order = repmat("Cut, filter, normalise", height(planCut), 1);

orders = patworks.modelSelection.screenPLS([planA; planB; planCut], 1:4, ...
    calCut.X, calCut.Y, Splits=splits, Metadata=calCut.metadata(), NJobs=1);
groupsummary(orders.Models, "Order", "min", "RMSECV")
%[text] The edge effect is easy to see directly: filter-then-cut and cut-then-filter agree in the interior of an interval and differ only in the ten channels at each edge.
columns = intervals{end}.Features;
derivative = patworks.preprocessing.SavGol(Window=21, PolyOrder=2, Derivative=1);
filteredThenCut = derivative.fitTransform(calCut.X);
filteredThenCut = filteredThenCut(:, columns);
cutThenFiltered = derivative.fitTransform(calCut.X(:, columns));
difference = max(abs(filteredThenCut - cutThenFiltered), [], 1);
edgeDifference = max(difference([1:10, end-9:end]));
interiorDifference = max(difference(11:end-10));
fprintf("Largest difference: %.2g at the edges, %.2g in the interior\n", edgeDifference, interiorDifference);
%%
%[text] ## 3. Screen the full grid
%[text] Four named stages: optional smoothing or derivative (two windows, derivatives 0 to 2), optional scatter correction (SNV, VSN or EMSC), mean centring or autoscaling, and a variable set (all channels, one of the eight intervals, or VIP / selectivity ratio refitted inside each fold). Every pipeline is scored with 1 to 6 LVs in one pass. Each stage becomes a column of `screening.Models` holding the label of the option used, so ordinary table functions summarise the screen.
sgSweep = patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
    Window=[11 21], PolyOrder=2, Derivative=0:2);
pls4 = @() patworks.regression.PLS(NumComponents=4, Scale=false);
vip = patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1.0, ModelFactory=pls4);
sr = patworks.featureSelection.FoldPLSSelector(Method="sr", TopK=58, ModelFactory=pls4);
stages = struct();
stages.Smoothing = {[], sgSweep};
stages.Scatter = {[], patworks.preprocessing.SNV(), vsn, patworks.preprocessing.EMSC(Order=2)};
stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
stages.Wavelengths = {[], intervals, vip, sr};

screening = patworks.modelSelection.screenPLS(stages, 1:6, calCut.X, calCut.Y, Splits=splits, ...
    Metadata=calCut.metadata(), MaxRatio=1.25, RMSECVTolerance=0.32, TopK=25, NJobs=1);
fprintf("%d models from %d pipelines\n", screening.NumModels, screening.NumPipelines);
top = sortrows(screening.Models(screening.Models.Rank <= 6, :), "Rank");
top(:, ["Rank", "ModelID", "Recipe", "NumComponents", "NumVariables", "RMSEC", "RMSECV", "Ratio"])
groupsummary(screening.Models, "Scatter", "min", "RMSECV")
%%
%[text] ## 4. Pick a model from the sweet spot
%[text] The lowest RMSECV out of thousands of candidates is optimistic: some of its advantage is luck in these five folds. The ratio RMSECV/RMSEC guards against the other trap, a model that fits its calibration noise; a ratio far above 1 means the calibration error shrinks faster than the validation error. The sweet spot keeps models with a ratio at most 1.25 and an RMSECV close to the best (here within 32 %), and `screenPLS` ranks first the one among them with the fewest LVs (`Choose="fewest-components"`, the default): that is `screening.BestModelID`.
chosenID = screening.BestModelID;
chosen = screening.Models(screening.Models.ModelID == chosenID, :);
lowest = screening.Models(screening.Models.ModelID == screening.MinRMSECVModelID, :);
[lowest(:, ["ModelID", "Recipe", "NumComponents", "RMSECV", "Ratio"]); ...
    chosen(:, ["ModelID", "Recipe", "NumComponents", "RMSECV", "Ratio"])]

patworks.plot.screening(screening, Chosen=chosenID, ColorBy="Scatter", Units=responseUnits);
%[text] Each point is one model at (RMSECV, RMSECV/RMSEC), coloured by its scatter correction. The dark line is the Pareto front, the coral dashed lines are the sweet-spot limits, and the ringed point is the chosen model. The search path shows the same screen stage by stage: one column per stage, each option coloured by the best RMSECV it reached.
patworks.plot.searchPath(screening, Units=responseUnits);
%%
%[text] ## 5. Rebuild the chosen model and check it exactly
%[text] `screenPLS` stores which choice each stage made, not thousands of fitted pipelines. `reconstructScreenedPipeline` turns a ModelID back into an ordinary unfitted `Pipeline`; refitting it and cross-validating it in the same folds must reproduce the screened numbers to rounding error.
rebuilt = patworks.modelSelection.reconstructScreenedPipeline(screening, chosenID);
rebuiltModel = fit(rebuilt, calCut);
rebuiltCV = patworks.modelSelection.crossValidate(rebuilt, calCut.X, calCut.Y, Splits=splits, ...
    Scoring="rmse", Aggregation="pooled", Metadata=calCut.metadata(), NJobs=1);
rmsecDelta = abs(patworks.metrics.rmse(calCut.Y, predict(rebuiltModel, calCut)) - chosen.RMSEC);
rmsecvDelta = abs(rebuiltCV.PooledScore - chosen.RMSECV);
fprintf("Rebuilt vs screened: |dRMSEC| = %.1e, |dRMSECV| = %.1e\n", rmsecDelta, rmsecvDelta);
%%
%[text] ## 6. Which wavelengths do the best models use?
%[text] The elite pool (the 25 best ranks plus the Pareto front) records which channels each model used. Shaded bands are channels used by at least half of the elite models; look for agreement with the C-H and O-H overtone bands of ethanol and sugars rather than with the visible region.
consensus = screening.ElitePool.ConsensusFrequency(:).' >= 0.5;
patworks.plot.regions(consensus, calCut, Title="Channels used by at least half of the elite models");
%%
%[text] ## 7. One look at the test beers
%[text] Prefix the cut-off as a fixed column selector, refit on all 40 calibration beers, and predict the 20 test beers once. Their error must not feed back into the grid or the sweet-spot limits; if it did, the test set would become another calibration set.
model = fit(patworks.Pipeline([{patworks.preprocessing.IndexSelector(Features=find(keep))}, rebuilt.Steps]), cal);
testPrediction = predict(model, test);
testRMSE = patworks.metrics.rmse(test.Y, testPrediction);
patworks.plot.predicted(model, cal, test);
%[text] The supplied test beers were selected systematically from extract-sorted samples measured on the same instrument, so the RMSEP confirms the model on this instrument and this range of beers, not across batches or analysers.

learnResult = struct('Name', "beerPipelineScreening", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Variables', cal.NumVariables, 'RetainedVariables', calCut.NumVariables, ...
        'ScreenedModels', screening.NumModels, 'ScreenedPipelines', screening.NumPipelines, ...
        'ParetoCount', nnz(screening.Models.IsPareto), 'SweetSpotCount', nnz(screening.Models.InSweetSpot), ...
        'OrderAMinRMSECV', min(orders.Models.RMSECV(orders.Models.Order == planA.Order(1))), ...
        'OrderBMinRMSECV', min(orders.Models.RMSECV(orders.Models.Order == planB.Order(1))), ...
        'CutFirstMinRMSECV', min(orders.Models.RMSECV(orders.Models.Order == planCut.Order(1))), ...
        'BoundaryMaxDiff', edgeDifference, 'InteriorMaxDiff', interiorDifference, ...
        'MinRMSECVModelID', screening.MinRMSECVModelID, 'MinRMSECVLVs', lowest.NumComponents, ...
        'MinRMSECVRatio', lowest.Ratio, 'SelectedModelID', chosenID, ...
        'SelectedComponents', chosen.NumComponents, 'SelectedVariables', chosen.NumVariables, ...
        'SelectedRMSEC', chosen.RMSEC, 'SelectedRMSECV', chosen.RMSECV, 'SelectedRatio', chosen.Ratio, ...
        'RMSECParityDelta', rmsecDelta, 'RMSECVParityDelta', rmsecvDelta, ...
        'HighConsensusChannels', nnz(consensus), 'TestRMSE', testRMSE));
%%
%[text] ## Recap
%[text] - Steps that learn from data (VSN and EMSC references, scaling, VIP or selectivity-ratio selection) are refitted inside each training fold, so no screened pipeline sees its own validation samples.
%[text] - The order of steps matters: a Savitzky-Golay filter applied after cutting an interval uses one-sided fits at its edges, and SNV or VSN applied before cutting normalise with channels that are later discarded.
%[text] - The lowest RMSECV of a large screen is optimistic; the sweet spot also requires an RMSECV/RMSEC ratio near 1 and, by default, prefers the model with the fewest latent variables among those close to the best.
%[text] - `screenPLS` stores choices rather than fitted pipelines; `reconstructScreenedPipeline` rebuilds the chosen model exactly, and the test set is predicted once without feeding back into the screen.
%%
%[text] ## Try this
%[text] - Rerun section 3 with `Mode="random", NumPipelines=120, Seed=7702` and compare the cloud with the full grid.
%[text] - Replace `RMSECVTolerance=0.32` with `RMSECVTolerance="1se"`: the limit becomes one standard error of the fold RMSEs of the best model. Compare `screening.Thresholds` and the chosen model.
%[text] - Leave out combinations you would never deploy, e.g. `Exclude=@(c) c.Scatter == "None" && c.Scaling == "AutoScale"`, or call `screeningPlan(stages)` first to see how many pipelines a grid has.
%[text] - Put the intervals before the scatter stage in section 3 (order B from section 2) and see whether EMSC and VSN still help inside 58-channel windows.
%[text] - The minimum RMSECV of a screen is biased low. Wrap the screen in `patworks.modelSelection.nestedValidate` to estimate the error of the whole screening rule.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
