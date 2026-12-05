%beerBootstrapUncertainty - Contrast bootstrap bands, resampling units and JaB+ intervals
%   Run the sections in order. Calibration search results, bootstrap
%   summaries, simultaneous sup-t bands, JaB+ bounds and learnResult remain.

%% Objectives and context: separate parameter bands, resampling units and predictive bounds
% Quantify parameter and predictive uncertainty on the forty beer NIR
% calibration spectra without sacrificing rows to a separate calibration
% split. Compare pointwise BCa intervals against zero-extra-fit studentized
% simultaneous sup-t bands across 926 wavelengths, match resampling modes
% (case, wild Mammen and moving-block) to physical dependence and assay
% noise, and compute locally adaptive 95% QueryX Jackknife+-after-Bootstrap
% (JaB+) prediction intervals on the twenty supplied test beers.
%
% Inspired by PLS_Toolbox dems/ensembledemo.m and University of Copenhagen
% (KU) Chemometrics / Rasmus Bro group bootstrap conventions. Beer NIR
% measurements are credited to Lars Nørgaard and coauthors and bundled as
% an attributed numeric study.

beerBootOriginalPath = path;
beerBootOriginalStream = RandStream.getGlobalStream;
beerBootOriginalState = beerBootOriginalStream.State;
beerBootCleanup = onCleanup(@()patworks.internal.learn.restoreSession( ...
    beerBootOriginalPath,beerBootOriginalStream,beerBootOriginalState));
learnFigures = gobjects(0);

%% Load the forty calibration beers and keep the twenty test beers untouched
% The supplied twenty-row test block remains strictly outside component
% selection and every bootstrap or jackknife refit. Because the historical
% beer split was selected systematically after sorting extract, observed
% holdout coverage illustrates the calculation rather than certifying
% future-lot exchangeability.

beerData = patworks.datasets.loadStudy("beer");
beerData = rmfield(beerData,'SourceFile');
Xcal = beerData.X; ycal = beerData.y(:);
Xtest = beerData.XTest; ytest = beerData.yTest(:);
axisValues = beerData.XAxis;
beerMeta = struct('XAxis',axisValues,'XAxisUnits',"Wavelength (nm)");
assert(isequal(size(Xcal),[40 926]) && isequal(size(Xtest),[20 926]), ...
    'learn:BeerShape','Expected the supplied 40/20 beer partition.');

%% Choose PLS complexity inside the forty calibration rows only
% Fit Savitzky-Golay smoothing and mean-centering fresh inside five-fold
% calibration cross-validation across one through five latent variables.
% Fixing the selected complexity before bootstrapping keeps parameter bands
% conditional on one transparent pipeline specification.

preprocessingFactory = @(~)patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
    patworks.preprocessing.StandardScaler(WithStd=false)});
calSplits = patworks.modelSelection.makeSplits(size(Xcal,1),NumFolds=5,Seed=7601);
calSearch = patworks.modelSelection.plsPathSearch(preprocessingFactory, ...
    struct(),1:5,Xcal,ycal,Splits=calSplits,ModelOptions=struct('Scale',false), ...
    Scoring="rmse",NJobs=1,ErrorAction="error",Refit=true);
selectedComponents = calSearch.BestNumComponents;
disp(calSearch.Results(:,{'NumComponents','MeanScore','Rank'}))

%% Fit BCa bootstrap replicates, simultaneous sup-t bands and QueryX JaB+ bounds
% Supply an unfitted Pipeline template so every reference, bootstrap and
% delete-one jackknife draw recalibrates smoothing, centering and IKPLS.
% Passing QueryX=Xtest collects out-of-bag calibration residuals alongside
% replicate test predictions to form finite-sample 95% Jackknife+-after-Bootstrap
% intervals while retaining all forty calibration beers for training.

plsTemplate = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
    patworks.preprocessing.StandardScaler(WithStd=false), ...
    patworks.regression.PLS(NumComponents=selectedComponents,Scale=false)});
[bootCase,fittedModel] = patworks.modelSelection.bootstrapPLS(plsTemplate, ...
    Xcal,ycal,NumBootstraps=80,Confidence=.95,Method="bca", ...
    QueryX=Xtest,RandomState=7602,Metadata=beerMeta,NJobs=1);
regBlock = bootCase.RegressionCoefficients;
jabPrediction = bootCase.QueryPrediction;
testPrediction = jabPrediction.Nominal;
jabHits = ytest >= jabPrediction.Lower & ytest <= jabPrediction.Upper;
observedJaBCoverage = mean(jabHits);
meanJaBWidth = mean(jabPrediction.Upper - jabPrediction.Lower);
testRMSE = patworks.metrics.rmse(ytest,testPrediction);
pointwiseNonzeroChannels = nnz(regBlock.Lower(:,1) > 0 | regBlock.Upper(:,1) < 0);
simultaneousNonzeroChannels = nnz(regBlock.SimultaneousLower(:,1) > 0 | ...
    regBlock.SimultaneousUpper(:,1) < 0);
fprintf('Selected LVs: %d | sup-t critical value: %.2f | 95%% JaB+ test hits: %d/20.\n', ...
    selectedComponents,regBlock.SimultaneousCriticalValue(1),nnz(jabHits));

%% Compare wild Mammen and moving-block resampling on the same recipe
% Case resampling draws rows with replacement. Wild Mammen resampling keeps
% spectral rows fixed and multiplies calibration residuals by two-point
% skewness-preserving weights for heteroscedastic reference errors.
% Moving-block resampling draws contiguous four-row blocks for serially
% correlated process runs; here it illustrates block mechanics only because
% the bundled beer rows are ordered by extract rather than time.

bootWild = patworks.modelSelection.bootstrapPLS(plsTemplate,Xcal,ycal, ...
    NumBootstraps=80,Confidence=.95,Method="percentile", ...
    Resample="wild-mammen",RandomState=7603,Metadata=beerMeta,NJobs=1);
bootBlock = patworks.modelSelection.bootstrapPLS(plsTemplate,Xcal,ycal, ...
    NumBootstraps=80,Confidence=.95,Method="bc", ...
    Resample="moving-block",BlockLength=4,RandomState=7604,Metadata=beerMeta,NJobs=1);

%% Screen VIP scores with simultaneous sup-t bands via plotBootstrapCI
% Pointwise 95% bands test each of the 926 wavelengths in isolation.
% Setting BandType="simultaneous" uses the studentized supremum-t quantile
% so filled markers identify wavelengths whose simultaneous lower bound
% exceeds the VIP = 1 threshold without extra model refits.

learnFigures(end+1) = patworks.internal.learn.newFigure( ...
    'Beer: simultaneous sup-t VIP screening',[80 80 1520 620]);
vipHandles = patworks.plotting.plotBootstrapCI(bootCase,"vip",1, ...
    BandType="simultaneous",Figure=learnFigures(end));

%% Contrast pointwise vs simultaneous bands, resampling SEs and 95% JaB+ intervals
% Unlike split-conformal calibration on a 30/10 partition—where 95%
% coverage is unbounded because ceil((10+1)*0.95) = 11 exceeds m = 10—
% Jackknife+-after-Bootstrap uses all forty calibration rows and produces
% finite, locally adaptive 95% intervals for every test spectrum.

beerViridis = patworks.plotting.internal.colorMap('viridis');
beerTab10 = patworks.plotting.internal.colorMap('tab10');
learnFigures(end+1) = patworks.internal.learn.newFigure( ...
    'Beer: bootstrap bands, resampling regimes and 95% JaB+ intervals',[90 90 1560 960]);
beerBootLayout = tiledlayout(learnFigures(end),2,2,TileSpacing="compact",Padding="compact");

beerBootAx = nexttile(beerBootLayout); hold(beerBootAx,'on');
axisRow = reshape(axisValues,1,[]);
fill(beerBootAx,[axisRow fliplr(axisRow)], ...
    [regBlock.SimultaneousLower(:,1).' fliplr(regBlock.SimultaneousUpper(:,1).')], ...
    beerTab10(2,:),'FaceAlpha',.20,'EdgeColor','none','DisplayName','95% Simultaneous sup-t');
fill(beerBootAx,[axisRow fliplr(axisRow)], ...
    [regBlock.Lower(:,1).' fliplr(regBlock.Upper(:,1).')], ...
    beerTab10(1,:),'FaceAlpha',.32,'EdgeColor','none','DisplayName','95% Pointwise BCa');
plot(beerBootAx,axisValues,regBlock.Original(:,1),'Color',beerTab10(1,:), ...
    'LineWidth',1.5,'DisplayName','PLS coefficient');
yline(beerBootAx,0,':',Color=[.35 .35 .35],HandleVisibility="off");
xlabel(beerBootAx,'Wavelength (nm)'); ylabel(beerBootAx,'Regression coefficient');
title(beerBootAx,sprintf('Nonzero channels: %d pointwise vs %d sup-t', ...
    pointwiseNonzeroChannels,simultaneousNonzeroChannels));
legend(beerBootAx,'Location','northwest'); grid(beerBootAx,'on');

beerBootAx = nexttile(beerBootLayout); hold(beerBootAx,'on');
plot(beerBootAx,axisValues,regBlock.StandardDeviation(:,1), ...
    Color=beerTab10(1,:),LineWidth=1.5,DisplayName='Case BCa');
plot(beerBootAx,axisValues,bootWild.RegressionCoefficients.StandardDeviation(:,1), ...
    Color=beerTab10(5,:),LineWidth=1.5,DisplayName='Wild Mammen');
plot(beerBootAx,axisValues,bootBlock.RegressionCoefficients.StandardDeviation(:,1), ...
    '--',Color=beerTab10(3,:),LineWidth=1.5,DisplayName='Moving-block (L = 4)');
xlabel(beerBootAx,'Wavelength (nm)'); ylabel(beerBootAx,'Bootstrap coefficient SD');
title(beerBootAx,'Resampling assumptions change channel SE');
legend(beerBootAx,'Location','northwest'); grid(beerBootAx,'on');

beerBootAx = nexttile(beerBootLayout);
errorbar(beerBootAx,ytest,testPrediction,testPrediction-jabPrediction.Lower, ...
    jabPrediction.Upper-testPrediction,'.',Color=[.55 .55 .55],LineWidth=1);
hold(beerBootAx,'on');
beerJaBPlot = patworks.plotting.PredictedVsActualPlot(ytest,testPrediction, ...
    ColorBy=ytest,ColorMode="continuous",Colormap=beerViridis, ...
    ColorbarLabel="Observed extract (% Plato)");
beerJaBPlot.render(beerBootAx,Title="All 40 cal rows + finite 95% JaB+ intervals", ...
    XLabel="Observed extract",YLabel="Predicted extract and 95% JaB+");

beerBootAx = nexttile(beerBootLayout); hold(beerBootAx,'on');
halfWidths = .5*(jabPrediction.Upper - jabPrediction.Lower);
absErrors = abs(ytest - testPrediction);
beerBootBars = bar(beerBootAx,1:20,absErrors,FaceColor='flat');
beerBootBars.CData = repmat(beerTab10(3,:),20,1);
beerBootBars.CData(~jabHits,:) = repmat(beerTab10(4,:),nnz(~jabHits),1);
plot(beerBootAx,1:20,halfWidths,'-o',Color=beerTab10(1,:),LineWidth=1.5, ...
    DisplayName='Local JaB+ half-width');
xlabel(beerBootAx,'Row within supplied test block');
ylabel(beerBootAx,'Absolute error and local half-width');
title(beerBootAx,sprintf('Observed 95%% JaB+ hits: %d/20 (OOB RMSE %.3g)', ...
    nnz(jabHits),bootCase.OOBPrediction.RMSE));
grid(beerBootAx,'on');

%% Interpret assumptions, limitations and retain the lesson record
% Bootstrap bands remain conditional on the selected three-step pipeline and
% component count; they do not account for prior hyperparameter search.
% Simultaneous sup-t bands control family-wise fluctuations across the 926
% channels of the fixed model, while QueryX Jackknife+-after-Bootstrap
% requires exchangeable training and query units (use Resample="groups"
% when replicate scans belong to physical specimens or batches).

patworks.internal.learn.styleFigures(learnFigures);
clear beerBootCleanup
beerBootRNGPreserved = isequal(RandStream.getGlobalStream,beerBootOriginalStream) && ...
    isequal(beerBootOriginalStream.State,beerBootOriginalState);
assert(beerBootRNGPreserved,'learn:BeerBootRNG', ...
    'The caller random stream must be preserved.');
learnResult = struct('Name',"beerBootstrapUncertainty",'Status',"passed", ...
    'Metrics',struct('CalibrationRows',40,'TestRows',20,'Variables',size(Xcal,2), ...
    'SelectedComponents',selectedComponents,'NumBootstraps',bootCase.NumBootstraps, ...
    'CaseValidFits',bootCase.NumValid,'WildValidFits',bootWild.NumValid, ...
    'BlockValidFits',bootBlock.NumValid, ...
    'SimultaneousCriticalValue',regBlock.SimultaneousCriticalValue(1), ...
    'PointwiseNonzeroChannels',pointwiseNonzeroChannels, ...
    'SimultaneousNonzeroChannels',simultaneousNonzeroChannels, ...
    'OOBRMSE',bootCase.OOBPrediction.RMSE,'TestRMSE',testRMSE, ...
    'NominalCoverage',.95,'ObservedJaBCoverage',observedJaBCoverage, ...
    'MeanJaBWidth',meanJaBWidth,'ExchangeabilityEstablished',false, ...
    'RNGPreserved',beerBootRNGPreserved),'Figures',learnFigures);
disp(learnResult.Metrics)

%% Exercises: challenge multiplicity, resampling units and finite-sample coverage
% 1. Replot bootCase VIP with BandType="pointwise" and compare how many
%    channels exceed VIP = 1 at the lower bound versus BandType="simultaneous".
% 2. Compare Coverage=.90 in bootstrapPLS(...,QueryX=Xtest) on all forty
%    calibration beers against the 30/10 split-conformal width in
%    beerPredictionIntervals.
% 3. When replicate scans belong to vials or batches, supply Resample="groups"
%    and Groups=specimenIDs so bootstrap, jackknife and OOB splits stay intact.
% 4. Increase NumBootstraps to 500 with NJobs="auto" and verify that
%    RandomState=7602 reproduces identical results regardless of worker count.
