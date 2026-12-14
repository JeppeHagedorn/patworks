function tolerance = orthogonalTolerance(X, center, rotations, loadings, basis, legacyLevel)
    %orthogonalTolerance - Per-row rounding level of an orthogonal distance
    %   TOL = orthogonalTolerance(X, CENTER, R, P, B) returns, for every row
    %   x_i of X with deviation d_i = x_i - CENTER and orthogonal distance
    %   OD_i = ||d_i - (d_i*R)*P'||,
    %       TOL_i = 64*sqrt(p)*eps(s_i)*(1 + ||R*P'||_2)
    %               + 2*||(d_i*B)*(B' - (B'*R)*P')||,
    %   s_i = max(|x_i|, |d_i|, |CENTER|) (largest absolute entry). The first
    %   term is the rounding of the row and of the centring, carried through
    %   the projection; the second is the model's own projection error on
    %   the row's coordinates in the span the model was fitted to, B from
    %   patworks.internal.robust.projectionRoundingLevel (empty unless
    %   that span has exactly as many dimensions as the model: the term is
    %   then 0). Both are bounds on what rounding can produce for a row in
    %   that span: a row off it by more than its rounding has an OD above
    %   TOL_i. An orthogonal distance at most TOL_i is rounding noise and
    %   counts as 0.
    %
    %   TOL = orthogonalTolerance(X, CENTER, R, P, [], RHO) is the rule of
    %   models saved by PATworks 1.0.0, which store the scalar level RHO
    %   but no basis: the second term is 2*RHO*||d_i||.
    %
    %   See also patworks.internal.robust.projectionRoundingLevel,
    %   patworks.internal.robust.rsimpls, patworks.internal.robust.robpca
    if nargin < 5
        basis = [];
    end
    if nargin < 6
        legacyLevel = 0;
    end
    deviations = X - center;
    magnitude = max([max(abs(X), [], 2), max(abs(deviations), [], 2), ...
        repmat(max(abs(center), [], 'all'), size(X, 1), 1)], [], 2);
    % ||R*P'||_2 from the A-by-A triangular factors.
    [~, rotationFactor] = qr(rotations, 0);
    [~, loadingFactor] = qr(loadings, 0);
    amplification = 1 + norm(rotationFactor * loadingFactor.');
    tolerance = 64 * sqrt(size(X, 2)) * eps(magnitude) * amplification;
    if ~isempty(basis)
        spanError = basis.' - (basis.' * rotations) * loadings.';
        tolerance = tolerance + 2 * sqrt(sum(((deviations * basis) * spanError) .^ 2, 2));
    elseif legacyLevel > 0
        tolerance = tolerance + 2 * legacyLevel * sqrt(sum(deviations .^ 2, 2));
    end
end
