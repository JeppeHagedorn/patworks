function values = twoLevelFactorial(numFactors)
    %twoLevelFactorial - Rows of the two-level full factorial in standard order
    %   VALUES = twoLevelFactorial(K) returns the 2^K-by-K matrix of -1 and +1
    %   that holds every combination once: binary counting with the first
    %   factor slowest and -1 before +1, so row 1 is all -1 and row 2 differs
    %   from it in the last factor. K = 0 gives a 1-by-0 matrix.
    %
    %   The fractional factorial, central composite and Box-Behnken designs of
    %   patworks.doe.design are built from these rows, so the order fixes the
    %   run IDs of their plans. The caller checks the run count 2^K against
    %   its budget first: nothing is refused here.
    %
    %   References:
    %     Box, G.E.P. and Hunter, J.S. (1961). The 2^(k-p) fractional
    %       factorial designs. Technometrics 3, 311-351.
    %
    %   See also patworks.doe.design
    rows = (0:2^numFactors-1).';
    % Factor c is bit K-c of the row number (exact in double up to K = 52).
    values = 2*mod(floor(rows./2.^(numFactors-1:-1:0)), 2) - 1;
end
