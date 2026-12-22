function undefined = undefinedSlope(X, weights, slopes, operatorRow)
    %undefinedSlope - Spectra for which a scatter regression has no slope
    %   U = undefinedSlope(X, W, B, H) is true for the rows of X whose fitted
    %   slope B against the reference is rounding noise: the channels with
    %   nonzero weight W are flat (the intercept fits them exactly), or B is
    %   within p*eps of the absolute sum of its own terms, B = (x.*W)*H.',
    %   as for a spectrum that the baseline terms reproduce. Dividing by
    %   such a slope returns amplified noise. The generated Python and Java
    %   refuse the same rows.
    %
    %   See also flatRows, patworks.preprocessing.MSC, patworks.preprocessing.EMSC
    flat = patworks.preprocessing.internal.flatRows(X(:, weights ~= 0));
    termSum = abs(X .* weights) * abs(operatorRow(:));
    undefined = flat | abs(slopes) <= size(X, 2) * eps * termSum;
end
