function step = roundingStep(schema, given)
    %roundingStep - Step to which the setting of every factor is rounded
    %   STEP = roundingStep(SCHEMA, GIVEN) returns a 1-by-factors vector with NaN
    %   for categorical factors. Without a value in GIVEN ([], or NaN for the
    %   factor) it is niceStep of the range of the factor; the parts of a mixture
    %   share the smallest step of their group, so that a remainder is a multiple
    %   of it as well.
    %
    %   Error: patworks:doe:GoalSettings when GIVEN does not hold one positive
    %   value or NaN per factor, or when no multiple of a step lies between the
    %   bounds of its factor.
    %
    %   See also niceStep, roundSetting
    numFactors = numel(schema.Names);
    numeric = schema.Types ~= "categorical";
    step = NaN(1, numFactors);
    if any(numeric)
        step(numeric) = patworks.doe.internal.niceStep(diff(schema.Bounds(numeric, :), 1, 2));
    end
    mixture = schema.Types == "mixture";
    for group = reshape(unique(schema.MixtureGroups(mixture), 'stable'), 1, [])
        members = schema.MixtureGroups == group;
        step(members) = min(step(members));
    end
    if isnumeric(given) && isempty(given), return; end
    if ~isnumeric(given) || ~isreal(given) || ~isvector(given) || numel(given) ~= numFactors || ...
            any(isinf(given) | given <= 0)
        error('patworks:doe:GoalSettings', ...
            'Step needs one positive value per factor (%d), or NaN to choose it.', numFactors);
    end
    given = reshape(double(given), 1, []);
    chosen = numeric & ~isnan(given);
    step(chosen) = given(chosen);
    for k = find(chosen)
        span = diff(schema.Bounds(k, :));
        largest = floor(schema.Bounds(k, 2)/step(k) + 1e-9)*step(k);
        if largest < schema.Bounds(k, 1) - 1e-9*span
            error('patworks:doe:GoalSettings', ...
                'No multiple of the Step %g lies between the bounds of %s.', ...
                step(k), schema.Names(k));
        end
    end
end
