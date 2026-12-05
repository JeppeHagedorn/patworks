%% Fluorescence tensors: compare fitted multiway representations
% Question: how do CP/PARAFAC, Tucker and unfolded PCA reconstruct new
% complete excitation-emission samples? Preserve the physical tensor modes,
% fit only training samples, and compare held-out reconstruction. This is
% unsupervised representation learning, not an analyte prediction experiment.

learnSavedPath=path;
learnSavedStream=RandStream.getGlobalStream(); learnSavedState=learnSavedStream.State;
learnCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    learnSavedPath,learnSavedStream,learnSavedState));
learnFigures=gobjects(0);
palette=patworks.plotting.internal.colorMap('tab10');
continuous=patworks.plotting.internal.colorMap('viridis');

%% Attributed fluorescence data, axes and included samples
% The bundled Dorrit study supplies sample-by-emission-by-excitation
% fluorescence landscapes. Its original 27 samples include 23 selected
% rows. The loader honors those exclusions and retains OriginalRows and
% stable sample IDs. Emission coordinates are 251:2:481 nm and excitation
% coordinates are 230:5:315 nm. Do not reinterpret the sample axis codes as
% new independent sample identities or restore excluded rows silently.
% Measurements: Dorrit Baunsgaard; supplied by Rasmus Bro. Source details
% and the exact processed variant remain in the dataset provenance.

data=patworks.datasets.loadStudy('dorrit');
tensor=data.Tensor; sampleMode=data.SampleMode;
assert(ndims(tensor)==3 && sampleMode==1, ...
    'patworks:learn:TensorModes','This sheet expects sample-emission-excitation mode order.');
emission=data.Axes{2}; excitation=data.Axes{3}; n=size(tensor,sampleMode);
assert(numel(emission)==size(tensor,2) && numel(excitation)==size(tensor,3), ...
    'patworks:learn:TensorAxes','Each physical coordinate must match its tensor mode.');

%% Hold out complete samples before learning means or factors
% Use the first 75 percent of included samples for training and the rest for
% a declared holdout. Every wavelength of a held-out sample stays together.
% This reproducible row split is not a claim of random prospective sampling.
% Ranks are fixed for illustration; using holdout errors to select a rank
% would require a separate final evaluation set.

trainingCount=floor(.75*n); train=(1:trainingCount).'; test=(trainingCount+1:n).';
indices=repmat({':'},1,ndims(tensor)); indices{sampleMode}=train;
training=tensor(indices{:}); indices{sampleMode}=test; heldout=tensor(indices{:});
assert(numel(train)>=4 && ~isempty(test),'patworks:learn:TensorSplit', ...
    'At least four training samples and one held-out sample are required.');

%% Fit three native models in their actual interfaces
% CP assumes a sum of separable sample/emission/excitation patterns, often
% called trilinearity for a three-mode tensor. Tucker permits interactions
% through a core. Unfolded PCA supplies a distinct matrix baseline. They
% are standalone tensor values, not ordinary numeric Pipeline estimators.
% No search or parallel scheduling is used in these bounded serial fits.

cpTemplate=patworks.multiway.PARAFAC(NumComponents=2,SampleMode=sampleMode, ...
    Center=true,Initialization="svd",MaxIterations=50,Tolerance=1e-6);
cp=cpTemplate.fit(training);
ranks=[2 3 3];
tuckerTemplate=patworks.multiway.Tucker(Ranks=ranks,SampleMode=sampleMode, ...
    Center=true,Algorithm="hosvd");
tucker=tuckerTemplate.fit(training);
pcaTemplate=patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=sampleMode);
unfolded=pcaTemplate.fit(training);

%% Transform complete held-out tensors without refitting
% transform applies fitted non-sample patterns. inverseTransform restores
% tensor shape. CP training factors and Tucker's HOSVD sample factors are
% not new-sample fitting procedures. In particular, a truncated Tucker
% training reconstruction can differ from its fitted projection. Use the
% same fitted projection definition for every held-out comparison.

cpScores=cp.transform(heldout); cpReconstruction=cp.inverseTransform(cpScores);
tuckerScores=tucker.transform(heldout); tuckerReconstruction=tucker.inverseTransform(tuckerScores);
pcaScores=unfolded.transform(heldout); pcaReconstruction=unfolded.inverseTransform(pcaScores);
denominator=max(norm(heldout(:)),realmin);
cpError=norm(heldout(:)-cpReconstruction(:))/denominator;
tuckerError=norm(heldout(:)-tuckerReconstruction(:))/denominator;
pcaError=norm(heldout(:)-pcaReconstruction(:))/denominator;
assert(isequal(size(cpReconstruction),size(heldout)) && ...
    all(isfinite(cpReconstruction),'all'),'patworks:learn:TensorProjection', ...
    'Fitted reconstruction must preserve the complete held-out tensor shape.');

%% Inspect one held-out excitation-emission landscape
% The first two panels share intensity limits. The residual panel has its
% own signed intensity scale. These are the SAME held-out physical sample;
% the model has never seen its complete landscape during training.

observed=squeeze(heldout(1,:,:)); reconstructed=squeeze(cpReconstruction(1,:,:));
residual=observed-reconstructed;
limits=[min([observed(:);reconstructed(:)]),max([observed(:);reconstructed(:)])];
learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Fluorescence: held-out complete sample','Color','w', ...
    'Position',[100 100 1500 470]);
layout=tiledlayout(learnFigures(end),1,3,'TileSpacing','compact');
panels={observed,reconstructed,residual}; labels={'Observed held-out sample','Fitted CP reconstruction','Observed minus reconstruction'};
for panel=1:3
    ax=nexttile(layout); imagesc(ax,excitation,emission,panels{panel}); axis(ax,'xy');
    colormap(ax,continuous); cb=colorbar(ax); cb.Label.String='Recorded fluorescence units';
    if panel<3 && limits(2)>limits(1), clim(ax,limits); end
    xlabel(ax,'Excitation (nm)'); ylabel(ax,'Emission (nm)'); title(ax,labels{panel});
end

%% Compare patterns and held-out reconstruction errors
% CP factors can be rescaled, sign-switched or permuted without changing
% their reconstructed tensor. The native fit fixes a numerical convention,
% not chemical identity. Neither visually smooth factors nor low error
% establishes a pure-compound spectrum. All three models have two sample
% scores here, while their structural restrictions remain different.

learnFigures(end+1)=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    'Visible','on','Name','Fluorescence: patterns and model comparison','Color','w', ...
    'Position',[100 100 1500 470]);
layout=tiledlayout(learnFigures(end),1,3,'TileSpacing','compact');
ax=nexttile(layout);
for component=1:2
    plot(ax,emission,cp.Factors{2}(:,component),'Color',palette(component,:), ...
        'DisplayName',sprintf('CP pattern %d',component)); hold(ax,'on');
end
xlabel(ax,'Emission (nm)'); ylabel(ax,'Pattern amplitude (arbitrary scale)');
title(ax,'Fitted CP emission patterns'); legend(ax,'Location','best'); grid(ax,'on');
ax=nexttile(layout);
for component=1:2
    plot(ax,excitation,cp.Factors{3}(:,component),'Color',palette(component,:), ...
        'DisplayName',sprintf('CP pattern %d',component)); hold(ax,'on');
end
xlabel(ax,'Excitation (nm)'); ylabel(ax,'Pattern amplitude (arbitrary scale)');
title(ax,'Fitted CP excitation patterns'); legend(ax,'Location','best'); grid(ax,'on');
ax=nexttile(layout); bars=bar(ax,[cpError tuckerError pcaError],'FaceColor','flat');
bars.CData=palette(1:3,:); xticks(ax,1:3); xticklabels(ax,{'CP','Tucker','PCA'});
xtickangle(ax,0);
ylabel(ax,'Held-out relative Frobenius error'); title(ax,'Complete-sample fitted reconstruction'); grid(ax,'on');

%% Interpretation: assumptions, termination and generalization
% Fluorescence scattering, quenching and changing spectral shapes can
% violate trilinearity. CP's convergence flag concerns relative objective
% change, not uniqueness or a global optimum. HOSVD is noniterative and
% correctly does not claim iterative convergence. Reconstruction error is
% not response prediction accuracy. Compare independent acquisition campaigns
% before claiming performance outside these included samples.

patworks.internal.learn.styleFigures(learnFigures);
learnMetrics=struct('IncludedSamples',n,'TrainingSamples',numel(train), ...
    'TestSamples',numel(test),'SampleMode',sampleMode, ...
    'EmissionChannels',numel(emission),'ExcitationChannels',numel(excitation), ...
    'CPSampleComponents',2,'CPHeldoutRelativeError',cpError, ...
    'TuckerHeldoutRelativeError',tuckerError,'PCAHeldoutRelativeError',pcaError, ...
    'CPIterations',cp.NumIterations,'CPConverged',cp.Converged, ...
    'CPStopReason',cp.TerminationReason);

%% Exercises and retained fitted models
% Compare a small rank grid using TRAINING complete-sample validation only.
% Inspect CP.ObjectiveHistory and repeat randomized initializations using
% private seeds. Study whether preprocessing preserves the intended modes
% and fluorescence physics. Keep excluded-row provenance when reporting.

clear learnCleanup
learnResult=struct('Name',"fluorescenceMultiwayModels",'Status',"passed", ...
    'Metrics',learnMetrics,'Figures',learnFigures,'Rows',struct('Train',train,'Test',test), ...
    'Models',struct('CP',cp,'Tucker',tucker,'PCA',unfolded), ...
    'Predictions',struct('CPScores',cpScores,'TuckerScores',tuckerScores,'PCAScores',pcaScores), ...
    'TestSampleIDs',data.SampleIDs(test),'OriginalTestRows',data.OriginalRows(test));
disp(learnMetrics)
