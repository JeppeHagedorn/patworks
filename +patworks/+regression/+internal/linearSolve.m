function [coefficients, numericalRank] = linearSolve(A, B)
    %linearSolve - Solve dense least squares with a rank-aware SVD
    %   Z = linearSolve(A,B) returns minimum-norm least squares solutions.
    %   [Z,R] also returns the retained numerical rank.
    %
    %   See also svd, pinv
    [U, S, V] = svd(A, 'econ');
    singular = diag(S);
    if isempty(singular)
        numericalRank = 0;
        coefficients = zeros(size(A, 2), size(B, 2));
        return
    end
    tolerance = max(size(A)) * eps(max(singular));
    numericalRank = nnz(singular > tolerance);
    if numericalRank == 0
        coefficients = zeros(size(A, 2), size(B, 2));
        return
    end
    retained = 1:numericalRank;
    coefficients = V(:, retained) * ((U(:, retained).' * B) ./ singular(retained));
end
