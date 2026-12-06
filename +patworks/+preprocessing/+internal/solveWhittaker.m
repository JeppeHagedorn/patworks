function Z = solveWhittaker(X, weights, lam, penalty, solverType, penaltyIsScaled)
    %solveWhittaker - Solve weighted penalized rowwise least squares
    if nargin < 6 || ~penaltyIsScaled
        penalty = lam * penalty;
    end
    weights = weights(:);
    n = numel(weights);
    idx = (1:n).';
    systemMatrix = penalty + sparse(idx, idx, weights, n, n);
    rhs = X.' .* weights;
    if solverType == "banded"
        [lowerFactor, status] = chol(systemMatrix, 'lower');
        if status ~= 0
            error('patworks:preprocessing:SingularSystem', ...
                'The weighted Whittaker system is not positive definite.');
        end
        Z = (lowerFactor.' \ (lowerFactor \ rhs)).';
    else
        Z = (systemMatrix \ rhs).';
    end
end
