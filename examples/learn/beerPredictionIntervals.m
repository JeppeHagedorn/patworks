%beerPredictionIntervals - Separate point-model fitting from interval calibration
%   Run the sections in order. Proper/calibration indices, the fitted point
%   estimator, conformal scores, interval bounds and learnResult remain.

%% Objectives and context: a prediction interval needs separate calibration
% Construct split-conformal absolute-residual intervals for beer extract.
% Distinguish proper-training rows, interval-calibration rows and the supplied
% test set. Select PLS complexity without using interval-calibration or test
% responses. Explain finite-sample quantile ranks and the exchangeability
% assumption, rather than treating observed coverage as a guarantee.
%
% Inspired by PLS_Toolbox dems/ensembledemo.m and its discussion of
% predictive uncertainty. This lesson uses native SplitConformalRegressor;
% it does not reproduce all vendor ensemble or interval algorithms. Beer
% measurements are credited to Lars Nørgaard and coauthors and bundled as
% an attributed numeric study.

beerOriginalPath = path;
beerOriginalStream = RandStream.getGlobalStream;
beerOriginalState = beerOriginalStream.State;
beerSessionCleanup = onCleanup(@()patworks.internal.learn.restoreSession( ...
    beerOriginalPath,beerOriginalStream,beerOriginalState));
learnFigures = gobjects(0);

%% Load forty calibration rows and keep the twenty supplied test rows aside
% The original test sampling was systematic after sorting extract. Neither
% that design nor these twenty observations establishes exchangeability
% with future production. We use the data to illustrate the mechanics and
% explicitly report observed coverage without claiming a coverage guarantee.

beerData = patworks.datasets.loadStudy("beer");
beerData = rmfield(beerData,'SourceFile');
Xcal = beerData.X; ycal = beerData.y(:);
Xtest = beerData.XTest; ytest = beerData.yTest(:);
axisValues = beerData.XAxis;
assert(isequal(size(Xcal),[40 926]) && isequal(size(Xtest),[20 926]), ...
    'learn:BeerShape','Expected the supplied beer partition.');

%% Split the forty rows into thirty proper-training and ten calibration rows
% This seeded split happens before choosing complexity. The ten residual
% calibration responses must not fit preprocessing, latent variables or the
% component count. Calibration here means interval calibration; Xcal names
% the original forty-row block to retain the loader's terminology.

intervalSplit = patworks.modelSelection.makeSplits(40,Method="holdout", ...
    TestFraction=.25,Seed=7501);
properRows = intervalSplit.TrainIndices;
intervalCalibrationRows = intervalSplit.TestIndices;
assert(isempty(intersect(properRows,intervalCalibrationRows)), ...
    'learn:BeerIntervalOverlap','Proper and interval-calibration rows must be disjoint.');
fprintf('Proper training: %d; interval calibration: %d; supplied test: %d.\n', ...
    numel(properRows),numel(intervalCalibrationRows),numel(ytest));

%% Choose components only within the thirty proper-training rows
% A fixed SG-plus-centering recipe and one through four components keep the
% exercise small. Fresh preprocessing is fitted within each proper-training
% CV fold. Selecting components on all forty rows first would leak the ten
% interval-calibration responses into model selection.

preprocessingFactory = @(~)patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
    patworks.preprocessing.StandardScaler(WithStd=false)});
properSplits = patworks.modelSelection.makeSplits(numel(properRows), ...
    NumFolds=3,Seed=7502);
properSearch = patworks.modelSelection.plsPathSearch(preprocessingFactory, ...
    struct(),1:4,Xcal(properRows,:),ycal(properRows),Splits=properSplits, ...
    ModelOptions=struct('Scale',false),Scoring="rmse",NJobs=1, ...
    ErrorAction="error",Refit=true);
disp(properSearch.Results(:,{'NumComponents','MeanScore','Rank'}))

%% Fit a fresh selected point model and calibrate absolute residuals separately
% SplitConformalRegressor requires an unfitted estimator template. Build a
% fresh selected recipe, fit only the thirty proper-training rows, and then
% score the ten independent calibration rows. No post-calibration refit on
% all forty rows is allowed, because it would change the calibrated predictor.

pointTemplate = patworks.Pipeline({preprocessingFactory(struct()), ...
    patworks.regression.PLS( ...
    NumComponents=properSearch.BestNumComponents,Scale=false)});
conformalTemplate = patworks.regression.SplitConformalRegressor(pointTemplate, ...
    Coverage=.90,Method="marginal",Seed=7503);
conformalModel = conformalTemplate.fitCalibration( ...
    Xcal(properRows,:),ycal(properRows), ...
    Xcal(intervalCalibrationRows,:),ycal(intervalCalibrationRows));
fittedModel = conformalModel.FittedEstimator;
intervalCalibrationPrediction = conformalModel.predict(Xcal(intervalCalibrationRows,:));
calibrationResiduals = abs(ycal(intervalCalibrationRows)-intervalCalibrationPrediction);

%% Apply the fitted ninety-percent intervals to the supplied test spectra
% For m=10 calibration scores, ceil((m+1)*.90)=10: the largest absolute
% calibration residual sets the half-width. At .95 the requested rank is
% eleven and the finite-sample method correctly returns unbounded intervals.
% These are individual-response prediction intervals, not confidence bands
% for a fitted mean, nor uncertainty estimates conditional on each spectrum.

[intervalLower,intervalUpper,testPrediction,intervalInfo] = ...
    conformalModel.predictInterval(Xtest,Coverage=.90);
intervalHits = ytest>=intervalLower & ytest<=intervalUpper;
observedCoverage = mean(intervalHits);
meanIntervalWidth = mean(intervalUpper-intervalLower);
testRMSE = patworks.metrics.rmse(ytest,testPrediction);
assert(~intervalInfo.Unbounded && all(isfinite(intervalLower)) && ...
    all(isfinite(intervalUpper)),'learn:BeerFiniteIntervals', ...
    'Ninety-percent intervals with ten calibration rows should be finite.');

%% Plot proper-training selection, calibration rank and final intervals
% All displayed test errors are descriptive observations after selecting the
% workflow. Ten calibration scores yield a coarse quantile and twenty test
% rows yield coverage steps of five percentage points. Small changes in this
% split can change width considerably; do not select a seed by test coverage.

beerColors = patworks.plotting.internal.colorMap('viridis');
beerCategories = patworks.plotting.internal.colorMap('tab10');
learnFigures(end+1) = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Visible="on",Name="Beer: independently calibrated intervals", ...
    Color="white",Units="pixels",Position=[80 80 1600 1000]);
beerLayout = tiledlayout(learnFigures(end),2,2,TileSpacing="compact",Padding="compact");
beerAx = nexttile(beerLayout);
plot(beerAx,properSearch.Results.NumComponents,properSearch.Results.MeanScore, ...
    '-o',Color=beerCategories(1,:),LineWidth=1.5);
xlabel(beerAx,'PLS components'); ylabel(beerAx,'Proper-training CV RMSE');
title(beerAx,'Only thirty rows choose complexity'); grid(beerAx,'on');
beerAx = nexttile(beerLayout);
plot(beerAx,1:10,sort(calibrationResiduals),'-o', ...
    Color=beerCategories(2,:),LineWidth=1.5); hold(beerAx,'on');
xline(beerAx,intervalInfo.QuantileRank,'--',Color=beerCategories(4,:));
yline(beerAx,intervalInfo.Quantiles,'--',Color=beerCategories(4,:));
xlabel(beerAx,'Sorted interval-calibration rank'); ylabel(beerAx,'Absolute residual (response units)');
title(beerAx,'90% uses rank ten of ten'); grid(beerAx,'on');
beerAx = nexttile(beerLayout);
errorbar(beerAx,ytest,testPrediction,testPrediction-intervalLower, ...
    intervalUpper-testPrediction,'.',Color=[.55 .55 .55],LineWidth=1); hold(beerAx,'on');
beerIntervalPlot = patworks.plotting.PredictedVsActualPlot(ytest,testPrediction, ...
    ColorBy=ytest,ColorMode="continuous",Colormap=beerColors, ...
    ColorbarLabel="Observed extract (supplied units)");
beerIntervalPlot.render(beerAx,Title="Fitted point predictions and 90% intervals", ...
    XLabel="Observed extract",YLabel="Predicted extract and interval");
beerAx = nexttile(beerLayout);
beerBars = bar(beerAx,1:20,abs(ytest-testPrediction),FaceColor='flat');
beerBars.CData = repmat(beerCategories(3,:),20,1);
beerBars.CData(~intervalHits,:) = repmat(beerCategories(4,:),nnz(~intervalHits),1);
hold(beerAx,'on'); yline(beerAx,intervalInfo.Quantiles,'--',Color=beerCategories(4,:),LineWidth=1.5);
xlabel(beerAx,'Row within supplied test block'); ylabel(beerAx,'Absolute test residual');
title(beerAx,sprintf('Observed coverage: %d/20, an illustration',nnz(intervalHits)));
grid(beerAx,'on');

%% Interpret and retain the fitted calibration record
% Formal split-conformal marginal coverage requires exchangeable calibration
% and future units and an independently fixed point predictor. The workflow
% enforces disjoint learning roles; it cannot establish those sampling
% assumptions for this historical, response-sorted vendor split. A narrow
% interval and high coverage on twenty rows do not prove robustness to a
% different instrument, concentration domain or matrix composition.

patworks.internal.learn.styleFigures(learnFigures);
clear beerSessionCleanup
beerRNGPreserved = isequal(RandStream.getGlobalStream,beerOriginalStream) && ...
    isequal(beerOriginalStream.State,beerOriginalState);
assert(beerRNGPreserved,'learn:BeerRNG','The caller random stream must be preserved.');
learnResult = struct('Name',"beerPredictionIntervals",'Status',"passed", ...
    'Metrics',struct('CalibrationRows',40,'TestRows',20,'Variables',size(Xcal,2), ...
    'ProperTrainingRows',numel(properRows),'IntervalCalibrationRows',numel(intervalCalibrationRows), ...
    'SelectedComponents',properSearch.BestNumComponents,'NominalCoverage',.90, ...
    'QuantileRank',intervalInfo.QuantileRank,'ObservedTestCoverage',observedCoverage, ...
    'MeanIntervalWidth',meanIntervalWidth,'TestRMSE',testRMSE, ...
    'ExchangeabilityEstablished',false,'RefitAfterIntervalCalibration',false, ...
    'RNGPreserved',beerRNGPreserved),'Figures',learnFigures);
disp(learnResult.Metrics)

%% Exercises: examine assumptions before demanding narrower intervals
% 1. Ask predictInterval for Coverage=.95 and inspect Unbounded and rank.
%    Explain why clipping infinity would misstate the finite-sample method.
% 2. Plan more independent calibration samples before new data collection.
% 3. Prespecify several proper/calibration splits and report variability;
%    do not choose the split with the most attractive supplied-test result.
% 4. For batches or replicates, define exchangeable groups and calibrate
%    group-max scores rather than assuming individual rows are independent.
% 5. Open beerBootstrapUncertainty to compare this 30/10 split-conformal
%    construction with patworks.modelSelection.bootstrapPLS(...,QueryX=Xtest),
%    which retains all forty calibration rows and produces finite, locally
%    adaptive 95% Jackknife+-after-Bootstrap intervals.
