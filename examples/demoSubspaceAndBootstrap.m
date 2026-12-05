function result=demoSubspaceAndBootstrap(options)
    %demoSubspaceAndBootstrap - Explore subspace rotation, sparse PCA, bootstrap CI, and noise calibration
    %   RESULT = demoSubspaceAndBootstrap creates nine R2026b figures using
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
        demoSupport.observe(options.PauseBetweenSteps, ...
            table(size(data.Noise,1),size(data.X,1),size(data.Test,1), ...
                VariableNames=["NoiseCalibrationRows","LabelledTrainingRows","IndependentTestRows"]));
        demoSupport.reviewStep(options.PauseBetweenSteps,2,"Start with loadings and reconstruction", ...
            "Compare PCA, orthogonal rotation, and sparsity on a fixed test set before inspecting uncertainty and detection.");
        [geometryFigures,geometry]=geometryWorkflow(data,options);
        demoSupport.observe(options.PauseBetweenSteps,geometryFigures(2));
        demoSupport.reviewStep(options.PauseBetweenSteps,3,"Resample the calibration", ...
            "Compare pointwise and simultaneous uncertainty across wavelengths. Which coefficients remain distinguishable from zero?");
        % @demo 3
        [bootstrapFigures,bootstrap]=bootstrapWorkflow(data,options);
        % @end
        demoSupport.observe(options.PauseBetweenSteps,bootstrapFigures(3));
        demoSupport.reviewStep(options.PauseBetweenSteps,4,"Predict with a known analyte spectrum", ...
            "Compare physical and supervised calibrations, then inspect the effect of a separate transfer correction.");
        [calibrationFigures,regression]=calibrationWorkflow(data,options);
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
        result=demoSupport.result(mfilename,[geometryFigures,bootstrapFigures,calibrationFigures],metrics,note);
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

function [figures,metrics]=geometryWorkflow(data,options)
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
    demoSupport.observe(options.PauseBetweenSteps,table(["PCA";"Rotated PCA";"Sparse PCA"],rmse(:), ...
        VariableNames=["Model","TestReconstructionRMSE"]));

    % The two generated signals the PCA has to describe.
    known=asSpectra([data.Analyte;data.Interferent],data.Axis,[],"generated");
    knownPlot=patworks.plot.spectra(known,ColorBy=["Known analyte";"Interferent"],YLabel="Intensity per unit", ...
        Title="Generated analyte and nuisance responses",Visible=options.Visible);
    % Varimax rotates the axes inside the same two-dimensional subspace.
    rotationFigure=rotationOverlay(data.Axis,pca.XLoadings,rotated.XLoadings,options.Visible);
    % Sparsity changes the subspace: most loadings are exactly zero.
    calibration=asSpectra(data.X,data.Axis,data.Y,"supervised calibration");
    sparsePlot=patworks.plot.loadings(sparse,calibration, ...
        Title="Sparse PCA loadings (unit L2, L1 <= 3)",Visible=options.Visible);
    figures=[knownPlot.Figure,rotationFigure,sparsePlot.Figure];

    metrics=struct('RotationOrthogonalityError',norm(R'*R-eye(2),'fro'), ...
        'RotationReconstructionRelativeError',norm(reconstruction-rotatedInfo.Reconstruction,'fro')/norm(reconstruction,'fro'), ...
        'RotationT2MaximumDifference',max(abs(t2-rotatedInfo.HotellingT2)), ...
        'RotationConverged',rotationInfo.Converged,'SparseConverged',sparse.Converged, ...
        'SparseNonzeroLoadings',nnz(sparse.XLoadings),'SparseMaximumL1',max(sum(abs(sparse.XLoadings),1)), ...
        'SparsePossibleLoadings',numel(sparse.XLoadings),'HeldoutReconstructionRMSE',rmse);
end

function [figures,metrics]=bootstrapWorkflow(data,options)
    metadata=struct('XAxis',data.Axis,'XAxisUnits',"Wavelength (nm)");
    % @demo 3
    pca=patworks.modelSelection.bootstrapPCA(2,data.X,NumBootstraps=options.NumBootstraps, ...
        Method="bca",Alignment="correlation",RandomState=31,NJobs=options.NJobs,Metadata=metadata);
    pls=patworks.modelSelection.bootstrapPLS(2,data.X,data.Y,NumBootstraps=options.NumBootstraps, ...
        Method="bca",Alignment="correlation",QueryX=data.Test,RandomState=32,NJobs=options.NJobs,Metadata=metadata);
    calibration=asSpectra(data.X,data.Axis,data.Y,"supervised calibration");
    loadingPlot=patworks.plot.bootstrap(pca,calibration,Quantity="loadings",Column=1, ...
        Bands="pointwise",Title="PCA loading 1 with its 95 % BCa interval",Visible=options.Visible);
    coefficientPlot=patworks.plot.bootstrap(pls,calibration,Quantity="coefficients", ...
        Title="PLS coefficient: pointwise BCa vs simultaneous sup-t",Visible=options.Visible);
    vipPlot=patworks.plot.bootstrap(pls,calibration,Quantity="vip",Visible=options.Visible);
    % @end
    scoreFigure=scoreIntervals(pca,options.Visible);
    figures=[loadingPlot.Figure,scoreFigure,coefficientPlot.Figure,vipPlot.Figure];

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

function [figures,metrics]=calibrationWorkflow(data,options)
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
    demoSupport.observe(options.PauseBetweenSteps,table(["LoD";"LoQ"], ...
        [limits.LODMin;limits.LOQMin],[limits.LODMax;limits.LOQMax], ...
        VariableNames=["Limit","Minimum","Maximum"]));

    % Supervised PLS and science-based calibration on the same base-domain test.
    baseTest=asSpectra(data.Test,data.Axis,data.TestY,"base-domain test");
    baseFigure=demoSupport.newFigure('Base-domain test: PLS and SBC',Visible=options.Visible);
    layout=tiledlayout(baseFigure,1,2,'TileSpacing','compact','Padding','compact');
    patworks.plot.predicted(pls,baseTest,Names="test",Title="Supervised PLS",Parent=nexttile(layout));
    patworks.plot.predicted(sbc,baseTest,Names="test",Title="Science-based calibration", ...
        Parent=nexttile(layout));
    % The same PLS on the shifted domain, before and after slope/bias correction.
    shiftedTest=asSpectra(data.ShiftedTest,data.Axis,data.ShiftedTestY,"shifted-domain test");
    shiftFigure=demoSupport.newFigure('Shifted-domain test: slope/bias correction',Visible=options.Visible);
    layout=tiledlayout(shiftFigure,1,2,'TileSpacing','compact','Padding','compact');
    patworks.plot.predicted(pls,shiftedTest,Names="test",Title="Uncorrected PLS",Parent=nexttile(layout));
    patworks.plot.predicted(corrected,shiftedTest,Names="test",Title="Slope/bias corrected", ...
        Parent=nexttile(layout));
    figures=[baseFigure,shiftFigure];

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

function d=asSpectra(X,axis,y,name)
    % Generated spectra of one data role, labelled for the plots.
    names=[];
    if ~isempty(y)
        names="Concentration";
    end
    d=patworks.SpectralData(X,Axis=axis,AxisName="Wavelength",AxisUnits="nm", ...
        Y=y,ResponseNames=names,Name=name);
end

function fig=rotationOverlay(axis,pcaLoadings,rotatedLoadings,visible)
    % PCA (dotted) and varimax-rotated (solid) loadings in one axes: the
    % comparison is the point, so this overlay is drawn directly.
    [fig,ax]=patworks.plotting.setupFigure(FigSize=[10.8 4.8],Visible=visible,Mode="spectral");
    hold(ax,'on');
    tab10=patworks.plotting.internal.colorMap('tab10');
    for k=1:2
        plot(ax,axis,pcaLoadings(:,k),':','Color',tab10(k,:),'LineWidth',1.5,'DisplayName',"PC"+k);
        plot(ax,axis,rotatedLoadings(:,k),'-','Color',tab10(k,:),'LineWidth',1.5,'DisplayName',"Rotated "+k);
    end
    yline(ax,0,':','Color',[0.4 0.4 0.4],'HandleVisibility','off');
    ax.XLimitMethod='tight';
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"Varimax rotates the axes within the PCA subspace", ...
        "PCA  ·  2 PC  ·  supervised calibration","Wavelength (nm)","Loading");
end

function fig=scoreIntervals(result,visible)
    % In-bag score intervals per calibration row with the pooled limits.
    % No patworks.plot function draws per-sample score intervals.
    [fig,ax]=patworks.plotting.setupFigure(FigSize=[10.8 4.8],Visible=visible);
    hold(ax,'on');
    tab10=patworks.plotting.internal.colorMap('tab10');
    coral=patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    rows=reshape(result.Scores.SampleIndices,[],1);
    estimate=result.Scores.Original(:,1);
    errorbar(ax,rows,estimate,estimate-result.Scores.Lower(:,1),result.Scores.Upper(:,1)-estimate, ...
        'o','Color',tab10(1,:),'MarkerFaceColor',tab10(1,:),'MarkerSize',4,'CapSize',0, ...
        'DisplayName','Score with 95 % in-bag interval');
    yline(ax,result.ScoreGlobalLimits.Lower(1),'--','Color',coral,'LineWidth',1.2,'DisplayName','Pooled limits');
    yline(ax,result.ScoreGlobalLimits.Upper(1),'--','Color',coral,'LineWidth',1.2,'HandleVisibility','off');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"PCA scores: in-bag intervals and pooled limits", ...
        sprintf("Bootstrap PCA  ·  %d valid fits  ·  %s",result.NumValid,upper(string(result.Method))), ...
        "Calibration row","Aligned score 1");
end

function restoreCaller(originalPath,originalFolder,stream,state)
    stream.State=state;RandStream.setGlobalStream(stream);
    if ~strcmp(path,originalPath),path(originalPath);end
    if ~strcmp(pwd,originalFolder),cd(originalFolder);end
end
