function rho = projectionRoundingLevel(X, rank, rotations, loadings)
    %projectionRoundingLevel - Relative orthogonal distance of the model's own span
    %   RHO = projectionRoundingLevel(X, RANK, R, P) is 0 unless the centred
    %   rank RANK of the calibration X equals the number of components
    %   A = size(R, 2). Then every calibration row lies in the A-dimensional
    %   span of X - mean(X), its orthogonal distance ||d - d*R*P'|| is
    %   rounding noise, and RHO = ||V' - (V'*R)*P'||_2, with V the p-by-A
    %   orthonormal basis of that span (right singular vectors), bounds
    %   OD/||d|| for every row d in the span. The bound grows with the
    %   conditioning of the robust scatter and can be many orders above
    %   eps, so a tolerance from the row magnitude alone does not cover it.
    %
    %   See also patworks.internal.robust.orthogonalTolerance
    A = size(rotations, 2);
    rho = 0;
    if A == 0 || rank ~= A
        return
    end
    [~, ~, V] = svd(X - mean(X, 1), 'econ');
    basis = V(:, 1:A).';
    rho = norm(basis - (basis * rotations) * loadings.');
end
