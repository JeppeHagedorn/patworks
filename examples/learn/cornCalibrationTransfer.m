%% Corn calibration transfer: preserve a master model
% Question: can paired standards make a master-instrument calibration useful
% on another instrument? Compare uncorrected transfer, global direct
% standardization (DS), and local piecewise DS (PDS). The model, transfer
% standards and held-out prediction rows have separate roles.
%
% Run patworks.setup first. This sheet reads the bundled public corn study,
% measured at Cargill and supplied by Mike Blackburn through Eigenvector.
% All calculations use native PATworks. Three PLS components and the PDS
% window are fixed illustrations, not settings selected on the test rows.

learnSavedPath=path;
learnSavedStream=RandStream.getGlobalStream(); learnSavedState=learnSavedStream.State;
learnCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    learnSavedPath,learnSavedStream,learnSavedState));
learnFigures=gobjects(0);
palette=patworks.plotting.internal.colorMap('tab10');

%% Data and provenance: three paired instruments
% Corn has 80 samples measured on m5, mp5 and mp6, with 700 wavelengths
% from 1100 to 2498 nm. The loader preserves paired sample identities.
% Here m5 is the source/master and mp5 is the target/slave. Moisture is
% response one; report dataset units because a unit conversion is not given.

data=patworks.datasets.loadStudy('corn');
master=data.Blocks.m5; slave=data.Blocks.mp5; y=data.y(:); wavelength=data.XAxis;
assert(size(master,1)==80 && isequal(size(master),size(slave)) && numel(y)==80, ...
    'patworks:learn:CornPairing','Expected 80 paired corn samples.');
assert(numel(wavelength)==size(master,2) && numel(unique(data.SampleIDs))==80, ...
    'patworks:learn:CornIdentity','Wavelengths and unique sample identities must align.');

%% Declare disjoint calibration, standards and test rows
% Rows 1:40 fit the moisture model, 41:60 fit transfer maps, and 61:80
% evaluate fitted predictions. Row order is a reproducible illustrative
% split, not a claim of randomized prospective sampling. Standards use
% paired spectra without their moisture responses. They never include test
% rows. In practice choose representative standards before examining errors.

calibration=(1:40).'; standards=(41:60).'; test=(61:80).';
assert(isempty(intersect(calibration,standards)) && isempty(intersect(standards,test)), ...
    'patworks:learn:CornSplit','The three roles must remain disjoint.');

%% Fit the master calibration once
% Mean centering is fitted on the 40 master calibration rows. The retained
% pipeline accepts spectra in the master coordinate system. For component
% selection, use training-only CV with NJobs=1; the fixed count here keeps
% this sheet focused on transfer. These are native serial fits.

pointTemplate=patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
    patworks.regression.PLS(NumComponents=3,Scale=false)});
point=pointTemplate.fit(master(calibration,:),y(calibration));

%% Learn target-to-source maps on paired standards
% The direction matters: fit on target spectra and supply matching source
% spectra through Metadata.XSource. DS learns a minimum-norm global linear
% map. PDS learns one local PLS map per source wavelength. WindowLength=3
% is a half-width, giving seven channels in an interior window. Band storage
% retains only those local coefficients. No held-out responses tune either.

paired=struct('XSource',master(standards,:));
dsTemplate=patworks.adaptation.DirectStandardization();
ds=dsTemplate.fit(slave(standards,:),Metadata=paired);
pdsTemplate=patworks.adaptation.PiecewiseDirectStandardization( ...
    WindowLength=3,NumComponents=2,Storage="band");
pds=pdsTemplate.fit(slave(standards,:),Metadata=paired);
masterPrediction=point.predict(master(test,:));
uncorrected=point.predict(slave(test,:));
dsPrediction=point.predict(ds.transform(slave(test,:)));
pdsPrediction=point.predict(pds.transform(slave(test,:)));
errors=[sqrt(mean((masterPrediction-y(test)).^2)), ...
    sqrt(mean((uncorrected-y(test)).^2)),sqrt(mean((dsPrediction-y(test)).^2)), ...
    sqrt(mean((pdsPrediction-y(test)).^2))];

%% Plot paired spectra and fitted held-out predictions
% The displayed pair is a test sample: it is transformed, never fitted.
% A good spectral match does not guarantee a better moisture prediction.
% Colors distinguish procedures rather than implying a continuous quantity.

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn: paired transfer spectra','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout); row=test(1);
plot(ax,wavelength,master(row,:),'Color',palette(1,:)); hold(ax,'on');
plot(ax,wavelength,slave(row,:),'Color',palette(2,:));
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Recorded spectral intensity');
title(ax,'One held-out paired sample: before transfer');
legend(ax,{'m5 master','mp5 slave'},'Location','best'); grid(ax,'on');
ax=nexttile(layout);
plot(ax,wavelength,master(row,:),'Color',palette(1,:)); hold(ax,'on');
plot(ax,wavelength,ds.transform(slave(row,:)),'Color',palette(3,:));
plot(ax,wavelength,pds.transform(slave(row,:)),'Color',palette(4,:));
xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Master-coordinate intensity');
title(ax,'Apply the fitted maps to that same test sample');
legend(ax,{'m5 reference','DS(mp5)','PDS(mp5)'},'Location','best'); grid(ax,'on');

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Corn: independent transfer comparison','Color','w', ...
    'Position',[100 100 1200 480]);
layout=tiledlayout(learnFigures(end),1,2,'TileSpacing','compact');
ax=nexttile(layout); predictions=[uncorrected,dsPrediction,pdsPrediction];
markers={'o','s','^'}; labels={'Uncorrected mp5','DS then master PLS','PDS then master PLS'};
for method=1:3
    scatter(ax,y(test),predictions(:,method),45,palette(method+1,:),markers{method}, ...
        'DisplayName',labels{method}); hold(ax,'on');
end
limits=[min(y(test)),max(y(test))]; plot(ax,limits,limits,'k--','DisplayName','Identity');
xlabel(ax,'Observed moisture (dataset units)'); ylabel(ax,'Fitted prediction (dataset units)');
title(ax,'Twenty held-out samples'); legend(ax,'Location','best'); grid(ax,'on');
ax=nexttile(layout); bars=bar(ax,errors,'FaceColor','flat');
bars.CData=palette(1:4,:); xticks(ax,1:4);
xticklabels(ax,{'m5','mp5 raw','mp5 DS','mp5 PDS'});
ylabel(ax,'Held-out RMSE (dataset units)'); title(ax,'Same test identities for every procedure');
grid(ax,'on');

%% Interpretation and deployment
% Retain the master pipeline AND the selected transfer map. At deployment,
% apply the map to a slave spectrum, then call the fitted master pipeline.
% Do not fit the pipeline again on transformed test spectra. DS is global;
% PDS assumes useful local correspondence. Neither guarantees improvement,
% and a small standards set can fit unstable maps. The m5 test error is a
% useful same-instrument reference, not an error bound for transferred data.

patworks.internal.learn.styleFigures(learnFigures);
learnMetrics=struct('CalibrationRows',40,'StandardRows',20,'TestRows',20, ...
    'Channels',size(master,2),'PLSComponents',3,'PDSHalfWindow',3, ...
    'MasterRMSE',errors(1),'UncorrectedRMSE',errors(2), ...
    'DSRMSE',errors(3),'PDSRMSE',errors(4),'ResponseUnit',"dataset units");

%% Exercises and retained fitted values
% Repeat with mp6 while keeping the original row roles. Select a PDS window
% using standards-only validation, then evaluate once on the held-out rows.
% Vary standards coverage and report sensitivity rather than assuming the
% smallest observed test error identifies the best deployment procedure.

clear learnCleanup
learnResult=struct('Name',"cornCalibrationTransfer",'Status',"passed", ...
    'Metrics',learnMetrics,'Figures',learnFigures, ...
    'Rows',struct('Calibration',calibration,'Standards',standards,'Test',test), ...
    'Models',struct('Master',point,'DS',ds,'PDS',pds), ...
    'Predictions',struct('Master',masterPrediction,'Uncorrected',uncorrected, ...
        'DS',dsPrediction,'PDS',pdsPrediction));
disp(learnMetrics)
