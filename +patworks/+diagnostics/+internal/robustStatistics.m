function R = robustStatistics(model, XTrain, YTrain, XTest, YTest, options)
    %robustStatistics - Robust score and orthogonal distances of a RobustPLS model
    %   R = robustStatistics(MODEL, XTRAIN, YTRAIN, XTEST, YTEST,
    %   Response=K, Confidence=C, Metadata=M) returns R.Statistics (the
    %   columns of sampleDiagnostics, training rows then XTEST rows),
    %   R.Extra (ScoreDistance, OrthogonalDistance, StandardizedResidual)
    %   and R.Limits for a fitted patworks.regression.RobustPLS, alone or
    %   ending a Pipeline. The training rows must be the samples MODEL was
    %   fitted on; they alone set the orthogonal-distance cutoff.
    %
    %   Definitions (Hubert & Vanden Branden 2003, sec. 5; RSIMPLS):
    %       ScoreDistance      SD = sqrt((t-mu)'*inv(Sigma)*(t-mu)), mu and
    %                          Sigma the robust centre and covariance of the
    %                          scores; cutoff sqrt(chi2^-1(C; A)).
    %       OrthogonalDistance OD = ||x - mx - P*t||; cutoff (m + s*z_C)^(3/2)
    %                          with m and s the univariate MCD location and
    %                          scale of OD^(2/3) of the training rows (subset
    %                          size of the fit) and z_C the normal quantile
    %                          (Wilson-Hilferty; Hubert, Rousseeuw & Vanden
    %                          Branden 2005).
    %       StandardizedResidual r/sigma_K, sigma_K^2 the robust residual
    %                          variance of response K; cutoff
    %                          sqrt(chi2^-1(C; 1)).
    %       T2 = SD^2 and Q = OD^2, with the squared cutoffs as limits (the
    %       same for calibration and new rows), so
    %       ReducedT2 and ReducedQ exceed 1 exactly where SD and OD exceed
    %       their cutoffs. Leverage, StudentizedResidual and CooksDistance
    %       are NaN: they are least-squares statistics.
    %   At C equal to the model's Confidence the cutoffs equal the fitted
    %   ScoreCutoff and OrthogonalCutoff. An OD at most its row's rounding
    %   level (patworks.internal.robust.orthogonalTolerance: the row's
    %   rounding through the projection plus, for a rank-A X, the model's
    %   projection error on the row's coordinates in the span of X), is
    %   reported as 0, for training and new rows
    %   alike, as RobustPLS counts it: a training row is then an orthogonal
    %   outlier here exactly where RobustPLS.InlierMask flags its OD. With
    %   X of rank A every training OD is 0 and so is the cutoff; QCritical
    %   is then realmin, so ReducedQ is 0 for rows at rounding level and
    %   above 1 for any row off the model's span.
    %
    %   See also patworks.regression.RobustPLS,
    %   patworks.diagnostics.sampleDiagnostics
    arguments
        model
        XTrain
        YTrain
        XTest
        YTest
        options.Response (1,1) double = 1
        options.Confidence (1,1) double = 0.95
        options.Metadata (1,1) struct = struct()
    end
    steps = patworks.diagnostics.internal.modelSteps(model);
    estimator = steps{end};
    prefix = steps(1:end-1);
    if options.Response > estimator.NumResponses
        error('patworks:diagnostics:InvalidTarget', ...
            'Response (%d) exceeds the %d response column(s).', options.Response, estimator.NumResponses);
    end
    Xp = double(patworks.outliers.internal.applyPrefix(XTrain, prefix, options.Metadata));
    n = size(Xp, 1);
    message = 'Supply every original calibration sample of the RobustPLS model, in its original order.';
    if n ~= estimator.NumSamples
        error('patworks:diagnostics:InfluenceCalibrationOnly', '%s', message);
    end
    [sdCal, odCal, deviations] = distances(estimator, Xp);
    patworks.diagnostics.internal.checkCalibrationRows( ...
        deviations * estimator.XRotations, estimator.XScores, eps, n, message);
    A = estimator.NumComponentsFitted;

    % Orthogonal-distance cutoff from the training rows (as rsimpls): an
    % OD at its row's rounding level is 0.
    mx = double(estimator.XMean);
    roundingArguments = {double(estimator.XRotations), double(estimator.XLoadings), ...
        double(estimator.OrthogonalRoundingBasis), double(estimator.OrthogonalRoundingLevel)};
    odCal(odCal <= patworks.internal.robust.orthogonalTolerance(Xp, mx, roundingArguments{:})) = 0;
    [location, scale] = patworks.internal.robust.uniMCD(odCal .^ (2/3), estimator.RobustSubsetSize);
    odCutoff = max(location + scale * patworks.internal.robust.normalQuantile(options.Confidence), 0) ^ (3/2);
    sdCutoff = sqrt(patworks.internal.robust.chi2Quantile(options.Confidence, A));
    residualCutoff = sqrt(patworks.internal.robust.chi2Quantile(options.Confidence, 1));
    sigma = sqrt(max(double(estimator.ResidualCovariance(options.Response, options.Response)), 0));

    % The reported cutoff is used for the archetypes and squared as
    % QCritical, so ReducedQ > 1 exactly where OD exceeds it in every row.
    qCritical = max(odCutoff^2, realmin);
    sd = sdCal;
    od = odCal;
    X = Xp;
    Y = YTrain;
    if ~isempty(XTest)
        Xt = double(patworks.outliers.internal.applyPrefix(XTest, prefix, options.Metadata));
        [sdTe, odTe] = distances(estimator, Xt);
        odTe(odTe <= patworks.internal.robust.orthogonalTolerance(Xt, mx, roundingArguments{:})) = 0;
        sd = [sd; sdTe];
        od = [od; odTe];
        X = [X; Xt];
        Y = [Y; YTest];
    end
    predicted = double(estimator.predict(X));
    predicted = predicted(:, options.Response);
    reference = Y(:, options.Response);
    residual = reference - predicted;
    standardized = NaN(size(residual));
    if sigma > 0
        standardized = residual / sigma;
    end
    total = numel(sd);
    R.Statistics = table(reference, predicted, residual, NaN(total, 1), NaN(total, 1), ...
        sd.^2, od.^2, NaN(total, 1), 'VariableNames', {'Reference', 'Predicted', 'Residual', ...
        'Leverage', 'StudentizedResidual', 'T2', 'Q', 'CooksDistance'});
    R.Extra = table(sd, od, standardized, 'VariableNames', ...
        {'ScoreDistance', 'OrthogonalDistance', 'StandardizedResidual'});
    R.Limits = struct('T2CalibrationLimit', max(sdCutoff^2, realmin), ...
        'T2PredictionLimit', max(sdCutoff^2, realmin), 'QCritical', qCritical, ...
        'CooksDCutoff', NaN, 'Confidence', options.Confidence, 'StudentizedCutoff', NaN, ...
        'NumComponents', A, 'ScoreCutoff', sdCutoff, 'OrthogonalCutoff', odCutoff, ...
        'StandardizedResidualCutoff', residualCutoff);
end

function [sd, od, deviations] = distances(estimator, X)
    deviations = X - double(estimator.XMean);
    scores = deviations * double(estimator.XRotations);
    residual = deviations - scores * double(estimator.XLoadings).';
    od = sqrt(sum(residual.^2, 2));
    sd = patworks.internal.robust.mahalanobis(scores - double(estimator.ScoreCenter), ...
        double(estimator.ScoreCovariance));
end
