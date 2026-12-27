function limits = responseLimits(limits, numResponses)
    %responseLimits - Check the limits of several responses
    %   LIMITS = responseLimits(LIMITS, NUMRESPONSES) returns one row
    %   [low high] per response. -Inf and Inf mean no limit on that side; []
    %   means no limits at all.
    %
    %   Error: patworks:doe:GoalSettings when LIMITS is anything else.
    %
    %   See also limitViolation, patworks.doe.goalRegion
    if isnumeric(limits) && isempty(limits)
        limits = repmat([-Inf Inf], numResponses, 1);
        return
    end
    if ~isnumeric(limits) || ~isreal(limits) || ~isequal(size(limits), [numResponses, 2]) || ...
            any(isnan(limits), 'all') || any(limits(:, 1) >= limits(:, 2))
        error('patworks:doe:GoalSettings', ...
            ['Limits needs one row [low high] per response (%d), with low below high. ' ...
            'Use -Inf or Inf where there is no limit.'], numResponses);
    end
    limits = double(limits);
end
