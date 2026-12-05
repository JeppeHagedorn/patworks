function [value, logValue] = weightedSumOfSquares(E)
    %weightedSumOfSquares - Overflow-safe sum of squared weighted residuals
    %   [F,LOGF] = weightedSumOfSquares(E) returns F = sum(E.^2,'all') and
    %   LOGF = log(F) for a matrix of weighted residuals E = (X-Xhat)./S,
    %   the maximum-likelihood objective for independent Gaussian errors.
    %   The sum is formed as m^2*sum((E/m).^2) with m = max(abs(E)), so
    %   LOGF is finite whenever E is finite and nonzero even if F
    %   overflows to Inf or underflows to zero. An all-zero E gives
    %   F = 0 and LOGF = -Inf.
    %
    %   See also fitWeightedPCA, patworks.multiway.MLPCA
    %   (Wentzell et al. 1997, J. Chemometrics 11, 339-366)
    m = max(abs(E), [], 'all');
    if isempty(m) || m == 0
        value = 0;
        logValue = -Inf;
        return
    end
    if ~isfinite(m)
        value = Inf;
        logValue = Inf;
        return
    end
    q = sum((E ./ m).^2, 'all');
    value = m^2 * q;
    logValue = 2 * log(m) + log(q);
end
