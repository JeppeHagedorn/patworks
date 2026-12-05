%% Corn multiblock fusion: align samples before joining instruments
% Question: does combining three paired instrument blocks help predict
% moisture compared with individual instruments? Fit three fixed-complexity
% procedures on the same training identities: m5 alone, mp5 alone, and all
% three blocks. The fused model requires ALL three instruments at prediction;
% it is not a transfer procedure for a single available slave spectrum.

learnSavedPath=path;
learnSavedStream=RandStream.getGlobalStream(); learnSavedState=learnSavedStream.State;
learnCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    learnSavedPath,learnSavedStream,learnSavedState));
learnFigures=gobjects(0);
palette=patworks.plotting.internal.colorMap('tab10');
continuous=patworks.plotting.internal.colorMap('viridis');

%% Read paired public data and retain sample identities
% The bundled corn study contains the same 80 physical samples on
% m5, mp5 and mp6. Its wavelength axis is in nm. The loader retains original
% row identities and returns moisture as y. Dataset units are preserved.
% Measurements: Cargill; supplied by Mike Blackburn through Eigenvector.
% Do not concatenate unrelated rows merely because their matrix sizes agree.

data=patworks.datasets.loadStudy('corn');
y=data.y(:); ids=string(data.SampleIDs(:)); wavelength=data.XAxis;
assert(numel(y)==80 && numel(unique(ids))==80, ...
    'patworks:learn:CornIdentity','Expected 80 unique paired identities.');

%% Split before any centering or block scaling
% Rows 1:60 train every procedure and rows 61:80 are held out. This is a
% declared reproducible row split, not a randomized prospective trial.
% Components are fixed at three. Tuning would need complete block-aware
% training splits; ordinary numeric crossValidate is not a block-input API.
% Use NJobs=1 when adding training-only searches in an exercise.

train=(1:60).'; test=(61:80).'; components=3;
metadata=struct('XAxis',wavelength);

%% Fit individual instrument baselines
% Each baseline retains its own training mean and regression parameters.
% The held-out means and reference responses never enter either fit.

pointTemplate=patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
    patworks.regression.PLS(NumComponents=components,Scale=false)});
m5Model=pointTemplate.fit(data.Blocks.m5(train,:),y(train));
mp5Model=pointTemplate.fit(data.Blocks.mp5(train,:),y(train));
m5Prediction=m5Model.predict(data.Blocks.m5(test,:));
mp5Prediction=mp5Model.predict(data.Blocks.mp5(test,:));

%% Fit a named-block model with explicit response identities
% Each block carries its own Data, SampleIDs and feature metadata. Strict
% joining rejects missing or duplicate sample identities. Default per-block
% prefixes mean-center using training rows. Unit-variance block scaling
% divides by each processed block's total sample standard deviation; these
% scale factors remain fitted when test blocks arrive.

trainBlocks=struct(); names={'m5','mp5','mp6'};
for block=1:numel(names)
    name=names{block};
    trainBlocks.(name)=struct('Data',data.Blocks.(name)(train,:), ...
        'SampleIDs',ids(train),'Metadata',metadata);
end
fusionTemplate=patworks.regression.MultiBlockRegressor( ...
    Estimator=patworks.regression.PLS(NumComponents=components,Scale=false), ...
    Join="strict",BlockScaling="unit-variance");
fused=fusionTemplate.fit(trainBlocks,y(train),SampleIDs=ids(train));

%% Predict after deliberately reordering incoming blocks
% The first block requests output order. The other instruments are supplied
% in different orders together with their IDs. The fitted model aligns them
% BEFORE applying their retained prefixes. It neither estimates new means
% nor silently aligns rows by position. Keep Data and IDs together.

testBlocks=struct(); orders={test,flipud(test),circshift(test,3)};
for block=1:numel(names)
    name=names{block}; rows=orders{block};
    testBlocks.(name)=struct('Data',data.Blocks.(name)(rows,:), ...
        'SampleIDs',ids(rows),'Metadata',metadata);
end
[fusionPrediction,predictionIDs]=fused.predict(testBlocks);
assert(isequal(predictionIDs,ids(test)),'patworks:learn:PredictionIdentity', ...
    'Prediction order must match requested m5 sample identities.');
[~,observedRows]=ismember(predictionIDs,ids);
observed=y(observedRows);
errors=[sqrt(mean((m5Prediction-y(test)).^2)), ...
    sqrt(mean((mp5Prediction-y(test)).^2)),sqrt(mean((fusionPrediction-observed).^2))];

%% Plot the paired information and held-out comparison
% Mean spectra summarize TRAINING rows only. A second panel checks the
% identity join by plotting returned row positions against the requested
% order. Error comparisons use exactly the same 20 physical samples.

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn fusion: training information and identity','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout);
for block=1:numel(names)
    plot(ax,wavelength,mean(data.Blocks.(names{block})(train,:),1), ...
        'Color',palette(block,:),'DisplayName',names{block}); hold(ax,'on');
end
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Mean recorded intensity');
title(ax,'Training rows only, separate instrument blocks'); legend(ax,'Location','best'); grid(ax,'on');
ax=nexttile(layout);
scatter(ax,1:numel(test),observedRows,60,observed,'filled');
colormap(ax,continuous); cb=colorbar(ax); cb.Label.String='Moisture (dataset units)';
xlabel(ax,'Requested test position'); ylabel(ax,'Returned original sample row');
title(ax,'IDs survive different incoming row orders'); grid(ax,'on');

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn fusion: fitted held-out models','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout); predictions=[m5Prediction,mp5Prediction,fusionPrediction];
labels={'m5 only','mp5 only','Three-block fusion'}; markers={'o','s','^'};
for model=1:3
    scatter(ax,observed,predictions(:,model),48,palette(model,:),markers{model}, ...
        'DisplayName',labels{model}); hold(ax,'on');
end
limits=[min(observed),max(observed)]; plot(ax,limits,limits,'k--','DisplayName','Identity');
xlabel(ax,'Observed moisture (dataset units)'); ylabel(ax,'Prediction (dataset units)');
title(ax,'Same held-out identities'); legend(ax,'Location','best'); grid(ax,'on');
ax=nexttile(layout); bars=bar(ax,errors,'FaceColor','flat'); bars.CData=palette(1:3,:);
xticks(ax,1:3); xticklabels(ax,{'m5','mp5','Fusion'}); xtickangle(ax,0);
ylabel(ax,'Held-out RMSE (dataset units)');
title(ax,'Extra instruments need measured benefit'); grid(ax,'on');

%% Interpretation: information and measurement cost
% Three instruments can provide redundant as well as complementary signal.
% Block scaling defines how they enter the joint model; it does not ensure
% equal predictive information. The fused model uses more measurements per
% sample. The smallest error on this one split is not a general ranking,
% and test errors must not choose a new scaling or component count.

patworks.internal.learn.styleFigures(learnFigures);
learnMetrics=struct('TrainingRows',60,'TestRows',20,'Blocks',3,'PLSComponents',components, ...
    'ChannelsPerBlock',numel(wavelength),'JoinedChannels',fused.NumFeaturesIn, ...
    'M5RMSE',errors(1),'MP5RMSE',errors(2),'FusionRMSE',errors(3), ...
    'PredictionIdentityPreserved',isequal(predictionIDs,ids(test)));

%% Exercises and retained models
% Repeat the experiment with a predeclared block removed, retaining the same
% split. Compare block scaling inside a nested block-aware training loop.
% Deliberately remove an ID from an incoming block and inspect the strict
% join error. Never fix that error by independently sorting only the data.

clear learnCleanup
learnResult=struct('Name',"cornMultiblockFusion",'Status',"passed", ...
    'Metrics',learnMetrics,'Figures',learnFigures,'Rows',struct('Train',train,'Test',test), ...
    'Models',struct('M5',m5Model,'MP5',mp5Model,'Fused',fused), ...
    'Predictions',struct('M5',m5Prediction,'MP5',mp5Prediction, ...
        'Fused',fusionPrediction,'SampleIDs',predictionIDs));
disp(learnMetrics)
