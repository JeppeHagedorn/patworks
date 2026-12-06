function model = svmBinaryFit(X, y, cost, settings)
    %svmBinaryFit - Solve one bounded C-SVM dual with deterministic Platt SMO
    %   Pair updates follow Platt (1998) with feasible endpoint comparison
    %   for zero curvature and a bounded CacheSizeMB kernel column cache.

    n = size(X, 1);
    budget = max(0, floor(settings.CacheSizeMB * 1024^2));
    alpha = zeros(n, 1);
    errors = -y;
    bias = 0;
    steps = 0;
    sweeps = 0;
    boundTolerance = min(8 * eps(cost), cost / 8);

    if 8 * n * n <= budget
        full = patworks.classification.internal.svmKernel( ...
            X, X, settings.Kernel, settings.KernelScale, settings.Degree, settings.Coef0);
        cache = zeros(0, 0);
        cached = zeros(0, 1);
        cursor = 0;
        cacheBytes = 8 * numel(full);
    else
        full = [];
        capacity = min(n, floor(budget / (8 * n)));
        cache = zeros(n, capacity);
        cached = zeros(capacity, 1);
        cursor = 0;
        cacheBytes = 8 * numel(cache);
    end

    examineAll = true;
    changed = 0;
    while (examineAll || changed > 0) && steps < settings.MaxIterations
        changed = 0;
        sweeps = sweeps + 1;
        if examineAll
            indices = (1:n).';
        else
            indices = find(alpha > 0 & alpha < cost - boundTolerance);
        end

        for index = reshape(indices, 1, [])
            if steps >= settings.MaxIterations
                break
            end
            steps = steps + 1;
            residual = y(index) * errors(index);
            violatesLower = residual < -settings.Tolerance && ...
                alpha(index) < cost(index) - boundTolerance(index);
            violatesUpper = residual > settings.Tolerance && alpha(index) > 0;
            if ~(violatesLower || violatesUpper)
                continue
            end

            nonbound = find(alpha > 0 & alpha < cost - boundTolerance);
            updated = false;
            if numel(nonbound) > 1
                [~, choice] = max(abs(errors(index) - errors(nonbound)));
                updated = takeStep(index, nonbound(choice));
            end
            if ~updated
                nbCount = numel(nonbound);
                ordered = nonbound(mod((0:nbCount-1) + index - 1, max(1, nbCount)) + 1);
                for second = reshape(ordered, 1, [])
                    if takeStep(index, second)
                        updated = true;
                        break
                    end
                end
            end
            if ~updated
                ordered = mod((0:n-1) + index, n) + 1;
                for second = ordered
                    if takeStep(index, second)
                        updated = true;
                        break
                    end
                end
            end
            changed = changed + double(updated);
        end

        if examineAll
            examineAll = false;
        elseif changed == 0
            examineAll = true;
        end
    end

    coefficient = alpha .* y;
    support = find(alpha > 0);
    if ~isempty(full)
        fitted = full * coefficient;
    elseif settings.Kernel == "linear"
        fitted = X * (X.' * coefficient);
    else
        fitted = zeros(n, 1);
        for index = reshape(support, 1, [])
            fitted = fitted + coefficient(index) * kernelColumn(index);
        end
    end

    margin = y .* (fitted + bias);
    lower = alpha < cost - boundTolerance;
    upper = alpha > 0;
    kkt = max([0; 1 - margin(lower); margin(upper) - 1]);
    normSquared = max(0, coefficient.' * fitted);
    primal = 0.5 * normSquared + sum(cost .* max(0, 1 - margin));
    dual = sum(alpha) - 0.5 * normSquared;
    if any(~isfinite([primal; dual; bias; kkt; alpha]))
        error('patworks:classification:NumericalRange', ...
            'SVM arithmetic exceeded numeric range; rescale inputs or costs.');
    end

    converged = kkt <= settings.Tolerance;
    stopReason = "optimality-tolerance";
    if ~converged
        if steps >= settings.MaxIterations
            stopReason = "iteration-limit";
        else
            stopReason = "pair-updates-stalled";
        end
    end

    convergence = struct('Converged', converged, 'KKTResidual', kkt, ...
        'EqualityResidual', abs(y.' * alpha), 'PrimalObjective', primal, ...
        'DualObjective', dual, 'DualityGap', max(0, primal - dual), ...
        'Iterations', steps, 'Sweeps', sweeps, 'StopReason', stopReason, ...
        'KernelCacheBytes', cacheBytes, 'SupportVectorCount', numel(support));

    weightVector = [];
    if settings.Kernel == "linear"
        weightVector = X.' * coefficient;
    end
    model = struct('SupportVectors', X(support, :), 'Coefficients', coefficient(support), ...
        'Alpha', alpha(support), 'SupportIndices', support, 'Bias', bias, ...
        'WeightVector', weightVector, 'Convergence', convergence);

    function column = kernelColumn(which)
        if ~isempty(full)
            column = full(:, which);
            return
        end
        found = find(cached == which, 1);
        if ~isempty(found)
            column = cache(:, found);
            return
        end
        column = patworks.classification.internal.svmKernel( ...
            X, X(which, :), settings.Kernel, settings.KernelScale, settings.Degree, settings.Coef0);
        if ~isempty(cached)
            cursor = mod(cursor, numel(cached)) + 1;
            cached(cursor) = which;
            cache(:, cursor) = column;
        end
    end

    function accepted = takeStep(first, second)
        accepted = false;
        if first == second
            return
        end
        ai = alpha(first);
        aj = alpha(second);
        yi = y(first);
        yj = y(second);
        same = yi * yj;

        if yi ~= yj
            low = max(0, aj - ai);
            high = min(cost(second), cost(first) + aj - ai);
        else
            low = max(0, ai + aj - cost(first));
            high = min(cost(second), ai + aj);
        end
        if high <= low
            return
        end

        ki = kernelColumn(first);
        kj = kernelColumn(second);
        curvature = max(0, ki(first) + kj(second) - 2 * ki(second));
        derivative = yj * (errors(first) - errors(second));

        if curvature > 0
            next = min(high, max(low, aj + derivative / curvature));
        else
            delta = [low - aj, high - aj];
            gain = derivative * delta - 0.5 * curvature * delta.^2;
            [best, choice] = max(gain);
            if best <= 0
                return
            end
            bounds = [low, high];
            next = bounds(choice);
        end

        if abs(next - aj) <= 8 * eps(max(abs(next), abs(aj)))
            return
        end

        nextFirst = ai + same * (aj - next);
        if nextFirst < 0
            nextFirst = 0;
            next = aj + same * ai;
        elseif nextFirst > cost(first)
            nextFirst = cost(first);
            next = aj + same * (ai - nextFirst);
        end

        di = nextFirst - ai;
        dj = next - aj;
        b1 = bias - errors(first) - yi * di * ki(first) - yj * dj * ki(second);
        b2 = bias - errors(second) - yi * di * ki(second) - yj * dj * kj(second);
        if nextFirst > 0 && nextFirst < cost(first) - boundTolerance(first)
            nextBias = b1;
        elseif next > 0 && next < cost(second) - boundTolerance(second)
            nextBias = b2;
        else
            nextBias = (b1 + b2) / 2;
        end

        errors = errors + yi * di * ki + yj * dj * kj + (nextBias - bias);
        alpha(first) = nextFirst;
        alpha(second) = next;
        bias = nextBias;
        accepted = true;
    end
end
