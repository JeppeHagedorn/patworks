function result = demoBootstrapWorkflows(options)
    %demoBootstrapWorkflows - Compare simultaneous sup-t bands, wild/block resampling, and JaB+ intervals
    %   RESULT = demoBootstrapWorkflows creates five R2026b figures showcasing
    %   PATworks bootstrap inference on controlled spectral campaigns:
    %     1. Simultaneous studentized sup-t VIP screening
    %     2. Pointwise BCa vs simultaneous sup-t coefficient multiplicity control
    %     3. Moving-block bootstrap on autocorrelated inline PAT spectra
    %     4. Cluster-wild Mammen bootstrap under heteroscedastic reference noise
    %     5. Locally adaptive QueryX Jackknife+-after-Bootstrap intervals
    %
    %   RESULT = demoBootstrapWorkflows(Visible="off",NumBootstraps=60) hides
    %   figures and configures the teaching bootstrap budget (default 80).
    %
    %   See also patworks.modelSelection.bootstrapPLS,
    %       patworks.modelSelection.bootstrapPCA,
    %       patworks.plot.bootstrap, patworks.plot.intervals
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.NumBootstraps (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumBootstraps,50)} = 80
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Match bootstrap resampling and band geometry to the PAT campaign", ...
        "Compare simultaneous sup-t multiplicity control, moving-block and cluster-wild resampling, and QueryX Jackknife+-after-Bootstrap intervals.");
    originalPath = path;
    originalFolder = pwd;
    originalFigures = findall(groot,'Type','figure');
    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    cleanup = onCleanup(@() restoreCaller(originalPath,originalFolder,originalStream,originalState));
    try
        % @demo 1
        stream = RandStream('mt19937ar','Seed',4711);
        campaign = simulateCampaigns(stream);
        metadata = struct('XAxis',campaign.Axis,'XAxisUnits',"Wavelength (nm)");
        % @end
        template = patworks.Pipeline({ ...
            patworks.preprocessing.StandardScaler(WithStd=false), ...
            patworks.regression.PLS(NumComponents=2,Scale=false)});

        demoSupport.observe(options.PauseBetweenSteps, ...
            table(size(campaign.XCal,1),size(campaign.XInline,1),numel(unique(campaign.SpecimenIDs)), ...
                VariableNames=["CalibrationScans","InlineScans","WildBootstrapSpecimens"]));
        demoSupport.reviewStep(options.PauseBetweenSteps,2,"Run case, moving-block, and cluster-wild Mammen bootstrap fits", ...
            "Each draw recalibrates centering and IKPLS from scratch; case draws also collect OOB and QueryX Jackknife+-after-Bootstrap bounds.");
        % @demo 2
        [caseCI,fullModel] = patworks.modelSelection.bootstrapPLS(template, ...
            campaign.XCal,campaign.YCal,NumBootstraps=options.NumBootstraps, ...
            Method="bca",QueryX=campaign.XTest,RandomState=101, ...
            NJobs=options.NJobs,Metadata=metadata);
        % @end

        naiveInlineCI = patworks.modelSelection.bootstrapPLS(template, ...
            campaign.XInline,campaign.YInline,NumBootstraps=options.NumBootstraps, ...
            Method="bc",Resample="samples",RandomState=102, ...
            NJobs=options.NJobs,Metadata=metadata);
        % @demo 2
        blockInlineCI = patworks.modelSelection.bootstrapPLS(template, ...
            campaign.XInline,campaign.YInline,NumBootstraps=options.NumBootstraps, ...
            Method="bc",Resample="moving-block",BlockLength=6,RandomState=103, ...
            NJobs=options.NJobs,Metadata=metadata);
        % @end

        % @demo 2
        wildCI = patworks.modelSelection.bootstrapPLS(template, ...
            campaign.XHetero,campaign.YHetero,NumBootstraps=options.NumBootstraps, ...
            Method="percentile",Resample="wild-mammen",Groups=campaign.SpecimenIDs, ...
            RandomState=104,NJobs=options.NJobs,Metadata=metadata);
        % @end

        demoSupport.observe(options.PauseBetweenSteps, ...
            table(caseCI.NumValid,blockInlineCI.NumValid,wildCI.NumValid, ...
                VariableNames=["ValidCaseDraws","ValidBlockDraws","ValidWildDraws"]));
        demoSupport.reviewStep(options.PauseBetweenSteps,3,"Inspect simultaneous sup-t VIP screening and adaptive JaB+ prediction intervals", ...
            "Plot simultaneous sup-t VIP thresholds and compare the four inference regimes one question at a time.");
        % @demo 3
        cal = asSpectra(campaign.XCal,campaign.Axis,campaign.YCal,"calibration");
        test = asSpectra(campaign.XTest,campaign.Axis,campaign.YTest,"test");
        vipPlot = patworks.plot.bootstrap(caseCI,cal,Quantity="vip",Bands="simultaneous", ...
            Title="Simultaneous sup-t VIP screening",Visible=options.Visible);
        coefficientPlot = patworks.plot.bootstrap(caseCI,cal,Quantity="coefficients", ...
            Title="Pointwise BCa vs simultaneous sup-t bands",Visible=options.Visible);
        % @end

        % How many coefficients outside the analyte band does each band call
        % significant? The simultaneous band controls this multiplicity.
        reg = caseCI.RegressionCoefficients;
        inactive = ~campaign.ActiveSignalMask(:);
        ptFalseExclusions = nnz(inactive & (reg.Lower(:,1) > 0 | reg.Upper(:,1) < 0));
        simFalseExclusions = nnz(inactive & (reg.SimultaneousLower(:,1) > 0 | reg.SimultaneousUpper(:,1) < 0));
        demoSupport.observe(options.PauseBetweenSteps, ...
            table(reg.SimultaneousCriticalValue(1),ptFalseExclusions,simFalseExclusions, ...
                VariableNames=["SupTCritical","PointwiseNoiseExclusions","SimultaneousNoiseExclusions"]));

        % Autocorrelated inline stream: coefficient SD from naive case draws and from moving blocks.
        naiveSD = naiveInlineCI.RegressionCoefficients.StandardDeviation(:,1);
        blockSD = blockInlineCI.RegressionCoefficients.StandardDeviation(:,1);
        seRatio = median(blockSD ./ max(naiveSD,eps));
        inlineStream = asSpectra(campaign.XInline,campaign.Axis,campaign.YInline,"inline stream");
        standardErrors = inlineStream.rows(1:2).withX([naiveSD.'; blockSD.']);
        sePlot = patworks.plot.spectra(standardErrors, ...
            ColorBy=["Naive i.i.d. case draws";"Moving-block (L = 6)"], ...
            YLabel="Bootstrap coefficient SD", ...
            Title="Autocorrelated PAT stream: moving-block vs case SE", ...
            Subtitle=sprintf("AR(1) rho = %.2f  ·  median SE ratio %.2fx",campaign.InlineRho,seRatio), ...
            Visible=options.Visible);

        % Heteroscedastic assay noise shared by the scans of one specimen.
        hetero = asSpectra(campaign.XHetero,campaign.Axis,campaign.YHetero,"grouped assay cohort");
        wildPlot = patworks.plot.bootstrap(wildCI,hetero,Quantity="coefficients",Bands="simultaneous", ...
            Title="Heteroscedastic assay noise: cluster-wild Mammen sup-t band", ...
            Subtitle=sprintf("%d specimens  ·  n = %d  ·  %d/%d valid draws",wildCI.NumGroups, ...
                hetero.NumSamples,wildCI.NumValid,wildCI.NumBootstraps), ...
            Visible=options.Visible);

        % @demo 3
        qp = caseCI.QueryPrediction;
        covered = campaign.YTest >= qp.Lower & campaign.YTest <= qp.Upper;
        jabPlot = patworks.plot.intervals(fullModel,test,Lower=qp.Lower,Upper=qp.Upper,Coverage=0.95, ...
            Title="QueryX Jackknife+-after-Bootstrap intervals",Visible=options.Visible);
        % @end
        rmsep = patworks.metrics.rmse(campaign.YTest,qp.Nominal);

        metrics = struct( ...
            'NumBootstraps',options.NumBootstraps, ...
            'CalibrationRows',size(campaign.XCal,1), ...
            'TestRows',size(campaign.XTest,1), ...
            'Variables',numel(campaign.Axis), ...
            'CaseValid',caseCI.NumValid, ...
            'BlockValid',blockInlineCI.NumValid, ...
            'WildValid',wildCI.NumValid, ...
            'WildGroups',wildCI.NumGroups, ...
            'SimultaneousCriticalValue',reg.SimultaneousCriticalValue(1), ...
            'PointwiseNoiseExclusions',ptFalseExclusions, ...
            'SimultaneousNoiseExclusions',simFalseExclusions, ...
            'MovingBlockMedianSERatio',seRatio, ...
            'OOBRMSE',caseCI.OOBPrediction.RMSE, ...
            'TestRMSEP',rmsep, ...
            'JaBCoverage',mean(covered), ...
            'JaBMeanWidth',mean(qp.Upper-qp.Lower), ...
            'JaBWidthStd',std(qp.Upper-qp.Lower,0,1), ...
            'FullModelFitted',fullModel.IsFitted);
        note = ['Simultaneous studentized sup-t bands enclose pointwise intervals across all wavelengths without extra refits. ' ...
            'Moving-block draws preserve serial inline drift dependence, cluster-wild Mammen perturbations propagate heteroscedastic assay errors at fixed X, ' ...
            'and QueryX Jackknife+-after-Bootstrap delivers finite-sample intervals while retaining all calibration rows.'];
        figures = [vipPlot.Figure,coefficientPlot.Figure,sePlot.Figure,wildPlot.Figure,jabPlot.Figure];
        result = demoSupport.result(mfilename,figures,metrics,note);
        result.CaseBootstrap = caseCI;
        result.BlockBootstrap = blockInlineCI;
        result.WildBootstrap = wildCI;
        result.Model = fullModel;
    catch exception
        close(setdiff(findall(groot,'Type','figure'),originalFigures));
        rethrow(exception);
    end
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
    clear cleanup
end

function campaign = simulateCampaigns(stream)
    p = 80;
    grid = linspace(-1,1,p);
    axisVals = linspace(1000,1800,p);
    analyte = exp(-((grid + 0.32)/0.10).^2) + 0.55*exp(-((grid + 0.12)/0.08).^2);
    interferent = 0.70*exp(-((grid - 0.42)/0.16).^2);
    activeMask = analyte > 0.03;

    % 1. Independent calibration (n = 44) and test (n = 24) cohorts
    yCal = 0.5 + 4.5*rand(stream,44,1);
    yTest = 0.5 + 4.5*rand(stream,24,1);
    xCal = yCal*analyte + 0.35*randn(stream,44,1)*interferent + 0.025*randn(stream,44,p);
    xTest = yTest*analyte + 0.35*randn(stream,24,1)*interferent + 0.025*randn(stream,24,p);

    % 2. Serially autocorrelated inline PAT stream (n = 54, AR(1) rho = 0.82)
    nInline = 54;
    rho = 0.82;
    arState = zeros(nInline,1);
    arY = zeros(nInline,1);
    arState(1) = randn(stream,1,1);
    arY(1) = randn(stream,1,1);
    for t = 2:nInline
        arState(t) = rho*arState(t-1) + sqrt(1-rho^2)*randn(stream,1,1);
        arY(t) = rho*arY(t-1) + sqrt(1-rho^2)*randn(stream,1,1);
    end
    yInline = 2.5 + 1.1*arY;
    driftShape = 0.12*(0.5 + 0.5*grid);
    xInline = yInline*analyte + (0.6*arState)*interferent + arState*driftShape + 0.02*randn(stream,nInline,p);

    % 3. Grouped heteroscedastic reference assay cohort (14 specimens x 3 scans = 42 rows)
    nSpec = 14;
    specimenConc = linspace(0.6,5.0,nSpec).';
    specimenIDs = repelem((1:nSpec).',3,1);
    trueRowConc = specimenConc(specimenIDs);
    % Skewed heteroscedastic lab assay error shared at specimen level
    rawSkew = (randn(stream,nSpec,1).^2 - 1)/sqrt(2);
    assayNoise = (0.04 + 0.09*specimenConc) .* rawSkew;
    yHetero = trueRowConc + assayNoise(specimenIDs);
    xHetero = trueRowConc*analyte + 0.30*randn(stream,numel(specimenIDs),1)*interferent + ...
        0.02*randn(stream,numel(specimenIDs),p);

    campaign = struct('Axis',axisVals,'ActiveSignalMask',activeMask, ...
        'XCal',xCal,'YCal',yCal,'XTest',xTest,'YTest',yTest, ...
        'XInline',xInline,'YInline',yInline,'InlineRho',rho, ...
        'XHetero',xHetero,'YHetero',yHetero,'SpecimenIDs',specimenIDs);
end

function d = asSpectra(X,axis,y,name)
    % One campaign's spectra and analyte reference, labelled for the plots.
    d = patworks.SpectralData(X,Axis=axis,AxisName="Wavelength",AxisUnits="nm", ...
        Y=y,ResponseNames="Analyte concentration",Name=name);
end

function restoreCaller(originalPath,originalFolder,stream,state)
    stream.State = state;
    RandStream.setGlobalStream(stream);
    if ~strcmp(path,originalPath), path(originalPath); end
    if ~strcmp(pwd,originalFolder), cd(originalFolder); end
end
