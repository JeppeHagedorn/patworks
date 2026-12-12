function result = sparsePCACore(X, initial, bounds, algorithm, orthogonal, nonnegative, tolerance, maximum)
    %sparsePCACore - Alternate sparse loading and sample score updates
    %   R = sparsePCACore(X, V0, BOUNDS, ALGORITHM, ORTHOGONAL, NONNEGATIVE,
    %   TOL, MAXITER) fits A = size(V0,2) sparse loading vectors to X (n-by-p,
    %   already centred, scaled and divided by its amplitude by SparsePCA).
    %       V0          - p-by-A start (leading PCA loadings by default)
    %       BOUNDS      - 1-by-A L1 bounds c_j, 1 <= c_j <= sqrt(p): every
    %                     loading has ||v||_2 = 1 and ||v||_1 <= c_j
    %       ALGORITHM   - "deflation" or "als" (below)
    %       ORTHOGONAL  - keep the algorithm's scores orthogonal
    %       NONNEGATIVE - loadings >= 0
    %       TOL, MAXITER - convergence tolerance and iteration limit
    %   R fields: Loadings (p-by-A, unit L2 norm), AlgorithmScores (n-by-A,
    %   the algorithm's own scores; SparsePCA reports least-squares scores
    %   separately), Iterations, Converged, ConvergenceStatus and
    %   ObjectiveHistory (||X - T*V'||_F^2 after each component or sweep).
    %
    %   "deflation": the rank-one sparse principal component (SPC) form of
    %   the penalised matrix decomposition of Witten, Tibshirani & Hastie
    %   (2009), one component at a time on the deflated residual R:
    %       t = R*v/||R*v||
    %       v = argmax v'*R'*t  s.t. ||v||_2 <= 1, ||v||_1 <= c  (sparseLoading)
    %   until v changes by at most TOL; then d = t'*R*v and R <- R - d*t*v'.
    %   With ORTHOGONAL, t is first projected off the earlier scores; this
    %   is a PATworks heuristic for uncorrelated scores, not an algorithm
    %   with published guarantees.
    %   "als": block-coordinate least squares on ||X - T*V'||_F^2: T = X*pinv(V)'
    %   (least-squares scores for fixed V), then each loading in turn from
    %   its partial residual through sparseLoading, until the relative
    %   decrease is at most TOL. Also a heuristic: the loading step keeps
    %   unit norm, so it is not an exact constrained minimiser.
    %
    %   Reference:
    %       Witten, D.M., Tibshirani, R., Hastie, T. (2009). A penalized
    %       matrix decomposition, with applications to sparse principal
    %       components and canonical correlation analysis. Biostatistics
    %       10, 515-534.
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
    % SPC by deflation (Witten et al. 2009); T(:,j) = d_j*t_j.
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
            % v lies (numerically) in the null space of the residual, so t
            % carries no direction. Restart from the variable with the
            % largest residual sum of squares: its unit vector gives the
            % largest possible ||R*v|| among single variables.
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
            % t and -t fit equally well. With nonnegative loadings only the
            % positive part of R'*t can be used, so take the sign of t that
            % puts more mass on the positive side.
            if nonnegative && norm(min(direction, 0)) > norm(max(direction, 0))
                direction = -direction;
            end
            next = patworks.decomposition.internal.sparseLoading(direction, bounds(component), nonnegative);
            % Convergence ignores a sign flip of v (same component).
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
        % d = t'*R*v; deflate R <- R - d*t*v'.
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
    % Remove from t its projection on the orthonormal columns of Q.
    if ~isempty(Q)
        t = t - Q * (Q.' * t);
    end
end

function [V, T, iterations, converged, reason, history] = fitALS( ...
        X, V, bounds, orthogonal, nonnegative, tolerance, maximum)
    % Block-coordinate least squares on ||X - T*V'||_F^2 (see the header).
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
            % Partial residual R_j = residual + t_j*v_old'; the best v for
            % it is along R_j'*t_j = residual'*t_j + v_old*(t_j'*t_j).
            direction = residual.' * column + old * (column.' * column);
            V(:, component) = patworks.decomposition.internal.sparseLoading(direction, bounds(component), nonnegative);
            residual = residual + column * (old - V(:, component)).';
        end
        nextT = computeScores(X, V, orthogonal);
        value = sum((X - nextT * V.').^2, 'all');
        % The unit-norm sparse loading step does not guarantee a decrease.
        % A sweep that increases the loss by more than round-off (128 ulps
        % of the previous loss) is undone and the iteration stops.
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
    % Least-squares scores for fixed loadings, T = X*pinv(V)'. With
    % ORTHOGONAL, T is replaced by an orthonormal basis Q of its span with
    % column j scaled by q_j'*X*v_j, the least-squares scale of each
    % column once the directions Q are fixed (Q'*Q = I decouples them).
    T = X * pinv(V).';
    if orthogonal
        [Q, ~] = qr(T, 0);
        T = Q .* sum(Q .* (X * V), 1);
    end
end
