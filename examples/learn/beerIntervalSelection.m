%beerIntervalSelection - Select beer spectral regions without test leakage
%   Run each section to compare interval selection, complete outer
%   validation and the study's separate test set. The attributed beer data
%   are bundled as numeric arrays; fitting needs no vendor installation.

%% The problem: which spectral interval predicts original extract?
% A narrow wavelength region can be easier to maintain than a full-spectrum
% calibration. Choosing the region is model selection, just like choosing
% the PLS component count. Both choices must happen inside validation.
%
% Objectives: retain the supplied beer test set, learn centering within
% each fold, inspect interval/component scores, and distinguish selection
% scores from independent outer and final test errors.
% Inspiration: PLS_Toolbox dems/iplsdemo.m. Beer measurements are credited
% to Lars Nørgaard and coauthors; see the bundled dataset provenance.

beerIntervalOriginalStream=RandStream.getGlobalStream();
beerIntervalOriginalState=beerIntervalOriginalStream.State;
beerIntervalOriginalPath=path;
beerIntervalCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    beerIntervalOriginalPath,beerIntervalOriginalStream,beerIntervalOriginalState));

%% Load the public numeric study and retain its original split
% The loader reads the bundled study and preserves its source attribution.
% There are 40 calibration spectra and 20 test spectra, selected every
% third row after sorting original extract. This structured test split
% does not establish transfer to a new instrument.

Beer=patworks.datasets.loadStudy("beer");
Beer=rmfield(Beer,'SourceFile');
Training=Beer.X; TrainingResponse=Beer.y;
Test=Beer.XTest; TestResponse=Beer.yTest; Axis=Beer.XAxis;
TrainingIDs="calibration:"+string((1:size(Training,1)).');
TestIDs="vendor-test:"+string((1:size(Test,1)).');
assert(size(Training,1)==40 && size(Test,1)==20, ...
    'patworks:learn:BeerSplit','Preserve the supplied 40/20 beer split.');
Metadata=struct('XAxis',Axis);
palette=patworks.plotting.internal.colorMap('tab10');
continuous=patworks.plotting.internal.colorMap('viridis');

%% Inspect calibration spectra and declare the candidate grid in advance
% Only calibration rows appear in this exploratory display. Eight
% contiguous
% intervals cover the original columns; the final interval can be shorter.
% Each interval is compared at one through five PLS components.
% The physical wavelength axis remains static metadata, not learned state.

IntervalWidth=ceil(size(Training,2)/8); ComponentCandidates=1:5;
ExplorationFigure=patworks.internal.learn.newFigure( ...
    'Beer: declared interval search',[80 80 1460 570]);
layout=tiledlayout(ExplorationFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout);
display=patworks.plotting.SpectraPlot(Axis,Training, ...
    ColorBy=TrainingResponse,ColorMode='continuous',Colormap='viridis', ...
    ColorbarLabel='Original extract (% Plato)');
display.render(ax,Title='Forty calibration spectra', ...
    XLabel='Wavelength (nm)',YLabel='Absorbance');
ax=nexttile(layout); hold(ax,'on');
for interval=1:8
    columns=(interval-1)*IntervalWidth+1:min(interval*IntervalWidth,size(Training,2));
    plot(ax,Axis(columns),repmat(interval,1,numel(columns)), ...
        Color=palette(interval,:),LineWidth=5);
end
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Declared interval');
title(ax,'Fixed regions before looking at test errors'); ylim(ax,[0 9]);

%% Define a fresh preprocessing factory and fixed calibration folds
% Mean centering is estimated separately from each fold's training rows.
% The selector then cuts original columns. Setting PLS Scale=false avoids
% applying a second scaling rule after the explicit preprocessing step.
% No fitted preprocessor is passed into a new validation fold.

PreprocessingFactory=@(~) patworks.preprocessing.StandardScaler(WithStd=false);
Folds=patworks.modelSelection.makeSplits(size(Training,1),NumFolds=3,Seed=7210);
Search=patworks.modelSelection.intervalPLSSearch(Training,TrainingResponse, ...
    Width=IntervalWidth,Components=ComponentCandidates,Splits=Folds, ...
    PreprocessingFactory=PreprocessingFactory,ModelOptions=struct('Scale',false), ...
    Metadata=Metadata,NJobs=1,ErrorAction='error');
SelectionRMSE=Search.BestScore;
disp(Search.Results(:,{'PreprocessingCandidate','NumComponents','MeanScore','Rank'}))

%% Repeat the complete interval and component search in outer folds
% An outer validation spectrum must not choose its own interval or
% centering.
% The callback below receives only the outer training block and fresh inner
% folds. It repeats exactly the predeclared interval/component search.
% This outer error estimates the complete selection workflow, rather than
% evaluating one interval chosen using all 40 calibration responses.

OuterEvaluation=patworks.modelSelection.nestedValidate(@patworks.internal.learn.beerIntervalSearch, ...
    Training,TrainingResponse,OuterSplits=Folds,NumInnerFolds=3,Seed=7211, ...
    Metadata=Metadata,SampleMetadata=struct('CalibrationRow',(1:40).'),NJobs=1);
OuterRMSE=OuterEvaluation.PooledScore;
OuterIntervals=cellfun(@(value) value.BestIntervalIndex,OuterEvaluation.Searches);
OuterComponents=cellfun(@(value) value.BestNumComponents,OuterEvaluation.Searches);
OuterSummary=table((1:3).',OuterIntervals(:),OuterComponents(:), ...
    OuterEvaluation.FoldScores,VariableNames={'OuterFold','SelectedInterval','Components','RMSE'});
disp(OuterSummary)

%% Inspect the search landscape and selection variation
% Different folds can select different regions because they contain fewer
% training observations. This variation is informative; it is not a reason
% to choose the outer fold with the most attractive validation error.
% Work counts actual prefix and component-path fits, not one fit per cell.

ValidationFigure=patworks.internal.learn.newFigure( ...
    'Beer: selection and complete outer validation',[80 80 1460 570]);
layout=tiledlayout(ValidationFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout);
scoreGrid=reshape(Search.Results.MeanScore,numel(ComponentCandidates),[]);
imagesc(ax,1:size(scoreGrid,2),ComponentCandidates,scoreGrid);
set(ax,'YDir','normal'); colormap(ax,continuous); cb=colorbar(ax);
cb.Label.String='Mean inner split RMSE (% Plato)';
xlabel(ax,'Candidate interval'); ylabel(ax,'PLS components');
title(ax,'Calibration selection landscape');
ax=nexttile(layout);
display=patworks.plotting.PredictedVsActualPlot(TrainingResponse, ...
    OuterEvaluation.OutOfFoldPredictions,ColorBy=TrainingResponse, ...
    ColorMode='continuous',Colormap='viridis',ColorbarLabel='Original extract');
display.render(ax,Title=sprintf('Complete-search outer RMSE %.3g',OuterRMSE));

%% Finalize the calibration winner before predicting the supplied test set
% Search.BestEstimator was refitted on all 40 calibration rows. Its prefix
% retains the learned centering and selected original-variable indices.
% The 20 test responses are used now for scoring, after all choices above.
% Looking at this result does not authorize another round of test tuning.

Model=Search.BestEstimator; Prediction=Model.predict(Test);
HoldoutRMSE=patworks.metrics.rmse(TestResponse,Prediction);
SelectedAxis=Axis(Search.SelectedIndices);
TestFigure=patworks.internal.learn.newFigure( ...
    'Beer: fitted calibration winner on supplied test rows',[80 80 1460 570]);
layout=tiledlayout(TestFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout); colororder(ax,palette);
plot(ax,Axis,mean(Training,1),Color=palette(1,:),LineWidth=1.4); hold(ax,'on');
plot(ax,SelectedAxis,mean(Training(:,Search.SelectedIndices),1), ...
    Color=palette(2,:),LineWidth=3);
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Mean calibration absorbance');
legend(ax,{'Full calibration spectrum','Selected interval'},Location='best');
title(ax,sprintf('Interval %d; %d components',Search.BestIntervalIndex,Search.BestNumComponents));
ax=nexttile(layout);
display=patworks.plotting.PredictedVsActualPlot(TestResponse,Prediction, ...
    ColorBy=TestResponse,ColorMode='continuous',Colormap='viridis', ...
    ColorbarLabel='Original extract (% Plato)');
display.render(ax,Title=sprintf('Supplied test RMSE %.3g',HoldoutRMSE));

%% Interpret three different errors without treating them as
% interchangeable
% SelectionRMSE was minimized over the candidate grid and is optimistic for
% the full search. OuterRMSE uses unseen calibration rows in each outer
% fold.
% HoldoutRMSE evaluates the fitted final model on the published
% split.
% These estimates have different training sizes and sampling assumptions.
% None is a confidence interval or a guarantee for future production
% batches.

Metrics=struct('CalibrationRows',40,'VendorTestRows',20, ...
    'Variables',size(Training,2),'Intervals',numel(Search.Intervals), ...
    'Components',Search.BestNumComponents,'SelectedInterval',Search.BestIntervalIndex, ...
    'SelectedVariables',numel(Search.SelectedIndices),'SelectionRMSE',SelectionRMSE, ...
    'OuterRMSE',OuterRMSE,'HoldoutRMSE',HoldoutRMSE,'PLSFitCalls',Search.Work.PLSFitCalls);
study=struct('Training',Training,'TrainingResponse',TrainingResponse, ...
    'Test',Test,'TestResponse',TestResponse,'Axis',Axis, ...
    'TrainingIDs',TrainingIDs,'TestIDs',TestIDs,'Folds',Folds,'Search',Search, ...
    'OuterEvaluation',OuterEvaluation,'Prediction',Prediction);
assert(isequal(RandStream.getGlobalStream(),beerIntervalOriginalStream) && ...
    isequal(beerIntervalOriginalStream.State,beerIntervalOriginalState) && ...
    isequal(path,beerIntervalOriginalPath),'patworks:learn:Environment', ...
    'The lesson must preserve the caller random stream and path.');
clear beerIntervalCleanup
learnResult=struct('Name',"beerIntervalSelection",'Status',"passed", ...
    'Metrics',Metrics,'Figures',[ExplorationFigure ValidationFigure TestFigure], ...
    'Provenance',"Beer: Lars Nørgaard and coauthors; attributed bundled numeric study.");
disp(learnResult.Metrics)

%% Exercises: change a training-only question, then obtain a new test set
% 1. Compare a second interval width inside the complete inner search. What
%    changes in the outer error when the candidate grid becomes larger?
% 2. Add SNV before centering using a fresh pipeline factory. Keep the
%    physical
%    column meaning unchanged before interval selection.
% 3. Obtain independent batches before claiming calibration transfer. Do
%    not
%    repeatedly optimize these choices against the same 20 vendor test
% rows.
