function [value, h0] = jacksonMudholkar(eigenvalues, confidence)
    %jacksonMudholkar - Approximate the upper limit of squared residuals
    [eigenvalues, unit] = patworks.outliers.internal.scaleResidualSpectrum(eigenvalues);
    theta1 = sum(eigenvalues);
    theta2 = sum(eigenvalues.^2);
    theta3 = sum(eigenvalues.^3);
    z = sqrt(2) * erfinv(2 * confidence - 1);
    h0 = 1 - (2 * theta1 * theta3) / (3 * theta2^2);
    if abs(h0) < 1e-6
        % Limit of the power form as h0 -> 0, including its second term.
        value = theta1 * exp(z * sqrt(2 * theta2) / theta1 - theta2 / theta1^2);
    else
        % The normal deviate takes the sign of h0 (Jackson & Mudholkar
        % 1979): for h0 < 0 the power transform is decreasing, so the upper
        % tail of Q maps to the lower normal tail. sqrt(h0^2) lost that sign
        % and put the limit below the mean of Q.
        term1 = z * h0 * sqrt(2 * theta2) / theta1;
        term2 = theta2 * h0 * (h0 - 1) / theta1^2;
        base = 1 + term1 + term2;
        if base > 0
            value = theta1 * base^(1 / h0);
        elseif isfinite(base)
            % Outside the range of the approximation: Box's scaled chi-square.
            value = theta2 / theta1 * ...
                patworks.outliers.internal.chiSquareQuantile(confidence, theta1^2 / theta2);
        else
            value = NaN;
        end
    end
    value = unit * value;
end
