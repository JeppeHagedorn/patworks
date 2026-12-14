function span = consistentSpan(span, loadings, center, magnitude)
    %consistentSpan - Keep a span only when the model agrees with it
    %   SPAN = consistentSpan(SPAN, P, CENTER, M) returns SPAN (from
    %   patworks.internal.robust.orthogonalSpan) when the model with
    %   loadings P (p-by-A; RobustPCA's loadings, RobustPLS's X loadings)
    %   and centre CENTER lies on it up to rounding, and [] otherwise, so
    %   that orthogonal distances fall back to the model's own
    %   (orthogonalDistance without a span). M is the largest absolute
    %   entry the centre was computed from (the mean over every row).
    %
    %   The span is the model's in exact arithmetic only if the rows that
    %   formed it are the rows that formed the model. Two checks guard
    %   against any mismatch (for example rows that a reweighting kept
    %   but the estimate did not use):
    %       ||B' - (B'*Q)*Q'||_2 <= tau,  Q an orthonormal basis of P,
    %       ||c - (c*B)*B'|| <= 64*sqrt(p)*eps*M + tau*||c||,
    %   c = CENTER - SPAN.Center, tau = 64*p*eps*(sigma_1/sigma_A)^2 with
    %   sigma the singular values of the span's rows. The loadings come
    %   from a covariance matrix of those rows (eigenvectors, or SIMPLS
    %   loadings S*R), whose computed value has a backward error of about
    %   p*eps*||S||; by Davis and Kahan its leading A-dimensional subspace
    %   then moves by at most about p*eps*||S||/lambda_A =
    %   p*eps*(sigma_1/sigma_A)^2, and the basis B, from an SVD, by less
    %   (eps*sigma_1/sigma_A). The centre's distance to the span is the
    %   rounding of its mean (the first term) plus a shift along the
    %   model's directions, off the span by at most tau times its size. The
    %   factor 64 covers the constants of these bounds. A real mismatch is
    %   far larger: a reweighted subset that differs from the raw MCD
    %   subset by 5 of 75 rows gave 0.014 for the first check and a centre
    %   0.029 off the span, against tau of about 1e-12.
    %
    %   See also patworks.internal.robust.orthogonalSpan,
    %   patworks.internal.robust.orthogonalDistance
    if isempty(span)
        return
    end
    basis = span.Basis;
    p = size(basis, 1);
    tau = 64 * p * eps * (span.SingularValues(1) / span.SingularValues(end)) ^ 2;
    [Q, ~] = qr(loadings, 0);
    subspaceError = norm(basis.' - (basis.' * Q) * Q.');
    shift = center - span.Center;
    offSpan = norm(shift - (shift * basis) * basis.');
    if ~(subspaceError <= tau && offSpan <= 64 * sqrt(p) * eps * magnitude + tau * norm(shift))
        span = [];
    end
end
