function [eigenvalues, unit] = scaleResidualSpectrum(eigenvalues)
    %scaleResidualSpectrum - Bring extreme residual eigenvalues into range
    %   [L, UNIT] = scaleResidualSpectrum(L) divides the eigenvalues by a
    %   power of two UNIT when the largest is outside 2^-200 to 2^200. The
    %   parametric Q limits are proportional to L but use its squares
    %   (scaled chi-square) and fourth powers (Jackson-Mudholkar), which
    %   can overflow or vanish there. Other eigenvalues are returned
    %   unchanged with UNIT = 1.
    %
    %   See also patworks.outliers.QResiduals
    unit = 1;
    [~, exponent] = log2(max(eigenvalues));
    if abs(exponent) > 200
        unit = pow2(exponent - 1);
        eigenvalues = eigenvalues / unit;
    end
end
