function flat = flatRows(X)
    %flatRows - Spectra without contrast beyond the rounding of their own values
    %   FLAT = flatRows(X) is true for the rows of X (n-by-p) whose range is
    %   at most p*eps times their largest absolute value: a constant
    %   spectrum, also after a smoothing step has left rounding noise on it.
    %   An exact comparison with a zero standard deviation misses those,
    %   because the mean of p equal values can differ from them in the last
    %   digit. The generated Python and Java apply the same rule (_flat,
    %   flat), so MATLAB and an exported model agree on which spectra have
    %   no defined scatter correction.
    %
    %   See also nearZeroFactor, derivativeZeros
    low = min(X, [], 2);
    high = max(X, [], 2);
    flat = high - low <= size(X, 2) * eps * max(abs(low), abs(high));
end
