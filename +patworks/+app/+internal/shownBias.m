function bias = shownBias(bias, reference)
    %shownBias - A mean residual as the windows print it: 0 when it is rounding noise
    %   B = patworks.app.internal.shownBias(BIAS, REFERENCE) returns BIAS
    %   with every value of at most 1e-12 times the largest absolute value
    %   of REFERENCE (the reference values of the response, NaN left out)
    %   set to 0. The mean residual of a least-squares fit with an intercept
    %   is zero in theory; the 1e-16 or so left by rounding differs between
    %   machines and reads like a result. The threshold is the relative
    %   accuracy of the response itself (about 4500 times eps), far below
    %   any bias that could be measured, so a real bias is never hidden.
    %   For display only: results and exported tables keep the value.
    %
    %   Without a finite REFERENCE nothing is changed.
    %
    %   Example:
    %       patworks.app.internal.shownBias([-2.5e-16 3e-6], [4.2 18.8])   % 0 3e-6
    %
    %   See also patworks.metrics.regressionStatistics

    arguments
        bias double
        reference double
    end
    scale = max(abs(reference(isfinite(reference))));
    if ~isempty(scale)
        bias(abs(bias) <= 1e-12 * scale) = 0;
    end
end
