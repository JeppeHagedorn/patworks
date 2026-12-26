function result = multiIntervalPLSSearch(X, y, options)
    %multiIntervalPLSSearch - Find the best combination of spectral windows for PLS
    %   RESULT = patworks.modelSelection.multiIntervalPLSSearch(X, Y, Width=W, FoldIDs=F)
    %   cuts the spectrum into windows like intervalPLSSearch and searches
    %   combinations of MinIntervals to MaxIntervals windows, cross-validating
    %   a PLS model with every LV count in Components on each combination.
    %   The default forward search starts from the best single window and adds
    %   one window at a time while the score improves (forward iPLS). Use it
    %   when one region is not enough; use intervalPLSSearch for one window.
    %
    %   Inputs:
    %       X, Y - calibration spectra (rows = samples) and responses; X may be a
    %              SpectralData (Y optional; its axis is Metadata.XAxis)
    %
    %   Options:
    %       Width, Step, PhysicalIntervals - the windows, as in intervalPLSSearch
    %                           (default Width 50, Step = Width)
    %       Strategy          - "forward" (default), "backward" (start from all
    %                           windows, remove one at a time), "exhaustive" (every
    %                           combination) or "genetic"
    %       MinIntervals      - fewest windows in a combination (default 1)
    %       MaxIntervals      - most windows (default min(3, number of windows))
    %       MaxCandidates     - most distinct combinations evaluated (default 200);
    %                           an error if the first step alone needs more
    %       StopOnNoImprovement - forward: stop when adding a window does not
    %                           improve the score (default true)
    %       ImprovementTolerance - smallest change that counts as an improvement,
    %                           in score units (default 1e-12); within it the
    %                           combination with fewer windows wins
    %       PopulationSize    - genetic: combinations per generation (default 12)
    %       NumGenerations    - genetic: generations (default 8)
    %       MutationProbability - genetic: chance to flip each window (default
    %                           1 / number of windows)
    %       Seed              - seed of the genetic search (default 2300)
    %       Components        - LV counts to try (default 1:5)
    %       Splits / FoldIDs  - the CV design; exactly one is required
    %       MandatoryFeatures - variables added to every combination
    %       ExcludedFeatures  - variables removed from every window
    %       PreprocessingFactory, PreprocessingCandidates - full-spectrum
    %                           preprocessing fitted in each fold, as in
    %                           intervalPLSSearch (default none)
    %       Scoring           - regression metric name (default "auto" = "rmse") or f(Y, YP)
    %       Direction         - "auto" (default), "minimize" or "maximize"
    %       Aggregation       - "auto" (default, = "pooled": one score over all held-out
    %                           predictions) or "mean-fold" (mean of fold scores)
    %       ModelOptions      - struct of PLS options (not NumComponents), e.g.
    %                           struct('Scale', true) to autoscale (default:
    %                           the PLS defaults, Scale=false)
    %       Refit             - refit the chosen model on all rows (default true)
    %       ErrorAction       - "record" (default) or "error"
    %       Groups            - group per row; error if a fold splits a group
    %       SampleWeights     - one nonnegative weight per row, used in scoring
    %       Metadata          - struct passed to the steps; XAxis and XAxisUnits
    %                           for PhysicalIntervals
    %       SampleMetadata    - per-row fields sliced to each fold
    %       NJobs             - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       BestEstimator     - Pipeline fitted on the chosen windows ([] if
    %                           Refit=false)
    %       SelectedIntervalIndices - chosen windows; SelectedIndices their
    %                           variables and SupportMask the 1-by-p mask
    %       BestNumComponents, BestScore, BestPreprocessingIndex
    %       BestCV            - CV result of the chosen model (only with Refit=true)
    %       SubsetResults     - one element per evaluated combination
    %                           (IntervalIndices, BestScore, BestNumComponents,
    %                           Status)
    %       Results           - all rows of all path searches (SubsetIndex,
    %                           SettingsIndex, Stage, NumComponents, scores)
    %       EvaluatedCandidates, SearchTruncated (budget reached), Intervals,
    %       WindowStarts, Strategy, Work, Execution, Interpretation
    %
    %   Notes:
    %       Forward and backward searches are greedy and can miss the best
    %       combination; "exhaustive" grows fast with the number of windows.
    %       BestScore is a training-CV result of a large search and therefore
    %       optimistic: validate the whole search with nestedValidate.
    %       With one response and a plain PLS the subsets are
    %       cross-validated by the batched PLS1 engine (serial) where its
    %       cost model predicts a clear win over per-fold fits
    %       (docs/PERFORMANCE.md).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       result = patworks.modelSelection.multiIntervalPLSSearch(cal.X, cal.Y, Width=100, ...
    %           MaxIntervals=2, FoldIDs=folds, NJobs=1);
    %       patworks.plot.regions(result, cal);
    %
    %   See also intervalPLSSearch, intervalSteps, nestedValidate,
    %       patworks.plot.regions

    arguments
        X {patworks.internal.mustBeDataInput}
        y = []
        options.Width {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
        options.Step = []
        options.PhysicalIntervals double {mustBeReal, mustBeFinite} = []
        options.Components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeVector, mustBeNonempty, mustBeInteger, mustBePositive} = 1:5
        options.Strategy {mustBeTextScalar, mustBeMember(options.Strategy, ["forward", "backward", "exhaustive", "genetic"])} = "forward"
        options.MinIntervals (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
        options.MaxIntervals = []
        options.MaxCandidates (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 200
        options.StopOnNoImprovement (1,1) {mustBeA(options.StopOnNoImprovement, 'logical')} = true
        options.ImprovementTolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e-12
        options.PopulationSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.PopulationSize, 2)} = 12
        options.NumGenerations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 8
        options.MutationProbability = []
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.MandatoryFeatures = []
        options.ExcludedFeatures = []
        options.PreprocessingFactory (1,1) {mustBeA(options.PreprocessingFactory, 'function_handle')} = @(~) []
        options.PreprocessingCandidates {mustBeA(options.PreprocessingCandidates, 'struct'), mustBeVector, mustBeNonempty} = struct()
        options.Splits = []
        options.FoldIDs = []
        options.Groups = []
        options.ModelOptions (1,1) {mustBeA(options.ModelOptions, 'struct')} = struct()
        options.Scoring = "auto"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ["auto", "mean-fold", "pooled"])} = "auto"
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, ["auto", "minimize", "maximize"])} = "auto"
        options.ErrorAction {mustBeTextScalar, mustBeMember(options.ErrorAction, ["record", "error"])} = "record"
        options.Refit (1,1) {mustBeA(options.Refit, 'logical')} = true
        options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
        options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
        options.SampleWeights = []
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end
    if options.Aggregation == "auto"
        options.Aggregation = "pooled";
    end
    if (ischar(options.Scoring) || isstring(options.Scoring)) && strcmpi(options.Scoring, "auto")
        options.Scoring = "rmse";
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata);
    X = patworks.internal.matrix(X);
    [n, p] = size(X);
    options.ImprovementTolerance = double(options.ImprovementTolerance);

    [windows, starts, width, step, axis, mandatory, excluded] = ...
        patworks.modelSelection.internal.intervalWindows( ...
            p, options.Width, options.Step, options.PhysicalIntervals, ...
            options.Metadata, options.MandatoryFeatures, options.ExcludedFeatures);

    intervals = cell(numel(starts), 1);
    for k = 1:numel(starts)
        intervals{k} = setdiff(windows{k}, excluded);
    end
    usable = find(~cellfun(@isempty, intervals)).';
    nWindows = numel(usable);
    [minimum, maximum, budget, direction] = validateSearchBounds(nWindows, options);

    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    cleanup = onCleanup(@() restoreStream(originalStream, originalState));
    RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', double(options.Seed)));
    gaStream = RandStream('mt19937ar', 'Seed', double(options.Seed));

    env = struct( ...
        'X', X, 'Y', patworks.regression.internal.responseMatrix(y, n), ...
        'Width', p, 'Axis', axis, 'Intervals', {intervals}, ...
        'Mandatory', mandatory, 'Usable', usable, ...
        'MinIntervals', minimum, 'MaxIntervals', maximum, ...
        'Budget', budget, 'Direction', direction, ...
        'Factory', @(s) patworks.modelSelection.internal.intervalPrefix( ...
            s, options.PreprocessingFactory, p, axis, options.Metadata), ...
        'Options', options);
    state = initSearchState();

    switch string(options.Strategy)
        case "exhaustive"
            state = searchExhaustive(state, env);
        case "forward"
            state = searchForward(state, env);
        case "backward"
            state = searchBackward(state, env);
        case "genetic"
            state = searchGenetic(state, env, gaStream);
    end

    chosen = selectBestSubset(state, env, 1:numel(state.Records), true);
    if chosen == 0
        if state.Truncated
            error('patworks:modelSelection:IntervalBudget', ...
                'Budget exhausted before a successful permitted subset.');
        end
        error('patworks:modelSelection:NoSuccessfulCandidates', ...
            'No permitted interval subset succeeded.');
    end

    estimator = [];
    cv = [];
    refitSeconds = 0;
    if options.Refit
        bestRec = state.Records(chosen);
        candidate = struct( ...
            'Features', bestRec.Features, ...
            'PreprocessingIndex', bestRec.BestSettingsIndex, ...
            'Settings', options.PreprocessingCandidates(bestRec.BestSettingsIndex));
        [refitted, state] = runPathStage(state, env, candidate, bestRec.BestNumComponents, true);
        estimator = refitted.BestEstimator;
        cv = refitted.BestCV;
        refitSeconds = refitted.RefitSeconds;
        state.Work = addWorkCounts(state.Work, refitted.Work);
    end

    selected = state.Records(chosen).Features(:);
    support = false(1, p);
    support(selected) = true;
    result = struct( ...
        'BestEstimator', estimator, 'BestScore', state.Records(chosen).BestScore, ...
        'BestNumComponents', state.Records(chosen).BestNumComponents, ...
        'BestPreprocessingIndex', state.Records(chosen).BestSettingsIndex, ...
        'SelectedIndices', selected, 'SupportMask', support, ...
        'SelectedIntervalIndices', state.Sets{chosen}, 'Intervals', {intervals}, ...
        'WindowStarts', starts(:), 'Width', double(width), 'Step', double(step), ...
        'PhysicalIntervals', options.PhysicalIntervals, 'Strategy', string(options.Strategy), ...
        'EvaluatedCandidates', numel(state.Records), 'MaxCandidates', budget, ...
        'SearchTruncated', state.Truncated, 'SubsetResults', state.Records, ...
        'Results', state.AllResults, 'PathResults', {state.PathResults}, ...
        'BestCV', cv, 'Work', state.Work, 'RefitSeconds', refitSeconds, ...
        'Direction', direction, 'Aggregation', options.Aggregation, 'Seed', double(options.Seed), ...
        'WorkAccountingComplete', state.AccountingComplete, ...
        'Execution', aggregateExecutions(state.PathExecutions), ...
        'PathExecutions', {state.PathExecutions}, ...
        'Interpretation', "Training-CV selection evidence; evaluate the complete search using independent outer folds.");
    clear cleanup
end

function [minimum, maximum, budget, direction] = validateSearchBounds(nWindows, options)
    maximum = options.MaxIntervals;
    if isempty(maximum)
        maximum = min(3, nWindows);
    end
    minimum = double(options.MinIntervals);
    if ~isnumeric(maximum) || ~isreal(maximum) || ~isscalar(maximum) || ~isfinite(maximum) || ...
            fix(maximum) ~= maximum || maximum < minimum || maximum > nWindows
        error('patworks:modelSelection:IntervalCount', ...
            'Interval bounds must fit the nonempty window count.');
    end
    maximum = double(maximum);
    budget = double(options.MaxCandidates);
    strategy = string(options.Strategy);
    overBudget = ...
        (strategy == "exhaustive" && countCombinations(nWindows, minimum, maximum) > budget) || ...
        (strategy == "forward" && countCombinations(nWindows, minimum, minimum) > budget) || ...
        (strategy == "backward" && 1 + sum(maximum + 1:nWindows) > budget);
    if overBudget
        error('patworks:modelSelection:IntervalBudget', ...
            'Candidate budget cannot cover the required initial search.');
    end
    if options.Direction == "auto"
        if isa(options.Scoring, 'function_handle')
            error('patworks:modelSelection:MissingDirection', ...
                'Callback scoring needs an explicit direction.');
        end
        definition = patworks.metrics.definition(options.Scoring);
        direction = string(definition.Direction);
        patworks.modelSelection.internal.requireRankingDirection(direction, definition.Name);
    else
        direction = string(options.Direction);
    end
end

function state = initSearchState()
    state = struct( ...
        'Keys', strings(0, 1), 'Sets', {cell(0, 1)}, ...
        'Records', repmat(recordTemplate(), 0, 1), 'AllResults', table(), ...
        'PathResults', {{}}, 'PathExecutions', {cell(0, 1)}, 'Work', struct(), ...
        'Truncated', false, 'AccountingComplete', true, ...
        'BasePathOpts', [], 'FoldCacheReady', false);
end

function state = searchExhaustive(state, env)
    total = countCombinations(numel(env.Usable), env.MinIntervals, env.MaxIntervals);
    candidates = cell(total, 1);
    pos = 0;
    for k = env.MinIntervals:env.MaxIntervals
        combos = nchoosek(env.Usable, k);
        for row = 1:size(combos, 1)
            pos = pos + 1;
            candidates{pos} = combos(row, :);
        end
    end
    [~, state] = evaluateSubsets(state, env, candidates, 1);
end

function state = searchForward(state, env)
    nWindows = numel(env.Usable);
    current = [];
    previous = 0;
    for k = env.MinIntervals:env.MaxIntervals
        if isempty(current)
            initialCount = countCombinations(nWindows, k, k);
            if numel(state.Keys) + initialCount > env.Budget
                state.Truncated = true;
                break
            end
            combos = nchoosek(env.Usable, k);
            candidates = num2cell(combos, 2);
        else
            available = setdiff(env.Usable, current);
            candidates = arrayfun(@(w) sort([current, w]), available(:), 'UniformOutput', false);
        end
        if numel(state.Keys) + numel(candidates) > env.Budget
            state.Truncated = true;
            break
        end
        [ids, state] = evaluateSubsets(state, env, candidates, k);
        chosen = selectBestSubset(state, env, ids, false);
        if chosen == 0
            continue
        end
        if env.Options.StopOnNoImprovement && k > env.MinIntervals && previous > 0 && ...
                ~isScoreBetter(state.Records(chosen).BestScore, state.Records(previous).BestScore, env)
            break
        end
        current = state.Sets{chosen};
        previous = chosen;
    end
end

function state = searchBackward(state, env)
    nWindows = numel(env.Usable);
    [ids, state] = evaluateSubsets(state, env, {env.Usable}, 1);
    current = env.Usable;
    if selectBestSubset(state, env, ids, false) == 0
        return
    end
    for k = nWindows - 1:-1:env.MinIntervals
        candidates = arrayfun( ...
            @(idx) current([1:idx - 1, idx + 1:end]), (1:numel(current)).', 'UniformOutput', false);
        if numel(state.Keys) + numel(candidates) > env.Budget
            state.Truncated = true;
            break
        end
        [ids, state] = evaluateSubsets(state, env, candidates, nWindows - k + 1);
        chosen = selectBestSubset(state, env, ids, false);
        if chosen == 0
            break
        end
        current = state.Sets{chosen};
    end
end

function state = searchGenetic(state, env, stream)
    nWindows = numel(env.Usable);
    mutation = env.Options.MutationProbability;
    if isempty(mutation)
        mutation = 1 / nWindows;
    end
    if ~isnumeric(mutation) || ~isreal(mutation) || ~isscalar(mutation) || ...
            ~isfinite(mutation) || mutation < 0 || mutation > 1
        error('patworks:modelSelection:IntervalMutation', ...
            'MutationProbability must lie between zero and one.');
    end

    maxCombos = countCombinations(nWindows, env.MinIntervals, env.MaxIntervals);
    population = min([double(env.Options.PopulationSize), env.Budget, maxCombos]);
    candidates = cell(0, 1);
    if env.MinIntervals == 1
        order = randperm(stream, nWindows, min(nWindows, population));
        candidates = arrayfun(@(v) env.Usable(v), order(:), 'UniformOutput', false);
    end
    candidates = fillPopulation(candidates, population, [], mutation, state, env, stream);
    [~, state] = evaluateSubsets(state, env, candidates, 1);

    for generation = 2:double(env.Options.NumGenerations)
        if numel(state.Keys) >= env.Budget
            state.Truncated = true;
            break
        end
        valid = find(string({state.Records.Status}) == "passed");
        if isempty(valid)
            break
        end
        values = [state.Records(valid).BestScore].';
        if env.Direction == "maximize"
            values = -values;
        end
        [~, order] = sortrows([values, valid(:)], [1, 2]);
        elite = valid(order(1:max(1, ceil(numel(order) / 2))));
        remainingBudget = min(population, env.Budget - numel(state.Keys));
        candidates = fillPopulation({}, remainingBudget, elite, mutation, state, env, stream);
        if isempty(candidates)
            break
        end
        [~, state] = evaluateSubsets(state, env, candidates, generation);
    end
end

function candidates = fillPopulation(candidates, count, elite, mutation, state, env, stream)
    nWindows = numel(env.Usable);
    attempted = 0;
    maxAttempts = max(100, 40 * count);
    while numel(candidates) < count && attempted < maxAttempts
        attempted = attempted + 1;
        if isempty(elite)
            sizeWanted = randi(stream, [env.MinIntervals, env.MaxIntervals]);
            ids = sort(env.Usable(randperm(stream, nWindows, sizeWanted)));
        else
            parentA = state.Sets{elite(randi(stream, numel(elite)))};
            parentB = state.Sets{elite(randi(stream, numel(elite)))};
            mask = ismember(env.Usable, parentA);
            other = ismember(env.Usable, parentB);
            crossover = rand(stream, 1, nWindows) > 0.5;
            mask(crossover) = other(crossover);
            flip = rand(stream, 1, nWindows) < mutation;
            mask(flip) = ~mask(flip);
            selected = find(mask);
            if numel(selected) > env.MaxIntervals
                selected = selected(randperm(stream, numel(selected), env.MaxIntervals));
            end
            if numel(selected) < env.MinIntervals
                remaining = setdiff(1:nWindows, selected);
                need = env.MinIntervals - numel(selected);
                additions = remaining(randperm(stream, numel(remaining), need));
                mask(additions) = true;
                selected = find(mask);
            end
            ids = sort(env.Usable(selected));
        end
        key = join(string(ids), ",");
        inLocal = any(cellfun(@(v) isequal(v, ids), candidates));
        if ~any(state.Keys == key) && ~inLocal
            candidates{end + 1, 1} = ids; %#ok<AGROW>
        end
    end
end

function [ids, state] = evaluateSubsets(state, env, candidates, stage)
    ids = zeros(1, numel(candidates));
    fresh = [];
    for c = 1:numel(candidates)
        key = join(string(candidates{c}), ",");
        existing = find(state.Keys == key, 1);
        if isempty(existing)
            state.Keys(end + 1, 1) = key;
            state.Sets{end + 1, 1} = candidates{c};
            record = recordTemplate();
            record.IntervalIndices = candidates{c};
            record.Features = union(env.Mandatory, unique([env.Intervals{candidates{c}}]));
            state.Records(end + 1, 1) = record;
            existing = numel(state.Records);
            fresh(end + 1) = existing; %#ok<AGROW>
        end
        ids(c) = existing;
    end
    if isempty(fresh)
        return
    end
    assert(numel(state.Keys) <= env.Budget, 'patworks:modelSelection:IntervalBudget', ...
        'Candidate budget exceeded.');

    nPrep = numel(env.Options.PreprocessingCandidates);
    nBatch = numel(fresh) * nPrep;
    batch = repmat(struct('Features', [], 'PreprocessingIndex', 0, 'Settings', struct()), nBatch, 1);
    mapping = zeros(1, nBatch);
    setting = zeros(1, nBatch);
    pos = 0;
    for recordIndex = fresh
        for cfg = 1:nPrep
            pos = pos + 1;
            batch(pos) = struct( ...
                'Features', state.Records(recordIndex).Features, ...
                'PreprocessingIndex', cfg, ...
                'Settings', env.Options.PreprocessingCandidates(cfg));
            mapping(pos) = recordIndex;
            setting(pos) = cfg;
        end
    end

    try
        [search, state] = runPathStage(state, env, batch, env.Options.Components, false);
        state.Work = addWorkCounts(state.Work, search.Work);
        tableResult = search.Results;
        original = tableResult.PreprocessingCandidate;
        tableResult.SubsetIndex = reshape(mapping(original), [], 1);
        tableResult.SettingsIndex = reshape(setting(original), [], 1);
        tableResult.Stage = repmat(stage, height(tableResult), 1);
        state.AllResults = [state.AllResults; tableResult];
        state.PathResults{end + 1} = search;
        for recordIndex = fresh
            rows = find(tableResult.SubsetIndex == recordIndex & tableResult.Status == "passed");
            if isempty(rows)
                continue
            end
            values = tableResult.SelectionScore(rows);
            if env.Direction == "maximize"
                values = -values;
            end
            [~, bestPos] = min(values);
            bestRow = rows(bestPos);
            state.Records(recordIndex).BestScore = tableResult.SelectionScore(bestRow);
            state.Records(recordIndex).BestNumComponents = tableResult.NumComponents(bestRow);
            state.Records(recordIndex).BestSettingsIndex = tableResult.SettingsIndex(bestRow);
            state.Records(recordIndex).Status = "passed";
        end
    catch problem
        if env.Options.ErrorAction == "error" || ...
                problem.identifier ~= "patworks:modelSelection:NoSuccessfulCandidates"
            rethrow(problem);
        end
        state.AccountingComplete = false;
        for recordIndex = fresh
            state.Records(recordIndex).ErrorIdentifier = string(problem.identifier);
            state.Records(recordIndex).ErrorMessage = string(problem.message);
        end
    end
end

function [search, state] = runPathStage(state, env, candidates, components, refit)
    opts = env.Options;
    if ~state.FoldCacheReady
        [resolvedSplits, ~, ~, ~] = patworks.modelSelection.internal.resolveSplits( ...
            opts.Splits, opts.FoldIDs, size(env.X, 1));
        [~, ~, pathOpts] = patworks.modelSelection.internal.precomputeIntervalFolds( ...
            env.X, env.Y, resolvedSplits, opts.PreprocessingCandidates, ...
            opts.PreprocessingFactory, env.Width, env.Axis, opts, env.Direction, refit);
        baseOpts = pathOpts;
        if isfield(baseOpts, 'PrecomputedPrepFits')
            baseOpts.PrecomputedPrepFits = 0;
        end
        % Fold Gram matrices (batched PLS1 engine B) are built once and
        % reused by every stage's interval subsets.
        modelArgs = namedargs2cell(opts.ModelOptions);
        try
            prototype = patworks.regression.PLS(modelArgs{:});
        catch
            prototype = [];   % componentPathSearch reports invalid ModelOptions
        end
        batchPlan = struct('Eligible', false);
        if ~isempty(prototype)
            batchPlan = patworks.regression.internal.fastPLS1Template(prototype, env.X, env.Y);
        end
        if batchPlan.Eligible
            precomputed = [];
            if isfield(pathOpts, 'PrecomputedFolds')
                precomputed = pathOpts.PrecomputedFolds;
            end
            % The cost model sees the first stage only (later stages are
            % not known yet): a conservative estimate of what the matrices
            % save.
            workload = struct('Widths', arrayfun(@(c) numel(c.Features), candidates), ...
                'MaxComponents', max(components));
            baseOpts.FoldGrams = patworks.modelSelection.internal.intervalFoldGrams( ...
                env.X, env.Y, resolvedSplits, precomputed, [], workload);
            pathOpts.FoldGrams = baseOpts.FoldGrams;   % the first stage reuses them too
        end
        state.BasePathOpts = baseOpts;
        state.FoldCacheReady = true;
    else
        pathOpts = state.BasePathOpts;
        pathOpts.Refit = refit;
    end
    search = patworks.modelSelection.internal.componentPathSearch( ...
        env.Factory, candidates, components, env.X, env.Y, pathOpts, ...
        @patworks.regression.PLS, "plsPathSearch");
    state.PathExecutions{end + 1, 1} = search.Execution;
end

function work = addWorkCounts(work, counts)
    fields = fieldnames(counts);
    for f = 1:numel(fields)
        name = fields{f};
        value = counts.(name);
        if isnumeric(value) && isscalar(value)
            if ~isfield(work, name)
                work.(name) = 0;
            end
            work.(name) = work.(name) + value;
        end
    end
end

function chosenIndex = selectBestSubset(state, env, ids, enforceBounds)
    chosenIndex = 0;
    tol = env.Options.ImprovementTolerance;
    for candidateIndex = ids
        subsetSize = numel(state.Sets{candidateIndex});
        outOfBounds = enforceBounds && (subsetSize < env.MinIntervals || subsetSize > env.MaxIntervals);
        if state.Records(candidateIndex).Status ~= "passed" || outOfBounds
            continue
        end
        if chosenIndex == 0
            chosenIndex = candidateIndex;
            continue
        end
        candScore = state.Records(candidateIndex).BestScore;
        bestScore = state.Records(chosenIndex).BestScore;
        tiedSmaller = abs(candScore - bestScore) <= tol && subsetSize < numel(state.Sets{chosenIndex});
        if isScoreBetter(candScore, bestScore, env) || tiedSmaller
            chosenIndex = candidateIndex;
        end
    end
end

function tf = isScoreBetter(a, b, env)
    tol = env.Options.ImprovementTolerance;
    if env.Direction == "minimize"
        tf = a < b - tol;
    else
        tf = a > b + tol;
    end
end

function execution = aggregateExecutions(plans)
    execution = plans{1};
    execution.TaskName = "multiIntervalPLSSearch";
    execution.TaskCount = 0;
    execution.WorkEstimate = 0;
    execution.Concurrency = 1;
    execution.Method = "serial";
    execution.Backend = "for";
    execution.Reason = "aggregate-completed-path-stages";
    execution.AvailabilityChecked = false;
    execution.ParallelAvailable = false;
    execution.StageCount = numel(plans);
    execution.ParallelStageCount = 0;
    poolTypes = strings(0, 1);
    diagnostics = strings(0, 1);
    for index = 1:numel(plans)
        plan = plans{index};
        execution.TaskCount = execution.TaskCount + plan.TaskCount;
        execution.WorkEstimate = execution.WorkEstimate + plan.WorkEstimate;
        execution.Concurrency = max(execution.Concurrency, plan.Concurrency);
        execution.AvailabilityChecked = execution.AvailabilityChecked || plan.AvailabilityChecked;
        execution.ParallelAvailable = execution.ParallelAvailable || plan.ParallelAvailable;
        if plan.Method == "parallel"
            execution.Method = "parallel";
            execution.Backend = "parfor";
            execution.ParallelStageCount = execution.ParallelStageCount + 1;
        end
        if strlength(plan.PoolType) > 0
            poolTypes(end + 1, 1) = plan.PoolType; %#ok<AGROW>
        end
        if strlength(plan.PoolDiagnostic) > 0
            diagnostics(end + 1, 1) = plan.PoolDiagnostic; %#ok<AGROW>
        end
    end
    execution.SerialStageCount = execution.StageCount - execution.ParallelStageCount;
    execution.PoolType = join(unique(poolTypes, 'stable'), ",");
    execution.PoolDiagnostic = join(unique(diagnostics, 'stable'), "; ");
    if isempty(execution.PoolType)
        execution.PoolType = "";
    end
    if isempty(execution.PoolDiagnostic)
        execution.PoolDiagnostic = "";
    end
end

function record = recordTemplate()
    record = struct( ...
        'IntervalIndices', [], 'Features', [], 'BestScore', NaN, ...
        'BestNumComponents', 0, 'BestSettingsIndex', 0, ...
        'Status', "failed", 'ErrorIdentifier', "", 'ErrorMessage', "");
end

function total = countCombinations(n, minimum, maximum)
    total = 0;
    for k = minimum:maximum
        value = 1;
        for j = 1:k
            value = value * (n - k + j) / j;
        end
        total = total + round(value);
    end
end

function restoreStream(stream, state)
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
