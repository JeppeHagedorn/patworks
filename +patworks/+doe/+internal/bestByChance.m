function best = bestByChance(fits, goals, space, runs, options)
    %bestByChance - Setting to recommend now, limits kept with a stated chance
    %   BEST = bestByChance(FITS, GOALS, SPACE, RUNS) looks for the setting with
    %   the best expected goal among those at which the true responses keep all
    %   limits with a chance of at least 0.8 (see expectedScore). If there is
    %   none, or if there are only limits, it is the setting with the largest
    %   chance. FITS is the struct array with the fit of every response, GOALS
    %   the output of processGoals, SPACE the whole region (searchFactors without
    %   HOLD) and RUNS the coded settings of the runs, more points to start from.
    %
    %   Options:
    %       LimitChance  - the chance that is asked for (default 0.8)
    %       Failed       - coded settings of failed runs: BEST is not within 2 %
    %                      of the range of every factor of one (default none)
    %       Step         - rounding step per factor of SPACE.Schema, from
    %                      roundingStep (default []: not rounded)
    %       ProgressFcn  - as in searchRuns, with Run and NumRuns 0
    %
    %   BEST is a scalar struct:
    %       Setting      - one-row table of physical settings
    %       Coded        - the same, coded
    %       LimitChance  - chance that the true responses keep all limits; 1
    %                      without limits
    %       NewRunLimitChance - the same for the result of one new run
    %       LimitsMet    - is LimitChance at least the chance asked for? False
    %                      also when a response that never changed breaks a limit
    %       AtBound      - names of the numeric factors at an end of their range
    %                      (row; a part of a mixture at 0 or 1 is not listed)
    %       AtUpperBound - which of them are at the upper end (row)
    %       NumEvaluated - settings scored
    %
    %   Method: directSearch with 20 starts and 45 rounds, from the grid and the
    %   sample of the region and the runs. Rounding cannot lose the chance asked
    %   for if a neighboring setting on the steps has it.
    %
    %   See also expectedScore, searchRuns, stopChance, patworks.doe.findBestSetting
    arguments
        fits (1,:) struct
        goals (1,1) struct
        space (1,1) struct
        runs (:,:) double
        options.LimitChance (1,1) double = 0.8
        options.Failed (:,:) double = zeros(0, numel(space.Factors.Names))
        options.Step (1,:) double = zeros(1, 0)
        options.ProgressFcn {mustBeProgressFcn} = []
    end
    schema = space.Factors;
    [failedUnit, failedLabels] = patworks.doe.internal.processCoordinates(schema, options.Failed);
    objective = @(codes) scoreAt(fits, goals, options.LimitChance, space, codes, ...
        failedUnit, failedLabels);
    [codes, inside] = space.toCodes(runs);
    points = [space.Grid; space.Sample; codes(inside, :)];
    report = [];
    if ~isempty(options.ProgressFcn)
        report = @(info) options.ProgressFcn(struct('Phase', "search", 'Run', 0, ...
            'NumRuns', 0, 'Step', info.Round));
    end
    result = patworks.doe.internal.directSearch(space.Schema, objective, points, ...
        ConstraintFcn=space.Constraint, NumStarts=20, MaxRounds=45, ProgressFcn=report);
    setting = result.Setting;
    chosen = result.Coded;
    numEvaluated = result.NumEvaluated;
    if ~isempty(options.Step)
        [rounded, code, numTried] = patworks.doe.internal.roundSetting(space.Schema, chosen, ...
            options.Step, objective, space.Constraint);
        numEvaluated = numEvaluated + numTried;
        if ~isempty(rounded)
            setting = rounded;
            chosen = code;
        end
    end
    coded = space.toCoded(chosen);
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, coded);
    chance = patworks.doe.internal.limitChance(fits, goals, unit, labels, false);
    [names, isUpper] = atBounds(schema, coded);
    best = struct('Setting', space.toRuns(setting), 'Coded', coded, 'LimitChance', chance, ...
        'NewRunLimitChance', ...
        patworks.doe.internal.limitChance(fits, goals, unit, labels, true), ...
        'LimitsMet', chance >= options.LimitChance && ~any(goals.OutOfReach), ...
        'AtBound', names, 'AtUpperBound', isUpper, 'NumEvaluated', numEvaluated);
end

function score = scoreAt(fits, goals, limitChance, space, codes, failedUnit, failedLabels)
    [unit, labels] = patworks.doe.internal.processCoordinates(space.Factors, space.toCoded(codes));
    score = patworks.doe.internal.expectedScore(fits, goals, limitChance, unit, labels);
    score(patworks.doe.internal.nearRuns(unit, labels, failedUnit, failedLabels, 0.02)) = -Inf;
end

function [names, isUpper] = atBounds(schema, coded)
    % Numeric factors within a thousandth of the range of a bound.
    [atLow, atHigh] = deal(false(1, numel(coded)));
    for k = find(schema.Types ~= "categorical")
        ends = [-1 1];
        if schema.Types(k) == "mixture", ends = schema.Bounds(k, :); end
        slack = 1e-3*diff(ends);
        isPart = schema.Types(k) == "mixture";
        atLow(k) = coded(k) <= ends(1) + slack && ~(isPart && ends(1) <= 0);
        atHigh(k) = coded(k) >= ends(2) - slack && ~(isPart && ends(2) >= 1);
    end
    names = schema.Names(atLow | atHigh);
    isUpper = atHigh(atLow | atHigh);
end

function mustBeProgressFcn(value)
    if ~isempty(value) && ~isa(value, 'function_handle')
        error('patworks:doe:ProgressFcn', 'ProgressFcn must be a function handle.');
    end
end
