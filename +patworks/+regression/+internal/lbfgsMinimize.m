function [x, value, info] = lbfgsMinimize(fun, x0, lowerBound, upperBound, options)
    %lbfgsMinimize - Minimise a smooth function in a box by projected L-BFGS
    %   [X, F, INFO] = lbfgsMinimize(FUN, X0, LB, UB, OPTIONS) minimises
    %   FUN, which returns [F, G] (value and gradient), from X0 within the
    %   bounds LB <= X <= UB. Search directions come from the L-BFGS two-loop
    %   recursion (Nocedal 1980; Liu & Nocedal 1989) on the free variables;
    %   steps are projected on the box and accepted by an Armijo backtracking
    %   line search. Curvature pairs with s'*y <= 1e-10*|s|*|y| are skipped,
    %   so the inverse Hessian estimate stays positive definite.
    %
    %   OPTIONS fields: MaxIterations, Tolerance (projected gradient,
    %   infinity norm), Memory (pairs kept, e.g. 10).
    %   INFO fields: Iterations, Evaluations, Converged, StopReason,
    %   ProjectedGradientNorm. No error is raised.
    %
    %   See also gpLogLikelihood
    x = min(max(x0(:), lowerBound(:)), upperBound(:));
    lowerBound = lowerBound(:);
    upperBound = upperBound(:);
    [value, g] = fun(x);
    evaluations = 1;
    memory = options.Memory;
    S = zeros(numel(x), 0);
    Yd = zeros(numel(x), 0);
    converged = false;
    stopReason = "iteration-limit";
    iterations = 0;
    pgNorm = NaN;
    if ~isfinite(value) || any(~isfinite(g))
        info = struct('Iterations', 0, 'Evaluations', 1, 'Converged', false, ...
            'StopReason', "non-finite-start", 'ProjectedGradientNorm', NaN);
        return
    end
    for iterations = 1:options.MaxIterations
        blocked = (x <= lowerBound & g > 0) | (x >= upperBound & g < 0);
        pg = g;
        pg(blocked) = 0;
        pgNorm = norm(pg, Inf);
        if pgNorm < options.Tolerance
            converged = true;
            stopReason = "gradient-tolerance";
            break
        end
        direction = -twoLoop(pg, S, Yd);
        direction(blocked) = 0;
        if isempty(S)
            direction = direction / max(1, norm(direction));
        end
        if ~(g.' * direction < 0)
            S = zeros(numel(x), 0);
            Yd = zeros(numel(x), 0);
            direction = -pg / max(1, norm(pg));
        end
        step = 1;
        accepted = false;
        for halving = 1:40 %#ok<NASGU>
            candidate = min(max(x + step * direction, lowerBound), upperBound);
            [trial, trialGradient] = fun(candidate);
            evaluations = evaluations + 1;
            if isfinite(trial) && all(isfinite(trialGradient)) && ...
                    trial <= value + 1e-4 * (g.' * (candidate - x))
                accepted = true;
                break
            end
            step = step / 2;
        end
        if ~accepted
            stopReason = "line-search";
            break
        end
        s = candidate - x;
        yd = trialGradient - g;
        previous = value;
        x = candidate;
        value = trial;
        g = trialGradient;
        if s.' * yd > 1e-10 * norm(s) * norm(yd)
            S = [S, s]; %#ok<AGROW>
            Yd = [Yd, yd]; %#ok<AGROW>
            if size(S, 2) > memory
                S(:, 1) = [];
                Yd(:, 1) = [];
            end
        end
        if abs(previous - value) <= 1e-12 * max(1, abs(value)) && norm(s, Inf) <= 1e-10
            converged = true;
            stopReason = "no-progress";
            break
        end
    end
    info = struct('Iterations', iterations, 'Evaluations', evaluations, ...
        'Converged', converged, 'StopReason', stopReason, 'ProjectedGradientNorm', pgNorm);
end

function r = twoLoop(g, S, Yd)
    %twoLoop - Apply the L-BFGS inverse Hessian estimate to G
    count = size(S, 2);
    q = g;
    a = zeros(count, 1);
    rhoValues = zeros(count, 1);
    for k = count:-1:1
        rhoValues(k) = 1 / (Yd(:, k).' * S(:, k));
        a(k) = rhoValues(k) * (S(:, k).' * q);
        q = q - a(k) * Yd(:, k);
    end
    scaling = 1;
    if count > 0
        scaling = (S(:, end).' * Yd(:, end)) / (Yd(:, end).' * Yd(:, end));
    end
    r = scaling * q;
    for k = 1:count
        b = rhoValues(k) * (Yd(:, k).' * r);
        r = r + S(:, k) * (a(k) - b);
    end
end
