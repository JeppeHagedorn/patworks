function result = smoSolve(X, index, y, p, bound, alpha, settings)
    %smoSolve - Solve a box-constrained SVM dual by SMO with WSS2 selection
    %   RESULT = smoSolve(X, INDEX, Y, P, BOUND, ALPHA, SETTINGS) minimises
    %
    %       f(a) = 0.5*a'*Q*a + P'*a,  0 <= a <= BOUND,
    %
    %   with Q(s,t) = Y(s)*Y(t)*k(X(INDEX(s),:), X(INDEX(t),:)), Y = +1/-1,
    %   from the feasible start ALPHA, keeping the linear equality
    %   constraint(s) that ALPHA satisfies:
    %       SETTINGS.Formulation = "standard" - Y'*a fixed (C-SVC, epsilon-SVR,
    %                                           one-class SVM)
    %       SETTINGS.Formulation = "nu"       - sum(a(Y>0)) and sum(a(Y<0))
    %                                           fixed separately (nu-SVC,
    %                                           nu-SVR)
    %   INDEX maps each dual variable to a row of X, so epsilon-SVR and
    %   nu-SVR (two variables per sample) share one kernel cache.
    %
    %   The working pair uses the second-order rule WSS2 of Fan, Chen & Lin
    %   (2005, JMLR 6:1889) and the analytic two-variable update of Chang &
    %   Lin (2011, ACM TIST 2:27, LIBSVM); this is a clean MATLAB
    %   implementation from the papers, without shrinking. It stops when
    %   the maximal KKT violation m(a) - M(a) falls below
    %   SETTINGS.Tolerance or after SETTINGS.MaxIterations pair updates.
    %
    %   SETTINGS fields: Kernel, KernelScale, Degree, Coef0, Tolerance,
    %   MaxIterations, CacheSizeMB, Formulation.
    %
    %   RESULT fields: Alpha, Gradient (Q*a + P), Rho (decision offset:
    %   f(x) = sum(Y.*a.*k) - Rho), R (nu formulation only; [] otherwise),
    %   Objective, MaximalViolation, Iterations, Converged, StopReason,
    %   KernelCacheBytes, Solver. No error is raised.
    %
    %   See also patworks.internal.kernel.kernelMatrix

    index = index(:);
    y = double(y(:));
    p = double(p(:));
    bound = double(bound(:));
    alpha = double(alpha(:));
    l = numel(y);
    m = size(X, 1);
    tau = 1e-12;
    tolerance = settings.Tolerance;
    isNu = string(settings.Formulation) == "nu";
    kind = string(settings.Kernel);
    scale = settings.KernelScale;
    if isempty(scale)
        scale = 1;
    end
    degree = settings.Degree;
    coef0 = settings.Coef0;

    rowDiagonal = patworks.internal.kernel.kernelDiagonal(X, kind, scale, degree, coef0);
    diagonal = rowDiagonal(index);

    budget = max(0, floor(settings.CacheSizeMB * 1024^2));
    if 8 * m * m <= budget
        gram = patworks.internal.kernel.kernelMatrix(X, X, kind, scale, degree, coef0);
        cache = zeros(0, 0);
        cached = zeros(0, 1);
        cacheBytes = 8 * numel(gram);
    else
        gram = [];
        capacity = min(m, max(2, floor(budget / (8 * m))));
        cache = zeros(m, capacity);
        cached = zeros(capacity, 1);
        cacheBytes = 8 * numel(cache);
    end
    cursor = 0;

    % Gradient at the start: P + Q*a.
    grad = p;
    active = find(alpha ~= 0);
    if ~isempty(active)
        if ~isempty(gram)
            rows = index(active);
            grad = grad + y .* (gram(index, rows) * (y(active) .* alpha(active)));
        else
            for t = reshape(active, 1, [])
                grad = grad + alpha(t) * qColumn(t);
            end
        end
    end

    iterations = 0;
    converged = false;
    violation = Inf;
    while true
        if isNu
            [i, j, violation] = selectNu();
        else
            [i, j, violation] = selectStandard();
        end
        if violation < tolerance
            converged = true;
            break
        end
        if iterations >= settings.MaxIterations || j == 0
            break
        end
        iterations = iterations + 1;
        updatePair(i, j);
    end

    stopReason = "optimality-tolerance";
    if ~converged
        stopReason = "iteration-limit";
        if iterations < settings.MaxIterations
            stopReason = "no-working-pair";
        end
    end

    r = [];
    if isNu
        [rho, r] = nuOffset();
    else
        rho = standardOffset();
    end
    objective = 0.5 * alpha.' * (grad + p);

    result = struct('Alpha', alpha, 'Gradient', grad, 'Rho', rho, 'R', r, ...
        'Objective', objective, 'MaximalViolation', violation, ...
        'Iterations', iterations, 'Converged', converged, 'StopReason', stopReason, ...
        'KernelCacheBytes', cacheBytes, 'Solver', "smo-wss2");

    % ------------------------------------------------------------------
    function column = kernelColumn(row)
        % Kernel between all rows of X and row ROW (m-by-1).
        if ~isempty(gram)
            column = gram(:, row);
            return
        end
        found = find(cached == row, 1);
        if ~isempty(found)
            column = cache(:, found);
            return
        end
        column = patworks.internal.kernel.kernelMatrix( ...
            X, X(row, :), kind, scale, degree, coef0);
        cursor = mod(cursor, numel(cached)) + 1;
        cached(cursor) = row;
        cache(:, cursor) = column;
    end

    function column = qColumn(t)
        k = kernelColumn(index(t));
        column = y .* (y(t) * k(index));
    end

    function [i, j, gap] = selectStandard()
        % WSS2 (Fan, Chen & Lin 2005, Algorithm 2 with tau for a <= 0).
        i = 0;
        j = 0;
        minusYG = -y .* grad;
        upSet = (y > 0 & alpha < bound) | (y < 0 & alpha > 0);
        lowSet = (y > 0 & alpha > 0) | (y < 0 & alpha < bound);
        if ~any(upSet) || ~any(lowSet)
            gap = 0;
            return
        end
        candidates = find(upSet);
        [gmax, pick] = max(minusYG(candidates));
        i = candidates(pick);
        gmax2 = max(-minusYG(lowSet));
        gap = gmax + gmax2;
        if gap < tolerance
            return
        end
        k = kernelColumn(index(i));
        k = k(index);
        b = gmax - minusYG;
        valid = lowSet & b > 0;
        if ~any(valid)
            return
        end
        a = diagonal(i) + diagonal - 2 * k;
        a(a <= 0) = tau;
        score = -(b.^2) ./ a;
        score(~valid) = Inf;
        [~, j] = min(score);
    end

    function [i, j, gap] = selectNu()
        % WSS2 restricted to pairs with equal labels (Chang & Lin 2011, 4.1.2).
        i = 0;
        j = 0;
        posUp = y > 0 & alpha < bound;
        negUp = y < 0 & alpha > 0;
        posLow = y > 0 & alpha > 0;
        negLow = y < 0 & alpha < bound;
        gmaxp = -Inf;
        gmaxn = -Inf;
        ipos = 0;
        ineg = 0;
        if any(posUp)
            candidates = find(posUp);
            [gmaxp, pick] = max(-grad(candidates));
            ipos = candidates(pick);
        end
        if any(negUp)
            candidates = find(negUp);
            [gmaxn, pick] = max(grad(candidates));
            ineg = candidates(pick);
        end
        gmaxp2 = -Inf;
        gmaxn2 = -Inf;
        if any(posLow)
            gmaxp2 = max(grad(posLow));
        end
        if any(negLow)
            gmaxn2 = max(-grad(negLow));
        end
        gap = max(gmaxp + gmaxp2, gmaxn + gmaxn2);
        if ~(gap >= tolerance)
            if isnan(gap)
                gap = 0;
            end
            return
        end
        score = Inf(l, 1);
        if ipos > 0
            k = kernelColumn(index(ipos));
            k = k(index);
            gradDiff = gmaxp + grad;
            valid = posLow & gradDiff > 0;
            a = diagonal(ipos) + diagonal - 2 * k;
            a(a <= 0) = tau;
            score(valid) = -(gradDiff(valid).^2) ./ a(valid);
        end
        if ineg > 0
            k = kernelColumn(index(ineg));
            k = k(index);
            gradDiff = gmaxn - grad;
            valid = negLow & gradDiff > 0;
            a = diagonal(ineg) + diagonal - 2 * k;
            a(a <= 0) = tau;
            score(valid) = -(gradDiff(valid).^2) ./ a(valid);
        end
        [best, j] = min(score);
        if ~isfinite(best)
            j = 0;
            return
        end
        if y(j) > 0
            i = ipos;
        else
            i = ineg;
        end
    end

    function updatePair(i, j)
        ki = kernelColumn(index(i));
        kij = ki(index(j));
        Ci = bound(i);
        Cj = bound(j);
        oldI = alpha(i);
        oldJ = alpha(j);
        curvature = diagonal(i) + diagonal(j) - 2 * kij;
        if curvature <= 0
            curvature = tau;
        end
        ai = oldI;
        aj = oldJ;
        if y(i) ~= y(j)
            delta = (-grad(i) - grad(j)) / curvature;
            difference = ai - aj;
            ai = ai + delta;
            aj = aj + delta;
            if difference > 0
                if aj < 0
                    aj = 0;
                    ai = difference;
                end
            elseif ai < 0
                ai = 0;
                aj = -difference;
            end
            if difference > Ci - Cj
                if ai > Ci
                    ai = Ci;
                    aj = Ci - difference;
                end
            elseif aj > Cj
                aj = Cj;
                ai = Cj + difference;
            end
        else
            delta = (grad(i) - grad(j)) / curvature;
            total = ai + aj;
            ai = ai - delta;
            aj = aj + delta;
            if total > Ci
                if ai > Ci
                    ai = Ci;
                    aj = total - Ci;
                end
            elseif aj < 0
                aj = 0;
                ai = total;
            end
            if total > Cj
                if aj > Cj
                    aj = Cj;
                    ai = total - Cj;
                end
            elseif ai < 0
                ai = 0;
                aj = total;
            end
        end
        alpha(i) = ai;
        alpha(j) = aj;
        deltaI = ai - oldI;
        deltaJ = aj - oldJ;
        kj = kernelColumn(index(j));
        grad = grad + y .* (y(i) * deltaI * ki(index) + y(j) * deltaJ * kj(index));
    end

    function rho = standardOffset()
        yG = y .* grad;
        atUpper = alpha >= bound;
        atLower = alpha <= 0;
        free = ~atUpper & ~atLower;
        if any(free)
            rho = mean(yG(free));
            return
        end
        ubSet = (atUpper & y < 0) | (atLower & y > 0);
        lbSet = (atUpper & y > 0) | (atLower & y < 0);
        ub = min([Inf; yG(ubSet)]);
        lb = max([-Inf; yG(lbSet)]);
        rho = boundedMidpoint(ub, lb);
    end

    function [rho, r] = nuOffset()
        atUpper = alpha >= bound;
        atLower = alpha <= 0;
        free = ~atUpper & ~atLower;
        r1 = classOffset(y > 0);
        r2 = classOffset(y < 0);
        rho = (r1 - r2) / 2;
        r = (r1 + r2) / 2;

        function value = classOffset(members)
            if any(free & members)
                value = mean(grad(free & members));
                return
            end
            ub = min([Inf; grad(atLower & members)]);
            lb = max([-Inf; grad(atUpper & members)]);
            value = boundedMidpoint(ub, lb);
        end
    end
end

function value = boundedMidpoint(ub, lb)
    if isfinite(ub) && isfinite(lb)
        value = (ub + lb) / 2;
    elseif isfinite(ub)
        value = ub;
    elseif isfinite(lb)
        value = lb;
    else
        value = 0;
    end
end
