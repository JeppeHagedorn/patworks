function zero = nearZeroFactor(factor, X, span)
    %nearZeroFactor - Divisors at round-off level relative to each spectrum
    %   ZERO = nearZeroFactor(F, X) is true for the rows of X whose divisor F
    %   satisfies |F| <= p*eps(max|x|), p the number of variables: zero up to
    %   the round-off of a sum over the spectrum, whatever the data scale
    %   (absorbance, derivatives around 1e-5, counts around 1e5). An all-zero
    %   spectrum always counts as zero.
    %
    %   ZERO = nearZeroFactor(F, X, SPAN) multiplies the tolerance by SPAN,
    %   for factors that carry axis units (band areas: SPAN = axis width).
    %
    %   See also patworks.preprocessing.PeakNormalizer,
    %   patworks.preprocessing.BandNormalizer
    arguments
        factor (:,1) double
        X double
        span (1,1) double = 1
    end
    scale = max(abs(X), [], 2);
    zero = abs(factor) <= size(X, 2) * eps(scale) * abs(span);
end
