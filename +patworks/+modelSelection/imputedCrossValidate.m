function result = imputedCrossValidate(template, X, y, options)
    %imputedCrossValidate - Cross-validate a model on data with missing values
    %   RESULT = patworks.modelSelection.imputedCrossValidate(TEMPLATE, X, Y, Splits=S)
    %   works like crossValidate but X may contain NaN: in every fold the
    %   Imputer learns its fill values from the training rows only, fills
    %   both training and test rows, and then TEMPLATE is fitted and scored.
    %   Use it when spectra or variables have gaps; filling NaN once on all
    %   rows before crossValidate leaks test information into training. If
    %   the imputer is a step of your Pipeline, plain crossValidate does the
    %   same; a PCAImputer is always used that way.
    %
    %   Inputs:
    %       TEMPLATE - unfitted estimator or Pipeline, or a function @() returning one
    %       X        - spectra with NaN for missing values (rows = samples), or a
    %                  SpectralData (axis to every fold, SampleIDs sliced)
    %       Y        - responses or class labels (complete); optional for a
    %                  SpectralData (its responses)
    %
    %   Options:
    %       Imputer          - unfitted patworks.preprocessing.FittedImputer
    %                        (default FittedImputer(): column means)
    %       Splits / FoldIDs - the CV design (makeSplits output or a fold per row);
    %                        give exactly one
    %       Scoring          - "auto" (default: "rmse" for regressors, "accuracy"
    %                        for classifiers), a metric name, "model" or f(Y, YP)
    %       Aggregation      - "auto" (default: "pooled", or "mean-fold" for
    %                        Scoring="model"), "pooled" or "mean-fold"
    %       Groups           - group per row; error if a group is split across
    %                        training and test
    %       SampleWeights    - one nonnegative weight per row, used in scoring
    %       Metadata, SampleMetadata - as in crossValidate
    %       ReturnModels     - keep fitted models and FittedImputers (default false)
    %       ReturnIndices    - keep TrainIndices and TestIndices (default true)
    %       Seed             - per-fold random seed (default 2300)
    %       NJobs            - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       The crossValidate fields (Score, MeanScore, PooledScore, FoldScores,
    %       OutOfFoldPredictions, ...) plus FittedImputers with ReturnModels.
    %
    %   Notes:
    %       Unlike crossValidate, ReturnIndices is true by default. A variable
    %       that is entirely NaN in a training fold is an error with the
    %       default imputer.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       X = cal.X;
    %       X(3:7:end, 100:120) = NaN;
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       pls = patworks.regression.PLS(NumComponents=4);
    %       cv = patworks.modelSelection.imputedCrossValidate(pls, X, cal.Y, Splits=s, NJobs=1);
    %       fprintf("RMSECV with fold-wise imputation: %.3f\n", cv.Score);
    %
    %   See also crossValidate, patworks.preprocessing.FittedImputer, makeSplits

    arguments
        template
        X
        y = []
        options.FoldIDs = []
        options.Splits = []
        options.Groups = []
        options.Imputer = patworks.preprocessing.FittedImputer()
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.SampleWeights = []
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.ReturnModels (1,1) {mustBeA(options.ReturnModels, 'logical')} = false
        options.ReturnIndices (1,1) {mustBeA(options.ReturnIndices, 'logical')} = true
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
    end
    probe = template;
    if isa(template, 'function_handle') && isempty(y) && isa(X, 'patworks.SpectralData')
        probe = template();   % only to tell a classifier (labels) from a regressor
    end
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata, probe);
    X = patworks.preprocessing.internal.missingMatrix(X);
    imputer = options.Imputer;
    if ~isa(imputer, 'patworks.preprocessing.FittedImputer') || ~isscalar(imputer)
        error('patworks:modelSelection:InvalidImputer', ...
            ['Supply an unfitted FittedImputer value. For a PCAImputer, make it ' ...
             'the first step of a Pipeline and call crossValidate, which also ' ...
             'records its convergence.']);
    end
    if imputer.IsFitted
        error('patworks:modelSelection:AlreadyFittedImputer', ...
            'Automatic validation requires an unfitted imputer template.');
    end
    result = patworks.modelSelection.internal.runCVFolds(template, X, y, options, imputer);
end
