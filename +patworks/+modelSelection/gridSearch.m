function result = gridSearch(factory, candidates, X, y, options)
    %gridSearch - Tune model settings by cross-validating every candidate
    %   RESULT = patworks.modelSelection.gridSearch(FACTORY, CANDIDATES, X, Y, Splits=S)
    %   builds a fresh model with FACTORY(CANDIDATES(k)) for every candidate,
    %   cross-validates each on the same folds (crossValidate), ranks them by
    %   Scoring and refits the best one on all rows. Use it for any setting
    %   (SVM C and kernel scale, preprocessing window, a selector's threshold);
    %   for the number of PLS components with a few preprocessing recipes,
    %   plsPathSearch is much faster; for many preprocessing combinations use
    %   screenPLS; for a random subset of a large grid use randomSearch.
    %
    %   Inputs:
    %       FACTORY    - @(p) returning an unfitted estimator or Pipeline for the
    %                    settings struct p
    %       CANDIDATES - struct array of settings, e.g. from parameterGrid
    %       X, Y       - spectra (rows = samples) and responses or labels; X may
    %                    be a SpectralData (Y optional; axis and sliced SampleIDs
    %                    reach every fold, as in crossValidate)
    %
    %   Options:
    %       Splits / FoldIDs - the CV design (makeSplits output or a fold per row);
    %                        exactly one is required
    %       Scoring          - "auto" (default: "rmse" for regressors, "accuracy"
    %                        for classifiers, judged from the fitted candidates),
    %                        a metric name, "model" or a function f(Y, YP); see
    %                        patworks.metrics.evaluate
    %       Direction        - "auto" (default: from the metric), "minimize" or
    %                        "maximize"; required for "model" and functions. An
    %                        explicit Direction that contradicts the metric chosen
    %                        by Scoring="auto" is an error (DirectionConflict)
    %       Aggregation      - "auto" (default: "pooled", one score over all
    %                        held-out predictions; "mean-fold" for "model"),
    %                        "pooled" or "mean-fold" (mean of the fold scores)
    %       Refit            - refit the best candidate on all rows (default true)
    %       ErrorAction      - "record" (default: a failing candidate is marked
    %                        failed and skipped) or "error" (stop)
    %       Groups           - group per row; error if a fold splits a group
    %                        (build group folds with makeSplits(Method="group"))
    %       SampleWeights    - one nonnegative weight per row, used in scoring
    %       Metadata, SampleMetadata - passed to fit and predict as in crossValidate
    %       Seed             - fold k of every candidate runs with the global
    %                        stream seeded Seed+k-1, as in crossValidate (default
    %                        2300, crossValidate's default)
    %       NJobs            - "auto" (default: parallel candidates when Parallel
    %                        Computing Toolbox is available), 1 for serial, or a
    %                        worker count
    %
    %   Result:
    %       BestEstimator  - the best candidate refitted on all rows ([] if Refit=false)
    %       BestParameters - its settings struct; BestIndex its row in Results
    %       BestScore      - its selection score
    %       BestCV         - its crossValidate result (OutOfFoldPredictions, ...)
    %       Results        - one row per candidate: Candidate, Parameters, MeanScore,
    %                        PooledScore, SelectionScore, Rank, Status, Seconds,
    %                        ErrorIdentifier, ErrorMessage
    %       Direction, Scoring, Aggregation ("auto" resolved), RefitSeconds,
    %       Execution, Seed
    %
    %   Notes:
    %       BestScore is optimistic because it was used to choose; validate the
    %       whole search with nestedValidate. Ties keep the earlier candidate.
    %       In a serial search (NJobs=1, or no Parallel Computing Toolbox)
    %       with ErrorAction="record", candidates that are the same PLS (or
    %       Pipeline ending in a PLS) apart from NumComponents share one fit
    %       per fold at the largest count, with the same results as separate
    %       fits; their Seconds split that fit's time. Other candidates run
    %       as before. For the LV count alone, plsPathSearch is faster
    %       (docs/MODEL_SELECTION.md).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       grid = patworks.modelSelection.parameterGrid(struct('Window', [7 11 15], 'NumComponents', [2 3 4 5]));
    %       sg = @(w) patworks.preprocessing.SavGol(Window=w, PolyOrder=2, Derivative=1);
    %       factory = @(p) patworks.Pipeline({sg(p.Window), patworks.regression.PLS(NumComponents=p.NumComponents)});
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       result = patworks.modelSelection.gridSearch(factory, grid, cal, Splits=s, NJobs=1);
    %       patworks.plot.tuning(result, cal);
    %
    %   See also parameterGrid, randomSearch, plsPathSearch, crossValidate,
    %       patworks.plot.tuning

    arguments
        factory (1,1) {mustBeA(factory, 'function_handle')}
        candidates {mustBeA(candidates, 'struct'), mustBeVector, mustBeNonempty}
        X {patworks.internal.mustBeDataInput}
        y = []
        options.Splits = []
        options.Groups = []
        options.FoldIDs = []
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, {'auto', 'minimize', 'maximize'})} = 'auto'
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, {'record', 'error'})} = 'record'
        options.Refit (1,1) {mustBeA(options.Refit, 'logical')} = true
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    callerStream = RandStream.getGlobalStream();
    callerState = callerStream.State;
    restoreCaller = onCleanup(@() restoreCallerStream(callerStream, callerState));

    probe = [];
    if isempty(y) && isa(X, 'patworks.SpectralData')
        probe = factory(candidates(1));   % classifier labels or responses
    end
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata, probe);
    X = patworks.internal.matrix(X);
    if isempty(options.Splits) == isempty(options.FoldIDs)
        error('patworks:modelSelection:AmbiguousSplits', 'Supply exactly one of Splits/FoldIDs.');
    end
    if ~isempty(options.Splits)
        options.Splits = patworks.modelSelection.internal.validateSplits(options.Splits, size(X, 1));
    end
    options.Aggregation = patworks.modelSelection.internal.resolveAggregation( ...
        options.Aggregation, options.Scoring);
    requestedDirection = string(options.Direction);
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
    evaluatedCandidates = [];
    if ~isParallel
        % PLS candidates that differ only in NumComponents: one fit per
        % fold, the same results (crossValidateCandidates); [] otherwise.
        evaluatedCandidates = sharedPathCandidates(factory, candidates, X, y, options, execution);
    end
    if isempty(evaluatedCandidates)
        evaluatedCandidates = patworks.internal.executeTasks(task, execution, taskOrder);
    end

    scores = NaN(count, 1);
    meanScores = NaN(count, 1);
    pooledScores = NaN(count, 1);
    elapsed = zeros(count, 1);
    ranks = Inf(count, 1);
    status = repmat("failed", count, 1);
    ids = strings(count, 1);
    messages = strings(count, 1);
    resolved = strings(count, 1);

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
            if ~isa(evaluated.CV.Scoring, 'function_handle')
                resolved(index) = string(evaluated.CV.Scoring);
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

    successful = find(status == "passed");
    if isempty(successful)
        error('patworks:modelSelection:NoSuccessfulCandidates', ...
            'All %d candidates failed. First failure [%s]: %s', count, ids(1), messages(1));
    end
    if isAutoText(options.Scoring)
        % "auto" became rmse or accuracy inside each candidate's CV
        options.Scoring = resolved(successful(1));
        if any(resolved(successful) ~= options.Scoring)
            error('patworks:modelSelection:MixedScoring', ...
                ['Scoring="auto" chose different metrics for different candidates ' ...
                 '(regressors and classifiers); set Scoring explicitly.']);
        end
        direction = resolveSearchDirection(options.Scoring, "auto");
        patworks.modelSelection.internal.checkDirection(requestedDirection, ...
            direction, options.Scoring);
    end

    bestIndex = successful(1);
    for index = reshape(successful(2:end), 1, [])
        if (direction == "minimize" && scores(index) < scores(bestIndex)) || ...
                (direction == "maximize" && scores(index) > scores(bestIndex))
            bestIndex = index;
        end
    end
    bestScore = scores(bestIndex);
    bestCV = evaluatedCandidates{bestIndex}.CV;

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
        'Aggregation', options.Aggregation, 'Seed', double(options.Seed));
    clear restoreCaller
end

function evaluated = sharedPathCandidates(factory, candidates, X, y, options, execution)
    % The evaluateCandidate result of every candidate, or [] (the search
    % runs as before) when the shared route does not apply. Rule: a serial
    % search that cannot start parallel folds (NJobs=1, or no Parallel
    % Computing Toolbox), ErrorAction="record", at least two candidates,
    % complete real numeric X and Y. Each candidate's factory is called
    % once under fold 1's stream (the probe, which stands in for its fold-1
    % call, so every factory is called as often as before). Candidates
    % whose probes share a componentPathTemplate key with at least one
    % other run on shared paths (crossValidateCandidates); every other
    % candidate runs evaluateCandidate exactly as before.
    evaluated = [];
    count = numel(candidates);
    if count < 2 || ~strcmp(options.ErrorAction, 'record') || ...
            ~patworks.modelSelection.internal.componentPathDispatch() || ...
            ~any(execution.Reason == ["explicit-serial", "serial-scope", "parallel-unavailable"]) || ...
            ~(isnumeric(X) && isreal(X) && ismatrix(X) && all(isfinite(X), 'all')) || ...
            ~(isnumeric(y) && isreal(y) && ~isempty(y) && all(isfinite(y), 'all'))
        return
    end
    seed = mod(double(options.Seed), 4294967296);   % fold 1's stream
    builders = cell(1, count);
    keys = cell(1, count);
    for index = 1:count
        [builders{index}, model, untouched] = probedFactory(factory, candidates(index), seed);
        if untouched && ~isempty(model)
            keys{index} = candidateKey(model);
        end
    end
    shared = false(1, count);
    for index = 1:count
        if isempty(keys{index}) || shared(index)
            continue
        end
        same = find(cellfun(@(key) ~isempty(key) && isequaln(key, keys{index}), keys));
        shared(same) = numel(same) > 1;
    end

    innerJobs = 1;   % as evaluateCandidate with a serial search
    if (ischar(options.NJobs) || isstring(options.NJobs)) && strcmp(options.NJobs, "auto")
        innerJobs = "auto";
    end
    outcomes = {};
    if any(shared)
        outcomes = patworks.modelSelection.internal.crossValidateCandidates(builders(shared), X, y, ...
            Splits=options.Splits, FoldIDs=options.FoldIDs, Groups=options.Groups, ...
            Scoring=options.Scoring, SampleWeights=options.SampleWeights, ...
            Metadata=options.Metadata, SampleMetadata=options.SampleMetadata, ...
            ReturnIndices=true, NJobs=innerJobs, Aggregation=options.Aggregation, Seed=options.Seed);
        if isempty(outcomes)
            shared(:) = false;   % outside the rule after all: every candidate on its own
        end
    end
    evaluated = cell(count, 1);
    sharedIndex = find(shared);
    for index = 1:count
        if ~shared(index)
            % evaluateCandidate as before; the probe is its fold-1 factory call
            builder = builders{index};
            evaluated{index} = patworks.modelSelection.internal.evaluateCandidate( ...
                @(~) builder(), candidates(index), X, y, options, false);
            continue
        end
        outcome = outcomes{sharedIndex == index};
        result = struct('Score', NaN, 'CV', [], 'Problem', outcome.Problem, ...
            'Seconds', outcome.Seconds);
        if isempty(result.Problem) && ~isfinite(outcome.CV.Score)
            result.Problem = MException('patworks:modelSelection:InvalidScore', ...
                'Candidate selection score is undefined or nonfinite and cannot be ranked.');
        end
        if isempty(result.Problem)
            result.Score = outcome.CV.Score;
            result.CV = outcome.CV;
        end
        evaluated{index} = result;
    end
end

function key = candidateKey(model)
    try
        key = patworks.modelSelection.internal.componentPathTemplate(model);
    catch
        key = [];
    end
end

function [builder, model, untouched] = probedFactory(factory, settings, seed)
    % FACTORY(SETTINGS) called once under fold 1's seeded stream (the
    % probe), and BUILDER, a factory that returns the probe on its first
    % call (leaving the stream as the real call leaves it) and calls
    % FACTORY after that. UNTOUCHED: the call drew no random numbers.
    probe = probeCall(factory, settings, seed);
    model = probe.Model;
    untouched = probe.Untouched;
    builder = probeBuilder(factory, settings, probe);
end

function probe = probeCall(factory, settings, seed)
    caller = RandStream.getGlobalStream();
    callerState = caller.State;
    restore = onCleanup(@() restoreCallerStream(caller, callerState)); %#ok<NASGU>
    stream = RandStream('mt19937ar', 'Seed', seed);
    RandStream.setGlobalStream(stream);
    probe = struct('Model', [], 'Problem', [], 'Initial', stream.State, ...
        'Installed', [], 'After', [], 'Untouched', false);
    try
        probe.Model = factory(settings);
    catch problem
        probe.Problem = problem;
    end
    installed = RandStream.getGlobalStream();
    probe.After = installed.State;
    if installed ~= stream
        probe.Installed = installed;   % the factory set a stream of its own
    end
    probe.Untouched = isempty(probe.Problem) && isempty(probe.Installed) && ...
        isequal(probe.After, probe.Initial);
end

function builder = probeBuilder(factory, settings, probe)
    used = false;
    builder = @build;

    function value = build()
        if used
            value = factory(settings);
            return
        end
        used = true;
        current = RandStream.getGlobalStream();
        if ~isequal(current.State, probe.Initial)
            value = factory(settings);   % not at fold 1's start: call it for real
            return
        end
        if ~isempty(probe.Problem)
            rethrow(probe.Problem);
        end
        if isempty(probe.Installed)
            current.State = probe.After;
        else
            RandStream.setGlobalStream(probe.Installed);
            probe.Installed.State = probe.After;
        end
        value = probe.Model;
    end
end

function direction = resolveSearchDirection(scoring, requested)
    if ~isa(scoring, 'function_handle') && ...
            ~(ischar(scoring) && isrow(scoring) || isstring(scoring) && isscalar(scoring))
        error('patworks:modelSelection:InvalidScoring', 'Supply a metric name or callback.');
    end
    direction = string(requested);
    if isAutoText(scoring)
        % Resolved after the candidates report the metric they used
        return
    end
    if direction == "auto"
        if isa(scoring, 'function_handle') || strcmpi(scoring, 'model')
            error('patworks:modelSelection:MissingDirection', ...
                'Callback or model scoring requires an explicit optimization Direction.');
        end
        definition = patworks.metrics.definition(scoring);
        direction = string(definition.Direction);
        patworks.modelSelection.internal.requireRankingDirection(direction, definition.Name);
    elseif ~isa(scoring, 'function_handle') && ~strcmpi(scoring, 'model')
        patworks.metrics.definition(scoring);
    end
end

function tf = isAutoText(value)
    tf = (ischar(value) && isrow(value) || isstring(value) && isscalar(value)) && ...
        strcmpi(value, 'auto');
end

function restoreCallerStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
