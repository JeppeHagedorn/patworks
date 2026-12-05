%% Corn deployment monitoring: compare instruments with a fitted reference
% Question: do held-out instrument cohorts remain similar to an established
% m5 calibration population? Fit a descriptive BatchMonitor and a separate
% moisture predictor. Compare m5, mp5 and mp6 on the same held-out physical
% samples. There are no acquisition timestamps here: this is an instrument
% applicability illustration, not evidence of future-time drift detection.

learnSavedPath=path;
learnSavedStream=RandStream.getGlobalStream(); learnSavedState=learnSavedStream.State;
learnCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    learnSavedPath,learnSavedStream,learnSavedState));
learnFigures=gobjects(0);
palette=patworks.plotting.internal.colorMap('tab10');

%% Read the paired public corn study without changing it
% The bundled corn study supplies 80 samples, three instruments
% and moisture references. Retain the common wavelength axis and sample IDs.
% Measurements: Cargill; supplied by Mike Blackburn through Eigenvector.
% Moisture remains in
% dataset units. The other recorded responses are not used in this sheet.

data=patworks.datasets.loadStudy('corn');
master=data.Blocks.m5; y=data.y(:); wavelength=data.XAxis;
assert(size(master,1)==80 && numel(y)==80 && numel(unique(data.SampleIDs))==80, ...
    'patworks:learn:CornIdentity','Expected 80 paired corn sample identities.');

%% Declare reference and held-out cohorts before fitting
% Rows 1:60 on m5 define the reference. Rows 61:80 are held out on all
% three instruments. Each cohort contains the SAME 20 physical samples;
% pooling them would not create 60 independent test subjects. A different
% sample mix can cause a cohort shift even without an instrument change.

reference=(1:60).'; test=(61:80).';
metadata=struct('XAxis',wavelength);
cohorts={data.Blocks.m5(test,:),data.Blocks.mp5(test,:),data.Blocks.mp6(test,:)};
names={'m5 held out','mp5 held out','mp6 held out'};

%% Fit the monitor only to the allowed reference
% BatchMonitor learns its deterministic prefix, means/scales, PCA patterns,
% histogram bins and empirical distance thresholds from m5 reference rows.
% Confidence=.95 specifies an empirical reference quantile, not a guaranteed
% five-percent false-alarm rate in a new cohort. Prediction is a DIFFERENT
% interface: use compare for this monitor, never invent monitor.predict.

monitorTemplate=patworks.monitoring.BatchMonitor(NumComponents=3, ...
    Confidence=.95,NumBins=8, ...
    Preprocessing=patworks.preprocessing.StandardScaler(WithStd=false));
monitor=monitorTemplate.fit(master(reference,:),Metadata=metadata);
masterReport=monitor.compare(cohorts{1},Metadata=metadata);
mp5Report=monitor.compare(cohorts{2},Metadata=metadata);
mp6Report=monitor.compare(cohorts{3},Metadata=metadata);
reports={masterReport,mp5Report,mp6Report};

%% Fit and apply a separate fitted moisture calibration
% The predictor uses only m5 reference rows. Three PLS components are fixed
% to illustrate deployment. If selecting this count, use reference-only CV
% with NJobs=1 and keep test responses untouched. Applying it directly to
% another instrument does not perform calibration transfer. Neither a good
% prediction nor a small distance proves that a sample is universally valid.

pointTemplate=patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
    patworks.regression.PLS(NumComponents=3,Scale=false)});
point=pointTemplate.fit(master(reference,:),y(reference));
predictions=zeros(numel(test),3); errors=zeros(1,3);
for cohort=1:3
    predictions(:,cohort)=point.predict(cohorts{cohort});
    errors(cohort)=sqrt(mean((predictions(:,cohort)-y(test)).^2));
end

%% Plot cohort summaries and feature-level population shifts
% Curves show cohort mean spectra and population stability index (PSI) in
% the monitor's prefix-output feature space. The prefix preserves wavelength
% coordinates here. Histogram PSI depends on calibrated bins, pseudocounts
% and cohort size. It describes the incoming population, not an individual
% analyte contribution or the cause of an instrument difference.

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn monitoring: fitted reference cohorts','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout);
plot(ax,wavelength,mean(master(reference,:),1),'k--','DisplayName','m5 reference'); hold(ax,'on');
for cohort=1:3
    plot(ax,wavelength,mean(cohorts{cohort},1),'Color',palette(cohort,:), ...
        'DisplayName',names{cohort});
end
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Mean recorded intensity');
title(ax,'Reference and paired held-out cohorts'); legend(ax,'Location','best'); grid(ax,'on');
ax=nexttile(layout);
for cohort=1:3
    plot(ax,wavelength,reports{cohort}.PSI,'Color',palette(cohort,:), ...
        'DisplayName',names{cohort}); hold(ax,'on');
end
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Descriptive feature PSI');
title(ax,'Calibration bins; no response information used'); legend(ax,'Location','best'); grid(ax,'on');

%% Inspect sample distances beside independent prediction errors
% Q is residual distance from the fitted PCA representation, not prediction
% error. Its empirical threshold stays identical across cohorts. The plot
% uses sample identity on the horizontal axis; connecting these positions
% would not create a time series. Held-out laboratory responses are used
% only for prediction comparison, never to update the monitor or model.

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn monitoring: applicability and prediction','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout); markers={'o','s','^'};
for cohort=1:3
    scatter(ax,data.OriginalRows(test),reports{cohort}.Q,48,palette(cohort,:), ...
        markers{cohort},'DisplayName',names{cohort}); hold(ax,'on');
end
yline(ax,monitor.QThreshold,'k--','DisplayName','Empirical reference Q threshold');
xlabel(ax,'Original sample row (not time)'); ylabel(ax,'Fitted PCA Q distance');
title(ax,'Twenty paired sample identities');
legend(ax,'Location','southoutside'); grid(ax,'on');
ax=nexttile(layout);
for cohort=1:3
    scatter(ax,y(test),predictions(:,cohort),48,palette(cohort,:),markers{cohort}, ...
        'DisplayName',sprintf('%s: RMSE %.3g',names{cohort},errors(cohort))); hold(ax,'on');
end
limits=[min(y(test)),max(y(test))]; plot(ax,limits,limits,'k--','DisplayName','Identity');
xlabel(ax,'Observed moisture (dataset units)'); ylabel(ax,'Fitted prediction (dataset units)');
title(ax,'Separate moisture prediction assessment'); legend(ax,'Location','best'); grid(ax,'on');

%% Interpretation: flags prompt investigation, not automatic correction
% PSI, standardized mean shifts and Q/T^2 answer different descriptive
% questions. None is a calibrated causal diagnosis or a future false-alarm
% guarantee. Undefined T^2 cases remain explicit in each report. A shifted
% cohort needs investigation of instrument, sample mix and acquisition,
% followed by an independently evaluated change if correction is proposed.

patworks.internal.learn.styleFigures(learnFigures);
learnMetrics=struct('ReferenceSamples',60,'SamplesPerCohort',20,'PairedCohorts',3, ...
    'Channels',numel(wavelength),'TemporalValidation',false, ...
    'MasterRMSE',errors(1),'MP5RMSE',errors(2),'MP6RMSE',errors(3), ...
    'MasterMeanPSI',mean(masterReport.PSI),'MP5MeanPSI',mean(mp5Report.PSI), ...
    'MP6MeanPSI',mean(mp6Report.PSI),'MasterQExceeded',nnz(masterReport.QExceeded), ...
    'MP5QExceeded',nnz(mp5Report.QExceeded),'MP6QExceeded',nnz(mp6Report.QExceeded));

%% Exercises and retained fitted values
% Replay the reference and explain why that is an in-sample diagnostic.
% Compare different sample mixes separately from paired instrument shifts.
% Design a genuinely chronological external evaluation before making a
% monitoring-performance claim. Preserve the original reference and record
% provenance for any later model or monitor revision.

clear learnCleanup
learnResult=struct('Name',"cornDeploymentMonitoring",'Status',"passed", ...
    'Metrics',learnMetrics,'Figures',learnFigures,'Rows',struct('Reference',reference,'Test',test), ...
    'Models',struct('Point',point,'Monitor',monitor), ...
    'Reports',struct('Master',masterReport,'MP5',mp5Report,'MP6',mp6Report), ...
    'Predictions',struct('Master',predictions(:,1),'MP5',predictions(:,2),'MP6',predictions(:,3)));
disp(learnMetrics)
