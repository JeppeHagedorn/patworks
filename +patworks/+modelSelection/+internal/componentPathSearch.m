function result = componentPathSearch(prefixFactory, candidates, components, X, y, options, modelConstructor, taskName)
    %componentPathSearch - Select preprocessing and complexity over shared PLS paths

    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreCallerStream(callerStream, callerState));
    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>

    n = size(X, 1);
    components = double(components(:).');
    if numel(unique(components)) ~= numel(components)
        error('patworks:modelSelection:DuplicateComponents', ...
            'Component counts must be distinct.');
    end
    if any(strcmpi(fieldnames(options.ModelOptions), 'NumComponents'))
        error('patworks:modelSelection:PathModelOptions', ...
            'Set component counts through COMPONENTS, not ModelOptions.');
    end
    tolerance = options.ScoreTolerance;
    preferFewer = ~isempty(tolerance);
    if preferFewer && ~isscalar(tolerance)
        error('patworks:modelSelection:ScoreTolerance', ...
            'Supply one nonnegative score tolerance.');
    end

    modelArgs = namedargs2cell(options.ModelOptions);
    prototype = modelConstructor(modelArgs{:});
    patworks.modelSelection.internal.validateEstimator(prototype, true);
    newModel = @(count) modelConstructor(modelArgs{:}, NumComponents=count);

    classification = isa(prototype, 'patworks.classification.PLSDA');
    fastIKPLS = ~classification && isa(prototype, 'patworks.regression.PLS') && ...
        isnumeric(prototype.Algorithm);
    if classification
        metricTask = "classification";
        predictPath = @(model, testX) model.predictClassPath(testX);
    else
        metricTask = "regression";
        predictPath = @(model, testX) model.predictAllComponents(testX);
    end

    [splits, coverage, foldIDs, foldValues] = ...
        patworks.modelSelection.internal.resolveSplits(options.Splits, options.FoldIDs, n);
    patworks.modelSelection.internal.checkSplitGroups(splits, options.Groups, n);
    sampleNames = patworks.modelSelection.internal.sliceMetadata( ...
        options.Metadata, options.SampleMetadata, [], n);

    weights = options.SampleWeights;
    if ~isempty(weights)
        weights = patworks.metrics.internal.weights(weights, n);
    end
    [direction, fastMetricName] = scoringDirection(options.Scoring, options.Direction, metricTask);

    componentCount = numel(components);
    groupCount = numel(candidates);
    count = componentCount * groupCount;
    foldCount = numel(splits);

    trainMetaCell = cell(1, foldCount);
    testMetaCell = cell(1, foldCount);
    for fIdx = 1:foldCount
        trainMetaCell{fIdx} = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, splits(fIdx).TrainIndices, sampleNames);
        testMetaCell{fIdx} = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, splits(fIdx).TestIndices, sampleNames);
    end

    pooledIndices = vertcat(splits.TestIndices);
    pooledWeights = [];
    if ~isempty(weights)
        pooledWeights = weights(pooledIndices);
    end
    pooledPrecomputed = struct( ...
        'Indices', pooledIndices, ...
        'Truth', {y(pooledIndices, :)}, ...
        'Weights', pooledWeights);

    precomputedFolds = [];
    if isfield(options, 'PrecomputedFolds')
        precomputedFolds = options.PrecomputedFolds;
    end
    featureSliceOnly = isfield(options, 'FeatureSliceOnly') && options.FeatureSliceOnly;

    scores = NaN(count, 1);
    meanScores = NaN(count, 1);
    pooledScores = NaN(count, 1);
    ranks = Inf(count, 1);
    elapsed = zeros(count, 1);
    sharedElapsed = zeros(count, 1);
    status = repmat("failed", count, 1);
    ids = strings(count, 1);
    messages = strings(count, 1);

    prepIndices = repelem((1:groupCount).', componentCount, 1);
    componentIndices = repmat(components(:), groupCount, 1);
    parameters = cell(count, 1);
    for row = 1:count
        parameters{row} = struct( ...
            'Preprocessing', candidates(prepIndices(row)), ...
            'NumComponents', componentIndices(row));
    end

    bestIndex = 0;
    bestScore = NaN;
    bestCV = [];
    bestAtLength = zeros(componentCount, 1);
    cvAtLength = cell(componentCount, 1);
    work = struct('PreprocessingFitCalls', 0, 'PLSFitCalls', 0);
    if isfield(options, 'PrecomputedPrepFits')
        work.PreprocessingFitCalls = options.PrecomputedPrepFits;
    end

    foldTasks = groupCount == 1 && foldCount > 1;
    taskCount = groupCount;
    if foldTasks
        taskCount = foldCount;
    end
    workEst = double(numel(X)) * groupCount * foldCount * min(max(components), min(size(X)));

    % Batched PLS1 engines (docs/PERFORMANCE.md): fold Gram matrices for
    % interval candidates, a weight-matrix solve over all folds otherwise.
    batchPlan = patworks.regression.internal.fastPLS1Template(prototype, X, y);
    batched = ~classification && fastIKPLS && batchPlan.Eligible;
    foldGrams = {};
    probes = {};
    probeEligible = false(groupCount, 1);
    if batched
        if isfield(options, 'FoldGrams') && ~isempty(options.FoldGrams)
            foldGrams = options.FoldGrams;
        elseif featureSliceOnly || ~isempty(precomputedFolds)
            foldGrams = patworks.modelSelection.internal.intervalFoldGrams( ...
                X, y, splits, precomputedFolds, [], intervalWorkload(candidates, components));
        end
        if featureSliceOnly && all(cellfun(@isempty, foldGrams)) && isfield(candidates, 'Features')
            % No fold Gram matrices (not worthwhile, or over the memory
            % budget): the folds of one window are batched with engine A
            % only where a fold fit costs more than its fixed overhead
            % (measured: 1.9 times faster at 786 rows by 68 variables);
            % smaller windows keep the exact per-fold fits.
            workload = intervalWorkload(candidates, components);
            [~, cost] = patworks.regression.internal.foldGramWorthwhile( ...
                arrayfun(@(s) numel(s.TrainIndices), splits), size(X, 2), ...
                workload.Widths, workload.MaxComponents, 0, 0);
            batched = cost.BatchRows;
        end
        if featureSliceOnly || ~isempty(precomputedFolds)
            probeEligible(:) = featureSliceOnly || ~all(cellfun(@isempty, foldGrams));
        elseif ~isempty(seedOption(options))
            % Build each candidate's prefix once, under fold 1's seeded
            % stream, to see whether it is row-wise stateless. Fold 1 reuses
            % the probe and the stream state after it, so the factory is
            % called as often as before and every random draw is the same.
            probes = cell(groupCount, 1);
            for g = 1:groupCount
                probes{g} = probePrefix(prefixFactory, candidates(g), seedOption(options));
                probeEligible(g) = probes{g}.OK && ...
                    patworks.modelSelection.internal.isStatelessPrefix(probes{g}.Prefix);
            end
        end
    end
    if batched && all(probeEligible)
        % The batched engine is BLAS-threaded on the client: never a parfor.
        execution = patworks.internal.parallelPlan( ...
            taskCount, NJobs=1, WorkEstimate=workEst, TaskName=taskName);
        execution.NJobsRequested = options.NJobs;
        execution.Reason = "batched-pls1";
    else
        execution = patworks.internal.parallelPlan( ...
            taskCount, NJobs=options.NJobs, WorkEstimate=workEst, TaskName=taskName);
    end
    batched = batched && execution.Method == "serial";
    fullMeta = struct();
    if batched
        fullMeta = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, (1:n).', sampleNames);
    end

    plsSpec = struct();
    if fastIKPLS
        plsSpec = struct('Scale', prototype.Scale, 'Algorithm', prototype.Algorithm, 'DType', prototype.DType);
    end
    config = struct( ...
        'Classification', classification, 'FastIKPLS', fastIKPLS, 'PLSSpec', plsSpec, ...
        'FastMetricName', fastMetricName, 'Weights', weights, 'Scoring', options.Scoring, ...
        'ErrorAction', options.ErrorAction, 'Aggregation', options.Aggregation, ...
        'TrainMeta', {trainMetaCell}, 'TestMeta', {testMetaCell}, ...
        'PrecomputedFolds', precomputedFolds, 'FeatureSliceOnly', featureSliceOnly, ...
        'ValidatePrefix', @patworks.modelSelection.internal.validatePrefix, ...
        'NewModel', newModel, 'PredictPath', predictPath, 'ScorePrediction', @scorePrediction, ...
        'Seed', seedOption(options), 'FoldOffset', 0, ...
        'Batched', batched, 'FoldGrams', {foldGrams}, 'FullMeta', fullMeta, ...
        'ProbedPrefix', [], 'HasProbe', false);

    runGroup = @(idx) patworks.modelSelection.internal.componentPathTask( ...
        prefixFactory, candidates(idx), components, X, y, splits, withProbe(config, probes, idx));
    if execution.Method == "parallel"
        shared = patworks.internal.poolConstant( ...
            struct('X', X, 'Y', {y}, 'Splits', splits, 'Config', config, ...
            'Candidates', candidates, 'Components', components, 'Probes', {probes}), execution);
        taskOrder = [];
        if foldTasks
            taskFcn = @(idx) patworks.modelSelection.internal.componentPathTask( ...
                prefixFactory, shared.Value.Candidates(1), shared.Value.Components, ...
                shared.Value.X, shared.Value.Y, shared.Value.Splits(idx), ...
                singleFoldConfig(withProbe(shared.Value.Config, shared.Value.Probes, 1), idx));
        else
            if isempty(precomputedFolds) && ~featureSliceOnly
                taskOrder = patworks.internal.candidateTaskOrder( ...
                    prefixFactory, candidates, execution);
            end
            taskFcn = @(idx) patworks.modelSelection.internal.componentPathTask( ...
                prefixFactory, shared.Value.Candidates(idx), shared.Value.Components, ...
                shared.Value.X, shared.Value.Y, shared.Value.Splits, ...
                withProbe(shared.Value.Config, shared.Value.Probes, idx));
        end
        taskStarted = tic;
        taskOutputs = patworks.internal.executeTasks(taskFcn, execution, taskOrder);
        taskSeconds = toc(taskStarted);
    end

    for group = 1:groupCount
        rows = (group - 1) * componentCount + (1:componentCount);
        if execution.Method == "serial"
            task = runGroup(group);
            groupSeconds = task.Seconds;
        elseif foldTasks
            task = mergeFoldTasks(taskOutputs);
            groupSeconds = taskSeconds;
        else
            task = taskOutputs{group};
            groupSeconds = task.Seconds;
        end

        ids(rows) = task.Identifiers;
        messages(rows) = task.Messages;
        work.PreprocessingFitCalls = work.PreprocessingFitCalls + task.Work.PreprocessingFitCalls;
        work.PLSFitCalls = work.PLSFitCalls + task.Work.PLSFitCalls;
        elapsed(rows) = groupSeconds / componentCount;
        sharedElapsed(rows) = groupSeconds;

        for componentIndex = 1:componentCount
            row = rows(componentIndex);
            if ~task.Active(componentIndex)
                continue
            end
            try
                cv = cvResult(task.Predictions(componentIndex, :), task.FoldScores(componentIndex, :), ...
                    splits, coverage, foldIDs, foldValues, options.Scoring, n);
                cv = patworks.modelSelection.internal.finalizeCVScore( ...
                    cv, splits, y, weights, options.Aggregation, pooledPrecomputed);
                cv.Groups = options.Groups(:);
                if ~isfinite(cv.Score)
                    error('patworks:modelSelection:InvalidScore', ...
                        'Candidate selection score is nonfinite and cannot be ranked.');
                end
            catch problem
                ids(row) = string(problem.identifier);
                messages(row) = string(problem.message);
                if strcmp(options.ErrorAction, 'error')
                    rethrow(problem);
                end
                continue
            end

            scores(row) = cv.Score;
            meanScores(row) = cv.MeanScore;
            if ~isempty(cv.PooledScore)
                pooledScores(row) = cv.PooledScore;
            end
            status(row) = "passed";
            if isImprovedScore(scores(row), bestScore, bestIndex == 0, direction)
                bestIndex = row;
                bestScore = scores(row);
                bestCV = cv;
            end
            if preferFewer
                prev = bestAtLength(componentIndex);
                if isImprovedScore(cv.Score, prevScoreOrNaN(scores, prev), prev == 0, direction)
                    bestAtLength(componentIndex) = row;
                    cvAtLength{componentIndex} = cv;
                end
            end
        end
    end

    if bestIndex == 0
        error('patworks:modelSelection:NoSuccessfulCandidates', ...
            'All %d path candidates failed. First failure [%s]: %s', count, ids(1), messages(1));
    end

    successful = find(status == "passed");
    signed = scores(successful);
    if direction == "maximize"
        signed = -signed;
    end
    [~, order] = sortrows([signed, successful], [1, 2]);
    ranks(successful(order)) = (1:numel(successful)).';

    optimalIndex = bestIndex;
    if preferFewer
        ranked = successful(order);
        withinTolerance = ranked(abs(scores(ranked) - bestScore) <= tolerance);
        fewest = min(componentIndices(withinTolerance));
        lengthIndex = find(components == fewest, 1);
        bestIndex = bestAtLength(lengthIndex);
        bestScore = scores(bestIndex);
        bestCV = cvAtLength{lengthIndex};
    end

    results = table( ...
        (1:count).', prepIndices, componentIndices, parameters, meanScores, ...
        ranks, status, elapsed, sharedElapsed, ids, messages, ...
        'VariableNames', { ...
            'Candidate', 'PreprocessingCandidate', 'NumComponents', 'Parameters', ...
            'MeanScore', 'Rank', 'Status', 'Seconds', 'SharedGroupSeconds', ...
            'ErrorIdentifier', 'ErrorMessage'});
    results.PooledScore = pooledScores;
    results.SelectionScore = scores;

    bestEstimator = [];
    refitSeconds = 0;
    if options.Refit
        started = tic;
        prefix = prefixFactory(candidates(prepIndices(bestIndex)));
        patworks.modelSelection.internal.validatePrefix(prefix);
        model = newModel(componentIndices(bestIndex));
        bestEstimator = model;
        if ~isempty(prefix)
            bestEstimator = patworks.Pipeline({prefix, model});
            work.PreprocessingFitCalls = work.PreprocessingFitCalls + 1;
        end
        metadata = patworks.modelSelection.internal.sliceMetadata( ...
            options.Metadata, options.SampleMetadata, (1:n).', sampleNames);
        work.PLSFitCalls = work.PLSFitCalls + 1;
        bestEstimator = bestEstimator.fit(X, y, Metadata=metadata);
        refitSeconds = toc(started);
    end

    maxComp = max(components);
    bestComp = componentIndices(bestIndex);
    optimalComp = componentIndices(optimalIndex);
    result = struct( ...
        'Results', results, 'BestIndex', bestIndex, 'BestParameters', parameters{bestIndex}, ...
        'BestPreprocessingIndex', prepIndices(bestIndex), 'BestNumComponents', bestComp, ...
        'BestScore', bestScore, 'BestEstimator', bestEstimator, 'BestCV', bestCV, ...
        'Direction', direction, 'Scoring', options.Scoring, 'RefitSeconds', refitSeconds, ...
        'Work', work, 'Execution', execution, 'Aggregation', options.Aggregation, ...
        'ScoreTolerance', tolerance, 'OptimalIndex', optimalIndex, ...
        'OptimalScore', scores(optimalIndex), 'OptimalNumComponents', optimalComp, ...
        'AtUpperComponentLimit', bestComp == maxComp, ...
        'OptimalAtUpperComponentLimit', optimalComp == maxComp);
    result.Seed = seedOption(options);
    clear restoreCaller
end

function tf = isImprovedScore(candidate, currentBest, isFirst, direction)
    if isFirst
        tf = true;
    elseif direction == "minimize"
        tf = candidate < currentBest;
    else
        tf = candidate > currentBest;
    end
end

function val = prevScoreOrNaN(scores, idx)
    if idx == 0
        val = NaN;
    else
        val = scores(idx);
    end
end

function seed = seedOption(options)
    seed = [];
    if isfield(options, 'Seed')
        seed = double(options.Seed);
    end
end

function cfg = singleFoldConfig(config, foldIndex)
    cfg = config;
    cfg.FoldOffset = foldIndex - 1;
    if foldIndex > 1
        cfg.HasProbe = false;   % the probe stands in for fold 1's factory call only
        cfg.ProbedPrefix = [];
    end
    cfg.TrainMeta = config.TrainMeta(foldIndex);
    cfg.TestMeta = config.TestMeta(foldIndex);
    if ~isempty(config.PrecomputedFolds)
        cfg.PrecomputedFolds = config.PrecomputedFolds(:, foldIndex);
    end
end

function [direction, fastMetricName] = scoringDirection(scoring, requested, metricTask)
    fastMetricName = "";
    if isa(scoring, 'function_handle')
        if strcmp(requested, 'auto')
            error('patworks:modelSelection:MissingDirection', ...
                'Callback scoring requires an explicit optimization Direction.');
        end
        direction = string(requested);
        return
    end
    if ~(ischar(scoring) && isrow(scoring) || isstring(scoring) && isscalar(scoring))
        error('patworks:modelSelection:InvalidScoring', 'Supply a metric name or callback.');
    end
    definition = patworks.metrics.definition(scoring);
    if definition.Task ~= metricTask
        error('patworks:modelSelection:PathScoring', ...
            'This path search requires a %s metric.', metricTask);
    end
    if metricTask == "regression" && any(definition.Name == ["rmse", "mse", "mae", "r2", "sep", "syx", "slope"])
        fastMetricName = definition.Name;
    end
    direction = string(requested);
    if direction == "auto"
        direction = string(definition.Direction);
        patworks.modelSelection.internal.requireRankingDirection(direction, definition.Name);
    end
end

function value = scorePrediction(scoring, truth, prediction, weights, allowUndefined)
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
            'Scoring must return a finite real numeric scalar.');
    end
end

function result = cvResult(predictions, scores, splits, coverage, ids, values, scoring, n)
    result = struct( ...
        'OutOfFoldPredictions', [], 'FoldScores', scores(:), 'MeanScore', mean(scores), ...
        'FoldIDs', ids, 'FoldValues', values, 'FittedModels', {{}}, ...
        'TrainIndices', {{splits.TrainIndices}.'}, 'TestIndices', {{splits.TestIndices}.'}, ...
        'SplitPredictions', {predictions(:)}, 'TestCounts', coverage, ...
        'IsPartition', all(coverage == 1), 'Scoring', scoring);
    if result.IsPartition
        result.OutOfFoldPredictions = repmat(predictions{1}(1, :), n, 1);
        for index = 1:numel(splits)
            result.OutOfFoldPredictions(splits(index).TestIndices, :) = predictions{index};
        end
    end
end

function restoreCallerStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end

function output = mergeFoldTasks(tasks)
    first = tasks{1};
    a = numel(first.Active);
    f = numel(tasks);
    output = first;
    output.Active = true(a, 1);
    output.FoldScores = NaN(a, f);
    output.Predictions = cell(a, f);
    output.Identifiers = strings(a, 1);
    output.Messages = strings(a, 1);
    output.Work = struct('PreprocessingFitCalls', 0, 'PLSFitCalls', 0);
    output.Seconds = 0;
    for fold = 1:f
        task = tasks{fold};
        output.Work.PreprocessingFitCalls = ...
            output.Work.PreprocessingFitCalls + task.Work.PreprocessingFitCalls;
        output.Work.PLSFitCalls = output.Work.PLSFitCalls + task.Work.PLSFitCalls;
        output.Seconds = output.Seconds + task.Seconds;
        failed = output.Active & ~task.Active;
        output.Identifiers(failed) = task.Identifiers(failed);
        output.Messages(failed) = task.Messages(failed);
        output.Active(failed) = false;
        successful = output.Active & task.Active;
        output.FoldScores(successful, fold) = task.FoldScores(successful, 1);
        output.Predictions(successful, fold) = task.Predictions(successful, 1);
    end
end

function cfg = withProbe(config, probes, index)
    % Hand a candidate's probed prefix to its task (used as fold 1's prefix).
    cfg = config;
    if ~isempty(probes) && probes{index}.OK
        cfg.ProbedPrefix = probes{index};
        cfg.HasProbe = true;
    end
end

function probe = probePrefix(factory, candidate, seed)
    % FACTORY(CANDIDATE) under the stream fold 1 starts from (Seed), keeping
    % the prefix and the stream state after the call; a factory error is
    % left for the task to raise (and record) as before.
    caller = RandStream.getGlobalStream();
    callerState = caller.State;
    restore = onCleanup(@() restoreCallerStream(caller, callerState));
    stream = RandStream('mt19937ar', 'Seed', mod(double(seed), 4294967296));
    RandStream.setGlobalStream(stream);
    probe = struct('OK', false, 'Prefix', [], 'State', []);
    try
        probe.Prefix = factory(candidate);
        probe.OK = true;
    catch
        probe.Prefix = [];
    end
    probe.State = stream.State;
    clear restore
end

function workload = intervalWorkload(candidates, components)
    % Candidate widths and the deepest model, for the engine B cost model;
    % [] for candidates that are not variable subsets.
    workload = [];
    if isfield(candidates, 'Features')
        workload = struct('Widths', arrayfun(@(c) numel(c.Features), candidates), ...
            'MaxComponents', max(components));
    end
end
