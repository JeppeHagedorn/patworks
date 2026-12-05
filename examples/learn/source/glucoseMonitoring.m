%% Glucose monitoring with PLS
% Follow a calibration-to-monitoring workflow using the bundled PATworks
% fermentation data. The calibration set has paired spectra and HPLC
% glucose values. The online set contains many spectra and a separate HPLC
% time series. This MATLAB adaptation follows the upstream Learn notebook,
% fits preprocessing within folds, and explains the assumed online timing.
%
% Run patworks.setup from the project root before opening this tutorial. The main
% workflow needs MATLAB and PATworks.

assert(~isempty(which('patworks.Pipeline')), ...
    'patworks:learn:SetupRequired', ...
    'Run patworks.setup from the PATworks project root first.');
sourceURL = "https://chemotools.org/learn/pls_regression.html";
learnFigures = gobjects(0);

%% Load the paired calibration data
% Each row is one spectrum; each column is a spectral channel. The loader
% preserves the numeric wavenumber coordinates separately from the matrix.
% Only this 21-row calibration set is used to select model complexity.

[Xtrain,ytrain,trainInfo] = ...
    patworks.datasets.loadFermentationTrain(Output="matrix");
wavenumbers = trainInfo.Axis;
ytrain = ytrain(:);
assert(trainInfo.ResponseAligned && size(Xtrain,1)==numel(ytrain), ...
    'patworks:learn:CalibrationAlignment', ...
    'Calibration spectra and glucose references must be paired.');
assert(isequal(size(Xtrain),[21 1047]) && all(isfinite(Xtrain),'all'), ...
    'patworks:learn:CalibrationData','Unexpected bundled calibration data.');
assert(numel(wavenumbers)==size(Xtrain,2) && all(isfinite(ytrain)), ...
    'patworks:learn:CalibrationAxis','Check the spectral axis and responses.');
calibrationSummary = table(size(Xtrain,1),size(Xtrain,2),min(ytrain), ...
    mean(ytrain),max(ytrain),'VariableNames', ...
    {'Spectra','Channels','MinGlucose_g_L','MeanGlucose_g_L','MaxGlucose_g_L'});
disp(calibrationSummary)
disp(table((1:5).',ytrain(1:5),'VariableNames',{'CalibrationRow','Glucose_g_L'}))

%% Explore the raw spectra
% Colors encode the paired glucose concentrations. The enlarged region is a
% visual aid. The model below applies an explicit spectral selection.

glucoseColors = patworks.plotting.internal.colorMap('viridis');
learnCategoryColors = patworks.plotting.internal.colorMap('tab10');
colorIndices = 1+round(255*(ytrain-min(ytrain))/max(max(ytrain)-min(ytrain),eps));
learnFigures(end+1) = figure('Visible','on','Units','pixels','DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Name','Glucose: raw calibration spectra', ...
    'Color','w','Position',[100 100 1200 450]);
rawLayout = tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
for panel = 1:2
    ax = nexttile(rawLayout);
    traces = plot(ax,wavenumbers,Xtrain.');
    for row = 1:numel(traces)
        traces(row).Color = glucoseColors(colorIndices(row),:);
    end
    colormap(ax,glucoseColors); clim(ax,[min(ytrain) max(ytrain)]);
    colorbarHandle = colorbar(ax); colorbarHandle.Label.String = 'Glucose (g/L)';
    xlabel(ax,'Wavenumber (cm^{-1})'); ylabel(ax,'Absorbance'); grid(ax,'on');
end
title(nexttile(rawLayout,1),'All calibration channels');
ax = nexttile(rawLayout,2);
xlim(ax,[950 1500]); title(ax,'Fingerprint region: visual zoom');

%% Define fresh preprocessing and reproducible calibration folds
% Match the upstream notebook's executed code: RangeSelector(950,1500), endpoint
% linear correction, a 15-channel quadratic first derivative, and column
% mean centering. The notebook's prose also mentions 1550; its model code
% uses 1500. RangeSelector selects the nearest coordinate positions and excludes
% the end position. Savitzky-Golay differentiates with channel spacing one,
% as in the source example; the derivative unit is intensity per channel.
%
% The factory constructs a new preprocessing value for each training fold.
% Its centering statistics are learned from that fold alone. Preprocessing
% never sees a held-out spectrum during fitting. makeSplits uses a local
% random stream, so the seed does not reset MATLAB's global random stream.

preprocessingSettings = struct('XAxis',wavenumbers);
preprocessingFactory = @(settings) patworks.Pipeline({ ...
    patworks.preprocessing.RangeSelector( ...
        Start=950,End=1500,XAxis=settings.XAxis), ...
    patworks.preprocessing.LinearBaseline(), ...
    patworks.preprocessing.SavGol( ...
        Window=15,PolyOrder=2,Derivative=1), ...
    patworks.preprocessing.StandardScaler(WithStd=false)});
splits = patworks.modelSelection.makeSplits(size(Xtrain,1), ...
    Method="kfold",NumFolds=10,Seed=2300);

%% Select one through ten PLS components without preprocessing leakage
% Native PLS uses Scale=false: the chosen spectral channels are mean
% centered without autoscaling. plsPathSearch fits one largest-component
% PLS path per fold and scores its leading component models. This shares
% work within a fold while retaining independently fitted preprocessing
% between folds.
%
% The criterion is the mean of the ten fold MAEs, matching the type of
% score used in the Python search. The winner is determined by these data
% rather than hard-coding the notebook's reported six components.
% Refit=true then learns one complete pipeline from all calibration rows.

componentCounts = 1:10;
search = patworks.modelSelection.plsPathSearch( ...
    preprocessingFactory,preprocessingSettings,componentCounts,Xtrain,ytrain, ...
    Splits=splits,Scoring="mae",ModelOptions=struct('Scale',false),Refit=true);
disp(search.Results(:,{'NumComponents','MeanScore','Rank','Status'}))
fittedPipeline = search.BestEstimator;
bestComponents = search.BestNumComponents;
outOfFoldGlucose = search.BestCV.OutOfFoldPredictions;
apparentGlucose = fittedPipeline.predict(Xtrain);
assert(search.BestCV.IsPartition && all(search.BestCV.TestCounts==1), ...
    'patworks:learn:FoldCoverage','Every calibration row must be held out once.');
assert(all(isfinite(outOfFoldGlucose),'all') && all(isfinite(apparentGlucose),'all'), ...
    'patworks:learn:CalibrationPredictions','Calibration predictions must be finite.');
foldMeanMAE = search.BestScore;
pooledOOFMAE = mean(abs(outOfFoldGlucose-ytrain));
apparentMAE = mean(abs(apparentGlucose-ytrain));
fprintf('Selected %d components; mean fold MAE %.3f g/L.\n',bestComponents,foldMeanMAE);

%% Inspect the final calibration preprocessing
% Plot the prefix from the already refitted winning pipeline. This
% full-data prefix is used for future prediction; it was not reused inside
% the search. The bundled grid yields 409 selected channels because the
% nearest end position is excluded even when the exact value is absent.

fittedPreprocessing = fittedPipeline.Steps{1};
Xprocessed = fittedPreprocessing.transform(Xtrain);
processedMetadata = fittedPreprocessing.transformMetadata(struct('XAxis',wavenumbers));
selectedAxis = processedMetadata.XAxis;
assert(size(Xprocessed,2)==numel(selectedAxis) && numel(selectedAxis)==409, ...
    'patworks:learn:SelectedAxis','Selected spectral coordinates must match the data.');
learnFigures(end+1) = figure('Visible','on','Units','pixels','DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Name','Glucose: fitted preprocessing', ...
    'Color','w','Position',[100 100 1100 450]);
ax = axes(learnFigures(end));
traces = plot(ax,selectedAxis,Xprocessed.');
for row = 1:numel(traces)
    traces(row).Color = glucoseColors(colorIndices(row),:);
end
colormap(ax,glucoseColors); clim(ax,[min(ytrain) max(ytrain)]);
colorbarHandle = colorbar(ax); colorbarHandle.Label.String = 'Glucose (g/L)';
xlabel(ax,'Wavenumber (cm^{-1})'); ylabel(ax,'Centered first derivative (per channel)');
title(ax,'Selected range, linear correction, Savitzky-Golay, mean centering'); grid(ax,'on');

%% Separate cross-validation from apparent fit
% Every out-of-fold point was predicted by a model that excluded its row.
% These same folds selected the component count, so the selected OOF error
% is a tuning estimate, not an independent final performance measurement. A
% new test batch or nested validation is needed for an independent
% estimate. With only 21 calibration rows, fold errors can vary widely.
%
% Apparent predictions use the final model on its own training rows and can
% be more optimistic. The pooled OOF MAE can differ slightly from mean fold
% MAE because the ten folds have unequal sizes. Neither is an online RMSE.

learnFigures(end+1) = figure('Visible','on','Units','pixels','DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Name','Glucose: component selection and fit', ...
    'Color','w','Position',[100 100 1450 500]);
cvLayout = tiledlayout(learnFigures(end),1,3,'TileSpacing','compact');
ax = nexttile(cvLayout);
plot(ax,search.Results.NumComponents,search.Results.MeanScore,'o-','LineWidth',1.3);
hold(ax,'on'); plot(ax,bestComponents,foldMeanMAE,'p','Color',learnCategoryColors(2,:),'MarkerSize',12,'MarkerFaceColor',learnCategoryColors(2,:));
xlabel(ax,'PLS components'); ylabel(ax,'Mean fold MAE (g/L)');
title(ax,'Ten-fold component search'); grid(ax,'on'); xticks(ax,componentCounts);
xlim(ax,[min(componentCounts)-.5 max(componentCounts)+.5]);
identityLimits = [min([ytrain;outOfFoldGlucose;apparentGlucose]), ...
    max([ytrain;outOfFoldGlucose;apparentGlucose])];
scatterLimits = identityLimits+[-2 2];
ax = nexttile(cvLayout);
scatter(ax,ytrain,outOfFoldGlucose,38,'filled'); hold(ax,'on');
plot(ax,identityLimits,identityLimits,'k--');
xlabel(ax,'HPLC glucose (g/L)'); ylabel(ax,'Out-of-fold prediction (g/L)');
title(ax,{'OOF: used to select components',sprintf('Pooled MAE %.3f g/L',pooledOOFMAE)});
axis(ax,'equal'); axis(ax,'square');
xlim(ax,scatterLimits); ylim(ax,scatterLimits); grid(ax,'on');
ax = nexttile(cvLayout);
scatter(ax,ytrain,apparentGlucose,38,'filled'); hold(ax,'on');
plot(ax,identityLimits,identityLimits,'k--');
xlabel(ax,'HPLC glucose (g/L)'); ylabel(ax,'Training-set prediction (g/L)');
title(ax,{'Apparent fit: all calibration rows',sprintf('MAE %.3f g/L',apparentMAE)});
axis(ax,'equal'); axis(ax,'square');
xlim(ax,scatterLimits); ylim(ax,scatterLimits); grid(ax,'on');

%% Apply the fitted pipeline to the online spectra
% Do not refit centering, preprocessing or PLS on the online batch. The
% separate HPLC table has 34 rows, not 1629 paired responses. Its actual
% time column is preserved. Row numbers cannot be used as response matches.

[Xonline,onlineHPLC,onlineInfo] = ...
    patworks.datasets.loadFermentationTest(Output="matrix");
assert(isequal(size(Xonline),[1629 1047]) && size(onlineHPLC,1)==34, ...
    'patworks:learn:OnlineData','Unexpected bundled online data dimensions.');
assert(~onlineInfo.ResponseAligned && isequal(onlineInfo.Axis,wavenumbers), ...
    'patworks:learn:OnlineAxis','Online and calibration spectral axes must match.');
onlineGlucose = fittedPipeline.predict(Xonline);
assert(isequal(size(onlineGlucose),[1629 1]) && all(isfinite(onlineGlucose)), ...
    'patworks:learn:OnlinePredictions','All online spectra need finite predictions.');
timeColumn = find(onlineInfo.ResponseNames=="time");
glucoseColumn = find(onlineInfo.ResponseNames=="glucose");
assert(isscalar(timeColumn) && isscalar(glucoseColumn), ...
    'patworks:learn:HPLCColumns','Expected explicit HPLC time and glucose columns.');
hplcTimeHours = onlineHPLC(:,timeColumn);
hplcGlucose = onlineHPLC(:,glucoseColumn);

%% View the trajectory with an explicit acquisition-time assumption
% The upstream plotting code assumes a 1.25-minute spectral cadence; its
% prose elsewhere also mentions 1.5 minutes. These files supply no
% per-spectrum timestamps. Use 1.25 minutes and a zero start solely for
% this illustration. The first spectrum is at assumed time zero, followed
% by exact cadence steps. The HPLC samples retain the recorded times in
% hours and unmodified glucose.
%
% A visual overlay does not validate temporal pairing. We do not add the
% upstream plot's 4 g/L HPLC offset, interpolate reference labels, shift
% times to improve agreement, or calculate an online prediction error.
% Confirm the acquisition clock and sampling correspondence before
% quantitative scoring.

assumedCadenceMinutes = 1.25;
assumedSpectralTimeHours = (0:size(Xonline,1)-1).'*assumedCadenceMinutes/60;
displayRows = unique(round(linspace(1,size(Xonline,1),45)));
onlineShown = fittedPreprocessing.transform(Xonline(displayRows,:));
onlineColorIndices = 1+round(255*(onlineGlucose-min(onlineGlucose))/ ...
    max(max(onlineGlucose)-min(onlineGlucose),eps));
learnFigures(end+1) = figure('Visible','on','Units','pixels','DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Name','Glucose: fitted online predictions', ...
    'Color','w','Position',[100 100 1450 500]);
onlineLayout = tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax = nexttile(onlineLayout);
traces = plot(ax,selectedAxis,onlineShown.');
for row = 1:numel(traces)
    traces(row).Color = glucoseColors(onlineColorIndices(displayRows(row)),:);
end
colormap(ax,glucoseColors); clim(ax,[min(onlineGlucose) max(onlineGlucose)]);
colorbarHandle = colorbar(ax); colorbarHandle.Label.String = 'Predicted glucose (g/L)';
xlabel(ax,'Wavenumber (cm^{-1})'); ylabel(ax,'Centered first derivative (per channel)');
title(ax,'45 displayed spectra; all 1629 predicted'); grid(ax,'on');
ax = nexttile(onlineLayout);
plot(ax,assumedSpectralTimeHours,onlineGlucose,'LineWidth',1.3); hold(ax,'on');
plot(ax,hplcTimeHours,hplcGlucose,'o','Color',learnCategoryColors(2,:),'MarkerFaceColor',learnCategoryColors(2,:));
xlabel(ax,'Time (h)'); ylabel(ax,'Glucose (g/L)'); grid(ax,'on');
title(ax,{'Online trajectory: illustrative timing','HPLC measurements shown without an offset'});
legend(ax,{'PLS: assumed 1.25 min cadence, zero origin','HPLC: recorded reference times'}, ...
    'Location','best');

%% Keep the fitted model and recorded observations
% fittedPipeline accepts new raw spectra with the same channel order. Keep
% it together with wavenumbers and the dataset provenance. The online plot
% remains an application example until the two acquisition clocks are
% aligned. The original chemotools Learn notebook is at sourceURL.

learnMetrics = struct('CalibrationRows',size(Xtrain,1), ...
    'InputChannels',size(Xtrain,2),'SelectedChannels',numel(selectedAxis), ...
    'NumFolds',numel(splits),'CandidateComponents',componentCounts, ...
    'BestNumComponents',bestComponents,'CVFoldMeanMAE_g_L',foldMeanMAE, ...
    'PooledOOFMAE_g_L',pooledOOFMAE,'ApparentMAE_g_L',apparentMAE, ...
    'OnlineSpectraRows',size(Xonline,1),'OnlineHPLCRows',size(onlineHPLC,1), ...
    'AssumedCadenceMinutes',assumedCadenceMinutes,'OnlineAlignmentValidated',false, ...
    'PreprocessingFitCalls',search.Work.PreprocessingFitCalls, ...
    'PLSFitCalls',search.Work.PLSFitCalls);
patworks.internal.learn.styleFigures(learnFigures);
learnResult = struct('Name',"glucoseMonitoring",'Status',"passed", ...
    'Metrics',learnMetrics,'Figures',learnFigures,'SourceURL',sourceURL, ...
    'SourceCommit',trainInfo.SourceCommit);
disp(learnMetrics)

