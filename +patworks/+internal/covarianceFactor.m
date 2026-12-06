function factor = covarianceFactor(right, singular, n)
    %covarianceFactor - Compact factor F of a calibration covariance, S = F*F'
    %   F = covarianceFactor(V, S, N) takes the right singular vectors V
    %   (p-by-k) and singular values S (k-by-1) of a centred n-by-p
    %   calibration matrix Xc = U*diag(S)*V' and returns F = V*diag(S)/sqrt(N-1)
    %   restricted to the numerically nonzero singular values, so that
    %   F*F' = Xc'*Xc/(N-1). F has at most min(N-1, p) columns: it is never
    %   larger than the calibration data or the p-by-p covariance itself.
    %
    %   F = covarianceFactor(XC) computes the economy SVD of XC first.
    %
    %   Used by missing-data projection (trimmed score regression).
    %
    %   See also patworks.internal.missingScores
    if nargin == 1
        centered = double(right);
        n = size(centered, 1);
        [~, values, right] = svd(centered, 'econ');
        singular = diag(values);
    end
    right = double(right);
    singular = double(singular(:));
    p = size(right, 1);
    if isempty(singular) || ~(max(singular) > 0) || n < 2
        factor = zeros(p, 0);
        return
    end
    tolerance = max(p, n) * eps(max(singular));
    keep = singular > tolerance;
    factor = right(:, keep) .* (singular(keep).' / sqrt(n - 1));
end
