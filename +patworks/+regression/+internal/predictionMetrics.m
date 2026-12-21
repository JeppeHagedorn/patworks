function stats = predictionMetrics(yTrue, yPred)
    %predictionMetrics - Compute standard chemometric prediction metrics per response
    %   STATS = predictionMetrics(YTRUE, YPRED) returns a struct with fields
    %   RMSE, MAE, Bias, SEP, Syx, R2, Slope, Intercept, and NumSamples.
    %   Each metric is a 1-by-Q row vector (scalar for single-response data).

    [truth, prediction] = patworks.metrics.internal.regressionInputs(yTrue, yPred, false);
    [n, q] = size(truth);
    % Scale- and offset-stable moments (binary rescale, local origin).
    m = patworks.metrics.internal.agreementMoments(truth, prediction, [], ["spread", "line"]);
    rmseVal = m.RMS;
    maeVal = m.MAE;
    biasVal = m.Bias;

    if n >= 2
        sepVal = m.ErrorSD;
        constant = m.Constant;
        slopeVal = m.Slope;
        slopeVal(constant) = NaN;
        interceptVal = m.Intercept;
        interceptVal(constant) = NaN;

        r2Val = m.R2;
        r2Val(constant & m.AllExact) = 1;
        r2Val(constant & ~m.AllExact) = 0;

        if n >= 3
            syxVal = m.LineSD;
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
