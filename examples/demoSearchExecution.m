function result = demoSearchExecution(options)
    %demoSearchExecution - Compare independent and shared PLSDA component fits
    %   RESULT = demoSearchExecution selects preprocessing and component
    %   counts on calibration-only stratified folds. Native class paths
    %   reuse one supporting PLSDA fit per preprocessing choice and split.
    %   All candidate scores and selected predictions are checked against
    %   independent fits before the held-out rows are scored.
    %
    %   RESULT = demoSearchExecution(NJobs=6,Visible="off") also requests
    %   generic candidate parallelism. Work also runs in parallel by default when
    %   available. Use NJobs=1 for a serial comparison.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.modelSelection.plsdaPathSearch,
    %       patworks.modelSelection.sampleParameters, patworks.plot.cvCurve,
    %       patworks.plot.confusion
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare independent and shared PLSDA component fits", ...
        "Use the same stratified training folds for shared and independent component-path fits.");
    %% Reserve a deterministic stratified holdout before selecting settings
    stream = RandStream('mt19937ar','Seed',771);
    n = 60; axisValues = linspace(900,1700,80);
    labels = repmat(["A";"B";"C"],n/3,1);
    centers = [1100 1300 1500];
    X = zeros(n,numel(axisValues));
    for index=1:n
        classIndex = find(labels(index)==["A","B","C"]);
        X(index,:) = 1+.1*randn(stream)+ ...
            exp(-((axisValues-centers(classIndex))/65).^2)+ ...
            .04*randn(stream,1,numel(axisValues));
    end
    % @demo 1
    holdout = patworks.modelSelection.makeSplits(n,Method="holdout", ...
        Labels=labels,TestFraction=.25,Seed=772);
    training = holdout.TrainIndices; test = holdout.TestIndices;
    splits = patworks.modelSelection.makeSplits(numel(training),Method="stratified", ...
        Labels=labels(training),NumFolds=3,Seed=773);
    prefixes = struct('SNV',{false,true});
    candidates = patworks.modelSelection.parameterGrid( ...
        struct('Components',1:4,'SNV',[false true]));
    % @end

    %% Compare every score, keeping the same candidate ordering
    demoSupport.observe(options.PauseBetweenSteps,struct2table(candidates));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal numerical parity and fit counts", ...
        "Check that the two implementations agree on the winning candidate and held-out predictions.");
    % @demo 2
    ordinary = patworks.modelSelection.gridSearch(@pipeline,candidates, ...
        X(training,:),labels(training),Splits=splits, ...
        Scoring="balancedAccuracy",NJobs=options.NJobs);
    paths = patworks.modelSelection.plsdaPathSearch(@prefix,prefixes,1:4, ...
        X(training,:),labels(training),Splits=splits,NJobs=options.NJobs);
    assert(isequal(ordinary.Results.MeanScore,paths.Results.MeanScore));
    assert(isequal(ordinary.BestCV.OutOfFoldPredictions,paths.BestCV.OutOfFoldPredictions));
    predicted = paths.BestEstimator.predict(X(test,:));
    accuracy = patworks.metrics.balancedAccuracy(labels(test),predicted);
    % @end

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Read the chosen class path and the held-out confusion", ...
        "The curve shows the cross-validated balanced accuracy of the chosen preprocessing for each component count; the confusion matrix scores the untouched rows once.");
    %% Distribution descriptors also produce ordinary inspectable candidates
    spec = struct('Components',struct('Type',"integer",'Lower',1,'Upper',4), ...
        'SNV',struct('Type',"categorical",'Values',[false true]));
    sampled = patworks.modelSelection.sampleParameters(spec,NumCandidates=5,Seed=774);
    % @demo 3
    heldOut = patworks.SpectralData(X(test,:), Axis=axisValues, AxisName="Wavelength", ...
        AxisUnits="nm", Samples=table(labels(test),'VariableNames',{'Class'}), Name="synthetic");
    curve = patworks.plot.cvCurve(paths, Visible=options.Visible);
    confusion = patworks.plot.confusion(paths.BestEstimator, heldOut, Visible=options.Visible);
    % @end
    parity = table(paths.Results.NumComponents,paths.Results.PreprocessingCandidate==2, ...
        ordinary.Results.MeanScore,paths.Results.MeanScore, ...
        VariableNames=["Components","SNV","IndependentScore","SharedPathScore"]);
    demoSupport.observe(options.PauseBetweenSteps,parity);
    demoSupport.observe(options.PauseBetweenSteps,table(numel(candidates)*numel(splits)+1, ...
        paths.Work.PLSFitCalls,VariableNames=["IndependentPLSFits","SharedPathPLSFits"]));
    demoSupport.observe(options.PauseBetweenSteps,confusion.Figure);
    metrics = struct('CalibrationRows',numel(training),'TestRows',numel(test), ...
        'CandidateCount',numel(candidates),'MeanSplitBalancedAccuracy',paths.BestScore, ...
        'HoldoutBalancedAccuracy',accuracy,'IndependentFitCalls', ...
        numel(candidates)*numel(splits)+1,'PathFitCalls',paths.Work.PLSFitCalls, ...
        'AllScoresEqual',true,'Execution',ordinary.Execution, ...
        'SampledParameters',sampled);
    result = demoSupport.result(mfilename,[curve.Figure confusion.Figure],metrics, ...
        'Class paths retain per-count score-space centroids. Holdout rows are used only after selection; execution speed needs a separate repeated benchmark.');
    result.Search = paths;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function result = prefix(settings)
    steps = {};
    if settings.SNV, steps{end+1} = patworks.preprocessing.SNV(); end
    steps{end+1} = patworks.preprocessing.MeanCenter();
    result = patworks.Pipeline(steps);
end

function result = pipeline(settings)
    result = patworks.Pipeline({prefix(settings), ...
        patworks.classification.PLSDA(NumComponents=settings.Components)});
end
