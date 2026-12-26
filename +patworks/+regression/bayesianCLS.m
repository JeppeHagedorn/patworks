function result = bayesianCLS(X, pureSpectra, options)
    %bayesianCLS - Mixture fractions with credible intervals from pure spectra (Bayesian CLS)
    %   R = patworks.regression.bayesianCLS(X,S) estimates, for each N-by-P
    %   spectrum in X, the concentrations C in X = C*S + baseline + noise
    %   from the K-by-P pure spectra S, and returns their posterior mean and
    %   credible interval by Markov chain Monte Carlo (MCMC) sampling. By
    %   default the concentrations are fractions that sum to one. Use it when
    %   you need an uncertainty for each estimated fraction; use CLS (or CLS
    %   with Algorithm="iot") when a point estimate is enough, and PACLS when
    %   the library misses some components.
    %
    %   Options:
    %       Constraint     - "simplex" (default; nonnegative, sum to one),
    %                        "nonnegative" or "unconstrained"
    %       BaselineOrder  - polynomial baseline removed from X and S before
    %                        unmixing, 0..4 (-1 = none, default)
    %       Confidence     - credible-interval level (0.95)
    %       NumDraws       - kept draws per chain (1000)
    %       NumWarmup      - discarded warm-up draws per chain (400)
    %       NumChains      - independent chains (4)
    %       PriorAlpha     - Dirichlet prior for "simplex", scalar or 1-by-K (1 = flat)
    %       PriorPrecision - Gaussian shrinkage of C towards 0 (0 = none):
    %                        C | sigma ~ N(0, sigma^2/PriorPrecision*I),
    %                        which adds K degrees of freedom for
    %                        "unconstrained" and "nonnegative"; on the
    %                        simplex it only adds PriorPrecision*||C||^2 to
    %                        the residual (the conjugate argument does not
    %                        hold there)
    %       KeepDraws      - also return all draws in R.Draws (false)
    %       Seed           - random seed (2300); global rng is restored
    %       NJobs          - parallel workers over spectra ("auto")
    %
    %   Result (struct R, N rows, K columns):
    %       PosteriorMean, PosteriorMedian, PosteriorSD, MAP - estimates
    %       CredibleLower, CredibleUpper - interval at Confidence
    %       PosteriorCorrelation - K-by-K-by-N correlation between components
    %       NoiseSigmaMean       - posterior mean noise SD per spectrum
    %       Diagnostics          - ESS, SplitRHat (should be near 1), MCSE,
    %                              AcceptanceRate
    %       Draws                - (NumDraws*NumChains)-by-K-by-N, with KeepDraws
    %
    %   Notes:
    %       Noise is assumed equal on every variable; the interval does not
    %       cover a missing component or a wrong pure spectrum.
    %       NoiseSigmaMean is computed in closed form given the
    %       concentrations (for "unconstrained" it has no Monte Carlo
    %       error). With one pure spectrum and "simplex" the fraction is 1,
    %       nothing is sampled, and NoiseSigmaMean is the residual standard
    %       deviation sqrt(RSS/(P-BaselineOrder-3)).
    %       Results for a given Seed differ from version 1.2.0 within Monte
    %       Carlo error, because the noise variance is drawn differently.
    %       Guide: docs/MODELS.md (calibration-free and minimal-calibration methods).
    %
    %   References:
    %       Gelman, A., Carlin, J.B., Stern, H.S., Dunson, D.B., Vehtari, A. and
    %         Rubin, D.B. (2013). Bayesian Data Analysis, 3rd ed. CRC Press
    %         (conjugate noise prior, sec. 14.2 and 14.8; split R-hat).
    %       The Bayesian CLS model and its random-walk Metropolis sampler are
    %       PATworks's own; no single paper describes this method.
    %
    %   Example:
    %       x = linspace(1000, 1600, 301);
    %       S = [exp(-((x-1150)/60).^2); exp(-((x-1300)/80).^2); exp(-((x-1450)/70).^2)];
    %       X = [0.2 0.5 0.3; 0.6 0.1 0.3]*S + 0.01*randn(2, 301);
    %       R = patworks.regression.bayesianCLS(X, S, NumDraws=200, NumWarmup=100, NumChains=2, NJobs=1);
    %       disp([R.PosteriorMean; R.CredibleLower; R.CredibleUpper])
    %
    %   See also patworks.regression.CLS, patworks.regression.PACLS,
    %   patworks.decomposition.MCR
    arguments
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        pureSpectra {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Constraint (1,1) string {mustBeMember(options.Constraint,["simplex","nonnegative","unconstrained"])} = "simplex"
        options.BaselineOrder (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(options.BaselineOrder,-1),mustBeLessThanOrEqual(options.BaselineOrder,4)} = -1
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.NumDraws (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(options.NumDraws,50)} = 1000
        options.NumWarmup (1,1) double {mustBeInteger,mustBeNonnegative} = 400
        options.NumChains (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(options.NumChains,1)} = 4
        options.PriorAlpha {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1
        options.PriorPrecision (1,1) double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
        options.KeepDraws (1,1) logical = false
        options.Seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
    end

    X = patworks.internal.matrix(X);
    S = patworks.internal.matrix(pureSpectra);
    [N, P] = size(X);
    [K, Ps] = size(S);
    if P ~= Ps
        error('patworks:regression:FeatureMismatch', ...
            'Query spectra X (%d channels) and PureSpectra (%d channels) must have matching widths.', P, Ps);
    end

    nuisanceDim = options.BaselineOrder + 1;
    effChannels = P - nuisanceDim;
    if effChannels <= K
        error('patworks:regression:InsufficientChannels', ...
            'Effective spectral channels after baseline projection (%d) must exceed component count (%d).', effChannels, K);
    end

    alphaVec = double(options.PriorAlpha(:));
    if isscalar(alphaVec)
        alphaVec = repmat(alphaVec, K, 1);
    elseif numel(alphaVec) ~= K
        error('patworks:regression:PriorDimension', 'PriorAlpha must be scalar or a K-element positive vector.');
    end

    if nuisanceDim > 0
        grid = linspace(-1, 1, P).';
        [Qb, ~] = qr(grid .^ (0:options.BaselineOrder), 0);
        Sperp = S - (S * Qb) * Qb.';
        Xperp = X - (X * Qb) * Qb.';
    else
        Sperp = S;
        Xperp = X;
    end

    G = Sperp * Sperp.';
    G = 0.5 * (G + G.');
    H = Xperp * Sperp.';
    xNormSq = sum(Xperp.^2, 2);
    totalDraws = options.NumDraws * options.NumChains;

    if options.Constraint == "simplex" && K == 1
        rss = max(0, xNormSq - 2 * H(:, 1) + G(1, 1));
        sigmaMean = sqrt(rss / max(1, effChannels - 2));
        result = struct('PosteriorMean', ones(N, 1), 'PosteriorMedian', ones(N, 1), ...
            'PosteriorSD', zeros(N, 1), 'CredibleLower', ones(N, 1), 'CredibleUpper', ones(N, 1), ...
            'MAP', ones(N, 1), 'PosteriorCorrelation', ones(1, 1, N), ...
            'NoiseSigmaMean', sigmaMean, 'Confidence', options.Confidence, ...
            'Constraint', options.Constraint, 'BaselineOrder', options.BaselineOrder, ...
            'Diagnostics', struct('ESS', repmat(totalDraws, N, 1), 'SplitRHat', ones(N, 1), ...
                'MCSE', zeros(N, 1), 'AcceptanceRate', ones(N, 1)));
        if options.KeepDraws
            result.Draws = ones(totalDraws, 1, N);
        end
        return
    end

    [~, callerCleanup] = patworks.internal.mcStreams(options.Seed, 1, true); %#ok<ASGLU>
    serialCleanup = patworks.internal.serialExecutionScope(options.NJobs); %#ok<NASGU>

    workEst = double(N) * double(options.NumDraws + options.NumWarmup) * double(options.NumChains) * K^2 * 8;
    execPlan = patworks.internal.parallelPlan(N, NJobs=options.NJobs, ...
        WorkEstimate=workEst, TaskName="bayesianCLS MCMC");

    cfg = struct('G', G, 'K', K, 'EffP', effChannels, 'Constraint', options.Constraint, ...
        'Alpha', alphaVec, 'PriorPrec', options.PriorPrecision, 'Confidence', options.Confidence, ...
        'NumDraws', options.NumDraws, 'NumWarmup', options.NumWarmup, ...
        'NumChains', options.NumChains, 'KeepDraws', options.KeepDraws, 'Seed', options.Seed);

    outputs = patworks.internal.executeTasks( ...
        @(idx) inferSingleSpectrum(H(idx, :).', xNormSq(idx), idx, cfg), execPlan);

    outs = [outputs{:}];
    diags = [outs.Diag];
    result = struct( ...
        'PosteriorMean', vertcat(outs.Mean), 'PosteriorMedian', vertcat(outs.Median), ...
        'PosteriorSD', vertcat(outs.SD), 'CredibleLower', vertcat(outs.Lower), ...
        'CredibleUpper', vertcat(outs.Upper), 'MAP', vertcat(outs.MAP), ...
        'PosteriorCorrelation', reshape([outs.Corr], K, K, N), ...
        'NoiseSigmaMean', [outs.SigmaMean].', 'Confidence', options.Confidence, ...
        'Constraint', options.Constraint, 'BaselineOrder', options.BaselineOrder, ...
        'Execution', execPlan, ...
        'Diagnostics', struct( ...
            'ESS', reshape([diags.ESS], K, N).', ...
            'SplitRHat', reshape([diags.SplitRHat], K, N).', ...
            'MCSE', reshape([diags.MCSE], K, N).', ...
            'AcceptanceRate', [outs.AcceptanceRate].', ...
            'NumDrawsPerChain', options.NumDraws, 'NumChains', options.NumChains));
    if options.KeepDraws
        result.Draws = reshape([outs.Draws], totalDraws, K, N);
    end
end

function out = inferSingleSpectrum(h, xSq, sampleIdx, cfg)
    K = cfg.K;
    G = cfg.G + cfg.PriorPrec * eye(K);
    cInit = computeConstrainedInit(G, h, cfg.Constraint);
    % PriorPrecision lambda is a conjugate shrinkage prior scaled by the
    % noise, C | sigma ~ N(0, sigma^2/lambda*I): it adds lambda*||C||^2 to
    % the residual sum of squares and K dimensions to the exponent after
    % sigma^2 is integrated out (Gelman et al., Bayesian Data Analysis, 3rd
    % ed., sec. 14.8), and the prior noise scale comes from the data
    % residual alone. On the simplex (K-1 free
    % dimensions, bounded) the truncated normaliser is not proportional to
    % sigma^-K, so that argument does not hold: "simplex" keeps the
    % earlier exponent and noise scale.
    conjugate = cfg.PriorPrec > 0 && cfg.Constraint ~= "simplex";
    priorDims = K * conjugate;
    residualGram = G;
    if conjugate
        residualGram = cfg.G;
    end
    rssMin = max(1e-15 * max(xSq, 1), xSq - 2 * (h.' * cInit) + cInit.' * (residualGram * cInit));

    nu0 = 2;
    s0Sq = rssMin / max(1, cfg.EffP - K);
    nuPost = cfg.EffP + nu0 + priorDims;

    if cfg.Constraint == "unconstrained"
        [chains, accRate, cMAP, sigmaMean] = sampleUnconstrained( ...
            cfg, sampleIdx, G, h, xSq, nu0, s0Sq, priorDims);
    else
        [chains, accRate, cMAP, sigmaMean] = sampleConstrainedMCMC( ...
            cfg, sampleIdx, G, h, xSq, nu0, s0Sq, nuPost, cInit);
    end

    diagOut = patworks.internal.mcmcDiagnostics(chains);
    pooled = reshape(permute(chains, [1 3 2]), cfg.NumDraws * cfg.NumChains, K);
    sorted = sort(pooled, 1);
    nTot = size(sorted, 1);
    loProb = (1 - cfg.Confidence) / 2;
    loIdx = max(1, min(nTot, 1 + (nTot - 1) * loProb));
    hiIdx = max(1, min(nTot, 1 + (nTot - 1) * (1 - loProb)));
    medIdx = 1 + (nTot - 1) * 0.5;

    sdVal = std(pooled, 0, 1);
    covMat = cov(pooled);
    denom = sdVal.' * sdVal;
    corrMat = eye(K);
    nz = denom > 0;
    corrMat(nz) = covMat(nz) ./ denom(nz);
    corrMat(1:K+1:end) = 1;

    draws = [];
    if cfg.KeepDraws
        draws = pooled;
    end
    out = struct('Mean', mean(pooled, 1), 'Median', interpQuantile(sorted, medIdx), ...
        'SD', sdVal, 'Lower', interpQuantile(sorted, loIdx), ...
        'Upper', interpQuantile(sorted, hiIdx), 'MAP', cMAP, 'Corr', corrMat, ...
        'SigmaMean', sigmaMean, 'Diag', diagOut, 'AcceptanceRate', accRate, 'Draws', draws);
end

function [chains, accRate, cMAP, sigmaMean] = sampleUnconstrained(cfg, sampleIdx, G, h, xSq, nu0, s0Sq, priorDims)
    K = cfg.K;
    [L, flag] = chol(G, 'lower');
    if flag ~= 0
        [V, D] = eig(G, 'vector');
        D = max(D, max(D) * 1e-12);
        covMat = V * diag(1 ./ D) * V.';
        cholScale = chol(0.5 * (covMat + covMat.') + 1e-15 * eye(K), 'lower');
        cHat = V * ((V.' * h) ./ D);
    else
        cHat = L.' \ (L \ h);
        cholScale = (L \ eye(K)).';
    end
    % cholScale*cholScale.' = inv(G). The noise variance enters once, through
    % scaleFactor below: C | x is multivariate t with dof degrees of freedom,
    % centre cHat and scale matrix (nu0*s0Sq + rssHat)/dof * inv(G).

    rssHat = max(0, xSq - 2 * (h.' * cHat) + cHat.' * (G * cHat));
    dof = max(3, cfg.EffP - K + nu0 + priorDims);
    scaleFactor = sqrt((nu0 * s0Sq + rssHat) / dof);

    % chi-square(dof) = 2*Gamma(dof/2) by the inverse distribution function:
    % one uniform number per draw instead of dof squared normal ones.
    chains = zeros(cfg.NumDraws, K, cfg.NumChains);
    for ch = 1:cfg.NumChains
        st = patworks.internal.mcStreams(cfg.Seed, (sampleIdx - 1) * cfg.NumChains + ch);
        z = randn(st, K, cfg.NumDraws);
        chi2 = 2 * gammaincinv(rand(st, 1, cfg.NumDraws), dof / 2);
        tDraws = cHat + scaleFactor * (cholScale * z) ./ sqrt(chi2 / dof);
        chains(:, :, ch) = tDraws.';
    end
    accRate = 1.0;
    cMAP = cHat.';
    % sigma^2 = (nu0*s0Sq + rssHat)/chi-square(dof), C integrated out
    sigmaMean = sqrt(nu0 * s0Sq + rssHat) * meanInverseRootChi2(dof);
end

function [chains, accRate, cMAP, sigmaMean] = sampleConstrainedMCMC(cfg, sampleIdx, G, h, xSq, nu0, s0Sq, nuPost, cInit)
    K = cfg.K;
    hess = G / max(s0Sq, realmin);
    isSimplex = cfg.Constraint == "simplex";
    quadRss = @(c) max(0, xSq - 2 * (h.' * c) + c.' * (G * c));

    if isSimplex
        cSafe = max(cInit, 1e-4);
        cSafe = cSafe / sum(cSafe);
        zInit = log(cSafe(1:K-1) / cSafe(K));
        J = diag(cSafe) - cSafe * cSafe.';
        Jsub = J(:, 1:K-1);
        Hlogit = Jsub.' * hess * Jsub + 0.25 * eye(K - 1);
        [Lz, flagZ] = chol(0.5 * (Hlogit + Hlogit.'), 'lower');
        if flagZ ~= 0
            propChol = 0.2 * eye(K - 1);
        else
            propChol = (2.38 / sqrt(max(1, K - 1))) * (Lz \ eye(K - 1)).';
        end
        alphaWeights = cfg.Alpha; % (Alpha - 1) + 1 from softmax Jacobian
        logPost = @(c) -0.5 * nuPost * log(nu0 * s0Sq + quadRss(c)) + ...
            sum(alphaWeights .* log(max(c, realmin)));
        dim = K - 1;
    else
        [Lc, flagC] = chol(hess + 1e-6 * trace(hess) / K * eye(K), 'lower');
        if flagC ~= 0
            propChol = sqrt(s0Sq / max(diag(G))) * eye(K);
        else
            propChol = (2.38 / sqrt(K)) * (Lc \ eye(K)).';
        end
        logPost = @(c) -0.5 * nuPost * log(nu0 * s0Sq + quadRss(c));
        dim = K;
    end

    chains = zeros(cfg.NumDraws, K, cfg.NumChains);
    scaleSamples = zeros(cfg.NumDraws, cfg.NumChains);
    totalSteps = cfg.NumWarmup + cfg.NumDraws;
    accTotal = 0;
    bestLP = -Inf;
    cMAP = cInit.';

    for ch = 1:cfg.NumChains
        st = patworks.internal.mcStreams(cfg.Seed, (sampleIdx - 1) * cfg.NumChains + ch);
        if isSimplex
            zCur = zInit + 0.15 * propChol * randn(st, dim, 1);
            cCur = softmaxSimplex(zCur);
        else
            zCur = [];
            cCur = abs(cInit + 0.1 * propChol * randn(st, dim, 1));   % start only
        end
        lpCur = logPost(cCur);
        scaleAdapt = 1.0;
        nAccWarm = 0;
        nAccKeep = 0;

        for step = 1:totalSteps
            stepDelta = scaleAdapt * (propChol * randn(st, dim, 1));
            if isSimplex
                zProp = zCur + stepDelta;
                valid = max(abs(zProp)) < 40;
                if valid
                    cProp = softmaxSimplex(zProp);
                end
            else
                % Random-walk Metropolis on the nonnegative orthant: a
                % proposal outside it has zero posterior density and is
                % rejected, which keeps the symmetric acceptance exact.
                % Reflecting it (abs) would not be symmetric for a
                % correlated proposal and would bias a component near zero
                % upwards.
                cProp = cCur + stepDelta;
                valid = all(cProp >= 0);
            end

            if valid
                lpProp = logPost(cProp);
                if log(rand(st)) < (lpProp - lpCur)
                    if isSimplex
                        zCur = zProp;
                    end
                    cCur = cProp;
                    lpCur = lpProp;
                    if step <= cfg.NumWarmup
                        nAccWarm = nAccWarm + 1;
                    else
                        nAccKeep = nAccKeep + 1;
                    end
                end
            end

            if step <= cfg.NumWarmup && mod(step, 50) == 0
                rate = nAccWarm / 50;
                nAccWarm = 0;
                if rate < 0.20
                    scaleAdapt = max(0.05, scaleAdapt * 0.75);
                elseif rate > 0.55
                    scaleAdapt = min(5.0, scaleAdapt * 1.25);
                end
            end

            if step > cfg.NumWarmup
                drawIdx = step - cfg.NumWarmup;
                chains(drawIdx, :, ch) = cCur.';
                if lpCur > bestLP
                    bestLP = lpCur;
                    cMAP = cCur.';
                end
                scaleSamples(drawIdx, ch) = sqrt(nu0 * s0Sq + quadRss(cCur));
            end
        end
        accTotal = accTotal + nAccKeep / cfg.NumDraws;
    end
    accRate = accTotal / cfg.NumChains;
    % Given C, sigma^2 = (nu0*s0Sq + rss(C))/chi-square(nuPost): averaging the
    % conditional mean of sigma over the draws of C replaces a chi-square draw
    % per step and has less Monte Carlo error.
    sigmaMean = mean(scaleSamples, 'all') * meanInverseRootChi2(nuPost);
end

function value = meanInverseRootChi2(nu)
    % E[1/sqrt(w)] for w ~ chi-square(nu), nu > 1:
    % Gamma((nu-1)/2) / (sqrt(2)*Gamma(nu/2))
    value = exp(gammaln((nu - 1) / 2) - gammaln(nu / 2)) / sqrt(2);
end

function c = softmaxSimplex(z)
    zFull = [z; 0];
    w = exp(zFull - max(zFull));
    c = w / sum(w);
end

function q = interpQuantile(sortedCols, h)
    lo = floor(h);
    hi = ceil(h);
    q = sortedCols(lo, :) + (h - lo) * (sortedCols(hi, :) - sortedCols(lo, :));
end

function c = computeConstrainedInit(G, h, constraint)
    K = numel(h);
    G_reg = G + 1e-10 * max(trace(G) / K, eps) * eye(K);
    c = G_reg \ h;
    if constraint == "nonnegative"
        c = max(c, 1e-6);
    elseif constraint == "simplex"
        u = sort(c, 'descend');
        cssv = cumsum(u) - 1;
        rho = find(u - cssv ./ (1:K).' > 0, 1, 'last');
        c = max(c - cssv(rho) / rho, 0);
        if sum(c) <= 0
            c = repmat(1 / K, K, 1);
        else
            c = c / sum(c);
        end
    end
end
