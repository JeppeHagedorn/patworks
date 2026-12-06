function X = waveletReconstruct(coeffs)
    %waveletReconstruct - Invert waveletDecompose
    %   X = waveletReconstruct(C) rebuilds the rows from the coefficients C
    %   returned by waveletDecompose (possibly with thresholded Details).
    %   Each synthesis step is the transpose of the orthogonal analysis step,
    %   so waveletReconstruct(waveletDecompose(X, ...)) equals X up to
    %   round-off.
    %
    %   See also waveletDecompose, patworks.preprocessing.WaveletDenoiser
    arguments
        coeffs (1,1) struct
    end
    h = coeffs.Filter;
    filterLength = numel(h);
    g = fliplr(h) .* (-1).^(0:filterLength-1);
    X = coeffs.Approximation;
    for level = numel(coeffs.Details):-1:1
        X = synthesisStep(X, coeffs.Details{level}, h, g);
        X = X(:, 1:coeffs.Lengths(level));
    end
    X = X(:, 1:coeffs.OriginalLength);
end

function X = synthesisStep(approximation, detail, h, g)
    half = size(approximation, 2);
    n = 2 * half;
    m = 0:half-1;
    X = zeros(size(approximation, 1), n);
    for k = 1:numel(h)
        % For fixed k the indices are distinct, so no accumulation is lost.
        index = mod(2*m + k - 1, n) + 1;
        X(:, index) = X(:, index) + h(k) * approximation + g(k) * detail;
    end
end
