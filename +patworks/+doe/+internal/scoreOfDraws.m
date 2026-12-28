function score = scoreOfDraws(goals, values)
    %scoreOfDraws - Score of true response values for the search of the next run
    %   SCORE = scoreOfDraws(GOALS, VALUES) scores response values, for example
    %   drawn from the model. VALUES is a cell with one array per response, all of
    %   the same size, and SCORE an array of this size. GOALS is the output of
    %   processGoals. Larger is better:
    %       one response with a goal - goalValue less GOALS.Floor, divided by
    %                                  GOALS.Scale. With a limit it is not below 0
    %       several                  - desirability, see scoreOfValues
    %       limits only              - distance to the nearest limit as a share of
    %                                  GOALS.Range
    %   Where a limit is broken, the score is minus the largest violation as a
    %   share of GOALS.Range. Limits in GOALS.OutOfReach do not count.
    %
    %   See also processGoals, scoreImprovement, stopChance, scoreOfValues
    shape = size(values{1});
    if goals.Main == 0 && goals.HasGoal
        rows = zeros(numel(values{1}), numel(values));
        for k = 1:numel(values), rows(:, k) = values{k}(:); end
        score = reshape(patworks.doe.internal.scoreOfValues(goals, rows, rows, rows, [], ...
            zeros(1, numel(values))), shape);
        return
    end

    % Distance to the nearest limit, negative where one is broken.
    counted = goals.Limited & ~goals.OutOfReach & goals.Range > 0;
    distance = Inf(shape);
    for k = find(counted)
        distance = min(distance, min(values{k} - goals.Limits(k, 1), ...
            goals.Limits(k, 2) - values{k})/goals.Range(k));
    end
    if goals.Main == 0
        score = distance;
        score(isinf(score)) = 0;                 % no limited response varies
        return
    end
    score = (patworks.doe.internal.goalValue(goals, goals.Main, values{goals.Main}) - ...
        goals.Floor)/goals.Scale;
    if any(counted)
        score = max(score, 0);
        broken = distance < 0;
        score(broken) = distance(broken);
    end
end
