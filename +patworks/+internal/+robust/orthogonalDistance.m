function [od, tolerance] = orthogonalDistance(X, center, rotations, loadings, span, legacyLevel, magnitude)
    %orthogonalDistance - Orthogonal distances of a latent model and their rounding level
    %   [OD, TOL] = orthogonalDistance(X, CENTER, R, P, SPAN) returns, for
    %   every row x_i of X with deviation d_i = x_i - CENTER, its orthogonal
    %   distance OD_i and the rounding level TOL_i at or below which OD_i
    %   is rounding noise and counts as 0 (then compared with the cutoff).
    %
    %   With SPAN (patworks.internal.robust.orthogonalSpan: the rows that
    %   define the model have rank A, basis B) the model's projector R*P'
    %   is the identity on span(B) in exact arithmetic and R lies in it, so
    %   the model's OD ||d - d*R*P'|| equals the distance to the span,
    %       OD_i = ||d_i - (d_i*B)*B'||,
    %   which is what is returned. The model's error on the span (from
    %   eigenvectors or SIMPLS weights, accurate only to eps*cond^2 in a
    %   weak direction) is a known numerical artifact, removed rather than
    %   tolerated: an off-span deviation keeps its full size. TOL_i is the
    %   rounding of what this computation touched:
    %       TOL_i = 64*eps*( sqrt(p)*m_i + s*sum_j |c_ij|/sigma_j ),
    %   m_i = max(|x_i|, |d_i|, |CENTER|, SPAN.Magnitude) (largest absolute
    %   entries: the row, its centring and the rows the centre and B were
    %   computed from), c_i = d_i*B its coordinates, sigma the singular
    %   values of the defining rows and s = sigma_1 + sqrt(N*p)*
    %   SPAN.Magnitude the size of the backward error of their centring and
    %   SVD, which tilts basis vector j by at most about s*eps/sigma_j
    %   (Wedin). The factor 64 covers the constants of these bounds and the
    %   growth of the summations in the products d*B (the span's centre is a
    %   two-pass mean, accurate to about eps(SPAN.Magnitude)); in emulations of rank-A data with offsets up to
    %   1e4, gross outliers up to 1e6 and conditioning up to 1e5 the
    %   largest OD of an in-span row was below 0.02*TOL.
    %
    %   Without SPAN (data of rank above A) OD_i = ||d_i - (d_i*R)*P'|| and
    %       TOL_i = 64*sqrt(p)*eps(m_i)*(1 + ||R*P'||_2),
    %   m_i = max(|x_i|, |d_i|, |CENTER|): the row's rounding carried
    %   through the projection. [..] = orthogonalDistance(X, CENTER, R, P,
    %   [], RHO) adds 2*RHO*||d_i||, the rule of models saved by PATworks
    %   1.0.0, which store the scalar OrthogonalRoundingLevel RHO but no
    %   span.
    %
    %   [..] = orthogonalDistance(.., M) takes the per-row magnitude M of
    %   the data X was computed from (see orthogonalSpan) instead of
    %   max(abs(X), [], 2).
    %
    %   See also patworks.internal.robust.orthogonalSpan,
    %   patworks.internal.robust.robpca, patworks.internal.robust.rsimpls
    [n, p] = size(X);
    if nargin < 5
        span = [];
    end
    if nargin < 6 || isempty(legacyLevel)
        legacyLevel = 0;
    end
    if nargin < 7 || isempty(magnitude)
        magnitude = max(abs(X), [], 2);
    end
    deviations = X - center;
    magnitude = max([reshape(magnitude, [], 1), max(abs(deviations), [], 2), ...
        repmat(max(abs(center), [], 'all'), n, 1)], [], 2);
    if ~isempty(span)
        basis = span.Basis;
        coordinates = deviations * basis;
        od = sqrt(sum((deviations - coordinates * basis.') .^ 2, 2));
        magnitude = max(magnitude, span.Magnitude);
        scale = span.SingularValues(1) + sqrt(span.NumRows * p) * span.Magnitude;
        tolerance = 64 * eps * (sqrt(p) * magnitude + ...
            scale * sum(abs(coordinates) ./ span.SingularValues, 2));
    else
        od = sqrt(sum((deviations - (deviations * rotations) * loadings.') .^ 2, 2));
        % ||R*P'||_2 from the A-by-A triangular factors.
        [~, rotationFactor] = qr(rotations, 0);
        [~, loadingFactor] = qr(loadings, 0);
        tolerance = 64 * sqrt(p) * eps(magnitude) * (1 + norm(rotationFactor * loadingFactor.'));
        if legacyLevel > 0
            tolerance = tolerance + 2 * legacyLevel * sqrt(sum(deviations .^ 2, 2));
        end
    end
end
