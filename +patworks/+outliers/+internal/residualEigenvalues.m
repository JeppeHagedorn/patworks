function eigenvalues = residualEigenvalues(residual, X)
    %residualEigenvalues - Nonzero covariance eigenvalues of calibration residuals
    %   L = residualEigenvalues(E, X) returns the eigenvalues of the
    %   covariance (N-1 divisor) of the residual spectra E of the N
    %   calibration rows X (the model input), above a rank cutoff of
    %   1e-12 times the total variance of X. They are what the parametric
    %   Q limits (Jackson-Mudholkar, Box) of patworks.outliers.QResiduals
    %   are computed from.
    %
    %   See also patworks.outliers.QResiduals
    % Thin singular values give the nonzero covariance eigenvalues,
    % avoiding a feature-by-feature covariance matrix for wide spectra.
    centered = residual-mean(residual,1);
    singular = svd(centered,'econ');
    eigenvalues = singular.^2/(size(residual,1)-1);
    % Rank cutoff relative to the variance of the model input (the
    % residual has its units), so the limit scales with the units of
    % X instead of vanishing for small-amplitude spectra.
    eigenvalues = eigenvalues(eigenvalues > 1e-12*sum(var(X,0,1)));
end
