function goals = processGoals(fits, goals, space, runs)
    %processGoals - Fill in what a search with the smooth model needs of the goals
    %   GOALS = processGoals(FITS, GOALS, SPACE, RUNS) completes GOALS, the
    %   output of goalSettings, from the fits of all responses (FITS, see
    %   fitProcess). SPACE is the whole region (searchFactors without HOLD) and
    %   RUNS the coded settings of the runs (one row each). Call it once per
    %   suggestion; the scores of all runs of a batch then have the same scale.
    %
    %   Fields that are filled:
    %       Range      - largest minus smallest predicted mean over the region
    %                    and the runs, at least a tenth of the standard deviation
    %                    of the results; 0 for a response that was the same in
    %                    all runs
    %       OutOfReach - true for such a response when it breaks its limits
    %       Ends, Rated - for two or more goals: scales of the desirability, as
    %                    in findBestSetting. The best values come from a search
    %                    each. NaN and false otherwise
    %       Decide     - does any response with a goal vary?
    %   and the new fields
    %       Main       - number of the only response with a goal, 0 when there
    %                    are several or none
    %       Lowest     - smallest goalValue of the predicted means of Main
    %       Scale      - standard deviation of the results of Main; 1 without
    %       Floor      - 0; scoreImprovement sets it when there are limits
    %       NumEvaluated - settings looked at
    %
    %   See also goalSettings, goalScales, scoreOfDraws, bestByChance
    points = [space.toCoded(space.Grid); space.toCoded(space.Sample); runs];
    predicted = meansAt(fits, space, points);
    worst = min(predicted, [], 1);
    top = max(predicted, [], 1);
    isConstant = [fits.IsConstant];
    goals.Range = max(top - worst, 0.1*[fits.Scale]);
    goals.Range(isConstant) = 0;
    goals.OutOfReach = isConstant & patworks.doe.internal.limitViolation( ...
        worst, top, goals.Limits, 1e-12*abs(worst)) > 0;
    withGoal = find(ismember(goals.Kind, ["maximize", "minimize", "target"]));
    goals.Main = 0;
    goals.Lowest = 0;
    goals.Scale = 1;
    goals.Floor = 0;
    goals.NumEvaluated = size(points, 1);
    if isscalar(withGoal)
        goals.Main = withGoal;
        goals.Decide = ~isConstant(withGoal);
        goals.Lowest = min(patworks.doe.internal.goalValue(goals, withGoal, predicted(:, withGoal)));
        if goals.Decide, goals.Scale = fits(withGoal).Scale; end
        return
    end

    bestAlone = NaN(1, numel(fits));
    for k = withGoal(goals.Kind(withGoal) ~= "target")
        if isConstant(k)
            bestAlone(k) = top(k);
            continue
        end
        found = patworks.doe.internal.directSearch(space.Schema, ...
            @(codes) patworks.doe.internal.goalValue(goals, k, ...
            meansAt(fits(k), space, space.toCoded(codes))), [space.Grid; space.Sample], ...
            ConstraintFcn=space.Constraint, NumStarts=20, MaxRounds=45);
        bestAlone(k) = found.Score;
        if goals.Kind(k) == "minimize", bestAlone(k) = -bestAlone(k); end
        goals.NumEvaluated = goals.NumEvaluated + found.NumEvaluated;
    end
    goals = patworks.doe.internal.goalScales(goals, bestAlone, worst, top);
    goals.Decide = any(goals.Rated) || (~goals.HasGoal && any(goals.Limited & ~isConstant));
end

function average = meansAt(fits, space, coded)
    [unit, labels] = patworks.doe.internal.processCoordinates(space.Factors, coded);
    average = patworks.doe.internal.processPrediction(fits, unit, labels, 0);
end
