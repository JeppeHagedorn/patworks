function factor = mcdConsistency(fraction, dims)
    %mcdConsistency - MCD scatter consistency factor at the normal model
    %   C = mcdConsistency(F,P) returns F / chi2Cdf(chi2Quantile(F,P),P+2),
    %   the factor that makes the covariance (normalized by its count) of
    %   the F fraction of points with the smallest Mahalanobis distances
    %   consistent for the covariance of a P-variate normal distribution.
    %   F >= 1 returns 1.
    %
    %   See also Croux, C. & Haesbroeck, G. (1999), Influence function and
    %   efficiency of the minimum covariance determinant scatter matrix
    %   estimator, J. Multivariate Analysis 71, 161-190.
    if fraction >= 1
        factor = 1;
        return
    end
    quantile = patworks.internal.robust.chi2Quantile(fraction, dims);
    factor = fraction / patworks.internal.robust.chi2Cdf(quantile, dims + 2);
end
