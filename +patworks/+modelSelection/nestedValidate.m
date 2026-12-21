function result = nestedValidate(searchFcn, X, y, options)
    %nestedValidate - Validate a complete model search on outer folds (nested cross-validation)
    %   RESULT = patworks.modelSelection.nestedValidate(SEARCH, X, Y, Splits=S)
    %   runs your whole model search (preprocessing choice, LVs, windows, ...)
    %   again inside every outer training set, with its own inner folds, and
    %   predicts the outer test rows with the model that search chose. Rows of
    %   an outer test set never influence the choice made for them, so Score
    %   is an honest estimate of how the complete procedure performs on new
    %   samples. Use it to report the error of a tuned model when no
    %   independent test set exists; the BestScore of a search is optimistic.
    %
    %   Inputs:
    %       SEARCH - @(XTRAIN, YTRAIN, INNERSPLITS, CONTEXT) that runs a search
    %                (plsPathSearch, gridSearch, ...) with Splits=INNERSPLITS and
    %                returns a struct whose BestEstimator is fitted. CONTEXT holds
    %                Metadata, SampleMetadata (training rows), SampleWeights,
    %                Groups, TrainIndices, Seed and FoldIndex. With a
    %                SpectralData X, XTRAIN is the SpectralData of the training
    %                rows (axis and SampleIDs travel with it)
    %       X, Y   - spectra (rows = samples) and responses or labels; X may be
    %                a SpectralData (Y optional, D.Y)
    %
    %   Options:
    %       Splits         - the outer design, e.g. makeSplits output (required);
    %                        OuterSplits= is the same option (both accepted)
    %       NumInnerFolds  - inner folds made with makeSplits (default 3)
    %       InnerDesign    - struct of makeSplits options for the inner folds, e.g.
    %                        struct('Method', "venetian"); Labels or FoldIDs given
    %                        for all original rows (not Groups or Seed)
    %       InnerSplitsFcn - @(XTRAIN, YTRAIN, CONTEXT) returning the inner splits
    %                        instead of InnerDesign. When X has NaN, XTRAIN
    %                        has them too: an X-based design (Kennard-Stone,
    %                        duplex) must handle or reject the gaps
    %       Groups         - group per row; kept together at both levels (error if
    %                        an outer split divides a group: build OuterSplits
    %                        with makeSplits(n, Method="group", Groups=g))
    %       Seed           - seed for outer fold k is Seed+k-1 (inner splits and
    %                        the search's random stream; default 2300)
    %       Scoring        - outer metric: "auto" (default: the named metric the
    %                        inner search reports in its Scoring field, else
    %                        "rmse", or "accuracy" when the chosen model is a
    %                        classifier or Y holds labels), a metric name or f(Y, YP)
    %       Aggregation    - "pooled" (default: one score over all outer
    %                        predictions) or "mean-fold": which score is Score
    %       SampleWeights  - one nonnegative weight per row (scoring and CONTEXT)
    %       Metadata       - struct given to SEARCH (CONTEXT.Metadata) and predict;
    %                        SampleIDs and per-row column vectors are sliced like
    %                        SampleMetadata
    %       SampleMetadata - per-row fields, sliced to the outer training or test rows
    %       NJobs          - "auto" (default: outer folds in parallel when
    %                        possible), 1 for serial, or a worker count
    %
    %   Result:
    %       Score                - the outer score (PooledScore or MeanScore)
    %       MeanScore, FoldScores - mean of the outer fold scores, and each
    %       PooledScore          - score of all outer predictions together
    %       OutOfFoldPredictions - one prediction per row (when every row is
    %                            tested exactly once)
    %       Searches             - each outer fold's search result (what was chosen)
    %       OuterSplits (also as Splits), InnerSplitsLocal (rows of the training set),
    %       InnerSplitsOriginal (original rows), SplitPredictions,
    %       PooledPredictions, PooledTruth, PooledSampleIndices, Execution
    %
    %   Notes:
    %       The choices in Searches can differ between outer folds; that spread
    %       is part of what is validated. For the final model, run the search
    %       once on all data. See docs/VALIDATION.md.
    %       X may contain NaN; SEARCH then sees the gaps and accepts them only
    %       for models that fit with missing predictors (gridSearch or
    %       randomSearch with MissingX="em" or an imputer step), and
    %       their inner candidates with a non-converged imputation fail
    %       (patworks:modelSelection:EMNotConverged; AllowNonconvergedEM).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       outer = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
    %       search = @(X, y, inner, ~) patworks.modelSelection.plsPathSearch(@(~) [], struct(), 1:6, X, y, Splits=inner, NJobs=1);
    %       result = patworks.modelSelection.nestedValidate(search, cal, Splits=outer, NJobs=1);
    %       fprintf("Nested RMSECV = %.3f\n", result.Score);
    %
    %   See also makeSplits, plsPathSearch, gridSearch, crossValidate,
    %       patworks.metrics.pairedModelComparison

    arguments
        searchFcn (1,1) {mustBeA(searchFcn, 'function_handle')}
        X {patworks.internal.mustBeDataInput}
        y = []
        options.Splits = []
        options.OuterSplits = []
        options.NumInnerFolds (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.NumInnerFolds, 2)} = 3
        options.InnerSplitsFcn = []
        options.InnerDesign (1,1) struct = struct()
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.Groups = []
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "pooled"
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    [X, y, options.Metadata, options.SampleMetadata, source] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata);
    if isnumeric(X) && any(isnan(X), 'all')
        % Gaps reach SEARCH, which accepts them only for models that fit
        % with missing predictors (e.g. gridSearch with MissingX="em").
        X = patworks.preprocessing.internal.missingMatrix(X);
    else
        X = patworks.internal.matrix(X);
    end
    n = size(X, 1);
    if isvector(y) && numel(y) == n
        y = y(:);
    end
    if ~ismatrix(y) || size(y, 1) ~= n || isempty(y)
        error('patworks:modelSelection:ResponseSize', 'Y must have one row per sample.');
    end
    validateInnerDesignOptions(options, n);

    outerDesign = options.Splits;
    if ~isempty(options.OuterSplits)
        if ~isempty(outerDesign) && ~isequal(outerDesign, options.OuterSplits)
            error('patworks:arguments:AliasConflict', ...
                'nestedValidate: Splits and OuterSplits were both given with different values; use one.');
        end
        outerDesign = options.OuterSplits;
    end
    [outer, coverage] = patworks.modelSelection.internal.validateSplits(outerDesign, n);
    groupCodes = patworks.modelSelection.internal.splitLabelCodes( ...
        options.Groups, n, 'Groups', 'patworks:modelSelection:NestedGroups');
    ensureGroupSeparation(outer, groupCodes);
    sampleNames = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, [], n);

    weights = options.SampleWeights;
    if ~isempty(weights)
        weights = patworks.metrics.internal.weights(weights, n);
    end
    autoScoring = ~isa(options.Scoring, 'function_handle') && ...
        (ischar(options.Scoring) && isrow(options.Scoring) || ...
        isstring(options.Scoring) && isscalar(options.Scoring)) && ...
        strcmpi(options.Scoring, 'auto');
    if ~isa(options.Scoring, 'function_handle') && ~autoScoring
        patworks.metrics.definition(options.Scoring);
    end

    originalStream = RandStream.getGlobalStream;
    originalState = originalStream.State;
    restoreCaller = onCleanup(@() restoreStream(originalStream, originalState));

    foldCount = numel(outer);
    execution = patworks.internal.parallelPlan(foldCount, ...
        NJobs=options.NJobs, ...
        WorkEstimate=numel(X) * foldCount * double(options.NumInnerFolds), ...
        TaskName="nested-validation outer folds");
    tasks = patworks.internal.executeTasks( ...
        @(fold) evaluateOuter(searchFcn, X, y, outer, fold, options, sampleNames, ...
            weights, groupCodes, source), ...
        execution);

    searches = cell(foldCount, 1);
    localSplits = cell(foldCount, 1);
    originalSplits = cell(foldCount, 1);
    predictions = cell(foldCount, 1);
    truths = cell(foldCount, 1);
    testRows = cell(foldCount, 1);
    foldScores = zeros(foldCount, 1);
    pooledWeights = cell(foldCount, 1);

    for fold = 1:foldCount
        test = outer(fold).TestIndices;
        localSplits{fold} = tasks{fold}.Inner;
        originalSplits{fold} = tasks{fold}.MappedInner;
        foldScores(fold) = tasks{fold}.Score;
        searches{fold} = tasks{fold}.Search;
        predictions{fold} = tasks{fold}.Predictions;
        truths{fold} = y(test, :);
        testRows{fold} = test;
        if ~isempty(weights)
            pooledWeights{fold} = weights(test);
        end
    end

    allPredictions = vertcat(predictions{:});
    allTruth = vertcat(truths{:});
    allRows = vertcat(testRows{:});
    allWeights = vertcat(pooledWeights{:});
    outOfFold = [];
    if all(coverage == 1)
        outOfFold = repmat(allPredictions(1, :), n, 1);
        outOfFold(allRows, :) = allPredictions;
    end

    scoring = tasks{1}.Scoring;
    pooledScore = scoreOuter(scoring, allTruth, allPredictions, allWeights, false);
    finalScore = mean(foldScores);
    if options.Aggregation == "pooled"
        finalScore = pooledScore;
    end

    result = struct( ...
        'Searches', {searches}, 'OuterSplits', outer, 'Splits', outer, ...
        'InnerSplitsLocal', {localSplits}, 'InnerSplitsOriginal', {originalSplits}, ...
        'SplitPredictions', {predictions}, 'FoldScores', foldScores, ...
        'MeanScore', mean(foldScores), 'PooledScore', pooledScore, ...
        'PooledPredictions', {allPredictions}, 'PooledTruth', {allTruth}, ...
        'PooledSampleIndices', allRows, 'OutOfFoldPredictions', {outOfFold}, ...
        'TestCounts', coverage, 'IsPartition', all(coverage == 1), ...
        'Scoring', scoring, 'Execution', execution, ...
        'PooledWeights', allWeights, 'Groups', {options.Groups(:)}, ...
        'Aggregation', options.Aggregation, 'Score', finalScore, ...
        'Seed', double(options.Seed));
    clear restoreCaller
end

function validateInnerDesignOptions(options, n)
    if ~isempty(options.InnerSplitsFcn) && ...
            ~(isa(options.InnerSplitsFcn, 'function_handle') && isscalar(options.InnerSplitsFcn))
        error('patworks:modelSelection:NestedInnerFactory', ...
            'InnerSplitsFcn must be empty or one function handle.');
    end
    designFields = fieldnames(options.InnerDesign);
    if ~isempty(designFields) && ~isempty(options.InnerSplitsFcn)
        error('patworks:modelSelection:NestedInnerDesign', ...
            'Choose InnerDesign or InnerSplitsFcn.');
    end
    if any(ismember(designFields, {'Groups', 'Seed'}))
        error('patworks:modelSelection:NestedInnerDesign', ...
            'Set Groups and Seed on nestedValidate so both levels use the same independent units.');
    end
    for field = ["Labels", "FoldIDs"]
        if isfield(options.InnerDesign, field)
            values = options.InnerDesign.(field);
            if ~isempty(values) && (~isvector(values) || numel(values) ~= n)
                error('patworks:modelSelection:NestedInnerDesign', ...
                    'InnerDesign.%s needs one value per original row.', field);
            end
        end
    end
end

function result = evaluateOuter(searchFcn, X, y, outer, fold, options, sampleNames, ...
        weights, groupCodes, source)
    original = RandStream.getGlobalStream;
    state = original.State;
    cleanup = onCleanup(@() restoreStream(original, state));
    seed = mod(double(options.Seed) + fold - 1, 4294967296);
    RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', seed));

    train = outer(fold).TrainIndices;
    test = outer(fold).TestIndices;
    trainSampleMeta = patworks.modelSelection.internal.sliceMetadata( ...
        struct(), options.SampleMetadata, train, sampleNames);
    context = struct( ...
        'Metadata', options.Metadata, ...
        'SampleMetadata', trainSampleMeta, ...
        'SampleWeights', [], ...
        'Groups', [], ...
        'TrainIndices', train, ...
        'Seed', seed, ...
        'FoldIndex', fold);
    if ~isempty(weights)
        context.SampleWeights = weights(train);
    end
    if ~isempty(groupCodes)
        context.Groups = groupCodes(train);
    end

    inner = buildInnerSplits(X, y, train, context, seed, options);
    ensureGroupSeparation(inner, context.Groups);
    mapped = inner;
    for index = 1:numel(inner)
        mapped(index).TrainIndices = train(inner(index).TrainIndices);
        mapped(index).TestIndices = train(inner(index).TestIndices);
        if isfield(inner, 'GapIndices')
            mapped(index).GapIndices = train(inner(index).GapIndices);
        end
    end

    if isempty(source)
        selected = searchFcn(X(train, :), y(train, :), inner, context);
    else
        % A SpectralData search input keeps its axis and the training rows'
        % sample IDs, so axis-unit steps mean the same as in fit(..., D).
        selected = searchFcn(source.rows(train), y(train, :), inner, context);
    end
    fitted = selectedEstimator(selected);
    testMeta = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, test, sampleNames);
    if isempty(fieldnames(testMeta))
        predicted = fitted.predict(X(test, :));
    else
        predicted = fitted.predict(X(test, :), Metadata=testMeta);
    end
    if ~ismatrix(predicted) || size(predicted, 1) ~= numel(test) || size(predicted, 2) ~= size(y, 2)
        error('patworks:modelSelection:PredictionSize', ...
            'Outer predictions must match the held-out response shape.');
    end

    scoringWeights = [];
    if ~isempty(weights)
        scoringWeights = weights(test);
    end
    requested = options.Scoring;
    if isAutoText(requested)
        % Score the outer folds with the metric the inner search optimized
        % (e.g. balancedAccuracy), when it reports a named one.
        requested = searchMetric(selected, requested);
    end
    scoring = patworks.modelSelection.internal.resolveScoring(requested, fitted, y);
    if options.Aggregation == "pooled" && ~isempty(scoringWeights) && ~any(scoringWeights > 0)
        value = NaN;
    else
        value = scoreOuter(scoring, y(test, :), predicted, scoringWeights, ...
            options.Aggregation == "pooled");
    end
    result = struct( ...
        'Search', selected, ...
        'Predictions', {predicted}, ...
        'Inner', inner, ...
        'MappedInner', mapped, ...
        'Score', value, ...
        'Scoring', {scoring});
    clear cleanup
end

function inner = buildInnerSplits(X, y, train, context, seed, options)
    if ~isempty(options.InnerSplitsFcn)
        inner = options.InnerSplitsFcn(X(train, :), y(train, :), context);
        inner = patworks.modelSelection.internal.validateSplits(inner, numel(train));
        return
    end
    unitCount = numel(train);
    if ~isempty(context.Groups)
        unitCount = numel(unique(context.Groups));
    end
    if unitCount < 2
        error('patworks:modelSelection:NestedInnerSamples', ...
            'Every outer training set needs at least two samples/groups.');
    end

    design = options.InnerDesign;
    method = "kfold";
    if isfield(design, 'Method')
        method = string(design.Method);
    end
    sequence = (1:numel(train)).';
    if any(method == ["time", "group-time", "contiguous", "venetian"])
        [~, sequence] = sort(train);
    end
    for field = ["Labels", "FoldIDs"]
        if isfield(design, field) && ~isempty(design.(field))
            values = design.(field);
            design.(field) = values(train(sequence));
        end
    end
    if ~isfield(design, 'NumFolds') && ~any(method == ["loo", "predefined"])
        design.NumFolds = min(double(options.NumInnerFolds), unitCount);
    end
    if ~isempty(context.Groups) && method ~= "time"
        design.Groups = context.Groups(sequence);
    end
    design.Seed = seed;
    args = namedargs2cell(design);
    inner = patworks.modelSelection.makeSplits(numel(train), args{:});
    for index = 1:numel(inner)
        inner(index).TrainIndices = sequence(inner(index).TrainIndices);
        inner(index).TestIndices = sequence(inner(index).TestIndices);
        if isfield(inner, 'GapIndices')
            inner(index).GapIndices = sequence(inner(index).GapIndices);
        end
    end
end

function tf = isAutoText(value)
    tf = (ischar(value) && isrow(value) || isstring(value) && isscalar(value)) && ...
        strcmpi(value, 'auto');
end

function metric = searchMetric(selected, fallback)
    metric = fallback;
    if ~isfield(selected, 'Scoring')
        return
    end
    named = selected.Scoring;
    if ~(ischar(named) && isrow(named) || isstring(named) && isscalar(named)) || ...
            any(strcmpi(named, ["auto", "model", ""]))
        return
    end
    try
        patworks.metrics.definition(named);
        metric = string(named);
    catch
        % Not a registered metric: keep the default outer metric
    end
end

function restoreStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end

function fitted = selectedEstimator(result)
    valid = isstruct(result) && isscalar(result) && isfield(result, 'BestEstimator');
    if valid
        fitted = result.BestEstimator;
        valid = isobject(fitted) && isscalar(fitted) && ~isa(fitted, 'handle') && ...
            ismethod(fitted, 'predict') && isprop(fitted, 'IsFitted') && ...
            isscalar(fitted.IsFitted) && isequal(fitted.IsFitted, true);
    end
    if ~valid
        error('patworks:modelSelection:NestedSearchResult', ...
            'Search must return a scalar structure with a fitted value BestEstimator.');
    end
end

function ensureGroupSeparation(splits, codes)
    if isempty(codes)
        return
    end
    for index = 1:numel(splits)
        if ~isempty(intersect(codes(splits(index).TrainIndices), codes(splits(index).TestIndices)))
            error('patworks:modelSelection:NestedGroupLeakage', ...
                ['Training and validation rows must not share a group at either level. ' ...
                 'Build group folds with makeSplits(n, Method="group", Groups=groups).']);
        end
    end
end

function value = scoreOuter(scoring, truth, prediction, weights, allowUndefined)
    if isa(scoring, 'function_handle')
        if isempty(weights)
            value = scoring(truth, prediction);
        else
            value = scoring(truth, prediction, weights);
        end
    else
        value = patworks.metrics.evaluate(truth, prediction, ...
            Metric=scoring, SampleWeights=weights, VectorAsSamples=false);
    end
    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
            (~isfinite(value) && ~(allowUndefined && isnan(value)))
        error('patworks:modelSelection:InvalidScore', ...
            'Outer scoring must return one finite real numeric scalar.');
    end
end
