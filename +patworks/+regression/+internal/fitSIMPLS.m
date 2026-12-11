function state = fitSIMPLS(X, Y, count, scale, mode, dataType)
    %fitSIMPLS - Fit native de Jong (1993) SIMPLS or Andersson (2009) Direct-Scores PLS
    %   Returns a PLS state struct with orthonormal calibration
    %   X-scores (T'*T = I) for MODE = "simpls" or "dspls", preserving
    %   unit-norm predictor weights XWeights for VIP and Selectivity Ratio.

    [X, Y, state, machineEpsilon] = patworks.regression.internal.preparePLSBlocks( ...
        X, Y, scale, dataType);
    [n, p] = size(X);
    q = size(Y, 2);

    S = X.' * Y;
    % The stopping tests are relative to the initial cross-covariance
    % magnitude S0 = ||X'Y||_F: ||X'y_a|| <= eps*S0 (q = 1, q < p) and
    % lambda_max(S*S') <= eps*S0*||X'Y||_F (q >= p), so rescaling X or Y does not
    % change the number of stable components. Up to 0.20 they compared
    % with an absolute eps (as IKPLS), and data in small units (around
    % 1e-5 with several responses) got zero components. S0 is at least
    % 4*sqrt(n)*||X||_F*||mean(Y)./std(Y)||, the size of X'Y when the
    % centred Y is only rounding error (a constant response), which scales
    % with the data in the same way.
    crossNorm = norm(S, 'fro');
    initialNorm = max(crossNorm, ...
        4 * sqrt(n) * norm(X, 'fro') * norm(state.YMean ./ state.YStd));
    W = zeros(p, count, 'like', X);
    P = zeros(p, count, 'like', X);
    Q = zeros(q, count, 'like', Y);
    R = zeros(p, count, 'like', X);
    T = zeros(n, count, 'like', X);
    V = zeros(p, count, 'like', X);
    coefficients = zeros(p, q, 'like', X);
    allCoefficients = zeros(count, p, q, 'like', X);
    stable = count;
    largestScoreNorm = 0;

    for a = 1:count
        [wUnit, ok] = dominantDirection(S, p, q, machineEpsilon, initialNorm, crossNorm);
        if ~ok
            stable = a - 1;
            break
        end

        if mode == "dspls" && a > 1
            rot = wUnit - R(:, 1:a-1) * (P(:, 1:a-1).' * wUnit);
        else
            rot = wUnit;
        end

        t = X * rot;
        if a > 1
            PrevT = T(:, 1:a-1);
            proj1 = PrevT.' * t;
            if any(abs(proj1) > 0)
                t = t - PrevT * proj1;
                rot = rot - R(:, 1:a-1) * proj1;
                proj2 = PrevT.' * t;
                t = t - PrevT * proj2;
                rot = rot - R(:, 1:a-1) * proj2;
            end
        end

        tNorm = norm(t);
        largestScoreNorm = max(largestScoreNorm, tNorm^2);
        if tNorm^2 <= machineEpsilon * largestScoreNorm
            stable = a - 1;
            break
        end

        t = t / tNorm;
        rot = rot / tNorm;
        pLoad = X.' * t;
        qLoad = Y.' * t;

        W(:, a) = wUnit;
        T(:, a) = t;
        R(:, a) = rot;
        P(:, a) = pLoad;
        Q(:, a) = qLoad;

        if mode == "simpls"
            v = pLoad;
            if a > 1
                Vb = V(:, 1:a-1);
                v = v - Vb * (Vb.' * v);
                v = v - Vb * (Vb.' * v);
            end
            vNorm = norm(v);
            if vNorm > machineEpsilon * max(norm(pLoad), 1)
                v = v / vNorm;
                V(:, a) = v;
                S = S - v * (v.' * S);
                S = S - v * (v.' * S);
            end
        else
            S = S - pLoad * qLoad.';
        end

        coefficients = coefficients + rot * qLoad.';
        allCoefficients(a, :, :) = reshape(coefficients, 1, p, q);
    end

    state = patworks.regression.internal.finalizePLSState( ...
        state, T, W, P, Q, R, coefficients, allCoefficients, stable, count, scale);

    % Orthonormal scores (T'*T = I) give exact O(A) variance: SSQ(a) = ||loading(:,a)||^2
    state.ExplainedXVarianceRatio = orthonormalVarianceRatio(X, P, stable, count);
    state.ExplainedYVarianceRatio = orthonormalVarianceRatio(Y, Q, stable, count);
end

function [rDir, ok] = dominantDirection(S, p, q, tol, reference, crossNorm)
    ok = true;
    if q == 1
        sNorm = norm(S);
        if sNorm <= tol * reference
            rDir = S;
            ok = false;
            return
        end
        rDir = S / sNorm;
    elseif q < p
        [vecs, vals] = eig(S.' * S, 'vector');
        [~, pos] = max(vals);
        rDir = S * vecs(:, pos);
        sNorm = norm(rDir);
        if sNorm <= tol * reference
            ok = false;
            return
        end
        rDir = rDir / sNorm;
    else
        [vecs, vals] = eig(S * S.', 'vector');
        [maxVal, pos] = max(vals);
        rDir = vecs(:, pos);
        if abs(maxVal) <= tol * reference * crossNorm
            ok = false;
        end
    end
end

function ratios = orthonormalVarianceRatio(block, loadings, stable, count)
    n = size(block, 1);
    total = sum(var(block, 1, 1));
    ratios = zeros(1, count, 'like', block);
    if stable == 0 || total == 0
        ratios(:) = 0 / total;
    else
        ratios(1:stable) = (sum(loadings(:, 1:stable).^2, 1) / n) / total;
    end
end
