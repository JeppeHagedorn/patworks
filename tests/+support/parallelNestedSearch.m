function result = parallelNestedSearch(X,y,inner,context,options)
    %parallelNestedSearch - Retain fold context and exercise nested planning
    arguments
        X
        y
        inner
        context
        options.UseRandom = false
        options.ProbeInner = false
        options.FailByHeldOutRow = false
    end
    offset = 0;
    if options.UseRandom, offset = rand(); end
    metadata = context.Metadata;
    names = fieldnames(context.SampleMetadata);
    for index=1:numel(names)
        metadata.(names{index}) = context.SampleMetadata.(names{index});
    end
    fitted = support.ParallelFoldEstimator(Offset=offset, ...
        FailByHeldOutRow=options.FailByHeldOutRow).fit(X,y,Metadata=metadata);
    result = struct('BestEstimator',fitted,'Context',context, ...
        'InnerSplits',inner,'RandomDraw',offset,'Inner',[]);
    if options.ProbeInner
        result.Inner = patworks.modelSelection.crossValidate( ...
            support.ParallelFoldEstimator(),X,y,Splits=inner, ...
            Metadata=context.Metadata,SampleMetadata=context.SampleMetadata, ...
            SampleWeights=context.SampleWeights,Scoring="rmse",NJobs=6);
    end
end
