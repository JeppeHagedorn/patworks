function [span, rank] = orthogonalSpan(X, A, magnitude)
    %orthogonalSpan - Exact A-dimensional span of the rows that define a model
    %   [SPAN, RANK] = orthogonalSpan(X, A) returns the centred numerical
    %   rank RANK of the rows of X and, when RANK equals A, the struct SPAN
    %   with fields Basis (p-by-A orthonormal right singular vectors of
    %   X - mean(X)), SingularValues (1-by-A), Center (mean(X), see below), Magnitude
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
    %   Center is a corrected two-pass mean, m = mean(X); m = m + mean(X - m).
    %   A one-pass mean of n entries of size up to max(M) is off by up to
    %   about log2(n)*eps*max(M) when summed pairwise and sqrt(n)*eps*max(M)
    %   (random rounding) or n*eps*max(M) when summed sequentially; MATLAB's
    %   order is not documented. The correction sums the deviations X - m,
    %   whose size is the spread, so the centre is within about
    %   eps(max(M)) of the exact mean (the rounding of the final addition)
    %   plus n*eps times the spread, whatever the order.
    %
    %   Rank threshold: singular values at most
    %       max(max(n,p)*eps(s1), 8*sqrt(n*p)*eps(max(M)))
    %   are rounding. The first term is the threshold of centeredRank (the
    %   backward error of the SVD); it also covers the second pass's error,
    %   n*eps times the spread, whose rank-one matrix has a norm of about
    %   n*sqrt(p)*eps*spread, at most about eps*n*s1. The second term
    %   covers the entries' own rounding, which scales with their magnitude
    %   and not with the centred spread: storage (0.5*eps(max(M)) per
    %   entry), the centring subtraction (1) and the centre's own error
    %   (1, a rank-one matrix 1*delta'), at most 2.5*sqrt(n*p)*eps(max(M))
    %   by Weyl's inequality, so the factor 8 leaves a margin of 3. In
    %   emulations of exact rank-2 data with offsets up to 1e8 and up to
    %   2e5 rows, the third singular value stayed below 0.05 of the
    %   threshold; a one-pass mean with the earlier factor 4 counted rank 3.
    %   Without this term, offset spectra (offset 1, variation 0.01) count
    %   the rounding as extra rank. A genuine direction still counts unless
    %   it is this small: with n = 5e4, p = 10 and max(M) = 1e8 the
    %   threshold is about 8e-5, while a direction whose row coefficients
    %   are 1e-10*max(M) has a singular value of about 2.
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
    center = center + mean(X - center, 1);
    [~, S, V] = svd(X - center, 'econ');
    values = diag(S);
    if isempty(values) || values(1) <= 0
        return
    end
    largest = max(magnitude, [], 'all');
    threshold = max(max(n, p) * eps(values(1)), 8 * sqrt(n * p) * eps(largest));
    rank = nnz(values > threshold);
    if A < 1 || rank ~= A
        return
    end
    span = struct('Basis', V(:, 1:A), 'SingularValues', reshape(values(1:A), 1, []), ...
        'Center', center, 'Magnitude', largest, 'NumRows', n);
end
