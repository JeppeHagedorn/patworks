function [chance, info] = stopChance(fits, goals, space, best, runs, gain, options)
    %stopChance - Chance that nothing is better than the recommended setting
    %   CHANCE = stopChance(FITS, GOALS, SPACE, BEST, RUNS, GAIN) is the chance,
    %   according to the model, that no setting is better than BEST by more than
    %   GAIN. FITS is the struct array with the fit of every response, GOALS the
    %   output of processGoals, SPACE the whole region (searchFactors without
    %   HOLD), BEST the coded recommended setting (one row) and RUNS the coded
    %   settings of the runs. GAIN holds one number per response, in response
    %   units; only those of responses with a goal are used and must be numbers.
    %
    %   Options:
    %       Failed   - coded settings of failed runs; settings within 2 % of one
    %                  do not count (default none)
    %       NumDraws - number of draws (default 256)
    %
    %   [CHANCE, INFO] = stopChance(...) also returns a struct with NumSettings
    %   (settings compared), NumDraws and NumKept (draws in which BEST keeps all
    %   limits).
    %
    %   Method: the true responses are drawn 256 times at up to about 1000
    %   settings together: BEST, the runs, 100 settings around BEST, and those
    %   with the highest mean plus two standard deviations, 400 from a sample of
    %   1000 and 400 from the whole sample of the region. CHANCE is the share of
    %   draws without a setting that keeps all limits and is better than BEST by
    %   more than GAIN, among the draws in which BEST keeps all limits. With
    %   limits the settings chosen by their height must keep them with a chance
    %   of at least 0.02, and the 100 with the highest chance join.
    %   With several goals a setting is better when its desirability is higher
    %   and at least one response with a goal improves by more than its GAIN.
    %
    %   CHANCE is NaN when BEST keeps the limits in fewer than a tenth of the
    %   draws, and with limits only, where nothing is better or worse.
    %
    %   What it does not promise: it is the judgement of the model. A peak that
    %   no run has come near is not seen. The chance that BEST itself keeps the
    %   limits is not in it; see bestByChance.
    %
    %   See also bestByChance, processDraws, scoreOfDraws
    arguments
        fits (1,:) struct
        goals (1,1) struct
        space (1,1) struct
        best (1,:) double
        runs (:,:) double
        gain (1,:) double
        options.Failed (:,:) double = zeros(0, numel(space.Factors.Names))
        options.NumDraws (1,1) double {mustBeInteger, mustBePositive} = 256
    end
    numDraws = options.NumDraws;
    if ~goals.HasGoal
        chance = NaN;
        info = struct('NumSettings', 0, 'NumDraws', numDraws, 'NumKept', NaN);
        return
    end
    coded = settingsToCompare(fits, goals, space, best, runs, options.Failed);
    [unit, labels] = patworks.doe.internal.processCoordinates(space.Factors, coded);
    number = size(coded, 1);
    values = cell(1, numel(fits));
    better = false(numDraws, number);
    kept = true(numDraws, number);
    for k = 1:numel(fits)
        if goals.Kind(k) == "none"
            values{k} = zeros(numDraws, number);
            continue
        end
        values{k} = patworks.doe.internal.processDraws(fits(k), unit, labels, numDraws, 100 + k);
        if goals.Limited(k) && ~fits(k).IsConstant
            kept = kept & values{k} >= goals.Limits(k, 1) & values{k} <= goals.Limits(k, 2);
        end
        if goals.Kind(k) ~= "limit"
            value = patworks.doe.internal.goalValue(goals, k, values{k});
            better = better | value - value(:, 1) > gain(k);
        end
    end
    if goals.Main == 0
        score = patworks.doe.internal.scoreOfDraws(goals, values);
        better = better & score > score(:, 1);
    end
    counts = kept(:, 1);
    improved = any(better(counts, :) & kept(counts, :), 2);
    chance = NaN;
    if nnz(counts) >= 0.1*numDraws, chance = 1 - mean(improved); end
    info = struct('NumSettings', number, 'NumDraws', numDraws, 'NumKept', nnz(counts));
end

function coded = settingsToCompare(fits, goals, space, best, runs, failed)
    % Coded settings, BEST first and each once.
    schema = space.Factors;
    [codes, inside] = space.toCodes(runs);
    runs = codes(inside, :);
    sample = space.Sample;
    if isempty(sample), sample = space.Grid; end
    bestCodes = space.toCodes(best);

    % Settings around BEST: a step from it towards 100 settings of the region
    % keeps bounds and mixture sums. The largest change is 0 to 14 % of the range.
    away = sample(unique(round(linspace(1, size(sample, 1), 100))), :);
    isLabel = space.Schema.Types == "categorical";
    away(:, isLabel) = repmat(bestCodes(isLabel), size(away, 1), 1);
    from = patworks.doe.internal.processCoordinates(schema, best);
    to = patworks.doe.internal.processCoordinates(schema, space.toCoded(away));
    largest = max([abs(to - from), zeros(size(away, 1), 1)], [], 2);
    wanted = 0.14*((1:size(away, 1)).' - 0.5)/size(away, 1);
    near = bestCodes + min(wanted./max(largest, realmin), 1).*(away - bestCodes);

    % The most promising settings of the region.
    number = size(sample, 1);
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, space.toCoded(sample));
    height = promise(fits, goals, unit, labels);
    first = unique(round(linspace(1, number, 1000)));
    few = first(highest(height(first), 400));
    many = highest(height, 400);
    if any(goals.Limited & ~[fits.IsConstant])
        chance = patworks.doe.internal.limitChance(fits, goals, unit, labels, false);
        height(chance < 0.02) = -Inf;
        few = first(highest(height(first), 400));
        many = [highest(height, 400); highest(chance, 100)];
    end
    rows = unique([few(:); many]);
    codes = [runs; near; sample(rows, :)];
    if ~isempty(space.Constraint)
        codes = codes(patworks.doe.internal.feasibleRuns(space.Constraint, ...
            space.Schema.decode(array2table(codes, ...
            VariableNames=cellstr(space.Schema.Names)))), :);
    end
    coded = [best; space.toCoded(codes)];
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, coded);
    [failedUnit, failedLabels] = patworks.doe.internal.processCoordinates(schema, failed);
    tooNear = patworks.doe.internal.nearRuns(unit, labels, failedUnit, failedLabels, 0.02);
    tooNear(1) = false;
    coded = coded(~tooNear, :);
    [~, once] = unique(round(coded*1e7), 'rows', 'stable');
    coded = coded(once, :);
end

function height = promise(fits, goals, unit, labels)
    % Score of what a response could reach: two standard deviations better.
    number = size(unit, 1);
    values = zeros(number, numel(fits));
    for k = find(ismember(goals.Kind, ["maximize", "minimize", "target"]))
        [average, deviation] = patworks.doe.internal.processPrediction(fits(k), unit, labels, 0);
        if fits(k).IsConstant, deviation = zeros(number, 1); end
        switch goals.Kind(k)
            case "maximize"
                values(:, k) = average + 2*deviation;
            case "minimize"
                values(:, k) = average - 2*deviation;
            otherwise
                % With one goal the height goes on growing once the target is in reach.
                apart = abs(average - goals.Targets(k)) - 2*deviation;
                if goals.Main > 0
                    height = -apart;
                    return
                end
                values(:, k) = goals.Targets(k) + max(apart, 0).*sign(average - goals.Targets(k));
        end
    end
    if goals.Main > 0
        height = patworks.doe.internal.goalValue(goals, goals.Main, values(:, goals.Main));
        return
    end
    free = goals;
    free.Limits = repmat([-Inf Inf], numel(fits), 1);
    height = patworks.doe.internal.scoreOfValues(free, values, values, values, [], ...
        zeros(1, numel(fits)));
end

function rows = highest(height, number)
    % Rows of the largest values, those of -Inf left out.
    [sorted, order] = sort(height, 'descend');
    rows = order(1:min(number, nnz(sorted > -Inf)));
    rows = rows(:);
end
