function row = metricsRow(setName, metricName, reference, prediction)
    %metricsRow - One row of prediction metrics for a set, from predictionMetrics
    %   ROW = metricsRow(SET,METRIC,REF,PRED) uses the pairs where both
    %   REF and PRED are finite and returns a one-row table: Set, Metric
    %   (RMSEC, RMSECV, RMSEP), N, RMSE, SEP, Bias, R2, Slope, Intercept,
    %   Syx and SlopeSE, the standard error of the slope of predicted on
    %   reference, Syx / sqrt(sum((ref - mean(ref)).^2)). Empty table when
    %   no pair is finite.
    reference = double(reference(:));
    prediction = double(prediction(:));
    keep = isfinite(reference) & isfinite(prediction);
    row = table();
    if ~any(keep)
        return
    end
    s = patworks.regression.internal.predictionMetrics(reference(keep), prediction(keep));
    centred = reference(keep) - mean(reference(keep));
    slopeSE = s.Syx / sqrt(sum(centred .^ 2));
    row = table(string(setName), string(metricName), s.NumSamples, s.RMSE, s.SEP, s.Bias, ...
        s.R2, s.Slope, s.Intercept, s.Syx, slopeSE, 'VariableNames', ...
        {'Set', 'Metric', 'N', 'RMSE', 'SEP', 'Bias', 'R2', 'Slope', 'Intercept', 'Syx', 'SlopeSE'});
end
