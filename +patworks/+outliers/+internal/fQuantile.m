function value = fQuantile(probability, numerator, denominator)
    %fQuantile - Evaluate an F quantile using base MATLAB's inverse beta
    if numerator <= 0 || denominator <= 0 || ...
            ~isfinite(numerator) || ~isfinite(denominator)
        value = NaN;
        return
    end
    beta = betaincinv(probability,numerator/2,denominator/2);
    value = (denominator/numerator)*beta/(1-beta);
end
