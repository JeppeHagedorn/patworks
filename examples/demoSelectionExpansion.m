function result = demoSelectionExpansion(options)
    %demoSelectionExpansion - Design samples and evaluate interval selection
    %   RESULT = demoSelectionExpansion demonstrates deterministic sample
    %   coverage, wavelength-window choice and outer evaluation of the
    %   complete component/window search on generated regression data.
    %
    %   RESULT = demoSelectionExpansion(Visible="off") hides its figure.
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
    projector = patworks.decomposition.PCA(NumComponents=2);
    projector = projector.fit(X);
    scores = projector.transform(X);
    intervalErrors = accumarray(final.Results.PreprocessingCandidate, ...
        final.Results.MeanScore,[],@min);
    fig = demoSupport.newFigure('Calibration design and nested interval PLS',Visible=options.Visible);
    fig.Position(4) = 7;
    palette = patworks.plotting.internal.colorMap('tab10');
    continuousMap = patworks.plotting.internal.colorMap('viridis');
    colormap(fig,continuousMap);
    layout = tiledlayout(fig,2,2,'TileSpacing','compact');
    ax = nexttile(layout);
    colororder(ax,palette);
    scatter(ax,scores(:,1),scores(:,2),22,palette(8,:),'filled'); hold(ax,'on');
    scatter(ax,scores(selected,1),scores(selected,2),46,palette(1,:),'filled');
    xlabel(ax,'PC1'); ylabel(ax,'PC2'); title(ax,'12-sample Kennard-Stone design');
    ax = nexttile(layout);
    colororder(ax,palette);
    bar(ax,1:numel(intervalErrors),intervalErrors,'FaceColor',palette(1,:));
    xlabel(ax,'Ten-channel interval'); ylabel(ax,'Minimum inner CV RMSE');
    title(ax,'Full-calibration selection scores');
    ax = nexttile(layout);
    colororder(ax,palette);
    display = patworks.plotting.PredictedVsActualPlot(y,evaluation.OutOfFoldPredictions, ...
        ColorBy=y,ColorMode="continuous",Colormap="viridis",ColorbarLabel="Observed response");
    display.render(ax,Title=sprintf('Complete-search outer RMSE %.3g',evaluation.PooledScore));
    ax = nexttile(layout);
    colororder(ax,palette);
    plot(ax,1:size(X,2),std(X,0,1),'Color',palette(8,:)); hold(ax,'on');
    selectedSpread = std(X(:,final.SelectedIndices),0,1);
    scatter(ax,final.SelectedIndices,selectedSpread(:),30,palette(1,:),'filled');
    xlabel(ax,'Generated variable index'); ylabel(ax,'Calibration deviation');
    title(ax,sprintf('Final choice: interval %d, %d components', ...
        final.BestIntervalIndex,final.BestNumComponents));
    metrics = struct('Samples',size(X,1),'Variables',size(X,2), ...
        'DesignedCalibrationRows',numel(selected),'OuterRMSE',evaluation.PooledScore, ...
        'SelectionCVRMSE',final.BestScore,'SelectedVariables',numel(final.SelectedIndices), ...
        'ChosenComponents',final.BestNumComponents,'FinalSearchPLSFits',final.Work.PLSFitCalls);
    result = demoSupport.result(mfilename,fig,metrics, ...
        'The sample-design panel is a separate design illustration. Outer folds independently rerun the complete interval/component search; the final all-calibration minimum CV score is selection evidence, not an independent prediction error.');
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
