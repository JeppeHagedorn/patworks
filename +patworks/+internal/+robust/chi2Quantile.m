function q = chi2Quantile(probability, dof)
    %chi2Quantile - Chi-square quantile from the incomplete gamma inverse
    %   Q = chi2Quantile(P,K) returns the P quantile of the chi-square
    %   distribution with K degrees of freedom, Q = 2*gammaincinv(P,K/2).
    %   P = 1 returns Inf. Base MATLAB only.
    %
    %   See also patworks.internal.robust.chi2Cdf, gammaincinv
    q = 2 * gammaincinv(probability, dof / 2);
end
