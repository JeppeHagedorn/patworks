classdef FeatureUnion < patworks.compose.ColumnTransformer
    %FeatureUnion - Concatenate transformations of the same input matrix
    %   OBJ = FeatureUnion(BRANCHES) takes N-by-2 rows {NAME, TRANSFORMER}.
    %   Every branch receives all input columns and the same responses.
    %   PrefixFeatureNames=false omits branch-name prefixes.
    %
    %   See also ColumnTransformer, patworks.Pipeline

    methods
        function obj = FeatureUnion(branches, options)
            arguments
                branches {mustBeA(branches, 'cell')}
                options.PrefixFeatureNames (1,1) {mustBeA(options.PrefixFeatureNames, 'logical')} = true
            end
            if ~ismatrix(branches) || size(branches, 2) ~= 2 || isempty(branches)
                error('patworks:compose:InvalidBranches', ...
                    'FeatureUnion requires a nonempty N-by-2 cell array.');
            end
            expanded = [branches, repmat({"all"}, size(branches, 1), 1)];
            obj@patworks.compose.ColumnTransformer( ...
                expanded, PrefixFeatureNames=options.PrefixFeatureNames);
        end
    end
end
