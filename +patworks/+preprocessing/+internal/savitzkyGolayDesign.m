function [design, half] = savitzkyGolayDesign(windowLength, polyorder)
    %savitzkyGolayDesign - Polynomial design of a Savitzky-Golay window on scaled offsets
    %   [A, HALF] = savitzkyGolayDesign(W, P) returns the W-by-(P+1) design
    %   A(j,k+1) = u_j^k with u_j = (j - HALF)/HALF for j = 0..W-1 and
    %   HALF = (W-1)/2, so that u runs from -1 to 1 (W >= 3). A D-th
    %   derivative in u divided by HALF^D is the derivative per variable
    %   step.
    %
    %   Error patworks:preprocessing:InvalidPolynomialOrder when the
    %   smallest singular value of A is at most 1e-10 times the largest: the
    %   relative error of the filter coefficients grows with that condition
    %   number, so such a filter could be rounding noise. Orders up to 22 are
    %   accepted on every window; the first order refused is 23 on a
    %   24-point window and 28 from about 80 points on. SavGol calls this
    %   when the step is made, savitzkyGolayCore when it filters.
    %
    %   See also savitzkyGolayCore, patworks.preprocessing.SavGol
    half = (windowLength - 1) / 2;
    offsets = ((0:windowLength-1).' - half) / half;
    design = offsets.^(0:polyorder);
    singular = svd(design);
    if singular(end) <= 1e-10 * singular(1)
        error('patworks:preprocessing:InvalidPolynomialOrder', ...
            ['PolyOrder %d cannot be fitted reliably in double precision on a ' ...
            '%d-point window; use a lower order.'], polyorder, windowLength);
    end
end
