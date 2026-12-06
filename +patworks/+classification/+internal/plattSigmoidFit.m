function [A, B, info] = plattSigmoidFit(decision, labels)
    %plattSigmoidFit - Fit P(y=+1|f) = 1/(1+exp(A*f+B)) to decision values
    %   [A, B, INFO] = plattSigmoidFit(F, Y) fits Platt's (1999) sigmoid to
    %   out-of-sample decision values F and labels Y = +1/-1 with the
    %   regularised targets (N+ + 1)/(N+ + 2) and 1/(N- + 2), by the Newton
    %   method with backtracking line search of Lin, Lin & Weng (2007,
    %   Machine Learning 68:267, Algorithm 1), which is stable for large |F|.
    %
    %   See also plattProbability, pairwiseCoupling
    decision = double(decision(:));
    labels = double(labels(:));
    positives = nnz(labels > 0);
    negatives = numel(labels) - positives;
    hiTarget = (positives + 1) / (positives + 2);
    loTarget = 1 / (negatives + 2);
    target = loTarget * ones(size(labels));
    target(labels > 0) = hiTarget;

    maxIterations = 100;
    minStep = 1e-10;
    sigma = 1e-12;
    tolerance = 1e-5;
    A = 0;
    B = log((negatives + 1) / (positives + 1));
    value = objective(A, B);
    iterations = 0;
    converged = false;
    for iterations = 1:maxIterations
        fApB = decision * A + B;
        [p, q] = probabilities(fApB);
        d2 = p .* q;
        h11 = sigma + sum(decision.^2 .* d2);
        h22 = sigma + sum(d2);
        h21 = sum(decision .* d2);
        d1 = target - p;
        g1 = sum(decision .* d1);
        g2 = sum(d1);
        if abs(g1) < tolerance && abs(g2) < tolerance
            converged = true;
            break
        end
        determinant = h11 * h22 - h21^2;
        dA = -(h22 * g1 - h21 * g2) / determinant;
        dB = -(-h21 * g1 + h11 * g2) / determinant;
        slope = g1 * dA + g2 * dB;
        step = 1;
        while step >= minStep
            newA = A + step * dA;
            newB = B + step * dB;
            newValue = objective(newA, newB);
            if newValue < value + 1e-4 * step * slope
                A = newA;
                B = newB;
                value = newValue;
                break
            end
            step = step / 2;
        end
        if step < minStep
            break
        end
    end
    info = struct('Iterations', iterations, 'Converged', converged, ...
        'NegativeLogLikelihood', value);

    function total = objective(a, b)
        fApB = decision * a + b;
        positive = fApB >= 0;
        terms = zeros(size(fApB));
        terms(positive) = target(positive) .* fApB(positive) + log1p(exp(-fApB(positive)));
        terms(~positive) = (target(~positive) - 1) .* fApB(~positive) + log1p(exp(fApB(~positive)));
        total = sum(terms);
    end
end

function [p, q] = probabilities(fApB)
    % p = 1/(1+exp(fApB)), q = 1 - p, without overflow.
    p = zeros(size(fApB));
    q = p;
    positive = fApB >= 0;
    e = exp(-fApB(positive));
    p(positive) = e ./ (1 + e);
    q(positive) = 1 ./ (1 + e);
    e = exp(fApB(~positive));
    p(~positive) = 1 ./ (1 + e);
    q(~positive) = e ./ (1 + e);
end
