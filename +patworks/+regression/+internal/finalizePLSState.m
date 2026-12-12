function state = finalizePLSState(state, T, W, P, Q, R, coefficients, allCoefficients, stable, count, scale)
    %finalizePLSState - Pad rank-deficient coefficient paths and assemble PLS state
    %   STABLE is the number of components fitIKPLS or fitSIMPLS extracted
    %   before a stopping rule fired: the dominant singular value of the
    %   deflated X'Y below eps times the reference S0 (about sqrt(eps)*S0
    %   with at least as many responses as variables; the responses are
    %   explained, or what is left is orthogonal to X), or a score norm t'*t
    %   below eps times the largest so far (X has run out of rank, e.g.
    %   A >= n). When STABLE < A the warning
    %   patworks:regression:UnstableComponents is raised; columns STABLE+1:A
    %   of T, W, P, Q and R stay zero (so new samples get zero scores
    %   there), and the coefficient path repeats the STABLE-component fit,
    %   so Coef and predictions are those of STABLE components.
    if stable < count
        warning('patworks:regression:UnstableComponents', ...
            ['Only %d components are numerically stable; later coefficients ' ...
            'repeat that fit and later scores and loadings are zero.'], stable);
        if stable > 0
            allCoefficients(stable+1:end, :, :) = ...
                repmat(allCoefficients(stable, :, :), count - stable, 1, 1);
        end
    end

    state.XScores = T;
    state.XWeights = W;
    state.YWeights = Q;
    state.XLoadings = P;
    state.YLoadings = Q;
    state.XRotations = R;
    state.ComponentCoefficients = allCoefficients;
    if scale
        state.Coef = ((coefficients ./ state.XStd.') .* state.YStd).';
    else
        state.Coef = coefficients.';
    end
    % True intercept in original units: y = X*Coef.' + Intercept. Prediction
    % keeps the centred form (X - XMean)*Coef.' + YMean, which is identical.
    state.Intercept = state.YMean - state.XMean * state.Coef.';
    state.MaxStableComponents = stable;
    state.NumTargets = size(Q, 1);
end
