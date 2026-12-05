function [splits, coverage, ids, values] = resolveSplits(splits, ids, n)
    %resolveSplits - Resolve explicit membership or a complete fold column

    if ~isempty(splits)
        if ~isempty(ids)
            error('patworks:modelSelection:AmbiguousSplits', ...
                'Supply Splits or FoldIDs, not both.');
        end
        values = (1:numel(splits)).';
    else
        if isempty(ids) || ~isvector(ids) || numel(ids) ~= n
            error('patworks:modelSelection:InvalidFolds', ...
                'Supply one fold identifier per row or an explicit split array.');
        end
        ids = ids(:);
        if isnumeric(ids)
            if ~isreal(ids) || any(~isfinite(ids) | ids < 1 | fix(ids) ~= ids)
                error('patworks:modelSelection:InvalidFolds', ...
                    'Numeric FoldIDs must be finite positive integers.');
            end
            [values, ~, codes] = unique(ids, 'sorted');
        else
            codes = patworks.modelSelection.internal.splitLabelCodes( ...
                ids, n, 'FoldIDs', 'patworks:modelSelection:InvalidFolds');
            if iscellstr(ids) || isstring(ids)
                ids = string(ids);
            end
            values = unique(ids, 'stable');
        end
        if numel(values) < 2
            error('patworks:modelSelection:InvalidFolds', ...
                'FoldIDs must identify at least two folds.');
        end
        splits = repmat(struct('TrainIndices', [], 'TestIndices', []), 1, numel(values));
        for k = 1:numel(values)
            splits(k).TrainIndices = find(codes ~= k);
            splits(k).TestIndices = find(codes == k);
        end
    end
    [splits, coverage] = patworks.modelSelection.internal.validateSplits(splits, n);
end
