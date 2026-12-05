function result = demoPipelineTuning(options)
    %demoPipelineTuning - Select preprocessing and PLS using grouped folds
    %   RESULT = demoPipelineTuning ranks small candidate pipelines, refits
    %   the winner and evaluates independent sample groups once. SNV, EMSC,
    %   Savitzky-Golay, Whittaker and native VSN are compared with 2 and 4
    %   PLS components.
    %   Figures show the candidate scores, the test scans before and after
    %   the selected preprocessing, predicted against reference for
    %   calibration and test, and Cook's distance of the calibration scans.
    %
    %   RESULT = demoPipelineTuning(Visible="off",IncludeVSN=false) hides
    %   figures and excludes the VSN candidate. VSN is included by default
    %   and requires base MATLAB only.
    %   UseComponentPath=true reuses each fold's preprocessing across PLS
    %   counts. Set it false to use independent fits through gridSearch.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, demoOutlierDiagnostics,
    %       patworks.modelSelection.gridSearch, patworks.plot.distances
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.IncludeVSN (1,1) {mustBeA(options.IncludeVSN,'logical')} = true
        options.UseComponentPath (1,1) {mustBeA(options.UseComponentPath,'logical')} = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Select preprocessing and PLS using grouped folds", ...
        "Use grouped folds to compare preprocessing and PLS complexity while keeping test specimens out of the search.");
    % @demo 1
    d = demoSupport.makeSpectra();
    candidates = demoSupport.tuningCandidates(IncludeVSN=options.IncludeVSN);
    numFolds = 3;
    splits = patworks.modelSelection.makeSplits(size(d.Cal.Observed,1), ...
        Method='group',Groups=d.Cal.Groups,NumFolds=numFolds,Seed=2300);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,struct2table(candidates));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare candidates inside grouped folds", ...
        "Both search forms fit each preprocessing recipe on training specimens only.");
    % @demo 2
    if options.UseComponentPath
        preprocessing = rmfield(candidates(1:2:end),'Components');
        search = patworks.modelSelection.plsPathSearch(@demoSupport.tuningPreprocessor, ...
            preprocessing,[2 4],d.Cal.Observed,d.Cal.y,Splits=splits,Scoring='rmse');
    else
        search = patworks.modelSelection.gridSearch(@demoSupport.tuningPipeline, ...
            candidates,d.Cal.Observed,d.Cal.y,Splits=splits,Scoring='rmse');
    end
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(search.BestScore,search.BestIndex,VariableNames=["BestCVError","Candidate"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Read the calibration comparison", ...
        "Each point is the mean of the three fold RMSEs. The circled point has the lowest mean.");
    % @demo 3
    selection = plotSelection(candidates,search,numFolds,d.Cal.Groups,options.Visible);
    disp(sortrows(search.Results,{'Rank','Candidate'}));
    % @end

    demoSupport.observe(options.PauseBetweenSteps,selection);
    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Compare calibration, CV and held-out performance", ...
        "Follow the held-out scans through the fitted preprocessing. Compare in-sample error, pooled out-of-fold error from tuning, and error on new specimens.");
    % @demo 4
    spectra = syntheticSpectra(d);
    cal = spectra.role("calibration");
    test = spectra.role("test");
    best = search.BestEstimator;
    calPrediction = best.predict(cal);
    predicted = best.predict(test);
    calGroups = numel(unique(d.Cal.Groups));
    testGroups = numel(unique(d.Test.Groups));
    statistics = demoSupport.calibrationPerformance( ...
        cal.Y,calPrediction,search.BestCV.OutOfFoldPredictions,test.Y,predicted, ...
        SpecimenCounts=[calGroups calGroups testGroups],CreateFigure=false);
    prefix = preprocessingOf(best);
    stages = patworks.plot.preprocessing(prefix, test, Steps=[0 numel(prefix.Steps)], ...
        Visible=options.Visible);
    performance = patworks.plot.predicted(best, cal, test, Visible=options.Visible);
    % @end
    scores = statistics.Summary;
    metrics = struct('CandidateCount',numel(candidates),'BestIndex',search.BestIndex, ...
        'BestParameters',candidates(search.BestIndex),'MeanSplitRMSE',search.BestScore, ...
        'CalibrationRMSE',scores.RMSE(1),'GroupedCVRMSE',scores.RMSE(2), ...
        'TestRMSE',scores.RMSE(3),'TestBias',scores.Bias(3),'TestR2',scores.R2(3), ...
        'TestSpecimenCount',testGroups,'VSNIncluded',options.IncludeVSN, ...
        'ComponentPathUsed',options.UseComponentPath);
    if options.UseComponentPath
        metrics.PLSFitCalls = search.Work.PLSFitCalls;
        metrics.PreprocessingFitCalls = search.Work.PreprocessingFitCalls;
    end
    demoSupport.observe(options.PauseBetweenSteps,scores);
    demoSupport.observe(options.PauseBetweenSteps,performance.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,5,"Inspect Cook's distance on the calibration scans", ...
        "Check which scans influence the regression on its fitted PLS scores. Inspect their residuals and leverage before deciding what to investigate.");
    % @demo 5
    influence = patworks.plot.distances(best, cal, Statistic="cooks", Visible=options.Visible);
    % @end
    figures = [selection stages.Figure performance.Figure influence.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Identical grouped splits compare preprocessing choices. Component paths reuse fitted preprocessing only within the same fold. Test groups are evaluated after refitting; the synthetic winner is not a universal method recommendation.');
    result.Search = search;
    result.RegressionStatistics = statistics;
    result.Influence = influence;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(scores);
    end
end

function fig = plotSelection(candidates,search,numFolds,groups,visible)
    % Each preprocessing setting is paired with the two PLS component counts.
    labels = strings(numel(candidates)/2,1);
    for row = 1:numel(labels)
        steps = preprocessingLabels(candidates(2*row-1));
        labels(row) = "Mean centering only";
        if ~isempty(steps)
            labels(row) = strjoin(steps," + ");
        end
    end
    scores = reshape(search.Results.MeanScore,2,[])';
    rows = (1:numel(labels))';
    fig = demoSupport.newFigure('Choose preprocessing and PLS components',Visible=visible);
    ax = axes(fig);
    hold(ax,'on');
    plot(ax,scores(:,1),rows,'o','DisplayName','2 PLS components','MarkerSize',7, ...
        'MarkerFaceColor',ax.ColorOrder(1,:));
    plot(ax,scores(:,2),rows,'s','DisplayName','4 PLS components','MarkerSize',7, ...
        'MarkerFaceColor',ax.ColorOrder(2,:));
    plot(ax,search.BestScore,ceil(search.BestIndex/2),'ko','DisplayName','Selected', ...
        'MarkerSize',13,'LineWidth',1.2);
    yticks(ax,rows); yticklabels(ax,labels);
    ylim(ax,[.5 numel(rows)+.5]);
    ax.YDir = 'reverse';
    ax.TickLabelInterpreter = 'none';
    grid(ax,'on');
    xlabel(ax,'Mean grouped CV RMSE (simulated response units)');
    title(ax,'Preprocessing and PLS component comparison');
    subtitle(ax,sprintf('%d calibration folds, %d specimens. Mean centering and PLS scaling are shared settings.', ...
        numFolds,numel(unique(groups))));
    legend(ax,'Location','southoutside','Orientation','horizontal','Box','off');
end

function prefix = preprocessingOf(fitted)
    % The fitted preprocessing in front of the PLS step (nested after a component-path search).
    if isa(fitted.Steps{1},'patworks.Pipeline')
        prefix = fitted.Steps{1};
    else
        prefix = patworks.Pipeline.fromFittedSteps(fitted.Steps(1:end-1));
    end
end

function data = syntheticSpectra(d)
    % Observed calibration and test scans of makeSpectra in one SpectralData (Role, Specimen).
    nCal = size(d.Cal.Observed,1);
    nTest = size(d.Test.Observed,1);
    roles = [repmat("calibration",nCal,1); repmat("test",nTest,1)];
    samples = table(roles,[d.Cal.Groups; d.Test.Groups],'VariableNames',{'Role','Specimen'});
    data = patworks.SpectralData([d.Cal.Observed; d.Test.Observed], Axis=d.Axis, ...
        AxisName="Wavelength", AxisUnits="nm", Y=[d.Cal.y; d.Test.y], ...
        ResponseNames="Analyte", ResponseUnits="a.u.", Samples=samples, Name="synthetic");
end

function labels = preprocessingLabels(settings)
    labels = strings(1,0);
    if settings.Scatter ~= "none"
        labels(end+1) = upper(settings.Scatter);
    end
    switch settings.Smoothing
        case "savgol"
            labels(end+1) = sprintf('Savitzky–Golay (%d points)',settings.Window);
        case "whittaker"
            labels(end+1) = sprintf('Whittaker (lambda %g)',settings.Lambda);
    end
end
