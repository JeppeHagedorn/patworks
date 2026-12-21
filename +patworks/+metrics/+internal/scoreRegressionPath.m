function values = scoreRegressionPath(metricName, truth, predictions, components, weights)
    %scoreRegressionPath - Vectorized regression metric over 2-D or 3-D path predictions
    %   VALUES = scoreRegressionPath(METRIC, TRUTH, PATH, COMPONENTS, WEIGHTS)
    %   evaluates "rmse", "mse", "mae", "r2", "sep", "slope" or "syx" for
    %   every requested component index in PATH (maxComp-by-nSamples-by-
    %   nTargets) against TRUTH (nSamples-by-nTargets), matching
    %   patworks.metrics.evaluate exactly (both call regressionMetric on the
    %   same columns). Pass COMPONENTS = [] when PREDICTIONS is a 2-D
    %   (nSamples-by-nTargets) matrix.

    [sampleCount, targetCount] = size(truth);
    if isempty(components)
        compCount = 1;
        pred = double(predictions);
    else
        compCount = numel(components);
        pred = permute(double(predictions(components,:,:)), [2 3 1]);
    end
    % One column per (target, component); targets vary fastest.
    pred = reshape(pred, sampleCount, targetCount * compCount);
    truth = repmat(double(truth), 1, compCount);
    if isempty(weights)
        w = [];
    else
        w = double(weights(:));
        active = w > 0;
        truth = truth(active, :);
        pred = pred(active, :);
        w = w(active);
    end
    perOut = patworks.metrics.internal.regressionMetric(metricName, truth, pred, w);
    values = reshape(mean(reshape(perOut, targetCount, compCount), 1), compCount, 1);
end
