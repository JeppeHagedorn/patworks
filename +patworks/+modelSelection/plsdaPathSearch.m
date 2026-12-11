function result = plsdaPathSearch(prefixFactory, candidates, components, X, y, options)
    %plsdaPathSearch - Choose preprocessing and the number of PLS-DA components by cross-validation
    %   RESULT = patworks.modelSelection.plsdaPathSearch(FACTORY, CANDIDATES, COMPONENTS, X, Y, Splits=S)
    %   is plsPathSearch for classification: it cross-validates every
    %   preprocessing candidate with each number of latent variables in
    %   COMPONENTS using PLS-DA, ranks them by balanced accuracy and refits the
    %   best combination on all rows. Use it to set up a PLS-DA classifier; use
    %   gridSearch for SIMCA or SVM-DA settings.
    %
    %   Inputs:
    %       FACTORY    - @(c) returning an unfitted preprocessing step or Pipeline
    %                    for candidate c, or [] for no preprocessing
    %       CANDIDATES - struct array, one element per recipe; struct() for one
    %       COMPONENTS - LV counts to try, e.g. 1:6
    %       X          - spectra (rows = samples), or a SpectralData (axis to every
    %                    fold, SampleIDs sliced; Y defaults to its numeric codes)
    %       Y          - one class label per sample (numbers, strings, categorical)
    %
    %   Options:
    %       Splits / FoldIDs - the CV design (e.g. makeSplits(Method="stratified",
    %                        Labels=Y)); exactly one is required
    %       Scoring          - "balancedAccuracy" (default; "auto" means the same),
    %                        "accuracy", "mcc" (Matthews correlation) or f(Y, YP)
    %       ScoreTolerance   - choose the fewest LVs whose score is within T of the
    %                        best, as an absolute difference (0.02 = two
    %                        percentage points of balanced accuracy); default none
    %       Direction        - "auto" (default: maximize), "minimize" or "maximize";
    %                        required for a scoring function
    %       Aggregation      - "auto" (default, = "pooled": one score over all held-out
    %                        predictions) or "mean-fold" (mean of fold scores)
    %       ModelOptions     - struct of PLSDA options (not NumComponents)
    %       Refit            - refit the chosen model on all rows (default true)
    %       ErrorAction      - "record" (default) or "error"
    %       Groups           - group per row; error if a fold splits a group
    %       SampleWeights    - one nonnegative weight per row, used in scoring
    %       Metadata, SampleMetadata - passed to fit and predict
    %       Seed             - fold k runs with the global stream seeded Seed+k-1,
    %                        as in crossValidate (default 2300)
    %       NJobs            - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       The plsPathSearch fields: BestEstimator (fitted PLSDA or
    %       Pipeline({prefix, PLSDA})), BestNumComponents, BestScore, BestCV,
    %       Results (one row per recipe and LV count), OptimalNumComponents,
    %       AtUpperComponentLimit, ...
    %
    %   Notes:
    %       Only classification metrics are accepted. Use stratified folds so
    %       every class is in every training set. BestScore is optimistic; use
    %       nestedValidate for an honest estimate.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       labels = string(d.Samples.Class);
    %       s = patworks.modelSelection.makeSplits(d.NumSamples, Method="stratified", Labels=labels, NumFolds=5);
    %       result = patworks.modelSelection.plsdaPathSearch(@(~) [], struct(), 1:3, d.X, labels, Splits=s, NJobs=1);
    %       patworks.plot.cvCurve(result);
    %
    %   See also plsPathSearch, gridSearch, patworks.classification.PLSDA,
    %       patworks.metrics.balancedAccuracy, patworks.plot.cvCurve

    arguments
        prefixFactory (1,1) {mustBeA(prefixFactory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive}
        X {patworks.internal.mustBeDataInput}
        y = []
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
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end
    if options.Aggregation == "auto"
        options.Aggregation = "pooled";
    end
    if (ischar(options.Scoring) || isstring(options.Scoring)) && strcmpi(options.Scoring, "auto")
        options.Scoring = "balancedAccuracy";
    end
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata, patworks.classification.PLSDA());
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
        error('patworks:modelSelection:InvalidLabels', ...
            'Supply one discrete class label per sample.');
    end
    if isnumeric(labels)
        if ~isreal(labels) || any(~isfinite(labels)) || any(fix(labels) ~= labels)
            error('patworks:modelSelection:InvalidLabels', ...
                'Numeric class labels must be finite integers.');
        end
    elseif (isstring(labels) && any(ismissing(labels))) || ...
            (iscategorical(labels) && any(isundefined(labels)))
        error('patworks:modelSelection:InvalidLabels', ...
            'Class labels cannot be missing.');
    end
    labels = labels(:);
end
