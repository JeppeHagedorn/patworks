function loading = sparseLoading(direction, bound, nonnegative)
    %sparseLoading - Maximize a linear form on a unit L2/L1-bounded sphere
    %   U = sparseLoading(A, C, NONNEGATIVE) returns argmax a'*u subject to
    %   ||u||_2 <= 1 and ||u||_1 <= C (and u >= 0 with NONNEGATIVE): the
    %   loading update of the penalised matrix decomposition (Witten,
    %   Tibshirani & Hastie 2009, Biostatistics 10, 515-534). The solution
    %   is a soft-thresholded, normalised a, u = S(a,lambda)/||S(a,lambda)||,
    %   with lambda = 0 if that already satisfies the L1 bound, and
    %   otherwise the lambda at which ||u||_1 = C, found by bisection.
    direction = double(direction(:));
    p = numel(direction);
    if nonnegative
        values = max(direction, 0);
        signs = ones(p, 1);
        % No positive entry: over nonnegative unit vectors a'*u is largest
        % at the coordinate with the largest (least negative) a_i.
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
    % Tied maximum: m entries share the largest |a| (= 1 after scaling).
    % Then a'*u <= max|a|*||u||_1 <= C for every feasible u, and the bound
    % C is attained by any u >= 0 supported on the tied set with
    % ||u||_1 = C and ||u||_2 <= 1. When C < sqrt(m), the soft threshold
    % cannot separate the tied entries, so one such u is built directly on
    % N = ceil(C^2) of them (N >= C^2 makes ||u||_2 = 1 reachable): N-1
    % entries f = (C+delta)/N and one entry l = C - (N-1)*f, so the sum
    % is C, and delta^2 = (N - C^2)/(N-1) gives (N-1)*f^2 + l^2 = 1.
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
    % Bisection on the soft-threshold level lambda in [0, 1] (|a| scaled to
    % max 1): ||S(a,lambda)/||S(a,lambda)|| ||_1 decreases as lambda grows.
    % BEST keeps the last feasible u (L1 <= C). 70 halvings take the
    % bracket below eps of 1; the 8-ulp test stops earlier at round-off.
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
