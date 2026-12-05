function d = mahalanobis(E, S, tolerance)
    %mahalanobis - Rank-aware Mahalanobis distances of deviation rows
    %   D = mahalanobis(E,S) returns sqrt(e_i*inv(S)*e_i') for each row e_i
    %   of the N-by-P deviation matrix E and a symmetric positive
    %   semidefinite P-by-P matrix S.
    %
    %   Eigen-directions of S whose variance is at most TOL^2 are treated as
    %   exactly fitted: a row whose component along such a direction exceeds
    %   TOL gets distance Inf, otherwise that component is ignored. The
    %   default TOL is sqrt(P*eps*max(eig(S))).
    %
    %   D = mahalanobis(E,S,TOL) uses an absolute roundoff tolerance in the
    %   units of E: a scalar or one value per row. Per-row tolerances keep
    %   each row's result independent of unrelated rows.
    %
    %   See also patworks.internal.robust.fastMCD
    [n, p] = size(E);
    if n == 0
        d = zeros(0, 1);
        return
    end
    S = (S + S.') / 2;
    [U, L] = eig(S, 'vector');
    L = max(real(L), 0).';
    U = real(U);
    if nargin < 3 || isempty(tolerance)
        tolerance = sqrt(p * eps * max([L 0]));
    end
    tolerance = reshape(tolerance, [], 1) .* ones(n, 1);
    projected = E * U;
    regular = L > tolerance .^ 2;
    squared = projected .^ 2 ./ L;
    squared(~regular) = 0;
    d = sqrt(sum(squared, 2));
    offPlane = any(~regular & abs(projected) > tolerance, 2);
    d(offPlane) = Inf;
end
