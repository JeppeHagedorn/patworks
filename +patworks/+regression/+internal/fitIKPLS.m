function state = fitIKPLS(X, Y, count, scale, algorithm, dataType, computeVariance)
    %fitIKPLS - Fit the Improved Kernel PLS recurrence
    % Adapted from IKPLS 6.1.2 by Ole-Christian Galbo Engstrom.
    % See third_party/IKPLS_LICENSE.txt and third_party/IKPLS_NOTICE.txt.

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
    % with the data in the same way.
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

        if component == 1
            rotation = weight;
        elseif component == 2
            rotation = weight - (P(:, 1).' * weight) * R(:, 1);
        else
            rotation = weight - R(:, 1:component-1) * (P(:, 1:component-1).' * weight);
        end

        if algorithm == 1
            score = X * rotation;
            scoreNorm = score.' * score;
        else
            rotationGram = rotation.' * gram;
            scoreNorm = rotationGram * rotation;
        end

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

    % Track residual column-sum correction for single-precision score means.
    meanCorrection = zeros(1, stable, 'like', block);
    runningSum = colSum;
    for a = 1:stable
        runningSum = runningSum - scoreSums(a) * Ls(:, a).';
        meanCorrection(a) = (runningSum * runningSum.') / n;
    end
    varAfter = (frobAfter - meanCorrection) / n;
    ratios(1:stable) = diff(-[total, varAfter]) / total;
end
