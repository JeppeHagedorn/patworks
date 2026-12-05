function result=demoSubspaceAndBootstrap(options)
    %demoSubspaceAndBootstrap - Explore subspace rotation, sparse PCA, bootstrap CI, and noise calibration
    %   RESULT = demoSubspaceAndBootstrap creates three R2026b figures using
    %   generated spectra with five strictly separated data roles. It compares
    %   PCA varimax rotation and sparse factors, displays pointwise BCa
    %   bootstrap intervals, and demonstrates science-based noise calibration,
    %   detection-limit estimates, and slope/bias transfer correction.
    %
    %   RESULT = demoSubspaceAndBootstrap(Visible="off",NumBootstraps=50) hides
    %   figures and sets the teaching bootstrap count (default 60).
    %   Parallel work starts automatically when available; NJobs=1 runs serially.
    %
    %   See also patworks.modelSelection.bootstrapPCA,
    %       patworks.modelSelection.bootstrapPLS,
    %       patworks.regression.SBC
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.NumBootstraps (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumBootstraps,50)}=60
        options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Explore subspace rotation, bootstrap uncertainty, and physical calibration", ...
        "Separate calibration, test, noise, and transfer-correction sets before comparing latent methods.");
    originalPath=path;originalFolder=pwd;originalFigures=findall(groot,'Type','figure');
    originalStream=RandStream.getGlobalStream();originalState=originalStream.State;
    cleanup=onCleanup(@()restoreCaller(originalPath,originalFolder,originalStream,originalState));
    try
        % @demo 1
        stream=RandStream('mt19937ar','Seed',9021);
        data=generatedSpectra(stream);
        % @end
        palette=patworks.plotting.internal.colorMap('tab10');
        demoSupport.observe(options.PauseBetweenSteps, ...
            table(size(data.Noise,1),size(data.X,1),size(data.Test,1), ...
                VariableNames=["NoiseCalibrationRows","LabelledTrainingRows","IndependentTestRows"]));
        demoSupport.reviewStep(options.PauseBetweenSteps,2,"Start with loadings and reconstruction", ...
            "Compare PCA, orthogonal rotation, and sparsity on a fixed test set before inspecting uncertainty and detection.");
        [geometryFigure,geometry]=geometryWorkflow(data,options,palette);
        demoSupport.observe(options.PauseBetweenSteps,geometryFigure);
        demoSupport.reviewStep(options.PauseBetweenSteps,3,"Resample the calibration", ...
            "Compare pointwise and simultaneous uncertainty across wavelengths. Which coefficients remain distinguishable from zero?");
        % @demo 3
        [bootstrapFigure,bootstrap]=bootstrapWorkflow(data,options,palette);
        % @end
        demoSupport.observe(options.PauseBetweenSteps,bootstrapFigure);
        demoSupport.reviewStep(options.PauseBetweenSteps,4,"Predict with a known analyte spectrum", ...
            "Compare physical and supervised calibrations, then inspect the effect of a separate transfer correction.");
        [calibrationFigure,regression]=calibrationWorkflow(data,options,palette);
        roles=struct('RoleLabels',["noise calibration","supervised calibration", ...
            "base-domain test","transfer correction calibration","shifted-domain test"], ...
            'RoleRows',[size(data.Noise,1),size(data.X,1),size(data.Test,1), ...
            size(data.Correction,1),size(data.ShiftedTest,1)], ...
            'Variables',numel(data.Axis),'FinalTestUsedForFit',false);
        metrics=struct('Data',roles,'Geometry',geometry,'Bootstrap',bootstrap, ...
            'Regression',regression,'NJobsRequested',options.NJobs, ...
            'VendorDependencyUsed',false);
        note=['Generated observations use five separate calibration/test roles. Orthogonal rotation preserves the fitted subspace; sparsity changes it. ', ...
            'Bootstrap intervals are conditional on two fixed components, contrasting pointwise BCa and simultaneous sup-t bands alongside QueryX Jackknife+-after-Bootstrap intervals; pooled score limits are descriptive. ', ...
            'Noise calibration assumes a known analyte spectrum and no analyte variation in its noise block. ', ...
            'LoD/LoQ are conditional model calculations, not validated detection capability. Transfer correction uses a separate calibration batch.'];
        result=demoSupport.result(mfilename,[geometryFigure,bootstrapFigure,calibrationFigure],metrics,note);
    catch exception
        close(setdiff(findall(groot,'Type','figure'),originalFigures));
        rethrow(exception)
    end
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
    clear cleanup
end

function data=generatedSpectra(stream)
    x=linspace(-1,1,48);axis=linspace(900,1700,numel(x));
    analyte=exp(-((x+.36)/.14).^2)+.3*exp(-((x+.05)/.10).^2);
    interferent=.8*exp(-((x-.35)/.19).^2)+.15*exp(-((x+.6)/.13).^2);
    baseline=.02+.01*x;whiteSigma=.01;
    concentration=.2+2.8*rand(stream,48,1);
    testConcentration=.1+3*rand(stream,24,1);
    correctionConcentration=.2+2.8*rand(stream,24,1);
    shiftedConcentration=.1+3*rand(stream,24,1);
    noise=@(n).25*randn(stream,n,1)*interferent+whiteSigma*randn(stream,n,numel(x));
    data=struct('Axis',axis,'Analyte',analyte,'Interferent',interferent, ...
        'WhiteSigma',whiteSigma,'Noise',baseline+noise(96), ...
        'X',baseline+concentration*analyte+noise(48),'Y',concentration, ...
        'Test',baseline+testConcentration*analyte+noise(24),'TestY',testConcentration, ...
        'Correction',baseline+(1.2*correctionConcentration+.35)*analyte+noise(24), ...
        'CorrectionY',correctionConcentration, ...
        'ShiftedTest',baseline+(1.2*shiftedConcentration+.35)*analyte+noise(24), ...
        'ShiftedTestY',shiftedConcentration);
end

function [fig,metrics]=geometryWorkflow(data,options,palette)
    % @demo 2
    pca=patworks.decomposition.PCA(NumComponents=2).fit(data.X);
    [rotated,R,~,rotationInfo]=patworks.decomposition.orthomax(pca,Method="varimax");
    sparse=patworks.decomposition.SparsePCA(NumComponents=2,L1Bound=3, ...
        Algorithm="als",MaxIterations=250,Tolerance=1e-8,NJobs=options.NJobs).fit(data.X);
    scores=pca.transformLatent(data.Test);
    reconstruction=pca.inverseTransform(scores);
    % @end
    rotatedInfo=rotated.diagnostics(data.Test);
    sparseInfo=sparse.diagnostics(data.Test);
    t2=sum(scores.^2./pca.ExplainedVariance.',2);
    rmse=[sqrt(mean((data.Test-reconstruction).^2,'all')), ...
        sqrt(mean(rotatedInfo.Residuals.^2,'all')),sqrt(mean(sparseInfo.Residuals.^2,'all'))];
    fig=makeFigure('Subspace Geometry: PCA, Rotation, and Sparsity',options.Visible);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);hold(ax,'on');
    plot(ax,data.Axis,data.Analyte,'Color',palette(1,:),'LineWidth',1.5);
    plot(ax,data.Axis,data.Interferent,'Color',palette(2,:),'LineWidth',1.5);
    title(ax,'Generated Analyte and Nuisance Responses');xlabel(ax,'Wavelength (nm)');ylabel(ax,'Intensity per Unit');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,{'Known analyte','Interferent'},'Location','best'));

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);hold(ax,'on');
    plot(ax,data.Axis,pca.XLoadings(:,1),':','Color',palette(1,:),'LineWidth',1.5);
    plot(ax,data.Axis,pca.XLoadings(:,2),':','Color',palette(2,:),'LineWidth',1.5);
    plot(ax,data.Axis,rotated.XLoadings(:,1),'-','Color',palette(1,:),'LineWidth',1.5);
    plot(ax,data.Axis,rotated.XLoadings(:,2),'-','Color',palette(2,:),'LineWidth',1.5);
    title(ax,'Varimax Rotates Axes Within PCA Subspace');xlabel(ax,'Wavelength (nm)');ylabel(ax,'Loading');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,{'PC 1','PC 2','Rotated 1','Rotated 2'},'Location','best'));

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);hold(ax,'on');
    plot(ax,data.Axis,sparse.XLoadings,'LineWidth',1.5);
    title(ax,'Sparse Dictionary (Unit L2, L1 <= 3)');xlabel(ax,'Wavelength (nm)');ylabel(ax,'Loading');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,{'Sparse factor 1','Sparse factor 2'},'Location','best'));

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="bar",Compact=true);hold(ax,'on');
    bars=bar(ax,1:3,rmse,'FaceColor','flat');bars.CData=palette(1:3,:);
    ax.XTick=1:3;ax.XTickLabel={'PCA','Rotated PCA','Sparse PCA'};
    title(ax,'Independent Test Reconstruction Error');ylabel(ax,'Spectral RMSE');
    metrics=struct('RotationOrthogonalityError',norm(R'*R-eye(2),'fro'), ...
        'RotationReconstructionRelativeError',norm(reconstruction-rotatedInfo.Reconstruction,'fro')/norm(reconstruction,'fro'), ...
        'RotationT2MaximumDifference',max(abs(t2-rotatedInfo.HotellingT2)), ...
        'RotationConverged',rotationInfo.Converged,'SparseConverged',sparse.Converged, ...
        'SparseNonzeroLoadings',nnz(sparse.XLoadings),'SparseMaximumL1',max(sum(abs(sparse.XLoadings),1)), ...
        'SparsePossibleLoadings',numel(sparse.XLoadings),'HeldoutReconstructionRMSE',rmse);
end

function [fig,metrics]=bootstrapWorkflow(data,options,palette)
    metadata=struct('XAxis',data.Axis,'XAxisUnits',"Wavelength (nm)");
    % @demo 3
    pca=patworks.modelSelection.bootstrapPCA(2,data.X,NumBootstraps=options.NumBootstraps, ...
        Method="bca",Alignment="correlation",RandomState=31,NJobs=options.NJobs,Metadata=metadata);
    pls=patworks.modelSelection.bootstrapPLS(2,data.X,data.Y,NumBootstraps=options.NumBootstraps, ...
        Method="bca",Alignment="correlation",QueryX=data.Test,RandomState=32,NJobs=options.NJobs,Metadata=metadata);
    % @end
    fig=makeFigure('Bootstrap Uncertainty: Pointwise BCa, Simultaneous sup-t, and VIP',options.Visible);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    drawBand(ax,data.Axis,pca.Loadings,1,palette(1,:));
    title(ax,'PCA Loading 1: 95% Pointwise BCa Interval');xlabel(ax,'Wavelength (nm)');ylabel(ax,'Loading');

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    drawBand(ax,pca.Scores.SampleIndices,pca.Scores,1,palette(2,:));
    yline(ax,pca.ScoreGlobalLimits.Lower(1),'--','Color',palette(8,:));
    yline(ax,pca.ScoreGlobalLimits.Upper(1),'--','Color',palette(8,:));
    title(ax,'PCA Scores: In-Bag CIs & Pooled Limits');xlabel(ax,'Calibration Row');ylabel(ax,'Aligned Score 1');

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);hold(ax,'on');
    reg=pls.RegressionCoefficients;
    hSim=fill(ax,[data.Axis fliplr(data.Axis)], ...
        [reg.SimultaneousLower(:,1).' fliplr(reg.SimultaneousUpper(:,1).')], ...
        palette(2,:),'FaceAlpha',.16,'EdgeColor','none','DisplayName','95% Simultaneous sup-t');
    hBca=fill(ax,[data.Axis fliplr(data.Axis)], ...
        [reg.Lower(:,1).' fliplr(reg.Upper(:,1).')], ...
        palette(1,:),'FaceAlpha',.28,'EdgeColor','none','DisplayName','95% Pointwise BCa');
    hEst=plot(ax,data.Axis,reg.Original(:,1),'Color',palette(1,:),'LineWidth',1.4,'DisplayName','PLS coefficient');
    yline(ax,0,':','Color',[.3 .3 .3],'HandleVisibility','off');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,[hEst,hBca,hSim],'Location','best'));
    title(ax,'PLS Coefficient: Pointwise BCa vs Simultaneous sup-t');xlabel(ax,'Wavelength (nm)');ylabel(ax,'Concentration / Intensity');

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    drawBand(ax,data.Axis,pls.VIP,1,palette(2,:));
    yline(ax,1,'--','Color',palette(4,:),'LineWidth',1.4);
    title(ax,'PLS VIP Interval & Threshold = 1');xlabel(ax,'Wavelength (nm)');ylabel(ax,'VIP');
    jabHit=data.TestY>=pls.QueryPrediction.Lower & data.TestY<=pls.QueryPrediction.Upper;
    metrics=struct('PCAMethod',pca.Method,'PLSMethod',pls.Method, ...
        'NumBootstraps',options.NumBootstraps,'PCAValid',pca.NumValid,'PCAFailed',pca.NumFailed, ...
        'PLSValid',pls.NumValid,'PLSFailed',pls.NumFailed, ...
        'PooledScoresMethod',pca.ScoreGlobalLimits.Method, ...
        'MinimumScoreAppearances',min(pca.Scores.ValidCounts,[],'all'), ...
        'FiniteLoadingIntervals',nnz(isfinite(pca.Loadings.Lower) & isfinite(pca.Loadings.Upper)), ...
        'FiniteRegressionIntervals',nnz(isfinite(pls.RegressionCoefficients.Lower) & isfinite(pls.RegressionCoefficients.Upper)), ...
        'SimultaneousCriticalValue',pls.RegressionCoefficients.SimultaneousCriticalValue(1), ...
        'OOBRMSE',pls.OOBPrediction.RMSE, ...
        'QueryJaBCoverage',mean(jabHit), ...
        'PCAExecution',pca.Execution.Bootstrap.Method,'PLSExecution',pls.Execution.Bootstrap.Method);
end

function [fig,metrics]=calibrationWorkflow(data,options,palette)
    % @demo 4
    template=patworks.regression.PLS(NumComponents=2,Scale=false);
    pls=template.fit(data.X,data.Y);originalCoefficient=pls.Coef;
    sbc=patworks.regression.SBC(AnalyteSpectrum=data.Analyte, ...
        Ridge=.02,NJobs=options.NJobs).fit(data.Noise);
    prediction=pls.predict(data.Test);physical=sbc.predict(data.Test);
    % @end
    folds=repmat((1:4).',12,1);
    cv=patworks.modelSelection.crossValidate(template,data.X,data.Y, ...
        FoldIDs=folds,Scoring="rmse",NJobs=options.NJobs,Seed=33);
    limits=patworks.metrics.limitOfDetection(pls,data.X,data.Y, ...
        SpectralVariance=data.WhiteSigma^2,CVPredictions=cv.OutOfFoldPredictions, ...
        TestSpectra=data.Test,TestResponses=data.TestY);
    [corrected,statistics]=patworks.regression.correctBias(pls,data.Correction,data.CorrectionY);
    raw=pls.predict(data.ShiftedTest);adjusted=corrected.predict(data.ShiftedTest);
    fig=makeFigure('Physical Calibration, Detection Limits, and Transfer Correction',options.Visible);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=true);hold(ax,'on');
    scatter(ax,data.TestY,prediction,42,palette(1,:),'o','filled');
    scatter(ax,data.TestY,physical,52,palette(2,:),'s','LineWidth',1.2);identity(ax,[data.TestY;prediction;physical],palette(8,:));
    title(ax,'Base-Domain Test: PLS vs Science-Based Calibration');xlabel(ax,'Reference Concentration');ylabel(ax,'Predicted');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,{'Supervised PLS','Science-Based Calibration','1:1 Line'},'Location','best'));

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=true);hold(ax,'on');
    scatter(ax,data.ShiftedTestY,raw,42,palette(1,:),'o','filled');
    scatter(ax,data.ShiftedTestY,adjusted,52,palette(2,:),'s','LineWidth',1.2);identity(ax,[data.ShiftedTestY;raw;adjusted],palette(8,:));
    title(ax,'Shifted-Domain Test After Slope/Bias Correction');xlabel(ax,'Reference Concentration');ylabel(ax,'Predicted');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,{'Uncorrected PLS','Slope/Bias Corrected','1:1 Line'},'Location','best'));

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="bar",Compact=true);hold(ax,'on');
    endpoints=[limits.LODMin limits.LODMax;limits.LOQMin limits.LOQMax];
    bars=bar(ax,endpoints,'grouped');bars(1).FaceColor=palette(1,:);bars(2).FaceColor=palette(2,:);
    ax.XTick=1:2;ax.XTickLabel={'LoD','LoQ'};ylabel(ax,'Concentration');
    title(ax,'Conditional Model Detection Limits');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,{'Minimum','Maximum'},'Location','best'));

    ax=nexttile(layout);patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=true);hold(ax,'on');
    scatter(ax,data.ShiftedTestY,raw-data.ShiftedTestY,42,palette(1,:),'o','filled');
    scatter(ax,data.ShiftedTestY,adjusted-data.ShiftedTestY,52,palette(2,:),'s','LineWidth',1.2);yline(ax,0,'--','Color',palette(8,:));
    title(ax,'Shifted-Domain Residuals');xlabel(ax,'Reference Concentration');ylabel(ax,'Prediction - Reference');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,{'Before correction','After correction'},'Location','best'));

    rmse=[sqrt(mean((prediction-data.TestY).^2)),sqrt(mean((physical-data.TestY).^2)), ...
        sqrt(mean((raw-data.ShiftedTestY).^2)),sqrt(mean((adjusted-data.ShiftedTestY).^2))];
    metrics=struct('CVRows',size(cv.OutOfFoldPredictions,1),'CVFolds',numel(unique(folds)), ...
        'SBCUnitResponse',sbc.UnitResponse,'SBCNoiseVariance',sbc.NoiseVariance, ...
        'CorrectionIntercept',statistics.Intercept,'CorrectionSlope',statistics.Slope, ...
        'ShiftedRawPrediction',raw,'ShiftedCorrectedPrediction',adjusted, ...
        'BaseCoefficientChange',norm(pls.Coef-originalCoefficient,'fro'), ...
        'HeldoutRMSE',rmse,'HeldoutRMSEOrder',["PLS base test","SBC base test", ...
        "PLS shifted test","Corrected PLS shifted test"],'DetectionLimits',limits);
end

function drawBand(ax,x,block,column,color)
    x=reshape(x,1,[]);lo=reshape(block.Lower(:,column),1,[]);hi=reshape(block.Upper(:,column),1,[]);
    finite=isfinite(x) & isfinite(lo) & isfinite(hi);edges=diff([false finite false]);
    starts=find(edges==1);stops=find(edges==-1)-1;hold(ax,'on');
    for index=1:numel(starts)
        part=starts(index):stops(index);
        fill(ax,[x(part) fliplr(x(part))],[lo(part) fliplr(hi(part))],color, ...
            'FaceAlpha',.20,'EdgeColor','none','HandleVisibility','off');
    end
    plot(ax,x,block.Original(:,column),'Color',color,'LineWidth',1.4);
    yline(ax,0,':','Color',[.3 .3 .3]);
end

function identity(ax,values,color)
    limits=[min(values) max(values)];plot(ax,limits,limits,'--','Color',color);
end

function fig=makeFigure(name,visible)
    fig=demoSupport.newFigure(name,Visible=visible);
    fig.Units='pixels';fig.Position=[100 100 1200 780];
end

function restoreCaller(originalPath,originalFolder,stream,state)
    stream.State=state;RandStream.setGlobalStream(stream);
    if ~strcmp(path,originalPath),path(originalPath);end
    if ~strcmp(pwd,originalFolder),cd(originalFolder);end
end
