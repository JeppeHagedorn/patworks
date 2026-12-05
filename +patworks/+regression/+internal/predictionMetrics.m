function stats = predictionMetrics(yTrue, yPred)
    %predictionMetrics - Compute standard chemometric prediction metrics per response
    %   STATS = predictionMetrics(YTRUE, YPRED) returns a struct with fields
    %   RMSE, MAE, Bias, SEP, Syx, R2, Slope, Intercept, and NumSamples.
    %   Each metric is a 1-by-Q row vector (scalar for single-response data).

    [truth, prediction] = patworks.metrics.internal.regressionInputs(yTrue, yPred, false);
    [n, q] = size(truth);
    residual = prediction - truth;

    rmseVal = vecnorm(residual, 2, 1) / sqrt(n);
    maeVal = sum(abs(residual), 1) / n;
    biasVal = sum(residual, 1) / n;

    if n >= 2
        sepVal = std(residual, 0, 1);
        muY = sum(truth, 1) / n;
        muP = sum(prediction, 1) / n;
        dy = truth - muY;
        dp = prediction - muP;
        sumY2 = sum(dy.^2, 1);
        constant = all(truth == truth(1, :), 1);

        slopeVal = sum(dy .* dp, 1) ./ sumY2;
        slopeVal(constant) = NaN;
        interceptVal = muP - slopeVal .* muY;

        ssRes = sum(residual.^2, 1);
        r2Val = 1 - ssRes ./ sumY2;
        r2Val(constant & ssRes == 0) = 1;
        r2Val(constant & ssRes ~= 0) = 0;

        if n >= 3
            fitResid = dp - slopeVal .* dy;
            syxVal = vecnorm(fitResid, 2, 1) / sqrt(n - 2);
            syxVal(~isfinite(slopeVal)) = NaN;
        else
            syxVal = NaN(1, q);
        end
    else
        sepVal = NaN(1, q);
        syxVal = NaN(1, q);
        r2Val = NaN(1, q);
        slopeVal = NaN(1, q);
        interceptVal = NaN(1, q);
    end

    stats = struct( ...
        'RMSE', rmseVal, ...
        'MAE', maeVal, ...
        'Bias', biasVal, ...
        'SEP', sepVal, ...
        'Syx', syxVal, ...
        'R2', r2Val, ...
        'Slope', slopeVal, ...
        'Intercept', interceptVal, ...
        'NumSamples', n);
end
