function [coded, inside] = codeMadeRuns(schema, runs)
    %codeMadeRuns - Code settings that were really made, also just outside the bounds
    %   CODED = codeMadeRuns(SCHEMA, RUNS) codes a table of physical settings
    %   like FactorSchema.encode, but for runs that were made and not planned: a
    %   weighed or measured setting can miss a bound a little. CODED is a matrix
    %   with one row per run and one column per factor of SCHEMA: continuous
    %   factors from -1 at the low bound to 1 at the high one, mixture parts as
    %   fractions, categories as the number of the label. Nothing is cut off.
    %
    %   A continuous factor or a mixture part may lie outside its bounds by a
    %   tenth of its range, and the parts of a mixture may add up to one only
    %   within 0.01. A part is never below 0 or above 1.
    %
    %   [CODED, INSIDE] = codeMadeRuns(...) also tells per run (logical column)
    %   whether FactorSchema.encode accepts it: it keeps the bounds and sums, up
    %   to the same rounding. A part computed as 1 - 0.7 is not outside [0 0.3].
    %   Only such a run can be the start of a search or a suggestion.
    %
    %   Errors, as in encode: patworks:doe:FactorNames, patworks:doe:FactorLevel,
    %   patworks:doe:FactorBounds and patworks:doe:MixtureSum.
    %
    %   See also processCoordinates, patworks.doe.FactorSchema
    names = string(runs.Properties.VariableNames);
    numFactors = numel(schema.Names);
    if numel(names) ~= numFactors || ~all(ismember(schema.Names, names))
        error('patworks:doe:FactorNames', 'Run columns must match the declared factor names.');
    end
    numRuns = height(runs);
    coded = zeros(numRuns, numFactors);
    inside = true(numRuns, 1);
    for k = 1:numFactors
        name = schema.Names(k);
        value = runs.(name);
        if schema.Types(k) == "categorical"
            isText = isstring(value) || iscellstr(value) || iscategorical(value);
            if ~isText || size(value, 2) ~= 1
                error('patworks:doe:FactorLevel', '%s needs a column of text labels.', name);
            end
            [known, number] = ismember(string(value), schema.Levels{k});
            if ~all(known)
                error('patworks:doe:FactorLevel', '%s has a label that is not declared.', name);
            end
            coded(:, k) = number;
            continue
        end
        low = schema.Bounds(k, 1);
        high = schema.Bounds(k, 2);
        slack = 0.1*(high - low);
        isMixture = schema.Types(k) == "mixture";
        allowed = [low - slack, high + slack];
        tolerance = 8*min(max(eps(abs([low high]))), eps(high - low));   % as encode
        if isMixture
            allowed = [max(allowed(1), 0), min(allowed(2), 1)];
            tolerance = 1e-12;
        end
        rounding = tolerance + 1e-12*(high - low);
        if ~isnumeric(value) || ~isreal(value) || size(value, 2) ~= 1 || ...
                ~all(value >= allowed(1) - rounding & value <= allowed(2) + rounding)
            error('patworks:doe:FactorBounds', ...
                ['%s needs finite numbers from %g to %g. A run that was made may lie outside ' ...
                'its bounds, %g and %g, by a tenth of the range, but a part of a mixture never ' ...
                'below 0 or above 1.'], name, allowed(1), allowed(2), low, high);
        end
        inside = inside & value >= low - tolerance & value <= high + tolerance;
        value = double(value);
        if isMixture
            coded(:, k) = value;
        else
            coded(:, k) = 2*(value - low)/(high - low) - 1;
        end
    end
    isPart = schema.Types == "mixture";
    for group = reshape(unique(schema.MixtureGroups(isPart), 'stable'), 1, [])
        missing = abs(sum(coded(:, schema.MixtureGroups == group), 2) - 1);
        if any(missing > 0.01)
            error('patworks:doe:MixtureSum', ...
                'The parts of a mixture must add up to one (within 0.01 for runs that were made).');
        end
        inside = inside & missing <= 1e-10;
    end
end
