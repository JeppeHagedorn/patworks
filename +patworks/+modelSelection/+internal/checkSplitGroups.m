function checkSplitGroups(splits,groups,n)
    %checkSplitGroups - Reject a train/test crossing of a physical unit
    if isempty(groups), return; end
    codes = patworks.modelSelection.internal.splitLabelCodes(groups,n,'Groups');
    for fold=1:numel(splits)
        train = codes(splits(fold).TrainIndices);
        test = codes(splits(fold).TestIndices);
        if ~isempty(intersect(train,test))
            error('patworks:modelSelection:GroupLeakage', ...
                ['Split %d places observations from the same group in training and test. ' ...
                 'Build group folds with makeSplits(n, Method="group", Groups=groups) ' ...
                 '(n = number of rows) and pass them as Splits.'],fold);
        end
    end
end
