function scale = medianScale(X)
    %medianScale - Median pairwise row distance divided by sqrt(2)
    %   S = medianScale(X) is the KernelScale="auto" heuristic of the kernel
    %   models: S = median(d)/sqrt(2), where d are the Euclidean distances
    %   between all pairs of rows of X. Rows round(linspace(1,n,500)) are
    %   used when n > 500, zero distances are ignored if the median is zero,
    %   and S = 1 if all rows are equal.
    %
    %   See also patworks.internal.kernel.kernelMatrix
    n = size(X, 1);
    maxRows = 500;
    if n > maxRows
        X = X(round(linspace(1, n, maxRows)), :);
        n = maxRows;
    end
    X = X - mean(X, 1);
    squares = sum(X.^2, 2);
    sums = squares + squares.';
    distance = sums - 2 * (X * X.');
    distance(distance <= 16 * size(X, 2) * eps(sums)) = 0;
    upper = triu(true(n), 1);
    distance = sqrt(distance(upper));
    middle = median(distance);
    if ~(middle > 0)
        middle = median(distance(distance > 0));
    end
    if isempty(middle) || ~(middle > 0) || ~isfinite(middle)
        middle = sqrt(2);
    end
    scale = middle / sqrt(2);
end
