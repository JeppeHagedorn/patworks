%beerSelectionStability - Ask whether selected beer intervals are stable
%   Rerun a complete interval/component selection on six calibration
%   subsamples. Selection frequency is a training-resampling description,
%   separate from prediction error and from wavelength significance.

%% The problem: does a selected region survive changes in training rows?
% Two intervals can predict similarly when neighboring channels are
% strongly
% correlated. A single selected mask hides this ambiguity. Here the unit of
% selection is a whole spectral interval; every channel in that interval
% receives the same mask even when only some channels carry useful signal.
%
% Objectives: resample calibration rows, rerun the entire selector, compare
% support masks, and keep the published holdout separate from stability
% tuning.
% Inspiration: the PLS_Toolbox beer demonstration. Measurements: Lars
% Nørgaard and coauthors; see the bundled dataset provenance.

beerStabilityOriginalStream=RandStream.getGlobalStream();
beerStabilityOriginalState=beerStabilityOriginalStream.State;
beerStabilityOriginalPath=path;
beerStabilityCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    beerStabilityOriginalPath,beerStabilityOriginalStream,beerStabilityOriginalState));

%% Load calibration and published test blocks with their original split
% The numeric study is bundled with source attribution. Source paths are
% removed from the working data record. Test rows are absent from the
% resampling matrix and the selector callback.

Beer=patworks.datasets.loadStudy("beer");
Beer=rmfield(Beer,'SourceFile');
Training=Beer.X; TrainingResponse=Beer.y;
Test=Beer.XTest; TestResponse=Beer.yTest; Axis=Beer.XAxis;
TrainingIDs="calibration:"+string((1:size(Training,1)).');
TestIDs="vendor-test:"+string((1:size(Test,1)).');
Metadata=struct('XAxis',Axis);
palette=patworks.plotting.internal.colorMap('tab10');
continuous=patworks.plotting.internal.colorMap('viridis');

%% Fix the interval grid, subsampling fraction and component choices
% Six seeded subsamples each retain 75 percent of the 40 calibration rows
% without replacement. This is deliberately small for an interactive
% lesson.
% It gives a coarse frequency resolution of one sixth, not a precise
% estimate.
% Each callback creates its own folds, centering and component-path search.

NumResamples=6; SampleFraction=.75; IntervalWidth=ceil(size(Training,2)/8);
Stability=patworks.modelSelection.selectionStability(@patworks.internal.learn.selectBeerSubsample, ...
    Training,TrainingResponse,NumResamples=NumResamples, ...
    SampleFraction=SampleFraction,Threshold=.8,Seed=7220, ...
    Metadata=Metadata,SampleMetadata=struct('CalibrationRow',(1:40).'), ...
    ErrorAction='error',NJobs=1);
assert(Stability.SuccessfulResamples==NumResamples, ...
    'patworks:learn:Stability','All declared teaching subsamples must succeed.');

%% Inspect complete support masks in physical wavelength coordinates
% A horizontal stripe shows a whole interval selected for one subsample.
% The display contains no individual-wavelength hypothesis tests. A channel
% can have high frequency because it belongs to the same selected interval
% as a useful neighboring channel.

MaskFigure=patworks.internal.learn.newFigure( ...
    'Beer: complete interval selection on subsamples',[90 90 1460 720]);
layout=tiledlayout(MaskFigure,2,1,TileSpacing='compact',Padding='compact');
ax=nexttile(layout);
imagesc(ax,Axis,1:NumResamples,double(Stability.Supports),[0 1]);
colormap(ax,palette([8 1],:)); cb=colorbar(ax); cb.Ticks=[0 1];
cb.TickLabels={'Not selected','Selected'};
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Calibration subsample');
title(ax,'Whole intervals; each row is a complete refitted search');
ax=nexttile(layout);
plot(ax,Axis,Stability.SelectionFrequency,Color=palette(1,:),LineWidth=1.6);
yline(ax,Stability.Threshold,'--',Color=palette(2,:));
ylim(ax,[0 1.05]); xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Selection frequency');
title(ax,'Descriptive frequency among six successful subsamples');

%% Compare selected sets using Jaccard agreement
% Jaccard agreement is intersection size divided by union size. It is one
% when masks are identical and zero for disjoint selected intervals.
% Adjacent
% nonoverlapping windows have zero agreement even if their chemistry is
% redundant. The statistic measures support overlap, not predictive value.

AgreementFigure=patworks.internal.learn.newFigure( ...
    'Beer: support agreement and selected size',[90 90 1460 720]);
layout=tiledlayout(AgreementFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout); imagesc(ax,Stability.PairwiseJaccard,[0 1]);
axis(ax,'image'); colormap(ax,continuous); colorbar(ax);
xlabel(ax,'Successful subsample'); ylabel(ax,'Successful subsample');
title(ax,sprintf('Mean pairwise Jaccard %.2f',Stability.MeanPairwiseJaccard));
ax=nexttile(layout); bar(ax,1:NumResamples,Stability.SelectedCounts,FaceColor=palette(1,:));
xlabel(ax,'Calibration subsample'); ylabel(ax,'Selected original columns');
title(ax,'The final partial interval can contain fewer channels');

%% Fit the predeclared selector afresh on all calibration rows
% The .8 frequency threshold above is a display summary. It is not used to
% construct a new stable-feature model. That additional modelling choice
% would require complete outer validation of the stability-selection
% recipe.
% Instead, fit the original interval selector on all 40 calibration rows.

Folds=patworks.modelSelection.makeSplits(40,NumFolds=3,Seed=7221);
Search=patworks.modelSelection.intervalPLSSearch(Training,TrainingResponse, ...
    Width=IntervalWidth,Components=1:5,Splits=Folds, ...
    PreprocessingFactory=@(~) patworks.preprocessing.StandardScaler(WithStd=false), ...
    ModelOptions=struct('Scale',false),Metadata=Metadata,NJobs=1,ErrorAction='error');
Model=Search.BestEstimator;

%% Evaluate the fitted full-calibration selection on the published holdout
% The supplied 20-row holdout is used for prediction and scoring only now.
% Stability is neither an independent validation score nor a certificate
% that
% a region is chemically causal. High stability can coexist with poor test
% prediction; low stability can coexist with interchangeable useful
% regions.

Prediction=Model.predict(Test);
HoldoutRMSE=patworks.metrics.rmse(TestResponse,Prediction);
TestFigure=patworks.internal.learn.newFigure( ...
    'Beer: prediction evidence is a separate question',[90 90 1460 720]);
layout=tiledlayout(TestFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout);
display=patworks.plotting.PredictedVsActualPlot(TestResponse,Prediction, ...
    ColorBy=TestResponse,ColorMode='continuous',Colormap='viridis', ...
    ColorbarLabel='Original extract (% Plato)');
display.render(ax,Title=sprintf('Fitted selector: test RMSE %.3g',HoldoutRMSE));
ax=nexttile(layout); hold(ax,'on');
plot(ax,Axis,Stability.SelectionFrequency,Color=palette(1,:),LineWidth=1.5);
plot(ax,Axis,double(Search.SupportMask),'--',Color=palette(2,:),LineWidth=1.3);
ylim(ax,[-.05 1.08]); xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Frequency / selected mask');
legend(ax,{'Subsample frequency','Final calibration selection'},Location='best');
title(ax,'A final selected region is not a significance map');

%% Retain a compact, reproducible account of the experiment
% The results table contains counts and summary scores, not copied spectra.
% Useful matrices and fitted values remain in the workspace for inspection.
% Native NJobs=1 keeps tutorial rendering deterministic without starting a
% pool. Parallel performance is a separate workload-dependent question.

Metrics=struct('CalibrationRows',size(Training,1),'VendorTestRows',size(Test,1), ...
    'Variables',size(Training,2),'Resamples',NumResamples, ...
    'SuccessfulResamples',Stability.SuccessfulResamples, ...
    'SubsampleRows',30,'MeanPairwiseJaccard',Stability.MeanPairwiseJaccard, ...
    'SelectedVariables',numel(Search.SelectedIndices),'HoldoutRMSE',HoldoutRMSE, ...
    'Interpretation',"Training-resampling frequency; neither p-values nor independent prediction accuracy");
study=struct('Training',Training,'TrainingResponse',TrainingResponse, ...
    'Test',Test,'TestResponse',TestResponse,'Axis',Axis, ...
    'TrainingIDs',TrainingIDs,'TestIDs',TestIDs,'Stability',Stability, ...
    'Search',Search,'Prediction',Prediction);
assert(isequal(RandStream.getGlobalStream(),beerStabilityOriginalStream) && ...
    isequal(beerStabilityOriginalStream.State,beerStabilityOriginalState) && ...
    isequal(path,beerStabilityOriginalPath),'patworks:learn:Environment', ...
    'The lesson must preserve the caller random stream and path.');
clear beerStabilityCleanup
learnResult=struct('Name',"beerSelectionStability",'Status',"passed", ...
    'Metrics',Metrics,'Figures',[MaskFigure AgreementFigure TestFigure], ...
    'Provenance',"Beer: Lars Nørgaard and coauthors; attributed bundled numeric study.");
disp(learnResult.Metrics)

%% Exercises: investigate ambiguity without changing the test question
% 1. Increase to 30 subsamples and compare the frequency resolution. Repeat
%    the study with another seed rather than treating six draws as precise.
% 2. Compare overlapping windows. Why can Jaccard increase even when the
%    prediction information has barely changed?
% 3. If you build a model from a frequency threshold, place the entire
%    resampling-and-threshold procedure inside fresh outer training folds.
