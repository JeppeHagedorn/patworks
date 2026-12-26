function noise = estimateDetectorNoise(X, options)
    %estimateDetectorNoise - Detector gain and read variance from darks or replicates
    %   NOISE = patworks.preprocessing.estimateDetectorNoise(DARKS) estimates
    %   the signal-independent variance of a detector (counts^2) from k >= 2
    %   repeated dark acquisitions (rows) taken at the exposure time and
    %   temperature of the sample spectra. NOISE.ReadVariance is read noise
    %   plus dark-current shot noise and quantization at that exposure, the
    %   term the noise model needs; NOISE.MeanDark is the dark spectrum to
    %   subtract.
    %
    %   NOISE = patworks.preprocessing.estimateDetectorNoise(X, Method="photonTransfer")
    %   estimates the detector gain (counts per photoelectron) and the read
    %   variance from repeat acquisitions of a stable material (photon
    %   transfer): the per-channel variance across the repeats is linear in
    %   the mean level, with slope Gain and intercept ReadVariance.
    %
    %   Noise model of one acquisition at dark-corrected level L (counts):
    %       var(counts) = Gain * L + ReadVariance
    %   NOISE goes directly to removeCosmicRays(..., NoiseModel=NOISE).
    %
    %   Methods (Method=...):
    %       "darks"          - per-channel variance across the repeats (the
    %                          fixed-pattern offset cancels), cosmic-ray hits
    %                          flagged against the median of the other
    %                          repeats, ReadVariance the mean variance of the
    %                          channels without hits; Gain is NaN
    %       "photonTransfer" - per group and channel the mean level and the
    %                          variance across the group's acquisitions; a
    %                          weighted fit variance = ReadVariance + Gain*L
    %                          (gamma GLM, iteratively reweighted, weights
    %                          from the variance of a variance estimate),
    %                          excluding points in the far chi-square tail
    %                          (cosmic rays) and points whose fitted
    %                          variance is not positive; checks for
    %                          multiplicative noise (curvature and
    %                          acquisition scale)
    %
    %   Options:
    %       Method          - "darks" or "photonTransfer" (default "darks")
    %       Groups          - photonTransfer: one group ID per row (numbers or
    %                         text; default all rows one group); each group
    %                         holds m >= 2 acquisitions of one stable
    %                         material at one level setting (e.g. laser
    %                         power); several groups widen the range of
    %                         levels. Use a low-signal group so that the
    %                         intercept is determined
    %       Dark            - photonTransfer: dark spectrum (1-by-p)
    %                         subtracted from X first, e.g. the MeanDark of a
    %                         darks estimate (default none: X is already
    %                         dark-subtracted)
    %       ReadVariance    - photonTransfer: fix the read variance (counts^2,
    %                         e.g. from darks) and fit only Gain (default:
    %                         not given, both are fitted)
    %       Threshold       - outlier limit in normal standard deviations
    %                         (default 5): a dark value more than Threshold
    %                         SDs above the median of the other repeats is a
    %                         hit; a photonTransfer point whose upper
    %                         chi-square tail probability is below the
    %                         normal tail beyond Threshold is excluded
    %       SaturationLevel - counts at or above which a value is saturated
    %                         (default Inf), in X as given (before Dark is
    %                         subtracted); saturated channels are excluded
    %
    %   Result NOISE (struct):
    %       Method, Gain (NaN for darks), GainSE, ReadVariance,
    %       ReadVarianceSE, ReadNoise (sqrt of ReadVariance, SD in counts),
    %       ReadVarianceFixed, DegreesOfFreedom (darks: (k-1) times the
    %       channels used; photonTransfer: residual degrees of freedom)
    %       NumAcquisitions, NumChannels, NumUsed
    %       MeanDark        - darks: per-channel mean without hits (1-by-p)
    %       Flagged         - darks: k-by-p cosmic-ray hits
    %       Channels        - table, one row per group and channel: Group,
    %                         Channel, Level, Variance, DegreesOfFreedom,
    %                         Fitted, Used, Reason ("", "CosmicRay",
    %                         "Outlier" or "Saturated")
    %       Spread          - darks: MedianReadVariance (robust), its
    %                         ConsistencyConstant (k-1)/median(chi2(k-1)),
    %                         NominalSE, Dispersion (about 1 for equal,
    %                         Gaussian channels), ChannelVarianceSD, Min/Max
    %       Fit             - photonTransfer: Coefficients, CoefficientNames,
    %                         CoefficientSE, Dispersion (Pearson; about 1),
    %                         Alpha, NumExcluded, Iterations, Converged,
    %                         LevelNoiseBiasBound (first-order upper bound
    %                         on the bias, estimate minus truth, of each
    %                         coefficient from the noise of the group
    %                         means; see Notes)
    %       Curvature       - photonTransfer: Coefficient of Level^2, SE,
    %                         ZScore, Significant (ZScore > 3), RelativeEffect
    %       ScaleCheck      - photonTransfer: per-row relative Scales against
    %                         the group mean, Statistic (chi-square under the
    %                         linear model), DegreesOfFreedom, PValue
    %       Assumptions, Warnings - text; warnings start with a code
    %                         (Curvature, ScaleVariation, GainNotPositive,
    %                         GainUncertain, ReadVarianceNegative,
    %                         LevelNoise, ManyExcluded, NotConverged)
    %       Threshold, SaturationLevel
    %
    %   Notes:
    %       Darks: the robust start is median(s2)*(k-1)/m, m the median of
    %       chi-square(k-1) (consistency constant 2.198 for k = 2); the
    %       reported ReadVariance is the mean variance of the channels
    %       without hits, unbiased for the average over channels (hot
    %       pixels included). Darks at another exposure or temperature than
    %       the samples give a biased term.
    %       photonTransfer assumes a stable sample and source, no axis drift,
    %       Poisson statistics and a linear detector below SaturationLevel.
    %       Source flicker, laser power drift or a changing sample add
    %       variance proportional to Level^2 and bias Gain high. The
    %       curvature check has little power when the linear term absorbs
    %       that variance; the scale check (each acquisition's scale against
    %       its group mean) is the more sensitive test. Both are warnings.
    %       Standard errors are asymptotic (Fisher information times the
    %       Pearson dispersion). Design: docs/design/COSMIC_RAY_REMOVAL.md.
    %
    %       The levels are group means and carry noise themselves. With few
    %       acquisitions per group the fitted read variance is therefore
    %       biased high and the gain low, and more channels do not help.
    %       Fit.LevelNoiseBiasBound is the first-order size of that bias for
    %       Poisson shot noise when the whole read variance is symmetric
    %       noise (read noise, quantization); when a share f of it is
    %       dark-current shot noise the bias is (1 - f) times the value. The
    %       estimates are not corrected. A LevelNoise warning is given when
    %       the bound exceeds one standard error; more acquisitions per group
    %       or ReadVariance from darks reduce the bias. The bound is NaN when
    %       the fit did not converge or the gain or fitted read variance is
    %       not positive.
    %       With few acquisitions per group (above all two) and read noise
    %       near the quantization step the fit can still fail
    %       (patworks:preprocessing:DetectorNoiseLevels) or give a negative
    %       read variance (ReadVarianceNegative).
    %
    %   Example:
    %       rng(1);
    %       p = 400; gain = 2.5; readSD = 4;          % counts/electron, counts
    %       darks = 500 + readSD * randn(6, p);       % six dark acquisitions
    %       nd = patworks.preprocessing.estimateDetectorNoise(darks);
    %       e = 100 + 8000 ./ (1 + ((1:p) - 200).^2 / 25);   % electrons
    %       e = repelem([1; 0.3; 0.02] .* e, 4, 1);   % 3 powers, 4 repeats
    %       X = gain * (e + sqrt(e) .* randn(size(e))) + readSD * randn(size(e));
    %       np = patworks.preprocessing.estimateDetectorNoise(X, ...
    %           Method="photonTransfer", Groups=repelem(1:3, 4), ...
    %           ReadVariance=nd.ReadVariance);
    %       disp([nd.ReadVariance, np.Gain, np.GainSE])
    %
    %   References:
    %       Janesick JR (2007). Photon Transfer: DN -> lambda. SPIE Press,
    %         Bellingham. doi:10.1117/3.725073
    %       McCullagh P, Nelder JA (1989). Generalized Linear Models, 2nd
    %         ed. Chapman & Hall (gamma family, Pearson dispersion).
    %       Stefanski LA (1985). The effects of measurement error on
    %         parameter estimation. Biometrika 72:583-592.
    %         doi:10.1093/biomet/72.3.583
    %       Carroll RJ, Ruppert D, Stefanski LA, Crainiceanu CM (2006).
    %         Measurement Error in Nonlinear Models, 2nd ed. Chapman &
    %         Hall/CRC (first-order bias from noisy levels).
    %       EMVA Standard 1288, release 4.0 (2021): system gain K, dark noise.
    %
    %   See also removeCosmicRays, patworks.SpectralData
    arguments
        X
        options.Method (1,1) string {mustBeMember(options.Method, ["darks", "photonTransfer"])} = "darks"
        options.Groups = []
        options.Dark = []
        options.ReadVariance (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative}
        options.Threshold (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 5
        options.SaturationLevel (1,1) double {mustBeReal} = Inf
    end

    if isnan(options.SaturationLevel)
        error('patworks:preprocessing:DetectorNoiseInput', ...
            'SaturationLevel must be a number (Inf: no saturation).');
    end
    X = unwrapInput(X);
    if options.Method == "darks"
        given = ["Groups", "Dark", "ReadVariance"];
        supplied = [~isempty(options.Groups), ~isempty(options.Dark), isfield(options, 'ReadVariance')];
        if any(supplied)
            error('patworks:preprocessing:DetectorNoiseOption', ...
                '%s applies to Method="photonTransfer" only.', strjoin(given(supplied), ", "));
        end
        noise = darksEstimate(X, options);
    else
        noise = transferEstimate(X, options);
    end
    noise.Threshold = options.Threshold;
    noise.SaturationLevel = options.SaturationLevel;
end

% ---------------------------------------------------------------------------
% Inputs
% ---------------------------------------------------------------------------

function X = unwrapInput(X)
    if isa(X, 'patworks.SpectralData')
        X = X.X;
    end
    if ~isnumeric(X) || ~ismatrix(X) || ~isreal(X) || issparse(X) || isempty(X)
        error('patworks:preprocessing:DetectorNoiseInput', ...
            'X must be a nonempty real numeric matrix (acquisitions in rows) or a SpectralData.');
    end
    X = double(X);
    if ~all(isfinite(X), 'all')
        error('patworks:preprocessing:DetectorNoiseNonFinite', ...
            'X contains NaN or Inf. Remove those channels first.');
    end
    if size(X, 1) < 2
        error('patworks:preprocessing:DetectorNoiseRepeats', ...
            'At least two repeated acquisitions (rows) are needed; X has %d.', size(X, 1));
    end
end

function [labels, index] = groupIndex(groups, n)
    if isempty(groups)
        labels = "1";
        index = ones(n, 1);
        return
    end
    bad = false;
    if isnumeric(groups) || islogical(groups)
        values = double(groups(:));
        if ~isreal(groups) || numel(values) ~= n || ~all(isfinite(values))
            bad = true;
        else
            [distinct, ~, index] = unique(values);
            labels = string(distinct);
        end
    elseif isstring(groups) || iscellstr(groups) || ischar(groups) || iscategorical(groups)
        if ischar(groups)
            text = string(cellstr(groups));
        else
            text = string(groups(:));
        end
        if numel(text) ~= n || any(ismissing(text)) || any(strlength(text) == 0)
            bad = true;
        else
            [labels, ~, index] = unique(text);
        end
    else
        bad = true;
    end
    if bad
        error('patworks:preprocessing:DetectorNoiseGroups', ...
            'Groups must give one finite or nonempty group ID per row of X (%d).', n);
    end
    labels = reshape(labels, [], 1);
    index = reshape(index, [], 1);
end

function dark = darkVector(given, p)
    dark = zeros(1, p);
    if isempty(given)
        return
    end
    if ~isnumeric(given) || ~isreal(given) || ~isvector(given) || ~all(isfinite(given))
        error('patworks:preprocessing:DetectorNoiseInput', ...
            'Dark must be a finite real numeric vector.');
    end
    if numel(given) ~= p
        error('patworks:preprocessing:DetectorNoiseWidth', ...
            'Dark has %d values; X has %d channels.', numel(given), p);
    end
    dark = reshape(double(given), 1, []);
end

% ---------------------------------------------------------------------------
% Darks
% ---------------------------------------------------------------------------

function noise = darksEstimate(D, opts)
    [k, p] = size(D);
    nu = k - 1;
    saturatedChannel = any(D >= opts.SaturationLevel, 1);
    if all(saturatedChannel)
        error('patworks:preprocessing:DetectorNoiseSaturated', ...
            'Every channel is at or above SaturationLevel (%g).', opts.SaturationLevel);
    end
    s2 = var(D, 0, 1);
    constant = nu / chi2Median(nu);
    start = constant * median(s2(~saturatedChannel));
    sd = sqrt(start * (1 + medianFactor(k - 1)));
    hits = false(k, p);
    if sd > 0
        for i = 1:k
            others = D([1:i - 1, i + 1:k], :);
            hits(i, :) = D(i, :) - median(others, 1) > opts.Threshold * sd;
        end
    end
    hitChannel = any(hits, 1);
    used = ~saturatedChannel & ~hitChannel;
    if ~any(used)
        error('patworks:preprocessing:DetectorNoiseTooFew', ...
            'No dark channel is free of cosmic rays and saturation.');
    end
    n = nnz(used);
    s2u = s2(used);
    rv = mean(s2u);
    nominal = rv * sqrt(2 / (nu * n));
    se = nominal;
    dispersion = NaN;
    spreadSD = NaN;
    if n > 1
        se = std(s2u) / sqrt(n);
        spreadSD = std(s2u);
        if rv > 0
            dispersion = var(s2u) / (2 * rv^2 / nu);
        end
    end
    keep = ~hits;
    meanDark = sum(D .* keep, 1) ./ sum(keep, 1);
    none = ~any(keep, 1);
    if any(none)
        meanDark(none) = median(D(:, none), 1);
    end

    reason = strings(p, 1);
    reason(hitChannel) = "CosmicRay";
    reason(saturatedChannel) = "Saturated";
    warnings = strings(0, 1);
    excluded = nnz(hitChannel & ~saturatedChannel);
    if excluded > 0.05 * nnz(~saturatedChannel)
        warnings(end + 1, 1) = sprintf(['ManyExcluded: %d of %d channels have a cosmic-ray ' ...
            'hit; check the darks (light leak, hot pixels, Threshold).'], ...
            excluded, nnz(~saturatedChannel));
    end

    noise = baseResult("darks", k, p);
    noise.ReadVariance = rv;
    noise.ReadVarianceSE = se;
    noise.ReadNoise = sqrt(rv);
    noise.DegreesOfFreedom = nu * n;
    noise.NumUsed = n;
    noise.MeanDark = meanDark;
    noise.Flagged = hits;
    noise.Channels = channelTable(repmat("darks", p, 1), (1:p).', meanDark.', s2.', ...
        repmat(nu, p, 1), repmat(rv, p, 1), used.', reason);
    noise.Spread = struct('MedianReadVariance', constant * median(s2u), ...
        'ConsistencyConstant', constant, 'NominalSE', nominal, 'Dispersion', dispersion, ...
        'ChannelVarianceSD', spreadSD, 'MinChannelVariance', min(s2u), ...
        'MaxChannelVariance', max(s2u));
    noise.Assumptions = [
        "Darks at the exposure time and temperature of the sample acquisitions"
        "Noise independent between repeats; the fixed-pattern offset cancels in the differences"
        "ReadVariance = read noise + dark-current shot noise + quantization at that exposure"
        "Cosmic rays add charge: only positive excursions are flagged"];
    noise.Warnings = warnings;
end

% ---------------------------------------------------------------------------
% Photon transfer
% ---------------------------------------------------------------------------

function noise = transferEstimate(X, opts)
    [k, p] = size(X);
    [labels, groupOf] = groupIndex(opts.Groups, k);
    Y = X - darkVector(opts.Dark, p);
    numGroups = numel(labels);
    level = zeros(p, numGroups);
    variance = zeros(p, numGroups);
    dof = zeros(p, numGroups);
    saturated = false(p, numGroups);
    for g = 1:numGroups
        rows = find(groupOf == g);
        if numel(rows) < 2
            error('patworks:preprocessing:DetectorNoiseRepeats', ...
                'Group "%s" has one acquisition; each group needs at least two.', labels(g));
        end
        level(:, g) = mean(Y(rows, :), 1).';
        variance(:, g) = var(Y(rows, :), 0, 1).';
        dof(:, g) = numel(rows) - 1;
        saturated(:, g) = any(X(rows, :) >= opts.SaturationLevel, 1).';
    end
    L = level(:);
    v = variance(:);
    nu = dof(:);
    usable = ~saturated(:);
    if ~any(usable)
        error('patworks:preprocessing:DetectorNoiseSaturated', ...
            'Every channel is at or above SaturationLevel (%g).', opts.SaturationLevel);
    end
    if nnz(usable) < 8
        error('patworks:preprocessing:DetectorNoiseTooFew', ...
            'At least 8 unsaturated channels are needed; %d remain.', nnz(usable));
    end
    if max(L(usable)) - min(L(usable)) <= 0
        error('patworks:preprocessing:DetectorNoiseLevels', ...
            'The levels do not vary; the gain needs a range of signal levels.');
    end
    fixed = isfield(opts, 'ReadVariance');
    fixedR = 0;
    if fixed
        fixedR = opts.ReadVariance;
    end
    linear = transferFit(L, v, nu, usable, 1, fixed, fixedR, opts.Threshold);
    quadratic = transferFit(L, v, nu, usable, 2, fixed, fixedR, opts.Threshold);
    if fixed
        rv = fixedR;
        rvSE = 0;
        gain = linear.Beta(1);
        gainSE = linear.SE(1);
        names = "Gain";
        quadraticR = fixedR;
        quadraticG = quadratic.Beta(1);
    else
        rv = linear.Beta(1);
        rvSE = linear.SE(1);
        gain = linear.Beta(2);
        gainSE = linear.SE(2);
        names = ["ReadVariance", "Gain"];
        quadraticR = quadratic.Beta(1);
        quadraticG = quadratic.Beta(2);
    end
    q = quadratic.Beta(end);
    qSE = quadratic.SE(end);
    z = q / qSE;
    top = max(L(usable));
    curvature = struct('Coefficient', q, 'SE', qSE, 'ZScore', z, 'Significant', z > 3, ...
        'RelativeEffect', q * top^2 / (quadraticR + quadraticG * top));
    check = scaleCheck(Y, groupOf, numGroups, linear.Include, linear.Mu, p);
    biasBound = levelNoiseBound(L, nu, linear, fixed);
    excludedPoints = usable & ~linear.Include;

    warnings = strings(0, 1);
    if z > 3
        warnings(end + 1, 1) = sprintf(['Curvature: the variance rises faster than linearly ' ...
            'with the level (quadratic z = %.1f): multiplicative noise such as source ' ...
            'flicker, laser power drift or a changing sample; Gain is biased high.'], z);
    end
    if check.PValue < 1e-3
        warnings(end + 1, 1) = sprintf(['ScaleVariation: the acquisitions of a group differ ' ...
            'by a common scale (chi-square %.1f on %d degrees of freedom, p = %.3g): source ' ...
            'flicker or drift; Gain is biased high.'], check.Statistic, ...
            check.DegreesOfFreedom, check.PValue);
    end
    if gain <= 0
        warnings(end + 1, 1) = "GainNotPositive: the fitted gain is not positive; the levels " + ...
            "span too little range or the data are not counts.";
    elseif gainSE > 0.1 * gain
        warnings(end + 1, 1) = sprintf(['GainUncertain: relative standard error %.2f; add ' ...
            'groups at other signal levels.'], gainSE / gain);
    end
    if rv < 0
        warnings(end + 1, 1) = "ReadVarianceNegative: the fitted intercept is negative; " + ...
            "add a low-signal group or fix ReadVariance from darks.";
    end
    if any(abs(biasBound) > reshape(linear.SE, 1, []))
        warnings(end + 1, 1) = levelNoiseWarning(biasBound, nu(usable) + 1, fixed);
    end
    if nnz(excludedPoints) > 0.05 * nnz(usable)
        warnings(end + 1, 1) = sprintf(['ManyExcluded: %d of %d points are outliers of the ' ...
            'noise model.'], nnz(excludedPoints), nnz(usable));
    end
    if ~(linear.Converged && quadratic.Converged)
        warnings(end + 1, 1) = "NotConverged: the reweighted fit did not converge in 200 iterations.";
    end

    reason = strings(numel(L), 1);
    reason(excludedPoints) = "Outlier";
    reason(~usable) = "Saturated";
    noise = baseResult("photonTransfer", k, p);
    noise.Gain = gain;
    noise.GainSE = gainSE;
    noise.ReadVariance = rv;
    noise.ReadVarianceSE = rvSE;
    noise.ReadNoise = sqrt(max(rv, 0));
    noise.ReadVarianceFixed = fixed;
    noise.DegreesOfFreedom = linear.ResidualDegreesOfFreedom;
    noise.NumUsed = nnz(linear.Include);
    noise.Channels = channelTable(repelem(labels, p, 1), repmat((1:p).', numGroups, 1), L, v, ...
        nu, linear.Mu, linear.Include, reason);
    noise.Fit = struct('Coefficients', reshape(linear.Beta, 1, []), 'CoefficientNames', names, ...
        'CoefficientSE', reshape(linear.SE, 1, []), 'Dispersion', linear.Dispersion, ...
        'Alpha', linear.Alpha, 'NumExcluded', nnz(excludedPoints), ...
        'Iterations', linear.Iterations, 'Converged', linear.Converged, ...
        'LevelNoiseBiasBound', biasBound);
    noise.Curvature = curvature;
    noise.ScaleCheck = check;
    noise.Assumptions = [
        "X in counts, dark-subtracted (or Dark given)"
        "Each group: repeat acquisitions of one stable sample at constant source power"
        "No axis drift between the acquisitions of a group"
        "Poisson photon statistics and a linear detector below SaturationLevel"
        "Noise independent between acquisitions and channels"];
    noise.Warnings = warnings;
end

function fit = transferFit(L, v, nu, usable, degree, fixed, fixedR, threshold)
    % Gamma GLM with identity link: E[v] = R + G*L (+ Q*L^2), var(v) = 2*mu^2/nu.
    alpha = 0.5 * erfc(threshold / sqrt(2));
    s = max(abs(L(usable)));
    t = L / s;
    powers = 1:degree;
    offset = 0;
    if fixed
        offset = fixedR;
    else
        powers = [0, powers];
    end
    D = t .^ powers;
    y = v - offset;
    u = v .* nu ./ chi2Median(nu);

    % Start: medians of contiguous level bins, unweighted line.
    index = find(usable);
    [~, order] = sort(L(index));
    order = index(order);
    n = numel(order);
    bins = min(20, max(2, floor(n / 10)));
    lb = zeros(bins, 1);
    ub = zeros(bins, 1);
    for b = 1:bins
        chunk = order(floor((b - 1) * n / bins) + 1:floor(b * n / bins));
        lb(b) = median(L(chunk));
        ub(b) = median(u(chunk));
    end
    tb = lb / s;
    if fixed
        B = tb;
    else
        B = [ones(bins, 1), tb];
    end
    if rcond(B.' * B) < 1e-12
        error('patworks:preprocessing:DetectorNoiseLevels', ...
            'The levels do not span a range; the gain needs a range of signal levels.');
    end
    startBeta = B \ (ub - offset);
    beta = [startBeta; zeros(numel(powers) - numel(startBeta), 1)];

    tiny = max(1e-9 * median(u(usable)), realmin);
    [beta, include, iteration, converged, ok] = reweightedFit(D, y, v, nu, usable, offset, ...
        beta, tiny, alpha);
    if ~ok && ~fixed && startBeta(1) < 0
        % The first start had a negative intercept, so its variances at low
        % levels were not positive: one restart from the line through the
        % origin and the bin medians.
        origin = zeros(numel(powers), 1);
        origin(2) = (tb.' * ub) / (tb.' * tb);
        [beta, include, iteration, converged, ok] = reweightedFit(D, y, v, nu, usable, offset, ...
            origin, tiny, alpha);
    end
    if ~ok
        error('patworks:preprocessing:DetectorNoiseLevels', ...
            'Too few points or levels remain to fit the noise model.');
    end

    mu = max(D * beta + offset, tiny);
    w = nu ./ (2 * mu .^ 2);
    A = sqrt(w(include)) .* D(include, :);
    residual = y(include) - D(include, :) * beta;
    dfResidual = nnz(include) - numel(powers);
    dispersion = sum(w(include) .* residual .^ 2) / dfResidual;
    M = A.' * A;
    covariance = dispersion * (M \ eye(size(M)));
    unscale = reshape(s .^ powers, [], 1);
    fit = struct('Beta', beta ./ unscale, 'SE', sqrt(diag(covariance)) ./ unscale, ...
        'Include', include, 'Mu', mu, 'Dispersion', dispersion, 'Alpha', alpha, ...
        'ResidualDegreesOfFreedom', dfResidual, 'Iterations', iteration, 'Converged', converged);
end

function [beta, include, iteration, converged, ok] = reweightedFit(D, y, v, nu, usable, offset, ...
        beta, tiny, alpha)
    % Iteratively reweighted least squares from the start BETA. A point is
    % left out of an iteration when its variance estimate lies in the far
    % chi-square tail, or when its fitted variance is not positive: clamped
    % to TINY it would get a weight that overrules all other points. OK is
    % false when too few points or levels remain to solve for BETA.
    include = [];
    converged = false;
    ok = false;
    for iteration = 1:200
        fitted = D * beta + offset;
        mu = max(fitted, tiny);
        tail = gammainc(nu .* v ./ (2 * mu), nu / 2, 'upper');
        newInclude = usable & tail >= alpha & fitted > tiny;
        w = nu ./ (2 * mu .^ 2);
        sw = sqrt(w(newInclude));
        A = sw .* D(newInclude, :);
        if nnz(newInclude) <= size(D, 2) || rcond(A.' * A) < 1e-12
            return
        end
        betaNew = A \ (sw .* y(newInclude));
        done = isequal(include, newInclude) && ...
            max(abs(betaNew - beta)) <= 1e-12 * max(1, max(abs(beta)));
        include = newInclude;
        beta = betaNew;
        if done
            converged = true;
            break
        end
    end
    ok = true;
end

function bound = levelNoiseBound(L, nu, fit, fixed)
    % First-order bias of the linear fit from the noise of the levels.
    % A level is the mean of m = nu + 1 acquisitions with variance mu/m and
    % covariance k3/m with the variance estimate (k3: third cumulant of one
    % acquisition). Expanding the estimating function w*(v - mu)*d, d the
    % design row and d' its derivative with respect to the level, gives
    %     bias = inv(sum(w*d*d.')) * sum((w/m)*(k3 - G*mu)*(d' - 2*G/mu*d)).
    % With k3 = G^2*L (Poisson photoelectrons, all other noise symmetric)
    % this is an upper bound: dark-current shot noise adds to k3.
    bound = NaN(1, numel(fit.Beta));
    gain = fit.Beta(end);
    if ~fit.Converged || ~(gain > 0) || (~fixed && ~(fit.Beta(1) > 0))
        return
    end
    level = L(fit.Include);
    mu = fit.Mu(fit.Include);
    dof = nu(fit.Include);
    w = dof ./ (2 * mu .^ 2);
    scale = max(abs(level));
    t = level / scale;
    factor = w ./ (dof + 1) .* (gain^2 * max(level, 0) - gain * mu);
    D = t;
    score = factor .* (1 / scale - 2 * gain * t ./ mu);
    unscale = scale;
    if ~fixed
        D = [ones(numel(t), 1), t];
        score = [factor .* (-2 * gain ./ mu), score];
        unscale = [1; scale];
    end
    A = sqrt(w) .* D;
    M = A.' * A;
    if ~(rcond(M) > 1e-12)
        return
    end
    bound = reshape((M \ sum(score, 1).') ./ unscale, 1, []);
end

function text = levelNoiseWarning(bound, acquisitions, fixed)
    fewest = min(acquisitions);
    most = max(acquisitions);
    count = sprintf('%d', fewest);
    if most > fewest
        count = sprintf('%d to %d', fewest, most);
    end
    if fixed
        text = sprintf(['LevelNoise: with %s acquisitions per group the noise of the group ' ...
            'means can bias the gain by up to about %+.3g, more than its standard error (the ' ...
            'bias is smaller when part of the read variance is dark-current shot noise). ' ...
            'Use more acquisitions per group.'], count, bound(1));
    else
        text = sprintf(['LevelNoise: with %s acquisitions per group the noise of the group ' ...
            'means can bias the read variance by up to about %+.3g and the gain by up to ' ...
            'about %+.3g; at least one exceeds its standard error (the bias is smaller when ' ...
            'part of the read variance is dark-current shot noise). Use more acquisitions ' ...
            'per group or fix ReadVariance from darks.'], count, bound(1), bound(2));
    end
end

function check = scaleCheck(Y, groupOf, numGroups, include, mu, p)
    % Per acquisition, a = sum((L./mu).*(x - L))/S with S = sum(L.^2./mu)
    % over the used channels of its group; S*sum(a.^2) ~ chi-square(m-1).
    statistic = 0;
    dof = 0;
    scales = NaN(size(Y, 1), 1);
    for g = 1:numGroups
        rows = find(groupOf == g);
        span = (g - 1) * p + (1:p);
        use = reshape(include(span), 1, []);
        if ~any(use)
            continue
        end
        Yg = Y(rows, use);
        Lg = mean(Yg, 1);
        mug = reshape(mu(span(use)), 1, []);
        S = sum(Lg .^ 2 ./ mug);
        if ~(S > 0)
            continue
        end
        a = ((Yg - Lg) * (Lg ./ mug).') / S;
        scales(rows) = a;
        statistic = statistic + S * sum(a .^ 2);
        dof = dof + numel(rows) - 1;
    end
    pValue = NaN;
    if dof > 0
        pValue = gammainc(statistic / 2, dof / 2, 'upper');
    end
    check = struct('Scales', scales, 'Statistic', statistic, 'DegreesOfFreedom', dof, ...
        'PValue', pValue);
end

% ---------------------------------------------------------------------------
% Shared
% ---------------------------------------------------------------------------

function m = chi2Median(nu)
    m = 2 * gammaincinv(0.5, nu / 2);
end

function f = medianFactor(m)
    % Variance of a median of m values relative to one value.
    if m <= 1
        f = 1;
    elseif m == 2
        f = 0.5;
    else
        f = pi / (2 * m);
    end
end

function noise = baseResult(method, k, p)
    noise = struct('Method', method, 'Gain', NaN, 'GainSE', NaN, 'ReadVariance', NaN, ...
        'ReadVarianceSE', NaN, 'ReadNoise', NaN, 'ReadVarianceFixed', false, ...
        'DegreesOfFreedom', NaN, 'NumAcquisitions', k, 'NumChannels', p, 'NumUsed', 0, ...
        'MeanDark', [], 'Flagged', [], 'Channels', [], 'Spread', [], 'Fit', [], ...
        'Curvature', [], 'ScaleCheck', [], 'Assumptions', strings(0, 1), ...
        'Warnings', strings(0, 1), 'Threshold', NaN, 'SaturationLevel', NaN);
end

function T = channelTable(group, channel, level, variance, dof, fitted, used, reason)
    Group = reshape(string(group), [], 1);
    Channel = reshape(channel, [], 1);
    Level = reshape(level, [], 1);
    Variance = reshape(variance, [], 1);
    DegreesOfFreedom = reshape(dof, [], 1);
    Fitted = reshape(fitted, [], 1);
    Used = reshape(logical(used), [], 1);
    Reason = reshape(reason, [], 1);
    T = table(Group, Channel, Level, Variance, DegreesOfFreedom, Fitted, Used, Reason);
end
