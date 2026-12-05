function [Z, execution] = mixtureBlock(A, B, nonnegative, fixed, total, nJobs, tolerance, maxIterations)
    %mixtureBlock - Solve shared-design constrained least squares blocks
    %   [Z,E] = mixtureBlock(A,B,M,F,T,JOBS,TOL,ITER) solves A*Z ≈ B with
    %   nonnegative row mask M, fixed finite entries F (NaN free), and
    %   optional closure sum T.
    %
    %   See also linearSolve, patworks.internal.executeTasks

    k = size(A, 2);
    q = size(B, 2);
    nonnegative = logical(nonnegative(:));
    if numel(nonnegative) ~= k
        error('patworks:regression:ConstraintSize', 'A constraint mask must match component count.');
    end
    if isempty(fixed)
        fixed = nan(k, q);
    end
    if ~isequal(size(fixed), [k, q])
        error('patworks:regression:ConstraintSize', 'Fixed entries must match coefficient dimensions.');
    end
    if any(fixed(nonnegative, :) < 0, 'all')
        error('patworks:regression:InfeasibleConstraints', 'Fixed values violate nonnegativity.');
    end

    if ~any(nonnegative) && all(isnan(fixed), 'all') && isempty(total)
        execution = patworks.internal.parallelPlan(1, NJobs=1, TaskName="shared-design factorization");
        execution.NJobsRequested = nJobs;
        execution.Backend = "svd-blas";
        execution.Reason = "shared-design-factorization";
        Z = patworks.regression.internal.linearSolve(A, B);
        return
    end
    if all(isfinite(fixed), 'all')
        if ~isempty(total) && any(abs(sum(fixed, 1) - total) > tolerance * max(1, abs(total)))
            error('patworks:regression:InfeasibleConstraints', 'Fixed values violate closure.');
        end
        execution = patworks.internal.parallelPlan(1, NJobs=1, TaskName="fixed mixture coefficients");
        execution.NJobsRequested = nJobs;
        execution.Backend = "fixed-values";
        execution.Reason = "all-coefficients-fixed";
        Z = fixed;
        return
    end

    unit = max(abs(A), [], 'all');
    if unit > 0
        A = A / unit;
        B = B / unit;
    end
    if any(~isfinite(A), 'all') || any(~isfinite(B), 'all')
        error('patworks:regression:NumericalRange', ...
            'The mixture coefficient problem exceeds floating-point range.');
    end

    tasks = min(q, 32);
    execution = patworks.internal.parallelPlan(tasks, NJobs=nJobs, ...
        WorkEstimate=double(numel(B)) * k * max(1, k), TaskName="mixture coefficient chunks");
    G = A.' * A;
    H = A.' * B;
    if any(~isfinite(G), 'all') || any(~isfinite(H), 'all')
        error('patworks:regression:NumericalRange', ...
            'Mixture cross-products exceeded floating-point range; rescale component units.');
    end
    if execution.Method == "serial"
        Z = solveBlock(A, B, G, H, nonnegative, fixed, total, tolerance, maxIterations);
        return
    end

    bounds = round(linspace(0, q, tasks + 1));
    parts = patworks.internal.executeTasks(@(index) solveBlock(A, ...
        B(:, bounds(index)+1:bounds(index+1)), G, H(:, bounds(index)+1:bounds(index+1)), ...
        nonnegative, fixed(:, bounds(index)+1:bounds(index+1)), total, tolerance, maxIterations), execution);
    Z = horzcat(parts{:});
end

function Z = solveBlock(A, B, G, H, bounded, fixed, total, tolerance, maxIterations)
    Z = zeros(size(A, 2), size(B, 2));
    pending = 1:size(B, 2);

    % Resolve columns whose unconstrained optimum already satisfies bounds.
    if all(isnan(fixed), 'all') && isempty(total)
        if rcond(G) > 1e-10
            candidate = G \ H;
        else
            candidate = patworks.regression.internal.linearSolve(A, B);
        end
        feasible = all(candidate(bounded, :) >= 0, 1);
        Z(:, feasible) = candidate(:, feasible);
        pending = find(~feasible);
    end

    for column = reshape(pending, 1, [])
        known = isfinite(fixed(:, column));
        x = zeros(size(A, 2), 1);
        x(known) = fixed(known, column);
        free = ~known;
        if ~any(free)
            if ~isempty(total) && abs(sum(x) - total) > tolerance * max(1, abs(total))
                error('patworks:regression:InfeasibleConstraints', 'Fixed values violate closure.');
            end
            Z(:, column) = x;
            continue
        end

        adjusted = B(:, column);
        h = H(free, column);
        target = [];
        if any(known)
            adjusted = adjusted - A(:, known) * x(known);
            h = h - G(free, known) * x(known);
        end
        if ~isempty(total)
            target = total - sum(x(known));
        end
        x(free) = activeSolve(A(:, free), adjusted, G(free, free), h, ...
            bounded(free), target, tolerance, maxIterations);
        Z(:, column) = x;
    end
end

function x = activeSolve(A, b, G, h, bounded, total, tolerance, maxIterations)
    k = numel(h);
    x = zeros(k, 1);
    passive = ~bounded;
    updates = 0;

    if ~isempty(total)
        if all(bounded) && total < 0
            error('patworks:regression:InfeasibleConstraints', ...
                'Nonnegative closure requires a nonnegative total.');
        end
        if all(bounded) && total == 0
            return
        end
        if ~any(passive)
            [~, first] = max(h ./ max(sqrt(diag(G)), eps));
            passive(first) = true;
        end
    end
    if any(passive)
        x(passive) = passiveSolve(A(:, passive), b, G(passive, passive), h(passive), total);
    end

    for iteration = 1:maxIterations
        product = G * x;
        dual = h - product;
        mu = 0;
        if ~isempty(total)
            mu = mean(dual(passive));
        end
        tol = tolerance * max([abs(h); abs(product)]);
        eligible = bounded & ~passive;
        violation = dual - mu;
        violation(~eligible) = -Inf;
        [largest, index] = max(violation);
        if largest <= tol || ~any(eligible)
            roundoff = 16 * eps(max(abs(x)));
            x(bounded & x < 0 & x >= -roundoff) = 0;
            return
        end

        passive(index) = true;
        while true
            updates = updates + 1;
            if updates > maxIterations
                error('patworks:regression:NNLSConvergence', ...
                    'The constrained least-squares inner active set exceeded MaxIterations.');
            end
            z = zeros(k, 1);
            z(passive) = passiveSolve(A(:, passive), b, G(passive, passive), h(passive), total);
            bad = bounded & passive & z <= 0;
            if ~any(bad)
                x = z;
                break
            end

            denominator = x(bad) - z(bad);
            steps = x(bad) ./ denominator;
            steps(denominator <= 0) = Inf;
            alpha = min(steps);
            if ~isfinite(alpha)
                alpha = 0;
            end
            x = x + alpha * (z - x);

            blocking = find(bad);
            hit = steps <= alpha + 16 * eps(max(1, abs(alpha)));
            dropped = false(k, 1);
            dropped(blocking(hit)) = true;
            dropped = dropped | (bounded & passive & x < 0);
            passive(dropped) = false;
            x(dropped) = 0;
            if ~any(passive)
                if isempty(total)
                    break
                end
                error('patworks:regression:InfeasibleConstraints', 'No feasible closure active set remains.');
            end
        end
    end
    error('patworks:regression:NNLSConvergence', ...
        'The constrained least-squares active set exceeded MaxIterations.');
end

function z = passiveSolve(A, b, G, h, total)
    if isempty(total)
        if rcond(G) > 1e-10
            z = G \ h;
        else
            z = patworks.regression.internal.linearSolve(A, b);
        end
        return
    end
    count = size(A, 2);
    z = repmat(total / count, count, 1);
    if count == 1
        return
    end
    [Q, ~] = qr(ones(count, 1));
    N = Q(:, 2:end);
    z = z + N * patworks.regression.internal.linearSolve(A * N, b - A * z);
end
