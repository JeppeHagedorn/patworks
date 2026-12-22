function result = randomizationTest(observed, predictionA, predictionB, options)
    %randomizationTest - Test whether two models differ in prediction error (paired)
    %   R = patworks.metrics.randomizationTest(Y, PA, PB) takes the reference
    %   values Y and the predictions PA and PB of two models for the same
    %   held-out samples and returns a p-value for "both models predict equally
    %   well". For every sample it compares the two squared errors. If the
    %   models are equally good, each difference is as likely to favour A as
    %   B, so the test flips the signs of the differences at random and counts
    %   how often the mean difference is at least as large as the observed
    %   one (van der Voet's randomisation t-test). It assumes no error
    %   distribution. Use it to answer "is the RMSEP of B significantly lower
    %   than that of A?"; pairedModelComparison gives the size of the
    %   difference and its interval.
    %
    %   Inputs:
    %       Y      - reference values, n-by-1 or n-by-q (one test per column)
    %       PA, PB - predictions of model A and model B, same size as Y. Use
    %                held-out predictions (test set or cross-validation), not
    %                calibration fits.
    %
    %   Options:
    %       Groups          - one label per sample naming its independent unit
    %                         (specimen, batch). Replicate scans of a specimen
    %                         are not independent: their signs are flipped
    %                         together. Default: every sample is its own unit.
    %       Loss            - "squared" (default; compares MSE, hence RMSE) or
    %                         "absolute" (compares MAE; less driven by a few
    %                         large errors)
    %       Tail            - "both" (default; A and B differ), "left" (B has
    %                         the smaller error) or "right" (B has the larger)
    %       NumPermutations - random sign patterns (default 1999; at least 99).
    %                         With few units all 2^m patterns are enumerated
    %                         instead and the p-value is exact.
    %       Seed            - seed of the local random stream (default 2300)
    %
    %   Result (struct), one column per response:
    %       PValue          - share of sign patterns at least as extreme as
    %                         the observed difference
    %       Difference      - mean loss of B minus mean loss of A (negative
    %                         favours B), in squared or absolute units of Y
    %       ScoreA, ScoreB  - RMSE (Loss="squared") or MAE (Loss="absolute")
    %       NumSamples, NumUnits - samples and independent units
    %       NumPermutations - sign patterns used (2^NumUnits when Exact)
    %       Exact           - true when every sign pattern was enumerated
    %       Null            - the mean differences under the sign patterns
    %       Loss, Tail
    %
    %   Notes:
    %       The smallest possible two-sided p-value is 2/2^m for m units
    %       (enumerated) or 1/(NumPermutations + 1) (random): with fewer than
    %       six units p < 0.05 cannot be reached. A random-pattern p-value
    %       counts the observed pattern as one of the draws. A small p-value
    %       says the difference is unlikely to be chance for these samples; it
    %       does not say the difference matters in practice (look at
    %       Difference and the scores). Models tuned on the same held-out
    %       samples are compared optimistically.
    %       The test assumes that swapping the two predictions of a unit is
    %       equally likely under the null; equal mean errors alone are not
    %       enough (rare large errors of one model can give a small p-value
    %       although both have the same expected RMSE).
    %       Reference: van der Voet (1994), Chemom. Intell. Lab. Syst. 25,
    %       313-323. Guide: docs/UNCERTAINTY.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       pls2 = fit(patworks.regression.PLS(NumComponents=2), cal);
    %       pls4 = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       R = patworks.metrics.randomizationTest(test.Y, predict(pls2, test.X), predict(pls4, test.X));
    %       fprintf("RMSEP %.3f vs %.3f, p = %.3f\n", R.ScoreA, R.ScoreB, R.PValue);
    %
    %   See also patworks.metrics.pairedModelComparison,
    %       patworks.metrics.regressionStatistics, patworks.modelSelection.permutationTest
    arguments
        observed {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        predictionA {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        predictionB {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        options.Groups = []
        options.Loss (1,1) string {mustBeMember(options.Loss, ["squared", "absolute"])} = "squared"
        options.Tail (1,1) string {mustBeMember(options.Tail, ["both", "left", "right"])} = "both"
        options.NumPermutations (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBeGreaterThanOrEqual(options.NumPermutations, 99)} = 1999
        options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, ...
            mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
    end
    y = columnwise(observed);
    a = columnwise(predictionA);
    b = columnwise(predictionB);
    if ~ismatrix(y) || ~isequal(size(y), size(a)) || ~isequal(size(y), size(b))
        error('patworks:metrics:RandomizationSize', ...
            'Y, PA and PB must be vectors or matrices of the same size.');
    end
    [n, q] = size(y);

    % Losses in units of a power of two per response, so that squaring very
    % large or small errors cannot give Inf or 0 (and a wrong p-value).
    errorA = a - y;
    errorB = b - y;
    [~, exponent] = log2(max(max(abs(errorA), abs(errorB)), [], 1));
    unit = pow2(exponent - 1);
    if options.Loss == "squared"
        lossA = (errorA ./ unit).^2;
        lossB = (errorB ./ unit).^2;
    else
        lossA = abs(errorA ./ unit);
        lossB = abs(errorB ./ unit);
    end
    difference = lossB - lossA;

    % Independent units: the signs of all samples of a unit flip together.
    if isempty(options.Groups)
        code = (1:n).';
    else
        groups = options.Groups;
        if ~(isnumeric(groups) || isstring(groups) || iscellstr(groups) || ...
                iscategorical(groups) || islogical(groups)) || ...
                ~isvector(groups) || numel(groups) ~= n
            error('patworks:metrics:RandomizationGroups', ...
                'Groups must hold one label per sample (%d).', n);
        end
        if isnumeric(groups) || iscategorical(groups) || isstring(groups)
            if any(ismissing(groups))
                error('patworks:metrics:RandomizationGroups', ...
                    'Groups must not contain missing labels.');
            end
        end
        [~, ~, code] = unique(groups(:), 'stable');
    end
    m = max(code);
    if m < 2
        error('patworks:metrics:RandomizationUnits', ...
            'The test needs two or more independent units; %d was given.', m);
    end
    unitSum = zeros(m, q);
    for column = 1:q
        unitSum(:, column) = accumarray(code, difference(:, column), [m, 1]);
    end
    statistic = sum(unitSum, 1) / n;

    exact = 2^m <= options.NumPermutations + 1;
    if exact
        % Every sign pattern once; the first row is the observed one.
        patterns = (0:2^m - 1).';
        signs = 1 - 2 * rem(floor(patterns ./ 2.^(0:m - 1)), 2);
        nullValues = signs * unitSum / n;
        numPatterns = 2^m;
    else
        stream = RandStream('mt19937ar', 'Seed', options.Seed);
        numPatterns = options.NumPermutations;
        nullValues = zeros(numPatterns, q);
        blockRows = max(1, floor(2e6 / m));        % bounds the sign matrix
        for first = 1:blockRows:numPatterns
            block = first:min(first + blockRows - 1, numPatterns);
            signs = 2 * (rand(stream, numel(block), m) > 0.5) - 1;
            nullValues(block, :) = signs * unitSum / n;
        end
    end
    % Ties with the observed value count as extreme (rounding slack).
    slack = 1e-12 * sum(abs(unitSum), 1) / n;
    switch options.Tail
        case "both"
            extreme = abs(nullValues) >= abs(statistic) - slack;
        case "left"
            extreme = nullValues <= statistic + slack;
        otherwise
            extreme = nullValues >= statistic - slack;
    end
    if exact
        pValue = sum(extreme, 1) / numPatterns;
    else
        pValue = (sum(extreme, 1) + 1) / (numPatterns + 1);
    end

    scoreA = mean(lossA, 1);
    scoreB = mean(lossB, 1);
    if options.Loss == "squared"
        scoreA = sqrt(scoreA);
        scoreB = sqrt(scoreB);
        statistic = statistic .* unit;      % once more below: unit^2
        nullValues = nullValues .* unit;
    end
    statistic = statistic .* unit;
    nullValues = nullValues .* unit;
    scoreA = scoreA .* unit;
    scoreB = scoreB .* unit;
    result = struct('PValue', pValue, 'Difference', statistic, ...
        'ScoreA', scoreA, 'ScoreB', scoreB, 'NumSamples', n, 'NumUnits', m, ...
        'NumPermutations', numPatterns, 'Exact', exact, 'Null', nullValues, ...
        'Loss', options.Loss, 'Tail', options.Tail);
end

function matrix = columnwise(data)
    % Double matrix with samples in rows; a vector becomes one column.
    matrix = double(data);
    if isvector(matrix)
        matrix = matrix(:);
    end
end
