function diagOut = mcmcDiagnostics(draws)
    %mcmcDiagnostics - Compute split-Rhat, Geyer ESS, and MCSE for MCMC chains
    %   D = mcmcDiagnostics(DRAWS) accepts an nDraws-by-nParams-by-nChains
    %   numeric array (post-warmup) and returns a struct with fields:
    %       ESS        - 1-by-nParams effective sample size
    %       SplitRHat  - 1-by-nParams split potential scale reduction factor
    %       MCSE       - 1-by-nParams Monte Carlo standard error of the mean
    %       NumDraws   - Total post-warmup draws across all chains
    %       NumChains  - Number of Markov chains

    arguments
        draws {mustBeNumeric,mustBeReal}
    end
    if ndims(draws) > 3 || isempty(draws)
        error('patworks:regression:InvalidDraws', 'Draws must be a nonempty 2-D or 3-D array (draws x params x chains).');
    end
    [nDraws, nParams, nChains] = size(draws);
    totalDraws = nDraws * nChains;
    if nDraws < 4
        diagOut = struct('ESS', NaN(1, nParams), 'SplitRHat', NaN(1, nParams), ...
            'MCSE', NaN(1, nParams), 'NumDraws', totalDraws, 'NumChains', nChains);
        return
    end

    % Split each chain in half to detect both within-chain nonstationarity and between-chain offset
    halfLen = floor(nDraws / 2);
    nSplitChains = 2 * nChains;
    splitChains = zeros(halfLen, nParams, nSplitChains);
    for c = 1:nChains
        splitChains(:, :, 2*c - 1) = draws(1:halfLen, :, c);
        splitChains(:, :, 2*c) = draws(nDraws - halfLen + 1:nDraws, :, c);
    end

    chainMeans = mean(splitChains, 1); % 1 x nParams x M
    chainVars = var(splitChains, 0, 1); % 1 x nParams x M
    W = reshape(mean(chainVars, 3), 1, nParams);
    if nSplitChains > 1
        B = halfLen * reshape(var(chainMeans, 0, 3), 1, nParams);
    else
        B = zeros(1, nParams);
    end
    varHatPlus = ((halfLen - 1) / halfLen) * W + (1 / halfLen) * B;
    rhat = sqrt(varHatPlus ./ max(W, realmin));
    constParams = (W == 0) & (B == 0);
    rhat(constParams) = 1;

    % Geyer's initial positive sequence ESS via FFT autocovariance across split chains
    nfft = 2^nextpow2(2 * halfLen);
    centered = splitChains - chainMeans;
    spec = fft(centered, nfft, 1);
    acovFull = real(ifft(spec .* conj(spec), nfft, 1));
    maxLag = halfLen - 1;
    norms = reshape(halfLen:-1:(halfLen - maxLag), [], 1);
    acov = mean(acovFull(1:maxLag+1, :, :) ./ norms, 3); % (maxLag+1) x nParams

    ess = zeros(1, nParams);
    totalSplitDraws = halfLen * nSplitChains;
    for p = 1:nParams
        if constParams(p) || varHatPlus(p) <= 0
            ess(p) = totalDraws;
            continue
        end
        rho = 1 - (W(p) - acov(:, p).') / varHatPlus(p);
        rho(1) = 1;
        nPairs = floor(numel(rho) / 2);
        pairSums = rho(1:2:2*nPairs-1) + rho(2:2:2*nPairs);
        negIdx = find(pairSums <= 0, 1, 'first');
        if ~isempty(negIdx)
            pairSums = pairSums(1:negIdx-1);
        end
        if isempty(pairSums)
            tau = 1;
        else
            % Enforce monotone non-increasing sequence (Geyer 1992)
            pairSums = cummin(pairSums);
            tau = max(1 / log10(totalSplitDraws), -1 + 2 * sum(pairSums));
        end
        ess(p) = min(totalDraws, max(1, totalSplitDraws / tau));
    end

    pooledDraws = reshape(permute(draws, [1 3 2]), totalDraws, nParams);
    postSD = std(pooledDraws, 0, 1);
    mcse = postSD ./ sqrt(max(ess, 1));

    diagOut = struct('ESS', ess, 'SplitRHat', rhat, 'MCSE', mcse, ...
        'NumDraws', totalDraws, 'NumChains', nChains);
end
