function [selected, ranking] = selectAssayBatch(X, y, pool, ids, opts)
    %selectAssayBatch - Select distinct specimens for a batch of reference assays.
    %   Aggregates candidate scans by specimen before running Gaussian-process
    %   predictive variance and silhouette-weighted farthest-first selection.

    arguments
        X
        y
        pool
        ids
        opts.BatchSize (1,1) double {mustBeInteger, mustBePositive} = 4
        opts.Noise (1,1) double {mustBePositive, mustBeFinite} = 0.01
    end

    X = patworks.internal.matrix(X);
    pool = patworks.internal.matrix(pool);
    y = patworks.regression.internal.responseMatrix(y, size(X, 1), 1);
    ids = string(ids(:));
    if size(X, 2) ~= size(pool, 2) || numel(ids) ~= size(pool, 1) || ...
            any(ismissing(ids) | strlength(ids) == 0)
        error('patworks:assay:Pool', ...
            'Provide compatible spectral widths and a specimen ID for every candidate.');
    end

    [id, ~, g] = unique(ids, 'stable');
    m = numel(id);
    k = opts.BatchSize;
    if k > m
        error('patworks:assay:Size', 'Batch size exceeds distinct candidate specimens.');
    end
    pool = splitapply(@(z) mean(z, 1), pool, g);
    center = mean(X, 1);
    X = X - center;
    pool = pool - center;

    train = squaredDistance(X, X);
    off = train(train > 0);
    if isempty(off)
        error('patworks:assay:Rank', 'Provide distinct assayed spectra.');
    end
    length2 = median(off);
    kernel = exp(-train / (2 * length2));
    L = chol(kernel + opts.Noise * eye(size(X, 1)), 'lower');
    cross = exp(-squaredDistance(X, pool) / (2 * length2));
    uncertainty = max(0, 1 - sum((L \ cross).^2, 1).') * var(y);

    distance = sqrt(squaredDistance(pool, pool));
    [~, first] = max(uncertainty);
    seeds = zeros(k, 1);
    seeds(1) = first;
    nearest = distance(:, first);
    for j = 2:k
        nearest(seeds(1:j - 1)) = -Inf;
        [~, seeds(j)] = max(nearest);
        nearest = min(nearest, distance(:, seeds(j)));
    end
    [~, group] = min(distance(:, seeds), [], 2);
    group(seeds) = 1:k;

    typical = zeros(m, 1);
    choice = zeros(k, 1);
    for j = 1:k
        members = find(group == j);
        within = sum(distance(members, members), 2) / max(1, numel(members) - 1);
        other = Inf(numel(members), 1);
        for h = setdiff(1:k, j)
            other = min(other, mean(distance(members, group == h), 2));
        end
        if k > 1 && numel(members) > 1
            typical(members) = (other - within) ./ max(max(other, within), eps);
        end
        merit = uncertainty(members) .* (1 + typical(members)) / 2;
        [~, pick] = max(merit);
        choice(j) = members(pick);
    end
    selected = id(choice);
    ranking = table(id, group, uncertainty, typical, ismember(id, selected), ...
        VariableNames=["ID", "Cluster", "PredictiveVariance", "Silhouette", "Selected"]);
end

function D = squaredDistance(a, b)
    D = max(0, sum(a.^2, 2) + sum(b.^2, 2).' - 2 * (a * b.'));
end
