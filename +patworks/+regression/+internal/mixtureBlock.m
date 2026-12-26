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
    %   handled inside every passive-set solve by the null-space method,
    %   and in the optimality test by its multiplier mu (mixtureActiveSet).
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
    %   See also mixtureActiveSet, linearSolve, patworks.internal.executeTasks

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
        Z = patworks.regression.internal.mixtureActiveSet( ...
            A, B, G, H, nonnegative, fixed, total, tolerance, maxIterations);
        return
    end

    bounds = round(linspace(0, q, tasks + 1));
    parts = patworks.internal.executeTasks(@(index) patworks.regression.internal.mixtureActiveSet(A, ...
        B(:, bounds(index)+1:bounds(index+1)), G, H(:, bounds(index)+1:bounds(index+1)), ...
        nonnegative, fixed(:, bounds(index)+1:bounds(index+1)), total, tolerance, maxIterations), execution);
    Z = horzcat(parts{:});
end
