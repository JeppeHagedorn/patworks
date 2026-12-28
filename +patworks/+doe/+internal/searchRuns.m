function found = searchRuns(fits, goals, space, runs, numRuns, options)
    %searchRuns - Choose the next runs, one after the other
    %   FOUND = searchRuns(FITS, GOALS, SPACE, RUNS, NUMRUNS) looks for NUMRUNS
    %   settings (1 or more) at which one more run is expected to improve the
    %   goals most. FITS is the struct array with the fit of every response
    %   (GaussianProcessModel.Processes), GOALS the output of processGoals and
    %   SPACE that of searchFactors. RUNS holds the coded settings (codeMadeRuns)
    %   of all runs that keep others away, one row each, repeats allowed: made,
    %   waiting, failed and withdrawn ones, but not skipped ones. Every run with
    %   a result must be among them. A setting that is chosen counts as a run
    %   under way for the next one.
    %
    %   Options:
    %       Best         - coded recommended setting (one row), for Kind and
    %                      Farthest. Must be given
    %       Failed       - coded settings of failed runs: no suggestion within
    %                      2 % of the range of every factor of one (default none)
    %       Step         - rounding step per factor of SPACE.Schema, from
    %                      roundingStep (default []: not rounded)
    %       GapRun       - true: the last run does not follow the results but fills
    %                      the largest gap between all runs, see gapRun. If no
    %                      setting is left for that, it is searched like the others
    %                      (default false)
    %       NumDraws     - draws of the true responses, a multiple of 16
    %                      (default 256)
    %       NumStarts, MaxRounds - of directSearch. Default 10 starts, 20 above
    %                      six factors, and 45 rounds
    %       ProgressFcn  - function called during the search with the struct
    %                      Phase ("search"), Run, NumRuns, Step (round of this
    %                      search). It returns true to stop, see reportStep
    %
    %   FOUND is a scalar struct with one row per run:
    %       Settings     - table of physical settings, the factors of
    %                      SPACE.Factors in order
    %       Coded        - the same, coded
    %       Gain         - expected improvement, see scoreImprovement
    %       Score        - its logarithm as used in the search
    %       LimitChance  - chance that the true responses keep all limits (1
    %                      without limits)
    %       Kind         - "spread": fills the largest gap (GapRun); "repeat": a
    %                      run of RUNS or of this batch has this setting;
    %                      "refine": same labels as Best and within 15 % of the
    %                      range of it in every factor; else "explore"
    %       Farthest     - name of the factor that differs most from Best, as a
    %                      share of its range; another label counts as 1
    %       NumEvaluated - settings scored (one number)
    %
    %   Method: noisy expected improvement (prepareImprovement), made largest by
    %   directSearch. It starts from 1000 settings spread over the region and
    %   from the four runs that expectedScore likes best. In 16 simulated searches
    %   with 2 to 5 factors and a limit or two goals, 400 rounds instead of 45
    %   raised the expected improvement by at most 0.05 %. Rounding costs more,
    %   above all for a target, which only a narrow band of settings reaches.
    %   A repeat promises an improvement of zero. If rounding leads back to a run,
    %   the search is made once more among the settings that are at least one step
    %   away from every run. So a repeat is proposed only when nothing else is
    %   allowed, or when no other setting promises more than about a millionth of
    %   the standard deviation of the results.
    %
    %   Errors: patworks:doe:NoFeasibleRuns when nothing is allowed.
    %   patworks:doe:SearchStopped, patworks:doe:ProgressFcn, see reportStep.
    %
    %   See also searchFactors, processGoals, scoreImprovement, bestByChance, gapRun
    arguments
        fits (1,:) struct
        goals (1,1) struct
        space (1,1) struct
        runs (:,:) double
        numRuns (1,1) double {mustBeInteger, mustBePositive}
        options.Best (1,:) double
        options.Failed (:,:) double = zeros(0, numel(space.Factors.Names))
        options.Step (1,:) double = zeros(1, 0)
        options.GapRun (1,1) logical = false
        options.NumDraws (1,1) double {mustBeInteger, mustBePositive} = 256
        options.NumStarts (1,1) double {mustBeInteger, mustBePositive} = 10
        options.MaxRounds (1,1) double {mustBeInteger, mustBePositive} = 45
        options.ProgressFcn {mustBeProgressFcn} = []
    end
    schema = space.Factors;
    [~, ~, described] = patworks.doe.internal.processCoordinates(schema, runs(1:0, :));
    if described.NumFactors > 6, options.NumStarts = max(options.NumStarts, 20); end
    [failedUnit, failedLabels] = patworks.doe.internal.processCoordinates(schema, options.Failed);
    [bestUnit, bestLabels] = patworks.doe.internal.processCoordinates(schema, options.Best);
    runs = distinct(runs);

    % Where every search starts.
    points = space.Sample;
    if isempty(points), points = space.Grid; end
    points = points(unique(round(linspace(1, size(points, 1), 1000))), :);
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, runs);
    [codes, inside] = space.toCodes(runs);
    liked = patworks.doe.internal.expectedScore(fits, goals, 0.5, unit, labels);
    liked(~inside) = -Inf;
    [~, order] = sort(liked, 'descend');
    order = order(1:min(4, nnz(inside)));
    points = [points; codes(order, :)];

    coded = zeros(numRuns, size(runs, 2));
    settings = cell(numRuns, 1);
    [gain, score] = deal(zeros(numRuns, 1));
    kind = strings(numRuns, 1);
    farthest = strings(numRuns, 1);
    numEvaluated = 0;
    for j = 1:numRuns
        [unit, labels] = patworks.doe.internal.processCoordinates(schema, runs);
        task = patworks.doe.internal.prepareImprovement(fits, goals, unit, labels, options.NumDraws);
        objective = @(codes) scoreAt(task, space, codes, failedUnit, failedLabels);
        report = [];
        if ~isempty(options.ProgressFcn)
            report = @(info) options.ProgressFcn(struct('Phase', "search", 'Run', j, ...
                'NumRuns', numRuns, 'Step', info.Round));
        end
        setting = [];
        if options.GapRun && j == numRuns
            patworks.doe.internal.reportStep(report, struct('Round', 1));
            [setting, values] = patworks.doe.internal.gapRun(space, runs, ...
                Failed=options.Failed, Step=options.Step);
        end
        isGapRun = ~isempty(setting);
        if ~isGapRun
            [chosen, setting, number] = bestAwayFromRuns(space, objective, points, runs, options, report);
            numEvaluated = numEvaluated + number;
            values = space.toCoded(chosen);
            setting = space.toRuns(setting);
        end
        coded(j, :) = values;
        settings{j} = setting;
        [newUnit, newLabels] = patworks.doe.internal.processCoordinates(schema, coded(j, :));
        [score(j), gain(j)] = patworks.doe.internal.scoreImprovement(task, newUnit, newLabels);
        if isGapRun
            kind(j) = "spread";
        elseif patworks.doe.internal.nearRuns(newUnit, newLabels, unit, labels, 1e-6)
            kind(j) = "repeat";
        elseif patworks.doe.internal.nearRuns(newUnit, newLabels, bestUnit, bestLabels, 0.15)
            kind(j) = "refine";
        else
            kind(j) = "explore";
        end
        apart = zeros(1, numel(schema.Names));
        apart(described.UnitFactors) = abs(newUnit - bestUnit);
        apart(described.LabelFactors) = newLabels ~= bestLabels;
        [~, factor] = max(apart);
        farthest(j) = schema.Names(factor);
        runs = distinct([runs; coded(j, :)]);
    end
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, coded);
    found = struct('Settings', vertcat(settings{:}), 'Coded', coded, 'Gain', gain, ...
        'Score', score, 'LimitChance', ...
        patworks.doe.internal.limitChance(fits, goals, unit, labels, false), ...
        'Kind', kind, 'Farthest', farthest, 'NumEvaluated', numEvaluated);
end

function [chosen, setting, numEvaluated] = bestAwayFromRuns(space, objective, points, runs, options, report)
    % As bestRounded. The best setting can lie so close to a run that it is
    % rounded to it. Then the best one that is at least a step away from every
    % run may win.
    [chosen, setting, numEvaluated] = bestRounded(space, objective, points, options, report);
    if isempty(options.Step), return; end
    isTaken = @(codes) withinOneStep(space, options.Step, codes, runs);
    elsewhere = @(codes) scoreUnless(isTaken(codes), objective(codes));
    if ~isTaken(chosen) || ~any(elsewhere(points) > -Inf), return; end
    [other, otherSetting, number] = bestRounded(space, elsewhere, points, options, report);
    numEvaluated = numEvaluated + number;
    if objective(other) > objective(chosen)
        chosen = other;
        setting = otherSetting;
    end
end

function [chosen, setting, numEvaluated] = bestRounded(space, objective, points, options, report)
    % The best setting that directSearch finds, rounded if there are steps. CHOSEN
    % is in the coding of SPACE.Schema.
    result = patworks.doe.internal.directSearch(space.Schema, objective, points, ...
        ConstraintFcn=space.Constraint, NumStarts=options.NumStarts, ...
        MaxRounds=options.MaxRounds, ProgressFcn=report);
    chosen = result.Coded;
    setting = result.Setting;
    numEvaluated = result.NumEvaluated;
    if isempty(options.Step), return; end
    [rounded, code, numTried] = patworks.doe.internal.roundSetting(space.Schema, ...
        chosen, options.Step, objective, space.Constraint);
    numEvaluated = numEvaluated + numTried;
    if ~isempty(rounded)
        setting = rounded;
        chosen = code;
    end
end

function near = withinOneStep(space, step, codes, runs)
    % Settings that differ from a run by less than one step in every factor.
    schema = space.Factors;
    width = 0.5*ones(1, numel(step));                % another label is another setting
    isNumber = schema.Types == "continuous";
    width(isNumber) = 2*step(isNumber)./diff(schema.Bounds(isNumber, :), 1, 2).';
    width(schema.Types == "mixture") = step(schema.Types == "mixture");
    width(isNumber & ~space.IsFree) = 1e-5;          % held, or on declared levels
    values = space.toCoded(codes);
    near = false(size(codes, 1), 1);
    for k = 1:size(runs, 1)
        near = near | all(abs(values - runs(k, :)) < width - 1e-9, 2);
    end
end

function score = scoreUnless(isOut, score)
    score(isOut) = -Inf;
end

function runs = distinct(runs)
    % Each setting once, in the order of the first run with it. Settings that
    % differ in the last digits only would make the covariance singular.
    [~, first] = unique(round(runs*1e7), 'rows', 'stable');
    runs = runs(first, :);
end

function score = scoreAt(task, space, codes, failedUnit, failedLabels)
    [unit, labels] = patworks.doe.internal.processCoordinates(space.Factors, space.toCoded(codes));
    score = patworks.doe.internal.scoreImprovement(task, unit, labels);
    score(patworks.doe.internal.nearRuns(unit, labels, failedUnit, failedLabels, 0.02)) = -Inf;
end

function mustBeProgressFcn(value)
    if ~isempty(value) && ~isa(value, 'function_handle')
        error('patworks:doe:ProgressFcn', 'ProgressFcn must be a function handle.');
    end
end
