function latent = pcrLatent(model, XTrain, XTest, confidence, metadata)
    %pcrLatent - Hotelling T² and Q of the PCA part of a fitted PCR model
    %   L = pcrLatent(MODEL, XTRAIN, XTEST, CONFIDENCE, METADATA) returns
    %   T² and Q of the training rows (L.T2Train, L.QTrain) and of XTEST
    %   (L.T2Test, L.QTest; empty without XTEST) for a fitted
    %   patworks.regression.PCR (alone or ending a Pipeline; the prefix is
    %   applied, never refitted), their scores (L.ScoresTrain,
    %   L.ScoresTest), and the limits set by the training rows alone
    %   (L.T2CalibrationLimit, L.T2PredictionLimit, L.QCritical).
    %
    %   PCR is a PCA of the (centred, optionally scaled) spectra followed by
    %   least squares on the scores, so T² and Q are those of that PCA:
    %       T² = sum_a t_a^2 / lambda_a, lambda_a = s_a^2/(N-1) the score
    %            variances (PCR ExplainedVariance), as HotellingT2 on a PCA;
    %            exact limits for calibration and new rows (hotellingLimits,
    %            Tracy, Young & Mason 1992).
    %       Q  = ||x - xhat||^2 with xhat = (t*P') .* XScale + XMean, in the
    %            units of the model input (as QResiduals for PLS); limit of
    %            Jackson & Mudholkar (1979) from the eigenvalues of the
    %            centred training residuals, as QResiduals.
    %
    %   See also patworks.outliers.HotellingT2, patworks.outliers.QResiduals
    steps = patworks.diagnostics.internal.modelSteps(model);
    estimator = steps{end};
    prefix = steps(1:end-1);
    Xp = patworks.outliers.internal.applyPrefix(patworks.internal.matrix(XTrain), prefix, metadata);
    n = estimator.NumSamples;
    A = estimator.NumComponentsFitted;
    variances = reshape(double(estimator.ExplainedVariance), 1, []);

    [latent.T2Train, latent.QTrain, residual, latent.ScoresTrain] = values(estimator, Xp, variances);
    latent.T2Test = zeros(0, 1);
    latent.QTest = zeros(0, 1);
    latent.ScoresTest = zeros(0, A);
    if ~isempty(XTest)
        Xt = patworks.outliers.internal.applyPrefix(patworks.internal.matrix(XTest), prefix, metadata);
        [latent.T2Test, latent.QTest, ~, latent.ScoresTest] = values(estimator, Xt, variances);
    end

    [latent.T2CalibrationLimit, latent.T2PredictionLimit] = ...
        patworks.diagnostics.internal.hotellingLimits(n, A, confidence);
    centered = residual - mean(residual, 1);
    singular = svd(centered, 'econ');
    eigenvalues = singular.^2 / (size(residual, 1) - 1);
    eigenvalues = eigenvalues(eigenvalues > 1e-12 * sum(var(Xp, 0, 1)));
    latent.QCritical = patworks.outliers.internal.jacksonMudholkar(eigenvalues, confidence);
end

function [t2, q, residual, scores] = values(estimator, X, variances)
    scores = double(estimator.transform(X));
    t2 = sum(scores.^2 ./ variances, 2);
    reconstruction = (scores * estimator.XLoadings.') .* estimator.XScale + estimator.XMean;
    residual = X - reconstruction;
    q = sum(residual.^2, 2);
end
