function loading = sparseLoading(direction, bound, nonnegative)
    %sparseLoading - Maximize a linear form on a unit L2/L1-bounded sphere
    direction = double(direction(:));
    p = numel(direction);
    if nonnegative
        values = max(direction, 0);
        signs = ones(p, 1);
        if ~any(values)
            [~, idx] = max(direction);
            loading = zeros(p, 1);
            loading(idx) = 1;
            return
        end
    else
        values = abs(direction);
        signs = sign(direction);
        signs(signs == 0) = 1;
    end
    maximum = max(values);
    if maximum == 0
        loading = zeros(p, 1);
        loading(1) = 1;
        return
    end
    values = values / maximum;
    unit = values / norm(values);
    if sum(unit) <= bound
        loading = unit .* signs;
        return
    end
    tied = find(values == 1);
    if bound < sqrt(numel(tied))
        number = min(numel(tied), ceil(bound^2));
        loading = zeros(p, 1);
        if number == 1
            loading(tied(1)) = 1;
        else
            delta = sqrt(max(0, (number - bound^2) / (number - 1)));
            first = (bound + delta) / number;
            last = bound - (number - 1) * first;
            loading(tied(1:number - 1)) = first;
            loading(tied(number)) = last;
        end
        loading = loading .* signs;
        return
    end
    lower = 0;
    upper = 1;
    best = zeros(p, 1);
    [~, idx] = max(values);
    best(idx) = 1;
    for iteration = 1:70
        middle = (lower + upper) / 2;
        candidate = max(values - middle, 0);
        candidateNorm = norm(candidate);
        if candidateNorm == 0
            upper = middle;
            continue
        end
        candidate = candidate / candidateNorm;
        if sum(candidate) > bound
            lower = middle;
        else
            upper = middle;
            best = candidate;
        end
        if upper - lower <= 8 * eps(max(upper, realmin))
            break
        end
    end
    loading = best .* signs;
end
