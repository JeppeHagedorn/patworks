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
    %       max(max(n,p)*eps(s1), (4 + 4*log2(n))*sqrt(n*p)*eps(max(M)))
    %   are rounding. The first term is the threshold of centeredRank (the
    %   backward error of the SVD). The second covers the entries' own
    %   rounding, which scales with their magnitude and not with the
    %   centred spread (without it, offset spectra with offset 1 and
    %   variation 0.01 count that rounding as extra rank). Storage and the
    %   centring subtraction perturb every entry by at most about
    %   1.5*eps(max(M)), a matrix of Frobenius norm at most
    %   1.5*sqrt(n*p)*eps(max(M)). The rounding delta of the column means
    %   adds the rank-one matrix 1*delta' of norm sqrt(n)*||delta||; a sum
    %   of n terms of size at most max(M) has relative error about
    %   log2(n)*eps for pairwise summation and grows like sqrt(n)*eps for
    %   a sequential one with random rounding, so ||delta|| is taken as at
    %   most 4*log2(n)*sqrt(p)*eps(max(M)) (for n = 1000 that is 40, above
    %   the 18 of a sequential sum). By Weyl's inequality these move every
    %   singular value by no more than their norms. A genuine direction is
    %   still counted unless it is this small: with n = p = 1000 and
    %   max(M) = 1e4 the threshold is 8e-8, while a direction whose row
    %   coefficients have size 1e-10*max(M) has a singular value of about
    %   3e-5.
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
    threshold = max(max(n, p) * eps(values(1)), (4 + 4 * log2(n)) * sqrt(n * p) * eps(largest));
    rank = nnz(values > threshold);
    if A < 1 || rank ~= A
        return
    end
    span = struct('Basis', V(:, 1:A), 'SingularValues', reshape(values(1:A), 1, []), ...
        'Center', center, 'Magnitude', largest, 'NumRows', n);
end
