function [settings, coded] = startRuns(space, numRuns, runs, options)
    %startRuns - First runs, spread evenly over the region
    %   [SETTINGS, CODED] = startRuns(SPACE, NUMRUNS, RUNS) chooses NUMRUNS
    %   settings that do not depend on any result. SPACE is the output of
    %   searchFactors and RUNS the coded settings of runs that are there already
    %   and stay (one row each; no rows for none). SETTINGS is a table of
    %   physical settings with the factors of SPACE.Factors, CODED the same in
    %   coded units.
    %
    %   Options:
    %       Failed - coded settings of failed runs: none within 2 % of the range
    %                of every factor of one (default none)
    %       Step   - rounding step per factor of SPACE.Schema, from roundingStep
    %                (default []: not rounded)
    %
    %   Method. Without runs, mixture, condition, held factors and restricted
    %   levels: a Latin hypercube with a large smallest distance
    %   (maximinLatinHypercube), every label of a category equally often, and of
    %   100 ways to deal the labels out the one with the largest smallest
    %   distance. Otherwise one setting after the other, each as far as possible
    %   from all runs so far; the first one near the middle of the region. The
    %   distance is measured in shares of the range of the factors, and another
    %   label adds 0.5. When every setting is taken, the one with the fewest runs
    %   is repeated. The answer is the same on every call.
    %
    %   See also searchFactors, searchRuns, maximinLatinHypercube
    arguments
        space (1,1) struct
        numRuns (1,1) double {mustBeInteger, mustBePositive}
        runs (:,:) double
        options.Failed (:,:) double = zeros(0, numel(space.Factors.Names))
        options.Step (1,:) double = zeros(1, 0)
    end
    types = space.Schema.Types;
    isSimple = isempty(runs) && isempty(options.Failed) && isempty(space.Constraint) && ...
        all(space.IsFree) && ~any(types == "mixture") && any(types == "continuous");
    if isSimple
        codes = hypercube(space, numRuns);
    else
        codes = farthestSettings(space, numRuns, runs, options.Failed, options.Step);
    end
    rows = cell(numRuns, 1);
    coded = zeros(numRuns, numel(types));
    for j = 1:numRuns
        [setting, code] = roundedSetting(space, codes(j, :), options.Step);
        rows{j} = space.toRuns(setting);
        coded(j, :) = space.toCoded(code);
    end
    settings = vertcat(rows{:});
end

function codes = hypercube(space, numRuns)
    schema = space.Schema;
    stream = RandStream('mrg32k3a', 'Seed', 1400);
    isNumber = schema.Types == "continuous";
    codes = ones(numRuns, numel(schema.Types));
    codes(:, isNumber) = patworks.doe.internal.maximinLatinHypercube(numRuns, nnz(isNumber), stream);
    categories = find(schema.Types == "categorical");
    if isempty(categories), return; end
    unit = (codes(:, isNumber) + 1)/2;
    numbers = sqrt(sum((reshape(unit, numRuns, 1, []) - reshape(unit, 1, numRuns, [])).^2, 3));
    numbers(1:numRuns+1:end) = Inf;
    closest = -Inf;
    for trial = 1:100
        labels = zeros(numRuns, numel(categories));
        distance = numbers;
        for c = 1:numel(categories)
            count = numel(schema.Levels{categories(c)});
            balanced = mod((0:numRuns-1).', count) + 1;
            labels(:, c) = balanced(randperm(stream, numRuns));
            distance = distance + 0.5*(labels(:, c) ~= labels(:, c).');
        end
        smallest = min(distance, [], 'all');
        if smallest > closest
            closest = smallest;
            codes(:, categories) = labels;
        end
    end
end

function codes = farthestSettings(space, numRuns, runs, failed, step)
    schema = space.Factors;
    pool = space.Sample(1:min(2000, size(space.Sample, 1)), :);
    if size(space.Grid, 1) <= 2000 || isempty(pool)
        pool = [space.Grid; pool];
    end
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, space.toCoded(pool));
    [failedUnit, failedLabels] = patworks.doe.internal.processCoordinates(schema, failed);
    usable = ~patworks.doe.internal.nearRuns(unit, labels, failedUnit, failedLabels, 0.02);
    if ~any(usable)
        error('patworks:doe:NoFeasibleRuns', ...
            'Every setting tried lies next to a failed run; loosen the constraint or widen the bounds.');
    end
    pool = pool(usable, :);
    unit = unit(usable, :);
    labels = labels(usable, :);

    nearest = Inf(size(pool, 1), 1);
    count = zeros(size(pool, 1), 1);
    [runUnit, runLabels] = patworks.doe.internal.processCoordinates(schema, runs);
    for k = 1:size(runs, 1)
        away = distanceFrom(unit, labels, runUnit(k, :), runLabels(k, :));
        nearest = min(nearest, away);
        count = count + (away < 1e-6);
    end
    codes = zeros(numRuns, size(pool, 2));
    for j = 1:numRuns
        if isinf(nearest(1))                     % no run at all: near the middle
            [~, row] = min(sum((unit - mean(unit, 1)).^2, 2));
        else
            [largest, row] = max(nearest);
            if largest < 1e-6, [~, row] = min(count); end
        end
        codes(j, :) = pool(row, :);
        % The run that will be made is the rounded one.
        [~, code] = roundedSetting(space, codes(j, :), step);
        [newUnit, newLabels] = patworks.doe.internal.processCoordinates(schema, space.toCoded(code));
        away = distanceFrom(unit, labels, newUnit, newLabels);
        nearest = min(nearest, away);
        nearest(row) = 0;
        count = count + (away < 1e-6);
        count(row) = max(count(row), 1);
    end
end

function away = distanceFrom(unit, labels, oneUnit, oneLabels)
    away = sqrt(sum((unit - oneUnit).^2, 2)) + 0.5*sum(labels ~= oneLabels, 2);
end

function [setting, code] = roundedSetting(space, code, step)
    % The allowed setting on the steps that is closest to CODE, as a share of
    % the ranges. Without one, or without steps, CODE itself.
    if ~isempty(step)
        unit = patworks.doe.internal.processCoordinates(space.Schema, code);
        closeness = @(codes) -sum((patworks.doe.internal.processCoordinates( ...
            space.Schema, codes) - unit).^2, 2);
        [setting, rounded] = patworks.doe.internal.roundSetting( ...
            space.Schema, code, step, closeness, space.Constraint);
        if ~isempty(setting)
            code = rounded;
            return
        end
    end
    setting = space.Schema.decode(array2table(code, VariableNames=cellstr(space.Schema.Names)));
end
