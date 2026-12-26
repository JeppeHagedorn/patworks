function [coefficients, numericalRank] = linearSolve(A, B)
    %linearSolve - Solve dense least squares with a rank-aware SVD
    %   Z = linearSolve(A,B) returns minimum-norm least squares solutions.
    %   [Z,R] also returns the retained numerical rank.
    %
    %   See also linearFactors, svd, pinv
    factors = patworks.regression.internal.linearFactors(A);
    numericalRank = factors.Rank;
    if numericalRank == 0
        coefficients = zeros(size(A, 2), size(B, 2));
        return
    end
    coefficients = factors.V * ((factors.U.' * B) ./ factors.Singular);
end
