function result = plsPathSearch(prefixFactory, candidates, components, X, y, options)
    %plsPathSearch - Tune native PLS paths with one preprocessing fit per fold
    %   RESULT = plsPathSearch(FACTORY, CANDIDATES, COMPONENTS, X, Y, Splits=S)
    %   compares preprocessing settings and positive component counts using
    %   vectorized path evaluation inside each fold (supply Splits or FoldIDs).
    %   ScoreTolerance=T selects the most parsimonious model whose score is
    %   within T of the optimum (an absolute difference in the score's
    %   units, e.g. 0.1 mg of RMSECV, not a fraction) while OptimalIndex
    %   retains the numerical optimum.
    %
    %   See also plsdaPathSearch, gridSearch, crossValidate

    arguments
        prefixFactory (1,1) {mustBeA(prefixFactory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive}
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        options.Splits = []
        options.Groups = []
        options.FoldIDs = []
        options.ModelOptions (1,1) {mustBeA(options.ModelOptions, 'struct')} = struct()
        options.Scoring = "rmse"
        options.ScoreTolerance double {mustBeReal, mustBeFinite, mustBeNonnegative} = []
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
    y = patworks.regression.internal.responseMatrix(y, size(X, 1));
    result = patworks.modelSelection.internal.componentPathSearch( ...
        prefixFactory, candidates, components, X, y, options, ...
        @patworks.regression.PLS, "plsPathSearch");
end
