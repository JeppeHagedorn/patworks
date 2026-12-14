function [rho, basis] = projectionRoundingLevel(X, rank, rotations, loadings)
    %projectionRoundingLevel - Projection error of a model on the span it was fitted to
    %   [RHO, B] = projectionRoundingLevel(X, RANK, R, P) is (0, []) unless
    %   the centred rank RANK of X equals the number of components
    %   A = size(R, 2). X holds the rows the model's subspace was fitted to
    %   (all calibration rows, or the subset that defines the subspace).
    %   Then every row of X lies in the A-dimensional span of X - mean(X),
    %   and B is the p-by-A orthonormal basis of that span (right singular
    %   vectors). A row with deviation d = x - mx in that span has the
    %   orthogonal distance ||(d*B)*E|| up to rounding, E = B' - (B'*R)*P',
    %   and RHO = ||E||_2 bounds OD/||d|| over all such rows.
    %
    %   RHO is a worst case over every direction of the span. When R and P
    %   come from a scatter matrix (eigenvectors, SIMPLS weights), the error
    %   in a weak direction grows with the square of the conditioning and
    %   RHO can reach 1 or more, although rows have small coordinates in
    %   that direction. A tolerance of 2*RHO*||d|| would then hide rows far
    %   off the span, so orthogonalTolerance uses the row's own
    %   ||(d*B)*E|| with B instead of RHO. RHO is reported, not used.
    %
    %   See also patworks.internal.robust.orthogonalTolerance
    A = size(rotations, 2);
    rho = 0;
    basis = zeros(size(X, 2), 0);
    if A == 0 || rank ~= A
        return
    end
    [~, ~, V] = svd(X - mean(X, 1), 'econ');
    basis = V(:, 1:A);
    rho = norm(basis.' - (basis.' * rotations) * loadings.');
end
