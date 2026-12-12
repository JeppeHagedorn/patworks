function state = fitSIMPLS(X, Y, count, scale, mode, dataType)
    %fitSIMPLS - Fit native de Jong (1993) SIMPLS or Andersson (2009) Direct-Scores PLS
    %   Returns a PLS state struct with orthonormal calibration
    %   X-scores (T'*T = I) for MODE = "simpls" or "dspls", and the
    %   unit-norm NIPALS weights (on the deflated X) in XWeights for VIP,
    %   as fitIKPLS stores them.
    %
    %   SIMPLS (de Jong 1993). With S_a the p-by-q cross-product, S_1 = X'Y:
    %       1. r_a = dominant left singular vector of S_a (unit)
    %       2. t_a = X*r_a, normalised to ||t_a|| = 1 (r_a divided likewise;
    %          the scaled r_a is stored in R, so T = X*R)
    %       3. p_a = X'*t_a, q_a = Y'*t_a (no division: t_a'*t_a = 1)
    %       4. v_a = p_a orthogonalised against v_1..v_{a-1}, normalised
    %       5. S_{a+1} = S_a - v_a*(v_a'*S_a) = (I - V*V')*X'Y
    %   X is never deflated. Because S_{a+1} is orthogonal to span(p_1..p_a),
    %   the next r is too, so t_{a+1} = X*r is orthogonal to earlier scores.
    %
    %   DSPLS ("dspls", the Direct-Scores variant in Andersson 2009) keeps
    %   the IKPLS/NIPALS recurrence of fitIKPLS: r_a = w_a - R*(P'*w_a), and
    %   S_{a+1} = S_a - p_a*q_a' (with unit t_a this is X'Y of X deflated by
    %   t_a, as in fitIKPLS). It reproduces fitIKPLS with unit-norm scores.
    %
    %   Normalisation against fitIKPLS: here t_a has unit norm (T'*T = I),
    %   while fitIKPLS leaves t_a unnormalised (T'*T diagonal). With c_a =
    %   ||t_a|| of the IKPLS score: T = T_ikpls./c and R = R_ikpls./c (T =
    %   X*R), while P and Q (the X and Y loadings) are multiplied by c. The
    %   coefficients
    %   B = sum_a r_a*q_a' are unchanged by any rescaling of t_a (r_a and q_a
    %   scale inversely), so predictions do not depend on the score scale:
    %   "dspls", "ikpls1" and "ikpls2" give the same predictions for any q,
    %   and "simpls" the same for q = 1. For q > 1 SIMPLS deflates by a
    %   projection rather than by the scores and is a different model, with
    %   different (usually very close) predictions (de Jong 1993).
    %   Downstream code is written to be invariant to the score scale:
    %   Hotelling T2 divides by the score variances, VIP uses
    %   ||t_a||^2*||q_a||^2, Q residuals use T*P'. Score plots, PLS-DA
    %   centroid distances (PLSDA allows only algorithms 1 and 2) and any
    %   user computation on raw XScores or XLoadings do depend on it.
    %   XWeights mean the same for every algorithm: the unit NIPALS
    %   weights w_a, which act on the deflated X (t_a = X_{a-1}*w_a), as
    %   VIP is defined (Wold et al. 1993). "dspls" and fitIKPLS compute
    %   them directly. SIMPLS computes the r_a, which act on the undeflated
    %   X (T = X*R, stored in XRotations); for "simpls" w_a is r_a
    %   orthonormalised against w_1..w_{a-1} (Gram-Schmidt, sign w_a'*r_a
    %   > 0). This is exact for any PLS model with orthogonal scores: with
    %   P'*R = I, W'*P is lower triangular with a positive diagonal
    %   (X_{a-1}*w_b = 0 for b < a), so R = W*inv(P'*W) with P'*W upper
    %   triangular, i.e. span(r_1..r_a) = span(w_1..w_a) for every a, and
    %   the orthonormal W with r_a'*w_a > 0 is unique (de Jong 1993;
    %   Helland 1988). For one response r_a and t_a are those of NIPALS up
    %   to scale, so all four algorithms store the same w_a and give the
    %   same VIP; for several responses "simpls" is a different model and
    %   its w_a are that model's deflation weights.
    %
    %   The stopping rules are those of fitIKPLS (see there).
    %
    %   References:
    %       de Jong, S. (1993). SIMPLS: an alternative approach to partial
    %       least squares regression. Chemometrics and Intelligent
    %       Laboratory Systems 18, 251-263.
    %       Andersson, M. (2009). A comparison of nine PLS1 algorithms.
    %       Journal of Chemometrics 23, 518-529.
    %       Helland, I.S. (1988). On the structure of partial least squares
    %       regression. Communications in Statistics - Simulation and
    %       Computation 17, 581-607.
    %       Wold, S., Johansson, E., Cocchi, M. (1993). PLS - partial
    %       least-squares projections to latent structures. In: Kubinyi, H.
    %       (ed.), 3D QSAR in Drug Design, ESCOM, Leiden, 523-550.

    [X, Y, state, machineEpsilon] = patworks.regression.internal.preparePLSBlocks( ...
        X, Y, scale, dataType);
    [n, p] = size(X);
    q = size(Y, 2);

    S = X.' * Y;
    % The stopping tests are relative to the initial cross-covariance
    % magnitude S0 = ||X'Y||_F: ||X'y_a|| <= eps*S0 (q = 1, q < p) and
    % lambda_max(S*S') <= eps*S0*||X'Y||_F (q >= p), so rescaling X or Y does not
    % change the number of stable components (an absolute eps would give
    % data in small units, around 1e-5 with several responses, zero
    % components). S0 is at least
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

        % SIMPLS applies r_a to the undeflated X directly. DSPLS maps the
        % deflated-X weight to a rotation as fitIKPLS does (R'*P = I).
        if mode == "dspls" && a > 1
            rot = wUnit - R(:, 1:a-1) * (P(:, 1:a-1).' * wUnit);
        else
            rot = wUnit;
        end

        t = X * rot;
        % In exact arithmetic t is already orthogonal to the earlier scores
        % (both modes); this removes the round-off that accumulates over
        % many components. Classical Gram-Schmidt applied twice ("twice is
        % enough", Kahan; Parlett 1980) gives orthogonality to working
        % precision. rot gets the same updates, so t = X*rot still holds
        % (T = X*R). The test skips the work only when the projections are
        % exactly zero.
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

        % t'*t (before normalising) below eps times the largest so far: X
        % has no rank left in this direction (same rule as fitIKPLS).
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

        if mode == "simpls"
            % NIPALS-equivalent weight of the SIMPLS model: r_a
            % orthonormalised against the earlier w (twice, as above).
            w = rot;
            if a > 1
                Wb = W(:, 1:a-1);
                w = w - Wb * (Wb.' * w);
                w = w - Wb * (Wb.' * w);
            end
            w = w / norm(w);
            if w.' * rot < 0
                w = -w;
            end
            W(:, a) = w;
        else
            W(:, a) = wUnit;
        end
        T(:, a) = t;
        R(:, a) = rot;
        P(:, a) = pLoad;
        Q(:, a) = qLoad;

        if mode == "simpls"
            % de Jong step 4-5: v_a = p_a orthogonalised against the earlier
            % v (Gram-Schmidt twice, as above), then S is projected onto the
            % complement of v_a (twice, to keep S orthogonal to V to working
            % precision). If p_a lies in span(V) to round-off, v is noise:
            % normalising it would deflate S along a random direction, so the
            % deflation is skipped for this component.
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
            % DSPLS: deflate X'Y by the unit score, X'Y - X'*t*t'*Y.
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
    % Same as fitIKPLS's dominantDirection: the dominant left singular
    % vector of S from the smaller Gram eigenproblem, and the same tests.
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
