function [index, distance] = neighborSearch(Q, R, k, metric)
    %neighborSearch - Exact k nearest rows of R for every row of Q
    %   [IDX,D] = neighborSearch(Q,R,K,METRIC) returns m-by-K indices into
    %   the rows of R and the matching distances, nearest first, for the m
    %   rows of Q. METRIC is "euclidean" or "cosine" (1 - cosine
    %   similarity; a zero row has similarity 0 to every row). Equal
    %   distances keep the lower row index first (stable sort), so results
    %   are deterministic. Queries are processed in blocks of about 4e6
    %   distances; cost O(m*n*p) for the distances and O(m*n*log n) for the
    %   sort. Squared distances lost to cancellation (identical rows, or rows
    %   close together but far from the mean) are recomputed from the row
    %   differences, so identical rows are at distance 0. Mahalanobis
    %   distances are Euclidean distances after whitening both Q and R (done
    %   by the caller).
    %
    %   See also patworks.classification.KNN, patworks.regression.KNN
    n = size(R, 1);
    m = size(Q, 1);
    k = min(k, n);
    index = zeros(m, k);
    distance = zeros(m, k);
    if metric == "cosine"
        normsR = sqrt(sum(R.^2, 2));
        normsR(normsR == 0) = 1;
        R = R ./ normsR;
        normsQ = sqrt(sum(Q.^2, 2));
        normsQ(normsQ == 0) = 1;
        Q = Q ./ normsQ;
    else
        rawQ = Q;
        rawR = R;
        reference = mean(R, 1);
        R = R - reference;
        Q = Q - reference;
        squaresR = sum(R.^2, 2).';
    end
    block = max(1, floor(4e6 / max(n, 1)));
    for first = 1:block:m
        rows = first:min(m, first + block - 1);
        if metric == "cosine"
            D = 1 - Q(rows, :) * R.';
            D = min(max(D, 0), 2);
        else
            sums = sum(Q(rows, :).^2, 2) + squaresR;
            D = sums - 2 * (Q(rows, :) * R.');
            [i, j] = find(D <= 16 * size(R, 2) * eps(sums));
            D = sqrt(max(D, 0));
            batch = max(1, floor(65536 / max(1, size(R, 2))));
            for start = 1:batch:numel(i)
                pairs = start:min(start + batch - 1, numel(i));
                delta = rawQ(rows(i(pairs)), :) - rawR(j(pairs), :);
                D(sub2ind(size(D), i(pairs), j(pairs))) = vecnorm(delta, 2, 2);
            end
        end
        [sorted, order] = sort(D, 2);
        index(rows, :) = order(:, 1:k);
        distance(rows, :) = sorted(:, 1:k);
    end
end
