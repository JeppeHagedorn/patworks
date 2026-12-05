function initial = embeddingInitialize(X, dimension, kind, stream, graph)
    %embeddingInitialize - Initialize local stochastic, spectral, or PCA layouts
    n = size(X, 1);
    if kind == "random"
        initial = randn(stream, n, dimension);
        return
    end
    if kind == "spectral"
        degrees = full(sum(graph, 2));
        scale = 1 ./ sqrt(max(degrees, eps));
        laplacian = speye(n) - (graph .* scale) .* scale.';
        try
            opts = struct('tol', 1e-7, 'maxit', 1000, ...
                'v0', randn(stream, n, 1), 'disp', 0);
            if n <= max(50, 3 * (dimension + 1))
                [vectors, values] = eig(full(laplacian), 'vector');
            else
                [vectors, diagonal] = eigs(laplacian, dimension + 1, 'smallestreal', opts);
                values = diag(diagonal);
            end
            [~, order] = sort(real(values));
            initial = real(vectors(:, order(2:dimension + 1)));
            initial = 10 * initial / max(max(abs(initial), [], 'all'), eps);
            initial = initial + 1e-4 * randn(stream, n, dimension);
            return
        catch
            initial = randn(stream, n, dimension);
            return
        end
    end
    centered = X - mean(X, 1);
    [left, singular, ~] = svd(centered, 'econ');
    columns = min(dimension, size(left, 2));
    initial = zeros(n, dimension);
    initial(:, 1:columns) = left(:, 1:columns) * singular(1:columns, 1:columns);
    if max(std(initial, 0, 1)) <= eps
        initial = randn(stream, n, dimension);
    end
end
