function logGain = noisyImprovement(drawn, direction, unit, labels)
    %noisyImprovement - Expected improvement by one more run, for noisy results
    %   LOGGAIN = noisyImprovement(DRAWN, DIRECTION, UNIT, LABELS) returns for
    %   every setting with the coordinates UNIT and LABELS the logarithm of the
    %   expected amount by which its true response is better than the best true
    %   response at the runs of DRAWN (see conditionOnDraws, with EQUALSETS true).
    %   DIRECTION is 1 when larger is better and -1 when smaller is. The expected
    %   gain exp(LOGGAIN) is in response units.
    %
    %   The true values at the runs are not known: runs scatter. The gain is
    %   therefore averaged over the draws of these values, which also covers runs
    %   without a result. Given a draw it is the closed form of logImprovement.
    %   For one response without limits and without a target; scoreImprovement
    %   takes everything else.
    %
    %   Settings are taken 1000 at a time.
    %
    %   Reference:
    %       Letham, B., Karrer, B., Ottoni, G. and Bakshy, E. (2019). Constrained
    %         Bayesian optimization with noisy experiments. Bayesian Analysis 14,
    %         495-519, eqs. 5-7.
    %
    %   See also logImprovement, givenDraws, searchRuns
    best = max(direction*drawn.Values, [], 2).';
    logWeight = log(max(drawn.Weight, realmin)).';
    number = size(unit, 1);
    limit = 1000;
    logGain = zeros(number, 1);
    for first = 1:limit:number
        rows = first:min(first + limit - 1, number);
        [average, deviation] = patworks.doe.internal.givenDraws(drawn, unit(rows, :), labels(rows, :));
        z = (direction*average - best)./deviation(:, drawn.Column);
        logDeviation = log(deviation);
        value = patworks.doe.internal.logImprovement(z) + logDeviation(:, drawn.Column) + logWeight;
        largest = max(value, [], 2);
        logGain(rows) = largest + log(sum(exp(value - largest), 2));
    end
end
