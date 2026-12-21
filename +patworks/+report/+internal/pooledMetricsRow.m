function [row,note] = pooledMetricsRow(cv,cal,r)
    %pooledMetricsRow - Summarize repeated or partial validation appearances
    % Preserve the existing one-prediction-per-sample requirement for plots,
    % influence diagnostics and comparisons by row. Never treat appearances
    % as independent units for uncertainty or the checks in the report.
    row = table();
    note = "";
    required = {'PooledTruth','PooledPredictions','PooledSampleIndices'};
    if ~all(isfield(cv,required)) || isempty(cv.PooledTruth)
        return
    end
    y = cv.PooledTruth;
    p = cv.PooledPredictions;
    idx = cv.PooledSampleIndices;
    if ~isnumeric(idx) || ~isreal(idx) || ~isvector(idx) || ...
            any(~isfinite(idx) | idx~=floor(idx) | idx<1 | idx>cal.NumSamples) || ...
            ~isnumeric(y) || ~isreal(y) || ~ismatrix(y) || ...
            ~isnumeric(p) || ~isreal(p) || ~isequal(size(y),size(p)) || ...
            size(y,1)~=numel(idx) || size(y,2)~=cal.NumResponses || ...
            ~isequaln(double(y(:,r)),double(cal.Y(idx(:),r)))
        error('patworks:report:CrossValidation', ...
            'Pooled reference values, row indices and response columns must match the calibration data.');
    end
    row = patworks.report.internal.metricsRow("cross-validation","RMSECV",y(:,r),p(:,r));
    if isempty(row)
        return
    end
    active = isfinite(y(:,r)) & isfinite(p(:,r));
    uniqueRows = numel(unique(idx(active)));
    note = "RMSECV and RPDCV use " + row.N + " pooled prediction pairs for " + ...
        uniqueRows + " distinct calibration rows. Each valid prediction contributes once. " + ...
        "The reference SD is " + compose("%.5g",row.ReferenceSD) + ...
        ". Repeated predictions are not independent samples. " + ...
        "Row plots and sample diagnostics require one held-out prediction per row.";
end
