function coeffs = waveletDecompose(X, h, levels, extension)
    %waveletDecompose - Multilevel orthogonal discrete wavelet transform of rows
    %   C = waveletDecompose(X, H, LEVELS, EXTENSION) transforms every row of
    %   X with the orthogonal filter pair (H, its quadrature mirror G) over
    %   LEVELS levels (Mallat 1989). Each level is a circular convolution
    %   followed by downsampling by two, so it is an orthogonal map and
    %   waveletReconstruct inverts it exactly (up to round-off). EXTENSION:
    %       "periodic"  - the row is treated as periodic
    %       "symmetric" - the row and its mirror image are transformed as one
    %                     period (half-sample symmetric extension), which avoids
    %                     the jump between the two ends
    %   A level whose input has odd length repeats its last value first.
    %   C has fields Approximation (n-by-m), Details (1-by-LEVELS cell, finest
    %   first), Lengths (input length at each level), OriginalLength, Filter
    %   and Extension.
    %
    %   See also waveletReconstruct, waveletFilter,
    %   patworks.preprocessing.WaveletDenoiser
    arguments
        X double
        h (1,:) double
        levels (1,1) double {mustBeInteger, mustBeNonnegative}
        extension (1,1) string {mustBeMember(extension, ["periodic", "symmetric"])}
    end
    originalLength = size(X, 2);
    if extension == "symmetric"
        X = [X, fliplr(X)];
    end
    g = highPass(h);
    details = cell(1, levels);
    lengths = zeros(1, levels);
    approximation = X;
    for level = 1:levels
        lengths(level) = size(approximation, 2);
        if mod(lengths(level), 2) == 1
            approximation = [approximation, approximation(:, end)]; %#ok<AGROW>
        end
        [approximation, details{level}] = analysisStep(approximation, h, g);
    end
    coeffs = struct('Approximation', approximation, 'Details', {details}, ...
        'Lengths', lengths, 'OriginalLength', originalLength, ...
        'Filter', h, 'Extension', extension);
end

function g = highPass(h)
    filterLength = numel(h);
    g = fliplr(h) .* (-1).^(0:filterLength-1);
end

function [approximation, detail] = analysisStep(X, h, g)
    n = size(X, 2);
    half = n / 2;
    m = 0:half-1;
    approximation = zeros(size(X, 1), half);
    detail = zeros(size(X, 1), half);
    for k = 1:numel(h)
        index = mod(2*m + k - 1, n) + 1;
        block = X(:, index);
        approximation = approximation + h(k) * block;
        detail = detail + g(k) * block;
    end
end
