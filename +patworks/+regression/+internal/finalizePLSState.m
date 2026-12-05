function state = finalizePLSState(state, T, W, P, Q, R, coefficients, allCoefficients, stable, count, scale)
    %finalizePLSState - Pad rank-deficient coefficient paths and assemble PLS state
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
    state.Intercept = state.YMean;
    state.MaxStableComponents = stable;
    state.NumTargets = size(Q, 1);
end
