function [span, rank] = orthogonalSpan(X, A, magnitude)
    %orthogonalSpan - Exact A-dimensional span of the rows that define a model
    %   [SPAN, RANK] = orthogonalSpan(X, A) returns the centred numerical
    %   rank RANK of the rows of X and, when RANK equals A, the struct SPAN
    %   with fields Basis (p-by-A orthonormal right singular vectors of
    %   X - mean(X)), SingularValues (1-by-A), Center (mean(X)), Magnitude
    %   (largest absolute entry the rows were computed from) and NumRows;
    %   otherwise SPAN = []. X holds the rows that define a model's subspace
    %   and centre (all calibration rows, the MCD reweighted rows or the
    %   ROBPCA refined subset). When they have rank A, the model's
    %   projector is the identity on span(Basis) in exact arithmetic, so a
    %   row's orthogonal distance is its distance to that affine span
    %   (patworks.internal.robust.orthogonalDistance).
    %
    %   [SPAN, RANK] = orthogonalSpan(X, A, M) takes the per-row magnitude
    %   M of the data the rows of X were computed from (for the ROBPCA
    %   scores Z = (X - mean(X))*V: max(|x|, |mean(X)|)); the default is
    %   max(abs(X), [], 2).
    %
    %   Rank threshold: singular values at most
    %       max(max(n,p)*eps(s1), 4*sqrt(n*p)*eps(max(M)))
    %   are rounding. The first term is the threshold of centeredRank (the
    %   backward error of the SVD). The second covers the entries' own
    %   rounding, which scales with their magnitude and not with the
    %   centred spread: storage and centring perturb every entry by at most
    %   about 1.5*eps(max(M)), a matrix of Frobenius norm at most
    %   1.5*sqrt(n*p)*eps(max(M)), which by Weyl's inequality moves every
    %   singular value by no more than that. Without it, offset spectra
    %   (offset 1, variation 0.01) count that rounding as extra rank.
    %
    %   See also patworks.internal.robust.orthogonalDistance,
    %   patworks.internal.robust.centeredRank
    [n, p] = size(X);
    if nargin < 3 || isempty(magnitude)
        magnitude = max(abs(X), [], 2);
    end
    span = [];
    rank = 0;
    if n < 2
        return
    end
    center = mean(X, 1);
    [~, S, V] = svd(X - center, 'econ');
    values = diag(S);
    if isempty(values) || values(1) <= 0
        return
    end
    largest = max(magnitude, [], 'all');
    threshold = max(max(n, p) * eps(values(1)), 4 * sqrt(n * p) * eps(largest));
    rank = nnz(values > threshold);
    if A < 1 || rank ~= A
        return
    end
    span = struct('Basis', V(:, 1:A), 'SingularValues', reshape(values(1:A), 1, []), ...
        'Center', center, 'Magnitude', largest, 'NumRows', n);
end
