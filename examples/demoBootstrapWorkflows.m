function result = demoBootstrapWorkflows(options)
    %demoBootstrapWorkflows - Compare simultaneous sup-t bands, wild/block resampling, and JaB+ intervals
    %   RESULT = demoBootstrapWorkflows creates two R2026b figures showcasing
    %   PATworks v0.18.0 bootstrap inference on controlled spectral campaigns:
    %     1. Simultaneous studentized sup-t VIP screening via plotBootstrapCI
    %     2. Pointwise BCa vs simultaneous sup-t coefficient multiplicity control,
    %        moving-block bootstrap on autocorrelated inline PAT spectra,
    %        cluster-wild Mammen bootstrap under heteroscedastic reference noise,
    %        and locally adaptive QueryX Jackknife+-after-Bootstrap intervals.
    %
    %   RESULT = demoBootstrapWorkflows(Visible="off",NumBootstraps=60) hides
    %   figures and configures the teaching bootstrap budget (default 80).
    %
    %   See also patworks.modelSelection.bootstrapPLS,
    %       patworks.modelSelection.bootstrapPCA,
    %       patworks.plotting.plotBootstrapCI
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
        palette = patworks.plotting.internal.colorMap('tab10');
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
            "Plot simultaneous sup-t VIP thresholds with plotBootstrapCI and compare all four inference regimes side by side.");
        % @demo 3
        vipHandles = patworks.plotting.plotBootstrapCI(caseCI,"vip",1, ...
            BandType="simultaneous",Visible=options.Visible);
        % @end
        vipHandles.Figure.Name = 'Simultaneous sup-t VIP Screening (plotBootstrapCI)';

        overviewFig = demoSupport.newFigure('Bootstrap Regimes: sup-t Bands, Moving-Block, Wild Mammen & JaB+', ...
            Visible=options.Visible);
        overviewFig.Units = 'pixels';
        overviewFig.Position = [90 90 1320 820];
        layout = tiledlayout(overviewFig,2,2,'TileSpacing','compact','Padding','compact');

        % Tile 1: Pointwise BCa vs Simultaneous sup-t regression coefficients
        ax1 = nexttile(layout);
        patworks.plotting.internal.styleAxes(ax1,Mode="spectral",Compact=true);
        hold(ax1,'on');
        reg = caseCI.RegressionCoefficients;
        hSim = fill(ax1,[campaign.Axis fliplr(campaign.Axis)], ...
            [reg.SimultaneousLower(:,1).' fliplr(reg.SimultaneousUpper(:,1).')], ...
            palette(2,:),'FaceAlpha',0.18,'EdgeColor','none','DisplayName','95% Simultaneous sup-t');
        hPt = fill(ax1,[campaign.Axis fliplr(campaign.Axis)], ...
            [reg.Lower(:,1).' fliplr(reg.Upper(:,1).')], ...
            palette(1,:),'FaceAlpha',0.30,'EdgeColor','none','DisplayName','95% Pointwise BCa');
        hCoef = plot(ax1,campaign.Axis,reg.Original(:,1),'Color',palette(1,:), ...
            'LineWidth',1.5,'DisplayName','PLS coefficient');
        yline(ax1,0,':','Color',[0.35 0.35 0.35],'HandleVisibility','off');
        inactive = ~campaign.ActiveSignalMask(:);
        ptFalseExclusions = nnz(inactive & (reg.Lower(:,1) > 0 | reg.Upper(:,1) < 0));
        simFalseExclusions = nnz(inactive & (reg.SimultaneousLower(:,1) > 0 | reg.SimultaneousUpper(:,1) < 0));
        patworks.plotting.internal.metricsBox(ax1, ...
            [sprintf("sup-t crit = %.2f",reg.SimultaneousCriticalValue(1)); ...
             sprintf("Noise excl. (pt / sup-t): %d / %d",ptFalseExclusions,simFalseExclusions)], ...
            Location="northeast");
        patworks.plotting.internal.enableInteractiveLegend(legend(ax1,[hCoef,hPt,hSim],'Location','northwest'));
        title(ax1,'Pointwise BCa vs Simultaneous sup-t Bands');
        xlabel(ax1,'Wavelength (nm)'); ylabel(ax1,'Regression Coefficient');

        % Tile 2: Moving-block vs naive case bootstrap SE on autocorrelated inline PAT stream
        ax2 = nexttile(layout);
        patworks.plotting.internal.styleAxes(ax2,Mode="spectral",Compact=true);
        hold(ax2,'on');
        naiveSD = naiveInlineCI.RegressionCoefficients.StandardDeviation(:,1);
        blockSD = blockInlineCI.RegressionCoefficients.StandardDeviation(:,1);
        hNaive = plot(ax2,campaign.Axis,naiveSD,'--','Color',palette(8,:), ...
            'LineWidth',1.4,'DisplayName','Naive i.i.d. case draws');
        hBlock = plot(ax2,campaign.Axis,blockSD,'-','Color',palette(3,:), ...
            'LineWidth',1.6,'DisplayName','Moving-block (L = 6)');
        seRatio = median(blockSD ./ max(naiveSD,eps));
        patworks.plotting.internal.metricsBox(ax2, ...
            [sprintf("AR(1) rho = %.2f",campaign.InlineRho); ...
             sprintf("Median SE ratio = %.2fx",seRatio)], ...
            Location="northeast");
        patworks.plotting.internal.enableInteractiveLegend(legend(ax2,[hBlock,hNaive],'Location','northwest'));
        title(ax2,'Autocorrelated PAT Stream: Moving-Block vs Case SE');
        xlabel(ax2,'Wavelength (nm)'); ylabel(ax2,'Bootstrap Coefficient SD');

        % Tile 3: Cluster-wild Mammen bootstrap under heteroscedastic reference assay noise
        ax3 = nexttile(layout);
        patworks.plotting.internal.styleAxes(ax3,Mode="spectral",Compact=true);
        hold(ax3,'on');
        wReg = wildCI.RegressionCoefficients;
        hWildBand = fill(ax3,[campaign.Axis fliplr(campaign.Axis)], ...
            [wReg.SimultaneousLower(:,1).' fliplr(wReg.SimultaneousUpper(:,1).')], ...
            palette(5,:),'FaceAlpha',0.22,'EdgeColor','none','DisplayName','Cluster-wild Mammen sup-t');
        hWildLine = plot(ax3,campaign.Axis,wReg.Original(:,1),'Color',palette(5,:), ...
            'LineWidth',1.5,'DisplayName','Fixed-X PLS coefficient');
        yline(ax3,0,':','Color',[0.35 0.35 0.35],'HandleVisibility','off');
        patworks.plotting.internal.metricsBox(ax3, ...
            [sprintf("Specimens = %d (n = %d)",wildCI.NumGroups,size(campaign.XHetero,1)); ...
             sprintf("Valid draws = %d/%d",wildCI.NumValid,wildCI.NumBootstraps)], ...
            Location="northeast");
        patworks.plotting.internal.enableInteractiveLegend(legend(ax3,[hWildLine,hWildBand],'Location','northwest'));
        title(ax3,'Heteroscedastic Assay Noise: Cluster-Wild Mammen');
        xlabel(ax3,'Wavelength (nm)'); ylabel(ax3,'Regression Coefficient');

        % Tile 4: QueryX Jackknife+-after-Bootstrap locally adaptive prediction intervals
        ax4 = nexttile(layout);
        patworks.plotting.internal.styleAxes(ax4,Mode="scatter",Compact=true);
        hold(ax4,'on');
        % @demo 3
        qp = caseCI.QueryPrediction;
        [sortedPred,ord] = sort(qp.Nominal);
        loOrd = qp.Lower(ord);
        hiOrd = qp.Upper(ord);
        yTrueOrd = campaign.YTest(ord);
        idxAxis = (1:numel(ord)).';
        covered = campaign.YTest >= qp.Lower & campaign.YTest <= qp.Upper;
        % @end
        rmsep = patworks.metrics.rmse(campaign.YTest,qp.Nominal);
        hJaBBand = fill(ax4,[idxAxis; flipud(idxAxis)],[loOrd; flipud(hiOrd)], ...
            palette(1,:),'FaceAlpha',0.20,'EdgeColor','none','DisplayName','95% JaB+ interval');
        hNom = plot(ax4,idxAxis,sortedPred,'-','Color',palette(1,:), ...
            'LineWidth',1.5,'DisplayName','Full-model prediction');
        inMask = covered(ord);
        hIn = scatter(ax4,idxAxis(inMask),yTrueOrd(inMask),38,palette(3,:),'o','filled', ...
            'DisplayName','Test covered');
        legendItems = [hNom,hJaBBand,hIn];
        if any(~inMask)
            hOut = scatter(ax4,idxAxis(~inMask),yTrueOrd(~inMask),46,palette(4,:),'s','filled', ...
                'DisplayName','Outside interval');
            legendItems(end+1) = hOut;
        end
        patworks.plotting.internal.metricsBox(ax4, ...
            [sprintf("OOB RMSE = %.3f | RMSEP = %.3f",caseCI.OOBPrediction.RMSE,rmsep); ...
             sprintf("95%% JaB+ cov = %d/%d (width %.3f)",nnz(covered),numel(covered),mean(qp.Upper-qp.Lower))], ...
            Location="southeast");
        patworks.plotting.internal.enableInteractiveLegend(legend(ax4,legendItems,'Location','northwest'));
        title(ax4,'QueryX Jackknife+-after-Bootstrap (100% Cal Retained)');
        xlabel(ax4,'Held-Out Test Sample (Ordered by Prediction)');
        ylabel(ax4,'Analyte Concentration');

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
        result = demoSupport.result(mfilename,[vipHandles.Figure,overviewFig],metrics,note);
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

function restoreCaller(originalPath,originalFolder,stream,state)
    stream.State = state;
    RandStream.setGlobalStream(stream);
    if ~strcmp(path,originalPath), path(originalPath); end
    if ~strcmp(pwd,originalFolder), cd(originalFolder); end
end
