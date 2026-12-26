function factors = linearFactors(A)
    %linearFactors - Rank-aware singular factors of a least squares design
    %   F = linearFactors(A) returns a struct with the singular triplets of A
    %   above max(size(A))*eps(max(singular values)): U (M-by-R), Singular
    %   (R-by-1), V (N-by-R) and Rank (R). The minimum-norm solution of
    %   A*Z ~ B is F.V*((F.U.'*B)./F.Singular), so one factorisation serves
    %   any number of right-hand sides.
    %
    %   See also linearSolve, mixtureStepwise, svd
    [U, S, V] = svd(A, 'econ');
    singular = diag(S);
    numericalRank = 0;
    if ~isempty(singular)
        tolerance = max(size(A)) * eps(max(singular));
        numericalRank = nnz(singular > tolerance);
    end
    retained = 1:numericalRank;
    factors = struct('U', U(:, retained), ...
        'Singular', reshape(singular(retained), [], 1), ...
        'V', V(:, retained), 'Rank', numericalRank);
end
