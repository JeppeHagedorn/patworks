function splits = legacyValidationSplits(result,n)
    %legacyValidationSplits - Recover exact membership from older CV results
    splits = [];
    if all(isfield(result,{'TrainIndices','TestIndices'})) && iscell(result.TrainIndices) && ...
            iscell(result.TestIndices) && ~isempty(result.TrainIndices) && ...
            numel(result.TrainIndices)==numel(result.TestIndices)
        splits = struct('TrainIndices',result.TrainIndices(:),'TestIndices',result.TestIndices(:));
    elseif isfield(result,'FoldIDs') && ~isempty(result.FoldIDs)
        ids = result.FoldIDs(:);
        if numel(ids)~=n, return; end
        % Historical FoldIDs cross-validation fit on all rows outside
        % the indicated fold and ran the folds in sorted label order.
        folds = unique(ids,'sorted');
        splits = arrayfun(@(f)struct('TrainIndices',find(ids~=f),'TestIndices',find(ids==f)),folds);
    end
end
