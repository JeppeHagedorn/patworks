%beerInnerRelations - Interpret corresponding PLS predictor/response scores
%   Run the sections in order. The fitted model, diagnostic arrays, plot
%   objects and learnResult remain available for further inspection.

%% Objectives and context: compare the same component on both axes
% Examine t_a versus observed-response u_a for a continuous PLS model.
% Distinguish sequential response deflation from repeatedly projecting the
% original response. Explain why a slope close to one can be built into
% the score convention, and why held-out scatter remains informative.
%
% Inspired by PLS_Toolbox dems/plsdemo.m and dems/plotscoresdemo.m.
% This lesson adds the port's explicitly defined inner-score diagnostic;
% it does not claim every vendor algorithm uses this normalization.
% Beer measurements: Lars Nørgaard and coauthors. The attributed numeric
% study is bundled with PATworks and needs no vendor installation.

beerOriginalPath = path;
beerOriginalStream = RandStream.getGlobalStream;
beerOriginalState = beerOriginalStream.State;
beerSessionCleanup = onCleanup(@()patworks.internal.learn.restoreSession( ...
    beerOriginalPath,beerOriginalStream,beerOriginalState));
learnFigures = gobjects(0);

%% Load the supplied calibration/test partition without changing it
% Calibration defines preprocessing, loadings, score scales and comparison
% lines. Observed test extract is used to calculate diagnostic u scores,
% not to refit any model or select its complexity. Predicted extract is
% not a substitute for observed extract in an inner-relation plot.

beerData = patworks.datasets.loadStudy("beer");
beerData = rmfield(beerData,'SourceFile');
Xcal = beerData.X; ycal = beerData.y(:);
Xtest = beerData.XTest; ytest = beerData.yTest(:);
axisValues = beerData.XAxis;
assert(isequal(size(Xcal),[40 926]) && isequal(size(Xtest),[20 926]), ...
    'learn:BeerShape','Expected the supplied beer partition.');

%% Fit a fixed, illustrative four-component model on calibration only
% Four is chosen to show successive components, not selected by the test
% responses or advertised as the best beer model. Use beerPLSCalibration
% for the separate task of selecting complexity inside calibration folds.
% The smoother and center-only scaling are fitted on forty rows and reused.

illustrativeComponents = 4;
template = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
    patworks.preprocessing.StandardScaler(WithStd=false), ...
    patworks.regression.PLS(NumComponents=illustrativeComponents,Scale=false)});
fittedModel = template.fit(Xcal,ycal);
testPrediction = fittedModel.predict(Xtest);
testRMSE = patworks.metrics.rmse(ytest,testPrediction);

%% Calculate sequential observed-response scores explicitly
% Let F_0 be observed Y after fitted response centering/scaling. For a:
% F_(a-1) = F_0 - sum_(j<a) t_j*q_j'; u_a = F_(a-1)*q_a/(q_a'*q_a).
% All earlier response contributions are removed, even if only component
% four is requested later. Held-out rows use the same fitted quantities.
% One response is still deflated sequentially; global projections of its
% original column would instead be collinear across components.

innerCalibration = patworks.inspector.plsInnerRelations(fittedModel,Xcal,ycal);
innerTest = patworks.inspector.plsInnerRelations(fittedModel,Xtest,ytest);
unitCalibration = patworks.inspector.plsInnerRelations( ...
    fittedModel,Xcal,ycal,YScoreMode="unit-direction");
beerLoadingNorm = vecnorm(innerCalibration.ResponseLoadings,2,1);
assert(all(innerCalibration.ValidComponents), ...
    'learn:BeerInnerComponents','An undefined response direction needs explicit interpretation.');

%% Plot regression-loading scaling with fitted calibration lines
% The effective response loading absorbs the inner regression coefficient.
% Calibration slopes near one are therefore expected by construction. The
% visual questions are scatter, curvature, isolated samples and differences
% between calibration and held-out relationships, especially later scores.

inspector = patworks.inspector.PLSInspector(fittedModel,Xcal,ycal, ...
    XTest=Xtest,YTest=ytest,XAxis=axisValues);
[beerInnerFigure,~,innerView] = inspector.createInnerRelationsPlot( ...
    YScoreMode="deflated",Columns=2,FigSize=[13 10], ...
    ColorMode="continuous",Colormap="viridis",Visible="on");
beerInnerFigure.Name = 'Beer: sequential inner relations, regression-loading scale';
learnFigures(end+1) = beerInnerFigure;
beerInnerDisplay = innerView.getData();

%% Change the response-score scale without fitting a second model
% Unit-direction mode divides by norm(q_a), rather than its square. Thus
% u_unit = u_deflated*norm(q_a); the calibration slope retains that loading
% magnitude. Signs and scale depend on the fitted model convention, so do
% not compare raw slopes across models as though they were validation scores.

[beerUnitFigure,~,unitView] = inspector.createInnerRelationsPlot( ...
    YScoreMode="unit-direction",Columns=2,FigSize=[13 10], ...
    ColorMode="continuous",Colormap="viridis",Visible="on");
beerUnitFigure.Name = 'Beer: same model, unit response directions';
learnFigures(end+1) = beerUnitFigure;
beerUnitDisplay = unitView.getData();
beerComponentSummary = table((1:illustrativeComponents).', ...
    [beerInnerDisplay.Calibration.Statistics.Correlation].', ...
    [beerInnerDisplay.Test.Statistics.Correlation].', ...
    [beerInnerDisplay.Calibration.Statistics.Slope].', ...
    [beerUnitDisplay.Calibration.Statistics.Slope].',beerLoadingNorm(:), ...
    VariableNames={'Component','CalibrationCorrelation','TestCorrelation', ...
    'RegressionScaledSlope','UnitDirectionSlope','ResponseLoadingNorm'});
disp(beerComponentSummary)

%% Link component diagnostics, regression influence and inner relations
% The Q/T2 viewer switches the cumulative retained LV count. Its reference
% percentiles come only from calibration; they are descriptive screening
% lines rather than validated future-sample decision limits. Cook's distance
% applies to calibration cases, because deleting a case is the question it
% answers. For PLS the fast calculation holds the fitted score basis fixed.
% Method="refit" additionally rebuilds the model after each deletion.
%
% Click a sample in any linked view or Shift-click several. Original row
% identity carries across every inner panel and component switch. Test cases
% have no deletion Cook statistic and are absent from the Cook selection.
% Retain beerDiagnosticLink while using the figures; delete it to disconnect.

[beerLatentFigure,~,latentView] = inspector.createLatentDiagnosticsPlot( ...
    Visible="on",FigSize=[15 6]);
[beerCookFigure,~,cookView] = inspector.createCooksDistancePlot( ...
    Visible="on",FigSize=[12 6]);
learnFigures(end+1:end+2) = [beerLatentFigure,beerCookFigure];
beerDiagnosticLink = patworks.plotting.linkSelections( ...
    {innerView,unitView,latentView,cookView},LinkComponents=true);
beerInfluence = inspector.getRegressionInfluence();
[~,beerInfluentialRow] = max(beerInfluence.CooksDistance(:,1,end));
cookView.selectSamples("calibration",beerInfluentialRow);
beerSelectedInfluence = cookView.exportSelected();
assert(isequal([innerView.Selection.OriginalRow],beerInfluentialRow), ...
    'learn:BeerLinkedIdentity','Every view must select the same source row.');
disp(beerSelectedInfluence)

%% Distinguish inner diagnostics from prediction validation
% The per-component RMSE is distance from a calibration-fitted line in
% score units; it is not extract RMSEP. Test correlations use observed test
% responses and are descriptive, not cross-validation results. The separate
% point-prediction RMSE below is in supplied response units. With multiple
% responses, each u_a would be a direction in the complete response block.

fprintf('Fixed four-component model: supplied-test RMSE %.5g response units.\n',testRMSE);
fprintf('Default slope near one is a scaling identity, not evidence of perfect prediction.\n');

%% Retain the model, arrays and scientific conventions
% No sample or component is removed from this lesson after seeing the test
% plots. The source mathematical definitions are in
% docs/INNER_RELATIONS_MATH.md. For new observations without measured Y,
% calculate predictions and X diagnostics; observed-response u is unavailable.

patworks.internal.learn.styleFigures(learnFigures);
clear beerSessionCleanup
beerRNGPreserved = isequal(RandStream.getGlobalStream,beerOriginalStream) && ...
    isequal(beerOriginalStream.State,beerOriginalState);
assert(beerRNGPreserved,'learn:BeerRNG','The caller random stream must be preserved.');
learnResult = struct('Name',"beerInnerRelations",'Status',"passed", ...
    'Metrics',struct('CalibrationRows',40,'TestRows',20,'Variables',size(Xcal,2), ...
    'IllustrativeComponents',illustrativeComponents,'ObservedYRequired',true, ...
    'CalibrationSlopesMaxDeviationFromOne',max(abs( ...
    [beerInnerDisplay.Calibration.Statistics.Slope]-1)), ...
    'UnitScaleIdentityMaxError',max(abs(unitCalibration.YScores- ...
    innerCalibration.YScores.*beerLoadingNorm),[],'all'), ...
    'DiagnosticComponents',numel(latentView.Components), ...
    'LinkedCalibrationRow',beerInfluentialRow, ...
    'ConditionalCooksDistance',beerSelectedInfluence.CooksDistance, ...
    'TestRMSE',testRMSE,'TestResponsesUsedForTuning',false, ...
    'RNGPreserved',beerRNGPreserved),'Figures',learnFigures);
disp(learnResult.Metrics)

%% Exercises: read the plots without overinterpreting their geometry
% 1. Request inspector.getInnerRelations("test",Components=[4 2]) and
%    check that its
%    columns equal the corresponding columns of innerTest, not new scores.
% 2. Compare YScoreMode="projection" with the deflated view for this single
%    response. Explain the collinearity of global response projections.
% 3. Select a held-out inner point. Why is the Cook selection empty? Move
%    through latentView.setComponent(k) one count at a time and explain
%    why the selected identity remains while its diagnostic values change.
% 4. Extend to two real measured responses; state their scaling before
%    interpreting the combined response direction and loading norm.
% 5. Compare inspector.getRegressionInfluence(Method="refit",NJobs=1)
%    with the conditional calculation. What changed when PLS was refitted?
