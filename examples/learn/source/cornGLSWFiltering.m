%% Corn GLSW: learn nuisance directions from independent standards
% Question: can a filter learned from paired instruments attenuate their
% differences without discarding useful moisture information? Compare a
% master calibration used directly on mp5 with a calibration learned after
% generalized least squares weighting (GLSW). Improvement is an observation
% to measure, not an assumption of the method.

learnSavedPath=path;
learnSavedStream=RandStream.getGlobalStream(); learnSavedState=learnSavedStream.State;
learnCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    learnSavedPath,learnSavedStream,learnSavedState));
learnFigures=gobjects(0);
palette=patworks.plotting.internal.colorMap('tab10');
continuous=patworks.plotting.internal.colorMap('viridis');

%% Public data, response units and provenance
% The bundled corn study was measured at Cargill and supplied by Mike
% Blackburn through Eigenvector. Rows are paired samples on m5, mp5 and
% mp6. Here m5 supplies calibration and
% mp5 is the instrument to which the procedure is applied. Moisture is the
% first response, retained in dataset units rather than assumed percentages.

data=patworks.datasets.loadStudy('corn');
master=data.Blocks.m5; slave=data.Blocks.mp5; y=data.y(:); wavelength=data.XAxis;
assert(size(master,1)==80 && isequal(size(master),size(slave)) && numel(y)==80, ...
    'patworks:learn:CornPairing','Expected 80 paired corn samples.');

%% Keep calibration, paired standards and test rows separate
% Rows 1:40 fit regressors, 41:60 provide instrument differences, and 61:80
% measure held-out error. No test spectra or responses select alpha or the
% component count. This fixed row split illustrates the protocol; establish
% representative, independent campaigns before using it operationally.

calibration=(1:40).'; standards=(41:60).'; test=(61:80).';
alpha=.1; components=3;

%% Fit a bounded paired GLSW filter
% Paired mode forms mp5-minus-m5 differences. Center=false includes the
% mean difference in the nuisance second moment. ApplyMean=false applies the
% SAME linear filter to both instruments. The filter is a weighting, not
% a physical inverse of the instrument. Relative normalization divides
% nuisance eigenvalues by their maximum, making alpha dimensionless in
% this convention. Alpha is fixed here; small alpha attenuates more strongly.

filterTemplate=patworks.preprocessing.GLSW( ...
    Mode="paired",Alpha=alpha,Normalization="relative", ...
    Center=false,ApplyMean=false,NumComponents=10);
filter=filterTemplate.fit(slave(standards,:), ...
    Metadata=struct('XReference',master(standards,:)));
masterFiltered=filter.transform(master(calibration,:));

%% Calibrate raw and filtered predictors using only calibration rows
% Every point model contains its own fitted centering. Fixed three-component
% native PLS keeps this comparison focused on the nuisance filter. For
% tuning, place all response-driven choices inside training CV with NJobs=1;
% independent standards can be a declared external calibration resource.
% Never learn the filter from the held-out batch being evaluated.

pointTemplate=patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
    patworks.regression.PLS(NumComponents=components,Scale=false)});
rawPoint=pointTemplate.fit(master(calibration,:),y(calibration));
filteredPoint=pointTemplate.fit(masterFiltered,y(calibration));
rawPrediction=rawPoint.predict(slave(test,:));
filteredPrediction=filteredPoint.predict(filter.transform(slave(test,:)));
masterPrediction=filteredPoint.predict(filter.transform(master(test,:)));
rawRMSE=sqrt(mean((rawPrediction-y(test)).^2));
filteredRMSE=sqrt(mean((filteredPrediction-y(test)).^2));
masterRMSE=sqrt(mean((masterPrediction-y(test)).^2));
rawDifferences=slave(standards,:)-master(standards,:);
filteredDifferences=filter.transform(slave(standards,:))-filter.transform(master(standards,:));

%% Inspect what the filter attenuates
% The left panel displays only standards used to learn the filter. It is a
% diagnostic, not independent evidence of predictive performance. Thin
% nuisance factors avoid constructing a dense 700-by-700 filter matrix.

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn GLSW: paired nuisance information','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout);
plot(ax,wavelength,sqrt(mean(rawDifferences.^2,1)),'Color',palette(1,:),'LineWidth',1.4);
hold(ax,'on');
plot(ax,wavelength,sqrt(mean(filteredDifferences.^2,1)),'Color',palette(2,:),'LineWidth',1.4);
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'RMS paired spectral difference');
title(ax,'Standards-only diagnostic'); legend(ax,{'Raw','Both instruments filtered'},'Location','best');
grid(ax,'on'); ax=nexttile(layout);
scatter(ax,1:numel(filter.Attenuations),filter.Attenuations,65, ...
    filter.Eigenvalues,'filled'); colormap(ax,continuous); colorbar(ax);
xlabel(ax,'Retained nuisance direction'); ylabel(ax,'Multiplicative attenuation');
title(ax,'Color: uncentered nuisance eigenvalue'); ylim(ax,[0 1.05]); grid(ax,'on');

%% Evaluate held-out predictions with unchanged sample identity
% The raw and filtered procedures use the same 20 test samples. The m5
% result indicates same-instrument performance of the filtered calibration.
% A lower standards discrepancy alone cannot establish a better regressor.

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn GLSW: independent prediction comparison','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout);
scatter(ax,y(test),rawPrediction,48,palette(1,:),'o','DisplayName','Raw mp5'); hold(ax,'on');
scatter(ax,y(test),filteredPrediction,48,palette(2,:),'s','DisplayName','GLSW mp5');
limits=[min(y(test)),max(y(test))]; plot(ax,limits,limits,'k--','DisplayName','Identity');
xlabel(ax,'Observed moisture (dataset units)'); ylabel(ax,'Predicted moisture (dataset units)');
title(ax,'Fitted procedures on held-out rows'); legend(ax,'Location','best'); grid(ax,'on');
ax=nexttile(layout); bars=bar(ax,[rawRMSE filteredRMSE masterRMSE],'FaceColor','flat');
bars.CData=palette(1:3,:); xticks(ax,1:3); xticklabels(ax,{'Raw mp5','GLSW mp5','GLSW m5'});
ylabel(ax,'Held-out RMSE (dataset units)'); title(ax,'Report every comparison'); grid(ax,'on');

%% Interpretation: nuisance attenuation can remove analyte signal
% GLSW encodes a scientific assumption: measured paired differences identify
% unwanted variation. Real sample chemistry, pairing errors or unrelated
% changes in standards can violate it. Strong weighting can remove useful
% moisture information too. These errors describe this fixed split; they
% are not a guarantee for a new instrument, campaign or response.

patworks.internal.learn.styleFigures(learnFigures);
learnMetrics=struct('CalibrationRows',40,'StandardRows',20,'TestRows',20, ...
    'Channels',size(master,2),'Alpha',alpha,'PLSComponents',components, ...
    'NuisanceDirections',numel(filter.Attenuations),'UnfilteredRMSE',rawRMSE, ...
    'FilteredRMSE',filteredRMSE,'FilteredMasterRMSE',masterRMSE, ...
    'StandardRMSBefore',sqrt(mean(rawDifferences.^2,'all')), ...
    'StandardRMSAfter',sqrt(mean(filteredDifferences.^2,'all')));

%% Exercises and fitted handoff
% Use standards-only or nested development validation to compare a small
% alpha grid. Compare paired centering conventions explicitly. Repeat on
% mp6 without claiming that an alpha selected for mp5 must transfer.
% Deployment retains BOTH Filter and Filtered; call transform, then predict.

clear learnCleanup
learnResult=struct('Name',"cornGLSWFiltering",'Status',"passed", ...
    'Metrics',learnMetrics,'Figures',learnFigures, ...
    'Rows',struct('Calibration',calibration,'Standards',standards,'Test',test), ...
    'Models',struct('Raw',rawPoint,'Filtered',filteredPoint,'Filter',filter), ...
    'Predictions',struct('Raw',rawPrediction,'Filtered',filteredPrediction,'Master',masterPrediction));
disp(learnMetrics)
