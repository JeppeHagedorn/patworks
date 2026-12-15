function refined = orthogonalRefinement(Z, initialSubset, k, h, magnitude)
    %orthogonalRefinement - ROBPCA subset refinement by orthogonal distance
    %   REFINED = orthogonalRefinement(Z, INITIAL, K, H) returns an N-by-1
    %   logical mask: the rows of Z (N-by-R, R > K) whose orthogonal
    %   distance to the K-dimensional affine subspace of the rows INITIAL
    %   is at most the Wilson-Hilferty 97.5% cutoff of those distances, the
    %   univariate MCD of OD^(2/3) on H points (Hubert, Rousseeuw & Vanden
    %   Branden 2005, sec. 3, the step that refines the initial subspace).
    %   If K or fewer rows pass, REFINED is INITIAL.
    %
    %   The subspace is spanned by the leading right singular vectors of
    %   the centred INITIAL rows (accurate to eps times their condition
    %   number; eigenvectors of their covariance are accurate only to eps
    %   times its square in a weak direction). Distances and their rounding
    %   level come from patworks.internal.robust.orthogonalDistance: when
    %   the INITIAL rows have rank K (orthogonalSpan) the distance is to
    %   their exact span, so every row of an exact-fit initial subset
    %   passes and rows off its span keep their distance. An OD at most its
    %   rounding level is 0 before the cutoff.
    %
    %   REFINED = orthogonalRefinement(Z, INITIAL, K, H, M) takes the
    %   per-row magnitude M of the data Z was computed from (ROBPCA passes
    %   max(|x|, |mean(X)|) of the original rows, whose rounding Z carries);
    %   the default is max(abs(Z), [], 2).
    %
    %   See also patworks.internal.robust.robpca,
    %   patworks.internal.robust.orthogonalSpan,
    %   patworks.internal.robust.orthogonalDistance
    n = size(Z, 1);
    if nargin < 5 || isempty(magnitude)
        magnitude = max(abs(Z), [], 2);
    end
    subset = Z(initialSubset, :);
    span = patworks.internal.robust.orthogonalSpan(subset, k, magnitude(initialSubset));
    if isempty(span)
        center = mean(subset, 1);
        [~, ~, vectors] = svd(subset - center, 'econ');
        vectors = vectors(:, 1:k);
    else
        center = span.Center;
        vectors = span.Basis;
    end
    [od, tolerance] = patworks.internal.robust.orthogonalDistance(Z, center, ...
        vectors, vectors, span, 0, magnitude);
    od(od <= tolerance) = 0;
    [location, scale] = patworks.internal.robust.uniMCD(od .^ (2 / 3), h);
    limit = max(location + scale * patworks.internal.robust.normalQuantile(0.975), 0) ^ (3 / 2);
    refined = od <= limit;
    if nnz(refined) <= k
        refined = false(n, 1);
        refined(initialSubset) = true;
    end
end
