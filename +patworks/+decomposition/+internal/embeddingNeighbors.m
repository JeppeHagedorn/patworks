function [indices, distances, execution] = embeddingNeighbors(reference, query, k, excludeSelf, nJobs, blockSize, memoryMB)
    %embeddingNeighbors - Find exact Euclidean neighbors in bounded blocks
    n = size(query, 1);
    m = size(reference, 1);
    blocks = max(1, ceil(n / blockSize));
    execution = patworks.internal.parallelPlan(blocks, NJobs=nJobs, ...
        WorkEstimate=double(n) * m * size(reference, 2), TaskName="embedding neighbors");
    safeBlock = floor(memoryMB * 2^20 / (8 * 8 * m * max(1, execution.Concurrency)));
    if safeBlock < 1
        error('patworks:decomposition:EmbeddingMemoryLimit', ...
            'The distance workspace exceeds MaxMemoryMB.');
    end
    blockSize = min(blockSize, safeBlock);
    blocks = ceil(n / blockSize);
    execution.TaskCount = blocks;
    values = patworks.internal.executeTasks(@work, execution);
    indices = zeros(n, k);
    distances = zeros(n, k);
    for block = 1:blocks
        rows = (block - 1) * blockSize + 1:min(n, block * blockSize);
        indices(rows, :) = values{block}.Indices;
        distances(rows, :) = values{block}.Distances;
    end

    function result = work(block)
        rows = (block - 1) * blockSize + 1:min(n, block * blockSize);
        D = patworks.decomposition.internal.embeddingSquaredDistances(query(rows, :), reference);
        if excludeSelf
            selfEntries = sub2ind(size(D), (1:numel(rows)).', rows.');
            D(selfEntries) = Inf;
        end
        [squared, order] = mink(D, k, 2);
        result = struct('Indices', order, 'Distances', sqrt(squared));
    end
end
