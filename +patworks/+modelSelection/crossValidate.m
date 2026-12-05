function result = crossValidate(template, X, y, options)
    %crossValidate - Refit fresh models on partitions or explicit splits
    %   RESULT = crossValidate(TEMPLATE, X, Y, Splits=S) or FoldIDs=F refits
    %   an unfitted estimator or zero-input factory independently per split,
    %   scoring held-out predictions via Scoring="model" (default), a named
    %   metric, or a callback with Aggregation="mean-fold" or "pooled".
    %
    %   See also makeSplits, gridSearch, patworks.metrics.evaluate

    arguments
        template
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y
        options.FoldIDs = []
        options.Splits = []
        options.Groups = []
        options.Scoring = "model"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "mean-fold"
        options.SampleWeights = []
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.ReturnModels (1,1) {mustBeA(options.ReturnModels, 'logical')} = false
        options.ReturnIndices (1,1) {mustBeA(options.ReturnIndices, 'logical')} = false
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
    end
    X = patworks.internal.matrix(X);
    result = patworks.modelSelection.internal.runCVFolds(template, X, y, options, []);
end
