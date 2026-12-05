function result = demoPLSValidation(options)
    %demoPLSValidation - Choose PLS components using grouped folds
    %   RESULT = demoPLSValidation ranks two and four components on
    %   calibration folds, then evaluates new specimen groups once.
    %   The performance figure shows RMSEC, pooled RMSECV, RMSEP, bias,
    %   R-squared and signed residuals for the selected pipeline.
    %
    %   The demo pauses interactively and narrates in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   CreateFigures=false returns results without opening graphics.
    %
    %   See also demoCoffeePLSDA, patworks.modelSelection.crossValidate
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    interactive = demoSupport.showSteps(options.PauseBetweenSteps);
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect the partition", ...
        "Two scans can share a specimen. Keep each specimen in one group.");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    if interactive
        fprintf("%d calibration specimens and %d untouched test specimens.\n", ...
            numel(unique(d.Cal.Groups)),numel(unique(d.Test.Groups)));
    end
    counts = [2 4]; errors = zeros(size(counts)); templates = cell(size(counts));
    predictions = cell(size(counts));
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(d.Cal.Groups(1:8),d.Cal.FoldIDs(1:8),VariableNames=["Specimen","Fold"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Choose components on calibration groups", ...
        "Each fold refits the smoother, centering and PLS recipe from its training scans.");
    for k=1:numel(counts)
        % @demo 2
        templates{k} = patworks.Pipeline({ ...
            patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
            patworks.preprocessing.StandardScaler(WithStd=false), ...
            patworks.regression.PLS(NumComponents=counts(k))});
        cv = patworks.modelSelection.crossValidate(templates{k}, ...
            d.Cal.Noisy,d.Cal.y,FoldIDs=d.Cal.FoldIDs,Groups=d.Cal.Groups, ...
            Scoring="rmse",Aggregation="pooled");
        predictions{k} = cv.OutOfFoldPredictions;
        errors(k) = cv.PooledScore;
        % @end
    end
    candidates = table(counts.',errors.',VariableNames=["Components","CalibrationCVRMSE"]);
    [~,best] = min(errors);
    demoSupport.observe(options.PauseBetweenSteps,candidates);
    selection = gobjects(0);
    if options.CreateFigures
        selection = plotComponentChoice(counts,errors,best,options.Visible);
        demoSupport.observe(options.PauseBetweenSteps,selection);
    end
    fitted = templates{best}.fit(d.Cal.Noisy,d.Cal.y);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the untouched test groups", ...
        "Compare the fit, the pooled out-of-fold predictions used for tuning, and the predictions on new specimens.");
    % @demo 3
    calPrediction = fitted.predict(d.Cal.Noisy);
    testPrediction = fitted.predict(d.Test.Noisy);
    % @end
    calGroups = numel(unique(d.Cal.Groups));
    testGroups = numel(unique(d.Test.Groups));
    % @demo 3
    [statistics,performance] = demoSupport.calibrationPerformance( ...
        d.Cal.y,calPrediction,predictions{best},d.Test.y,testPrediction, ...
        SpecimenCounts=[calGroups calGroups testGroups], ...
        Visible=options.Visible,CreateFigure=options.CreateFigures);
    % @end
    scores = statistics.Summary;
    metrics = struct('ChosenComponents',counts(best), ...
        'CalibrationRMSE',scores.RMSE(1),'SelectedCVRMSE',scores.RMSE(2), ...
        'TestRMSE',scores.RMSE(3),'TestBias',scores.Bias(3),'TestR2',scores.R2(3));
    metrics.CandidateComponents = counts;
    metrics.CalibrationCVRMSE = errors;
    test = table(d.Test.Groups,d.Test.y,testPrediction, ...
        testPrediction-d.Test.y,VariableNames=["Specimen","Reference","Prediction","Error"]);
    if interactive
        disp(test);
        disp(scores);
    end
    result = demoSupport.result(mfilename,[selection performance],metrics, ...
        'Candidate choice uses grouped calibration folds. New specimen groups are scored after refitting.');
    result.Candidates = candidates;
    result.TestPredictions = test;
    result.Model = fitted;
    result.RegressionStatistics = statistics;
end

function selection = plotComponentChoice(counts,errors,best,visible)
    selection = demoSupport.newFigure('Grouped CV component choice',Visible=visible);
    ax = axes(selection);
    bars = bar(ax,counts,errors,'FaceColor','flat');
    colors = patworks.plotting.internal.colorMap('tab10');
    bars.CData = repmat([.65 .69 .73],numel(counts),1);
    bars.CData(best,:) = colors(1,:);
    xticks(ax,counts);
    xlabel(ax,'PLS components'); ylabel(ax,'Pooled grouped RMSECV (simulated units)');
    title(ax,sprintf('Selected %d PLS components',counts(best)));
    grid(ax,'on');
end
