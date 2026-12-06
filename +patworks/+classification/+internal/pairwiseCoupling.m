function P = pairwiseCoupling(R, pairs, classCount)
    %pairwiseCoupling - Combine pairwise class probabilities into class probabilities
    %   P = pairwiseCoupling(R, PAIRS, K) returns the n-by-K class
    %   probabilities from the n-by-numPairs pairwise probabilities R, where
    %   R(:,t) estimates P(class PAIRS(t,1) | class PAIRS(t,1) or PAIRS(t,2)).
    %   It solves method 2 of Wu, Lin & Weng (2004, JMLR 5:975),
    %       min_p  sum_i sum_{j~=i} (r_ji*p_i - r_ij*p_j)^2,  sum(p) = 1,
    %   by their fixed-point iteration (also used by LIBSVM). Pairwise
    %   values are clipped to [1e-7, 1-1e-7]. Rows of P sum to one.
    %
    %   See also plattProbability
    n = size(R, 1);
    P = zeros(n, classCount);
    R = min(max(R, 1e-7), 1 - 1e-7);
    if classCount == 2
        P = [R(:, 1), 1 - R(:, 1)];
        return
    end
    maxIterations = max(100, classCount);
    tolerance = 0.005 / classCount;
    for row = 1:n
        r = zeros(classCount);
        for t = 1:size(pairs, 1)
            r(pairs(t, 1), pairs(t, 2)) = R(row, t);
            r(pairs(t, 2), pairs(t, 1)) = 1 - R(row, t);
        end
        Q = -(r.' .* r);
        Q(1:classCount + 1:end) = sum(r.^2, 1) - diag(r).'.^2;
        p = ones(classCount, 1) / classCount;
        for iteration = 1:maxIterations
            Qp = Q * p;
            pQp = p.' * Qp;
            if max(abs(Qp - pQp)) < tolerance
                break
            end
            for t = 1:classCount
                change = (-Qp(t) + pQp) / Q(t, t);
                p(t) = p(t) + change;
                pQp = (pQp + change * (change * Q(t, t) + 2 * Qp(t))) / (1 + change)^2;
                Qp = (Qp + change * Q(:, t)) / (1 + change);
                p = p / (1 + change);
            end
        end
        P(row, :) = p.';
    end
end
