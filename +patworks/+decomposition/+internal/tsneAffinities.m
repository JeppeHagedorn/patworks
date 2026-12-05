function [P, entropy, converged, bandwidth, execution] = tsneAffinities(X, perplexity, nJobs, blockSize, memoryMB)
    %tsneAffinities - Match Gaussian conditional entropies then symmetrize
    n = size(X, 1);
    target = log(perplexity);
    blockSize = min(blockSize, max(1, floor(memoryMB * 2^20 / (8 * 32 * n))));
    blocks = ceil(n / blockSize);
    execution = patworks.internal.parallelPlan(blocks, NJobs=nJobs, ...
        WorkEstimate=double(n)^2 * (size(X, 2) + 60), TaskName="t-SNE affinities");
    parts = patworks.internal.executeTasks(@work, execution);
    P = zeros(n, n);
    entropy = zeros(n, 1);
    converged = false(n, 1);
    bandwidth = zeros(n, 1);
    for block = 1:blocks
        rows = (block - 1) * blockSize + 1:min(n, block * blockSize);
        P(rows, :) = parts{block}.Probability;
        entropy(rows) = parts{block}.Entropy;
        converged(rows) = parts{block}.Converged;
        bandwidth(rows) = parts{block}.Bandwidth;
    end
    P = (P + P.') / (2 * n);
    P(1:n + 1:end) = 0;
    P = P / sum(P, 'all');

    function result = work(block)
        rows = (block - 1) * blockSize + 1:min(n, block * blockSize);
        D = patworks.decomposition.internal.embeddingSquaredDistances(X(rows, :), X);
        nLocal = numel(rows);
        probability = zeros(nLocal, n);
        H = zeros(nLocal, 1);
        ok = false(nLocal, 1);
        width = zeros(nLocal, 1);
        for local = 1:nLocal
            mask = true(1, n);
            mask(rows(local)) = false;
            distance = D(local, mask);
            distance = max(distance - min(distance), 0);
            beta = 1;
            lower = 0;
            upper = Inf;
            for iteration = 1:80
                weights = exp(-beta * distance);
                weights = weights / sum(weights);
                positive = weights > 0;
                current = -sum(weights(positive) .* log(weights(positive)));
                delta = current - target;
                if abs(delta) < 1e-7
                    break
                end
                if delta > 0
                    lower = beta;
                    if isinf(upper)
                        beta = 2 * beta;
                    else
                        beta = (beta + upper) / 2;
                    end
                else
                    upper = beta;
                    beta = (beta + lower) / 2;
                end
            end
            probability(local, mask) = weights;
            H(local) = current;
            ok(local) = abs(current - target) < 1e-5;
            width(local) = sqrt(1 / (2 * beta));
        end
        result = struct('Probability', probability, 'Entropy', H, 'Converged', ok, 'Bandwidth', width);
    end
end
