function result = imputedCrossValidate(template, X, y, options)
    %imputedCrossValidate - Fit missing-value replacements inside each fold
    %   RESULT = imputedCrossValidate(TEMPLATE, X, Y, Splits=S, Imputer=I)
    %   learns NaN replacements strictly inside each training subset before
    %   fitting TEMPLATE, preventing cross-fold imputation leakage.
    %
    %   See also crossValidate, patworks.preprocessing.FittedImputer

    arguments
        template
        X
        y
        options.FoldIDs = []
        options.Splits = []
        options.Groups = []
        options.Imputer = patworks.preprocessing.FittedImputer()
        options.Scoring = "rmse"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "mean-fold"
        options.SampleWeights = []
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.ReturnModels (1,1) {mustBeA(options.ReturnModels, 'logical')} = false
        options.ReturnIndices (1,1) {mustBeA(options.ReturnIndices, 'logical')} = true
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
    end
    X = patworks.preprocessing.internal.missingMatrix(X);
    imputer = options.Imputer;
    if ~isa(imputer, 'patworks.preprocessing.FittedImputer') || ~isscalar(imputer)
        error('patworks:modelSelection:InvalidImputer', ...
            'Supply an unfitted FittedImputer value.');
    end
    if imputer.IsFitted
        error('patworks:modelSelection:AlreadyFittedImputer', ...
            'Automatic validation requires an unfitted imputer template.');
    end
    result = patworks.modelSelection.internal.runCVFolds(template, X, y, options, imputer);
end
