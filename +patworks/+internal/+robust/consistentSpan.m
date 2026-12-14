function span = consistentSpan(span, loadings, center, magnitude, scatterNorm)
    %consistentSpan - Keep a span only when the model agrees with it
    %   SPAN = consistentSpan(SPAN, P, CENTER, M) returns SPAN (from
    %   patworks.internal.robust.orthogonalSpan) when the model with
    %   loadings P (p-by-A; RobustPCA's loadings, RobustPLS's X loadings)
    %   and centre CENTER lies on it up to rounding, and [] otherwise, so
    %   that orthogonal distances fall back to the model's own
    %   (orthogonalDistance without a span). M is the largest absolute
    %   entry of all the data the loadings and centre were computed from
    %   (every row, and Y for RobustPLS, whose scatter is joint).
    %   SPAN = consistentSpan(.., S) gives the norm S of the scatter matrix
    %   the loadings came from (RobustPLS: the joint [X Y] scatter); the
    %   default is that of the span's rows, sigma_1^2/(N-1).
    %
    %   The span is the model's in exact arithmetic only if the rows that
    %   formed it are the rows that formed the model. Two checks guard
    %   against any mismatch (for example rows that a reweighting kept
    %   but the estimate did not use):
    %       ||B' - (B'*Q)*Q'||_2 <= tau,  Q an orthonormal basis of P,
    %       ||c - (c*B)*B'|| <= 64*sqrt(p)*eps*M + tau*||c||,
    %   c = CENTER - SPAN.Center, with
    %       tau = 64*eps*(p*S/lambda_A + sqrt(N*p)*M/sigma_A),
    %   sigma the singular values of the span's N rows and lambda_A =
    %   sigma_A^2/(N-1). The loadings come from a scatter matrix (an MCD or
    %   classical covariance, possibly of all rows in rotated coordinates;
    %   SIMPLS loadings S_xx*R), whose computed value has a backward error
    %   of about p*eps*S; by Davis and Kahan its leading A-dimensional
    %   subspace then moves by at most about p*eps*S/lambda_A (the first
    %   term). The rows it was computed from carry the rounding of every
    %   entry touched, at most about eps*M each, a matrix of norm
    %   sqrt(N*p)*eps*M, which tilts the subspace by at most that over
    %   sigma_A (the second term; Wedin). The basis B, from an SVD, moves by
    %   less. The centre's distance to the span is the rounding of a mean
    %   plus a shift along the model's directions, off the span by at most
    %   tau times its size. The factor 64 covers the constants of these
    %   bounds. A real mismatch is far larger: a reweighted subset that
    %   differs from the raw MCD subset by 5 of 75 rows gave 0.014 for the
    %   first check and a centre 0.029 off the span, against tau of about
    %   1e-12.
    %
    %   See also patworks.internal.robust.orthogonalSpan,
    %   patworks.internal.robust.orthogonalDistance
    if isempty(span)
        return
    end
    basis = span.Basis;
    p = size(basis, 1);
    sigma = span.SingularValues;
    lambda = sigma(end) ^ 2 / max(span.NumRows - 1, 1);
    if nargin < 5 || isempty(scatterNorm)
        scatterNorm = sigma(1) ^ 2 / max(span.NumRows - 1, 1);
    end
    tau = 64 * eps * (p * scatterNorm / lambda + sqrt(span.NumRows * p) * magnitude / sigma(end));
    [Q, ~] = qr(loadings, 0);
    subspaceError = norm(basis.' - (basis.' * Q) * Q.');
    shift = center - span.Center;
    offSpan = norm(shift - (shift * basis) * basis.');
    if ~(subspaceError <= tau && offSpan <= 64 * sqrt(p) * eps * magnitude + tau * norm(shift))
        span = [];
    end
end
