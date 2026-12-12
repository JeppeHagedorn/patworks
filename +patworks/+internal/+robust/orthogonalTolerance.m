function tolerance = orthogonalTolerance(X, center, roundingLevel)
    %orthogonalTolerance - Per-row rounding level of an orthogonal distance
    %   TOL = orthogonalTolerance(X, CENTER, RHO) returns, for every row
    %   x_i of X with deviation d_i = x_i - CENTER,
    %       TOL_i = 64*sqrt(p)*eps(s_i) + 2*RHO*||d_i||,
    %   s_i = max(|x_i|, |d_i|, |CENTER|) (largest absolute entry). The first
    %   term is the rounding of the row and of the centring; the second the
    %   projection error of the model on its own span, RHO from
    %   patworks.internal.robust.projectionRoundingLevel (0 unless X has
    %   centred rank equal to the number of components). An orthogonal
    %   distance at most TOL_i is rounding noise and counts as 0.
    %
    %   See also patworks.internal.robust.projectionRoundingLevel,
    %   patworks.internal.robust.rsimpls
    deviations = X - center;
    magnitude = max([max(abs(X), [], 2), max(abs(deviations), [], 2), ...
        repmat(max(abs(center), [], 'all'), size(X, 1), 1)], [], 2);
    tolerance = 64 * sqrt(size(X, 2)) * eps(magnitude) + ...
        2 * roundingLevel * sqrt(sum(deviations .^ 2, 2));
end
