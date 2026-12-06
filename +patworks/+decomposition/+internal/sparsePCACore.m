function result = sparsePCACore(X, initial, bounds, algorithm, orthogonal, nonnegative, tolerance, maximum)
    %sparsePCACore - Alternate sparse loading and sample score updates
    k = size(initial, 2);
    V = initial;
    for j = 1:k
        V(:, j) = patworks.decomposition.internal.sparseLoading(V(:, j), bounds(j), nonnegative);
    end
    if algorithm == "deflation"
        [V, T, iterations, allConverged, reason, history] = fitDeflation( ...
            X, V, bounds, orthogonal, nonnegative, tolerance, maximum);
    else
        [V, T, iterations, allConverged, reason, history] = fitALS( ...
            X, V, bounds, orthogonal, nonnegative, tolerance, maximum);
    end
    result = struct('Loadings', V, 'AlgorithmScores', T, 'Iterations', iterations, ...
        'Converged', allConverged, 'ConvergenceStatus', reason, 'ObjectiveHistory', history);
end

function [V, T, iterations, allConverged, reason, history] = fitDeflation( ...
        X, V, bounds, orthogonal, nonnegative, tolerance, maximum)
    k = size(V, 2);
    residual = X;
    T = zeros(size(X, 1), k);
    iterations = zeros(1, k);
    converged = false(1, k);
    history = sum(X.^2, 'all');
    for component = 1:k
        v = V(:, component);
        Q = [];
        if orthogonal && component > 1
            Q = orth(T(:, 1:component - 1));
        end
        for iteration = 1:maximum
            t = projectOut(residual * v, Q);
            if norm(t) <= eps(norm(residual, 'fro'))
                [~, index] = max(sum(residual.^2, 1));
                v = zeros(size(v));
                v(index) = 1;
                t = projectOut(residual * v, Q);
            end
            if norm(t) == 0
                error('patworks:decomposition:SparseRank', ...
                    'No further stable sparse component is available.');
            end
            t = t / norm(t);
            direction = residual.' * t;
            if nonnegative && norm(min(direction, 0)) > norm(max(direction, 0))
                direction = -direction;
            end
            next = patworks.decomposition.internal.sparseLoading(direction, bounds(component), nonnegative);
            difference = norm(next - v);
            if ~nonnegative
                difference = min(difference, norm(next + v));
            end
            v = next;
            if difference <= tolerance
                converged(component) = true;
                break
            end
        end
        t = projectOut(residual * v, Q);
        t = t / norm(t);
        T(:, component) = t * (t.' * residual * v);
        V(:, component) = v;
        residual = residual - T(:, component) * v.';
        iterations(component) = iteration;
        history(end + 1) = sum(residual.^2, 'all'); %#ok<AGROW>
    end
    allConverged = all(converged);
    reason = "component-tolerance";
    if ~allConverged
        reason = "iteration-limit";
    end
end

function t = projectOut(t, Q)
    if ~isempty(Q)
        t = t - Q * (Q.' * t);
    end
end

function [V, T, iterations, converged, reason, history] = fitALS( ...
        X, V, bounds, orthogonal, nonnegative, tolerance, maximum)
    k = size(V, 2);
    T = computeScores(X, V, orthogonal);
    value = sum((X - T * V.').^2, 'all');
    history = value;
    converged = false;
    reason = "iteration-limit";
    for iteration = 1:maximum
        previousV = V;
        prior = value;
        residual = X - T * V.';
        for component = 1:k
            column = T(:, component);
            old = V(:, component);
            direction = residual.' * column + old * (column.' * column);
            V(:, component) = patworks.decomposition.internal.sparseLoading(direction, bounds(component), nonnegative);
            residual = residual + column * (old - V(:, component)).';
        end
        nextT = computeScores(X, V, orthogonal);
        value = sum((X - nextT * V.').^2, 'all');
        if value > prior + 128 * eps(max(prior, realmin))
            V = previousV;
            reason = "nonmonotone-update-rejected";
            break
        end
        T = nextT;
        history(end + 1) = value; %#ok<AGROW>
        if abs(prior - value) <= tolerance * max(prior, realmin)
            converged = true;
            reason = "objective-tolerance";
            break
        end
    end
    iterations = iteration;
end

function T = computeScores(X, V, orthogonal)
    T = X * pinv(V).';
    if orthogonal
        [Q, ~] = qr(T, 0);
        T = Q .* sum(Q .* (X * V), 1);
    end
end
