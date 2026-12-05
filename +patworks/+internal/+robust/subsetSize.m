function h = subsetSize(n, dims, alpha)
    %subsetSize - FAST-MCD subset size for coverage fraction Alpha
    %   H = subsetSize(N,P,ALPHA) returns
    %   floor(2*floor((N+P+1)/2) - N + 2*(N-floor((N+P+1)/2))*ALPHA),
    %   which equals floor((N+P+1)/2) at ALPHA = 0.5 (maximal breakdown)
    %   and N at ALPHA = 1. The result is clipped to [1, N].
    %
    %   See also Rousseeuw, P.J. & Van Driessen, K. (1999), A fast algorithm
    %   for the minimum covariance determinant estimator, Technometrics
    %   41(3), 212-223.
    half = floor((n + dims + 1) / 2);
    h = floor(2 * half - n + 2 * (n - half) * alpha);
    h = min(max(h, 1), n);
end
