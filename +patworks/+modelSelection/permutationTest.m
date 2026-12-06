function result = permutationTest(workflow, X, y, options)
    %permutationTest - Test whether a model beats chance by shuffling the responses
    %   RESULT = patworks.modelSelection.permutationTest(WORKFLOW, X, Y)
    %   computes the statistic WORKFLOW(X, Y) once on the real responses and
    %   NumPermutations times with the rows of Y shuffled, and returns the
    %   permutation p-value: how often a model built on meaningless responses
    %   scores at least as well. Use it to show that a model (especially one
    %   with few samples, many variables or a large search) has learned a real
    %   relation; it does not tell how good the model is.
    %
    %   Inputs:
    %       WORKFLOW - @(X, Y) returning one finite number, or a result struct
    %                  with Score (and Scoring), e.g. a crossValidate or
    %                  nestedValidate result; everything that learns from data,
    %                  including the CV and any search, must happen inside it
    %       X, Y     - spectra (rows = samples) and responses or labels. X may
    %                  be a SpectralData (Y optional, D.Y): WORKFLOW then gets
    %                  the SpectralData and the shuffled Y, so its axis and
    %                  sample IDs reach the cross-validation
    %
    %   Options:
    %       Direction             - "auto" (default: from the Scoring of the
    %                               returned struct, "minimize" for rmse, mse,
    %                               mae, sep, syx and "maximize" for r2,
    %                               accuracy, balancedAccuracy), "minimize" or
    %                               "maximize"; required when WORKFLOW returns a
    %                               number. An explicit Direction that contradicts
    %                               the returned Scoring metric is an error
    %                               (DirectionConflict)
    %       NumPermutations       - number of shuffles (default 199)
    %       Seed                  - seed of the shuffles (default 2300); every
    %                               WORKFLOW call starts from the same global
    %                               random state (Seed + 1)
    %       ExchangeabilityBlocks - block label per row; Y is shuffled only within
    %                               blocks (e.g. within a day or batch)
    %       Groups                - group label per row; whole groups move together
    %                               (groups in a block need equal row counts)
    %       Permutations          - n-by-N matrix of row orders to use instead of
    %                               random shuffles
    %       ReturnPermutations    - keep the row orders used (default false)
    %       NJobs                 - "auto" (default), 1 for serial, or a worker count
    %
    %   Result:
    %       PValue            - (1 + ExtremeCount) / (1 + NumPermutations)
    %       ObservedStatistic - WORKFLOW on the real Y
    %       NullStatistics    - WORKFLOW on each shuffled Y
    %       ExtremeCount      - shuffles at least as good as the observed statistic
    %       Permutations      - row orders (with ReturnPermutations)
    %       Direction, Scoring ("" when unknown), NumPermutations,
    %       NumEvaluations, NumPermutationUnits, NumExchangeabilityBlocks,
    %       Seed, Execution
    %
    %   Notes:
    %       A wrong Direction makes every p-value near 1; earlier releases
    %       defaulted to "maximize" (pass it for a numeric higher-is-better
    %       statistic). The smallest p-value possible is 1 / (1 +
    %       NumPermutations) (0.01 with 99). Replicates of one specimen must
    %       share a Groups label. A WORKFLOW made by plsCVWorkflow is
    %       evaluated from per-fold Gram matrices (batched PLS1, serial;
    %       the same statistics to round-off; docs/PERFORMANCE.md).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       pls = patworks.regression.PLS(NumComponents=3);
    %       workflow = @(X, y) patworks.modelSelection.crossValidate(pls, X, y, FoldIDs=folds, NJobs=1);
    %       result = patworks.modelSelection.permutationTest(workflow, cal, ...
    %           NumPermutations=99, NJobs=1);
    %       patworks.plot.permutation(result, StatisticLabel="RMSECV");
    %
    %   See also crossValidate, nestedValidate, plsCVWorkflow, patworks.plot.permutation

    arguments
        workflow (1,1) {mustBeA(workflow, 'function_handle')}
        X {patworks.internal.mustBeDataInput}
        y = []
        options.NumPermutations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 199
        options.Direction {mustBeTextScalar, mustBeMember(options.Direction, ["auto", "maximize", "minimize"])} = "auto"
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.ExchangeabilityBlocks = []
        options.Groups = []
        options.Permutations = []
        options.ReturnPermutations (1,1) {mustBeA(options.ReturnPermutations, 'logical')} = false
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>
    if isa(X, 'patworks.SpectralData')
        % The workflow receives the SpectralData itself (axis and sample IDs
        % intact) with the shuffled responses as an explicit Y.
        if isempty(y)
            y = X.Y;
            if isempty(y) && X.hasClassLabels()
                y = X.classLabels();
            end
        end
        n = X.NumSamples;
        workSize = numel(X.X);
    else
        X = patworks.internal.matrix(X);
        n = size(X, 1);
        workSize = numel(X);
    end
    if isvector(y) && numel(y) == n
        y = y(:);
    end
    if ~ismatrix(y) || size(y, 1) ~= n || isempty(y) || ...
            (isnumeric(y) && (~isreal(y) || any(~isfinite(y), 'all')))
        error('patworks:modelSelection:ResponseSize', ...
            'Y must contain finite responses or labels in sample rows.');
    end

    [groups, unitRows, unitBlocks, blockValues, unitCount] = ...
        resolveExchangeability(options.ExchangeabilityBlocks, options.Groups, n);

    supplied = options.Permutations;
    if ~isempty(supplied)
        if isvector(supplied) && numel(supplied) == n
            supplied = supplied(:);
        end
        if ~isnumeric(supplied) || ~isreal(supplied) || ~ismatrix(supplied) || ...
                size(supplied, 1) ~= n || any(~isfinite(supplied), 'all') || ...
                any(sort(supplied, 1) ~= (1:n).', 'all')
            error('patworks:modelSelection:PermutationIndices', ...
                'Each supplied column must permute all original row indices once.');
        end
        supplied = double(supplied);
        drawCount = size(supplied, 2);
        validateAssignments(supplied, groups, unitRows, unitBlocks);
    else
        drawCount = double(options.NumPermutations);
    end

    original = RandStream.getGlobalStream();
    originalState = original.State;
    cleanup = onCleanup(@() restoreRandom(original, originalState));

    permutationStream = RandStream('mt19937ar', 'Seed', double(options.Seed));
    workflowSeed = mod(double(options.Seed) + 1, 4294967296);
    keepPerms = options.ReturnPermutations;
    batched = batchedPermutationPlan(workflow, X, y, n);
    if batched.Eligible
        % plsCVWorkflow: every statistic from fold Gram matrices (batched
        % PLS1 engine), the same row orders drawn in the same order.
        scoring = batched.Spec.Scoring;
        direction = resolveDirection(options.Direction, scoring);
        [observed, nullStatistics, retained] = batchedPermutationStatistics(batched, workflow, ...
            X, y, supplied, drawCount, permutationStream, blockValues, unitBlocks, unitRows, ...
            workflowSeed);
        if ~keepPerms
            retained = zeros(n, 0);
        end
        execution = patworks.internal.parallelPlan(drawCount, NJobs=1, ...
            WorkEstimate=double(drawCount) * double(workSize), TaskName="workflow-permutations");
        execution.NJobsRequested = options.NJobs;
        execution.Reason = "batched-pls1";
        execution.WorkItems = drawCount;
    else
        [observed, scoring] = evaluateWorkflow(workflow, X, y, workflowSeed);
        direction = resolveDirection(options.Direction, scoring);

        nullStatistics = zeros(drawCount, 1);
        retained = zeros(n, drawCount * double(keepPerms));

        estimate = double(drawCount) * double(workSize);
        execution = patworks.internal.parallelPlan(drawCount, NJobs=options.NJobs, ...
            WorkEstimate=estimate, TaskName="workflow-permutations");
        if execution.Method == "parallel"
            chunkCount = min(drawCount, 4 * execution.Concurrency);
            edges = floor(linspace(0, drawCount, chunkCount + 1));
            starts = edges(1:end - 1) + 1;
            stops = edges(2:end);
            states = cell(chunkCount, 1);
            if isempty(supplied)
                chunk = 1;
                for draw = 1:drawCount
                    if draw == starts(chunk)
                        states{chunk} = permutationStream.State;
                        if chunk < chunkCount
                            chunk = chunk + 1;
                        end
                    end
                    generateRows(permutationStream, n, blockValues, unitBlocks, unitRows);
                end
            end
            originalExecution = execution;
            execution = patworks.internal.parallelPlan(chunkCount, ...
                NJobs=originalExecution.Concurrency, WorkEstimate=estimate, ...
                TaskName="workflow-permutation-chunks");
            execution.NJobsRequested = originalExecution.NJobsRequested;
            execution.Reason = originalExecution.Reason;
            execution.WorkItems = drawCount;
            chunks = patworks.internal.executeTasks(@(index) evaluateChunk( ...
                index, workflow, X, y, supplied, starts, stops, states, workflowSeed, ...
                blockValues, unitBlocks, unitRows, keepPerms), execution);
            for chunk = 1:chunkCount
                colRange = starts(chunk):stops(chunk);
                nullStatistics(colRange) = chunks{chunk}.Statistics;
                if keepPerms
                    retained(:, colRange) = chunks{chunk}.Permutations;
                end
            end
        else
            for draw = 1:drawCount
                if isempty(supplied)
                    rows = generateRows(permutationStream, n, blockValues, unitBlocks, unitRows);
                else
                    rows = supplied(:, draw);
                end
                nullStatistics(draw) = evaluateWorkflow(workflow, X, y(rows, :), workflowSeed);
                if keepPerms
                    retained(:, draw) = rows;
                end
            end
            execution.WorkItems = drawCount;
        end
    end

    if ~keepPerms
        retained = [];
    end
    if direction == "maximize"
        extreme = nnz(nullStatistics >= observed);
    else
        extreme = nnz(nullStatistics <= observed);
    end

    result = struct( ...
        'ObservedStatistic', observed, 'NullStatistics', nullStatistics, ...
        'PValue', (1 + extreme) / (1 + drawCount), 'Direction', direction, ...
        'Scoring', scoring, ...
        'NumPermutations', drawCount, 'NumEvaluations', drawCount + 1, ...
        'ExtremeCount', extreme, 'Permutations', retained, 'Seed', double(options.Seed), ...
        'NumExchangeabilityBlocks', numel(blockValues), 'NumPermutationUnits', unitCount, ...
        'Execution', execution);
    clear cleanup
end

function [groups, unitRows, unitBlocks, blockValues, unitCount] = ...
        resolveExchangeability(blockLabels, groupLabels, n)
    blocks = labelCodes(blockLabels, n);
    if isempty(blocks)
        blocks = ones(n, 1);
    end
    groups = labelCodes(groupLabels, n);
    if isempty(groups)
        groups = (1:n).';
    end
    unitCount = max(groups);
    unitRows = cell(unitCount, 1);
    unitBlocks = zeros(unitCount, 1);
    sizes = accumarray(groups, 1);
    for unit = 1:unitCount
        unitRows{unit} = find(groups == unit);
        groupBlocks = unique(blocks(unitRows{unit}));
        if numel(groupBlocks) ~= 1
            error('patworks:modelSelection:PermutationExchangeability', ...
                'Each whole group must belong to one exchangeability block.');
        end
        unitBlocks(unit) = groupBlocks;
    end
    blockValues = unique(unitBlocks);
    for block = blockValues(:).'
        if numel(unique(sizes(unitBlocks == block))) ~= 1
            error('patworks:modelSelection:PermutationExchangeability', ...
                'Groups exchanged within a block must have equal row counts.');
        end
    end
end

function rows = generateRows(stream, n, blockValues, unitBlocks, unitRows)
    rows = (1:n).';
    for block = blockValues(:).'
        targets = find(unitBlocks == block);
        sources = targets(randperm(stream, numel(targets)));
        for position = 1:numel(targets)
            rows(unitRows{targets(position)}) = unitRows{sources(position)};
        end
    end
end

function result = evaluateChunk(index, workflow, X, y, supplied, starts, stops, states, seed, ...
        blockValues, unitBlocks, unitRows, retain)
    original = RandStream.getGlobalStream();
    state = original.State;
    cleanup = onCleanup(@() restoreRandom(original, state));

    n = size(y, 1);
    first = starts(index);
    last = stops(index);
    count = last - first + 1;
    stream = RandStream('mt19937ar', 'Seed', 0);
    if isempty(supplied)
        stream.State = states{index};
    end
    perms = zeros(n, count * double(retain));
    stats = zeros(count, 1);
    for offset = 1:count
        draw = first + offset - 1;
        if isempty(supplied)
            rows = generateRows(stream, n, blockValues, unitBlocks, unitRows);
        else
            rows = supplied(:, draw);
        end
        stats(offset) = evaluateWorkflow(workflow, X, y(rows, :), seed);
        if retain
            perms(:, offset) = rows;
        end
    end
    if ~retain
        perms = [];
    end
    result = struct('Statistics', stats, 'Permutations', perms);
    clear cleanup
end

function codes = labelCodes(value, n)
    if isempty(value)
        codes = [];
        return
    end
    valid = isnumeric(value) || islogical(value) || isstring(value) || ...
        iscellstr(value) || iscategorical(value);
    if ~valid || ~isvector(value) || numel(value) ~= n || ...
            (isnumeric(value) && (~isreal(value) || any(~isfinite(value), 'all'))) || ...
            (isstring(value) && any(ismissing(value), 'all')) || ...
            (iscategorical(value) && any(isundefined(value), 'all'))
        error('patworks:modelSelection:PermutationExchangeability', ...
            'Group/block labels must contain one finite nonmissing label per row.');
    end
    [~, ~, codes] = unique(value(:), 'stable');
end

function validateAssignments(permutations, groups, unitRows, unitBlocks)
    for draw = 1:size(permutations, 2)
        for target = 1:numel(unitRows)
            sourceRows = permutations(unitRows{target}, draw);
            source = groups(sourceRows(1));
            if unitBlocks(source) ~= unitBlocks(target) || ...
                    ~isequal(sourceRows, unitRows{source})
                error('patworks:modelSelection:PermutationExchangeability', ...
                    'Supplied permutations must preserve whole groups and exchangeability blocks.');
            end
        end
    end
end

function [value, scoring] = evaluateWorkflow(workflow, X, y, seed)
    original = RandStream.getGlobalStream();
    state = original.State;
    cleanup = onCleanup(@() restoreRandom(original, state));
    RandStream.setGlobalStream(RandStream('mt19937ar', 'Seed', seed));
    value = workflow(X, y);
    scoring = "";
    if isstruct(value) && isscalar(value) && isfield(value, 'Score')
        if isfield(value, 'Scoring') && (ischar(value.Scoring) && isrow(value.Scoring) || ...
                isstring(value.Scoring) && isscalar(value.Scoring))
            scoring = string(value.Scoring);
        end
        value = value.Score;
    end
    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value)
        error('patworks:modelSelection:InvalidScore', ...
            'The complete workflow must return one finite real statistic (or a struct with Score).');
    end
    value = double(value);
    clear cleanup
end

function direction = resolveDirection(requested, scoring)
    % "auto" follows the metric the workflow reports, as the searches do
    direction = string(requested);
    named = strlength(scoring) > 0 && lower(scoring) ~= "model";
    if direction ~= "auto"
        if named
            % An explicit Direction must agree with the metric the workflow
            % reports (crossValidate's default changed from R² to RMSE).
            definition = patworks.metrics.definition(scoring);
            patworks.modelSelection.internal.checkDirection(direction, ...
                definition.Direction, scoring);
        end
        return
    end
    if named
        definition = patworks.metrics.definition(scoring);
        direction = string(definition.Direction);
    end
    if ~any(direction == ["minimize", "maximize"])
        error('patworks:modelSelection:MissingDirection', ...
            ['Direction="auto" needs a workflow that returns a result struct with a ' ...
             'named Scoring metric (e.g. crossValidate); otherwise set Direction ' ...
             '"minimize" (errors such as RMSE) or "maximize" (R², accuracy).']);
    end
end

function restoreRandom(stream, state)
    stream.State = state;
    RandStream.setGlobalStream(stream);
end

function plan = batchedPermutationPlan(workflow, X, y, n)
    % Recognise a plsCVWorkflow called directly and check the guards of the
    % batched PLS1 engine (docs/PERFORMANCE.md); anything else keeps the
    % workflow calls.
    plan = struct('Eligible', false, 'Spec', [], 'X', [], 'Splits', [], 'Gram', [], ...
        'TestRows', {{}}, 'TrainRows', {{}});
    info = functions(workflow);
    if ~strcmp(info.type, 'anonymous') || ~contains(info.function, 'evaluatePLSCVWorkflow') || ...
            ~isfield(info, 'workspace') || isempty(info.workspace) || ...
            ~isfield(info.workspace{1}, 'spec')
        return
    end
    spec = info.workspace{1}.spec;
    if ~isstruct(spec) || ~isscalar(spec) || ~isfield(spec, 'Kind') || ...
            spec.Kind ~= "patworks.modelSelection.plsCVWorkflow"
        return
    end
    if isa(X, 'patworks.SpectralData')
        X = X.X;
    end
    pls = patworks.regression.PLS(NumComponents=spec.NumComponents, Scale=spec.Scale);
    batchPlan = patworks.regression.internal.fastPLS1Template(pls, X, y);
    if ~batchPlan.Eligible
        return
    end
    try
        splits = patworks.modelSelection.internal.resolveSplits(spec.Splits, spec.FoldIDs, n);
    catch
        return   % the workflow call reports the design error
    end
    train = {splits.TrainIndices};
    test = {splits.TestIndices};
    trainCounts = cellfun(@numel, train);
    testCounts = cellfun(@numel, test);
    if spec.NumComponents > min([trainCounts, size(X, 2)]) || any(testCounts == 0) || ...
            (spec.Aggregation == "mean-fold" && spec.Scoring == "r2" && any(testCounts < 2))
        return   % the workflow call raises or scores these cases itself
    end
    plan.Eligible = true;
    plan.Spec = spec;
    plan.X = X;
    plan.Splits = splits;
    plan.TrainRows = train;
    plan.TestRows = test;
    if patworks.regression.internal.FoldGram.bytes(size(X, 2), numel(splits), true) <= 512 * 2^20
        plan.Gram = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
    end
end

function [observed, nullStatistics, retained] = batchedPermutationStatistics(plan, workflow, ...
        X, y, supplied, drawCount, stream, blockValues, unitBlocks, unitRows, seed)
    % Draw every row order first (the same stream calls as the workflow
    % loop), then evaluate the observed and all shuffled responses in
    % batches. A response the engine flags (rank, stability limit) is
    % evaluated by calling the workflow, and a shuffle that leaves the
    % responses unchanged gets exactly the observed statistic.
    n = size(y, 1);
    retained = zeros(n, drawCount);
    for draw = 1:drawCount
        if isempty(supplied)
            retained(:, draw) = generateRows(stream, n, blockValues, unitBlocks, unitRows);
        else
            retained(:, draw) = supplied(:, draw);
        end
    end
    Y = [y, y(retained)];
    total = drawCount + 1;
    statistics = zeros(total, 1);
    exact = false(total, 1);
    chunk = 256;
    for first = 1:chunk:total
        drawBatch = first:min(first + chunk - 1, total);
        [statistics(drawBatch), exact(drawBatch)] = engineStatistics(plan, Y(:, drawBatch));
    end
    for column = find(exact).'
        statistics(column) = evaluateWorkflow(workflow, X, Y(:, column), seed);
    end
    observed = statistics(1);
    nullStatistics = statistics(2:end);
    unchanged = all(Y(:, 2:end) == y, 1).';
    nullStatistics(unchanged) = observed;
end

function [values, exact] = engineStatistics(plan, Y)
    % Score of crossValidate(PLS, ...) for every column of Y from the held-out
    % sums of squares PRESS (fold Gram matrices; the weight-matrix engine
    % when they would not fit in memory).
    spec = plan.Spec;
    A = spec.NumComponents;
    F = numel(plan.Splits);
    M = size(Y, 2);
    if ~isempty(plan.Gram)
        gram = plan.Gram.setResponse(Y);
        [press, info] = gram.press([], A, spec.Scale, A);
        press = reshape(press, F, M);
        % yy - 2 b'sh + b'Gh b loses its digits when a fold is fitted almost
        % exactly: such columns take the exact workflow call.
        cancelled = any(press <= 1e-6 * gram.YY.', 1);
        exact = (any(info.Doubtful, 2) | any(info.Stable < A, 2)).' | cancelled;
    else
        n = size(Y, 1);
        W0 = zeros(n, F);
        for f = 1:F
            W0(:, f) = accumarray(plan.TrainRows{f}(:), 1, [n, 1]);
        end
        out = patworks.regression.internal.resamplePLS1(plan.X, repelem(Y, 1, F), A, ...
            repmat(W0, 1, M), struct('Scale', spec.Scale, 'Components', A, ...
            'Coefficients', false, 'PredictRows', true));
        press = zeros(F, M);
        for m = 1:M
            for f = 1:F
                rows = plan.TestRows{f};
                press(f, m) = sum((out.Pred(rows, (m - 1) * F + f, 1) - Y(rows, m)).^2);
            end
        end
        flagged = reshape(out.Doubtful | out.Stable < A, F, M);
        exact = any(flagged, 1);
    end
    exact = exact(:);
    testCounts = cellfun(@numel, plan.TestRows).';
    if spec.Aggregation == "pooled"
        pooled = vertcat(plan.TestRows{:});
        residual = sum(press, 1);
        switch spec.Scoring
            case "rmse"
                values = sqrt(residual / numel(pooled));
            case "mse"
                values = residual / numel(pooled);
            otherwise
                truth = Y(pooled, :);
                spread = sum((truth - mean(truth, 1)).^2, 1);
                values = 1 - residual ./ spread;
                constant = all(truth == truth(1, :), 1);
                values(constant & residual == 0) = 1;
                values(constant & residual ~= 0) = 0;
        end
    else
        switch spec.Scoring
            case "rmse"
                folds = sqrt(press ./ testCounts);
            case "mse"
                folds = press ./ testCounts;
            otherwise
                folds = zeros(F, M);
                for f = 1:F
                    truth = Y(plan.TestRows{f}, :);
                    spread = sum((truth - mean(truth, 1)).^2, 1);
                    folds(f, :) = 1 - press(f, :) ./ spread;
                    constant = all(truth == truth(1, :), 1);
                    folds(f, constant & press(f, :) == 0) = 1;
                    folds(f, constant & press(f, :) ~= 0) = 0;
                end
        end
        values = mean(folds, 1);
    end
    values = values(:);
    exact = exact | ~isfinite(values);
end
