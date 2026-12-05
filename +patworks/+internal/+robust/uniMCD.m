function [location, scale, subset] = uniMCD(x, h)
    %uniMCD - Exact univariate minimum covariance determinant estimate
    %   [T,S] = uniMCD(X,H) returns the location T and consistency-corrected
    %   scale S of the H consecutive order statistics of X with the smallest
    %   variance (the exact univariate MCD). Ties between windows keep the
    %   first window. S = sqrt(c*v), with v the window variance normalized
    %   by H and c = (H/N)/chi2Cdf(chi2Quantile(H/N,1),3). A scale of zero
    %   (more than H equal values) is returned as 0 for the caller to treat
    %   as an exact fit. H >= N returns the mean and standard deviation.
    %
    %   [T,S,SUBSET] = uniMCD(X,H) also returns the indices of the selected
    %   window in X, in ascending order of value.
    %
    %   Window moments use running sums of values translated by the median,
    %   so the search is O(N log N) for the sort and O(N) afterwards. The
    %   winning window's moments are recomputed directly.
    %
    %   See also Rousseeuw, P.J. & Leroy, A.M. (1987), Robust Regression and
    %   Outlier Detection, Wiley, ch. 4; Croux, C. & Haesbroeck, G. (1999),
    %   J. Multivariate Analysis 71, 161-190.
    x = x(:);
    n = numel(x);
    h = min(max(round(h), 1), n);
    if h >= n
        location = mean(x);
        if n > 1
            scale = std(x);
        else
            scale = 0;
        end
        subset = (1:n)';
        return
    end

    [sorted, order] = sort(x);
    shifted = sorted - sorted(ceil(n / 2));
    first = cumsum([0; shifted]);
    second = cumsum([0; shifted .^ 2]);
    starts = (1:n - h + 1)';
    sums = first(starts + h) - first(starts);
    squares = second(starts + h) - second(starts);
    spread = squares - sums .^ 2 / h;

    % Running sums can blur windows whose spreads differ by roundoff only.
    % Re-evaluate the near-minimal windows directly (bounded work).
    lowest = min(spread);
    slack = 64 * eps(max(abs(second(end)), realmin));
    candidates = find(spread <= lowest + slack);
    best = candidates(1);
    if numel(candidates) > 1 && numel(candidates) <= 64
        exact = zeros(numel(candidates), 1);
        for index = 1:numel(candidates)
            window = sorted(candidates(index):candidates(index) + h - 1);
            exact(index) = sum((window - mean(window)) .^ 2);
        end
        [~, position] = min(exact);
        best = candidates(position);
    end

    window = best:best + h - 1;
    values = sorted(window);
    location = mean(values);
    rawVariance = sum((values - location) .^ 2) / h;
    factor = patworks.internal.robust.mcdConsistency(h / n, 1);
    scale = sqrt(factor * rawVariance);
    subset = order(window);
end
