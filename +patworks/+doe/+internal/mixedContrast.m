function [estimate, standardError, df, variance] = mixedContrast(fit, C, numNewRuns)
    %mixedContrast - Standard error and degrees of freedom from a mixed-model fit
    %   [ESTIMATE, SE, DF, VARIANCE] = mixedContrast(FIT, C, M) returns for
    %   every row c of C the estimate c*b, its Kenward-Roger standard error, the
    %   degrees of freedom of the t distribution to use with it, and the
    %   variance c*Phi*c' without the Kenward-Roger correction. FIT is one
    %   element of the output of fitVarianceComponents, C has one column per
    %   coefficient of FIT.
    %
    %   With M = 0 they are those of the fitted mean. With M > 0, SE and DF are
    %   those of the average of M new runs in one new whole plot (and one new
    %   random block), so that only the run-to-run variance is divided by M;
    %   VARIANCE stays that of the fitted mean.
    %
    %   SE is 0 and DF is NaN when the model explains the response exactly.
    %   DF is also NaN for a row that estimates nothing (all zeros).
    %
    %   References:
    %       Kenward, M.G. and Roger, J.H. (1997). Small sample inference for
    %         fixed effects from restricted maximum likelihood. Biometrics 53,
    %         983-997.
    %
    %   See also kenwardRoger, fitVarianceComponents, mixedContrastTest
    estimate = C*fit.Coefficients;
    A = C/fit.R;
    variance = sum(A.^2, 2);
    adjusted = sum((A*fit.Adjusted).*A, 2);
    slope = zeros(size(C, 1), numel(fit.Theta));
    for k = 1:numel(fit.Theta)
        slope(:, k) = sum((A*fit.Slope(:, :, k)).*A, 2);
    end
    total = variance;
    if numNewRuns > 0
        share = ones(1, numel(fit.Theta));       % of each variance in the average
        share(end) = 1/numNewRuns;
        total = total + sum(share.*fit.Theta);
        adjusted = adjusted + sum(share.*fit.Theta);
        slope = slope + share;
    end
    standardError = sqrt(adjusted);
    df = 2*total.^2./sum((slope*fit.W).*slope, 2);
end
