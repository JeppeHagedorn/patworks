function result = plsdaPathSearch(prefixFactory, candidates, components, X, y, options)
    %plsdaPathSearch - Tune native PLSDA component paths within each fold
    %   RESULT = plsdaPathSearch(FACTORY, CANDIDATES, COMPONENTS, X, Y, Splits=S)
    %   compares preprocessing settings and positive component counts using
    %   shared fold-local PLSDA class paths (default Scoring="balancedAccuracy").
    %   ScoreTolerance=T chooses the fewest components within T of the optimum.
    %
    %   See also plsPathSearch, gridSearch, crossValidate

    arguments
        prefixFactory (1,1) {mustBeA(prefixFactory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive}
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y
        options.Splits = []
        options.ScoreTolerance double {mustBeReal, mustBeFinite, mustBeNonnegative} = []
        options.Groups = []
        options.FoldIDs = []
        options.ModelOptions (1,1) {mustBeA(options.ModelOptions, 'struct')} = struct()
        options.Scoring = "balancedAccuracy"
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, {'auto', 'minimize', 'maximize'})} = 'auto'
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, {'record', 'error'})} = 'record'
        options.Refit (1,1) {mustBeA(options.Refit, 'logical')} = true
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "mean-fold"
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end
    X = patworks.internal.matrix(X);
    y = validateClassLabels(y, size(X, 1));
    result = patworks.modelSelection.internal.componentPathSearch( ...
        prefixFactory, candidates, components, X, y, options, ...
        @patworks.classification.PLSDA, "plsdaPathSearch");
end

function labels = validateClassLabels(labels, count)
    accepted = isnumeric(labels) || islogical(labels) || isstring(labels) || ...
        iscellstr(labels) || iscategorical(labels);
    if ~accepted || ~isvector(labels) || numel(labels) ~= count || isempty(labels)
        error('patworks:classification:InvalidLabels', ...
            'Supply one discrete class label per sample.');
    end
    if isnumeric(labels)
        if ~isreal(labels) || any(~isfinite(labels)) || any(fix(labels) ~= labels)
            error('patworks:classification:InvalidLabels', ...
                'Numeric class labels must be finite integers.');
        end
    elseif (isstring(labels) && any(ismissing(labels))) || ...
            (iscategorical(labels) && any(isundefined(labels)))
        error('patworks:classification:InvalidLabels', ...
            'Class labels cannot be missing.');
    end
    labels = labels(:);
end
