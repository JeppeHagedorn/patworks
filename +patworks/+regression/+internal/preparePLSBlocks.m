function [X, Y, state, machineEpsilon] = preparePLSBlocks(X, Y, scale, dataType)
    %preparePLSBlocks - Cast, center, and optionally unit-variance scale X and Y
    X = cast(X, dataType);
    Y = cast(Y, dataType);
    p = size(X, 2);
    q = size(Y, 2);
    machineEpsilon = eps(cast(1, dataType));

    state.XMean = mean(X, 1);
    state.YMean = mean(Y, 1);
    state.XStd = ones(1, p, 'like', X);
    state.YStd = ones(1, q, 'like', Y);
    if scale
        state.XStd = std(X, 0, 1);
        state.YStd = std(Y, 0, 1);
        state.XStd(state.XStd <= machineEpsilon) = 1;
        state.YStd(state.YStd <= machineEpsilon) = 1;
        X = (X - state.XMean) ./ state.XStd;
        Y = (Y - state.YMean) ./ state.YStd;
    else
        X = X - state.XMean;
        Y = Y - state.YMean;
    end
end
