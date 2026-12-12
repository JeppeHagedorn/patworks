function [Z, execution] = mixtureBlock(A, B, nonnegative, fixed, total, nJobs, tolerance, maxIterations)
    %mixtureBlock - Solve shared-design constrained least squares blocks
    %   [Z,E] = mixtureBlock(A,B,M,F,T,JOBS,TOL,ITER) solves A*Z ≈ B with
    %   nonnegative row mask M, fixed finite entries F (NaN free), and
    %   optional closure sum T.
    %
    %   Problem, per column b of B (x = column of Z, A shared, k columns):
    %       minimise 0.5*||A*x - b||^2
    %       subject to x_i >= 0 for i in M, x_i = F_i where F is finite,
    %       and sum(x) = T (closure) when T is given.
    %   Method: the Lawson-Hanson active-set NNLS algorithm (Lawson & Hanson
    %   1974, ch. 23), in the cross-product form of Bro & De Jong (1997):
    %   it works on G = A'*A and h = A'*b, formed once and shared by all
    %   columns. Unconstrained variables are always in the passive (free)
    %   set. Fixed entries are moved to the right-hand side. The closure is
    %   handled inside every passive-set solve by the null-space method
    %   (passiveSolve), and in the optimality test by its multiplier mu.
    %   KKT conditions with closure, with dual w = h - G*x = A'*(b - A*x):
    %       w_i - mu = 0  for passive i (free, or bounded with x_i > 0),
    %       w_i - mu <= 0 for bounded i held at x_i = 0,
    %   mu being the Lagrange multiplier of sum(x) = T (mu = 0 without
    %   closure, giving Lawson-Hanson's w_i <= 0 test). The returned x is
    %   the exact constrained optimum, up to the tolerances, not a clipped
    %   or renormalised unconstrained fit.
    %   TOLERANCE: a bounded variable enters only if w_i - mu exceeds
    %   TOLERANCE*max(|h|, |G*x|), i.e. relative to the size of the normal
    %   equations. MAXITERATIONS bounds both the outer (entering) and the
    %   total inner (leaving) steps (patworks:regression:NNLSConvergence).
    %
    %   References:
    %       Lawson, C.L., Hanson, R.J. (1974). Solving Least Squares
    %       Problems. Prentice-Hall (SIAM reprint 1995).
    %       Bro, R., De Jong, S. (1997). A fast non-negativity-constrained
    %       least squares algorithm. Journal of Chemometrics 11, 393-401.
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

    % Divide A and B by the same constant: the solution Z is unchanged,
    % while G = A'*A and H = A'*B stay far from overflow and underflow
    % whatever the units of the data (checked just below), and the
    % relative tolerances see numbers of order one. The closure total T is
    % a constraint on Z, so it is not rescaled.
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
    % The problem is convex, so a feasible unconstrained minimiser is the
    % exact constrained optimum; only the other columns need the active
    % set. The normal equations G\H are used while rcond(G) > 1e-10
    % (cond(A) below about 1e5, so the relative error of the normal
    % equations, about cond(A)^2*eps, stays below about 1e-6); otherwise
    % linearSolve works on A itself (SVD), which avoids squaring cond(A).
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
    % Lawson-Hanson NNLS for one column (see the header), with free
    % variables always passive and an optional closure sum(x) = TOTAL.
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
            % x = 0 violates a nonzero closure, so one variable must start
            % passive to carry it: the one whose column of A is best
            % correlated with b, h_i/||a_i|| (sqrt(diag(G)) = column norms),
            % Lawson-Hanson's first choice made scale-free. It starts at
            % x_i = TOTAL >= 0, a feasible point.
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
        % Closure multiplier: all passive w_i equal mu at the passive-set
        % optimum, so their mean estimates it (averaging out round-off).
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
            % KKT satisfied. Defensive clean-up: a bounded entry within 16
            % ulps of the largest |x| below zero is round-off and is set
            % to exactly 0 (the inner loop leaves every bounded passive
            % entry positive, so larger negatives do not occur).
            roundoff = 16 * eps(max(abs(x)));
            x(bounded & x < 0 & x >= -roundoff) = 0;
            return
        end

        % Lawson-Hanson inner loop: the most violating variable enters; if
        % the passive-set solution z has bounded entries <= 0, step from x
        % towards z as far as feasibility allows (alpha = min x_i/(x_i-z_i)
        % over those entries), drop the variables that reach zero, and
        % solve again.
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
            % Variables that reach zero at (or within round-off of) the
            % same step leave together, which avoids cycling on ties.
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
    % Least squares on the passive columns. Without closure: normal
    % equations when well conditioned (rcond > 1e-10), else linearSolve
    % on A. With closure sum(z) = TOTAL, the null-space method: z = z0 +
    % N*y with the particular solution z0 = TOTAL/c (equal shares) and N
    % an orthonormal basis of the null space of ones(1,c) (the last c-1
    % columns of the QR factor of ones(c,1)); y solves the unconstrained
    % problem min ||A*N*y - (b - A*z0)||, so sum(z) = TOTAL holds exactly.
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
