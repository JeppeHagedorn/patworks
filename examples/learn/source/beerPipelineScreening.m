%beerPipelineScreening - Screen preprocessing and variable-selection pipelines without leakage
%   Run the sections in order. The < 2.5 AU calibration window, stage-order
%   comparison, screened Pareto ratio cloud, standalone pipeline parity
%   check, external test evaluation and learnResult remain in the workspace.

%% Objectives and context: screen combinatorial recipes inside calibration folds
% Combinatorial screening sweeps smoothing/derivatives, row-wise scatter
% corrections, column scaling and wavelength selection across latent-variable
% paths. Because empirical scatter references (VSN, EMSC), scaling statistics
% and supervised selectors (VIP, Selectivity Ratio) depend on calibration rows
% or responses, evaluating thousands of pipelines without data leakage requires
% fold-isolated prefix subtrees (screenPLS).
%
% Objectives: apply a calibration-only < 2.5 AU linear absorbance cutoff on the
% forty beer NIR spectra, explain why SavGol -> Cut iPLS vs Cut iPLS -> Local
% SNV/VSN stage ordering changes physical spectra, read the Barry Wise / Diviner
% overfit-ratio cloud (RMSECV / RMSEC vs RMSECV) to pick a parsimonious lower-LV
% sweet-spot neighbor, and reconstruct any ModelID standalone via
% reconstructScreenedPipeline with machine-precision parity (<= 1e-13) before a
% single-shot check on the twenty untouched test beers.
%
% Inspired by PLS_Toolbox dems/plsdemo.m, dems/iplsdemo.m and dems/crossvaldemo.m,
% alongside Barry Wise / Diviner overfit-ratio screening conventions. Beer NIR
% measurements are credited to Lars Nørgaard and coauthors and bundled as an
% attributed numeric study.

beerScreenOriginalPath = path;
beerScreenOriginalStream = RandStream.getGlobalStream;
beerScreenOriginalState = beerScreenOriginalStream.State;
beerScreenCleanup = onCleanup(@()patworks.internal.learn.restoreSession( ...
    beerScreenOriginalPath,beerScreenOriginalStream,beerScreenOriginalState));
learnFigures = gobjects(0);

%% Load the forty calibration beers and apply the < 2.5 AU detector cutoff
% Above 1326 nm, strong O-H water absorption drives beer transmission cells
% above 2.5 AU into detector non-linearity and stray-light noise. Compute the
% < 2.5 AU channel mask strictly from the forty calibration rows so the twenty
% external test rows never influence which 464 channels (400 to 1326 nm) enter
% screening. Retain the full 40x926 and 20x926 arrays in the workspace.

beerData = patworks.datasets.loadStudy("beer");
beerData = rmfield(beerData,'SourceFile');
Xcal = beerData.X; ycal = beerData.y(:);
Xtest = beerData.XTest; ytest = beerData.yTest(:);
axisValues = beerData.XAxis;
assert(isequal(size(Xcal),[40 926]) && isequal(size(Xtest),[20 926]), ...
    'learn:BeerShape','Expected the supplied 40/20 beer partition.');

keepMask = all(Xcal < 2.5,1);
XcalCut = Xcal(:,keepMask);
XtestCut = Xtest(:,keepMask);
axisCut = axisValues(keepMask);
fullMeta = struct('XAxis',axisValues,'XAxisUnits',"Wavelength (nm)");
cutMeta = struct('XAxis',axisCut,'XAxisUnits',"Wavelength (nm)");
splits = patworks.modelSelection.makeSplits(size(XcalCut,1),Method="venetian",NumFolds=5);
fprintf('Retained %d / %d channels (< 2.5 AU, %.0f to %.0f nm) from calibration only.\n', ...
    numel(axisCut),numel(axisValues),min(axisCut),max(axisCut));

%% Compare Order A vs Order B: boundary transients vs local scatter references
% Pipeline stage order is a physical decision, not a cosmetic permutation:
%   - SavGol before Cut iPLS protects narrow window edges from polynomial
%     boundary transients. Cutting a 58-channel iPLS window before a 21-point
%     Savitzky-Golay filter forces 10 channels on each edge (20/58 channels)
%     to rely on one-sided boundary polynomials rather than interior data.
%   - Local SNV/VSN after Cut iPLS computes each row's scatter reference from
%     the local NIR window rather than the global 400-1326 nm span. In beer,
%     400-700 nm is dominated by visible colour (pale pilsner vs dark stout),
%     so Global SNV/VSN before cutting contaminates NIR extract bands with
%     colour variance. Placing SavGol first and Local SNV/VSN after Cut iPLS
%     achieves both boundary protection and an uncorrupted local reference.

iplsSteps = patworks.modelSelection.intervalSteps( ...
    numel(axisCut),Width=58,Step=58,Metadata=cutMeta);
sgOrderPair = { ...
    patworks.preprocessing.SavGol(Window=21,PolyOrder=2,Derivative=0), ...
    patworks.preprocessing.SavGol(Window=21,PolyOrder=2,Derivative=1)};
vsnStep = patworks.preprocessing.VSN( ...
    NumCouples=15,NumIterations=8,RandomState=7701,NJobs=1);
scatterPair = {patworks.preprocessing.SNV(),vsnStep};
mcOnly = {patworks.preprocessing.MeanCenter()};

orderAScreen = patworks.modelSelection.screenPLS( ...
    {sgOrderPair,scatterPair,iplsSteps,mcOnly},1:4,XcalCut,ycal, ...
    Splits=splits,Metadata=cutMeta,ErrorAction="error",NJobs=1);
orderBScreen = patworks.modelSelection.screenPLS( ...
    {sgOrderPair,iplsSteps,scatterPair,mcOnly},1:4,XcalCut,ycal, ...
    Splits=splits,Metadata=cutMeta,ErrorAction="error",NJobs=1);
cutFirstScreen = patworks.modelSelection.screenPLS( ...
    {iplsSteps,sgOrderPair,scatterPair,mcOnly},1:4,XcalCut,ycal, ...
    Splits=splits,Metadata=cutMeta,ErrorAction="error",NJobs=1);

nirIntervalCols = iplsSteps{end}.Features;
sgProbe = patworks.preprocessing.SavGol(Window=21,PolyOrder=2,Derivative=1);
sgThenCutMatrix = sgProbe.fitTransform(XcalCut);
sgThenCutMatrix = sgThenCutMatrix(:,nirIntervalCols);
cutThenSgMatrix = sgProbe.fitTransform(XcalCut(:,nirIntervalCols));
channelEdgeDiscrepancy = max(abs(sgThenCutMatrix - cutThenSgMatrix),[],1);
boundaryMaxDiff = max(channelEdgeDiscrepancy([1:10,end-9:end]));
interiorMaxDiff = max(channelEdgeDiscrepancy(11:end-10));

beerViridis = patworks.plotting.internal.colorMap('viridis');
beerTab10 = patworks.plotting.internal.colorMap('tab10');
coralRGB = patworks.plotting.internal.colorRgb("#E15759");

nIntervals = numel(iplsSteps);
intervalCenters = zeros(nIntervals,1);
bestOrderAByInt = zeros(nIntervals,1);
bestOrderBByInt = zeros(nIntervals,1);
bestCutFirstByInt = zeros(nIntervals,1);
for intIdx = 1:nIntervals
    cols = iplsSteps{intIdx}.Features;
    intervalCenters(intIdx) = mean(axisCut(cols));
    pipesA = find(orderAScreen.ChoiceMatrix(:,3) == intIdx);
    pipesB = find(orderBScreen.ChoiceMatrix(:,2) == intIdx);
    pipesC = find(cutFirstScreen.ChoiceMatrix(:,1) == intIdx);
    bestOrderAByInt(intIdx) = min(orderAScreen.Models.RMSECV(ismember(orderAScreen.Models.PipelineID,pipesA)));
    bestOrderBByInt(intIdx) = min(orderBScreen.Models.RMSECV(ismember(orderBScreen.Models.PipelineID,pipesB)));
    bestCutFirstByInt(intIdx) = min(cutFirstScreen.Models.RMSECV(ismember(cutFirstScreen.Models.PipelineID,pipesC)));
end

learnFigures(end+1) = patworks.internal.learn.newFigure( ...
    'Beer: < 2.5 AU cutoff and filter-vs-cut stage order',[70 70 1540 580]);
orderLayout = tiledlayout(learnFigures(end),1,2,TileSpacing="compact",Padding="compact");

orderAx1 = nexttile(orderLayout);
rawPlot = patworks.plotting.SpectraPlot(axisValues,Xcal, ...
    ColorBy=ycal,ColorMode="continuous",Colormap=beerViridis, ...
    ColorbarLabel="Calibration extract (% Plato)");
rawPlot.render(orderAx1,Title="Calibration spectra and < 2.5 AU cutoff", ...
    XLabel="Wavelength (nm)",YLabel="Absorbance (AU)",LineWidth=0.9);
hold(orderAx1,'on');
yline(orderAx1,2.5,'-.',Color=coralRGB,LineWidth=1.5,DisplayName='2.5 AU detector limit');
xline(orderAx1,max(axisCut),':',Color=coralRGB,LineWidth=1.5,DisplayName='1326 nm water wall');

orderAx2 = nexttile(orderLayout);
patworks.plotting.internal.styleAxes(orderAx2,Mode="scatter");
hold(orderAx2,'on');
plot(orderAx2,intervalCenters,bestOrderAByInt,'-o',Color=beerTab10(1,:), ...
    LineWidth=1.7,MarkerFaceColor=beerTab10(1,:), ...
    DisplayName='Order A: SavGol -> Global SNV/VSN -> Cut');
plot(orderAx2,intervalCenters,bestCutFirstByInt,'--s',Color=beerTab10(2,:), ...
    LineWidth=1.6,MarkerFaceColor=beerTab10(2,:), ...
    DisplayName='Cut-First: Cut -> SavGol -> Local SNV/VSN');
plot(orderAx2,intervalCenters,bestOrderBByInt,'-^',Color=beerTab10(3,:), ...
    LineWidth=1.8,MarkerFaceColor=beerTab10(3,:), ...
    DisplayName='Order B: SavGol -> Cut -> Local SNV/VSN');
set(orderAx2,'YScale','log');
ylim(orderAx2,[0.09 3.2]);
xlabel(orderAx2,'iPLS interval center (nm)');
ylabel(orderAx2,'Best 5-fold RMSECV (% Plato, log scale)');
title(orderAx2,sprintf('Stage order physics (Order B %.3f vs Order A %.3f)', ...
    min(bestOrderBByInt),min(bestOrderAByInt)));
patworks.plotting.internal.enableInteractiveLegend(orderAx2,'Location','northeast');

%% Screen combinatorial preprocessing and variable-selection grids via fold-isolated prefixes
% Expand a four-stage combinatorial grid over the 464 linear-absorbance
% channels using stepGrid, +/- bypasses ([]), SNV, VSN, EMSC, MeanCenter /
% StandardScaler, eight iPLS windows and supervised FoldPLSSelector (VIP and
% Selectivity Ratio) across 1 to 6 latent variables. screenPLS hoists
% row-stateless prefixes (SavGol, SNV) once without leakage, fits calibration-
% dependent references (VSN, EMSC, scalers, inner VIP/SR PLS) strictly inside
% each training fold, and scores all 6 LV counts in one vectorized pass.

sgSteps = patworks.modelSelection.stepGrid( ...
    @patworks.preprocessing.SavGol,Window=[11 21],PolyOrder=2,Derivative=0:2);
vipSelector = patworks.featureSelection.FoldPLSSelector(Method="vip",Threshold=1.0, ...
    ModelFactory=@()patworks.regression.PLS(NumComponents=4,Scale=false));
srSelector = patworks.featureSelection.FoldPLSSelector(Method="sr",TopK=58, ...
    ModelFactory=@()patworks.regression.PLS(NumComponents=4,Scale=false));

stages = { ...
    [{[]},sgSteps], ...
    {[],patworks.preprocessing.SNV(),vsnStep,patworks.preprocessing.EMSC(Order=2)}, ...
    {patworks.preprocessing.MeanCenter(),patworks.preprocessing.StandardScaler()}, ...
    [{[]},iplsSteps,{vipSelector,srSelector}]};

screening = patworks.modelSelection.screenPLS( ...
    stages,1:6,XcalCut,ycal,Splits=splits,Metadata=cutMeta, ...
    MaxRatio=1.25,RMSECVTolerance=0.32,TopK=25,ErrorAction="error",NJobs=1);
disp(sortrows(screening.Models(screening.Models.Rank <= 6, ...
    {'Rank','ModelID','Recipe','NumComponents','NumVariables','RMSEC','RMSECV','Ratio','IsPareto','InSweetSpot'}),'Rank'))

%% Read the Barry Wise overfit-ratio cloud, Pareto frontier and parsimonious sweet spot
% Chasing the raw global RMSECV minimum (#3233 at 5 LVs) pushes the Barry Wise /
% Diviner overfit ratio (RMSECV / RMSEC) to 1.31 (> MaxRatio = 1.25), and 6 LVs
% inflates it to 1.62 as calibration residuals shrink faster than out-of-fold
% error. Filtering to the lower-left sweet spot (Ratio <= 1.25 and RMSECV within
% the practical tolerance ceiling) and choosing the lowest-LV neighbor (#3231 at
% 3 LVs, Ratio = 1.18) saves two latent variables before touching test data.

modelsTable = screening.Models;
minRMSECVRow = modelsTable(modelsTable.ModelID == screening.MinRMSECVModelID,:);
sweetSpotRows = sortrows(modelsTable(modelsTable.InSweetSpot,:), ...
    {'NumComponents','RMSECV','Ratio'});
selectedModelID = sweetSpotRows.ModelID(1);
selectedRow = modelsTable(modelsTable.ModelID == selectedModelID,:);

learnFigures(end+1) = patworks.internal.learn.newFigure( ...
    'Beer: overfit-ratio Pareto frontier and sweet-spot selection',[85 85 1560 620]);
ratioLayout = tiledlayout(learnFigures(end),1,2,TileSpacing="compact",Padding="compact");

ratioAx1 = nexttile(ratioLayout);
ratioPlotSel = patworks.plotting.ScreeningRatioPlot( ...
    screening,ColorBy="selection",SelectedModelID=selectedModelID,ShowMetrics=false);
ratioPlotSel.render(ratioAx1, ...
    Title=sprintf('All %d models by variable-selection family',screening.NumModels), ...
    XLabel="5-fold RMSECV (% Plato)",YLabel="Overfit Ratio (RMSECV / RMSEC)");

ratioAx2 = nexttile(ratioLayout);
ratioPlotLVs = patworks.plotting.ScreeningRatioPlot( ...
    screening,ColorBy="components",SelectedModelID=selectedModelID,ShowMetrics=false);
ratioPlotLVs.render(ratioAx2, ...
    Title=sprintf('Sweet-spot zoom: #%d (%d LVs) vs min-CV #%d (%d LVs)', ...
        selectedModelID,selectedRow.NumComponents, ...
        screening.MinRMSECVModelID,minRMSECVRow.NumComponents), ...
    XLabel="5-fold RMSECV (% Plato)",YLabel="Overfit Ratio (RMSECV / RMSEC)");
xlim(ratioAx2,[0.078 0.34]);
ylim(ratioAx2,[0.92 1.85]);

%% Reconstruct the selected ModelID standalone and prove machine-precision parity
% screenPLS stores compact stage-choice indices rather than retaining thousands
% of fitted Pipeline instances in memory. reconstructScreenedPipeline rebuilds
% the exact unfitted patworks.Pipeline for any ModelID so standalone fit and
% crossValidate reproduce the screened RMSEC and pooled RMSECV within <= 1e-13.

reconstructedCut = patworks.modelSelection.reconstructScreenedPipeline( ...
    screening,selectedModelID);
fittedCutModel = reconstructedCut.fit(XcalCut,ycal,Metadata=cutMeta);
standaloneCV = patworks.modelSelection.crossValidate( ...
    reconstructedCut,XcalCut,ycal,Splits=splits,Scoring="rmse", ...
    Aggregation="pooled",Metadata=cutMeta,NJobs=1);

standaloneRMSEC = patworks.metrics.rmse(ycal,fittedCutModel.predict(XcalCut,Metadata=cutMeta));
standaloneRMSECV = standaloneCV.PooledScore;
rmsecParityDelta = abs(standaloneRMSEC - selectedRow.RMSEC);
rmsecvParityDelta = abs(standaloneRMSECV - selectedRow.RMSECV);
assert(rmsecParityDelta <= 1e-13 && rmsecvParityDelta <= 1e-13, ...
    'learn:BeerScreeningParity','Reconstructed pipeline must match screenPLS within 1e-13.');

fullPipelineTemplate = patworks.Pipeline([ ...
    {patworks.preprocessing.IndexSelector(Features=find(keepMask))}, ...
    reconstructedCut.Steps]);
fittedModel = fullPipelineTemplate.fit(Xcal,ycal,Metadata=fullMeta);
fprintf('Model #%d (%d LVs) parity | |dRMSEC| = %.2e | |dRMSECV| = %.2e.\n', ...
    selectedModelID,selectedRow.NumComponents,rmsecParityDelta,rmsecvParityDelta);

%% Evaluate elite wavelength consensus and perform a single-shot external test check
% Across the elite sweet-spot and Pareto pool, wavelength inclusion consensus
% concentrates over the 1150-1326 nm C-H stretch overtone bands associated with
% ethanol and maltose. Score the twenty untouched external test beers once with
% the reconstructed parsimonious pipeline; never feed test RMSEP back into the
% stage grid or sweet-spot thresholds.

testPrediction = fittedModel.predict(Xtest,Metadata=fullMeta);
testRMSE = patworks.metrics.rmse(ytest,testPrediction);
consensusFreq = screening.ElitePool.ConsensusFrequency(:);
highConsensusChannels = nnz(consensusFreq >= 0.50);

learnFigures(end+1) = patworks.internal.learn.newFigure( ...
    'Beer: elite wavelength consensus and single-shot external test check',[100 100 1540 580]);
evalLayout = tiledlayout(learnFigures(end),1,2,TileSpacing="compact",Padding="compact");

evalAx1 = nexttile(evalLayout);
patworks.plotting.internal.styleAxes(evalAx1,Mode="spectral");
hold(evalAx1,'on');
area(evalAx1,axisCut,consensusFreq,FaceColor=beerTab10(1,:),FaceAlpha=0.28, ...
    EdgeColor=beerTab10(1,:),LineWidth=1.4,DisplayName='Elite inclusion frequency');
meanAbsScaled = (mean(XcalCut,1) - min(mean(XcalCut,1))) ./ ...
    max(eps,max(mean(XcalCut,1)) - min(mean(XcalCut,1)));
plot(evalAx1,axisCut,meanAbsScaled,'--',Color=beerTab10(2,:),LineWidth=1.5, ...
    DisplayName='Scaled mean calibration spectrum');
yline(evalAx1,0.50,'-.',Color=coralRGB,LineWidth=1.4,DisplayName='50% consensus cutoff');
xlim(evalAx1,[min(axisCut) max(axisCut)]);
ylim(evalAx1,[0 1.05]);
xlabel(evalAx1,'Wavelength (nm)');
ylabel(evalAx1,'Elite selection frequency');
title(evalAx1,sprintf('Elite consensus (>= 50%% on %d / %d channels)', ...
    highConsensusChannels,numel(axisCut)));
patworks.plotting.internal.enableInteractiveLegend(evalAx1,'Location','northwest');

evalAx2 = nexttile(evalLayout);
testPredPlot = patworks.plotting.PredictedVsActualPlot(ytest,testPrediction, ...
    ColorBy=ytest,ColorMode="continuous",Colormap=beerViridis, ...
    ColorbarLabel="Observed extract (% Plato)");
testPredPlot.render(evalAx2, ...
    Title=sprintf('Untouched 20-beer test check (RMSEP %.3f %% Plato)',testRMSE), ...
    XLabel="Observed extract (% Plato)",YLabel="Predicted extract (% Plato)");

%% Interpret screening optimism, assumptions and retain the lesson record
% Minimum RMSECV across 3,696 candidate models carries selection optimism and is
% not an unbiased outer validation error. Bounding RMSECV / RMSEC <= 1.25 and
% preferring fewer latent variables curbs calibration-noise fitting, while
% reconstructScreenedPipeline guarantees auditability. Because the published
% 40/20 beer partition was systematically interleaved by extract on one
% spectrometer, external RMSEP confirms numerical generalization on that
% instrument rather than multi-batch or cross-analyzer transfer.

patworks.internal.learn.styleFigures(learnFigures);
clear beerScreenCleanup
beerScreenRNGPreserved = isequal(RandStream.getGlobalStream,beerScreenOriginalStream) && ...
    isequal(beerScreenOriginalStream.State,beerScreenOriginalState);
assert(beerScreenRNGPreserved && strcmp(path,beerScreenOriginalPath), ...
    'learn:BeerScreenSession','The caller random stream and path must be preserved.');

learnResult = struct('Name',"beerPipelineScreening",'Status',"passed", ...
    'Metrics',struct( ...
        'CalibrationRows',40, ...
        'TestRows',20, ...
        'Variables',size(Xcal,2), ...
        'RetainedVariables',numel(axisCut), ...
        'ScreenedModels',screening.NumModels, ...
        'ScreenedPipelines',screening.NumPipelines, ...
        'ParetoCount',nnz(modelsTable.IsPareto), ...
        'SweetSpotCount',nnz(modelsTable.InSweetSpot), ...
        'OrderAMinRMSECV',min(bestOrderAByInt), ...
        'OrderBMinRMSECV',min(bestOrderBByInt), ...
        'CutFirstMinRMSECV',min(bestCutFirstByInt), ...
        'BoundaryMaxDiff',boundaryMaxDiff, ...
        'InteriorMaxDiff',interiorMaxDiff, ...
        'MinRMSECVModelID',screening.MinRMSECVModelID, ...
        'MinRMSECVLVs',minRMSECVRow.NumComponents, ...
        'MinRMSECVRatio',minRMSECVRow.Ratio, ...
        'SelectedModelID',selectedModelID, ...
        'SelectedComponents',selectedRow.NumComponents, ...
        'SelectedVariables',selectedRow.NumVariables, ...
        'SelectedRMSEC',selectedRow.RMSEC, ...
        'SelectedRMSECV',selectedRow.RMSECV, ...
        'SelectedRatio',selectedRow.Ratio, ...
        'RMSECParityDelta',rmsecParityDelta, ...
        'RMSECVParityDelta',rmsecvParityDelta, ...
        'HighConsensusChannels',highConsensusChannels, ...
        'TestRMSE',testRMSE, ...
        'RNGPreserved',beerScreenRNGPreserved), ...
    'Figures',learnFigures);
disp(learnResult.Metrics)

%% Exercises: challenge multiplicity, stage ordering and group-locked screening
% 1. Re-run screenPLS with Mode="random", MaxPipelines=120 and Seed=7702 to
%    compare randomized stage sampling against the full 616-pipeline grid.
% 2. Expand an Order B full search ({[{[]},sgSteps], iplsSteps, scatterStage,
%    {MeanCenter()}}) and inspect how local EMSC or VSN behaves inside narrow
%    58-channel windows.
% 3. When replicate scans belong to physical vials or batches, pass Groups=vialID
%    alongside group-aware Splits so screenPLS rejects any split that leaks
%    replicates across folds.
% 4. Wrap screenPLS inside patworks.modelSelection.nestedValidate to quantify
%    unbiased outer generalization error for the entire screening rule.
