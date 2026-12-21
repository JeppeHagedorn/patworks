function result = runCVFolds(template, X, y, options, imputer)
    %runCVFolds - Evaluate ordinary and missing-data models on identical folds
    %   A supplied imputer learns its replacement values inside each fold.
    %   Both entry points use the same scorer, seeds, and aggregation.

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    isFactory = isa(template, 'function_handle');
    fitResponses = true;
    if ~isFactory
        patworks.modelSelection.internal.validateEstimator(template);
        % A fixed-library CLS/PACLS is fitted without the responses, which
        % are still used to score its predictions.
        fitResponses = ~(ismethod(template, 'usesResponses') && ~template.usesResponses());
    end
    % EM convergence is read from each fold's fit only when the template
    % (or a factory's model, known only per fold) can have a MissingX="em"
    % stage; resolved once here, not per fold.
    options.TracksEM = isFactory || ~isempty(patworks.internal.emConvergenceReport(template));
    if ~isfield(options, 'ReissueEMWarnings')
        options.ReissueEMWarnings = true;   % crossValidate, imputedCrossValidate
    end
    sampleCount = size(X, 1);
    % Missing numeric responses (NaN) are accepted only when the model drops
    % them itself (PLS with MissingY="omit"); those rows are still predicted
    % from X but left out of every score.
    options.MissingResponses = isnumeric(y) && any(isnan(y), 'all') && ...
        allowsMissingResponses(template, isFactory);
    y = validateResponses(y, sampleCount, options.MissingResponses);
    [splits, coverage, foldIDs, foldValues] = patworks.modelSelection.internal.resolveSplits( ...
        options.Splits, options.FoldIDs, sampleCount);
    patworks.modelSelection.internal.checkSplitGroups(splits, options.Groups, sampleCount);

    weights = validateWeights(options.SampleWeights, sampleCount);
    sampleNames = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, [], sampleCount);

    numberOfFolds = numel(splits);
    originalStream = RandStream.getGlobalStream;
    originalState = originalStream.State;
    restoreCaller = onCleanup(@() restoreStream(originalStream, originalState));

    % Scoring="auto" is resolved once from the template; a factory's model
    % is only known after its first fit, so its folds resolve it themselves.
    if ~isFactory
        options.Scoring = patworks.modelSelection.internal.resolveScoring( ...
            options.Scoring, template, y);
    end
    options.Aggregation = patworks.modelSelection.internal.resolveAggregation( ...
        options.Aggregation, options.Scoring);
    scorer = validateScorer(options.Scoring, options.Aggregation);

    taskName = "cross-validation folds";
    if ~isempty(imputer)
        taskName = "imputed cross-validation folds";
    end
    jobs = options.NJobs;
    preserveSharedStream = (ischar(jobs) || isstring(jobs)) && ~isFactory && ...
        ~patworks.internal.isParallelWorker() && ~hasIndependentAugmentation(template);
    if preserveSharedStream
        jobs = 1;
        sharedStreamScope = patworks.internal.serialExecutionScope(jobs); %#ok<NASGU>
    end
    execution = patworks.internal.parallelPlan(numberOfFolds, ...
        NJobs=jobs, WorkEstimate=numel(X) * numberOfFolds, TaskName=taskName);
    if preserveSharedStream
        execution.NJobsRequested = "auto";
        execution.Reason = "shared-augmentation-stream";
    end

    independentStreams = execution.Method == "parallel" || patworks.internal.isParallelWorker();
    if independentStreams && ~isFactory
        requireIndependentAugmentation(template);
    end

    shared = patworks.internal.poolConstant( ...
        struct('X', X, 'Y', {y}, 'Splits', splits, 'Options', options, ...
        'SampleNames', {sampleNames}, 'Weights', weights), execution);
    tasks = patworks.internal.executeTasks( ...
        @(fold) evaluateFold(template, isFactory, shared.Value.X, shared.Value.Y, ...
            shared.Value.Splits, fold, shared.Value.Options, ...
            shared.Value.SampleNames, shared.Value.Weights, scorer, ...
            independentStreams, imputer, fitResponses), ...
        execution);

    result = assembleCVResult( ...
        tasks, splits, coverage, foldIDs, foldValues, scorer, execution, ...
        sampleCount, options, imputer);
    if options.MissingResponses
        result.MeanScore = mean(result.FoldScores, 'omitnan');
    end
    result = patworks.modelSelection.internal.finalizeCVScore( ...
        result, splits, y, weights, options.Aggregation);
    result.Groups = options.Groups(:);
    clear restoreCaller
end

function weights = validateWeights(weights, sampleCount)
    if isempty(weights)
        return
    end
    if ~isnumeric(weights) || ~isreal(weights) || ~isvector(weights) || ...
            numel(weights) ~= sampleCount || any(~isfinite(weights(:)) | weights(:) < 0) || ...
            ~any(weights(:) > 0)
        error('patworks:modelSelection:InvalidWeights', ...
            'SampleWeights must be finite nonnegative row weights with positive sum.');
    end
    weights = double(weights(:));
    if ~isfinite(sum(weights))
        error('patworks:modelSelection:InvalidWeights', ...
            'SampleWeights must have a finite positive sum.');
    end
end

function scorer = validateScorer(scorer, aggregation)
    if aggregation == "pooled" && ~isa(scorer, 'function_handle') && strcmpi(scorer, 'model')
        error('patworks:modelSelection:PooledModelScore', ...
            'Choose a named metric or callback for pooled scoring across fitted models.');
    end
    if ~isa(scorer, 'function_handle')
        if ~(ischar(scorer) && isrow(scorer) || isstring(scorer) && isscalar(scorer))
            error('patworks:modelSelection:InvalidScoring', 'Supply a metric name or callback.');
        end
        if ~strcmpi(scorer, 'model') && ~strcmpi(scorer, 'auto')
            patworks.metrics.definition(scorer);
        end
    end
end

function result = assembleCVResult( ...
        tasks, splits, coverage, foldIDs, foldValues, scorer, execution, ...
        sampleCount, options, imputer)
    numberOfFolds = numel(splits);
    isPartition = all(coverage == 1);
    autoScoring = (ischar(scorer) || isstring(scorer)) && strcmpi(scorer, 'auto');
    result = struct( ...
        'OutOfFoldPredictions', [], 'FoldScores', zeros(numberOfFolds, 1), ...
        'MeanScore', NaN, 'FoldIDs', foldIDs, 'FoldValues', foldValues, ...
        'FittedModels', {{}}, 'TrainIndices', {{}}, 'TestIndices', {{}}, ...
        'SplitPredictions', {cell(numberOfFolds, 1)}, 'TestCounts', coverage, ...
        'IsPartition', isPartition, 'Scoring', scorer, 'Execution', execution, ...
        'Seed', double(options.Seed));
    if ~isempty(imputer)
        result.FittedImputers = {};
        if options.ReturnModels
            result.FittedImputers = cell(numberOfFolds, 1);
        end
    end
    if options.ReturnModels
        result.FittedModels = cell(numberOfFolds, 1);
    end
    if options.ReturnIndices
        result.TrainIndices = cell(numberOfFolds, 1);
    end
    if options.ReturnIndices || ~isPartition
        result.TestIndices = cell(numberOfFolds, 1);
    end

    for fold = 1:numberOfFolds
        trainRows = splits(fold).TrainIndices;
        testRows = splits(fold).TestIndices;
        predictions = tasks{fold}.Predictions;
        result.SplitPredictions{fold} = predictions;
        if isPartition
            if fold == 1
                result.OutOfFoldPredictions = repmat(predictions(1, :), sampleCount, 1);
            elseif size(predictions, 2) ~= size(result.OutOfFoldPredictions, 2)
                error('patworks:modelSelection:PredictionSize', ...
                    'All folds must predict the same number of response columns.');
            end
            result.OutOfFoldPredictions(testRows, :) = predictions;
        end
        result.FoldScores(fold) = tasks{fold}.Score;
        if autoScoring
            if fold == 1
                result.Scoring = tasks{fold}.Scoring;
            elseif tasks{fold}.Scoring ~= result.Scoring
                error('patworks:modelSelection:MixedScoring', ...
                    'Scoring="auto" resolved to different metrics in different folds.');
            end
        end
        if options.ReturnModels
            result.FittedModels{fold} = tasks{fold}.Fitted;
            if ~isempty(imputer)
                result.FittedImputers{fold} = tasks{fold}.Imputer;
            end
        end
        if options.ReturnIndices
            result.TrainIndices{fold} = trainRows;
        end
        if options.ReturnIndices || ~isPartition
            result.TestIndices{fold} = testRows;
        end
    end
    result.MeanScore = mean(result.FoldScores);
    [result.EMConverged, result.EMConvergence] = emFoldConvergence(tasks);
end

function [fitted, stages] = fitFold(model, X, y, metadata, fold, foldCount, tracksEM, reissue)
    % Fit one training fold. A MissingX="em" stage that does not converge
    % warns once, naming the fold, instead of the model's own warning;
    % with REISSUE false (a search that fails such candidates) not at all.
    if ~tracksEM
        fitted = model.fit(X, y, Metadata=metadata);
        stages = patworks.internal.emConvergenceReport([]);
        return
    end
    id = 'patworks:missing:NotConverged';
    previous = warning('off', id);
    restore = onCleanup(@() warning(previous)); %#ok<NASGU>
    fitted = model.fit(X, y, Metadata=metadata);
    clear restore
    stages = patworks.internal.emConvergenceReport(fitted);
    if ~reissue
        return
    end
    where = sprintf('cross-validation fold %d of %d', fold, foldCount);
    for index = reshape(find(~[stages.Converged]), 1, [])
        % One argument after the identifier: the text is shown literally.
        warning('patworks:missing:NotConverged', ...
            patworks.internal.emNotConvergedMessage(stages(index), where));
    end
end

function [converged, report] = emFoldConvergence(tasks)
    % EMConverged (one logical per fold) and EMConvergence (one row per
    % fold and MissingX="em" stage) of the cross-validation result.
    count = numel(tasks);
    converged = true(count, 1);
    names = [{'Fold'}; fieldnames(tasks{1}.EM)];
    report = cell2struct(cell(numel(names), 0), names, 1);
    for fold = 1:count
        stages = tasks{fold}.EM;
        converged(fold) = all([stages.Converged]);
        for index = 1:numel(stages)
            values = [{fold}; struct2cell(stages(index))];
            report(end + 1, 1) = cell2struct(values, names, 1); %#ok<AGROW>
        end
    end
end

function result = evaluateFold( ...
        template, isFactory, X, y, splits, fold, options, names, weights, scorer, ...
        independentStreams, imputer, fitResponses)
    original = RandStream.getGlobalStream;
    state = original.State;
    cleanup = onCleanup(@() restoreStream(original, state));
    seed = mod(double(options.Seed) + fold - 1, 4294967296);
    RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', seed));

    trainRows = splits(fold).TrainIndices;
    testRows = splits(fold).TestIndices;
    trainingMetadata = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, trainRows, names);
    testMetadata = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, testRows, names);

    trainX = X(trainRows, :);
    testX = X(testRows, :);
    if ~isempty(imputer)
        fittedImputer = imputer.fit(trainX);
        trainX = fittedImputer.transform(trainX);
        testX = fittedImputer.transform(testX);
        % Model/factory draws use the fold seed independently of imputation
        RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', seed));
    end

    current = template;
    if isFactory
        current = template();
        patworks.modelSelection.internal.validateEstimator(current, true);
        if independentStreams
            requireIndependentAugmentation(current);
        end
    end
    trainY = [];
    if fitResponses
        trainY = y(trainRows, :);
    end
    [fitted, emStages] = fitFold(current, trainX, trainY, trainingMetadata, ...
        fold, numel(splits), options.TracksEM, options.ReissueEMWarnings);
    predicted = fitted.predict(testX, Metadata=testMetadata);
    if ~ismatrix(predicted) || size(predicted, 1) ~= numel(testRows)
        error('patworks:modelSelection:PredictionSize', ...
            'Each prediction must have one row per test sample.');
    end

    resolved = "";
    if ~isa(scorer, 'function_handle')
        scorer = patworks.modelSelection.internal.resolveScoring(scorer, fitted, y);
        resolved = string(scorer);
    end
    truth = y(testRows, :);
    if options.MissingResponses
        % Rows without a reference value are predicted but not scored.
        known = ~any(isnan(truth), 2);
        if any(known)
            value = scoreFold(fitted, testX(known, :), truth(known, :), ...
                predicted(known, :), keepMetadataRows(testMetadata, known), ...
                weights, testRows(known), scorer, options.Aggregation);
        else
            value = NaN;
        end
    else
        value = scoreFold(fitted, testX, truth, predicted, testMetadata, ...
            weights, testRows, scorer, options.Aggregation);
    end
    result = struct('Predictions', {predicted}, 'Score', value, 'Fitted', [], ...
        'Scoring', resolved, 'EM', {emStages});
    if options.ReturnModels
        result.Fitted = fitted;
        if ~isempty(imputer)
            result.Imputer = fittedImputer;
        end
    end
    clear cleanup
end

function value = scoreFold(fitted, testX, truth, predicted, testMetadata, weights, testRows, scorer, aggregation)
    foldWeights = [];
    zeroWeight = false;
    if ~isempty(weights)
        foldWeights = weights(testRows);
        zeroWeight = ~any(foldWeights > 0);
        if aggregation ~= "pooled" && zeroWeight
            error('patworks:modelSelection:InvalidWeights', ...
                'Every test split needs positive total weight.');
        end
    end
    if zeroWeight
        value = NaN;
    elseif isa(scorer, 'function_handle')
        if isempty(foldWeights)
            value = scorer(truth, predicted);
        else
            value = scorer(truth, predicted, foldWeights);
        end
    elseif strcmpi(scorer, 'model')
        value = patworks.internal.scoreEstimator(fitted, testX, truth, testMetadata, foldWeights);
    else
        value = patworks.metrics.evaluate(truth, predicted, ...
            Metric=scorer, SampleWeights=foldWeights, VectorAsSamples=false);
    end
    legacyUndefined = ~isa(scorer, 'function_handle') && strcmpi(scorer, 'model') && ...
        isnumeric(value) && isscalar(value) && isnan(value);
    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
            (~isfinite(value) && ~legacyUndefined && ~(aggregation == "pooled" && isnan(value)))
        error('patworks:modelSelection:InvalidScore', ...
            'Scoring must return a finite real numeric scalar.');
    end
end

function requireIndependentAugmentation(value)
    if ~hasIndependentAugmentation(value)
        error('patworks:modelSelection:UnseededParallelEstimator', ...
            ['Parallel cross-validation augmenters require integer Seed ' ...
             'seeds. Use NJobs=1 for shared or default native streams.']);
    end
end

function independent = hasIndependentAugmentation(value)
    independent = true;
    if ~isobject(value)
        return
    end
    if isa(value, 'patworks.augmentation.Augmenter')
        seed = value.Seed;
        independent = isnumeric(seed) && isreal(seed) && isscalar(seed) && ...
            isfinite(seed) && seed >= 0 && seed <= 4294967295 && fix(seed) == seed;
    elseif isa(value, 'patworks.Pipeline')
        independent = all(cellfun(@hasIndependentAugmentation, value.Steps));
    elseif isa(value, 'patworks.compose.ColumnTransformer')
        independent = all(cellfun(@hasIndependentAugmentation, value.Branches(:, 2)));
    end
    if independent && isprop(value, 'Preprocessing') && isa(value.Preprocessing, 'patworks.Transformer')
        independent = hasIndependentAugmentation(value.Preprocessing);
    end
end

function restoreStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end

function allowed = allowsMissingResponses(template, isFactory)
    % True when the (final) model drops calibration rows with NaN responses.
    model = template;
    if isFactory
        model = template();
    end
    if isa(model, 'patworks.Pipeline')
        model = model.Steps{end};
    end
    allowed = isa(model, 'patworks.regression.PLS') && model.MissingY == "omit";
end

function metadata = keepMetadataRows(metadata, keep)
    % Slice per-row metadata fields (one entry per test row) to KEEP.
    names = fieldnames(metadata);
    for k = 1:numel(names)
        value = metadata.(names{k});
        if (isvector(value) || istable(value)) && size(value, 1) == numel(keep) && ...
                numel(keep) > 1 && ~ischar(value)
            metadata.(names{k}) = value(keep, :);
        end
    end
end

function y = validateResponses(y, count, missingAllowed)
    accepted = isnumeric(y) || islogical(y) || isstring(y) || ...
        iscellstr(y) || iscategorical(y);
    if ~accepted || isempty(y) || ~ismatrix(y)
        error('patworks:modelSelection:ResponseSize', ...
            'Y must contain numeric responses or supported class labels.');
    end
    if isvector(y) && numel(y) == count
        y = y(:);
    end
    if size(y, 1) ~= count
        error('patworks:modelSelection:ResponseSize', ...
            'Y must contain one row per sample.');
    end
    if isnumeric(y) && missingAllowed
        mustBeReal(y);
        if any(isinf(y), 'all')
            error('patworks:modelSelection:ResponseSize', ...
                'Responses may contain NaN (missing) but not Inf.');
        end
    elseif isnumeric(y)
        mustBeReal(y);
        mustBeFinite(y);
    elseif iscategorical(y) && any(isundefined(y), 'all')
        error('patworks:modelSelection:ResponseSize', 'Class labels cannot be undefined.');
    elseif isstring(y) && any(ismissing(y), 'all')
        error('patworks:modelSelection:ResponseSize', 'Class labels cannot be missing.');
    end
end
