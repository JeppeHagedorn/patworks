function R = kernelStatistics(model, XTrain, YTrain, XTest, YTest, options)
    %kernelStatistics - Exact feature-space leverage of a KernelPLS model
    %   R = kernelStatistics(MODEL, XTRAIN, YTRAIN, XTEST, YTEST,
    %   Response=K, Metadata=M) returns R.Statistics (the columns of
    %   sampleDiagnostics, training rows then XTEST rows), an empty R.Extra
    %   and R.Limits for a fitted patworks.regression.KernelPLS, alone or
    %   ending a Pipeline. The training rows must be the samples MODEL was
    %   fitted on.
    %
    %   Kernel PLS (Rosipal & Trejo 2001) fits the centred responses as
    %   Yhat = K*U*inv(T'*K*U)*T'*Yc = T*T'*Yc with orthonormal, centred
    %   scores T: the fit is the least-squares projection on [1 T], so its
    %   hat matrix is 1*1'/N + T*inv(T'T)*T', exactly, in feature space.
    %       Leverage            - training: 1/N + t*inv(T'T)*t'; other rows:
    %                             the same with their projected scores
    %                             (exact, not capped)
    %       StudentizedResidual - training: e/sqrt(s^2*(1-h)); other rows:
    %                             e/sqrt(s^2*(1+h)), s^2 = SSE/(N-A-1), as
    %                             for PLS
    %       T2, Q, CooksDistance - NaN (see sampleDiagnosticsSupport)
    %
    %   See also patworks.regression.KernelPLS,
    %   patworks.diagnostics.sampleDiagnostics
    arguments
        model
        XTrain
        YTrain
        XTest
        YTest
        options.Response (1,1) double = 1
        options.Metadata (1,1) struct = struct()
    end
    steps = patworks.diagnostics.internal.modelSteps(model);
    estimator = steps{end};
    prefix = steps(1:end-1);
    if options.Response > numel(estimator.YMean)
        error('patworks:diagnostics:InvalidTarget', ...
            'Response (%d) exceeds the %d response column(s).', options.Response, numel(estimator.YMean));
    end
    Xp = double(patworks.outliers.internal.applyPrefix(XTrain, prefix, options.Metadata));
    n = size(Xp, 1);
    message = 'Supply every original calibration sample of the KernelPLS model, in its original order.';
    centred = (Xp - double(estimator.XMean)) ./ double(estimator.XScale);
    patworks.diagnostics.internal.checkCalibrationRows(centred, double(estimator.TrainingX), eps, n, message);

    T = double(estimator.XScores);
    A = size(T, 2);
    gram = T.' * T;
    if rcond(gram) > 1e-12
        inverse = gram \ eye(A);
    else
        inverse = pinv(gram);
    end
    levCal = 1 / n + sum((T * inverse) .* T, 2);
    predCal = double(estimator.predict(Xp));
    reference = YTrain(:, options.Response);
    predicted = predCal(:, options.Response);
    residualCal = reference - predicted;
    dof = n - A - 1;
    s2 = NaN;
    if dof > 0
        s2 = max(sum(residualCal.^2) / dof, realmin);
    end
    leverage = levCal;
    studentized = residualCal ./ sqrt(s2 * max(1 - levCal, eps));
    if ~isempty(XTest)
        Xt = double(patworks.outliers.internal.applyPrefix(XTest, prefix, options.Metadata));
        scores = double(estimator.transform(Xt));
        levTe = 1 / n + sum((scores * inverse) .* scores, 2);
        predTe = double(estimator.predict(Xt));
        predTe = predTe(:, options.Response);
        refTe = YTest(:, options.Response);
        residualTe = refTe - predTe;
        leverage = [leverage; levTe];
        studentized = [studentized; residualTe ./ sqrt(s2 * (1 + levTe))];
        reference = [reference; refTe];
        predicted = [predicted; predTe];
    end
    total = numel(leverage);
    R.Statistics = table(reference, predicted, reference - predicted, leverage, studentized, ...
        NaN(total, 1), NaN(total, 1), NaN(total, 1), 'VariableNames', {'Reference', 'Predicted', ...
        'Residual', 'Leverage', 'StudentizedResidual', 'T2', 'Q', 'CooksDistance'});
    R.Extra = table();
    R.Limits = struct('T2CalibrationLimit', NaN, 'T2PredictionLimit', NaN, 'QCritical', NaN, 'CooksDCutoff', NaN, ...
        'Confidence', NaN, 'StudentizedCutoff', 2, 'NumComponents', A);
end
