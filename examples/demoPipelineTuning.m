function result = demoPipelineTuning(options)
    %demoPipelineTuning - Select preprocessing and PLS using grouped folds
    %   RESULT = demoPipelineTuning ranks small candidate pipelines, refits
    %   the winner and evaluates independent sample groups once. SNV, EMSC,
    %   Savitzky-Golay, Whittaker and native VSN are compared with 2 and 4
    %   PLS components.
    %   Figures show the candidate scores, selected preprocessing, and
    %   calibration, CV and test performance. The last figure shows Cook's
    %   distance and residual versus leverage for calibration scans.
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
    %       patworks.modelSelection.gridSearch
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
        "Follow one held-out scan through the fitted preprocessing. Compare in-sample error, pooled out-of-fold error from tuning, and error on new specimens.");
    % @demo 4
    calPrediction = search.BestEstimator.predict(d.Cal.Observed);
    predicted = search.BestEstimator.predict(d.Test.Observed);
    calGroups = numel(unique(d.Cal.Groups));
    testGroups = numel(unique(d.Test.Groups));
    [statistics,performance] = demoSupport.calibrationPerformance( ...
        d.Cal.y,calPrediction,search.BestCV.OutOfFoldPredictions,d.Test.y,predicted, ...
        SpecimenCounts=[calGroups calGroups testGroups],Visible=options.Visible);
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
    preprocessing = plotPreprocessing(d,search.BestEstimator,metrics.BestParameters,options.Visible);
    demoSupport.observe(options.PauseBetweenSteps,performance);
    demoSupport.reviewStep(options.PauseBetweenSteps,5,"Inspect Cook's distance on the calibration scans", ...
        "Check which scans influence the regression on its fitted PLS scores. Inspect their residuals and leverage before deciding what to investigate.");
    % @demo 5
    influence = patworks.plotting.RegressionInfluencePlot( ...
        search.BestEstimator,d.Cal.Observed,d.Cal.y,Components=metrics.BestParameters.Components, ...
        SampleIDs="Specimen "+string(d.Cal.Groups));
    cook = influence.show(Visible=options.Visible);
    % @end
    cook.Name = "Calibration Cook's distance and leverage";
    result = demoSupport.result(mfilename,[selection preprocessing performance cook],metrics, ...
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

function fig = plotPreprocessing(d,fitted,parameters,visible)
    % Component-path search returns preprocessing as a nested pipeline.
    preprocessing = fitted;
    if isa(fitted.Steps{1},'patworks.Pipeline')
        preprocessing = fitted.Steps{1};
    end
    labels = ["Raw spectrum (one held-out scan)", ...
        preprocessingLabels(parameters),"Mean centering"];
    fig = demoSupport.newFigure('Selected preprocessing on a held-out scan',Visible=visible);
    fig.Position(3:4) = [9 6];
    layout = tiledlayout(fig,numel(labels),1,'TileSpacing','compact','Padding','compact');
    title(layout,sprintf('Selected pipeline with %d PLS components',parameters.Components));

    for stage = 1:numel(labels)
        ax = nexttile(layout);
        transformed = preprocessing.transformThrough(d.Test.Observed(1,:),stage-1);
        plot(ax,d.Axis,transformed,'LineWidth',1.3);
        xlim(ax,[d.Axis(1) d.Axis(end)]);
        title(ax,labels(stage));
        ylabel(ax,'Signal (a.u.)');
        grid(ax,'on');
        if stage < numel(labels)
            ax.XTickLabel = [];
        else
            xlabel(ax,'Wavelength (nm)');
        end
    end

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
