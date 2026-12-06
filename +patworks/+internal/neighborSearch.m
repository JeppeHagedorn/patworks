function [index, distance] = neighborSearch(Q, R, k, metric)
    %neighborSearch - Exact k nearest rows of R for every row of Q
    %   [IDX,D] = neighborSearch(Q,R,K,METRIC) returns m-by-K indices into
    %   the rows of R and the matching distances, nearest first, for the m
    %   rows of Q. METRIC is "euclidean" or "cosine" (1 - cosine
    %   similarity; a zero row has similarity 0 to every row). Equal
    %   distances keep the lower row index first (stable sort), so results
    %   are deterministic. Queries are processed in blocks of about 4e6
    %   distances; cost O(m*n*p) for the distances and O(m*n*log n) for the
    %   sort. Mahalanobis distances are Euclidean distances after whitening
    %   both Q and R (done by the caller).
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
            D = sum(Q(rows, :).^2, 2) + squaresR - 2 * (Q(rows, :) * R.');
            D = sqrt(max(D, 0));
        end
        [sorted, order] = sort(D, 2);
        index(rows, :) = order(:, 1:k);
        distance(rows, :) = sorted(:, 1:k);
    end
end
