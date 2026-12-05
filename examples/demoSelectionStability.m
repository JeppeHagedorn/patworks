function result=demoSelectionStability(options)
    %demoSelectionStability - Separate interval stability and outer accuracy
    %   RESULT = demoSelectionStability compares training-resample support
    %   frequency with complete-search outer and independent test errors.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.modelSelection.selectionStability,
    %       patworks.modelSelection.multiIntervalPLSSearch
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Separate interval stability and outer accuracy", ...
        "Keep replicate groups together when measuring interval stability and comparing prediction performance.");
    % @demo 1
    stream=RandStream('mt19937ar','Seed',514);
    X=randn(stream,60,40); y=2*X(:,3)-1.5*X(:,31)+.08*randn(stream,60,1);
    groups=repelem((1:20).',3);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,table(groups(1:9),y(1:9),VariableNames=["Specimen","Response"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Resample whole specimens", ...
        "A high repeat-selection frequency does not establish predictive benefit.");
    % @demo 2
    stability=patworks.modelSelection.selectionStability(@selectIntervals,X,y, ...
        Groups=groups,NumResamples=12,SampleFraction=.75,Seed=71);
    splits=patworks.modelSelection.makeSplits(60,Groups=groups,NumFolds=3,Seed=72);
    evaluation=patworks.modelSelection.nestedValidate(@searchIntervals,X,y, ...
        OuterSplits=splits,Groups=groups,NumInnerFolds=3,Seed=73);
    context=struct('Metadata',struct(),'SampleMetadata',struct(),'SampleWeights',[]);
    final=searchIntervals(X,y,splits,context);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,table([3;31],reshape(stability.SelectionFrequency([3 31]),[],1), ...
        VariableNames=["PlantedChannel","SelectionFrequency"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare selection frequency with external accuracy", ...
        "Inspect which intervals persist across refits and what those choices do to independent errors.");
    % @demo 3
    Xtest=randn(stream,20,40); ytest=2*Xtest(:,3)-1.5*Xtest(:,31)+.08*randn(stream,20,1);
    prediction=final.BestEstimator.predict(Xtest);
    % @end
    colors=patworks.plotting.internal.colorMap('tab10');
    fig=demoSupport.newFigure('Interval stability and independent evaluation',Visible=options.Visible);
    fig.Position(3:4)=[12 8]; layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); bar(ax,1:40,stability.SelectionFrequency,FaceColor=colors(1,:));
    xline(ax,3,'--',Color=colors(8,:)); xline(ax,31,'--',Color=colors(8,:));
    xlabel(ax,'Generated variable'); ylabel(ax,'Training-subsample selection frequency');
    ylim(ax,[0 1.05]); title(ax,'Twelve grouped subsamples; whole intervals selected');
    ax=nexttile(layout); imagesc(ax,stability.PairwiseJaccard,[0 1]);
    colormap(ax,patworks.plotting.internal.colorMap('viridis')); colorbar(ax);
    xlabel(ax,'Successful subsample'); ylabel(ax,'Successful subsample'); title(ax,'Support agreement (Jaccard)');
    display=patworks.plotting.PredictedVsActualPlot(y,evaluation.OutOfFoldPredictions, ...
        ColorBy=y,ColorMode='continuous',Colormap='viridis',ColorbarLabel='Observed response');
    display.render(nexttile(layout),Title=sprintf('Complete multi-interval search: outer RMSE %.3g',evaluation.PooledScore));
    display=patworks.plotting.PredictedVsActualPlot(ytest,prediction, ...
        ColorBy=ytest,ColorMode='continuous',Colormap='viridis',ColorbarLabel='Observed response');
    display.render(nexttile(layout),Title='Independent generated test after final calibration refit');
    metrics=struct('CalibrationSamples',60,'CalibrationGroups',20,'Variables',40, ...
        'Resamples',12,'MeanPairwiseJaccard',stability.MeanPairwiseJaccard, ...
        'OuterRMSE',evaluation.PooledScore,'IndependentTestRMSE',patworks.metrics.rmse(ytest,prediction), ...
        'SelectedIntervals',final.SelectedIntervalIndices,'SelectedFeatures',numel(final.SelectedIndices));
    result=demoSupport.result(mfilename,fig,metrics, ...
        ['Selection frequencies describe repeated grouped training subsamples, not p-values. ' ...
        'Selecting a whole interval gives its noise channels the same mask as its signal channels. ' ...
        'Outer folds rerun the complete multi-interval/component search; the separate final fit ' ...
        'is evaluated on twenty independently generated rows. The stability threshold is not used ' ...
        'to tune the displayed external test result.']);
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function selected=selectIntervals(X,y,context)
    splits=patworks.modelSelection.makeSplits(size(X,1), ...
        Groups=context.Groups,NumFolds=3,Seed=80+context.ResampleIndex);
    selected=searchIntervals(X,y,splits,context);
end
function selected=searchIntervals(X,y,splits,context)
    selected=patworks.modelSelection.multiIntervalPLSSearch(X,y, ...
        Width=10,MaxIntervals=2,Components=1:3,Splits=splits,MaxCandidates=20, ...
        StopOnNoImprovement=false,Metadata=context.Metadata, ...
        SampleMetadata=context.SampleMetadata,SampleWeights=context.SampleWeights);
end
