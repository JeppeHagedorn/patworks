function refined = orthogonalRefinement(Z, initialSubset, k, h)
    %orthogonalRefinement - ROBPCA subset refinement by orthogonal distance
    %   REFINED = orthogonalRefinement(Z, INITIAL, K, H) returns an N-by-1
    %   logical mask: the rows of Z (N-by-R, R > K) whose orthogonal
    %   distance to the K-dimensional subspace of the rows INITIAL is at
    %   most the Wilson-Hilferty 97.5% cutoff of those distances, the
    %   univariate MCD of OD^(2/3) on H points (Hubert, Rousseeuw & Vanden
    %   Branden 2005, sec. 3, the step that refines the initial subspace).
    %   If K or fewer rows pass, REFINED is INITIAL.
    %
    %   The subspace is spanned by the leading right singular vectors of
    %   the centred INITIAL rows, accurate to eps times their condition
    %   number; eigenvectors of their covariance are accurate only to eps
    %   times its square in a weak direction. An OD at most its row's
    %   rounding level (patworks.internal.robust.orthogonalTolerance) is 0
    %   before the cutoff. When the INITIAL rows have centred rank K that
    %   level includes the subspace's projection error on the row's
    %   coordinates in their span, which for these vectors is rounding
    %   only: rows of an exact-fit initial subset all pass, and rows off
    %   its span by more than their rounding keep their distance.
    %
    %   See also patworks.internal.robust.robpca,
    %   patworks.internal.robust.orthogonalTolerance
    n = size(Z, 1);
    subset = Z(initialSubset, :);
    center = mean(subset, 1);
    [~, ~, vectors] = svd(subset - center, 'econ');
    vectors = vectors(:, 1:k);
    deviations = Z - center;
    residual = deviations - (deviations * vectors) * vectors.';
    od = sqrt(sum(residual .^ 2, 2));
    [~, basis] = patworks.internal.robust.projectionRoundingLevel(subset, ...
        patworks.internal.robust.centeredRank(subset), vectors, vectors);
    od(od <= patworks.internal.robust.orthogonalTolerance(Z, center, vectors, vectors, basis)) = 0;
    [location, scale] = patworks.internal.robust.uniMCD(od .^ (2 / 3), h);
    limit = max(location + scale * patworks.internal.robust.normalQuantile(0.975), 0) ^ (3 / 2);
    refined = od <= limit;
    if nnz(refined) <= k
        refined = false(n, 1);
        refined(initialSubset) = true;
    end
end
