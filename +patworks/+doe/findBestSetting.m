function best = findBestSetting(models, options)
    %findBestSetting - Find the factor setting that meets the goals best
    %   BEST = patworks.doe.findBestSetting(MODELS, Goals=G) searches the whole
    %   factor space for the setting at which the fitted responses come closest
    %   to your goals, and rounds it to values you can set. Use it to choose the
    %   next setting to run; then check that setting with new runs and
    %   confirmRuns. optimizeCandidates ranks settings that you list yourself.
    %
    %   Inputs:
    %       MODELS - ResponseSurfaceModel or GaussianProcessModel with one or
    %                more responses, or a cell array of such models with the
    %                same factors. The responses are taken in order: those of the
    %                first model, then those of the second, and so on
    %
    %   Options:
    %       Goals         - required: one per response, or one for all
    %                       "maximize" - as high as possible
    %                       "minimize" - as low as possible
    %                       "target"   - close to its value in Targets
    %                       "limit"    - only keep its Limits
    %                       "none"     - this response plays no part
    %       Limits        - one row [low high] per response; -Inf or Inf where
    %                       there is no limit (default [], no limits)
    %       Targets       - one value per response, read for "target" goals and
    %                       strictly inside the limits (default [])
    %       Importance    - positive weight per response in the desirability
    %                       (default [], all equal)
    %       Require       - what has to stay inside the limits: "prediction"
    %                       (default) or "interval", the whole range of one new
    %                       run
    %       Confidence    - level of the range of a new run (default 0.95)
    %       ConstraintFcn - @(runs) one logical value per row of the table RUNS:
    %                       the settings that can be run (default [], all inside
    %                       the bounds)
    %       Plan          - plan of patworks.doe.design whose stored condition
    %                       counts too (default [], none). With ConstraintFcn as
    %                       well both must hold
    %       Round         - round the setting to Step (default true)
    %       Step          - step per factor, NaN to choose it (default [], the
    %                       largest 1, 2 or 5 times a power of ten that is not
    %                       above one hundredth of the range of the factor)
    %
    %   Result:
    %       Setting         - table with one row: the setting to run
    %       Predicted       - prediction per response at Setting
    %       Lower, Upper    - range of one new run there, for every response by
    %                         itself; NaN when the model has no runs left to
    %                         estimate its scatter, or when all results of the
    %                         response in a GaussianProcessModel are the same
    %       LimitsMet       - per response: is the prediction inside its limits?
    %       RangeInside     - per response: is the whole range of a new run
    %                         inside them? False when there is no range; both
    %                         are true for a response without limits
    %       AllLimitsMet    - all limits are met, in the sense of Require
    %       Desirability    - 0 (a limit is broken, or a goal is not served at
    %                         all) to 1 (every goal is reached); NaN when all
    %                         goals are "limit" or "none", and when the limits
    %                         are met but no response with a goal changes inside
    %                         them, so that no setting is better than another.
    %                         A response with a goal that does not change is left
    %                         out; Scope names it
    %       BestAlone       - for "maximize" and "minimize" the best prediction
    %                         that this response reaches when it is the only
    %                         goal and there are no limits; NaN for the others
    %       ScaleEnds       - [low high] per response between which the
    %                         desirability runs; NaN for a response without a
    %                         scale
    %       Score           - what the search made as large as possible; NaN
    %                         when all settings are equally good for the goals
    %       ScoreMeaning    - in words what Score is; see Notes
    %       ResponseRange   - largest minus smallest prediction in the region
    %       ExactSetting    - the setting before rounding, with one row
    %       Rounded, Step   - whether Setting is rounded, and the steps
    %       NumEvaluated    - settings that were looked at
    %       Goals, Limits, Require, Confidence - as used
    %       Scope           - what the result says and what it does not
    %
    %   Notes:
    %       What it does not promise. The result is a statement about the fitted
    %       model. It is only as good as the model, the prediction at a setting
    %       that was chosen for its prediction tends to be too good, and the
    %       search finds a good setting without a proof that there is no better
    %       one. New runs at the setting are the check.
    %
    %       A best setting usually lies on a limit. With Require="prediction" a
    %       run there misses that limit about every second time, even if the
    %       model is right. RangeInside shows it. Require="interval" keeps the
    %       range of a new run inside the limits instead, at some cost in the
    %       goals. That range holds for each response by itself and not for all
    %       of them together; designSpaceMC gives the joint probability.
    %
    %       Limits come first. While a limit is broken, the search makes the
    %       largest violation as small as possible, each divided by
    %       ResponseRange, and Score is minus that share. If no setting keeps
    %       all limits, this setting is returned with AllLimitsMet=false; it is
    %       not an error. A response that is the same everywhere and outside its
    %       limits cannot be helped: the other limits and the goals then choose
    %       the setting, Scope names the response, and it counts as a share of 1
    %       in Score.
    %
    %       Inside the limits Score is the desirability of Derringer and Suich:
    %       every goal gives a number from 0 to 1 that changes linearly over its
    %       scale, and their geometric mean, weighted by Importance, is made as
    %       large as possible. A scale ends at the limits. Where there is none,
    %       the good end is BestAlone and the poor end the worst prediction in
    %       the region; a target without a limit reaches one ResponseRange to
    %       that side, or to the farthest prediction if that is farther. A
    %       response that is the same everywhere, or a goal out of reach inside
    %       its limits, has no scale and is left out.
    %
    %       If all goals are "limit", the result is the setting deepest inside
    %       the limits: Score is the distance from the prediction to the nearest
    %       limit in standard errors of a new run, or as a share of
    %       ResponseRange when a standard error is not defined. A response that
    %       is the same everywhere is left out of this distance.
    %
    %       With whole plots or random blocks, and with the blocks of a
    %       GaussianProcessModel, a new run lies in a new whole plot and block;
    %       with fixed blocks predictions are for an average block.
    %
    %       Rounding tries the multiples of Step on both sides of the exact
    %       setting in every combination and takes the best. The largest part of
    %       a mixture takes the remainder. If each of them breaks a limit that
    %       the exact setting keeps, it looks one step farther to both sides
    %       (up to seven factors to round), and then returns the exact setting
    %       with Rounded=false. With more than ten factors to round it tries
    %       only the nearest multiples.
    %
    %       The search uses the bounds of a continuous factor and not its
    %       declared Levels, so Setting can lie between them. If only those
    %       levels can be set, list the possible settings in a table and rank
    %       them with optimizeCandidates.
    %
    %       The search is a direct search from several starts with random
    %       directions of a fixed seed: the same call gives the same answer, and
    %       the random numbers of your session do not change. Several settings
    %       can be equally good; then one of them is returned.
    %
    %       With a GaussianProcessModel the search has 40 starts instead of
    %       480, because its predictions take longer. For the goal "target" such
    %       a model often has many settings whose prediction is exactly on
    %       target, of which only those near the runs are well known; this
    %       function does not tell them apart.
    %
    %   Errors: patworks:doe:GoalSettings when goals, limits, targets, importance
    %   or steps do not fit the responses, patworks:doe:NoFeasibleRuns when
    %   ConstraintFcn or Plan allows none of the settings tried,
    %   patworks:doe:SchemaMismatch when Plan has other factors than the model.
    %
    %   References:
    %       Derringer, G. and Suich, R. (1980). Simultaneous optimization of
    %         several response variables. J. Qual. Technol. 12, 214-219.
    %       Derringer, G. (1994). A balancing act: optimizing a product's
    %         properties. Quality Progress 27(6), 51-58 (importance).
    %       Audet, C. and Dennis, J.E. (2006). Mesh adaptive direct search
    %         algorithms for constrained optimization. SIAM J. Optim. 17,
    %         188-217.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       noise = 0.3*sin(3*(1:height(runs)).');
    %       yield = 60 + 0.3*runs.Temperature - 2*runs.pH + noise;
    %       impurity = 0.02*runs.Temperature + 0.1*runs.pH + 0.1*noise;
    %       model = patworks.doe.fitResponseSurface(factors, runs, [yield impurity]);
    %       best = patworks.doe.findBestSetting(model, Goals=["maximize","limit"], ...
    %           Limits=[-Inf Inf; -Inf 1.5]);
    %       best.Setting
    %       table(best.Predicted.', best.Lower.', best.Upper.', best.RangeInside.', ...
    %           VariableNames=["Predicted","Lower","Upper","RangeInside"])
    %       best.Scope
    %
    %   See also goalRegion, confirmRuns, optimizeCandidates, designSpaceMC
    arguments
        models
        options.Goals = []
        options.Limits = []
        options.Targets = []
        options.Importance = []
        options.Require {mustBeTextScalar, mustBeMember(options.Require, ...
            ["prediction", "interval"])} = "prediction"
        options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
            mustBeGreaterThan(options.Confidence, 0), mustBeLessThan(options.Confidence, 1)} = 0.95
        options.ConstraintFcn = []
        options.Plan = []
        options.Round (1,1) logical = true
        options.Step = []
    end
    fitted = patworks.doe.internal.responseModels(models, options.Confidence);
    schema = fitted.Schema;
    goals = patworks.doe.internal.goalSettings(options, fitted.NumResponses);
    goals.Interval = string(options.Require) == "interval";
    if goals.Interval && ~all(fitted.HasRange(goals.Limited))
        error('patworks:doe:GoalSettings', ...
            ['The range of a new run is not defined for response %d: the model has no runs ' ...
            'left to judge its scatter, or all results of this response are the same. Use ' ...
            'Require="prediction", or add runs.'], find(goals.Limited & ~fitted.HasRange, 1));
    end
    step = patworks.doe.internal.roundingStep(schema, options.Step);
    constraint = patworks.doe.internal.planConstraint(options.Plan, options.ConstraintFcn, schema);
    numStarts = 480;
    if fitted.IsProcess, numStarts = 40; end     % its predictions take much longer

    % Where the search may start: a grid, an even sample, and the runs.
    region = patworks.doe.internal.regionPoints(schema, constraint);
    points = [region.Grid; region.Sample; runsOfTheFits(fitted, constraint)];
    if isempty(points)
        error('patworks:doe:NoFeasibleRuns', ...
            'None of the settings tried is allowed; loosen the constraint or widen the bounds.');
    end
    predicted = patworks.doe.internal.predictResponses(fitted, points);
    worst = min(predicted, [], 1);
    top = max(predicted, [], 1);
    goals.Range = top - worst;
    goals.Range(goals.Range <= 1e-10*fitted.Magnitude) = 0;      % the same everywhere

    numEvaluated = size(points, 1);
    bestAlone = NaN(1, fitted.NumResponses);
    ends = zeros(0, size(points, 2));
    for k = find(ismember(goals.Kind, ["maximize", "minimize"]))
        direction = 1;
        if goals.Kind(k) == "minimize", direction = -1; end
        found = patworks.doe.internal.directSearch(schema, ...
            @(coded) direction*oneResponse(fitted, coded, k), points, ...
            ConstraintFcn=constraint, NumStarts=numStarts);
        bestAlone(k) = direction*found.Score;
        ends = [ends; found.Coded]; %#ok<AGROW> one row per goal
        numEvaluated = numEvaluated + found.NumEvaluated;
    end
    goals = patworks.doe.internal.goalScales(goals, bestAlone, worst, top);
    goals.OutOfReach = limitsOutOfReach(fitted, goals, points, predicted);
    goals.Decide = any(goals.Rated);
    if ~goals.HasGoal
        [~, ~, ~, deviation] = patworks.doe.internal.predictResponses(fitted, points);
        varied = goals.Limited & goals.Range > 0;
        goals.Decide = any(varied);
        goals.InErrors = all(min(deviation(:, varied), [], 1) > 1e-10*fitted.Magnitude(varied)) && ...
            ~any(isnan(deviation(:, varied)), 'all');
    end

    % The search keeps the limits a little more strictly than the result is
    % judged, so that the last digit of a prediction cannot undo what it found.
    found = patworks.doe.internal.directSearch(schema, ...
        @(coded) patworks.doe.internal.goalScore(fitted, goals, coded, 1), ...
        [points; ends], ConstraintFcn=constraint, NumStarts=numStarts);
    numEvaluated = numEvaluated + found.NumEvaluated;
    setting = found.Setting;
    coded = found.Coded;
    isRounded = false;
    if options.Round
        [~, kept] = patworks.doe.internal.goalScore(fitted, goals, coded, 2);
        [roundRow, roundCoded, numTried] = patworks.doe.internal.roundSetting(schema, ...
            coded, step, @(trials) scoreIfKept(fitted, goals, trials, kept), constraint);
        numEvaluated = numEvaluated + numTried;
        if ~isempty(roundRow)
            setting = roundRow;
            coded = roundCoded;
            isRounded = true;
        end
    end

    % The search left out the limits that no setting keeps; the result does not.
    judged = goals;
    judged.OutOfReach(:) = false;
    [score, ~, desirability] = patworks.doe.internal.goalScore(fitted, judged, coded, 4);
    [predicted, lower, upper] = publicPrediction(fitted, setting);
    tolerance = 4*fitted.Tolerance;
    limitsMet = patworks.doe.internal.limitViolation( ...
        predicted, predicted, goals.Limits, tolerance) <= 0;
    rangeInside = patworks.doe.internal.limitViolation( ...
        lower, upper, goals.Limits, tolerance) <= 0;
    kept = limitsMet;
    if goals.Interval, kept = rangeInside; end
    allMet = all(kept);
    if allMet && ~goals.Decide, score = NaN; end
    best = struct('Setting', setting, 'Predicted', predicted, ...
        'Lower', lower, 'Upper', upper, 'LimitsMet', limitsMet, ...
        'RangeInside', rangeInside, 'AllLimitsMet', allMet, ...
        'Desirability', desirability, 'BestAlone', bestAlone, 'ScaleEnds', goals.Ends, ...
        'Score', score, 'ScoreMeaning', scoreMeaning(goals, allMet), ...
        'ResponseRange', goals.Range, 'ExactSetting', found.Setting, ...
        'Rounded', isRounded, 'Step', step, 'NumEvaluated', numEvaluated, ...
        'Goals', goals.Kind, 'Limits', goals.Limits, 'Require', string(options.Require), ...
        'Confidence', fitted.Confidence, ...
        'Scope', scopeOf(goals, kept, all(rangeInside), ...
        all(fitted.HasRange(goals.Kind ~= "none"))));
end

function lost = limitsOutOfReach(fitted, goals, points, predicted)
    % Responses that are the same everywhere and break a limit at every point.
    % Their violation would hide the other limits and the goals in the search.
    low = predicted;
    high = predicted;
    if goals.Interval
        [~, low, high] = patworks.doe.internal.predictResponses(fitted, points);
    end
    violation = patworks.doe.internal.limitViolation(low, high, goals.Limits, fitted.Tolerance);
    lost = goals.Range == 0 & all(violation > 0, 1);
end

function score = scoreIfKept(fitted, goals, coded, needed)
    % As goalScore, but a setting that loses one of the limits NEEDED is out.
    [score, kept] = patworks.doe.internal.goalScore(fitted, goals, coded, 2);
    score(any(needed & ~kept, 2)) = -Inf;
end

function values = oneResponse(fitted, coded, k)
    values = patworks.doe.internal.predictResponses(fitted, coded);
    values = values(:, k);
end

function coded = runsOfTheFits(fitted, constraint)
    % The runs of the experiment are settings that are known to work.
    schema = fitted.Schema;
    coded = cell(numel(fitted.Models), 1);
    for k = 1:numel(fitted.Models)
        runs = fitted.Models{k}.Runs;            % [] in models saved by 1.2.0
        coded{k} = zeros(0, numel(schema.Names));
        if ~isempty(fitted.Parts(k).Processes)
            % Runs that were made just outside the bounds are no settings to start from.
            [codes, inside] = patworks.doe.internal.codeMadeRuns(schema, runs);
            inside(inside) = patworks.doe.internal.feasibleRuns(constraint, runs(inside, :));
            coded{k} = codes(inside, :);
            continue
        end
        if istable(runs) && ~isempty(runs)
            runs = runs(patworks.doe.internal.feasibleRuns(constraint, runs), :);
            coded{k} = table2array(schema.encode(runs));
        end
    end
    coded = unique(vertcat(coded{:}), 'rows', 'stable');
end

function [predicted, lower, upper] = publicPrediction(fitted, setting)
    % What the predict method of the models returns for the setting, to the last bit.
    number = numel(fitted.Models);
    [predicted, lower, upper] = deal(cell(1, number));
    for k = 1:number
        [predicted{k}, lower{k}, upper{k}] = fitted.Models{k}.predict(setting, ...
            Interval="prediction", Confidence=fitted.Confidence);
    end
    predicted = [predicted{:}];
    lower = [lower{:}];
    upper = [upper{:}];
end

function text = scoreMeaning(goals, allMet)
    if ~allMet
        text = "minus the largest violation of a limit, as a share of the range of that response";
    elseif ~goals.Decide
        text = "none: all settings that keep the limits are equally good for the goals";
    elseif any(leftOut(goals))
        text = "desirability of the goals that depend on the setting, from 0 (worst) to 1 (all reached)";
    elseif goals.HasGoal
        text = "desirability, from 0 (worst) to 1 (every goal reached)";
    elseif goals.InErrors
        text = "distance to the nearest limit, in standard errors of a new run";
    else
        text = "distance to the nearest limit, as a share of the range of that response";
    end
end

function left = leftOut(goals)
    % Responses with a goal that the desirability cannot rate.
    left = ismember(goals.Kind, ["maximize", "minimize", "target"]) & ~goals.Rated;
end

function text = scopeOf(goals, kept, allInside, rangeKnown)
    % KEPT: per response, are its limits kept in the sense of Require?
    lost = goals.OutOfReach & ~kept;
    if any(lost)
        text = "None of the settings tried keeps the limits of response " + ...
            strjoin(string(find(lost)), " and ") + ", whose prediction is the same everywhere.";
        if ~all(kept | lost)
            text = text + " No setting was found that meets the other limits; this one " + ...
                "misses them least.";
        elseif goals.Decide
            text = text + " The other limits and the goals decided the setting.";
        else
            text = text + " The setting does not matter for the goals.";
        end
        return
    end
    if ~all(kept)
        text = "No setting was found that meets every limit; this one misses them least. " + ...
            "The search used the fitted model and does not prove that none exists.";
        return
    end
    if goals.Decide
        text = "Best setting found by a search of the fitted model; confirm it with new runs.";
        if any(leftOut(goals))
            text = text + " The desirability leaves out response " + ...
                strjoin(string(find(leftOut(goals))), " and ") + ...
                ", which does not change inside its limits.";
        end
    elseif goals.HasGoal
        text = "No response with a goal changes inside its limits, so the setting does not " + ...
            "matter for the goals. This is one of the settings that keep all limits.";
    else
        text = "No response with a limit changes over the region, so every setting tried is " + ...
            "equally far inside the limits. This is one of them.";
    end
    if ~rangeKnown
        text = text + " The model has no runs left to judge its scatter, or all results of a " + ...
            "response are the same, so how far a new run may fall from the prediction " + ...
            "is not known.";
    elseif ~allInside
        text = text + " A new run there can miss a limit: its range crosses at least one.";
    end
end
