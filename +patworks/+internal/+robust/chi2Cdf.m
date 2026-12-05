function F = chi2Cdf(x, dof)
    %chi2Cdf - Chi-square distribution function from the incomplete gamma
    %   F = chi2Cdf(X,K) returns P(chi2_K <= X) = gammainc(X/2,K/2) for
    %   nonnegative X. Base MATLAB only.
    %
    %   See also patworks.internal.robust.chi2Quantile, gammainc
    F = gammainc(max(x, 0) / 2, dof / 2);
end
