function result = fitWeightedPCA(X, S, R, maxIterations, tolerance, nJobs)
    %fitWeightedPCA - Maximum-likelihood PCA for independent entrywise errors
    %   RESULT = fitWeightedPCA(X,S,R,MAXIT,TOL,JOBS) fits an uncentered
    %   rank-R matrix T*V' to the n-by-p data X by minimizing the
    %   maximum-likelihood criterion for independent Gaussian errors with
    %   known standard deviations S (same size as X):
    %
    %       sum(((X - T*V') ./ S).^2, 'all')
    %
    %   Algorithm (Wentzell et al. 1997; Andrews & Wentzell 1997), for the
    %   uncorrelated-error case without full error covariance matrices:
    %     1. The data are divided by max(abs(X)) and S by a geometric
    %        reference scale, so the iterations run in normalized units.
    %     2. Start from the R leading right singular vectors V of X (the
    %        uncentered SVD). Equal uncertainties make this the exact
    %        optimum (Eckart-Young) and no iterations are run.
    %     3. Otherwise alternate weighted least-squares sweeps:
    %          row sweep    - each row of X is projected onto span(V) with
    %                         its own inverse-variance weights, giving T;
    %          column sweep - each column of X is projected onto span(T)
    %                         with its own weights, giving new loadings,
    %                         which are orthonormalized by a thin QR.
    %        Each sweep minimizes the criterion exactly over one factor, so
    %        the objective cannot increase in exact arithmetic.
    %     4. Stop when the relative decrease of the weighted objective is at
    %        most TOL (tested on log objectives), when the residual is zero,
    %        after MAXIT accepted column/row cycles, or when a numerically
    %        increasing update is rejected.
    %   After the first start converges, a second start (the leading right
    %   singular vectors of X./S) is run only when its initial objective is
    %   already below the converged objective of the first start, which
    %   then stopped at a poorer stationary point; the lower final
    %   objective is kept. This does not certify a global optimum.
    %   The retained factors are rotated by the SVD of T (components in
    %   decreasing singular value order), the largest absolute loading of
    %   each component is made positive, and the training scores are the
    %   weighted projections of the original rows onto the final loadings.
    %
    %   RESULT has fields Loadings, Scores, SingularValues, Objective,
    %   LogObjective, ObjectiveHistory, NormalizedObjectiveHistory,
    %   LogObjectiveHistory, Converged, ExitFlag, NumIterations,
    %   TerminationReason, InputRank and Execution.
    %
    %   See also solveWeightedRows, groupUncertaintyPatterns,
    %   weightedSumOfSquares, patworks.multiway.MLPCA
    %   References:
    %   Wentzell, Andrews, Hamilton, Faber & Kowalski (1997) Maximum
    %   likelihood principal component analysis, J. Chemometrics 11, 339-366.
    %   Andrews & Wentzell (1997) Applications of maximum likelihood
    %   principal component analysis: incomplete data sets and calibration
    %   transfer, Anal. Chim. Acta 350, 341-352.
    [n, p] = size(X);
    dataScale = max(abs(X), [], 'all');
    if dataScale == 0
        error('patworks:multiway:MLPCARank', ...
            'The data matrix is zero; its numerical rank is below NumComponents.');
    end
    smallest = min(S, [], 'all');
    largest = max(S, [], 'all');
    if ~isfinite(largest / smallest)
        error('patworks:multiway:MLPCARange', ...
            'The ratio of the largest to smallest uncertainty is not representable.');
    end
    noiseScale = sqrt(largest) * sqrt(smallest);
    Xn = X ./ dataScale;
    Sn = S ./ noiseScale;

    [U, D, W] = svd(Xn, 'econ');
    values = diag(D);
    inputRank = sum(values > max(n, p) * eps(values(1)));
    if inputRank < R
        error('patworks:multiway:MLPCARank', ...
            'NumComponents (%d) exceeds the numerical rank of the data (%d).', R, inputRank);
    end

    rowPatterns = patworks.multiway.internal.groupUncertaintyPatterns(S);
    columnPatterns = patworks.multiway.internal.groupUncertaintyPatterns(S.');
    work = 2 * n * p * R + 2 * R^2 * (rowPatterns.Count * p + columnPatterns.Count * n);
    execution = patworks.multiway.internal.planWeightedSolves( ...
        max(rowPatterns.Count, columnPatterns.Count), nJobs, work, "MLPCA weighted solves");

    if all(S == S(1), 'all')
        V = W(:, 1:R);
        T = U(:, 1:R) .* values(1:R).';
        [normValue, logValue] = patworks.multiway.internal.weightedSumOfSquares((Xn - T * V.') ./ Sn);
        run = struct('V', V, 'T', T, 'NormalizedHistory', normValue, ...
            'LogHistory', logValue, 'Iterations', 0, 'Converged', true, ...
            'Reason', "uniform-uncertainty-SVD");
    else
        run = startAndAlternate(Xn, Sn, W(:, 1:R), rowPatterns, columnPatterns, ...
            execution, maxIterations, tolerance);
        if run.Converged && run.LogHistory(end) > -Inf
            [~, ~, Wscaled] = svd(Xn ./ Sn, 'econ');
            try
                other = startAndAlternate(Xn, Sn, Wscaled(:, 1:R), rowPatterns, ...
                    columnPatterns, execution, maxIterations, tolerance, run.LogHistory(end));
                if ~isempty(other) && other.LogHistory(end) < run.LogHistory(end)
                    run = other;
                end
            catch problem
                if problem.identifier ~= "patworks:multiway:MLPCARank"
                    rethrow(problem);
                end
            end
        end
    end

    % Order components by the singular values of the fitted matrix and fix signs.
    [~, ~, rotation] = svd(run.T, 'econ');
    V = run.V * rotation;
    [~, largestRow] = max(abs(V), [], 1);
    signs = sign(V(sub2ind(size(V), largestRow, 1:R)));
    signs(signs == 0) = 1;
    V = V .* signs;

    % Training scores: weighted projections of the original rows.
    T = patworks.multiway.internal.solveWeightedRows(X, V, rowPatterns, execution);
    if any(~isfinite(T), 'all')
        error('patworks:multiway:MLPCARange', ...
            'The weighted scores exceed the finite double-precision range.');
    end
    reconstruction = T * V.';
    weighted = (X - reconstruction) ./ S;
    if any(~isfinite(weighted), 'all')
        error('patworks:multiway:MLPCARange', ...
            'The weighted residuals exceed the finite double-precision range.');
    end
    [objective, logObjective] = patworks.multiway.internal.weightedSumOfSquares(weighted);
    if ~isfinite(objective)
        error('patworks:multiway:MLPCARange', ...
            'The weighted objective exceeds the finite double-precision range.');
    end

    logHistory = run.LogHistory + 2 * (log(dataScale) - log(noiseScale));
    result = struct( ...
        'Loadings', V, ...
        'Scores', T, ...
        'SingularValues', vecnorm(T, 2, 1).', ...
        'Objective', objective, ...
        'LogObjective', logObjective, ...
        'ObjectiveHistory', exp(logHistory), ...
        'NormalizedObjectiveHistory', run.NormalizedHistory, ...
        'LogObjectiveHistory', logHistory, ...
        'Converged', run.Converged, ...
        'ExitFlag', double(~run.Converged), ...
        'NumIterations', run.Iterations, ...
        'TerminationReason', run.Reason, ...
        'InputRank', inputRank, ...
        'Execution', execution);
end

function run = startAndAlternate(Xn, Sn, V, rowPatterns, columnPatterns, execution, ...
        maxIterations, tolerance, bound)
    % Project the rows onto the starting loadings, then alternate sweeps.
    % With BOUND, skip (return []) a start whose initial objective is not
    % already below BOUND.
    T = patworks.multiway.internal.solveWeightedRows(Xn, V, rowPatterns, execution);
    requireRank(T);
    [normValue, logValue] = objectiveOf(Xn, Sn, T, V);
    if nargin > 8 && ~(logValue < bound)
        run = [];
        return
    end
    capacity = min(maxIterations, 1000) + 1;  % grows by assignment if needed
    normHistory = zeros(1, capacity);
    logHistory = zeros(1, capacity);
    normHistory(1) = normValue;
    logHistory(1) = logValue;
    iterations = 0;
    converged = false;
    reason = "maximum-iterations";
    if logValue == -Inf
        converged = true;
        reason = "zero-residual";
    else
        transposed = Xn.';
        for iteration = 1:maxIterations
            loadings = patworks.multiway.internal.solveWeightedRows( ...
                transposed, T, columnPatterns, execution);
            [nextV, factor] = qr(loadings, "econ");
            requireTriangularRank(factor);
            nextT = patworks.multiway.internal.solveWeightedRows(Xn, nextV, rowPatterns, execution);
            requireRank(nextT);
            [nextNorm, nextLog] = objectiveOf(Xn, Sn, nextT, nextV);
            change = nextLog - logValue;
            if change > 0
                % Reject a numerically increasing update; keep the previous factors.
                converged = expm1(change) <= tolerance;
                if converged
                    reason = "relative-objective";
                else
                    reason = "nonmonotone-update";
                end
                break
            end
            V = nextV;
            T = nextT;
            logValue = nextLog;
            iterations = iteration;
            normHistory(iteration + 1) = nextNorm;
            logHistory(iteration + 1) = nextLog;
            if nextLog == -Inf
                converged = true;
                reason = "zero-residual";
                break
            end
            if -expm1(change) <= tolerance
                converged = true;
                reason = "relative-objective";
                break
            end
        end
    end
    run = struct('V', V, 'T', T, ...
        'NormalizedHistory', normHistory(1:iterations + 1), ...
        'LogHistory', logHistory(1:iterations + 1), ...
        'Iterations', iterations, 'Converged', converged, 'Reason', reason);
end

function [normValue, logValue] = objectiveOf(Xn, Sn, T, V)
    [normValue, logValue] = patworks.multiway.internal.weightedSumOfSquares((Xn - T * V.') ./ Sn);
    if isnan(logValue) || logValue == Inf
        error('patworks:multiway:MLPCARange', ...
            'The weighted objective is not representable in double precision.');
    end
end

function requireRank(factor)
    [~, triangle] = qr(factor, "econ");
    requireTriangularRank(triangle);
end

function requireTriangularRank(triangle)
    d = abs(diag(triangle));
    if isempty(d) || ~all(isfinite(d)) || min(d) <= max(size(triangle)) * eps(max(d))
        error('patworks:multiway:MLPCARank', ...
            'The weighted fit lost numerical rank; reduce NumComponents.');
    end
end
