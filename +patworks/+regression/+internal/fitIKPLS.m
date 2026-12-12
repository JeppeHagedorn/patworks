function state = fitIKPLS(X, Y, count, scale, algorithm, dataType, computeVariance)
    %fitIKPLS - Fit the Improved Kernel PLS recurrence
    %   STATE = fitIKPLS(X, Y, A, SCALE, ALGORITHM, DTYPE, COMPUTEVARIANCE)
    %   fits A PLS components to X (n-by-p) and Y (n-by-q), samples in rows,
    %   after centring (and, with SCALE, autoscaling) in preparePLSBlocks.
    %   ALGORITHM is 1 or 2: algorithm 1 or 2 of Dayal & MacGregor (1997).
    %   Adapted from IKPLS 6.1.2 by Ole-Christian Galbo Engstrom.
    %   See third_party/IKPLS_LICENSE.txt and third_party/IKPLS_NOTICE.txt.
    %
    %   The recurrence (Dayal & MacGregor 1997, "Improved PLS algorithms").
    %   Names in the code against the paper's symbols:
    %       crossCovariance - (X'Y)_a, p-by-q: X'Y of the deflated data. Only
    %                         this product is deflated; X and Y never are.
    %       gram            - X'X, p-by-p (algorithm 2 only)
    %       weight   w_a    - p-by-1 unit weight, the dominant left singular
    %                         vector of (X'Y)_a (the NIPALS weight of the
    %                         deflated X); stored in W
    %       rotation r_a    - p-by-1 rotation, t_a = X*r_a on the UNdeflated
    %                         X: r_a = w_a - sum_{j<a} (p_j'*w_a) r_j; in R
    %       score    t_a    - n-by-1 score X*r_a; NOT normalised, so the
    %                         scores in T are orthogonal but t_a'*t_a varies
    %       scoreNorm       - t_a'*t_a, the SQUARED norm of the score (the
    %                         paper's t'*t; the name is historical)
    %       hx              - X'*t_a (= X'X*r_a in algorithm 2); in HX
    %       loading  p_a    - X loading X'*t_a/(t_a'*t_a); in P
    %       responseLoading q_a - Y loading r_a'*(X'Y)_a/(t_a'*t_a); in Q
    %   Per component a = 1..A:
    %       1. w_a from (X'Y)_a (dominantDirection below)
    %       2. r_a = w_a - R_{a-1}*(P_{a-1}'*w_a)   (so R'*P = I)
    %       3. algorithm 1: t_a = X*r_a, t'*t and p_a = X'*t_a/(t'*t)
    %          algorithm 2: t'*t = r_a'*(X'X)*r_a and p_a = (X'X)*r_a/(t'*t),
    %          without touching the n rows (faster when n >> p)
    %       4. q_a = r_a'*(X'Y)_a/(t'*t)
    %       5. (X'Y)_{a+1} = (X'Y)_a - p_a*q_a'*(t'*t), which equals X'Y of
    %          X deflated by t_a (rank-one update of a p-by-q matrix)
    %       6. B_a = B_{a-1} + r_a*q_a', the a-component coefficients
    %   Shapes: W, P, R and HX are p-by-A, Q is q-by-A, T is n-by-A; the
    %   coefficients are p-by-q in the centred (scaled) space, and
    %   ComponentCoefficients is A-by-p-by-q. Scores are unnormalised here
    %   but unit-norm in fitSIMPLS: see the note there.
    %
    %   Stopping rule: components stop (STABLE < A, and finalizePLSState
    %   warns patworks:regression:UnstableComponents) when the dominant
    %   singular value of (X'Y)_a falls below eps times the reference S0
    %   described below (no covariance left to explain), or when t'*t falls
    %   below eps times the largest t'*t so far (X has run out of rank).
    %
    %   References:
    %       Dayal, B.S., MacGregor, J.F. (1997). Improved PLS algorithms.
    %       Journal of Chemometrics 11, 73-85.
    %       Engstrom, O.-C.G. et al. IKPLS (software, version 6.1.2),
    %       https://github.com/sm00thix/ikpls

    if nargin < 7
        computeVariance = true;
    end

    [X, Y, state, machineEpsilon] = patworks.regression.internal.preparePLSBlocks( ...
        X, Y, scale, dataType);
    [n, p] = size(X);
    q = size(Y, 2);

    crossCovariance = X.' * Y;
    % The stopping tests are relative to the initial cross-covariance
    % magnitude S0 = ||X'Y||_F: ||X'y_a|| <= eps*S0 (q = 1, q < p) and
    % lambda_max(S*S') <= eps*S0*||X'Y||_F (q >= p), so rescaling X or Y does not
    % change the number of stable components. Up to 0.20 they compared
    % with an absolute eps (as IKPLS), and data in small units (around
    % 1e-5 with several responses) got zero components. S0 is at least
    % 4*sqrt(n)*||X||_F*||mean(Y)./std(Y)||, the size of X'Y when the
    % centred Y is only rounding error (a constant response), which scales
    % with the data in the same way. For q >= p the test is on the
    % eigenvalue lambda = sigma^2 of S*S', so it stops at sigma below
    % about sqrt(eps)*S0: the eigenvalues of a Gram matrix are only
    % resolved to eps*||S||^2, so a smaller sigma cannot be told from zero.
    crossNorm = norm(crossCovariance, 'fro');
    initialNorm = max(crossNorm, ...
        4 * sqrt(n) * norm(X, 'fro') * norm(state.YMean ./ state.YStd));
    gram = [];
    if algorithm == 2
        gram = X.' * X;
    end

    W = zeros(p, count, 'like', X);
    P = zeros(p, count, 'like', X);
    Q = zeros(q, count, 'like', Y);
    R = zeros(p, count, 'like', X);
    T = zeros(n, count, 'like', X);
    HX = zeros(p, count, 'like', X);
    coefficients = zeros(p, q, 'like', X);
    allCoefficients = zeros(count, p, q, 'like', X);
    stable = count;
    largestScoreNorm = 0;

    for component = 1:count
        [weight, weightNorm, eigenResponse, eigenvalue, ok] = ...
            dominantDirection(crossCovariance, p, q, machineEpsilon, initialNorm, crossNorm);
        if ~ok
            stable = component - 1;
            break
        end

        % Step 2: r_a = w_a - sum_j (p_j'*w_a) r_j maps the weight of the
        % deflated X to a direction on the undeflated X (t_a = X*r_a). It
        % makes R'*P = I, the identity that lets the recurrence deflate
        % only X'Y.
        if component == 1
            rotation = weight;
        elseif component == 2
            rotation = weight - (P(:, 1).' * weight) * R(:, 1);
        else
            rotation = weight - R(:, 1:component-1) * (P(:, 1:component-1).' * weight);
        end

        % Step 3: scoreNorm is t'*t, a SQUARED norm. Algorithm 2 gets it
        % from the Gram matrix, r'*(X'X)*r, without forming t.
        if algorithm == 1
            score = X * rotation;
            scoreNorm = score.' * score;
        else
            rotationGram = rotation.' * gram;
            scoreNorm = rotationGram * rotation;
        end

        % A score that is round-off relative to the largest one so far
        % means X has no rank left in the direction r_a (e.g. A >= n).
        largestScoreNorm = max(largestScoreNorm, scoreNorm);
        if scoreNorm <= machineEpsilon * largestScoreNorm
            stable = component - 1;
            break
        end

        if algorithm == 1
            hx = (score.' * X).';
        else
            hx = rotationGram.';
        end
        loading = hx / scoreNorm;

        % Step 4: q_a = (X'Y)_a'*r_a/(t'*t). Because R'*P = I, r_a'*(X'Y)_a
        % equals w_a'*(X'Y)_a, which dominantDirection already has: the
        % norm ||X'y_a|| for q == 1, sqrt(lambda)*c for q < p (c the unit
        % eigenvector of S'*S). Only q >= p forms the product.
        if q == 1
            responseLoading = weightNorm / scoreNorm;
        elseif q < p
            responseLoading = eigenResponse * (sqrt(eigenvalue) / scoreNorm);
        else
            responseLoading = (rotation.' * crossCovariance).' / scoreNorm;
        end

        W(:, component) = weight;
        P(:, component) = loading;
        Q(:, component) = responseLoading;
        R(:, component) = rotation;
        HX(:, component) = hx;
        if algorithm == 1
            T(:, component) = score;
        end

        % Step 5: deflate X'Y, not X: (X'Y)_{a+1} = (X'Y)_a - p_a*q_a'*(t'*t).
        crossCovariance = crossCovariance - (loading * responseLoading.') * scoreNorm;
        coefficients = coefficients + rotation * responseLoading.';
        allCoefficients(component, :, :) = reshape(coefficients, 1, p, q);
    end

    if algorithm == 2
        T = X * R;
    end
    state = patworks.regression.internal.finalizePLSState( ...
        state, T, W, P, Q, R, coefficients, allCoefficients, stable, count, scale);

    if computeVariance
        state.ExplainedXVarianceRatio = explainedVarianceRatio(X, T, P, HX, stable, count);
        HY = Y.' * T(:, 1:stable);
        state.ExplainedYVarianceRatio = explainedVarianceRatio(Y, T, Q, HY, stable, count);
    else
        state.ExplainedXVarianceRatio = zeros(1, count, 'like', X);
        state.ExplainedYVarianceRatio = zeros(1, count, 'like', Y);
    end
end

function [weight, weightNorm, eigenResponse, eigenvalue, ok] = dominantDirection(S, p, q, tol, reference, crossNorm)
    % Unit weight w = dominant left singular vector of S = (X'Y)_a (p-by-q),
    % computed from the smaller of the two Gram eigenproblems:
    %   q == 1: w = S/||S|| (PLS1; no eigenproblem);
    %   q <  p: c = dominant eigenvector of S'*S (q-by-q), w = S*c/||S*c||,
    %           and ||S*c|| = sqrt(lambda) is the dominant singular value;
    %   q >= p: w = dominant eigenvector of S*S' (p-by-p), cheaper when
    %           there are at least as many responses as variables.
    % OK is false when the dominant singular value is negligible against
    % the reference (see the stopping rule in fitIKPLS); the q >= p test
    % compares lambda = sigma^2 with tol*reference*crossNorm, its square.
    weightNorm = 0;
    eigenResponse = [];
    eigenvalue = [];
    ok = true;
    if q == 1
        weightNorm = norm(S);
        if weightNorm <= tol * reference
            weight = S;
            ok = false;
            return
        end
        weight = S / weightNorm;
    elseif q < p
        [vectors, values] = eig(S.' * S, 'vector');
        [eigenvalue, position] = max(values);
        eigenResponse = vectors(:, position);
        weight = S * eigenResponse;
        weightNorm = norm(weight);
        if weightNorm <= tol * reference
            ok = false;
            return
        end
        weight = weight / weightNorm;
    else
        [vectors, values] = eig(S * S.', 'vector');
        [eigenvalue, position] = max(values);
        weight = vectors(:, position);
        if abs(eigenvalue) <= tol * reference * crossNorm
            ok = false;
        end
    end
end

function ratios = explainedVarianceRatio(block, scores, loadings, crossBlock, stable, count)
    % Explained variance per component in O(A) from scores and loadings,
    % without deflating the n-by-p block. With E_a = E_{a-1} - t_a*l_a'
    % (l = p for X, q for Y) the Frobenius norm obeys
    %   ||E_a||^2 = ||E_{a-1}||^2 - (2*t_a'*E_{a-1}*l_a - (t_a'*t_a)*(l_a'*l_a)),
    % with t_a'*E_{a-1}*l_a = c_a'*l_a - sum_{j<a} (t_a'*t_j)*(l_j'*l_a)
    % and c_a = block'*t_a (CROSSBLOCK). The t_a'*t_j terms are zero in
    % exact arithmetic (orthogonal scores); keeping them makes the identity
    % exact for the computed scores. The variance of E_a also subtracts
    % its column means: ||colsum(E_a)||^2/n, where colsum(E_a) = colsum(block)
    % - sum_j sum(t_j)*l_j'. The block is centred, so this correction is
    % round-off size in double but not negligible in single precision.
    n = size(block, 1);
    colSum = sum(block, 1);
    ssBefore = sum(sum(block.^2, 1)) - (colSum * colSum.') / n;
    total = ssBefore / n;
    ratios = zeros(1, count, 'like', block);
    if stable == 0 || total == 0
        ratios(:) = 0 / total;
        return
    end

    Ts = scores(:, 1:stable);
    Ls = loadings(:, 1:stable);
    scoreGram = Ts.' * Ts;
    loadingGram = Ls.' * Ls;
    scoreSums = sum(Ts, 1);
    frobDelta = zeros(1, stable, 'like', block);
    for a = 1:stable
        crossTerm = crossBlock(:, a).' * Ls(:, a);
        if a > 1
            crossTerm = crossTerm - scoreGram(a, 1:a-1) * loadingGram(1:a-1, a);
        end
        frobDelta(a) = 2 * crossTerm - scoreGram(a, a) * loadingGram(a, a);
    end
    frobAfter = sum(sum(block.^2, 1)) - cumsum(frobDelta);

    % Residual column sums for the mean correction above.
    meanCorrection = zeros(1, stable, 'like', block);
    runningSum = colSum;
    for a = 1:stable
        runningSum = runningSum - scoreSums(a) * Ls(:, a).';
        meanCorrection(a) = (runningSum * runningSum.') / n;
    end
    varAfter = (frobAfter - meanCorrection) / n;
    ratios(1:stable) = diff(-[total, varAfter]) / total;
end
