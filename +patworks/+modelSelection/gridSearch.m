function result = gridSearch(factory, candidates, X, y, options)
    %gridSearch - Evaluate fresh pipeline candidates and refit the winner
    %   RESULT = gridSearch(FACTORY, CANDIDATES, X, Y, Splits=S) evaluates a
    %   struct vector of candidate settings on identical validation splits
    %   (or FoldIDs=F), ranking candidates by Scoring (default "rmse") and
    %   optionally refitting the winning candidate on all calibration rows.
    %
    %   See also parameterGrid, randomSearch, crossValidate

    arguments
        factory (1,1) {mustBeA(factory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        y
        options.Splits = []
        options.Groups = []
        options.FoldIDs = []
        options.Scoring = "rmse"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["mean-fold", "pooled"])} = "mean-fold"
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, {'auto', 'minimize', 'maximize'})} = 'auto'
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, {'record', 'error'})} = 'record'
        options.Refit (1,1) {mustBeA(options.Refit, 'logical')} = true
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreCallerStream(callerStream, callerState));

    X = patworks.internal.matrix(X);
    if isempty(options.Splits) == isempty(options.FoldIDs)
        error('patworks:modelSelection:AmbiguousSplits', 'Supply exactly one of Splits/FoldIDs.');
    end
    if ~isempty(options.Splits)
        options.Splits = patworks.modelSelection.internal.validateSplits(options.Splits, size(X, 1));
    end
    direction = resolveSearchDirection(options.Scoring, options.Direction);

    count = numel(candidates);
    foldCount = numel(options.Splits);
    if isempty(options.Splits)
        foldCount = numel(unique(options.FoldIDs(:)));
    end
    workEstimate = double(count) * double(foldCount) * double(numel(X));
    execution = patworks.internal.parallelPlan(count, NJobs=options.NJobs, ...
        WorkEstimate=workEstimate, TaskName="gridSearch candidates");
    isParallel = execution.Method == "parallel";
    taskOrder = patworks.internal.candidateTaskOrder(factory, candidates, execution);
    shared = patworks.internal.poolConstant( ...
        struct('X', X, 'Y', {y}, 'Options', options, 'Candidates', candidates), execution);
    task = @(index) patworks.modelSelection.internal.evaluateCandidate( ...
        factory, shared.Value.Candidates(index), shared.Value.X, ...
        shared.Value.Y, shared.Value.Options, isParallel);
    evaluatedCandidates = patworks.internal.executeTasks(task, execution, taskOrder);

    scores = NaN(count, 1);
    meanScores = NaN(count, 1);
    pooledScores = NaN(count, 1);
    elapsed = zeros(count, 1);
    ranks = Inf(count, 1);
    status = repmat("failed", count, 1);
    ids = strings(count, 1);
    messages = strings(count, 1);
    bestIndex = 0;
    bestScore = NaN;
    bestCV = [];

    for index = 1:count
        evaluated = evaluatedCandidates{index};
        elapsed(index) = evaluated.Seconds;
        if isempty(evaluated.Problem)
            scores(index) = evaluated.Score;
            meanScores(index) = evaluated.CV.MeanScore;
            if ~isempty(evaluated.CV.PooledScore)
                pooledScores(index) = evaluated.CV.PooledScore;
            end
            status(index) = "passed";
            improved = bestIndex == 0 || ...
                (direction == "minimize" && scores(index) < bestScore) || ...
                (direction == "maximize" && scores(index) > bestScore);
            if improved
                bestIndex = index;
                bestScore = scores(index);
                bestCV = evaluated.CV;
            end
        else
            problem = evaluated.Problem;
            if strcmp(options.ErrorAction, 'error')
                rethrow(problem);
            end
            ids(index) = string(problem.identifier);
            messages(index) = string(problem.message);
        end
    end

    if bestIndex == 0
        error('patworks:modelSelection:NoSuccessfulCandidates', ...
            'All %d candidates failed. First failure [%s]: %s', count, ids(1), messages(1));
    end

    successful = find(status == "passed");
    signed = scores(successful);
    if direction == "maximize"
        signed = -signed;
    end
    [~, order] = sortrows([signed, successful], [1, 2]);
    ranks(successful(order)) = (1:numel(successful)).';

    parameters = num2cell(candidates(:));
    results = table( ...
        (1:count).', parameters, meanScores, ranks, status, elapsed, ids, messages, ...
        'VariableNames', { ...
            'Candidate', 'Parameters', 'MeanScore', 'Rank', 'Status', ...
            'Seconds', 'ErrorIdentifier', 'ErrorMessage'});
    results.PooledScore = pooledScores;
    results.SelectionScore = scores;

    bestEstimator = [];
    refitSeconds = 0;
    if options.Refit
        started = tic;
        fresh = factory(candidates(bestIndex));
        patworks.modelSelection.internal.validateEstimator(fresh, true);
        metadata = options.Metadata;
        names = fieldnames(options.SampleMetadata);
        for index = 1:numel(names)
            metadata.(names{index}) = options.SampleMetadata.(names{index});
        end
        bestEstimator = fresh.fit(X, y, Metadata=metadata);
        refitSeconds = toc(started);
    end

    result = struct( ...
        'Results', results, 'BestIndex', bestIndex, ...
        'BestParameters', candidates(bestIndex), 'BestScore', bestScore, ...
        'BestEstimator', bestEstimator, 'BestCV', bestCV, ...
        'Direction', direction, 'Scoring', options.Scoring, ...
        'RefitSeconds', refitSeconds, 'Execution', execution, ...
        'Aggregation', options.Aggregation);
    clear restoreCaller
end

function direction = resolveSearchDirection(scoring, requested)
    if ~isa(scoring, 'function_handle') && ...
            ~(ischar(scoring) && isrow(scoring) || isstring(scoring) && isscalar(scoring))
        error('patworks:modelSelection:InvalidScoring', 'Supply a metric name or callback.');
    end
    direction = string(requested);
    if direction == "auto"
        if isa(scoring, 'function_handle') || strcmpi(scoring, 'model')
            error('patworks:modelSelection:MissingDirection', ...
                'Callback or model scoring requires an explicit optimization Direction.');
        end
        definition = patworks.metrics.definition(scoring);
        direction = string(definition.Direction);
    elseif ~isa(scoring, 'function_handle') && ~strcmpi(scoring, 'model')
        patworks.metrics.definition(scoring);
    end
end

function restoreCallerStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
