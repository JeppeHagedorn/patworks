function result = directSearch(schema, objective, points, options)
    %directSearch - Search the factor space for the setting with the best score
    %   RESULT = directSearch(SCHEMA,OBJECTIVE,POINTS) looks for the setting
    %   inside the bounds of SCHEMA at which OBJECTIVE is largest. It starts
    %   from the best of the settings listed in POINTS and moves on from there,
    %   so the result is not limited to listed settings. No derivatives are
    %   used: OBJECTIVE may have kinks and jumps.
    %
    %   Settings are rows in the coding of FactorSchema.encode, one column per
    %   factor in schema order: continuous factors from -1 to 1, mixture parts
    %   as fractions, categorical factors as the number of the label.
    %
    %   Inputs:
    %       SCHEMA    - patworks.doe.FactorSchema
    %       OBJECTIVE - function handle: a matrix of coded settings to one real
    %                   score per row, as a column. Larger is better. -Inf and
    %                   NaN mark a setting that must not be used.
    %       POINTS    - coded settings that cover the region, for example a
    %                   three-level grid and a random sample. Every one is
    %                   scored; they decide where the search starts.
    %
    %   Name-value arguments:
    %       ConstraintFcn - function handle that maps a table of physical
    %                       settings to one logical value per row (default []:
    %                       every setting inside the bounds is allowed).
    %                       OBJECTIVE is only asked about allowed settings.
    %       NumStarts     - largest number of starts (default 480)
    %       MaxRounds     - largest number of rounds (default 400)
    %       ProgressFcn   - function that is called after every round with the
    %                       struct Round, MaxRounds, NumEvaluated and returns
    %                       true to stop the search (default []: none). See
    %                       reportStep
    %
    %   RESULT is a scalar structure:
    %       Coded        - best setting found, coded (1-by-factors)
    %       Setting      - the same as a one-row table of physical settings
    %       Score        - its score
    %       BestStart    - the start it was reached from
    %       StartScores  - score every start had when it ended or was given up
    %                      (column)
    %       Converged    - true when the start BestStart ran until its step was
    %                      below the smallest step, false when MaxRounds ended it
    %       NumRounds    - rounds made, each with one call of OBJECTIVE at most
    %       NumEvaluated - settings looked at, POINTS and repeats included
    %
    %   Algorithm: a direct search with dense random directions in the spirit of
    %   Audet and Dennis (2006), from many starts at once.
    %     Starts. The points are taken from the best score down. The first half
    %     of the starts lie far apart: a point is left out when every factor is
    %     within half its range of a start already taken (and every category has
    %     the same label). They are shared out evenly over the combinations of
    %     labels. For the other half an eighth of the range is enough. The far
    %     ones matter: a surface can have two tops of nearly the same height at
    %     opposite ends, and all of the best points lie on one of them. With
    %     limits on several responses the best points can also have other labels
    %     than the best setting.
    %     Stages. Many short starts find the right top more often than a few
    %     long ones, at the same cost. All starts make 10 rounds with 25 random
    %     directions and keep their labels: otherwise they soon gather at the
    %     labels that look best early. The best 80 go on with 100 directions
    %     and may change labels, and after round 30 the best 20.
    %     Rounds. Every start tries steps of size h and h/4 (in half ranges):
    %     the random directions, every continuous factor up and down, and every
    %     mixture part up at the cost of every other part of its group. From
    %     round 11 it also tries every other label of every category. After a
    %     success half of the random directions stay close to the last
    %     successful one, which is what lets the search follow a curved limit.
    %     The best trial wins if it is better: then h doubles, up to 0.2. Two
    %     rounds without a gain halve h. A start stops when h is below 1e-4.
    %     Bounds. Continuous factors are cut off at their bounds. A mixture
    %     blend is cut off part by part; what is then missing from (or above) a
    %     sum of one is shared out in proportion to the room each part has left.
    %     Result. The best of the starts that went on; a later one must win by
    %     1e-9 of the range of the scores over POINTS.
    %   All starts are tried in one call of OBJECTIVE (and one of ConstraintFcn)
    %   per round, because the calls and not the rows cost the time.
    %
    %   Notes:
    %       The result is the best setting found, not a certified optimum. Two
    %       studies on random second-order surfaces counted how far the score
    %       fell short, as a share of its range:
    %         8680 problems, most with a known optimum: 1 to 8 factors,
    %         mixtures, categories, a linear condition; three responses in one
    %         score with 2 and 3 continuous factors. More than 1e-4 in one;
    %         largest 4.7e-4.
    %         3200 problems with limits on two responses: 4 to 7 continuous
    %         factors; three 4-label categories with 1 to 3 continuous factors;
    %         a bounded mixture with a category and 2 continuous factors. More
    %         than 1e-4 in 3; largest 4.6e-4. The reference is a local method
    %         started in every combination of labels.
    %       Both are part of tests/fixtures/make_doe_direct_search_fixture.py
    %       (option --study 200). On 1600 other problems with such limits and 6
    %       or 7 factors two fell short by more than 1e-3 (5.9e-3 and 2.1e-2);
    %       NumStarts=960 found both. So a clearly better setting can be missed,
    %       but rarely.
    %       The random directions come from a stream of their own with a fixed
    %       seed: the same call gives the same answer and no other stream moves.
    %       The declared Levels of a continuous factor do not restrict the
    %       search; its bounds do.
    %
    %   Errors: patworks:doe:NoFeasibleRuns when no row of POINTS is allowed and
    %   has a score. patworks:doe:Constraint when ConstraintFcn is no function
    %   handle or returns another shape. patworks:doe:SearchInput when POINTS or
    %   the output of OBJECTIVE has the wrong shape. patworks:doe:SearchStopped
    %   and patworks:doe:ProgressFcn as in reportStep.
    %
    %   References:
    %       Audet, C. and Dennis, J.E. (2006). Mesh adaptive direct search
    %         algorithms for constrained optimization. SIAM Journal on
    %         Optimization 17, 188-217.
    %
    %   See also niceStep, candidateGrid, patworks.doe.optimizeCandidates
    arguments
        schema (1,1) patworks.doe.FactorSchema
        objective (1,1) {mustBeA(objective, 'function_handle')}
        points (:,:) double {mustBeReal, mustBeFinite}
        options.ConstraintFcn = []
        options.NumStarts (1,1) double {mustBeInteger, mustBePositive} = 480
        options.MaxRounds (1,1) double {mustBeInteger, mustBePositive} = 400
        options.ProgressFcn = []
    end
    stages = struct( ...               % the last stage has no end
        'LastRound', {10, 30, Inf}, ...
        'NumDirections', {25, 100, 100}, ... % random ones per round, each with two steps
        'ChangeLabels', {false, true, true}, ...
        'NumKept', {80, 20, 0});       % starts that go on after the last round
    limits = struct( ...
        'FirstStep', 0.2, ...          % largest step, in half ranges
        'LastStep', 1e-4, ...          % a start stops below this step
        'Spread', 0.3, ...             % scatter around the last successful direction
        'Separation', [1 0.25], ...    % smallest difference of two starts, in half ranges
        'Gain', 1e-12, ...             % smallest gain, as a share of the score range
        'Tie', 1e-9);                  % a later start must win by this share
    numFactors = numel(schema.Names);
    constraint = options.ConstraintFcn;
    if ~isempty(constraint) && ~isa(constraint, 'function_handle')
        error('patworks:doe:Constraint', 'ConstraintFcn must be a function handle.');
    end
    if size(points, 2) ~= numFactors
        error('patworks:doe:SearchInput', ...
            'The starting points need %d columns, one per factor.', numFactors);
    end

    space = searchSpace(schema);
    pointScores = evaluate(schema, objective, constraint, points);
    usable = pointScores > -Inf;
    if ~any(usable)
        error('patworks:doe:NoFeasibleRuns', ...
            'None of the settings tried is allowed; loosen the constraint or widen the bounds.');
    end
    scoreRange = max(pointScores(usable)) - min(pointScores(usable));
    [current, score] = startingPoints(space, points(usable, :), pointScores(usable), ...
        scoreRange, options.NumStarts, limits);

    numStarts = size(current, 1);
    step = repmat(limits.FirstStep, numStarts, 1);
    misses = zeros(numStarts, 1);
    lastMove = zeros(numStarts, numFactors);
    stream = RandStream('mt19937ar', 'Seed', 5489);
    numRounds = 0;
    numEvaluated = size(points, 1);
    stage = 1;
    kept = 1:numStarts;
    active = kept;
    while ~isempty(active) && numRounds < options.MaxRounds
        numRounds = numRounds + 1;
        directions = 2*rand(stream, stages(stage).NumDirections, numFactors) - 1;
        trials = cell(numel(active), 1);
        for k = 1:numel(active)
            start = active(k);
            trials{k} = trialSettings(space, current(start, :), directions, ...
                lastMove(start, :), step(start), limits.Spread, stages(stage).ChangeLabels);
        end
        values = evaluate(schema, objective, constraint, vertcat(trials{:}));
        numEvaluated = numEvaluated + numel(values);
        [best, row] = max(reshape(values, [], numel(active)), [], 1);
        for k = 1:numel(active)
            start = active(k);
            smallestGain = limits.Gain*scoreRange + 8*eps(abs(score(start)));
            if best(k) - score(start) > smallestGain
                next = trials{k}(row(k), :);
                move = (next - current(start, :))./space.Divisor;
                move(space.Categorical) = 0;
                lastMove(start, :) = move/max(max(abs(move)), realmin);
                current(start, :) = next;
                score(start) = best(k);
                step(start) = min(2*step(start), limits.FirstStep);
                misses(start) = 0;
            else
                lastMove(start, :) = 0;
                misses(start) = misses(start) + 1;
                if misses(start) == 2
                    step(start) = step(start)/2;
                    misses(start) = 0;
                end
            end
        end
        if numRounds == stages(stage).LastRound
            order = bestFirst(score(kept), scoreRange);
            kept = sort(kept(order(1:min(stages(stage).NumKept, numel(order)))));
            stage = stage + 1;
        end
        active = kept(step(kept) >= limits.LastStep);
        patworks.doe.internal.reportStep(options.ProgressFcn, struct('Round', numRounds, ...
            'MaxRounds', options.MaxRounds, 'NumEvaluated', numEvaluated));
    end

    winner = kept(1);
    for start = kept(2:end)
        if score(start) > score(winner) + limits.Tie*scoreRange + 8*eps(abs(score(winner)))
            winner = start;
        end
    end
    result = struct('Coded', current(winner, :), ...
        'Setting', physicalTable(schema, current(winner, :)), ...
        'Score', score(winner), 'BestStart', winner, 'StartScores', score, ...
        'Converged', step(winner) < limits.LastStep, ...
        'NumRounds', numRounds, 'NumEvaluated', numEvaluated);
end

function space = searchSpace(schema)
    % Bounds and step units of every factor, the pairs of mixture parts that
    % can be exchanged, and every label of every category.
    numFactors = numel(schema.Names);
    space = struct('Low', -ones(1, numFactors), 'High', ones(1, numFactors), ...
        'Scale', ones(1, numFactors), 'Divisor', ones(1, numFactors), ...
        'Continuous', find(schema.Types == "continuous"), ...
        'Categorical', find(schema.Types == "categorical"));
    mixture = schema.Types == "mixture";
    groupNames = reshape(unique(schema.MixtureGroups(mixture), 'stable'), 1, []);
    numGroups = numel(groupNames);
    space.Groups = cell(1, numGroups);
    ups = cell(numGroups, 1);
    downs = cell(numGroups, 1);
    for g = 1:numGroups
        members = find(schema.MixtureGroups == groupNames(g));
        low = schema.Bounds(members, 1).';
        high = schema.Bounds(members, 2).';
        % The values a part can really take, given the bounds of the others.
        reachLow = max(low, 1 - (sum(high) - high));
        reachHigh = max(reachLow, min(high, 1 - (sum(low) - low)));
        width = max(reachHigh - reachLow);
        if width < 1e-9, width = 0; end          % one blend only: nothing to search
        space.Groups{g} = members;
        space.Low(members) = reachLow;
        space.High(members) = reachHigh;
        space.Scale(members) = width/2;
        if width > 0, space.Divisor(members) = width/2; end
        [down, up] = ndgrid(members, members);
        differ = up ~= down;
        ups{g} = reshape(up(differ), [], 1);
        downs{g} = reshape(down(differ), [], 1);
    end
    factors = cell(numel(space.Categorical), 1);
    codes = cell(numel(space.Categorical), 1);
    for c = 1:numel(space.Categorical)
        numLabels = numel(schema.Levels{space.Categorical(c)});
        factors{c} = repmat(space.Categorical(c), numLabels, 1);
        codes{c} = (1:numLabels).';
    end
    space.PairUp = vertcat(zeros(0, 1), ups{:});
    space.PairDown = vertcat(zeros(0, 1), downs{:});
    space.LabelFactor = vertcat(zeros(0, 1), factors{:});
    space.LabelCode = vertcat(zeros(0, 1), codes{:});
end

function order = bestFirst(score, scoreRange)
    % Scores within 1e-9 of the range count as equal and keep their order, so
    % rounding does not decide between them.
    [~, order] = sort(round((max(score) - score)/max(scoreRange, realmin)*1e9));
end

function [chosen, score] = startingPoints(space, points, score, scoreRange, number, limits)
    % The best points that differ; the first half shared out over the labels.
    order = bestFirst(score, scoreRange);
    points = points(order, :);
    score = score(order);
    % The column of ones makes one combination when there are no categories.
    [~, ~, combination] = unique([ones(size(points, 1), 1), ...
        points(:, space.Categorical)], 'rows');
    used = zeros(max(combination), 1);
    wanted = [ceil(number/2), number];
    quota = [max(floor(wanted(1)/numel(used)), 1), Inf];
    rows = zeros(number, 1);
    count = 0;
    for pass = 1:2
        smallest = repmat(limits.Separation(pass), 1, size(points, 2));
        smallest(space.Categorical) = 0.5;       % another label is always different
        apart = @(row) any(abs(points - points(row, :))./space.Divisor > smallest, 2);
        left = true(size(points, 1), 1);
        for k = 1:count
            left = left & apart(rows(k));
        end
        while count < wanted(pass) && any(left)
            count = count + 1;
            row = find(left, 1);
            rows(count) = row;
            left = left & apart(row);
            used(combination(row)) = used(combination(row)) + 1;
            if used(combination(row)) >= quota(pass)
                left(combination == combination(row)) = false;
            end
        end
    end
    rows = rows(1:count);
    chosen = points(rows, :);
    score = score(rows);
end

function trials = trialSettings(space, x, directions, lastMove, step, spread, changeLabels)
    % Settings to try from X, always the same number of rows.
    if any(lastMove)
        near = 1:floor(size(directions, 1)/2);
        directions(near, :) = lastMove + spread*directions(near, :);
        directions(1, :) = lastMove;
    end
    directions(:, space.Categorical) = 0;
    for g = 1:numel(space.Groups)
        members = space.Groups{g};
        directions(:, members) = directions(:, members) - mean(directions(:, members), 2);
    end
    % No component is longer than the step; shorter ones keep their length.
    directions = directions./max(max(abs(directions), [], 2), 1).*space.Scale;
    unit = eye(numel(x));
    unit = unit(space.Continuous, :);
    moves = [directions; unit; -unit];
    trials = insideBounds(space, x + [step*moves; step/4*moves]);

    pairs = repmat(x, 2*numel(space.PairUp), 1);
    up = [space.PairUp; space.PairUp];
    down = [space.PairDown; space.PairDown];
    if ~isempty(up)
        wanted = repelem([step; step/4], numel(space.PairUp), 1);
        wanted = wanted.*reshape(space.Scale(up), [], 1);
        room = min(reshape(space.High(up) - x(up), [], 1), ...
            reshape(x(down) - space.Low(down), [], 1));
        amount = max(min(wanted, room), 0);
        rows = (1:numel(up)).';
        pairs(sub2ind(size(pairs), rows, up)) = reshape(x(up), [], 1) + amount;
        pairs(sub2ind(size(pairs), rows, down)) = reshape(x(down), [], 1) - amount;
    end

    trials = [trials; pairs];
    if changeLabels && ~isempty(space.LabelFactor)
        rows = (1:numel(space.LabelFactor)).';
        labels = repmat(x, numel(rows), 1);
        labels(sub2ind(size(labels), rows, space.LabelFactor)) = space.LabelCode;
        trials = [trials; labels];
    end
end

function settings = insideBounds(space, settings)
    factors = space.Continuous;
    settings(:, factors) = min(max(settings(:, factors), -1), 1);
    for g = 1:numel(space.Groups)
        members = space.Groups{g};
        low = space.Low(members);
        high = space.High(members);
        values = min(max(settings(:, members), low), high);
        missing = 1 - sum(values, 2);
        room = (missing > 0).*(high - values) + (missing <= 0).*(values - low);
        total = sum(room, 2);
        total(total == 0) = 1;
        values = values + room.*(missing./total);
        settings(:, members) = min(max(values, low), high);
    end
end

function score = evaluate(schema, objective, constraint, coded)
    % Scores of coded settings; -Inf where the constraint is broken.
    numRows = size(coded, 1);
    score = -Inf(numRows, 1);
    if numRows == 0, return; end
    allowed = true(numRows, 1);
    if ~isempty(constraint)
        allowed = constraint(physicalTable(schema, coded));
        if ~islogical(allowed) || ~isequal(size(allowed), [numRows, 1])
            error('patworks:doe:Constraint', ...
                'ConstraintFcn must return one logical value per setting, as a column.');
        end
    end
    if ~any(allowed), return; end
    values = objective(coded(allowed, :));
    if ~isnumeric(values) || ~isreal(values) || ~isequal(size(values), [nnz(allowed), 1]) || ...
            any(values == Inf)
        error('patworks:doe:SearchInput', ...
            'The objective must return one real score below Inf per setting, as a column.');
    end
    values = double(values);
    values(isnan(values)) = -Inf;
    score(allowed) = values;
end

function runs = physicalTable(schema, coded)
    runs = schema.decode(array2table(coded, VariableNames=cellstr(schema.Names)));
end
