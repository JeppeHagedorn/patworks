function progress = runProgress(runIDs, roundNumber, runOrder, y, goals)
    %runProgress - What the runs have reached so far, by their results alone
    %   PROGRESS = runProgress(RUNIDS, ROUNDNUMBER, RUNORDER, Y, GOALS) lists the
    %   runs that have a result, in the order in which they were made: by round,
    %   then by RUNORDER. All inputs have one row per run. Y has one column per
    %   response, NaN where there is no result; leave out (NaN) the results of
    %   failed and withdrawn runs. GOALS is the output of goalSettings. No model
    %   is needed.
    %
    %   PROGRESS is a table:
    %       RunID, RoundNumber
    %       LimitsMet - all responses with a limit were measured and keep it
    %       BestSoFar - best result up to this run among the runs with LimitsMet,
    %                   NaN before there is one. With one goal it is the value of
    %                   this response (the one closest to a target), with several
    %                   the desirability on the scale of all results of the table,
    %                   with limits only the distance to the nearest limit as a
    %                   share of the range of the results
    %   A single high result can be luck: BestSoFar is no estimate of the true
    %   response, and the recommended setting can be another one.
    %
    %   See also goalSettings, bestByChance, scoreOfValues
    used = goals.Kind ~= "none";
    [~, order] = sortrows([roundNumber(:), runOrder(:)]);
    order = order(any(~isnan(y(order, used)), 2));
    y = y(order, :);
    limits = goals.Limits;
    limitsMet = all(~goals.Limited | (y >= limits(:, 1).' & y <= limits(:, 2).'), 2);

    smallest = min(y, [], 1);
    largest = max(y, [], 1);
    withGoal = find(ismember(goals.Kind, ["maximize", "minimize", "target"]));
    needed = withGoal;
    if isempty(withGoal), needed = find(goals.Limited); end
    usable = find(limitsMet & all(~isnan(y(:, needed)), 2));
    value = NaN(numel(order), 1);
    if isscalar(withGoal)
        value(usable) = patworks.doe.internal.goalValue(goals, withGoal, y(usable, withGoal));
    elseif ~isempty(usable)
        goals.Range = max(largest - smallest, 0);
        goals.Range(isnan(goals.Range)) = 0;
        bestAlone = largest;
        bestAlone(goals.Kind == "minimize") = smallest(goals.Kind == "minimize");
        goals = patworks.doe.internal.goalScales(goals, bestAlone, smallest, largest);
        rows = y(usable, :);
        rows(:, ~used) = 0;
        value(usable) = patworks.doe.internal.scoreOfValues(goals, rows, rows, rows, [], ...
            zeros(1, size(y, 2)));
    end

    bestSoFar = NaN(numel(order), 1);
    best = 0;                                    % row of the best run so far
    for row = 1:numel(order)
        if ~isnan(value(row)) && (best == 0 || value(row) > value(best)), best = row; end
        if best == 0, continue; end
        bestSoFar(row) = value(best);
        if isscalar(withGoal), bestSoFar(row) = y(best, withGoal); end
    end
    progress = table(reshape(string(runIDs(order)), [], 1), reshape(roundNumber(order), [], 1), ...
        limitsMet, bestSoFar, VariableNames=["RunID", "RoundNumber", "LimitsMet", "BestSoFar"]);
end
