function result = demoSelectionExpansion(options)
    %demoSelectionExpansion - Design samples and evaluate interval selection
    %   RESULT = demoSelectionExpansion demonstrates deterministic sample
    %   coverage, wavelength-window choice and outer evaluation of the
    %   complete component/window search on generated regression data.
    %
    %   RESULT = demoSelectionExpansion(Visible="off") hides its figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.modelSelection.selectSamples,
    %       patworks.modelSelection.intervalPLSSearch,
    %       patworks.modelSelection.nestedValidate
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Design samples and evaluate interval selection", ...
        "Separate design selection, calibration-only interval search, and complete-search validation.");
    % @demo 1
    stream = RandStream('mt19937ar','Seed',411);
    X = randn(stream,60,40);
    y = 2*X(:,3)-.5*X(:,7)+.08*randn(stream,60,1);
    d = patworks.SpectralData(X,Y=y,AxisName="Channel",ResponseNames="Response",Name="generated");
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(X(1:5,3),X(1:5,7),y(1:5),VariableNames=["Channel3","Channel7","Response"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the design and its validation", ...
        "Compare sampled coverage, interval scores, and outer-fold predictions before inspecting the final refitted recipe.");
    % @demo 2
    [selected,design] = patworks.modelSelection.selectSamples(X,12);
    outer = patworks.modelSelection.makeSplits(size(X,1),NumFolds=3,Seed=2300);
    evaluation = patworks.modelSelection.nestedValidate(@searchIntervals,X,y, ...
        OuterSplits=outer,NumInnerFolds=3,Seed=17);
    final = searchIntervals(X,y,outer,struct());
    % @end

    % Where do the 12 Kennard-Stone samples sit in the PCA score space?
    designRole = repmat("not selected",d.NumSamples,1);
    designRole(selected) = "Kennard-Stone design";
    projector = fit(patworks.decomposition.PCA(NumComponents=2),d);
    designPlot = patworks.plot.scores(projector,d,ColorBy=designRole,Ellipse=false, ...
        Title="12-sample Kennard-Stone design",Visible=options.Visible);

    % Best cross-validated error of each ten-channel window (over 1-3 components).
    intervalRMSECV = accumarray(final.Results.PreprocessingCandidate,final.Results.MeanScore,[],@min);
    demoSupport.observe(options.PauseBetweenSteps, ...
        table((1:numel(intervalRMSECV)).',intervalRMSECV,VariableNames=["Interval","BestRMSECV"]));

    % The window chosen on all calibration rows, shaded over the mean signal.
    choiceTitle = sprintf("Final choice: interval %d, %d components", ...
        final.BestIntervalIndex,final.BestNumComponents);
    regionPlot = patworks.plot.regions(final,d,YLabel="Generated signal", ...
        Title=choiceTitle,Visible=options.Visible);

    % Outer-fold predictions: every outer fold reran the complete interval search.
    % patworks.plot.predicted needs a fitted model, so these out-of-fold
    % predictions go through the plotting engine directly.
    outerPlot = patworks.plotting.PredictedVsActualPlot(y,evaluation.OutOfFoldPredictions, ...
        Label="Outer folds");
    outerFigure = outerPlot.show(Visible=options.Visible, ...
        Title=sprintf("Complete-search outer RMSE %.3g",evaluation.PooledScore), ...
        XLabel="Reference response",YLabel="Out-of-fold prediction");

    metrics = struct('Samples',size(X,1),'Variables',size(X,2), ...
        'DesignedCalibrationRows',numel(selected),'OuterRMSE',evaluation.PooledScore, ...
        'SelectionCVRMSE',final.BestScore,'SelectedVariables',numel(final.SelectedIndices), ...
        'ChosenComponents',final.BestNumComponents,'FinalSearchPLSFits',final.Work.PLSFitCalls);
    figures = [designPlot.Figure,regionPlot.Figure,outerFigure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'The sample-design plot is a separate design illustration. Outer folds independently rerun the complete interval/component search; the final all-calibration minimum CV score is selection evidence, not an independent prediction error.');
    result.Design = design;
    result.Evaluation = evaluation;
    result.FinalSearch = final;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function result = searchIntervals(X,y,splits,context)
    metadata = struct(); sample = struct();
    if isfield(context,'Metadata'), metadata = context.Metadata; end
    if isfield(context,'SampleMetadata'), sample = context.SampleMetadata; end
    result = patworks.modelSelection.intervalPLSSearch(X,y, ...
        Width=10,Components=1:3,Splits=splits, ...
        ModelOptions=struct('Scale',false),Metadata=metadata,SampleMetadata=sample);
end
