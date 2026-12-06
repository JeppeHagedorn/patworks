function result = variogram(series, options)
    %variogram - Characterise a process series and its sampling error (theory of sampling)
    %   R = patworks.monitoring.variogram(A) takes a series A measured at
    %   equal intervals along a process (predicted contents per scan, assay
    %   results of successive increments, a score) and returns its variogram:
    %   half the mean squared difference between values j steps apart, for
    %   j = 1, 2, ..., MaxLag. Read from it
    %     - the nugget V(0), extrapolated to lag zero: the variance that no
    %       sampling scheme removes (measurement, sample preparation and
    %       short-range material heterogeneity);
    %     - the sill and the range: the overall variance, and the lag beyond
    %       which values are no longer related;
    %     - cycles (a variogram that rises and falls again);
    %     - the sampling-error variance for taking one increment every j
    %       steps systematically, stratified at random, or fully at random.
    %
    %   Inputs:
    %       A - series in process order: a vector, or a matrix with one
    %           series per column (rows = successive increments); four or
    %           more values
    %
    %   Options:
    %       MaxLag        - largest lag ([] = floor(N/2); at most N - 1)
    %       Relative      - true (default): differences relative to the lot
    %                       mean, so variances are squared relative units
    %                       (multiply a square root by 100 for % RSD);
    %                       false: variances in squared units of A
    %       Mass          - mass (or flow) of each increment, N-by-1 ([] =
    %                       equal); weights the lot mean and every increment
    %       NuggetLags    - lags used for the straight-line extrapolation to
    %                       lag zero (5, or fewer when MaxLag is smaller)
    %       Spacing       - time or distance between successive values (1);
    %                       scales Distance and Range only
    %       NumIncrements - increments combined into one sample (1); the
    %                       sampling-error variances are divided by it
    %
    %   Result (struct), one column per series:
    %       Lag, Distance   - lags 1..MaxLag and Lag*Spacing
    %       V               - variogram, MaxLag-by-p
    %       NumPairs        - pairs behind each lag (N - Lag)
    %       Nugget          - V(0), set to zero when the line extrapolates
    %                         below zero (NuggetTruncated is then true)
    %       Sill            - variance of the heterogeneity contributions
    %                         (N - 1 in the denominator)
    %       Range           - first Distance at which V reaches the sill (NaN
    %                         if it never does within MaxLag)
    %       Systematic, Stratified - sampling-error variance for a sampling
    %                         interval of Lag steps, MaxLag-by-p
    %       Random          - the same for random selection (Sill/NumIncrements)
    %       LotMean, Heterogeneity - (mass-weighted) mean and the contributions
    %                         h = (A - LotMean) .* Mass/mean(Mass) (./ LotMean)
    %       Relative, NuggetLags, Spacing, NumIncrements
    %
    %   Notes:
    %       V(j) = sum((h(q+j) - h(q)).^2) / (2*(N - j)). The error variances
    %       use Gy's auxiliary functions of the variogram joined by straight
    %       lines from V(0) = Nugget: w(j) = mean of V over 0..j, w'(j) = mean
    %       of w weighted by lag; Systematic = 2*w(j/2) - w'(j), Stratified =
    %       w'(j). The integrals are exact for that broken line, so a straight
    %       variogram V0 + b*j gives V0 + b*j/6 and V0 + b*j/3. Lags near
    %       MaxLag rest on few pairs; keep MaxLag at or below N/2 and use at
    %       least about 60 values for a process characterisation. Systematic
    %       sampling at the period of a cycle hides the cycle: check V first.
    %       References: Gy (1998), Sampling for Analytical Purposes, Wiley;
    %       Esbensen et al. (2007), Chemom. Intell. Lab. Syst. 88, 41-59;
    %       Minkkinen (2004), Chemom. Intell. Lab. Syst. 74, 85-94.
    %       Guide: docs/MONITORING.md.
    %
    %   Example:
    %       q = (1:120)';
    %       content = 5 + 0.3 * sin(2*pi*q/24) + 0.05 * cos(1.7 * q);   % 24-step cycle
    %       R = patworks.monitoring.variogram(content);
    %       [~, j] = min(R.V(13:36));                  % the cycle returns near lag 24
    %       fprintf("Nugget %.2g, sill %.2g, minimum at lag %d\n", R.Nugget, R.Sill, j + 12);
    %       fprintf("RSD of one increment every 6 steps: %.2f %%\n", 100*sqrt(R.Systematic(6)));
    %
    %   See also patworks.monitoring.movingBlockSD,
    %       patworks.monitoring.ResidualControlChart, patworks.validation.assessMethodPerformance
    arguments
        series {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        options.MaxLag double {mustBeScalarOrEmpty, mustBeReal, mustBeFinite, ...
            mustBeInteger, mustBePositive} = []
        options.Relative (1,1) {mustBeA(options.Relative, 'logical')} = true
        options.Mass double {mustBeReal, mustBeFinite, mustBePositive} = []
        options.NuggetLags (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBeGreaterThanOrEqual(options.NuggetLags, 2)} = 5
        options.Spacing (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 1
        options.NumIncrements (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBePositive} = 1
    end
    if ~ismatrix(series) || issparse(series)
        error('patworks:monitoring:VariogramInput', ...
            'The series must be a full numeric vector or a matrix with one series per column.');
    end
    a = double(series);
    if isrow(a)
        a = a.';
    end
    [n, p] = size(a);
    if n < 4
        error('patworks:monitoring:VariogramLength', ...
            'A variogram needs at least four successive values; %d were given.', n);
    end
    maxLag = options.MaxLag;
    if isempty(maxLag)
        maxLag = floor(n / 2);
    end
    if maxLag < 2 || maxLag > n - 1
        error('patworks:monitoring:VariogramMaxLag', ...
            'MaxLag must lie between 2 and N - 1 = %d.', n - 1);
    end
    mass = options.Mass(:);
    if isempty(mass)
        mass = ones(n, 1);
    elseif numel(mass) ~= n
        error('patworks:monitoring:VariogramMass', ...
            'Mass must hold one positive value per increment (%d).', n);
    end

    % Heterogeneity contributions (Gy): deviation from the lot mean, weighted
    % by the increment mass. Their mass-weighted sum is zero by construction.
    lotMean = sum(mass .* a, 1) ./ sum(mass);
    h = (a - lotMean) .* (mass ./ mean(mass));
    if options.Relative
        if any(lotMean == 0)
            error('patworks:monitoring:VariogramZeroMean', ...
                'Relative=true needs a lot mean different from zero; use Relative=false.');
        end
        h = h ./ lotMean;
    end

    lags = (1:maxLag).';
    V = zeros(maxLag, p);
    for j = 1:maxLag
        difference = h(1 + j:n, :) - h(1:n - j, :);
        V(j, :) = sum(difference.^2, 1) ./ (2 * (n - j));
    end

    numNuggetLags = min(options.NuggetLags, maxLag);
    trend = [ones(numNuggetLags, 1), lags(1:numNuggetLags)] \ V(1:numNuggetLags, :);
    truncated = trend(1, :) < 0;
    nugget = max(trend(1, :), 0);

    sill = sum(h.^2, 1) ./ (n - 1);
    reach = NaN(1, p);
    for column = 1:p
        if sill(column) > 0
            first = find(V(:, column) >= sill(column), 1);
            if ~isempty(first)
                reach(column) = first * options.Spacing;
            end
        end
    end

    % Auxiliary functions of the broken line through (0, nugget), (j, V(j)).
    % S(k) is its integral from 0 to k (exact trapezoids); the integral of S
    % over one step is S(k) + V(k)/3 + V(k+1)/6 (S is quadratic within a step).
    nodes = [nugget; V];
    S = [zeros(1, p); cumsum((nodes(1:end - 1, :) + nodes(2:end, :)) / 2, 1)];
    doubleIntegral = cumsum(S(1:end - 1, :) + nodes(1:end - 1, :) / 3 + nodes(2:end, :) / 6, 1);
    wPrime = 2 * doubleIntegral ./ lags.^2;
    half = floor(lags / 2);
    odd = mod(lags, 2) == 1;
    halfIntegral = S(half + 1, :);
    left = nodes(half(odd) + 1, :);
    right = nodes(half(odd) + 2, :);
    halfIntegral(odd, :) = halfIntegral(odd, :) + left / 2 + (right - left) / 8;
    wHalf = halfIntegral ./ (lags / 2);
    increments = options.NumIncrements;

    result = struct('Lag', lags, 'Distance', lags * options.Spacing, 'V', V, ...
        'NumPairs', n - lags, 'Nugget', nugget, 'NuggetTruncated', truncated, ...
        'Sill', sill, 'Range', reach, ...
        'Systematic', (2 * wHalf - wPrime) / increments, ...
        'Stratified', wPrime / increments, 'Random', sill / increments, ...
        'LotMean', lotMean, 'Heterogeneity', h, 'Relative', options.Relative, ...
        'NuggetLags', numNuggetLags, 'Spacing', options.Spacing, ...
        'NumIncrements', increments);
end
