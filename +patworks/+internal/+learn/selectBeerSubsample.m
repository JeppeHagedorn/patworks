function selection=selectBeerSubsample(X,y,context)
    %selectBeerSubsample - Select a complete interval on one beer subsample
    %   SELECTION = selectBeerSubsample(X,Y,CONTEXT) creates three fresh
    %   seeded folds and repeats the complete interval/component search.
    %
    %   See also patworks.modelSelection.selectionStability,
    %   patworks.modelSelection.intervalPLSSearch
    folds=patworks.modelSelection.makeSplits(size(X,1),NumFolds=3,Seed=context.Seed);
    selection=patworks.modelSelection.intervalPLSSearch(X,y, ...
        Width=ceil(size(X,2)/8),Components=1:5,Splits=folds, ...
        PreprocessingFactory=@(~) patworks.preprocessing.StandardScaler(WithStd=false), ...
        ModelOptions=struct('Scale',false),Metadata=context.Metadata, ...
        SampleMetadata=context.SampleMetadata,ErrorAction='error');
end
