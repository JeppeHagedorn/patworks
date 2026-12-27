function violation = limitViolation(low, high, limits, tolerance)
    %limitViolation - How far values lie outside their limits
    %   V = limitViolation(LOW, HIGH, LIMITS, TOLERANCE) returns for every row
    %   and response how far the interval from LOW to HIGH reaches beyond the
    %   limits [low high] of that response in LIMITS, less the TOLERANCE of the
    %   response (1-by-responses). V is positive where a limit is broken, zero
    %   or negative where both are kept, NaN where LOW and HIGH are NaN, and
    %   -Inf for a response without limits. Pass the prediction as both LOW and
    %   HIGH to compare the prediction itself.
    %
    %   The tolerance is there for rounding only: a best setting usually lies
    %   exactly on a limit, and its prediction must not count as outside because
    %   of its last digit.
    %
    %   See also responseLimits, patworks.doe.goalRegion
    violation = max(limits(:, 1).' - low, high - limits(:, 2).') - tolerance;
    violation(:, all(isinf(limits), 2)) = -Inf;
end
