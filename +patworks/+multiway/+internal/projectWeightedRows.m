function [scores, details] = projectWeightedRows(X, S, V, nJobs)
    %projectWeightedRows - Maximum-likelihood scores of new rows on fixed loadings
    %   [T,DETAILS] = projectWeightedRows(X,S,V,JOBS) returns, for each row
    %   x_i of X with standard deviations s_i (row i of S), the scores t_i
    %   minimizing sum(((x_i - t_i*V.') ./ s_i).^2), i.e. the
    %   maximum-likelihood projection onto span(V) for independent errors
    %   (Wentzell et al. 1997). Each row is solved independently of the
    %   other rows. Rows sharing a relative uncertainty pattern share one
    %   QR factorization. DETAILS has fields PatternCount, QRFactorizations
    %   and Execution (the parallelPlan used).
    %
    %   See also solveWeightedRows, groupUncertaintyPatterns,
    %   patworks.multiway.MLPCA
    %   (Wentzell et al. 1997, J. Chemometrics 11, 339-366;
    %    Andrews & Wentzell 1997, Anal. Chim. Acta 350, 341-352)
    [n, p] = size(X);
    R = size(V, 2);
    patterns = patworks.multiway.internal.groupUncertaintyPatterns(S);
    work = 2 * n * p * R + 2 * patterns.Count * p * R^2;
    execution = patworks.multiway.internal.planWeightedSolves( ...
        patterns.Count, nJobs, work, "MLPCA weighted projections");
    [scores, qrCount] = patworks.multiway.internal.solveWeightedRows(X, V, patterns, execution);
    if any(~isfinite(scores), 'all')
        error('patworks:multiway:MLPCARange', ...
            'The weighted scores exceed the finite double-precision range.');
    end
    details = struct('PatternCount', patterns.Count, ...
        'QRFactorizations', qrCount, 'Execution', execution);
end
