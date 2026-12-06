function F = kernelPredict(X, centres, coefficients, bias, spec, cacheMB)
    %kernelPredict - Evaluate K(X, CENTRES)*COEFFICIENTS + BIAS in row blocks
    %   F = kernelPredict(X, C, W, B, SPEC, CACHEMB) returns the n-by-q kernel
    %   expansion for query rows X, expansion rows C (support vectors or all
    %   training rows), m-by-q coefficients W and 1-by-q offsets B. SPEC has
    %   fields Kernel, KernelScale, Degree and Coef0 (kernelMatrix). Query
    %   rows are processed in blocks so that one kernel block stays below
    %   about CACHEMB megabytes.
    %
    %   See also patworks.internal.kernel.kernelMatrix
    n = size(X, 1);
    q = size(coefficients, 2);
    F = repmat(bias, n, 1);
    m = size(centres, 1);
    if m == 0 || n == 0
        return
    end
    batch = max(1, floor(cacheMB * 1024^2 / (8 * max(1, m))));
    for first = 1:batch:n
        rows = first:min(n, first + batch - 1);
        K = patworks.internal.kernel.kernelMatrix(X(rows, :), centres, spec.Kernel, ...
            spec.KernelScale, spec.Degree, spec.Coef0);
        F(rows, :) = K * coefficients + bias;
    end
    if any(~isfinite(F), 'all')
        error('patworks:regression:KernelRange', ...
            'Kernel arithmetic exceeded numeric range; rescale predictors.');
    end
    if q == 0
        F = zeros(n, 0);
    end
end
