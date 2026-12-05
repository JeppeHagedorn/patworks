%beerPreprocessing - Compare spectral corrections without leaking test data
%   Run the sections in order. The script leaves the data, fitted reference
%   corrections, selected pipeline and learnResult in the workspace.

%% Objectives and context: a correction changes the analytical question
% Compare SNV, Savitzky-Golay smoothing, EMSC and Whittaker smoothing on
% beer spectra. Distinguish an attractive spectral plot from evidence that
% a correction improves prediction. Learn a reference on calibration rows
% only, then reuse it for new samples.
%
% Inspired by PLS_Toolbox dems/snvdemo.m, dems/savgoldemo.m,
% dems/emscorrdemo.m and dems/wsmoothdemo.m. This is an independent lesson
% using the PATworks APIs, not a translation of vendor demonstration code.
% Beer measurements: Lars Nørgaard and coauthors. The bundled numeric study
% retains the original calibration/test split and its source attribution.

beerOriginalPath = path;
beerOriginalStream = RandStream.getGlobalStream;
beerOriginalState = beerOriginalStream.State;
beerSessionCleanup = onCleanup(@()patworks.internal.learn.restoreSession( ...
    beerOriginalPath,beerOriginalStream,beerOriginalState));
learnFigures = gobjects(0);

%% Load the public beer study and honor its calibration/test split
% Forty calibration spectra and twenty separate test spectra have 926
% variables. The published split selects test rows after sorting by
% extract; this is a supplied split, not a fresh random external campaign.
% Keep the supplied axis without assuming additional measurement units.

beerData = patworks.datasets.loadStudy("beer");
beerData = rmfield(beerData,'SourceFile');
Xcal = beerData.X; ycal = beerData.y(:);
Xtest = beerData.XTest; ytest = beerData.yTest(:);
axisValues = beerData.XAxis;
assert(isequal(size(Xcal),[40 926]) && isequal(size(Xtest),[20 926]), ...
    'learn:BeerShape','Expected the supplied 40/20 beer partition.');
fprintf('Calibration: %d spectra; reserved test: %d; variables: %d.\n', ...
    size(Xcal,1),size(Xtest,1),size(Xcal,2));

%% Explore calibration spectra before choosing a recipe
% Continuous color represents the observed calibration extract. A smooth
% response gradient can coexist with scatter, baseline or overlapping
% chemistry. It does not establish that any wavelength is causally specific.

beerColors = patworks.plotting.internal.colorMap('viridis');
beerCategories = patworks.plotting.internal.colorMap('tab10');
learnFigures(end+1) = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Visible="on",Name="Beer: what preprocessing changes", ...
    Color="white",Units="pixels",Position=[70 70 1600 920]);
beerLayout = tiledlayout(learnFigures(end),2,3,TileSpacing="compact",Padding="compact");
beerAx = nexttile(beerLayout);
beerRawPlot = patworks.plotting.SpectraPlot(axisValues,Xcal, ...
    ColorBy=ycal,ColorMode="continuous",Colormap=beerColors, ...
    ColorbarLabel="Calibration extract (supplied units)");
beerRawPlot.render(beerAx,Title="Raw calibration spectra", ...
    XLabel="Supplied spectral coordinate",YLabel="Intensity",LineWidth=.8);

%% Fit four preview corrections using calibration spectra only
% SNV centers and scales each row; absolute intensity information changes.
% SG fits local polynomials and preserves broad structure at this window.
% EMSC learns a mean reference plus a quadratic baseline model. Whittaker
% balances fidelity and a second-difference penalty; Lambda depends on
% channel spacing. These previews are not reused inside validation folds.

preprocessingModels = { ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
    patworks.preprocessing.EMSC(Order=2), ...
    patworks.preprocessing.WhittakerFilter(Lambda=1e3,NJobs=1)};
beerMethodNames = ["SNV","Savitzky-Golay: 11 channels","EMSC: order 2", ...
    "Whittaker: lambda 1000"];
processedCalibration = cell(1,4);
for beerMethodIndex = 1:4
    [processedCalibration{beerMethodIndex},preprocessingModels{beerMethodIndex}] = ...
        preprocessingModels{beerMethodIndex}.fitTransform(Xcal);
    beerAx = nexttile(beerLayout);
    beerProcessedPlot = patworks.plotting.SpectraPlot(axisValues, ...
        processedCalibration{beerMethodIndex},ColorBy=ycal, ...
        ColorMode="continuous",Colormap=beerColors, ...
        ColorbarLabel="Calibration extract (supplied units)");
    beerProcessedPlot.render(beerAx,Title=beerMethodNames(beerMethodIndex), ...
        XLabel="Supplied spectral coordinate",YLabel="Corrected intensity",LineWidth=.8);
end

%% Check what reusing the calibration EMSC reference means
% Application may fit nuisance coefficients within each new spectrum, but
% must not relearn the common reference from the new batch. An intentionally
% shifted calibration-row copy below is a numerical contract check. It
% keeps the twenty supplied test rows reserved until the final assessment.

referenceBeforePrediction = preprocessingModels{3}.ReferenceSpectrum;
beerShiftedPreview = preprocessingModels{3}.transform(Xcal(1:3,:)+0.2);
referenceAfterPrediction = preprocessingModels{3}.ReferenceSpectrum;
assert(isequal(referenceBeforePrediction,referenceAfterPrediction), ...
    'learn:BeerReferenceChanged','Transform must not learn from a new batch.');
assert(all(isfinite(beerShiftedPreview),'all'), ...
    'learn:BeerNonfiniteCorrection','The fitted correction should remain finite.');
beerAx = nexttile(beerLayout);
plot(beerAx,axisValues,mean(Xcal,1),Color=beerCategories(1,:),LineWidth=1.6);
hold(beerAx,'on');
plot(beerAx,axisValues,referenceAfterPrediction,'--',Color=beerCategories(2,:),LineWidth=1.6);
xlabel(beerAx,'Supplied spectral coordinate'); ylabel(beerAx,'Reference intensity');
title(beerAx,'EMSC reference stays equal to the calibration mean');
legend(beerAx,{'Calibration mean','Fitted EMSC reference'},Location='best'); grid(beerAx,'on');

%% Validate a small, prespecified recipe comparison inside calibration
% Compare SG plus centering with SNV, SG and centering. The other two
% previews illustrate their operators; they are not secretly added to this
% search after inspecting test errors. Each fold gets a fresh reference,
% centering and PLS fit. Use the same five seeded folds for both recipes.
% This minimum CV score is selection evidence, not an unbiased outer error.

splits = patworks.modelSelection.makeSplits(40,NumFolds=5,Seed=7101);
beerCandidates = struct('Recipe',{'SG','SNV+SG'});
search = patworks.modelSelection.plsPathSearch(@patworks.internal.learn.beerRecipe,beerCandidates, ...
    1:4,Xcal,ycal,Splits=splits,ModelOptions=struct('Scale',false), ...
    Scoring="rmse",NJobs=1,ErrorAction="error",Refit=true);
fittedModel = search.BestEstimator;
testPrediction = fittedModel.predict(Xtest);
beerTestRMSE = patworks.metrics.rmse(ytest,testPrediction);
disp(search.Results(:,{'PreprocessingCandidate','NumComponents','MeanScore','Rank'}))

%% Plot the selection evidence separately from the final test assessment
% The left panel uses calibration folds. The right panel uses the twenty
% supplied test rows after the selected recipe has been refitted to all
% forty calibration rows. Do not revise the recipe from this right panel.

learnFigures(end+1) = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Visible="on",Name="Beer: preprocessing selection and test", ...
    Color="white",Units="pixels",Position=[100 100 1500 600]);
beerValidationLayout = tiledlayout(learnFigures(end),1,2,TileSpacing="compact");
beerAx = nexttile(beerValidationLayout); hold(beerAx,'on');
for beerRecipeIndex = 1:2
    beerRows = search.Results.PreprocessingCandidate==beerRecipeIndex;
    plot(beerAx,search.Results.NumComponents(beerRows),search.Results.MeanScore(beerRows), ...
        '-o',Color=beerCategories(beerRecipeIndex,:),LineWidth=1.5);
end
xlabel(beerAx,'PLS components'); ylabel(beerAx,'Mean fold RMSE (response units)');
title(beerAx,'Recipe selection uses calibration only');
legend(beerAx,{'SG + center','SNV + SG + center'},Location='best'); grid(beerAx,'on');
beerAx = nexttile(beerValidationLayout);
beerPredictionPlot = patworks.plotting.PredictedVsActualPlot(ytest,testPrediction, ...
    ColorBy=ytest,ColorMode="continuous",Colormap=beerColors, ...
    ColorbarLabel="Observed extract (supplied units)");
beerPredictionPlot.render(beerAx,Title="Fitted winner: supplied test rows", ...
    XLabel="Observed extract (supplied units)",YLabel="Predicted extract (supplied units)");

%% Interpret and retain the observations
% There is no universally optimal spectral correction. SNV/EMSC can remove
% concentration-associated scale as well as nuisance. Smoothing changes
% resolution. Compare alternatives inside the training design and validate
% the complete choice on genuinely new samples when developing an assay.

patworks.internal.learn.styleFigures(learnFigures);
clear beerSessionCleanup
beerRNGPreserved = isequal(RandStream.getGlobalStream,beerOriginalStream) && ...
    isequal(beerOriginalStream.State,beerOriginalState);
assert(beerRNGPreserved,'learn:BeerRNG','The caller random stream must be preserved.');
learnResult = struct('Name',"beerPreprocessing",'Status',"passed", ...
    'Metrics',struct('CalibrationRows',40,'TestRows',20,'Variables',size(Xcal,2), ...
    'PreviewMethods',4,'ComparedRecipes',2,'Folds',5, ...
    'BestComponents',search.BestNumComponents,'SelectionMeanFoldRMSE',search.BestScore, ...
    'TestRMSE',beerTestRMSE,'EMSCReferencePreserved',isequal(referenceBeforePrediction,referenceAfterPrediction), ...
    'RNGPreserved',beerRNGPreserved),'Figures',learnFigures);
disp(learnResult.Metrics)

%% Exercises: design the next comparison before opening new test results
% 1. Replace the fixed SG window by three prespecified odd windows and
%    compare them in the same calibration folds. Reserve a new outer split.
% 2. Add EMSC as a fresh fold-local recipe; do not reuse its preview fit.
% 3. Investigate native patworks.preprocessing.VSN with
%    RandomState=7102. Keep it inside the factory and bound its fitting
%    settings before timing.
% 4. Explain which physical information SNV could remove from these beers.
