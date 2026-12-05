function [value, h0] = jacksonMudholkar(eigenvalues, confidence)
    %jacksonMudholkar - Approximate the upper limit of squared residuals
    theta1 = sum(eigenvalues);
    theta2 = sum(eigenvalues.^2);
    theta3 = sum(eigenvalues.^3);
    z = sqrt(2) * erfinv(2 * confidence - 1);
    h0 = 1 - (2 * theta1 * theta3) / (3 * theta2^2);
    if abs(h0) < 1e-6
        value = theta1 * exp(z * sqrt(2 * theta2) / theta1);
    else
        term1 = z * sqrt(2 * theta2 * h0^2) / theta1;
        term2 = theta2 * h0 * (h0 - 1) / theta1^2;
        value = theta1 * (1 + term1 + term2)^(1 / h0);
        if ~isreal(value)
            value = NaN;
        end
    end
end
