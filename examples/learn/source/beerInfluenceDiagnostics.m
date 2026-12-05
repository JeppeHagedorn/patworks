%beerInfluenceDiagnostics - Link beer Q/T2 distances to spectral variables
%   Run section by section. The calibration PCA model, linked explorer,
%   selected arrays and learnResult remain available for further inspection.

%% Objectives and context: unusual is a question, not an automatic deletion
% Fit a calibration PCA model, project the supplied test spectra without
% refitting, and connect diagnostic distance to individual spectral curves.
% Distinguish residual novelty (Q) from unusual position in retained score
% space (Hotelling T2). Keep sample identity visible during the inspection.
%
% Inspired by PLS_Toolbox dems/pcademo.m and dems/plotscoresdemo.m.
% The linked viewer uses the port's native contribution convention. It is
% not an emulation of every PLS_Toolbox contribution or limit calculation.
% Beer measurements: Lars Nørgaard and coauthors. The bundled numeric study
% retains its source attribution and original calibration/test partition.

beerOriginalPath = path;
beerOriginalStream = RandStream.getGlobalStream;
beerOriginalState = beerOriginalStream.State;
beerSessionCleanup = onCleanup(@()patworks.internal.learn.restoreSession( ...
    beerOriginalPath,beerOriginalStream,beerOriginalState));
learnFigures = gobjects(0);

%% Preserve the supplied calibration/test partition and cohort row identity
% Forty calibration rows define the model. Twenty test rows are projected
% afterwards. OriginalRows below means row position in each supplied block,
% not a reconstructed row number in an unprovided historical acquisition.
% Stable IDs include the cohort, so calibration row 1 differs from test row 1.

beerData = patworks.datasets.loadStudy("beer");
beerData = rmfield(beerData,'SourceFile');
Xcal = beerData.X; ycal = beerData.y(:);
Xtest = beerData.XTest; ytest = beerData.yTest(:);
axisValues = beerData.XAxis;
assert(isequal(size(Xcal),[40 926]) && isequal(size(Xtest),[20 926]), ...
    'learn:BeerShape','Expected the supplied beer partition.');
calibrationIDs = "beer-cal-"+string((1:40).');
testIDs = "beer-test-"+string((1:20).');

%% Fit an illustrative three-component calibration PCA model
% Native PCA centers variables without autoscaling. Three components are a
% fixed demonstration choice, not a fitted outlier-detection operating point.
% Neither test spectra nor extract responses select this count. Changing
% preprocessing, scaling or retained rank changes both diagnostic distances.

fittedModel = patworks.decomposition.PCA(NumComponents=3).fit(Xcal);
retainedVarianceFraction = sum(fittedModel.ExplainedVarianceRatio);
calibrationContributions = patworks.inspector.modelContributions( ...
    fittedModel,Xcal,XAxis=axisValues);
contributions = patworks.inspector.modelContributions( ...
    fittedModel,Xtest,XAxis=axisValues);
fprintf('Illustrative PCA retains %.2f%% of calibration variance.\n', ...
    100*retainedVarianceFraction);

%% Define what the two diagnostic distances and contribution curves mean
% Q is the sum of squared residual amplitudes, in squared original model-
% input intensity units. T2 is the sum of squared retained scores divided
% by calibration score variances. The native T2 spectral allocation uses
% an orthonormal polar loading factor; it is one specified allocation,
% not a unique physical attribution. No automatic thresholds are estimated.

assert(max(abs(sum(contributions.QContributions,2)-contributions.QResiduals))<1e-10, ...
    'learn:BeerQSum','Squared Q contributions must recover Q.');
assert(max(abs(sum(contributions.T2Contributions,2)-contributions.HotellingT2))<1e-9, ...
    'learn:BeerT2Sum','Squared native T2 contributions must recover T2.');

%% Open the linked overview, spectrum and contribution panels
% Q is horizontal and T2 vertical in this viewer. Color encodes observed
% extract for interpretation only; PCA does not receive either response.
% Click replaces the selection. Shift-click toggles another sample. Neither
% operation retrains the model or silently averages multiple selected curves.

% The viewer resolves continuous colors through its bundled Viridis map.
explorer = patworks.plotting.InfluenceExplorer(fittedModel,Xcal,XTest=Xtest, ...
    XAxis=axisValues,XAxisLabel="Supplied spectral coordinate", ...
    SampleIDs=calibrationIDs,OriginalRows=(1:40).', ...
    TestSampleIDs=testIDs,TestOriginalRows=(1:20).', ...
    ColorBy=ycal,TestColorBy=ytest,ColorMode="continuous", ...
    ColorbarLabel="Observed extract (supplied units)");
[beerExplorerFigure,~] = explorer.show( ...
    Visible="on",FigSize=[15 10], ...
    Title="Beer: click a point to inspect its spectrum and Q/T2 contributions");
learnFigures(end+1) = beerExplorerFigure;

%% Select the highest-Q test spectrum and a fixed comparison row
% This choice is an exploratory diagnostic drill-down, not removal of a
% sample or retuning against test responses. Highest Q need not mean highest
% T2, a wrong extract prediction, or a defective sample. Every test row stays
% in the original block. Source-row selection remains explicit and stable.

[~,highestQTestRow] = max(contributions.QResiduals);
comparisonTestRow = 1;
if highestQTestRow==comparisonTestRow, comparisonTestRow = 2; end
selectedSourceRows = [highestQTestRow;comparisonTestRow];
selectedContributions = explorer.selectSamples("test",selectedSourceRows);
beerSelectedSummary = table(selectedContributions.SampleIDs, ...
    selectedContributions.OriginalRows,selectedContributions.QResiduals, ...
    selectedContributions.HotellingT2, ...
    VariableNames={'SampleID','RowWithinSuppliedTest','Q','HotellingT2'});
disp(beerSelectedSummary)

%% Verify identity and distinguish signed amplitudes from squared amounts
% Exported RawSpectra are exactly the selected source rows. Default curves
% are nonnegative squared contributions. setContributionMode("signed") is
% an alternative amplitude view; signed amplitudes must be squared before
% summing to the same Q/T2 distances. Contributions can spread beyond one
% visible band because reconstruction projects across retained components.

assert(isequal(selectedContributions.RawSpectra,Xtest(selectedSourceRows,:)), ...
    'learn:BeerSelectedRows','The linked sample identity must match source rows.');
qSumError = max(abs(sum(selectedContributions.QContributions,2)- ...
    selectedContributions.QResiduals));
t2SumError = max(abs(sum(selectedContributions.T2Contributions,2)- ...
    selectedContributions.HotellingT2));

%% Interpret and retain the diagnostic view
% A diagnostic distance is not a calibrated probability of being an outlier.
% Sample preparation, acquisition and matrix effects need investigation.
% A cause cannot be inferred from a large curve alone. These PCA diagnostics
% also do not explain SVM predictions or identify causal extract wavelengths.
% With a PCA feature-reduction prefix, contribution axes would be components,
% not back-projected raw wavelengths; this lesson has no such prefix.

patworks.internal.learn.styleFigures(learnFigures);
clear beerSessionCleanup
beerRNGPreserved = isequal(RandStream.getGlobalStream,beerOriginalStream) && ...
    isequal(beerOriginalStream.State,beerOriginalState);
assert(beerRNGPreserved,'learn:BeerRNG','The caller random stream must be preserved.');
learnResult = struct('Name',"beerInfluenceDiagnostics",'Status',"passed", ...
    'Metrics',struct('CalibrationRows',40,'TestRows',20,'Variables',size(Xcal,2), ...
    'IllustrativeComponents',3,'RetainedCalibrationVariance',retainedVarianceFraction, ...
    'HighestQTestRow',highestQTestRow,'SelectedSamples',numel(selectedSourceRows), ...
    'QDecompositionMaxError',qSumError,'T2DecompositionMaxError',t2SumError, ...
    'AutomaticThresholds',false,'TestSamplesRemoved',false, ...
    'RNGPreserved',beerRNGPreserved),'Figures',learnFigures);
disp(learnResult.Metrics)

%% Exercises: investigate without deleting the evidence
% 1. Use explorer.selectSamples("beer-test-5") and compare it with
%    explorer.selectSamples("test",5). Export the same stable row identity.
% 2. Call explorer.setContributionMode("signed") and recover Q by summing
%    squared QAmplitude. Explain why summing signed amplitudes is incorrect.
% 3. Fit a second, prespecified PCA rank using calibration only. Which
%    features move between retained variation and residual variation?
% 4. Define and validate an appropriate decision-limit method separately.
