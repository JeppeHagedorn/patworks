function [score, kept, desirability] = goalScore(fitted, goals, coded, strictness)
    %goalScore - How well the predictions at coded settings serve the goals
    %   [SCORE, KEPT, DESIRABILITY] = goalScore(FITTED, GOALS, CODED,
    %   STRICTNESS) predicts all responses of FITTED (see responseModels) at the
    %   settings CODED, one row each in the coding of FactorSchema.encode, and
    %   returns their score. See scoreOfValues for the outputs and for GOALS. A
    %   limit counts as kept when it is broken by no more than STRICTNESS times
    %   the rounding tolerance of FITTED.
    %
    %   See also scoreOfValues, goalSettings, predictResponses
    deviation = [];
    needRange = goals.Interval || ~goals.HasGoal;
    if needRange
        [predicted, low, high, deviation] = ...
            patworks.doe.internal.predictResponses(fitted, coded);
    else
        predicted = patworks.doe.internal.predictResponses(fitted, coded);
    end
    if ~goals.Interval
        low = predicted;
        high = predicted;
    end
    [score, kept, desirability] = patworks.doe.internal.scoreOfValues( ...
        goals, predicted, low, high, deviation, strictness*fitted.Tolerance);
end
