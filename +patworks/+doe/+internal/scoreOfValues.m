function [score, kept, desirability] = scoreOfValues(goals, predicted, low, high, deviation, tolerance)
    %scoreOfValues - Score of response values for goals and limits
    %   [SCORE, KEPT, DESIRABILITY] = scoreOfValues(GOALS, PREDICTED, LOW, HIGH,
    %   DEVIATION, TOLERANCE) scores the values PREDICTED, one row per setting
    %   and one column per response. They can be predictions or values drawn from
    %   a model. GOALS is described in goalSettings; all its fields are used.
    %   LOW and HIGH are what has to stay inside the limits: PREDICTED again, or
    %   the range of a new run. DEVIATION is the standard error of a new run,
    %   used only with GOALS.InErrors ([] otherwise). TOLERANCE (1-by-responses)
    %   is what a limit may be broken by because of rounding.
    %
    %   SCORE is larger for a better setting. Where a limit is broken it is minus
    %   the largest violation, as a share of GOALS.Range. The limits in
    %   GOALS.OutOfReach do not count in it. Where all limits are kept it is the
    %   desirability of the goals or, with limits only, the distance to the
    %   nearest limit.
    %   KEPT tells per setting and response whether the limits are kept.
    %   DESIRABILITY is 0 where a limit is broken and NaN when no goal can be
    %   rated.
    %
    %   See also goalScore, goalScales, limitViolation, patworks.doe.desirability
    violation = patworks.doe.internal.limitViolation(low, high, goals.Limits, tolerance);
    kept = violation <= 0;
    share = violation./goals.Range;
    share(:, goals.Range == 0) = 1;
    share(kept) = 0;
    share(:, goals.OutOfReach) = 0;
    largest = max(share, [], 2);

    if goals.HasGoal
        score = ones(size(predicted, 1), 1);
        desirability = NaN(size(predicted, 1), 1);
        rated = goals.Rated;
        if any(rated)
            score = patworks.doe.desirability(predicted(:, rated), Goals=goals.Kind(rated), ...
                Bounds=goals.Ends(rated, :), Targets=goals.Targets(rated), ...
                Importance=goals.Importance(rated));
            desirability = score;
        end
        desirability(largest > 0) = 0;
    else
        varied = goals.Limited & goals.Range > 0;
        distance = min(predicted - goals.Limits(:, 1).', goals.Limits(:, 2).' - predicted);
        if goals.InErrors
            distance = distance(:, varied)./deviation(:, varied);
        else
            distance = distance(:, varied)./goals.Range(varied);
        end
        score = min([distance, Inf(size(predicted, 1), 1)], [], 2);
        score(isinf(score)) = 0;                 % no limited response varies
        desirability = NaN(size(predicted, 1), 1);
    end
    score(largest > 0) = -largest(largest > 0);
end
