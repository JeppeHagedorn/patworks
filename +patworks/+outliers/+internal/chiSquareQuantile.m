function value = chiSquareQuantile(probability, degrees)
    %chiSquareQuantile - Evaluate a chi-square quantile without Statistics
    if degrees <= 0 || ~isfinite(degrees)
        value = NaN;
        return
    end
    value = 2*gammaincinv(probability,degrees/2,'lower');
end
