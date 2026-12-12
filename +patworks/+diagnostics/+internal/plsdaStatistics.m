function R = plsdaStatistics(model, XTrain, labelsTrain, XTest, labelsTest, options)
    %plsdaStatistics - Per-sample latent and class-indicator statistics of a PLS-DA model
    %   R = plsdaStatistics(MODEL, XTRAIN, LABELSTRAIN, XTEST, LABELSTEST,
    %   Response=K, Confidence=C, Metadata=M) returns R.Statistics (the
    %   columns of sampleDiagnostics, training rows then XTEST rows),
    %   R.Extra (Class, PredictedClass) and R.Limits for a fitted
    %   patworks.classification.PLSDA, alone or ending a Pipeline. Labels
    %   are strings (missing: no label). Only the training rows set the
    %   limits; they must be the samples MODEL was fitted on.
    %
    %   PLS-DA is PLS2 on 0/1 class indicators (Barker & Rayens 2003), so:
    %       T2, Q     - HotellingT2 and QResiduals of the fitted model, T²
    %                   with N-1 score variances and the exact calibration
    %                   and new-row limits (as for PLS).
    %       Leverage  - training: 1/N + t*inv(T'T)*t' (hat value of the
    %                   scores with the intercept, Hoaglin & Welsch 1978);
    %                   other rows: 1/N + (t-tbar)*inv(Tc'Tc)*(t-tbar)'
    %                   against the calibration scores (not bounded by 1).
    %       Reference, Predicted, Residual - the indicator of class K (1 if
    %                   the label is class K, 0 for another class of the
    %                   model, NaN when missing or unknown), its fitted value
    %                   (the PLS2 prediction of that indicator) and their
    %                   difference: the per-class score residual.
    %       StudentizedResidual, CooksDistance - NaN: 0/1 responses have no
    %                   Gaussian error model, and no published Cook's
    %                   distance applies to PLS-DA.
    %
    %   See also patworks.diagnostics.sampleDiagnostics
    arguments
        model
        XTrain
        labelsTrain string
        XTest
        labelsTest string
        options.Response (1,1) double = 1
        options.Confidence (1,1) double = 0.95
        options.Metadata (1,1) struct = struct()
    end
    steps = patworks.diagnostics.internal.modelSteps(model);
    estimator = steps{end};
    prefix = steps(1:end-1);
    classes = reshape(string(estimator.Classes), [], 1);
    if options.Response > numel(classes)
        error('patworks:diagnostics:InvalidTarget', ...
            'Response (%d) exceeds the %d class(es) of the PLS-DA model.', options.Response, numel(classes));
    end
    Xp = patworks.outliers.internal.applyPrefix(XTrain, prefix, options.Metadata);
    n = size(Xp, 1);
    precision = eps;
    if estimator.DType == "single"
        precision = double(eps(single(1)));
    end
    message = 'Supply every original calibration sample of the PLS-DA model, in its original order, with its class label.';
    fittedScores = double(estimator.XScores);
    if n ~= size(fittedScores, 1)
        error('patworks:diagnostics:InfluenceCalibrationOnly', '%s', message);
    end
    patworks.diagnostics.internal.checkCalibrationRows( ...
        double(estimator.transform(Xp)), fittedScores, precision, n, message);
    [known, group] = ismember(labelsTrain, classes);
    if ~all(known)
        error('patworks:diagnostics:InfluenceCalibrationOnly', ...
            'Training labels must be classes of the model (%s).', strjoin(classes.', ", "));
    end
    centroids = zeros(numel(classes), size(fittedScores, 2));
    for k = 1:numel(classes)
        centroids(k, :) = mean(fittedScores(group == k, :), 1);
    end
    patworks.diagnostics.internal.checkCalibrationRows( ...
        centroids, double(estimator.Centroids), precision, n, message);

    t2Det = patworks.outliers.HotellingT2(model, Confidence=options.Confidence).fit( ...
        XTrain, [], Metadata=options.Metadata);
    qDet = patworks.outliers.QResiduals(model, Confidence=options.Confidence).fit( ...
        XTrain, [], Metadata=options.Metadata);
    divisor = (n - 1) / n; % HotellingT2 uses N-divisor score variances for PLS
    t2Cal = double(t2Det.predictResiduals(XTrain, Metadata=options.Metadata)) * divisor;
    qCal = double(qDet.predictResiduals(XTrain, Metadata=options.Metadata));

    % Hat values of the centred scores plus the intercept.
    centred = fittedScores - mean(fittedScores, 1);
    [U, S, ~] = svd(centred, 'econ');
    singular = diag(S);
    keep = singular > max(size(centred)) * precision * max([singular; 0]);
    levCal = 1 / n + sum(U(:, keep).^2, 2);

    [refCal, predCal, classCal, predClassCal] = indicator(estimator, Xp, labelsTrain, classes, options.Response);
    t2 = t2Cal;
    q = qCal;
    leverage = levCal;
    reference = refCal;
    predicted = predCal;
    trueClass = classCal;
    predictedClass = predClassCal;
    if ~isempty(XTest)
        Xt = patworks.outliers.internal.applyPrefix(XTest, prefix, options.Metadata);
        t2Te = double(t2Det.predictResiduals(XTest, Metadata=options.Metadata)) * divisor;
        qTe = double(qDet.predictResiduals(XTest, Metadata=options.Metadata));
        levTe = patworks.diagnostics.internal.newRowLeverage(fittedScores, ...
            double(estimator.transform(Xt)));
        [refTe, predTe, classTe, predClassTe] = indicator(estimator, Xt, labelsTest, classes, options.Response);
        t2 = [t2; t2Te(:)];
        q = [q; qTe(:)];
        leverage = [leverage; levTe];
        reference = [reference; refTe];
        predicted = [predicted; predTe];
        trueClass = [trueClass; classTe];
        predictedClass = [predictedClass; predClassTe];
    end
    total = numel(t2);
    R.Statistics = table(reference, predicted, reference - predicted, leverage, NaN(total, 1), ...
        t2, q, NaN(total, 1), 'VariableNames', {'Reference', 'Predicted', 'Residual', ...
        'Leverage', 'StudentizedResidual', 'T2', 'Q', 'CooksDistance'});
    R.Extra = table(trueClass, predictedClass, 'VariableNames', {'Class', 'PredictedClass'});
    R.Limits = struct('T2CalibrationLimit', t2Det.CalibrationLimit * divisor, ...
        'T2PredictionLimit', t2Det.PredictionLimit * divisor, ...
        'QCritical', max(qDet.CriticalValue, realmin), 'CooksDCutoff', NaN, ...
        'Confidence', options.Confidence, 'StudentizedCutoff', NaN, ...
        'NumComponents', estimator.NumComponents, 'Classes', classes.', ...
        'Class', classes(options.Response));
end

function [reference, predicted, labels, predictedClass] = indicator(estimator, X, labels, classes, response)
    X = double(X);
    count = estimator.NumComponents;
    coefficients = reshape(double(estimator.ComponentCoefficients(count, :, :)), ...
        estimator.NumFeaturesIn, estimator.NumResponses);
    fitted = ((X - double(estimator.XMean)) ./ double(estimator.XStd)) * coefficients;
    fitted = fitted .* double(estimator.YStd) + double(estimator.YMean);
    predicted = fitted(:, response);
    labels = reshape(labels, [], 1);
    reference = double(labels == classes(response));
    reference(ismissing(labels) | ~ismember(labels, classes)) = NaN;
    predictedClass = reshape(string(estimator.predict(X)), [], 1);
end
