%beerPLSCalibration - Select PLS complexity without touching test responses
%   Run section by section. Xcal, ycal, splits, search, fittedModel and
%   testPrediction remain available together with learnResult.

%% Objectives and context: calibration fit is not prediction performance
% Build a raw-spectrum-to-extract pipeline, choose its component count in
% calibration folds, and compare apparent, out-of-fold and supplied-test
% predictions. Keep the preprocessing recipe fixed before the comparison.
%
% Inspired by PLS_Toolbox dems/plsdemo.m and dems/choosecompdemo.m.
% These independent instructions use native PATworks methods. Beer data
% are credited to Lars Nørgaard and coauthors; source attribution remains
% with the bundled numeric study.

beerOriginalPath = path;
beerOriginalStream = RandStream.getGlobalStream;
beerOriginalState = beerOriginalStream.State;
beerSessionCleanup = onCleanup(@()patworks.internal.learn.restoreSession( ...
    beerOriginalPath,beerOriginalStream,beerOriginalState));
learnFigures = gobjects(0);

%% Load calibration and the already separated supplied test set
% The forty/twenty partition is part of the original study. Test rows
% were selected systematically after response sorting; do not describe them
% as a randomized future production campaign. No test row enters the folds.

beerData = patworks.datasets.loadStudy("beer");
beerData = rmfield(beerData,'SourceFile');
Xcal = beerData.X; ycal = beerData.y(:);
Xtest = beerData.XTest; ytest = beerData.yTest(:);
axisValues = beerData.XAxis;
assert(isequal(size(Xcal),[40 926]) && isequal(size(Xtest),[20 926]), ...
    'learn:BeerShape','Expected the supplied beer partition.');
disp(table(40,20,size(Xcal,2),min(ycal),max(ycal), ...
    VariableNames={'CalibrationRows','TestRows','SpectralVariables','MinExtract','MaxExtract'}))

%% Explore only calibration spectra and response distribution
% Spectral colors encode extract continuously. This preview motivates the
% fixed SG smoother and mean centering; it is not a search over recipes.
% Scaling every variable to unit variance would pose a different model.

beerColors = patworks.plotting.internal.colorMap('viridis');
beerCategories = patworks.plotting.internal.colorMap('tab10');
learnFigures(end+1) = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Visible="on",Name="Beer: calibration context",Color="white", ...
    Units="pixels",Position=[80 90 1500 580]);
beerLayout = tiledlayout(learnFigures(end),1,2,TileSpacing="compact");
beerAx = nexttile(beerLayout);
beerSpectraPlot = patworks.plotting.SpectraPlot(axisValues,Xcal, ...
    ColorBy=ycal,ColorMode="continuous",Colormap=beerColors, ...
    ColorbarLabel="Calibration extract (supplied units)");
beerSpectraPlot.render(beerAx,Title="Forty calibration spectra", ...
    XLabel="Supplied spectral coordinate",YLabel="Intensity",LineWidth=.8);
beerAx = nexttile(beerLayout);
histogram(beerAx,ycal,8,FaceColor=beerCategories(1,:));
xlabel(beerAx,'Calibration extract (supplied units)'); ylabel(beerAx,'Samples');
title(beerAx,'Response support available for training'); grid(beerAx,'on');

%% Define an unfitted preprocessing factory and five calibration folds
% The factory is called inside each training fold, so centering never sees
% its validation rows. Keep the fitted value returned by fit: templates
% are immutable values. SG uses eleven channels and a quadratic polynomial;
% this is smoothing, not a derivative, and channel spacing matters.

preprocessingFactory = @(~)patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
    patworks.preprocessing.StandardScaler(WithStd=false)});
splits = patworks.modelSelection.makeSplits(40,NumFolds=5,Seed=7201);
componentCandidates = 1:6;

%% Select complexity using a shared native PLS component path
% Each fold fits its preprocessing once and the largest PLS path once.
% Leading-component predictions are shared across candidate counts. This
% avoids repeating the same work, while preserving fold-local learning.
% The minimum over six CV scores is optimistic as an estimate of the whole
% selection procedure; nested validation addresses that separate question.

search = patworks.modelSelection.plsPathSearch(preprocessingFactory,struct(), ...
    componentCandidates,Xcal,ycal,Splits=splits, ...
    ModelOptions=struct('Scale',false),Scoring="rmse",NJobs=1, ...
    ErrorAction="error",Refit=true);
fittedModel = search.BestEstimator;
oofPrediction = search.BestCV.OutOfFoldPredictions;
calibrationPrediction = fittedModel.predict(Xcal);
disp(search.Results(:,{'NumComponents','MeanScore','Rank','Status'}))

%% Apply the fitted selected pipeline to the test set once
% The winner has been refitted on all forty calibration rows. Its prefix
% transforms raw test spectra without relearning. Do not revise settings
% after seeing this final assessment, or it becomes another tuning set.
% Bias is mean(predicted-observed); RMSE remains in supplied response units.

testPrediction = fittedModel.predict(Xtest);
apparentRMSE = patworks.metrics.rmse(ycal,calibrationPrediction);
pooledOOFRMSE = patworks.metrics.rmse(ycal,oofPrediction);
testRMSE = patworks.metrics.rmse(ytest,testPrediction);
testBias = mean(testPrediction-ytest);
testR2 = patworks.metrics.r2(ytest,testPrediction);
beerAssessment = table(["Apparent calibration";"Pooled out-of-fold";"Supplied test"], ...
    [apparentRMSE;pooledOOFRMSE;testRMSE], ...
    VariableNames={'Assessment','RMSE_ResponseUnits'});
disp(beerAssessment)

%% Read the validation curve and predicted-versus-observed plots together
% Mean fold RMSE averages five square roots; pooled OOF RMSE takes one
% square root over all forty residuals. They need not be numerically equal.
% The line of identity is a reference, not a regression fitted to test rows.

learnFigures(end+1) = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Visible="on",Name="Beer: complexity and prediction",Color="white", ...
    Units="pixels",Position=[110 120 1700 620]);
beerValidationLayout = tiledlayout(learnFigures(end),1,3,TileSpacing="compact");
beerAx = nexttile(beerValidationLayout);
plot(beerAx,search.Results.NumComponents,search.Results.MeanScore,'-o', ...
    Color=beerCategories(1,:),LineWidth=1.5); hold(beerAx,'on');
plot(beerAx,search.BestNumComponents,search.BestScore,'p',MarkerSize=14, ...
    MarkerFaceColor=beerCategories(2,:),MarkerEdgeColor='black');
xlabel(beerAx,'PLS components'); ylabel(beerAx,'Mean calibration fold RMSE');
title(beerAx,'Choose complexity inside calibration'); grid(beerAx,'on');
beerAx = nexttile(beerValidationLayout);
beerOOFPlot = patworks.plotting.PredictedVsActualPlot(ycal,oofPrediction, ...
    ColorBy=ycal,ColorMode="continuous",Colormap=beerColors, ...
    ColorbarLabel="Observed extract (supplied units)");
beerOOFPlot.render(beerAx,Title="Calibration OOF: selected complexity", ...
    XLabel="Observed extract",YLabel="Out-of-fold prediction");
beerAx = nexttile(beerValidationLayout);
beerTestPlot = patworks.plotting.PredictedVsActualPlot(ytest,testPrediction, ...
    ColorBy=ytest,ColorMode="continuous",Colormap=beerColors, ...
    ColorbarLabel="Observed extract (supplied units)");
beerTestPlot.render(beerAx,Title="Fitted model: supplied test", ...
    XLabel="Observed extract",YLabel="Predicted extract");

%% Interpret and retain a reproducible calibration record
% A high R-squared can coexist with unacceptable error for an application.
% Inspect absolute errors, bias, concentration support and future batches.
% These forty rows cannot validate all acquisition and matrix variations.
% Keep fittedModel together with axisValues and the fitted recipe.

patworks.internal.learn.styleFigures(learnFigures);
clear beerSessionCleanup
beerRNGPreserved = isequal(RandStream.getGlobalStream,beerOriginalStream) && ...
    isequal(beerOriginalStream.State,beerOriginalState);
assert(beerRNGPreserved,'learn:BeerRNG','The caller random stream must be preserved.');
learnResult = struct('Name',"beerPLSCalibration",'Status',"passed", ...
    'Metrics',struct('CalibrationRows',40,'TestRows',20,'Variables',size(Xcal,2), ...
    'Folds',5,'CandidateCounts',numel(componentCandidates), ...
    'SelectedComponents',search.BestNumComponents,'MeanFoldRMSE',search.BestScore, ...
    'ApparentRMSE',apparentRMSE,'PooledOOFRMSE',pooledOOFRMSE, ...
    'TestRMSE',testRMSE,'TestBias',testBias,'TestR2',testR2, ...
    'PLSFitCalls',search.Work.PLSFitCalls,'RNGPreserved',beerRNGPreserved), ...
    'Figures',learnFigures);
disp(learnResult.Metrics)

%% Exercises: strengthen validation rather than polish the test score
% 1. Plot test residuals against observed extract and spectral Q. State
%    which plot could reveal extrapolation and which reveals spectral novelty.
% 2. Use nestedValidate around the complete component search and compare its
%    outer estimate with the selected minimum CV score. Keep test rows out.
% 3. Prespecify a new recipe comparison and a new outer validation design.
% 4. Define an application-specific acceptable error before new measurements.
