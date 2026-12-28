function [average, deviation] = givenDraws(drawn, unit, labels)
    %givenDraws - The response elsewhere if the drawn values at the runs are true
    %   [AVERAGE, DEVIATION] = givenDraws(DRAWN, UNIT, LABELS) returns the mean
    %   and the standard deviation of the true response at the settings with the
    %   coordinates UNIT and LABELS, given each draw of DRAWN (the output of
    %   conditionOnDraws or conditionOnValues), in response units. AVERAGE has
    %   one row per setting and one column per draw. DEVIATION does not depend on the drawn values: it has
    %   one column per parameter set in use, and draw t belongs to its column
    %   DRAWN.Column(t). At the runs themselves it is practically zero, but never
    %   below 1e-6 times the scale of the response.
    %
    %   All settings are held at once: settings times runs times sets numbers.
    %   A constant response gives its value and the deviation 0.
    %
    %   See also conditionOnDraws, noisyImprovement, scoreImprovement
    number = size(unit, 1);
    numDraws = numel(drawn.Column);
    if drawn.IsConstant
        average = repmat(drawn.Center, number, numDraws);
        deviation = zeros(number, max(drawn.Column));
        return
    end
    numRuns = size(drawn.Unit, 1);
    numUsed = numel(drawn.Q);
    pairs = patworks.doe.internal.processPairs(unit, labels, drawn.Unit, drawn.Labels);
    kernel = reshape(patworks.doe.internal.processKernel(drawn.Theta, pairs, drawn.Layout), ...
        number, numRuns, numUsed);
    average = zeros(number, numDraws);
    for j = 1:numUsed
        rows = drawn.Column == j;
        average(:, rows) = drawn.Mean(rows) + kernel(:, :, j)*drawn.Coefficients(:, rows);
    end
    average = drawn.Center + drawn.Scale*average;
    white = pagemtimes(kernel, drawn.InverseRoot);
    lever = 1 - reshape(pagemtimes(white, drawn.White), number, numUsed);
    variance = drawn.Prior - reshape(sum(white.^2, 2), number, numUsed) + lever.^2./drawn.Q;
    deviation = drawn.Scale*sqrt(max(variance, 1e-12));
end
