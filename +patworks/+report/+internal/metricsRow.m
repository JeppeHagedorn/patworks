function row = metricsRow(setName, metricName, reference, prediction)
    %metricsRow - One row of prediction metrics for a set, from predictionMetrics
    %   ROW = metricsRow(SET,METRIC,REF,PRED) uses the pairs where both
    %   REF and PRED are finite and returns a one-row table: Set, Metric
    %   (RMSEC, RMSECV, RMSEP), N, RMSE, SEP, Bias, R2, Slope, Intercept,
    %   Syx, SlopeSE (the standard error of the slope of predicted on
    %   reference, Syx / sqrt(sum((ref - mean(ref)).^2))), RPDLabel (RPDC,
    %   RPDCV, RPDP), ReferenceSD (sample SD of REF, divisor n - 1) and RPD
    %   = ReferenceSD / RMSE (SD/RMSE; Inf when RMSE is zero up to rounding,
    %   NaN when REF is also constant). Empty table when no pair is finite.
    %
    %   The errors in response units (RMSE, SEP, Bias, Intercept, Syx) that
    %   are zero up to rounding error are returned as exactly 0: magnitude
    %   below 1e-12 times the largest absolute reference value (see
    %   zeroToRounding). The calibration bias of a model with an intercept
    %   is the usual case.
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
    responseScale = max(abs(reference(keep)));
    clean = @(v) patworks.report.internal.zeroToRounding(v, responseScale);
    row = table(string(setName), string(metricName), s.NumSamples, clean(s.RMSE), clean(s.SEP), ...
        clean(s.Bias), s.R2, s.Slope, clean(s.Intercept), clean(s.Syx), slopeSE, 'VariableNames', ...
        {'Set', 'Metric', 'N', 'RMSE', 'SEP', 'Bias', 'R2', 'Slope', 'Intercept', 'Syx', 'SlopeSE'});
    row.RPDLabel = replace(string(metricName),"RMSE","RPD");
    row.ReferenceSD = s.ReferenceSD;
    row.RPD = s.RPD;
    % An RMSE cleaned to zero is an exact fit: report RPD as Inf (NaN with
    % constant references), not SD over rounding noise.
    if row.RMSE == 0
        row.RPD = Inf;
        if ~(row.ReferenceSD > 0)
            row.RPD = NaN;
        end
    end
end
