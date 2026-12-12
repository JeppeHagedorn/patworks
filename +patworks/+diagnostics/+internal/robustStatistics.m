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
    %                          scores; cutoff sqrt(chi2(C; A)).
    %       OrthogonalDistance OD = ||x - mx - P*t||; cutoff (m + s*z_C)^(3/2)
    %                          with m and s the univariate MCD location and
    %                          scale of OD^(2/3) of the training rows (subset
    %                          size of the fit) and z_C the normal quantile
    %                          (Wilson-Hilferty; Hubert, Rousseeuw & Vanden
    %                          Branden 2005).
    %       StandardizedResidual r/sigma_K, sigma_K^2 the robust residual
    %                          variance of response K; cutoff
    %                          sqrt(chi2(C; 1)).
    %       T2 = SD^2 and Q = OD^2, with the squared cutoffs as limits (the
    %       same for calibration and new rows), so
    %       ReducedT2 and ReducedQ exceed 1 exactly where SD and OD exceed
    %       their cutoffs. Leverage, StudentizedResidual and CooksDistance
    %       are NaN: they are least-squares statistics.
    %   At C equal to the model's Confidence the cutoffs equal the fitted
    %   ScoreCutoff and OrthogonalCutoff, except that an orthogonal cutoff
    %   below the rounding level of the training rows (0 when X has rank
    %   A) is raised to it: 64*eps(max|x - mx|)*sqrt(p), the largest over
    %   the training rows. ODs at their own rounding level are 0.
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
    p = size(Xp, 2);

    % Orthogonal-distance cutoff from the training rows (as rsimpls).
    tolerance = 64 * eps(max(abs(deviations), [], 2)) * sqrt(p);
    odForCutoff = odCal;
    odForCutoff(odCal <= tolerance) = 0;
    [location, scale] = patworks.internal.robust.uniMCD(odForCutoff .^ (2/3), estimator.RobustSubsetSize);
    odCutoff = max(location + scale * patworks.internal.robust.normalQuantile(options.Confidence), 0) ^ (3/2);
    sdCutoff = sqrt(patworks.internal.robust.chi2Quantile(options.Confidence, A));
    residualCutoff = sqrt(patworks.internal.robust.chi2Quantile(options.Confidence, 1));
    sigma = sqrt(max(double(estimator.ResidualCovariance(options.Response, options.Response)), 0));

    % A cutoff below the rounding level of the training rows (zero when
    % every training OD is rounding noise) is raised to that level, the
    % largest training tolerance. The same effective cutoff is reported
    % as Limits.OrthogonalCutoff, used for the archetypes, and squared as
    % QCritical, so ReducedQ > 1 exactly where OD exceeds the reported
    % cutoff in every row (and ReducedQ stays a readable ratio).
    odCutoff = max(odCutoff, max(tolerance));
    qCritical = max(odCutoff^2, realmin);
    sd = sdCal;
    od = odCal;
    X = Xp;
    Y = YTrain;
    if ~isempty(XTest)
        Xt = double(patworks.outliers.internal.applyPrefix(XTest, prefix, options.Metadata));
        [sdTe, odTe, deviationsTe] = distances(estimator, Xt);
        sd = [sd; sdTe];
        od = [od; odTe];
        X = [X; Xt];
        Y = [Y; YTest];
        tolerance = [tolerance; 64 * eps(max(abs(deviationsTe), [], 2)) * sqrt(p)];
    end
    % An orthogonal distance at rounding level is 0, as RobustPLS counts
    % it (od <= OrthogonalCutoff + tolerance, RobustPLS.diagnostics and
    % rsimpls): with X of rank A every OD is rounding noise and the cutoff
    % is 0, and such rows are inliers with Q = 0, not orthogonal outliers.
    od(od <= tolerance) = 0;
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
